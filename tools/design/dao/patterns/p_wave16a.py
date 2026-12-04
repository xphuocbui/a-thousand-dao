#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 16a (8 Open Soul Ways, Docs 239-246)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 239. Khô Vinh Đạo — Way of Wither & Bloom (dual-polar cycle of decay and renewal)
    "sil_kho_vinh": {
        "macro": "dual_polar",
        "rotate_deg": 8.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-7.0, 0.0, 7.0, -6.0, 6.0],
        "shapes": (
            ("lotus_core", "lotus_bud", "twin_bud", "crescent_stud"),
            ("twin_leaf", "twin_drop", "orbital_arc_cw", "tri_cluster"),
            ("chalice_cup", "lantern_drop", "braided_loop", "nested_tri"),
            ("spindle_needle", "crescent_tip", "fork_splay", "spear_fin"),
            ("spiral_knot", "halo_arc", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 240. Thần Niệm Đạo — Way of Divine Thought (sweeping winged divine-sense crest)
    "sil_than_niem": {
        "macro": "winged_crest",
        "rotate_deg": -4.0,
        "shapes": (
            ("eye", "spire_finial", "orbital_arc_cw", "spear_fin"),
            ("wing_vane", "crescent_tip", "crescent_wing", "kite_tail"),
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("star_burst5", "arrow_barb", "fork_splay", "tri_cluster"),
            ("spindle_needle", "orb_ring5", "pinwheel_arm", "crescent_stud"),
        ),
    },
    # 241. Tinh Thần Đạo — Way of Astral Spirit (concentric astral-halo mandala)
    "sil_tinh_than": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("star", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("double_ring", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("lantern_cage", "lantern_drop", "double_diamond", "nested_tri"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "twin_bud"),
            ("chalice_cup", "orb_ring5", "braided_loop", "fan_tassel"),
        ),
    },
    # 242. Giác Ngộ Đạo — Way of Sudden Enlightenment (radiant five-spoke epiphany star)
    "sil_giac_ngo": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-90.0, -18.0, 54.0, 126.0, 198.0],
        "r1": [4.4, 4.2, 4.3, 4.3, 4.2],
        "r2": [8.6, 8.3, 8.5, 8.5, 8.3],
        "bends": [0.0, 8.0, -8.0, 8.0, -8.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("star_burst5", "spire_finial", "orbital_arc_cw", "spear_fin"),
            ("prism_cut", "diamond_ring", "double_diamond", "tri_cluster"),
            ("diamond_lattice", "halo_arc", "fork_splay", "nested_tri"),
            ("wheel_spokes", "orb_ring5", "pinwheel_arm", "crescent_stud"),
            ("lotus_core", "lotus_bud", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 243. Thanh Tịnh Đạo — Way of Immaculate Purity (serene cascading lotus-stream)
    "sil_thanh_tinh": {
        "macro": "cascade_flow",
        "rotate_deg": 6.0,
        "angles": [-118.0, 106.0, -110.0, 112.0, -156.0],
        "r2_len": 4.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "double_diamond", "nested_tri"),
            ("bell_dome", "bell_clapper", "orbital_arc_cw", "crescent_stud"),
            ("chalice_cup", "twin_drop", "fork_splay", "twin_bud"),
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("prism_cut", "orb_ring5", "orbital_arc_ccw", "nested_tri"),
        ),
    },
    # 244. Minh Tâm Đạo — Way of the Mirror Mind (bronze-mirror tripod cauldron)
    "sil_bi_minh": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("eye", "halo_arc", "mirror_horns", "tri_cluster"),
            ("cauldron_bowl", "bell_clapper", "hex_web", "nested_tri"),
            ("shield_kite", "diamond_ring", "double_diamond", "crescent_stud"),
            ("scales_beam", "twin_drop", "orbital_arc_cw", "bridge_pod"),
            ("double_ring", "orb_ring6", "braided_loop", "fan_tassel"),
        ),
    },
    # 245. Quyết Tâm Đạo — Way of Iron Resolve (unbending spine and ribcage)
    "sil_quyet_tam": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.8,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": -6.0,
        "shapes": (
            ("trident_crown", "trident_head", "fork_splay", "spear_fin"),
            ("shield_kite", "arrow_barb", "mirror_horns", "nested_tri"),
            ("spindle_needle", "spire_finial", "double_diamond", "kite_tail"),
            ("claw_hook", "hook_tip", "anchor_hook", "tri_cluster"),
            ("diamond_lattice", "diamond_ring", "braided_loop", "fan_tassel"),
        ),
    },
    # 246. Hồn Phách Đạo — Way of the Three Hun & Seven Po (constellation chain of soul-nodes)
    "sil_hon_phach": {
        "macro": "constellation_chain",
        "rotate_deg": 14.0,
        "shapes": (
            ("lantern_cage", "lantern_drop", "orbital_arc_cw", "tri_cluster"),
            ("spiral_knot", "knot_loop", "braided_loop", "crescent_stud"),
            ("double_ring", "orb_ring6", "hex_web", "nested_tri"),
            ("lotus_core", "lotus_bud", "orbital_arc_ccw", "twin_bud"),
            ("chalice_cup", "twin_drop", "pinwheel_arm", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
