#!/usr/bin/env python3
"""Extended planar cluster shapes for The Way (Đạo) pattern library.

Complements the 22 shapes in `export_dao.SHAPES` with 60 genuinely distinct planar
cluster topologies across four categories:
  - BIG (22 shapes): 8-12 nodes, 1 'N' + 1 'E', exit_idx = tip node, BFS depth >= 4
  - OUTER (16 shapes): 4-8 nodes, 0 'N' + 1 'E', exit_idx = tip node, BFS depth >= 3
  - COMP (12 shapes): 6-9 nodes, 1 'N' + 1 'E'
  - SIDE (10 shapes): 4-7 nodes, 1 'N' + 0 'E'

All shapes have entry at (0.0, 0.0), +Y pointing outward along the local axis,
all internal node pairs >= 0.85 units, zero edge crossings, and node-to-non-incident-edge
distance >= 0.38.

Standard-library Python 3 only; compatible with `python -I`.
"""
from __future__ import annotations

import collections
import math
from typing import Iterable

ShapeDef = tuple[list[tuple[float, float]], str, list[tuple[int, int]], int]

BIG_SHAPE_NAMES: tuple[str, ...] = (
    "double_ring",
    "triple_braid",
    "chalice_cup",
    "pagoda_3tier",
    "diamond_lattice",
    "spiral_knot",
    "trident_crown",
    "lantern_cage",
    "spindle_needle",
    "crown_arch",
    "shield_kite",
    "bell_dome",
    "claw_hook",
    "fan_ribs",
    "bridge_span",
    "wheel_spokes",
    "prism_cut",
    "cauldron_bowl",
    "scales_beam",
    "gate_torii",
    "lotus_core",
    "star_burst5",
)

OUTER_SHAPE_NAMES: tuple[str, ...] = (
    "orb_ring5",
    "orb_ring6",
    "crescent_tip",
    "forked_banner",
    "arrow_barb",
    "halo_arc",
    "twin_drop",
    "diamond_ring",
    "spire_finial",
    "hook_tip",
    "lotus_bud",
    "trident_head",
    "lantern_drop",
    "knot_loop",
    "scroll_roll",
    "bell_clapper",
)

COMP_SHAPE_NAMES: tuple[str, ...] = (
    "orbital_arc_cw",
    "orbital_arc_ccw",
    "twin_leaf",
    "double_diamond",
    "crescent_wing",
    "fork_splay",
    "hex_web",
    "anchor_hook",
    "braided_loop",
    "stepped_wing",
    "mirror_horns",
    "pinwheel_arm",
)

SIDE_SHAPE_NAMES: tuple[str, ...] = (
    "tri_cluster",
    "fan_tassel",
    "bridge_pod",
    "nested_tri",
    "wing_vane",
    "kite_tail",
    "mini_pagoda",
    "crescent_stud",
    "twin_bud",
    "spear_fin",
)

EXTRA_SHAPES: dict[str, ShapeDef] = {
    # =========================================================================
    # BIG SHAPES (22) — 8-12 nodes, 1 'N' + 1 'E', BFS depth(0 -> exit_idx) >= 4
    # =========================================================================
    "double_ring": (
        [
            (0.0, 0.0),
            (-1.05, 0.75), (1.05, 0.75),
            (-1.05, 1.85), (1.05, 1.85),
            (0.0, 2.55),
            (-1.1, 3.35), (1.1, 3.35),
            (-1.1, 4.45), (1.1, 4.45),
            (0.0, 5.2),
        ],
        "sssssNssssE",
        [
            (0, 1), (0, 2), (1, 3), (2, 4), (3, 5), (4, 5),
            (5, 6), (5, 7), (6, 8), (7, 9), (8, 10), (9, 10),
        ],
        10,
    ),
    "triple_braid": (
        [
            (0.0, 0.0),
            (-1.15, 0.85), (0.0, 1.05), (1.15, 0.85),
            (-0.6, 2.0), (0.6, 2.0),
            (-1.2, 3.0), (0.0, 3.05), (1.2, 3.0),
            (-0.75, 4.1), (0.75, 4.1),
            (0.0, 5.0),
        ],
        "ssssssNssssE",
        [
            (0, 1), (0, 2), (0, 3),
            (1, 4), (2, 4), (2, 5), (3, 5),
            (4, 6), (4, 7), (5, 7), (5, 8),
            (6, 9), (7, 9), (7, 10), (8, 10),
            (9, 11), (10, 11),
        ],
        11,
    ),
    "chalice_cup": (
        [
            (0.0, 0.0),
            (0.0, 1.0),
            (-0.95, 1.9), (0.95, 1.9),
            (-1.55, 2.95), (0.0, 2.9), (1.55, 2.95),
            (-1.25, 4.05), (1.25, 4.05),
            (0.0, 4.7),
        ],
        "sssssNsssE",
        [
            (0, 1), (1, 2), (1, 3), (2, 3),
            (2, 4), (2, 5), (3, 5), (3, 6),
            (4, 7), (6, 8), (7, 9), (5, 9), (8, 9),
        ],
        9,
    ),
    "pagoda_3tier": (
        [
            (0.0, 0.0),
            (-1.4, 0.8), (1.4, 0.8),
            (-0.95, 1.8), (0.95, 1.8),
            (-1.25, 2.8), (1.25, 2.8),
            (-0.85, 3.8), (0.85, 3.8),
            (0.0, 4.85),
        ],
        "ssssNssssE",
        [
            (0, 1), (0, 2), (1, 2),
            (1, 3), (2, 4), (3, 4),
            (3, 5), (4, 6),
            (5, 7), (6, 8), (7, 8),
            (7, 9), (8, 9),
        ],
        9,
    ),
    "diamond_lattice": (
        [
            (0.0, 0.0),
            (-1.05, 0.9), (1.05, 0.9),
            (-1.75, 2.0), (0.0, 2.0), (1.75, 2.0),
            (-1.05, 3.1), (1.05, 3.1),
            (0.0, 4.15),
        ],
        "ssssNsssE",
        [
            (0, 1), (0, 2),
            (1, 3), (1, 4), (2, 4), (2, 5),
            (3, 6), (4, 6), (4, 7), (5, 7),
            (6, 8), (7, 8),
        ],
        8,
    ),
    "spiral_knot": (
        [
            (0.0, 0.0),
            (1.1, 0.55),
            (1.45, 1.65),
            (0.45, 2.4),
            (-0.95, 1.95),
            (-1.35, 3.05),
            (-0.3, 3.95),
            (1.05, 3.65),
            (0.0, 4.95),
        ],
        "ssssNsssE",
        [
            (0, 1), (1, 2), (2, 3), (3, 4),
            (4, 5), (5, 6), (6, 7), (3, 7),
            (6, 8), (7, 8),
        ],
        8,
    ),
    "trident_crown": (
        [
            (0.0, 0.0),
            (0.0, 1.0),
            (-1.3, 1.75), (1.3, 1.75),
            (-1.55, 2.95), (0.0, 2.45), (1.55, 2.95),
            (-1.15, 4.1), (0.0, 3.65), (1.15, 4.1),
            (0.0, 4.95),
        ],
        "sssssNssssE",
        [
            (0, 1), (1, 2), (1, 5), (1, 3),
            (2, 4), (3, 6),
            (4, 7), (5, 8), (6, 9),
            (7, 10), (8, 10), (9, 10),
        ],
        10,
    ),
    "lantern_cage": (
        [
            (0.0, 0.0),
            (-0.95, 0.8), (0.95, 0.8),
            (-1.6, 1.9), (-0.55, 1.95), (0.55, 1.95), (1.6, 1.9),
            (-1.1, 3.1), (1.1, 3.1),
            (0.0, 4.05),
        ],
        "ssssNssssE",
        [
            (0, 1), (0, 2),
            (1, 3), (1, 4), (2, 5), (2, 6), (4, 5),
            (3, 7), (4, 7), (5, 8), (6, 8),
            (7, 9), (8, 9),
        ],
        9,
    ),
    "spindle_needle": (
        [
            (0.0, 0.0),
            (0.0, 1.0),
            (-0.95, 1.9), (0.95, 1.9),
            (-0.95, 3.0), (0.95, 3.0),
            (0.0, 3.9),
            (0.0, 4.95),
        ],
        "sssNsssE",
        [
            (0, 1), (1, 2), (1, 3),
            (2, 4), (3, 5),
            (4, 6), (5, 6), (6, 7),
        ],
        7,
    ),
    "crown_arch": (
        [
            (0.0, 0.0),
            (-1.2, 0.65), (1.2, 0.65),
            (-1.75, 1.75), (0.0, 1.7), (1.75, 1.75),
            (-1.35, 2.95), (1.35, 2.95),
            (-0.7, 3.95), (0.7, 3.95),
            (0.0, 4.9),
        ],
        "ssssNsssssE",
        [
            (0, 1), (0, 2),
            (1, 3), (1, 4), (2, 4), (2, 5),
            (3, 6), (5, 7), (6, 8), (7, 9),
            (8, 10), (9, 10), (4, 8), (4, 9),
        ],
        10,
    ),
    "shield_kite": (
        [
            (0.0, 0.0),
            (-1.25, 0.85), (1.25, 0.85),
            (-1.55, 2.05), (0.0, 1.9), (1.55, 2.05),
            (-1.05, 3.25), (1.05, 3.25),
            (0.0, 4.35),
        ],
        "ssssNsssE",
        [
            (0, 1), (0, 2),
            (1, 3), (2, 5), (1, 4), (2, 4),
            (3, 6), (5, 7), (4, 6), (4, 7),
            (6, 8), (7, 8),
        ],
        8,
    ),
    "bell_dome": (
        [
            (0.0, 0.0),
            (-1.35, 0.7), (1.35, 0.7),
            (-1.45, 1.85), (0.0, 1.65), (1.45, 1.85),
            (-1.1, 3.0), (1.1, 3.0),
            (-0.6, 4.0), (0.6, 4.0),
            (0.0, 4.95),
        ],
        "ssssNsssssE",
        [
            (0, 1), (0, 2), (1, 4), (2, 4),
            (1, 3), (2, 5), (3, 6), (5, 7),
            (6, 8), (7, 9), (8, 9), (8, 10), (9, 10),
        ],
        10,
    ),
    "claw_hook": (
        [
            (0.0, 0.0),
            (-0.95, 0.85), (0.95, 0.85),
            (-1.65, 1.85), (1.65, 1.85),
            (-1.45, 3.05), (0.0, 2.55), (1.45, 3.05),
            (-0.85, 4.05), (0.85, 4.05),
            (0.0, 4.95),
        ],
        "ssssssNsssE",
        [
            (0, 1), (0, 2),
            (1, 3), (2, 4), (1, 6), (2, 6),
            (3, 5), (4, 7),
            (5, 8), (7, 9), (6, 8), (6, 9),
            (8, 10), (9, 10),
        ],
        10,
    ),
    "fan_ribs": (
        [
            (0.0, 0.0),
            (0.0, 1.0),
            (-1.6, 1.9), (-0.55, 2.05), (0.55, 2.05), (1.6, 1.9),
            (-1.25, 3.15), (0.0, 3.15), (1.25, 3.15),
            (0.0, 4.3),
        ],
        "sssssNsssE",
        [
            (0, 1),
            (1, 2), (1, 3), (1, 4), (1, 5),
            (2, 6), (3, 6), (3, 7), (4, 7), (4, 8), (5, 8),
            (6, 9), (7, 9), (8, 9),
        ],
        9,
    ),
    "bridge_span": (
        [
            (0.0, 0.0),
            (-1.1, 0.85), (1.1, 0.85),
            (-1.8, 1.9), (-0.65, 1.95), (0.65, 1.95), (1.8, 1.9),
            (-1.2, 3.1), (1.2, 3.1),
            (0.0, 4.05),
        ],
        "ssssNssssE",
        [
            (0, 1), (0, 2),
            (1, 3), (1, 4), (2, 5), (2, 6),
            (3, 4), (4, 5), (5, 6),
            (3, 7), (4, 7), (5, 8), (6, 8),
            (7, 9), (8, 9),
        ],
        9,
    ),
    "wheel_spokes": (
        [
            (0.0, 0.0),
            (-1.25, 0.75), (1.25, 0.75),
            (-1.7, 2.0), (0.0, 2.0), (1.7, 2.0),
            (-1.25, 3.25), (1.25, 3.25),
            (0.0, 4.1),
        ],
        "ssssNsssE",
        [
            (0, 1), (0, 2),
            (1, 3), (1, 4), (2, 4), (2, 5),
            (3, 4), (4, 5),
            (3, 6), (4, 6), (4, 7), (5, 7),
            (6, 8), (7, 8),
        ],
        8,
    ),
    "prism_cut": (
        [
            (0.0, 0.0),
            (-1.0, 0.9), (1.0, 0.9),
            (-1.55, 2.15), (0.0, 2.0), (1.55, 2.15),
            (-0.9, 3.35), (0.9, 3.35),
            (0.0, 4.4),
        ],
        "ssssNsssE",
        [
            (0, 1), (0, 2),
            (1, 2), (1, 3), (1, 4), (2, 4), (2, 5),
            (3, 6), (4, 6), (4, 7), (5, 7),
            (6, 7), (6, 8), (7, 8),
        ],
        8,
    ),
    "cauldron_bowl": (
        [
            (0.0, 0.0),
            (-1.3, 0.55), (1.3, 0.55),
            (-1.85, 1.75), (-0.65, 1.75), (0.65, 1.75), (1.85, 1.75),
            (-1.15, 2.95), (1.15, 2.95),
            (0.0, 4.0),
        ],
        "ssssNssssE",
        [
            (0, 1), (0, 2),
            (1, 3), (1, 4), (2, 5), (2, 6), (4, 5),
            (3, 7), (6, 8), (7, 8),
            (7, 9), (8, 9),
        ],
        9,
    ),
    "scales_beam": (
        [
            (0.0, 0.0),
            (0.0, 1.05),
            (-1.35, 1.65), (1.35, 1.65),
            (-1.95, 2.75), (-0.75, 2.75), (0.75, 2.75), (1.95, 2.75),
            (-1.25, 3.9), (1.25, 3.9),
            (0.0, 4.75),
        ],
        "sssssNssssE",
        [
            (0, 1), (1, 2), (1, 3),
            (2, 4), (2, 5), (3, 6), (3, 7),
            (4, 8), (5, 8), (6, 9), (7, 9),
            (8, 10), (9, 10),
        ],
        10,
    ),
    "gate_torii": (
        [
            (0.0, 0.0),
            (-1.25, 0.75), (1.25, 0.75),
            (-1.25, 1.95), (1.25, 1.95),
            (-1.75, 3.05), (-0.55, 3.05), (0.55, 3.05), (1.75, 3.05),
            (0.0, 4.1),
        ],
        "sssssNsssE",
        [
            (0, 1), (0, 2),
            (1, 3), (2, 4), (3, 4),
            (3, 5), (3, 6), (4, 7), (4, 8), (6, 7),
            (5, 9), (6, 9), (7, 9), (8, 9),
        ],
        9,
    ),
    "lotus_core": (
        [
            (0.0, 0.0),
            (-1.0, 0.75), (0.0, 0.95), (1.0, 0.75),
            (-1.6, 1.9), (-0.55, 2.05), (0.55, 2.05), (1.6, 1.9),
            (-1.05, 3.2), (1.05, 3.2),
            (0.0, 4.25),
        ],
        "sssssNssssE",
        [
            (0, 1), (0, 2), (0, 3),
            (1, 4), (2, 5), (2, 6), (3, 7),
            (4, 8), (5, 8), (6, 9), (7, 9), (5, 6),
            (8, 10), (9, 10),
        ],
        10,
    ),
    "star_burst5": (
        [
            (0.0, 0.0),
            (0.0, 1.0),
            (-1.2, 1.65), (1.2, 1.65),
            (-1.75, 2.75), (0.0, 2.65), (1.75, 2.75),
            (-0.95, 3.75), (0.95, 3.75),
            (0.0, 4.7),
        ],
        "sssssNsssE",
        [
            (0, 1), (1, 2), (1, 3), (1, 5),
            (2, 4), (3, 6),
            (4, 7), (5, 7), (5, 8), (6, 8),
            (7, 9), (8, 9),
        ],
        9,
    ),

    # =========================================================================
    # OUTER SHAPES (16) — 4-8 nodes, 0 'N' + 1 'E', BFS depth(0 -> exit_idx) >= 3
    # =========================================================================
    "orb_ring5": (
        [(0.0, 0.0), (-0.95, 0.9), (0.95, 0.9), (-0.95, 2.05), (0.95, 2.05), (0.0, 2.95)],
        "sssssE",
        [(0, 1), (0, 2), (1, 3), (2, 4), (3, 4), (3, 5), (4, 5)],
        5,
    ),
    "orb_ring6": (
        [(0.0, 0.0), (-0.95, 0.85), (0.95, 0.85), (-1.2, 1.95), (1.2, 1.95), (-0.8, 3.0), (0.8, 3.0), (0.0, 3.85)],
        "sssssssE",
        [(0, 1), (0, 2), (1, 3), (2, 4), (3, 5), (4, 6), (5, 7), (6, 7)],
        7,
    ),
    "crescent_tip": (
        [(0.0, 0.0), (0.0, 1.0), (-1.1, 1.75), (-1.25, 2.85), (0.95, 2.0), (0.0, 3.7)],
        "sssssE",
        [(0, 1), (1, 2), (2, 3), (3, 5), (1, 4), (4, 5)],
        5,
    ),
    "forked_banner": (
        [(0.0, 0.0), (0.0, 1.0), (-0.95, 1.85), (0.95, 1.85), (-0.95, 2.95), (0.95, 2.95), (0.0, 3.8)],
        "ssssssE",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 5), (4, 6), (5, 6)],
        6,
    ),
    "arrow_barb": (
        [(0.0, 0.0), (0.0, 1.0), (-1.15, 1.55), (1.15, 1.55), (0.0, 2.2), (0.0, 3.3)],
        "sssssE",
        [(0, 1), (1, 2), (1, 3), (1, 4), (2, 4), (3, 4), (4, 5)],
        5,
    ),
    "halo_arc": (
        [(0.0, 0.0), (-1.05, 0.85), (1.05, 0.85), (-1.35, 2.0), (0.0, 1.85), (1.35, 2.0), (0.0, 3.15)],
        "ssssssE",
        [(0, 1), (0, 2), (1, 3), (2, 5), (1, 4), (2, 4), (3, 6), (4, 6), (5, 6)],
        6,
    ),
    "twin_drop": (
        [(0.0, 0.0), (-0.9, 0.95), (0.9, 0.95), (0.0, 1.9), (0.0, 3.0)],
        "ssssE",
        [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4)],
        4,
    ),
    "diamond_ring": (
        [(0.0, 0.0), (-1.05, 0.95), (1.05, 0.95), (0.0, 1.95), (-0.95, 2.95), (0.95, 2.95), (0.0, 3.9)],
        "ssssssE",
        [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4), (3, 5), (4, 6), (5, 6)],
        6,
    ),
    "spire_finial": (
        [(0.0, 0.0), (0.0, 1.0), (-0.9, 1.9), (0.9, 1.9), (0.0, 2.85), (0.0, 3.95)],
        "sssssE",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 4), (4, 5)],
        5,
    ),
    "hook_tip": (
        [(0.0, 0.0), (0.95, 0.65), (1.15, 1.75), (0.2, 2.5), (-0.75, 2.15), (0.0, 3.55)],
        "sssssE",
        [(0, 1), (1, 2), (2, 3), (3, 4), (3, 5)],
        5,
    ),
    "lotus_bud": (
        [(0.0, 0.0), (-0.95, 0.9), (0.0, 1.05), (0.95, 0.9), (-0.85, 2.1), (0.85, 2.1), (0.0, 3.05)],
        "ssssssE",
        [(0, 1), (0, 2), (0, 3), (1, 4), (2, 4), (2, 5), (3, 5), (4, 6), (5, 6)],
        6,
    ),
    "trident_head": (
        [(0.0, 0.0), (0.0, 1.0), (-1.15, 1.9), (0.0, 2.05), (1.15, 1.9), (0.0, 3.15)],
        "sssssE",
        [(0, 1), (1, 2), (1, 3), (1, 4), (2, 5), (3, 5), (4, 5)],
        5,
    ),
    "lantern_drop": (
        [(0.0, 0.0), (-0.9, 0.9), (0.9, 0.9), (-1.2, 2.0), (1.2, 2.0), (0.0, 2.95), (0.0, 3.95)],
        "ssssssE",
        [(0, 1), (0, 2), (1, 3), (2, 4), (3, 5), (4, 5), (5, 6)],
        6,
    ),
    "knot_loop": (
        [(0.0, 0.0), (-0.9, 0.9), (0.9, 0.9), (0.0, 1.85), (0.0, 2.95)],
        "ssssE",
        [(0, 1), (0, 2), (1, 2), (1, 3), (2, 3), (3, 4)],
        4,
    ),
    "scroll_roll": (
        [(0.0, 0.0), (-0.95, 0.8), (-1.05, 1.9), (-0.1, 2.5), (0.9, 1.85), (0.75, 2.95), (0.0, 3.85)],
        "ssssssE",
        [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (3, 5), (5, 6)],
        6,
    ),
    "bell_clapper": (
        [(0.0, 0.0), (-1.05, 0.85), (1.05, 0.85), (-0.85, 1.95), (0.85, 1.95), (0.0, 2.85), (0.0, 3.85)],
        "ssssssE",
        [(0, 1), (0, 2), (1, 3), (2, 4), (3, 4), (3, 5), (4, 5), (5, 6)],
        6,
    ),

    # =========================================================================
    # COMP SHAPES (12) — 6-9 nodes, 1 'N' + 1 'E'
    # =========================================================================
    "orbital_arc_cw": (
        [(0.0, 0.0), (0.85, 0.7), (1.25, 1.7), (0.75, 2.75), (-0.25, 3.25), (-1.05, 2.35), (-0.55, 1.35)],
        "sssssNE",
        [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (0, 6)],
        6,
    ),
    "orbital_arc_ccw": (
        [(0.0, 0.0), (-0.85, 0.7), (-1.25, 1.7), (-0.75, 2.75), (0.25, 3.25), (1.05, 2.35), (0.55, 1.35)],
        "sssssNE",
        [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (0, 6)],
        6,
    ),
    "twin_leaf": (
        [(0.0, 0.0), (-0.95, 0.85), (0.95, 0.85), (-1.25, 1.95), (0.0, 1.8), (1.25, 1.95), (-0.75, 2.95), (0.75, 2.95)],
        "ssssssNE",
        [(0, 1), (0, 2), (1, 3), (1, 4), (2, 4), (2, 5), (3, 6), (4, 6), (4, 7), (5, 7)],
        7,
    ),
    "double_diamond": (
        [(0.0, 0.0), (-0.95, 0.85), (0.95, 0.85), (0.0, 1.75), (-0.95, 2.65), (0.95, 2.65), (0.0, 3.55)],
        "sssNssE",
        [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4), (3, 5), (4, 6), (5, 6)],
        6,
    ),
    "crescent_wing": (
        [(0.0, 0.0), (-0.95, 0.75), (0.85, 0.9), (-1.45, 1.8), (-0.45, 1.95), (0.85, 2.05), (-0.95, 2.95), (0.15, 3.15)],
        "ssssssNE",
        [(0, 1), (0, 2), (1, 3), (1, 4), (2, 5), (3, 6), (4, 6), (4, 7), (5, 7)],
        7,
    ),
    "fork_splay": (
        [(0.0, 0.0), (0.0, 1.0), (-1.05, 1.85), (1.05, 1.85), (-1.45, 2.95), (1.45, 2.95), (-0.45, 3.45), (0.45, 3.45)],
        "ssssssNE",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 5), (4, 6), (5, 7)],
        7,
    ),
    "hex_web": (
        [(0.0, 0.0), (-1.0, 0.8), (1.0, 0.8), (-1.0, 1.95), (0.0, 1.45), (1.0, 1.95), (0.0, 2.85)],
        "sssssNE",
        [(0, 1), (0, 2), (0, 4), (1, 3), (1, 4), (2, 4), (2, 5), (3, 6), (4, 6), (5, 6)],
        6,
    ),
    "anchor_hook": (
        [(0.0, 0.0), (0.0, 1.0), (-1.15, 1.65), (1.15, 1.65), (-1.2, 2.8), (0.0, 2.35), (1.2, 2.8), (0.0, 3.5)],
        "ssssssNE",
        [(0, 1), (1, 2), (1, 3), (1, 5), (2, 4), (3, 6), (5, 7)],
        7,
    ),
    "braided_loop": (
        [(0.0, 0.0), (-0.95, 0.85), (0.95, 0.85), (0.0, 1.75), (-1.05, 2.6), (1.05, 2.6), (0.0, 3.45)],
        "sssssNE",
        [(0, 1), (0, 2), (1, 3), (2, 3), (1, 4), (2, 5), (3, 4), (3, 5), (4, 6), (5, 6)],
        6,
    ),
    "stepped_wing": (
        [(0.0, 0.0), (-0.95, 0.85), (0.95, 0.85), (-1.65, 1.85), (0.0, 1.85), (1.65, 1.85), (-0.95, 2.85), (0.95, 2.85)],
        "ssssssNE",
        [(0, 1), (0, 2), (1, 3), (1, 4), (2, 4), (2, 5), (3, 6), (4, 6), (4, 7), (5, 7)],
        7,
    ),
    "mirror_horns": (
        [(0.0, 0.0), (-0.9, 0.85), (0.9, 0.85), (-1.45, 1.9), (1.45, 1.9), (-1.05, 2.95), (1.05, 2.95)],
        "sssssNE",
        [(0, 1), (0, 2), (1, 2), (1, 3), (2, 4), (3, 5), (4, 6)],
        6,
    ),
    "pinwheel_arm": (
        [(0.0, 0.0), (0.0, 1.0), (-1.05, 1.45), (1.05, 1.45), (-0.85, 2.6), (1.15, 2.55), (0.15, 3.35)],
        "sssssNE",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 5), (4, 6), (5, 6)],
        6,
    ),

    # =========================================================================
    # SIDE SHAPES (10) — 4-7 nodes, 1 'N' + 0 'E'
    # =========================================================================
    "tri_cluster": (
        [(0.0, 0.0), (-0.9, 0.9), (0.9, 0.9), (0.0, 1.85)],
        "sssN",
        [(0, 1), (0, 2), (1, 2), (1, 3), (2, 3)],
        3,
    ),
    "fan_tassel": (
        [(0.0, 0.0), (0.0, 1.0), (-1.05, 1.85), (0.0, 2.05), (1.05, 1.85)],
        "ssssN",
        [(0, 1), (1, 2), (1, 3), (1, 4)],
        3,
    ),
    "bridge_pod": (
        [(0.0, 0.0), (-0.95, 0.85), (0.95, 0.85), (-0.95, 1.95), (0.95, 1.95), (0.0, 2.8)],
        "sssssN",
        [(0, 1), (0, 2), (1, 2), (1, 3), (2, 4), (3, 5), (4, 5)],
        5,
    ),
    "nested_tri": (
        [(0.0, 0.0), (-1.1, 0.9), (1.1, 0.9), (0.0, 1.45), (0.0, 2.5)],
        "ssssN",
        [(0, 1), (0, 2), (0, 3), (1, 3), (2, 3), (1, 4), (2, 4)],
        4,
    ),
    "wing_vane": (
        [(0.0, 0.0), (-0.95, 0.85), (0.95, 0.85), (-1.3, 1.95), (0.0, 1.85), (1.3, 1.95), (0.0, 2.9)],
        "ssssssN",
        [(0, 1), (0, 2), (1, 3), (1, 4), (2, 4), (2, 5), (3, 6), (4, 6), (5, 6)],
        6,
    ),
    "kite_tail": (
        [(0.0, 0.0), (0.0, 1.0), (-0.9, 1.9), (0.9, 1.9), (0.0, 2.85)],
        "ssssN",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 4)],
        4,
    ),
    "mini_pagoda": (
        [(0.0, 0.0), (-1.05, 0.8), (1.05, 0.8), (-0.75, 1.85), (0.75, 1.85), (0.0, 2.75)],
        "sssssN",
        [(0, 1), (0, 2), (1, 2), (1, 3), (2, 4), (3, 4), (3, 5), (4, 5)],
        5,
    ),
    "crescent_stud": (
        [(0.0, 0.0), (-0.95, 0.7), (-1.1, 1.75), (-0.35, 2.65), (0.75, 2.1), (0.85, 0.95)],
        "sssssN",
        [(0, 1), (1, 2), (2, 3), (0, 5), (5, 4), (4, 3)],
        3,
    ),
    "twin_bud": (
        [(0.0, 0.0), (-0.85, 0.9), (0.85, 0.9), (-1.05, 2.0), (1.05, 2.0), (0.0, 2.75)],
        "sssssN",
        [(0, 1), (0, 2), (1, 3), (2, 4), (3, 5), (4, 5)],
        5,
    ),
    "spear_fin": (
        [(0.0, 0.0), (-0.85, 0.95), (0.85, 0.95), (0.0, 1.65), (0.0, 2.7)],
        "ssssN",
        [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4)],
        4,
    ),
}


def _seg_cross(
    p1: tuple[float, float],
    p2: tuple[float, float],
    p3: tuple[float, float],
    p4: tuple[float, float],
) -> bool:
    def d(a: tuple[float, float], b: tuple[float, float], c: tuple[float, float]) -> float:
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])

    return d(p1, p2, p3) * d(p1, p2, p4) < 0.0 and d(p3, p4, p1) * d(p3, p4, p2) < 0.0


def _pseg(p: tuple[float, float], a: tuple[float, float], b: tuple[float, float]) -> float:
    dx, dy = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dy * dy
    if l2 < 1e-12:
        return math.dist(p, a)
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
    return math.dist(p, (a[0] + t * dx, a[1] + t * dy))


def _bfs_depths(n_nodes: int, edges: Iterable[tuple[int, int]], start: int = 0) -> dict[int, int]:
    adj: dict[int, list[int]] = collections.defaultdict(list)
    for u, v in edges:
        adj[u].append(v)
        adj[v].append(u)
    dist = {start: 0}
    q = collections.deque([start])
    while q:
        u = q.popleft()
        for v in adj[u]:
            if v not in dist:
                dist[v] = dist[u] + 1
                q.append(v)
    return dist


def validate_all_shapes(
    shapes_dict: dict[str, ShapeDef],
    *,
    min_pair_dist: float = 0.85,
    min_graze: float = 0.38,
) -> list[str]:
    """Validate geometry, planarity, connectivity, and category role invariants."""
    errors: list[str] = []
    big_set = set(BIG_SHAPE_NAMES)
    outer_set = set(OUTER_SHAPE_NAMES)
    comp_set = set(COMP_SHAPE_NAMES)
    side_set = set(SIDE_SHAPE_NAMES)

    for name, (coords, roles, edges, exit_idx) in shapes_dict.items():
        n = len(coords)
        if n == 0:
            errors.append(f"{name}: empty coords")
            continue
        if coords[0] != (0.0, 0.0):
            errors.append(f"{name}: entry coords[0] must be (0.0, 0.0), got {coords[0]}")
        if len(roles) != n:
            errors.append(f"{name}: len(roles)={len(roles)} != len(coords)={n}")
        if not (0 <= exit_idx < n):
            errors.append(f"{name}: invalid exit_idx={exit_idx} for n={n}")
        for ch in roles:
            if ch not in ("s", "N", "E"):
                errors.append(f"{name}: invalid role char {ch!r}")

        # Pairwise distance >= min_pair_dist
        for i in range(n):
            for j in range(i + 1, n):
                d = math.dist(coords[i], coords[j])
                if d < min_pair_dist - 1e-6:
                    errors.append(f"{name}: pair ({i},{j}) distance {d:.3f} < {min_pair_dist}")

        # Edge validity + crossings + grazing
        seen_e: set[tuple[int, int]] = set()
        for u, v in edges:
            if u == v or not (0 <= u < n and 0 <= v < n):
                errors.append(f"{name}: invalid edge ({u},{v})")
                continue
            key = (u, v) if u < v else (v, u)
            if key in seen_e:
                errors.append(f"{name}: duplicate edge {key}")
            seen_e.add(key)

        edge_list = sorted(seen_e)
        for i in range(len(edge_list)):
            u1, v1 = edge_list[i]
            p1, p2 = coords[u1], coords[v1]
            for j in range(i + 1, len(edge_list)):
                u2, v2 = edge_list[j]
                if u1 in (u2, v2) or v1 in (u2, v2):
                    continue
                if _seg_cross(p1, p2, coords[u2], coords[v2]):
                    errors.append(f"{name}: crossing edges ({u1},{v1}) x ({u2},{v2})")
            for k in range(n):
                if k == u1 or k == v1:
                    continue
                g = _pseg(coords[k], p1, p2)
                if g < min_graze - 1e-6:
                    errors.append(f"{name}: node {k} grazes edge ({u1},{v1}) at {g:.3f} < {min_graze}")

        # Connectivity & BFS depth
        dist = _bfs_depths(n, edge_list, 0)
        if len(dist) != n:
            missing = [k for k in range(n) if k not in dist]
            errors.append(f"{name}: disconnected nodes {missing}")
        if exit_idx not in dist:
            errors.append(f"{name}: exit_idx {exit_idx} unreachable from 0")

        # Category-specific checks
        n_cnt = roles.count("N")
        e_cnt = roles.count("E")
        if name in big_set:
            if not (8 <= n <= 12):
                errors.append(f"{name}: BIG node count {n} not in [8, 12]")
            if n_cnt != 1 or e_cnt != 1:
                errors.append(f"{name}: BIG must have 1 'N' and 1 'E', got N={n_cnt}, E={e_cnt}")
            if dist.get(exit_idx, -1) < 4:
                errors.append(f"{name}: BIG BFS depth to exit_idx is {dist.get(exit_idx, -1)} < 4")
        elif name in outer_set:
            if not (4 <= n <= 8):
                errors.append(f"{name}: OUTER node count {n} not in [4, 8]")
            if n_cnt != 0 or e_cnt != 1:
                errors.append(f"{name}: OUTER must have 0 'N' and 1 'E', got N={n_cnt}, E={e_cnt}")
            if dist.get(exit_idx, -1) < 3:
                errors.append(f"{name}: OUTER BFS depth to exit_idx is {dist.get(exit_idx, -1)} < 3")
        elif name in comp_set:
            if not (6 <= n <= 9):
                errors.append(f"{name}: COMP node count {n} not in [6, 9]")
            if n_cnt != 1 or e_cnt != 1:
                errors.append(f"{name}: COMP must have 1 'N' and 1 'E', got N={n_cnt}, E={e_cnt}")
        elif name in side_set:
            if not (4 <= n <= 7):
                errors.append(f"{name}: SIDE node count {n} not in [4, 7]")
            if n_cnt != 1 or e_cnt != 0:
                errors.append(f"{name}: SIDE must have 1 'N' and 0 'E', got N={n_cnt}, E={e_cnt}")

    return errors


if __name__ == "__main__":
    errs = validate_all_shapes(EXTRA_SHAPES)
    if errs:
        for e in errs:
            print(f"SHAPE ERROR: {e}")
        raise SystemExit(1)
    print(
        f"OK: {len(EXTRA_SHAPES)} EXTRA_SHAPES validated "
        f"(BIG={len(BIG_SHAPE_NAMES)}, OUTER={len(OUTER_SHAPE_NAMES)}, "
        f"COMP={len(COMP_SHAPE_NAMES)}, SIDE={len(SIDE_SHAPE_NAMES)}), 0 errors."
    )
