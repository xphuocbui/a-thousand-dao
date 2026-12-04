#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 11a (8 Open Life Ways, Docs 159-166)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 159. Ẩn Dật Đạo — Way of Seclusion (secluded hermit constellation chain)
    "sil_an_dat": {
        "macro": "constellation_chain",
        "rotate_deg": -12.0,
        "shapes": (
            ("lantern_cage", "lantern_drop", "orbital_arc_cw", "twin_bud"),
            ("lotus_core", "lotus_bud", "crescent_wing", "nested_tri"),
            ("chalice_cup", "halo_arc", "twin_leaf", "crescent_stud"),
            ("spiral_knot", "knot_loop", "braided_loop", "tri_cluster"),
            ("double_ring", "orb_ring5", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 160. Lữ Khách Đạo — Way of the Wandering Traveler (sweeping road cascade)
    "sil_lu_khach": {
        "macro": "cascade_flow",
        "rotate_deg": 14.0,
        "angles": [-124.0, 106.0, -110.0, 118.0, -154.0],
        "r2_len": 4.0,
        "shapes": (
            ("fan_ribs", "crescent_tip", "pinwheel_arm", "kite_tail"),
            ("spindle_needle", "arrow_barb", "fork_splay", "spear_fin"),
            ("bridge_span", "twin_drop", "orbital_arc_cw", "bridge_pod"),
            ("claw_hook", "hook_tip", "mirror_horns", "wing_vane"),
            ("star_burst5", "halo_arc", "orbital_arc_ccw", "tri_cluster"),
        ),
    },
    # 161. Khổ Hạnh Đạo — Way of Ascetic Endurance (weathered tiered strata)
    "sil_kho_hanh": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("pagoda_3tier", "spire_finial", "double_diamond", "tri_cluster"),
            ("cauldron_bowl", "bell_clapper", "hex_web", "nested_tri"),
            ("shield_kite", "diamond_ring", "braided_loop", "bridge_pod"),
            ("bridge_span", "twin_drop", "mirror_horns", "spear_fin"),
            ("diamond_lattice", "orb_ring6", "orbital_arc_cw", "crescent_stud"),
        ),
    },
    # 162. Tiếu Ngạo Đạo — Way of Carefree Mirth (sweeping winged crest)
    "sil_tieu_ngao": {
        "macro": "winged_crest",
        "rotate_deg": 8.0,
        "shapes": (
            ("fan_ribs", "forked_banner", "pinwheel_arm", "fan_tassel"),
            ("star_burst5", "crescent_tip", "crescent_wing", "wing_vane"),
            ("chalice_cup", "lantern_drop", "orbital_arc_cw", "twin_bud"),
            ("prism_cut", "orb_ring5", "fork_splay", "kite_tail"),
            ("lotus_core", "lotus_bud", "orbital_arc_ccw", "crescent_stud"),
        ),
    },
    # 163. Ngạo Đạo — Way of Unbowed Pride (unyielding tripod vessel)
    "sil_ngao": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("trident_crown", "trident_head", "fork_splay", "spear_fin"),
            ("cauldron_bowl", "spire_finial", "mirror_horns", "tri_cluster"),
            ("shield_kite", "arrow_barb", "double_diamond", "nested_tri"),
            ("star_burst5", "diamond_ring", "orbital_arc_cw", "kite_tail"),
            ("crown_arch", "halo_arc", "braided_loop", "fan_tassel"),
        ),
    },
    # 164. Khiêm Đạo — Way of Deep Humility (balanced spine ribs)
    "sil_khiem": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.8,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": 0.0,
        "shapes": (
            ("eye", "twin_drop", "fork_splay", "tri_cluster"),
            ("coin", "crescent_tip", "double_diamond", "nested_tri"),
            ("lens", "orb_ring5", "pinwheel_arm", "kite_tail"),
            ("hourglass", "lotus_bud", "crescent_wing", "spear_fin"),
            ("window", "halo_arc", "twin_leaf", "fan_tassel"),
        ),
    },
    # 165. An Dật Đạo — Way of Peaceful Ease (serene concentric mandala)
    "sil_an_tinh": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "pinwheel_arm", "tri_cluster"),
            ("eye", "halo_arc", "double_diamond", "nested_tri"),
            ("bell_dome", "crescent_tip", "fork_splay", "kite_tail"),
            ("coin", "twin_drop", "twin_leaf", "spear_fin"),
            ("lens", "orb_ring5", "crescent_wing", "crescent_stud"),
        ),
    },
    # 166. Chấp Niệm Đạo — Way of Relentless Obsession (locked dual polar)
    "sil_chap_niem": {
        "macro": "dual_polar",
        "rotate_deg": -6.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-54.0, 0.0, 54.0, 138.0, -138.0],
        "bends": [-8.0, 0.0, 8.0, -6.0, 6.0],
        "shapes": (
            ("spiral_knot", "knot_loop", "pinwheel_arm", "tri_cluster"),
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "nested_tri"),
            ("claw_hook", "hook_tip", "anchor_hook", "kite_tail"),
            ("lantern_cage", "lantern_drop", "hex_web", "crescent_stud"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
