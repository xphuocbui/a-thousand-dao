#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 4A Dao Ways.

Exports `SILHOUETTES: dict[str, Callable]` for all 12 Wave 4A Ways:
  dao_arm, dieu, dong_tinh, hieu, hoang_tuyen, hong_tran,
  huyet, ky_go, menh, mi, nhan, phong.
"""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib


PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 1. Đao Đạo — Cuồng Đao (curved saber sweep with heavy slashing ribs)
    "sil_dao_arm": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.4,
        "rib_len": 4.0,
        "rotate_deg": -18.0,
        "rib_angles": [-95.0, 88.0, -82.0, 78.0, 6.0],
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("claw_hook", "arrow_barb", "anchor_hook", "spear_fin"),
            ("fan_ribs", "crescent_tip", "pinwheel_arm", "kite_tail"),
            ("trident_crown", "forked_banner", "fork_splay", "tri_cluster"),
            ("spindle_needle", "hook_tip", "pinwheel_arm", "nested_tri"),
            ("shield_kite", "trident_head", "mirror_horns", "tri_cluster"),
        ),
    },
    # 2. Điếu Đạo — Hàn Giang Độc Điếu (arching fishing rod & river ripples)
    "sil_dieu": {
        "macro": "constellation_chain",
        "chain_steps": [(-110.0, 4.0), (-75.0, 4.2), (-25.0, 4.4), (30.0, 4.2), (80.0, 4.0)],
        "angles": [-145.0, -95.0, -35.0, 25.0, 95.0],
        "r2_len": 4.0,
        "rotate_deg": 12.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("bridge_span", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("lantern_cage", "knot_loop", "braided_loop", "twin_bud"),
            ("spiral_knot", "scroll_roll", "orbital_arc_ccw", "fan_tassel"),
            ("claw_hook", "hook_tip", "anchor_hook", "kite_tail"),
            ("double_ring", "crescent_tip", "twin_leaf", "nested_tri"),
        ),
    },
    # 3. Động Tĩnh Đạo — Stillness vs Fleeing Hare (dual polar)
    "sil_dong_tinh": {
        "macro": "dual_polar",
        "pole_r": 4.2,
        "r2_len": 4.0,
        "angles": [-58.0, 0.0, 58.0, 142.0, -142.0],
        "bends": [-12.0, 0.0, 12.0, -10.0, 10.0],
        "ring_bridge": [(0, 1), (1, 2), (3, 4)],
        "rotate_deg": 10.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("star_burst5", "arrow_barb", "pinwheel_arm", "spear_fin"),
            ("bell_dome", "orb_ring5", "hex_web", "mini_pagoda"),
            ("scales_beam", "knot_loop", "braided_loop", "tri_cluster"),
            ("spiral_knot", "twin_drop", "stepped_wing", "fan_tassel"),
            ("pagoda_3tier", "spire_finial", "double_diamond", "nested_tri"),
        ),
    },
    # 4. Hiếu Đạo — Ẩm Thủy Tư Nguyên (tiered ancestral lineage hall)
    "sil_hieu": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("gate_torii", "spire_finial", "stepped_wing", "mini_pagoda"),
            ("pagoda_3tier", "scroll_roll", "double_diamond", "nested_tri"),
            ("crown_arch", "halo_arc", "hex_web", "tri_cluster"),
            ("chalice_cup", "lotus_bud", "braided_loop", "fan_tassel"),
            ("lantern_cage", "knot_loop", "mirror_horns", "twin_bud"),
        ),
    },
    # 5. Hoàng Tuyền Đạo — Hoàng Tuyền Lộ (winding descent into Nine Springs)
    "sil_hoang_tuyen": {
        "macro": "cascade_flow",
        "angles": [-115.0, 106.0, -112.0, 114.0, -168.0],
        "r2_len": 4.0,
        "rotate_deg": 6.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("spiral_knot", "orb_ring6", "orbital_arc_ccw", "crescent_stud"),
            ("lantern_cage", "scroll_roll", "braided_loop", "kite_tail"),
            ("spindle_needle", "lantern_drop", "crescent_wing", "fan_tassel"),
            ("gate_torii", "crescent_tip", "mirror_horns", "twin_bud"),
            ("cauldron_bowl", "twin_drop", "orbital_arc_cw", "tri_cluster"),
        ),
    },
    # 6. Hồng Trần Đạo — Vạn Trượng Hồng Trần (whirlpool of mortal dust)
    "sil_hong_tran": {
        "macro": "concentric_mandala",
        "r1": 4.3,
        "r2": 8.4,
        "twist_deg": 14.0,
        "rotate_deg": 16.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("wheel_spokes", "orb_ring5", "pinwheel_arm", "tri_cluster"),
            ("double_ring", "knot_loop", "braided_loop", "twin_bud"),
            ("bell_dome", "bell_clapper", "hex_web", "crescent_stud"),
            ("lotus_core", "lotus_bud", "twin_leaf", "fan_tassel"),
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
        ),
    },
    # 7. Huyết Đạo — Huyết Hải (sacrificial cauldron tripod)
    "sil_huyet": {
        "macro": "tripod_vessel",
        "rotate_deg": -8.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("cauldron_bowl", "twin_drop", "fork_splay", "tri_cluster"),
            ("claw_hook", "arrow_barb", "anchor_hook", "spear_fin"),
            ("shield_kite", "crescent_tip", "crescent_wing", "nested_tri"),
            ("chalice_cup", "orb_ring5", "twin_leaf", "twin_bud"),
            ("triple_braid", "knot_loop", "braided_loop", "kite_tail"),
        ),
    },
    # 8. Kỳ Đạo — Nhất Cục Thiên Hạ (Go board grid with star-point bridges)
    "sil_ky_go": {
        "macro": "custom_spokes",
        "angles": [-135.0, -45.0, 0.0, 45.0, 135.0],
        "r1": [4.4, 4.4, 4.2, 4.4, 4.4],
        "r2": [8.6, 8.6, 8.4, 8.6, 8.6],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "extra_bridges": [("j1", 0, "j1", 4)],
        "rotate_deg": 18.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("diamond_lattice", "diamond_ring", "hex_web", "nested_tri"),
            ("bridge_span", "orb_ring5", "double_diamond", "bridge_pod"),
            ("prism_cut", "forked_banner", "fork_splay", "kite_tail"),
            ("scales_beam", "knot_loop", "stepped_wing", "tri_cluster"),
            ("trident_crown", "trident_head", "mirror_horns", "mini_pagoda"),
        ),
    },
    # 9. Mệnh Đạo — Thiên Cơ (celestial astrolabe mandala)
    "sil_menh": {
        "macro": "concentric_mandala",
        "r1": 4.4,
        "r2": 8.6,
        "twist_deg": -18.0,
        "rotate_deg": 28.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("star_burst5", "orb_ring6", "orbital_arc_cw", "tri_cluster"),
            ("wheel_spokes", "halo_arc", "pinwheel_arm", "fan_tassel"),
            ("scales_beam", "diamond_ring", "hex_web", "nested_tri"),
            ("crown_arch", "spire_finial", "orbital_arc_ccw", "mini_pagoda"),
            ("spindle_needle", "arrow_barb", "mirror_horns", "spear_fin"),
        ),
    },
    # 10. Mị Đạo — Khuynh Thành (nine-tail winged crest)
    "sil_mi": {
        "macro": "winged_crest",
        "rotate_deg": 8.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("lotus_core", "lotus_bud", "twin_leaf", "fan_tassel"),
            ("fan_ribs", "scroll_roll", "crescent_wing", "kite_tail"),
            ("spiral_knot", "twin_drop", "pinwheel_arm", "tri_cluster"),
            ("lantern_cage", "lantern_drop", "fork_splay", "twin_bud"),
            ("diamond_lattice", "crescent_tip", "orbital_arc_cw", "nested_tri"),
        ),
    },
    # 11. Nhẫn Đạo — Forbearance (resolute bastion arch)
    "sil_nhan": {
        "macro": "custom_spokes",
        "angles": [-128.0, -64.0, 0.0, 64.0, 128.0],
        "r1": 4.4,
        "r2": 8.5,
        "bends": [10.0, 5.0, 0.0, -5.0, -10.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "rotate_deg": 6.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("bell_dome", "bell_clapper", "stepped_wing", "mini_pagoda"),
            ("shield_kite", "orb_ring5", "double_diamond", "bridge_pod"),
            ("pagoda_3tier", "spire_finial", "hex_web", "nested_tri"),
            ("gate_torii", "trident_head", "mirror_horns", "spear_fin"),
            ("cauldron_bowl", "lantern_drop", "anchor_hook", "tri_cluster"),
        ),
    },
    # 12. Phong Đạo — Thanh Phong (high-twist gale mandala)
    "sil_phong": {
        "macro": "concentric_mandala",
        "r1": 4.2,
        "r2": 8.4,
        "twist_deg": 26.0,
        "rotate_deg": 24.0,
        "outer_stems": [0, 0, 0, 0, 0],
        "shapes": (
            ("star_burst5", "forked_banner", "pinwheel_arm", "wing_vane"),
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "fan_tassel"),
            ("spindle_needle", "arrow_barb", "crescent_wing", "spear_fin"),
            ("wheel_spokes", "halo_arc", "orbital_arc_ccw", "kite_tail"),
            ("crown_arch", "twin_drop", "fork_splay", "tri_cluster"),
        ),
    },
}


SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    name: pattern_lib.make_pattern_generator(pdef)
    for name, pdef in PATTERN_DEFS.items()
}
