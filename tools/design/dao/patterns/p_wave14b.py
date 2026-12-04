#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 14b (8 Arms Ways, Docs 215-222)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 215. Kích Đạo — Way of the Crescent Halberd (sweeping crescent wings & central pike)
    "sil_kich_halberd": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("trident_crown", "trident_head", "mirror_horns", "spear_fin"),
            ("claw_hook", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("forked_banner", "spire_finial", "fork_splay", "kite_tail"),
            ("shield_kite", "hook_tip", "anchor_hook", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "tri_cluster"),
        ),
    },
    # 216. Tiêu Đạo — Way of Throwing Darts (agile cascading dart volley)
    "sil_tieu_dart": {
        "macro": "cascade_flow",
        "rotate_deg": 12.0,
        "angles": [-116.0, 108.0, -108.0, 114.0, -154.0],
        "r2_len": 4.0,
        "shapes": (
            ("spindle_needle", "arrow_barb", "fork_splay", "spear_fin"),
            ("wing_vane", "crescent_tip", "orbital_arc_cw", "kite_tail"),
            ("prism_cut", "outer_arrow", "pinwheel_arm", "tri_cluster"),
            ("fan_ribs", "twin_drop", "crescent_wing", "fan_tassel"),
            ("double_kite", "outer_kite", "orbital_arc_ccw", "nested_tri"),
        ),
    },
    # 217. Chung Đạo — Way of the Golden Bell (tiered resonant bell)
    "sil_chuong_bell": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("spindle_needle", "bell_clapper", "halo_arc", "crescent_stud"),
            ("spindle_needle", "crescent_tip", "orbital_arc_cw", "spear_fin"),
            ("spindle_needle", "halo_arc", "orbital_arc_ccw", "kite_tail"),
            ("spindle_needle", "spire_finial", "orbital_arc_cw", "spear_fin"),
            ("fan_ribs", "lotus_bud", "crescent_wing", "spear_fin"),
        ),
    },
    # 218. Ám Khí Đạo — Way of Hidden Mechanisms (concealed spring-linked chain)
    "sil_am_khi": {
        "macro": "constellation_chain",
        "rotate_deg": -14.0,
        "shapes": (
            ("spiral_knot", "knot_loop", "braided_loop", "spear_fin"),
            ("lantern_cage", "lantern_drop", "hex_web", "kite_tail"),
            ("spindle_needle", "hook_tip", "pinwheel_arm", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "crescent_stud"),
            ("claw_hook", "arrow_barb", "triple_braid", "tri_cluster"),
        ),
    },
    # 219. Song Nhận Đạo — Way of Twin Blades (dual-polar left/right blade symmetry)
    "sil_song_kiem": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-10.0, 0.0, 10.0, -8.0, 8.0],
        "shapes": (
            ("fork_twin", "crescent_tip", "mirror_horns", "spear_fin"),
            ("double_kite", "outer_kite", "double_diamond", "kite_tail"),
            ("prism_cut", "spire_finial", "orbital_arc_cw", "tri_cluster"),
            ("wing_vane", "twin_drop", "orbital_arc_ccw", "nested_tri"),
            ("star_burst5", "arrow_barb", "crescent_wing", "crescent_stud"),
        ),
    },
    # 220. Trượng Đạo — Way of the Zen Scepter (grounded tripod scepter & shock rings)
    "sil_truong_staff": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("spindle_needle", "spire_finial", "halo_arc", "spear_fin"),
            ("prism_cut", "halo_arc", "orbital_arc_ccw", "kite_tail"),
            ("spindle_needle", "spire_finial", "orbital_arc_cw", "spear_fin"),
            ("chalice_cup", "lotus_bud", "orbital_arc_cw", "spear_fin"),
            ("wing_vane", "bell_clapper", "crescent_wing", "crescent_stud"),
        ),
    },
    # 221. Nỏ Đạo — Way of the Repeating Arbalest (bolt magazine spine & limb ribs)
    "sil_no_crossbow": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.9,
        "rib_angles": [-82.0, 82.0, -72.0, 72.0, 0.0],
        "rotate_deg": 0.0,
        "shapes": (
            ("anchor_hook", "arrow_barb", "fork_splay", "spear_fin"),
            ("bridge_span", "outer_arrow", "mirror_horns", "kite_tail"),
            ("stepped_wing", "crescent_tip", "crescent_wing", "tri_cluster"),
            ("prism_cut", "outer_diamond5", "double_diamond", "nested_tri"),
            ("trident_crown", "trident_head", "braided_loop", "crescent_stud"),
        ),
    },
    # 222. Cước Đạo — Way of Shadowless Kick (whirlwind 5-spoke kick arcs)
    "sil_cuoc_kick": {
        "macro": "custom_spokes",
        "rotate_deg": 14.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": [4.2, 4.4, 4.2, 4.4, 4.2],
        "r2": [8.4, 8.7, 8.4, 8.7, 8.4],
        "bends": [12.0, 14.0, 12.0, 14.0, 12.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("wheel_spokes", "crescent_tip", "pinwheel_arm", "kite_tail"),
            ("wing_vane", "halo_arc", "orbital_arc_cw", "spear_fin"),
            ("star_burst5", "orb_ring5", "orbital_arc_ccw", "tri_cluster"),
            ("fan_ribs", "twin_drop", "crescent_wing", "fan_tassel"),
            ("chalice_cup", "twin_drop", "triple_braid", "nested_tri"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
