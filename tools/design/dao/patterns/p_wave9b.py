#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 9b (8 Open Heaven Ways, Docs 135-142)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 135. Nhật Thực Đạo — Way of the Eclipse (eclipsed solar mandala + corona flares)
    "sil_nhat_thuc": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("double_ring", "halo_arc", "crescent_wing", "crescent_stud"),
            ("star_burst5", "crescent_tip", "orbital_arc_cw", "spear_fin"),
            ("crown_arch", "spire_finial", "mirror_horns", "tri_cluster"),
            ("prism_cut", "orb_ring5", "orbital_arc_ccw", "nested_tri"),
            ("wheel_spokes", "orb_ring6", "pinwheel_arm", "kite_tail"),
        ),
    },
    # 136. Thái Hư Đạo — Way of the Great Vacuum (ethereal dual-polar void aperture)
    "sil_thai_hu": {
        "macro": "dual_polar",
        "rotate_deg": 12.0,
        "pole_r": 4.5,
        "r2_len": 4.0,
        "angles": [-60.0, 0.0, 60.0, 140.0, -140.0],
        "bends": [-10.0, 0.0, 10.0, -8.0, 8.0],
        "shapes": (
            ("double_ring", "orb_ring6", "orbital_arc_ccw", "kite_tail"),
            ("prism_cut", "diamond_ring", "orbital_arc_cw", "nested_tri"),
            ("spiral_knot", "knot_loop", "hex_web", "tri_cluster"),
            ("chalice_cup", "twin_drop", "braided_loop", "fan_tassel"),
            ("wheel_spokes", "halo_arc", "pinwheel_arm", "bridge_pod"),
        ),
    },
    # 137. Thái Cổ Đạo — Way of Primordial Antiquity (ancient monolith tiered strata)
    "sil_thai_co": {
        "macro": "tiered_strata",
        "tier_y": [-4.4, -1.5, 1.5, 4.4],
        "tier_dx": [4.0, 5.2, 4.6, 3.6],
        "rotate_deg": 0.0,
        "shapes": (
            ("bell_dome", "bell_clapper", "double_diamond", "mini_pagoda"),
            ("pagoda_3tier", "spire_finial", "stepped_wing", "nested_tri"),
            ("gate_torii", "forked_banner", "mirror_horns", "tri_cluster"),
            ("cauldron_bowl", "scroll_roll", "braided_loop", "bridge_pod"),
            ("diamond_lattice", "diamond_ring", "hex_web", "wing_vane"),
        ),
    },
    # 138. Tâm Đăng Đạo — Way of the Soul-Lamp (sacred inner lantern tripod vessel)
    "sil_tam_dang": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("lantern_cage", "lantern_drop", "hex_web", "tri_cluster"),
            ("lotus_core", "lotus_bud", "fork_splay", "nested_tri"),
            ("chalice_cup", "bell_clapper", "orbital_arc_cw", "kite_tail"),
            ("prism_cut", "orb_ring5", "pinwheel_arm", "tri_cluster"),
            ("double_ring", "diamond_ring", "orbital_arc_ccw", "bridge_pod"),
        ),
    },
    # 139. Hành Lộ Đạo — Way of the Long Pilgrimage (winding pilgrim constellation chain)
    "sil_hanh_lo": {
        "macro": "constellation_chain",
        "rotate_deg": -14.0,
        "step_r": 4.3,
        "step_angles": [-36.0, 22.0, -28.0, 32.0, -18.0],
        "shapes": (
            ("bridge_span", "forked_banner", "stepped_wing", "bridge_pod"),
            ("spindle_needle", "scroll_roll", "fork_splay", "spear_fin"),
            ("fan_ribs", "arrow_barb", "pinwheel_arm", "tri_cluster"),
            ("shield_kite", "twin_drop", "double_diamond", "kite_tail"),
            ("claw_hook", "hook_tip", "orbital_arc_ccw", "wing_vane"),
        ),
    },
    # 140. Sơn Hà Đạo — Way of Mountains & Rivers (soaring mountain crest & river flow)
    "sil_son_ha": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "wing_spread": 5.0,
        "shapes": (
            ("pagoda_3tier", "spire_finial", "stepped_wing", "mini_pagoda"),
            ("shield_kite", "twin_drop", "crescent_wing", "tri_cluster"),
            ("fan_ribs", "lotus_bud", "orbital_arc_cw", "fan_tassel"),
            ("cauldron_bowl", "scroll_roll", "twin_leaf", "bridge_pod"),
            ("bridge_span", "halo_arc", "anchor_hook", "wing_vane"),
        ),
    },
    # 141. Tuế Nguyệt Đạo — Way of Passing Years (5-spoke celestial time dial)
    "sil_tue_nguyet": {
        "macro": "custom_spokes",
        "rotate_deg": 18.0,
        "spoke_angles": [-90.0, -18.0, 54.0, 126.0, 198.0],
        "spoke_r2": 7.6,
        "spoke_r3": 11.4,
        "shapes": (
            ("wheel_spokes", "orb_ring6", "orbital_arc_cw", "crescent_stud"),
            ("double_ring", "crescent_tip", "orbital_arc_ccw", "nested_tri"),
            ("scales_beam", "halo_arc", "hex_web", "tri_cluster"),
            ("spiral_knot", "knot_loop", "braided_loop", "kite_tail"),
            ("star_burst5", "orb_ring5", "pinwheel_arm", "bridge_pod"),
        ),
    },
    # 142. Tạo Hóa Đạo — Way of Genesis & Providence (alchemical cascade of creation)
    "sil_tao_hoa": {
        "macro": "cascade_flow",
        "rotate_deg": 8.0,
        "angles": [-118.0, 112.0, -108.0, 116.0, -154.0],
        "r2_len": 4.1,
        "shapes": (
            ("cauldron_bowl", "lotus_bud", "twin_leaf", "twin_bud"),
            ("lotus_core", "orb_ring5", "braided_loop", "nested_tri"),
            ("chalice_cup", "scroll_roll", "orbital_arc_cw", "fan_tassel"),
            ("triple_braid", "diamond_ring", "hex_web", "kite_tail"),
            ("trident_crown", "trident_head", "fork_splay", "tri_cluster"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[..., dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
