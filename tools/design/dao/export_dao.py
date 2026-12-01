#!/usr/bin/env python3
"""Deterministic exporter for Milestone 3 The Way (Đạo) — assets/data/dao.json.

Produces one flat-indexed top-level pure-JSON file (`schema_version: 1`, `baseline: "m3-alpha-1"`)
using the exact 94-Way production schema (ADR-0016 Decision 1), scoped to the 12 Alpha flagship
Ways (`kiem` Sword pilot v2 at exact 158 nodes + 5 base elements + 6 variant/utility/capstone
archetypes, providing 6 open Ways >= `dao_open_min`).

Each Way is authored with its own distinct planar silhouette (dao.md Rule 1 — never reusing an
outline), 5 named facets from `design/dao-ways/*.md` and `tools/design/dao_do_rework/regions/dao_sword.py`,
Modifier System Formulas C exact W pricing (Locked Ruling A1: `dao_node_cost = 2`, `dao_premium = 1.0`,
`W_small = 2.4 W ± 20%`, `W_notable = 16.0 W ± 20%`, priced mean >= 1.86 W/pt), and zero crossings.

Usage:
  python -I tools/design/dao/export_dao.py          # write assets/data/dao.json and lint it
  python -I tools/design/dao/export_dao.py --check  # verify assets/data/dao.json matches deterministically + lint
"""
from __future__ import annotations

import argparse
import collections
import json
import math
import os
import sys
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_PATH = os.path.join(ROOT, "assets", "data", "dao.json")

SCHEMA_VERSION = 1
BASELINE = "m3-alpha-1"

CONSTANTS: dict[str, Any] = {
    "dao_node_cost": 2,
    "dao_premium": 1.0,
    "dao_node_count": 150,
    "dao_node_min": 110,
    "dao_node_max": 170,
    "dao_keystone_min": 2,
    "dao_keystone_max": 6,
    "dao_capstone_depth": 10,
    "dao_node_tol": 0.2,
    "dao_rate_cap_pct": 10.0,
    "dao_req_purity_min": 30,
    "dao_shared_minor_max": 4,
    "dao_art_share_max": 0.2,
    "dao_two_art_max": 2,
    "dao_glimpses_per_realm": 1,
    "dao_glimpse_realm_min": 1,
    "dao_offer_size": 3,
    "dao_open_min": 6,
    "npc_dao_chance": 0.5,
    "npc_dao_share": 0.25,
}

# ---- Modifier System Formulas A-C (mirrors tools/design/modifier_catalogue.py + content_lib.py) ----
GRADE_SMALL = 1.2
GRADE_NOTABLE = 8.0
W_SMALL_TARGET = CONSTANTS["dao_premium"] * CONSTANTS["dao_node_cost"] * GRADE_SMALL      # 2.4 W
W_NOTABLE_TARGET = CONSTANTS["dao_premium"] * CONSTANTS["dao_node_cost"] * GRADE_NOTABLE  # 16.0 W

MULT = {"universal": 1.0, "broad": 1.25, "family": 1.5, "narrow": 2.0, "pinpoint": 2.5}
ORDER = ["universal", "broad", "family", "narrow", "pinpoint"]
TIER: dict[str, str] = {}
for _t in ("physical", "force", "soul", "hit", "art", "cultivator"):
    TIER[_t] = "broad"
for _t in (
    "fire", "cold", "lightning", "light", "chaos",
    "kim", "moc", "thuy", "hoa", "tho",
    "sword", "palm", "seal", "beast", "formation", "song", "bow", "mist", "fan",
    "over_time", "curse", "ward", "artifact", "talisman", "companion",
    "basic", "quick", "slow", "cheap", "costly",
    "weapon", "ward_gear", "body_gear", "utility",
    "creature", "secluded", "travelling",
):
    TIER[_t] = "family"
for _t in ("bang", "phong", "loi", "quang", "am", "poison", "pierce", "lock", "cleanse", "escape", "body_shield", "burn", "bleed", "qi_disruption"):
    TIER[_t] = "narrow"

# stat -> (price_per_unit, grid, direction, implied_tag)
STAT_PRICES: dict[str, tuple[float, float, int, str | None]] = {
    "attack_pct": (1.0, 0.1, 1, None),
    "crit_chance_pct": (1.0, 0.1, 1, None),
    "crit_damage_pct": (0.3, 0.1, 1, None),
    "accuracy_pct": (0.5, 0.1, 1, None),
    "pierce_pct": (1.0, 0.1, 1, None),
    "resist_pen_pct": (0.1, 1.0, 1, None),
    "x_soul": (1.0, 0.1, 1, "soul"),
    "art_speed_pct": (0.6, 0.1, 1, None),
    "art_cost_pct": (0.6, 0.1, -1, None),
    "basic_speed_pct": (0.4, 0.1, 1, "basic"),
    "resist_pct": (0.04, 1.0, 1, None),
    "block_rating": (0.4, 1.0, 1, None),
    "body_shield_pct": (0.51, 0.1, 1, None),
    "defense_pct": (1.0, 0.1, 1, None),
    "ward_efficiency_pct": (1.0, 0.1, 1, None),
    "khi_huyet_pct": (0.6, 0.1, 1, None),
    "health_regen_pct": (9.9, 0.01, 1, None),
    "health_regen_inc_pct": (0.3, 0.1, 1, None),
    "healing_pct": (0.5, 0.1, 1, None),
    "healing_taken_pct": (0.5, 0.1, 1, None),
    "evade_pct": (1.5, 0.1, 1, None),
    "soul_res_pct": (0.6, 0.1, 1, None),
    "status_resist_pct": (0.4, 0.1, 1, None),
    "status_duration_pct": (0.6, 0.1, 1, "over_time"),
    "timer_resist_pct": (0.5, 0.1, 1, None),
    "linh_luc_pct": (1.0, 0.1, 1, None),
    "linh_luc_regen_pct": (22.8, 0.01, 1, None),
    "linh_luc_regen_inc_pct": (0.8, 0.1, 1, None),
    "linh_luc_on_crit_pct": (6.3, 0.01, 1, None),
    "than_thuc_pct": (1.3, 0.1, 1, None),
    "stack_effect_pct": (0.5, 0.1, 1, "kim"),
    "stack_duration_pct": (0.4, 0.1, 1, "kim"),
    "artifact_power_pct": (1.3, 0.1, 1, None),
    "artifact_attack_pct": (0.6, 0.1, 1, None),
    "artifact_defense_pct": (0.6, 0.1, 1, None),
    "formation_power_pct": (1.0, 0.1, 1, None),
    "pill_effect_pct": (1.0, 0.1, 1, None),
    "talisman_power_pct": (0.7, 0.1, 1, None),
    "companion_power_pct": (0.4, 0.1, 1, None),
    "companion_speed_pct": (0.4, 0.1, 1, "companion"),
    "escape_pct": (1.0, 0.1, 1, None),
    "travel_speed_pct": (0.3, 0.1, 1, None),
    "cultivation_speed_pct": (2.2, 0.1, 1, None),
    "lifespan_pct": (3.0, 0.1, 1, None),
    "tam_ma_resist_pct": (1.5, 0.1, 1, None),
    "dan_doc_resist_pct": (1.6, 0.1, 1, None),
    "alchemy_success": (2.7, 0.1, 1, None),
    "herb_growth_pct": (0.9, 0.1, 1, None),
    "khi_van": (5.0, 0.01, 1, None),
    "dao_tam": (3.0, 0.01, 1, None),
}


def scope_tier(stat: str, scope: list[str]) -> str:
    _, _, _, implied = STAT_PRICES[stat]
    tags = [t for t in scope if t not in ("buff", "debuff")]
    if implied:
        tags.append(implied)
    if not tags:
        return "universal"
    if len(tags) == 1:
        return TIER[tags[0]]
    a, b = sorted(tags, key=lambda t: ORDER.index(TIER[t]), reverse=True)[:2]
    step = 1 if ORDER.index(TIER[b]) >= ORDER.index("family") else 0
    return ORDER[min(ORDER.index("pinpoint"), ORDER.index(TIER[a]) + step)]


def price_mod(stat: str, scope: list[str], w_budget: float) -> dict[str, Any]:
    """Price one stat line using Modifier System Formulas C (exact grid floor + realized W)."""
    price, grid, direction, _ = STAT_PRICES[stat]
    tier = scope_tier(stat, scope)
    mult = MULT[tier]
    units = max(1, math.floor(w_budget * mult / (price * grid) + 1e-6))
    val = round(direction * units * grid, 4)
    realized_w = round(abs(val) * price / mult, 4)
    out: dict[str, Any] = {"stat": stat, "value": val, "w": realized_w}
    if scope:
        out["scope"] = list(scope)
    return out


def price_spec(spec: list[tuple[str, list[str], float]], total_w: float) -> list[dict[str, Any]]:
    total_share = sum(sh for _, _, sh in spec)
    return [price_mod(st, sc, total_w * (sh / total_share)) for st, sc, sh in spec]


# ---- Planar cluster graph builder (exact geometry, zero crossings, guaranteed BFS capstone depth) ----
def _rot(x: float, y: float, angle_deg: float) -> tuple[float, float]:
    """Rotate local (+y outward, +x right) by angle_deg clockwise from +Y."""
    r = math.radians(angle_deg)
    c, s = math.cos(r), math.sin(r)
    return (x * c + y * s, -x * s + y * c)


def _place_local(origin: tuple[float, float], angle_deg: float, x: float, y: float, scale: float = 1.0) -> tuple[float, float]:
    rx, ry = _rot(x * scale, y * scale, angle_deg)
    return (origin[0] + rx, origin[1] + ry)


# Planar cluster shapes: local coordinates with entry at (0, 0), +y pointing outward along local axis.
# Each tuple: (coords, roles_str, edges, exit_index)
#   roles: 's' = small, 'N' = stat notable, 'E' = major/minor effect notable
# All internal node pairs >= 0.85 units at scale 1.0, strictly planar, 0 crossings.
SHAPES: dict[str, tuple[list[tuple[float, float]], str, list[tuple[int, int]], int]] = {
    # Big constellations (depth from entry 0 to exit_index = 4, carrying 1 major Effect 'E' + 1 stat notable 'N')
    "concentric": (
        [(0.0, 0.0), (-1.15, 0.85), (1.15, 0.85), (-1.45, 2.05), (0.0, 1.95), (1.45, 2.05),
         (-1.05, 3.25), (1.05, 3.25), (0.0, 4.15)],
        "ssssNsssE",
        [(0, 1), (0, 2), (1, 3), (2, 5), (3, 4), (4, 5), (3, 6), (5, 7), (6, 8), (7, 8)],
        8,
    ),
    "theta": (
        [(0.0, 0.0), (-1.2, 0.9), (1.2, 0.9), (-1.5, 2.15), (0.0, 2.15), (1.5, 2.15),
         (-1.1, 3.35), (1.1, 3.35), (0.0, 4.2)],
        "ssssNsssE",
        [(0, 1), (0, 2), (1, 3), (2, 5), (3, 4), (4, 5), (3, 6), (5, 7), (6, 8), (7, 8)],
        8,
    ),
    "star": (
        [(0.0, 0.0), (-1.0, 0.85), (1.0, 0.85), (0.0, 1.85), (-1.45, 2.6), (1.45, 2.6),
         (-0.95, 3.55), (0.95, 3.55), (0.0, 4.4)],
        "sssNssssE",
        [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4), (3, 5), (4, 6), (5, 7), (6, 8), (7, 8)],
        8,
    ),
    "snowflake": (
        [(0.0, 0.0), (0.0, 1.05), (-1.25, 1.85), (1.25, 1.85), (-1.35, 3.05), (0.0, 2.55),
         (1.35, 3.05), (-0.8, 3.95), (0.8, 3.95), (0.0, 4.7)],
        "sssssNsssE",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 6), (2, 5), (3, 5), (4, 7), (6, 8), (7, 9), (8, 9)],
        9,
    ),
    "eye": (
        [(0.0, 0.0), (-1.15, 0.75), (1.15, 0.75), (-1.65, 1.95), (0.0, 1.95), (1.65, 1.95),
         (-1.15, 3.15), (1.15, 3.15), (0.0, 3.95)],
        "ssssNsssE",
        [(0, 1), (0, 2), (1, 3), (2, 5), (3, 4), (4, 5), (3, 6), (5, 7), (6, 8), (7, 8)],
        8,
    ),
    "coin": (
        [(0.0, 0.0), (-1.25, 0.65), (1.25, 0.65), (-1.25, 1.85), (0.0, 1.85), (1.25, 1.85),
         (-1.25, 3.05), (1.25, 3.05), (0.0, 3.95)],
        "ssssNsssE",
        [(0, 1), (0, 2), (1, 3), (2, 5), (3, 4), (4, 5), (3, 6), (5, 7), (6, 8), (7, 8)],
        8,
    ),
    "window": (
        [(0.0, 0.0), (-1.15, 0.95), (1.15, 0.95), (-1.15, 2.05), (0.0, 2.05), (1.15, 2.05),
         (-1.15, 3.15), (1.15, 3.15), (0.0, 4.15)],
        "ssssNsssE",
        [(0, 1), (0, 2), (1, 3), (2, 5), (3, 4), (4, 5), (3, 6), (5, 7), (6, 8), (7, 8)],
        8,
    ),
    "hourglass": (
        [(0.0, 0.0), (-1.15, 0.85), (1.15, 0.85), (0.0, 1.8), (-1.25, 2.75), (1.25, 2.75),
         (-0.95, 3.75), (0.95, 3.75), (0.0, 4.55)],
        "sssNssssE",
        [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4), (3, 5), (4, 6), (5, 7), (6, 8), (7, 8)],
        8,
    ),
    "lens": (
        [(0.0, 0.0), (-1.05, 0.9), (1.05, 0.9), (-1.55, 2.05), (0.0, 2.05), (1.55, 2.05),
         (-1.05, 3.2), (1.05, 3.2), (0.0, 4.15)],
        "ssssNsssE",
        [(0, 1), (0, 2), (1, 3), (2, 5), (3, 4), (4, 5), (3, 6), (5, 7), (6, 8), (7, 8)],
        8,
    ),
    # Outer constellations (depth from entry 0 to exit_index = 3, carrying 1 minor Effect 'E')
    "lollipop": (
        [(0.0, 0.0), (0.0, 1.05), (-1.0, 1.95), (1.0, 1.95), (0.0, 2.9)],
        "ssssE",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 4)],
        4,
    ),
    "lollipop_long": (
        [(0.0, 0.0), (0.0, 1.0), (-1.0, 1.9), (1.0, 1.9), (-0.85, 2.95), (0.85, 2.95), (0.0, 3.85)],
        "ssssssE",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 5), (4, 6), (5, 6)],
        6,
    ),
    "outer_hex": (
        [(0.0, 0.0), (-0.95, 0.9), (0.95, 0.9), (-0.95, 2.0), (0.95, 2.0), (0.0, 2.9)],
        "sssssE",
        [(0, 1), (0, 2), (1, 3), (2, 4), (3, 5), (4, 5)],
        5,
    ),
    "outer_arrow": (
        [(0.0, 0.0), (0.0, 1.0), (-1.0, 1.85), (1.0, 1.85), (0.0, 2.85)],
        "ssssE",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 4)],
        4,
    ),
    "outer_kite": (
        [(0.0, 0.0), (-0.9, 0.95), (0.9, 0.95), (0.0, 1.95)],
        "sssE",
        [(0, 1), (0, 2), (1, 3), (2, 3)],
        3,
    ),
    "outer_diamond5": (
        [(0.0, 0.0), (-1.15, 0.95), (0.0, 1.0), (1.15, 0.95), (0.0, 2.0)],
        "ssssE",
        [(0, 1), (0, 2), (0, 3), (1, 4), (2, 4), (3, 4)],
        4,
    ),
    "outer_totem": (
        [(0.0, 0.0), (-0.85, 0.9), (0.85, 0.9), (0.0, 1.8), (-0.85, 2.7), (0.85, 2.7), (0.0, 3.6)],
        "sssNssE",
        [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4), (3, 5), (4, 6), (5, 6)],
        6,
    ),
    # Companion clusters hung off J1 (carry 1 minor Effect 'E' + 1 stat notable 'N')
    "bowtie": (
        [(0.0, 0.0), (-0.9, 0.85), (0.9, 0.85), (0.0, 1.75), (-0.95, 2.65), (0.95, 2.65), (-1.75, 1.75), (1.75, 1.75)],
        "ssssssNE",
        [(0, 1), (0, 2), (1, 3), (2, 3), (1, 6), (6, 4), (3, 4), (2, 7), (7, 5), (3, 5)],
        7,
    ),
    "fork_twin": (
        [(0.0, 0.0), (0.0, 1.0), (-0.95, 1.85), (0.95, 1.85), (-1.35, 2.9), (1.35, 2.9), (-0.55, 3.7), (0.55, 3.7)],
        "ssssssNE",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 5), (4, 6), (5, 7)],
        7,
    ),
    "double_kite": (
        [(0.0, 0.0), (-0.85, 0.9), (0.85, 0.9), (0.0, 1.85), (-0.85, 2.8), (0.85, 2.8), (0.0, 3.7)],
        "sssNssE",
        [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4), (3, 5), (4, 6), (5, 6)],
        6,
    ),
    # Side stat clusters hung off J2 (carry 1 stat notable 'N')
    "hex_stat": (
        [(0.0, 0.0), (-0.9, 0.85), (0.9, 0.85), (-0.9, 1.95), (0.9, 1.95), (0.0, 2.8)],
        "sssssN",
        [(0, 1), (0, 2), (1, 3), (2, 4), (3, 5), (4, 5)],
        5,
    ),
    "kite_stat": (
        [(0.0, 0.0), (-0.85, 0.9), (0.85, 0.9), (0.0, 1.85)],
        "sssN",
        [(0, 1), (0, 2), (1, 3), (2, 3)],
        3,
    ),
    "trident_stat": (
        [(0.0, 0.0), (0.0, 1.0), (-0.95, 1.9), (0.95, 1.9), (0.0, 2.85)],
        "ssssN",
        [(0, 1), (1, 2), (1, 3), (2, 4), (3, 4)],
        4,
    ),
}


def _seg_cross(p1: tuple[float, float], p2: tuple[float, float], p3: tuple[float, float], p4: tuple[float, float]) -> bool:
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


class WayBuilder:
    """Builds one planar Way graph with strict spacing, crossing, and grazing guards."""

    def __init__(self, way_id: str, min_spacing: float = 0.72, graze: float = 0.34) -> None:
        self.way_id = way_id
        self.min_spacing = min_spacing
        self.graze = graze
        self.nodes: list[dict[str, Any]] = []
        self.edges: list[tuple[int, int]] = []
        self._edge_set: set[tuple[int, int]] = set()

    def pt(self, nid: int) -> tuple[float, float]:
        n = self.nodes[nid]
        return (n["x"], n["y"])

    def add_node(self, x: float, y: float, kind: str, facet: str, name: str, mods: list[dict[str, Any]], **extra: Any) -> int:
        nid = len(self.nodes)
        rec: dict[str, Any] = {
            "id": nid,
            "x": round(float(x), 3),
            "y": round(float(y), 3),
            "kind": kind,
            "facet": facet,
            "name": name,
            "mods": mods,
        }
        rec.update(extra)
        self.nodes.append(rec)
        return nid

    def add_edge(self, u: int, v: int) -> None:
        if u == v:
            raise ValueError(f"{self.way_id}: self-loop on {u}")
        a, b = (u, v) if u < v else (v, u)
        if (a, b) not in self._edge_set:
            self._edge_set.add((a, b))
            self.edges.append((a, b))

    def fits(self, pts: list[tuple[float, float]], segs: list[tuple[tuple[float, float], tuple[float, float]]], skip: set[int]) -> bool:
        for i in range(len(pts)):
            for j in range(i + 1, len(pts)):
                if math.dist(pts[i], pts[j]) < self.min_spacing:
                    return False
        existing_pts = [(n["x"], n["y"]) for n in self.nodes]
        for p in pts:
            for idx, ep in enumerate(existing_pts):
                if idx not in skip and math.dist(p, ep) < self.min_spacing:
                    return False
            for a, b in self.edges:
                if _pseg(p, existing_pts[a], existing_pts[b]) < self.graze:
                    return False
        for p, q in segs:
            for a, b in self.edges:
                ea, eb = existing_pts[a], existing_pts[b]
                if (a in skip and (math.dist(p, ea) < 1e-6 or math.dist(q, ea) < 1e-6)) or (
                    b in skip and (math.dist(p, eb) < 1e-6 or math.dist(q, eb) < 1e-6)
                ):
                    continue
                if _seg_cross(p, q, ea, eb):
                    return False
            for idx, ep in enumerate(existing_pts):
                if idx not in skip and _pseg(ep, p, q) < self.graze:
                    return False
        return True

    def place_cluster(
        self,
        anchor: int,
        angle_deg: float,
        shape_name: str,
        facet: str,
        small_name: str,
        small_spec: list[tuple[str, list[str], float]],
        stat_notables: list[tuple[str, list[tuple[str, list[str], float]]]],
        effect_notables: list[dict[str, Any]],
        scale: float = 1.0,
        gap: float = 1.25,
        stem: int = 0,
        turns: tuple[float, ...] = (0, 8, -8, 16, -16, 26, -26, 38, -38, 52, -52, 68, -68),
        scales: tuple[float, ...] = (1.0, 0.92, 0.85, 0.78),
    ) -> tuple[list[int], int]:
        coords, roles, shape_edges, exit_idx = SHAPES[shape_name]
        ap = self.pt(anchor)
        chosen = None
        for sc in scales:
            eff_sc = scale * sc
            for dt in turns:
                a = angle_deg + dt
                stem_pts = [_place_local(ap, a, 0.0, gap * (k + 1) / (stem + 1), 1.0) for k in range(stem)] if stem > 0 else []
                entry_origin = _place_local(ap, a, 0.0, gap + (0.95 * stem if stem > 0 else 0.0), 1.0)
                if stem > 0:
                    stem_pts = [_place_local(ap, a, 0.0, 1.1 * (k + 1), 1.0) for k in range(stem)]
                    entry_origin = _place_local(ap, a, 0.0, 1.1 * (stem + 1), 1.0)
                pts = [_place_local(entry_origin, a, x, y, eff_sc) for x, y in coords]
                all_pts = stem_pts + pts
                chain = [ap] + stem_pts + [pts[0]]
                segs = [(chain[i], chain[i + 1]) for i in range(len(chain) - 1)] + [(pts[u], pts[v]) for u, v in shape_edges]
                if self.fits(all_pts, segs, skip={anchor}):
                    chosen = (stem_pts, pts)
                    break
            if chosen is not None:
                break
        if chosen is None:
            raise RuntimeError(f"{self.way_id}: failed to place {shape_name} on facet {facet} from #{anchor} at {angle_deg:.1f} deg")
        stem_pts, pts = chosen
        ids: list[int] = []
        prev = anchor
        for sp in stem_pts:
            sid = self.add_node(sp[0], sp[1], "small", facet, small_name, price_spec(small_spec, W_SMALL_TARGET))
            self.add_edge(prev, sid)
            ids.append(sid)
            prev = sid
        s_iter = iter(stat_notables)
        e_iter = iter(effect_notables)
        local_ids: list[int] = []
        for (px, py), role in zip(pts, roles):
            if role == "s":
                nid = self.add_node(px, py, "small", facet, small_name, price_spec(small_spec, W_SMALL_TARGET))
            elif role == "N":
                nm, nspec = next(s_iter)
                nid = self.add_node(px, py, "notable", facet, nm, price_spec(nspec, W_NOTABLE_TARGET))
            elif role == "E":
                eff = next(e_iter)
                extra: dict[str, Any] = {
                    "effect": eff["effect"],
                    "effect_tier": eff["tier"],
                    "hosts": ["dao"],
                    "host_dao": list(eff["host_dao"]),
                    "rule": eff["rule"],
                }
                if len(eff["host_dao"]) > 1:
                    extra["shared_minor"] = True
                nid = self.add_node(px, py, "notable", facet, eff["name"], [], **extra)
            else:
                raise ValueError(f"Unknown role {role}")
            local_ids.append(nid)
        self.add_edge(prev, local_ids[0])
        for u, v in shape_edges:
            self.add_edge(local_ids[u], local_ids[v])
        return ids + local_ids, local_ids[exit_idx]

    def place_capstone(self, tip: int, angle_deg: float, facet: str, cap: dict[str, Any], dist: float = 1.65) -> int:
        tp = self.pt(tip)
        for dt in (0, 10, -10, 20, -20, 32, -32, 45, -45):
            pt = _place_local(tp, angle_deg + dt, 0.0, dist, 1.0)
            if self.fits([pt], [(tp, pt)], skip={tip}):
                extra: dict[str, Any] = {
                    "effect": cap["effect"],
                    "effect_tier": cap["tier"],
                    "hosts": ["dao"],
                    "host_dao": [self.way_id],
                    "rule": cap["rule"],
                    "closes": cap["closes"],
                }
                cid = self.add_node(pt[0], pt[1], "capstone", facet, cap["name"], [], **extra)
                self.add_edge(tip, cid)
                return cid
        raise RuntimeError(f"{self.way_id}: failed to place capstone {cap['effect']} from #{tip}")


# ---- Authoring helpers for compact declarative Way definitions ----
def _eff(name: str, key: str, tier: str, rule: str, host_dao: list[str] | None = None) -> dict[str, Any]:
    return {"name": name, "effect": key, "tier": tier, "rule": rule, "host_dao": host_dao}


def _cap(facet: str, name: str, key: str, tier: str, rule: str, closes: str) -> dict[str, Any]:
    return {"facet": facet, "name": name, "effect": key, "tier": tier, "rule": rule, "closes": closes}


# ---- The 12 Flagship Alpha Ways (from design/dao-ways/*.md + dao_sword.py) ----
WAY_SPECS: list[dict[str, Any]] = [
    # 1. Âm Dương Đạo (open #1) — silhouette: taiji_wheel (centered opposing S-wheel)
    {
        "id": "am_duong",
        "name": "Âm Dương Đạo",
        "title": "Lưỡng Nghi",
        "gloss": "Yin and Yang — the Two Forms",
        "summary": "Balanced Cold/Chaos and Fire/Light strikes, day-night rhythm, and paired Burn-Ice stacks.",
        "category": "heaven",
        "accent": "#B8C4D8",
        "req": {},
        "silhouette": "taiji_wheel",
        "origin": (0.0, 0.0),
        "ring_bridge": [(0, 2), (2, 1), (1, 3), (3, 4), (4, 0)],
        "j1_r": 3.4,
        "j2_r": 6.8,
        "j2_bend": [14.0, 14.0, 0.0, -14.0, -14.0],
        "road_name": "Lưỡng Nghi Lộ",
        "road_spec": [("attack_pct", ["cold"], 1.0), ("attack_pct", ["fire"], 1.0)],
        "start_name": "Kiến Lưỡng Nghi (Glimpse of Yin and Yang)",
        "theme_stats": [
            "attack_pct", "defense_pct", "health_regen_pct", "linh_luc_regen_pct",
            "resist_pct", "stack_duration_pct", "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "am", "name": "Âm", "gloss": "Yin", "angle_deg": -144.0,
                "shapes": ("lens", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Âm Khí", "small": [("attack_pct", ["cold"], 1.0), ("attack_pct", ["chaos"], 1.0)],
                "notables": [
                    ("Thái Âm Khí (Deep Yin)", [("attack_pct", ["cold"], 2.0)]),
                    ("Âm Thủy Khí (Shade Water)", [("attack_pct", ["chaos"], 2.0)]),
                    ("Gốc Đêm (Night Root)", [("resist_pct", ["cold"], 1.0), ("health_regen_pct", [], 1.0)]),
                ],
                "major": _eff("Âm Tụ (Yin Gathers)", "Yin Gathers", "major", "Each Yin hit gives 1 Yin (cap 20); at 20 your next Yang hit consumes all Yin for L5 +3 each."),
                "minors": [
                    _eff("Âm Ẩn (Yin Shelter)", "Yin Shelter", "minor", "While you hold 10+ Yin, Fire damage you take is dampened 15%."),
                    _eff("Đêm Lạnh (Cold Night)", "Cold Night", "minor", "Your Cold hits apply 1 Ice stack for 6 pulses."),
                ],
            },
            {
                "id": "duong", "name": "Dương", "gloss": "Yang", "angle_deg": 36.0,
                "shapes": ("star", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Dương Khí", "small": [("attack_pct", ["fire"], 1.0), ("attack_pct", ["light"], 1.0)],
                "notables": [
                    ("Thuần Dương (Pure Yang)", [("attack_pct", ["fire"], 2.0)]),
                    ("Dương Minh (Bright Yang)", [("attack_pct", ["light"], 2.0)]),
                    ("Gốc Ấm (Warm Root)", [("resist_pct", ["fire"], 1.0), ("health_regen_pct", [], 1.0)]),
                ],
                "major": _eff("Dương Thăng (Yang Rises)", "Yang Rises", "major", "Each Yang hit gives 1 Yang (cap 20); at 20 your next Yin hit consumes all Yang for L5 +3 each."),
                "minors": [
                    _eff("Dương Hỏa (Yang Fire)", "Yang Fire", "minor", "While you hold 10+ Yang, Cold damage you take is dampened 15%."),
                    _eff("Ngọ Khí (Noon Qi)", "Noon Qi", "minor", "Your Fire hits apply 1 extra Burn stack for 6 pulses."),
                ],
            },
            {
                "id": "thai_cuc", "name": "Thái Cực", "gloss": "Taiji", "angle_deg": -72.0,
                "shapes": ("concentric", "outer_hex", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Thái Cực Ý", "small": [("attack_pct", ["cold"], 0.5), ("attack_pct", ["fire"], 0.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Cá Xoay (Turning Fish)", [("attack_pct", ["cold"], 1.0), ("attack_pct", ["fire"], 1.0)]),
                    ("Tâm Tĩnh (Still Centre)", [("defense_pct", [], 2.0)]),
                    ("Vòng Tròn (Circle)", [("resist_pct", ["cold"], 1.0), ("resist_pct", ["fire"], 1.0)]),
                ],
                "major": _eff("Thái Cực (Taiji)", "Taiji", "major", "Your hits deal more by how balanced your Yin and Yang damage was over the last 5 s (up to L5 +40)."),
                "minors": [
                    _eff("Cá Quay Đầu (The Fish Turn)", "The Fish Turn", "minor", "Once per fight below 25% health with higher linh lực share, swap health and linh lực shares."),
                    _eff("Đối Lập Tương Trì (Opposites Hold)", "Opposites Hold", "minor", "While both Yin and Yang are 5+, your Cold and Fire resistances gain +20."),
                ],
            },
            {
                "id": "ngay_dem", "name": "Ngày Đêm", "gloss": "Day and Night", "angle_deg": 108.0,
                "shapes": ("hourglass", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Nhật Dạ Khí", "small": [("health_regen_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Ngày Dài (Long Day)", [("attack_pct", [], 2.0)]),
                    ("Đêm Dài (Long Night)", [("health_regen_pct", [], 2.0)]),
                    ("Chạng Vạng (Twilight)", [("linh_luc_regen_pct", [], 2.0)]),
                ],
                "major": _eff("Nhật Dạ Luân (Day and Night)", "Day and Night", "major", "Fight alternates 10 s Day (L5 +25) and 10 s Night (double pool regeneration)."),
                "minors": [
                    _eff("Kích Hoàng Hôn (Dusk Strike)", "Dusk Strike", "minor", "The first hit after Day ends deals L5 +30."),
                    _eff("Hơi Rạng Đông (Dawn Breath)", "Dawn Breath", "minor", "When Night ends, restore 5% of max linh lực."),
                ],
            },
            {
                "id": "giao_hoa", "name": "Giao Hòa", "gloss": "Union", "angle_deg": 180.0,
                "shapes": ("theta", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Giao Hòa Ý", "small": [("stack_effect_pct", ["hoa", "debuff"], 1.0), ("stack_effect_pct", ["bang", "debuff"], 1.0)],
                "notables": [
                    ("Băng Hỏa (Fire and Ice)", [("stack_effect_pct", ["hoa", "debuff"], 1.0), ("stack_effect_pct", ["bang", "debuff"], 1.0)]),
                    ("Hơi Nước (Steam)", [("stack_duration_pct", ["hoa", "debuff"], 2.0)]),
                    ("Khói Băng (Frost Smoke)", [("stack_duration_pct", ["bang", "debuff"], 2.0)]),
                ],
                "major": _eff("Âm Dương Giao Hòa (Union)", "Union", "major", "Each paired Burn and Ice stack adds +1% Burn damage and +1 pp Ice cost raise."),
                "minors": [
                    _eff("Cộng Hỏa (Shared Fire)", "Shared Fire", "minor", "Your Cold hits apply 1 Burn stack for 6 pulses."),
                    _eff("Cộng Băng (Shared Frost)", "Shared Frost", "minor", "Your Fire hits apply 1 Ice stack for 6 pulses."),
                ],
            },
        ],
        "capstones": [
            _cap("thai_cuc", "Lưỡng Ngư Chuyển (The Two Fish Turn)", "The Two Fish Turn", "keystone",
                 "Cold and Fire convert 30% into each other (and Chaos/Light likewise); basic attack converts half Cold, half Fire.",
                 "You cannot slot arts that deal Physical, Force or Lightning damage."),
            _cap("thai_cuc", "Âm Dương Cân Bằng (Perfect Balance)", "Perfect Balance", "keystone",
                 "Taiji's balanced damage bonus rises to L5 +70.",
                 "If either Yin or Yang share falls below 30%, your hits deal 30% less (L2 -30)."),
            _cap("ngay_dem", "Vĩnh Nhật (Eternal Day)", "Eternal Day", "keystone",
                 "Day lasts 15 s and Night lasts 5 s.",
                 "During Night your hits deal 50% less (L2 -50)."),
            _cap("giao_hoa", "Âm Dương Hợp Nhất (Yin and Yang Unite)", "Yin and Yang Unite", "keystone",
                 "Union counts pairs using the larger of your Burn and Ice piles instead of the smaller.",
                 "Your Burn and Ice batches last half as long."),
        ],
    },
    # 2. Càn Khôn Đạo (open #2) — silhouette: hex_portal (centered hexagonal portal ring rotated 18°)
    {
        "id": "can_khon",
        "name": "Càn Khôn Đạo",
        "title": "Tụ Lý Càn Khôn",
        "gloss": "Space — Heaven and Earth in a Sleeve",
        "summary": "Spatial blinks, Force rifts that crack wards, sleeve storage, earth-folding travel, and sealed duels.",
        "category": "heaven",
        "accent": "#9B8CE8",
        "req": {},
        "silhouette": "hex_portal",
        "origin": (0.0, 0.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "j1_r": 3.8,
        "j2_r": 7.2,
        "j2_bend": [0.0, 0.0, 0.0, 0.0, 0.0],
        "road_name": "Không Gian Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Kiến Càn Khôn (Glimpse of Space)",
        "theme_stats": [
            "attack_pct", "crit_chance_pct", "crit_damage_pct", "defense_pct", "escape_pct",
            "evade_pct", "pill_effect_pct", "resist_pen_pct", "status_resist_pct",
            "talisman_power_pct", "than_thuc_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "thuan_bo", "name": "Thuấn Bộ", "gloss": "Step", "angle_deg": 18.0,
                "shapes": ("lens", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thuấn Bộ Ý", "small": [("evade_pct", [], 1.0), ("escape_pct", [], 1.0)],
                "notables": [
                    ("Thuấn Di (Blink)", [("evade_pct", [], 2.0)]),
                    ("Bước Gấp (Fold Step)", [("escape_pct", [], 2.0)]),
                    ("Dư Ảnh (Afterimage)", [("crit_chance_pct", [], 1.0), ("evade_pct", [], 1.0)]),
                ],
                "major": _eff("Thuấn Bộ (Step Through Space)", "Step Through Space", "major", "When you evade, your next hit deals L5 +25 and ignores block."),
                "minors": [
                    _eff("Rút Ngắn (Folded Distance)", "Folded Distance", "minor", "The foe's first art each fight is delayed by 0.5 s."),
                    _eff("Thoát Kẹp (Slip the Grip)", "Slip the Grip", "minor", "Your escape chance is +15% while you have evaded in the last 2 s."),
                ],
            },
            {
                "id": "tu_ly", "name": "Tụ Lý", "gloss": "The Sleeve", "angle_deg": 90.0,
                "shapes": ("coin", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tụ Lý Khí", "small": [("than_thuc_pct", [], 1.0), ("talisman_power_pct", [], 1.0)],
                "notables": [
                    ("Thế Giới Túi (Pocket World)", [("than_thuc_pct", [], 2.0)]),
                    ("Giữ Tươi (Fresh Keep)", [("pill_effect_pct", [], 2.0)]),
                    ("Túi Ẩn (Hidden Pocket)", [("talisman_power_pct", [], 2.0)]),
                ],
                "major": _eff("Tụ Lý Càn Khôn (World in a Sleeve)", "World in a Sleeve", "major", "+1 free artifact-active slot and +1 stock on each slotted talisman."),
                "minors": [
                    _eff("Túi Ngừng Thời (Time-Stopped Pouch)", "Time-Stopped Pouch", "minor", "Pills and herbs you carry do not lose potency over time."),
                    _eff("Rút Nhanh (Quick Draw from the Sleeve)", "Quick Draw from the Sleeve", "minor", "Your talismans fire 0.5 s sooner."),
                ],
            },
            {
                "id": "liet_khong", "name": "Liệt Không", "gloss": "Rift", "angle_deg": 162.0,
                "shapes": ("star", "outer_arrow", "double_kite", "trident_stat"), "outer_stem": 1,
                "small_name": "Liệt Không Lực", "small": [("attack_pct", ["force"], 1.0), ("resist_pen_pct", ["force"], 1.0)],
                "notables": [
                    ("Xé Không (Tear)", [("attack_pct", ["force"], 2.0)]),
                    ("Chém Không (Space Cut)", [("resist_pen_pct", ["force"], 2.0)]),
                    ("Lưỡi Không (Void Edge)", [("attack_pct", ["force"], 1.0), ("crit_damage_pct", [], 1.0)]),
                ],
                "major": _eff("Liệt Không (Rift)", "Rift", "major", "Your Force hits apply Rift (cap 5, 3 pulses); each stack reduces enemy ward absorption by 6%."),
                "minors": [
                    _eff("Hộ Rách (Torn Ward)", "Torn Ward", "minor", "Your Force crits apply Leaking Ward."),
                    _eff("Cắt Không Gian (Space Shear)", "Space Shear", "minor", "Your Force hits ignore 10% of the target's block."),
                ],
            },
            {
                "id": "suc_dia", "name": "Súc Địa", "gloss": "Folding the Earth", "angle_deg": -126.0,
                "shapes": ("hourglass", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Súc Địa Bộ", "small": [("travel_speed_pct", [], 1.0), ("escape_pct", [], 1.0)],
                "notables": [
                    ("Thu Đất (Shrink the Land)", [("travel_speed_pct", [], 2.0)]),
                    ("Sải Dài (Long Stride)", [("travel_speed_pct", [], 1.0), ("escape_pct", [], 1.0)]),
                    ("Gấp Bản Đồ (Map Fold)", [("travel_speed_pct", [], 1.0), ("evade_pct", [], 1.0)]),
                ],
                "major": _eff("Súc Địa Thành Thốn (Fold the Earth)", "Fold the Earth", "major", "Travel takes 40% less time; once a season choose the encounter terrain."),
                "minors": [
                    _eff("Đường Tắt (Short Road)", "Short Road", "minor", "Travel encounters are 20% rarer."),
                    _eff("Gấp Về Nhà (Home Fold)", "Home Fold", "minor", "Once a season, return home instantly."),
                ],
            },
            {
                "id": "phong_toa", "name": "Phong Tỏa", "gloss": "Sealed Place", "angle_deg": -54.0,
                "shapes": ("window", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Phong Tỏa Ấn", "small": [("defense_pct", [], 1.0), ("attack_pct", ["force"], 1.0)],
                "notables": [
                    ("Không Gian Phong (Sealed Space)", [("defense_pct", [], 2.0)]),
                    ("Thế Giới Đóng (Closed World)", [("attack_pct", ["force"], 2.0)]),
                    ("Không Lối Ra (No Exit)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": _eff("Phong Tỏa Không Gian (Seal the Space)", "Seal the Space", "major", "Neither side's escape art can fire; with no escape art slotted, your hits deal L5 +15."),
                "minors": [
                    _eff("Cửa Đóng (Closed Door)", "Closed Door", "minor", "Foes cannot escape from you while below 30% health."),
                    _eff("Ép Không Gian (Pressed Space)", "Pressed Space", "minor", "In a sealed fight, every 10 s apply Pressed (-3 pp evade per stack, cap 5)."),
                ],
            },
        ],
        "capstones": [
            _cap("thuan_bo", "Thử Bỉ Đồng Tại (Here and There at Once)", "Here and There at Once", "keystone",
                 "Step Through Space triggers on every evade and on every hit you fully block.",
                 "Your max health is 20% lower."),
            _cap("tu_ly", "Tụ Lý Càn Khôn Đại Pháp (Heaven and Earth in a Sleeve)", "Heaven and Earth in a Sleeve", "enabler",
                 "Gain +2 free artifact-active slots beyond normal limits.",
                 "Your artifact thần thức burden rises by 40%."),
            _cap("liet_khong", "Không Gian Toái (Shattered Space)", "Shattered Space", "keystone",
                 "Rift stacks on a target cap at 10 instead of 5.",
                 "Your non-Force hits deal 30% less (L2 -30)."),
            _cap("phong_toa", "Biệt Giới (A World Apart)", "A World Apart", "keystone",
                 "Fights you seal cannot be interrupted by third-party events and your hits deal L2 +10.",
                 "Your max health is 15% lower."),
        ],
    },
    # 3. Hỏa Đạo (Fire >= 30) — silhouette: flame_candelabra (tall rising crown from bottom, wide upper flare)
    {
        "id": "hoa",
        "name": "Hỏa Đạo",
        "title": "Phần Thiên",
        "gloss": "Fire — Burning Heaven",
        "summary": "Unbounded Burn stacks, Lava conversion, Pill Fire alchemy, Ash bursts, and Phoenix rebirth.",
        "category": "element",
        "accent": "#F06B3E",
        "req": {"elements": {"hoa": 30}},
        "silhouette": "flame_candelabra",
        "origin": (0.0, -2.0),
        "ring_bridge": [],
        "j1_r": 4.2,
        "j2_r": 8.4,
        "j2_bend": [10.0, 5.0, 0.0, -5.0, -10.0],
        "road_name": "Hỏa Lộ",
        "road_spec": [("attack_pct", ["fire"], 2.0)],
        "start_name": "Kiến Hỏa (Glimpse of Fire)",
        "theme_stats": [
            "alchemy_success", "attack_pct", "block_rating", "crit_damage_pct", "dan_doc_resist_pct",
            "evade_pct", "healing_pct", "health_regen_pct", "khi_huyet_pct", "pill_effect_pct",
            "resist_pct", "resist_pen_pct", "stack_duration_pct", "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "pill", "name": "Đan Hỏa", "gloss": "Pill Fire", "angle_deg": -76.0,
                "shapes": ("concentric", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Lò Hỏa", "small": [("alchemy_success", [], 1.0), ("pill_effect_pct", [], 1.0)],
                "notables": [
                    ("Tay Lò (Furnace Hand)", [("alchemy_success", [], 2.0)]),
                    ("Chân Hỏa Đan (True Fire Pill)", [("pill_effect_pct", [], 2.0)]),
                    ("Chịu Nhiệt (Heat Tolerance)", [("dan_doc_resist_pct", [], 1.0), ("resist_pct", ["fire"], 1.0)]),
                ],
                "major": _eff("Nuốt Lò (Swallow the Furnace)", "Swallow the Furnace", "major", "Each pre-fight pill grants 10 Fire buff stacks for the fight (up to 3 pills)."),
                "minors": [
                    _eff("Đốt Sạch (Clean Burn)", "Clean Burn", "minor", "Pill toxicity gained from fight pills is 30% lower."),
                    _eff("Đan Sốt (Fever Pill)", "Fever Pill", "minor", "While pill toxicity is above half its limit, your Fire hits deal L5 +15."),
                ],
            },
            {
                "id": "lava", "name": "Dung Nham", "gloss": "Lava", "angle_deg": -38.0,
                "shapes": ("window", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Dung Thạch", "small": [("attack_pct", ["fire"], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Đá Chảy (Molten Rock)", [("attack_pct", ["fire"], 1.0), ("attack_pct", ["physical"], 1.0)]),
                    ("Lõi Dung Nham (Magma Core)", [("attack_pct", ["physical"], 2.0)]),
                    ("Da Bazan (Basalt Skin)", [("block_rating", [], 1.0), ("attack_pct", ["fire"], 1.0)]),
                ],
                "major": _eff("Dung Kích (Molten Strike)", "Molten Strike", "major", "Physical hits convert 40% to Fire and apply Burn scaled by target max-health share dealt."),
                "minors": [
                    _eff("Xỉ Nóng (Slag)", "Slag", "minor", "Hits against targets with 20+ Burn ignore 15 block per 10 stacks."),
                    _eff("Địa Nhiệt (Earth Heat)", "Earth Heat", "minor", "With Earth purity >= 30, each Earth buff stack also grants +0.6% Fire damage."),
                ],
            },
            {
                "id": "flame", "name": "Chân Hỏa", "gloss": "True Flame", "angle_deg": 0.0,
                "shapes": ("star", "outer_arrow", "bowtie", "trident_stat"), "outer_stem": 1,
                "small_name": "Chân Hỏa Khí", "small": [("stack_effect_pct", ["hoa", "buff"], 1.0), ("attack_pct", ["over_time"], 1.0)],
                "notables": [
                    ("Bạch Diễm (White Flame)", [("stack_effect_pct", ["hoa", "buff"], 2.0)]),
                    ("Cháy Lâu (Long Burn)", [("stack_duration_pct", ["hoa", "debuff"], 2.0)]),
                    ("Nhiệt Xuyên (Cutting Heat)", [("resist_pen_pct", ["fire"], 1.0), ("attack_pct", ["fire"], 1.0)]),
                ],
                "major": _eff("Liệu Nguyên (Wildfire)", "Wildfire", "major", "When a Burn batch expires, it reapplies once at half stacks for its original duration."),
                "minors": [
                    _eff("Bén Lửa (Catch)", "Catch", "minor", "Fire hits apply +1 Burn stack per 10 stacks already on the target (cap +5)."),
                    _eff("Mồi Lửa (Kindling)", "Kindling", "minor", "Your first Fire art each fight applies double Burn."),
                ],
            },
            {
                "id": "ash", "name": "Tro Tàn", "gloss": "Ash", "angle_deg": 38.0,
                "shapes": ("theta", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tro Hồng", "small": [("attack_pct", ["over_time"], 1.0), ("attack_pct", ["fire"], 1.0)],
                "notables": [
                    ("Tro Xám (Grey Ash)", [("attack_pct", ["over_time"], 2.0)]),
                    ("Đồng Tro (Ash Field)", [("resist_pen_pct", ["fire"], 2.0)]),
                    ("Màn Khói (Smoke Veil)", [("evade_pct", [], 1.0), ("attack_pct", ["fire"], 1.0)]),
                ],
                "major": _eff("Thu Tro (Harvest the Ash)", "Harvest the Ash", "major", "Every 8 s your next Fire hit consumes up to 40 Burn stacks for L5 +1.5 each (cap +60)."),
                "minors": [
                    _eff("Âm Ỉ (Smouldering)", "Smouldering", "minor", "Burn stacks consumed by your Effects leave 25% behind."),
                    _eff("Khói Ngạt (Choking Smoke)", "Choking Smoke", "minor", "Targets with 30+ Burn lose 1.2 pp accuracy per 10 stacks."),
                ],
            },
            {
                "id": "phoenix", "name": "Niết Bàn", "gloss": "Phoenix Rises", "angle_deg": 76.0,
                "shapes": ("lens", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Lông Phượng", "small": [("khi_huyet_pct", [], 1.0), ("attack_pct", ["hoa"], 1.0)],
                "notables": [
                    ("Lông Phượng Hoàng (Phoenix Feather)", [("khi_huyet_pct", [], 2.0)]),
                    ("Máu Ấm (Warm Blood)", [("health_regen_pct", [], 2.0)]),
                    ("Tro Hóa Lông (Ash to Feather)", [("healing_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                ],
                "major": _eff("Dục Hỏa Trùng Sinh (Rise from the Ashes)", "Rise from the Ashes", "major", "Once per fight refuse Down, heal 30% max health, and gain Fire buff stacks equal to enemy Burn (cap 50)."),
                "minors": [
                    _eff("Cháy Rực (Burn Bright)", "Burn Bright", "minor", "While below 35% health, your Fire buff stacks are 100% stronger."),
                    _eff("Than Trong Ngực (Embers in the Chest)", "Embers in the Chest", "minor", "Once per fight on falling below 50% health, gain 15 Fire buff stacks for 10 pulses."),
                ],
            },
        ],
        "capstones": [
            _cap("flame", "Lò Bất Lãnh (The Furnace Never Cools)", "The Furnace Never Cools", "keystone",
                 "Your Fire buff batches do not expire while you fired a Fire art in the last 3 s.",
                 "Your Fire arts cost 25% more linh lực."),
            _cap("ash", "Phần Thiên (Burning Heaven)", "Burning Heaven", "keystone",
                 "Pulses where Burn deals tick damage trigger your on-hit Fire Effects once per pulse per target.",
                 "Your direct Fire hits deal 30% less (L2 -30)."),
            _cap("lava", "Dung Thân (Lava Body)", "Lava Body", "enabler",
                 "Your basic attack becomes a Fire-and-Physical hit applying 3 Burn stacks for 6 pulses.",
                 "You cannot slot a Water or Ice art or a ward with a Cold payload."),
            _cap("pill", "Cửu Lô (Nine Furnaces)", "Nine Furnaces", "keystone",
                 "Up to 3 combat pills take no art slot and fire at your chosen guard.",
                 "Fight pills inflict 50% more pill toxicity."),
            _cap("phoenix", "Niết Bàn (Nirvana)", "Nirvana", "keystone",
                 "Rise from the Ashes may trigger twice per fight, the second healing 15%.",
                 "Your max health is 20% lower."),
        ],
    },
    # 4. Hồn Đạo (open #3) — silhouette: lotus_mandala (centered pentagram mandala, downward-facing apex)
    {
        "id": "hon",
        "name": "Hồn Đạo",
        "title": "Nguyên Thần",
        "gloss": "Soul — the Primordial Spirit",
        "summary": "Thần thức supremacy, soul-strike sniping, soul reflection wards, spirit servants, and puppetry.",
        "category": "soul",
        "accent": "#8CE8D6",
        "req": {},
        "silhouette": "lotus_mandala",
        "origin": (0.0, 0.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "j1_r": 3.5,
        "j2_r": 7.0,
        "j2_bend": [0.0, 0.0, 0.0, 0.0, 0.0],
        "road_name": "Thần Hồn Lộ",
        "road_spec": [("than_thuc_pct", [], 2.0)],
        "start_name": "Kiến Nguyên Thần (Glimpse of the Soul)",
        "theme_stats": [
            "artifact_attack_pct", "artifact_power_pct", "companion_power_pct", "companion_speed_pct",
            "khi_huyet_pct", "linh_luc_pct", "soul_res_pct", "tam_ma_resist_pct", "than_thuc_pct", "x_soul",
        ],
        "facets": [
            {
                "id": "than_thuc", "name": "Thần Thức", "gloss": "Divine Sense", "angle_deg": -108.0,
                "shapes": ("eye", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thần Thức Khí", "small": [("than_thuc_pct", [], 2.0)],
                "notables": [
                    ("Thần Thức Rộng (Vast Sense)", [("than_thuc_pct", [], 2.0)]),
                    ("Mắt Trong (Inner Eye)", [("than_thuc_pct", [], 1.0), ("soul_res_pct", [], 1.0)]),
                    ("Thức Hải (Sea of Mind)", [("than_thuc_pct", [], 1.0), ("linh_luc_pct", [], 1.0)]),
                ],
                "major": _eff("Thần Áp (Overwhelming Sense)", "Overwhelming Sense", "major", "While your thần thức is at least 1.5x the foe's, soul hits apply Pressed Mind (-15% art speed)."),
                "minors": [
                    _eff("Dò Xét (Read the Foe)", "Read the Foe", "minor", "Reveal the foe's slot order at fight start; your first soul art fires 0.5 s sooner."),
                    _eff("Thức Dư (Spare Sense)", "Spare Sense", "minor", "+1% x_soul per 5% unused thần thức above artifact load (cap +12%)."),
                ],
            },
            {
                "id": "hon_kich", "name": "Hồn Kích", "gloss": "Soul Strike", "angle_deg": -36.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Hồn Châm", "small": [("x_soul", [], 1.2), ("than_thuc_pct", [], 0.8)],
                "notables": [
                    ("Kim Hồn (Soul Needle)", [("x_soul", [], 2.0)]),
                    ("Thương Tâm (Mind Spear)", [("x_soul", [], 1.0), ("than_thuc_pct", [], 1.0)]),
                    ("Phá Niệm (Shatter Thought)", [("x_soul", [], 1.4), ("than_thuc_pct", [], 0.6)]),
                ],
                "major": _eff("Song Hồn Kích (Twin Soul Strike)", "Twin Soul Strike", "major", "Your soul lockout is 25% shorter; firing as lockout ends grants +10% x_soul."),
                "minors": [
                    _eff("Hồn Chấn (Soul Shock)", "Soul Shock", "minor", "Your soul hits apply 1 Slackened Soul stack."),
                    _eff("Nứt Thần (Mind Crack)", "Mind Crack", "minor", "Soul hits on targets with negative soul resistance delay their next art by 0.3 s."),
                ],
            },
            {
                "id": "hon_ho", "name": "Hồn Hộ", "gloss": "Soul Ward", "angle_deg": 36.0,
                "shapes": ("concentric", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Hồn Thuẫn", "small": [("soul_res_pct", [], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Hồn Sắt (Iron Soul)", [("soul_res_pct", [], 2.0)]),
                    ("Tâm Trong (Clear Heart)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Neo Hồn (Anchor)", [("soul_res_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                ],
                "major": _eff("Hồn Kính (Mirror Soul)", "Mirror Soul", "major", "25% of soul damage stopped by your soul resistance reflects back as Soul damage."),
                "minors": [
                    _eff("Hồn Vững (Steady Spirit)", "Steady Spirit", "minor", "Slackened Soul cannot reduce your soul resistance below 0."),
                    _eff("Hộ Thần (Ward of Mind)", "Ward of Mind", "minor", "Your soul wards cost 20% less linh lực."),
                ],
            },
            {
                "id": "linh_boc", "name": "Linh Bộc", "gloss": "Spirit Servants", "angle_deg": 108.0,
                "shapes": ("lens", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Linh Khế", "small": [("companion_power_pct", [], 1.2), ("than_thuc_pct", [], 0.8)],
                "notables": [
                    ("Linh Trói (Bound Spirit)", [("companion_power_pct", [], 2.0)]),
                    ("Linh Tốc (Swift Spirit)", [("companion_speed_pct", [], 2.0)]),
                    ("Linh Trung (Faithful Spirit)", [("companion_power_pct", [], 1.0), ("soul_res_pct", [], 1.0)]),
                ],
                "major": _eff("Linh Bộc (Spirit Servant)", "Spirit Servant", "major", "Your companion's power share scales from your thần thức ratio over the foe's."),
                "minors": [
                    _eff("Linh Nhanh (Quick Spirit)", "Quick Spirit", "minor", "Your companion attacks 10% faster."),
                    _eff("Cộng Thức (Shared Sense)", "Shared Sense", "minor", "Companion hits grant +1% thần thức for the fight (cap +10%)."),
                ],
            },
            {
                "id": "khoi_loi", "name": "Khôi Lỗi", "gloss": "Puppetry", "angle_deg": 180.0,
                "shapes": ("coin", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Khôi Tơ", "small": [("artifact_power_pct", [], 1.0), ("artifact_attack_pct", [], 1.0)],
                "notables": [
                    ("Khôi Chủ (Puppet Master)", [("artifact_power_pct", [], 2.0)]),
                    ("Lính Gỗ (Wooden Soldier)", [("artifact_attack_pct", [], 2.0)]),
                    ("Khớp Linh Hoạt (Jointed Limbs)", [("artifact_power_pct", [], 1.0), ("artifact_attack_pct", [], 1.0)]),
                ],
                "major": _eff("Khôi Lỗi Hí (Puppet Theatre)", "Puppet Theatre", "major", "Up to 2 equipped puppet artifacts attack independently on basic_cooldown x 1.5."),
                "minors": [
                    _eff("Tơ Thần (Strings of Mind)", "Strings of Mind", "minor", "Puppets deal +1% per 2% thần thức lead over the foe (cap +20%)."),
                    _eff("Phụ Tùng (Spare Parts)", "Spare Parts", "minor", "Your puppets' first hits each fight land at 1 s."),
                ],
            },
        ],
        "capstones": [
            _cap("hon_kich", "Thân Vi Khí (The Body Is a Vessel)", "The Body Is a Vessel", "keystone",
                 "Your soul arts no longer share a single lockout; each carries its own lockout.",
                 "Your max health is 30% lower and you cannot slot a ward in an art slot."),
            _cap("than_thuc", "Nguyên Thần Xuất Khiếu (Primordial Spirit)", "Primordial Spirit", "keystone",
                 "Your thần thức counts 25% higher inside the soul damage ratio.",
                 "Your non-soul hits deal 40% less (L2 -40)."),
            _cap("hon_ho", "Hồn Bất Động (Unshakable Soul)", "Unshakable Soul", "keystone",
                 "While linh lực is above 50%, your soul resistance gains +40 pp.",
                 "Your ward strength is -30%."),
            _cap("khoi_loi", "Thiên Khôi (Thousand Puppets)", "Thousand Puppets", "keystone",
                 "Puppet Theatre runs up to 4 puppets instead of 2.",
                 "Your arts cost 30% more linh lực."),
        ],
    },
    # 5. Kiếm Đạo (open #4 — Sword pilot v2, EXACT 158 nodes: 1 start, 10 road, 111 small, 15 stat notables, 15 Effect notables, 6 capstones at depth 11-12)
    {
        "id": "kiem",
        "name": "Kiếm Đạo",
        "title": "Kiếm Tâm Thông Minh",
        "gloss": "The Sword — a Sword Heart, Clear and Bright",
        "summary": "Precision blades, flying swords, cold steel, edge body, and unmoving sword intent.",
        "category": "arms",
        "accent": "#C8D6E5",
        "req": {},
        "silhouette": "upward_fan",
        "origin": (0.0, 0.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "j1_r": 3.4,
        "j2_r": 6.6,
        "j2_bend": [0.0, 0.0, 0.0, 0.0, 0.0],
        "road_name": "Kiếm Lộ",
        "road_spec": [("attack_pct", ["sword"], 2.0)],
        "start_name": "Kiến Kiếm (Glimpse of the Sword)",
        "theme_stats": [
            "accuracy_pct", "art_cost_pct", "art_speed_pct", "artifact_attack_pct", "attack_pct",
            "block_rating", "body_shield_pct", "crit_chance_pct", "crit_damage_pct", "khi_huyet_pct",
            "pierce_pct", "soul_res_pct", "tam_ma_resist_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "heart", "name": "Kiếm Tâm", "gloss": "Sword Heart", "angle_deg": -62.0,
                # smalls: concentric(7) + outer_hex(5) + bowtie(6) + hex_stat(5) = 23 smalls; depth = 12
                "shapes": ("concentric", "outer_hex", "bowtie", "hex_stat"), "outer_stem": 0,
                "small_name": "Kiếm Thức", "small": [("than_thuc_pct", [], 1.0), ("attack_pct", ["sword"], 1.0)],
                "notables": [
                    ("Kiếm Thức Thông (Sword Sense)", [("than_thuc_pct", [], 2.0)]),
                    ("Nhất Tức (One Breath)", [("art_cost_pct", ["sword"], 1.0), ("than_thuc_pct", [], 1.0)]),
                    ("Minh Tâm (Clear Mind)", [("tam_ma_resist_pct", [], 1.0), ("soul_res_pct", [], 1.0)]),
                ],
                "major": _eff("Tâm Kiếm Ý (Heart Sword Intent)", "Heart Sword Intent", "major", "While your thần thức exceeds the enemy's, sword hits ignore 25 resistance points and deal L5 +1 per 2% gap (cap +20)."),
                "minors": [
                    _eff("Bình Tức (Steady Breath)", "Steady Breath", "minor", "While your linh lực is at 50% or above, your sword arts deal L5 +12."),
                    _eff("Tĩnh Tâm (Still Mind)", "Still Mind", "minor", "When no art of yours has fired for 1 s, your next sword art costs 30% less."),
                ],
            },
            {
                "id": "cold", "name": "Hàn Phong", "gloss": "Cold Edge", "angle_deg": -31.0,
                # smalls: snowflake(8) + outer_kite(3) + bowtie(6) + hex_stat(5) = 22 smalls; depth = 12
                "shapes": ("snowflake", "outer_kite", "bowtie", "hex_stat"), "outer_stem": 0,
                "small_name": "Sương Thép", "small": [("attack_pct", ["cold"], 2.0)],
                "notables": [
                    ("Đông Kiếm (Winter Blade)", [("attack_pct", ["cold"], 1.0), ("crit_chance_pct", ["sword"], 1.0)]),
                    ("Hàn Nhận (Cold Edge)", [("attack_pct", ["cold"], 2.0)]),
                    ("Tĩnh Thủy Phong (Still Water Edge)", [("attack_pct", ["cold"], 1.0), ("art_speed_pct", ["sword"], 1.0)]),
                ],
                "major": _eff("Toái Băng (Shatter)", "Shatter", "major", "When your sword crit lands on a target bearing 10+ Ice stacks, consume them and strike again as Cold (c_trig 0.6)."),
                "minors": [
                    _eff("Hàn Thương (Frostbitten Cut)", "Frostbitten Cut", "minor", "Your Cold parts deal L5 +12 to a target bearing your Ice stacks."),
                    _eff("Hàn Kim Tức (Cold Steel Breath)", "Cold Steel Breath", "minor", "When a sword art of yours crits, apply 1 Ice stack on the target."),
                ],
            },
            {
                "id": "intent", "name": "Kiếm Ý", "gloss": "Sword Intent", "angle_deg": 0.0,
                # smalls: star(7) + outer_diamond5(4) + bowtie(6) + hex_stat(5) = 22 smalls; depth = 12
                "shapes": ("star", "outer_diamond5", "bowtie", "hex_stat"), "outer_stem": 0,
                "small_name": "Kiếm Ý Khí", "small": [("crit_chance_pct", ["sword"], 1.0), ("attack_pct", ["sword"], 1.0)],
                "notables": [
                    ("Thâm Trảm (Deep Cut)", [("crit_damage_pct", ["sword"], 2.0)]),
                    ("Tầm Phong (Seeking Point)", [("crit_chance_pct", ["sword"], 1.0), ("crit_damage_pct", ["sword"], 1.0)]),
                    ("Xuyên Cảnh (Through the Realm)", [("pierce_pct", [], 1.0), ("accuracy_pct", [], 1.0)]),
                ],
                "major": _eff("Lưu Thủy (Flowing Water)", "Flowing Water", "major", "When you crit, your other arts' timers shorten by 0.5 s."),
                "minors": [
                    _eff("Kiên Phong (Unwavering Edge)", "Unwavering Edge", "minor", "After an enemy evades your sword art, your next sword hit cannot be evaded (once per 3 s)."),
                    _eff("Kiến Khích (Seen Opening)", "Seen Opening", "minor", "Your sword hits against a target at or below 50% health deal L5 +10."),
                ],
            },
            {
                "id": "flying", "name": "Phi Kiếm", "gloss": "Flying Swords", "angle_deg": 31.0,
                # smalls: concentric(7) + outer_diamond5(4) + bowtie(6) + hex_stat(5) = 22 smalls; depth = 11
                "shapes": ("concentric", "outer_diamond5", "bowtie", "hex_stat"), "outer_stem": 0,
                "small_name": "Phi Kiếm Khí", "small": [("art_speed_pct", ["sword"], 1.0), ("attack_pct", ["sword"], 1.0)],
                "notables": [
                    ("Thiên Quang (Thousand Glints)", [("attack_pct", ["sword"], 1.0), ("art_speed_pct", ["sword"], 1.0)]),
                    ("Khoái Xuất (Quick Draw)", [("art_speed_pct", ["sword"], 2.0)]),
                    ("Kiếm Hồn Phụ Khí (Sword Bound to Blade)", [("artifact_attack_pct", [], 1.0), ("attack_pct", ["sword"], 1.0)]),
                ],
                "major": _eff("Hồi Âm (Echo)", "Echo", "major", "When one of your arts lands a hit, it has a 25% chance to strike again for free."),
                "minors": [
                    _eff("Kiếm Quần (Sword Swarm)", "Sword Swarm", "minor", "Your sword arts deal L5 +3 per sword art slotted (cap +15)."),
                    _eff("Tiên Thủ (First Move)", "First Move", "minor", "Your first art of the fight costs no linh lực."),
                ],
            },
            {
                "id": "body", "name": "Kiếm Thể", "gloss": "Edge Body", "angle_deg": 62.0,
                # smalls: theta(7) + outer_diamond5(4) + bowtie(6) + hex_stat(5) = 22 smalls; depth = 11
                "shapes": ("theta", "outer_diamond5", "bowtie", "hex_stat"), "outer_stem": 0,
                "small_name": "Kiếm Cốt", "small": [("block_rating", [], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Cương Bì (Steel Skin)", [("body_shield_pct", [], 1.0), ("block_rating", [], 1.0)]),
                    ("Thiết Trọng (Weight of Steel)", [("attack_pct", ["physical"], 2.0)]),
                    ("Ma Thạch Cốt (Whetstone Bones)", [("block_rating", [], 1.2), ("khi_huyet_pct", [], 0.8)]),
                ],
                "major": _eff("Ẩm Huyết (Blood Drinker)", "Blood Drinker", "major", "When your hit removes enemy health, you restore 6% of what it dealt."),
                "minors": [
                    _eff("Thối Phong (Whetted by Blows)", "Whetted by Blows", "minor", "Each hit your block reduces gives your sword arts L5 +1 for 5 s (cap +10)."),
                    _eff("Khai Huyết (Opening Cut)", "Opening Cut", "minor", "When a Physical hit of yours crits, it applies 1 Bleed stack."),
                ],
            },
        ],
        "capstones": [
            _cap("heart", "Tâm Bất Động (Unmoving Heart)", "Unmoving Heart", "keystone",
                 "Your sword arts may be paid in thần thức when linh lực runs short (1 thần thức per 1 linh lực).",
                 "You regenerate no linh lực during fights."),
            _cap("cold", "Đông Bất Tận (Winter Never Ends)", "Winter Never Ends", "keystone",
                 "Your Ice stacks on a target never fall off while you keep hitting it with Cold parts.",
                 "Your sword arts deal no Physical damage: all Physical is converted to Cold."),
            _cap("intent", "Báo Chiêu (Called Blow)", "Called Blow", "keystone",
                 "Your crit chance is counted on a visible meter, not rolled.",
                 "Crit chance cap lowers from 0.50 to 0.35."),
            _cap("intent", "Nhất Kiếm (One Sword)", "One Sword", "keystone",
                 "Your one slotted sword art deals much more (L5 +50) and its hits ignore 30 resistance points.",
                 "You may slot only one sword art."),
            _cap("flying", "Vạn Kiếm Quy Tông (Ten Thousand Swords)", "Ten Thousand Swords", "keystone",
                 "Every sword art firing also launches a phantom sword trigger hit (c_trig 0.35).",
                 "You may slot no art that is not a sword art."),
            _cap("body", "Thân Tức Kiếm (Body Is the Sword)", "Body Is the Sword", "keystone",
                 "Your basic attack counts as a sword art, and your block rating adds to its damage (L5 +1 per 10 rating, cap +30).",
                 "You cannot equip a weapon artifact."),
        ],
    },
    # 6. Kim Đạo (Metal >= 30) — silhouette: forge_octagon (rigid octagonal anvil spokes)
    {
        "id": "kim",
        "name": "Kim Đạo",
        "title": "Bách Luyện",
        "gloss": "Metal — Hundred Temperings",
        "summary": "Refined Physical penetration, anvil body shields, forge artifact scaling, and Metal edge stacks.",
        "category": "element",
        "accent": "#E6C97A",
        "req": {"elements": {"kim": 30}},
        "silhouette": "forge_octagon",
        "origin": (0.0, 0.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "j1_r": 3.6,
        "j2_r": 7.2,
        "j2_bend": [0.0, 0.0, 0.0, 0.0, 0.0],
        "road_name": "Kim Lộ",
        "road_spec": [("attack_pct", ["kim"], 2.0)],
        "start_name": "Kiến Kim (Glimpse of Metal)",
        "theme_stats": [
            "artifact_attack_pct", "artifact_defense_pct", "artifact_power_pct", "attack_pct",
            "block_rating", "body_shield_pct", "crit_damage_pct", "resist_pen_pct",
            "stack_duration_pct", "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "tinh_kim", "name": "Tinh Kim", "gloss": "Refined Metal", "angle_deg": 0.0,
                "shapes": ("coin", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tinh Kim Khí", "small": [("attack_pct", ["physical"], 1.0), ("resist_pen_pct", ["physical"], 1.0)],
                "notables": [
                    ("Tinh Cương (Refined Steel)", [("attack_pct", ["physical"], 2.0)]),
                    ("Phong Như Phát (Hairline Edge)", [("crit_damage_pct", ["kim"], 2.0)]),
                    ("Vô Hà (No Flaw)", [("resist_pen_pct", ["physical"], 1.0), ("attack_pct", ["physical"], 1.0)]),
                ],
                "major": _eff("Bách Luyện Tinh (Hundredfold Refined)", "Hundredfold Refined", "major", "Each Metal buff stack grants your Physical hits +1 Physical resistance penetration."),
                "minors": [
                    _eff("Khử Tạp (Purge the Dross)", "Purge the Dross", "minor", "Hits whose parts are all Physical after conversion deal L5 +12."),
                    _eff("Tái Luyện (Tempered Again)", "Tempered Again", "minor", "When a crit lands on you, gain 2 Metal buff stacks for 6 pulses."),
                ],
            },
            {
                "id": "thoi_the", "name": "Thối Thể", "gloss": "Tempered Body", "angle_deg": 55.0,
                "shapes": ("window", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thiết Cốt", "small": [("block_rating", [], 1.0), ("body_shield_pct", [], 1.0)],
                "notables": [
                    ("Thiết Bì (Iron Hide)", [("block_rating", [], 2.0)]),
                    ("Chùy Bình (Hammered Flat)", [("body_shield_pct", [], 2.0)]),
                    ("Lãnh Rèn (Cold-Forged)", [("block_rating", [], 1.2), ("attack_pct", ["physical"], 0.8)]),
                ],
                "major": _eff("Châm Thể (Anvil Body)", "Anvil Body", "major", "Each hit your block reduces grants 1 Metal buff stack for 10 pulses."),
                "minors": [
                    _eff("Thiết Sam (Iron Shirt)", "Iron Shirt", "minor", "While no ward shield is active, your body shield is 25% stronger."),
                    _eff("Chùy Hưởng (Ring of the Hammer)", "Ring of the Hammer", "minor", "When your body shield breaks, your next Physical hit deals L5 +25."),
                ],
            },
            {
                "id": "lo_ren", "name": "Lò Rèn", "gloss": "The Forge", "angle_deg": 135.0,
                "shapes": ("coin", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Lò Khí", "small": [("artifact_power_pct", [], 1.0), ("artifact_attack_pct", [], 1.0)],
                "notables": [
                    ("Bễ Lò (Bellows)", [("artifact_power_pct", [], 2.0)]),
                    ("Lọc Xỉ (Slag Out)", [("artifact_attack_pct", [], 2.0)]),
                    ("Ấn Thợ (Master's Mark)", [("artifact_power_pct", [], 1.0), ("artifact_attack_pct", [], 1.0)]),
                ],
                "major": _eff("Hoạt Lô (Living Forge)", "Living Forge", "major", "Each weapon artifact active fired grants that weapon +2% artifact attack for the fight (cap +40%)."),
                "minors": [
                    _eff("Tôi (Quench)", "Quench", "minor", "The first artifact active you fire each fight costs no linh lực."),
                    _eff("Khí Linh (Spirit in the Steel)", "Spirit in the Steel", "minor", "+1% artifact power per 5% thần thức unused by artifacts (cap +15%)."),
                ],
            },
            {
                "id": "binh_kho", "name": "Binh Khố", "gloss": "The Armoury", "angle_deg": -135.0,
                "shapes": ("window", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Binh Khố Khí", "small": [("artifact_defense_pct", [], 1.0), ("artifact_attack_pct", [], 1.0)],
                "notables": [
                    ("Hàng Bóng (Polished Rows)", [("artifact_attack_pct", [], 2.0)]),
                    ("Giá Rộng (Wide Racks)", [("artifact_defense_pct", [], 2.0)]),
                    ("Kiếm Dự (Spare Blade)", [("artifact_attack_pct", [], 1.0), ("block_rating", [], 1.0)]),
                ],
                "major": _eff("Bách Binh Ứng (Hundred Weapons Answer)", "Hundred Weapons Answer", "major", "Up to 2 artifact actives with cooldown >= 10 s gain free artifact_active slots."),
                "minors": [
                    _eff("Khinh Trang (Light Load)", "Light Load", "minor", "Your cheapest equipped artifact costs no thần thức."),
                    _eff("Binh Giá (Weapon Rack)", "Weapon Rack", "minor", "Your Physical hits deal L5 +3 per weapon artifact equipped (cap +15)."),
                ],
            },
            {
                "id": "kim_phong", "name": "Kim Phong", "gloss": "Metal Edge", "angle_deg": -55.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Kim Phong Khí", "small": [("stack_effect_pct", ["kim", "buff"], 1.0), ("attack_pct", ["kim"], 1.0)],
                "notables": [
                    ("Phong Minh (Ringing Edge)", [("stack_effect_pct", ["kim", "buff"], 2.0)]),
                    ("Lâu Tôi (Long Temper)", [("stack_duration_pct", ["kim", "buff"], 2.0)]),
                    ("Mài Bén (Whetted)", [("stack_effect_pct", ["kim", "debuff"], 1.0), ("attack_pct", ["physical"], 1.0)]),
                ],
                "major": _eff("Kim Minh (Metal Rings True)", "Metal Rings True", "major", "At 20 Metal debuff stacks on the foe, your next Physical hit consumes 10 for L5 +40."),
                "minors": [
                    _eff("Phong Phệ (Edge Bites)", "Edge Bites", "minor", "Your Physical crits apply 2 Metal debuff stacks for 4 pulses."),
                    _eff("Việt Dụng Việt Lợi (Sharpened by Use)", "Sharpened by Use", "minor", "While holding 20+ Metal buff stacks, Physical crits apply 1 Metal debuff stack for 4 pulses."),
                ],
            },
        ],
        "capstones": [
            _cap("thoi_the", "Khí Tức Thân (The Gear Is the Body)", "The Gear Is the Body", "keystone",
                 "Your artifacts' defence ratings add to block rating and armour power scales body shield.",
                 "You cannot slot a ward in a free ward slot."),
            _cap("kim_phong", "Bách Luyện Thành Cương (Hundred Temperings)", "Hundred Temperings", "keystone",
                 "Your Metal buff stacks never expire during a fight.",
                 "You can never hold more than 30 Metal buff stacks."),
            _cap("tinh_kim", "Độc Phong (Sole Edge)", "Sole Edge", "keystone",
                 "The two largest non-Soul parts of your hits convert to Physical.",
                 "You cannot apply Burn or Poison."),
            _cap("binh_kho", "Vạn Binh Thân (Living Arsenal)", "Living Arsenal", "enabler",
                 "+1 artifact equipped beyond equip.max_slots.",
                 "Your artifacts demand 30% more thần thức."),
            _cap("thoi_the", "Bất Chiết (Unbreaking)", "Unbreaking", "keystone",
                 "Your Physical mitigation floor holds +10 resistance points beyond normal cap shifts.",
                 "You take 20% more Chaos damage."),
        ],
    },
    # 7. Lôi Đạo (Thunder variant >= 30) — silhouette: lightning_cascade (top-down forked lightning bolt)
    {
        "id": "loi",
        "name": "Lôi Đạo",
        "title": "Cửu Thiên Lôi",
        "gloss": "Thunder — Thunder of the Nine Heavens",
        "summary": "Crit-storm Lightning speed, self-carried tribulation bolts, Thunder Body, and purging cleanses.",
        "category": "element",
        "accent": "#9E7BFF",
        "req": {"variants": {"loi": 30}},
        "silhouette": "lightning_cascade",
        "origin": (0.0, 14.0),
        "ring_bridge": [],
        "j1_r": 4.2,
        "j2_r": 8.4,
        "j2_bend": [-10.0, -5.0, 0.0, 5.0, 10.0],
        "road_name": "Lôi Lộ",
        "road_spec": [("attack_pct", ["lightning"], 2.0)],
        "start_name": "Kiến Lôi (Glimpse of Thunder)",
        "theme_stats": [
            "accuracy_pct", "art_speed_pct", "attack_pct", "basic_speed_pct", "crit_chance_pct",
            "crit_damage_pct", "khi_huyet_pct", "linh_luc_on_crit_pct", "resist_pct",
            "soul_res_pct", "stack_effect_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "thien_loi", "name": "Thiên Lôi", "gloss": "Heavenly Thunder", "angle_deg": 112.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thiên Lôi Khí", "small": [("resist_pct", ["lightning"], 1.0), ("attack_pct", ["lightning"], 1.0)],
                "notables": [
                    ("Cột Thu Lôi (Lightning Rod)", [("resist_pct", ["lightning"], 2.0)]),
                    ("Đạo Lôi Thứ Chín (Ninth Bolt)", [("attack_pct", ["lightning"], 2.0)]),
                    ("Sẹo Trời (Scarred by Heaven)", [("khi_huyet_pct", [], 1.0), ("resist_pct", ["lightning"], 1.0)]),
                ],
                "major": _eff("Thân Mang Kiếp (Carry the Tribulation)", "Carry the Tribulation", "major", "Every 10 s a 4% max-health Lightning bolt strikes you; your next Lightning art gains up to L5 +40 from damage taken."),
                "minors": [
                    _eff("Kiếp Ấn (Tribulation Scar)", "Tribulation Scar", "minor", "+1% Lightning damage per heavenly tribulation survived this life (cap +10%)."),
                    _eff("Tiếp Địa Lôi (Ground the Bolt)", "Ground the Bolt", "minor", "Lightning damage hitting you grants 2 Thunder buff stacks for 6 pulses."),
                ],
            },
            {
                "id": "thiem_dien", "name": "Thiểm Điện", "gloss": "Lightning", "angle_deg": 146.0,
                "shapes": ("lens", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thiểm Quang", "small": [("crit_chance_pct", ["lightning"], 1.0), ("art_speed_pct", ["lightning"], 1.0)],
                "notables": [
                    ("Chớp Nhánh (Forked Light)", [("crit_chance_pct", ["lightning"], 2.0)]),
                    ("Lóe Sáng (Flash)", [("art_speed_pct", ["lightning"], 2.0)]),
                    ("Hồ Quang (Arc)", [("crit_chance_pct", [], 1.0), ("linh_luc_on_crit_pct", [], 1.0)]),
                ],
                "major": _eff("Liên Hoàn Lôi (Chain Lightning)", "Chain Lightning", "major", "When your Lightning art crits, its next firing comes 25% of its cooldown sooner."),
                "minors": [
                    _eff("Lôi Trì (Storm Battery)", "Storm Battery", "minor", "While holding 10+ Thunder buff stacks, each crit restores 0.6% max linh lực."),
                    _eff("Quá Tải (Overcharge)", "Overcharge", "minor", "Each 1 pp crit chance above the cap gives L5 +1 to Lightning hits (cap +20)."),
                ],
            },
            {
                "id": "loi_the", "name": "Lôi Thể", "gloss": "Thunder Body", "angle_deg": 180.0,
                "shapes": ("theta", "outer_arrow", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Lôi Cốt", "small": [("stack_effect_pct", ["loi", "buff"], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Huyết Điện (Charged Blood)", [("stack_effect_pct", ["loi", "buff"], 2.0)]),
                    ("Dây Sống (Live Wire)", [("accuracy_pct", [], 1.0), ("basic_speed_pct", [], 1.0)]),
                    ("Da Lửa Điện (Spark Skin)", [("resist_pct", ["lightning"], 2.0)]),
                ],
                "major": _eff("Lôi Thể (Thunder Body)", "Thunder Body", "major", "Your basic attack converts 50% to Lightning, gains lightning tag, and grants 3 Thunder buffs on crit."),
                "minors": [
                    _eff("Giật (Jolt)", "Jolt", "minor", "When you are crit, apply 3 Thunder debuff stacks to the attacker for 6 pulses."),
                    _eff("Co Giật (Twitch)", "Twitch", "minor", "While holding 20+ Thunder buff stacks, your basic attack cooldown is 10% shorter."),
                ],
            },
            {
                "id": "phong_bao", "name": "Phong Bạo", "gloss": "Storm", "angle_deg": 214.0,
                "shapes": ("snowflake", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Lôi Phong", "small": [("art_speed_pct", [], 1.0), ("attack_pct", ["lightning"], 1.0)],
                "notables": [
                    ("Mắt Bão (Eye of the Storm)", [("art_speed_pct", [], 2.0)]),
                    ("Mây Giông (Thunderhead)", [("stack_effect_pct", ["loi", "debuff"], 2.0)]),
                    ("Tuyến Giông (Squall Line)", [("attack_pct", ["lightning"], 1.0), ("art_speed_pct", [], 1.0)]),
                ],
                "major": _eff("Bão Tố (The Storm Breaks)", "The Storm Breaks", "major", "While holding 10+ Thunder and 10+ Wind buff stacks, every hit applies 1 Thunder and 1 Wind debuff."),
                "minors": [
                    _eff("Gió Trước Mưa (Wind Before Rain)", "Wind Before Rain", "minor", "Your Wind buff stacks also grant +0.2 pp crit chance to Lightning arts."),
                    _eff("Sấm Rền (Rolling Thunder)", "Rolling Thunder", "minor", "Each Lightning art fired in the last 3 s gives L5 +4 to your next one (cap +16)."),
                ],
            },
            {
                "id": "tinh_hoa", "name": "Tịnh Hóa", "gloss": "Purging", "angle_deg": 248.0,
                "shapes": ("eye", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tịnh Lôi", "small": [("status_resist_pct", [], 1.0), ("attack_pct", ["lightning"], 1.0)],
                "notables": [
                    ("Kích Sạch (Clean Strike)", [("status_resist_pct", [], 2.0)]),
                    ("Lôi Trừ Tà (Exorcist's Bolt)", [("crit_damage_pct", [], 2.0)]),
                    ("Thần Kinh Sáng (Bright Nerve)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": _eff("Thiên Tịnh (Heaven Purges)", "Heaven Purges", "major", "Each pulse remove 1 debuff or curse; each removal gives your next Lightning hit L5 +6 (cap +30)."),
                "minors": [
                    _eff("Trảm Tà (Smite the Unclean)", "Smite the Unclean", "minor", "Lightning hits deal L5 +15 against Chaos-afflicted or demonic foes."),
                    _eff("Trời Quang (Clear Sky)", "Clear Sky", "minor", "The first curse placed on you each fight is refused."),
                ],
            },
        ],
        "capstones": [
            _cap("thien_loi", "Tự Độ Kiếp (Carry Your Own Tribulation)", "Carry Your Own Tribulation", "keystone",
                 "Carry the Tribulation strikes every 5 s for 6% max health.",
                 "You cannot gain Lightning resistance from wards."),
            _cap("thiem_dien", "Cửu Thiên (Nine Heavens)", "Nine Heavens", "keystone",
                 "Crit chance above the cap converts to crit damage at 1 pp -> +3 pp.",
                 "Your non-crit hits deal 20% less (L2 -20)."),
            _cap("loi_the", "Lôi Thần Thể (Thunder God's Body)", "Thunder God's Body", "enabler",
                 "Your basic attack gains basic_speed_pct equal to your lightning art_speed_pct.",
                 "You can slot at most 2 arts."),
            _cap("tinh_hoa", "Thiên Phán (Heaven's Verdict)", "Heaven's Verdict", "keystone",
                 "Heaven Purges removes 3 stacks per pulse and returns 1% target max health as Lightning per removal.",
                 "You cannot apply any curse."),
        ],
    },
    # 8. Mộc Đạo (Wood >= 30) — silhouette: canopy_roots (bipolar tree: 3 canopy branches up, 2 deep roots down)
    {
        "id": "moc",
        "name": "Mộc Đạo",
        "title": "Khô Vinh",
        "gloss": "Wood — Wither and Bloom",
        "summary": "Growing regeneration and Poison stacks, thorny retaliation, forest companions, and Blossom bursts.",
        "category": "element",
        "accent": "#66C782",
        "req": {"elements": {"moc": 30}},
        "silhouette": "canopy_roots",
        "origin": (0.0, 0.0),
        "ring_bridge": [(0, 1), (1, 2), (3, 4)],
        "j1_r": 3.6,
        "j2_r": 7.0,
        "j2_bend": [-8.0, 0.0, 8.0, 10.0, -10.0],
        "road_name": "Mộc Lộ",
        "road_spec": [("stack_effect_pct", ["moc", "buff"], 2.0)],
        "start_name": "Kiến Mộc (Glimpse of Wood)",
        "theme_stats": [
            "attack_pct", "block_rating", "companion_power_pct", "formation_power_pct", "healing_pct",
            "healing_taken_pct", "health_regen_inc_pct", "health_regen_pct", "herb_growth_pct",
            "khi_huyet_pct", "stack_duration_pct", "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "sinh_truong", "name": "Sinh Trưởng", "gloss": "Growth", "angle_deg": -52.0,
                "shapes": ("lens", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Sinh Khí", "small": [("stack_duration_pct", ["moc", "buff"], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Nhựa Xuân (Spring Sap)", [("stack_duration_pct", ["moc", "buff"], 2.0)]),
                    ("Xanh Thẳm (Deep Green)", [("stack_effect_pct", ["moc", "buff"], 2.0)]),
                    ("Mưa Nuôi (Rain-Fed)", [("health_regen_inc_pct", [], 2.0)]),
                ],
                "major": _eff("Lan Độc (Spreading Growth)", "Spreading Growth", "major", "Each pulse, Poison batches with 5+ stacks grow by 1 stack (once per 2 pulses)."),
                "minors": [
                    _eff("Lá Muộn (Late Leaf)", "Late Leaf", "minor", "Wood buff batches granted after 20 s of fight last twice as long."),
                    _eff("Nảy Mầm (Sprout)", "Sprout", "minor", "Start each fight with 10 Wood buff stacks for 10 pulses."),
                ],
            },
            {
                "id": "khai_hoa", "name": "Khai Hoa", "gloss": "Blossom", "angle_deg": 0.0,
                "shapes": ("snowflake", "lollipop", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Hoa Khí", "small": [("healing_pct", [], 1.0), ("stack_effect_pct", ["moc", "buff"], 1.0)],
                "notables": [
                    ("Mãn Khai (Full Bloom)", [("healing_pct", [], 2.0)]),
                    ("Hoa Nặng (Heavy Flower)", [("healing_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                    ("Linh Diệp (Spirit Leaf)", [("herb_growth_pct", [], 2.0)]),
                ],
                "major": _eff("Khai Hoa (Blossom)", "Blossom", "major", "Every 12 s at 30+ Wood buff stacks, consume them to heal up to 25% max health and apply Poison."),
                "minors": [
                    _eff("Hạt Rơi (Seed Fall)", "Seed Fall", "minor", "When Blossom fires, gain 5 Wood buff stacks for the fight."),
                    _eff("Khô Trước Vinh (Wither Before Bloom)", "Wither Before Bloom", "minor", "While below 40% health, your Wood buff stacks are 100% stronger."),
                ],
            },
            {
                "id": "rung", "name": "Rừng", "gloss": "The Forest", "angle_deg": 52.0,
                "shapes": ("concentric", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Lâm Khí", "small": [("companion_power_pct", [], 1.0), ("formation_power_pct", [], 1.0)],
                "notables": [
                    ("Rừng Già (Old Grove)", [("companion_power_pct", [], 2.0)]),
                    ("Tán Rừng (Canopy)", [("formation_power_pct", [], 2.0)]),
                    ("Đệm Rêu (Mossbed)", [("health_regen_pct", [], 1.0), ("formation_power_pct", [], 1.0)]),
                ],
                "major": _eff("Rừng Chiến (The Forest Fights)", "The Forest Fights", "major", "Your companion's hits apply 2 Poison stacks for 6 pulses and grant 1 Wood buff stack."),
                "minors": [
                    _eff("Rừng Nhà (Home Grove)", "Home Grove", "minor", "On forest ground, your Wood buff stacks are 50% stronger."),
                    _eff("Cộng Căn (Shared Root)", "Shared Root", "minor", "Companion hits deal +1% per 10 Wood buff stacks held (cap +10%)."),
                ],
            },
            {
                "id": "gai", "name": "Gai", "gloss": "Thorns", "angle_deg": -138.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Kinh Cức", "small": [("block_rating", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Vỏ Móc (Hooked Bark)", [("block_rating", [], 2.0)]),
                    ("Bụi Rậm (Thicket)", [("khi_huyet_pct", [], 2.0)]),
                    ("Nhựa Đắng (Sap-Bitter)", [("attack_pct", ["poison"], 1.0), ("block_rating", [], 1.0)]),
                ],
                "major": _eff("Áo Gai (Bramble Coat)", "Bramble Coat", "major", "Hits reaching your health apply 1 Poison per 1% max health lost (cap 10/hit)."),
                "minors": [
                    _eff("Dằm (Splinter)", "Splinter", "minor", "When your block reduces a hit, apply 2 Poison stacks for 6 pulses to the attacker."),
                    _eff("Liền Sẹo (Grown Over)", "Grown Over", "minor", "When your body shield breaks, gain 5 Wood buff stacks for 6 pulses."),
                ],
            },
            {
                "id": "re", "name": "Rễ", "gloss": "Roots", "angle_deg": 138.0,
                "shapes": ("theta", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Căn Khí", "small": [("healing_taken_pct", [], 1.0), ("attack_pct", ["poison"], 1.0)],
                "notables": [
                    ("Rễ Cái (Taproot)", [("healing_taken_pct", [], 2.0)]),
                    ("Hút Sâu (Deep Draw)", [("attack_pct", ["poison"], 2.0)]),
                    ("Lưới Rễ (Root Web)", [("attack_pct", ["over_time"], 1.0), ("health_regen_inc_pct", [], 1.0)]),
                ],
                "major": _eff("Căn Ẩm Hủ (Root Drinks the Rot)", "Root Drinks the Rot", "major", "Each pulse heal 15% of the Poison damage your batches dealt to enemy health."),
                "minors": [
                    _eff("Siết (Strangle)", "Strangle", "minor", "When a target reaches 15 Poison stacks, apply 10 Stagnation stacks (once per 3 s)."),
                    _eff("Ăn Sâu (Sink In)", "Sink In", "minor", "Poison applied to targets already bearing 10+ Poison lasts 1 pulse longer."),
                ],
            },
        ],
        "capstones": [
            _cap("sinh_truong", "Rừng Trường Tồn (The Forest Outlives Everything)", "The Forest Outlives Everything", "keystone",
                 "Your Wood buff batches do not expire; instead they decay by 1 stack per pulse.",
                 "You cannot consume Wood buff stacks for sudden bursts."),
            _cap("khai_hoa", "Khô Vinh Luân (Wither and Bloom)", "Wither and Bloom", "keystone",
                 "Every 10 s your Wood buffs convert into enemy Poison and enemy Poison returns as your Wood buffs.",
                 "Your arts deal 30% less direct hit damage (L2 -30)."),
            _cap("gai", "Thiết Mộc (Ironbark)", "Ironbark", "keystone",
                 "Your health regeneration also restores your body shield at the same rate.",
                 "Your ward strength is halved."),
            _cap("re", "Lục Huyết (Green Blood)", "Green Blood", "enabler",
                 "Your arts may be paid in health at 1.5x cost, and health regen restores linh lực at 50% rate.",
                 "You cannot use pills in a fight."),
        ],
    },
    # 9. Nghịch Đạo (open #5) — silhouette: shattered_star (asymmetric jagged rebellious rays)
    {
        "id": "nghich",
        "name": "Nghịch Đạo",
        "title": "Nghịch Thiên Cải Mệnh",
        "gloss": "Defying Heaven — Defy Heaven, Change Fate",
        "summary": "Power from fighting behind or upward against higher realms, single-hit caps, and fate rerolls.",
        "category": "rules",
        "accent": "#E85D75",
        "req": {},
        "silhouette": "shattered_star",
        "origin": (-1.5, -1.0),
        "ring_bridge": [(0, 1), (3, 4)],
        "j1_r": 3.8,
        "j2_r": 7.4,
        "j2_bend": [-12.0, 14.0, -8.0, 12.0, -10.0],
        "road_name": "Nghịch Lộ",
        "road_spec": [("pierce_pct", [], 2.0)],
        "start_name": "Kiến Nghịch Đạo (Glimpse of Defiance)",
        "theme_stats": [
            "attack_pct", "block_rating", "crit_damage_pct", "health_regen_pct", "khi_huyet_pct",
            "khi_van", "pierce_pct", "resist_pct", "status_resist_pct", "tam_ma_resist_pct", "timer_resist_pct",
        ],
        "facets": [
            {
                "id": "nghich_canh", "name": "Nghịch Cảnh", "gloss": "Against the Odds", "angle_deg": -158.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Nghịch Khí", "small": [("attack_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Kẻ Yếu (Underdog)", [("attack_pct", [], 2.0)]),
                    ("Thời Khó (Hard Times)", [("khi_huyet_pct", [], 2.0)]),
                    ("Lưng Tựa Tường (Back to the Wall)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": _eff("Nghịch Lưu (Against the Current)", "Against the Current", "major", "Deal L5 +1 per 1% your health share sits below the foe's (cap +50)."),
                "minors": [
                    _eff("Lật Ngược (Turnaround)", "Turnaround", "minor", "When your health first crosses 50%, cleanse every curse on you."),
                    _eff("Hờn (Spite)", "Spite", "minor", "While behind on health share, your crits deal +15% more."),
                ],
            },
            {
                "id": "vuot_cap", "name": "Vượt Cấp", "gloss": "Fighting Upward", "angle_deg": -86.0,
                "shapes": ("lens", "outer_arrow", "double_kite", "trident_stat"), "outer_stem": 1,
                "small_name": "Vượt Cấp Ý", "small": [("pierce_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Leo Cao (Climb)", [("pierce_pct", [], 2.0)]),
                    ("Với Cao (Reach Above)", [("attack_pct", [], 2.0)]),
                    ("Sao Mới (Rising Star)", [("pierce_pct", [], 1.0), ("attack_pct", [], 1.0)]),
                ],
                "major": _eff("Vượt Cảnh (Leap the Realm)", "Leap the Realm", "major", "Against a higher realm, each 1 pp of suppression suffered grants L5 +1 (cap +30)."),
                "minors": [
                    _eff("Đo Khổng Lồ (Measure the Giant)", "Measure the Giant", "minor", "Against a higher realm, your first art fires at half cooldown."),
                    _eff("Được Kính Nể (Earned Respect)", "Earned Respect", "minor", "Defeating a higher-realm cultivator grants double WorldDB renown."),
                ],
            },
            {
                "id": "nghich_kiep", "name": "Nghịch Kiếp", "gloss": "Defying Tribulation", "angle_deg": -14.0,
                "shapes": ("theta", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Nghịch Kiếp Khí", "small": [("resist_pct", ["lightning"], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Kẻ Nghịch Thiên (Heaven Defier)", [("resist_pct", ["lightning"], 2.0)]),
                    ("Tâm Sắt (Iron Heart)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Ý Nghịch (Defiant Will)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": _eff("Nghịch Kiếp (Defy the Tribulation)", "Defy the Tribulation", "major", "In tribulation fights gain L5 +8 per wave survived and halve the first bolt."),
                "minors": [
                    _eff("Kiếp Rèn (Tribulation-Hardened)", "Tribulation-Hardened", "minor", "Each survived tribulation grants permanent +2% Lightning resistance (cap +20%)."),
                    _eff("Quát Trời (Shout at Heaven)", "Shout at Heaven", "minor", "Heart demon gained from a failed tribulation wave is halved."),
                ],
            },
            {
                "id": "bat_phuc", "name": "Bất Phục", "gloss": "Unyielding", "angle_deg": 58.0,
                "shapes": ("window", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Bất Phục Cốt", "small": [("khi_huyet_pct", [], 1.0), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Không Quỳ (Never Kneel)", [("khi_huyet_pct", [], 2.0)]),
                    ("Vẫn Đứng (Standing Still)", [("khi_huyet_pct", [], 1.0), ("block_rating", [], 1.0)]),
                    ("Đánh Đến Hơi Cuối (Last Breath Fight)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": _eff("Bất Khuất Bất Phục (Unyielding)", "Unyielding", "major", "No single hit can remove more than 25% of your max health."),
                "minors": [
                    _eff("Đứng Dậy (Stand Back Up)", "Stand Back Up", "minor", "After a hit removes 15%+ max health, regenerate 5% over 2 s."),
                    _eff("Đứng Vững (Stand Fast)", "Stand Fast", "minor", "Timer delays and slows against you are reduced by 50% (+50 timer_resist_pct).", ["nghich", "tho"]),
                ],
            },
            {
                "id": "cai_menh", "name": "Cải Mệnh", "gloss": "Rewriting Fate", "angle_deg": 130.0,
                "shapes": ("hourglass", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Cải Mệnh Khí", "small": [("khi_van", [], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Trang Rách (Torn Page)", [("khi_van", [], 2.0)]),
                    ("Tay Mình (Own Hand)", [("crit_damage_pct", [], 2.0)]),
                    ("Sao Đổi (Changed Star)", [("status_resist_pct", [], 1.0), ("timer_resist_pct", [], 1.0)]),
                ],
                "major": _eff("Cải Mệnh (Change Fate)", "Change Fate", "major", "Once per realm, reroll a failed breakthrough at the cost of +10 heart demon."),
                "minors": [
                    _eff("Nợ Mệnh (Fate's Debt)", "Fate's Debt", "minor", "After a failed breakthrough, your next attempt gains +2 pp breakthrough chance."),
                    _eff("Nghịch Số (Defy the Roll)", "Defy the Roll", "minor", "The first crit against you each fight is rerolled."),
                ],
            },
        ],
        "capstones": [
            _cap("nghich_canh", "Nhược Giả Cường Kích (The Weaker You Are, the Harder You Strike)", "The Weaker You Are, the Harder You Strike", "keystone",
                 "Against the Current doubles its scaling (L5 +2 per 1% gap, cap +80).",
                 "While your health share exceeds the foe's, your hits deal 25% less (L2 -25)."),
            _cap("vuot_cap", "Nghịch Thiên (Defy Heaven)", "Defy Heaven", "keystone",
                 "Leap the Realm also counts 10 pp against equals, and pierce may exceed pierce_cap by 10 pp against higher realms.",
                 "Against lower realms, your hits deal 30% less."),
            _cap("bat_phuc", "Ý Chí Bất Diệt (Unbreakable Will)", "Unbreakable Will", "keystone",
                 "Unyielding's single-hit limit tightens from 25% to 15% of max health.",
                 "Your max health is 20% lower."),
            _cap("cai_menh", "Nghịch Thiên Cải Mệnh (Rewrite Fate)", "Rewrite Fate", "keystone",
                 "Change Fate may reroll failed breakthroughs twice per realm.",
                 "Every breakthrough attempt, success or not, adds 10 heart demon."),
        ],
    },
    # 10. Thổ Đạo (Earth >= 30) — silhouette: terraced_mountain (flat wide base + 3 heavy mountain peaks)
    {
        "id": "tho",
        "name": "Thổ Đạo",
        "title": "Bất Động Sơn",
        "gloss": "Earth — Unmoving Mountain",
        "summary": "Gravity health-scaled Force, mountain block, timer-delaying quakes, Dust Wall stacks, and Deep Roots.",
        "category": "element",
        "accent": "#C99A5B",
        "req": {"elements": {"tho": 30}},
        "silhouette": "terraced_mountain",
        "origin": (0.0, -3.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "j1_r": 4.2,
        "j2_r": 7.8,
        "j2_bend": [12.0, 6.0, 0.0, -6.0, -12.0],
        "road_name": "Sơn Lộ",
        "road_spec": [("block_rating", [], 2.0)],
        "start_name": "Kiến Thổ (Glimpse of Earth)",
        "theme_stats": [
            "attack_pct", "block_rating", "body_shield_pct", "defense_pct", "health_regen_pct",
            "khi_huyet_pct", "resist_pct", "resist_pen_pct", "stack_duration_pct", "stack_effect_pct",
            "timer_resist_pct",
        ],
        "facets": [
            {
                "id": "ban_can", "name": "Bàn Căn", "gloss": "Deep Roots", "angle_deg": -86.0,
                "shapes": ("window", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Bàn Căn Khí", "small": [("health_regen_pct", [], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Chân Vững (Deep Footing)", [("defense_pct", [], 2.0)]),
                    ("Đá Cổ (Old Stone)", [("health_regen_pct", [], 2.0)]),
                    ("Đồi Nhẫn (Patience of Hills)", [("khi_huyet_pct", [], 1.0), ("timer_resist_pct", [], 1.0)]),
                ],
                "major": _eff("Bàn Căn (Deep Roots)", "Deep Roots", "major", "Gain L5 +5 for each full 5 s since you last evaded or escaped (cap +40)."),
                "minors": [
                    _eff("Đứng Vững (Stand Fast)", "Stand Fast", "minor", "Timer delays and slows against you are reduced by 50% (+50 timer_resist_pct).", ["nghich", "tho"]),
                    _eff("Tiếp Địa (Grounded)", "Grounded", "minor", "Gain +20 Lightning resistance while holding 10+ Earth buff stacks."),
                ],
            },
            {
                "id": "son_the", "name": "Sơn Thể", "gloss": "Mountain Body", "angle_deg": -42.0,
                "shapes": ("coin", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Sơn Cốt", "small": [("block_rating", [], 1.0), ("body_shield_pct", [], 1.0)],
                "notables": [
                    ("Vách Đá (Cliff Face)", [("block_rating", [], 2.0)]),
                    ("Đá Hoa Cương (Granite)", [("body_shield_pct", [], 2.0)]),
                    ("Đá Gốc (Bedrock)", [("resist_pct", ["physical"], 1.0), ("block_rating", [], 1.0)]),
                ],
                "major": _eff("Sơn Bất Động (Unmoving Mountain)", "Unmoving Mountain", "major", "Your block also applies to damage-over-time ticks at half value."),
                "minors": [
                    _eff("Thạch Bì (Stone Skin)", "Stone Skin", "minor", "Each Earth buff stack grants +0.5 block rating (cap +40)."),
                    _eff("Hộ Sạt (Landslide Guard)", "Landslide Guard", "minor", "When your body shield breaks, gain 10 Earth buff stacks for 6 pulses."),
                ],
            },
            {
                "id": "trong_luc", "name": "Trọng Lực", "gloss": "Gravity", "angle_deg": 0.0,
                "shapes": ("window", "lollipop", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Trọng Khí", "small": [("attack_pct", ["force"], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Thủ Trọng (Heavy Hand)", [("attack_pct", ["force"], 2.0)]),
                    ("Thân Đặc (Dense Body)", [("khi_huyet_pct", [], 2.0)]),
                    ("Địa Dẫn (Pull of the Earth)", [("attack_pct", ["force"], 1.0), ("khi_huyet_pct", [], 1.0)]),
                ],
                "major": _eff("Thiên Quân (A Thousand Catties)", "A Thousand Catties", "major", "Your Force hits gain flat damage equal to 1.5% of your max health before layers."),
                "minors": [
                    _eff("Khí Nặng (Heavy Air)", "Heavy Air", "minor", "Your Force hits apply 1 Weighed stack for 2 pulses."),
                    _eff("Trọng Rơi (Falling Weight)", "Falling Weight", "minor", "Your slow-tagged arts deal L5 +12."),
                ],
            },
            {
                "id": "dia_chan", "name": "Địa Chấn", "gloss": "Earthquake", "angle_deg": 42.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Chấn Khí", "small": [("attack_pct", ["tho"], 1.0), ("attack_pct", ["force"], 1.0)],
                "notables": [
                    ("Đứt Gãy (Fault Line)", [("attack_pct", ["tho"], 2.0)]),
                    ("Nứt Đất (Split Ground)", [("resist_pen_pct", ["tho"], 2.0)]),
                    ("Dư Chấn (Aftershock)", [("attack_pct", ["force"], 1.0), ("attack_pct", ["tho"], 1.0)]),
                ],
                "major": _eff("Địa Chấn (Earthquake)", "Earthquake", "major", "Hits dealing >8% target max health push all enemy art timers back 0.6 s (with diminishing returns)."),
                "minors": [
                    _eff("Lảo Đảo (Shaken)", "Shaken", "minor", "Hits against foes bearing 15+ Earth debuff stacks cannot be evaded."),
                    _eff("Bước Chấn (Tremor Step)", "Tremor Step", "minor", "Your basic attack applies 2 Earth debuff stacks for 6 pulses."),
                ],
            },
            {
                "id": "tran_bich", "name": "Trần Bích", "gloss": "Dust Wall", "angle_deg": 86.0,
                "shapes": ("theta", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Trần Bích Khí", "small": [("stack_effect_pct", ["tho", "buff"], 1.0), ("stack_duration_pct", ["tho", "buff"], 1.0)],
                "notables": [
                    ("Bụi Dày (Thick Dust)", [("stack_effect_pct", ["tho", "buff"], 2.0)]),
                    ("Tường Dài (Long Wall)", [("stack_duration_pct", ["tho", "buff"], 2.0)]),
                    ("Đất Nện (Packed Earth)", [("defense_pct", [], 2.0)]),
                ],
                "major": _eff("Tường Nhớ (The Wall Remembers)", "The Wall Remembers", "major", "Physical hits taken grant 1 Earth buff stack per 2% max health lost (cap 8/hit)."),
                "minors": [
                    _eff("Sạn (Grit)", "Grit", "minor", "While the foe holds 20+ Earth debuff stacks, crit damage you take is dampened 25%."),
                    _eff("Lắng (Settled)", "Settled", "minor", "Earth buff batches granted while holding 20+ stacks last 2 pulses longer."),
                ],
            },
        ],
        "capstones": [
            _cap("ban_can", "Bất Động (Immovable)", "Immovable", "keystone",
                 "Your Earth buff stacks never expire during a fight (Physical dampening capped at 60%).",
                 "You cannot slot a ward in a free ward slot."),
            _cap("trong_luc", "Sơn Băng (Mountain Falls)", "Mountain Falls", "keystone",
                 "Every 15 s your next art converts all Physical to Force and consumes Earth buffs for up to L5 +60.",
                 "Your art speed is -30%."),
            _cap("son_the", "Hậu Đức Tải Vật (The Earth Bears All)", "The Earth Bears All", "keystone",
                 "20% of damage stopped by your block reflects back to the attacker as Force.",
                 "Your hits deal 20% less (L2 -20)."),
            _cap("trong_luc", "Trọng Trường (Gravity Well)", "Gravity Well", "enabler",
                 "Your Force hits apply the Weighed curse (-15% art speed, 3 pulses, refreshes).",
                 "Your block rating is halved."),
        ],
    },
    # 11. Thời Đạo (open #6) — silhouette: sundial_hourglass (upper bulb, horizontal gnomon, lower bulb)
    {
        "id": "thoi",
        "name": "Thời Đạo",
        "title": "Quang Âm",
        "gloss": "Time — Passing Light",
        "summary": "Herb ageing, lifespan, art-speed haste, Slowed Time control, and combat Rewind.",
        "category": "heaven",
        "accent": "#F2D49B",
        "req": {},
        "silhouette": "sundial_hourglass",
        "origin": (0.0, 0.0),
        "ring_bridge": [(0, 1), (3, 4)],
        "j1_r": 3.5,
        "j2_r": 7.0,
        "j2_bend": [0.0, 0.0, 0.0, 0.0, 0.0],
        "road_name": "Quang Âm Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Kiến Quang Âm (Glimpse of Time)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "crit_chance_pct", "cultivation_speed_pct", "defense_pct",
            "evade_pct", "healing_pct", "herb_growth_pct", "khi_huyet_pct", "lifespan_pct",
            "pill_effect_pct", "resist_pct", "soul_res_pct", "stack_duration_pct",
            "status_duration_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "lao_hoa", "name": "Lão Hóa", "gloss": "Ageing", "angle_deg": -38.0,
                "shapes": ("hourglass", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Lão Hóa Khí", "small": [("herb_growth_pct", [], 1.0), ("lifespan_pct", [], 1.0)],
                "notables": [
                    ("Rễ Già (Old Root)", [("herb_growth_pct", [], 2.0)]),
                    ("Rượu Lâu Năm (Aged Wine)", [("pill_effect_pct", [], 2.0)]),
                    ("Phong Trần (Weathered)", [("lifespan_pct", [], 2.0)]),
                ],
                "major": _eff("Thúc Niên (Hasten the Years)", "Hasten the Years", "major", "Once a season, age one herb plot or pill batch by 10 years at once."),
                "minors": [
                    _eff("Lão Hóa Địch (Wither the Foe)", "Wither the Foe", "minor", "Once per pulse your hit strips 1 stack from the foe's oldest buff batch."),
                    _eff("Gỗ Già (Old Wood)", "Old Wood", "minor", "Wood and Earth buff stacks you hold last 2 pulses longer."),
                ],
            },
            {
                "id": "toc", "name": "Tốc", "gloss": "Haste", "angle_deg": 38.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tốc Ý", "small": [("art_speed_pct", [], 1.0), ("stack_duration_pct", ["thuy", "buff"], 1.0)],
                "notables": [
                    ("Tăng Tốc (Quickened)", [("art_speed_pct", [], 2.0)]),
                    ("Thoáng Qua (Fleeting)", [("art_speed_pct", [], 1.0), ("evade_pct", [], 1.0)]),
                    ("Tay Nhanh (Swift Hand)", [("art_speed_pct", [], 1.0), ("art_cost_pct", [], 1.0)]),
                ],
                "major": _eff("Gia Tốc (Haste)", "Haste", "major", "Your art speed also shortens first-firing timers twice (floor 0.5 s)."),
                "minors": [
                    _eff("Khởi Nhanh (Quick Start)", "Quick Start", "minor", "+20% art speed for the first 5 s of a fight."),
                    _eff("Tùy Hình (Water Takes the Shape)", "Water Takes the Shape", "minor", "Your first art each fight fires at half its cooldown.", ["thoi", "thuy"]),
                ],
            },
            {
                "id": "ngung", "name": "Ngưng", "gloss": "Stillness", "angle_deg": 90.0,
                "shapes": ("concentric", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Ngưng Thời", "small": [("status_duration_pct", ["curse"], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Khoảnh Đông (Frozen Moment)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Đồng Hồ Dừng (Still Clock)", [("defense_pct", [], 2.0)]),
                    ("Cát Ngừng (Stopped Sand)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": _eff("Thời Gian Ngưng (Time Stands Still)", "Time Stands Still", "major", "Hits apply Slowed Time (-6% enemy timer speed per stack, cap 5, 3 pulses)."),
                "minors": [
                    _eff("Hoãn (Delay)", "Delay", "minor", "Your first hit each fight pushes all enemy art timers back 0.5 s."),
                    _eff("Khoảnh Dài (Long Moment)", "Long Moment", "minor", "Your curses last 1 pulse longer (clamped 1-5 pulses)."),
                ],
            },
            {
                "id": "nam_thang", "name": "Năm Tháng", "gloss": "Years", "angle_deg": 142.0,
                "shapes": ("hourglass", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tuế Nguyệt", "small": [("lifespan_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    # Deliberately exercises cultivation_speed_pct within dao_rate_cap_pct (10%):
                    # 16 W / 2.2 = 7.2% <= 10.0% cap!
                    ("Trường Niên Tu (Long Years' Cultivation)", [("cultivation_speed_pct", [], 2.0)]),
                    ("Thọ Nguyên (Long Life)", [("khi_huyet_pct", [], 2.0)]),
                    ("Mòn Thời Gian (Time-Worn)", [("resist_pct", [], 2.0)]),
                ],
                "major": _eff("Niên Lực (Years Are Power)", "Years Are Power", "major", "Your hits deal L5 +2 per decade of age (cap +30)."),
                "minors": [
                    _eff("Lão Chậm (Slow Ageing)", "Slow Ageing", "minor", "Ageing penalties begin 10% later in life."),
                    _eff("Tiêu Một Năm (Spend a Year)", "Spend a Year", "minor", "Once per fight spend 1 year of lifespan to restore 25% linh lực."),
                ],
            },
            {
                "id": "hoi_quang", "name": "Hồi Quang", "gloss": "Rewind", "angle_deg": -142.0,
                "shapes": ("eye", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Hồi Quang Ý", "small": [("healing_pct", [], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Quay Lại (Turn Back)", [("healing_pct", [], 2.0)]),
                    ("Nhìn Lại (Second Look)", [("art_speed_pct", [], 1.0), ("crit_chance_pct", [], 1.0)]),
                    ("Hoàn Tác (Undo)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": _eff("Hồi Quang (Rewind)", "Rewind", "major", "Once per fight refuse Down and restore health and linh lực to their values 5 s ago."),
                "minors": [
                    _eff("Hồi Tưởng (Recall)", "Recall", "minor", "After Rewind, your art timers also rewind 5 s."),
                    _eff("Phát Lại (Replay)", "Replay", "minor", "After Rewind, your next art deals L5 +30."),
                ],
            },
        ],
        "capstones": [
            _cap("toc", "Thời Tại Ngã (The Fight Runs on Your Clock)", "The Fight Runs on Your Clock", "keystone",
                 "Your cooldown_min floor is 25% lower.",
                 "Your arts cost 40% more linh lực."),
            _cap("ngung", "Ngưng Thiên (Stopped Heaven)", "Stopped Heaven", "keystone",
                 "Each hit applies 2 Slowed Time stacks lasting 5 pulses.",
                 "Your arts cost 30% more linh lực."),
            _cap("hoi_quang", "Vô Tận Hồi Quang (Endless Rewind)", "Endless Rewind", "keystone",
                 "Rewind fires twice per fight, the second reading 10 s back.",
                 "Your max health is 30% lower."),
            _cap("nam_thang", "Lão Tổ (The Old Master)", "The Old Master", "keystone",
                 "Years Are Power has no cap.",
                 "Your art speed is -20%."),
        ],
    },
    # 12. Thủy Đạo (Water >= 30) — silhouette: river_delta (left-to-right flowing 5-channel river delta)
    {
        "id": "thuy",
        "name": "Thủy Đạo",
        "title": "Nhược Thủy",
        "gloss": "Water — Like Water",
        "summary": "Deep linh lực pools, art-chain flows, 12-second tidal waves, monsoon healing, and river travel.",
        "category": "element",
        "accent": "#4DA6E8",
        "req": {"elements": {"thuy": 30}},
        "silhouette": "river_delta",
        "origin": (-10.0, 0.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "j1_r": 4.2,
        "j2_r": 8.2,
        "j2_bend": [8.0, 4.0, 0.0, -4.0, -8.0],
        "road_name": "Thủy Lộ",
        "road_spec": [("linh_luc_pct", [], 2.0)],
        "start_name": "Kiến Thủy (Glimpse of Water)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "attack_pct", "escape_pct", "healing_pct",
            "health_regen_inc_pct", "health_regen_pct", "linh_luc_pct", "linh_luc_regen_inc_pct",
            "linh_luc_regen_pct", "stack_effect_pct", "travel_speed_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "luu", "name": "Lưu", "gloss": "Flow", "angle_deg": 24.0,
                "shapes": ("lens", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Lưu Thủy", "small": [("art_speed_pct", ["thuy"], 1.0), ("art_cost_pct", [], 1.0)],
                "notables": [
                    ("Dòng Chảy (Current)", [("art_speed_pct", ["thuy"], 2.0)]),
                    ("Xuôi Dòng (Downhill)", [("art_cost_pct", [], 2.0)]),
                    ("Suối Liền (Unbroken Stream)", [("art_speed_pct", ["thuy"], 1.0), ("attack_pct", ["thuy"], 1.0)]),
                ],
                "major": _eff("Lưu Chuyển (Flow On)", "Flow On", "major", "When an art fires, cut the next slot's timer by 15% of its effective cooldown."),
                "minors": [
                    _eff("Tìm Khe (Find the Gap)", "Find the Gap", "minor", "When an art hit is completely absorbed by wards, refund 50% of its linh lực cost."),
                    _eff("Tùy Hình (Water Takes the Shape)", "Water Takes the Shape", "minor", "Your first art each fight fires at half its cooldown.", ["thoi", "thuy"]),
                ],
            },
            {
                "id": "trieu", "name": "Triều", "gloss": "Tides", "angle_deg": 57.0,
                "shapes": ("concentric", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Triều Khí", "small": [("stack_effect_pct", ["thuy", "buff"], 1.0), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("Triều Cường (Spring Tide)", [("stack_effect_pct", ["thuy", "buff"], 2.0)]),
                    ("Triều Rút (Ebb)", [("linh_luc_regen_pct", [], 2.0)]),
                    ("Sóng Ngầm (Undertow)", [("stack_effect_pct", ["thuy", "buff"], 1.0), ("art_cost_pct", [], 1.0)]),
                ],
                "major": _eff("Triều Cường (The Tide Turns)", "The Tide Turns", "major", "On a 12 s wave, deal L5 +30 for the first 6 s and regenerate double linh lực for the next 6 s."),
                "minors": [
                    _eff("Nước Lớn (High Water)", "High Water", "minor", "While holding 20+ Water buff stacks, your ward efficiency is +15%."),
                    _eff("Xoáy Nước (Riptide)", "Riptide", "minor", "At each 12 s crest, gain 6 Water buff stacks for 12 pulses."),
                ],
            },
            {
                "id": "uyen", "name": "Uyên", "gloss": "The Depths", "angle_deg": 90.0,
                "shapes": ("theta", "outer_hex", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Thâm Uyên", "small": [("linh_luc_pct", [], 1.0), ("ward_efficiency_pct", [], 1.0)],
                "notables": [
                    ("Vực Thẳm (Abyss)", [("linh_luc_pct", [], 2.0)]),
                    ("Lặng Sâu (Still Deep)", [("ward_efficiency_pct", [], 2.0)]),
                    ("Mạch Ngầm (Hidden Spring)", [("linh_luc_regen_inc_pct", [], 2.0)]),
                ],
                "major": _eff("Uyên Ứng (The Deep Answers)", "The Deep Answers", "major", "Your hits deal L5 +1 per 2% linh lực share above 50% (up to +25 at full)."),
                "minors": [
                    _eff("Tràn Thuẫn (Overflow Shield)", "Overflow Shield", "minor", "Linh lực regenerated past full becomes a body shield up to 10% max linh lực."),
                    _eff("Trọng Thủy (Weight of Water)", "Weight of Water", "minor", "Your drain ward bills 10% less while your linh lực is above 70%."),
                ],
            },
            {
                "id": "vu", "name": "Vũ", "gloss": "Rain", "angle_deg": 123.0,
                "shapes": ("snowflake", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Vũ Khí", "small": [("health_regen_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Mưa Dầm (Long Rain)", [("health_regen_pct", [], 2.0)]),
                    ("Mưa Phùn (Soft Rain)", [("healing_pct", [], 2.0)]),
                    ("Mưa Lá (Rain on Leaves)", [("health_regen_inc_pct", [], 2.0)]),
                ],
                "major": _eff("Mùa Mưa (Monsoon)", "Monsoon", "major", "Each Water buff stack also grants +0.05 pp health regeneration."),
                "minors": [
                    _eff("Màn Mưa (Rain Curtain)", "Rain Curtain", "minor", "When hit for >10% max health, gain 8 Water buff stacks for 8 pulses."),
                    _eff("Sau Mưa (After Rain)", "After Rain", "minor", "Pulses in which your heals restore 5%+ max health cleanse 2 debuff stacks."),
                ],
            },
            {
                "id": "giang_ha", "name": "Giang Hà", "gloss": "Rivers", "angle_deg": 156.0,
                "shapes": ("lens", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Giang Lưu", "small": [("travel_speed_pct", [], 1.0), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("Đường Sông (River Road)", [("travel_speed_pct", [], 2.0)]),
                    ("Lái Đò (Ferryman)", [("travel_speed_pct", [], 1.0), ("escape_pct", [], 1.0)]),
                    ("Vạn Dòng (Ten Thousand Streams)", [("attack_pct", ["thuy"], 2.0)]),
                ],
                "major": _eff("Bách Xuyên Quy Hải (All Rivers Reach the Sea)", "All Rivers Reach the Sea", "major", "Each slotted art of a different element grants Water arts L2 +4 (cap +20)."),
                "minors": [
                    _eff("Thuận Dòng (Downstream)", "Downstream", "minor", "Escape art chance +15% on water or river ground."),
                    _eff("Đầm Lầy (Wetland)", "Wetland", "minor", "On water ground, your Water buff stacks are 50% stronger."),
                ],
            },
        ],
        "capstones": [
            _cap("luu", "Thủy Tích Thạch Xuyên (Water Wears the Mountain)", "Water Wears the Mountain", "keystone",
                 "Each hit on an enemy drain or per-hit ward increases its bill by 3% for the fight (cap +100%).",
                 "Your hits deal 25% less damage (L2 -25)."),
            _cap("uyen", "Vô Đáy (Bottomless)", "Bottomless", "keystone",
                 "Art costs draw from a 50% larger overdraw pool that starts full each fight.",
                 "Your linh lực regeneration is halved."),
            _cap("trieu", "Nhược Thủy (Like Water)", "Like Water", "keystone",
                 "Each hit's largest part converts to the damage type the foe resists least.",
                 "Your crits deal no extra damage."),
            _cap("vu", "Hải Nhẫn (The Sea Is Patient)", "The Sea Is Patient", "keystone",
                 "After 30 s of fight, your Water buff stacks count double.",
                 "Before 30 s, your arts cost 30% more linh lực."),
        ],
    },
]

# Symmetric rival pairs declared by (way_a, effect_a) <-> (way_b, effect_b).
# Covers both intra-Way (kiem, moc, am_duong) and cross-Way (am_duong <-> kim) rivals!
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("kiem", "One Sword"), ("kiem", "Ten Thousand Swords")),
    (("moc", "The Forest Outlives Everything"), ("moc", "Wither and Bloom")),
    (("am_duong", "Perfect Balance"), ("am_duong", "Eternal Day")),
    (("am_duong", "The Two Fish Turn"), ("kim", "Sole Edge")),
]


def _build_way(spec: dict[str, Any]) -> dict[str, Any]:
    wid = spec["id"]
    wb = WayBuilder(wid, min_spacing=0.68, graze=0.33)
    ox, oy = spec["origin"]
    start_id = wb.add_node(ox, oy, "start", "root", spec["start_name"], [])
    assert start_id == 0

    j1_ids: list[int] = []
    j2_ids: list[int] = []
    road_mods = price_spec(spec["road_spec"], W_SMALL_TARGET)
    r1 = float(spec["j1_r"])
    r2 = float(spec["j2_r"])
    bends = spec["j2_bend"]
    facets = spec["facets"]

    for idx, f in enumerate(facets):
        ang = float(f["angle_deg"])
        p1 = _place_local((ox, oy), ang, 0.0, r1, 1.0)
        j1 = wb.add_node(p1[0], p1[1], "road", f["id"], spec["road_name"], [dict(m) for m in road_mods])
        wb.add_edge(start_id, j1)
        p2 = _place_local(p1, ang + float(bends[idx]), 0.0, r2 - r1, 1.0)
        j2 = wb.add_node(p2[0], p2[1], "road", f["id"], spec["road_name"], [dict(m) for m in road_mods])
        wb.add_edge(j1, j2)
        j1_ids.append(j1)
        j2_ids.append(j2)

    for a_idx, b_idx in spec["ring_bridge"]:
        wb.add_edge(j1_ids[a_idx], j1_ids[b_idx])

    outer_tips: dict[str, tuple[int, float]] = {}
    for idx, f in enumerate(facets):
        fid = f["id"]
        ang = float(f["angle_deg"]) + float(bends[idx])
        big_shape, outer_shape, comp_shape, side_shape = f["shapes"]
        outer_stem = int(f.get("outer_stem", 1))
        major_eff = dict(f["major"])
        if major_eff["host_dao"] is None:
            major_eff["host_dao"] = [wid]
        minor_out = dict(f["minors"][0])
        if minor_out["host_dao"] is None:
            minor_out["host_dao"] = [wid]
        minor_comp = dict(f["minors"][1])
        if minor_comp["host_dao"] is None:
            minor_comp["host_dao"] = [wid]

        notables = f["notables"]
        # 1. Big constellation off J2 along spoke axis (carries major Effect + notable[0])
        _, big_tip = wb.place_cluster(
            j2_ids[idx], ang, big_shape, fid, f["small_name"], f["small"],
            [notables[0]], [major_eff], scale=0.95, gap=1.35,
        )
        # 2. Outer constellation chained off big_tip along spoke axis (carries minor_out)
        _, out_tip = wb.place_cluster(
            big_tip, ang, outer_shape, fid, f["small_name"], f["small"],
            [], [minor_out], scale=0.92, gap=1.25, stem=outer_stem,
        )
        outer_tips[fid] = (out_tip, ang)

        # 3. Companion cluster off J1 to one side (carries notable[1] + minor_comp)
        comp_side = -1.0 if idx % 2 == 0 else 1.0
        comp_placed = False
        for sign in (comp_side, -comp_side):
            for offset in (78.0, 62.0, 95.0, 48.0):
                try:
                    wb.place_cluster(
                        j1_ids[idx], float(f["angle_deg"]) + sign * offset, comp_shape, fid,
                        f["small_name"], f["small"], [notables[1]], [minor_comp],
                        scale=0.82, gap=1.15,
                    )
                    comp_placed = True
                    break
                except RuntimeError:
                    continue
            if comp_placed:
                break
        if not comp_placed:
            # Fallback: place off big_tip's flank if inner ring is tight
            wb.place_cluster(
                big_tip, ang + comp_side * 72.0, comp_shape, fid,
                f["small_name"], f["small"], [notables[1]], [minor_comp],
                scale=0.80, gap=1.15,
            )

        # 4. Side stat cluster off J2 to opposite side (carries notable[2])
        side_sign = -comp_side
        side_placed = False
        for sign in (side_sign, -side_sign):
            for offset in (76.0, 60.0, 92.0, 108.0):
                try:
                    wb.place_cluster(
                        j2_ids[idx], ang + sign * offset, side_shape, fid,
                        f["small_name"], f["small"], [notables[2]], [],
                        scale=0.84, gap=1.15,
                    )
                    side_placed = True
                    break
                except RuntimeError:
                    continue
            if side_placed:
                break
        if not side_placed:
            wb.place_cluster(
                out_tip, ang + side_sign * 70.0, side_shape, fid,
                f["small_name"], f["small"], [notables[2]], [],
                scale=0.82, gap=1.15,
            )

    # 5. Place capstones on short stems beyond outer_tips
    caps_by_facet: dict[str, list[dict[str, Any]]] = collections.defaultdict(list)
    for cap in spec["capstones"]:
        caps_by_facet[cap["facet"]].append(cap)
    for fid, cap_list in caps_by_facet.items():
        tip, ang = outer_tips[fid]
        if len(cap_list) == 1:
            wb.place_capstone(tip, ang, fid, cap_list[0], dist=1.65)
        else:
            spread = 22.0
            for k, cap in enumerate(cap_list):
                offset = -spread + (2.0 * spread * k / max(1, len(cap_list) - 1))
                wb.place_capstone(tip, ang + offset, fid, cap, dist=1.8)

    return {
        "id": wid,
        "name": spec["name"],
        "title": spec["title"],
        "gloss": spec["gloss"],
        "summary": spec["summary"],
        "category": spec["category"],
        "accent": spec["accent"],
        "req": spec["req"],
        "silhouette": spec["silhouette"],
        "theme_stats": sorted(spec["theme_stats"]),
        "facets": [
            {"id": f["id"], "name": f["name"], "gloss": f["gloss"], "angle_deg": float(f["angle_deg"])}
            for f in facets
        ],
        "start_id": 0,
        "nodes": wb.nodes,
        "edges": [[u, v] for u, v in wb.edges],
    }


def _fmt_coord(v: float) -> str:
    r = round(float(v), 2)
    if r == 0.0:
        return "0"
    if r == int(r):
        return str(int(r))
    return f"{r:.2f}".rstrip("0").rstrip(".")


def _fmt_num(v: float) -> str:
    r = round(float(v), 4)
    if r == 0.0:
        return "0"
    if r == int(r):
        return str(int(r))
    return f"{r:.4f}".rstrip("0").rstrip(".")


_KIND_CODE = {"start": "S", "road": "R", "small": "s", "notable": "N", "capstone": "K"}
_TIER_CODE = {"major": "M", "minor": "m", "keystone": "K", "enabler": "E"}

# Cross-Way semantic contradiction tags on capstones (AC-DAO-28).
CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("am_duong", "The Two Fish Turn"): (["physical_art"], []),
    ("kim", "Sole Edge"): ([], ["physical_art"]),
    ("kiem", "One Sword"): (["multi_sword_art"], []),
    ("kiem", "Ten Thousand Swords"): ([], ["multi_sword_art"]),
}


def pack_way(w: dict[str, Any]) -> dict[str, Any]:
    """Pack a built Way into flat-indexed pure-JSON strings (`mods_pack`, `nodes_pack`, `edges_pack`)
    so 94-Way (~14,100-node) parse + validate + freeze + index stays < 15 ms and <= 4 MB RAM in Godot 4.7."""
    wid = w["id"]
    facets_in = w["facets"]
    facet_idx = {"root": -1}
    f_small_names: dict[str, str] = {}
    road_name = ""
    for n in w["nodes"]:
        if n["kind"] == "road" and not road_name:
            road_name = n["name"]
        elif n["kind"] == "small" and n["facet"] not in f_small_names:
            f_small_names[n["facet"]] = n["name"]
    facets_out = []
    for fi, f in enumerate(facets_in):
        fid = f["id"]
        facet_idx[fid] = fi
        fo = dict(f)
        fo["small_name"] = f_small_names.get(fid, "")
        facets_out.append(fo)

    mod_pal: list[str] = []
    mod_pal_idx: dict[str, int] = {}
    nrows: list[str] = []
    for n in w["nodes"]:
        k = n["kind"]
        kc = _KIND_CODE[k]
        fid = n["facet"]
        fi = facet_idx[fid]
        fi_s = "" if fi < 0 else str(fi)
        nm = n["name"]
        if k == "road" and nm == road_name:
            nm = ""
        elif k == "small" and nm == f_small_names.get(fid, ""):
            nm = ""
        mods = n.get("mods", [])
        m_s = ""
        if mods:
            parts = []
            for m in mods:
                sc = ",".join(m.get("scope", []))
                if sc:
                    parts.append(f"{m['stat']}:{_fmt_num(m['value'])}:{_fmt_num(m['w'])}:{sc}")
                else:
                    parts.append(f"{m['stat']}:{_fmt_num(m['value'])}:{_fmt_num(m['w'])}")
            mkey = ";".join(parts)
            if mkey not in mod_pal_idx:
                mod_pal_idx[mkey] = len(mod_pal)
                mod_pal.append(mkey)
            m_s = str(mod_pal_idx[mkey])
        head = f"{_fmt_coord(n['x'])},{_fmt_coord(n['y'])},{kc},{fi_s},{m_s}"
        eff = n.get("effect", "")
        if not eff:
            nrows.append(head if not nm else f"{head}\t{nm}")
        else:
            tc = _TIER_CODE[n["effect_tier"]]
            hdao_list = n.get("host_dao", [wid])
            hdao_s = "" if hdao_list == [wid] else ",".join(hdao_list)
            closes = n.get("closes", "")
            rivals = ",".join(n.get("rivals", []))
            c_tags, r_tags = CAPSTONE_TAGS.get((wid, eff), ([], []))
            tag_s = "" if (not c_tags and not r_tags) else f"{','.join(c_tags)}|{','.join(r_tags)}"
            if tag_s:
                nrows.append(f"{head}\t{nm}\t{eff}\t{tc}\t{hdao_s}\t{closes}\t{rivals}\t{tag_s}")
            elif closes or rivals or hdao_s:
                nrows.append(f"{head}\t{nm}\t{eff}\t{tc}\t{hdao_s}\t{closes}\t{rivals}")
            else:
                nrows.append(f"{head}\t{nm}\t{eff}\t{tc}")

    nc = len(w["nodes"])
    fwd: list[list[str]] = [[] for _ in range(nc)]
    for u, v in w["edges"]:
        a, b = (u, v) if u < v else (v, u)
        fwd[a].append(str(b))
    edges_pack = ";".join(",".join(row) for row in fwd)

    return {
        "id": wid,
        "name": w["name"],
        "title": w["title"],
        "gloss": w["gloss"],
        "summary": w["summary"],
        "category": w["category"],
        "accent": w["accent"],
        "req": w["req"],
        "silhouette": w["silhouette"],
        "theme_stats": w["theme_stats"],
        "facets": facets_out,
        "start_id": w["start_id"],
        "road_name": road_name,
        "node_count": nc,
        "edge_count": len(w["edges"]),
        "mods_pack": "\n".join(mod_pal),
        "nodes_pack": "\n".join(nrows),
        "edges_pack": edges_pack,
    }


def build_catalog() -> dict[str, Any]:
    ways = [_build_way(spec) for spec in sorted(WAY_SPECS, key=lambda s: s["id"])]
    # Wire symmetric rival references ("<way_id>:<node_id>")
    cap_lookup: dict[tuple[str, str], dict[str, Any]] = {}
    for w in ways:
        for n in w["nodes"]:
            if n["kind"] == "capstone":
                cap_lookup[(w["id"], n["effect"])] = n
    for (wa, ea), (wb, eb) in RIVAL_PAIRS:
        na = cap_lookup[(wa, ea)]
        nb = cap_lookup[(wb, eb)]
        ref_b = f"{wb}:{nb['id']}"
        ref_a = f"{wa}:{na['id']}"
        na.setdefault("rivals", [])
        nb.setdefault("rivals", [])
        if ref_b not in na["rivals"]:
            na["rivals"].append(ref_b)
        if ref_a not in nb["rivals"]:
            nb["rivals"].append(ref_a)
    for w in ways:
        for n in w["nodes"]:
            if "rivals" in n:
                n["rivals"].sort()
    return {
        "schema_version": SCHEMA_VERSION,
        "baseline": BASELINE,
        "constants": CONSTANTS,
        "ways": [pack_way(w) for w in ways],
    }


def serialize_catalog(data: dict[str, Any]) -> str:
    """Compact deterministic pure-JSON serialization for readable diffs and minimal load size."""
    lines = [
        "{",
        f'  "schema_version": {json.dumps(data["schema_version"])},',
        f'  "baseline": {json.dumps(data["baseline"])},',
        f'  "constants": {json.dumps(data["constants"], ensure_ascii=False, separators=(", ", ": "))},',
        '  "ways": [',
    ]
    ways = data["ways"]
    way_keys = (
        "id", "name", "title", "gloss", "summary", "category", "accent", "req", "silhouette",
        "theme_stats", "facets", "start_id", "road_name", "node_count", "edge_count",
        "mods_pack", "nodes_pack", "edges_pack",
    )
    for wi, w in enumerate(ways):
        lines.append("    {")
        for ki, k in enumerate(way_keys):
            comma = "," if ki + 1 < len(way_keys) else ""
            lines.append(f'      "{k}": {json.dumps(w[k], ensure_ascii=False, separators=(",", ":"))}{comma}')
        wcomma = "," if wi + 1 < len(ways) else ""
        lines.append(f"    }}{wcomma}")
    lines.append("  ]")
    lines.append("}")
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Export assets/data/dao.json deterministically.")
    parser.add_argument("--check", action="store_true", help="Verify assets/data/dao.json matches generated output without writing.")
    parser.add_argument("--out", default=OUT_PATH, help="Output path (default: assets/data/dao.json).")
    args = parser.parse_args()

    catalog = build_catalog()
    text = serialize_catalog(catalog)

    if args.check:
        if not os.path.exists(args.out):
            print(f"FAIL: {args.out} does not exist.", file=sys.stderr)
            return 1
        existing = open(args.out, encoding="utf-8").read()
        if existing != text:
            print(f"FAIL: {args.out} is out of date; re-run export_dao.py.", file=sys.stderr)
            return 1
        print(f"OK: {args.out} is deterministic and up-to-date ({len(catalog['ways'])} Ways, {len(text.encode('utf-8'))} bytes).")
    else:
        os.makedirs(os.path.dirname(args.out), exist_ok=True)
        with open(args.out, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
        total_nodes = sum(int(w.get("node_count", len(w.get("nodes", [])))) for w in catalog["ways"])
        print(f"Wrote {args.out}: {len(catalog['ways'])} Ways, {total_nodes} nodes, {len(text.encode('utf-8'))} bytes.")

    # Run lint_dao.py if present alongside export_dao.py
    lint_path = os.path.join(HERE, "lint_dao.py")
    if os.path.exists(lint_path):
        sys.path.insert(0, HERE)
        import lint_dao  # type: ignore
        errors, summary = lint_dao.lint_catalog(catalog)
        if errors:
            for err in errors:
                print(f"LINT ERROR: {err}", file=sys.stderr)
            return 1
        print(f"LINT PASS: {summary}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
