#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 7a (8 Arms Ways, 095-102)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 095. Côn Đạo — Way of the Staff (sweeping martial staff spine & arc ribs)
    "sil_con": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.5,
        "rib_len": 3.8,
        "rib_angles": [-78.0, 78.0, -74.0, 74.0, 0.0],
        "rotate_deg": -12.0,
        "shapes": (
            ("bridge_span", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("spindle_needle", "spire_finial", "braided_loop", "spear_fin"),
            ("scroll_roll", "knot_loop", "pinwheel_arm", "fan_tassel"),
            ("double_ring", "halo_arc", "orbital_arc_ccw", "nested_tri"),
            ("trident_crown", "trident_head", "fork_splay", "kite_tail"),
        ),
    },
    # 096. Phủ Đạo — Way of the Great Axe (broad winged double-bitted cleave)
    "sil_phu_axe": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("crescent_wing", "crescent_tip", "mirror_horns", "crescent_stud"),
            ("shield_kite", "arrow_barb", "fork_splay", "spear_fin"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "nested_tri"),
            ("cauldron_bowl", "twin_drop", "orbital_arc_cw", "tri_cluster"),
            ("claw_hook", "hook_tip", "anchor_hook", "kite_tail"),
        ),
    },
    # 097. Chùy Đạo — Way of the War Mace (heavy flanged tripod vessel)
    "sil_chuy": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "orbital_arc_ccw", "tri_cluster"),
            ("bell_dome", "orb_ring6", "double_diamond", "bridge_pod"),
            ("pagoda_3tier", "diamond_ring", "hex_web", "nested_tri"),
            ("lantern_cage", "lantern_drop", "braided_loop", "fan_tassel"),
            ("scales_beam", "twin_drop", "mirror_horns", "crescent_stud"),
        ),
    },
    # 098. Tiên Đạo — Way of the Spirit Whip (sinuous coiling lash cascade)
    "sil_tien_whip": {
        "macro": "cascade_flow",
        "rotate_deg": 10.0,
        "angles": [-115.0, 108.0, -112.0, 105.0, -155.0],
        "r2_len": 4.0,
        "shapes": (
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "kite_tail"),
            ("claw_hook", "hook_tip", "anchor_hook", "fan_tassel"),
            ("triple_braid", "scroll_roll", "pinwheel_arm", "twin_bud"),
            ("spindle_needle", "crescent_tip", "orbital_arc_ccw", "nested_tri"),
            ("bridge_span", "twin_drop", "mirror_horns", "tri_cluster"),
        ),
    },
    # 099. Phiến Đạo — Way of the Iron Fan (unfolded five-ribbed fan arc)
    "sil_phien": {
        "macro": "custom_spokes",
        "rotate_deg": -90.0,
        "angles": [-64.0, -32.0, 0.0, 32.0, 64.0],
        "r1": [4.2, 4.4, 4.6, 4.4, 4.2],
        "r2": [8.4, 8.7, 9.0, 8.7, 8.4],
        "bends": [-6.0, -3.0, 0.0, 3.0, 6.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "shapes": (
            ("fan_ribs", "halo_arc", "twin_leaf", "wing_vane"),
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "crescent_stud"),
            ("spindle_needle", "spire_finial", "pinwheel_arm", "spear_fin"),
            ("prism_cut", "orb_ring5", "crescent_wing", "tri_cluster"),
            ("stepped_wing", "crescent_tip", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 100. Chỉ Đạo — Way of the Acupoint Finger (five-meridian concentric mandala)
    "sil_chi_finger": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("star_burst5", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("spindle_needle", "spire_finial", "double_diamond", "spear_fin"),
            ("double_ring", "halo_arc", "hex_web", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "orbital_arc_ccw", "bridge_pod"),
            ("prism_cut", "knot_loop", "pinwheel_arm", "crescent_stud"),
        ),
    },
    # 101. Trảo Đạo — Way of the Talon (rending dual-polar claw arcs)
    "sil_trao": {
        "macro": "dual_polar",
        "rotate_deg": 8.0,
        "pole_r": 4.2,
        "r2_len": 3.9,
        "angles": [-56.0, 0.0, 56.0, 134.0, -134.0],
        "bends": [-12.0, 0.0, 12.0, -8.0, 8.0],
        "shapes": (
            ("claw_hook", "arrow_barb", "anchor_hook", "spear_fin"),
            ("trident_crown", "trident_head", "fork_splay", "kite_tail"),
            ("crescent_wing", "hook_tip", "mirror_horns", "crescent_stud"),
            ("forked_banner", "crescent_tip", "pinwheel_arm", "tri_cluster"),
            ("diamond_lattice", "twin_drop", "double_diamond", "nested_tri"),
        ),
    },
    # 102. Thuẫn Kích Đạo — Way of the Shield Bash (layered bastion strata)
    "sil_thuan_bash": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("shield_kite", "bell_clapper", "double_diamond", "bridge_pod"),
            ("gate_torii", "halo_arc", "hex_web", "tri_cluster"),
            ("prism_cut", "diamond_ring", "orbital_arc_cw", "nested_tri"),
            ("double_diamond", "orb_ring6", "mirror_horns", "crescent_stud"),
            ("bowtie", "scroll_roll", "orbital_arc_ccw", "mini_pagoda"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
