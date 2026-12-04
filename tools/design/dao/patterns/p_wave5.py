#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 5 (16 Ways).

Each Way in `tools/design/dao/waves/wave5.py` receives a distinct, thematic
`pattern_def` built via `pattern_lib.make_pattern_generator(pdef)` using the
9 macro topologies in `pattern_lib` and rich cluster palettes from the 82 shapes
in `export_dao.SHAPES`.

Exports:
  SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]]
"""
from __future__ import annotations

import os
import sys
from typing import Any, Callable

HERE = os.path.dirname(os.path.abspath(__file__))
DAO_DIR = os.path.dirname(HERE)
if DAO_DIR not in sys.path:
    sys.path.insert(0, DAO_DIR)

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 1. Bỉ Ngạn Đạo — Two shores across the River of Forgetting
    "sil_bi_ngan": {
        "macro": "dual_polar",
        "pole_r": 4.2,
        "r2_len": 4.0,
        "angles": [-62.0, 0.0, 62.0, 142.0, -142.0],
        "bends": [-10.0, 0.0, 10.0, -10.0, 10.0],
        "ring_bridge": [(0, 1), (1, 2), (3, 4)],
        "rotate_deg": -10.0,
        "shapes": (
            ("star_burst5", "twin_drop", "crescent_wing", "fan_tassel"),
            ("bridge_span", "outer_arrow", "orbital_arc_cw", "bridge_pod"),
            ("spiral_knot", "knot_loop", "orbital_arc_ccw", "kite_tail"),
            ("lotus_core", "halo_arc", "twin_leaf", "tri_cluster"),
            ("fan_ribs", "twin_drop", "pinwheel_arm", "twin_bud"),
        ),
    },
    # 2. Chưởng Đạo — Five-finger palm fan radiating outward
    "sil_chuong": {
        "macro": "custom_spokes",
        "angles": [-96.0, -48.0, 0.0, 48.0, 96.0],
        "r1": [3.9, 4.4, 4.8, 4.4, 3.9],
        "r2": [7.8, 8.7, 9.5, 8.7, 7.8],
        "bends": [-8.0, -4.0, 0.0, 4.0, 8.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "rotate_deg": 0.0,
        "shapes": (
            ("shield_kite", "outer_hex", "double_diamond", "tri_cluster"),
            ("fan_ribs", "crescent_tip", "pinwheel_arm", "wing_vane"),
            ("spindle_needle", "arrow_barb", "fork_splay", "spear_fin"),
            ("star_burst5", "orb_ring5", "crescent_wing", "fan_tassel"),
            ("wheel_spokes", "trident_head", "mirror_horns", "trident_stat"),
        ),
    },
    # 3. Cô Đạo — Lone star of calamity on a solitary chain
    "sil_co": {
        "macro": "constellation_chain",
        "chain_steps": [(-80.0, 4.4), (-38.0, 4.4), (8.0, 4.5), (54.0, 4.4), (98.0, 4.4)],
        "angles": [-130.0, -76.0, -14.0, 46.0, 108.0],
        "r2_len": 4.0,
        "rotate_deg": 12.0,
        "shapes": (
            ("spindle_needle", "spire_finial", "orbital_arc_cw", "kite_tail"),
            ("bridge_span", "hook_tip", "anchor_hook", "spear_fin"),
            ("star", "orb_ring5", "double_diamond", "nested_tri"),
            ("trident_crown", "arrow_barb", "fork_splay", "trident_stat"),
            ("snowflake", "diamond_ring", "crescent_wing", "crescent_stud"),
        ),
    },
    # 4. Hoa Đạo — Swirling cascade of falling petals
    "sil_hoa_lac": {
        "macro": "cascade_flow",
        "angles": [-114.0, 108.0, -112.0, 114.0, -162.0],
        "r2_len": 4.0,
        "rotate_deg": 8.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "twin_leaf", "tri_cluster"),
            ("spiral_knot", "knot_loop", "orbital_arc_ccw", "kite_tail"),
            ("fan_ribs", "twin_drop", "pinwheel_arm", "fan_tassel"),
            ("bell_dome", "crescent_tip", "crescent_wing", "crescent_stud"),
            ("lantern_cage", "outer_kite", "braided_loop", "mini_pagoda"),
        ),
    },
    # 5. Hoàng Đạo — Tiered imperial throne hall
    "sil_hoang": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "extra_bridges": [("j1", 1, "j1", 3)],
        "shapes": (
            ("crown_arch", "trident_head", "mirror_horns", "mini_pagoda"),
            ("coin", "orb_ring5", "double_diamond", "kite_stat"),
            ("pagoda_3tier", "spire_finial", "braided_loop", "tri_cluster"),
            ("chalice_cup", "outer_diamond5", "twin_leaf", "nested_tri"),
            ("gate_torii", "halo_arc", "fork_splay", "tri_cluster"),
        ),
    },
    # 6. Kiếp Đạo — Jagged tribulation spokes
    "sil_kiep": {
        "macro": "custom_spokes",
        "angles": [-150.0, -76.0, 0.0, 76.0, 150.0],
        "r1": [4.2, 4.0, 4.5, 4.0, 4.2],
        "r2": [8.4, 8.0, 9.0, 8.0, 8.4],
        "bends": [16.0, -14.0, 0.0, 14.0, -16.0],
        "ring_bridge": [(0, 1), (3, 4)],
        "rotate_deg": -6.0,
        "shapes": (
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("diamond_lattice", "arrow_barb", "fork_splay", "kite_tail"),
            ("trident_crown", "trident_head", "double_diamond", "trident_stat"),
            ("cauldron_bowl", "knot_loop", "braided_loop", "nested_tri"),
            ("star_burst5", "outer_diamond5", "pinwheel_arm", "tri_cluster"),
        ),
    },
    # 7. Liên Đạo — Pure blooming blue lotus mandala
    "sil_lien": {
        "macro": "concentric_mandala",
        "r1": 4.3,
        "r2": 8.5,
        "twist_deg": 0.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "rotate_deg": 0.0,
        "shapes": (
            ("chalice_cup", "lotus_bud", "twin_leaf", "tri_cluster"),
            ("lens", "halo_arc", "orbital_arc_cw", "kite_stat"),
            ("lotus_core", "orb_ring5", "braided_loop", "mini_pagoda"),
            ("double_kite", "orb_ring5", "orbital_arc_ccw", "nested_tri"),
            ("bowtie", "knot_loop", "crescent_wing", "fan_tassel"),
        ),
    },
    # 8. Phệ Đạo — Devouring cauldron maw
    "sil_phe": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("hourglass", "knot_loop", "braided_loop", "nested_tri"),
            ("cauldron_bowl", "crescent_tip", "mirror_horns", "tri_cluster"),
            ("concentric", "orb_ring5", "hex_web", "hex_stat"),
            ("eye", "outer_arrow", "fork_splay", "trident_stat"),
        ),
    },
    # 9. Quỷ Đạo — Netherworld spine and ghost gate
    "sil_quy": {
        "macro": "spine_ribs",
        "spine_mode": "center",
        "spine_step": 3.6,
        "rib_len": 4.0,
        "rib_angles": [-104.0, 104.0, -84.0, 84.0, 0.0],
        "rotate_deg": 8.0,
        "shapes": (
            ("lantern_cage", "lantern_drop", "stepped_wing", "tri_cluster"),
            ("spiral_knot", "knot_loop", "pinwheel_arm", "kite_tail"),
            ("eye", "crescent_tip", "crescent_wing", "kite_stat"),
            ("fork_twin", "twin_drop", "fork_splay", "fan_tassel"),
            ("gate_torii", "spire_finial", "mirror_horns", "mini_pagoda"),
        ),
    },
    # 10. Tâm Đạo — Introspective winged heart crest
    "sil_tam": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("claw_hook", "outer_kite", "crescent_wing", "kite_stat"),
            ("diamond_lattice", "outer_diamond5", "double_diamond", "nested_tri"),
            ("eye", "halo_arc", "braided_loop", "hex_stat"),
            ("shield_kite", "spire_finial", "stepped_wing", "tri_cluster"),
            ("lens", "orb_ring5", "twin_leaf", "twin_bud"),
        ),
    },
    # 11. Thái Dương Đạo — Blazing solar corona
    "sil_thai_duong": {
        "macro": "custom_spokes",
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": [4.2, 4.4, 4.6, 4.4, 4.2],
        "r2": [8.4, 8.8, 9.2, 8.8, 8.4],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "rotate_deg": 0.0,
        "shapes": (
            ("fan_ribs", "halo_arc", "orbital_arc_cw", "tri_cluster"),
            ("star_burst5", "orb_ring5", "pinwheel_arm", "tri_cluster"),
            ("star", "trident_head", "fork_splay", "trident_stat"),
            ("wheel_spokes", "outer_diamond5", "hex_web", "hex_stat"),
            ("bowtie", "crescent_tip", "orbital_arc_ccw", "kite_stat"),
        ),
    },
    # 12. Thệ Đạo — Balanced dual-polar scales of heaven's oath
    "sil_the_oath": {
        "macro": "dual_polar",
        "pole_r": 4.3,
        "r2_len": 4.1,
        "angles": [-54.0, 0.0, 54.0, 140.0, -140.0],
        "bends": [-6.0, 0.0, 6.0, -6.0, 6.0],
        "ring_bridge": [(0, 1), (1, 2), (3, 4), (0, 4), (2, 3)],
        "rotate_deg": 0.0,
        "shapes": (
            ("scales_beam", "outer_diamond5", "double_diamond", "tri_cluster"),
            ("bridge_span", "scroll_roll", "braided_loop", "hex_stat"),
            ("crown_arch", "spire_finial", "mirror_horns", "mini_pagoda"),
            ("double_kite", "knot_loop", "twin_leaf", "twin_bud"),
            ("hourglass", "arrow_barb", "anchor_hook", "kite_tail"),
        ),
    },
    # 13. Ti Đạo — Spider web mandala with outer silk bridges
    "sil_ti": {
        "macro": "concentric_mandala",
        "r1": 4.4,
        "r2": 8.6,
        "twist_deg": 14.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "rotate_deg": 36.0,
        "extra_bridges": [
            ("j2", 0, "j2", 1),
            ("j2", 1, "j2", 2),
            ("j2", 2, "j2", 3),
            ("j2", 3, "j2", 4),
            ("j2", 4, "j2", 0),
        ],
        "shapes": (
            ("triple_braid", "knot_loop", "braided_loop", "twin_bud"),
            ("spiral_knot", "hook_tip", "anchor_hook", "kite_tail"),
            ("wheel_spokes", "orb_ring6", "hex_web", "hex_stat"),
            ("spindle_needle", "forked_banner", "fork_splay", "fan_tassel"),
            ("shield_kite", "outer_hex", "double_diamond", "nested_tri"),
        ),
    },
    # 14. Tình Đạo — Winding emotional wave across the seven feelings
    "sil_tinh_cam": {
        "macro": "constellation_chain",
        "chain_steps": [(-60.0, 4.3), (40.0, 4.3), (-30.0, 4.3), (50.0, 4.3), (-20.0, 4.3)],
        "angles": [-125.0, 105.0, -95.0, 95.0, 0.0],
        "r2_len": 3.9,
        "rotate_deg": 0.0,
        "shapes": (
            ("star_burst5", "orb_ring5", "pinwheel_arm", "fan_tassel"),
            ("claw_hook", "arrow_barb", "fork_splay", "spear_fin"),
            ("bowtie", "twin_drop", "crescent_wing", "kite_stat"),
            ("lotus_core", "lotus_bud", "twin_leaf", "tri_cluster"),
            ("eye", "crescent_tip", "orbital_arc_ccw", "nested_tri"),
        ),
    },
    # 15. Vô Tình Đạo — Unwavering rigid stone spine
    "sil_vo_tinh": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.9,
        "rib_angles": [-92.0, 92.0, -86.0, 86.0, 0.0],
        "rotate_deg": 0.0,
        "shapes": (
            ("spindle_needle", "arrow_barb", "fork_splay", "spear_fin"),
            ("snowflake", "diamond_ring", "crescent_wing", "kite_tail"),
            ("prism_cut", "outer_hex", "double_diamond", "hex_stat"),
            ("bridge_span", "spire_finial", "stepped_wing", "bridge_pod"),
            ("pagoda_3tier", "outer_diamond5", "mirror_horns", "mini_pagoda"),
        ),
    },
    # 16. Vực Đạo — Unfolded domain octagon mandala
    "sil_vuc": {
        "macro": "concentric_mandala",
        "r1": 4.5,
        "r2": 8.8,
        "twist_deg": 0.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "rotate_deg": 0.0,
        "extra_bridges": [
            ("j2", 0, "j2", 1),
            ("j2", 1, "j2", 2),
            ("j2", 2, "j2", 3),
            ("j2", 3, "j2", 4),
            ("j2", 4, "j2", 0),
        ],
        "shapes": (
            ("gate_torii", "outer_hex", "hex_web", "hex_stat"),
            ("scales_beam", "outer_diamond5", "double_diamond", "bridge_pod"),
            ("prism_cut", "spire_finial", "stepped_wing", "nested_tri"),
            ("shield_kite", "halo_arc", "braided_loop", "tri_cluster"),
            ("crown_arch", "trident_head", "mirror_horns", "mini_pagoda"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sil_name: pattern_lib.make_pattern_generator(pdef)
    for sil_name, pdef in PATTERN_DEFS.items()
}
