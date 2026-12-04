#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 18b (8 Rules Ways, Docs 279-286)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 279. Tương Khắc Đạo — Way of Mutual Restraint (five-spoke overcoming star)
    "sil_tuong_khac": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-90.0, -18.0, 54.0, 126.0, 198.0],
        "r1": [4.4, 4.2, 4.4, 4.2, 4.4],
        "r2": [8.6, 8.3, 8.6, 8.3, 8.6],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("star_burst5", "arrow_barb", "fork_splay", "spear_fin"),
            ("scales_beam", "spire_finial", "double_diamond", "tri_cluster"),
            ("claw_hook", "hook_tip", "mirror_horns", "nested_tri"),
            ("trident_crown", "trident_head", "pinwheel_arm", "kite_tail"),
            ("prism_cut", "diamond_ring", "orbital_arc_cw", "crescent_stud"),
        ),
    },
    # 280. Tương Sinh Đạo — Way of Mutual Generation (cyclic generation mandala)
    "sil_tuong_sinh": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "twin_bud"),
            ("wheel_spokes", "orb_ring6", "orbital_arc_ccw", "tri_cluster"),
            ("spiral_knot", "knot_loop", "braided_loop", "nested_tri"),
            ("double_ring", "halo_arc", "hex_web", "bridge_pod"),
            ("chalice_cup", "lantern_drop", "triple_braid", "fan_tassel"),
        ),
    },
    # 281. Luân Lý Đạo — Way of Order & Measure (measured tiered strata)
    "sil_luan_ly": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("scales_beam", "spire_finial", "double_diamond", "tri_cluster"),
            ("gate_torii", "halo_arc", "bridge_span", "nested_tri"),
            ("pagoda_3tier", "orb_ring5", "mirror_horns", "bridge_pod"),
            ("scroll_roll", "twin_drop", "braided_loop", "crescent_stud"),
            ("crown_arch", "diamond_ring", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 282. Lưu Chuyển Đạo — Way of Eternal Flux (sweeping flux cascade)
    "sil_luu_chuyen": {
        "macro": "cascade_flow",
        "rotate_deg": 14.0,
        "angles": [-120.0, 108.0, -112.0, 114.0, -154.0],
        "r2_len": 4.0,
        "shapes": (
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "tri_cluster"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("double_ring", "orb_ring6", "orbital_arc_ccw", "nested_tri"),
            ("bridge_span", "twin_drop", "pinwheel_arm", "kite_tail"),
            ("lantern_cage", "lantern_drop", "braided_loop", "fan_tassel"),
        ),
    },
    # 283. Hóa Giải Đạo — Way of Dissolution (gentle dissolving winged crest)
    "sil_hoa_giai": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "crescent_wing", "twin_bud"),
            ("fan_ribs", "crescent_tip", "wing_vane", "crescent_stud"),
            ("stepped_wing", "halo_arc", "orbital_arc_ccw", "tri_cluster"),
            ("scroll_roll", "twin_drop", "mirror_horns", "nested_tri"),
            ("chalice_cup", "orb_ring5", "braided_loop", "fan_tassel"),
        ),
    },
    # 284. Kỷ Luật Đạo — Way of Iron Discipline (rigid iron discipline spine)
    "sil_ky_luat": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.8,
        "rib_angles": [-82.0, 82.0, -76.0, 76.0, 0.0],
        "rotate_deg": -6.0,
        "shapes": (
            ("shield_kite", "spire_finial", "fork_splay", "spear_fin"),
            ("scales_beam", "diamond_ring", "double_diamond", "nested_tri"),
            ("gate_torii", "halo_arc", "bridge_span", "bridge_pod"),
            ("prism_cut", "orb_ring5", "mirror_horns", "tri_cluster"),
            ("bell_dome", "bell_clapper", "braided_loop", "fan_tassel"),
        ),
    },
    # 285. Hư Vô Đạo — Way of Void & Annihilation (twin-pole nullifying void)
    "sil_hu_vo": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-10.0, 0.0, 10.0, -8.0, 8.0],
        "shapes": (
            ("double_ring", "halo_arc", "orbital_arc_cw", "tri_cluster"),
            ("spindle_needle", "spire_finial", "orbital_arc_ccw", "nested_tri"),
            ("lantern_cage", "lantern_drop", "hex_web", "crescent_stud"),
            ("prism_cut", "diamond_ring", "mirror_horns", "spear_fin"),
            ("scroll_roll", "twin_drop", "braided_loop", "fan_tassel"),
        ),
    },
    # 286. Khởi Nguyên Đạo — Way of Genesis Root (primordial tripod vessel)
    "sil_khoi_nguyen": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "double_diamond", "tri_cluster"),
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "twin_bud"),
            ("bell_dome", "orb_ring5", "mirror_horns", "nested_tri"),
            ("crown_arch", "halo_arc", "braided_loop", "bridge_pod"),
            ("chalice_cup", "lantern_drop", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
