#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 18a (8 Rules Ways, Docs 271-278)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 271. Sát Lục Đạo — Way of Slaughter (sweeping crimson carnage cascade)
    "sil_sat_luc": {
        "macro": "cascade_flow",
        "rotate_deg": 12.0,
        "angles": [-124.0, 108.0, -110.0, 114.0, -152.0],
        "r2_len": 4.0,
        "shapes": (
            ("claw_hook", "hook_tip", "fork_splay", "spear_fin"),
            ("star_burst5", "arrow_barb", "double_diamond", "tri_cluster"),
            ("spindle_needle", "spire_finial", "mirror_horns", "nested_tri"),
            ("trident_crown", "trident_head", "pinwheel_arm", "kite_tail"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "crescent_stud"),
        ),
    },
    # 272. Hình Phạt Đạo — Way of Heavenly Punishment (layered judicial strata)
    "sil_hinh_phat": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("scales_beam", "spire_finial", "double_diamond", "tri_cluster"),
            ("gate_torii", "halo_arc", "bridge_span", "nested_tri"),
            ("crown_arch", "orb_ring6", "orbital_arc_cw", "spear_fin"),
            ("prism_cut", "diamond_ring", "mirror_horns", "bridge_pod"),
            ("bell_dome", "bell_clapper", "braided_loop", "fan_tassel"),
        ),
    },
    # 273. Phong Ấn Đạo — Way of Absolute Sealing (concentric seal mandala)
    "sil_phong_an": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "tri_cluster"),
            ("diamond_lattice", "diamond_ring", "hex_web", "nested_tri"),
            ("lantern_cage", "orb_ring6", "orbital_arc_ccw", "crescent_stud"),
            ("double_ring", "halo_arc", "braided_loop", "bridge_pod"),
            ("scroll_roll", "twin_drop", "double_diamond", "fan_tassel"),
        ),
    },
    # 274. Chế Hành Đạo — Way of Restraint & Checks (tripod vessel of balance)
    "sil_thue_cost": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("scales_beam", "orb_ring5", "mirror_horns", "nested_tri"),
            ("anchor_hook", "hook_tip", "braided_loop", "bridge_pod"),
            ("shield_kite", "halo_arc", "double_diamond", "crescent_stud"),
            ("chalice_cup", "lantern_drop", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 275. Tuyệt Đối Đạo — Way of Unconditional Decree (unwavering decree spine)
    "sil_tuyet_doi": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.8,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": -6.0,
        "shapes": (
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("star_burst5", "arrow_barb", "orbital_arc_cw", "kite_tail"),
            ("crown_arch", "orb_ring5", "pinwheel_arm", "tri_cluster"),
            ("trident_crown", "trident_head", "braided_loop", "fan_tassel"),
        ),
    },
    # 276. Nghịch Chuyển Đạo — Way of Reversal (inverting dual polar axis)
    "sil_nghich_chuyen": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-10.0, 0.0, 10.0, -8.0, 8.0],
        "shapes": (
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "tri_cluster"),
            ("double_ring", "orb_ring6", "orbital_arc_ccw", "nested_tri"),
            ("bridge_span", "twin_drop", "mirror_horns", "bridge_pod"),
            ("wheel_spokes", "crescent_tip", "pinwheel_arm", "crescent_stud"),
            ("lotus_core", "lotus_bud", "triple_braid", "fan_tassel"),
        ),
    },
    # 277. Tước Đoạt Đạo — Way of Deprivation (sweeping winged crest)
    "sil_tuoc_doat": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("claw_hook", "hook_tip", "crescent_wing", "spear_fin"),
            ("forked_banner", "arrow_barb", "fork_splay", "kite_tail"),
            ("stepped_wing", "crescent_tip", "wing_vane", "tri_cluster"),
            ("anchor_hook", "twin_drop", "mirror_horns", "nested_tri"),
            ("fan_ribs", "orb_ring5", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 278. Bảo Hộ Đạo — Way of Sacred Sanctuary (5-spoke sanctuary bastion)
    "sil_bao_ho": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-150.0, -90.0, -30.0, 30.0, 120.0],
        "r1": [4.2, 4.5, 4.2, 4.5, 4.3],
        "r2": [8.4, 8.8, 8.4, 8.8, 8.5],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("pagoda_3tier", "spire_finial", "hex_web", "tri_cluster"),
            ("shield_kite", "halo_arc", "orbital_arc_cw", "nested_tri"),
            ("lotus_core", "lotus_bud", "double_diamond", "twin_bud"),
            ("lantern_cage", "lantern_drop", "braided_loop", "crescent_stud"),
            ("chalice_cup", "orb_ring6", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
