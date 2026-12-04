#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 17b (8 Life Ways, Docs 263-270)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 263. Phàm Tâm Đạo — Way of the Mortal Heart (grounded concentric hearth)
    "sil_pham_tam": {
        "macro": "concentric_mandala",
        "rotate_deg": 6.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "double_diamond", "tri_cluster"),
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "nested_tri"),
            ("double_ring", "orb_ring5", "braided_loop", "crescent_stud"),
            ("lantern_cage", "lantern_drop", "hex_web", "bridge_pod"),
            ("chalice_cup", "halo_arc", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 264. Vấn Hỏi Đạo — Way of Relentless Inquiry (linked stars of observation)
    "sil_van_hoi": {
        "macro": "constellation_chain",
        "rotate_deg": 12.0,
        "shapes": (
            ("prism_cut", "diamond_ring", "fork_splay", "spear_fin"),
            ("star_burst5", "spire_finial", "orbital_arc_cw", "kite_tail"),
            ("diamond_lattice", "orb_ring6", "double_diamond", "tri_cluster"),
            ("spindle_needle", "arrow_barb", "pinwheel_arm", "nested_tri"),
            ("lantern_cage", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
        ),
    },
    # 265. Tùy Duyên Đạo — Way of Following Affinity (drifting river cascade)
    "sil_tuy_nguyen": {
        "macro": "cascade_flow",
        "rotate_deg": -8.0,
        "angles": [-116.0, 112.0, -108.0, 118.0, -152.0],
        "r2_len": 4.0,
        "shapes": (
            ("fan_ribs", "crescent_tip", "crescent_wing", "fan_tassel"),
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "twin_bud"),
            ("lotus_core", "twin_drop", "braided_loop", "crescent_stud"),
            ("chalice_cup", "lantern_drop", "pinwheel_arm", "tri_cluster"),
            ("double_ring", "orb_ring5", "orbital_arc_ccw", "kite_tail"),
        ),
    },
    # 266. Dưỡng Sinh Đạo — Way of Nurturing Vitality (breathing cauldron tripod)
    "sil_duong_sinh": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "lotus_bud", "hex_web", "bridge_pod"),
            ("lotus_core", "orb_ring6", "braided_loop", "twin_bud"),
            ("chalice_cup", "bell_clapper", "double_diamond", "tri_cluster"),
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "nested_tri"),
            ("lantern_cage", "lantern_drop", "orbital_arc_ccw", "crescent_stud"),
        ),
    },
    # 267. Thoát Tục Đạo — Way of Transcending the Dust (soaring winged crest)
    "sil_thoat_tuc": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("fan_ribs", "crescent_tip", "crescent_wing", "wing_vane"),
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("lotus_core", "halo_arc", "orbital_arc_cw", "kite_tail"),
            ("prism_cut", "twin_drop", "pinwheel_arm", "fan_tassel"),
            ("star_burst5", "orb_ring5", "orbital_arc_ccw", "tri_cluster"),
        ),
    },
    # 268. Bình Đạm Đạo — Way of Plain Serenity (level balanced strata)
    "sil_binh_an": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("bridge_span", "halo_arc", "double_diamond", "bridge_pod"),
            ("pagoda_3tier", "bell_clapper", "hex_web", "tri_cluster"),
            ("double_ring", "orb_ring6", "braided_loop", "nested_tri"),
            ("shield_kite", "diamond_ring", "mirror_horns", "crescent_stud"),
            ("cauldron_bowl", "lantern_drop", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 269. Khát Vọng Đạo — Way of Burning Aspiration (dual-polar crucible surge)
    "sil_khat_vong": {
        "macro": "dual_polar",
        "rotate_deg": 10.0,
        "pole_r": 4.3,
        "r2_len": 3.9,
        "angles": [-56.0, 0.0, 56.0, 140.0, -140.0],
        "bends": [-6.0, 0.0, 6.0, -5.0, 5.0],
        "shapes": (
            ("star_burst5", "spire_finial", "fork_splay", "spear_fin"),
            ("claw_hook", "arrow_barb", "pinwheel_arm", "kite_tail"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "tri_cluster"),
            ("shield_kite", "crescent_tip", "mirror_horns", "nested_tri"),
            ("lantern_cage", "orb_ring5", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 270. Quy Ẩn Đạo — Way of Returning to the Vale (secluded pine-ridge spine)
    "sil_quy_an": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 3.8,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": 5.0,
        "shapes": (
            ("pagoda_3tier", "lantern_drop", "braided_loop", "fan_tassel"),
            ("spiral_knot", "knot_loop", "crescent_wing", "crescent_stud"),
            ("bridge_span", "twin_drop", "orbital_arc_ccw", "bridge_pod"),
            ("lotus_core", "lotus_bud", "hex_web", "twin_bud"),
            ("shield_kite", "halo_arc", "mirror_horns", "nested_tri"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
