#!/usr/bin/env python3
"""Planar silhouette generators for Wave 3 Ways (14 Ways).

Each Way uses `pattern_lib.make_pattern_generator(pdef)` with a distinct macro
topology and thematic cluster 4-tuples `(big, outer, comp, side)`.
"""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib


PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # Darkness — Night Walker: bat-winged shadow crest
    "sil_am": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("eye", "crescent_tip", "orbital_arc_ccw", "kite_tail"),
            ("spindle_needle", "hook_tip", "orbital_arc_cw", "tri_cluster"),
            ("diamond_lattice", "arrow_barb", "braided_loop", "spear_fin"),
            ("spiral_knot", "knot_loop", "orbital_arc_ccw", "tri_cluster"),
            ("eye", "crescent_tip", "mirror_horns", "kite_tail"),
        ),
    },
    # Seals — Dharma Seals: sacred concentric seal mandala
    "sil_an": {
        "macro": "concentric_mandala",
        "r1": 4.3,
        "r2": 8.4,
        "twist_deg": 10.0,
        "rotate_deg": 0.0,
        "shapes": (
            ("wheel_spokes", "orb_ring6", "hex_web", "nested_tri"),
            ("gate_torii", "halo_arc", "double_diamond", "mini_pagoda"),
            ("coin", "diamond_ring", "braided_loop", "tri_cluster"),
            ("concentric", "orb_ring5", "hex_web", "bridge_pod"),
            ("pagoda_3tier", "spire_finial", "double_diamond", "nested_tri"),
        ),
    },
    # Bodhi — Bodhi Was Never a Tree: tiered lotus & enlightenment canopy
    "sil_bo_de": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("lotus_core", "twin_drop", "double_diamond", "tri_cluster"),
            ("pagoda_3tier", "spire_finial", "braided_loop", "nested_tri"),
            ("concentric", "knot_loop", "orbital_arc_cw", "fan_tassel"),
            ("shield_kite", "orb_ring5", "hex_web", "nested_tri"),
            ("lotus_core", "twin_drop", "double_diamond", "tri_cluster"),
        ),
    },
    # Poison — Ten Thousand Poisons: winding venomous viper chain
    "sil_doc": {
        "macro": "constellation_chain",
        "chain_steps": [(-75.0, 4.2), (-32.0, 4.2), (14.0, 4.2), (58.0, 4.2), (96.0, 4.2)],
        "angles": [-128.0, -76.0, -14.0, 46.0, 108.0],
        "r2_len": 3.9,
        "shapes": (
            ("spiral_knot", "hook_tip", "anchor_hook", "spear_fin"),
            ("claw_hook", "arrow_barb", "pinwheel_arm", "kite_tail"),
            ("spindle_needle", "outer_arrow", "orbital_arc_cw", "crescent_stud"),
            ("triple_braid", "knot_loop", "fork_splay", "spear_fin"),
            ("claw_hook", "trident_head", "mirror_horns", "kite_tail"),
        ),
    },
    # Hatred — a Sea of Hatred No One Can Fill: jagged asymmetric vengeance star
    "sil_han": {
        "macro": "custom_spokes",
        "angles": [-148.0, -68.0, 4.0, 74.0, 146.0],
        "r1": [4.2, 4.0, 4.4, 4.0, 4.2],
        "r2": [8.4, 8.0, 8.6, 8.0, 8.4],
        "bends": [-8.0, 6.0, 0.0, -6.0, 8.0],
        "ring_bridge": [(0, 1), (2, 3), (3, 4)],
        "shapes": (
            ("trident_crown", "trident_head", "mirror_horns", "spear_fin"),
            ("claw_hook", "arrow_barb", "fork_splay", "kite_tail"),
            ("shield_kite", "spire_finial", "bowtie", "trident_stat"),
            ("spindle_needle", "hook_tip", "anchor_hook", "crescent_stud"),
            ("star", "outer_arrow", "mirror_horns", "spear_fin"),
        ),
    },
    # Chivalry — Bones of a Hero: upright duelist spine & ribs
    "sil_hiep": {
        "macro": "spine_ribs",
        "spine_mode": "center",
        "spine_step": 3.4,
        "rib_len": 3.9,
        "rib_angles": [-102.0, 102.0, -84.0, 84.0, 0.0],
        "shapes": (
            ("shield_kite", "spire_finial", "double_diamond", "spear_fin"),
            ("bridge_span", "outer_arrow", "double_kite", "kite_tail"),
            ("crown_arch", "outer_kite", "double_diamond", "tri_cluster"),
            ("spindle_needle", "trident_head", "mirror_horns", "spear_fin"),
            ("star", "forked_banner", "double_kite", "trident_stat"),
        ),
    },
    # Empty and Full — Empty and Full, Full and Empty: dual-polar mirror
    "sil_hu_thuc": {
        "macro": "dual_polar",
        "pole_r": 4.2,
        "r2_len": 3.9,
        "angles": [-56.0, 0.0, 56.0, 140.0, -140.0],
        "bends": [-10.0, 0.0, 10.0, -10.0, 10.0],
        "ring_bridge": [(0, 1), (1, 2), (3, 4)],
        "shapes": (
            ("lens", "twin_drop", "orbital_arc_cw", "twin_bud"),
            ("hourglass", "knot_loop", "orbital_arc_ccw", "crescent_stud"),
            ("theta", "scroll_roll", "bowtie", "nested_tri"),
            ("double_ring", "outer_kite", "double_diamond", "tri_cluster"),
            ("eye", "orb_ring5", "pinwheel_arm", "bridge_pod"),
        ),
    },
    # Dream — the Butterfly Dream: spread butterfly wings
    "sil_mong": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("fan_ribs", "twin_drop", "pinwheel_arm", "fan_tassel"),
            ("spiral_knot", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("lens", "knot_loop", "braided_loop", "nested_tri"),
            ("fan_ribs", "crescent_tip", "pinwheel_arm", "fan_tassel"),
            ("theta", "twin_drop", "orbital_arc_ccw", "tri_cluster"),
        ),
    },
    # Jade — Jade Purity: crystalline prism spokes
    "sil_ngoc": {
        "macro": "custom_spokes",
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": 4.1,
        "r2": 8.2,
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("diamond_lattice", "outer_hex", "hex_web", "hex_stat"),
            ("window", "outer_diamond5", "double_kite", "kite_stat"),
            ("prism_cut", "diamond_ring", "hex_web", "nested_tri"),
            ("diamond_lattice", "orb_ring6", "double_diamond", "bridge_pod"),
        ),
    },
    # Great Moon — the Moon Palace: lunar tide dual-polar crest
    "sil_thai_am": {
        "macro": "dual_polar",
        "pole_r": 4.2,
        "r2_len": 4.0,
        "rotate_deg": 18.0,
        "angles": [-54.0, 0.0, 54.0, 138.0, -138.0],
        "bends": [-8.0, 0.0, 8.0, -8.0, 8.0],
        "ring_bridge": [(0, 1), (1, 2), (3, 4)],
        "shapes": (
            ("lantern_cage", "twin_drop", "orbital_arc_ccw", "nested_tri"),
            ("concentric", "crescent_tip", "orbital_arc_cw", "fan_tassel"),
            ("hourglass", "knot_loop", "braided_loop", "tri_cluster"),
            ("lotus_core", "orb_ring5", "double_diamond", "nested_tri"),
            ("theta", "crescent_tip", "orbital_arc_ccw", "tri_cluster"),
        ),
    },
    # Body — the Undying Body: iron backbone & ribs
    "sil_the": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.5,
        "rib_len": 3.9,
        "rib_angles": [-92.0, 92.0, -86.0, 86.0, 0.0],
        "shapes": (
            ("cauldron_bowl", "orb_ring5", "double_diamond", "tri_cluster"),
            ("scales_beam", "bell_clapper", "anchor_hook", "nested_tri"),
            ("bridge_span", "outer_arrow", "fork_twin", "tri_cluster"),
            ("shield_kite", "spire_finial", "stepped_wing", "nested_tri"),
            ("gate_torii", "outer_arrow", "fork_splay", "tri_cluster"),
        ),
    },
    # Heaven's Law — Heaven Has No Favourites: balanced celestial mandala
    "sil_thien_dao": {
        "macro": "concentric_mandala",
        "r1": 4.2,
        "r2": 8.3,
        "twist_deg": 0.0,
        "rotate_deg": 36.0,
        "shapes": (
            ("scales_beam", "halo_arc", "double_diamond", "nested_tri"),
            ("star_burst5", "orb_ring5", "hex_web", "tri_cluster"),
            ("wheel_spokes", "spire_finial", "braided_loop", "tri_cluster"),
            ("crown_arch", "outer_arrow", "double_diamond", "tri_cluster"),
            ("scales_beam", "orb_ring5", "hex_web", "kite_stat"),
        ),
    },
    # Wine — the Drunken Immortal: tripod bronze wine vessel / gourd
    "sil_tuu": {
        "macro": "tripod_vessel",
        "rotate_deg": 8.0,
        "shapes": (
            ("chalice_cup", "twin_drop", "pinwheel_arm", "fan_tassel"),
            ("cauldron_bowl", "knot_loop", "braided_loop", "tri_cluster"),
            ("spiral_knot", "bell_clapper", "orbital_arc_cw", "bridge_pod"),
            ("chalice_cup", "outer_kite", "pinwheel_arm", "fan_tassel"),
            ("cauldron_bowl", "orb_ring5", "orbital_arc_ccw", "twin_bud"),
        ),
    },
    # Mist — Misty Rain: cascading rain & cloud flow
    "sil_vu": {
        "macro": "cascade_flow",
        "r2_len": 3.9,
        "rotate_deg": 0.0,
        "angles": [-112.0, 108.0, -110.0, 112.0, -165.0],
        "shapes": (
            ("snowflake", "twin_drop", "orbital_arc_ccw", "tri_cluster"),
            ("fan_ribs", "knot_loop", "twin_leaf", "fan_tassel"),
            ("lantern_cage", "crescent_tip", "double_diamond", "nested_tri"),
            ("double_ring", "twin_drop", "orbital_arc_cw", "fan_tassel"),
            ("lotus_core", "outer_kite", "braided_loop", "tri_cluster"),
        ),
    },
}


SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sil_name: pattern_lib.make_pattern_generator(pdef)
    for sil_name, pdef in PATTERN_DEFS.items()
}
