#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 17a (8 Life Ways, Docs 255-262)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 255. Nhân Tình Đạo — Way of Mortal Warmth (warm hearth & lantern ring mandala)
    "sil_nhan_tinh": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("lantern_cage", "lantern_drop", "orbital_arc_cw", "tri_cluster"),
            ("lotus_core", "lotus_bud", "braided_loop", "nested_tri"),
            ("cauldron_bowl", "orb_ring6", "double_diamond", "bridge_pod"),
            ("prism_cut", "lantern_drop", "orbital_arc_ccw", "fan_tassel"),
            ("spiral_knot", "knot_loop", "mirror_horns", "kite_tail"),
        ),
    },
    # 256. Tự Do Đạo — Way of Unfettered Liberty (soaring wind-swept winged crest)
    "sil_tu_do": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("stepped_wing", "crescent_tip", "orbital_arc_cw", "spear_fin"),
            ("fan_ribs", "halo_arc", "crescent_wing", "crescent_stud"),
            ("wing_vane", "arrow_barb", "pinwheel_arm", "kite_tail"),
            ("bridge_span", "twin_drop", "mirror_horns", "bridge_pod"),
            ("trident_crown", "spire_finial", "fork_splay", "fan_tassel"),
        ),
    },
    # 257. Nhược Thủy Đạo — Way of Soft Water (yielding flowing cascade)
    "sil_nhuoc_thuy": {
        "macro": "cascade_flow",
        "rotate_deg": -10.0,
        "angles": [-118.0, 108.0, -110.0, 114.0, -156.0],
        "r2_len": 4.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "orbital_arc_ccw", "tri_cluster"),
            ("chalice_cup", "halo_arc", "crescent_wing", "crescent_stud"),
            ("prism_cut", "orb_ring5", "mirror_horns", "nested_tri"),
            ("fan_ribs", "crescent_tip", "braided_loop", "fan_tassel"),
            ("double_ring", "crescent_tip", "orbital_arc_cw", "kite_tail"),
        ),
    },
    # 258. Đại Dũng Đạo — Way of Great Valor (steadfast frontline tripod vessel)
    "sil_dai_dung": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("shield_kite", "spire_finial", "double_diamond", "tri_cluster"),
            ("cauldron_bowl", "bell_clapper", "braided_loop", "spear_fin"),
            ("trident_crown", "trident_head", "fork_splay", "nested_tri"),
            ("star_burst5", "orb_ring6", "hex_web", "bridge_pod"),
            ("pagoda_3tier", "arrow_barb", "mirror_horns", "fan_tassel"),
        ),
    },
    # 259. Kiên Nhẫn Đạo — Way of Unyielding Patience (layered stone strata)
    "sil_kien_nhan": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("pagoda_3tier", "spire_finial", "double_diamond", "tri_cluster"),
            ("bridge_span", "twin_drop", "hex_web", "bridge_pod"),
            ("cauldron_bowl", "orb_ring6", "braided_loop", "nested_tri"),
            ("shield_kite", "halo_arc", "mirror_horns", "spear_fin"),
            ("diamond_lattice", "diamond_ring", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 260. Tự Tỉnh Đạo — Way of Self-Reflection (twin-mirror dual polar)
    "sil_tu_tinh": {
        "macro": "dual_polar",
        "rotate_deg": 8.0,
        "pole_r": 4.2,
        "r2_len": 3.9,
        "angles": [-56.0, 0.0, 56.0, 136.0, -136.0],
        "bends": [-8.0, 0.0, 8.0, -6.0, 6.0],
        "shapes": (
            ("prism_cut", "halo_arc", "double_diamond", "tri_cluster"),
            ("lens", "orb_ring5", "mirror_horns", "nested_tri"),
            ("eye", "twin_drop", "orbital_arc_cw", "kite_tail"),
            ("diamond_lattice", "diamond_ring", "braided_loop", "bridge_pod"),
            ("lotus_core", "lotus_bud", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 261. Ân Oán Đạo — Way of Debt & Grudge (balanced scales & ledger spokes)
    "sil_an_oai": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": [4.2, 4.4, 4.5, 4.4, 4.2],
        "r2": [8.4, 8.7, 8.8, 8.7, 8.4],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("scales_beam", "spire_finial", "double_diamond", "spear_fin"),
            ("scroll_roll", "diamond_ring", "fork_splay", "tri_cluster"),
            ("claw_hook", "hook_tip", "mirror_horns", "nested_tri"),
            ("chalice_cup", "orb_ring5", "orbital_arc_cw", "kite_tail"),
            ("trident_crown", "trident_head", "braided_loop", "fan_tassel"),
        ),
    },
    # 262. Trường Sinh Đạo — Way of Longevity (evergreen pine-crane spine)
    "sil_truong_sinh": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.7,
        "rib_len": 3.9,
        "rib_angles": [-82.0, 82.0, -72.0, 72.0, 0.0],
        "rotate_deg": 0.0,
        "shapes": (
            ("twin_leaf", "lotus_bud", "fork_splay", "tri_cluster"),
            ("pagoda_3tier", "spire_finial", "braided_loop", "nested_tri"),
            ("cauldron_bowl", "orb_ring6", "hex_web", "bridge_pod"),
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "fan_tassel"),
            ("crown_arch", "halo_arc", "mirror_horns", "spear_fin"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
