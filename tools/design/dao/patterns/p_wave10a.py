#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 10a (8 Open Ways: 8 Arts, Docs 143-150)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 143. Thi Đạo — Way of Inscribed Verse (4-line stanza tiered strata)
    "sil_thi_verse": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("scroll_roll", "spire_finial", "braided_loop", "tri_cluster"),
            ("window", "halo_arc", "double_diamond", "nested_tri"),
            ("bridge_span", "twin_drop", "orbital_arc_cw", "fan_tassel"),
            ("diamond_lattice", "diamond_ring", "mirror_horns", "kite_tail"),
            ("lantern_cage", "lantern_drop", "fork_splay", "crescent_stud"),
        ),
    },
    # 144. Trà Đạo — Way of the Tea Ceremony (three-steeping tripod vessel)
    "sil_tra": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "twin_leaf", "tri_cluster"),
            ("chalice_cup", "orb_ring5", "orbital_arc_ccw", "twin_bud"),
            ("lotus_core", "lotus_bud", "braided_loop", "nested_tri"),
            ("spiral_knot", "knot_loop", "double_diamond", "fan_tassel"),
            ("lantern_cage", "lantern_drop", "mirror_horns", "crescent_stud"),
        ),
    },
    # 145. Hương Đạo — Way of Sacred Incense (rising smoke mandala)
    "sil_huong": {
        "macro": "concentric_mandala",
        "rotate_deg": 12.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "twin_bud"),
            ("concentric", "halo_arc", "pinwheel_arm", "tri_cluster"),
            ("bell_dome", "bell_clapper", "orbital_arc_ccw", "fan_tassel"),
            ("spiral_knot", "knot_loop", "braided_loop", "nested_tri"),
            ("lantern_cage", "lantern_drop", "crescent_wing", "crescent_stud"),
        ),
    },
    # 146. Bá Hí Đạo — Way of the Painted Mask (twin comedy/tragedy dual polar)
    "sil_ba_hi": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.2,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 136.0, -136.0],
        "bends": [-8.0, 0.0, 8.0, -6.0, 6.0],
        "shapes": (
            ("fan_ribs", "crescent_tip", "mirror_horns", "fan_tassel"),
            ("eye", "orb_ring6", "pinwheel_arm", "tri_cluster"),
            ("bowtie", "forked_banner", "orbital_arc_cw", "kite_tail"),
            ("crown_arch", "twin_drop", "braided_loop", "nested_tri"),
            ("star_burst5", "arrow_barb", "orbital_arc_ccw", "spear_fin"),
        ),
    },
    # 147. Sử Đạo — Way of the Living Chronicle (linked bamboo-slip constellation)
    "sil_su_chron": {
        "macro": "constellation_chain",
        "rotate_deg": 10.0,
        "shapes": (
            ("scales_beam", "spire_finial", "double_diamond", "tri_cluster"),
            ("scroll_roll", "diamond_ring", "braided_loop", "bridge_pod"),
            ("gate_torii", "halo_arc", "hex_web", "nested_tri"),
            ("pagoda_3tier", "spire_finial", "orbital_arc_cw", "kite_tail"),
            ("prism_cut", "orb_ring5", "fork_splay", "crescent_stud"),
        ),
    },
    # 148. Chiêm Bốc Đạo — Way of Hexagrams & Omens (divination winged crest)
    "sil_chiem_omen": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("star_burst5", "orb_ring6", "stepped_wing", "wing_vane"),
            ("theta", "halo_arc", "orbital_arc_cw", "tri_cluster"),
            ("hourglass", "twin_drop", "mirror_horns", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "crescent_wing", "kite_tail"),
            ("eye", "crescent_tip", "orbital_arc_ccw", "crescent_stud"),
        ),
    },
    # 149. Điêu Khắc Đạo — Way of Living Sculpture (chisel-facet cascade)
    "sil_dieu_carve": {
        "macro": "cascade_flow",
        "rotate_deg": -8.0,
        "angles": [-118.0, 106.0, -110.0, 112.0, -156.0],
        "r2_len": 4.0,
        "shapes": (
            ("prism_cut", "spire_finial", "double_diamond", "spear_fin"),
            ("shield_kite", "diamond_ring", "hex_web", "tri_cluster"),
            ("pagoda_3tier", "orb_ring6", "fork_splay", "nested_tri"),
            ("trident_crown", "trident_head", "anchor_hook", "kite_tail"),
            ("cauldron_bowl", "orb_ring5", "braided_loop", "crescent_stud"),
        ),
    },
    # 150. Chiết Đoạn Đạo — Way of Clean Severance (shearing blades custom spokes)
    "sil_chiet_cat": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-150.0, -90.0, -30.0, 30.0, 120.0],
        "r1": [4.2, 4.5, 4.2, 4.5, 4.3],
        "r2": [8.4, 8.8, 8.4, 8.8, 8.5],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("claw_hook", "hook_tip", "anchor_hook", "tri_cluster"),
            ("prism_cut", "arrow_barb", "double_diamond", "nested_tri"),
            ("fork_twin", "trident_head", "mirror_horns", "kite_tail"),
            ("diamond_lattice", "crescent_tip", "orbital_arc_cw", "crescent_stud"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
