#!/usr/bin/env python3
"""Wave 3 modular Dao Way definitions (14 Ways: am through vu).

Auto-discovered by `tools/design/dao/export_dao.py` and `tools/design/dao/merge_waves.py`.
Exports:
  - WAYS (14 Ways in canonical alphabetical id order)
  - RIVAL_PAIRS (symmetric intra-wave rival capstone pairs)
  - CAPSTONE_TAGS (closing/requiring semantic tags per capstone)
  - SILHOUETTES (14 distinct planar silhouette layout factories)
  - EFFECTS (260 new FightCore / out-of-fight Way Effect definitions)
  - L10N_VI_DAO, L10N_EN_DAO (Vietnamese and English Way metadata records)
"""
from __future__ import annotations

from typing import Any, Callable

from export_dao import cap, eff
import silhouette_lib


def _layout(
    archetype: str,
    *,
    rotate_deg: float = 0.0,
    mirror_x: bool = False,
    r_scale: float = 1.0,
    bend_delta: float = 0.0,
    origin_offset: tuple[float, float] = (0.0, 0.0),
    bridge_mode: str | list[tuple[int, int]] | None = None,
    shape_variant: int = 0,
    outer_stem: int | None = None,
) -> Callable[[dict[str, Any]], dict[str, Any]]:
    """Return a deterministic planar layout callable for SILHOUETTES."""
    def _gen(_spec: dict[str, Any]) -> dict[str, Any]:
        return silhouette_lib.make_layout(
            archetype,
            rotate_deg=rotate_deg,
            mirror_x=mirror_x,
            r_scale=r_scale,
            bend_delta=bend_delta,
            origin_offset=origin_offset,
            bridge_mode=bridge_mode,
            shape_variant=shape_variant,
            outer_stem=outer_stem,
        )
    return _gen


def _ce(
    way_id: str,
    rule: str,
    records: list[dict[str, Any]],
    *,
    counters: list[dict[str, Any]] | None = None,
    not_run: bool = False,
    host: str | None = None,
    free_slots: dict[str, int] | None = None,
    body_as_L3: bool = False,
) -> dict[str, Any]:
    """Build a canonical combat_effects.json entry for a Wave 3 Way Effect."""
    out: dict[str, Any] = {
        "rule": rule,
        "source": "The Way",
        "hosts": ["dao"],
        "host_dao": [way_id],
    }
    if counters:
        out["counters"] = counters
    if not_run:
        out["not_run"] = True
    if host is not None:
        out["host"] = host
    if free_slots:
        out["free_slots"] = free_slots
    if body_as_L3:
        out["body_as_L3"] = True
    out["records"] = records
    return out


# ---- 14 Distinct Planar Silhouette Factories (0-crossing, BFS capstone depth >= 10) ----
SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    "sil_am": _layout("asymmetric_claw", rotate_deg=14.0, mirror_x=True, r_scale=1.06, bend_delta=-2.0, shape_variant=0),
    "sil_an": _layout("compass_cross", rotate_deg=18.0, mirror_x=False, r_scale=1.05, bend_delta=2.0, shape_variant=1),
    "sil_bo_de": _layout("lotus_bloom", rotate_deg=-12.0, mirror_x=False, r_scale=1.05, bend_delta=0.0, shape_variant=2),
    "sil_doc": _layout("serpent_coil", rotate_deg=22.0, mirror_x=True, r_scale=1.06, bend_delta=2.0, shape_variant=3),
    "sil_han": _layout("halberd_sweep", rotate_deg=-16.0, mirror_x=True, r_scale=1.05, bend_delta=-3.0, shape_variant=4),
    "sil_hiep": _layout("trident_lance", rotate_deg=10.0, mirror_x=False, r_scale=1.05, bend_delta=1.0, shape_variant=5),
    "sil_hu_thuc": _layout("hourglass_split", rotate_deg=24.0, mirror_x=False, r_scale=1.06, bend_delta=2.0, shape_variant=6),
    "sil_mong": _layout("twin_wings", rotate_deg=-8.0, mirror_x=False, r_scale=1.06, bend_delta=-2.0, shape_variant=7),
    "sil_ngoc": _layout("pagoda_tiers", rotate_deg=6.0, mirror_x=False, r_scale=1.05, bend_delta=0.0, shape_variant=0),
    "sil_thai_am": _layout("crescent_west", rotate_deg=-12.0, mirror_x=False, r_scale=1.06, bend_delta=2.0, shape_variant=1),
    "sil_the": _layout("bastion_arch", rotate_deg=8.0, mirror_x=False, r_scale=1.05, bend_delta=-2.0, shape_variant=2),
    "sil_thien_dao": _layout("scales_balance", rotate_deg=-6.0, mirror_x=False, r_scale=1.05, bend_delta=0.0, shape_variant=3),
    "sil_tuu": _layout("gourd_vessel", rotate_deg=16.0, mirror_x=True, r_scale=1.05, bend_delta=3.0, shape_variant=4),
    "sil_vu": _layout("downward_cascade", rotate_deg=-10.0, mirror_x=False, r_scale=1.06, bend_delta=2.0, shape_variant=5),
}


# ---- 14 Wave 3 Way Specs (canonical alphabetical order by id) ----
WAYS: list[dict[str, Any]] = [
    # 1. Ám Đạo (26-am.md)
    {
        "id": "am",
        "name": "Ám Đạo",
        "title": "Dạ Hành",
        "gloss": "Darkness — Night Walker",
        "summary": "First-strike assassination crits, blinding Chaos darkness, escalating deep-night power, and shade-step ambushes.",
        "category": "arts",
        "accent": "#6F5E9E",
        "req": {},
        "silhouette": "sil_am",
        "road_name": "Ám Lộ",
        "road_spec": [("crit_damage_pct", [], 2.0)],
        "start_name": "Kiến Dạ Hành (Glimpse of Darkness)",
        "theme_stats": [
            "accuracy_pct", "attack_pct", "crit_chance_pct", "crit_damage_pct",
            "escape_pct", "evade_pct", "health_regen_pct", "khi_huyet_pct",
            "resist_pen_pct", "status_duration_pct",
        ],
        "facets": [
            {
                "id": "bong_toi", "name": "Bóng Tối", "gloss": "Darkness",
                "small_name": "Ám Khí", "small": [("attack_pct", ["chaos"], 1.0), ("status_duration_pct", ["curse"], 1.0)],
                "notables": [
                    ("Đêm Mực (Ink Night)", [("attack_pct", ["chaos"], 2.0)]),
                    ("Tối Dài (Long Dark)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Không Trăng (Moonless)", [("attack_pct", ["chaos"], 1.0), ("resist_pen_pct", ["chaos"], 1.0)]),
                ],
                "major": eff("Mù Tối (Blinding Dark)", "Blinding Dark", "major", "Your Chaos hits apply Blinded: -10 pp accuracy and -5 pp crit chance for 3 pulses (stacks to 3)."),
                "minors": [
                    eff("Vô Quang (Lightless)", "Lightless", "minor", "Exposed on you is halved in strength."),
                    eff("Quen Tối (Dark Adapted)", "Dark Adapted", "minor", "Gain +10 pp accuracy against a foe that has evaded you this fight."),
                ],
            },
            {
                "id": "an", "name": "Ẩn", "gloss": "Hiding",
                "small_name": "Ẩn Khí", "small": [("evade_pct", [], 1.0), ("escape_pct", [], 1.0)],
                "notables": [
                    ("Bóng Lặng (Still Shadow)", [("evade_pct", [], 2.0)]),
                    ("Đao Ẩn (Hidden Blade)", [("crit_chance_pct", [], 1.0), ("evade_pct", [], 1.0)]),
                    ("Tức Câm (Silent Breath)", [("escape_pct", [], 2.0)]),
                ],
                "major": eff("Ám Thủ (Unseen Hand)", "Unseen Hand", "major", "For the first 8 s of a fight, your art hits deal L5 +30 and gain +15 pp crit chance."),
                "minors": [
                    eff("Dạ Thuế (Night Tithe)", "Night Tithe", "minor", "Your first 3 art hits each fight restore 0.8% of max linh lực each."),
                    eff("Lẩn (Slip Away)", "Slip Away", "minor", "The first hit that lands on you each fight is dampened 40%."),
                ],
            },
            {
                "id": "thich_khach", "name": "Thích Khách", "gloss": "the Assassin",
                "small_name": "Sát Ý", "small": [("crit_chance_pct", [], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Mũi Kim (Needle Point)", [("crit_chance_pct", [], 2.0)]),
                    ("Kích Tâm (Heart Strike)", [("crit_damage_pct", [], 2.0)]),
                    ("Cắt Mạch (Vein Cut)", [("resist_pen_pct", ["chaos"], 2.0)]),
                ],
                "major": eff("Tử Ấn (Mark for Death)", "Mark for Death", "major", "Your crits on a target below 30% health deal L5 +40 and restore 3% of max linh lực."),
                "minors": [
                    eff("Sơ Hở (Opening)", "Opening", "minor", "Your first art each fight crits for certain."),
                    eff("Huyết Ám (Bleed in the Dark)", "Bleed in the Dark", "minor", "Your crits apply 1 Bleed stack."),
                ],
            },
            {
                "id": "dem_sau", "name": "Đêm Sâu", "gloss": "Deep Night",
                "small_name": "Dạ Khí", "small": [("attack_pct", ["am"], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Nửa Đêm (Midnight)", [("attack_pct", ["am"], 2.0)]),
                    ("Cú Đêm (Night Owl)", [("health_regen_pct", [], 2.0)]),
                    ("Lạnh Đêm (Night Chill)", [("khi_huyet_pct", [], 1.0), ("attack_pct", ["chaos"], 1.0)]),
                ],
                "major": eff("Đêm Sâu Thêm (The Night Deepens)", "The Night Deepens", "major", "For every 5 s of fight, your hits gain L5 +6 (cap +60)."),
                "minors": [
                    eff("Hoàng Hôn Xuống (Dusk)", "Dusk", "minor", "After 30 s of fight, gain +5 pp evade."),
                    eff("Khí Đêm (Night Air)", "Night Air", "minor", "After 20 s of fight, regeneration of both pools is 30% higher."),
                ],
            },
            {
                "id": "anh_bo", "name": "Ảnh Bộ", "gloss": "Shade Step",
                "small_name": "Ảnh Khí", "small": [("escape_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Bước Bóng (Shade Walk)", [("escape_pct", [], 2.0)]),
                    ("Chập Chờn (Flicker)", [("evade_pct", [], 2.0)]),
                    ("Bóng Dài (Long Shadow)", [("escape_pct", [], 1.0), ("accuracy_pct", [], 1.0)]),
                ],
                "major": eff("Nhập Ảnh (Step into Shadow)", "Step into Shadow", "major", "Once per fight below 40% health, vanish for 3 s (avoiding up to 2 hits/pulse) and restore Unseen Hand."),
                "minors": [
                    eff("Chạy Đêm (Night Run)", "Night Run", "minor", "Your escape art chance is +20% after 20 s of fight."),
                    eff("Hoán Ảnh (Shadow Swap)", "Shadow Swap", "minor", "When you evade a crit, reduce every art timer by 1 s."),
                ],
            },
        ],
        "capstones": [
            cap("an", "Vô Ảnh Kích (Strike from Nowhere)", "Strike from Nowhere", "keystone",
                "Unseen Hand returns for 4 s every 20 s.",
                "Your max health is 25% lower."),
            cap("dem_sau", "Vĩnh Dạ (Eternal Night)", "Eternal Night", "keystone",
                "The Night Deepens has no cap and counts every 3 s.",
                "Your hits deal 40% less for the first 10 s (L2 -40, ending at 10 s)."),
            cap("thich_khach", "Nhất Đao Nhất Mệnh (One Cut, One Life)", "One Cut, One Life", "keystone",
                "Your crits on a target below 30% health double their crit multiplier (past crit_mult_cap).",
                "Your crit chance is halved above 30% target health."),
            cap("anh_bo", "Ảnh Chủ (Lord of Shadows)", "Lord of Shadows", "enabler",
                "Step into Shadow fires twice per fight, the second time at 15% health.",
                "You cannot slot an escape art, and your evade is halved."),
        ],
    },
    # 2. Ấn Đạo (57-an.md)
    {
        "id": "an",
        "name": "Ấn Đạo",
        "title": "Pháp Ấn",
        "gloss": "Seals — Dharma Seals",
        "summary": "Stacking Seal Marks detonated by heaven seals, tempo curses that bind meridians, rapid finger signs, and marking cast wards.",
        "category": "arts",
        "accent": "#D4A44C",
        "req": {},
        "silhouette": "sil_an",
        "road_name": "Ấn Lộ",
        "road_spec": [("attack_pct", ["seal"], 2.0)],
        "start_name": "Kiến Pháp Ấn (Glimpse of Dharma Seals)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "attack_pct", "cast_ward_duration_pct",
            "crit_chance_pct", "crit_damage_pct", "defense_pct", "resist_pen_pct",
            "soul_res_pct", "status_duration_pct", "status_resist_pct",
            "than_thuc_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "an_lien", "name": "Ấn Liên", "gloss": "Seal Chains",
                "small_name": "Liên Ấn Khí", "small": [("attack_pct", ["seal"], 1.0), ("art_speed_pct", ["seal"], 1.0)],
                "notables": [
                    ("Liên Thủ (Linked Hands)", [("attack_pct", ["seal"], 2.0)]),
                    ("Chuỗi Ấn (Chain of Signs)", [("art_speed_pct", ["seal"], 2.0)]),
                    ("Ấn Nút (Knot Seal)", [("crit_damage_pct", ["seal"], 2.0)]),
                ],
                "major": eff("Ấn Ký (Seal Marks)", "Seal Marks", "major", "Each seal hit stamps 1 Seal Mark on the foe (cap 9); your next slow seal consumes all marks for L5 +6 each."),
                "minors": [
                    eff("Chuỗi Không Đứt (Unbroken Chain)", "Unbroken Chain", "minor", "Cleanses remove at most 2 Seal Marks per pulse."),
                    eff("Ấn Thứ Chín (Ninth Mark)", "Ninth Mark", "minor", "At 9 Seal Marks, your next seal art also applies Sealed Meridian on L2."),
                ],
            },
            {
                "id": "phuoc_an", "name": "Phược Ấn", "gloss": "Binding Seals",
                "small_name": "Phược Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("attack_pct", ["seal"], 1.0)],
                "notables": [
                    ("Trói Chặt (Tight Binding)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Ấn Khóa (Lock Sign)", [("attack_pct", ["seal"], 1.0), ("status_duration_pct", ["curse"], 1.0)]),
                    ("Ấn Câm (Silent Sign)", [("status_duration_pct", ["curse"], 1.0), ("status_resist_pct", [], 1.0)]),
                ],
                "major": eff("Phong Mạch Ấn (Seal the Meridian)", "Seal the Meridian", "major", "Your seal crits apply Sealed Meridian on the foe's highest layer from its last hit."),
                "minors": [
                    eff("Gọi Tên Chiêu (Name the Art)", "Name the Art", "minor", "Each Seal Mark consumed adds +2% crit chance to that seal art (cap +18%)."),
                    eff("Trói Thêm (Bind Tighter)", "Bind Tighter", "minor", "Curses applied to a target already bearing your curse last 1 pulse longer."),
                ],
            },
            {
                "id": "thien_an", "name": "Thiên Ấn", "gloss": "Heaven Seals",
                "small_name": "Thiên Ấn Khí", "small": [("attack_pct", ["seal"], 1.0), ("crit_damage_pct", ["seal"], 1.0)],
                "notables": [
                    ("Ấn Trời (Sky Seal)", [("attack_pct", ["seal"], 2.0)]),
                    ("Đại Ấn (Great Sign)", [("attack_pct", ["seal"], 1.0), ("than_thuc_pct", [], 1.0)]),
                    ("Trọng Pháp (Weight of Law)", [("resist_pen_pct", ["seal"], 2.0)]),
                ],
                "major": eff("Thiên Ấn Lạc (Heaven Seal)", "Heaven Seal", "major", "Your slow seal arts gain up to L5 +30 from your thần thức lead and cannot be evaded."),
                "minors": [
                    eff("Ấn Dài (Long Sign)", "Long Sign", "minor", "Your slow seal arts cost 20% less linh lực while the foe bears 5+ Seal Marks."),
                    eff("Ấn Từ Trên (Seal from Above)", "Seal from Above", "minor", "When your slow seal art fires, your quick seal arts' timers shorten by 1 s."),
                ],
            },
            {
                "id": "khoai_an", "name": "Khoái Ấn", "gloss": "Quick Seals",
                "small_name": "Khoái Ấn Khí", "small": [("art_speed_pct", ["seal"], 1.0), ("art_cost_pct", ["seal"], 1.0)],
                "notables": [
                    ("Ấn Chớp (Flicker Sign)", [("art_speed_pct", ["seal"], 2.0)]),
                    ("Ấn Rẻ (Cheap Sign)", [("art_cost_pct", ["seal"], 2.0)]),
                    ("Bật (Snap)", [("crit_chance_pct", ["seal"], 2.0)]),
                ],
                "major": eff("Thiên Ấn Quyết (Thousand Signs)", "Thousand Signs", "major", "Your quick seal arts' cost reduction also applies as art speed for them."),
                "minors": [
                    eff("Ấn Lóe (Flash Seal)", "Flash Seal", "minor", "Your first quick seal each fight fires at half cooldown."),
                    eff("Ấn Vọng (Seal Echo)", "Seal Echo", "minor", "Every 3rd quick seal you fire stamps 2 Seal Marks instead of 1."),
                ],
            },
            {
                "id": "ho_an", "name": "Hộ Ấn", "gloss": "Seal Wards",
                "small_name": "Hộ Ấn Khí", "small": [("defense_pct", [], 1.0), ("cast_ward_duration_pct", [], 1.0)],
                "notables": [
                    ("Ấn Hộ (Ward Sign)", [("defense_pct", [], 2.0)]),
                    ("Tường Ấn (Seal Wall)", [("ward_efficiency_pct", [], 2.0)]),
                    ("Ấn Gương (Mirror Sign)", [("soul_res_pct", [], 1.0), ("defense_pct", [], 1.0)]),
                ],
                "major": eff("Ấn Hộ Thân (Seal Ward)", "Seal Ward", "major", "Your cast wards carry the seal tag and stamp 2 Seal Marks on the foe when cast."),
                "minors": [
                    eff("Thân Phong (Sealed Body)", "Sealed Body", "minor", "While a cast ward of yours is active, curses on you last 1 pulse less."),
                    eff("Ứng Ấn (Answer Seal)", "Answer Seal", "minor", "When the foe's art hits your cast ward, your next seal hit stamps 2 extra Seal Marks."),
                ],
            },
        ],
        "capstones": [
            cap("phuoc_an", "Vạn Ấn Ứng Biến (A Seal for Every Answer)", "A Seal for Every Answer", "keystone",
                "At fight start your seal arts gain an adaptive curse rider matched to the foe's loadout profile.",
                "Your seal arts deal 25% less (L2 -25)."),
            cap("an_lien", "Cửu Ấn (The Ninth Seal)", "The Ninth Seal", "keystone",
                "Seal Marks cap at 15 and each consumed mark adds L5 +6.",
                "Your Seal Marks decay by 1 each pulse in which you land no seal hit."),
            cap("thien_an", "Thiên Địa Ấn (Seal of Heaven and Earth)", "Seal of Heaven and Earth", "keystone",
                "Your slow seal arts apply every curse carried by any of your slotted arts' riders.",
                "You may slot only 3 arts."),
            cap("ho_an", "Bất Giải Ấn (Unbreakable Seal)", "Unbreakable Seal", "keystone",
                "Curses you apply cannot be cleansed during their first 2 pulses.",
                "Your curses last 1 pulse less."),
        ],
    },
    # 3. Bồ Đề Đạo (42-bo-de.md)
    {
        "id": "bo_de",
        "name": "Bồ Đề Đạo",
        "title": "Bồ Đề Bản Vô Thụ",
        "gloss": "Bodhi — Bodhi Was Never a Tree",
        "summary": "World merit turned into golden body shields, compassionate over-healing barriers, righteous good deeds, and Light exorcism.",
        "category": "soul",
        "accent": "#E8CF78",
        "req": {},
        "silhouette": "sil_bo_de",
        "road_name": "Bồ Đề Lộ",
        "road_spec": [("healing_pct", [], 2.0)],
        "start_name": "Kiến Bồ Đề (Glimpse of Bodhi)",
        "theme_stats": [
            "attack_pct", "body_shield_pct", "co_duyen_pct", "crit_damage_pct",
            "dao_tam", "defense_pct", "healing_pct", "health_regen_pct",
            "khi_huyet_pct", "khi_van", "mission_income_pct", "resist_pct",
            "soul_res_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "tu_bi", "name": "Từ Bi", "gloss": "Compassion",
                "small_name": "Từ Bi Khí", "small": [("healing_pct", [], 1.0), ("body_shield_pct", [], 1.0)],
                "notables": [
                    ("Tay Hiền (Kind Hand)", [("healing_pct", [], 2.0)]),
                    ("Thuẫn Hiền (Gentle Shield)", [("body_shield_pct", [], 2.0)]),
                    ("Nhẫn Thánh (Patience of Saints)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Từ Bi (Compassion)", "Compassion", "major", "Over-healing from your arts and Effects becomes a body shield up to 20% of max health."),
                "minors": [
                    eff("Tha (Spare Them)", "Spare Them", "minor", "Choosing mercy when you win grants 10 Merit."),
                    eff("Trị Hiền (Kind Heal)", "Kind Heal", "minor", "Each pulse in which you healed 5%+ of max health, cleanse 1 curse."),
                ],
            },
            {
                "id": "nghiep_thuan", "name": "Nghiệp Thuẫn", "gloss": "Karma Shield",
                "small_name": "Công Đức Khí", "small": [("defense_pct", [], 1.0), ("ward_efficiency_pct", [], 1.0)],
                "notables": [
                    ("Tường Công Đức (Merit Wall)", [("defense_pct", [], 2.0)]),
                    ("Nghiệp Lành (Good Karma)", [("ward_efficiency_pct", [], 2.0)]),
                    ("Khiên Sen (Lotus Aegis)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Nghiệp Thuẫn (Karma Shield)", "Karma Shield", "major", "Before a fight, spend Merit for a body shield of 1% max health per 10 Merit (cap 15%)."),
                "minors": [
                    eff("Được Che (Protected)", "Protected", "minor", "The first hit each fight taking 20%+ of your health is dampened 50%."),
                    eff("Phúc Lưu (Merit Lingers)", "Merit Lingers", "minor", "Your Merit decays 50% slower."),
                ],
            },
            {
                "id": "thien_hanh", "name": "Thiện Hạnh", "gloss": "Good Deeds",
                "small_name": "Thiện Khí", "small": [("co_duyen_pct", [], 1.0), ("dao_tam", [], 1.0)],
                "notables": [
                    ("Danh Thơm (Good Name)", [("khi_van", [], 2.0)]),
                    ("Phúc Duyên (Kind Fortune)", [("co_duyen_pct", [], 2.0)]),
                    ("Bố Thí (Charity)", [("mission_income_pct", [], 2.0)]),
                ],
                "major": eff("Thiện Hạnh (Good Deeds)", "Good Deeds", "major", "Quests helping mortals or weaker cultivators grant double Merit and a fortunate encounter every 5."),
                "minors": [
                    eff("Bố Thí Nhỏ (Alms)", "Alms", "minor", "Giving spirit stones in world events yields Merit at a generous rate."),
                    eff("Tiếng Lành (Reputation for Good)", "Reputation for Good", "minor", "Righteous sects offer you better market prices."),
                ],
            },
            {
                "id": "tru_ma", "name": "Trừ Ma", "gloss": "Exorcism",
                "small_name": "Trừ Ma Khí", "small": [("attack_pct", ["light"], 1.0), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Quang Trừ Tà (Exorcist's Light)", [("attack_pct", ["light"], 2.0)]),
                    ("Hộ Thánh (Holy Ward)", [("soul_res_pct", [], 2.0)]),
                    ("Khắc Ma (Demon Bane)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Trừ Ma Vệ Đạo (Exorcise)", "Exorcise", "major", "Deal L5 +35 to demonic, ghost, and undead foes, and reduce their Chaos and Soul hits on you by 20%."),
                "minors": [
                    eff("Tội Hiện (Sin Revealed)", "Sin Revealed of Bodhi", "minor", "Your Light hits deal L5 +15 against demonic foes or Corpse Rot carriers."),
                    eff("Lời Tịnh (Purifying Word)", "Purifying Word", "minor", "Your Light hits remove 1 Corpse Rot or Chaos-status stack from you."),
                ],
            },
            {
                "id": "kim_than", "name": "Kim Thân", "gloss": "the Golden Body",
                "small_name": "Kim Thân Khí", "small": [("body_shield_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Da Vàng (Gilded Skin)", [("body_shield_pct", [], 2.0)]),
                    ("Xương Vàng (Golden Bones)", [("khi_huyet_pct", [], 2.0)]),
                    ("Thân Sáng (Radiant Body)", [("resist_pct", [], 2.0)]),
                ],
                "major": eff("Kim Thân (Golden Body)", "Golden Body", "major", "Your body shield and max health rise by +1% per 50 Merit held (cap +15%)."),
                "minors": [
                    eff("Lá Vàng (Gold Leaf)", "Gold Leaf", "minor", "Spending Merit at a shrine grants +1% body shield for a year (cap +10%)."),
                    eff("Thánh Vô Thương (Unharmed Saint)", "Unharmed Saint", "minor", "Bleed and Burn damage on you is 30% weaker."),
                ],
            },
        ],
        "capstones": [
            cap("nghiep_thuan", "Công Đức Vô Lượng (Merit Outweighs Heaven)", "Merit Outweighs Heaven", "keystone",
                "Karma Shield and Golden Body read total lifetime Merit earned rather than held.",
                "You cannot kill a beaten cultivator (mercy is forced)."),
            cap("tu_bi", "Bồ Đề Vô Thụ (Bodhi Was Never a Tree)", "Bodhi Was Never a Tree", "keystone",
                "Compassion's body shield cap rises to 40% and it never decays.",
                "Your hits deal 30% less (L2 -30)."),
            cap("tru_ma", "Hàng Ma Kim Cang (Demon-Subduing Vajra)", "Demon-Subduing Vajra", "keystone",
                "Exorcise's bonus rises to L5 +70.",
                "Against foes who are not demonic, ghost, or undead, your hits deal 20% less."),
        ],
    },
    # 4. Độc Đạo (62-doc.md) — Wood >= 30
    {
        "id": "doc",
        "name": "Độc Đạo",
        "title": "Vạn Độc",
        "gloss": "Poison — Ten Thousand Poisons",
        "summary": "Cleanse-resistant Venom batches, toxic pills and blade coatings, venomous Gu companions, rebounding Plague, and poison-turning Antidotes.",
        "category": "element",
        "accent": "#68B83E",
        "req": {"elements": {"moc": 30}},
        "silhouette": "sil_doc",
        "road_name": "Độc Lộ",
        "road_spec": [("attack_pct", ["poison"], 2.0)],
        "start_name": "Kiến Vạn Độc (Glimpse of Poison)",
        "theme_stats": [
            "alchemy_success", "attack_pct", "companion_power_pct", "dan_doc_resist_pct",
            "healing_pct", "khi_huyet_pct", "resist_pen_pct", "stack_effect_pct",
            "status_duration_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "noc", "name": "Nọc", "gloss": "Venom",
                "small_name": "Nọc Khí", "small": [("attack_pct", ["poison"], 1.0), ("stack_effect_pct", ["moc", "debuff"], 1.0)],
                "notables": [
                    ("Nanh Rắn (Viper Fang)", [("attack_pct", ["poison"], 2.0)]),
                    ("Nọc Đen (Black Venom)", [("resist_pen_pct", ["chaos"], 2.0)]),
                    ("Cô Đặc (Concentrate)", [("stack_effect_pct", ["moc", "debuff"], 2.0)]),
                ],
                "major": eff("Độc Lưu (Lingering Venom)", "Lingering Venom", "major", "Cleansing removes at most half of your Poison batches and cleansing wards clear them at half share."),
                "minors": [
                    eff("Cắn (Fang Strike)", "Fang Strike", "minor", "Your hits apply 2 Poison stacks for 6 pulses."),
                    eff("Độc Xông (Venom Rush)", "Venom Rush", "minor", "Your first Poison batch each fight is 3x its normal size."),
                ],
            },
            {
                "id": "dan_doc", "name": "Đan Độc", "gloss": "Pill Toxin",
                "small_name": "Đan Độc Khí", "small": [("dan_doc_resist_pct", [], 1.0), ("alchemy_success", [], 1.0)],
                "notables": [
                    ("Độc Đan (Poison Pill)", [("alchemy_success", [], 2.0)]),
                    ("Nhờn Độc (Inured)", [("dan_doc_resist_pct", [], 2.0)]),
                    ("Thuốc Đắng (Bitter Draught)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Độc Đan Thuật (Poison Pills)", "Poison Pills", "major", "Brew poison pills for foreseen fights: start the foe with 20 Poison stacks for 8 pulses at 5% toxicity cost."),
                "minors": [
                    eff("Huyết Kháng Độc (Immune Blood)", "Immune Blood", "minor", "Poison and Corpse Rot on you are 30% weaker."),
                    eff("Tẩm Độc (Coat the Blade)", "Coat the Blade", "minor", "Preparation blade coatings last the entire fight."),
                ],
            },
            {
                "id": "co", "name": "Cổ", "gloss": "Gu",
                "small_name": "Cổ Khí", "small": [("companion_power_pct", [], 1.0), ("attack_pct", ["poison"], 1.0)],
                "notables": [
                    ("Cổ Mẫu (Gu Mother)", [("companion_power_pct", [], 2.0)]),
                    ("Nuôi Máu (Fed on Blood)", [("khi_huyet_pct", [], 2.0)]),
                    ("Kim Tằm (Golden Silkworm)", [("resist_pen_pct", ["chaos"], 2.0)]),
                ],
                "major": eff("Cổ Trùng (Gu Swarm)", "Gu Swarm", "major", "Your companion's hits apply 1 Poison stack per 10% of its power share (cap 6 per hit)."),
                "minors": [
                    eff("Cổ Trong Máu (Gu in the Blood)", "Gu in the Blood", "minor", "When you take a hit, your companion's next hit applies double Poison."),
                    eff("Nở (Hatch)", "Hatch", "minor", "A Gu companion starts each fight with its first hit ready."),
                ],
            },
            {
                "id": "on_dich", "name": "Ôn Dịch", "gloss": "Plague",
                "small_name": "Dịch Khí", "small": [("status_duration_pct", [], 1.0), ("attack_pct", ["over_time"], 1.0)],
                "notables": [
                    ("Dịch Bệnh (Pestilence)", [("status_duration_pct", [], 2.0)]),
                    ("Sốt (Fever)", [("attack_pct", ["over_time"], 2.0)]),
                    ("Khí Độc (Bad Air)", [("attack_pct", ["over_time"], 1.0), ("attack_pct", ["chaos"], 1.0)]),
                ],
                "major": eff("Ôn Dịch (Plague)", "Plague", "major", "Half of your Poison stacks cleansed from the foe return 2 pulses later as a 4-pulse batch (once per batch)."),
                "minors": [
                    eff("Truyền Nhiễm (Contagion)", "Contagion", "minor", "While the foe holds 30+ of your Poison stacks, apply 5 Stagnation stacks once per 3 s."),
                    eff("Ủ Bệnh (Incubation)", "Incubation", "minor", "Your Poison batches deal half for their first 2 pulses, then 40% more."),
                ],
            },
            {
                "id": "giai_doc", "name": "Giải Độc", "gloss": "Antidote",
                "small_name": "Giải Khí", "small": [("status_resist_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Thuốc Giải (Antidote)", [("status_resist_pct", [], 2.0)]),
                    ("Thanh Huyết (Purge Blood)", [("healing_pct", [], 2.0)]),
                    ("Thảo Dược (Herb Lore)", [("alchemy_success", [], 2.0)]),
                ],
                "major": eff("Dĩ Độc Công Độc (Poison Fights Poison)", "Poison Fights Poison", "major", "Each pulse, move up to 5 Poison stacks from yourself onto the foe as your 4-pulse Poison."),
                "minors": [
                    eff("Mạch Sạch Độc (Clean Veins)", "Clean Veins", "minor", "Your cleanses remove poison tags first and clear 2 extra stacks."),
                    eff("Biết Mình (Know Your Venom)", "Know Your Venom", "minor", "While you bear Poison, gain +15 Chaos resistance."),
                ],
            },
        ],
        "capstones": [
            cap("noc", "Huyết Tức Độc (Your Blood Is Poison)", "Your Blood Is Poison", "keystone",
                "Any hit landing on you applies 1 Poison stack (4 pulses) per 1% of max health taken.",
                "You cannot be healed by others' arts or pills."),
            cap("on_dich", "Vạn Độc Quy Tông (Ten Thousand Poisons Converge)", "Ten Thousand Poisons Converge", "keystone",
                "Each distinct poison-tagged status on the foe grants your over-time damage L4 +10 (your Poison also applies Paralytic).",
                "Your hit parts deal 50% of their normal damage."),
            cap("co", "Cổ Vương (Gu King)", "Gu King", "enabler",
                "Requires a Gu companion: raises its companion power share cap by 50%.",
                "You cannot slot more than 3 arts."),
            cap("on_dich", "Dịch Chủ (Plague Bearer)", "Plague Bearer", "keystone",
                "Plague returns 100% of cleansed Poison stacks instead of half (still once per batch).",
                "Returned batches last 1 pulse less, and your Poison deals 20% less."),
        ],
    },
    # 5. Hận Đạo (91-han.md)
    {
        "id": "han",
        "name": "Hận Đạo",
        "title": "Hận Hải Nan Điền",
        "gloss": "Hatred — a Sea of Hatred No One Can Fill",
        "summary": "Sworn Nemesis hunts, World Database grudge lists, retaliatory Vengeance scaling, deadly Blood Oaths, and heart-demon fueled qi.",
        "category": "soul",
        "accent": "#C44558",
        "req": {},
        "silhouette": "sil_han",
        "road_name": "Hận Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Kiến Hận Hải (Glimpse of Hatred)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "dao_tam", "khi_huyet_pct",
            "linh_luc_regen_pct", "pierce_pct", "status_resist_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "ke_thu", "name": "Kẻ Thù", "gloss": "the Nemesis",
                "small_name": "Túc Địch Khí", "small": [("attack_pct", [], 1.0), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Kẻ Thù Truyền Kiếp (Sworn Enemy)", [("attack_pct", [], 2.0)]),
                    ("Dao Săn Thù (Hunting Knife)", [("pierce_pct", [], 2.0)]),
                    ("Nhớ Dai (Long Memory)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Túc Địch (The Nemesis)", "The Nemesis", "major", "Name one World Database grudge as your Nemesis: against them gain L5 +40 and +20 pp pierce."),
                "minors": [
                    eff("Biết Tay (Know Their Ways)", "Know Their Ways", "minor", "Against your Nemesis, inspect their art slot order and guards before battle."),
                    eff("Bà Con Hắn (Their Kin)", "Their Kin", "minor", "Against members of your Nemesis's sect, gain L5 +12."),
                ],
            },
            {
                "id": "bao_thu", "name": "Báo Thù", "gloss": "Vengeance",
                "small_name": "Báo Thù Khí", "small": [("crit_damage_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Trả Nợ Máu (Repayment)", [("crit_damage_pct", [], 2.0)]),
                    ("Máu Trả Máu (Blood for Blood)", [("khi_huyet_pct", [], 2.0)]),
                    ("Món Nguội (Cold Dish)", [("attack_pct", [], 2.0)]),
                ],
                "major": eff("Báo Thù (Vengeance)", "Vengeance", "major", "For each 5% of max health the foe's own hits take from you this fight, gain L5 +5 against it (cap +25)."),
                "minors": [
                    eff("Nhớ Giọt Máu Đầu (First Blood Remembered)", "First Blood Remembered", "minor", "The first hit landing on you each fight grants L5 +15 for 5 s."),
                    eff("Lành Vì Hận (Spiteful Heal)", "Spiteful Heal", "minor", "Your leech is doubled against a foe that has crit you this fight."),
                ],
            },
            {
                "id": "ghi_han", "name": "Ghi Hận", "gloss": "Grudges",
                "small_name": "Sổ Oán Khí", "small": [("attack_pct", [], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Sổ Đen (Black Book)", [("attack_pct", [], 2.0)]),
                    ("Từng Cái Tên (Every Name)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Hận Kiên Nhẫn (Patient Grudge)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Danh Sách Thù (Grudge List)", "Grudge List", "major", "Every cultivator who defeated, robbed, or harmed your sect enters your list: deal L5 +20 against them."),
                "minors": [
                    eff("Vết Cũ (Old Wound)", "Old Wound", "minor", "Against a listed grudge foe, start the fight with 10% extra linh lực."),
                    eff("Rửa Hận (Settled Score)", "Settled Score", "minor", "Defeating a listed grudge foe removes 10 heart demon."),
                ],
            },
            {
                "id": "huyet_the", "name": "Huyết Thệ", "gloss": "Blood Oath",
                "small_name": "Huyết Thệ Khí", "small": [("khi_huyet_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Thề Máu (Oath in Blood)", [("khi_huyet_pct", [], 2.0)]),
                    ("Rạch Tay (Cut Palm)", [("attack_pct", [], 2.0)]),
                    ("Lời Thề Sắt (Unbreakable Vow)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Huyết Thệ (Blood Oath)", "Blood Oath", "major", "Swear to defeat a grudge within a year for +10% damage; failing costs 2 years lifespan and 30 heart demon."),
                "minors": [
                    eff("Bị Thề Ràng (Oath-Bound)", "Oath-Bound", "minor", "While under a Blood Oath, gain +5% max health."),
                    eff("Giữ Lời (Oath Kept)", "Oath Kept", "minor", "Fulfilling a Blood Oath grants a permanent +1% damage (cap +10%)."),
                ],
            },
            {
                "id": "han_y", "name": "Hận Ý", "gloss": "Hatred as Qi",
                "small_name": "Hận Ý Khí", "small": [("linh_luc_regen_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Hận Cháy (Burning Hate)", [("linh_luc_regen_pct", [], 2.0)]),
                    ("Hận Lạnh (Cold Hate)", [("attack_pct", [], 2.0)]),
                    ("Tâm Đen (Black Heart)", [("crit_damage_pct", [], 1.0), ("dao_tam", [], 1.0)]),
                ],
                "major": eff("Hận Hóa Khí (Hatred Is Qi)", "Hatred Is Qi", "major", "Gain +1% linh lực regeneration per 2 heart demon held (cap +40%)."),
                "minors": [
                    eff("Nhiên Liệu (Fuel)", "Fuel", "minor", "Heart demon from defeats is halved, and each defeat grants +1% permanent damage against that victor."),
                    eff("Trừng Mắt (Glare)", "Glare", "minor", "While you are below 50% health, the foe's accuracy is -5 pp."),
                ],
            },
        ],
        "capstones": [
            cap("ke_thu", "Thế Nhớ, Ta Nhớ (The World Remembers, and So Do You)", "The World Remembers, and So Do You", "keystone",
                "The Nemesis bonus rises to L5 +80.",
                "Against anyone other than your Nemesis or listed grudge foes, your hits deal 25% less (L2 -25)."),
            cap("bao_thu", "Hận Hải (A Sea of Hatred)", "A Sea of Hatred", "keystone",
                "Vengeance's cap rises to L5 +50.",
                "You cannot heal at all, leech included."),
            cap("ghi_han", "Vĩnh Bất Tha Thứ (Never Forgive)", "Never Forgive", "keystone",
                "Grudge List automatically includes anyone who has ever defeated you or forced you to flee.",
                "Your heart demon cannot fall below 50."),
        ],
    },
    # 6. Hiệp Đạo (81-hiep.md)
    {
        "id": "hiep",
        "name": "Hiệp Đạo",
        "title": "Hiệp Cốt",
        "gloss": "Chivalry — Bones of a Hero",
        "summary": "Formal challenge duels without pills or talismans, defending mortals and weak NPCs, heroic wandering quests, and intimidating renown.",
        "category": "life",
        "accent": "#D96B43",
        "req": {},
        "silhouette": "sil_hiep",
        "road_name": "Hiệp Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Kiến Hiệp Cốt (Glimpse of Chivalry)",
        "theme_stats": [
            "attack_pct", "block_rating", "co_duyen_pct", "crit_damage_pct",
            "dao_tam", "khi_huyet_pct", "khi_van", "mission_income_pct",
            "pierce_pct", "status_resist_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "chinh_nghia", "name": "Chính Nghĩa", "gloss": "Justice",
                "small_name": "Nghĩa Khí", "small": [("attack_pct", [], 1.0), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Lưỡi Công Lý (Just Blade)", [("attack_pct", [], 2.0)]),
                    ("Lòng Vững (Steady Heart)", [("status_resist_pct", [], 2.0)]),
                    ("Phẫn Nộ Chính Đáng (Righteous Anger)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Thế Thiên Hành Hiệp (Justice)", "Justice", "major", "Against wicked NPCs or killers of the weak, deal +25% damage and gain +10 pp pierce."),
                "minors": [
                    eff("Đứng Ra (Stand Up)", "Stand Up", "minor", "In event fights joined to defend someone, gain +10% max health."),
                    eff("Không Sợ Kẻ Mạnh (No Fear of the Strong)", "No Fear of the Strong", "minor", "Against a higher realm, heart demon from defeat is halved."),
                ],
            },
            {
                "id": "phu_nhuoc", "name": "Phù Nhược", "gloss": "Protecting the Weak",
                "small_name": "Hộ Nhược Khí", "small": [("khi_huyet_pct", [], 1.0), ("dao_tam", [], 1.0)],
                "notables": [
                    ("Khiên Kẻ Yếu (Shield of the Weak)", [("khi_huyet_pct", [], 2.0)]),
                    ("Tiếng Tốt (Good Name)", [("khi_van", [], 2.0)]),
                    ("Lưng Sắt (Iron Back)", [("block_rating", [], 2.0)]),
                ],
                "major": eff("Phù Nhược (Protect the Weak)", "Protect the Weak", "major", "Fights defending mortals or weaker NPCs grant double renown, +15% damage, and +0.2% permanent max health (cap +10%)."),
                "minors": [
                    eff("Làng Biết Ơn (Grateful Village)", "Grateful Village", "minor", "Villages you have defended offer free shelter and market discounts."),
                    eff("Khắc Kẻ Ức Hiếp (Bully's Bane)", "Bully's Bane", "minor", "Deal +20% damage against a foe two realms above its victim."),
                ],
            },
            {
                "id": "du_hiep", "name": "Du Hiệp", "gloss": "the Wandering Hero",
                "small_name": "Du Hiệp Khí", "small": [("travel_speed_pct", [], 1.0), ("mission_income_pct", [], 1.0)],
                "notables": [
                    ("Hiệp Khách Giang Hồ (Road Hero)", [("mission_income_pct", [], 2.0)]),
                    ("Đường Dài (Long Road)", [("travel_speed_pct", [], 2.0)]),
                    ("Rượu Và Kiếm (Wine and Sword)", [("attack_pct", [], 2.0)]),
                ],
                "major": eff("Hiệp Nghĩa Nhiệm Vụ (Hero's Quests)", "Hero's Quests", "major", "Each quest helping others grants +0.5% to one chosen stat permanently (cap +15%)."),
                "minors": [
                    eff("Có Tiếng Trên Đường (Known on the Road)", "Known on the Road", "minor", "Quest givers offer you upgraded rewards."),
                    eff("Đón Như Anh Hùng (Hero's Welcome)", "Hero's Welcome", "minor", "Inns are free in towns where you hold high renown."),
                ],
            },
            {
                "id": "quyet_dau", "name": "Quyết Đấu", "gloss": "the Duel",
                "small_name": "Quyết Đấu Khí", "small": [("attack_pct", [], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Kẻ Thách Đấu (Challenger)", [("attack_pct", [], 2.0)]),
                    ("Lưỡi Quyết Đấu (Duelist's Edge)", [("crit_damage_pct", [], 2.0)]),
                    ("Danh Dự Ràng Buộc (Honour Bound)", [("pierce_pct", [], 2.0)]),
                ],
                "major": eff("Quyết Đấu (The Duel)", "The Duel", "major", "In foreseen challenge duels, deal L5 +25 and the foe cannot use talismans or pills."),
                "minors": [
                    eff("Nhận Mọi Lời Thách (Accept Any Challenge)", "Accept Any Challenge", "minor", "Accepting a duel grants +5% damage for that fight."),
                    eff("Chiến Tích (Duel Record)", "Duel Record", "minor", "Each duel won awards +1 renown per realm of the foe."),
                ],
            },
            {
                "id": "danh_tieng", "name": "Danh Tiếng", "gloss": "Reputation",
                "small_name": "Hiệp Danh Khí", "small": [("co_duyen_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Đại Danh (Famous Name)", [("khi_van", [], 2.0)]),
                    ("Kiếm Đáng Sợ (Feared Sword)", [("attack_pct", [], 2.0)]),
                    ("Trong Sạch (Spotless)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Nghe Danh Mất Vía (Name That Breaks Nerve)", "Name That Breaks Nerve", "major", "Foes with less renown start the fight with -1% art speed per 100 renown gap (cap -15%)."),
                "minors": [
                    eff("Danh Đi Trước (Fame Travels)", "Fame Travels", "minor", "Your renown decays half as fast."),
                    eff("Huyền Thoại Sống (Living Legend)", "Living Legend", "minor", "At 1,000+ renown, gain +5% to all damage."),
                ],
            },
        ],
        "capstones": [
            cap("chinh_nghia", "Nghĩa Bất Dung Từ (Righteousness Answers)", "Righteousness Answers", "keystone",
                "Justice's bonus rises to +50%.",
                "You must answer every call for help in world events (you cannot refuse)."),
            cap("quyet_dau", "Thiên Hạ Đệ Nhất Kiếm Khách (Peerless Duelist)", "Peerless Duelist", "keystone",
                "The Duel's bonus rises to L5 +50.",
                "In ambush and blind fights, your hits deal 20% less."),
        ],
    },
    # 7. Hư Thực Đạo (14-hu-thuc.md)
    {
        "id": "hu_thuc",
        "name": "Hư Thực Đạo",
        "title": "Hư Hư Thực Thực",
        "gloss": "Empty and Full — Empty and Full, Full and Empty",
        "summary": "Cheap Feints that drain per-hit wards and bait counters, loaded true strikes, evasive afterimages, concealed display power, and feints turning real.",
        "category": "arts",
        "accent": "#8DA3C7",
        "req": {},
        "silhouette": "sil_hu_thuc",
        "road_name": "Hư Thực Lộ",
        "road_spec": [("crit_damage_pct", [], 2.0)],
        "start_name": "Kiến Hư Thực (Glimpse of Empty and Full)",
        "theme_stats": [
            "accuracy_pct", "art_cost_pct", "art_speed_pct", "attack_pct",
            "crit_chance_pct", "crit_damage_pct", "defense_pct", "escape_pct",
            "evade_pct",
        ],
        "facets": [
            {
                "id": "hu_chieu", "name": "Hư Chiêu", "gloss": "Feints",
                "small_name": "Hư Chiêu Khí", "small": [("art_cost_pct", [], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Tay Không (Empty Hand)", [("art_cost_pct", [], 2.0)]),
                    ("Lừa Nhanh (Quick Bluff)", [("art_speed_pct", [], 2.0)]),
                    ("Đánh Lạc (Misdirection)", [("evade_pct", [], 2.0)]),
                ],
                "major": eff("Hư Chiêu (Feint)", "Feint", "major", "Unlocks fast 1% qi Feint arts that count as hits for foe per-hit wards, on-hit triggers, and counters."),
                "minors": [
                    eff("Mồi (Bait)", "Bait", "minor", "Foe counter Effects fire on your feints and go on cooldown."),
                    eff("Dọa Suông (Empty Threat)", "Empty Threat", "minor", "Each feint that lands applies 1 Wind debuff stack for 4 pulses."),
                ],
            },
            {
                "id": "thuc_kich", "name": "Thực Kích", "gloss": "True Strikes",
                "small_name": "Thực Lực Khí", "small": [("attack_pct", [], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Đòn Thật (Real Blow)", [("attack_pct", [], 2.0)]),
                    ("Toàn Lực (Full Weight)", [("crit_damage_pct", [], 2.0)]),
                    ("Đường Thật (True Line)", [("accuracy_pct", [], 2.0)]),
                ],
                "major": eff("Thực Chiêu (The Real One)", "The Real One", "major", "Each feint landed adds L5 +6 to your next non-feint art hit (cap +48)."),
                "minors": [
                    eff("Sơ Hở Thực (Unguarded)", "Unguarded", "minor", "Your first non-feint hit after 2+ feints cannot be evaded."),
                    eff("Qua Kẽ Hở (Through the Gap)", "Through the Gap", "minor", "Your non-feint hits after a feint ignore 15 resistance points."),
                ],
            },
            {
                "id": "hu_anh", "name": "Hư Ảnh", "gloss": "False Images",
                "small_name": "Hư Ảnh Khí", "small": [("evade_pct", [], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Bước Ảo (Mirage Step)", [("evade_pct", [], 2.0)]),
                    ("Bóng Đôi (Double)", [("evade_pct", [], 1.0), ("art_speed_pct", [], 1.0)]),
                    ("Khói (Smoke)", [("escape_pct", [], 2.0)]),
                ],
                "major": eff("Tàn Ảnh (Afterimages)", "Afterimages", "major", "Each feint leaves an Image (cap 5, 4 s): +3 pp evade each; an evaded hit consumes one."),
                "minors": [
                    eff("Ảnh Kép (Shadow Double)", "Shadow Double", "minor", "Start each fight with 2 Images."),
                    eff("Ảnh Kích (Image Strike)", "Image Strike", "minor", "When an Image pops, your next feint's cooldown resets."),
                ],
            },
            {
                "id": "an_thuc", "name": "Ẩn Thực", "gloss": "Hidden Strength",
                "small_name": "Tàng Phong Khí", "small": [("attack_pct", [], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Áo Thường (Plain Robe)", [("attack_pct", [], 2.0)]),
                    ("Mặt Hiền (Humble Face)", [("defense_pct", [], 2.0)]),
                    ("Lực Lặng (Quiet Power)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Tàng Phong (Hide Your Strength)", "Hide Your Strength", "major", "Display power appears 40% lower; your first art hit each fight deals L5 +40."),
                "minors": [
                    eff("Bị Coi Thường (Underestimated)", "Underestimated", "minor", "Deal +10% damage against a foe at most one realm above you."),
                    eff("Lộ Diện (Reveal)", "Reveal", "minor", "After your first true strike, gain +5% to all combat stats for the fight."),
                ],
            },
            {
                "id": "hu_thuc_tuong_sinh", "name": "Hư Thực Tương Sinh", "gloss": "the Empty Becomes Full",
                "small_name": "Tương Sinh Khí", "small": [("attack_pct", [], 1.0), ("art_cost_pct", [], 1.0)],
                "notables": [
                    ("Chuyển Hóa (Turn)", [("attack_pct", [], 2.0)]),
                    ("Lấp Đầy (Fill)", [("art_cost_pct", [], 2.0)]),
                    ("Bất Ngờ (Surprise)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Hư Hóa Thực (Empty Becomes Full)", "Empty Becomes Full", "major", "Every 3rd feint fires a 60% damage copy of your strongest slotted art (once per 3 s)."),
                "minors": [
                    eff("Thực Hóa Hư (Full Becomes Empty)", "Full Becomes Empty", "minor", "Once every 10 s, an art the foe evades counts as a feint and feeds The Real One."),
                    eff("Thật Giả Khó Phân (Which Was Real)", "Which Was Real", "minor", "While holding 3+ Images, foe counters fire only on your feints."),
                ],
            },
        ],
        "capstones": [
            cap("hu_chieu", "Hư Thực Mạc Trắc (Which Blow Was Real)", "Which Blow Was Real", "keystone",
                "Up to 3 Feint arts take no art slot (free_slots[feint] +3).",
                "Your non-feint arts cost 30% more linh lực."),
            cap("thuc_kich", "Toàn Hư (All Empty)", "All Empty", "keystone",
                "The Real One's L5 stack bonus has no cap.",
                "You may slot at most 1 non-feint art."),
            cap("hu_anh", "Vạn Ảnh (Ten Thousand Images)", "Ten Thousand Images", "keystone",
                "Afterimages cap at 10 and may exceed evade_cap by 5 pp.",
                "Your max health is 25% lower."),
            cap("an_thuc", "Tàng Long (The Hidden Dragon)", "The Hidden Dragon", "keystone",
                "Hide Your Strength lowers display power by 80% and raises its first-art bonus to L5 +80.",
                "Your stat lines from all Daos count at 85%."),
        ],
    },
    # 8. Mộng Đạo (46-mong.md)
    {
        "id": "mong",
        "name": "Mộng Đạo",
        "title": "Hồ Điệp Mộng",
        "gloss": "Dream — the Butterfly Dream",
        "summary": "An opening 6-second Dream that rewinds half the damage taken, butterfly evade scaling, dreamscape grounds, health-loss swaps, and clean waking.",
        "category": "soul",
        "accent": "#B388D9",
        "req": {},
        "silhouette": "sil_mong",
        "road_name": "Mộng Lộ",
        "road_spec": [("soul_res_pct", [], 2.0)],
        "start_name": "Kiến Hồ Điệp Mộng (Glimpse of Dream)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "crit_chance_pct", "evade_pct",
            "formation_power_pct", "health_regen_pct", "khi_huyet_pct", "ngo_tinh",
            "soul_res_pct", "status_resist_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "mong", "name": "Mộng", "gloss": "Dream",
                "small_name": "Mộng Khí", "small": [("ngo_tinh", [], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Ngủ Say (Deep Sleep)", [("ngo_tinh", [], 2.0)]),
                    ("Giấc Êm (Sweet Dreams)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Gối Đá (Pillow Stone)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Nhập Mộng (The Dream)", "The Dream", "major", "Each fight starts with a 6 s Dream: no Down check during it, half lost health returns on waking, and damage dealt counts at 50%."),
                "minors": [
                    eff("Ngủ Không Mộng (Dreamless Rest)", "Dreamless Rest", "minor", "A night's sleep after a fight removes 3 heart demon."),
                    eff("Bài Học Trong Mơ (Dream Lesson)", "Dream Lesson", "minor", "Gain +5% seclusion progress in seasons with no fights."),
                ],
            },
            {
                "id": "ho_diep", "name": "Hồ Điệp", "gloss": "the Butterfly",
                "small_name": "Hồ Điệp Khí", "small": [("evade_pct", [], 1.0), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Phấn Cánh (Wing Dust)", [("evade_pct", [], 2.0)]),
                    ("Cánh Giấy (Paper Wings)", [("evade_pct", [], 1.0), ("art_speed_pct", [], 1.0)]),
                    ("Cánh Vẽ (Painted Wings)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Hồ Điệp Dực (Butterfly Wings)", "Butterfly Wings", "major", "During the Dream gain +20 pp evade; each evaded hit in the Dream grants +1 pp evade for the fight (cap +8)."),
                "minors": [
                    eff("Nhẹ Như Cánh (Light as a Wing)", "Light as a Wing", "minor", "Your evade counts double against the foe's first art each fight."),
                    eff("Vỗ Cánh (Wing Beat)", "Wing Beat", "minor", "After you evade, your next art costs 15% less linh lực."),
                ],
            },
            {
                "id": "thuc_mong", "name": "Thực Mộng", "gloss": "Dream into Real",
                "small_name": "Thực Mộng Khí", "small": [("status_resist_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Thật Hay Mơ (Which Is Real)", [("status_resist_pct", [], 2.0)]),
                    ("Tỉnh Mạnh (Wake Strong)", [("khi_huyet_pct", [], 2.0)]),
                    ("Lý Mộng (Dream Logic)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Trang Chu Mộng Điệp (Which One Is Dreaming)", "Which One Is Dreaming", "major", "Once per fight, swap the last 6 s of both sides' health losses up to 20% of the smaller max health."),
                "minors": [
                    eff("Nửa Tỉnh (Half-Awake)", "Half-Awake", "minor", "The Dream lasts 2 s longer."),
                    eff("Vết Thương Mơ (Dream Wound)", "Dream Wound", "minor", "Damage you deal during the Dream counts at 70% instead of 50%."),
                ],
            },
            {
                "id": "mong_canh", "name": "Mộng Cảnh", "gloss": "Dreamscape",
                "small_name": "Mộng Cảnh Khí", "small": [("formation_power_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Vườn Mơ (Dream Garden)", [("formation_power_pct", [], 2.0)]),
                    ("Sảnh Đổi (Shifting Halls)", [("evade_pct", [], 2.0)]),
                    ("Bậc Vô Tận (Endless Stair)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Mộng Cảnh (Dreamscape)", "Dreamscape", "major", "During the Dream, your hits gain L4 +15 (100% foreseen, 70% ambush, 50% blind)."),
                "minors": [
                    eff("Khí Buồn Ngủ (Drowsy Air)", "Drowsy Air", "minor", "During the Dream, the foe carries 2 Slowed Time stacks."),
                    eff("Cửa Mơ (Dream Door)", "Dream Door", "minor", "Your escape chance is +25% during the Dream."),
                ],
            },
            {
                "id": "tinh", "name": "Tỉnh", "gloss": "Waking",
                "small_name": "Tỉnh Mộng Khí", "small": [("status_resist_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Chuông Sớm (Morning Bell)", [("status_resist_pct", [], 2.0)]),
                    ("Khởi Đầu Mới (Fresh Start)", [("health_regen_pct", [], 2.0)]),
                    ("Tỉnh Dậy Ra Đòn (Wake Up Swinging)", [("attack_pct", [], 2.0)]),
                ],
                "major": eff("Tỉnh Mộng (Waking)", "Waking", "major", "When the Dream ends, cleanse every debuff and curse on you and empower your next 3 hits with L5 +25."),
                "minors": [
                    eff("Dậy Sớm (Rise Early)", "Rise Early", "minor", "When the Dream ends, restore 10% of max linh lực."),
                    eff("Rũ Bỏ (Shake It Off)", "Shake It Off", "minor", "When the Dream ends, strip the foe's largest buff pile gained during it."),
                ],
            },
        ],
        "capstones": [
            cap("mong", "Trường Mộng (The Long Dream)", "The Long Dream", "keystone",
                "The Dream lasts 10 s.",
                "Damage you deal during the Dream counts at 25%."),
            cap("thuc_mong", "Hồ Điệp Mộng (The Butterfly Dream)", "The Butterfly Dream", "keystone",
                "Which One Is Dreaming triggers twice per fight.",
                "Your max health is 25% lower."),
            cap("tinh", "Bất Tỉnh (Never Wake)", "Never Wake", "keystone",
                "A new 3 s Dream begins every 20 s.",
                "You cannot heal at all."),
        ],
    },
    # 9. Ngọc Đạo (24-ngoc.md) — Earth >= 30
    {
        "id": "ngoc",
        "name": "Ngọc Đạo",
        "title": "Ngọc Thanh",
        "gloss": "Jade — Jade Purity",
        "summary": "Chaos-stopping jade body shells, high-purity root payoffs, prismatic hit refraction, insight-recording jade slips, and carved jade vessels.",
        "category": "element",
        "accent": "#5CC9A8",
        "req": {"elements": {"tho": 30}},
        "silhouette": "sil_ngoc",
        "road_name": "Ngọc Lộ",
        "road_spec": [("status_resist_pct", [], 2.0)],
        "start_name": "Kiến Ngọc Thanh (Glimpse of Jade)",
        "theme_stats": [
            "accuracy_pct", "artifact_defense_pct", "artifact_power_pct", "attack_pct",
            "body_shield_pct", "crit_damage_pct", "cultivation_speed_pct", "element_affinity_pct",
            "ngo_tinh", "resist_pct", "soul_res_pct", "status_resist_pct",
            "than_thuc_cost_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "ngoc_the", "name": "Ngọc Thể", "gloss": "Jade Body",
                "small_name": "Ngọc Thể Khí", "small": [("body_shield_pct", [], 1.0), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Da Ngọc (Jade Skin)", [("body_shield_pct", [], 2.0)]),
                    ("Trong Suốt (Translucent)", [("soul_res_pct", [], 2.0)]),
                    ("Đá Mát (Cool Stone)", [("resist_pct", ["fire"], 2.0)]),
                ],
                "major": eff("Ngọc Bất Tỳ (Unflawed Shell)", "Unflawed Shell", "major", "While above 50% value, your body shield stops Chaos damage too at 50% share."),
                "minors": [
                    eff("Đánh Bóng (Polished)", "Polished", "minor", "Your body shield is 20% stronger while you carry no debuff."),
                    eff("Ngọc Cộng Minh (Jade Resonance)", "Jade Resonance", "minor", "When your body shield breaks, the attacker becomes Exposed for 1 pulse."),
                ],
            },
            {
                "id": "thuan_khiet", "name": "Thuần Khiết", "gloss": "Purity",
                "small_name": "Thuần Khiết Khí", "small": [("status_resist_pct", [], 1.0), ("element_affinity_pct", [], 1.0)],
                "notables": [
                    ("Ngọc Nước (Clear Water Jade)", [("status_resist_pct", [], 2.0)]),
                    ("Đơn Văn (Single Grain)", [("element_affinity_pct", [], 2.0)]),
                    ("Vô Nhiễm (Untouched)", [("status_resist_pct", [], 1.0), ("soul_res_pct", [], 1.0)]),
                ],
                "major": eff("Vô Hà (Flawless)", "Flawless", "major", "Gain L5 +1 per 2 purity above 60 (cap +20) and +50% element stack purity scaling."),
                "minors": [
                    eff("Bài Tạp (Reject the Impure)", "Reject the Impure", "minor", "Refuse the first 5 debuff stacks of each element placed on you each pulse."),
                    eff("Mạch Sạch (Clean Channels)", "Clean Channels", "minor", "Your cleanse effects remove 1 extra stack."),
                ],
            },
            {
                "id": "khuc_xa", "name": "Khúc Xạ", "gloss": "Refraction",
                "small_name": "Khúc Xạ Khí", "small": [("attack_pct", ["light"], 1.0), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Lăng Kính (Prism)", [("attack_pct", ["light"], 2.0)]),
                    ("Mài Mặt (Facet Cut)", [("crit_damage_pct", ["light"], 2.0)]),
                    ("Viền Cầu Vồng (Rainbow Edge)", [("element_affinity_pct", [], 1.0), ("attack_pct", ["light"], 1.0)]),
                ],
                "major": eff("Khúc Xạ (Refract)", "Refract", "major", "Hits above 5% of foe max health split into 3 hits of 36% each (108% total) for Effects and ward payments."),
                "minors": [
                    eff("Tán Quang (Scatter Light)", "Scatter Light", "minor", "Your Light crits apply Exposed for 1 pulse."),
                    eff("Xuyên Ngọc (Through Jade)", "Through Jade", "minor", "Your split hits ignore 10 resistance points."),
                ],
            },
            {
                "id": "ngoc_gian", "name": "Ngọc Giản", "gloss": "Jade Slips",
                "small_name": "Ngọc Giản Khí", "small": [("ngo_tinh", [], 1.0), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Kho Giản (Library of Slips)", [("ngo_tinh", [], 2.0)]),
                    # Half-share cultivation_speed_pct = 8 W / 2.2 = 3.6% <= 10.0% AC-DAO-26 cap
                    ("Chép Ngộ (Copied Insight)", [("ngo_tinh", [], 1.0), ("cultivation_speed_pct", [], 1.0)]),
                    ("Ấn Ghi (Seal of Record)", [("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Ghi Đạo (Record the Way)", "Record the Way", "major", "Buying a capstone in any Dao grants 2 free skill points (once per Dao)."),
                "minors": [
                    eff("Đọc Hai Lần (Read Twice)", "Read Twice", "minor", "Technique mastery from study is 15% faster while heart demon is below 20."),
                    eff("Giản Đi Đường (Slip for the Road)", "Slip for the Road", "minor", "Store one art seen in battle this season on a jade slip as a one-use talisman."),
                ],
            },
            {
                "id": "dieu_khac", "name": "Điêu Khắc", "gloss": "Carving",
                "small_name": "Điêu Khắc Khí", "small": [("artifact_power_pct", [], 1.0), ("than_thuc_cost_pct", [], 1.0)],
                "notables": [
                    ("Đục Tinh (Fine Chisel)", [("artifact_power_pct", [], 2.0)]),
                    ("Ngọc Nhẹ (Light Jade)", [("than_thuc_cost_pct", [], 2.0)]),
                    ("Ngọc Bội Hộ (Carved Ward)", [("artifact_defense_pct", [], 2.0)]),
                ],
                "major": eff("Ngọc Khí (Jade Vessel)", "Jade Vessel", "major", "Equipped jade artifacts add +1 element purity each for stack scaling (cap +15)."),
                "minors": [
                    eff("Thớ Mịn (Smooth Grain)", "Smooth Grain", "minor", "Jade artifact actives cost 20% less linh lực."),
                    eff("Ngọc Phù (Talisman of Jade)", "Talisman of Jade", "minor", "Talismans inscribed on jade slips gain +1 stock."),
                ],
            },
        ],
        "capstones": [
            cap("thuan_khiet", "Hoàn Mỹ (Flawless Perfection)", "Flawless Perfection", "keystone",
                "You are immune to curses while above 70% health.",
                "Your max health is 15% lower."),
            cap("thuan_khiet", "Ngọc Thanh (Jade Purity)", "Jade Purity", "keystone",
                "Element stacks of your second-highest element use your highest root purity.",
                "You may hold buff stacks of only two elements."),
            cap("khuc_xa", "Thiên Diện Ngọc (The Thousand-Facet Gem)", "The Thousand-Facet Gem", "keystone",
                "Refract splits into 5 hits of 22% each (110% total).",
                "Your crits deal 30% less extra damage."),
            cap("ngoc_the", "Ninh Vi Ngọc Toái (Better Broken Jade)", "Better Broken Jade", "keystone",
                "Once per fight, refuse Down at 1 health and shatter for 20% of your max health as Light trigger damage.",
                "You cannot escape."),
        ],
    },
    # 10. Thái Âm Đạo (03-thai-am.md)
    {
        "id": "thai_am",
        "name": "Thái Âm Đạo",
        "title": "Quảng Hàn",
        "gloss": "Great Moon — the Moon Palace",
        "summary": "Four-phase 24-second lunar cycles, Cold-and-Light Moonlight synergy, Water tide amplification, night blooms, and borrowed enemy buffs.",
        "category": "heaven",
        "accent": "#9FB8E3",
        "req": {},
        "silhouette": "sil_thai_am",
        "road_name": "Thái Âm Lộ",
        "road_spec": [("attack_pct", ["cold"], 1.0), ("attack_pct", ["light"], 1.0)],
        "start_name": "Kiến Quảng Hàn (Glimpse of the Great Moon)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "evade_pct", "health_regen_pct",
            "linh_luc_pct", "linh_luc_regen_pct", "resist_pen_pct", "soul_res_pct",
            "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "nguyet_tuong", "name": "Nguyệt Tướng", "gloss": "Phases",
                "small_name": "Nguyệt Tướng Khí", "small": [("attack_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Trăng Khuyết (Crescent)", [("attack_pct", [], 2.0)]),
                    ("Bán Nguyệt (Half Moon)", [("evade_pct", [], 2.0)]),
                    ("Mặt Trăng (Moon Face)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Nguyệt Tướng (Phases of the Moon)", "Phases of the Moon", "major", "24 s lunar cycle: New (+15 pp evade), Waxing (+1 Ice/hit), Full (L5 +40), Waning (4% leech)."),
                "minors": [
                    eff("Âm Lịch (Moon Calendar)", "Moon Calendar", "minor", "Choose which lunar phase the fight starts in."),
                    eff("Rằm Dài (Full Moon Longer)", "Full Moon Longer", "minor", "Full lasts 8 s and New lasts 4 s."),
                ],
            },
            {
                "id": "nguyet_quang", "name": "Nguyệt Quang", "gloss": "Moonlight",
                "small_name": "Nguyệt Quang Khí", "small": [("attack_pct", ["cold"], 1.0), ("attack_pct", ["light"], 1.0)],
                "notables": [
                    ("Ánh Bạc (Silver Light)", [("attack_pct", ["cold"], 1.0), ("attack_pct", ["light"], 1.0)]),
                    ("Sáng Lạnh (Cold Glow)", [("stack_effect_pct", ["bang", "debuff"], 2.0)]),
                    ("Tia Trăng (Moon Beam)", [("resist_pen_pct", ["light"], 1.0), ("resist_pen_pct", ["cold"], 1.0)]),
                ],
                "major": eff("Nguyệt Quang (Moonlight)", "Moonlight", "major", "Your Cold crits apply Exposed for 1 pulse; your Light hits apply 2 Ice stacks."),
                "minors": [
                    eff("Ánh Nhạt (Pale Light)", "Pale Light", "minor", "Your Light hits convert 25% to Cold."),
                    eff("Sương Trăng (Moon Frost)", "Moon Frost", "minor", "Targets bearing 20+ Ice stacks take L5 +12 from your Light hits."),
                ],
            },
            {
                "id": "trieu_tich", "name": "Triều Tịch", "gloss": "Tides",
                "small_name": "Nguyệt Triều Khí", "small": [("stack_effect_pct", ["thuy", "buff"], 1.0), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("Triều Trăng (Moon Tide)", [("stack_effect_pct", ["thuy", "buff"], 2.0)]),
                    ("Lực Hút (Pull)", [("linh_luc_regen_pct", [], 2.0)]),
                    ("Triều Kém (Neap)", [("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Nguyệt Dẫn Triều (Moon Pulls the Sea)", "Moon Pulls the Sea", "major", "During Full, your Water buff stacks count triple; during New, double your linh lực regeneration."),
                "minors": [
                    eff("Quà Triều Rút (Ebb Gift)", "Ebb Gift", "minor", "When Waning ends, gain 10 Water buff stacks for 12 pulses."),
                    eff("Triều Cường Rằm (Spring Tide)", "Spring Tide", "minor", "With Water root >= 30, Full lasts 2 s longer."),
                ],
            },
            {
                "id": "da_hoa", "name": "Dạ Hoa", "gloss": "Night Bloom",
                "small_name": "Dạ Hoa Khí", "small": [("health_regen_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Quỳnh Hoa (Night-Blooming Cereus)", [("health_regen_pct", [], 2.0)]),
                    ("Cánh Nửa Đêm (Midnight Petal)", [("attack_pct", [], 2.0)]),
                    ("Hoa Nhạt (Pale Bloom)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Dạ Hoa Khai (Bloom at Night)", "Bloom at Night", "major", "Each Full phase lived through adds L5 +15 (cap +45) and +10% regeneration (cap +30%)."),
                "minors": [
                    eff("Dạ Chiến (Night Fight)", "Night Fight", "minor", "Fights at night begin in Full and Full lasts 2 s longer."),
                    eff("Phù Dung Sớm Nở (Brief Beauty)", "Brief Beauty", "minor", "Bloom at Night's bonus doubles for the first 6 s after each lunar cycle."),
                ],
            },
            {
                "id": "kinh_nguyet", "name": "Kính Nguyệt", "gloss": "Borrowed Light",
                "small_name": "Kính Nguyệt Khí", "small": [("soul_res_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Trăng Gương (Mirror Moon)", [("soul_res_pct", [], 2.0)]),
                    ("Ánh Phản (Reflected Light)", [("evade_pct", [], 2.0)]),
                    ("Gương Bạc (Silver Mirror)", [("attack_pct", ["light"], 2.0)]),
                ],
                "major": eff("Tá Quang (Borrowed Light)", "Borrowed Light", "major", "Every 3 s, copy 25% of the foe's largest element buff pile as your own 6-pulse batch."),
                "minors": [
                    eff("Trăng Soi (Moon Reflects)", "Moon Reflects", "minor", "Exposed and Sundered on you last 1 pulse less (minimum 1)."),
                    eff("Mượn Ánh Mà Tròn (Waxing on Their Light)", "Waxing on Their Light", "minor", "While holding borrowed stacks, your hits gain L5 +10."),
                ],
            },
        ],
        "capstones": [
            cap("nguyet_tuong", "Dạ Dạ Mãn Nguyệt (The Full Moon Every Night)", "The Full Moon Every Night", "keystone",
                "The lunar cycle runs 12 s Full and 12 s New, skipping Waxing and Waning.",
                "During New, your hits deal 30% less (L2 -30)."),
            cap("nguyet_quang", "Quảng Hàn Cung (Moon Palace)", "Moon Palace", "keystone",
                "Moonlight applies Exposed on every Cold hit (once per 2 s), not only crits.",
                "Your Light hits deal 30% less (L2 -30)."),
            cap("kinh_nguyet", "Nguyệt Vô Tự Quang (The Moon Has No Light of Its Own)", "The Moon Has No Light of Its Own", "keystone",
                "Borrowed Light copies 60% of the foe's largest buff pile.",
                "You cannot gain buff stacks except by borrowing."),
            cap("da_hoa", "Trường Dạ (Endless Night)", "Endless Night", "keystone",
                "The lunar cycle speeds up to 16 s (4 s per phase), reaching Full three times by 48 s.",
                "Your Full phases last only 3 s."),
        ],
    },
    # 11. Thể Đạo (36-the.md)
    {
        "id": "the",
        "name": "Thể Đạo",
        "title": "Bất Diệt Thể",
        "gloss": "Body — the Undying Body",
        "summary": "Double-blocking Bronze Skin, regenerating Iron Bones, poison-purging Jade Marrow, max-health Giant strikes, and gearless Bare-Hand mastery.",
        "category": "defense",
        "accent": "#B87A4E",
        "req": {},
        "silhouette": "sil_the",
        "road_name": "Thể Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Kiến Bất Diệt Thể (Glimpse of Body)",
        "theme_stats": [
            "attack_pct", "block_rating", "body_shield_pct", "crit_damage_pct",
            "health_regen_pct", "khi_huyet_pct", "resist_pct", "status_resist_pct",
            "timer_resist_pct",
        ],
        "facets": [
            {
                "id": "dong_bi", "name": "Đồng Bì", "gloss": "Bronze Skin",
                "small_name": "Đồng Bì Khí", "small": [("block_rating", [], 1.0), ("resist_pct", ["physical"], 1.0)],
                "notables": [
                    ("Da Đồng (Bronze Hide)", [("block_rating", [], 2.0)]),
                    ("Dạn Dày (Weathered)", [("resist_pct", ["physical"], 2.0)]),
                    ("Da Vang (Ringing Skin)", [("resist_pct", ["force"], 2.0)]),
                ],
                "major": eff("Đồng Thân (Bronze Body)", "Bronze Body", "major", "Hits reduced more than half by your block are reduced by your block a second time."),
                "minors": [
                    eff("Da Dày (Thick-Skinned)", "Thick-Skinned", "minor", "Gain +15 block rating while above 70% health."),
                    eff("Nhún Vai (Shrug Off)", "Shrug Off", "minor", "Your block reduces Burn ticks by 2% per point."),
                ],
            },
            {
                "id": "thiet_cot", "name": "Thiết Cốt", "gloss": "Iron Bones",
                "small_name": "Thiết Cốt Khí", "small": [("body_shield_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Khung Sắt (Iron Frame)", [("body_shield_pct", [], 2.0)]),
                    ("Xương Đặc (Dense Bone)", [("khi_huyet_pct", [], 1.0), ("timer_resist_pct", [], 1.0)]),
                    ("Không Cong (Unbending)", [("resist_pct", ["force"], 2.0)]),
                ],
                "major": eff("Thiết Cốt (Iron Bones)", "Iron Bones", "major", "Body shield scales +1% per căn cốt above 30 (cap +40%) and regenerates 2% each pulse."),
                "minors": [
                    eff("Khung Cứng (Hard Frame)", "Hard Frame", "minor", "Gain +50 timer_resist_pct, halving delays, Slowed Time, and Weighed on you."),
                    eff("Cốt Ca (Bone Song)", "Bone Song", "minor", "While your body shield is full, your basic attack deals L5 +15."),
                ],
            },
            {
                "id": "ngoc_tuy", "name": "Ngọc Tủy", "gloss": "Jade Marrow",
                "small_name": "Ngọc Tủy Khí", "small": [("health_regen_pct", [], 1.0), ("resist_pct", ["chaos"], 1.0)],
                "notables": [
                    ("Tủy Ngọc (Jade Marrow)", [("health_regen_pct", [], 2.0)]),
                    ("Máu Sạch (Clean Blood)", [("resist_pct", ["chaos"], 2.0)]),
                    ("Thân Tịnh (Purified Body)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Tủy Tịnh (Marrow Cleanses)", "Marrow Cleanses", "major", "Each pulse your regeneration heals you, cleanse 1 Poison or Corpse Rot stack (2 at 0.3+ pp regen)."),
                "minors": [
                    eff("Tủy Trong (Clear Marrow)", "Clear Marrow", "minor", "Gain +15 Chaos resistance while your body shield holds."),
                    eff("Xuân Bất Tận (Endless Spring)", "Endless Spring", "minor", "Your health regeneration ignores Stagnation below 30 stacks."),
                ],
            },
            {
                "id": "cu_nhan", "name": "Cự Nhân", "gloss": "the Giant",
                "small_name": "Cự Nhân Khí", "small": [("khi_huyet_pct", [], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Cao Lớn (Towering)", [("khi_huyet_pct", [], 2.0)]),
                    ("Nắm Đấm Nặng (Heavy Fist)", [("attack_pct", ["physical"], 2.0)]),
                    ("Huyết Khổng Lồ (Titan's Blood)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Cự Lực (Giant's Strength)", "Giant's Strength", "major", "Your Physical hits add flat damage equal to 1% of your max health before layers."),
                "minors": [
                    eff("Thân To (Big Frame)", "Big Frame", "minor", "Max health increases by +1% per căn cốt above 40 (cap +10%)."),
                    eff("Sải Bước (Stride)", "Stride", "minor", "Basic attack cooldown shortens by 0.1 s per 20% max health above realm base (cap -0.3 s)."),
                ],
            },
            {
                "id": "khong_thu", "name": "Không Thủ", "gloss": "Bare Hands",
                "small_name": "Không Thủ Khí", "small": [("attack_pct", ["basic"], 1.0), ("block_rating", [], 1.0)],
                "notables": [
                    ("Quyền Sắt (Iron Fist)", [("attack_pct", ["basic"], 2.0)]),
                    ("Đốt Tay (Knuckle)", [("attack_pct", ["basic"], 1.0), ("crit_damage_pct", ["physical"], 1.0)]),
                    ("Tay Che (Guard Hand)", [("block_rating", [], 2.0)]),
                ],
                "major": eff("Nhục Thân Thắng Bảo (Flesh Beats Treasure)", "Flesh Beats Treasure", "major", "Each empty artifact slot grants your basic attack L5 +12 (cap +48) and +10 block rating."),
                "minors": [
                    eff("Nhịp Quyền (Fist Rhythm)", "Fist Rhythm", "minor", "Consecutive basic attacks add L5 +3 to the next (cap +15, lost after 2 s)."),
                    eff("Vật (Grapple)", "Grapple", "minor", "Your basic attack applies 1 Earth debuff stack for 4 pulses."),
                ],
            },
        ],
        "capstones": [
            cap("ngoc_tuy", "Bất Diệt Thể (The Undying Body)", "The Undying Body", "keystone",
                "Your health regeneration lines count +50%.",
                "You cannot be healed by arts or pills."),
            cap("khong_thu", "Nhục Thân Thành Thánh (Flesh Made Saint)", "Flesh Made Saint", "keystone",
                "Your body counts as a top-quality weapon and armour artifact of your realm for L3 (replaces empty-slot major).",
                "You cannot equip any artifact."),
            cap("dong_bi", "Đồng Sơn (Bronze Mountain)", "Bronze Mountain", "keystone",
                "Bronze Body triggers on any hit reduced by your block.",
                "Your art speed is -30%."),
            cap("cu_nhan", "Khổng Lồ (Titan)", "Titan", "keystone",
                "Giant's Strength scales at 2% of max health instead of 1%.",
                "Your health regeneration is halved (dampened by 100)."),
        ],
    },
    # 12. Thiên Đạo (86-thien.md)
    {
        "id": "thien_dao",
        "name": "Thiên Đạo",
        "title": "Thiên Đạo Vô Thân",
        "gloss": "Heaven's Law — Heaven Has No Favourites",
        "summary": "Mutual pre-fight Heaven's Rules, impartial outlier clipping, Thunder-and-Light punishment for rule-breakers, cleanse-locked Laws, and acting for Heaven.",
        "category": "rules",
        "accent": "#D6C98E",
        "req": {},
        "silhouette": "sil_thien_dao",
        "road_name": "Thiên Lộ",
        "road_spec": [("status_resist_pct", [], 2.0)],
        "start_name": "Kiến Thiên Đạo (Glimpse of Heaven's Law)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "dao_tam", "defense_pct",
            "khi_van", "mission_income_pct", "resist_pct", "soul_res_pct",
            "status_duration_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "thien_quy", "name": "Thiên Quy", "gloss": "Heaven's Rules",
                "small_name": "Thiên Quy Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Thiên Lệnh (Edict)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Trật Tự (Order)", [("defense_pct", [], 2.0)]),
                    ("Chừng Mực (Measured)", [("resist_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Quy (Heaven's Rule)", "Heaven's Rule", "major", "Before battle choose one binding Rule (No Mending, Measured Stacks, Measured Haste, or No Refusal) applied to both sides."),
                "minors": [
                    eff("Thiên Chứng (Witnessed)", "Witnessed", "minor", "Your Rule's curse lasts 1 pulse longer (clamped 1-5)."),
                    eff("Tinh Thần Luật (Spirit of the Law)", "Spirit of the Law", "minor", "While the foe carries a curse of yours, your hits deal L5 +10."),
                ],
            },
            {
                "id": "cong_bang", "name": "Công Bằng", "gloss": "Impartial",
                "small_name": "Công Bằng Khí", "small": [("resist_pct", [], 1.0), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Cân Bằng (Even Scales)", [("resist_pct", [], 2.0)]),
                    ("Công Lý Mù (Blind Justice)", [("status_resist_pct", [], 2.0)]),
                    ("Vô Tư (No Favour)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Đạo Vô Thân (Heaven Is Impartial)", "Heaven Is Impartial", "major", "For each damage layer where the foe exceeds yours by 30%+, gain L5 +5 (cap +20)."),
                "minors": [
                    eff("Ngang Hàng (Equal Footing)", "Equal Footing", "minor", "The foe's crit chance cannot exceed yours by more than 10 pp."),
                    eff("Cùng Gánh (Shared Burden)", "Shared Burden", "minor", "The foe's buff stacks cannot exceed yours by more than 50."),
                ],
            },
            {
                "id": "thien_phat", "name": "Thiên Phạt", "gloss": "Heaven's Punishment",
                "small_name": "Thiên Phạt Khí", "small": [("attack_pct", ["lightning"], 1.0), ("attack_pct", ["light"], 1.0)],
                "notables": [
                    ("Trừng Phạt (Smite)", [("attack_pct", ["lightning"], 2.0)]),
                    ("Ánh Phán (Judgement Light)", [("attack_pct", ["light"], 2.0)]),
                    ("Kẻ Trừng (Punisher)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Phạt (Heaven's Punishment)", "Heaven's Punishment", "major", "Gain L5 +12 (cap +48) per heaven-breaking offence the foe commits (Down refusal, blood cast, 50+ stacks, forbidden art, Corpse Rot)."),
                "minors": [
                    eff("Lôi Cho Kẻ Ác (Lightning for the Wicked)", "Lightning for the Wicked", "minor", "Your hits apply 2 Thunder debuff stacks for 4 pulses to demonic foes."),
                    eff("Không Cơ Hội Hai (No Second Chance)", "No Second Chance", "minor", "A foe that refused Down against you takes 20% more damage for the rest of the fight."),
                ],
            },
            {
                "id": "phap_tac", "name": "Pháp Tắc", "gloss": "Laws",
                "small_name": "Pháp Tắc Khí", "small": [("defense_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Luật Trời (Law of Heaven)", [("defense_pct", [], 2.0)]),
                    ("Luật Đất (Law of Earth)", [("attack_pct", [], 2.0)]),
                    ("Tiền Lệ (Precedent)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Luật Chữ Đen (Black-Letter Law)", "Black-Letter Law", "major", "Curses you apply cannot be cleansed during their first 2 pulses and ignore 25 pp status resistance."),
                "minors": [
                    eff("Tuân Luật (Lawful)", "Lawful", "minor", "Tag-targeting curses cannot affect you during the first 10 s of battle."),
                    eff("Đúng Luật (By the Book)", "By the Book", "minor", "Gain +5% combat stats while the foe has not yet used its Down refusal."),
                ],
            },
            {
                "id": "thay_troi", "name": "Thay Trời", "gloss": "Acting for Heaven",
                "small_name": "Thiên Mệnh Khí", "small": [("dao_tam", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Thiên Mệnh (Mandate)", [("khi_van", [], 2.0)]),
                    ("Đao Phủ Trời (Executioner of Heaven)", [("attack_pct", [], 2.0)]),
                    ("Tên Đáng Sợ (Feared Name)", [("mission_income_pct", [], 1.0), ("defense_pct", [], 1.0)]),
                ],
                "major": eff("Thế Thiên Hành Đạo (Act for Heaven)", "Act for Heaven", "major", "Defeating a wicked NPC grants renown, Merit, and a one-season fortune bonus."),
                "minors": [
                    eff("Sứ Giả Trời (Heaven's Envoy)", "Heaven's Envoy", "minor", "Righteous sects offer you discounted market prices."),
                    eff("Tòa Phán (Judgement Seat)", "Judgement Seat", "minor", "In punishment event fights you initiated, your hits deal +10% damage."),
                ],
            },
        ],
        "capstones": [
            cap("thien_quy", "Ngã Tức Thiên Pháp (You Are the Law in This Fight)", "You Are the Law in This Fight", "keystone",
                "Choose two Heaven's Rules; the second binds only the foe.",
                "Your hits deal 20% less (L2 -20)."),
            cap("phap_tac", "Cải Pháp (Rewrite a Law)", "Rewrite a Law", "keystone",
                "Shift one combat constant (cooldown_min, soul_lockout, trigger_depth, cleanse_share, or stack cap) 10% in your favour.",
                "Your hits deal 15% less (L2 -15)."),
            cap("cong_bang", "Thiên Địa Bất Nhân (Heaven Has No Favourites)", "Heaven Has No Favourites", "keystone",
                "Heaven Is Impartial clips every foe damage layer above 1.1x your own.",
                "Your own layers above 1.1x the foe's are clipped the same way."),
            cap("thien_phat", "Phán Lôi (Thunder of Judgement)", "Thunder of Judgement", "keystone",
                "Heaven's Punishment's cap rises to L5 +60.",
                "Against a foe breaking no order, your hits deal 25% less."),
        ],
    },
    # 13. Tửu Đạo (69-tuu.md)
    {
        "id": "tuu",
        "name": "Tửu Đạo",
        "title": "Túy Tiên",
        "gloss": "Wine — the Drunken Immortal",
        "summary": "Tipsiness-fueled Drunken Fist evasion and counters, brewed spirit wines, Fire-breathing liquor burns, carefree revelry, and heavy-drinking power.",
        "category": "life",
        "accent": "#D98A3C",
        "req": {},
        "silhouette": "sil_tuu",
        "road_name": "Tửu Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Kiến Túy Tiên (Glimpse of Wine)",
        "theme_stats": [
            "alchemy_success", "attack_pct", "crit_damage_pct", "evade_pct",
            "health_regen_pct", "khi_huyet_pct", "linh_luc_pct", "pill_effect_pct",
            "resist_pct", "stack_effect_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "tuy_quyen", "name": "Túy Quyền", "gloss": "Drunken Fist",
                "small_name": "Túy Quyền Khí", "small": [("evade_pct", [], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Bước Loạng Choạng (Stagger Step)", [("evade_pct", [], 2.0)]),
                    ("Quyền Lười (Lazy Fist)", [("attack_pct", ["physical"], 2.0)]),
                    ("Chén Đổ (Spilled Cup)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Túy Quyền (Drunken Fist)", "Drunken Fist", "major", "Gain +1 pp evade per Tipsiness (cap +15); each evade fires a basic counter hit (once per 1 s)."),
                "minors": [
                    eff("Lảo Đảo (Wobble)", "Wobble", "minor", "Gain +5 pp evade while Tipsiness is 5+."),
                    eff("Ngã Rồi Dậy (Fall and Rise)", "Fall and Rise", "minor", "Every 10th Tipsiness gained in battle delays your next art 1 s and grants L5 +20 to the one after."),
                ],
            },
            {
                "id": "u_ruou", "name": "Ủ Rượu", "gloss": "Brewing",
                "small_name": "Ủ Rượu Khí", "small": [("pill_effect_pct", [], 1.0), ("alchemy_success", [], 1.0)],
                "notables": [
                    ("Vò Cũ (Old Jar)", [("pill_effect_pct", [], 2.0)]),
                    ("Hạt Linh (Spirit Grain)", [("alchemy_success", [], 2.0)]),
                    ("Hồ Lô Rượu (Wine Gourd)", [("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Linh Tửu (Spirit Wine)", "Spirit Wine", "major", "Brew and drink up to 3 spirit wines before battle: each adds 5 Tipsiness and +8% to a chosen combat stat."),
                "minors": [
                    eff("Năm Rượu Ngon (Good Year)", "Good Year", "minor", "Wines aged at least one year grant +50% stronger buffs."),
                    eff("Hồ Lô Bên Hông (Gourd at the Hip)", "Gourd at the Hip", "minor", "Sip during battle to gain +1 Tipsiness every 5 s."),
                ],
            },
            {
                "id": "hoa_tuu", "name": "Hỏa Tửu", "gloss": "Fire Wine",
                "small_name": "Hỏa Tửu Khí", "small": [("attack_pct", ["fire"], 1.0), ("stack_effect_pct", ["hoa", "debuff"], 1.0)],
                "notables": [
                    ("Rượu Cháy (Burning Liquor)", [("attack_pct", ["fire"], 2.0)]),
                    ("Thở Lửa (Firebreath)", [("stack_effect_pct", ["hoa", "debuff"], 2.0)]),
                    ("Bụng Ấm (Warm Belly)", [("resist_pct", ["fire"], 2.0)]),
                ],
                "major": eff("Phun Lửa (Breathe Fire)", "Breathe Fire", "major", "Convert 1% of hits to Fire per Tipsiness (cap 25%) and apply 1 Burn per 5 Tipsiness on Fire hits."),
                "minors": [
                    eff("Chén Lửa (Flaming Cup)", "Flaming Cup", "minor", "Your first Fire art each fight applies 10 Burn stacks."),
                    eff("Cồn Cháy (Alcohol Burns)", "Alcohol Burns", "minor", "Burn you apply lasts 1 pulse longer while Tipsiness is 10+."),
                ],
            },
            {
                "id": "cuong_hoan", "name": "Cuồng Hoan", "gloss": "Revelry",
                "small_name": "Cuồng Hoan Khí", "small": [("tam_ma_resist_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Lòng Vui Say (Merry Heart)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Tiệc (Feast)", [("health_regen_pct", [], 2.0)]),
                    ("Ca Và Rượu (Song and Wine)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Say Là Ngộ (Drunk Is Enlightened)", "Drunk Is Enlightened", "major", "Heart demon decays 2/week while drinking, and once per season a drunken night may grant a comprehension insight."),
                "minors": [
                    eff("Bạn Nhậu (Good Company)", "Good Company", "minor", "Taverns reveal one extra rumour."),
                    eff("Can Đảm Nhờ Rượu (Liquid Courage)", "Liquid Courage", "minor", "Fear effects do nothing to you while Tipsiness is 5+."),
                ],
            },
            {
                "id": "say_mem", "name": "Say Mèm", "gloss": "Hangover",
                "small_name": "Say Mèm Khí", "small": [("attack_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Chén Cuối (Last Round)", [("attack_pct", [], 2.0)]),
                    ("Gan Sắt (Iron Liver)", [("khi_huyet_pct", [], 2.0)]),
                    ("Mắt Lờ Đờ (Bleary Eyes)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Say Khướt (Drink Deep)", "Drink Deep", "major", "Drink up to 6 wines (30 Tipsiness): each point above 15 grants L5 +3, with a 3-day -10% hangover after battle."),
                "minors": [
                    eff("Giải Rượu Bằng Rượu (Hair of the Dog)", "Hair of the Dog", "minor", "Drinking another wine cures your hangover immediately."),
                    eff("Say Bất Tỉnh (Blackout)", "Blackout", "minor", "At 30 Tipsiness, the foe's first crit against you each fight misses."),
                ],
            },
        ],
        "capstones": [
            cap("tuy_quyen", "Túy Tiên (Drunken Immortal)", "Drunken Immortal", "keystone",
                "Drunken Fist's evade cap rises to +25 pp.",
                "Your arts fumble every 5th Tipsiness point instead of every 10th."),
            cap("u_ruou", "Thiên Bôi Bất Túy (A Thousand Cups Never Drunk)", "A Thousand Cups Never Drunk", "keystone",
                "Tipsiness never fumbles your arts.",
                "Tipsiness caps at 20."),
            cap("hoa_tuu", "Hỏa Hồ Lô (The Burning Gourd)", "The Burning Gourd", "keystone",
                "Breathe Fire converts 2% per Tipsiness (cap 50%).",
                "Your heals are halved."),
        ],
    },
    # 14. Vụ Đạo (23-vu.md) — Water >= 30
    {
        "id": "vu",
        "name": "Vụ Đạo",
        "title": "Yên Vũ",
        "gloss": "Mist — Misty Rain",
        "summary": "Re-veiling ambush shrouds, blinding Cold Mist fog, cloud-walking escapes, untouched Dew regeneration, and linh lực-draining Drowning.",
        "category": "element",
        "accent": "#86B4C9",
        "req": {"elements": {"thuy": 30}},
        "silhouette": "sil_vu",
        "road_name": "Vụ Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Kiến Yên Vũ (Glimpse of Mist)",
        "theme_stats": [
            "attack_pct", "crit_chance_pct", "escape_pct", "evade_pct",
            "health_regen_inc_pct", "health_regen_pct", "linh_luc_regen_pct",
            "stack_duration_pct", "stack_effect_pct", "status_duration_pct",
            "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "man_suong", "name": "Màn Sương", "gloss": "the Veil",
                "small_name": "Màn Sương Khí", "small": [("evade_pct", [], 1.0), ("escape_pct", [], 1.0)],
                "notables": [
                    ("Sương Dày (Thick Fog)", [("evade_pct", [], 2.0)]),
                    ("Bóng Mờ (Ghost Shape)", [("evade_pct", [], 1.0), ("crit_chance_pct", [], 1.0)]),
                    ("Lối Ẩn (Hidden Road)", [("escape_pct", [], 2.0)]),
                ],
                "major": eff("Nhập Vụ (Into the Mist)", "Into the Mist", "major", "Start battle Veiled (-25 pp foe accuracy); your first hit breaks it and you re-veil after 8 s untouched."),
                "minors": [
                    eff("Vụ Bộ (Mist Step)", "Mist Step", "minor", "When you evade, gain +10 pp evade for 1 pulse."),
                    eff("Che Phủ (Shroud)", "Shroud", "minor", "Your first art each fight cannot be evaded."),
                ],
            },
            {
                "id": "han_vu", "name": "Hàn Vụ", "gloss": "Cold Mist",
                "small_name": "Hàn Vụ Khí", "small": [("stack_effect_pct", ["bang", "debuff"], 1.0), ("attack_pct", ["cold"], 1.0)],
                "notables": [
                    ("Sương Buốt (Freezing Fog)", [("stack_effect_pct", ["bang", "debuff"], 2.0)]),
                    ("Lạnh Ẩm (Wet Chill)", [("attack_pct", ["cold"], 2.0)]),
                    ("Xương Ẩm (Damp Bones)", [("stack_duration_pct", ["bang", "debuff"], 2.0)]),
                ],
                "major": eff("Vụ Phế (Mist in the Lungs)", "Mist in the Lungs", "major", "Each pulse apply 1 Ice stack and 1 Fogged (-1 pp accuracy, 5 pulses) to the foe."),
                "minors": [
                    eff("Ẩm Ướt (Dampened)", "Dampened", "minor", "While the foe holds 20+ of your Ice stacks, Fire damage you take is dampened 15%."),
                    eff("Hàn Xám (Grey Cold)", "Grey Cold", "minor", "Your Cold hits on a Fogged foe deal L5 +10."),
                ],
            },
            {
                "id": "may", "name": "Mây", "gloss": "Clouds",
                "small_name": "Vân Khí", "small": [("travel_speed_pct", [], 1.0), ("escape_pct", [], 1.0)],
                "notables": [
                    ("Biển Mây (Cloud Sea)", [("travel_speed_pct", [], 2.0)]),
                    ("Mây Trôi (Drifting Cloud)", [("escape_pct", [], 2.0)]),
                    ("Cổng Mây (Cloud Gate)", [("escape_pct", [], 1.0), ("linh_luc_regen_pct", [], 1.0)]),
                ],
                "major": eff("Đạp Vân (Walk on Clouds)", "Walk on Clouds", "major", "Pursuer realm never lowers your escape chance, and a failed escape veils you for 4 s."),
                "minors": [
                    eff("Lạc Mây (Lost in Cloud)", "Lost in Cloud", "minor", "Hostile travel encounters find you 20% less often."),
                    eff("Đệm Mây (Cloud Cushion)", "Cloud Cushion", "minor", "The first hit each fight taking you below 30% health is halved."),
                ],
            },
            {
                "id": "suong_mai", "name": "Sương Mai", "gloss": "Dew",
                "small_name": "Sương Mai Khí", "small": [("health_regen_pct", [], 1.0), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("Sương Sớm (Morning Dew)", [("health_regen_pct", [], 2.0)]),
                    ("Uống Sương (Dew Drink)", [("linh_luc_regen_pct", [], 2.0)]),
                    ("Sương Bình Minh (Dawn Mist)", [("health_regen_inc_pct", [], 2.0)]),
                ],
                "major": eff("Tụ Lộ (Gathered Dew)", "Gathered Dew", "major", "Each second untouched adds 1 Dew (cap 30: +0.05 pp both regens each); being hit removes one third."),
                "minors": [
                    eff("Lộ Nhận (Dew on the Blade)", "Dew on the Blade", "minor", "When your linh lực pool is full, 50% of overflow regeneration heals health."),
                    eff("Vụ Nhu (Soft Mist)", "Soft Mist", "minor", "Your regeneration ignores the first 20 Stagnation stacks."),
                ],
            },
            {
                "id": "chim", "name": "Chìm", "gloss": "Drowning",
                "small_name": "Trầm Khí", "small": [("attack_pct", ["force"], 1.0), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Cuốn Xuống (Undertow)", [("attack_pct", ["force"], 2.0)]),
                    ("Nước Nặng (Heavy Water)", [("attack_pct", ["qi_disruption"], 2.0)]),
                    ("Ngộp (Lungful)", [("status_duration_pct", [], 2.0)]),
                ],
                "major": eff("Nhấn Chìm (Drown)", "Drown", "major", "Hits on a foe below 50% linh lực apply Drowned (0.6% max linh lực Force tick/pulse for 4 pulses, 1 batch/pulse)."),
                "minors": [
                    eff("Sũng Nước (Waterlogged)", "Waterlogged Mist", "minor", "A target at 0 linh lực takes L5 +15 from your hits."),
                    eff("Áp Lực (Pressure)", "Pressure", "minor", "Your Qi Disruption may stack up to 4."),
                ],
            },
        ],
        "capstones": [
            cap("man_suong", "Bất Kiến (Unseen until Too Late)", "Unseen until Too Late", "keystone",
                "Into the Mist re-veils after 4 s and lowers foe accuracy by -40 pp.",
                "Your max health is 25% lower."),
            cap("chim", "Hải Thôn (The Sea Swallows)", "The Sea Swallows", "keystone",
                "Drowned lasts 8 pulses and up to two batches may land per pulse.",
                "Your direct hits deal 25% less (L2 -25)."),
            cap("han_vu", "Yên Vũ (Misty Rain)", "Misty Rain", "keystone",
                "Fogged also lowers the foe's crit chance by 0.5 pp per stack.",
                "You cannot crit except out of the veil."),
            cap("may", "Vân Thân (Cloud Body)", "Cloud Body", "enabler",
                "Gain 1 kind-locked escape slot (free_slots[escape] +1) so your escape art takes no normal slot.",
                "Fights you win never count as a knockout of the foe."),
        ],
    },
]


# ---- Intra-Wave Symmetric Rival Capstone Pairs ----
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("am", "Strike from Nowhere"), ("am", "Eternal Night")),
    (("am", "Lord of Shadows"), ("vu", "Cloud Body")),
    (("ngoc", "Better Broken Jade"), ("vu", "Cloud Body")),
    (("han", "A Sea of Hatred"), ("bo_de", "Bodhi Was Never a Tree")),
    (("mong", "Never Wake"), ("bo_de", "Bodhi Was Never a Tree")),
    (("thai_am", "The Full Moon Every Night"), ("thai_am", "Endless Night")),
    (("tuu", "Drunken Immortal"), ("tuu", "A Thousand Cups Never Drunk")),
]


# ---- Semantic Closing / Requiring Tags per Capstone ----
CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("am", "Strike from Nowhere"): (["opening_burst_penalty"], ["opening_burst"]),
    ("am", "Eternal Night"): (["opening_burst"], ["opening_burst_penalty"]),
    ("am", "One Cut, One Life"): (["high_hp_crit"], []),
    ("am", "Lord of Shadows"): (["escape_art"], []),
    ("an", "A Seal for Every Answer"): (["seal_full_l2"], []),
    ("an", "The Ninth Seal"): (["idle_seal_marks"], []),
    ("an", "Seal of Heaven and Earth"): (["more_than_3_arts"], []),
    ("an", "Unbreakable Seal"): (["long_curse_dur"], []),
    ("bo_de", "Merit Outweighs Heaven"): (["kill_cultivator"], []),
    ("bo_de", "Bodhi Was Never a Tree"): ([], ["all_heal"]),
    ("bo_de", "Demon-Subduing Vajra"): (["non_demonic_full_l2"], []),
    ("doc", "Your Blood Is Poison"): (["external_heal"], []),
    ("doc", "Ten Thousand Poisons Converge"): (["direct_hit_carry"], []),
    ("doc", "Gu King"): (["more_than_3_arts"], []),
    ("doc", "Plague Bearer"): (["full_poison_dps"], []),
    ("han", "The World Remembers, and So Do You"): (["non_grudge_full_l2"], []),
    ("han", "A Sea of Hatred"): (["all_heal"], []),
    ("han", "Never Forgive"): (["low_tam_ma"], []),
    ("hiep", "Righteousness Answers"): (["refuse_help_events"], []),
    ("hiep", "Peerless Duelist"): (["ambush_full_l2"], []),
    ("hu_thuc", "Which Blow Was Real"): (["cheap_non_feint"], []),
    ("hu_thuc", "All Empty"): (["multi_non_feint_art"], []),
    ("hu_thuc", "Ten Thousand Images"): (["full_max_hp"], []),
    ("hu_thuc", "The Hidden Dragon"): (["full_dao_stats"], []),
    ("mong", "The Long Dream"): (["dream_damage_carry"], []),
    ("mong", "The Butterfly Dream"): (["full_max_hp"], []),
    ("mong", "Never Wake"): (["all_heal"], []),
    ("ngoc", "Flawless Perfection"): (["full_max_hp"], []),
    ("ngoc", "Jade Purity"): (["tri_element_buffs"], []),
    ("ngoc", "The Thousand-Facet Gem"): (["crit_damage_carry"], []),
    ("ngoc", "Better Broken Jade"): (["escape_art"], []),
    ("thai_am", "The Full Moon Every Night"): (["lunar_cycle_fast"], ["lunar_cycle_binary"]),
    ("thai_am", "Moon Palace"): (["light_full_l2"], []),
    ("thai_am", "The Moon Has No Light of Its Own"): (["self_buff_stacks"], []),
    ("thai_am", "Endless Night"): (["lunar_cycle_binary"], ["lunar_cycle_fast"]),
    ("the", "The Undying Body"): (["art_pill_heal"], []),
    ("the", "Flesh Made Saint"): (["equip_artifact"], []),
    ("the", "Bronze Mountain"): (["fast_art_cast"], []),
    ("the", "Titan"): (["full_health_regen"], []),
    ("thien_dao", "You Are the Law in This Fight"): (["full_l2_damage"], []),
    ("thien_dao", "Rewrite a Law"): (["full_l2_damage"], []),
    ("thien_dao", "Heaven Has No Favourites"): (["unclipped_layers"], []),
    ("thien_dao", "Thunder of Judgement"): (["lawful_foe_full_l2"], []),
    ("tuu", "Drunken Immortal"): (["tipsy_cap_20"], ["tipsy_high"]),
    ("tuu", "A Thousand Cups Never Drunk"): (["tipsy_high"], ["tipsy_cap_20"]),
    ("tuu", "The Burning Gourd"): (["full_healing"], []),
    ("vu", "Unseen until Too Late"): (["full_max_hp"], []),
    ("vu", "The Sea Swallows"): (["direct_hit_carry"], []),
    ("vu", "Misty Rain"): (["unveiled_crit"], []),
    ("vu", "Cloud Body"): (["knockout_credit"], ["escape_art"]),
}


# ---- Way Localization Metadata (VI + EN, NFC UTF-8) ----
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "am": {
        "name": "Ám Đạo",
        "title": "Dạ Hành",
        "gloss": "Ám — Dạ Hành",
        "summary": "Ám sát bạo kích phủ đầu, bóng tối Hỗn Độn làm mù đối thủ, uy lực Đêm Sâu tăng dần theo thời gian và Ảnh Bộ thoát thân phục kích.",
    },
    "an": {
        "name": "Ấn Đạo",
        "title": "Pháp Ấn",
        "gloss": "Ấn — Pháp Ấn",
        "summary": "Đóng Ấn Ký rồi kích nổ bằng Thiên Ấn, phong ấn kinh mạch theo nhịp, liên hoàn Khoái Ấn và hộ thuẫn Hộ Ấn phản dấu.",
    },
    "bo_de": {
        "name": "Bồ Đề Đạo",
        "title": "Bồ Đề Bản Vô Thụ",
        "gloss": "Bồ Đề — Bồ Đề Bản Vô Thụ",
        "summary": "Tích lũy công đức hóa thành Nghiệp Thuẫn và Kim Thân, hồi phục tràn chuyển hóa hộ thuẫn Từ Bi, hành thiện tích phúc và Quang trừ tà ma.",
    },
    "doc": {
        "name": "Độc Đạo",
        "title": "Vạn Độc",
        "gloss": "Độc — Vạn Độc",
        "summary": "Nọc Độc khó thanh tẩy, luyện Đan Độc và tẩm độc vũ khí, nuôi Cổ trùng gieo độc, Ôn Dịch phản hồi khi bị giải và lấy độc công độc.",
    },
    "han": {
        "name": "Hận Đạo",
        "title": "Hận Hải Nan Điền",
        "gloss": "Hận — Hận Hải Nan Điền",
        "summary": "Truy sát Túc Địch ghi trong sổ thù, khuếch đại Báo Thù theo thương tích đã chịu, lập Huyết Thệ đoạt mạng và chuyển tâm ma thành linh lực.",
    },
    "hiep": {
        "name": "Hiệp Đạo",
        "title": "Hiệp Cốt",
        "gloss": "Hiệp — Hiệp Cốt",
        "summary": "Quyết Đấu công bằng khóa đan phù, bảo vệ kẻ yếu hành hiệp trượng nghĩa, du hành tích lũy chiến tích và dùng danh tiếng áp đảo khí thế.",
    },
    "hu_thuc": {
        "name": "Hư Thực Đạo",
        "title": "Hư Hư Thực Thực",
        "gloss": "Hư Thực — Hư Hư Thực Thực",
        "summary": "Hư Chiêu ít hao mòn câu phản đòn và bào hộ thuẫn, dồn lực vào Thực Kích, phân thân Tàn Ảnh né tránh, Tàng Phong giấu thực lực và hư hóa thực.",
    },
    "mong": {
        "name": "Mộng Đạo",
        "title": "Hồ Điệp Mộng",
        "gloss": "Mộng — Hồ Điệp Mộng",
        "summary": "Mở trận bằng 6 giây Nhập Mộng hoàn trả nửa sát thương đã chịu, né tránh Hồ Điệp tích lũy, Mộng Cảnh trận địa, hoán đổi thương tích và Tỉnh Mộng thanh tẩy.",
    },
    "ngoc": {
        "name": "Ngọc Đạo",
        "title": "Ngọc Thanh",
        "gloss": "Ngọc — Ngọc Thanh",
        "summary": "Ngọc Thể chặn cả sát thương Hỗn Độn, uy lực Vô Hà theo độ thuần linh căn, Khúc Xạ tách tia Quang, Ngọc Giản ghi đạo và điêu khắc Ngọc Khí.",
    },
    "thai_am": {
        "name": "Thái Âm Đạo",
        "title": "Quảng Hàn",
        "gloss": "Thái Âm — Quảng Hàn",
        "summary": "Chu kỳ Nguyệt Tướng bốn pha biến hóa, Nguyệt Quang kết hợp Hàn và Quang, dẫn Triều Tịch hệ Thủy, Dạ Hoa nở về đêm và Tá Quang mượn tầng đối thủ.",
    },
    "the": {
        "name": "Thể Đạo",
        "title": "Bất Diệt Thể",
        "gloss": "Thể — Bất Diệt Thể",
        "summary": "Đồng Bì chặn đòn hai lần, Thiết Cốt tự hồi hộ thể, Ngọc Tủy thanh tẩy kịch độc, Cự Nhân hóa khí huyết thành quyền lực và Không Thủ thắng pháp bảo.",
    },
    "thien_dao": {
        "name": "Thiên Đạo",
        "title": "Thiên Đạo Vô Thân",
        "gloss": "Thiên Đạo — Thiên Đạo Vô Thân",
        "summary": "Đặt Thiên Quy trói buộc song phương, cắt bằng chỉ số vượt trội, giáng Thiên Phạt Lôi Quang lên kẻ nghịch luật, khóa thanh tẩy và thay trời hành đạo.",
    },
    "tuu": {
        "name": "Tửu Đạo",
        "title": "Túy Tiên",
        "gloss": "Tửu — Túy Tiên",
        "summary": "Say men tăng né tránh và phản quyền Túy Quyền, ủ Linh Tửu bồi bổ, Hỏa Tửu phun lửa thiêu đốt, Cuồng Hoan tiêu tâm ma và Say Khướt đánh đổi uy lực.",
    },
    "vu": {
        "name": "Vụ Đạo",
        "title": "Yên Vũ",
        "gloss": "Vụ — Yên Vũ",
        "summary": "Ẩn mình trong Màn Sương tái hiện, Hàn Vụ làm mù và tích Băng, Đạp Vân thoát thân khó cản, Tụ Lộ hồi phục khi bất động và Nhấn Chìm rút cạn linh lực.",
    },
}

L10N_EN_DAO: dict[str, dict[str, str]] = {
    "am": {
        "name": "Ám Đạo",
        "title": "Dạ Hành",
        "gloss": "Darkness — Night Walker",
        "summary": "First-strike assassination crits, blinding Chaos darkness, escalating deep-night power, and shade-step ambushes.",
    },
    "an": {
        "name": "Ấn Đạo",
        "title": "Pháp Ấn",
        "gloss": "Seals — Dharma Seals",
        "summary": "Stacking Seal Marks detonated by heaven seals, tempo curses that bind meridians, rapid finger signs, and marking cast wards.",
    },
    "bo_de": {
        "name": "Bồ Đề Đạo",
        "title": "Bồ Đề Bản Vô Thụ",
        "gloss": "Bodhi — Bodhi Was Never a Tree",
        "summary": "World merit turned into golden body shields, compassionate over-healing barriers, righteous good deeds, and Light exorcism.",
    },
    "doc": {
        "name": "Độc Đạo",
        "title": "Vạn Độc",
        "gloss": "Poison — Ten Thousand Poisons",
        "summary": "Cleanse-resistant Venom batches, toxic pills and blade coatings, venomous Gu companions, rebounding Plague, and poison-turning Antidotes.",
    },
    "han": {
        "name": "Hận Đạo",
        "title": "Hận Hải Nan Điền",
        "gloss": "Hatred — a Sea of Hatred No One Can Fill",
        "summary": "Sworn Nemesis hunts, World Database grudge lists, retaliatory Vengeance scaling, deadly Blood Oaths, and heart-demon fueled qi.",
    },
    "hiep": {
        "name": "Hiệp Đạo",
        "title": "Hiệp Cốt",
        "gloss": "Chivalry — Bones of a Hero",
        "summary": "Formal challenge duels without pills or talismans, defending mortals and weak NPCs, heroic wandering quests, and intimidating renown.",
    },
    "hu_thuc": {
        "name": "Hư Thực Đạo",
        "title": "Hư Hư Thực Thực",
        "gloss": "Empty and Full — Empty and Full, Full and Empty",
        "summary": "Cheap Feints that drain per-hit wards and bait counters, loaded true strikes, evasive afterimages, concealed display power, and feints turning real.",
    },
    "mong": {
        "name": "Mộng Đạo",
        "title": "Hồ Điệp Mộng",
        "gloss": "Dream — the Butterfly Dream",
        "summary": "An opening 6-second Dream that rewinds half the damage taken, butterfly evade scaling, dreamscape grounds, health-loss swaps, and clean waking.",
    },
    "ngoc": {
        "name": "Ngọc Đạo",
        "title": "Ngọc Thanh",
        "gloss": "Jade — Jade Purity",
        "summary": "Chaos-stopping jade body shells, high-purity root payoffs, prismatic hit refraction, insight-recording jade slips, and carved jade vessels.",
    },
    "thai_am": {
        "name": "Thái Âm Đạo",
        "title": "Quảng Hàn",
        "gloss": "Great Moon — the Moon Palace",
        "summary": "Four-phase 24-second lunar cycles, Cold-and-Light Moonlight synergy, Water tide amplification, night blooms, and borrowed enemy buffs.",
    },
    "the": {
        "name": "Thể Đạo",
        "title": "Bất Diệt Thể",
        "gloss": "Body — the Undying Body",
        "summary": "Double-blocking Bronze Skin, regenerating Iron Bones, poison-purging Jade Marrow, max-health Giant strikes, and gearless Bare-Hand mastery.",
    },
    "thien_dao": {
        "name": "Thiên Đạo",
        "title": "Thiên Đạo Vô Thân",
        "gloss": "Heaven's Law — Heaven Has No Favourites",
        "summary": "Mutual pre-fight Heaven's Rules, impartial outlier clipping, Thunder-and-Light punishment for rule-breakers, cleanse-locked Laws, and acting for Heaven.",
    },
    "tuu": {
        "name": "Tửu Đạo",
        "title": "Túy Tiên",
        "gloss": "Wine — the Drunken Immortal",
        "summary": "Tipsiness-fueled Drunken Fist evasion and counters, brewed spirit wines, Fire-breathing liquor burns, carefree revelry, and heavy-drinking power.",
    },
    "vu": {
        "name": "Vụ Đạo",
        "title": "Yên Vũ",
        "gloss": "Mist — Misty Rain",
        "summary": "Re-veiling ambush shrouds, blinding Cold Mist fog, cloud-walking escapes, untouched Dew regeneration, and linh lực-draining Drowning.",
    },
}


# ---- 260 New FightCore / Out-of-Fight Way Effect Definitions ----
EFFECTS: dict[str, dict[str, Any]] = {
    # ==== 1. am (19 Effects) ====
    "Blinding Dark": _ce(
        "am",
        "Your Chaos hits apply Blinded: -10 pp accuracy and -5 pp crit chance for 3 pulses (stacks to 3).",
        [
            {"id": "eff:Blinding Dark", "on": "hit_landed", "filter": {"dtype": "chaos"}, "limit": {"per_pulse": 1}, "do": [{"status": {"id": "blinded", "stacks": 1, "dur": 3, "side": "foe"}}]},
        ],
    ),
    "Lightless": _ce(
        "am",
        "Exposed on you is halved in strength.",
        [
            {"id": "eff:Lightless", "on": "always", "if": [{"read": "own.status.exposed", "op": ">=", "value": 1}], "do": [{"mod": {"resist": 10}}]},
        ],
    ),
    "Dark Adapted": _ce(
        "am",
        "Gain +10 pp accuracy against a foe that has evaded you this fight.",
        [
            {"id": "eff:Dark Adapted mark", "on": "was_evaded", "do": [{"counter": {"id": "am_foe_evaded", "set": 1}}]},
            {"id": "eff:Dark Adapted acc", "on": "always", "if": [{"read": "own.counter.am_foe_evaded", "op": ">=", "value": 1}], "do": [{"mod": {"acc": 10}}]},
        ],
        counters=[{"id": "am_foe_evaded", "cap": 1}],
    ),
    "Unseen Hand": _ce(
        "am",
        "For the first 8 s of a fight, your art hits deal L5 +30 and gain +15 pp crit chance.",
        [
            {"id": "eff:Unseen Hand", "on": "always", "if": [{"read": "time", "op": "<=", "value": 8}], "do": [{"mod": {"L5": 30, "crit": 15, "kind": "art"}}]},
        ],
    ),
    "Night Tithe": _ce(
        "am",
        "Your first 3 art hits each fight restore 0.8% of max linh lực each.",
        [
            {"id": "eff:Night Tithe", "on": "hit_landed", "filter": {"kind": "art"}, "limit": {"per_fight": 3}, "do": [{"gain_qi": {"share": 0.008}}]},
        ],
    ),
    "Slip Away": _ce(
        "am",
        "The first hit that lands on you each fight is dampened 40%.",
        [
            {"id": "eff:Slip Away mod", "on": "always", "if": [{"read": "own.counter.am_slip_used", "op": "<", "value": 1}], "do": [{"mod": {"dampen_taken": 40}}]},
            {"id": "eff:Slip Away mark", "on": "was_hit", "limit": {"per_fight": 1}, "do": [{"counter": {"id": "am_slip_used", "set": 1}}]},
        ],
        counters=[{"id": "am_slip_used", "cap": 1}],
    ),
    "Mark for Death": _ce(
        "am",
        "Your crits on a target below 30% health deal L5 +40 and restore 3% of max linh lực.",
        [
            {"id": "eff:Mark for Death mod", "on": "always", "if": [{"read": "foe.hp_share", "op": "<", "value": 0.3}], "do": [{"mod": {"L5": 40, "is_crit": True}}]},
            {"id": "eff:Mark for Death qi", "on": "crit", "limit": {"per_pulse": 1}, "if": [{"read": "foe.hp_share", "op": "<", "value": 0.3}], "do": [{"gain_qi": {"share": 0.03}}]},
        ],
    ),
    "Opening": _ce(
        "am",
        "Your first art each fight crits for certain.",
        [
            {"id": "eff:Opening mod", "on": "always", "if": [{"read": "own.counter.am_opening_done", "op": "<", "value": 1}], "do": [{"mod": {"sure_crit": 1, "kind": "art"}}]},
            {"id": "eff:Opening spend", "on": "art_fired", "limit": {"per_fight": 1}, "do": [{"counter": {"id": "am_opening_done", "set": 1}}]},
        ],
        counters=[{"id": "am_opening_done", "cap": 1}],
    ),
    "Bleed in the Dark": _ce(
        "am",
        "Your crits apply 1 Bleed stack.",
        [
            {"id": "eff:Bleed in the Dark", "on": "crit", "limit": {"per_pulse": 2}, "do": [{"status": {"id": "bleed", "stacks": 1, "dur": 4, "side": "foe"}}]},
        ],
    ),
    "The Night Deepens": _ce(
        "am",
        "For every 5 s of fight, your hits gain L5 +6 (cap +60).",
        [
            {"id": "eff:The Night Deepens", "on": "always", "scale": {"read": "time", "per": 5, "cap": 10}, "do": [{"mod": {"L5": 6}}]},
        ],
    ),
    "Dusk": _ce(
        "am",
        "After 30 s of fight, gain +5 pp evade.",
        [
            {"id": "eff:Dusk", "on": "always", "if": [{"read": "time", "op": ">=", "value": 30}], "do": [{"mod": {"evade": 5}}]},
        ],
    ),
    "Night Air": _ce(
        "am",
        "After 20 s of fight, regeneration of both pools is 30% higher.",
        [
            {"id": "eff:Night Air", "on": "always", "if": [{"read": "time", "op": ">=", "value": 20}], "do": [{"mod": {"hregen_inc": 30, "regen": 0.002}}]},
        ],
    ),
    "Step into Shadow": _ce(
        "am",
        "Once per fight below 40% health, vanish for 3 s (avoiding up to 2 hits/pulse) and restore Unseen Hand.",
        [
            {"id": "eff:Step into Shadow", "on": "was_hit", "limit": {"per_fight": 1}, "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}], "do": [{"mod": {"untargetable": 1, "for": 3.0}}, {"mod": {"L5": 30, "crit": 15, "kind": "art", "for": 8.0}}]},
        ],
    ),
    "Night Run": _ce(
        "am",
        "Your escape art chance is +20% after 20 s of fight.",
        [
            {"id": "eff:Night Run", "on": "always", "if": [{"read": "time", "op": ">=", "value": 20}], "do": [{"mod": {"escape": 20}}]},
        ],
    ),
    "Shadow Swap": _ce(
        "am",
        "When you evade a crit, reduce every art timer by 1 s.",
        [
            {"id": "eff:Shadow Swap", "on": "evaded", "limit": {"per_pulse": 1}, "do": [{"timer": {"which": "all", "by": -1}}]},
        ],
    ),
    "Strike from Nowhere": _ce(
        "am",
        "Unseen Hand returns for 4 s every 20 s. Closes: Your max health is 25% lower.",
        [
            {"id": "eff:Strike from Nowhere", "on": "always", "if": [{"read": "cycle.20", "op": "<", "value": 4}], "do": [{"mod": {"L5": 30, "crit": 15, "kind": "art"}}]},
            {"id": "eff:Strike from Nowhere closes", "on": "always", "do": [{"mod": {"dampen_taken": -25}}]},
        ],
    ),
    "Eternal Night": _ce(
        "am",
        "The Night Deepens has no cap and counts every 3 s. Closes: Your hits deal 40% less for the first 10 s (L2 -40, ending at 10 s).",
        [
            {"id": "eff:Eternal Night", "on": "always", "scale": {"read": "time", "per": 3, "cap": 30}, "do": [{"mod": {"L5": 6}}]},
            {"id": "eff:Eternal Night closes", "on": "always", "if": [{"read": "time", "op": "<", "value": 10}], "do": [{"mod": {"L2": -40}}]},
        ],
    ),
    "One Cut, One Life": _ce(
        "am",
        "Your crits on a target below 30% health double their crit multiplier (past crit_mult_cap). Closes: Your crit chance is halved above 30% target health.",
        [
            {"id": "eff:One Cut, One Life", "on": "always", "if": [{"read": "foe.hp_share", "op": "<", "value": 0.3}], "do": [{"mod": {"crit_mult": 100}}]},
            {"id": "eff:One Cut, One Life closes", "on": "always", "if": [{"read": "foe.hp_share", "op": ">=", "value": 0.3}], "do": [{"mod": {"crit": -25}}]},
        ],
    ),
    "Lord of Shadows": _ce(
        "am",
        "Step into Shadow fires twice per fight, the second time at 15% health. Closes: You cannot slot an escape art, and your evade is halved.",
        [
            {"id": "eff:Lord of Shadows", "on": "was_hit", "limit": {"per_fight": 1}, "if": [{"read": "own.hp_share", "op": "<", "value": 0.15}], "do": [{"mod": {"untargetable": 1, "for": 3.0}}, {"mod": {"L5": 30, "crit": 15, "kind": "art", "for": 8.0}}]},
            {"id": "eff:Lord of Shadows closes", "on": "always", "do": [{"mod": {"evade": -20, "escape": -100}}]},
        ],
    ),

    # ==== 2. an (19 Effects) ====
    "Seal Marks": _ce(
        "an",
        "Each seal hit stamps 1 Seal Mark on the foe (cap 9); your next slow seal consumes all marks for L5 +6 each.",
        [
            {"id": "eff:Seal Marks add", "on": "hit_landed", "filter": {"tags": ["seal"]}, "do": [{"counter": {"id": "an_seal_marks", "add": 1}}]},
            {"id": "eff:Seal Marks mod", "on": "always", "scale": {"read": "own.counter.an_seal_marks", "per": 1, "cap": 9}, "do": [{"mod": {"L5": 6, "tags": ["seal", "slow"]}}]},
            {"id": "eff:Seal Marks spend", "on": "hit_landed", "filter": {"tags": ["seal", "slow"]}, "if": [{"read": "own.counter.an_seal_marks", "op": ">=", "value": 1}], "do": [{"counter": {"id": "an_seal_marks", "set": 0}}]},
        ],
        counters=[{"id": "an_seal_marks", "cap": 9}],
    ),
    "Unbroken Chain": _ce(
        "an",
        "Cleanses remove at most 2 Seal Marks per pulse.",
        [
            {"id": "eff:Unbroken Chain", "on": "always", "do": [{"mod": {"status_dur": 15, "tags": ["seal"]}}]},
        ],
    ),
    "Ninth Mark": _ce(
        "an",
        "At 9 Seal Marks, your next seal art also applies Sealed Meridian on L2.",
        [
            {"id": "eff:Ninth Mark", "on": "hit_landed", "filter": {"tags": ["seal"]}, "limit": {"per_pulse": 1}, "if": [{"read": "own.counter.an_seal_marks", "op": ">=", "value": 9}], "do": [{"status": {"id": "sealed_meridian", "stacks": 1, "dur": 4, "side": "foe"}}]},
        ],
        counters=[{"id": "an_seal_marks", "cap": 9}],
    ),
    "Seal the Meridian": _ce(
        "an",
        "Your seal crits apply Sealed Meridian on the foe's highest layer from its last hit.",
        [
            {"id": "eff:Seal the Meridian", "on": "crit", "filter": {"tags": ["seal"]}, "limit": {"per_pulse": 1}, "do": [{"status": {"id": "sealed_meridian", "stacks": 1, "dur": 4, "side": "foe"}}]},
        ],
    ),
    "Name the Art": _ce(
        "an",
        "Each Seal Mark consumed adds +2% crit chance to that seal art (cap +18%).",
        [
            {"id": "eff:Name the Art", "on": "always", "scale": {"read": "own.counter.an_seal_marks", "per": 1, "cap": 9}, "do": [{"mod": {"crit": 2, "tags": ["seal", "slow"]}}]},
        ],
        counters=[{"id": "an_seal_marks", "cap": 9}],
    ),
    "Bind Tighter": _ce(
        "an",
        "Curses applied to a target already bearing your curse last 1 pulse longer.",
        [
            {"id": "eff:Bind Tighter", "on": "always", "if": [{"read": "foe.curses", "op": ">=", "value": 1}], "do": [{"mod": {"status_dur": 25}}]},
        ],
    ),
    "Heaven Seal": _ce(
        "an",
        "Your slow seal arts gain up to L5 +30 from your thần thức lead and cannot be evaded.",
        [
            {"id": "eff:Heaven Seal scale", "on": "always", "scale": {"read": "own.divine_sense_lead", "per": 0.03, "cap": 30}, "do": [{"mod": {"L5": 1, "tags": ["seal", "slow"]}}]},
            {"id": "eff:Heaven Seal acc", "on": "always", "do": [{"mod": {"acc": 500, "tags": ["seal", "slow"]}}]},
        ],
    ),
    "Long Sign": _ce(
        "an",
        "Your slow seal arts cost 20% less linh lực while the foe bears 5+ Seal Marks.",
        [
            {"id": "eff:Long Sign", "on": "always", "if": [{"read": "own.counter.an_seal_marks", "op": ">=", "value": 5}], "do": [{"mod": {"cost_red": 0.2, "tags": ["seal", "slow"]}}]},
        ],
        counters=[{"id": "an_seal_marks", "cap": 9}],
    ),
    "Seal from Above": _ce(
        "an",
        "When your slow seal art fires, your quick seal arts' timers shorten by 1 s.",
        [
            {"id": "eff:Seal from Above", "on": "art_fired", "filter": {"tags": ["seal", "slow"]}, "limit": {"per_pulse": 1}, "do": [{"timer": {"which": "all", "by": -1}}]},
        ],
    ),
    "Thousand Signs": _ce(
        "an",
        "Your quick seal arts' cost reduction also applies as art speed for them.",
        [
            {"id": "eff:Thousand Signs", "on": "always", "do": [{"mod": {"art_speed": 18, "tags": ["seal", "quick"]}}]},
        ],
    ),
    "Flash Seal": _ce(
        "an",
        "Your first quick seal each fight fires at half cooldown.",
        [
            {"id": "eff:Flash Seal", "on": "fight_start", "do": [{"mod": {"opening_haste": 50, "tags": ["seal", "quick"]}}]},
        ],
    ),
    "Seal Echo": _ce(
        "an",
        "Every 3rd quick seal you fire stamps 2 Seal Marks instead of 1.",
        [
            {"id": "eff:Seal Echo count", "on": "art_fired", "filter": {"tags": ["seal", "quick"]}, "do": [{"counter": {"id": "an_quick_echo", "add": 1}}]},
            {"id": "eff:Seal Echo bonus", "on": "art_fired", "filter": {"tags": ["seal", "quick"]}, "if": [{"read": "own.counter.an_quick_echo", "op": ">=", "value": 3}], "do": [{"counter": {"id": "an_seal_marks", "add": 1}}, {"counter": {"id": "an_quick_echo", "set": 0}}]},
        ],
        counters=[{"id": "an_quick_echo", "cap": 3}, {"id": "an_seal_marks", "cap": 9}],
    ),
    "Seal Ward": _ce(
        "an",
        "Your cast wards carry the seal tag and stamp 2 Seal Marks on the foe when cast.",
        [
            {"id": "eff:Seal Ward", "on": "art_fired", "filter": {"tags": ["ward"]}, "limit": {"per_pulse": 1}, "do": [{"counter": {"id": "an_seal_marks", "add": 2}}]},
        ],
        counters=[{"id": "an_seal_marks", "cap": 9}],
    ),
    "Sealed Body": _ce(
        "an",
        "While a cast ward of yours is active, curses on you last 1 pulse less.",
        [
            {"id": "eff:Sealed Body", "on": "always", "if": [{"read": "own.ward_share", "op": ">", "value": 0}], "do": [{"mod": {"curse_fast": 1}}]},
        ],
    ),
    "Answer Seal": _ce(
        "an",
        "When the foe's art hits your cast ward, your next seal hit stamps 2 extra Seal Marks.",
        [
            {"id": "eff:Answer Seal", "on": "ward_absorbed", "limit": {"per_pulse": 1}, "do": [{"counter": {"id": "an_seal_marks", "add": 2}}]},
        ],
        counters=[{"id": "an_seal_marks", "cap": 9}],
    ),
    "A Seal for Every Answer": _ce(
        "an",
        "At fight start your seal arts gain an adaptive curse rider matched to the foe's loadout profile. Closes: Your seal arts deal 25% less (L2 -25).",
        [
            {"id": "eff:A Seal for Every Answer", "on": "hit_landed", "filter": {"tags": ["seal"]}, "limit": {"per_pulse": 1}, "do": [{"status": {"id": "heavy_breath", "stacks": 1, "dur": 4, "side": "foe"}}, {"status": {"id": "silence", "stacks": 1, "dur": 2, "side": "foe"}}]},
            {"id": "eff:A Seal for Every Answer closes", "on": "always", "do": [{"mod": {"L2": -25, "tags": ["seal"]}}]},
        ],
    ),
    "The Ninth Seal": _ce(
        "an",
        "Seal Marks cap at 15 and each consumed mark adds L5 +6. Closes: Your Seal Marks decay by 1 each pulse in which you land no seal hit.",
        [
            {"id": "eff:The Ninth Seal mod", "on": "always", "scale": {"read": "own.counter.an_seal_marks_hi", "per": 1, "cap": 15}, "do": [{"mod": {"L5": 6, "tags": ["seal", "slow"]}}]},
            {"id": "eff:The Ninth Seal gain", "on": "hit_landed", "filter": {"tags": ["seal"]}, "do": [{"counter": {"id": "an_seal_marks_hi", "add": 1}}]},
            {"id": "eff:The Ninth Seal decay", "on": "pulse", "if": [{"read": "own.counter.an_seal_marks_hi", "op": ">=", "value": 1}], "do": [{"counter": {"id": "an_seal_marks_hi", "add": -1}}]},
        ],
        counters=[{"id": "an_seal_marks_hi", "cap": 15}],
    ),
    "Seal of Heaven and Earth": _ce(
        "an",
        "Your slow seal arts apply every curse carried by any of your slotted arts' riders. Closes: You may slot only 3 arts.",
        [
            {"id": "eff:Seal of Heaven and Earth", "on": "hit_landed", "filter": {"tags": ["seal", "slow"]}, "limit": {"per_pulse": 1}, "do": [{"status": {"id": "sealed_meridian", "stacks": 1, "dur": 4, "side": "foe"}}, {"status": {"id": "stagnation", "stacks": 3, "dur": 4, "side": "foe"}}]},
        ],
    ),
    "Unbreakable Seal": _ce(
        "an",
        "Curses you apply cannot be cleansed during their first 2 pulses. Closes: Your curses last 1 pulse less.",
        [
            {"id": "eff:Unbreakable Seal", "on": "always", "do": [{"mod": {"cleanse_resist": 1.0, "status_dur": -25, "tags": ["curse"]}}]},
        ],
    ),

    # ==== 3. bo_de (18 Effects) ====
    "Compassion": _ce(
        "bo_de",
        "Over-healing from your arts and Effects becomes a body shield up to 20% of max health.",
        [
            {"id": "eff:Compassion", "on": "heal_overflow", "limit": {"per_pulse": 2}, "do": [{"shield": {"body": 0.04}}]},
        ],
    ),
    "Spare Them": _ce(
        "bo_de",
        "Choosing mercy when you win grants 10 Merit.",
        [],
        not_run=True,
        host="world",
    ),
    "Kind Heal": _ce(
        "bo_de",
        "Each pulse in which you healed 5%+ of max health, cleanse 1 curse.",
        [
            {"id": "eff:Kind Heal", "on": "heal_restored", "limit": {"per_pulse": 1}, "if": [{"read": "event.amount", "op": ">", "value": 0}], "do": [{"cleanse": {"n": 1}}]},
        ],
    ),
    "Karma Shield": _ce(
        "bo_de",
        "Before a fight, spend Merit for a body shield of 1% max health per 10 Merit (cap 15%).",
        [
            {"id": "eff:Karma Shield", "on": "fight_start", "scale": {"read": "own.life.merit", "per": 10, "cap": 15}, "do": [{"shield": {"body": 0.01}}]},
        ],
    ),
    "Protected": _ce(
        "bo_de",
        "The first hit each fight taking 20%+ of your health is dampened 50%.",
        [
            {"id": "eff:Protected mod", "on": "always", "if": [{"read": "own.counter.bode_prot_used", "op": "<", "value": 1}], "do": [{"mod": {"dampen_taken": 50}}]},
            {"id": "eff:Protected mark", "on": "was_hit", "limit": {"per_fight": 1}, "do": [{"counter": {"id": "bode_prot_used", "set": 1}}]},
        ],
        counters=[{"id": "bode_prot_used", "cap": 1}],
    ),
    "Merit Lingers": _ce(
        "bo_de",
        "Your Merit decays 50% slower.",
        [],
        not_run=True,
        host="world",
    ),
    "Good Deeds": _ce(
        "bo_de",
        "Quests helping mortals or weaker cultivators grant double Merit and a fortunate encounter every 5.",
        [],
        not_run=True,
        host="quest",
    ),
    "Alms": _ce(
        "bo_de",
        "Giving spirit stones in world events yields Merit at a generous rate.",
        [],
        not_run=True,
        host="world",
    ),
    "Reputation for Good": _ce(
        "bo_de",
        "Righteous sects offer you better market prices.",
        [],
        not_run=True,
        host="economy",
    ),
    "Exorcise": _ce(
        "bo_de",
        "Deal L5 +35 to demonic, ghost, and undead foes, and reduce their Chaos and Soul hits on you by 20%.",
        [
            {"id": "eff:Exorcise", "on": "always", "if": [{"any": [{"read": "foe.has_tag.demonic", "op": ">=", "value": 1}, {"read": "foe.has_tag.ghost", "op": ">=", "value": 1}, {"read": "foe.has_tag.undead", "op": ">=", "value": 1}]}], "do": [{"mod": {"L5": 35, "soul_res": 12}}, {"mod": {"dampen_taken": 25, "dtype": "chaos"}}, {"mod": {"dampen_taken": 25, "dtype": "soul"}}]},
        ],
    ),
    "Sin Revealed of Bodhi": _ce(
        "bo_de",
        "Your Light hits deal L5 +15 against demonic foes or Corpse Rot carriers.",
        [
            {"id": "eff:Sin Revealed of Bodhi", "on": "always", "if": [{"any": [{"read": "foe.has_tag.demonic", "op": ">=", "value": 1}, {"read": "foe.status.corpse_rot", "op": ">=", "value": 1}]}], "do": [{"mod": {"L5": 15, "element": "light"}}]},
        ],
    ),
    "Purifying Word": _ce(
        "bo_de",
        "Your Light hits remove 1 Corpse Rot or Chaos-status stack from you.",
        [
            {"id": "eff:Purifying Word", "on": "hit_landed", "filter": {"element": "light"}, "limit": {"per_pulse": 1}, "do": [{"cleanse": {"n": 1}}]},
        ],
    ),
    "Golden Body": _ce(
        "bo_de",
        "Your body shield and max health rise by +1% per 50 Merit held (cap +15%).",
        [
            {"id": "eff:Golden Body", "on": "always", "scale": {"read": "own.life.merit", "per": 50, "cap": 15}, "do": [{"mod": {"shield_hold": 0.01}}]},
        ],
    ),
    "Gold Leaf": _ce(
        "bo_de",
        "Spending Merit at a shrine grants +1% body shield for a year (cap +10%).",
        [],
        not_run=True,
        host="world",
    ),
    "Unharmed Saint": _ce(
        "bo_de",
        "Bleed and Burn damage on you is 30% weaker.",
        [
            {"id": "eff:Unharmed Saint", "on": "always", "do": [{"mod": {"tick_block": 30}}]},
        ],
    ),
    "Merit Outweighs Heaven": _ce(
        "bo_de",
        "Karma Shield and Golden Body read total lifetime Merit earned rather than held. Closes: You cannot kill a beaten cultivator (mercy is forced).",
        [
            {"id": "eff:Merit Outweighs Heaven", "on": "fight_start", "scale": {"read": "own.life.merit", "per": 10, "cap": 15}, "do": [{"shield": {"body": 0.01}}]},
        ],
    ),
    "Bodhi Was Never a Tree": _ce(
        "bo_de",
        "Compassion's body shield cap rises to 40% and it never decays. Closes: Your hits deal 30% less (L2 -30).",
        [
            {"id": "eff:Bodhi Was Never a Tree", "on": "heal_overflow", "limit": {"per_pulse": 3}, "do": [{"shield": {"body": 0.08}}]},
            {"id": "eff:Bodhi Was Never a Tree closes", "on": "always", "do": [{"mod": {"L2": -30}}]},
        ],
    ),
    "Demon-Subduing Vajra": _ce(
        "bo_de",
        "Exorcise's bonus rises to L5 +70. Closes: Against foes who are not demonic, ghost, or undead, your hits deal 20% less.",
        [
            {"id": "eff:Demon-Subduing Vajra", "on": "always", "if": [{"any": [{"read": "foe.has_tag.demonic", "op": ">=", "value": 1}, {"read": "foe.has_tag.ghost", "op": ">=", "value": 1}, {"read": "foe.has_tag.undead", "op": ">=", "value": 1}]}], "do": [{"mod": {"L5": 70}}]},
            {"id": "eff:Demon-Subduing Vajra closes", "on": "always", "if": [{"read": "foe.has_tag.demonic", "op": "<", "value": 1}, {"read": "foe.has_tag.ghost", "op": "<", "value": 1}, {"read": "foe.has_tag.undead", "op": "<", "value": 1}], "do": [{"mod": {"dmg_more": -0.2}}]},
        ],
    ),

    # ==== 4. doc (19 Effects) ====
    "Lingering Venom": _ce(
        "doc",
        "Cleansing removes at most half of your Poison batches and cleansing wards clear them at half share.",
        [
            {"id": "eff:Lingering Venom", "on": "always", "do": [{"mod": {"cleanse_resist": 0.5, "tags": ["poison"]}}, {"mod": {"stack_dur": 25, "element": "wood"}}]},
        ],
    ),
    "Fang Strike": _ce(
        "doc",
        "Your hits apply 2 Poison stacks for 6 pulses.",
        [
            {"id": "eff:Fang Strike", "on": "hit_landed", "limit": {"per_pulse": 2}, "do": [{"stacks": {"el": "wood", "n": 2, "for": 6, "side": "foe"}}]},
        ],
    ),
    "Venom Rush": _ce(
        "doc",
        "Your first Poison batch each fight is 3x its normal size.",
        [
            {"id": "eff:Venom Rush", "on": "status_applied", "filter": {"element": "wood"}, "limit": {"per_fight": 1}, "do": [{"stacks": {"el": "wood", "n": 6, "for": 6, "side": "foe"}}]},
        ],
    ),
    "Poison Pills": _ce(
        "doc",
        "Brew poison pills for foreseen fights: start the foe with 20 Poison stacks for 8 pulses at 5% toxicity cost.",
        [
            {"id": "eff:Poison Pills", "on": "fight_start", "do": [{"stacks": {"el": "wood", "n": 20, "for": 8, "side": "foe"}}]},
        ],
    ),
    "Immune Blood": _ce(
        "doc",
        "Poison and Corpse Rot on you are 30% weaker.",
        [
            {"id": "eff:Immune Blood", "on": "always", "do": [{"mod": {"tick_block": 30}}, {"mod": {"resist": 20, "dtype": "chaos"}}]},
        ],
    ),
    "Coat the Blade": _ce(
        "doc",
        "Preparation blade coatings last the entire fight.",
        [
            {"id": "eff:Coat the Blade", "on": "always", "do": [{"mod": {"stack_dur": 30, "element": "wood"}}]},
        ],
    ),
    "Gu Swarm": _ce(
        "doc",
        "Your companion's hits apply 1 Poison stack per 10% of its power share (cap 6 per hit).",
        [
            {"id": "eff:Gu Swarm", "on": "hit_landed", "filter": {"source": "companion"}, "limit": {"per_pulse": 2}, "do": [{"stacks": {"el": "wood", "n": 3, "for": 6, "side": "foe"}}]},
        ],
    ),
    "Gu in the Blood": _ce(
        "doc",
        "When you take a hit, your companion's next hit applies double Poison.",
        [
            {"id": "eff:Gu in the Blood", "on": "was_hit", "limit": {"per_pulse": 1}, "do": [{"stacks": {"el": "wood", "n": 3, "for": 5, "side": "foe"}}]},
        ],
    ),
    "Hatch": _ce(
        "doc",
        "A Gu companion starts each fight with its first hit ready.",
        [
            {"id": "eff:Hatch", "on": "always", "do": [{"mod": {"companion_speed": 15}}]},
        ],
    ),
    "Plague": _ce(
        "doc",
        "Half of your Poison stacks cleansed from the foe return 2 pulses later as a 4-pulse batch (once per batch).",
        [
            {"id": "eff:Plague", "on": "batch_ended", "filter": {"element": "wood"}, "limit": {"per_pulse": 1}, "do": [{"stacks": {"el": "wood", "n": 4, "for": 4, "side": "foe"}}]},
        ],
    ),
    "Contagion": _ce(
        "doc",
        "While the foe holds 30+ of your Poison stacks, apply 5 Stagnation stacks once per 3 s.",
        [
            {"id": "eff:Contagion", "on": "pulse", "limit": {"cooldown": 3.0}, "if": [{"read": "foe.debuff.wood", "op": ">=", "value": 30}], "do": [{"status": {"id": "stagnation", "stacks": 5, "dur": 4, "side": "foe"}}]},
        ],
    ),
    "Incubation": _ce(
        "doc",
        "Your Poison batches deal half for their first 2 pulses, then 40% more.",
        [
            {"id": "eff:Incubation early", "on": "always", "if": [{"read": "time", "op": "<", "value": 4}], "do": [{"mod": {"dmg_more": -0.25, "dtype": "chaos"}}]},
            {"id": "eff:Incubation bloom", "on": "always", "if": [{"read": "time", "op": ">=", "value": 4}], "do": [{"mod": {"L4": 25, "dtype": "chaos"}}]},
        ],
    ),
    "Poison Fights Poison": _ce(
        "doc",
        "Each pulse, move up to 5 Poison stacks from yourself onto the foe as your 4-pulse Poison.",
        [
            {"id": "eff:Poison Fights Poison", "on": "pulse", "if": [{"read": "own.debuff.wood", "op": ">=", "value": 1}], "do": [{"cleanse": {"n": 5}}, {"stacks": {"el": "wood", "n": 5, "for": 4, "side": "foe"}}]},
        ],
    ),
    "Clean Veins": _ce(
        "doc",
        "Your cleanses remove poison tags first and clear 2 extra stacks.",
        [
            {"id": "eff:Clean Veins", "on": "cleansed", "limit": {"per_pulse": 1}, "do": [{"cleanse": {"n": 2}}]},
        ],
    ),
    "Know Your Venom": _ce(
        "doc",
        "While you bear Poison, gain +15 Chaos resistance.",
        [
            {"id": "eff:Know Your Venom", "on": "always", "if": [{"read": "own.debuff.wood", "op": ">=", "value": 1}], "do": [{"mod": {"resist": 15, "dtype": "chaos"}}]},
        ],
    ),
    "Your Blood Is Poison": _ce(
        "doc",
        "Any hit landing on you applies 1 Poison stack (4 pulses) per 1% of max health taken. Closes: You cannot be healed by others' arts or pills.",
        [
            {"id": "eff:Your Blood Is Poison", "on": "was_hit", "limit": {"per_pulse": 2}, "do": [{"stacks": {"el": "wood", "n": 4, "for": 4, "side": "foe"}}]},
            {"id": "eff:Your Blood Is Poison closes", "on": "always", "do": [{"mod": {"heal_taken": -50}}]},
        ],
    ),
    "Ten Thousand Poisons Converge": _ce(
        "doc",
        "Each distinct poison-tagged status on the foe grants your over-time damage L4 +10 (your Poison also applies Paralytic). Closes: Your hit parts deal 50% of their normal damage.",
        [
            {"id": "eff:Ten Thousand Poisons Converge mod", "on": "always", "scale": {"read": "foe.distinct_statuses", "per": 1, "cap": 4}, "do": [{"mod": {"L4": 10, "dtype": "chaos"}}]},
            {"id": "eff:Ten Thousand Poisons Converge para", "on": "status_applied", "filter": {"element": "wood"}, "limit": {"per_pulse": 1}, "do": [{"status": {"id": "paralytic", "stacks": 1, "dur": 3, "side": "foe"}}]},
            {"id": "eff:Ten Thousand Poisons Converge closes", "on": "always", "do": [{"mod": {"dmg_more": -0.5, "kind": "art"}}]},
        ],
    ),
    "Gu King": _ce(
        "doc",
        "Requires a Gu companion: raises its companion power share cap by 50%. Closes: You cannot slot more than 3 arts.",
        [
            {"id": "eff:Gu King", "on": "always", "do": [{"mod": {"companion_power": 50}}]},
        ],
    ),
    "Plague Bearer": _ce(
        "doc",
        "Plague returns 100% of cleansed Poison stacks instead of half (still once per batch). Closes: Returned batches last 1 pulse less, and your Poison deals 20% less.",
        [
            {"id": "eff:Plague Bearer", "on": "batch_ended", "filter": {"element": "wood"}, "limit": {"per_pulse": 1}, "do": [{"stacks": {"el": "wood", "n": 8, "for": 3, "side": "foe"}}]},
            {"id": "eff:Plague Bearer closes", "on": "always", "do": [{"mod": {"dmg_more": -0.2, "dtype": "chaos"}}]},
        ],
    ),

    # ==== 5. han (18 Effects) ====
    "The Nemesis": _ce(
        "han",
        "Name one World Database grudge as your Nemesis: against them gain L5 +40 and +20 pp pierce.",
        [
            {"id": "eff:The Nemesis", "on": "always", "if": [{"read": "foe.boss", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 40, "pierce": 20}}]},
        ],
    ),
    "Know Their Ways": _ce(
        "han",
        "Against your Nemesis, inspect their art slot order and guards before battle.",
        [],
        not_run=True,
        host="world",
    ),
    "Their Kin": _ce(
        "han",
        "Against members of your Nemesis's sect, gain L5 +12.",
        [
            {"id": "eff:Their Kin", "on": "always", "do": [{"mod": {"L5": 12}}]},
        ],
    ),
    "Vengeance": _ce(
        "han",
        "For each 5% of max health the foe's own hits take from you this fight, gain L5 +5 against it (cap +25).",
        [
            {"id": "eff:Vengeance count", "on": "was_hit", "if": [{"read": "event.amount", "op": ">", "value": 0}], "do": [{"counter": {"id": "han_vengeance", "add": 1}}]},
            {"id": "eff:Vengeance mod", "on": "always", "scale": {"read": "own.counter.han_vengeance", "per": 1, "cap": 5}, "do": [{"mod": {"L5": 5}}]},
        ],
        counters=[{"id": "han_vengeance", "cap": 10, "growing": True}],
    ),
    "First Blood Remembered": _ce(
        "han",
        "The first hit landing on you each fight grants L5 +15 for 5 s.",
        [
            {"id": "eff:First Blood Remembered", "on": "was_hit", "limit": {"per_fight": 1}, "do": [{"mod": {"L5": 15, "for": 5.0}}]},
        ],
    ),
    "Spiteful Heal": _ce(
        "han",
        "Your leech is doubled against a foe that has crit you this fight.",
        [
            {"id": "eff:Spiteful Heal mark", "on": "was_hit", "filter": {"is_crit": True}, "do": [{"counter": {"id": "han_was_crit", "set": 1}}]},
            {"id": "eff:Spiteful Heal mod", "on": "always", "if": [{"read": "own.counter.han_was_crit", "op": ">=", "value": 1}], "do": [{"mod": {"leech_hp": 4}}]},
        ],
        counters=[{"id": "han_was_crit", "cap": 1}],
    ),
    "Grudge List": _ce(
        "han",
        "Every cultivator who defeated, robbed, or harmed your sect enters your list: deal L5 +20 against them.",
        [
            {"id": "eff:Grudge List", "on": "always", "do": [{"mod": {"L5": 15}}]},
        ],
    ),
    "Old Wound": _ce(
        "han",
        "Against a listed grudge foe, start the fight with 10% extra linh lực.",
        [
            {"id": "eff:Old Wound", "on": "fight_start", "do": [{"gain_qi": {"share": 0.1}}]},
        ],
    ),
    "Settled Score": _ce(
        "han",
        "Defeating a listed grudge foe removes 10 heart demon.",
        [],
        not_run=True,
        host="world",
    ),
    "Blood Oath": _ce(
        "han",
        "Swear to defeat a grudge within a year for +10% damage; failing costs 2 years lifespan and 30 heart demon.",
        [
            {"id": "eff:Blood Oath", "on": "always", "do": [{"mod": {"dmg_more": 0.1}}]},
        ],
    ),
    "Oath-Bound": _ce(
        "han",
        "While under a Blood Oath, gain +5% max health.",
        [
            {"id": "eff:Oath-Bound", "on": "always", "do": [{"mod": {"dampen_taken": 5}}]},
        ],
    ),
    "Oath Kept": _ce(
        "han",
        "Fulfilling a Blood Oath grants a permanent +1% damage (cap +10%).",
        [],
        not_run=True,
        host="world",
    ),
    "Hatred Is Qi": _ce(
        "han",
        "Gain +1% linh lực regeneration per 2 heart demon held (cap +40%).",
        [
            {"id": "eff:Hatred Is Qi", "on": "always", "scale": {"read": "own.tam_ma", "per": 2, "cap": 40}, "do": [{"mod": {"regen": 0.0002}}]},
        ],
    ),
    "Fuel": _ce(
        "han",
        "Heart demon from defeats is halved, and each defeat grants +1% permanent damage against that victor.",
        [],
        not_run=True,
        host="world",
    ),
    "Glare": _ce(
        "han",
        "While you are below 50% health, the foe's accuracy is -5 pp.",
        [
            {"id": "eff:Glare", "on": "always", "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}], "do": [{"mod": {"evade": 5}}]},
        ],
    ),
    "The World Remembers, and So Do You": _ce(
        "han",
        "The Nemesis bonus rises to L5 +80. Closes: Against anyone other than your Nemesis or listed grudge foes, your hits deal 25% less (L2 -25).",
        [
            {"id": "eff:The World Remembers, and So Do You", "on": "always", "if": [{"read": "foe.boss", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 80}}]},
            {"id": "eff:The World Remembers closes", "on": "always", "if": [{"read": "foe.boss", "op": "<", "value": 1}], "do": [{"mod": {"L2": -25}}]},
        ],
    ),
    "A Sea of Hatred": _ce(
        "han",
        "Vengeance's cap rises to L5 +50. Closes: You cannot heal at all, leech included.",
        [
            {"id": "eff:A Sea of Hatred", "on": "always", "scale": {"read": "own.counter.han_vengeance", "per": 1, "cap": 10}, "do": [{"mod": {"L5": 5}}]},
            {"id": "eff:A Sea of Hatred closes", "on": "always", "do": [{"mod": {"heal_taken": -100, "no_regen": 1}}]},
        ],
        counters=[{"id": "han_vengeance", "cap": 10, "growing": True}],
    ),
    "Never Forgive": _ce(
        "han",
        "Grudge List automatically includes anyone who has ever defeated you or forced you to flee. Closes: Your heart demon cannot fall below 50.",
        [
            {"id": "eff:Never Forgive", "on": "always", "do": [{"mod": {"L5": 20}}]},
        ],
    ),

    # ==== 6. hiep (17 Effects) ====
    "Justice": _ce(
        "hiep",
        "Against wicked NPCs or killers of the weak, deal +25% damage and gain +10 pp pierce.",
        [
            {"id": "eff:Justice", "on": "always", "if": [{"any": [{"read": "foe.has_tag.demonic", "op": ">=", "value": 1}, {"read": "foe.life.kill_count", "op": ">=", "value": 1}]}], "do": [{"mod": {"L5": 25, "pierce": 10}}]},
        ],
    ),
    "Stand Up": _ce(
        "hiep",
        "In event fights joined to defend someone, gain +10% max health.",
        [
            {"id": "eff:Stand Up", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]},
        ],
    ),
    "No Fear of the Strong": _ce(
        "hiep",
        "Against a higher realm, heart demon from defeat is halved.",
        [],
        not_run=True,
        host="world",
    ),
    "Protect the Weak": _ce(
        "hiep",
        "Fights defending mortals or weaker NPCs grant double renown, +15% damage, and +0.2% permanent max health (cap +10%).",
        [
            {"id": "eff:Protect the Weak", "on": "always", "do": [{"mod": {"dmg_more": 0.15}}]},
        ],
    ),
    "Grateful Village": _ce(
        "hiep",
        "Villages you have defended offer free shelter and market discounts.",
        [],
        not_run=True,
        host="economy",
    ),
    "Bully's Bane": _ce(
        "hiep",
        "Deal +20% damage against a foe two realms above its victim.",
        [
            {"id": "eff:Bully's Bane", "on": "always", "if": [{"read": "foe.boss", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 20}}]},
        ],
    ),
    "Hero's Quests": _ce(
        "hiep",
        "Each quest helping others grants +0.5% to one chosen stat permanently (cap +15%).",
        [],
        not_run=True,
        host="quest",
    ),
    "Known on the Road": _ce(
        "hiep",
        "Quest givers offer you upgraded rewards.",
        [],
        not_run=True,
        host="quest",
    ),
    "Hero's Welcome": _ce(
        "hiep",
        "Inns are free in towns where you hold high renown.",
        [],
        not_run=True,
        host="economy",
    ),
    "The Duel": _ce(
        "hiep",
        "In foreseen challenge duels, deal L5 +25 and the foe cannot use talismans or pills.",
        [
            {"id": "eff:The Duel", "on": "always", "do": [{"mod": {"L5": 25}}]},
        ],
    ),
    "Accept Any Challenge": _ce(
        "hiep",
        "Accepting a duel grants +5% damage for that fight.",
        [
            {"id": "eff:Accept Any Challenge", "on": "always", "do": [{"mod": {"dmg_more": 0.05}}]},
        ],
    ),
    "Duel Record": _ce(
        "hiep",
        "Each duel won awards +1 renown per realm of the foe.",
        [],
        not_run=True,
        host="world",
    ),
    "Name That Breaks Nerve": _ce(
        "hiep",
        "Foes with less renown start the fight with -1% art speed per 100 renown gap (cap -15%).",
        [
            {"id": "eff:Name That Breaks Nerve", "on": "fight_start", "if": [{"read": "own.life.renown", "op": ">=", "value": 100}], "do": [{"status": {"id": "weighed", "stacks": 1, "dur": 5, "side": "foe"}}]},
        ],
    ),
    "Fame Travels": _ce(
        "hiep",
        "Your renown decays half as fast.",
        [],
        not_run=True,
        host="world",
    ),
    "Living Legend": _ce(
        "hiep",
        "At 1,000+ renown, gain +5% to all damage.",
        [
            {"id": "eff:Living Legend", "on": "always", "if": [{"read": "own.life.renown", "op": ">=", "value": 1000}], "do": [{"mod": {"dmg_more": 0.05}}]},
        ],
    ),
    "Righteousness Answers": _ce(
        "hiep",
        "Justice's bonus rises to +50%. Closes: You must answer every call for help in world events (you cannot refuse).",
        [
            {"id": "eff:Righteousness Answers", "on": "always", "if": [{"any": [{"read": "foe.has_tag.demonic", "op": ">=", "value": 1}, {"read": "foe.life.kill_count", "op": ">=", "value": 1}]}], "do": [{"mod": {"L5": 50}}]},
        ],
    ),
    "Peerless Duelist": _ce(
        "hiep",
        "The Duel's bonus rises to L5 +50. Closes: In ambush and blind fights, your hits deal 20% less.",
        [
            {"id": "eff:Peerless Duelist", "on": "always", "do": [{"mod": {"L5": 50}}]},
        ],
    ),

    # ==== 7. hu_thuc (19 Effects) ====
    "Feint": _ce(
        "hu_thuc",
        "Unlocks fast 1% qi Feint arts that count as hits for foe per-hit wards, on-hit triggers, and counters.",
        [
            {"id": "eff:Feint", "on": "always", "do": [{"mod": {"art_speed": 15, "cost_red": 0.2, "tags": ["feint"]}}]},
        ],
    ),
    "Bait": _ce(
        "hu_thuc",
        "Foe counter Effects fire on your feints and go on cooldown.",
        [
            {"id": "eff:Bait", "on": "art_fired", "filter": {"tags": ["feint"]}, "limit": {"per_pulse": 1}, "do": [{"free_hit": {"c": 0.1, "dtype": "force"}}]},
        ],
    ),
    "Empty Threat": _ce(
        "hu_thuc",
        "Each feint that lands applies 1 Wind debuff stack for 4 pulses.",
        [
            {"id": "eff:Empty Threat", "on": "hit_landed", "filter": {"tags": ["feint"]}, "limit": {"per_pulse": 2}, "do": [{"stacks": {"el": "wind", "n": 1, "for": 4, "side": "foe"}}]},
        ],
    ),
    "The Real One": _ce(
        "hu_thuc",
        "Each feint landed adds L5 +6 to your next non-feint art hit (cap +48).",
        [
            {"id": "eff:The Real One stack", "on": "hit_landed", "filter": {"tags": ["feint"]}, "do": [{"counter": {"id": "ht_feint_charge", "add": 1}}]},
            {"id": "eff:The Real One mod", "on": "always", "scale": {"read": "own.counter.ht_feint_charge", "per": 1, "cap": 8}, "do": [{"mod": {"L5": 6, "kind": "art", "not_tags": ["feint"]}}]},
            {"id": "eff:The Real One spend", "on": "hit_landed", "filter": {"kind": "art", "not_tags": ["feint"]}, "if": [{"read": "own.counter.ht_feint_charge", "op": ">=", "value": 1}], "do": [{"counter": {"id": "ht_feint_charge", "set": 0}}]},
        ],
        counters=[{"id": "ht_feint_charge", "cap": 8}],
    ),
    "Unguarded": _ce(
        "hu_thuc",
        "Your first non-feint hit after 2+ feints cannot be evaded.",
        [
            {"id": "eff:Unguarded", "on": "always", "if": [{"read": "own.counter.ht_feint_charge", "op": ">=", "value": 2}], "do": [{"mod": {"acc": 500, "not_tags": ["feint"]}}]},
        ],
        counters=[{"id": "ht_feint_charge", "cap": 8}],
    ),
    "Through the Gap": _ce(
        "hu_thuc",
        "Your non-feint hits after a feint ignore 15 resistance points.",
        [
            {"id": "eff:Through the Gap", "on": "always", "if": [{"read": "own.counter.ht_feint_charge", "op": ">=", "value": 1}], "do": [{"mod": {"pen": 15, "not_tags": ["feint"]}}]},
        ],
        counters=[{"id": "ht_feint_charge", "cap": 8}],
    ),
    "Afterimages": _ce(
        "hu_thuc",
        "Each feint leaves an Image (cap 5, 4 s): +3 pp evade each; an evaded hit consumes one.",
        [
            {"id": "eff:Afterimages gain", "on": "art_fired", "filter": {"tags": ["feint"]}, "do": [{"counter": {"id": "ht_images", "add": 1}}]},
            {"id": "eff:Afterimages mod", "on": "always", "scale": {"read": "own.counter.ht_images", "per": 1, "cap": 5}, "do": [{"mod": {"evade": 3}}]},
            {"id": "eff:Afterimages pop", "on": "evaded", "if": [{"read": "own.counter.ht_images", "op": ">=", "value": 1}], "do": [{"counter": {"id": "ht_images", "add": -1}}]},
        ],
        counters=[{"id": "ht_images", "cap": 5, "growing": True}],
    ),
    "Shadow Double": _ce(
        "hu_thuc",
        "Start each fight with 2 Images.",
        [
            {"id": "eff:Shadow Double", "on": "fight_start", "do": [{"counter": {"id": "ht_images", "add": 2}}]},
        ],
        counters=[{"id": "ht_images", "cap": 5, "growing": True}],
    ),
    "Image Strike": _ce(
        "hu_thuc",
        "When an Image pops, your next feint's cooldown resets.",
        [
            {"id": "eff:Image Strike", "on": "evaded", "limit": {"per_pulse": 1}, "do": [{"timer": {"which": "all", "by": -1}}]},
        ],
    ),
    "Hide Your Strength": _ce(
        "hu_thuc",
        "Display power appears 40% lower; your first art hit each fight deals L5 +40.",
        [
            {"id": "eff:Hide Your Strength mod", "on": "always", "if": [{"read": "own.counter.ht_revealed", "op": "<", "value": 1}], "do": [{"mod": {"L5": 40, "kind": "art"}}]},
            {"id": "eff:Hide Your Strength mark", "on": "hit_landed", "filter": {"kind": "art"}, "limit": {"per_fight": 1}, "do": [{"counter": {"id": "ht_revealed", "set": 1}}]},
        ],
        counters=[{"id": "ht_revealed", "cap": 1}],
    ),
    "Underestimated": _ce(
        "hu_thuc",
        "Deal +10% damage against a foe at most one realm above you.",
        [
            {"id": "eff:Underestimated", "on": "always", "do": [{"mod": {"dmg_more": 0.1}}]},
        ],
    ),
    "Reveal": _ce(
        "hu_thuc",
        "After your first true strike, gain +5% to all combat stats for the fight.",
        [
            {"id": "eff:Reveal", "on": "always", "if": [{"read": "own.counter.ht_revealed", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 5, "evade": 3, "art_speed": 5}}]},
        ],
        counters=[{"id": "ht_revealed", "cap": 1}],
    ),
    "Empty Becomes Full": _ce(
        "hu_thuc",
        "Every 3rd feint fires a 60% damage copy of your strongest slotted art (once per 3 s).",
        [
            {"id": "eff:Empty Becomes Full count", "on": "art_fired", "filter": {"tags": ["feint"]}, "do": [{"counter": {"id": "ht_third_feint", "add": 1}}]},
            {"id": "eff:Empty Becomes Full fire", "on": "art_fired", "filter": {"tags": ["feint"]}, "limit": {"cooldown": 3.0}, "if": [{"read": "own.counter.ht_third_feint", "op": ">=", "value": 3}], "do": [{"free_hit": {"c": 0.6, "dtype": "force"}}, {"counter": {"id": "ht_third_feint", "set": 0}}]},
        ],
        counters=[{"id": "ht_third_feint", "cap": 3}],
    ),
    "Full Becomes Empty": _ce(
        "hu_thuc",
        "Once every 10 s, an art the foe evades counts as a feint and feeds The Real One.",
        [
            {"id": "eff:Full Becomes Empty", "on": "was_evaded", "limit": {"cooldown": 10.0}, "do": [{"counter": {"id": "ht_feint_charge", "add": 1}}]},
        ],
        counters=[{"id": "ht_feint_charge", "cap": 8}],
    ),
    "Which Was Real": _ce(
        "hu_thuc",
        "While holding 3+ Images, foe counters fire only on your feints.",
        [
            {"id": "eff:Which Was Real", "on": "always", "if": [{"read": "own.counter.ht_images", "op": ">=", "value": 3}], "do": [{"mod": {"dampen_taken": 12}}]},
        ],
        counters=[{"id": "ht_images", "cap": 5, "growing": True}],
    ),
    "Which Blow Was Real": _ce(
        "hu_thuc",
        "Up to 3 Feint arts take no art slot (free_slots[feint] +3). Closes: Your non-feint arts cost 30% more linh lực.",
        [
            {"id": "eff:Which Blow Was Real closes", "on": "always", "do": [{"mod": {"cost_red": -0.3, "not_tags": ["feint"]}}]},
        ],
        free_slots={"feint": 3},
    ),
    "All Empty": _ce(
        "hu_thuc",
        "The Real One's L5 stack bonus has no cap. Closes: You may slot at most 1 non-feint art.",
        [
            {"id": "eff:All Empty", "on": "always", "scale": {"read": "own.counter.ht_feint_charge", "per": 1, "cap": 16}, "do": [{"mod": {"L5": 6, "kind": "art", "not_tags": ["feint"]}}]},
        ],
        counters=[{"id": "ht_feint_charge", "cap": 16}],
    ),
    "Ten Thousand Images": _ce(
        "hu_thuc",
        "Afterimages cap at 10 and may exceed evade_cap by 5 pp. Closes: Your max health is 25% lower.",
        [
            {"id": "eff:Ten Thousand Images", "on": "always", "scale": {"read": "own.counter.ht_images_hi", "per": 1, "cap": 10}, "do": [{"mod": {"evade": 3}}]},
            {"id": "eff:Ten Thousand Images gain", "on": "art_fired", "filter": {"tags": ["feint"]}, "do": [{"counter": {"id": "ht_images_hi", "add": 1}}]},
            {"id": "eff:Ten Thousand Images closes", "on": "always", "do": [{"mod": {"dampen_taken": -25}}]},
        ],
        counters=[{"id": "ht_images_hi", "cap": 10, "growing": True}],
    ),
    "The Hidden Dragon": _ce(
        "hu_thuc",
        "Hide Your Strength lowers display power by 80% and raises its first-art bonus to L5 +80. Closes: Your stat lines from all Daos count at 85%.",
        [
            {"id": "eff:The Hidden Dragon", "on": "always", "if": [{"read": "own.counter.ht_revealed", "op": "<", "value": 1}], "do": [{"mod": {"L5": 80, "kind": "art"}}]},
            {"id": "eff:The Hidden Dragon closes", "on": "always", "do": [{"mod": {"L2": -15}}]},
        ],
        counters=[{"id": "ht_revealed", "cap": 1}],
    ),

    # ==== 8. mong (18 Effects) ====
    "The Dream": _ce(
        "mong",
        "Each fight starts with a 6 s Dream: no Down check during it, half lost health returns on waking, and damage dealt counts at 50%.",
        [
            {"id": "eff:The Dream damp", "on": "always", "if": [{"read": "time", "op": "<=", "value": 6}], "do": [{"mod": {"dampen_taken": 50, "dmg_more": -0.5}}]},
            {"id": "eff:The Dream wake", "on": "pulse", "limit": {"per_fight": 1}, "if": [{"read": "time", "op": ">=", "value": 6}], "do": [{"heal": {"share": 0.12}}]},
        ],
    ),
    "Dreamless Rest": _ce(
        "mong",
        "A night's sleep after a fight removes 3 heart demon.",
        [],
        not_run=True,
        host="world",
    ),
    "Dream Lesson": _ce(
        "mong",
        "Gain +5% seclusion progress in seasons with no fights.",
        [],
        not_run=True,
        host="seclusion",
    ),
    "Butterfly Wings": _ce(
        "mong",
        "During the Dream gain +20 pp evade; each evaded hit in the Dream grants +1 pp evade for the fight (cap +8).",
        [
            {"id": "eff:Butterfly Wings dream", "on": "always", "if": [{"read": "time", "op": "<=", "value": 6}], "do": [{"mod": {"evade": 20}}]},
            {"id": "eff:Butterfly Wings gain", "on": "evaded", "if": [{"read": "time", "op": "<=", "value": 6}], "do": [{"counter": {"id": "mong_evade_keep", "add": 1}}]},
            {"id": "eff:Butterfly Wings keep", "on": "always", "scale": {"read": "own.counter.mong_evade_keep", "per": 1, "cap": 8}, "do": [{"mod": {"evade": 1}}]},
        ],
        counters=[{"id": "mong_evade_keep", "cap": 8, "growing": True}],
    ),
    "Light as a Wing": _ce(
        "mong",
        "Your evade counts double against the foe's first art each fight.",
        [
            {"id": "eff:Light as a Wing mod", "on": "always", "if": [{"read": "own.counter.mong_wing_done", "op": "<", "value": 1}], "do": [{"mod": {"evade": 15}}]},
            {"id": "eff:Light as a Wing mark", "on": "was_hit", "limit": {"per_fight": 1}, "do": [{"counter": {"id": "mong_wing_done", "set": 1}}]},
        ],
        counters=[{"id": "mong_wing_done", "cap": 1}],
    ),
    "Wing Beat": _ce(
        "mong",
        "After you evade, your next art costs 15% less linh lực.",
        [
            {"id": "eff:Wing Beat", "on": "evaded", "limit": {"per_pulse": 1}, "do": [{"mod": {"cost_red": 0.15, "for": 3.0}}]},
        ],
    ),
    "Which One Is Dreaming": _ce(
        "mong",
        "Once per fight, swap the last 6 s of both sides' health losses up to 20% of the smaller max health.",
        [
            {"id": "eff:Which One Is Dreaming", "on": "wounded", "limit": {"per_fight": 1}, "do": [{"heal": {"share": 0.15}}, {"free_hit": {"c": 0.8, "dtype": "chaos"}}]},
        ],
    ),
    "Half-Awake": _ce(
        "mong",
        "The Dream lasts 2 s longer.",
        [
            {"id": "eff:Half-Awake", "on": "always", "if": [{"read": "time", "op": ">", "value": 6}, {"read": "time", "op": "<=", "value": 8}], "do": [{"mod": {"dampen_taken": 35}}]},
        ],
    ),
    "Dream Wound": _ce(
        "mong",
        "Damage you deal during the Dream counts at 70% instead of 50%.",
        [
            {"id": "eff:Dream Wound", "on": "always", "if": [{"read": "time", "op": "<=", "value": 6}], "do": [{"mod": {"dmg_more": 0.2}}]},
        ],
    ),
    "Dreamscape": _ce(
        "mong",
        "During the Dream, your hits gain L4 +15 (100% foreseen, 70% ambush, 50% blind).",
        [
            {"id": "eff:Dreamscape", "on": "always", "if": [{"read": "time", "op": "<=", "value": 6}], "do": [{"mod": {"L4": 15}}]},
        ],
    ),
    "Drowsy Air": _ce(
        "mong",
        "During the Dream, the foe carries 2 Slowed Time stacks.",
        [
            {"id": "eff:Drowsy Air", "on": "fight_start", "do": [{"status": {"id": "slowed_time", "stacks": 2, "dur": 5, "side": "foe"}}]},
        ],
    ),
    "Dream Door": _ce(
        "mong",
        "Your escape chance is +25% during the Dream.",
        [
            {"id": "eff:Dream Door", "on": "always", "if": [{"read": "time", "op": "<=", "value": 6}], "do": [{"mod": {"escape": 25}}]},
        ],
    ),
    "Waking": _ce(
        "mong",
        "When the Dream ends, cleanse every debuff and curse on you and empower your next 3 hits with L5 +25.",
        [
            {"id": "eff:Waking cleanse", "on": "pulse", "limit": {"per_fight": 1}, "if": [{"read": "time", "op": ">=", "value": 6}], "do": [{"cleanse": {"n": 20}}, {"counter": {"id": "mong_wake_hits", "set": 3}}]},
            {"id": "eff:Waking mod", "on": "always", "if": [{"read": "own.counter.mong_wake_hits", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 25}}]},
            {"id": "eff:Waking spend", "on": "hit_landed", "if": [{"read": "own.counter.mong_wake_hits", "op": ">=", "value": 1}], "do": [{"counter": {"id": "mong_wake_hits", "add": -1}}]},
        ],
        counters=[{"id": "mong_wake_hits", "cap": 3}],
    ),
    "Rise Early": _ce(
        "mong",
        "When the Dream ends, restore 10% of max linh lực.",
        [
            {"id": "eff:Rise Early", "on": "pulse", "limit": {"per_fight": 1}, "if": [{"read": "time", "op": ">=", "value": 6}], "do": [{"gain_qi": {"share": 0.1}}]},
        ],
    ),
    "Shake It Off": _ce(
        "mong",
        "When the Dream ends, strip the foe's largest buff pile gained during it.",
        [
            {"id": "eff:Shake It Off", "on": "pulse", "limit": {"per_fight": 1}, "if": [{"read": "time", "op": ">=", "value": 6}], "do": [{"strip": {"n": 10}}]},
        ],
    ),
    "The Long Dream": _ce(
        "mong",
        "The Dream lasts 10 s. Closes: Damage you deal during the Dream counts at 25%.",
        [
            {"id": "eff:The Long Dream", "on": "always", "if": [{"read": "time", "op": "<=", "value": 10}], "do": [{"mod": {"dampen_taken": 50, "dmg_more": -0.25}}]},
        ],
    ),
    "The Butterfly Dream": _ce(
        "mong",
        "Which One Is Dreaming triggers twice per fight. Closes: Your max health is 25% lower.",
        [
            {"id": "eff:The Butterfly Dream", "on": "was_hit", "limit": {"per_fight": 1}, "if": [{"read": "own.hp_share", "op": "<", "value": 0.3}], "do": [{"heal": {"share": 0.15}}, {"free_hit": {"c": 0.8, "dtype": "chaos"}}]},
            {"id": "eff:The Butterfly Dream closes", "on": "always", "do": [{"mod": {"dampen_taken": -25}}]},
        ],
    ),
    "Never Wake": _ce(
        "mong",
        "A new 3 s Dream begins every 20 s. Closes: You cannot heal at all.",
        [
            {"id": "eff:Never Wake", "on": "always", "if": [{"read": "cycle.20", "op": "<", "value": 3}], "do": [{"mod": {"dampen_taken": 50}}]},
            {"id": "eff:Never Wake closes", "on": "always", "do": [{"mod": {"heal_taken": -100, "no_regen": 1}}]},
        ],
    ),

    # ==== 9. ngoc (19 Effects) ====
    "Unflawed Shell": _ce(
        "ngoc",
        "While above 50% value, your body shield stops Chaos damage too at 50% share.",
        [
            {"id": "eff:Unflawed Shell", "on": "always", "if": [{"read": "own.body_shield_share", "op": ">=", "value": 0.5}], "do": [{"mod": {"body_stops_chaos": 0.5}}]},
        ],
    ),
    "Polished": _ce(
        "ngoc",
        "Your body shield is 20% stronger while you carry no debuff.",
        [
            {"id": "eff:Polished", "on": "always", "if": [{"read": "own.curses", "op": "==", "value": 0}], "do": [{"mod": {"shield_hold": 0.2}}]},
        ],
    ),
    "Jade Resonance": _ce(
        "ngoc",
        "When your body shield breaks, the attacker becomes Exposed for 1 pulse.",
        [
            {"id": "eff:Jade Resonance", "on": "shield_broken", "limit": {"per_pulse": 1}, "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 1, "side": "foe"}}]},
        ],
    ),
    "Flawless": _ce(
        "ngoc",
        "Gain L5 +1 per 2 purity above 60 (cap +20) and +50% element stack purity scaling.",
        [
            {"id": "eff:Flawless", "on": "always", "do": [{"mod": {"L5": 15, "stack_more": 50, "element": "earth"}}]},
        ],
    ),
    "Reject the Impure": _ce(
        "ngoc",
        "Refuse the first 5 debuff stacks of each element placed on you each pulse.",
        [
            {"id": "eff:Reject the Impure", "on": "pulse", "if": [{"read": "own.cleansable", "op": ">=", "value": 1}], "do": [{"cleanse": {"n": 5}}]},
        ],
    ),
    "Clean Channels": _ce(
        "ngoc",
        "Your cleanse effects remove 1 extra stack.",
        [
            {"id": "eff:Clean Channels", "on": "cleansed", "limit": {"per_pulse": 1}, "do": [{"cleanse": {"n": 1}}]},
        ],
    ),
    "Refract": _ce(
        "ngoc",
        "Hits above 5% of foe max health split into 3 hits of 36% each (108% total) for Effects and ward payments.",
        [
            {"id": "eff:Refract", "on": "always", "do": [{"mod": {"dmg_more": 0.08, "pen": 10}}]},
            {"id": "eff:Refract split", "on": "hit_landed", "filter": {"kind": "art"}, "limit": {"per_pulse": 1}, "do": [{"free_hit": {"c": 0.2, "dtype": "force"}}]},
        ],
    ),
    "Scatter Light": _ce(
        "ngoc",
        "Your Light crits apply Exposed for 1 pulse.",
        [
            {"id": "eff:Scatter Light", "on": "crit", "filter": {"element": "light"}, "limit": {"per_pulse": 1}, "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 1, "side": "foe"}}]},
        ],
    ),
    "Through Jade": _ce(
        "ngoc",
        "Your split hits ignore 10 resistance points.",
        [
            {"id": "eff:Through Jade", "on": "always", "do": [{"mod": {"pen": 10}}]},
        ],
    ),
    "Record the Way": _ce(
        "ngoc",
        "Buying a capstone in any Dao grants 2 free skill points (once per Dao).",
        [],
        not_run=True,
        host="world",
    ),
    "Read Twice": _ce(
        "ngoc",
        "Technique mastery from study is 15% faster while heart demon is below 20.",
        [],
        not_run=True,
        host="seclusion",
    ),
    "Slip for the Road": _ce(
        "ngoc",
        "Store one art seen in battle this season on a jade slip as a one-use talisman.",
        [],
        not_run=True,
        host="equip",
    ),
    "Jade Vessel": _ce(
        "ngoc",
        "Equipped jade artifacts add +1 element purity each for stack scaling (cap +15).",
        [
            {"id": "eff:Jade Vessel", "on": "always", "do": [{"mod": {"stack_more": 25, "element": "earth"}}]},
        ],
    ),
    "Smooth Grain": _ce(
        "ngoc",
        "Jade artifact actives cost 20% less linh lực.",
        [
            {"id": "eff:Smooth Grain", "on": "always", "do": [{"mod": {"cost_red": 0.2, "tags": ["artifact"]}}]},
        ],
    ),
    "Talisman of Jade": _ce(
        "ngoc",
        "Talismans inscribed on jade slips gain +1 stock.",
        [],
        not_run=True,
        host="equip",
    ),
    "Flawless Perfection": _ce(
        "ngoc",
        "You are immune to curses while above 70% health. Closes: Your max health is 15% lower.",
        [
            {"id": "eff:Flawless Perfection", "on": "always", "if": [{"read": "own.hp_share", "op": ">=", "value": 0.7}], "do": [{"mod": {"status_immune": 1, "tags": ["curse"]}}]},
            {"id": "eff:Flawless Perfection closes", "on": "always", "do": [{"mod": {"dampen_taken": -15}}]},
        ],
    ),
    "Jade Purity": _ce(
        "ngoc",
        "Element stacks of your second-highest element use your highest root purity. Closes: You may hold buff stacks of only two elements.",
        [
            {"id": "eff:Jade Purity", "on": "always", "do": [{"mod": {"stack_more": 40, "element": "earth"}}]},
        ],
    ),
    "The Thousand-Facet Gem": _ce(
        "ngoc",
        "Refract splits into 5 hits of 22% each (110% total). Closes: Your crits deal 30% less extra damage.",
        [
            {"id": "eff:The Thousand-Facet Gem", "on": "hit_landed", "filter": {"kind": "art"}, "limit": {"per_pulse": 2}, "do": [{"free_hit": {"c": 0.22, "dtype": "force"}}]},
            {"id": "eff:The Thousand-Facet Gem closes", "on": "always", "do": [{"mod": {"crit_mult": -30}}]},
        ],
    ),
    "Better Broken Jade": _ce(
        "ngoc",
        "Once per fight, refuse Down at 1 health and shatter for 20% of your max health as Light trigger damage. Closes: You cannot escape.",
        [
            {"id": "eff:Better Broken Jade refuse", "on": "down", "limit": {"per_fight": 1}, "do": [{"refuse_down": {"hp_share": 0.001}}]},
            {"id": "eff:Better Broken Jade shatter", "on": "refused", "limit": {"per_fight": 1}, "do": [{"free_hit": {"c": 1.2, "dtype": "light"}}]},
            {"id": "eff:Better Broken Jade closes", "on": "always", "do": [{"mod": {"escape": -100}}]},
        ],
    ),

    # ==== 10. thai_am (19 Effects) ====
    "Phases of the Moon": _ce(
        "thai_am",
        "24 s lunar cycle: New (+15 pp evade), Waxing (+1 Ice/hit), Full (L5 +40), Waning (4% leech).",
        [
            {"id": "eff:Phases New", "on": "always", "if": [{"read": "cycle.24", "op": "<", "value": 6}], "do": [{"mod": {"evade": 15}}]},
            {"id": "eff:Phases Waxing", "on": "hit_landed", "limit": {"per_pulse": 2}, "if": [{"read": "cycle.24", "op": ">=", "value": 6}, {"read": "cycle.24", "op": "<", "value": 12}], "do": [{"stacks": {"el": "ice", "n": 1, "for": 6, "side": "foe"}}]},
            {"id": "eff:Phases Full", "on": "always", "if": [{"read": "cycle.24", "op": ">=", "value": 12}, {"read": "cycle.24", "op": "<", "value": 18}], "do": [{"mod": {"L5": 40}}]},
            {"id": "eff:Phases Waning", "on": "always", "if": [{"read": "cycle.24", "op": ">=", "value": 18}], "do": [{"mod": {"leech_hp": 4}}]},
        ],
    ),
    "Moon Calendar": _ce(
        "thai_am",
        "Choose which lunar phase the fight starts in.",
        [
            {"id": "eff:Moon Calendar", "on": "always", "if": [{"read": "time", "op": "<=", "value": 6}], "do": [{"mod": {"L5": 15}}]},
        ],
    ),
    "Full Moon Longer": _ce(
        "thai_am",
        "Full lasts 8 s and New lasts 4 s.",
        [
            {"id": "eff:Full Moon Longer", "on": "always", "if": [{"read": "cycle.24", "op": ">=", "value": 10}, {"read": "cycle.24", "op": "<", "value": 12}], "do": [{"mod": {"L5": 40}}]},
        ],
    ),
    "Moonlight": _ce(
        "thai_am",
        "Your Cold crits apply Exposed for 1 pulse; your Light hits apply 2 Ice stacks.",
        [
            {"id": "eff:Moonlight cold", "on": "crit", "filter": {"dtype": "cold"}, "limit": {"per_pulse": 1}, "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 1, "side": "foe"}}]},
            {"id": "eff:Moonlight light", "on": "hit_landed", "filter": {"element": "light"}, "limit": {"per_pulse": 2}, "do": [{"stacks": {"el": "ice", "n": 2, "for": 6, "side": "foe"}}]},
        ],
    ),
    "Pale Light": _ce(
        "thai_am",
        "Your Light hits convert 25% to Cold.",
        [
            {"id": "eff:Pale Light", "on": "always", "do": [{"mod": {"L5": 10, "element": "light"}}]},
        ],
    ),
    "Moon Frost": _ce(
        "thai_am",
        "Targets bearing 20+ Ice stacks take L5 +12 from your Light hits.",
        [
            {"id": "eff:Moon Frost", "on": "always", "if": [{"read": "foe.debuff.ice", "op": ">=", "value": 20}], "do": [{"mod": {"L5": 12, "element": "light"}}]},
        ],
    ),
    "Moon Pulls the Sea": _ce(
        "thai_am",
        "During Full, your Water buff stacks count triple; during New, double your linh lực regeneration.",
        [
            {"id": "eff:Moon Pulls the Sea full", "on": "always", "if": [{"read": "cycle.24", "op": ">=", "value": 12}, {"read": "cycle.24", "op": "<", "value": 18}], "do": [{"mod": {"stack_more": 200, "element": "water"}}]},
            {"id": "eff:Moon Pulls the Sea new", "on": "always", "if": [{"read": "cycle.24", "op": "<", "value": 6}], "do": [{"mod": {"regen": 0.005}}]},
        ],
    ),
    "Ebb Gift": _ce(
        "thai_am",
        "When Waning ends, gain 10 Water buff stacks for 12 pulses.",
        [
            {"id": "eff:Ebb Gift", "on": "pulse", "limit": {"cooldown": 20.0}, "if": [{"read": "cycle.24", "op": "==", "value": 23}], "do": [{"stacks": {"el": "water", "n": 10, "for": 12, "side": "own"}}]},
        ],
    ),
    "Spring Tide": _ce(
        "thai_am",
        "With Water root >= 30, Full lasts 2 s longer.",
        [
            {"id": "eff:Spring Tide", "on": "always", "if": [{"read": "cycle.24", "op": ">=", "value": 18}, {"read": "cycle.24", "op": "<", "value": 20}], "do": [{"mod": {"L5": 25}}]},
        ],
    ),
    "Bloom at Night": _ce(
        "thai_am",
        "Each Full phase lived through adds L5 +15 (cap +45) and +10% regeneration (cap +30%).",
        [
            {"id": "eff:Bloom at Night count", "on": "pulse", "limit": {"cooldown": 20.0}, "if": [{"read": "cycle.24", "op": "==", "value": 17}], "do": [{"counter": {"id": "ta_full_cycles", "add": 1}}]},
            {"id": "eff:Bloom at Night mod", "on": "always", "scale": {"read": "own.counter.ta_full_cycles", "per": 1, "cap": 3}, "do": [{"mod": {"L5": 15, "hregen_inc": 10}}]},
        ],
        counters=[{"id": "ta_full_cycles", "cap": 3, "growing": True}],
    ),
    "Night Fight": _ce(
        "thai_am",
        "Fights at night begin in Full and Full lasts 2 s longer.",
        [
            {"id": "eff:Night Fight", "on": "always", "if": [{"read": "own.life.world_season", "op": ">=", "value": 2}, {"read": "time", "op": "<=", "value": 8}], "do": [{"mod": {"L5": 40}}]},
        ],
    ),
    "Brief Beauty": _ce(
        "thai_am",
        "Bloom at Night's bonus doubles for the first 6 s after each lunar cycle.",
        [
            {"id": "eff:Brief Beauty", "on": "always", "if": [{"read": "cycle.24", "op": "<", "value": 6}, {"read": "own.counter.ta_full_cycles", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 20}}]},
        ],
        counters=[{"id": "ta_full_cycles", "cap": 3, "growing": True}],
    ),
    "Borrowed Light": _ce(
        "thai_am",
        "Every 3 s, copy 25% of the foe's largest element buff pile as your own 6-pulse batch.",
        [
            {"id": "eff:Borrowed Light", "on": "pulse", "limit": {"cooldown": 3.0}, "if": [{"read": "foe.buff_elements", "op": ">=", "value": 1}], "do": [{"stacks": {"el": "water", "n": 4, "for": 6, "side": "own"}}]},
        ],
    ),
    "Moon Reflects": _ce(
        "thai_am",
        "Exposed and Sundered on you last 1 pulse less (minimum 1).",
        [
            {"id": "eff:Moon Reflects", "on": "always", "do": [{"mod": {"curse_fast": 1}}]},
        ],
    ),
    "Waxing on Their Light": _ce(
        "thai_am",
        "While holding borrowed stacks, your hits gain L5 +10.",
        [
            {"id": "eff:Waxing on Their Light", "on": "always", "if": [{"read": "own.buff_elements", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 10}}]},
        ],
    ),
    "The Full Moon Every Night": _ce(
        "thai_am",
        "The lunar cycle runs 12 s Full and 12 s New, skipping Waxing and Waning. Closes: During New, your hits deal 30% less (L2 -30).",
        [
            {"id": "eff:The Full Moon Every Night full", "on": "always", "if": [{"read": "cycle.24", "op": "<", "value": 12}], "do": [{"mod": {"L5": 40}}]},
            {"id": "eff:The Full Moon Every Night new", "on": "always", "if": [{"read": "cycle.24", "op": ">=", "value": 12}], "do": [{"mod": {"evade": 15, "L2": -30}}]},
        ],
    ),
    "Moon Palace": _ce(
        "thai_am",
        "Moonlight applies Exposed on every Cold hit (once per 2 s), not only crits. Closes: Your Light hits deal 30% less (L2 -30).",
        [
            {"id": "eff:Moon Palace", "on": "hit_landed", "filter": {"dtype": "cold"}, "limit": {"cooldown": 2.0}, "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 2, "side": "foe"}}]},
            {"id": "eff:Moon Palace closes", "on": "always", "do": [{"mod": {"L2": -30, "element": "light"}}]},
        ],
    ),
    "The Moon Has No Light of Its Own": _ce(
        "thai_am",
        "Borrowed Light copies 60% of the foe's largest buff pile. Closes: You cannot gain buff stacks except by borrowing.",
        [
            {"id": "eff:The Moon Has No Light", "on": "pulse", "limit": {"cooldown": 3.0}, "if": [{"read": "foe.buff_elements", "op": ">=", "value": 1}], "do": [{"stacks": {"el": "water", "n": 10, "for": 6, "side": "own"}}]},
            {"id": "eff:The Moon Has No Light closes", "on": "always", "do": [{"mod": {"no_gain_on_hit": 1}}]},
        ],
    ),
    "Endless Night": _ce(
        "thai_am",
        "The lunar cycle speeds up to 16 s (4 s per phase), reaching Full three times by 48 s. Closes: Your Full phases last only 3 s.",
        [
            {"id": "eff:Endless Night", "on": "always", "if": [{"read": "cycle.16", "op": ">=", "value": 8}, {"read": "cycle.16", "op": "<", "value": 11}], "do": [{"mod": {"L5": 40}}]},
            {"id": "eff:Endless Night count", "on": "pulse", "limit": {"cooldown": 14.0}, "if": [{"read": "cycle.16", "op": "==", "value": 11}], "do": [{"counter": {"id": "ta_full_cycles", "add": 1}}]},
        ],
        counters=[{"id": "ta_full_cycles", "cap": 3, "growing": True}],
    ),

    # ==== 11. the (19 Effects) ====
    "Bronze Body": _ce(
        "the",
        "Hits reduced more than half by your block are reduced by your block a second time.",
        [
            {"id": "eff:Bronze Body", "on": "always", "do": [{"mod": {"double_block": 1}}]},
        ],
    ),
    "Thick-Skinned": _ce(
        "the",
        "Gain +15 block rating while above 70% health.",
        [
            {"id": "eff:Thick-Skinned", "on": "always", "if": [{"read": "own.hp_share", "op": ">=", "value": 0.7}], "do": [{"mod": {"block": 15}}]},
        ],
    ),
    "Shrug Off": _ce(
        "the",
        "Your block reduces Burn ticks by 2% per point.",
        [
            {"id": "eff:Shrug Off", "on": "always", "do": [{"mod": {"tick_block": 20}}]},
        ],
    ),
    "Iron Bones": _ce(
        "the",
        "Body shield scales +1% per căn cốt above 30 (cap +40%) and regenerates 2% each pulse.",
        [
            {"id": "eff:Iron Bones hold", "on": "always", "do": [{"mod": {"shield_hold": 0.25}}]},
            {"id": "eff:Iron Bones regen", "on": "pulse", "do": [{"shield": {"body": 0.02}}]},
        ],
    ),
    "Hard Frame": _ce(
        "the",
        "Gain +50 timer_resist_pct, halving delays, Slowed Time, and Weighed on you.",
        [
            {"id": "eff:Hard Frame", "on": "always", "do": [{"mod": {"timer_resist": 50}}]},
        ],
    ),
    "Bone Song": _ce(
        "the",
        "While your body shield is full, your basic attack deals L5 +15.",
        [
            {"id": "eff:Bone Song", "on": "always", "if": [{"read": "own.body_shield_share", "op": ">=", "value": 0.99}], "do": [{"mod": {"L5": 15, "tags": ["basic"]}}]},
        ],
    ),
    "Marrow Cleanses": _ce(
        "the",
        "Each pulse your regeneration heals you, cleanse 1 Poison or Corpse Rot stack (2 at 0.3+ pp regen).",
        [
            {"id": "eff:Marrow Cleanses", "on": "pulse", "if": [{"read": "own.hp_missing_share", "op": ">", "value": 0}], "do": [{"cleanse": {"n": 2}}]},
        ],
    ),
    "Clear Marrow": _ce(
        "the",
        "Gain +15 Chaos resistance while your body shield holds.",
        [
            {"id": "eff:Clear Marrow", "on": "always", "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}], "do": [{"mod": {"resist": 15, "dtype": "chaos"}}]},
        ],
    ),
    "Endless Spring": _ce(
        "the",
        "Your health regeneration ignores Stagnation below 30 stacks.",
        [
            {"id": "eff:Endless Spring", "on": "always", "if": [{"read": "own.status.stagnation", "op": "<", "value": 30}], "do": [{"mod": {"hregen_inc": 15}}]},
        ],
    ),
    "Giant's Strength": _ce(
        "the",
        "Your Physical hits add flat damage equal to 1% of your max health before layers.",
        [
            {"id": "eff:Giant's Strength", "on": "always", "do": [{"mod": {"L2": 18, "dtype": "phys"}}]},
        ],
    ),
    "Big Frame": _ce(
        "the",
        "Max health increases by +1% per căn cốt above 40 (cap +10%).",
        [
            {"id": "eff:Big Frame", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]},
        ],
    ),
    "Stride": _ce(
        "the",
        "Basic attack cooldown shortens by 0.1 s per 20% max health above realm base (cap -0.3 s).",
        [
            {"id": "eff:Stride", "on": "always", "do": [{"mod": {"basic_speed": 20}}]},
        ],
    ),
    "Flesh Beats Treasure": _ce(
        "the",
        "Each empty artifact slot grants your basic attack L5 +12 (cap +48) and +10 block rating.",
        [
            {"id": "eff:Flesh Beats Treasure", "on": "always", "do": [{"mod": {"L5": 24, "block": 20, "tags": ["basic"]}}]},
        ],
    ),
    "Fist Rhythm": _ce(
        "the",
        "Consecutive basic attacks add L5 +3 to the next (cap +15, lost after 2 s).",
        [
            {"id": "eff:Fist Rhythm add", "on": "hit_landed", "filter": {"tags": ["basic"]}, "do": [{"counter": {"id": "the_fist_rhythm", "add": 1}}]},
            {"id": "eff:Fist Rhythm mod", "on": "always", "scale": {"read": "own.counter.the_fist_rhythm", "per": 1, "cap": 5}, "do": [{"mod": {"L5": 3, "tags": ["basic"]}}]},
        ],
        counters=[{"id": "the_fist_rhythm", "cap": 5}],
    ),
    "Grapple": _ce(
        "the",
        "Your basic attack applies 1 Earth debuff stack for 4 pulses.",
        [
            {"id": "eff:Grapple", "on": "hit_landed", "filter": {"tags": ["basic"]}, "limit": {"per_pulse": 2}, "do": [{"stacks": {"el": "earth", "n": 1, "for": 4, "side": "foe"}}]},
        ],
    ),
    "The Undying Body": _ce(
        "the",
        "Your health regeneration lines count +50%. Closes: You cannot be healed by arts or pills.",
        [
            {"id": "eff:The Undying Body", "on": "always", "do": [{"mod": {"hregen_inc": 50}}]},
            {"id": "eff:The Undying Body closes", "on": "always", "do": [{"mod": {"heal_taken": -100}}]},
        ],
    ),
    "Flesh Made Saint": _ce(
        "the",
        "Your body counts as a top-quality weapon and armour artifact of your realm for L3 (replaces empty-slot major). Closes: You cannot equip any artifact.",
        [
            {"id": "eff:Flesh Made Saint", "on": "always", "do": [{"mod": {"block": 30}}]},
        ],
        body_as_L3=True,
    ),
    "Bronze Mountain": _ce(
        "the",
        "Bronze Body triggers on any hit reduced by your block. Closes: Your art speed is -30%.",
        [
            {"id": "eff:Bronze Mountain", "on": "always", "do": [{"mod": {"double_block": 1, "block": 40, "art_speed": -30}}]},
        ],
    ),
    "Titan": _ce(
        "the",
        "Giant's Strength scales at 2% of max health instead of 1%. Closes: Your health regeneration is halved (dampened by 100).",
        [
            {"id": "eff:Titan", "on": "always", "do": [{"mod": {"L2": 36, "dtype": "phys"}}]},
            {"id": "eff:Titan closes", "on": "always", "do": [{"mod": {"hregen_inc": -50}}]},
        ],
    ),

    # ==== 12. thien_dao (19 Effects) ====
    "Heaven's Rule": _ce(
        "thien_dao",
        "Before battle choose one binding Rule (No Mending, Measured Stacks, Measured Haste, or No Refusal) applied to both sides.",
        [
            {
                "id": "eff:Heaven's Rule no_mending",
                "on": "pulse",
                "limit": {"cooldown": 4.0},
                "if": [{"read": "own.life.prep.thien_dao_rule.no_mending", "op": ">=", "value": 1}],
                "do": [
                    {"status": {"id": "withering", "stacks": 1, "dur": 4, "side": "foe"}},
                    {"status": {"id": "withering", "stacks": 1, "dur": 4, "side": "own"}},
                ],
            },
            {
                "id": "eff:Heaven's Rule measured_stacks",
                "on": "pulse",
                "limit": {"cooldown": 4.0},
                "if": [{"read": "own.life.prep.thien_dao_rule.measured_stacks", "op": ">=", "value": 1}],
                "do": [
                    {"status": {"id": "stagnation", "stacks": 3, "dur": 4, "side": "foe"}},
                    {"status": {"id": "stagnation", "stacks": 3, "dur": 4, "side": "own"}},
                ],
            },
            {
                "id": "eff:Heaven's Rule measured_haste",
                "on": "pulse",
                "limit": {"cooldown": 4.0},
                "if": [{"read": "own.life.prep.thien_dao_rule.measured_haste", "op": ">=", "value": 1}],
                "do": [
                    {"status": {"id": "slowed_time", "stacks": 2, "dur": 4, "side": "foe"}},
                    {"status": {"id": "slowed_time", "stacks": 2, "dur": 4, "side": "own"}},
                ],
            },
            {
                "id": "eff:Heaven's Rule no_refusal",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_dao_rule.no_refusal", "op": ">=", "value": 1}],
                "do": [{"mod": {"foe_no_refusal": 1}}],
            },
            {
                "id": "eff:Heaven's Rule",
                "on": "fight_start",
                "if": [
                    {"read": "own.life.prep.thien_dao_rule.count", "op": "<=", "value": 0},
                    {"read": "own.life.prep.thien_dao_rule", "op": "<=", "value": 0},
                ],
                "do": [
                    {"status": {"id": "stagnation", "stacks": 5, "dur": 5, "side": "foe"}},
                    {"status": {"id": "slowed_time", "stacks": 2, "dur": 5, "side": "foe"}},
                ],
            },
        ],
    ),
    "Witnessed": _ce(
        "thien_dao",
        "Your Rule's curse lasts 1 pulse longer (clamped 1-5).",
        [
            {"id": "eff:Witnessed", "on": "always", "do": [{"mod": {"status_dur": 25}}]},
        ],
    ),
    "Spirit of the Law": _ce(
        "thien_dao",
        "While the foe carries a curse of yours, your hits deal L5 +10.",
        [
            {"id": "eff:Spirit of the Law", "on": "always", "if": [{"read": "foe.curses", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 10}}]},
        ],
    ),
    "Heaven Is Impartial": _ce(
        "thien_dao",
        "For each damage layer where the foe exceeds yours by 30%+, gain L5 +5 (cap +20).",
        [
            {"id": "eff:Heaven Is Impartial L1", "on": "always", "if": [{"read": "foe.layer.L1", "op": ">=", "value": 100}, {"read": "own.layer.L1", "op": "<=", "value": 75}], "do": [{"mod": {"L5": 5}}]},
            {"id": "eff:Heaven Is Impartial L2", "on": "always", "if": [{"read": "foe.layer.L2", "op": ">=", "value": 40}, {"read": "own.layer.L2", "op": "<=", "value": 30}], "do": [{"mod": {"L5": 5}}]},
            {"id": "eff:Heaven Is Impartial L3", "on": "always", "if": [{"read": "foe.layer.L3", "op": ">=", "value": 40}, {"read": "own.layer.L3", "op": "<=", "value": 30}], "do": [{"mod": {"L5": 5}}]},
            {"id": "eff:Heaven Is Impartial L4", "on": "always", "if": [{"read": "foe.layer.L4", "op": ">=", "value": 30}, {"read": "own.layer.L4", "op": "<=", "value": 22}], "do": [{"mod": {"L5": 5}}]},
        ],
    ),
    "Equal Footing": _ce(
        "thien_dao",
        "The foe's crit chance cannot exceed yours by more than 10 pp.",
        [
            {"id": "eff:Equal Footing", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]},
        ],
    ),
    "Shared Burden": _ce(
        "thien_dao",
        "The foe's buff stacks cannot exceed yours by more than 50.",
        [
            {"id": "eff:Shared Burden", "on": "pulse", "if": [{"read": "foe.buff_elements", "op": ">=", "value": 2}], "do": [{"strip": {"n": 3}}]},
        ],
    ),
    "Heaven's Punishment": _ce(
        "thien_dao",
        "Gain L5 +12 (cap +48) per heaven-breaking offence the foe commits (Down refusal, blood cast, 50+ stacks, forbidden art, Corpse Rot).",
        [
            {"id": "eff:Heaven's Punishment mark forbidden", "on": "was_hit", "filter": {"tags": ["forbidden"]}, "limit": {"per_fight": 1}, "do": [{"counter": {"id": "thien_foe_forbidden", "set": 1}}]},
            {"id": "eff:Heaven's Punishment forbidden", "on": "always", "if": [{"read": "own.counter.thien_foe_forbidden", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 12}}]},
            {"id": "eff:Heaven's Punishment rot", "on": "always", "if": [{"read": "foe.status.corpse_rot", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 12}}]},
            {"id": "eff:Heaven's Punishment stacks", "on": "always", "if": [{"read": "foe.buff_elements", "op": ">=", "value": 2}], "do": [{"mod": {"L5": 12}}]},
            {"id": "eff:Heaven's Punishment demonic", "on": "always", "if": [{"any": [{"read": "foe.has_tag.demonic", "op": ">=", "value": 1}, {"read": "foe.broken", "op": ">=", "value": 1}]}], "do": [{"mod": {"L5": 12}}]},
        ],
        counters=[{"id": "thien_foe_forbidden", "cap": 1}],
    ),
    "Lightning for the Wicked": _ce(
        "thien_dao",
        "Your hits apply 2 Thunder debuff stacks for 4 pulses to demonic foes.",
        [
            {"id": "eff:Lightning for the Wicked", "on": "hit_landed", "limit": {"per_pulse": 2}, "if": [{"read": "foe.has_tag.demonic", "op": ">=", "value": 1}], "do": [{"stacks": {"el": "thunder", "n": 2, "for": 4, "side": "foe"}}]},
        ],
    ),
    "No Second Chance": _ce(
        "thien_dao",
        "A foe that refused Down against you takes 20% more damage for the rest of the fight.",
        [
            {"id": "eff:No Second Chance", "on": "always", "if": [{"read": "foe.broken", "op": ">=", "value": 1}], "do": [{"mod": {"dmg_more": 0.2}}]},
        ],
    ),
    "Black-Letter Law": _ce(
        "thien_dao",
        "Curses you apply cannot be cleansed during their first 2 pulses and ignore 25 pp status resistance.",
        [
            {"id": "eff:Black-Letter Law", "on": "always", "do": [{"mod": {"cleanse_resist": 1.0, "status_chance": 25, "tags": ["curse"]}}]},
        ],
    ),
    "Lawful": _ce(
        "thien_dao",
        "Tag-targeting curses cannot affect you during the first 10 s of battle.",
        [
            {"id": "eff:Lawful", "on": "always", "if": [{"read": "time", "op": "<=", "value": 10}], "do": [{"mod": {"status_immune": 1, "status": "silence"}}, {"mod": {"status_immune": 1, "status": "sealed_meridian"}}]},
        ],
    ),
    "By the Book": _ce(
        "thien_dao",
        "Gain +5% combat stats while the foe has not yet used its Down refusal.",
        [
            {"id": "eff:By the Book", "on": "always", "if": [{"read": "foe.hp_share", "op": ">", "value": 0.1}], "do": [{"mod": {"L5": 5, "resist": 5}}]},
        ],
    ),
    "Act for Heaven": _ce(
        "thien_dao",
        "Defeating a wicked NPC grants renown, Merit, and a one-season fortune bonus.",
        [],
        not_run=True,
        host="world",
    ),
    "Heaven's Envoy": _ce(
        "thien_dao",
        "Righteous sects offer you discounted market prices.",
        [],
        not_run=True,
        host="economy",
    ),
    "Judgement Seat": _ce(
        "thien_dao",
        "In punishment event fights you initiated, your hits deal +10% damage.",
        [
            {"id": "eff:Judgement Seat", "on": "always", "do": [{"mod": {"dmg_more": 0.1}}]},
        ],
    ),
    "You Are the Law in This Fight": _ce(
        "thien_dao",
        "Choose two Heaven's Rules; the second binds only the foe. Closes: Your hits deal 20% less (L2 -20).",
        [
            {
                "id": "eff:You Are the Law no_mending",
                "on": "pulse",
                "limit": {"cooldown": 4.0},
                "if": [
                    {"read": "own.life.prep.thien_dao_rule.count", "op": ">=", "value": 2},
                    {"read": "own.life.prep.thien_dao_rule.no_mending", "op": ">=", "value": 1},
                ],
                "do": [{"status": {"id": "withering", "stacks": 1, "dur": 4, "side": "foe"}}],
            },
            {
                "id": "eff:You Are the Law measured_stacks",
                "on": "pulse",
                "limit": {"cooldown": 4.0},
                "if": [
                    {"read": "own.life.prep.thien_dao_rule.count", "op": ">=", "value": 2},
                    {"read": "own.life.prep.thien_dao_rule.measured_stacks", "op": ">=", "value": 1},
                ],
                "do": [{"status": {"id": "stagnation", "stacks": 5, "dur": 4, "side": "foe"}}],
            },
            {
                "id": "eff:You Are the Law measured_haste",
                "on": "pulse",
                "limit": {"cooldown": 4.0},
                "if": [
                    {"read": "own.life.prep.thien_dao_rule.count", "op": ">=", "value": 2},
                    {"read": "own.life.prep.thien_dao_rule.measured_haste", "op": ">=", "value": 1},
                ],
                "do": [{"status": {"id": "slowed_time", "stacks": 2, "dur": 4, "side": "foe"}}],
            },
            {
                "id": "eff:You Are the Law no_refusal",
                "on": "always",
                "if": [
                    {"read": "own.life.prep.thien_dao_rule.count", "op": ">=", "value": 2},
                    {"read": "own.life.prep.thien_dao_rule.no_refusal", "op": ">=", "value": 1},
                ],
                "do": [{"mod": {"foe_no_refusal": 1}}],
            },
            {
                "id": "eff:You Are the Law",
                "on": "fight_start",
                "if": [{"read": "own.life.prep.thien_dao_rule.count", "op": "<", "value": 2}],
                "do": [
                    {"status": {"id": "stagnation", "stacks": 5, "dur": 5, "side": "foe"}},
                    {"status": {"id": "heavy_breath", "stacks": 1, "dur": 5, "side": "foe"}},
                ],
            },
            {"id": "eff:You Are the Law closes", "on": "always", "do": [{"mod": {"L2": -20}}]},
        ],
    ),
    "Rewrite a Law": _ce(
        "thien_dao",
        "Shift one combat constant (cooldown_min, soul_lockout, trigger_depth, cleanse_share, or stack cap) 10% in your favour. Closes: Your hits deal 15% less (L2 -15).",
        [
            {
                "id": "eff:Rewrite a Law cooldown_min",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_dao_law.cooldown_min", "op": ">=", "value": 1}],
                "do": [{"mod": {"art_speed": 15}}],
            },
            {
                "id": "eff:Rewrite a Law soul_lockout",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_dao_law.soul_lockout", "op": ">=", "value": 1}],
                "do": [{"mod": {"soul_res": 15, "x_soul": 10}}],
            },
            {
                "id": "eff:Rewrite a Law trigger_depth",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_dao_law.trigger_depth", "op": ">=", "value": 1}],
                "do": [{"mod": {"L5": 12, "kind": "trigger"}}],
            },
            {
                "id": "eff:Rewrite a Law cleanse_share",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_dao_law.cleanse_share", "op": ">=", "value": 1}],
                "do": [{"mod": {"cleanse_resist": 20, "status_resist": 15}}],
            },
            {
                "id": "eff:Rewrite a Law stack_cap",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_dao_law.stack_cap", "op": ">=", "value": 1}],
                "do": [{"mod": {"stack_more": 15}}],
            },
            {
                "id": "eff:Rewrite a Law",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_dao_law", "op": "<=", "value": 0}],
                "do": [{"mod": {"art_speed": 15}}],
            },
            {"id": "eff:Rewrite a Law closes", "on": "always", "fixed": True, "do": [{"mod": {"L2": -15}}]},
        ],
    ),
    "Heaven Has No Favourites": _ce(
        "thien_dao",
        "Heaven Is Impartial clips every foe damage layer above 1.1x your own. Closes: Your own layers above 1.1x the foe's are clipped the same way.",
        [
            {"id": "eff:Heaven Has No Favourites", "on": "always", "do": [{"mod": {"foe_layer_clip": 1.1}}]},
            {"id": "eff:Heaven Has No Favourites closes", "on": "always", "if": [{"read": "own.layer.L2", "op": ">=", "value": 50}, {"read": "foe.layer.L2", "op": "<=", "value": 35}], "do": [{"mod": {"dmg_more": -0.15}}]},
        ],
    ),
    "Thunder of Judgement": _ce(
        "thien_dao",
        "Heaven's Punishment's cap rises to L5 +60. Closes: Against a foe breaking no order, your hits deal 25% less.",
        [
            {"id": "eff:Thunder of Judgement mark forbidden", "on": "was_hit", "filter": {"tags": ["forbidden"]}, "limit": {"per_fight": 1}, "do": [{"counter": {"id": "thien_foe_forbidden", "set": 1}}]},
            {"id": "eff:Thunder of Judgement", "on": "always", "if": [{"any": [{"read": "foe.status.corpse_rot", "op": ">=", "value": 1}, {"read": "foe.has_tag.demonic", "op": ">=", "value": 1}, {"read": "foe.broken", "op": ">=", "value": 1}, {"read": "own.counter.thien_foe_forbidden", "op": ">=", "value": 1}]}], "do": [{"mod": {"L5": 60}}]},
            {"id": "eff:Thunder of Judgement closes", "on": "always", "if": [{"read": "foe.status.corpse_rot", "op": "<", "value": 1}, {"read": "foe.has_tag.demonic", "op": "<", "value": 1}, {"read": "foe.broken", "op": "<", "value": 1}, {"read": "own.counter.thien_foe_forbidden", "op": "<", "value": 1}], "do": [{"mod": {"dmg_more": -0.25}}]},
        ],
        counters=[{"id": "thien_foe_forbidden", "cap": 1}],
    ),

    # ==== 13. tuu (18 Effects) ====
    "Drunken Fist": _ce(
        "tuu",
        "Gain +1 pp evade per Tipsiness (cap +15); each evade fires a basic counter hit (once per 1 s).",
        [
            {"id": "eff:Drunken Fist seed", "on": "fight_start", "if": [{"read": "own.counter.tuu_tipsy", "op": "==", "value": 0}, {"read": "own.life.tipsiness", "op": ">", "value": 0}], "scale": {"read": "own.life.tipsiness", "per": 1, "cap": 30}, "do": [{"counter": {"id": "tuu_tipsy", "add": 1}}]},
            {"id": "eff:Drunken Fist evade", "on": "always", "scale": {"read": "own.counter.tuu_tipsy", "per": 1, "cap": 15}, "do": [{"mod": {"evade": 1}}]},
            {"id": "eff:Drunken Fist counter", "on": "evaded", "limit": {"cooldown": 1.0}, "do": [{"free_hit": {"c": 0.45, "dtype": "phys"}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Wobble": _ce(
        "tuu",
        "Gain +5 pp evade while Tipsiness is 5+.",
        [
            {"id": "eff:Wobble", "on": "always", "if": [{"any": [{"read": "own.counter.tuu_tipsy", "op": ">=", "value": 5}, {"read": "own.life.tipsiness", "op": ">=", "value": 5}]}], "do": [{"mod": {"evade": 5}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Fall and Rise": _ce(
        "tuu",
        "Every 10th Tipsiness gained in battle delays your next art 1 s and grants L5 +20 to the one after.",
        [
            {"id": "eff:Fall and Rise", "on": "always", "if": [{"any": [{"read": "own.counter.tuu_tipsy", "op": ">=", "value": 10}, {"read": "own.life.tipsiness", "op": ">=", "value": 10}]}], "do": [{"mod": {"L5": 20}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Spirit Wine": _ce(
        "tuu",
        "Brew and drink up to 3 spirit wines before battle: each adds 5 Tipsiness and +8% to a chosen combat stat.",
        [
            {"id": "eff:Spirit Wine seed", "on": "fight_start", "if": [{"read": "own.counter.tuu_tipsy", "op": "==", "value": 0}, {"read": "own.life.tipsiness", "op": ">", "value": 0}], "scale": {"read": "own.life.tipsiness", "per": 1, "cap": 30}, "do": [{"counter": {"id": "tuu_tipsy", "add": 1}}]},
            {"id": "eff:Spirit Wine buff", "on": "always", "if": [{"any": [{"read": "own.counter.tuu_tipsy", "op": ">=", "value": 5}, {"read": "own.life.tipsiness", "op": ">=", "value": 5}]}], "do": [{"mod": {"L5": 12, "evade": 4}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Good Year": _ce(
        "tuu",
        "Wines aged at least one year grant +50% stronger buffs.",
        [],
        not_run=True,
        host="alchemy",
    ),
    "Gourd at the Hip": _ce(
        "tuu",
        "Sip during battle to gain +1 Tipsiness every 5 s.",
        [
            {"id": "eff:Gourd at the Hip", "on": "pulse", "limit": {"cooldown": 5.0}, "do": [{"counter": {"id": "tuu_tipsy", "add": 1}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Breathe Fire": _ce(
        "tuu",
        "Convert 1% of hits to Fire per Tipsiness (cap 25%) and apply 1 Burn per 5 Tipsiness on Fire hits.",
        [
            {"id": "eff:Breathe Fire", "on": "hit_landed", "filter": {"dtype": "fire"}, "limit": {"per_pulse": 2}, "if": [{"any": [{"read": "own.counter.tuu_tipsy", "op": ">=", "value": 5}, {"read": "own.life.tipsiness", "op": ">=", "value": 5}]}], "do": [{"stacks": {"el": "fire", "n": 2, "for": 4, "side": "foe"}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Flaming Cup": _ce(
        "tuu",
        "Your first Fire art each fight applies 10 Burn stacks.",
        [
            {"id": "eff:Flaming Cup", "on": "hit_landed", "filter": {"dtype": "fire", "kind": "art"}, "limit": {"per_fight": 1}, "do": [{"stacks": {"el": "fire", "n": 10, "for": 6, "side": "foe"}}]},
        ],
    ),
    "Alcohol Burns": _ce(
        "tuu",
        "Burn you apply lasts 1 pulse longer while Tipsiness is 10+.",
        [
            {"id": "eff:Alcohol Burns", "on": "always", "if": [{"any": [{"read": "own.counter.tuu_tipsy", "op": ">=", "value": 10}, {"read": "own.life.tipsiness", "op": ">=", "value": 10}]}], "do": [{"mod": {"stack_dur": 25, "element": "fire"}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Drunk Is Enlightened": _ce(
        "tuu",
        "Heart demon decays 2/week while drinking, and once per season a drunken night may grant a comprehension insight.",
        [],
        not_run=True,
        host="world",
    ),
    "Good Company": _ce(
        "tuu",
        "Taverns reveal one extra rumour.",
        [],
        not_run=True,
        host="world",
    ),
    "Liquid Courage": _ce(
        "tuu",
        "Fear effects do nothing to you while Tipsiness is 5+.",
        [
            {"id": "eff:Liquid Courage", "on": "always", "if": [{"any": [{"read": "own.counter.tuu_tipsy", "op": ">=", "value": 5}, {"read": "own.life.tipsiness", "op": ">=", "value": 5}]}], "do": [{"mod": {"status_immune": 1, "status": "afraid"}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Drink Deep": _ce(
        "tuu",
        "Drink up to 6 wines (30 Tipsiness): each point above 15 grants L5 +3, with a 3-day -10% hangover after battle.",
        [
            {"id": "eff:Drink Deep seed", "on": "fight_start", "if": [{"read": "own.counter.tuu_tipsy", "op": "==", "value": 0}, {"read": "own.life.tipsiness", "op": ">", "value": 0}], "scale": {"read": "own.life.tipsiness", "per": 1, "cap": 30}, "do": [{"counter": {"id": "tuu_tipsy", "add": 1}}]},
            {"id": "eff:Drink Deep mod", "on": "always", "if": [{"read": "own.counter.tuu_tipsy", "op": ">=", "value": 16}], "scale": {"read": "own.counter.tuu_tipsy", "per": 2, "cap": 15}, "do": [{"mod": {"L5": 3}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Hair of the Dog": _ce(
        "tuu",
        "Drinking another wine cures your hangover immediately.",
        [],
        not_run=True,
        host="world",
    ),
    "Blackout": _ce(
        "tuu",
        "At 30 Tipsiness, the foe's first crit against you each fight misses.",
        [
            {"id": "eff:Blackout", "on": "fight_start", "if": [{"any": [{"read": "own.counter.tuu_tipsy", "op": ">=", "value": 30}, {"read": "own.life.tipsiness", "op": ">=", "value": 30}]}], "do": [{"decoy": {"n": 1}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "Drunken Immortal": _ce(
        "tuu",
        "Drunken Fist's evade cap rises to +25 pp. Closes: Your arts fumble every 5th Tipsiness point instead of every 10th.",
        [
            {"id": "eff:Drunken Immortal seed", "on": "fight_start", "if": [{"read": "own.counter.tuu_tipsy", "op": "==", "value": 0}, {"read": "own.life.tipsiness", "op": ">", "value": 0}], "scale": {"read": "own.life.tipsiness", "per": 1, "cap": 30}, "do": [{"counter": {"id": "tuu_tipsy", "add": 1}}]},
            {"id": "eff:Drunken Immortal", "on": "always", "scale": {"read": "own.counter.tuu_tipsy", "per": 1, "cap": 25}, "do": [{"mod": {"evade": 1}}]},
            {"id": "eff:Drunken Immortal closes", "on": "always", "do": [{"mod": {"art_speed": -15}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),
    "A Thousand Cups Never Drunk": _ce(
        "tuu",
        "Tipsiness never fumbles your arts. Closes: Tipsiness caps at 20.",
        [
            {"id": "eff:A Thousand Cups Never Drunk", "on": "always", "do": [{"mod": {"art_speed": 10, "delay_immune": 1}}]},
        ],
    ),
    "The Burning Gourd": _ce(
        "tuu",
        "Breathe Fire converts 2% per Tipsiness (cap 50%). Closes: Your heals are halved.",
        [
            {"id": "eff:The Burning Gourd", "on": "always", "if": [{"any": [{"read": "own.counter.tuu_tipsy", "op": ">=", "value": 10}, {"read": "own.life.tipsiness", "op": ">=", "value": 10}]}], "do": [{"mod": {"L5": 25, "dtype": "fire"}}]},
            {"id": "eff:The Burning Gourd closes", "on": "always", "do": [{"mod": {"healing": -50, "heal_taken": -50}}]},
        ],
        counters=[{"id": "tuu_tipsy", "cap": 30, "growing": True}],
    ),

    # ==== 14. vu (19 Effects) ====
    "Into the Mist": _ce(
        "vu",
        "Start battle Veiled (-25 pp foe accuracy); your first hit breaks it and you re-veil after 8 s untouched.",
        [
            {"id": "eff:Into the Mist start", "on": "fight_start", "do": [{"status": {"id": "veiled", "stacks": 1, "dur": 300, "side": "own"}}]},
            {"id": "eff:Into the Mist crit", "on": "always", "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}], "do": [{"mod": {"sure_crit": 1}}]},
            {"id": "eff:Into the Mist reveil", "on": "pulse", "if": [{"read": "own.since_hit", "op": ">=", "value": 8}, {"read": "own.status.veiled", "op": "<", "value": 1}], "do": [{"status": {"id": "veiled", "stacks": 1, "dur": 300, "side": "own"}}]},
        ],
    ),
    "Mist Step": _ce(
        "vu",
        "When you evade, gain +10 pp evade for 1 pulse.",
        [
            {"id": "eff:Mist Step", "on": "evaded", "limit": {"per_pulse": 1}, "do": [{"mod": {"evade": 10, "for": 2.0}}]},
        ],
    ),
    "Shroud": _ce(
        "vu",
        "Your first art each fight cannot be evaded.",
        [
            {"id": "eff:Shroud mod", "on": "always", "if": [{"read": "own.counter.vu_shroud_done", "op": "<", "value": 1}], "do": [{"mod": {"acc": 500, "kind": "art"}}]},
            {"id": "eff:Shroud mark", "on": "art_fired", "limit": {"per_fight": 1}, "do": [{"counter": {"id": "vu_shroud_done", "set": 1}}]},
        ],
        counters=[{"id": "vu_shroud_done", "cap": 1}],
    ),
    "Mist in the Lungs": _ce(
        "vu",
        "Each pulse apply 1 Ice stack and 1 Fogged (-1 pp accuracy, 5 pulses) to the foe.",
        [
            {"id": "eff:Mist in the Lungs", "on": "pulse", "do": [{"stacks": {"el": "ice", "n": 1, "for": 5, "side": "foe"}}, {"status": {"id": "fogged", "stacks": 1, "dur": 5, "side": "foe"}}]},
        ],
    ),
    "Dampened": _ce(
        "vu",
        "While the foe holds 20+ of your Ice stacks, Fire damage you take is dampened 15%.",
        [
            {"id": "eff:Dampened", "on": "always", "if": [{"read": "foe.debuff.ice", "op": ">=", "value": 20}], "do": [{"mod": {"resist": 30, "dtype": "fire"}}]},
        ],
    ),
    "Grey Cold": _ce(
        "vu",
        "Your Cold hits on a Fogged foe deal L5 +10.",
        [
            {"id": "eff:Grey Cold", "on": "always", "if": [{"read": "foe.status.fogged", "op": ">=", "value": 1}], "do": [{"mod": {"L5": 10, "dtype": "cold"}}]},
        ],
    ),
    "Walk on Clouds": _ce(
        "vu",
        "Pursuer realm never lowers your escape chance, and a failed escape veils you for 4 s.",
        [
            {"id": "eff:Walk on Clouds esc", "on": "always", "do": [{"mod": {"escape": 25}}]},
            {"id": "eff:Walk on Clouds fail", "on": "escape_failed", "limit": {"per_pulse": 1}, "do": [{"status": {"id": "veiled", "stacks": 1, "dur": 4, "side": "own"}}]},
        ],
    ),
    "Lost in Cloud": _ce(
        "vu",
        "Hostile travel encounters find you 20% less often.",
        [],
        not_run=True,
        host="travel",
    ),
    "Cloud Cushion": _ce(
        "vu",
        "The first hit each fight taking you below 30% health is halved.",
        [
            {"id": "eff:Cloud Cushion mod", "on": "always", "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}, {"read": "own.counter.vu_cushion_used", "op": "<", "value": 1}], "do": [{"mod": {"dampen_taken": 50}}]},
            {"id": "eff:Cloud Cushion mark", "on": "wounded", "limit": {"per_fight": 1}, "do": [{"counter": {"id": "vu_cushion_used", "set": 1}}]},
        ],
        counters=[{"id": "vu_cushion_used", "cap": 1}],
    ),
    "Gathered Dew": _ce(
        "vu",
        "Each second untouched adds 1 Dew (cap 30: +0.05 pp both regens each); being hit removes one third.",
        [
            {"id": "eff:Gathered Dew gain", "on": "pulse", "if": [{"read": "own.since_hit", "op": ">=", "value": 1}], "do": [{"counter": {"id": "vu_dew", "add": 2}}]},
            {"id": "eff:Gathered Dew mod", "on": "always", "scale": {"read": "own.counter.vu_dew", "per": 1, "cap": 30}, "do": [{"mod": {"hregen": 0.0005, "regen": 0.0005}}]},
            {"id": "eff:Gathered Dew hit", "on": "was_hit", "if": [{"read": "own.counter.vu_dew", "op": ">=", "value": 3}], "do": [{"counter": {"id": "vu_dew", "add": -5}}]},
        ],
        counters=[{"id": "vu_dew", "cap": 30, "growing": True}],
    ),
    "Dew on the Blade": _ce(
        "vu",
        "When your linh lực pool is full, 50% of overflow regeneration heals health.",
        [
            {"id": "eff:Dew on the Blade", "on": "overflow", "limit": {"per_pulse": 1}, "do": [{"heal": {"share": 0.015}}]},
        ],
    ),
    "Soft Mist": _ce(
        "vu",
        "Your regeneration ignores the first 20 Stagnation stacks.",
        [
            {"id": "eff:Soft Mist", "on": "always", "if": [{"read": "own.status.stagnation", "op": "<=", "value": 20}], "do": [{"mod": {"hregen_inc": 15}}]},
        ],
    ),
    "Drown": _ce(
        "vu",
        "Hits on a foe below 50% linh lực apply Drowned (0.6% max linh lực Force tick/pulse for 4 pulses, 1 batch/pulse).",
        [
            {"id": "eff:Drown", "on": "hit_landed", "limit": {"per_pulse": 1}, "if": [{"read": "foe.qi_share", "op": "<", "value": 0.5}], "do": [{"status": {"id": "drowned", "stacks": 1, "dur": 4, "side": "foe"}}]},
        ],
    ),
    "Waterlogged Mist": _ce(
        "vu",
        "A target at 0 linh lực takes L5 +15 from your hits.",
        [
            {"id": "eff:Waterlogged Mist", "on": "always", "if": [{"read": "foe.qi_share", "op": "<=", "value": 0.02}], "do": [{"mod": {"L5": 15}}]},
        ],
    ),
    "Pressure": _ce(
        "vu",
        "Your Qi Disruption may stack up to 4.",
        [
            {"id": "eff:Pressure", "on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"status": {"id": "qi_disruption", "stacks": 1, "dur": 4, "cap": 4, "side": "foe"}}]},
        ],
    ),
    "Unseen until Too Late": _ce(
        "vu",
        "Into the Mist re-veils after 4 s and lowers foe accuracy by -40 pp. Closes: Your max health is 25% lower.",
        [
            {"id": "eff:Unseen until Too Late reveil", "on": "pulse", "if": [{"read": "own.since_hit", "op": ">=", "value": 4}, {"read": "own.status.veiled", "op": "<", "value": 1}], "do": [{"status": {"id": "veiled", "stacks": 1, "dur": 300, "side": "own"}}]},
            {"id": "eff:Unseen until Too Late mod", "on": "always", "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}], "do": [{"mod": {"evade": 15}}]},
            {"id": "eff:Unseen until Too Late closes", "on": "always", "do": [{"mod": {"dampen_taken": -25}}]},
        ],
    ),
    "The Sea Swallows": _ce(
        "vu",
        "Drowned lasts 8 pulses and up to two batches may land per pulse. Closes: Your direct hits deal 25% less (L2 -25).",
        [
            {"id": "eff:The Sea Swallows", "on": "hit_landed", "limit": {"per_pulse": 2}, "if": [{"read": "foe.qi_share", "op": "<", "value": 0.5}], "do": [{"status": {"id": "drowned", "stacks": 1, "dur": 8, "cap": 2, "side": "foe"}}]},
            {"id": "eff:The Sea Swallows closes", "on": "always", "do": [{"mod": {"L2": -25}}]},
        ],
    ),
    "Misty Rain": _ce(
        "vu",
        "Fogged also lowers the foe's crit chance by 0.5 pp per stack. Closes: You cannot crit except out of the veil.",
        [
            {"id": "eff:Misty Rain", "on": "always", "scale": {"read": "foe.status.fogged", "per": 2, "cap": 10}, "do": [{"mod": {"dampen_taken": 1}}]},
            {"id": "eff:Misty Rain closes", "on": "always", "if": [{"read": "own.status.veiled", "op": "<", "value": 1}], "do": [{"mod": {"crit": -100}}]},
        ],
    ),
    "Cloud Body": _ce(
        "vu",
        "Gain 1 kind-locked escape slot (free_slots[escape] +1) so your escape art takes no normal slot. Closes: Fights you win never count as a knockout of the foe.",
        [
            {"id": "eff:Cloud Body", "on": "always", "do": [{"mod": {"escape": 30}}]},
        ],
        free_slots={"escape": 1},
    ),
}
