#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 16b (8 Open Heaven Ways, Docs 247-254)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 247. Bát Quái Đạo — Way of the Eight Trigrams (rotating octagonal mandala)
    "sil_bat_quai": {
        "macro": "concentric_mandala",
        "rotate_deg": 22.5,
        "shapes": (
            ("wheel_spokes", "orb_ring6", "orbital_arc_cw", "tri_cluster"),
            ("double_ring", "halo_arc", "mirror_horns", "nested_tri"),
            ("prism_cut", "diamond_ring", "double_diamond", "crescent_stud"),
            ("shield_kite", "bell_clapper", "braided_loop", "bridge_pod"),
            ("eye", "orb_ring5", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 248. Ngũ Vận Đạo — Way of the Five Heavenly Motions (5-pointed seasonal motion star)
    "sil_ngu_van": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-90.0, -18.0, 54.0, 126.0, 198.0],
        "r1": [4.3, 4.3, 4.3, 4.3, 4.3],
        "r2": [8.5, 8.5, 8.5, 8.5, 8.5],
        "bends": [6.0, 6.0, 6.0, 6.0, 6.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("lotus_core", "lotus_bud", "twin_leaf", "twin_bud"),
            ("star_burst5", "spire_finial", "orbital_arc_cw", "spear_fin"),
            ("cauldron_bowl", "orb_ring5", "double_diamond", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "fork_splay", "tri_cluster"),
            ("chalice_cup", "twin_drop", "orbital_arc_ccw", "crescent_stud"),
        ),
    },
    # 249. Tượng Số Đạo — Way of Cosmic Numerology (ordered numerological strata)
    "sil_tuong_so": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("scales_beam", "diamond_ring", "double_diamond", "tri_cluster"),
            ("prism_cut", "orb_ring5", "hex_web", "nested_tri"),
            ("pagoda_3tier", "spire_finial", "orbital_arc_cw", "crescent_stud"),
            ("coin", "halo_arc", "braided_loop", "bridge_pod"),
            ("eye", "orb_ring6", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 250. Tinh Tú Đạo — Way of the Constellations (linked celestial starlight chain)
    "sil_tinh_tu": {
        "macro": "constellation_chain",
        "rotate_deg": -10.0,
        "shapes": (
            ("star", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("star_burst5", "spire_finial", "crescent_wing", "spear_fin"),
            ("lantern_cage", "lantern_drop", "double_diamond", "kite_tail"),
            ("prism_cut", "halo_arc", "pinwheel_arm", "nested_tri"),
            ("double_ring", "orb_ring6", "orbital_arc_ccw", "crescent_stud"),
        ),
    },
    # 251. U Minh Đạo — Way of the Nine Springs Abyss (descending subterranean cascade)
    "sil_am_tinh": {
        "macro": "cascade_flow",
        "rotate_deg": 180.0,
        "angles": [-118.0, 114.0, -110.0, 118.0, -156.0],
        "r2_len": 4.0,
        "shapes": (
            ("chalice_cup", "lantern_drop", "orbital_arc_ccw", "crescent_stud"),
            ("bell_dome", "bell_clapper", "mirror_horns", "nested_tri"),
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("lantern_cage", "twin_drop", "braided_loop", "tri_cluster"),
            ("spindle_needle", "crescent_tip", "crescent_wing", "kite_tail"),
        ),
    },
    # 252. Cửu Tiêu Đạo — Way of the Nine Empyreans (soaring high-altitude wings)
    "sil_cuu_tieu": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("wing_vane", "spire_finial", "crescent_wing", "kite_tail"),
            ("star_burst5", "arrow_barb", "fork_splay", "spear_fin"),
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "fan_tassel"),
            ("prism_cut", "halo_arc", "pinwheel_arm", "tri_cluster"),
            ("trident_crown", "trident_head", "double_diamond", "nested_tri"),
        ),
    },
    # 253. Thái Cực Đạo — Way of the Supreme Ultimate (twin-pole yin-yang balance)
    "sil_thai_cuc": {
        "macro": "dual_polar",
        "rotate_deg": 0.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-54.0, 0.0, 54.0, 138.0, -138.0],
        "bends": [-9.0, 0.0, 9.0, -7.0, 7.0],
        "shapes": (
            ("theta", "halo_arc", "orbital_arc_cw", "crescent_stud"),
            ("double_ring", "orb_ring6", "orbital_arc_ccw", "tri_cluster"),
            ("spiral_knot", "knot_loop", "braided_loop", "nested_tri"),
            ("shield_kite", "bell_clapper", "mirror_horns", "bridge_pod"),
            ("scales_beam", "twin_drop", "double_diamond", "fan_tassel"),
        ),
    },
    # 254. Vĩnh Hằng Đạo — Way of Eternity (timeless immortal tripod vessel)
    "sil_vinh_hang": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("chalice_cup", "halo_arc", "twin_drop", "crescent_stud"),
            ("mini_pagoda", "spire_finial", "twin_leaf", "spear_fin"),
            ("eye", "lotus_bud", "orbital_arc_cw", "kite_tail"),
            ("shield_kite", "bell_clapper", "mirror_horns", "bridge_pod"),
            ("prism_cut", "crescent_tip", "fork_twin", "crescent_stud"),
        ),
    },
}

SILHOUETTES: dict[str, Callable] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
