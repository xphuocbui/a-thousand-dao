#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 10b (8 Open Ways: 2 Arts + 6 Soul)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 151. Khắc Ấn Đạo — Way of Engraved Seals (tiered seal-tablet strata)
    "sil_khat_seal": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "tier_y": 3.8,
        "side_x": 4.2,
        "angles": [-90.0, -48.0, 48.0, -132.0, 132.0],
        "shapes": (
            ("diamond_lattice", "outer_diamond5", "double_diamond", "nested_tri"),
            ("gate_torii", "scroll_roll", "bridge_span", "bridge_pod"),
            ("prism_cut", "orb_ring6", "hex_web", "tri_cluster"),
            ("trident_crown", "trident_head", "fork_splay", "spear_fin"),
            ("cauldron_bowl", "bell_clapper", "braided_loop", "kite_tail"),
        ),
    },
    # 152. Ngâm Vịnh Đạo — Way of Sacred Mantras (resonant mantra mandala)
    "sil_ngam_chant": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("bell_dome", "bell_clapper", "double_ring", "tri_cluster"),
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "crescent_stud"),
            ("wheel_spokes", "orb_ring5", "orbital_arc_ccw", "twin_bud"),
            ("crown_arch", "knot_loop", "braided_loop", "fan_tassel"),
            ("concentric", "spire_finial", "mirror_horns", "nested_tri"),
        ),
    },
    # 153. Chân Ngã Đạo — Way of the True Self (unshakeable tripod vessel)
    "sil_chan_nga": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "leg_r": 4.2,
        "top_r": 4.0,
        "shapes": (
            ("cauldron_bowl", "spire_finial", "double_diamond", "nested_tri"),
            ("shield_kite", "orb_ring6", "mirror_horns", "tri_cluster"),
            ("crown_arch", "trident_head", "fork_splay", "spear_fin"),
            ("theta", "outer_arrow", "bridge_span", "mini_pagoda"),
            ("star_burst5", "halo_arc", "diamond_lattice", "crescent_stud"),
        ),
    },
    # 154. Vô Ngã Đạo — Way of Selflessness (effortless flowing cascade)
    "sil_vo_nga": {
        "macro": "cascade_flow",
        "rotate_deg": -12.0,
        "angles": [-124.0, 112.0, -108.0, 116.0, -156.0],
        "r2_len": 4.0,
        "shapes": (
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "wing_vane"),
            ("twin_leaf", "twin_drop", "orbital_arc_ccw", "fan_tassel"),
            ("spiral_knot", "knot_loop", "pinwheel_arm", "tri_cluster"),
            ("lotus_core", "lotus_bud", "crescent_wing", "crescent_stud"),
            ("spindle_needle", "bell_clapper", "braided_loop", "kite_tail"),
        ),
    },
    # 155. Tín Đạo — Way of Unbroken Conviction (winged vow crest)
    "sil_tin": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "wing_x": 4.4,
        "wing_y": 3.4,
        "shapes": (
            ("trident_crown", "spire_finial", "fork_splay", "spear_fin"),
            ("shield_kite", "arrow_barb", "double_diamond", "nested_tri"),
            ("stepped_wing", "outer_kite", "mirror_horns", "wing_vane"),
            ("crown_arch", "forked_banner", "bridge_span", "kite_tail"),
            ("star_burst5", "orb_ring5", "outer_totem", "crescent_stud"),
        ),
    },
    # 156. Nghi Đạo — Way of Creative Doubt (dual-polar scrutiny scales)
    "sil_nghi": {
        "macro": "dual_polar",
        "rotate_deg": 8.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-56.0, 0.0, 56.0, 136.0, -136.0],
        "bends": [-10.0, 0.0, 10.0, -8.0, 8.0],
        "shapes": (
            ("scales_beam", "outer_diamond5", "double_diamond", "nested_tri"),
            ("eye", "diamond_ring", "orbital_arc_cw", "crescent_stud"),
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("diamond_lattice", "outer_hex", "hex_web", "hex_stat"),
            ("hourglass", "twin_drop", "pinwheel_arm", "kite_tail"),
        ),
    },
    # 157. Bi Ai Đạo — Way of Sorrowful Mercy (solemn mourning spine)
    "sil_bi_ai": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.7,
        "rib_len": 3.9,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": 6.0,
        "shapes": (
            ("lantern_cage", "lantern_drop", "crescent_wing", "tri_cluster"),
            ("bell_dome", "bell_clapper", "braided_loop", "fan_tassel"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "twin_bud"),
            ("lens", "scroll_roll", "orbital_arc_ccw", "bridge_pod"),
            ("cauldron_bowl", "crescent_tip", "theta", "crescent_stud"),
        ),
    },
    # 158. Vọng Đạo — Way of Waking Dream & Delusion (constellation mirage chain)
    "sil_vong_delusion": {
        "macro": "constellation_chain",
        "rotate_deg": -14.0,
        "step_r": 3.8,
        "branch_len": 3.8,
        "shapes": (
            ("eye", "halo_arc", "mirror_horns", "crescent_stud"),
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "kite_stat"),
            ("fan_ribs", "crescent_tip", "orbital_arc_ccw", "fan_tassel"),
            ("hourglass", "lollipop_long", "pinwheel_arm", "kite_tail"),
            ("star_burst5", "orb_ring6", "hex_web", "tri_cluster"),
        ),
    },
}

SILHOUETTES: dict[str, Callable] = {
    sil_id: pattern_lib.make_pattern_generator(pdef)
    for sil_id, pdef in PATTERN_DEFS.items()
}
