#!/usr/bin/env python3
"""Thematic planar pattern definitions for Wave 6 Dao Ways (15 Ways: cot..xa).

Exports:
  - PDEFS: dict[str, dict[str, Any]] keyed by Way id
  - SILHOUETTES: dict[str, Callable] keyed by silhouette id (sil_*)
"""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib


PDEFS: dict[str, dict[str, Any]] = {
    "cot": {
        "macro": "spine_ribs",
        "spine_mode": "center",
        "spine_step": 3.6,
        "rib_len": 4.0,
        "rib_angles": [-104.0, 104.0, -86.0, 86.0, 0.0],
        "rotate_deg": 0.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("shield_kite", "orb_ring5", "crescent_wing", "nested_tri"),
            ("spindle_needle", "arrow_barb", "fork_splay", "spear_fin"),
            ("chalice_cup", "twin_drop", "double_diamond", "tri_cluster"),
            ("claw_hook", "hook_tip", "anchor_hook", "tri_cluster"),
            ("bell_dome", "bell_clapper", "mirror_horns", "crescent_stud"),
        ),
    },
    "dai": {
        "macro": "custom_spokes",
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": 4.4,
        "r2": 8.6,
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "rotate_deg": 0.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("spindle_needle", "spire_finial", "twin_leaf", "spear_fin"),
            ("gate_torii", "halo_arc", "orbital_arc_ccw", "bridge_pod"),
            ("double_ring", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("diamond_lattice", "crescent_tip", "crescent_wing", "wing_vane"),
        ),
    },
    "diet": {
        "macro": "custom_spokes",
        "angles": [-150.0, -82.0, -8.0, 68.0, 142.0],
        "r1": [4.2, 4.0, 4.6, 4.0, 4.3],
        "r2": [8.5, 8.1, 9.0, 8.2, 8.6],
        "bends": [-14.0, 12.0, -6.0, 14.0, -12.0],
        "rotate_deg": -12.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("trident_crown", "trident_head", "fork_splay", "kite_tail"),
            ("star_burst5", "arrow_barb", "pinwheel_arm", "tri_cluster"),
            ("bridge_span", "forked_banner", "stepped_wing", "bridge_pod"),
            ("prism_cut", "knot_loop", "mirror_horns", "crescent_stud"),
        ),
    },
    "hoa_change": {
        "macro": "cascade_flow",
        "angles": [-114.0, 108.0, -110.0, 112.0, -162.0],
        "r2_len": 4.0,
        "rotate_deg": 18.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("claw_hook", "hook_tip", "mirror_horns", "wing_vane"),
            ("cauldron_bowl", "bell_clapper", "stepped_wing", "mini_pagoda"),
            ("fan_ribs", "twin_drop", "twin_leaf", "tri_cluster"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "fan_tassel"),
            ("spiral_knot", "knot_loop", "braided_loop", "crescent_stud"),
        ),
    },
    "huyen": {
        "macro": "dual_polar",
        "pole_r": 4.2,
        "r2_len": 4.0,
        "angles": [-58.0, 0.0, 58.0, 136.0, -136.0],
        "bends": [-10.0, 0.0, 10.0, -10.0, 10.0],
        "rotate_deg": -10.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("lantern_cage", "lantern_drop", "crescent_wing", "wing_vane"),
            ("scales_beam", "diamond_ring", "double_diamond", "nested_tri"),
            ("spiral_knot", "knot_loop", "orbital_arc_ccw", "crescent_stud"),
            ("fan_ribs", "halo_arc", "hex_web", "fan_tassel"),
            ("chalice_cup", "crescent_tip", "orbital_arc_cw", "tri_cluster"),
        ),
    },
    "long": {
        "macro": "constellation_chain",
        "chain_steps": [(-70.0, 4.3), (-32.0, 4.3), (12.0, 4.3), (56.0, 4.3), (96.0, 4.3)],
        "angles": [-128.0, -76.0, -14.0, 46.0, 106.0],
        "r2_len": 4.0,
        "rotate_deg": 8.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("chalice_cup", "twin_drop", "braided_loop", "twin_bud"),
            ("shield_kite", "orb_ring6", "hex_web", "crescent_stud"),
            ("trident_crown", "trident_head", "mirror_horns", "spear_fin"),
            ("crown_arch", "diamond_ring", "double_diamond", "tri_cluster"),
            ("spiral_knot", "scroll_roll", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    "luan_hoi": {
        "macro": "concentric_mandala",
        "r1": 4.3,
        "r2": 8.5,
        "twist_deg": 16.0,
        "rotate_deg": 30.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("wheel_spokes", "orb_ring6", "pinwheel_arm", "tri_cluster"),
            ("spiral_knot", "scroll_roll", "orbital_arc_ccw", "kite_tail"),
            ("lotus_core", "lotus_bud", "twin_leaf", "tri_cluster"),
            ("bridge_span", "halo_arc", "orbital_arc_cw", "bridge_pod"),
            ("gate_torii", "orb_ring5", "hex_web", "mini_pagoda"),
        ),
    },
    "ma": {
        "macro": "cascade_flow",
        "angles": [-115.0, 110.0, -108.0, 114.0, -168.0],
        "r2_len": 4.1,
        "rotate_deg": -14.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("star_burst5", "spire_finial", "mirror_horns", "spear_fin"),
            ("cauldron_bowl", "twin_drop", "anchor_hook", "tri_cluster"),
            ("claw_hook", "hook_tip", "braided_loop", "crescent_stud"),
            ("triple_braid", "knot_loop", "hex_web", "nested_tri"),
            ("crown_arch", "trident_head", "crescent_wing", "wing_vane"),
        ),
    },
    "ngu_hanh": {
        "macro": "concentric_mandala",
        "r1": 4.2,
        "r2": 8.4,
        "twist_deg": 0.0,
        "rotate_deg": 36.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("lotus_core", "lotus_bud", "twin_leaf", "tri_cluster"),
            ("trident_crown", "arrow_barb", "fork_splay", "spear_fin"),
            ("scales_beam", "diamond_ring", "double_diamond", "nested_tri"),
            ("wheel_spokes", "orb_ring5", "pinwheel_arm", "fan_tassel"),
            ("double_ring", "halo_arc", "orbital_arc_cw", "tri_cluster"),
        ),
    },
    "nho": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("crown_arch", "spire_finial", "stepped_wing", "nested_tri"),
            ("triple_braid", "knot_loop", "braided_loop", "kite_tail"),
            ("pagoda_3tier", "lantern_drop", "double_diamond", "mini_pagoda"),
            ("lantern_cage", "orb_ring5", "hex_web", "tri_cluster"),
            ("bell_dome", "bell_clapper", "fork_splay", "fan_tassel"),
        ),
    },
    "phan_than": {
        "macro": "tripod_vessel",
        "rotate_deg": 12.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("triple_braid", "forked_banner", "fork_splay", "tri_cluster"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "nested_tri"),
            ("double_ring", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("bridge_span", "halo_arc", "orbital_arc_ccw", "bridge_pod"),
            ("fan_ribs", "trident_head", "pinwheel_arm", "fan_tassel"),
        ),
    },
    "than": {
        "macro": "tiered_strata",
        "rotate_deg": -8.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("gate_torii", "spire_finial", "stepped_wing", "mini_pagoda"),
            ("lantern_cage", "lantern_drop", "orbital_arc_cw", "fan_tassel"),
            ("pagoda_3tier", "bell_clapper", "double_diamond", "tri_cluster"),
            ("crown_arch", "halo_arc", "mirror_horns", "nested_tri"),
            ("star_burst5", "orb_ring6", "pinwheel_arm", "tri_cluster"),
        ),
    },
    "vo_cuc": {
        "macro": "concentric_mandala",
        "r1": 4.4,
        "r2": 8.6,
        "twist_deg": -18.0,
        "rotate_deg": -22.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("double_ring", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("spiral_knot", "orb_ring6", "orbital_arc_cw", "nested_tri"),
            ("prism_cut", "spire_finial", "double_diamond", "nested_tri"),
            ("chalice_cup", "crescent_tip", "crescent_wing", "tri_cluster"),
            ("lotus_core", "lotus_bud", "braided_loop", "tri_cluster"),
        ),
    },
    "vu_dance": {
        "macro": "winged_crest",
        "rotate_deg": 18.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("fan_ribs", "forked_banner", "pinwheel_arm", "fan_tassel"),
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "kite_tail"),
            ("lotus_core", "lotus_bud", "crescent_wing", "nested_tri"),
            ("spindle_needle", "arrow_barb", "twin_leaf", "spear_fin"),
            ("triple_braid", "scroll_roll", "orbital_arc_ccw", "tri_cluster"),
        ),
    },
    "xa": {
        "macro": "dual_polar",
        "pole_r": 4.2,
        "r2_len": 4.1,
        "angles": [-62.0, 0.0, 62.0, 140.0, -140.0],
        "bends": [-12.0, 0.0, 12.0, -8.0, 8.0],
        "rotate_deg": -16.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("spindle_needle", "arrow_barb", "fork_splay", "spear_fin"),
            ("trident_crown", "trident_head", "crescent_wing", "kite_tail"),
            ("prism_cut", "spire_finial", "twin_leaf", "wing_vane"),
            ("star_burst5", "forked_banner", "double_diamond", "spear_fin"),
            ("claw_hook", "hook_tip", "anchor_hook", "nested_tri"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    f"sil_{wid}": pattern_lib.make_pattern_generator(pdef)
    for wid, pdef in PDEFS.items()
}
