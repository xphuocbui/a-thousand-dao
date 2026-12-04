#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 8b (8 Open Ways: 8 Companion Daos)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 119. Trùng Đạo — Way of Spirit Insects (segmented chitin swarm spine)
    "sil_trung_swarm": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.5,
        "rib_len": 3.9,
        "rib_angles": [-82.0, 82.0, -72.0, 72.0, 0.0],
        "rotate_deg": -6.0,
        "shapes": (
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("prism_cut", "orb_ring6", "hex_web", "tri_cluster"),
            ("claw_hook", "hook_tip", "pinwheel_arm", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "kite_tail"),
            ("spiral_knot", "knot_loop", "braided_loop", "fan_tassel"),
        ),
    },
    # 120. Phượng Đạo — Way of the Vermilion Phoenix (outspread fire plumage crest)
    "sil_phuong": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("star_burst5", "orb_ring5", "crescent_wing", "fan_tassel"),
            ("fan_ribs", "halo_arc", "orbital_arc_cw", "crescent_stud"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "tri_cluster"),
            ("trident_crown", "crescent_tip", "fork_splay", "spear_fin"),
            ("lantern_cage", "lantern_drop", "orbital_arc_ccw", "kite_tail"),
        ),
    },
    # 121. Hạc Đạo — Way of the Immortal Crane (graceful soaring cloud cascade)
    "sil_hac": {
        "macro": "cascade_flow",
        "rotate_deg": -10.0,
        "angles": [-118.0, 106.0, -108.0, 112.0, -156.0],
        "r2_len": 4.1,
        "shapes": (
            ("fan_ribs", "crescent_tip", "crescent_wing", "fan_tassel"),
            ("prism_cut", "orb_ring6", "orbital_arc_cw", "crescent_stud"),
            ("spindle_needle", "spire_finial", "mirror_horns", "spear_fin"),
            ("scroll_roll", "twin_drop", "orbital_arc_ccw", "kite_tail"),
            ("lotus_core", "lotus_bud", "braided_loop", "tri_cluster"),
        ),
    },
    # 122. Hồ Đạo — Way of the Nine-Tailed Fox (fanned multi-tail spokes)
    "sil_ho_fox": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": [4.2, 4.4, 4.5, 4.4, 4.2],
        "r2": [8.4, 8.7, 8.9, 8.7, 8.4],
        "bends": [-8.0, -4.0, 0.0, 4.0, 8.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("fan_ribs", "crescent_tip", "pinwheel_arm", "fan_tassel"),
            ("eye", "halo_arc", "orbital_arc_cw", "crescent_stud"),
            ("double_kite", "twin_drop", "mirror_horns", "kite_tail"),
            ("lantern_cage", "lantern_drop", "braided_loop", "twin_bud"),
            ("spiral_knot", "knot_loop", "orbital_arc_ccw", "tri_cluster"),
        ),
    },
    # 123. Bạch Hổ Đạo — Way of the White Tiger (twin-fang apex predator polar)
    "sil_bach_ho": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.3,
        "r2_len": 4.0,
        "angles": [-52.0, 0.0, 52.0, 136.0, -136.0],
        "bends": [-7.0, 0.0, 7.0, -5.0, 5.0],
        "shapes": (
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("trident_crown", "trident_head", "fork_splay", "tri_cluster"),
            ("shield_kite", "arrow_barb", "mirror_horns", "nested_tri"),
            ("prism_cut", "diamond_ring", "double_diamond", "kite_tail"),
            ("star_burst5", "orb_ring5", "pinwheel_arm", "fan_tassel"),
        ),
    },
    # 124. Cộng Sinh Đạo — Way of Symbiosis (interlocking dual-spirit mandala)
    "sil_cong_sinh": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("double_ring", "orb_ring6", "braided_loop", "twin_bud"),
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "tri_cluster"),
            ("concentric", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("chalice_cup", "twin_drop", "triple_braid", "nested_tri"),
            ("spiral_knot", "knot_loop", "hex_web", "bridge_pod"),
        ),
    },
    # 125. Côn Bằng Đạo — Way of the Kun-Peng (abyssal strata rising to sky wings)
    "sil_con_bang": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("wing_vane", "crescent_tip", "crescent_wing", "fan_tassel"),
            ("bridge_span", "halo_arc", "orbital_arc_cw", "bridge_pod"),
            ("cauldron_bowl", "orb_ring6", "orbital_arc_ccw", "tri_cluster"),
            ("shield_kite", "arrow_barb", "mirror_horns", "spear_fin"),
            ("stepped_wing", "spire_finial", "fork_splay", "kite_tail"),
        ),
    },
    # 126. Huyền Thú Đạo — Way of Primordial Beasts (ancient beast totem vessel)
    "sil_huyen_thu": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("trident_crown", "trident_head", "fork_splay", "nested_tri"),
            ("claw_hook", "hook_tip", "mirror_horns", "spear_fin"),
            ("pagoda_3tier", "spire_finial", "braided_loop", "bridge_pod"),
            ("diamond_lattice", "orb_ring5", "double_diamond", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
