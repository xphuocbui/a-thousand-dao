#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 12a (8 Open Rules Ways, Docs 175-182)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 175. Chính Đạo — Way of Righteous Orthodoxy (upright broad-daylight winged crest)
    "sil_chinh": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("crown_arch", "spire_finial", "hex_web", "tri_cluster"),
            ("scales_beam", "orb_ring6", "orbital_arc_cw", "nested_tri"),
            ("shield_kite", "outer_arrow", "mirror_horns", "spear_fin"),
            ("gate_torii", "diamond_ring", "double_diamond", "kite_tail"),
            ("prism_cut", "lantern_drop", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 176. Tà Đạo — Way of Heterodox Guile (twisting serpentine heterodox cascade)
    "sil_ta_heterodox": {
        "macro": "cascade_flow",
        "rotate_deg": 14.0,
        "angles": [-128.0, 102.0, -114.0, 118.0, -152.0],
        "r2_len": 4.0,
        "shapes": (
            ("claw_hook", "hook_tip", "anchor_hook", "crescent_stud"),
            ("spiral_knot", "knot_loop", "pinwheel_arm", "wing_vane"),
            ("eye", "crescent_tip", "crescent_wing", "kite_tail"),
            ("fork_splay", "arrow_barb", "braided_loop", "spear_fin"),
            ("spindle_needle", "lantern_drop", "orbital_arc_ccw", "tri_cluster"),
        ),
    },
    # 177. Tham Đạo — Way of Bottomless Avarice (siphoning constellation chain)
    "sil_tham": {
        "macro": "constellation_chain",
        "rotate_deg": 12.0,
        "shapes": (
            ("coin", "orb_ring5", "orbital_arc_cw", "twin_bud"),
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("claw_hook", "hook_tip", "double_diamond", "nested_tri"),
            ("chalice_cup", "twin_drop", "braided_loop", "bridge_pod"),
            ("lantern_cage", "lantern_drop", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 178. Xả Đạo — Way of Great Renunciation (outward radiating mandala)
    "sil_xa_renounce": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "mirror_horns", "tri_cluster"),
            ("star_burst5", "orb_ring6", "orbital_arc_cw", "spear_fin"),
            ("fan_ribs", "crescent_tip", "pinwheel_arm", "fan_tassel"),
            ("prism_cut", "diamond_ring", "orbital_arc_ccw", "nested_tri"),
            ("double_ring", "spire_finial", "crescent_wing", "kite_tail"),
        ),
    },
    # 179. Cấm Chế Đạo — Way of Forbidden Restrictions (layered seal strata)
    "sil_cam_che": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("pagoda_3tier", "spire_finial", "hex_web", "tri_cluster"),
            ("gate_torii", "diamond_ring", "double_diamond", "nested_tri"),
            ("double_kite", "knot_loop", "braided_loop", "bridge_pod"),
            ("diamond_lattice", "orb_ring6", "mirror_horns", "spear_fin"),
            ("bell_dome", "bell_clapper", "orbital_arc_cw", "crescent_stud"),
        ),
    },
    # 180. Khế Ước Đạo — Way of Binding Pacts (symmetric dual-polar covenant scales)
    "sil_khe_pact": {
        "macro": "dual_polar",
        "rotate_deg": 0.0,
        "pole_r": 4.2,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-6.0, 0.0, 6.0, -6.0, 6.0],
        "shapes": (
            ("scales_beam", "orb_ring5", "double_diamond", "tri_cluster"),
            ("bridge_span", "twin_drop", "hex_web", "bridge_pod"),
            ("double_diamond", "knot_loop", "mirror_horns", "nested_tri"),
            ("hourglass", "outer_diamond5", "orbital_arc_cw", "crescent_stud"),
            ("shield_kite", "halo_arc", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 181. Lực Đạo — Way of Absolute Force (heavy grounded tripod vessel)
    "sil_luc": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("shield_kite", "outer_arrow", "mirror_horns", "spear_fin"),
            ("pagoda_3tier", "spire_finial", "double_diamond", "nested_tri"),
            ("bridge_span", "orb_ring6", "braided_loop", "bridge_pod"),
            ("crown_arch", "arrow_barb", "fork_splay", "kite_tail"),
        ),
    },
    # 182. Mặc Diệt Đạo — Way of Quiet Obliteration (void-erasing radial spokes)
    "sil_mac_diet": {
        "macro": "custom_spokes",
        "rotate_deg": 9.0,
        "angles": [-162.0, -90.0, -18.0, 54.0, 126.0],
        "r1": [4.3, 4.5, 4.3, 4.4, 4.4],
        "r2": [8.5, 8.8, 8.5, 8.6, 8.6],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("eye", "halo_arc", "orbital_arc_ccw", "nested_tri"),
            ("spindle_needle", "crescent_tip", "orbital_arc_cw", "spear_fin"),
            ("hourglass", "outer_kite", "double_diamond", "tri_cluster"),
            ("double_ring", "orb_ring5", "crescent_wing", "crescent_stud"),
            ("lantern_cage", "lantern_drop", "braided_loop", "kite_tail"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
