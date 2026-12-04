#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 19a (8 Mixed Ways, Docs 287-294)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 287. Kính Đạo — Way of the Spirit Mirror (concentric reflective mandala)
    "sil_kinh_guong": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("lens", "halo_arc", "mirror_horns", "tri_cluster"),
            ("prism_cut", "diamond_ring", "orbital_arc_cw", "nested_tri"),
            ("window", "orb_ring6", "orbital_arc_ccw", "crescent_stud"),
            ("eye", "lotus_bud", "double_diamond", "kite_tail"),
            ("double_ring", "outer_diamond5", "hex_web", "fan_tassel"),
        ),
    },
    # 288. Ấn Tỷ Đạo — Way of the Imperial Seal (heavy tripod imperial stamp)
    "sil_ngoc_ty": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("pagoda_3tier", "orb_ring6", "hex_web", "tri_cluster"),
            ("cauldron_bowl", "outer_hex", "double_diamond", "nested_tri"),
            ("gate_torii", "bell_clapper", "anchor_hook", "bridge_pod"),
            ("shield_kite", "diamond_ring", "mirror_horns", "crescent_stud"),
            ("outer_totem", "spire_finial", "braided_loop", "mini_pagoda"),
        ),
    },
    # 289. Tỏa Liêm Đạo — Way of Spirit Chains (linked shackle constellation)
    "sil_xich_chain": {
        "macro": "constellation_chain",
        "rotate_deg": 14.0,
        "shapes": (
            ("braided_loop", "hook_tip", "anchor_hook", "spear_fin"),
            ("triple_braid", "knot_loop", "claw_hook", "tri_cluster"),
            ("bridge_span", "twin_drop", "spiral_knot", "bridge_pod"),
            ("diamond_lattice", "arrow_barb", "fork_splay", "nested_tri"),
            ("lantern_cage", "orb_ring5", "orbital_arc_cw", "kite_tail"),
        ),
    },
    # 290. Phương Vị Đạo — Way of Spatial Bearings (8-bearing compass spokes)
    "sil_phuong_vi": {
        "macro": "custom_spokes",
        "rotate_deg": 22.5,
        "angles": [-162.0, -90.0, -18.0, 54.0, 126.0],
        "r1": [4.3, 4.6, 4.3, 4.5, 4.5],
        "r2": [8.5, 8.9, 8.5, 8.7, 8.7],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("star_burst5", "outer_arrow", "pinwheel_arm", "kite_tail"),
            ("wheel_spokes", "orb_ring6", "orbital_arc_cw", "tri_cluster"),
            ("hourglass", "spire_finial", "fork_twin", "spear_fin"),
            ("scales_beam", "halo_arc", "orbital_arc_ccw", "nested_tri"),
            ("prism_cut", "outer_diamond5", "double_diamond", "crescent_stud"),
        ),
    },
    # 291. Mộng Tỉnh Đạo — Way of Lucid Awakening (winged third-eye crest)
    "sil_hon_giac": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("eye", "halo_arc", "mirror_horns", "twin_bud"),
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "tri_cluster"),
            ("crescent_wing", "crescent_tip", "stepped_wing", "crescent_stud"),
            ("bowtie", "forked_banner", "pinwheel_arm", "wing_vane"),
            ("chalice_cup", "lantern_drop", "orbital_arc_ccw", "nested_tri"),
        ),
    },
    # 292. Tùy Tâm Đạo — Way of Spontaneous Intent (free-flowing cascade)
    "sil_tuy_tam": {
        "macro": "cascade_flow",
        "rotate_deg": -10.0,
        "angles": [-118.0, 112.0, -108.0, 118.0, -152.0],
        "r2_len": 4.0,
        "shapes": (
            ("twin_leaf", "scroll_roll", "orbital_arc_ccw", "fan_tassel"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("bowtie", "twin_drop", "pinwheel_arm", "kite_tail"),
            ("lotus_core", "lotus_bud", "braided_loop", "tri_cluster"),
            ("double_kite", "orb_ring5", "orbital_arc_cw", "nested_tri"),
        ),
    },
    # 293. Linh Mạch Đạo — Way of Earthly Leylines (subterranean stratified veins)
    "sil_linh_mach": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("diamond_lattice", "diamond_ring", "hex_web", "tri_cluster"),
            ("bridge_span", "orb_ring5", "double_diamond", "bridge_pod"),
            ("lantern_cage", "lantern_drop", "braided_loop", "twin_bud"),
            ("cauldron_bowl", "orb_ring6", "orbital_arc_cw", "crescent_stud"),
            ("pagoda_3tier", "lotus_bud", "mirror_horns", "fan_tassel"),
        ),
    },
    # 294. Vạn Kiếp Đạo — Way of Ten Thousand Tribulations (heaven-earth lightning polarity)
    "sil_van_kiep": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.4,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 136.0, -136.0],
        "bends": [-9.0, 0.0, 9.0, -7.0, 7.0],
        "shapes": (
            ("trident_crown", "trident_head", "fork_splay", "spear_fin"),
            ("star", "outer_diamond5", "fork_twin", "tri_cluster"),
            ("spindle_needle", "spire_finial", "double_diamond", "nested_tri"),
            ("shield_kite", "arrow_barb", "mirror_horns", "kite_tail"),
            ("star_burst5", "orb_ring6", "pinwheel_arm", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
