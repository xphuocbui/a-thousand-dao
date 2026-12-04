#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 19b (8 Crowning Synthesis Ways, Docs 295-302)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 295. Khai Thiên Đạo — Way of World-Cleaving (sweeping twin-wing axe crest)
    "sil_khai_thien": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("forked_banner", "spire_finial", "mirror_horns", "spear_fin"),
            ("shield_kite", "arrow_barb", "crescent_wing", "kite_tail"),
            ("trident_crown", "trident_head", "fork_splay", "tri_cluster"),
            ("prism_cut", "crescent_tip", "orbital_arc_cw", "nested_tri"),
            ("double_diamond", "diamond_ring", "braided_loop", "crescent_stud"),
        ),
    },
    # 296. Hoàn Vũ Đạo — Way of the All-Encompassing Firmament (concentric cosmic dome)
    "sil_hoan_vu": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("bell_dome", "halo_arc", "orbital_arc_cw", "tri_cluster"),
            ("double_ring", "orb_ring6", "orbital_arc_ccw", "nested_tri"),
            ("crown_arch", "spire_finial", "hex_web", "crescent_stud"),
            ("lantern_cage", "lantern_drop", "braided_loop", "fan_tassel"),
            ("diamond_lattice", "diamond_ring", "mirror_horns", "kite_tail"),
        ),
    },
    # 297. Tưởng Niệm Đạo — Way of Ancestral Remembrance (luminous memory-star chain)
    "sil_tuong_niem": {
        "macro": "constellation_chain",
        "rotate_deg": -14.0,
        "shapes": (
            ("star_burst5", "orb_ring5", "orbital_arc_cw", "twin_bud"),
            ("lantern_cage", "lantern_drop", "crescent_wing", "tri_cluster"),
            ("scroll_roll", "twin_drop", "braided_loop", "fan_tassel"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "nested_tri"),
            ("spiral_knot", "knot_loop", "orbital_arc_ccw", "crescent_stud"),
        ),
    },
    # 298. Thiên Chức Đạo — Way of Celestial Weaving (tiered loom-and-shuttle strata)
    "sil_thien_chuc": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("pagoda_3tier", "twin_drop", "orbital_arc_cw", "fan_tassel"),
            ("spindle_needle", "spire_finial", "fork_splay", "kite_tail"),
            ("diamond_lattice", "diamond_ring", "hex_web", "nested_tri"),
            ("spiral_knot", "knot_loop", "braided_loop", "tri_cluster"),
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "crescent_stud"),
        ),
    },
    # 299. Bất Định Đạo — Way of Infinite Uncertainty (asymmetric cyclic cascade)
    "sil_bat_dinh": {
        "macro": "cascade_flow",
        "rotate_deg": 18.0,
        "angles": [-128.0, 102.0, -108.0, 118.0, -152.0],
        "r2_len": 4.1,
        "shapes": (
            ("hourglass", "halo_arc", "pinwheel_arm", "kite_tail"),
            ("claw_hook", "hook_tip", "orbital_arc_ccw", "spear_fin"),
            ("prism_cut", "crescent_tip", "mirror_horns", "tri_cluster"),
            ("spiral_knot", "twin_drop", "crescent_wing", "nested_tri"),
            ("star_burst5", "orb_ring5", "orbital_arc_cw", "crescent_stud"),
        ),
    },
    # 300. Nhất Khí Đạo — Way of the One Primordial Breath (tripod cauldron splitting into 3 echoes)
    "sil_nhat_khi": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "orbital_arc_cw", "tri_cluster"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "twin_bud"),
            ("chalice_cup", "lantern_drop", "orbital_arc_ccw", "nested_tri"),
            ("double_ring", "orb_ring6", "braided_loop", "fan_tassel"),
            ("spindle_needle", "twin_drop", "fork_splay", "crescent_stud"),
        ),
    },
    # 301. Vạn Cổ Đạo — Way of Ten Thousand Ages (twin-root & evergreen canopy polar)
    "sil_van_co": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.4,
        "r2_len": 4.0,
        "angles": [-52.0, 0.0, 52.0, 136.0, -136.0],
        "bends": [-10.0, 0.0, 10.0, -7.0, 7.0],
        "shapes": (
            ("lotus_core", "lotus_bud", "twin_leaf", "twin_bud"),
            ("pagoda_3tier", "spire_finial", "hex_web", "tri_cluster"),
            ("chalice_cup", "twin_drop", "braided_loop", "nested_tri"),
            ("bridge_span", "orb_ring5", "orbital_arc_cw", "bridge_pod"),
            ("scroll_roll", "halo_arc", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 302. Thái Nhất Đạo — Way of the Supreme One (grand 5-spoke harmonizing synthesis)
    "sil_thai_nhat": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-90.0, -18.0, 54.0, 126.0, 198.0],
        "r1": [4.4, 4.4, 4.4, 4.4, 4.4],
        "r2": [8.7, 8.7, 8.7, 8.7, 8.7],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("crown_arch", "orb_ring6", "orbital_arc_cw", "tri_cluster"),
            ("diamond_lattice", "diamond_ring", "hex_web", "nested_tri"),
            ("lotus_core", "lotus_bud", "braided_loop", "twin_bud"),
            ("star_burst5", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("prism_cut", "spire_finial", "double_diamond", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
