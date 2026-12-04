#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 12b (8 Open Ways: Rules, Docs 183-190)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 183. Cực Cảnh Đạo — Way of the Extreme Limit (flaring overdrive wings)
    "sil_cuc_canh": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("star_burst5", "arrow_barb", "orbital_arc_cw", "spear_fin"),
            ("spindle_needle", "spire_finial", "fork_splay", "tri_cluster"),
            ("wing_vane", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "nested_tri"),
            ("prism_cut", "orb_ring5", "pinwheel_arm", "kite_tail"),
        ),
    },
    # 184. Khai Khí Đạo — Way of Primal Breath (expanding breath mandala)
    "sil_khai_khi": {
        "macro": "concentric_mandala",
        "rotate_deg": 14.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "twin_bud"),
            ("double_ring", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("chalice_cup", "lantern_drop", "braided_loop", "tri_cluster"),
            ("fan_ribs", "orb_ring6", "pinwheel_arm", "fan_tassel"),
            ("cauldron_bowl", "bell_clapper", "mirror_horns", "nested_tri"),
        ),
    },
    # 185. Kinh Mạch Đạo — Way of Meridian Architecture (central spine with branching channels)
    "sil_kinh_mach": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.5,
        "rib_len": 3.9,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": -6.0,
        "shapes": (
            ("spiral_knot", "knot_loop", "braided_loop", "bridge_pod"),
            ("bridge_span", "twin_drop", "hex_web", "tri_cluster"),
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("diamond_lattice", "diamond_ring", "orbital_arc_cw", "nested_tri"),
            ("trident_crown", "trident_head", "double_diamond", "kite_tail"),
        ),
    },
    # 186. Ngũ Tạng Đạo — Way of the Five Viscera (inner five-organ tripod cauldron)
    "sil_ngu_tang": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("shield_kite", "orb_ring6", "orbital_arc_ccw", "nested_tri"),
            ("lotus_core", "lotus_bud", "double_diamond", "crescent_stud"),
            ("chalice_cup", "lantern_drop", "mirror_horns", "fan_tassel"),
            ("pagoda_3tier", "spire_finial", "braided_loop", "bridge_pod"),
        ),
    },
    # 187. Thần Thông Đạo — Way of Miraculous Arts (radiant 5-spoke dharma wheel)
    "sil_than_thong": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-162.0, -90.0, -18.0, 54.0, 126.0],
        "r1": [4.2, 4.6, 4.2, 4.4, 4.4],
        "r2": [8.4, 9.0, 8.4, 8.6, 8.6],
        "bends": [6.0, 0.0, -6.0, 6.0, -6.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("star_burst5", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("trident_crown", "trident_head", "fork_splay", "spear_fin"),
            ("lantern_cage", "lantern_drop", "hex_web", "fan_tassel"),
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("crown_arch", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
        ),
    },
    # 188. Vạn Pháp Đạo — Way of Myriad Methods (interlinked method-star constellation)
    "sil_van_phap": {
        "macro": "constellation_chain",
        "rotate_deg": 12.0,
        "shapes": (
            ("prism_cut", "orb_ring6", "orbital_arc_cw", "tri_cluster"),
            ("wheel_spokes", "halo_arc", "pinwheel_arm", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "crescent_stud"),
            ("spiral_knot", "knot_loop", "braided_loop", "kite_tail"),
            ("lantern_cage", "twin_drop", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 189. Chân Giả Đạo — Way of Truth & Falsehood (mirror-image dual polar)
    "sil_chan_gia": {
        "macro": "dual_polar",
        "rotate_deg": 8.0,
        "pole_r": 4.2,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 136.0, -136.0],
        "bends": [-10.0, 0.0, 10.0, -8.0, 8.0],
        "shapes": (
            ("lens", "halo_arc", "mirror_horns", "tri_cluster"),
            ("double_ring", "orb_ring5", "orbital_arc_cw", "nested_tri"),
            ("crescent_wing", "crescent_tip", "orbital_arc_ccw", "crescent_stud"),
            ("hourglass", "twin_drop", "double_diamond", "kite_tail"),
            ("fan_ribs", "bell_clapper", "pinwheel_arm", "fan_tassel"),
        ),
    },
    # 190. Thái Sơ Đạo — Way of the First Origin (primordial dawn cascade)
    "sil_thai_so": {
        "macro": "cascade_flow",
        "rotate_deg": -8.0,
        "angles": [-116.0, 110.0, -108.0, 112.0, -152.0],
        "r2_len": 4.0,
        "shapes": (
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("shield_kite", "arrow_barb", "mirror_horns", "kite_tail"),
            ("trident_crown", "trident_head", "orbital_arc_cw", "tri_cluster"),
            ("prism_cut", "twin_drop", "orbital_arc_ccw", "nested_tri"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
