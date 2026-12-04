#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for the 23 non-kiem baseline Ways.

`kiem` (`upward_fan`) intentionally keeps its approved 158-node pilot in
`export_dao.py` and is omitted from `SILHOUETTES` here.

Standard-library Python 3 only; compatible with `python -I`.
"""
from __future__ import annotations

import os
import sys
from typing import Any, Callable

HERE = os.path.dirname(os.path.abspath(__file__))
DAO_DIR = os.path.dirname(HERE)
if DAO_DIR not in sys.path:
    sys.path.insert(0, DAO_DIR)

import pattern_lib  # noqa: E402


PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # ------------------------------------------------------------------
    # 1. dual_polar: Yin-Yang Wheel, Karma Scales, Sundial Hourglass
    # ------------------------------------------------------------------
    "taiji_wheel": {
        "macro": "dual_polar",
        "pole_r": 4.2,
        "r2_len": 4.0,
        "angles": [-144.0, 36.0, -72.0, 108.0, 180.0],
        "bends": [-18.0, 18.0, -14.0, 14.0, -10.0],
        "ring_bridge": [(0, 2), (1, 3), (3, 4)],
        "outer_stems": [1, 1, 2, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "big_tip", "j2", "out_tip", "j2"],
        "shapes": (
            ("double_ring", "crescent_tip", "orbital_arc_ccw", "crescent_stud"),
            ("theta", "halo_arc", "orbital_arc_cw", "twin_bud"),
            ("spiral_knot", "knot_loop", "braided_loop", "nested_tri"),
            ("lens", "orb_ring5", "pinwheel_arm", "tri_cluster"),
            ("concentric", "twin_drop", "double_diamond", "bridge_pod"),
        ),
    },
    "karma_scales": {
        "macro": "dual_polar",
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-118.0, -74.0, 0.0, 74.0, 118.0],
        "bends": [-10.0, 6.0, 0.0, -6.0, 10.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "outer_stems": [1, 1, 2, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "j2"],
        "shapes": (
            ("scales_beam", "outer_kite", "double_diamond", "kite_tail"),
            ("coin", "outer_diamond5", "double_kite", "tri_cluster"),
            ("prism_cut", "spire_finial", "mirror_horns", "nested_tri"),
            ("coin", "lollipop", "hex_web", "kite_stat"),
            ("scales_beam", "outer_arrow", "pinwheel_arm", "tri_cluster"),
        ),
    },
    "sundial_hourglass": {
        "macro": "dual_polar",
        "pole_r": 4.1,
        "r2_len": 4.0,
        "angles": [-38.0, 38.0, 90.0, 142.0, -142.0],
        "bends": [8.0, -8.0, 0.0, 10.0, -10.0],
        "ring_bridge": [(0, 1), (1, 2), (3, 4)],
        "outer_stems": [1, 1, 1, 2, 1],
        "comp_anchors": ["j1", "j1", "j2", "j1", "j2"],
        "side_anchors": ["j2", "big_tip", "j2", "j2", "out_tip"],
        "shapes": (
            ("hourglass", "outer_diamond5", "orbital_arc_cw", "kite_stat"),
            ("prism_cut", "lollipop_long", "orbital_arc_ccw", "tri_cluster"),
            ("window", "orb_ring5", "pinwheel_arm", "crescent_stud"),
            ("hourglass", "spire_finial", "double_kite", "nested_tri"),
            ("spindle_needle", "twin_drop", "hex_web", "spear_fin"),
        ),
    },

    # ------------------------------------------------------------------
    # 2. tiered_strata: Terraced Mountain, Bastion Shield
    # ------------------------------------------------------------------
    "terraced_mountain": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "outer_stems": [1, 1, 2, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "j2"],
        "extra_bridges": [("j1", 1, "j1", 3)],
        "shapes": (
            ("pagoda_3tier", "outer_hex", "double_diamond", "mini_pagoda"),
            ("bridge_span", "orb_ring5", "double_kite", "tri_cluster"),
            ("shield_kite", "spire_finial", "mirror_horns", "nested_tri"),
            ("bridge_span", "outer_diamond5", "hex_web", "kite_stat"),
            ("pagoda_3tier", "spire_finial", "pinwheel_arm", "tri_cluster"),
        ),
    },
    "bastion_shield": {
        "macro": "tiered_strata",
        "rotate_deg": 180.0,
        "outer_stems": [1, 2, 1, 2, 1],
        "comp_anchors": ["j2", "j1", "j2", "j1", "j2"],
        "side_anchors": ["j2", "big_tip", "j2", "big_tip", "j2"],
        "extra_bridges": [("j1", 0, "j1", 2), ("j1", 2, "j1", 4)],
        "shapes": (
            ("shield_kite", "outer_arrow", "stepped_wing", "spear_fin"),
            ("gate_torii", "forked_banner", "anchor_hook", "hex_stat"),
            ("crown_arch", "trident_head", "mirror_horns", "trident_stat"),
            ("bridge_span", "arrow_barb", "fork_twin", "bridge_pod"),
            ("shield_kite", "outer_kite", "double_diamond", "kite_stat"),
        ),
    },

    # ------------------------------------------------------------------
    # 3. cascade_flow: River Delta, Lightning Cascade
    # ------------------------------------------------------------------
    "river_delta": {
        "macro": "cascade_flow",
        "rotate_deg": 15.0,
        "r2_len": 4.0,
        "angles": [-110.0, 102.0, -108.0, 110.0, -162.0],
        "outer_stems": [2, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "out_tip"],
        "shapes": (
            ("spiral_knot", "twin_drop", "braided_loop", "fan_tassel"),
            ("chalice_cup", "crescent_tip", "double_kite", "kite_tail"),
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "tri_cluster"),
            ("fan_ribs", "lollipop", "orbital_arc_ccw", "nested_tri"),
            ("prism_cut", "outer_kite", "pinwheel_arm", "kite_stat"),
        ),
    },
    "lightning_cascade": {
        "macro": "cascade_flow",
        "rotate_deg": 0.0,
        "r2_len": 4.1,
        "angles": [-118.0, 114.0, -116.0, 118.0, -172.0],
        "outer_stems": [2, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j1", "j2", "j1", "j2"],
        "side_anchors": ["j2", "big_tip", "j2", "big_tip", "j2"],
        "shapes": (
            ("trident_crown", "arrow_barb", "fork_splay", "spear_fin"),
            ("spindle_needle", "outer_arrow", "fork_twin", "trident_stat"),
            ("star_burst5", "trident_head", "pinwheel_arm", "kite_tail"),
            ("claw_hook", "hook_tip", "mirror_horns", "tri_cluster"),
            ("diamond_lattice", "spire_finial", "double_kite", "nested_tri"),
        ),
    },

    # ------------------------------------------------------------------
    # 4. concentric_mandala: Lotus, Bagua, Primal Vortex, Hex Portal
    # ------------------------------------------------------------------
    "lotus_mandala": {
        "macro": "concentric_mandala",
        "r1": 4.2,
        "r2": 8.4,
        "twist_deg": 10.0,
        "angles": [-108.0, -36.0, 36.0, 108.0, 180.0],
        "outer_stems": [1, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "big_tip", "j2", "big_tip", "j2"],
        "shapes": (
            ("lotus_core", "outer_kite", "orbital_arc_cw", "tri_cluster"),
            ("chalice_cup", "lollipop", "double_diamond", "fan_tassel"),
            ("bell_dome", "twin_drop", "orbital_arc_ccw", "kite_stat"),
            ("lantern_cage", "knot_loop", "braided_loop", "nested_tri"),
            ("lens", "orb_ring5", "pinwheel_arm", "kite_tail"),
        ),
    },
    "bagua_compass": {
        "macro": "concentric_mandala",
        "r1": 4.3,
        "r2": 8.5,
        "twist_deg": 14.0,
        "angles": [-162.0, -90.0, -18.0, 54.0, 126.0],
        "outer_stems": [1, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j1", "j2", "j1", "j2"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "j2"],
        "shapes": (
            ("wheel_spokes", "outer_hex", "hex_web", "hex_stat"),
            ("concentric", "orb_ring6", "double_diamond", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "orbital_arc_cw", "bridge_pod"),
            ("window", "outer_diamond5", "pinwheel_arm", "tri_cluster"),
            ("pagoda_3tier", "knot_loop", "stepped_wing", "mini_pagoda"),
        ),
    },
    "primal_vortex": {
        "macro": "concentric_mandala",
        "r1": 4.1,
        "r2": 8.3,
        "twist_deg": 30.0,
        "angles": [10.0, 82.0, 154.0, -134.0, -62.0],
        "outer_stems": [1, 1, 1, 1, 1],
        "comp_anchors": ["j2", "j1", "j2", "j1", "j2"],
        "side_anchors": ["big_tip", "j2", "out_tip", "j2", "big_tip"],
        "shapes": (
            ("spiral_knot", "knot_loop", "pinwheel_arm", "kite_tail"),
            ("eye", "orb_ring5", "orbital_arc_cw", "crescent_stud"),
            ("claw_hook", "hook_tip", "braided_loop", "spear_fin"),
            ("star_burst5", "crescent_tip", "orbital_arc_ccw", "wing_vane"),
            ("triple_braid", "twin_drop", "crescent_wing", "tri_cluster"),
        ),
    },
    "hex_portal": {
        "macro": "concentric_mandala",
        "r1": 4.4,
        "r2": 8.6,
        "twist_deg": -16.0,
        "angles": [18.0, 90.0, 162.0, -126.0, -54.0],
        "outer_stems": [1, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "j2"],
        "shapes": (
            ("prism_cut", "outer_hex", "hex_web", "hex_stat"),
            ("gate_torii", "diamond_ring", "double_kite", "nested_tri"),
            ("lens", "orb_ring6", "orbital_arc_ccw", "bridge_pod"),
            ("window", "outer_diamond5", "double_diamond", "kite_stat"),
            ("bridge_span", "spire_finial", "anchor_hook", "tri_cluster"),
        ),
    },

    # ------------------------------------------------------------------
    # 5. tripod_vessel: Alchemy Cauldron, Glacier Crystal
    # ------------------------------------------------------------------
    "alchemy_cauldron": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "outer_stems": [1, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "big_tip", "j2", "big_tip", "j2"],
        "shapes": (
            ("cauldron_bowl", "outer_kite", "braided_loop", "tri_cluster"),
            ("chalice_cup", "knot_loop", "double_diamond", "fan_tassel"),
            ("coin", "orb_ring5", "double_kite", "nested_tri"),
            ("bell_dome", "twin_drop", "orbital_arc_cw", "kite_stat"),
            ("cauldron_bowl", "lollipop", "pinwheel_arm", "kite_tail"),
        ),
    },
    "glacier_crystal": {
        "macro": "tripod_vessel",
        "rotate_deg": 24.0,
        "outer_stems": [1, 1, 2, 1, 1],
        "comp_anchors": ["j2", "j1", "j2", "j1", "j2"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "j2"],
        "shapes": (
            ("snowflake", "diamond_ring", "double_kite", "nested_tri"),
            ("prism_cut", "spire_finial", "fork_twin", "spear_fin"),
            ("diamond_lattice", "outer_diamond5", "hex_web", "kite_stat"),
            ("spindle_needle", "arrow_barb", "mirror_horns", "trident_stat"),
            ("snowflake", "outer_kite", "stepped_wing", "tri_cluster"),
        ),
    },

    # ------------------------------------------------------------------
    # 6. winged_crest: Crane Wings, Flame Candelabra
    # ------------------------------------------------------------------
    "crane_wings": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "outer_stems": [1, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "big_tip", "j2", "big_tip", "j2"],
        "shapes": (
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "kite_tail"),
            ("bowtie", "lollipop", "double_kite", "fan_tassel"),
            ("lotus_core", "spire_finial", "pinwheel_arm", "tri_cluster"),
            ("bowtie", "outer_arrow", "double_diamond", "kite_stat"),
            ("fan_ribs", "twin_drop", "orbital_arc_ccw", "nested_tri"),
        ),
    },
    "flame_candelabra": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "outer_stems": [1, 1, 2, 1, 1],
        "comp_anchors": ["j1", "j1", "j2", "j1", "j1"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "j2"],
        "extra_bridges": [("j1", 1, "j1", 2), ("j1", 2, "j1", 3)],
        "shapes": (
            ("lantern_cage", "outer_kite", "double_kite", "tri_cluster"),
            ("chalice_cup", "lollipop", "mirror_horns", "fan_tassel"),
            ("star_burst5", "spire_finial", "pinwheel_arm", "trident_stat"),
            ("chalice_cup", "outer_diamond5", "double_diamond", "spear_fin"),
            ("lantern_cage", "outer_arrow", "orbital_arc_cw", "kite_tail"),
        ),
    },

    # ------------------------------------------------------------------
    # 7. constellation_chain: Unrolled Scroll, Beast Paw
    # ------------------------------------------------------------------
    "unrolled_scroll": {
        "macro": "constellation_chain",
        "chain_steps": [(-78.0, 4.1), (-46.0, 4.1), (-12.0, 4.1), (22.0, 4.1), (56.0, 4.1)],
        "angles": [-132.0, -96.0, -56.0, -18.0, 22.0],
        "r2_len": 3.9,
        "outer_stems": [2, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "j2"],
        "shapes": (
            ("bridge_span", "outer_kite", "orbital_arc_cw", "fan_tassel"),
            ("pagoda_3tier", "knot_loop", "double_diamond", "kite_stat"),
            ("lens", "twin_drop", "braided_loop", "tri_cluster"),
            ("fan_ribs", "lollipop", "double_kite", "kite_tail"),
            ("crown_arch", "scroll_roll", "pinwheel_arm", "nested_tri"),
        ),
    },
    "beast_paw": {
        "macro": "constellation_chain",
        "chain_steps": [(-105.0, 4.0), (-65.0, 4.0), (-20.0, 4.0), (25.0, 4.0), (65.0, 4.0)],
        "angles": [-120.0, -76.0, -30.0, 14.0, 56.0],
        "r2_len": 4.0,
        "outer_stems": [2, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "big_tip", "j2", "big_tip", "j2"],
        "shapes": (
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("trident_crown", "arrow_barb", "mirror_horns", "trident_stat"),
            ("shield_kite", "trident_head", "fork_splay", "nested_tri"),
            ("claw_hook", "hook_tip", "pinwheel_arm", "kite_tail"),
            ("spindle_needle", "outer_arrow", "fork_twin", "tri_cluster"),
        ),
    },

    # ------------------------------------------------------------------
    # 8. spine_ribs: Zither Harp, Canopy Roots
    # ------------------------------------------------------------------
    "zither_harp": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 4.0,
        "rib_angles": [-84.0, -76.0, -68.0, -60.0, -20.0],
        "rotate_deg": 42.0,
        "outer_stems": [2, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "j2"],
        "shapes": (
            ("fan_ribs", "outer_kite", "orbital_arc_cw", "fan_tassel"),
            ("bowtie", "lollipop", "double_kite", "tri_cluster"),
            ("bridge_span", "twin_drop", "braided_loop", "kite_stat"),
            ("chalice_cup", "crescent_tip", "orbital_arc_ccw", "nested_tri"),
            ("lens", "scroll_roll", "double_diamond", "kite_tail"),
        ),
    },
    "canopy_roots": {
        "macro": "spine_ribs",
        "spine_mode": "center",
        "spine_step": 3.5,
        "rib_len": 3.9,
        "rib_angles": [-128.0, 128.0, -78.0, 78.0, 0.0],
        "rotate_deg": 0.0,
        "outer_stems": [2, 1, 2, 1, 1],
        "comp_anchors": ["j1", "j1", "j2", "j2", "j1"],
        "side_anchors": ["j2", "j2", "j2", "big_tip", "j2"],
        "shapes": (
            ("spiral_knot", "knot_loop", "braided_loop", "nested_tri"),
            ("spindle_needle", "twin_drop", "double_kite", "tri_cluster"),
            ("lotus_core", "lollipop", "orbital_arc_cw", "kite_stat"),
            ("fan_ribs", "orb_ring5", "pinwheel_arm", "kite_tail"),
            ("crown_arch", "outer_kite", "double_diamond", "fan_tassel"),
        ),
    },

    # ------------------------------------------------------------------
    # 9. custom_spokes: Forge Octagon, Compass Square, Shattered Star, Still Pond
    # ------------------------------------------------------------------
    "forge_octagon": {
        "macro": "custom_spokes",
        "angles": [0.0, 55.0, 135.0, -135.0, -55.0],
        "r1": [4.4, 4.2, 4.3, 4.3, 4.2],
        "r2": [8.6, 8.3, 8.4, 8.4, 8.3],
        "bends": [0.0, 6.0, -6.0, 6.0, -6.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "outer_stems": [1, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "big_tip", "j2", "j2", "big_tip"],
        "shapes": (
            ("cauldron_bowl", "outer_hex", "hex_web", "kite_stat"),
            ("shield_kite", "outer_diamond5", "double_diamond", "tri_cluster"),
            ("gate_torii", "outer_kite", "double_kite", "nested_tri"),
            ("bridge_span", "arrow_barb", "fork_twin", "trident_stat"),
            ("prism_cut", "outer_arrow", "pinwheel_arm", "spear_fin"),
        ),
    },
    "compass_square": {
        "macro": "custom_spokes",
        "angles": [-90.0, -36.0, 36.0, 90.0, 180.0],
        "r1": 4.3,
        "r2": 8.5,
        "bends": [0.0, 8.0, -8.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3)],
        "outer_stems": [1, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j2", "j1", "j2", "j1"],
        "side_anchors": ["j2", "j2", "big_tip", "j2", "j2"],
        "shapes": (
            ("wheel_spokes", "orb_ring6", "double_kite", "hex_stat"),
            ("coin", "outer_diamond5", "hex_web", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "pinwheel_arm", "kite_stat"),
            ("window", "outer_hex", "double_diamond", "bridge_pod"),
            ("scales_beam", "spire_finial", "stepped_wing", "mini_pagoda"),
        ),
    },
    "shattered_star": {
        "macro": "custom_spokes",
        "angles": [-158.0, -86.0, -14.0, 58.0, 130.0],
        "r1": [4.0, 4.6, 3.9, 4.5, 4.1],
        "r2": [8.1, 8.9, 8.0, 8.8, 8.2],
        "bends": [-18.0, 22.0, -16.0, 20.0, -14.0],
        "ring_bridge": [(0, 1), (2, 3)],
        "outer_stems": [2, 1, 2, 1, 1],
        "comp_anchors": ["j2", "j1", "j2", "j1", "j2"],
        "side_anchors": ["big_tip", "j2", "out_tip", "j2", "big_tip"],
        "shapes": (
            ("star_burst5", "outer_arrow", "mirror_horns", "spear_fin"),
            ("trident_crown", "trident_head", "fork_splay", "trident_stat"),
            ("claw_hook", "hook_tip", "anchor_hook", "kite_tail"),
            ("spindle_needle", "arrow_barb", "pinwheel_arm", "tri_cluster"),
            ("bowtie", "outer_kite", "fork_twin", "nested_tri"),
        ),
    },
    "still_pond": {
        "macro": "custom_spokes",
        "angles": [-160.0, -104.0, -42.0, 42.0, 104.0],
        "r1": 4.2,
        "r2": 8.4,
        "bends": [-4.0, 4.0, 0.0, -4.0, 4.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "outer_stems": [1, 1, 1, 1, 1],
        "comp_anchors": ["j1", "j1", "j2", "j1", "j1"],
        "side_anchors": ["j2", "j2", "j2", "j2", "j2"],
        "shapes": (
            ("concentric", "orb_ring5", "orbital_arc_ccw", "tri_cluster"),
            ("lens", "twin_drop", "double_kite", "kite_stat"),
            ("double_ring", "knot_loop", "orbital_arc_cw", "nested_tri"),
            ("chalice_cup", "lollipop", "braided_loop", "fan_tassel"),
            ("eye", "outer_kite", "pinwheel_arm", "kite_tail"),
        ),
    },
}


SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sil: pattern_lib.make_pattern_generator(pdef)
    for sil, pdef in PATTERN_DEFS.items()
}
