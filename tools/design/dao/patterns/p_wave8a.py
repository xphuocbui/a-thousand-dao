#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 8a (8 Craft Ways, Docs 111-118)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 111. Y Đạo — Way of Medicine (concentric herbal pulse mandala)
    "sil_y_med": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "twin_bud"),
            ("chalice_cup", "orb_ring5", "braided_loop", "tri_cluster"),
            ("twin_leaf", "twin_drop", "pinwheel_arm", "nested_tri"),
            ("wheel_spokes", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("lantern_cage", "lantern_drop", "double_diamond", "fan_tassel"),
        ),
    },
    # 112. Đỉnh Đạo — Way of the Nine Tripods (three-legged bronze cauldron)
    "sil_dinh_tripod": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("shield_kite", "orb_ring6", "mirror_horns", "nested_tri"),
            ("pagoda_3tier", "spire_finial", "double_diamond", "spear_fin"),
            ("bell_dome", "halo_arc", "braided_loop", "bridge_pod"),
            ("crown_arch", "twin_drop", "orbital_arc_cw", "crescent_stud"),
        ),
    },
    # 113. Mặc Đạo — Way of Ink & Script (flowing calligraphy cascade)
    "sil_mac_ink": {
        "macro": "cascade_flow",
        "rotate_deg": -10.0,
        "angles": [-124.0, 110.0, -108.0, 116.0, -152.0],
        "r2_len": 4.0,
        "shapes": (
            ("scroll_roll", "twin_drop", "orbital_arc_ccw", "fan_tassel"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("spiral_knot", "knot_loop", "pinwheel_arm", "tri_cluster"),
            ("prism_cut", "orb_ring5", "braided_loop", "kite_tail"),
        ),
    },
    # 114. Khôi Lỗi Đạo — Way of the Automaton (articulated clockwork frame)
    "sil_khoi_loi": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("wheel_spokes", "orb_ring6", "pinwheel_arm", "tri_cluster"),
            ("wing_vane", "arrow_barb", "mirror_horns", "spear_fin"),
            ("stepped_wing", "spire_finial", "fork_splay", "kite_tail"),
            ("diamond_lattice", "diamond_ring", "hex_web", "nested_tri"),
            ("claw_hook", "hook_tip", "anchor_hook", "bridge_pod"),
        ),
    },
    # 115. Kiến Đạo — Way of Sacred Architecture (tiered sanctuary pillars)
    "sil_kien_abode": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("gate_torii", "spire_finial", "orbital_arc_cw", "tri_cluster"),
            ("pagoda_3tier", "orb_ring6", "hex_web", "nested_tri"),
            ("bridge_span", "twin_drop", "double_diamond", "spear_fin"),
            ("mini_pagoda", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("shield_kite", "lantern_drop", "braided_loop", "fan_tassel"),
        ),
    },
    # 116. Tụ Bảo Đạo — Way of Commerce & Hoards (balanced twin treasure scales)
    "sil_tu_bao": {
        "macro": "dual_polar",
        "rotate_deg": 0.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-6.0, 0.0, 6.0, -8.0, 8.0],
        "shapes": (
            ("scales_beam", "orb_ring6", "mirror_horns", "tri_cluster"),
            ("coin", "orb_ring5", "double_diamond", "nested_tri"),
            ("lantern_cage", "lantern_drop", "braided_loop", "crescent_stud"),
            ("cauldron_bowl", "bell_clapper", "orbital_arc_cw", "bridge_pod"),
            ("star_burst5", "arrow_barb", "pinwheel_arm", "fan_tassel"),
        ),
    },
    # 117. Nông Đạo — Way of Spirit Husbandry (terraced spirit-field spine)
    "sil_nong": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.8,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": 6.0,
        "shapes": (
            ("twin_leaf", "lotus_bud", "fork_splay", "tri_cluster"),
            ("lotus_core", "orb_ring5", "orbital_arc_cw", "nested_tri"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("chalice_cup", "twin_drop", "braided_loop", "fan_tassel"),
            ("spiral_knot", "knot_loop", "pinwheel_arm", "kite_tail"),
        ),
    },
    # 118. Giám Thạch Đạo — Way of Ore-Appraisal (faceted mineral cleavage lattice)
    "sil_giam_thach": {
        "macro": "custom_spokes",
        "rotate_deg": 18.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": [4.2, 4.4, 4.2, 4.4, 4.3],
        "r2": [8.4, 8.7, 8.4, 8.7, 8.5],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("diamond_lattice", "spire_finial", "fork_splay", "spear_fin"),
            ("star_burst5", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("spindle_needle", "arrow_barb", "orbital_arc_ccw", "kite_tail"),
            ("double_ring", "halo_arc", "hex_web", "crescent_stud"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
