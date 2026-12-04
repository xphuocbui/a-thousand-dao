#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 14a (8 Exotic Element Daos, Docs 207-214)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 207. Sương Đạo — Way of Hoarfrost (crystalline frost strata)
    "sil_suong": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("star_burst5", "spire_finial", "orbital_arc_cw", "tri_cluster"),
            ("diamond_lattice", "halo_arc", "hex_web", "spear_fin"),
            ("shield_kite", "orb_ring6", "mirror_horns", "kite_tail"),
            ("chalice_cup", "twin_drop", "braided_loop", "crescent_stud"),
        ),
    },
    # 208. Dương Viêm Đạo — Way of Solar Corona (radiant solar corona mandala)
    "sil_nhat_duong": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("star_burst5", "halo_arc", "orbital_arc_cw", "spear_fin"),
            ("wheel_spokes", "orb_ring6", "pinwheel_arm", "tri_cluster"),
            ("prism_cut", "spire_finial", "orbital_arc_ccw", "crescent_stud"),
            ("lotus_core", "lotus_bud", "crescent_wing", "nested_tri"),
            ("lantern_cage", "lantern_drop", "braided_loop", "fan_tassel"),
        ),
    },
    # 209. Dung Nham Đạo — Way of Molten Magma (volcanic crucible tripod)
    "sil_dung_nham": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("shield_kite", "orb_ring5", "mirror_horns", "nested_tri"),
            ("bridge_span", "spire_finial", "double_diamond", "bridge_pod"),
            ("diamond_lattice", "diamond_ring", "orbital_arc_cw", "spear_fin"),
            ("chalice_cup", "twin_drop", "braided_loop", "fan_tassel"),
        ),
    },
    # 210. Chướng Khí Đạo — Way of Miasma & Blight (drifting toxic mist cascade)
    "sil_chuong_khi": {
        "macro": "cascade_flow",
        "rotate_deg": -14.0,
        "angles": [-118.0, 112.0, -108.0, 116.0, -152.0],
        "r2_len": 4.0,
        "shapes": (
            ("spiral_knot", "knot_loop", "orbital_arc_ccw", "twin_bud"),
            ("lantern_cage", "lantern_drop", "pinwheel_arm", "crescent_stud"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "kite_tail"),
            ("lotus_core", "lotus_bud", "braided_loop", "tri_cluster"),
            ("double_ring", "halo_arc", "fork_splay", "fan_tassel"),
        ),
    },
    # 211. Minh Hỏa Đạo — Way of Ghostfire (spectral wisp winged crest)
    "sil_luyen_nguc": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("trident_crown", "trident_head", "fork_splay", "spear_fin"),
            ("spindle_needle", "spire_finial", "orbital_arc_cw", "kite_tail"),
            ("claw_hook", "hook_tip", "anchor_hook", "nested_tri"),
            ("lantern_cage", "lantern_drop", "mirror_horns", "crescent_stud"),
            ("spiral_knot", "knot_loop", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 212. Hồng Thủy Đạo — Way of the Deluge (twin tidal surge dual polar)
    "sil_hong_thuy": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-10.0, 0.0, 10.0, -8.0, 8.0],
        "shapes": (
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "twin_bud"),
            ("cauldron_bowl", "twin_drop", "crescent_wing", "tri_cluster"),
            ("wheel_spokes", "orb_ring6", "pinwheel_arm", "nested_tri"),
            ("bridge_span", "halo_arc", "braided_loop", "bridge_pod"),
            ("chalice_cup", "lantern_drop", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 213. Cuồng Phong Đạo — Way of the Tempest (shearing gale spine)
    "sil_cuong_phong": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.8,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": 10.0,
        "shapes": (
            ("spindle_needle", "arrow_barb", "fork_splay", "spear_fin"),
            ("claw_hook", "hook_tip", "pinwheel_arm", "kite_tail"),
            ("fan_ribs", "crescent_tip", "crescent_wing", "tri_cluster"),
            ("trident_crown", "trident_head", "orbital_arc_cw", "nested_tri"),
            ("star_burst5", "spire_finial", "mirror_horns", "fan_tassel"),
        ),
    },
    # 214. Tinh Vân Đạo — Way of Stardust (astral constellation chain)
    "sil_tinh_van": {
        "macro": "constellation_chain",
        "rotate_deg": 18.0,
        "shapes": (
            ("star_burst5", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("double_ring", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("lotus_core", "lotus_bud", "braided_loop", "twin_bud"),
            ("lantern_cage", "lantern_drop", "pinwheel_arm", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
