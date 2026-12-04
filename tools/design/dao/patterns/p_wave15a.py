#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 15a (4 Defense + 4 Craft Ways, Docs 223-230)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 223. Huyền Giáp Đạo — Way of Xuanwu Plate (heavy articulated plate tiers)
    "sil_vo_giap": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("shield_kite", "spire_finial", "double_diamond", "tri_cluster"),
            ("pagoda_3tier", "halo_arc", "hex_web", "nested_tri"),
            ("bridge_span", "twin_drop", "mirror_horns", "spear_fin"),
            ("cauldron_bowl", "orb_ring6", "braided_loop", "bridge_pod"),
            ("diamond_lattice", "diamond_ring", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 224. Thiên La Đạo — Way of the Sky Net (interlocking silk ward mandala)
    "sil_thien_luoi": {
        "macro": "concentric_mandala",
        "rotate_deg": 15.0,
        "shapes": (
            ("hex_web", "orb_ring6", "orbital_arc_cw", "tri_cluster"),
            ("diamond_lattice", "diamond_ring", "braided_loop", "nested_tri"),
            ("wheel_spokes", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("spiral_knot", "knot_loop", "double_diamond", "kite_tail"),
            ("lantern_cage", "lantern_drop", "pinwheel_arm", "fan_tassel"),
        ),
    },
    # 225. Bích Thủy Đạo — Way of Jade Mirror Water (soft flowing cascade)
    "sil_bich_thuy": {
        "macro": "cascade_flow",
        "rotate_deg": -8.0,
        "angles": [-118.0, 108.0, -110.0, 114.0, -156.0],
        "r2_len": 4.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "orbital_arc_ccw", "crescent_stud"),
            ("chalice_cup", "halo_arc", "crescent_wing", "crescent_stud"),
            ("prism_cut", "orb_ring5", "mirror_horns", "nested_tri"),
            ("fan_ribs", "crescent_tip", "braided_loop", "fan_tassel"),
            ("double_ring", "lantern_drop", "orbital_arc_cw", "kite_tail"),
        ),
    },
    # 226. Thần Mộc Đạo — Way of the World-Tree Bark (iron-bark trunk & boughs)
    "sil_than_moc": {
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
    # 227. Chú Kiếm Đạo — Way of Hundredfold Forging (anvil & radiating hammer spokes)
    "sil_ren": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": [4.2, 4.4, 4.5, 4.4, 4.2],
        "r2": [8.4, 8.7, 8.8, 8.7, 8.4],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("star_burst5", "spire_finial", "double_diamond", "spear_fin"),
            ("diamond_lattice", "diamond_ring", "fork_splay", "tri_cluster"),
            ("shield_kite", "arrow_barb", "mirror_horns", "nested_tri"),
            ("prism_cut", "orb_ring5", "orbital_arc_cw", "kite_tail"),
            ("trident_crown", "trident_head", "braided_loop", "fan_tassel"),
        ),
    },
    # 228. Thực Đạo — Way of Spiritual Cuisine (simmering tripod cauldron)
    "sil_bep_cook": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "braided_loop", "tri_cluster"),
            ("chalice_cup", "lantern_drop", "orbital_arc_cw", "twin_bud"),
            ("lotus_core", "lotus_bud", "double_diamond", "nested_tri"),
            ("lantern_cage", "orb_ring6", "hex_web", "bridge_pod"),
            ("spiral_knot", "knot_loop", "mirror_horns", "fan_tassel"),
        ),
    },
    # 229. Châu Phiệt Đạo — Way of Spirit Vessels (wind-sail winged crest)
    "sil_phien_thuyen": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "spear_fin"),
            ("stepped_wing", "halo_arc", "crescent_wing", "crescent_stud"),
            ("fan_ribs", "arrow_barb", "pinwheel_arm", "kite_tail"),
            ("bridge_span", "twin_drop", "mirror_horns", "bridge_pod"),
            ("trident_crown", "spire_finial", "fork_splay", "fan_tassel"),
        ),
    },
    # 230. Chỉ Giản Đạo — Way of Paper Figures (linked folded paper constellation)
    "sil_chi_paper": {
        "macro": "constellation_chain",
        "rotate_deg": 12.0,
        "shapes": (
            ("bowtie", "twin_drop", "double_diamond", "tri_cluster"),
            ("scroll_roll", "lantern_drop", "braided_loop", "nested_tri"),
            ("forked_banner", "crescent_tip", "pinwheel_arm", "kite_tail"),
            ("diamond_lattice", "orb_ring5", "orbital_arc_ccw", "crescent_stud"),
            ("fan_ribs", "halo_arc", "mirror_horns", "fan_tassel"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
