#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 7b (8 Open Ways: 4 Arms + 4 Defense)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 103. Châm Đạo — Way of the Spirit Needle (slender acupoint spine)
    "sil_cham_needle": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.8,
        "rib_angles": [-84.0, 84.0, -76.0, 76.0, 0.0],
        "rotate_deg": -8.0,
        "shapes": (
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "nested_tri"),
            ("prism_cut", "orb_ring5", "orbital_arc_cw", "kite_tail"),
            ("spiral_knot", "knot_loop", "pinwheel_arm", "tri_cluster"),
            ("trident_crown", "trident_head", "braided_loop", "fan_tassel"),
        ),
    },
    # 104. Câu Đạo — Way of the Hook-Blade (sweeping hooked cascade)
    "sil_cau_sickle": {
        "macro": "cascade_flow",
        "rotate_deg": 10.0,
        "angles": [-120.0, 108.0, -112.0, 114.0, -158.0],
        "r2_len": 4.0,
        "shapes": (
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("shield_kite", "arrow_barb", "mirror_horns", "kite_tail"),
            ("trident_crown", "trident_head", "fork_splay", "tri_cluster"),
            ("spindle_needle", "twin_drop", "orbital_arc_ccw", "nested_tri"),
        ),
    },
    # 105. Quyền Đạo — Way of the Iron Fist (twin-knuckle dual polar impact)
    "sil_quyen": {
        "macro": "dual_polar",
        "rotate_deg": 4.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-54.0, 0.0, 54.0, 138.0, -138.0],
        "bends": [-8.0, 0.0, 8.0, -6.0, 6.0],
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "double_diamond", "tri_cluster"),
            ("shield_kite", "orb_ring5", "mirror_horns", "nested_tri"),
            ("star_burst5", "arrow_barb", "pinwheel_arm", "spear_fin"),
            ("bridge_span", "twin_drop", "hex_web", "bridge_pod"),
            ("claw_hook", "hook_tip", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 106. Tán Đạo — Way of the Spirit Parasol (rotating canopy mandala)
    "sil_tan_parasol": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "fan_tassel"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "crescent_stud"),
            ("wheel_spokes", "halo_arc", "orbital_arc_ccw", "tri_cluster"),
            ("prism_cut", "orb_ring6", "crescent_wing", "nested_tri"),
            ("chalice_cup", "lantern_drop", "braided_loop", "kite_tail"),
        ),
    },
    # 107. Lũy Đạo — Way of the Citadel Rampart (layered bastion tiers)
    "sil_luy": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("pagoda_3tier", "spire_finial", "orbital_arc_cw", "tri_cluster"),
            ("shield_kite", "halo_arc", "hex_web", "nested_tri"),
            ("bridge_span", "twin_drop", "double_diamond", "spear_fin"),
            ("diamond_lattice", "diamond_ring", "mirror_horns", "kite_tail"),
            ("cauldron_bowl", "orb_ring6", "braided_loop", "fan_tassel"),
        ),
    },
    # 108. Quy Đạo — Way of the Spirit Tortoise (ancient tripod carapace)
    "sil_quy_shell": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("shield_kite", "orb_ring6", "orbital_arc_ccw", "nested_tri"),
            ("spiral_knot", "knot_loop", "braided_loop", "bridge_pod"),
            ("lotus_core", "lotus_bud", "double_diamond", "crescent_stud"),
            ("chalice_cup", "lantern_drop", "mirror_horns", "fan_tassel"),
        ),
    },
    # 109. Hổ Phách Đạo — Way of Amber Preservation (resin-linked constellation chain)
    "sil_ho_phach": {
        "macro": "constellation_chain",
        "rotate_deg": 15.0,
        "shapes": (
            ("lantern_cage", "lantern_drop", "orbital_arc_cw", "twin_bud"),
            ("chalice_cup", "twin_drop", "braided_loop", "tri_cluster"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "nested_tri"),
            ("diamond_lattice", "orb_ring5", "double_diamond", "crescent_stud"),
            ("spiral_knot", "halo_arc", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 110. Lưu Ly Đạo — Way of Glazed Crystal (prismatic 6-spoke crystal lattice)
    "sil_luu_ly": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-150.0, -90.0, -30.0, 30.0, 120.0],
        "r1": [4.2, 4.5, 4.2, 4.5, 4.3],
        "r2": [8.4, 8.8, 8.4, 8.8, 8.5],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("star_burst5", "orb_ring6", "orbital_arc_cw", "tri_cluster"),
            ("diamond_lattice", "spire_finial", "fork_splay", "spear_fin"),
            ("double_ring", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("lantern_cage", "lantern_drop", "hex_web", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
