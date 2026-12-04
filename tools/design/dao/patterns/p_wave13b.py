#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 13b (8 Mixed Ways, Docs 199-206)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 199. Đoạn Tuyệt Đạo — Way of Desperate Extremity (flared last-stand crest)
    "sil_doan_tuyet": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("forked_banner", "spire_finial", "mirror_horns", "spear_fin"),
            ("claw_hook", "arrow_barb", "crescent_wing", "tri_cluster"),
            ("star_burst5", "outer_arrow", "fork_splay", "nested_tri"),
            ("shield_kite", "crescent_tip", "double_diamond", "kite_tail"),
            ("spindle_needle", "hook_tip", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 200. Liên Hoàn Đạo — Way of Unbroken Chains (linked chain of cascading arts)
    "sil_lien_hoan": {
        "macro": "constellation_chain",
        "rotate_deg": 12.0,
        "shapes": (
            ("triple_braid", "knot_loop", "braided_loop", "twin_bud"),
            ("spiral_knot", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("double_ring", "halo_arc", "pinwheel_arm", "crescent_stud"),
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("wheel_spokes", "orb_ring6", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 201. Tích Lũy Đạo — Way of Patient Accumulation (deep tripod reservoir)
    "sil_tich_luy": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "orbital_arc_cw", "tri_cluster"),
            ("chalice_cup", "lantern_drop", "crescent_wing", "spear_fin"),
            ("hourglass", "lotus_bud", "pinwheel_arm", "nested_tri"),
            ("lens", "crescent_tip", "halo_arc", "crescent_stud"),
            ("bowtie", "twin_drop", "mirror_horns", "fan_tassel"),
        ),
    },
    # 202. Chuyển Hóa Đạo — Way of Elemental Transmutation (rotating five-phase mandala)
    "sil_chuyen_hoa": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "tri_cluster"),
            ("star_burst5", "orb_ring5", "pinwheel_arm", "nested_tri"),
            ("prism_cut", "diamond_ring", "orbital_arc_ccw", "crescent_stud"),
            ("spiral_knot", "knot_loop", "double_diamond", "twin_bud"),
            ("concentric", "halo_arc", "braided_loop", "fan_tassel"),
        ),
    },
    # 203. Song Hành Đạo — Way of the Twin Path (mirrored dual-actor poles)
    "sil_song_hanh": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-7.0, 0.0, 7.0, -5.0, 5.0],
        "shapes": (
            ("twin_leaf", "twin_drop", "mirror_horns", "twin_bud"),
            ("fork_twin", "spire_finial", "fork_splay", "tri_cluster"),
            ("bridge_span", "orb_ring5", "braided_loop", "bridge_pod"),
            ("double_kite", "outer_kite", "double_diamond", "nested_tri"),
            ("bowtie", "halo_arc", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 204. Lưu Truyền Đạo — Way of Eternal Transmission (layered generational strata)
    "sil_luu_truyen": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("pagoda_3tier", "spire_finial", "braided_loop", "tri_cluster"),
            ("scroll_roll", "lantern_drop", "double_diamond", "nested_tri"),
            ("mini_pagoda", "bell_clapper", "hex_web", "bridge_pod"),
            ("crown_arch", "halo_arc", "mirror_horns", "crescent_stud"),
            ("diamond_lattice", "diamond_ring", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 205. Thiên Cơ Đạo — Way of Celestial Mechanisms (astrolabe 5-spoke gear)
    "sil_thien_co": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-162.0, -90.0, -18.0, 54.0, 126.0],
        "r1": [4.3, 4.5, 4.3, 4.4, 4.4],
        "r2": [8.5, 8.8, 8.5, 8.6, 8.6],
        "bends": [5.0, 0.0, -5.0, 4.0, -4.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("wheel_spokes", "orb_ring6", "orbital_arc_cw", "tri_cluster"),
            ("scales_beam", "outer_hex", "hex_web", "nested_tri"),
            ("hourglass", "spire_finial", "double_diamond", "crescent_stud"),
            ("eye", "halo_arc", "orbital_arc_ccw", "kite_tail"),
            ("star", "outer_diamond5", "pinwheel_arm", "fan_tassel"),
        ),
    },
    # 206. Huyền Môn Đạo — Way of the Arcane Gate (cascading threshold portals)
    "sil_huyen_mon": {
        "macro": "cascade_flow",
        "rotate_deg": -10.0,
        "angles": [-118.0, 110.0, -110.0, 116.0, -154.0],
        "r2_len": 4.0,
        "shapes": (
            ("gate_torii", "spire_finial", "mirror_horns", "spear_fin"),
            ("window", "crescent_tip", "orbital_arc_cw", "tri_cluster"),
            ("lens", "halo_arc", "crescent_wing", "kite_tail"),
            ("stepped_wing", "twin_drop", "fork_splay", "nested_tri"),
            ("shield_kite", "lantern_drop", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
