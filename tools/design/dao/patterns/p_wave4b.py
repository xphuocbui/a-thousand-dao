#!/usr/bin/env python3
"""Hand-authored planar pattern definitions for Wave 4b (12 Open Ways)."""
from __future__ import annotations

from typing import Any, Callable

import pattern_lib

PATTERN_DEFS: dict[str, dict[str, Any]] = {
    # 1. Phong Nguyệt Đạo — Wind, Flowers, Snow, Moon (Four Beauties winged crest)
    "sil_phong_nguyet": {
        "macro": "winged_crest",
        "rotate_deg": 12.0,
        "shapes": (
            ("fan_ribs", "crescent_tip", "orbital_arc_cw", "tri_cluster"),
            ("lotus_core", "lotus_bud", "pinwheel_arm", "fan_tassel"),
            ("prism_cut", "orb_ring5", "double_diamond", "nested_tri"),
            ("diamond_lattice", "halo_arc", "crescent_wing", "crescent_stud"),
            ("chalice_cup", "knot_loop", "orbital_arc_ccw", "tri_cluster"),
        ),
    },
    # 2. Quang Đạo — Radiance, Light Laid Bare (sunburst halo)
    "sil_quang": {
        "macro": "custom_spokes",
        "rotate_deg": 0.0,
        "angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "r1": [4.2, 4.4, 4.6, 4.4, 4.2],
        "r2": [8.3, 8.6, 9.0, 8.6, 8.3],
        "bends": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "shapes": (
            ("star_burst5", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("spindle_needle", "spire_finial", "fork_splay", "spear_fin"),
            ("double_ring", "halo_arc", "orbital_arc_ccw", "tri_cluster"),
            ("bridge_span", "twin_drop", "mirror_horns", "fan_tassel"),
        ),
    },
    # 3. Sát Đạo — Killing, the Asura Way (jagged Asura cascade)
    "sil_sat": {
        "macro": "cascade_flow",
        "rotate_deg": 8.0,
        "angles": [-118.0, 106.0, -114.0, 110.0, -162.0],
        "r2_len": 4.0,
        "shapes": (
            ("claw_hook", "arrow_barb", "anchor_hook", "spear_fin"),
            ("trident_crown", "trident_head", "fork_splay", "kite_tail"),
            ("shield_kite", "hook_tip", "mirror_horns", "tri_cluster"),
            ("cauldron_bowl", "twin_drop", "orbital_arc_cw", "fan_tassel"),
            ("spindle_needle", "crescent_tip", "pinwheel_arm", "nested_tri"),
        ),
    },
    # 4. Si Đạo — Obsession, One Thought Above All (single-minded piercing spine)
    "sil_si": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.5,
        "rib_len": 3.9,
        "rib_angles": [-82.0, 82.0, -78.0, 78.0, 0.0],
        "rotate_deg": -10.0,
        "shapes": (
            ("spindle_needle", "spire_finial", "braided_loop", "spear_fin"),
            ("spiral_knot", "knot_loop", "orbital_arc_cw", "kite_tail"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "nested_tri"),
            ("claw_hook", "hook_tip", "pinwheel_arm", "tri_cluster"),
            ("trident_crown", "trident_head", "fork_splay", "fan_tassel"),
        ),
    },
    # 5. Sinh Tử Đạo — Life and Death, Arising and Passing (dual-polar opposition)
    "sil_sinh_tu": {
        "macro": "dual_polar",
        "rotate_deg": 6.0,
        "pole_r": 4.2,
        "r2_len": 3.9,
        "angles": [-58.0, 0.0, 58.0, 136.0, -136.0],
        "bends": [-10.0, 0.0, 10.0, -8.0, 8.0],
        "shapes": (
            ("lotus_core", "lotus_bud", "orbital_arc_cw", "fan_tassel"),
            ("cauldron_bowl", "bell_clapper", "double_diamond", "tri_cluster"),
            ("bridge_span", "twin_drop", "hex_web", "bridge_pod"),
            ("lantern_cage", "orb_ring5", "braided_loop", "kite_tail"),
            ("spiral_knot", "knot_loop", "orbital_arc_ccw", "nested_tri"),
        ),
    },
    # 6. Sư Đạo — Teaching, Passing the Lamp (ancestral tripod vessel)
    "sil_su": {
        "macro": "tripod_vessel",
        "rotate_deg": 0.0,
        "shapes": (
            ("lantern_cage", "lantern_drop", "orbital_arc_ccw", "tri_cluster"),
            ("gate_torii", "scroll_roll", "braided_loop", "tri_cluster"),
            ("chalice_cup", "orb_ring5", "orbital_arc_cw", "fan_tassel"),
            ("prism_cut", "twin_drop", "double_diamond", "nested_tri"),
            ("pagoda_3tier", "spire_finial", "hex_web", "tri_cluster"),
        ),
    },
    # 7. Thâu Đạo — Theft, the Wondrous Hand (asymmetric hooked spokes)
    "sil_thau": {
        "macro": "custom_spokes",
        "rotate_deg": 20.0,
        "angles": [-148.0, -78.0, -6.0, 68.0, 140.0],
        "r1": [4.0, 4.5, 3.9, 4.6, 4.1],
        "r2": [7.9, 8.6, 7.8, 8.8, 8.1],
        "bends": [16.0, -18.0, 14.0, -16.0, 18.0],
        "ring_bridge": [(0, 1), (2, 3)],
        "shapes": (
            ("chalice_cup", "knot_loop", "pinwheel_arm", "tri_cluster"),
            ("spiral_knot", "orb_ring5", "orbital_arc_cw", "kite_tail"),
            ("claw_hook", "hook_tip", "anchor_hook", "spear_fin"),
            ("fan_ribs", "arrow_barb", "crescent_wing", "fan_tassel"),
            ("prism_cut", "crescent_tip", "braided_loop", "crescent_stud"),
        ),
    },
    # 8. Thiền Đạo — Zen, the Bright Heart (tiered Zen pagoda)
    "sil_thien": {
        "macro": "tiered_strata",
        "rotate_deg": 0.0,
        "shapes": (
            ("pagoda_3tier", "spire_finial", "hex_web", "tri_cluster"),
            ("double_ring", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
            ("prism_cut", "twin_drop", "braided_loop", "fan_tassel"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "nested_tri"),
            ("lotus_core", "lotus_bud", "orbital_arc_ccw", "tri_cluster"),
        ),
    },
    # 9. Thương Đạo — The Spear, the Army-Breaker (long spear shaft)
    "sil_thuong": {
        "macro": "spine_ribs",
        "spine_mode": "end",
        "spine_step": 3.6,
        "rib_len": 4.0,
        "rib_angles": [-95.0, 95.0, -88.0, 88.0, 0.0],
        "rotate_deg": -15.0,
        "shapes": (
            ("spindle_needle", "arrow_barb", "double_diamond", "spear_fin"),
            ("bridge_span", "spire_finial", "fork_splay", "kite_tail"),
            ("shield_kite", "forked_banner", "mirror_horns", "nested_tri"),
            ("gate_torii", "orb_ring5", "hex_web", "tri_cluster"),
            ("trident_crown", "trident_head", "orbital_arc_cw", "fan_tassel"),
        ),
    },
    # 10. Tinh Đạo — Stars, River of Stars (Dipper / constellation chain)
    "sil_tinh": {
        "macro": "constellation_chain",
        "rotate_deg": 14.0,
        "chain_steps": [(-78.0, 4.3), (-36.0, 4.2), (8.0, 4.3), (54.0, 4.2), (96.0, 4.3)],
        "angles": [-128.0, -76.0, -14.0, 46.0, 108.0],
        "r2_len": 4.0,
        "shapes": (
            ("wheel_spokes", "orb_ring6", "hex_web", "tri_cluster"),
            ("star_burst5", "orb_ring5", "orbital_arc_cw", "nested_tri"),
            ("diamond_lattice", "diamond_ring", "double_diamond", "kite_tail"),
            ("prism_cut", "halo_arc", "pinwheel_arm", "crescent_stud"),
            ("spiral_knot", "twin_drop", "orbital_arc_ccw", "spear_fin"),
        ),
    },
    # 11. Trấn Đạo — Sealing, Suppressing Heaven (inverted suppressing seal)
    "sil_tran_seal": {
        "macro": "tiered_strata",
        "rotate_deg": 180.0,
        "shapes": (
            ("gate_torii", "scroll_roll", "hex_web", "tri_cluster"),
            ("cauldron_bowl", "knot_loop", "braided_loop", "tri_cluster"),
            ("shield_kite", "spire_finial", "anchor_hook", "nested_tri"),
            ("lantern_cage", "orb_ring5", "double_diamond", "fan_tassel"),
            ("scales_beam", "diamond_ring", "orbital_arc_cw", "tri_cluster"),
        ),
    },
    # 12. Tứ Thời Đạo — Four Seasons: Spring, Summer, Autumn, Winter (wheel of the year)
    "sil_tu_thoi": {
        "macro": "concentric_mandala",
        "rotate_deg": -18.0,
        "r1": 4.3,
        "r2": 8.4,
        "twist_deg": 15.0,
        "shapes": (
            ("lotus_core", "lotus_bud", "twin_leaf", "tri_cluster"),
            ("star_burst5", "orb_ring5", "pinwheel_arm", "fan_tassel"),
            ("fan_ribs", "crescent_tip", "orbital_arc_ccw", "kite_tail"),
            ("prism_cut", "diamond_ring", "double_diamond", "nested_tri"),
            ("wheel_spokes", "knot_loop", "orbital_arc_cw", "tri_cluster"),
        ),
    },
}

SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    sil_name: pattern_lib.make_pattern_generator(pdef)
    for sil_name, pdef in PATTERN_DEFS.items()
}
