#!/usr/bin/env python3
"""Wave 15a modular Dao Way definitions (8 Ways: 4 Defense + 4 Craft, Docs 223-230).

Ways:
  223. vo_giap      — Huyền Giáp Đạo (Way of Xuanwu Plate) [defense]
  224. thien_luoi   — Thiên La Đạo (Way of the Sky Net) [defense]
  225. bich_thuy    — Bích Thủy Đạo (Way of Jade Mirror Water) [defense]
  226. than_moc     — Thần Mộc Đạo (Way of the World-Tree Bark) [defense]
  227. ren          — Chú Kiếm Đạo (Way of Hundredfold Forging) [craft]
  228. bep_cook     — Thực Đạo (Way of Spiritual Cuisine) [craft]
  229. phien_thuyen — Châu Phiệt Đạo (Way of Spirit Vessels) [craft]
  230. chi_paper    — Chỉ Giản Đạo (Way of Paper Figures) [craft]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave15a import SILHOUETTES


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
    # 223. Huyền Giáp Đạo — Way of Xuanwu Plate (defense)
    # ------------------------------------------------------------------
    {
        "id": "vo_giap",
        "name": "Huyền Giáp Đạo",
        "title": "Huyền Quy Trấn Giáp",
        "gloss": "Way of Xuanwu Plate",
        "summary": "Articulated heavy plate that dampens alpha bursts and punishes attackers with thorny guard counters.",
        "category": "defense",
        "accent": "#6E7F91",
        "req": {},
        "silhouette": "sil_vo_giap",
        "road_name": "Trọng Giáp Lộ",
        "road_spec": [("defense_pct", [], 2.5)],
        "start_name": "Ngộ Giáp (First Glimpse of Xuanwu Plate)",
        "theme_stats": [
            "defense_pct", "block_rating", "body_shield_pct", "resist_pct",
            "khi_huyet_pct", "status_resist_pct", "healing_taken_pct", "attack_pct",
        ],
        "facets": [
            {
                "id": "giap_khoi", "name": "Giáp Khôi", "gloss": "Articulated Plate",
                "small_name": "Giáp Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Trọng Khôi (Heavy Helm)", [("defense_pct", [], 2.5)]),
                    ("Hộ Tâm Kính (Heart-Mirror Plate)", [("khi_huyet_pct", [], 2.5)]),
                    ("Liên Giáp (Linked Lamellar)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Huyền Giáp Hộ Thân (Xuanwu Plate Brace)", "Xuanwu Plate Brace", "major",
                             "When hit, gain +14% damage dampening for 3 s (once per 5 s)."),
                "minors": [
                    eff("Giáp Dày (Thick Lamellar)", "Thick Lamellar", "minor", "+10% damage dampening."),
                    eff("Đệm Bông (Padded Lining)", "Padded Lining", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "gai_thu", "name": "Gai Thủ", "gloss": "Thorny Guard",
                "small_name": "Thích Khí", "small": [("block_rating", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Gai Vai (Shoulder Spikes)", [("attack_pct", [], 2.0), ("block_rating", [], 1.5)]),
                    ("Giáp Gai (Barbed Plate)", [("block_rating", [], 2.5)]),
                    ("Phản Chấn (Recoil Edge)", [("defense_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Bách Thích Phản Giáp (Barbed Plate Reprisal)", "Barbed Plate Reprisal", "major",
                             "When hit, reflect 25% of incoming damage and inflict 1 Bleed stack for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Mũi Gai Sắt (Iron Thorn)", "Iron Thorn", "minor", "When you block, deal 15% return damage (once per 1 s)."),
                    eff("Rèn Gai (Forged Barb)", "Forged Barb", "minor", "+8% attack."),
                ],
            },
            {
                "id": "khop_luyen", "name": "Khớp Luyện", "gloss": "Forged Joints",
                "small_name": "Khớp Khí", "small": [("block_rating", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Khớp Linh Hoạt (Articulated Joint)", [("block_rating", [], 2.5)]),
                    ("Lớp Lót Khí (Qi-Lined Joint)", [("body_shield_pct", [], 2.5)]),
                    ("Chốt Khóa (Locking Pin)", [("block_rating", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Khớp Giáp Đỡ Đòn (Articulated Joint Parry)", "Articulated Joint Parry", "major",
                             "Every time you block, gain a 4% max-health shield for 4 s (once per 3 s)."),
                "minors": [
                    eff("Khóa Khớp (Joint Lock)", "Joint Lock", "minor", "+12 block rating."),
                    eff("Bảo Dưỡng Giáp (Plate Maintenance)", "Plate Maintenance", "minor", "+10% artifact defense during expeditions."),
                ],
            },
            {
                "id": "huyen_quy", "name": "Huyền Quy", "gloss": "Xuanwu Shell",
                "small_name": "Quy Khí", "small": [("resist_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Mai Đen (Black Carapace)", [("resist_pct", [], 2.5)]),
                    ("Khí Tráo (Shell Ward)", [("body_shield_pct", [], 2.5)]),
                    ("Hàn Giáp (Cold Iron)", [("resist_pct", [], 1.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Huyền Quy Tráo Ảnh (Xuanwu Shell Dome)", "Xuanwu Shell Dome", "major",
                             "On fight start and every 10 s, gain a 7% max-health shield for 5 s and 1 Earth buff stack."),
                "minors": [
                    eff("Vỏ Cứng (Hardened Shell)", "Hardened Shell", "minor", "+10% ward efficiency."),
                    eff("Tĩnh Giáp (Still Plate)", "Still Plate", "minor", "+10% tick block."),
                ],
            },
            {
                "id": "son_nhac", "name": "Sơn Nhạc", "gloss": "Mountain Stance",
                "small_name": "Nhạc Khí", "small": [("status_resist_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Chân Đứng Vững (Planted Greaves)", [("status_resist_pct", [], 2.5)]),
                    ("Cốt Trọng (Heavy Frame)", [("khi_huyet_pct", [], 2.5)]),
                    ("Bất Chuyển (Unyielding)", [("defense_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Sơn Nhạc Bất Di (Mountain Plate Stance)", "Mountain Plate Stance", "major",
                             "You cannot be knocked back; gain +12% status resistance and +8% healing taken."),
                "minors": [
                    eff("Trụ Đứng (Iron Anchor)", "Iron Anchor", "minor", "+10% status resistance."),
                    eff("Hộ Mạch (Plate Pulse)", "Plate Pulse", "minor", "+10% healing taken."),
                ],
            },
        ],
        "capstones": [
            cap("giap_khoi", "Huyền Giáp Trấn Hư (Ironclad Xuanwu Bastion)", "Ironclad Xuanwu Bastion", "keystone",
                "While shielded, a single hit cannot deal more than 16% of your max health and you gain +12% damage dampening.",
                "Reduces evade by 10%"),
            cap("gai_thu", "Bách Thích Trọng Giáp (Hundred-Thorn Plate Counter)", "Hundred-Thorn Plate Counter", "keystone",
                "Whenever you are hit or block, reflect 35% of incoming damage and unleash a thorny counter strike (c_trig 0.35, once per 1.2 s).",
                "Reduces art speed by 8%"),
            cap("son_nhac", "Huyền Quy Sơn Nhạc (Immovable Xuanwu Mountain)", "Immovable Xuanwu Mountain", "keystone",
                "While below 60% health, gain +20% all resistances, +20 block rating, and immunity to knockback.",
                "Cannot evade while below 60% health"),
        ],
    },

    # ------------------------------------------------------------------
    # 224. Thiên La Đạo — Way of the Sky Net (defense)
    # ------------------------------------------------------------------
    {
        "id": "thien_luoi",
        "name": "Thiên La Đạo",
        "title": "Thiên La Địa Võng",
        "gloss": "Way of the Sky Net",
        "summary": "Interlocking silk wards that snare and slow attackers each time they strike your barrier.",
        "category": "defense",
        "accent": "#C7B8EA",
        "req": {},
        "silhouette": "sil_thien_luoi",
        "road_name": "Thiên Tơ Lộ",
        "road_spec": [("body_shield_pct", [], 2.5)],
        "start_name": "Ngộ Võng (First Glimpse of the Sky Net)",
        "theme_stats": [
            "body_shield_pct", "ward_efficiency_pct", "cast_ward_duration_pct", "status_resist_pct",
            "evade_pct", "resist_pct", "timer_resist_pct", "defense_pct",
        ],
        "facets": [
            {
                "id": "thien_ty", "name": "Thiên Tơ", "gloss": "Sky Silk",
                "small_name": "Tơ Khí", "small": [("ward_efficiency_pct", [], 1.5), ("cast_ward_duration_pct", [], 1.5)],
                "notables": [
                    ("Tơ Trời (Celestial Thread)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Bện Kín (Tight Weave)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Mạng Mỏng (Gossamer Mesh)", [("ward_efficiency_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Tơ Triền Địch (Silk-Ward Entangle)", "Silk-Ward Entangle", "major",
                             "Whenever your ward absorbs damage, inflict 1 Snared stack on the attacker for 4 s (once per 1 s)."),
                "minors": [
                    eff("Sợi Bền (Tenacious Strand)", "Tenacious Strand", "minor", "+12% cast ward duration."),
                    eff("Đan Lưới (Web Weaving)", "Web Weaving", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "khoa_mach", "name": "Khóa Mạch", "gloss": "Snare Mesh",
                "small_name": "Khóa Khí", "small": [("status_resist_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Thắt Nút (Draw the Knot)", [("status_resist_pct", [], 2.5)]),
                    ("Lưới Trói (Binding Mesh)", [("defense_pct", [], 2.5)]),
                    ("Khóa Nhịp (Pulse Snare)", [("defense_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Võng Khóa Thất Bộ (Seven-Pace Snare Mesh)", "Seven-Pace Snare Mesh", "major",
                             "When hit, inflict 1 Slowed Time stack for 3 s (once per 2 s) and gain +8% damage dampening against Snared foes."),
                "minors": [
                    eff("Dây Chằng (Cross-Thread)", "Cross-Thread", "minor", "+12% status duration."),
                    eff("Căng Lưới (Taut Net)", "Taut Net", "minor", "+8% damage dampening."),
                ],
            },
            {
                "id": "luoi_trao", "name": "Lưới Tráo", "gloss": "Interlocking Ward",
                "small_name": "Võng Khí", "small": [("body_shield_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Lưới Kép (Double Mesh)", [("body_shield_pct", [], 2.5)]),
                    ("Áo Lụa Tráo (Silk Shroud)", [("resist_pct", [], 2.5)]),
                    ("Mắt Lưới (Mesh Node)", [("body_shield_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Liên Hoàn Thiên Võng (Interlocking Sky-Net)", "Interlocking Sky-Net", "major",
                             "On fight start and every 9 s, weave a 6% max-health ward shield for 5 s."),
                "minors": [
                    eff("Tráo Mỏng (Fine Shroud)", "Fine Shroud", "minor", "+8% all resistances."),
                    eff("Gom Tơ (Gather Silk)", "Gather Silk", "minor", "When your shield is broken, gain +12% evade for 3 s."),
                ],
            },
            {
                "id": "thu_van", "name": "Thu Văn", "gloss": "Silk Knot",
                "small_name": "Văn Khí", "small": [("evade_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Lách Lưới (Slip the Web)", [("evade_pct", [], 2.5)]),
                    ("Vân Tơ (Cloud Silk)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Ánh Lụa (Silk Gleam)", [("evade_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thu Văn Tịch Ảnh (Silk-Knot Evasion)", "Silk-Knot Evasion", "major",
                             "While shielded, gain +10% evade; when you evade, gain +15% ward efficiency for 4 s."),
                "minors": [
                    eff("Nhẹ Bước (Light Step)", "Light Step", "minor", "+6% evade."),
                    eff("Thu Hoạch Tơ (Silk Harvest)", "Silk Harvest", "minor", "+10% mission income from wild silk and spirit-beast bounties."),
                ],
            },
            {
                "id": "bat_thoat", "name": "Bất Thoát", "gloss": "Inescapable Web",
                "small_name": "Thoát Khí", "small": [("timer_resist_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Kháng Thời (Time-Anchor Silk)", [("timer_resist_pct", [], 2.5)]),
                    ("Bền Lưới (Unbroken Strand)", [("resist_pct", [], 2.5)]),
                    ("Giữ Thế (Hold the Thread)", [("timer_resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thiên La Bất Thoát (Inescapable Sky-Net)", "Inescapable Sky-Net", "major",
                             "When a foe strikes you while Snared, restore 2% max linh lực and gain 1 Wind buff stack (once per 2 s)."),
                "minors": [
                    eff("Neo Thời Gian (Thread Anchor)", "Thread Anchor", "minor", "+12% timer resistance."),
                    eff("Giữ Khí (Hold the Strands)", "Hold the Strands", "minor", "+10% cleanse resistance."),
                ],
            },
        ],
        "capstones": [
            cap("thien_ty", "Thiên La Tơ Trói Hồn (Heavenly Silk Snare-Ward)", "Heavenly Silk Snare-Ward", "keystone",
                "Whenever your ward absorbs damage, inflict 2 Snared stacks (4 s) and gain 1 Sky Silk stack (cap 5, +4% ward efficiency each).",
                "Reduces direct attack by 10%"),
            cap("khoa_mach", "Vạn Kết Thiên Võng (Ten-Thousand-Knot Binding)", "Ten-Thousand-Knot Binding", "keystone",
                "Foes with 3 or more Snared stacks deal 18% less damage to you and suffer -15% art speed.",
                "Cast wards cost +10% more linh lực"),
            cap("luoi_trao", "Thiên La Bất Phá Tráo (Unbreakable Sky-Net Dome)", "Unbreakable Sky-Net Dome", "keystone",
                "Your cast wards last +35% longer and grant +15% evade while active.",
                "Reduces block rating by 12"),
        ],
    },

    # ------------------------------------------------------------------
    # 225. Bích Thủy Đạo — Way of Jade Mirror Water (defense)
    # ------------------------------------------------------------------
    {
        "id": "bich_thuy",
        "name": "Bích Thủy Đạo",
        "title": "Bích Thủy Minh Kính",
        "gloss": "Way of Jade Mirror Water",
        "summary": "Soft flowing parry that blunts enemy critical strikes and splashes linh lực back at the attacker.",
        "category": "defense",
        "accent": "#4FD1C5",
        "req": {},
        "silhouette": "sil_bich_thuy",
        "road_name": "Bích Thủy Lộ",
        "road_spec": [("block_rating", [], 2.5)],
        "start_name": "Ngộ Thủy (First Glimpse of Jade Mirror Water)",
        "theme_stats": [
            "block_rating", "evade_pct", "resist_pct", "linh_luc_pct",
            "linh_luc_regen_pct", "healing_pct", "ward_efficiency_pct", "defense_pct",
        ],
        "facets": [
            {
                "id": "minh_kinh", "name": "Minh Kính", "gloss": "Jade Mirror",
                "small_name": "Kính Khí", "small": [("block_rating", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Mặt Gương Phẳng (Still Mirror)", [("block_rating", [], 2.5)]),
                    ("Ánh Bích (Jade Reflection)", [("resist_pct", [], 2.5)]),
                    ("Gương Nước (Water Mirror)", [("block_rating", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Bích Kính Triệt Bạo (Jade Mirror Parry)", "Jade Mirror Parry", "major",
                             "When you block, gain +15% damage dampening for 2 s and restore 2.5% max linh lực (once per 2 s)."),
                "minors": [
                    eff("Mặt Nước Tĩnh (Calm Surface)", "Calm Surface", "minor", "+12 block rating."),
                    eff("Phản Bạo (Blunt Edge)", "Blunt Edge", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "nhu_thuy", "name": "Nhu Thủy", "gloss": "Soft Water",
                "small_name": "Nhu Khí", "small": [("evade_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Nhu Khắc Cương (Soft Overcomes Hard)", [("block_rating", [], 2.5)]),
                    ("Lướt Sóng (Skim the Wave)", [("evade_pct", [], 2.5)]),
                    ("Nước Chảy (Flowing Guard)", [("evade_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Nhu Thủy Hóa Kình (Soft-Water Deflection)", "Soft-Water Deflection", "major",
                             "Every time you block or evade, heal 2% of your max health and gain 1 Water buff stack (once per 2.5 s)."),
                "minors": [
                    eff("Nước Mềm (Supple Current)", "Supple Current", "minor", "+5% evade."),
                    eff("Dẫn Lực (Redirect Force)", "Redirect Force", "minor", "+8% damage dampening."),
                ],
            },
            {
                "id": "hoi_lan", "name": "Hồi Lan", "gloss": "Rippling Splash",
                "small_name": "Lan Khí", "small": [("linh_luc_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Sóng Vỗ Ngược (Backwash Ripple)", [("linh_luc_pct", [], 2.5)]),
                    ("Bọt Bích (Jade Spray)", [("block_rating", [], 2.0), ("evade_pct", [], 1.0)]),
                    ("Thủy Vận (Water Carry)", [("linh_luc_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Hồi Lan Phản Tiêu (Rippling Qi Splash)", "Rippling Qi Splash", "major",
                             "When you block, splash 25% return damage and inflict 1 Drowned stack for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Sóng Nhỏ (Light Ripple)", "Light Ripple", "minor", "When hit, restore 1.5% max linh lực (once per 2 s)."),
                    eff("Thủy Kình (Water Surge)", "Water Surge", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "thanh_luu", "name": "Thanh Lưu", "gloss": "Clear Current",
                "small_name": "Lưu Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Suối Trong (Clear Spring)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Rửa Bụi (Wash the Dust)", [("healing_pct", [], 2.5)]),
                    ("Dòng Mát (Cool Stream)", [("linh_luc_regen_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Lưu Tẩy Trần (Clear-Current Cleanse)", "Clear-Current Cleanse", "major",
                             "Every 2 blocks, cleanse 1 debuff and gain +10% healing for 4 s."),
                "minors": [
                    eff("Mạch Nước Ngầm (Undercurrent)", "Undercurrent", "minor", "+12% linh lực regeneration."),
                    eff("Lọc Độc (Purify Stream)", "Purify Stream", "minor", "+10% healing."),
                ],
            },
            {
                "id": "tinh_hai", "name": "Tĩnh Hải", "gloss": "Still Sea",
                "small_name": "Hải Khí", "small": [("defense_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Biển Lặng (Calm Sea)", [("defense_pct", [], 2.5)]),
                    ("Biển Sâu (Deep Basin)", [("linh_luc_pct", [], 2.5)]),
                    ("Triều Đều (Steady Tide)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Tĩnh Hải Ngưng Ba (Still-Sea Guard)", "Still-Sea Guard", "major",
                             "While above 50% linh lực, gain +12% tick block and +12% all resistances."),
                "minors": [
                    eff("Nước Sâu (Deep Water)", "Deep Water", "minor", "+12% tick block."),
                    eff("Tịnh Thủy Dưỡng Tâm (Still-Water Meditation)", "Still-Water Meditation", "minor", "+3% cultivation speed near water."),
                ],
            },
        ],
        "capstones": [
            cap("minh_kinh", "Bích Thủy Minh Kính Ấn (Jade Mirror Crit-Blunt)", "Jade Mirror Crit-Blunt", "keystone",
                "Incoming critical hits have their crit multiplier capped at 120% and restore 4% of your max linh lực (once per 1.5 s).",
                "Your own critical damage is reduced by 20%"),
            cap("hoi_lan", "Bích Lan Phản Chiếu (Flowing Water Counter-Splash)", "Flowing Water Counter-Splash", "keystone",
                "Every block or evade splashes a water wave (c_trig 0.40, once per 1 s) and grants 1 Water buff stack.",
                "Reduces basic attack damage by 10%"),
            cap("tinh_hai", "Vạn Trượng Tĩnh Hải (Still Jade Sea)", "Still Jade Sea", "keystone",
                "While above 60% linh lực, gain +20% all resistances and +25 block rating.",
                "Linh lực arts cost +8% more"),
        ],
    },

    # ------------------------------------------------------------------
    # 226. Thần Mộc Đạo — Way of the World-Tree Bark (defense, wood>=30)
    # ------------------------------------------------------------------
    {
        "id": "than_moc",
        "name": "Thần Mộc Đạo",
        "title": "Thần Mộc Bất Lão",
        "gloss": "Way of the World-Tree Bark",
        "summary": "Iron-bark shields regenerated continuously by active healing ticks and living wood vitality.",
        "category": "defense",
        "accent": "#3B8C54",
        "req": {"elements": {"moc": 30}},
        "silhouette": "sil_than_moc",
        "road_name": "Cổ Thụ Lộ",
        "road_spec": [("healing_pct", [], 2.5)],
        "start_name": "Ngộ Mộc (First Glimpse of World-Tree Bark)",
        "theme_stats": [
            "healing_pct", "healing_taken_pct", "health_regen_pct", "health_regen_inc_pct",
            "body_shield_pct", "khi_huyet_pct", "resist_pct", "defense_pct",
        ],
        "facets": [
            {
                "id": "thiet_bi", "name": "Thiết Bì", "gloss": "Iron Bark",
                "small_name": "Bì Khí", "small": [("defense_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Vỏ Sắt (Iron-Grain Bark)", [("defense_pct", [], 2.5)]),
                    ("Lớp Vỏ Dày (Thick Cambium)", [("body_shield_pct", [], 2.5)]),
                    ("Thân Già (Ancient Bark)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thiết Bì Hộ Thân (Iron-Bark Mantle)", "Iron-Bark Mantle", "major",
                             "Whenever you are healed, gain a 3.5% max-health shield for 4 s (once per 3 s)."),
                "minors": [
                    eff("Vỏ Cứng (Tough Bark)", "Tough Bark", "minor", "+10% damage dampening while shielded."),
                    eff("Nhựa Chắc (Dense Sap)", "Dense Sap", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "sinh_tuc", "name": "Sinh Tức", "gloss": "Living Sap",
                "small_name": "Sinh Khí", "small": [("health_regen_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Mạch Nhựa (Sap Vein)", [("health_regen_pct", [], 2.5)]),
                    ("Đâm Chồi (Fresh Sprout)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Nhựa Sống (Living Flow)", [("health_regen_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Sinh Tức Mộc Linh (Living-Sap Pulse)", "Living-Sap Pulse", "major",
                             "Every 4 s, heal 3% of your max health and gain 1 Wood buff stack."),
                "minors": [
                    eff("Dòng Nhựa Ấm (Warm Sap)", "Warm Sap", "minor", "+14% health regeneration."),
                    eff("Ươm Mầm (Nurture Sprout)", "Nurture Sprout", "minor", "+10% herb growth in your herb field."),
                ],
            },
            {
                "id": "co_thu", "name": "Cổ Thụ", "gloss": "Ancient Trunk",
                "small_name": "Thụ Khí", "small": [("khi_huyet_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Rễ Sâu (Deep Root)", [("khi_huyet_pct", [], 2.5)]),
                    ("Lõi Gỗ Cứng (Heartwood)", [("resist_pct", [], 2.5)]),
                    ("Cội Nguồn (Rooted Trunk)", [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Cổ Thụ Bất Dao (Ancient-Trunk Hold)", "Ancient-Trunk Hold", "major",
                             "Your shields decay 35% slower and grant +10% all resistances while active."),
                "minors": [
                    eff("Thân Vững (Steady Trunk)", "Steady Trunk", "minor", "+8% all resistances."),
                    eff("Gốc Rễ (Root Grip)", "Root Grip", "minor", "You cannot be knocked back."),
                ],
            },
            {
                "id": "tan_diep", "name": "Tán Diệp", "gloss": "Canopy Foliage",
                "small_name": "Diệp Khí", "small": [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Lá Xanh (Verdant Canopy)", [("healing_pct", [], 2.5)]),
                    ("Hứng Sương (Dew Catcher)", [("healing_taken_pct", [], 2.5)]),
                    ("Tán Rộng (Wide Crown)", [("healing_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)]),
                ],
                "major": eff("Tán Diệp Phồn Vinh (Canopy Dew Conversion)", "Canopy Dew Conversion", "major",
                             "Whenever your healing overflows max health, gain a 4% max-health shield for 4 s (once per 3 s)."),
                "minors": [
                    eff("Giọt Sương (Morning Dew)", "Morning Dew", "minor", "+12% healing."),
                    eff("Rễ Hút (Root Draw)", "Root Draw", "minor", "+12% healing taken."),
                ],
            },
            {
                "id": "hoi_xuan", "name": "Hồi Xuân", "gloss": "Spring Renewal",
                "small_name": "Xuân Khí", "small": [("healing_taken_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Khí Xuân (Spring Breath)", [("healing_taken_pct", [], 2.5)]),
                    ("Tái Sinh (New Shoot)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Đổi Lá (Shed the Withered)", [("healing_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Khô Mộc Phùng Xuân (Withered Tree Meets Spring)", "Withered Tree Meets Spring", "major",
                             "Every 5 s, cleanse 1 debuff; if a debuff was cleansed, heal 3% of your max health."),
                "minors": [
                    eff("Lá Non (Tender Leaf)", "Tender Leaf", "minor", "+10% status resistance."),
                    eff("Sinh Lực Mộc (Wood Vitality)", "Wood Vitality", "minor", "+10% health regeneration while shielded."),
                ],
            },
        ],
        "capstones": [
            cap("thiet_bi", "Thần Mộc Thiết Bì Giáp (World-Tree Iron-Bark Mantle)", "World-Tree Iron-Bark Mantle", "keystone",
                "Every time you heal, gain a 4% max-health bark shield for 4 s and 1 Wood buff stack (once per 2 s).",
                "Reduces evade by 8%"),
            cap("tan_diep", "Vạn Diệp Sinh Huyền Giáp (Evergreen Sap Overflow)", "Evergreen Sap Overflow", "keystone",
                "Gain +25% healing; overhealing grants a 6% max-health bark shield for 5 s (once per 2.5 s).",
                "Reduces critical damage by 15%"),
            cap("hoi_xuan", "Thần Mộc Tái Sinh Tâm (Rooted Millennium Heartwood)", "Rooted Millennium Heartwood", "keystone",
                "Once per fight, refuse down, restore 25% max health, and gain an 18% max-health bark shield for 6 s.",
                "Cannot use evasion arts while below 30% health"),
        ],
    },

    # ------------------------------------------------------------------
    # 227. Chú Kiếm Đạo — Way of Hundredfold Forging (craft)
    # ------------------------------------------------------------------
    {
        "id": "ren",
        "name": "Chú Kiếm Đạo",
        "title": "Bách Luyện Thành Cương",
        "gloss": "Way of Hundredfold Forging",
        "summary": "Cumulative hammering that tempers both attack and block while elevating artifact forging mastery.",
        "category": "craft",
        "accent": "#E07A38",
        "req": {},
        "silhouette": "sil_ren",
        "road_name": "Bách Luyện Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Chú (First Glimpse of Hundredfold Forging)",
        "theme_stats": [
            "attack_pct", "block_rating", "defense_pct", "artifact_power_pct",
            "artifact_attack_pct", "refining_success", "refine_grade_chance", "crit_damage_pct",
        ],
        "facets": [
            {
                "id": "bach_luyen", "name": "Bách Luyện", "gloss": "Hundredfold Hammer",
                "small_name": "Luyện Khí", "small": [("attack_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Nhịp Búa Đều (Steady Hammer)", [("attack_pct", [], 2.5)]),
                    ("Đe Sắt (Iron Anvil)", [("block_rating", [], 2.5)]),
                    ("Rèn Thép (Tempered Steel)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Bách Luyện Thiết Kình (Hundredfold Temper)", "Hundredfold Temper", "major",
                             "Each hit you land adds 1 Temper stack (cap 8); each stack grants +1.5% attack and +1.5 block rating."),
                "minors": [
                    eff("Đập Búa (Hammer Blow)", "Hammer Blow", "minor", "+8% attack."),
                    eff("Thép Rắn (Dense Steel)", "Dense Steel", "minor", "+10 block rating."),
                ],
            },
            {
                "id": "lo_hoa", "name": "Lò Hỏa", "gloss": "Furnace Heat",
                "small_name": "Lò Khí", "small": [("crit_damage_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Lửa Than Hồng (Ember Hearth)", [("crit_damage_pct", [], 2.5)]),
                    ("Bễ Thổi (Bellows Draft)", [("attack_pct", [], 2.5)]),
                    ("Hồng Lô (Red Furnace)", [("crit_damage_pct", [], 1.5), ("artifact_attack_pct", [], 1.5)]),
                ],
                "major": eff("Thần Lô Đốt Cương (Furnace-Heated Edge)", "Furnace-Heated Edge", "major",
                             "Every 4 hits, gain 1 Fire buff stack and +15% critical damage for 4 s."),
                "minors": [
                    eff("Than Đỏ (Glowing Coals)", "Glowing Coals", "minor", "+12% critical damage."),
                    eff("Lửa Luyện (Smelting Flame)", "Smelting Flame", "minor", "+10% Fire damage."),
                ],
            },
            {
                "id": "chui_tam", "name": "Chùy Tâm", "gloss": "Anvil Strike",
                "small_name": "Chùy Khí", "small": [("block_rating", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Đón Đòn Trên Đe (Anvil Guard)", [("block_rating", [], 2.5)]),
                    ("Búa Nặng (Heavy Mallet)", [("defense_pct", [], 2.5)]),
                    ("Vang Đe (Ringing Anvil)", [("block_rating", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Đe Sắt Chấn Kình (Anvil-Guard Counter)", "Anvil-Guard Counter", "major",
                             "When you block, inflict 1 Sundered stack for 4 s and trigger a heavy hammer counter (c_trig 0.40, once per 1.5 s)."),
                "minors": [
                    eff("Chắn Đe (Anvil Face)", "Anvil Face", "minor", "+8% damage dampening."),
                    eff("Sức Búa (Mallet Weight)", "Mallet Weight", "minor", "Your crits inflict 1 Sundered stack for 3 s (once per 1.5 s)."),
                ],
            },
            {
                "id": "luyen_khi", "name": "Luyện Khí", "gloss": "Artifact Tempering",
                "small_name": "Khí Khí", "small": [("artifact_power_pct", [], 1.5), ("artifact_attack_pct", [], 1.5)],
                "notables": [
                    ("Thần Binh (Spirit Armament)", [("artifact_power_pct", [], 2.5)]),
                    ("Lưỡi Sắc (Keen Edge)", [("artifact_attack_pct", [], 2.5)]),
                    ("Tay Thợ (Master Smith)", [("refining_success", [], 2.0), ("refine_grade_chance", [], 1.5)]),
                ],
                "major": eff("Luyện Khí Thông Thần (Master Smith Resonance)", "Master Smith Resonance", "major",
                             "Your strikes gain +14% pierce and +12% armor penetration while you hold 4 or more Temper stacks."),
                "minors": [
                    eff("Bí Quyết Lò (Forge Secret)", "Forge Secret", "minor", "+12% artifact refining success."),
                    eff("Tinh Luyện (Fine Quench)", "Fine Quench", "minor", "+8% chance to refine a higher-grade artifact."),
                ],
            },
            {
                "id": "khai_phong", "name": "Khai Phong", "gloss": "Edge Quenching",
                "small_name": "Phong Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Mài Lưỡi (Whetstone Edge)", [("attack_pct", [], 2.5)]),
                    ("Tôi Nước (Water Quench)", [("crit_damage_pct", [], 2.5)]),
                    ("Khai Nhận (First Edge)", [("artifact_power_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Tôi Thủy Khai Phong (Quenched-Edge Strike)", "Quenched-Edge Strike", "major",
                             "When you block, your hits are guaranteed critical strikes for 2 s (once per 5 s)."),
                "minors": [
                    eff("Sắc Bén (Razor Temper)", "Razor Temper", "minor", "+10% armor penetration."),
                    eff("Bén Lửa (Catch the Spark)", "Catch the Spark", "minor", "+4% critical chance."),
                ],
            },
        ],
        "capstones": [
            cap("bach_luyen", "Bách Luyện Thần Cương (Hundredfold Tempered Edge)", "Hundredfold Tempered Edge", "keystone",
                "Each hit or block adds 1 Forging stack (cap 10); each stack grants +2% attack and +2 block rating.",
                "Reduces evade by 10%"),
            cap("chui_tam", "Thiên Chùy Phá Giáp (Quenched Anvil Sever)", "Quenched Anvil Sever", "keystone",
                "While at 10 Forging stacks, your critical hits inflict 2 Sundered stacks (4 s) and deal +25% critical damage.",
                "Reduces basic attack speed by 8%"),
            cap("lo_hoa", "Thần Lô Bất Tức Tâm (Grandmaster Furnace Heart)", "Grandmaster Furnace Heart", "keystone",
                "Deal +18% Fire damage, gain +12% critical damage, and gain +10% artifact refining grade chance.",
                "Reduces Water resistance by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 228. Thực Đạo — Way of Spiritual Cuisine (craft)
    # ------------------------------------------------------------------
    {
        "id": "bep_cook",
        "name": "Thực Đạo",
        "title": "Linh Trù Dưỡng Chân",
        "gloss": "Way of Spiritual Cuisine",
        "summary": "Simmering cauldron warmth that sustains vitality, stretches buff durations, and enriches pill nourishment.",
        "category": "craft",
        "accent": "#F2A65A",
        "req": {},
        "silhouette": "sil_bep_cook",
        "road_name": "Linh Trù Lộ",
        "road_spec": [("healing_pct", [], 2.5)],
        "start_name": "Ngộ Trù (First Glimpse of Spiritual Cuisine)",
        "theme_stats": [
            "healing_pct", "healing_taken_pct", "pill_effect_pct", "pill_quality_chance",
            "alchemy_success", "health_regen_pct", "khi_huyet_pct", "stack_duration_pct",
        ],
        "facets": [
            {
                "id": "van_hoa", "name": "Văn Hỏa", "gloss": "Simmering Flame",
                "small_name": "Hỏa Khí", "small": [("health_regen_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Lửa Nhỏ (Gentle Ember)", [("health_regen_pct", [], 2.5)]),
                    ("Ủ Ấm (Keep Warm)", [("stack_duration_pct", [], 2.5)]),
                    ("Hơi Nồi (Cauldron Steam)", [("health_regen_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Văn Hỏa Dưỡng Đỉnh (Simmering Cauldron Warmth)", "Simmering Cauldron Warmth", "major",
                             "Every 4 s, heal 3% of your max health and gain 1 Fire buff stack."),
                "minors": [
                    eff("Than Ấm (Warm Hearth)", "Warm Hearth", "minor", "+14% health regeneration."),
                    eff("Giữ Hơi (Seal the Steam)", "Seal the Steam", "minor", "+12% buff stack duration."),
                ],
            },
            {
                "id": "linh_thien", "name": "Linh Thiện", "gloss": "Spirit Broth",
                "small_name": "Thiện Khí", "small": [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Canh Linh Thảo (Herb Broth)", [("healing_pct", [], 2.5)]),
                    ("Hấp Thu Trọn (Full Absorption)", [("healing_taken_pct", [], 2.5)]),
                    ("Dưỡng Vị (Nourishing Taste)", [("healing_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Linh Thiện Tẩm Bổ (Spirit-Broth Nourishment)", "Spirit-Broth Nourishment", "major",
                             "Whenever you burn a pill or heal, gain +12% healing taken and a 4% max-health shield for 4 s (once per 4 s)."),
                "minors": [
                    eff("Nước Dùng Đậm (Rich Stock)", "Rich Stock", "minor", "+12% healing."),
                    eff("Ấm Bụng (Warm Stomach)", "Warm Stomach", "minor", "+12% healing taken."),
                ],
            },
            {
                "id": "ngoc_am", "name": "Ngọc Ẩm", "gloss": "Jade Elixir",
                "small_name": "Ẩm Khí", "small": [("stack_duration_pct", [], 1.5), ("pill_effect_pct", [], 1.5)],
                "notables": [
                    ("Chén Ngọc (Jade Cup)", [("stack_duration_pct", [], 2.5)]),
                    ("Rượu Linh (Spirit Brew)", [("pill_effect_pct", [], 2.5)]),
                    ("Hương Thơm (Fragrant Vapor)", [("stack_duration_pct", [], 1.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Ngọc Ẩm Dẫn Khí (Jade-Elixir Sip)", "Jade-Elixir Sip", "major",
                             "Whenever you gain a buff stack, restore 1.5% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Dư Vị (Lingering Flavor)", "Lingering Flavor", "minor", "+10% buff stack duration."),
                    eff("Trà Tỉnh Thần (Clear-Mind Tea)", "Clear-Mind Tea", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "tinh_hoa", "name": "Tinh Hoa", "gloss": "Culinary Essence",
                "small_name": "Tinh Khí", "small": [("alchemy_success", [], 1.5), ("pill_quality_chance", [], 1.5)],
                "notables": [
                    ("Chọn Nguyên Liệu (Select Ingredients)", [("alchemy_success", [], 2.5)]),
                    ("Nêm Đúng Độ (Perfect Seasoning)", [("pill_quality_chance", [], 2.5)]),
                    ("Hòa Ngũ Vị (Five-Flavor Harmony)", [("pill_effect_pct", [], 1.5), ("alchemy_success", [], 1.5)]),
                ],
                "major": eff("Ngũ Vị Điều Hòa (Five-Flavor Harmony)", "Five-Flavor Harmony", "major",
                             "While you hold 2 or more buff stacks, gain +12% all resistances and +10% damage dampening."),
                "minors": [
                    eff("Bếp Lửa Khéo (Skilled Hearth)", "Skilled Hearth", "minor", "+10% cooking and alchemy success."),
                    eff("Tinh Chế Vị (Refined Essence)", "Refined Essence", "minor", "+8% chance of higher-quality pills and dishes."),
                ],
            },
            {
                "id": "duong_tue", "name": "Dưỡng Tuệ", "gloss": "Nourishing Banquet",
                "small_name": "Dưỡng Khí", "small": [("khi_huyet_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Bát Bửu (Eight-Treasure Dish)", [("khi_huyet_pct", [], 2.5)]),
                    ("Tĩnh Dưỡng (Quiet Nourishment)", [("health_regen_pct", [], 2.5)]),
                    ("Trường Thọ Thiện (Longevity Broth)", [("khi_huyet_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Linh Trù Tịnh Tạng (Nourishing Banquet Cleanse)", "Nourishing Banquet Cleanse", "major",
                             "On fight start, gain +20% health regeneration for the fight and cleanse 1 debuff every 6 s."),
                "minors": [
                    eff("Giải Ngấy (Clear the Palate)", "Clear the Palate", "minor", "+10% status resistance."),
                    eff("Kháng Độc Thực (Detoxifying Broth)", "Detoxifying Broth", "minor", "+12% pill poison resistance."),
                ],
            },
        ],
        "capstones": [
            cap("van_hoa", "Văn Hỏa Dưỡng Chân Đỉnh (Simmering Cauldron Sustenance)", "Simmering Cauldron Sustenance", "keystone",
                "Every 3 s, heal 3% of your max health and extend your buff stack durations by +20%.",
                "Reduces critical chance by 6%"),
            cap("linh_thien", "Bát Trân Linh Dược Yến (Immortal Banquet Elixir)", "Immortal Banquet Elixir", "keystone",
                "Burning a pill grants +12% damage dampening and +20% healing taken for 5 s, plus doubles its healing burst.",
                "Reduces attack speed by 8%"),
            cap("duong_tue", "Cửu Đỉnh Dưỡng Sinh Yến (Nine-Tripod Spirit Feast)", "Nine-Tripod Spirit Feast", "keystone",
                "On fight start, gain +35% health regeneration and cleanse 1 debuff every 5 s.",
                "Cannot gain more than 10% evade from buffs"),
        ],
    },

    # ------------------------------------------------------------------
    # 229. Châu Phiệt Đạo — Way of Spirit Vessels (craft)
    # ------------------------------------------------------------------
    {
        "id": "phien_thuyen",
        "name": "Châu Phiệt Đạo",
        "title": "Ngự Phong Độ Hải",
        "gloss": "Way of Spirit Vessels",
        "summary": "Steady helm balance, swift world transit, and wind-sail ward protection across turbulent skies.",
        "category": "craft",
        "accent": "#5CA4C4",
        "req": {},
        "silhouette": "sil_phien_thuyen",
        "road_name": "Ngự Phiệt Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Phiệt (First Glimpse of Spirit Vessels)",
        "theme_stats": [
            "travel_speed_pct", "escape_pct", "evade_pct", "body_shield_pct",
            "ward_efficiency_pct", "art_speed_pct", "resist_pct", "khi_van",
        ],
        "facets": [
            {
                "id": "ban_lai", "name": "Bàn Lái", "gloss": "Steady Helm",
                "small_name": "Lái Khí", "small": [("resist_pct", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Bánh Lái Vững (Iron Rudder)", [("resist_pct", [], 2.5)]),
                    ("Lách Sóng (Tiller Turn)", [("evade_pct", [], 2.5)]),
                    ("Định Hướng (True Bearing)", [("resist_pct", [], 1.5), ("khi_van", [], 1.5)]),
                ],
                "major": eff("Bàn Lái Định Ba (Steady-Helm Balance)", "Steady-Helm Balance", "major",
                             "You cannot be knocked back and gain +12% status resistance and +12% timer resistance."),
                "minors": [
                    eff("Giữ Lái (Hold the Tiller)", "Hold the Tiller", "minor", "+10% status resistance."),
                    eff("Vững Mũi (Steady Bow)", "Steady Bow", "minor", "+10% timer resistance."),
                ],
            },
            {
                "id": "phong_pham", "name": "Phong Phàm", "gloss": "Wind Sail",
                "small_name": "Phàm Khí", "small": [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Căng Buồm (Full Sail)", [("art_speed_pct", [], 2.5)]),
                    ("Đón Gió (Catch the Gust)", [("evade_pct", [], 2.5)]),
                    ("Cánh Buồm Bạc (Silver Sail)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Phong Phàm Ngự Lãng (Wind-Sail Surge)", "Wind-Sail Surge", "major",
                             "When you evade, gain +12% art speed for 3 s and 1 Wind buff stack (once per 2 s)."),
                "minors": [
                    eff("Gió Thuận (Tailwind)", "Tailwind", "minor", "+6% evade."),
                    eff("Buồm Nhẹ (Trimmed Sail)", "Trimmed Sail", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "thuyen_trao", "name": "Thuyền Tráo", "gloss": "Hull Ward",
                "small_name": "Thuyền Khí", "small": [("body_shield_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Mạn Thuyền Kín (Sealed Hull)", [("body_shield_pct", [], 2.5)]),
                    ("Tráo Căng Gió (Wind-Woven Ward)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Vỏ Phiệt (Ark Plating)", [("body_shield_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Châu Phiệt Hộ Tráo (Hull-Ward Barrier)", "Hull-Ward Barrier", "major",
                             "On fight start and every 10 s, raise a 6% max-health ward shield for 5 s."),
                "minors": [
                    eff("Mạn Gỗ Linh (Spirit Timber)", "Spirit Timber", "minor", "+10% ward efficiency."),
                    eff("Bọc Đồng (Copper Sheathing)", "Copper Sheathing", "minor", "+8% damage dampening while shielded."),
                ],
            },
            {
                "id": "do_hai", "name": "Độ Hải", "gloss": "Swift Transit",
                "small_name": "Độ Khí", "small": [("travel_speed_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Phá Sóng (Wave Cleaver)", [("travel_speed_pct", [], 2.5)]),
                    ("Rút Lui Nhanh (Swift Tack)", [("escape_pct", [], 2.5)]),
                    ("Thuận Thủy (Fair Current)", [("travel_speed_pct", [], 1.5), ("khi_van", [], 1.5)]),
                ],
                "major": eff("Ngự Phong Phá Lãng (Gale-Swift Disengage)", "Gale-Swift Disengage", "major",
                             "Gain +15% escape chance and +10% evade for the first 6 s of combat."),
                "minors": [
                    eff("Chèo Mạnh (Swift Oar)", "Swift Oar", "minor", "+15% world travel speed."),
                    eff("Thoát Hiểm (Slip the Reef)", "Slip the Reef", "minor", "+12% escape chance."),
                ],
            },
            {
                "id": "hai_trieu", "name": "Hải Triều", "gloss": "Tidal Surge",
                "small_name": "Triều Khí", "small": [("ward_efficiency_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Sóng Triều (Rising Tide)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Nhịp Chèo (Oar Cadence)", [("art_speed_pct", [], 2.5)]),
                    ("Khí Hải (Sea Breath)", [("resist_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Hải Triều Tụ Khí (Tidal-Surge Replenish)", "Tidal-Surge Replenish", "major",
                             "Every 4 s, gain 1 Water buff stack and restore 2% max linh lực."),
                "minors": [
                    eff("Lên Nước (Rising Swell)", "Rising Swell", "minor", "+10% cast ward duration."),
                    eff("Gió Biển (Sea Breeze)", "Sea Breeze", "minor", "+8% all resistances."),
                ],
            },
        ],
        "capstones": [
            cap("ban_lai", "Bất Động Châu Lái (Unshaken Helm of the Spirit Ark)", "Unshaken Helm of the Spirit Ark", "keystone",
                "You cannot be knocked back; gain +20% status resistance and +15% timer resistance.",
                "Reduces critical damage by 15%"),
            cap("phong_pham", "Ngự Phong Dực Phàm (Gale-Winged Spirit Sail)", "Gale-Winged Spirit Sail", "keystone",
                "When you evade, gain 1 Wind buff stack and +15% art speed for 4 s (once per 2 s).",
                "Reduces block rating by 12"),
            cap("thuyen_trao", "Linh Phiệt Thiên Tráo (Aegis-Hull Vessel Ward)", "Aegis-Hull Vessel Ward", "keystone",
                "Your cast wards gain +25% efficiency and +25% duration; while shielded, gain +12% evade.",
                "Reduces basic attack damage by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 230. Chỉ Giản Đạo — Way of Paper Figures (craft)
    # ------------------------------------------------------------------
    {
        "id": "chi_paper",
        "name": "Chỉ Giản Đạo",
        "title": "Tiễn Chỉ Thành Binh",
        "gloss": "Way of Paper Figures",
        "summary": "Folded paper decoys that absorb incoming strikes and ignite attackers when torn or broken.",
        "category": "craft",
        "accent": "#E8DCC4",
        "req": {},
        "silhouette": "sil_chi_paper",
        "road_name": "Tiễn Chỉ Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Chỉ (First Glimpse of Paper Figures)",
        "theme_stats": [
            "evade_pct", "talisman_power_pct", "talisman_success", "talisman_keep_pct",
            "art_speed_pct", "body_shield_pct", "crit_chance_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "tien_hinh", "name": "Tiễn Hình", "gloss": "Folded Decoy",
                "small_name": "Hình Khí", "small": [("evade_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Cắt Giấy (Crisp Cut)", [("evade_pct", [], 2.5)]),
                    ("Gấp Hình (Folded Form)", [("body_shield_pct", [], 2.5)]),
                    ("Thế Thân (Stand-In)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tiễn Chỉ Thế Thân (Folded Paper Decoy)", "Folded Paper Decoy", "major",
                             "On fight start and every 9 s, summon a paper decoy (8% max health) for 6 s to absorb incoming hits."),
                "minors": [
                    eff("Giấy Nhẹ (Light Paper)", "Light Paper", "minor", "+6% evade."),
                    eff("Gấp Gọn (Neat Fold)", "Neat Fold", "minor", "When your decoy is struck, gain +10% evade for 3 s."),
                ],
            },
            {
                "id": "hoa_phan", "name": "Hỏa Phần", "gloss": "Igniting Paper",
                "small_name": "Phần Khí", "small": [("crit_chance_pct", [], 1.5), ("talisman_power_pct", [], 1.5)],
                "notables": [
                    ("Bén Lửa (Tinder Edge)", [("crit_chance_pct", [], 2.5)]),
                    ("Tro Nóng (Hot Ash)", [("talisman_power_pct", [], 2.5)]),
                    ("Lửa Giấy (Paper Spark)", [("crit_chance_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Phần Chỉ Hóa Hỏa (Igniting Paper Ash)", "Igniting Paper Ash", "major",
                             "When your decoy is struck, inflict 1 Ghost Fire stack on the attacker for 4 s and deal 20% return damage."),
                "minors": [
                    eff("Tàn Tro (Glowing Ember)", "Glowing Ember", "minor", "+10% Fire damage."),
                    eff("Cháy Bùng (Flash Flare)", "Flash Flare", "minor", "Your crits inflict 1 Ghost Fire stack for 3 s (once per 2 s)."),
                ],
            },
            {
                "id": "phu_chi", "name": "Phù Chỉ", "gloss": "Talisman Paper",
                "small_name": "Phù Khí", "small": [("talisman_power_pct", [], 1.5), ("talisman_success", [], 1.5)],
                "notables": [
                    ("Giấy Phù Vàng (Yellow Talisman)", [("talisman_power_pct", [], 2.5)]),
                    ("Vẽ Nét Liền (Steady Brush)", [("talisman_success", [], 2.5)]),
                    ("Giữ Mực (Ink Retention)", [("talisman_keep_pct", [], 2.0), ("talisman_power_pct", [], 1.5)]),
                ],
                "major": eff("Phù Chỉ Tốc Triển (Talisman-Paper Surge)", "Talisman-Paper Surge", "major",
                             "Talisman arts cast +18% faster; when you fire an art, gain +10% ward efficiency for 4 s."),
                "minors": [
                    eff("Khéo Vẽ Phù (Talisman Craft)", "Talisman Craft", "minor", "+12% talisman crafting success."),
                    eff("Giữ Bùa (Preserve Talisman)", "Preserve Talisman", "minor", "+10% talisman preservation chance."),
                ],
            },
            {
                "id": "kheo_tay", "name": "Khéo Tay", "gloss": "Nimble Fold",
                "small_name": "Khéo Khí", "small": [("art_speed_pct", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Ngón Tay Nhanh (Nimble Fingers)", [("art_speed_pct", [], 2.5)]),
                    ("Lướt Gió (Paper Glide)", [("evade_pct", [], 2.5)]),
                    ("Gấp Nhanh (Quick Crease)", [("art_speed_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Xảo Thủ Thôi Chỉ (Nimble-Fold Replenish)", "Nimble-Fold Replenish", "major",
                             "When your decoy is struck, restore 3% max linh lực and gain +10% art speed for 3 s."),
                "minors": [
                    eff("Nhanh Tay (Quick Hand)", "Quick Hand", "minor", "+8% art speed."),
                    eff("Tiết Mực (Ink Economy)", "Ink Economy", "minor", "+10% talisman ink efficiency."),
                ],
            },
            {
                "id": "thien_bien", "name": "Thiên Biến", "gloss": "Thousand Figures",
                "small_name": "Biến Khí", "small": [("than_thuc_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Chia Thần (Split Intent)", [("than_thuc_pct", [], 2.5)]),
                    ("Bóng Giấy (Paper Mirage)", [("crit_chance_pct", [], 2.5)]),
                    ("Vạn Hình (Myriad Shapes)", [("than_thuc_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Tiễn Chỉ Điệp Ảnh (Layered Paper Mirage)", "Layered Paper Mirage", "major",
                             "Every 3 arts you fire, summon a 6% max-health paper decoy for 5 s."),
                "minors": [
                    eff("Thần Thức Sáng (Sharp Focus)", "Sharp Focus", "minor", "+8% soul resistance."),
                    eff("Đánh Lạc Hướng (Misdirection)", "Misdirection", "minor", "+4% critical chance."),
                ],
            },
        ],
        "capstones": [
            cap("tien_hinh", "Vạn Chỉ Hóa Binh (Ten-Thousand Folded Paper Soldiers)", "Ten-Thousand Folded Paper Soldiers", "keystone",
                "On fight start and every 8 s, fold a 10% max-health paper decoy for 6 s; gain +10% evade while a decoy is struck.",
                "Reduces max health by 10%"),
            cap("hoa_phan", "Phần Chỉ Quỷ Hỏa (Ash-and-Flame Paper Ignition)", "Ash-and-Flame Paper Ignition", "keystone",
                "Whenever your decoy is struck, inflict 2 Ghost Fire stacks (4 s) and unleash a fiery counter spark (c_trig 0.40, once per 1 s).",
                "Reduces block rating by 12"),
            cap("thien_bien", "Linh Mặc Thế Thân (Spirit-Inked Paper Substitution)", "Spirit-Inked Paper Substitution", "keystone",
                "When you drop below 40% health, immediately fold a 14% max-health decoy for 5 s and gain +20% evade for 4 s (once per 14 s).",
                "Reduces all resistances by 10%"),
        ],
    },
]

RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("vo_giap", "Ironclad Xuanwu Bastion"), ("chi_paper", "Ten-Thousand Folded Paper Soldiers")),
    (("vo_giap", "Ironclad Xuanwu Bastion"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
    (("thien_luoi", "Heavenly Silk Snare-Ward"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
    (("bich_thuy", "Jade Mirror Crit-Blunt"), ("ren", "Quenched Anvil Sever")),
    (("than_moc", "World-Tree Iron-Bark Mantle"), ("bep_cook", "Simmering Cauldron Sustenance")),
    (("ren", "Hundredfold Tempered Edge"), ("chi_paper", "Ten-Thousand Folded Paper Soldiers")),
    (("ren", "Hundredfold Tempered Edge"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("phien_thuyen", "Gale-Winged Spirit Sail"): (["evade"], []),
}

EFFECTS: dict[str, dict[str, Any]] = {
    # === 223. vo_giap ===
    "Xuanwu Plate Brace": _dao_eff(
        "vo_giap",
        "When hit, gain +14% damage dampening for 3 s (once per 5 s).",
        [{"id": "eff:Xuanwu Plate Brace", "on": "was_hit", "limit": {"cooldown": 5.0},
          "do": [{"mod": {"dampen_taken": 14, "for": 3}}]}],
    ),
    "Thick Lamellar": _dao_eff(
        "vo_giap",
        "+10% damage dampening.",
        [{"id": "eff:Thick Lamellar", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Padded Lining": _dao_eff(
        "vo_giap",
        "+8% all resistances.",
        [{"id": "eff:Padded Lining", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Barbed Plate Reprisal": _dao_eff(
        "vo_giap",
        "When hit, reflect 25% of incoming damage and inflict 1 Bleed stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Barbed Plate Reprisal", "on": "was_hit", "limit": {"cooldown": 1.5},
          "do": [{"return_damage": {"share": 0.25}},
                 {"status": {"target": "foe", "id": "bleed", "stacks": 1, "dur": 3}}]}],
    ),
    "Iron Thorn": _dao_eff(
        "vo_giap",
        "When you block, deal 15% return damage (once per 1 s).",
        [{"id": "eff:Iron Thorn", "on": "blocked", "limit": {"cooldown": 1.0},
          "do": [{"return_damage": {"share": 0.15}}]}],
    ),
    "Forged Barb": _dao_eff(
        "vo_giap",
        "+8% attack.",
        [{"id": "eff:Forged Barb", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Articulated Joint Parry": _dao_eff(
        "vo_giap",
        "Every time you block, gain a 4% max-health shield for 4 s (once per 3 s).",
        [{"id": "eff:Articulated Joint Parry", "on": "blocked", "limit": {"cooldown": 3.0},
          "do": [{"shield": {"share": 0.04, "for": 4}}]}],
    ),
    "Joint Lock": _dao_eff(
        "vo_giap",
        "+12 block rating.",
        [{"id": "eff:Joint Lock", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Plate Maintenance": _world_eff(
        "vo_giap",
        "+10% artifact defense during expeditions.",
        "refining",
    ),
    "Xuanwu Shell Dome": _dao_eff(
        "vo_giap",
        "On fight start and every 10 s, gain a 7% max-health shield for 5 s and 1 Earth buff stack.",
        [
            {"id": "eff:Xuanwu Shell Dome start", "on": "fight_start",
             "do": [{"shield": {"share": 0.07, "for": 5}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "earth", "n": 1}}]},
            {"id": "eff:Xuanwu Shell Dome pulse", "on": "pulse", "limit": {"cooldown": 10.0},
             "do": [{"shield": {"share": 0.07, "for": 5}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "earth", "n": 1}}]},
        ],
    ),
    "Hardened Shell": _dao_eff(
        "vo_giap",
        "+10% ward efficiency.",
        [{"id": "eff:Hardened Shell", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Still Plate": _dao_eff(
        "vo_giap",
        "+10% tick block.",
        [{"id": "eff:Still Plate", "on": "always", "do": [{"mod": {"tick_block": 10}}]}],
    ),
    "Mountain Plate Stance": _dao_eff(
        "vo_giap",
        "You cannot be knocked back; gain +12% status resistance and +8% healing taken.",
        [{"id": "eff:Mountain Plate Stance", "on": "always",
          "do": [{"mod": {"unmoved": True, "status_resist": 12, "heal_taken": 8}}]}],
    ),
    "Iron Anchor": _dao_eff(
        "vo_giap",
        "+10% status resistance.",
        [{"id": "eff:Iron Anchor", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Plate Pulse": _dao_eff(
        "vo_giap",
        "+10% healing taken.",
        [{"id": "eff:Plate Pulse", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Ironclad Xuanwu Bastion": _dao_eff(
        "vo_giap",
        "While shielded, a single hit cannot deal more than 16% of your max health and you gain +12% damage dampening.",
        [{"id": "eff:Ironclad Xuanwu Bastion", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
          "do": [{"mod": {"max_hit_hp_share": 0.16, "dampen_taken": 12}}]}],
    ),
    "Hundred-Thorn Plate Counter": _dao_eff(
        "vo_giap",
        "Whenever you are hit or block, reflect 35% of incoming damage and unleash a thorny counter strike (c_trig 0.35, once per 1.2 s).",
        [
            {"id": "eff:Hundred-Thorn Plate Counter hit", "on": "was_hit", "limit": {"cooldown": 1.2},
             "do": [{"return_damage": {"share": 0.35}},
                    {"free_hit": {"c_trig": 0.35, "tags": ["defense"]}}]},
            {"id": "eff:Hundred-Thorn Plate Counter blk", "on": "blocked", "limit": {"cooldown": 1.2},
             "do": [{"return_damage": {"share": 0.35}},
                    {"free_hit": {"c_trig": 0.35, "tags": ["defense"]}}]},
        ],
    ),
    "Immovable Xuanwu Mountain": _dao_eff(
        "vo_giap",
        "While below 60% health, gain +20% all resistances, +20 block rating, and immunity to knockback.",
        [{"id": "eff:Immovable Xuanwu Mountain", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.60}],
          "do": [{"mod": {"resist": 20, "block": 20, "unmoved": True}}]}],
    ),

    # === 224. thien_luoi ===
    "Silk-Ward Entangle": _dao_eff(
        "thien_luoi",
        "Whenever your ward absorbs damage, inflict 1 Snared stack on the attacker for 4 s (once per 1 s).",
        [{"id": "eff:Silk-Ward Entangle", "on": "ward_absorbed", "limit": {"cooldown": 1.0},
          "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 4}}]}],
    ),
    "Tenacious Strand": _dao_eff(
        "thien_luoi",
        "+12% cast ward duration.",
        [{"id": "eff:Tenacious Strand", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]}],
    ),
    "Web Weaving": _dao_eff(
        "thien_luoi",
        "+10% ward efficiency.",
        [{"id": "eff:Web Weaving", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Seven-Pace Snare Mesh": _dao_eff(
        "thien_luoi",
        "When hit, inflict 1 Slowed Time stack for 3 s (once per 2 s) and gain +8% damage dampening against Snared foes.",
        [
            {"id": "eff:Seven-Pace Snare Mesh slow", "on": "was_hit", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Seven-Pace Snare Mesh damp", "on": "always",
             "if": [{"read": "foe.status.snared", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 8}}]},
        ],
    ),
    "Cross-Thread": _dao_eff(
        "thien_luoi",
        "+12% status duration.",
        [{"id": "eff:Cross-Thread", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Taut Net": _dao_eff(
        "thien_luoi",
        "+8% damage dampening.",
        [{"id": "eff:Taut Net", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Interlocking Sky-Net": _dao_eff(
        "thien_luoi",
        "On fight start and every 9 s, weave a 6% max-health ward shield for 5 s.",
        [
            {"id": "eff:Interlocking Sky-Net start", "on": "fight_start",
             "do": [{"shield": {"share": 0.06, "for": 5}}]},
            {"id": "eff:Interlocking Sky-Net pulse", "on": "pulse", "limit": {"cooldown": 9.0},
             "do": [{"shield": {"share": 0.06, "for": 5}}]},
        ],
    ),
    "Fine Shroud": _dao_eff(
        "thien_luoi",
        "+8% all resistances.",
        [{"id": "eff:Fine Shroud", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Gather Silk": _dao_eff(
        "thien_luoi",
        "When your shield is broken, gain +12% evade for 3 s.",
        [{"id": "eff:Gather Silk", "on": "shield_broken",
          "do": [{"mod": {"evade": 12, "for": 3}}]}],
    ),
    "Silk-Knot Evasion": _dao_eff(
        "thien_luoi",
        "While shielded, gain +10% evade; when you evade, gain +15% ward efficiency for 4 s.",
        [
            {"id": "eff:Silk-Knot Evasion ev", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 10}}]},
            {"id": "eff:Silk-Knot Evasion wd", "on": "evaded",
             "do": [{"mod": {"ward_pct": 15, "for": 4}}]},
        ],
    ),
    "Light Step": _dao_eff(
        "thien_luoi",
        "+6% evade.",
        [{"id": "eff:Light Step", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Silk Harvest": _world_eff(
        "thien_luoi",
        "+10% mission income from wild silk and spirit-beast bounties.",
        "missions",
    ),
    "Inescapable Sky-Net": _dao_eff(
        "thien_luoi",
        "When a foe strikes you while Snared, restore 2% max linh lực and gain 1 Wind buff stack (once per 2 s).",
        [{"id": "eff:Inescapable Sky-Net", "on": "was_hit",
          "if": [{"read": "foe.status.snared", "op": ">=", "value": 1}],
          "limit": {"cooldown": 2.0},
          "do": [{"gain_qi": {"share": 0.02}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}}]}],
    ),
    "Thread Anchor": _dao_eff(
        "thien_luoi",
        "+12% timer resistance.",
        [{"id": "eff:Thread Anchor", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Hold the Strands": _dao_eff(
        "thien_luoi",
        "+10% cleanse resistance.",
        [{"id": "eff:Hold the Strands", "on": "always", "do": [{"mod": {"cleanse_resist": 10}}]}],
    ),
    "Heavenly Silk Snare-Ward": _dao_eff(
        "thien_luoi",
        "Whenever your ward absorbs damage, inflict 2 Snared stacks (4 s) and gain 1 Sky Silk stack (cap 5, +4% ward efficiency each).",
        [
            {"id": "eff:Heavenly Silk Snare-Ward proc", "on": "ward_absorbed", "limit": {"cooldown": 1.0},
             "do": [{"status": {"target": "foe", "id": "snared", "stacks": 2, "dur": 4}},
                    {"counter": {"id": "thien_luoi_silk_stk", "add": 1}}]},
            {"id": "eff:Heavenly Silk Snare-Ward mod", "on": "always",
             "scale": {"read": "own.counter.thien_luoi_silk_stk", "per": 1, "cap": 5},
             "do": [{"mod": {"ward_pct": 4}}]},
        ],
        counters=[{"id": "thien_luoi_silk_stk", "cap": 5}],
    ),
    "Ten-Thousand-Knot Binding": _dao_eff(
        "thien_luoi",
        "Foes with 3 or more Snared stacks deal 18% less damage to you and suffer -15% art speed.",
        [{"id": "eff:Ten-Thousand-Knot Binding", "on": "always",
          "if": [{"read": "foe.status.snared", "op": ">=", "value": 3}],
          "do": [{"mod": {"dampen_taken": 18}}]}],
    ),
    "Unbreakable Sky-Net Dome": _dao_eff(
        "thien_luoi",
        "Your cast wards last +35% longer and grant +15% evade while active.",
        [
            {"id": "eff:Unbreakable Sky-Net Dome dur", "on": "always",
             "do": [{"mod": {"cast_ward_dur": 35}}]},
            {"id": "eff:Unbreakable Sky-Net Dome ev", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 15}}]},
        ],
    ),

    # === 225. bich_thuy ===
    "Jade Mirror Parry": _dao_eff(
        "bich_thuy",
        "When you block, gain +15% damage dampening for 2 s and restore 2.5% max linh lực (once per 2 s).",
        [{"id": "eff:Jade Mirror Parry", "on": "blocked", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"dampen_taken": 15, "for": 2}},
                 {"gain_qi": {"share": 0.025}}]}],
    ),
    "Calm Surface": _dao_eff(
        "bich_thuy",
        "+12 block rating.",
        [{"id": "eff:Calm Surface", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Blunt Edge": _dao_eff(
        "bich_thuy",
        "+8% all resistances.",
        [{"id": "eff:Blunt Edge", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Soft-Water Deflection": _dao_eff(
        "bich_thuy",
        "Every time you block or evade, heal 2% of your max health and gain 1 Water buff stack (once per 2.5 s).",
        [
            {"id": "eff:Soft-Water Deflection blk", "on": "blocked", "limit": {"cooldown": 2.5},
             "do": [{"heal": {"share": 0.02}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]},
            {"id": "eff:Soft-Water Deflection ev", "on": "evaded", "limit": {"cooldown": 2.5},
             "do": [{"heal": {"share": 0.02}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]},
        ],
    ),
    "Supple Current": _dao_eff(
        "bich_thuy",
        "+5% evade.",
        [{"id": "eff:Supple Current", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Redirect Force": _dao_eff(
        "bich_thuy",
        "+8% damage dampening.",
        [{"id": "eff:Redirect Force", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Rippling Qi Splash": _dao_eff(
        "bich_thuy",
        "When you block, splash 25% return damage and inflict 1 Drowned stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Rippling Qi Splash", "on": "blocked", "limit": {"cooldown": 1.5},
          "do": [{"return_damage": {"share": 0.25}},
                 {"status": {"target": "foe", "id": "drowned", "stacks": 1, "dur": 3}}]}],
    ),
    "Light Ripple": _dao_eff(
        "bich_thuy",
        "When hit, restore 1.5% max linh lực (once per 2 s).",
        [{"id": "eff:Light Ripple", "on": "was_hit", "limit": {"cooldown": 2.0},
          "do": [{"gain_qi": {"share": 0.015}}]}],
    ),
    "Water Surge": _dao_eff(
        "bich_thuy",
        "+10% ward efficiency.",
        [{"id": "eff:Water Surge", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Clear-Current Cleanse": _dao_eff(
        "bich_thuy",
        "Every 2 blocks, cleanse 1 debuff and gain +10% healing for 4 s.",
        [{"id": "eff:Clear-Current Cleanse", "on": "blocked", "limit": {"every_n": 2},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"mod": {"healing": 10, "for": 4}}]}],
    ),
    "Undercurrent": _dao_eff(
        "bich_thuy",
        "+12% linh lực regeneration.",
        [{"id": "eff:Undercurrent", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Purify Stream": _dao_eff(
        "bich_thuy",
        "+10% healing.",
        [{"id": "eff:Purify Stream", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Still-Sea Guard": _dao_eff(
        "bich_thuy",
        "While above 50% linh lực, gain +12% tick block and +12% all resistances.",
        [{"id": "eff:Still-Sea Guard", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.50}],
          "do": [{"mod": {"tick_block": 12, "resist": 12}}]}],
    ),
    "Deep Water": _dao_eff(
        "bich_thuy",
        "+12% tick block.",
        [{"id": "eff:Deep Water", "on": "always", "do": [{"mod": {"tick_block": 12}}]}],
    ),
    "Still-Water Meditation": _world_eff(
        "bich_thuy",
        "+3% cultivation speed near water.",
        "cultivation",
    ),
    "Jade Mirror Crit-Blunt": _dao_eff(
        "bich_thuy",
        "Incoming critical hits have their crit multiplier capped at 120% and restore 4% of your max linh lực (once per 1.5 s).",
        [
            {"id": "eff:Jade Mirror Crit-Blunt cap", "on": "always",
             "do": [{"mod": {"crit_cap_to": 120}}]},
            {"id": "eff:Jade Mirror Crit-Blunt qi", "on": "was_hit",
             "filter": {"is_crit": True}, "limit": {"cooldown": 1.5},
             "do": [{"gain_qi": {"share": 0.04}}]},
        ],
    ),
    "Flowing Water Counter-Splash": _dao_eff(
        "bich_thuy",
        "Every block or evade splashes a water wave (c_trig 0.40, once per 1 s) and grants 1 Water buff stack.",
        [
            {"id": "eff:Flowing Water Counter-Splash blk", "on": "blocked", "limit": {"cooldown": 1.0},
             "do": [{"free_hit": {"c_trig": 0.40, "element": "water"}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]},
            {"id": "eff:Flowing Water Counter-Splash ev", "on": "evaded", "limit": {"cooldown": 1.0},
             "do": [{"free_hit": {"c_trig": 0.40, "element": "water"}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]},
        ],
    ),
    "Still Jade Sea": _dao_eff(
        "bich_thuy",
        "While above 60% linh lực, gain +20% all resistances and +25 block rating.",
        [{"id": "eff:Still Jade Sea", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.60}],
          "do": [{"mod": {"resist": 20, "block": 25}}]}],
    ),

    # === 226. than_moc ===
    "Iron-Bark Mantle": _dao_eff(
        "than_moc",
        "Whenever you are healed, gain a 3.5% max-health shield for 4 s (once per 3 s).",
        [{"id": "eff:Iron-Bark Mantle", "on": "heal_restored", "limit": {"cooldown": 3.0},
          "do": [{"shield": {"share": 0.035, "for": 4}}]}],
    ),
    "Tough Bark": _dao_eff(
        "than_moc",
        "+10% damage dampening while shielded.",
        [{"id": "eff:Tough Bark", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
          "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Dense Sap": _dao_eff(
        "than_moc",
        "+10% ward efficiency.",
        [{"id": "eff:Dense Sap", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Living-Sap Pulse": _dao_eff(
        "than_moc",
        "Every 4 s, heal 3% of your max health and gain 1 Wood buff stack.",
        [{"id": "eff:Living-Sap Pulse", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"heal": {"share": 0.03}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 1}}]}],
    ),
    "Warm Sap": _dao_eff(
        "than_moc",
        "+14% health regeneration.",
        [{"id": "eff:Warm Sap", "on": "always", "do": [{"mod": {"hregen_inc": 14}}]}],
    ),
    "Nurture Sprout": _world_eff(
        "than_moc",
        "+10% herb growth in your herb field.",
        "herb_field",
    ),
    "Ancient-Trunk Hold": _dao_eff(
        "than_moc",
        "Your shields decay 35% slower and grant +10% all resistances while active.",
        [
            {"id": "eff:Ancient-Trunk Hold shd", "on": "always",
             "do": [{"mod": {"shield_hold": 35}}]},
            {"id": "eff:Ancient-Trunk Hold res", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
             "do": [{"mod": {"resist": 10}}]},
        ],
    ),
    "Steady Trunk": _dao_eff(
        "than_moc",
        "+8% all resistances.",
        [{"id": "eff:Steady Trunk", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Root Grip": _dao_eff(
        "than_moc",
        "You cannot be knocked back.",
        [{"id": "eff:Root Grip", "on": "always", "do": [{"mod": {"unmoved": True}}]}],
    ),
    "Canopy Dew Conversion": _dao_eff(
        "than_moc",
        "Whenever your healing overflows max health, gain a 4% max-health shield for 4 s (once per 3 s).",
        [{"id": "eff:Canopy Dew Conversion", "on": "heal_overflow", "limit": {"cooldown": 3.0},
          "do": [{"shield": {"share": 0.04, "for": 4}}]}],
    ),
    "Morning Dew": _dao_eff(
        "than_moc",
        "+12% healing.",
        [{"id": "eff:Morning Dew", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Root Draw": _dao_eff(
        "than_moc",
        "+12% healing taken.",
        [{"id": "eff:Root Draw", "on": "always", "do": [{"mod": {"heal_taken": 12}}]}],
    ),
    "Withered Tree Meets Spring": _dao_eff(
        "than_moc",
        "Every 5 s, cleanse 1 debuff; if a debuff was cleansed, heal 3% of your max health.",
        [
            {"id": "eff:Withered Tree Meets Spring cln", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
            {"id": "eff:Withered Tree Meets Spring hl", "on": "cleansed", "limit": {"cooldown": 5.0},
             "do": [{"heal": {"share": 0.03}}]},
        ],
    ),
    "Tender Leaf": _dao_eff(
        "than_moc",
        "+10% status resistance.",
        [{"id": "eff:Tender Leaf", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Wood Vitality": _dao_eff(
        "than_moc",
        "+10% health regeneration while shielded.",
        [{"id": "eff:Wood Vitality", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
          "do": [{"mod": {"hregen_inc": 10}}]}],
    ),
    "World-Tree Iron-Bark Mantle": _dao_eff(
        "than_moc",
        "Every time you heal, gain a 4% max-health bark shield for 4 s and 1 Wood buff stack (once per 2 s).",
        [{"id": "eff:World-Tree Iron-Bark Mantle", "on": "heal_restored", "limit": {"cooldown": 2.0},
          "do": [{"shield": {"share": 0.04, "for": 4}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 1}}]}],
    ),
    "Evergreen Sap Overflow": _dao_eff(
        "than_moc",
        "Gain +25% healing; overhealing grants a 6% max-health bark shield for 5 s (once per 2.5 s).",
        [
            {"id": "eff:Evergreen Sap Overflow mod", "on": "always",
             "do": [{"mod": {"healing": 25}}]},
            {"id": "eff:Evergreen Sap Overflow ovf", "on": "heal_overflow", "limit": {"cooldown": 2.5},
             "do": [{"shield": {"share": 0.06, "for": 5}}]},
        ],
    ),
    "Rooted Millennium Heartwood": _dao_eff(
        "than_moc",
        "Once per fight, refuse down, restore 25% max health, and gain an 18% max-health bark shield for 6 s.",
        [{"id": "eff:Rooted Millennium Heartwood", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"heal_share": 0.25}},
                 {"shield": {"share": 0.18, "for": 6}}]}],
    ),

    # === 227. ren ===
    "Hundredfold Temper": _dao_eff(
        "ren",
        "Each hit you land adds 1 Temper stack (cap 8); each stack grants +1.5% attack and +1.5 block rating.",
        [
            {"id": "eff:Hundredfold Temper proc", "on": "hit_landed",
             "do": [{"counter": {"id": "ren_temper_stk", "add": 1}}]},
            {"id": "eff:Hundredfold Temper mod", "on": "always",
             "scale": {"read": "own.counter.ren_temper_stk", "per": 1, "cap": 8},
             "do": [{"mod": {"dmg_more": 1.5, "block": 1.5}}]},
        ],
        counters=[{"id": "ren_temper_stk", "cap": 8}],
    ),
    "Hammer Blow": _dao_eff(
        "ren",
        "+8% attack.",
        [{"id": "eff:Hammer Blow", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Dense Steel": _dao_eff(
        "ren",
        "+10 block rating.",
        [{"id": "eff:Dense Steel", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Furnace-Heated Edge": _dao_eff(
        "ren",
        "Every 4 hits, gain 1 Fire buff stack and +15% critical damage for 4 s.",
        [{"id": "eff:Furnace-Heated Edge", "on": "hit_landed", "limit": {"every_n": 4},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 1}},
                 {"mod": {"crit_mult": 15, "for": 4}}]}],
    ),
    "Glowing Coals": _dao_eff(
        "ren",
        "+12% critical damage.",
        [{"id": "eff:Glowing Coals", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Smelting Flame": _dao_eff(
        "ren",
        "+10% Fire damage.",
        [{"id": "eff:Smelting Flame", "on": "always",
          "do": [{"mod": {"dmg_more": 10, "element": "fire"}}]}],
    ),
    "Anvil-Guard Counter": _dao_eff(
        "ren",
        "When you block, inflict 1 Sundered stack for 4 s and trigger a heavy hammer counter (c_trig 0.40, once per 1.5 s).",
        [{"id": "eff:Anvil-Guard Counter", "on": "blocked", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}},
                 {"free_hit": {"c_trig": 0.40, "tags": ["arms"]}}]}],
    ),
    "Anvil Face": _dao_eff(
        "ren",
        "+8% damage dampening.",
        [{"id": "eff:Anvil Face", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Mallet Weight": _dao_eff(
        "ren",
        "Your crits inflict 1 Sundered stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Mallet Weight", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 3}}]}],
    ),
    "Master Smith Resonance": _dao_eff(
        "ren",
        "Your strikes gain +14% pierce and +12% armor penetration while you hold 4 or more Temper stacks.",
        [{"id": "eff:Master Smith Resonance", "on": "always",
          "if": [{"read": "own.counter.ren_temper_stk", "op": ">=", "value": 4}],
          "do": [{"mod": {"pierce": 14, "pen": 12}}]}],
    ),
    "Forge Secret": _world_eff(
        "ren",
        "+12% artifact refining success.",
        "refining",
    ),
    "Fine Quench": _world_eff(
        "ren",
        "+8% chance to refine a higher-grade artifact.",
        "refining",
    ),
    "Quenched-Edge Strike": _dao_eff(
        "ren",
        "When you block, your hits are guaranteed critical strikes for 2 s (once per 5 s).",
        [{"id": "eff:Quenched-Edge Strike", "on": "blocked", "limit": {"cooldown": 5.0},
          "do": [{"mod": {"sure_crit": True, "for": 2}}]}],
    ),
    "Razor Temper": _dao_eff(
        "ren",
        "+10% armor penetration.",
        [{"id": "eff:Razor Temper", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Catch the Spark": _dao_eff(
        "ren",
        "+4% critical chance.",
        [{"id": "eff:Catch the Spark", "on": "always", "do": [{"mod": {"crit": 4}}]}],
    ),
    "Hundredfold Tempered Edge": _dao_eff(
        "ren",
        "Each hit or block adds 1 Forging stack (cap 10); each stack grants +2% attack and +2 block rating.",
        [
            {"id": "eff:Hundredfold Tempered Edge hit", "on": "hit_landed",
             "do": [{"counter": {"id": "ren_forge_stk", "add": 1}}]},
            {"id": "eff:Hundredfold Tempered Edge blk", "on": "blocked",
             "do": [{"counter": {"id": "ren_forge_stk", "add": 1}}]},
            {"id": "eff:Hundredfold Tempered Edge mod", "on": "always",
             "scale": {"read": "own.counter.ren_forge_stk", "per": 1, "cap": 10},
             "do": [{"mod": {"dmg_more": 2, "block": 2}}]},
        ],
        counters=[{"id": "ren_forge_stk", "cap": 10}],
    ),
    "Quenched Anvil Sever": _dao_eff(
        "ren",
        "While at 10 Forging stacks, your critical hits inflict 2 Sundered stacks (4 s) and deal +25% critical damage.",
        [
            {"id": "eff:Quenched Anvil Sever crit", "on": "crit",
             "if": [{"read": "own.counter.ren_forge_stk", "op": ">=", "value": 10}],
             "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 2, "dur": 4}}]},
            {"id": "eff:Quenched Anvil Sever mod", "on": "always",
             "if": [{"read": "own.counter.ren_forge_stk", "op": ">=", "value": 10}],
             "do": [{"mod": {"crit_mult": 25}}]},
        ],
    ),
    "Grandmaster Furnace Heart": _dao_eff(
        "ren",
        "Deal +18% Fire damage, gain +12% critical damage, and gain +10% artifact refining grade chance.",
        [{"id": "eff:Grandmaster Furnace Heart", "on": "always",
          "do": [{"mod": {"dmg_more": 18, "element": "fire"}},
                 {"mod": {"crit_mult": 12}}]}],
    ),

    # === 228. bep_cook ===
    "Simmering Cauldron Warmth": _dao_eff(
        "bep_cook",
        "Every 4 s, heal 3% of your max health and gain 1 Fire buff stack.",
        [{"id": "eff:Simmering Cauldron Warmth", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"heal": {"share": 0.03}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 1}}]}],
    ),
    "Warm Hearth": _dao_eff(
        "bep_cook",
        "+14% health regeneration.",
        [{"id": "eff:Warm Hearth", "on": "always", "do": [{"mod": {"hregen_inc": 14}}]}],
    ),
    "Seal the Steam": _dao_eff(
        "bep_cook",
        "+12% buff stack duration.",
        [{"id": "eff:Seal the Steam", "on": "always", "do": [{"mod": {"stack_dur": 12}}]}],
    ),
    "Spirit-Broth Nourishment": _dao_eff(
        "bep_cook",
        "Whenever you burn a pill or heal, gain +12% healing taken and a 4% max-health shield for 4 s (once per 4 s).",
        [
            {"id": "eff:Spirit-Broth Nourishment pill", "on": "pill_burned", "limit": {"cooldown": 4.0},
             "do": [{"mod": {"heal_taken": 12, "for": 4}},
                    {"shield": {"share": 0.04, "for": 4}}]},
            {"id": "eff:Spirit-Broth Nourishment heal", "on": "heal_restored", "limit": {"cooldown": 4.0},
             "do": [{"mod": {"heal_taken": 12, "for": 4}},
                    {"shield": {"share": 0.04, "for": 4}}]},
        ],
    ),
    "Rich Stock": _dao_eff(
        "bep_cook",
        "+12% healing.",
        [{"id": "eff:Rich Stock", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Warm Stomach": _dao_eff(
        "bep_cook",
        "+12% healing taken.",
        [{"id": "eff:Warm Stomach", "on": "always", "do": [{"mod": {"heal_taken": 12}}]}],
    ),
    "Jade-Elixir Sip": _dao_eff(
        "bep_cook",
        "Whenever you gain a buff stack, restore 1.5% max linh lực (once per 1.5 s).",
        [{"id": "eff:Jade-Elixir Sip", "on": "buff_gained", "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"share": 0.015}}]}],
    ),
    "Lingering Flavor": _dao_eff(
        "bep_cook",
        "+10% buff stack duration.",
        [{"id": "eff:Lingering Flavor", "on": "always", "do": [{"mod": {"stack_dur": 10}}]}],
    ),
    "Clear-Mind Tea": _dao_eff(
        "bep_cook",
        "+10% linh lực regeneration.",
        [{"id": "eff:Clear-Mind Tea", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Five-Flavor Harmony": _dao_eff(
        "bep_cook",
        "While you hold 2 or more buff stacks, gain +12% all resistances and +10% damage dampening.",
        [{"id": "eff:Five-Flavor Harmony", "on": "always",
          "if": [{"read": "own.buff_elements", "op": ">=", "value": 2}],
          "do": [{"mod": {"resist": 12, "dampen_taken": 10}}]}],
    ),
    "Skilled Hearth": _world_eff(
        "bep_cook",
        "+10% cooking and alchemy success.",
        "cooking",
    ),
    "Refined Essence": _world_eff(
        "bep_cook",
        "+8% chance of higher-quality pills and dishes.",
        "alchemy",
    ),
    "Nourishing Banquet Cleanse": _dao_eff(
        "bep_cook",
        "On fight start, gain +20% health regeneration for the fight and cleanse 1 debuff every 6 s.",
        [
            {"id": "eff:Nourishing Banquet Cleanse start", "on": "fight_start",
             "do": [{"mod": {"hregen_inc": 20}}]},
            {"id": "eff:Nourishing Banquet Cleanse pulse", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
        ],
    ),
    "Clear the Palate": _dao_eff(
        "bep_cook",
        "+10% status resistance.",
        [{"id": "eff:Clear the Palate", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Detoxifying Broth": _world_eff(
        "bep_cook",
        "+12% pill poison resistance.",
        "alchemy",
    ),
    "Simmering Cauldron Sustenance": _dao_eff(
        "bep_cook",
        "Every 3 s, heal 3% of your max health and extend your buff stack durations by +20%.",
        [
            {"id": "eff:Simmering Cauldron Sustenance mod", "on": "always",
             "do": [{"mod": {"stack_dur": 20}}]},
            {"id": "eff:Simmering Cauldron Sustenance pulse", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"heal": {"share": 0.03}}]},
        ],
    ),
    "Immortal Banquet Elixir": _dao_eff(
        "bep_cook",
        "Burning a pill grants +12% damage dampening and +20% healing taken for 5 s, plus doubles its healing burst.",
        [
            {"id": "eff:Immortal Banquet Elixir mod", "on": "always",
             "do": [{"mod": {"pill_double": True}}]},
            {"id": "eff:Immortal Banquet Elixir pill", "on": "pill_burned",
             "do": [{"mod": {"dampen_taken": 12, "heal_taken": 20, "for": 5}}]},
        ],
    ),
    "Nine-Tripod Spirit Feast": _dao_eff(
        "bep_cook",
        "On fight start, gain +35% health regeneration and cleanse 1 debuff every 5 s.",
        [
            {"id": "eff:Nine-Tripod Spirit Feast start", "on": "fight_start",
             "do": [{"mod": {"hregen_inc": 35}}]},
            {"id": "eff:Nine-Tripod Spirit Feast pulse", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
        ],
    ),

    # === 229. phien_thuyen ===
    "Steady-Helm Balance": _dao_eff(
        "phien_thuyen",
        "You cannot be knocked back and gain +12% status resistance and +12% timer resistance.",
        [{"id": "eff:Steady-Helm Balance", "on": "always",
          "do": [{"mod": {"unmoved": True, "status_resist": 12, "timer_resist": 12}}]}],
    ),
    "Hold the Tiller": _dao_eff(
        "phien_thuyen",
        "+10% status resistance.",
        [{"id": "eff:Hold the Tiller", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Steady Bow": _dao_eff(
        "phien_thuyen",
        "+10% timer resistance.",
        [{"id": "eff:Steady Bow", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Wind-Sail Surge": _dao_eff(
        "phien_thuyen",
        "When you evade, gain +12% art speed for 3 s and 1 Wind buff stack (once per 2 s).",
        [{"id": "eff:Wind-Sail Surge", "on": "evaded", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"art_speed": 12, "for": 3}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}}]}],
    ),
    "Tailwind": _dao_eff(
        "phien_thuyen",
        "+6% evade.",
        [{"id": "eff:Tailwind", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Trimmed Sail": _dao_eff(
        "phien_thuyen",
        "+8% art speed.",
        [{"id": "eff:Trimmed Sail", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Hull-Ward Barrier": _dao_eff(
        "phien_thuyen",
        "On fight start and every 10 s, raise a 6% max-health ward shield for 5 s.",
        [
            {"id": "eff:Hull-Ward Barrier start", "on": "fight_start",
             "do": [{"shield": {"share": 0.06, "for": 5}}]},
            {"id": "eff:Hull-Ward Barrier pulse", "on": "pulse", "limit": {"cooldown": 10.0},
             "do": [{"shield": {"share": 0.06, "for": 5}}]},
        ],
    ),
    "Spirit Timber": _dao_eff(
        "phien_thuyen",
        "+10% ward efficiency.",
        [{"id": "eff:Spirit Timber", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Copper Sheathing": _dao_eff(
        "phien_thuyen",
        "+8% damage dampening while shielded.",
        [{"id": "eff:Copper Sheathing", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
          "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Gale-Swift Disengage": _dao_eff(
        "phien_thuyen",
        "Gain +15% escape chance and +10% evade for the first 6 s of combat.",
        [
            {"id": "eff:Gale-Swift Disengage esc", "on": "always",
             "do": [{"mod": {"escape": 15}}]},
            {"id": "eff:Gale-Swift Disengage open", "on": "fight_start",
             "do": [{"mod": {"evade": 10, "for": 6}}]},
        ],
    ),
    "Swift Oar": _world_eff(
        "phien_thuyen",
        "+15% world travel speed.",
        "travel",
    ),
    "Slip the Reef": _dao_eff(
        "phien_thuyen",
        "+12% escape chance.",
        [{"id": "eff:Slip the Reef", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Tidal-Surge Replenish": _dao_eff(
        "phien_thuyen",
        "Every 4 s, gain 1 Water buff stack and restore 2% max linh lực.",
        [{"id": "eff:Tidal-Surge Replenish", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}},
                 {"gain_qi": {"share": 0.02}}]}],
    ),
    "Rising Swell": _dao_eff(
        "phien_thuyen",
        "+10% cast ward duration.",
        [{"id": "eff:Rising Swell", "on": "always", "do": [{"mod": {"cast_ward_dur": 10}}]}],
    ),
    "Sea Breeze": _dao_eff(
        "phien_thuyen",
        "+8% all resistances.",
        [{"id": "eff:Sea Breeze", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Unshaken Helm of the Spirit Ark": _dao_eff(
        "phien_thuyen",
        "You cannot be knocked back; gain +20% status resistance and +15% timer resistance.",
        [{"id": "eff:Unshaken Helm of the Spirit Ark", "on": "always",
          "do": [{"mod": {"unmoved": True, "status_resist": 20, "timer_resist": 15}}]}],
    ),
    "Gale-Winged Spirit Sail": _dao_eff(
        "phien_thuyen",
        "When you evade, gain 1 Wind buff stack and +15% art speed for 4 s (once per 2 s).",
        [{"id": "eff:Gale-Winged Spirit Sail", "on": "evaded", "limit": {"cooldown": 2.0},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}},
                 {"mod": {"art_speed": 15, "for": 4}}]}],
    ),
    "Aegis-Hull Vessel Ward": _dao_eff(
        "phien_thuyen",
        "Your cast wards gain +25% efficiency and +25% duration; while shielded, gain +12% evade.",
        [
            {"id": "eff:Aegis-Hull Vessel Ward wd", "on": "always",
             "do": [{"mod": {"ward_pct": 25, "cast_ward_dur": 25}}]},
            {"id": "eff:Aegis-Hull Vessel Ward ev", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 12}}]},
        ],
    ),

    # === 230. chi_paper ===
    "Folded Paper Decoy": _dao_eff(
        "chi_paper",
        "On fight start and every 9 s, summon a paper decoy (8% max health) for 6 s to absorb incoming hits.",
        [
            {"id": "eff:Folded Paper Decoy start", "on": "fight_start",
             "do": [{"decoy": {"hp_share": 0.08, "for": 6}}]},
            {"id": "eff:Folded Paper Decoy pulse", "on": "pulse", "limit": {"cooldown": 9.0},
             "do": [{"decoy": {"hp_share": 0.08, "for": 6}}]},
        ],
    ),
    "Light Paper": _dao_eff(
        "chi_paper",
        "+6% evade.",
        [{"id": "eff:Light Paper", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Neat Fold": _dao_eff(
        "chi_paper",
        "When your decoy is struck, gain +10% evade for 3 s.",
        [{"id": "eff:Neat Fold", "on": "decoy_struck",
          "do": [{"mod": {"evade": 10, "for": 3}}]}],
    ),
    "Igniting Paper Ash": _dao_eff(
        "chi_paper",
        "When your decoy is struck, inflict 1 Ghost Fire stack on the attacker for 4 s and deal 20% return damage.",
        [{"id": "eff:Igniting Paper Ash", "on": "decoy_struck",
          "do": [{"status": {"target": "foe", "id": "ghost_fire", "stacks": 1, "dur": 4}},
                 {"return_damage": {"share": 0.20}}]}],
    ),
    "Glowing Ember": _dao_eff(
        "chi_paper",
        "+10% Fire damage.",
        [{"id": "eff:Glowing Ember", "on": "always",
          "do": [{"mod": {"dmg_more": 10, "element": "fire"}}]}],
    ),
    "Flash Flare": _dao_eff(
        "chi_paper",
        "Your crits inflict 1 Ghost Fire stack for 3 s (once per 2 s).",
        [{"id": "eff:Flash Flare", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "ghost_fire", "stacks": 1, "dur": 3}}]}],
    ),
    "Talisman-Paper Surge": _dao_eff(
        "chi_paper",
        "Talisman arts cast +18% faster; when you fire an art, gain +10% ward efficiency for 4 s.",
        [
            {"id": "eff:Talisman-Paper Surge spd", "on": "always",
             "do": [{"mod": {"talisman_fast": 18}}]},
            {"id": "eff:Talisman-Paper Surge art", "on": "art_fired",
             "do": [{"mod": {"ward_pct": 10, "for": 4}}]},
        ],
    ),
    "Talisman Craft": _world_eff(
        "chi_paper",
        "+12% talisman crafting success.",
        "talisman_craft",
    ),
    "Preserve Talisman": _world_eff(
        "chi_paper",
        "+10% talisman preservation chance.",
        "talisman_craft",
    ),
    "Nimble-Fold Replenish": _dao_eff(
        "chi_paper",
        "When your decoy is struck, restore 3% max linh lực and gain +10% art speed for 3 s.",
        [{"id": "eff:Nimble-Fold Replenish", "on": "decoy_struck",
          "do": [{"gain_qi": {"share": 0.03}},
                 {"mod": {"art_speed": 10, "for": 3}}]}],
    ),
    "Quick Hand": _dao_eff(
        "chi_paper",
        "+8% art speed.",
        [{"id": "eff:Quick Hand", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Ink Economy": _world_eff(
        "chi_paper",
        "+10% talisman ink efficiency.",
        "talisman_craft",
    ),
    "Layered Paper Mirage": _dao_eff(
        "chi_paper",
        "Every 3 arts you fire, summon a 6% max-health paper decoy for 5 s.",
        [{"id": "eff:Layered Paper Mirage", "on": "art_fired", "limit": {"every_n": 3},
          "do": [{"decoy": {"hp_share": 0.06, "for": 5}}]}],
    ),
    "Sharp Focus": _dao_eff(
        "chi_paper",
        "+8% soul resistance.",
        [{"id": "eff:Sharp Focus", "on": "always", "do": [{"mod": {"soul_res": 8}}]}],
    ),
    "Misdirection": _dao_eff(
        "chi_paper",
        "+4% critical chance.",
        [{"id": "eff:Misdirection", "on": "always", "do": [{"mod": {"crit": 4}}]}],
    ),
    "Ten-Thousand Folded Paper Soldiers": _dao_eff(
        "chi_paper",
        "On fight start and every 8 s, fold a 10% max-health paper decoy for 6 s; gain +10% evade while a decoy is struck.",
        [
            {"id": "eff:Ten-Thousand Folded Paper Soldiers start", "on": "fight_start",
             "do": [{"decoy": {"hp_share": 0.10, "for": 6}}]},
            {"id": "eff:Ten-Thousand Folded Paper Soldiers pulse", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"decoy": {"hp_share": 0.10, "for": 6}}]},
            {"id": "eff:Ten-Thousand Folded Paper Soldiers ev", "on": "decoy_struck",
             "do": [{"mod": {"evade": 10, "for": 4}}]},
        ],
    ),
    "Ash-and-Flame Paper Ignition": _dao_eff(
        "chi_paper",
        "Whenever your decoy is struck, inflict 2 Ghost Fire stacks (4 s) and unleash a fiery counter spark (c_trig 0.40, once per 1 s).",
        [{"id": "eff:Ash-and-Flame Paper Ignition", "on": "decoy_struck", "limit": {"cooldown": 1.0},
          "do": [{"status": {"target": "foe", "id": "ghost_fire", "stacks": 2, "dur": 4}},
                 {"free_hit": {"c_trig": 0.40, "element": "fire"}}]}],
    ),
    "Spirit-Inked Paper Substitution": _dao_eff(
        "chi_paper",
        "When you drop below 40% health, immediately fold a 14% max-health decoy for 5 s and gain +20% evade for 4 s (once per 14 s).",
        [{"id": "eff:Spirit-Inked Paper Substitution", "on": "was_hit",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.40}],
          "limit": {"cooldown": 14.0},
          "do": [{"decoy": {"hp_share": 0.14, "for": 5}},
                 {"mod": {"evade": 20, "for": 4}}]}],
    ),
}

L10N_VI_DAO: dict[str, dict[str, str]] = {
    "vo_giap": {
        "name": "Huyền Giáp Đạo",
        "title": "Huyền Quy Trấn Giáp",
        "gloss": "Đạo của Trọng Giáp Huyền Quy",
        "summary": "Khôi giáp khớp nối nặng nề làm dịu đòn bộc phát và phản kích kẻ địch bằng gai thép hộ thân.",
    },
    "thien_luoi": {
        "name": "Thiên La Đạo",
        "title": "Thiên La Địa Võng",
        "gloss": "Đạo của Lưới Trời",
        "summary": "Hộ tráo tơ lụa đan xen trói buộc và làm chậm kẻ địch mỗi khi chúng đánh vào màn chắn.",
    },
    "bich_thuy": {
        "name": "Bích Thủy Đạo",
        "title": "Bích Thủy Minh Kính",
        "gloss": "Đạo của Nước Kính Bích Ngọc",
        "summary": "Chiêu đỡ nhu hòa làm cùn bạo kích đối phương và hất ngược linh lực về phía kẻ công kích.",
    },
    "than_moc": {
        "name": "Thần Mộc Đạo",
        "title": "Thần Mộc Bất Lão",
        "gloss": "Đạo của Vỏ Thần Mộc",
        "summary": "Lớp hộ thuẫn vỏ sắt liên tục tái sinh qua từng nhịp hồi phục và sinh khí mộc mạch.",
    },
    "ren": {
        "name": "Chú Kiếm Đạo",
        "title": "Bách Luyện Thành Cương",
        "gloss": "Đạo của Bách Luyện Chú Khí",
        "summary": "Nhịp búa tôi luyện tích lũy đồng thời công kích lẫn đỡ gạt, nâng tầm tinh luyện pháp bảo.",
    },
    "bep_cook": {
        "name": "Thực Đạo",
        "title": "Linh Trù Dưỡng Chân",
        "gloss": "Đạo của Linh Trù",
        "summary": "Ngọn lửa văn hỏa âm ỉ kéo dài tầng tăng cường, nuôi dưỡng sinh lực và khuếch đại linh dược.",
    },
    "phien_thuyen": {
        "name": "Châu Phiệt Đạo",
        "title": "Ngự Phong Độ Hải",
        "gloss": "Đạo của Linh Thuyền",
        "summary": "Bàn lái vững chãi, tốc độ du hành vượt sóng và buồm gió hộ tráo giữa biển trời biến động.",
    },
    "chi_paper": {
        "name": "Chỉ Giản Đạo",
        "title": "Tiễn Chỉ Thành Binh",
        "gloss": "Đạo của Hình Nhân Giấy",
        "summary": "Hình nhân giấy gấp thế thân hứng đòn và bùng cháy quỷ hỏa thiêu đốt kẻ địch khi bị phá vỡ.",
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
    # vo_giap
    "Xuanwu Plate Brace": {"name": "Huyền Giáp Hộ Thân", "summary": "Khi chịu đòn, giảm 14% sát thương nhận vào trong 3 giây (tối đa mỗi 5 giây)."},
    "Thick Lamellar": {"name": "Giáp Dày", "summary": "Giảm 10% sát thương nhận vào."},
    "Padded Lining": {"name": "Đệm Bông", "summary": "Tăng 8% mọi kháng tính."},
    "Barbed Plate Reprisal": {"name": "Bách Thích Phản Giáp", "summary": "Khi chịu đòn, phản lại 25% sát thương và gây 1 tầng Xuất Huyết trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Iron Thorn": {"name": "Mũi Gai Sắt", "summary": "Khi đỡ gạt thành công, phản lại 15% sát thương (tối đa mỗi 1 giây)."},
    "Forged Barb": {"name": "Rèn Gai", "summary": "Tăng 8% sát thương."},
    "Articulated Joint Parry": {"name": "Khớp Giáp Đỡ Đòn", "summary": "Mỗi khi đỡ gạt thành công, nhận hộ thuẫn bằng 4% sinh lực tối đa trong 4 giây (tối đa mỗi 3 giây)."},
    "Joint Lock": {"name": "Khóa Khớp", "summary": "Tăng 12 điểm đỡ gạt."},
    "Plate Maintenance": {"name": "Bảo Dưỡng Giáp", "summary": "Tăng 10% phòng ngự pháp bảo trong các chuyến hành trình."},
    "Xuanwu Shell Dome": {"name": "Huyền Quy Tráo Ảnh", "summary": "Đầu trận và mỗi 10 giây, nhận hộ thuẫn bằng 7% sinh lực tối đa trong 5 giây và 1 tầng Thổ."},
    "Hardened Shell": {"name": "Vỏ Cứng", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Still Plate": {"name": "Tĩnh Giáp", "summary": "Giảm 10% sát thương theo nhịp nhận vào."},
    "Mountain Plate Stance": {"name": "Sơn Nhạc Bất Di", "summary": "Không thể bị đẩy lùi; tăng 12% kháng trạng thái và 8% lượng hồi phục nhận vào."},
    "Iron Anchor": {"name": "Trụ Đứng", "summary": "Tăng 10% kháng trạng thái."},
    "Plate Pulse": {"name": "Hộ Mạch", "summary": "Tăng 10% lượng hồi phục nhận vào."},
    "Ironclad Xuanwu Bastion": {"name": "Huyền Giáp Trấn Hư", "summary": "Khi đang có hộ thuẫn, một đòn đánh không thể gây quá 16% sinh lực tối đa và giảm 12% sát thương nhận vào."},
    "Hundred-Thorn Plate Counter": {"name": "Bách Thích Trọng Giáp", "summary": "Khi chịu đòn hoặc đỡ gạt, phản lại 35% sát thương và tung đòn phản kích gai thép (tối đa mỗi 1,2 giây)."},
    "Immovable Xuanwu Mountain": {"name": "Huyền Quy Sơn Nhạc", "summary": "Khi sinh lực dưới 60%, tăng 20% mọi kháng tính, 20 điểm đỡ gạt và miễn nhiễm đẩy lùi."},
    # thien_luoi
    "Silk-Ward Entangle": {"name": "Thiên Tơ Triền Địch", "summary": "Khi hộ tráo hấp thụ sát thương, gây 1 tầng Trói Buộc lên kẻ địch trong 4 giây (tối đa mỗi 1 giây)."},
    "Tenacious Strand": {"name": "Sợi Bền", "summary": "Tăng 12% thời gian duy trì hộ tráo."},
    "Web Weaving": {"name": "Đan Lưới", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Seven-Pace Snare Mesh": {"name": "Võng Khóa Thất Bộ", "summary": "Khi chịu đòn, gây 1 tầng Trì Trệ trong 3 giây (tối đa mỗi 2 giây) và giảm 8% sát thương từ kẻ đang bị Trói Buộc."},
    "Cross-Thread": {"name": "Dây Chằng", "summary": "Tăng 12% thời gian duy trì trạng thái."},
    "Taut Net": {"name": "Căng Lưới", "summary": "Giảm 8% sát thương nhận vào."},
    "Interlocking Sky-Net": {"name": "Liên Hoàn Thiên Võng", "summary": "Đầu trận và mỗi 9 giây, đan hộ thuẫn bằng 6% sinh lực tối đa trong 5 giây."},
    "Fine Shroud": {"name": "Tráo Mỏng", "summary": "Tăng 8% mọi kháng tính."},
    "Gather Silk": {"name": "Gom Tơ", "summary": "Khi hộ thuẫn bị phá vỡ, tăng 12% né tránh trong 3 giây."},
    "Silk-Knot Evasion": {"name": "Thu Văn Tịch Ảnh", "summary": "Khi đang có hộ thuẫn, tăng 10% né tránh; khi né tránh, tăng 15% hiệu quả hộ tráo trong 4 giây."},
    "Light Step": {"name": "Nhẹ Bước", "summary": "Tăng 6% né tránh."},
    "Silk Harvest": {"name": "Thu Hoạch Tơ", "summary": "Tăng 10% thu nhập nhiệm vụ từ tơ tằm hoang dã và linh thú."},
    "Inescapable Sky-Net": {"name": "Thiên La Bất Thoát", "summary": "Khi kẻ đang bị Trói Buộc đánh trúng ngươi, hồi 2% linh lực tối đa và nhận 1 tầng Phong (tối đa mỗi 2 giây)."},
    "Thread Anchor": {"name": "Neo Thời Gian", "summary": "Tăng 12% kháng khống chế thời gian."},
    "Hold the Strands": {"name": "Giữ Khí", "summary": "Tăng 10% kháng tước tầng."},
    "Heavenly Silk Snare-Ward": {"name": "Thiên La Tơ Trói Hồn", "summary": "Khi hộ tráo hấp thụ sát thương, gây 2 tầng Trói Buộc (4 giây) và nhận 1 tầng Thiên Tơ (tối đa 5, mỗi tầng +4% hiệu quả hộ tráo)."},
    "Ten-Thousand-Knot Binding": {"name": "Vạn Kết Thiên Võng", "summary": "Kẻ địch có từ 3 tầng Trói Buộc trở lên gây ít hơn 18% sát thương và giảm 15% tốc độ thi triển."},
    "Unbreakable Sky-Net Dome": {"name": "Thiên La Bất Phá Tráo", "summary": "Hộ tráo thi triển duy trì lâu hơn 35% và tăng 15% né tránh khi còn hiệu lực."},
    # bich_thuy
    "Jade Mirror Parry": {"name": "Bích Kính Triệt Bạo", "summary": "Khi đỡ gạt thành công, giảm 15% sát thương nhận vào trong 2 giây và hồi 2,5% linh lực tối đa (tối đa mỗi 2 giây)."},
    "Calm Surface": {"name": "Mặt Nước Tĩnh", "summary": "Tăng 12 điểm đỡ gạt."},
    "Blunt Edge": {"name": "Phản Bạo", "summary": "Tăng 8% mọi kháng tính."},
    "Soft-Water Deflection": {"name": "Nhu Thủy Hóa Kình", "summary": "Mỗi khi đỡ gạt hoặc né tránh, hồi 2% sinh lực tối đa và nhận 1 tầng Thủy (tối đa mỗi 2,5 giây)."},
    "Supple Current": {"name": "Nước Mềm", "summary": "Tăng 5% né tránh."},
    "Redirect Force": {"name": "Dẫn Lực", "summary": "Giảm 8% sát thương nhận vào."},
    "Rippling Qi Splash": {"name": "Hồi Lan Phản Tiêu", "summary": "Khi đỡ gạt thành công, hất ngược 25% sát thương và gây 1 tầng Chết Đuối trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Light Ripple": {"name": "Sóng Nhỏ", "summary": "Khi chịu đòn, hồi 1,5% linh lực tối đa (tối đa mỗi 2 giây)."},
    "Water Surge": {"name": "Thủy Kình", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Clear-Current Cleanse": {"name": "Thanh Lưu Tẩy Trần", "summary": "Mỗi 2 lần đỡ gạt, thanh tẩy 1 trạng thái bất lợi và tăng 10% hiệu quả hồi phục trong 4 giây."},
    "Undercurrent": {"name": "Mạch Nước Ngầm", "summary": "Tăng 12% tốc độ hồi linh lực."},
    "Purify Stream": {"name": "Lọc Độc", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Still-Sea Guard": {"name": "Tĩnh Hải Ngưng Ba", "summary": "Khi linh lực trên 50%, giảm 12% sát thương theo nhịp và tăng 12% mọi kháng tính."},
    "Deep Water": {"name": "Nước Sâu", "summary": "Giảm 12% sát thương theo nhịp nhận vào."},
    "Still-Water Meditation": {"name": "Tịnh Thủy Dưỡng Tâm", "summary": "Tăng 3% tốc độ tu luyện khi ở gần nguồn nước."},
    "Jade Mirror Crit-Blunt": {"name": "Bích Thủy Minh Kính Ấn", "summary": "Đòn bạo kích nhận vào bị giới hạn hệ số bạo kích ở mức 120% và hồi 4% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Flowing Water Counter-Splash": {"name": "Bích Lan Phản Chiếu", "summary": "Mỗi khi đỡ gạt hoặc né tránh, tung sóng nước phản kích (tối đa mỗi 1 giây) và nhận 1 tầng Thủy."},
    "Still Jade Sea": {"name": "Vạn Trượng Tĩnh Hải", "summary": "Khi linh lực trên 60%, tăng 20% mọi kháng tính và 25 điểm đỡ gạt."},
    # than_moc
    "Iron-Bark Mantle": {"name": "Thiết Bì Hộ Thân", "summary": "Mỗi khi được hồi phục sinh lực, nhận hộ thuẫn bằng 3,5% sinh lực tối đa trong 4 giây (tối đa mỗi 3 giây)."},
    "Tough Bark": {"name": "Vỏ Cứng", "summary": "Giảm 10% sát thương nhận vào khi đang có hộ thuẫn."},
    "Dense Sap": {"name": "Nhựa Chắc", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Living-Sap Pulse": {"name": "Sinh Tức Mộc Linh", "summary": "Mỗi 4 giây, hồi 3% sinh lực tối đa và nhận 1 tầng Mộc."},
    "Warm Sap": {"name": "Dòng Nhựa Ấm", "summary": "Tăng 14% hồi phục sinh lực."},
    "Nurture Sprout": {"name": "Ươm Mầm", "summary": "Tăng 10% tốc độ sinh trưởng dược thảo trong linh điền."},
    "Ancient-Trunk Hold": {"name": "Cổ Thụ Bất Dao", "summary": "Hộ thuẫn suy giảm chậm hơn 35% và tăng 10% mọi kháng tính khi còn hiệu lực."},
    "Steady Trunk": {"name": "Thân Vững", "summary": "Tăng 8% mọi kháng tính."},
    "Root Grip": {"name": "Gốc Rễ", "summary": "Không thể bị đẩy lùi."},
    "Canopy Dew Conversion": {"name": "Tán Diệp Phồn Vinh", "summary": "Khi lượng hồi phục tràn sinh lực tối đa, nhận hộ thuẫn 4% sinh lực tối đa trong 4 giây (tối đa mỗi 3 giây)."},
    "Morning Dew": {"name": "Giọt Sương", "summary": "Tăng 12% hiệu quả hồi phục."},
    "Root Draw": {"name": "Rễ Hút", "summary": "Tăng 12% lượng hồi phục nhận vào."},
    "Withered Tree Meets Spring": {"name": "Khô Mộc Phùng Xuân", "summary": "Mỗi 5 giây thanh tẩy 1 trạng thái bất lợi; nếu thanh tẩy thành công, hồi 3% sinh lực tối đa."},
    "Tender Leaf": {"name": "Lá Non", "summary": "Tăng 10% kháng trạng thái."},
    "Wood Vitality": {"name": "Sinh Lực Mộc", "summary": "Tăng 10% hồi phục sinh lực khi đang có hộ thuẫn."},
    "World-Tree Iron-Bark Mantle": {"name": "Thần Mộc Thiết Bì Giáp", "summary": "Mỗi khi hồi phục sinh lực, nhận hộ thuẫn vỏ cây 4% sinh lực tối đa trong 4 giây và 1 tầng Mộc (tối đa mỗi 2 giây)."},
    "Evergreen Sap Overflow": {"name": "Vạn Diệp Sinh Huyền Giáp", "summary": "Tăng 25% hiệu quả hồi phục; lượng hồi tràn tạo hộ thuẫn 6% sinh lực tối đa trong 5 giây (tối đa mỗi 2,5 giây)."},
    "Rooted Millennium Heartwood": {"name": "Thần Mộc Tái Sinh Tâm", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 25% sinh lực tối đa và nhận hộ thuẫn 18% sinh lực tối đa trong 6 giây."},
    # ren
    "Hundredfold Temper": {"name": "Bách Luyện Thiết Kình", "summary": "Mỗi đòn đánh trúng tích 1 tầng Tôi Luyện (tối đa 8); mỗi tầng tăng 1,5% sát thương và 1,5 điểm đỡ gạt."},
    "Hammer Blow": {"name": "Đập Búa", "summary": "Tăng 8% sát thương."},
    "Dense Steel": {"name": "Thép Rắn", "summary": "Tăng 10 điểm đỡ gạt."},
    "Furnace-Heated Edge": {"name": "Thần Lô Đốt Cương", "summary": "Mỗi 4 đòn đánh, nhận 1 tầng Hỏa và tăng 15% sát thương bạo kích trong 4 giây."},
    "Glowing Coals": {"name": "Than Đỏ", "summary": "Tăng 12% sát thương bạo kích."},
    "Smelting Flame": {"name": "Lửa Luyện", "summary": "Tăng 10% sát thương hệ Hỏa."},
    "Anvil-Guard Counter": {"name": "Đe Sắt Chấn Kình", "summary": "Khi đỡ gạt thành công, gây 1 tầng Phá Giáp trong 4 giây và tung đòn búa phản kích (tối đa mỗi 1,5 giây)."},
    "Anvil Face": {"name": "Chắn Đe", "summary": "Giảm 8% sát thương nhận vào."},
    "Mallet Weight": {"name": "Sức Búa", "summary": "Đòn bạo kích gây 1 tầng Phá Giáp trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Master Smith Resonance": {"name": "Luyện Khí Thông Thần", "summary": "Khi có từ 4 tầng Tôi Luyện trở lên, tăng 14% xuyên giáp và 12% xuyên kháng."},
    "Forge Secret": {"name": "Bí Quyết Lò", "summary": "Tăng 12% tỷ lệ thành công khi luyện khí."},
    "Fine Quench": {"name": "Tinh Luyện", "summary": "Tăng 8% cơ hội luyện ra pháp bảo phẩm cấp cao hơn."},
    "Quenched-Edge Strike": {"name": "Tôi Thủy Khai Phong", "summary": "Khi đỡ gạt thành công, mọi đòn đánh trong 2 giây chắc chắn bạo kích (tối đa mỗi 5 giây)."},
    "Razor Temper": {"name": "Sắc Bén", "summary": "Tăng 10% xuyên kháng."},
    "Catch the Spark": {"name": "Bén Lửa", "summary": "Tăng 4% tỷ lệ bạo kích."},
    "Hundredfold Tempered Edge": {"name": "Bách Luyện Thần Cương", "summary": "Mỗi đòn đánh trúng hoặc đỡ gạt tích 1 tầng Rèn Đúc (tối đa 10); mỗi tầng tăng 2% sát thương và 2 điểm đỡ gạt."},
    "Quenched Anvil Sever": {"name": "Thiên Chùy Phá Giáp", "summary": "Khi đủ 10 tầng Rèn Đúc, đòn bạo kích gây 2 tầng Phá Giáp (4 giây) và tăng 25% sát thương bạo kích."},
    "Grandmaster Furnace Heart": {"name": "Thần Lô Bất Tức Tâm", "summary": "Tăng 18% sát thương hệ Hỏa, 12% sát thương bạo kích và 10% cơ hội nâng phẩm khi luyện khí."},
    # bep_cook
    "Simmering Cauldron Warmth": {"name": "Văn Hỏa Dưỡng Đỉnh", "summary": "Mỗi 4 giây, hồi 3% sinh lực tối đa và nhận 1 tầng Hỏa."},
    "Warm Hearth": {"name": "Than Ấm", "summary": "Tăng 14% hồi phục sinh lực."},
    "Seal the Steam": {"name": "Giữ Hơi", "summary": "Tăng 12% thời gian duy trì tầng tăng cường."},
    "Spirit-Broth Nourishment": {"name": "Linh Thiện Tẩm Bổ", "summary": "Khi dùng đan dược hoặc hồi phục, tăng 12% lượng hồi phục nhận vào và nhận hộ thuẫn 4% sinh lực tối đa trong 4 giây (tối đa mỗi 4 giây)."},
    "Rich Stock": {"name": "Nước Dùng Đậm", "summary": "Tăng 12% hiệu quả hồi phục."},
    "Warm Stomach": {"name": "Ấm Bụng", "summary": "Tăng 12% lượng hồi phục nhận vào."},
    "Jade-Elixir Sip": {"name": "Ngọc Ẩm Dẫn Khí", "summary": "Mỗi khi nhận tầng tăng cường, hồi 1,5% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Lingering Flavor": {"name": "Dư Vị", "summary": "Tăng 10% thời gian duy trì tầng tăng cường."},
    "Clear-Mind Tea": {"name": "Trà Tỉnh Thần", "summary": "Tăng 10% tốc độ hồi linh lực."},
    "Five-Flavor Harmony": {"name": "Ngũ Vị Điều Hòa", "summary": "Khi có từ 2 tầng tăng cường trở lên, tăng 12% mọi kháng tính và giảm 10% sát thương nhận vào."},
    "Skilled Hearth": {"name": "Bếp Lửa Khéo", "summary": "Tăng 10% tỷ lệ thành công khi nấu nướng và luyện đan."},
    "Refined Essence": {"name": "Tinh Chế Vị", "summary": "Tăng 8% cơ hội tạo ra đan dược và món ăn phẩm cấp cao."},
    "Nourishing Banquet Cleanse": {"name": "Linh Trù Tịnh Tạng", "summary": "Đầu trận tăng 20% hồi phục sinh lực suốt trận và thanh tẩy 1 trạng thái bất lợi mỗi 6 giây."},
    "Clear the Palate": {"name": "Giải Ngấy", "summary": "Tăng 10% kháng trạng thái."},
    "Detoxifying Broth": {"name": "Kháng Độc Thực", "summary": "Tăng 12% kháng đan độc."},
    "Simmering Cauldron Sustenance": {"name": "Văn Hỏa Dưỡng Chân Đỉnh", "summary": "Mỗi 3 giây, hồi 3% sinh lực tối đa và kéo dài thời gian duy trì tầng tăng cường thêm 20%."},
    "Immortal Banquet Elixir": {"name": "Bát Trân Linh Dược Yến", "summary": "Dùng đan dược giúp giảm 12% sát thương và tăng 20% hồi phục nhận vào trong 5 giây, đồng thời nhân đôi lượng hồi tức thì."},
    "Nine-Tripod Spirit Feast": {"name": "Cửu Đỉnh Dưỡng Sinh Yến", "summary": "Đầu trận tăng 35% hồi phục sinh lực và thanh tẩy 1 trạng thái bất lợi mỗi 5 giây."},
    # phien_thuyen
    "Steady-Helm Balance": {"name": "Bàn Lái Định Ba", "summary": "Không thể bị đẩy lùi; tăng 12% kháng trạng thái và 12% kháng khống chế thời gian."},
    "Hold the Tiller": {"name": "Giữ Lái", "summary": "Tăng 10% kháng trạng thái."},
    "Steady Bow": {"name": "Vững Mũi", "summary": "Tăng 10% kháng khống chế thời gian."},
    "Wind-Sail Surge": {"name": "Phong Phàm Ngự Lãng", "summary": "Khi né tránh, tăng 12% tốc độ thi triển trong 3 giây và nhận 1 tầng Phong (tối đa mỗi 2 giây)."},
    "Tailwind": {"name": "Gió Thuận", "summary": "Tăng 6% né tránh."},
    "Trimmed Sail": {"name": "Buồm Nhẹ", "summary": "Tăng 8% tốc độ thi triển."},
    "Hull-Ward Barrier": {"name": "Châu Phiệt Hộ Tráo", "summary": "Đầu trận và mỗi 10 giây, dựng hộ thuẫn 6% sinh lực tối đa trong 5 giây."},
    "Spirit Timber": {"name": "Mạn Gỗ Linh", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Copper Sheathing": {"name": "Bọc Đồng", "summary": "Giảm 8% sát thương nhận vào khi đang có hộ thuẫn."},
    "Gale-Swift Disengage": {"name": "Ngự Phong Phá Lãng", "summary": "Tăng 15% tỷ lệ thoát thân và tăng 10% né tránh trong 6 giây đầu trận."},
    "Swift Oar": {"name": "Chèo Mạnh", "summary": "Tăng 15% tốc độ di chuyển trên thế giới."},
    "Slip the Reef": {"name": "Thoát Hiểm", "summary": "Tăng 12% tỷ lệ thoát thân."},
    "Tidal-Surge Replenish": {"name": "Hải Triều Tụ Khí", "summary": "Mỗi 4 giây, nhận 1 tầng Thủy và hồi 2% linh lực tối đa."},
    "Rising Swell": {"name": "Lên Nước", "summary": "Tăng 10% thời gian duy trì hộ tráo."},
    "Sea Breeze": {"name": "Gió Biển", "summary": "Tăng 8% mọi kháng tính."},
    "Unshaken Helm of the Spirit Ark": {"name": "Bất Động Châu Lái", "summary": "Không thể bị đẩy lùi; tăng 20% kháng trạng thái và 15% kháng khống chế thời gian."},
    "Gale-Winged Spirit Sail": {"name": "Ngự Phong Dực Phàm", "summary": "Khi né tránh, nhận 1 tầng Phong và tăng 15% tốc độ thi triển trong 4 giây (tối đa mỗi 2 giây)."},
    "Aegis-Hull Vessel Ward": {"name": "Linh Phiệt Thiên Tráo", "summary": "Hộ tráo thi triển tăng 25% hiệu quả và 25% thời gian duy trì; khi có hộ thuẫn, tăng 12% né tránh."},
    # chi_paper
    "Folded Paper Decoy": {"name": "Tiễn Chỉ Thế Thân", "summary": "Đầu trận và mỗi 9 giây, triệu hồi hình nhân giấy (8% sinh lực tối đa) trong 6 giây để đỡ đòn thay."},
    "Light Paper": {"name": "Giấy Nhẹ", "summary": "Tăng 6% né tránh."},
    "Neat Fold": {"name": "Gấp Gọn", "summary": "Khi hình nhân giấy chịu đòn, tăng 10% né tránh trong 3 giây."},
    "Igniting Paper Ash": {"name": "Phần Chỉ Hóa Hỏa", "summary": "Khi hình nhân giấy chịu đòn, gây 1 tầng Quỷ Hỏa trong 4 giây và phản lại 20% sát thương."},
    "Glowing Ember": {"name": "Tàn Tro", "summary": "Tăng 10% sát thương hệ Hỏa."},
    "Flash Flare": {"name": "Cháy Bùng", "summary": "Đòn bạo kích gây 1 tầng Quỷ Hỏa trong 3 giây (tối đa mỗi 2 giây)."},
    "Talisman-Paper Surge": {"name": "Phù Chỉ Tốc Triển", "summary": "Phù chú thi triển nhanh hơn 18%; khi thi triển pháp quyết, tăng 10% hiệu quả hộ tráo trong 4 giây."},
    "Talisman Craft": {"name": "Khéo Vẽ Phù", "summary": "Tăng 12% tỷ lệ thành công khi vẽ phù."},
    "Preserve Talisman": {"name": "Giữ Bùa", "summary": "Tăng 10% tỷ lệ bảo toàn phù chú."},
    "Nimble-Fold Replenish": {"name": "Xảo Thủ Thôi Chỉ", "summary": "Khi hình nhân giấy chịu đòn, hồi 3% linh lực tối đa và tăng 10% tốc độ thi triển trong 3 giây."},
    "Quick Hand": {"name": "Nhanh Tay", "summary": "Tăng 8% tốc độ thi triển."},
    "Ink Economy": {"name": "Tiết Mực", "summary": "Tăng 10% hiệu suất mực phù."},
    "Layered Paper Mirage": {"name": "Tiễn Chỉ Điệp Ảnh", "summary": "Mỗi 3 lần thi triển pháp quyết, triệu hồi hình nhân giấy 6% sinh lực tối đa trong 5 giây."},
    "Sharp Focus": {"name": "Thần Thức Sáng", "summary": "Tăng 8% kháng thần hồn."},
    "Misdirection": {"name": "Đánh Lạc Hướng", "summary": "Tăng 4% tỷ lệ bạo kích."},
    "Ten-Thousand Folded Paper Soldiers": {"name": "Vạn Chỉ Hóa Binh", "summary": "Đầu trận và mỗi 8 giây, gấp hình nhân giấy 10% sinh lực tối đa trong 6 giây; tăng 10% né tránh khi hình nhân chịu đòn."},
    "Ash-and-Flame Paper Ignition": {"name": "Phần Chỉ Quỷ Hỏa", "summary": "Khi hình nhân giấy chịu đòn, gây 2 tầng Quỷ Hỏa (4 giây) và phóng tia lửa phản kích (tối đa mỗi 1 giây)."},
    "Spirit-Inked Paper Substitution": {"name": "Linh Mặc Thế Thân", "summary": "Khi sinh lực dưới 40%, lập tức gấp hình nhân giấy 14% sinh lực tối đa trong 5 giây và tăng 20% né tránh trong 4 giây (tối đa mỗi 14 giây)."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
