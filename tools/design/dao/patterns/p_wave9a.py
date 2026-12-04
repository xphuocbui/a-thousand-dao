#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 9a (8 Element Ways, Docs 127-134)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 127. Triều Đạo — Way of Tides (ebbing and surging tidal cascade)
    "sil_trieu": {
        "macro": "cascade_flow",
        "rotate_deg": 12.0,
        "angles": [-124.0, 110.0, -108.0, 116.0, -152.0],
        "r2_len": 4.1,
        "shapes": (
            ("chalice_cup", "crescent_tip", "orbital_arc_cw", "spear_fin"),
            ("fan_ribs", "halo_arc", "crescent_wing", "fan_tassel"),
            ("cauldron_bowl", "orb_ring6", "orbital_arc_ccw", "tri_cluster"),
            ("shield_kite", "twin_drop", "braided_loop", "crescent_stud"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "nested_tri"),
        ),
    },
    # 128. Từ Đạo — Way of Magnetism (north/south dual-polar field)
    "sil_tu_magnet": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.4,
        "r2_len": 3.9,
        "angles": [-52.0, 0.0, 52.0, 140.0, -140.0],
        "bends": [-10.0, 0.0, 10.0, -8.0, 8.0],
        "shapes": (
            ("anchor_hook", "hook_tip", "mirror_horns", "spear_fin"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "nested_tri"),
            ("shield_kite", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("bridge_span", "twin_drop", "hex_web", "bridge_pod"),
            ("claw_hook", "arrow_barb", "fork_splay", "kite_tail"),
        ),
    },
    # 129. Lưu Sa Đạo — Way of Shifting Sands (sinking hourglass strata)
    "sil_luu_sa": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("hourglass", "spire_finial", "double_diamond", "tri_cluster"),
            ("cauldron_bowl", "halo_arc", "hex_web", "nested_tri"),
            ("bridge_span", "twin_drop", "braided_loop", "bridge_pod"),
            ("shield_kite", "orb_ring5", "mirror_horns", "crescent_stud"),
            ("diamond_lattice", "diamond_ring", "orbital_arc_ccw", "fan_tassel"),
        ),
    },
    # 130. Vẫn Tinh Đạo — Way of Fallen Stars (meteor trajectory constellation)
    "sil_van_tinh": {
        "macro": "constellation_chain",
        "rotate_deg": -14.0,
        "shapes": (
            ("star_burst5", "spire_finial", "orbital_arc_cw", "spear_fin"),
            ("prism_cut", "arrow_barb", "pinwheel_arm", "kite_tail"),
            ("spindle_needle", "lantern_drop", "double_diamond", "tri_cluster"),
            ("lantern_cage", "orb_ring6", "fork_splay", "nested_tri"),
            ("diamond_lattice", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
        ),
    },
    # 131. Cầu Vồng Đạo — Way of the Sevenfold Prism (refracting rainbow mandala)
    "sil_cau_vong": {
        "macro": "concentric_mandala",
        "rotate_deg": 18.0,
        "shapes": (
            ("prism_cut", "orb_ring6", "orbital_arc_cw", "nested_tri"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "twin_bud"),
            ("wheel_spokes", "halo_arc", "orbital_arc_ccw", "crescent_stud"),
            ("star_burst5", "diamond_ring", "double_diamond", "tri_cluster"),
            ("fan_ribs", "crescent_tip", "braided_loop", "fan_tassel"),
        ),
    },
    # 132. Thanh Âm Đạo — Way of Resonance & Echo (resonant bronze chime tripod)
    "sil_thanh_am": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("cauldron_bowl", "bell_clapper", "hex_web", "tri_cluster"),
            ("shield_kite", "orb_ring6", "orbital_arc_ccw", "nested_tri"),
            ("spiral_knot", "knot_loop", "braided_loop", "crescent_stud"),
            ("lotus_core", "lotus_bud", "double_diamond", "spear_fin"),
            ("chalice_cup", "lantern_drop", "mirror_horns", "fan_tassel"),
        ),
    },
    # 133. Chấn Đạo — Way of Tectonic Shock (fault-line spine & shockwave ribs)
    "sil_chan_quake": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.7,
        "rib_len": 3.9,
        "rib_angles": [-82.0, 82.0, -74.0, 74.0, 0.0],
        "rotate_deg": 0.0,
        "shapes": (
            ("pagoda_3tier", "spire_finial", "fork_splay", "spear_fin"),
            ("shield_kite", "arrow_barb", "hex_web", "tri_cluster"),
            ("bridge_span", "twin_drop", "double_diamond", "bridge_pod"),
            ("trident_crown", "trident_head", "mirror_horns", "nested_tri"),
            ("cauldron_bowl", "orb_ring6", "braided_loop", "kite_tail"),
        ),
    },
    # 134. Vân Đạo — Way of Drifting Clouds (soaring cloud-wing crest)
    "sil_van_cloud": {
        "macro": "winged_crest",
        "rotate_deg": 0.0,
        "shapes": (
            ("stepped_wing", "crescent_tip", "crescent_wing", "fan_tassel"),
            ("fan_ribs", "halo_arc", "orbital_arc_cw", "twin_bud"),
            ("scroll_roll", "twin_drop", "pinwheel_arm", "crescent_stud"),
            ("lotus_core", "lotus_bud", "orbital_arc_ccw", "tri_cluster"),
            ("chalice_cup", "lantern_drop", "braided_loop", "kite_tail"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sid: pattern_lib.make_pattern_generator(pdef)
    for sid, pdef in PATTERN_DEFS.items()
}
