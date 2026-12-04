#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 11b (8 Open Ways: Life, Docs 167-174)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 167. Cần Cù Đạo — Way of Relentless Diligence (steady stepped terraces)
    "sil_can_cu": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("shield_kite", "spire_finial", "orbital_arc_cw", "tri_cluster"),
            ("spindle_needle", "halo_arc", "hex_web", "nested_tri"),
            ("prism_cut", "twin_drop", "double_diamond", "spear_fin"),
            ("diamond_lattice", "diamond_ring", "mirror_horns", "kite_tail"),
            ("cauldron_bowl", "orb_ring6", "braided_loop", "fan_tassel"),
        ),
    },
    # 168. Thuần Phác Đạo — Way of Uncarved Simplicity (ancient unadorned tripod vessel)
    "sil_thuan_phac": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("shield_kite", "orb_ring6", "orbital_arc_ccw", "nested_tri"),
            ("spindle_needle", "knot_loop", "braided_loop", "bridge_pod"),
            ("lotus_core", "lotus_bud", "double_diamond", "crescent_stud"),
            ("chalice_cup", "lantern_drop", "mirror_horns", "fan_tassel"),
        ),
    },
    # 169. Tịch Tĩnh Đạo — Way of Deep Quietude (still-water concentric mandala)
    "sil_tich_tinh": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "twin_bud"),
            ("double_ring", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("lens", "orb_ring6", "crescent_wing", "tri_cluster"),
            ("spindle_needle", "lantern_drop", "braided_loop", "nested_tri"),
            ("fan_ribs", "crescent_tip", "pinwheel_arm", "kite_tail"),
        ),
    },
    # 170. Hiếu Sinh Đạo — Way of Reverence for Life (sheltering wings of life)
    "sil_hieu_sinh": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "twin_leaf", "twin_bud"),
            ("crown_arch", "halo_arc", "crescent_wing", "crescent_stud"),
            ("wing_vane", "crescent_tip", "orbital_arc_cw", "fan_tassel"),
            ("chalice_cup", "twin_drop", "braided_loop", "tri_cluster"),
            ("shield_kite", "orb_ring5", "mirror_horns", "nested_tri"),
        ),
    },
    # 171. Trung Nghĩa Đạo — Way of Loyalty & Honor (twin-pillar dual polar oath)
    "sil_trung_nghia": {
        "macro": "dual_polar",
        "rotate_deg": 0.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-6.0, 0.0, 6.0, -5.0, 5.0],
        "shapes": (
            ("gate_torii", "spire_finial", "double_diamond", "tri_cluster"),
            ("shield_kite", "arrow_barb", "mirror_horns", "spear_fin"),
            ("scales_beam", "bell_clapper", "hex_web", "nested_tri"),
            ("bridge_span", "twin_drop", "orbital_arc_cw", "bridge_pod"),
            ("trident_crown", "trident_head", "fork_twin", "fan_tassel"),
        ),
    },
    # 172. Phù Du Đạo — Way of the Mayfly (fleeting luminous cascade)
    "sil_phu_du": {
        "macro": "cascade_flow",
        "rotate_deg": 14.0,
        "angles": [-118.0, 106.0, -110.0, 112.0, -154.0],
        "r2_len": 4.0,
        "shapes": (
            ("star_burst5", "crescent_tip", "pinwheel_arm", "kite_tail"),
            ("wing_vane", "halo_arc", "crescent_wing", "crescent_stud"),
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("lantern_cage", "lantern_drop", "orbital_arc_ccw", "twin_bud"),
            ("fan_ribs", "twin_drop", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 173. Tang Thương Đạo — Way of Worldly Vicissitudes (weathered pine spine)
    "sil_tang_thuong": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.8,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": -6.0,
        "shapes": (
            ("shield_kite", "spire_finial", "hex_web", "tri_cluster"),
            ("spindle_needle", "knot_loop", "braided_loop", "nested_tri"),
            ("cauldron_bowl", "twin_drop", "double_diamond", "bridge_pod"),
            ("lens", "orb_ring6", "orbital_arc_cw", "crescent_stud"),
            ("prism_cut", "lantern_drop", "mirror_horns", "fan_tassel"),
        ),
    },
    # 174. Độ Thế Đạo — Way of World-Deliverance (radiant deliverance constellation)
    "sil_do_the": {
        "macro": "constellation_chain",
        "rotate_deg": 12.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "halo_arc", "twin_bud"),
            ("spindle_needle", "lantern_drop", "orbital_arc_cw", "tri_cluster"),
            ("prism_cut", "orb_ring5", "braided_loop", "crescent_stud"),
            ("crown_arch", "twin_drop", "orbital_arc_ccw", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
