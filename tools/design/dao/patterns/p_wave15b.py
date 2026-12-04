#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 15b (4 Companion + 4 Arts Daos, Docs 231-238)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 231. Giao Đạo — Way of the Flood Dragon (winding river-dragon cascade)
    "sil_giao_long": {
        "macro": "cascade_flow",
        "rotate_deg": 12.0,
        "angles": [-118.0, 108.0, -110.0, 112.0, -156.0],
        "r2_len": 4.1,
        "shapes": (
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("gate_torii", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "tri_cluster"),
            ("trident_crown", "trident_head", "fork_splay", "kite_tail"),
            ("shield_kite", "orb_ring5", "orbital_arc_ccw", "nested_tri"),
        ),
    },
    # 232. Linh Viên Đạo — Way of the Cloud Ape (leaping winged crest)
    "sil_linh_vuu": {
        "macro": "winged_crest",
        "rotate_deg": -6.0,
        "r2_len": 3.9,
        "shapes": (
            ("stepped_wing", "forked_banner", "twin_leaf", "wing_vane"),
            ("claw_hook", "hook_tip", "pinwheel_arm", "tri_cluster"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "nested_tri"),
            ("prism_cut", "orb_ring5", "double_diamond", "spear_fin"),
            ("crown_arch", "spire_finial", "fork_splay", "kite_tail"),
        ),
    },
    # 233. Kim Ô Đạo — Way of the Three-Legged Crow (radiant solar wheel)
    "sil_kim_o": {
        "macro": "custom_spokes",
        "rotate_deg": 15.0,
        "spoke_angles": [-90.0, -18.0, 54.0, 126.0, 198.0],
        "spoke_len": 4.1,
        "r2_len": 3.9,
        "shapes": (
            ("star_burst5", "halo_arc", "orbital_arc_cw", "tri_cluster"),
            ("crown_arch", "spire_finial", "mirror_horns", "wing_vane"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "fan_tassel"),
            ("lantern_cage", "lantern_drop", "orbital_arc_ccw", "nested_tri"),
            ("trident_crown", "trident_head", "fork_splay", "kite_tail"),
        ),
    },
    # 234. Ngọc Thố Đạo — Way of the Moon Hare (twin crescent dual polar)
    "sil_ngoc_tho": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-8.0, 0.0, 8.0, -6.0, 6.0],
        "shapes": (
            ("fan_ribs", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("chalice_cup", "orb_ring5", "twin_leaf", "twin_bud"),
            ("lotus_core", "lotus_bud", "double_diamond", "nested_tri"),
            ("cauldron_bowl", "bell_clapper", "braided_loop", "bridge_pod"),
            ("shield_kite", "twin_drop", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 235. Văn Đạo — Way of Living Literature (stacked classical scrolls)
    "sil_van_chu": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "r2_len": 3.9,
        "shapes": (
            ("bridge_span", "scroll_roll", "double_diamond", "bridge_pod"),
            ("gate_torii", "forked_banner", "mirror_horns", "nested_tri"),
            ("lantern_cage", "lantern_drop", "braided_loop", "tri_cluster"),
            ("scales_beam", "diamond_ring", "fork_splay", "fan_tassel"),
            ("pagoda_3tier", "spire_finial", "hex_web", "mini_pagoda"),
        ),
    },
    # 236. Cơ Quan Đạo — Way of Celestial Clockwork (interlocking tripod gearwork)
    "sil_lu_ban": {
        "macro": "tripod_vessel",
        "rotate_deg": 9.0,
        "r2_len": 4.0,
        "shapes": (
            ("wheel_spokes", "orb_ring6", "hex_web", "tri_cluster"),
            ("cauldron_bowl", "bell_clapper", "braided_loop", "bridge_pod"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "nested_tri"),
            ("scales_beam", "hook_tip", "pinwheel_arm", "spear_fin"),
            ("bell_dome", "orb_ring5", "anchor_hook", "kite_tail"),
        ),
    },
    # 237. Pháo Hỏa Đạo — Way of Starfire Pyrotechnics (ascending starfire chain)
    "sil_phung_hoa": {
        "macro": "constellation_chain",
        "rotate_deg": -14.0,
        "r2_len": 3.9,
        "shapes": (
            ("star_burst5", "arrow_barb", "pinwheel_arm", "spear_fin"),
            ("prism_cut", "spire_finial", "spindle_needle", "kite_tail"),
            ("lantern_cage", "lantern_drop", "orbital_arc_cw", "tri_cluster"),
            ("fan_ribs", "halo_arc", "fork_splay", "fan_tassel"),
            ("trident_crown", "trident_head", "crescent_wing", "crescent_stud"),
        ),
    },
    # 238. Cổ Sắt Đạo — Way of the Twenty-Five-String Se (resonant soundboard mandala)
    "sil_duong_cam": {
        "macro": "concentric_mandala",
        "rotate_deg": 20.0,
        "r2_len": 3.9,
        "shapes": (
            ("double_ring", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("bridge_span", "scroll_roll", "braided_loop", "bridge_pod"),
            ("bell_dome", "halo_arc", "double_diamond", "fan_tassel"),
            ("lotus_core", "lotus_bud", "orbital_arc_ccw", "twin_bud"),
            ("triple_braid", "diamond_ring", "hex_web", "crescent_stud"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
