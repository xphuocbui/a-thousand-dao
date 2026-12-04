#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 13a (8 Mixed Open Ways, Docs 191-198)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 191. Cân Bằng Đạo — Way of Dynamic Equilibrium (twin balanced scales)
    "sil_can_bang": {
        "macro": "dual_polar",
        "rotate_deg": 0.0,
        "pole_r": 4.2,
        "r2_len": 4.0,
        "angles": [-60.0, 0.0, 60.0, 120.0, -120.0],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "double_diamond", "tri_cluster"),
            ("bridge_span", "halo_arc", "mirror_horns", "nested_tri"),
            ("star_burst5", "orb_ring5", "orbital_arc_cw", "crescent_stud"),
            ("shield_kite", "diamond_ring", "orbital_arc_ccw", "bridge_pod"),
            ("prism_cut", "twin_drop", "braided_loop", "fan_tassel"),
        ),
    },
    # 192. Nguyện Vọng Đạo — Way of Vows & Prayers (sacred prayer mandala)
    "sil_nguyen_vong": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "fan_tassel"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "crescent_stud"),
            ("wheel_spokes", "halo_arc", "orbital_arc_ccw", "tri_cluster"),
            ("prism_cut", "orb_ring6", "crescent_wing", "nested_tri"),
            ("chalice_cup", "lantern_drop", "braided_loop", "kite_tail"),
        ),
    },
    # 193. Cuồng Vọng Đạo — Way of Sacred Madness (jagged manic wings)
    "sil_cuong_vong": {
        "macro": "winged_crest",
        "rotate_deg": -6.0,
        "shapes": (
            ("star_burst5", "arrow_barb", "fork_splay", "spear_fin"),
            ("claw_hook", "hook_tip", "mirror_horns", "kite_tail"),
            ("spindle_needle", "spire_finial", "pinwheel_arm", "tri_cluster"),
            ("trident_crown", "trident_head", "crescent_wing", "nested_tri"),
            ("stepped_wing", "crescent_tip", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 194. Tàng Ẩn Đạo — Way of Deep Concealment (slipping shadow cascade)
    "sil_tang_an": {
        "macro": "cascade_flow",
        "rotate_deg": 14.0,
        "angles": [-115.0, 105.0, -110.0, 112.0, -152.0],
        "r2_len": 4.0,
        "shapes": (
            ("crescent_wing", "crescent_tip", "orbital_arc_ccw", "crescent_stud"),
            ("shield_kite", "twin_drop", "mirror_horns", "kite_tail"),
            ("spindle_needle", "arrow_barb", "fork_splay", "spear_fin"),
            ("lantern_cage", "lantern_drop", "braided_loop", "twin_bud"),
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "nested_tri"),
        ),
    },
    # 195. Biến Huyễn Đạo — Way of Profound Mystery (shifting mist constellation)
    "sil_bien_huyen": {
        "macro": "constellation_chain",
        "rotate_deg": 18.0,
        "shapes": (
            ("prism_cut", "orb_ring5", "pinwheel_arm", "tri_cluster"),
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "crescent_stud"),
            ("double_ring", "halo_arc", "orbital_arc_ccw", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "kite_tail"),
            ("lotus_core", "lotus_bud", "braided_loop", "fan_tassel"),
        ),
    },
    # 196. Hoán Chuyển Đạo — Way of Nine Revolutions (nine-turn tripod vessel)
    "sil_hoan_chuyen": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "twin_bud"),
            ("wheel_spokes", "orb_ring6", "orbital_arc_ccw", "nested_tri"),
            ("chalice_cup", "lantern_drop", "braided_loop", "crescent_stud"),
            ("spiral_knot", "knot_loop", "double_diamond", "bridge_pod"),
        ),
    },
    # 197. Phản Xạ Đạo — Way of the True Mirror (octagonal mirror lattice)
    "sil_phan_xa": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": [4.3, 4.4, 4.5, 4.4, 4.3],
        "r2": [8.4, 8.6, 8.8, 8.6, 8.4],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("shield_kite", "orb_ring6", "mirror_horns", "tri_cluster"),
            ("double_ring", "halo_arc", "orbital_arc_cw", "crescent_stud"),
            ("diamond_lattice", "spire_finial", "orbital_arc_ccw", "spear_fin"),
            ("lantern_cage", "lantern_drop", "hex_web", "fan_tassel"),
        ),
    },
    # 198. Áp Chế Đạo — Way of Sovereign Suppression (imperial tiered bastion)
    "sil_ap_che": {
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
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
