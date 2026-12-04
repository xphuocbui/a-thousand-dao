#!/usr/bin/env python3
"""Deterministic exporter for Milestone 3 The Way (Đạo) — assets/data/dao.json.

Produces one flat-indexed top-level pure-JSON file (`schema_version: 1`, `baseline: "m3-alpha-1"`)
using the exact 94-Way production schema (ADR-0016 Decision 1), scoped to the 24 live flagship
Ways (12 Alpha Ways including `kiem` Sword pilot v2 at exact 158 nodes + 12 Wave 2 Flagship Cast
Ways: `bang`, `cam`, `dan`, `hoa_paint`, `hon_don`, `ky_craft`, `nhan_qua`, `thu`, `thu_keep`,
`tieu_dao`, `tran_array`, `vo_vi`, providing 15 open Ways >= `dao_open_min`).

Each Way is authored with its own distinct planar silhouette (dao.md Rule 1 — never reusing an
outline), 5 named facets from `design/dao-ways/*.md` and `tools/design/dao_do_rework/regions/dao_sword.py`,
Modifier System Formulas C exact W pricing (Locked Ruling A1: `dao_node_cost = 2`, `dao_premium = 1.0`,
`W_small = 2.4 W ± 20%`, `W_notable = 16.0 W ± 20%`, priced mean >= 1.86 W/pt), and zero crossings.

Usage:
  python -I tools/design/dao/export_dao.py                          # write assets/data/dao.json and lint it
  python -I tools/design/dao/export_dao.py --check                  # verify assets/data/dao.json matches deterministically + lint
  python -I tools/design/dao/export_dao.py --only-module wave3_foo  # dry-run build + lint one wave module (no write)
"""
from __future__ import annotations

import argparse
import collections
from contextlib import contextmanager
import glob
import importlib.util
import inspect
import json
import math
import os
import sys
from typing import Any, Callable, Iterator

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_PATH = os.path.join(ROOT, "assets", "data", "dao.json")
WAVES_DIR = os.path.join(HERE, "waves")
PATTERNS_DIR = os.path.join(HERE, "patterns")

import pattern_shapes  # noqa: E402
import silhouette_lib  # noqa: E402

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

# Canonical R8 Pre-Fight Preparation Choice fallback definitions (`_shared-rules-decisions.md` R8;
# read by DaoWay.prep_choice_catalog() when `combat_engine.json["PREP_CHOICES"]` is absent).
PREP_CHOICES: list[dict[str, Any]] = [
    {
        "id": "hoang_tuyen_depth",
        "way": "hoang_tuyen",
        "requires_effect": "Descend",
        "allowed_situations": ["foreseen", "ambush"],
        "mode": "int_range",
        "min": 0,
        "max": 9,
        "default": 0,
    },
    {
        "id": "hoang_tuyen_lantern",
        "way": "hoang_tuyen",
        "requires_effect": "Lantern of Souls",
        "allowed_situations": ["foreseen", "ambush"],
        "mode": "int_range",
        "min": 0,
        "max": 5,
        "cap_raise_effect": "Ninefold Lantern",
        "cap_raise_max": 9,
        "default": 0,
    },
    {
        "id": "thien_vows",
        "way": "thien",
        "requires_effect": "Vows",
        "allowed_situations": ["foreseen"],
        "mode": "multi",
        "max_picks": 3,
        "cap_raise_effect": "The Mind Does Not Move",
        "cap_raise_max": 4,
        "options": [
            "no_fire", "no_healing", "max_two_arts", "no_escape",
            "no_talismans", "no_pills", "no_extra_artifacts", "no_curses",
        ],
        "default": [],
    },
    {
        "id": "thien_dao_rule",
        "way": "thien_dao",
        "requires_effect": "Heaven's Rule",
        "allowed_situations": ["foreseen", "ambush"],
        "mode": "multi",
        "max_picks": 1,
        "cap_raise_effect": "You Are the Law in This Fight",
        "cap_raise_max": 2,
        "options": ["no_mending", "measured_stacks", "measured_haste", "no_refusal"],
        "default": ["no_mending"],
    },
    {
        "id": "thien_dao_law",
        "way": "thien_dao",
        "requires_effect": "Rewrite a Law",
        "allowed_situations": ["foreseen", "ambush"],
        "mode": "single",
        "max_picks": 1,
        "options": ["cooldown_min", "soul_lockout", "trigger_depth", "cleanse_share", "stack_cap"],
        "default": "cooldown_min",
    },
    {
        "id": "kiep_trials",
        "way": "kiep",
        "requires_effect": "Court Disaster",
        "allowed_situations": ["foreseen"],
        "mode": "multi",
        "max_picks": 3,
        "cap_raise_effect": "Walk Into the Storm",
        "cap_raise_max": 5,
        "min_picks_effect": "Walk Into the Storm",
        "min_picks_foreseen": 1,
        "options": ["half_qi", "no_wards", "seventy_hp", "foe_buffs", "no_pills", "realm_up"],
        "default": [],
    },
    {
        "id": "ti_webs",
        "way": "ti",
        "requires_effect": "Webs",
        "allowed_situations": ["foreseen", "ambush"],
        "blind_effect": "Quick Web",
        "blind_max": 1,
        "mode": "int_range",
        "min": 0,
        "max": 3,
        "cap_raise_effect": "Every Thread Leads to You",
        "cap_raise_max": 6,
        "default": 3,
    },
    {
        "id": "vuc_rules",
        "way": "vuc",
        "requires_effect": "Domain Rules",
        "allowed_situations": ["foreseen", "ambush", "blind"],
        "mode": "multi",
        "max_picks": 2,
        "cap_raise_effects": ["Third Rule", "Within My Domain, I Decide"],
        "cap_raise_max": 3,
        "options": ["no_evade", "heavy_air", "lords_stacks", "silent_ground", "bright_ground"],
        "default": ["bright_ground", "heavy_air"],
    },
    {
        "id": "hoang_decree",
        "way": "hoang",
        "requires_effect": "Decree",
        "allowed_situations": ["foreseen"],
        "ambush_effect": "Quick Decree",
        "mode": "multi",
        "max_picks": 1,
        "cap_raise_effect": "Son of Heaven",
        "cap_raise_max": 2,
        "options": ["no_haste", "no_mercy", "no_retreat", "kneel"],
        "default": ["no_haste"],
    },
    {
        "id": "ma_sacrifice",
        "way": "ma",
        "requires_effect": "Blood Sacrifice",
        "allowed_situations": ["foreseen"],
        "mode": "multi",
        "max_picks": 1,
        "cap_raise_effect": "The Price Is Paid Later",
        "cap_raise_max": 2,
        "options": ["hp_20", "hp_10_small", "life_3m", "creature"],
        "default": [],
    },
    {
        "id": "luan_hoi_path",
        "way": "luan_hoi",
        "requires_effect": "The Wheel Turns",
        "allowed_situations": ["foreseen", "ambush"],
        "mode": "int_range",
        "min": 0,
        "max": 5,
        "default": 0,
    },
    {
        "id": "ky_go_sacrifice",
        "way": "ky_go",
        "requires_effect": "Sacrifice",
        "allowed_situations": ["foreseen", "ambush"],
        "mode": "int_range",
        "min": -1,
        "max": 15,
        "default": -1,
    },
    {
        "id": "hoa_paint_ground",
        "way": "hoa_paint",
        "requires_effect": "Unroll the Landscape",
        "allowed_situations": ["foreseen", "ambush"],
        "mode": "multi",
        "max_picks": 1,
        "cap_raise_effect": "The Painted World",
        "cap_raise_to": 2,
        "options": ["forest", "water_ground", "mountain", "mist_ground"],
        "default": [],
    },
]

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
for _t in ("bang", "phong", "loi", "quang", "am", "hon_don", "poison", "pierce", "lock", "cleanse", "escape", "body_shield", "burn", "bleed", "qi_disruption"):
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
    "element_affinity_pct": (1.3, 0.1, 1, "weapon"),
    "than_thuc_cost_pct": (0.8, 0.1, -1, None),
    "formation_power_pct": (1.0, 0.1, 1, None),
    "formation_upkeep_pct": (0.15, 0.1, -1, None),
    "pill_effect_pct": (1.0, 0.1, 1, None),
    "pill_quality_chance": (1.0, 0.1, 1, None),
    "talisman_power_pct": (0.7, 0.1, 1, None),
    "talisman_ink_pct": (0.15, 0.1, -1, None),
    "talisman_keep_pct": (0.3, 0.1, 1, None),
    "talisman_success": (2.0, 0.1, 1, None),
    "companion_power_pct": (0.4, 0.1, 1, None),
    "companion_speed_pct": (0.4, 0.1, 1, "companion"),
    "companion_health_pct": (0.6, 0.1, 1, "companion"),
    "cast_ward_duration_pct": (0.5, 0.1, 1, "ward"),
    "escape_pct": (1.0, 0.1, 1, None),
    "stealth": (1.5, 0.1, 1, None),
    "co_duyen_pct": (0.3, 0.1, 1, None),
    "travel_speed_pct": (0.3, 0.1, 1, None),
    "cultivation_speed_pct": (2.2, 0.1, 1, None),
    "lifespan_pct": (3.0, 0.1, 1, None),
    "tam_ma_resist_pct": (1.5, 0.1, 1, None),
    "dan_doc_resist_pct": (1.6, 0.1, 1, None),
    "alchemy_success": (2.7, 0.1, 1, None),
    "refining_success": (2.0, 0.1, 1, None),
    "refine_grade_chance": (1.5, 0.1, 1, None),
    "taming_chance": (1.0, 0.1, 1, None),
    "mission_income_pct": (0.7, 0.1, 1, None),
    "herb_growth_pct": (0.9, 0.1, 1, None),
    "ngo_tinh": (5.0, 0.01, 1, None),
    "khi_van": (5.0, 0.01, 1, None),
    "dao_tam": (3.0, 0.01, 1, None),
}
_BASE_TIER: dict[str, str] = dict(TIER)
_BASE_STAT_PRICES: dict[str, tuple[float, float, int, str | None]] = dict(STAT_PRICES)


@contextmanager
def _with_extra_pricing(
    stat_prices_extra: dict[str, tuple[float, float, int, str | None]] | None = None,
    tier_extra: dict[str, str] | None = None,
) -> Iterator[None]:
    """Temporarily merge additive wave STAT_PRICES_EXTRA / TIER_EXTRA and restore cleanly."""
    if not stat_prices_extra and not tier_extra:
        yield
        return
    saved_tier = dict(TIER)
    saved_prices = dict(STAT_PRICES)
    try:
        if tier_extra:
            for tag, tier_val in tier_extra.items():
                if tier_val not in MULT:
                    raise ValueError(f"TIER_EXTRA[{tag!r}]: unknown tier {tier_val!r} (valid: {sorted(MULT)})")
                if tag in TIER and TIER[tag] != tier_val:
                    raise ValueError(f"TIER_EXTRA[{tag!r}]: conflicts with existing tier {TIER[tag]!r} != {tier_val!r}")
                TIER[tag] = tier_val
        if stat_prices_extra:
            for stat, spec_val in stat_prices_extra.items():
                norm = tuple(spec_val)
                if len(norm) != 4:
                    raise ValueError(f"STAT_PRICES_EXTRA[{stat!r}]: expected 4-tuple (price, grid, direction, implied_tag)")
                if stat in STAT_PRICES and STAT_PRICES[stat] != norm:
                    raise ValueError(f"STAT_PRICES_EXTRA[{stat!r}]: conflicts with existing pricing {STAT_PRICES[stat]!r} != {norm!r}")
                STAT_PRICES[stat] = norm  # type: ignore[assignment]
        yield
    finally:
        TIER.clear()
        TIER.update(saved_tier)
        STAT_PRICES.clear()
        STAT_PRICES.update(saved_prices)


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

SHAPES.update(pattern_shapes.EXTRA_SHAPES)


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
                if eff.get("art"):
                    extra = {"art": eff["art"]}
                    if eff.get("rule"):
                        extra["rule"] = eff["rule"]
                else:
                    extra = {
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


def _art(name: str, art_id: str, rule: str = "") -> dict[str, Any]:
    return {"name": name, "art": art_id, "rule": rule}


def _cap(facet: str, name: str, key: str, tier: str, rule: str, closes: str) -> dict[str, Any]:
    return {"facet": facet, "name": name, "effect": key, "tier": tier, "rule": rule, "closes": closes}


# Public aliases for wave modules under tools/design/dao/waves/
eff = _eff
art = _art
cap = _cap
rot = _rot
place_local = _place_local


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
    # ---- Wave 2: +12 Flagship Cast Ways (24 live Ways total) ----
    # 13. Băng Đạo (Ice variant >= 30) — silhouette: glacier_crystal (angled crystalline frost crown)
    {
        "id": "bang",
        "name": "Băng Đạo",
        "title": "Băng Tâm",
        "gloss": "Ice — Ice Heart",
        "summary": "Cost-locking Ice debuff stacks, layered Glacier ward shields, Frozen Clock timer delays, and Cold shatter bursts.",
        "category": "element",
        "accent": "#7ED6F5",
        "req": {"variants": {"bang": 30}},
        "silhouette": "glacier_crystal",
        "origin": (-4.0, -2.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "j1_r": 4.0,
        "j2_r": 8.0,
        "j2_bend": [-6.0, -3.0, 0.0, 3.0, 6.0],
        "road_name": "Băng Lộ",
        "road_spec": [("stack_effect_pct", ["bang", "debuff"], 2.0)],
        "start_name": "Kiến Băng Tâm (Glimpse of Ice)",
        "theme_stats": [
            "attack_pct", "body_shield_pct", "cast_ward_duration_pct", "crit_damage_pct",
            "defense_pct", "escape_pct", "evade_pct", "khi_huyet_pct", "resist_pct",
            "resist_pen_pct", "stack_duration_pct", "stack_effect_pct", "status_duration_pct",
            "status_resist_pct", "tam_ma_resist_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "suong_gia", "name": "Sương Giá", "gloss": "Frost", "angle_deg": -42.0,
                "shapes": ("snowflake", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Sương Khí", "small": [("attack_pct", ["cold"], 1.2), ("resist_pen_pct", ["cold"], 0.8)],
                "notables": [
                    ("Sương Muối (Hoarfrost)", [("attack_pct", ["cold"], 2.0)]),
                    ("Rét Cắt (Biting Cold)", [("resist_pen_pct", ["cold"], 2.0)]),
                    ("Băng Đen (Black Ice)", [("crit_damage_pct", ["cold"], 2.0)]),
                ],
                "major": _eff("Băng Toái (Ice Shatter)", "Ice Shatter", "major", "Every 6 s, your next Cold hit on a target bearing 25+ Ice stacks consumes 15 for L5 +3 per stack (+45)."),
                "minors": [
                    _eff("Đống Thương (Frostbite)", "Frostbite", "minor", "Your Cold hits apply 1 Ice stack per 2% target max health dealt for 6 pulses (cap 5)."),
                    _eff("Giòn (Brittle)", "Brittle", "minor", "Targets bearing 15+ Ice stacks take L5 +10 from your Physical hits."),
                ],
            },
            {
                "id": "bang_the", "name": "Băng Thể", "gloss": "Ice Body", "angle_deg": -6.0,
                "shapes": ("window", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Băng Cốt", "small": [("body_shield_pct", [], 1.0), ("resist_pct", ["cold"], 1.0)],
                "notables": [
                    ("Da Băng (Ice Skin)", [("body_shield_pct", [], 2.0)]),
                    ("Huyết Đông (Winter Blood)", [("resist_pct", ["cold"], 2.0)]),
                    ("Cốt Pha Lê (Glass Bones)", [("body_shield_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                ],
                "major": _eff("Băng Giáp (Ice Armour)", "Ice Armour", "major", "Each pulse your body shield regains 0.1% max health per Ice stack on the foe (cap 3% per pulse)."),
                "minors": [
                    _eff("Hàn Phản (Cold Retort)", "Cold Retort", "minor", "When a hit breaks your body shield, apply 6 Ice stacks to the attacker for 8 pulses."),
                    _eff("Huyết Lạnh (Chilled Blood)", "Chilled Blood", "minor", "Burn damage ticks on you are 25% weaker."),
                ],
            },
            {
                "id": "dong_ket", "name": "Đông Kết", "gloss": "Freezing", "angle_deg": 30.0,
                "shapes": ("hourglass", "lollipop", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Đông Khí", "small": [("stack_duration_pct", ["bang", "debuff"], 1.2), ("stack_effect_pct", ["bang", "debuff"], 0.8)],
                "notables": [
                    ("Đóng Băng Sâu (Deep Freeze)", [("stack_duration_pct", ["bang", "debuff"], 2.0)]),
                    ("Khóa Băng (Ice Lock)", [("stack_effect_pct", ["bang", "debuff"], 2.0)]),
                    ("Tan Chậm (Slow Thaw)", [("stack_duration_pct", ["bang", "debuff"], 1.0), ("attack_pct", ["cold"], 1.0)]),
                ],
                "major": _eff("Đông Kết (Frozen Clock)", "Frozen Clock", "major", "Each pulse a target bears 30+ Ice stacks, its next art timer is delayed 0.4 s (0.8 s at 60+, with falloff)."),
                "minors": [
                    _eff("Hàn Lưu (Lingering Chill)", "Lingering Chill", "minor", "Ice batches applied to a target already bearing 20+ Ice stacks last 2 pulses longer."),
                    _eff("Tức Đông (Frozen Breath)", "Frozen Breath", "minor", "Each pulse the foe's linh lực sits below 30%, apply 5 Ice stacks for 8 pulses."),
                ],
            },
            {
                "id": "bang_xuyen", "name": "Băng Xuyên", "gloss": "Glacier", "angle_deg": 66.0,
                "shapes": ("coin", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Băng Tầng", "small": [("defense_pct", [], 1.0), ("ward_efficiency_pct", [], 1.0)],
                "notables": [
                    ("Thềm Băng (Ice Shelf)", [("ward_efficiency_pct", [], 2.0)]),
                    ("Băng Tầng (Layered Ice)", [("defense_pct", [], 2.0)]),
                    ("Băng Cổ (Ancient Ice)", [("cast_ward_duration_pct", [], 1.0), ("ward_efficiency_pct", [], 1.0)]),
                ],
                "major": _eff("Băng Xuyên (Glacier)", "Glacier", "major", "Slotted wards gain a 2% max-linh-lực shield restored every 6 s (every 3 s while foe bears 20+ Ice)."),
                "minors": [
                    _eff("Hàn Phí (Cold Bill)", "Cold Bill", "minor", "When an enemy hit is fully stopped by your wards, apply 2 Ice stacks to the attacker for 6 pulses."),
                    _eff("Tan Chậm Rãi (Slow Melt)", "Slow Melt", "minor", "Your cast wards last 25% longer."),
                ],
            },
            {
                "id": "tuyet_roi", "name": "Tuyết Rơi", "gloss": "Snowfall", "angle_deg": 102.0,
                "shapes": ("lens", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tuyết Khí", "small": [("tam_ma_resist_pct", [], 1.0), ("escape_pct", [], 1.0)],
                "notables": [
                    ("Tuyết Lặng (Quiet Snow)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Trắng Xóa (White-Out)", [("escape_pct", [], 2.0)]),
                    ("Tuyết Phủ (Snow Cover)", [("evade_pct", [], 1.0), ("status_resist_pct", [], 1.0)]),
                ],
                "major": _eff("Băng Tâm (Ice Heart)", "Ice Heart", "major", "Immune to Silence and Sealed Meridian; Cold hits on a foe who has struck you gain +10 pp crit chance."),
                "minors": [
                    _eff("Tuyết Câm (White Silence)", "White Silence", "minor", "Your first hit each fight applies 10 Ice stacks for 8 pulses."),
                    _eff("Dấu Chân Lấp (Footprints Filled)", "Footprints Filled", "minor", "Your escape art ignores pursuer tags (+12 pp escape chance)."),
                ],
            },
        ],
        "capstones": [
            _cap("dong_ket", "Thiên Địa Đóng Băng (The World Stops)", "The World Stops", "keystone",
                 "At 80+ Ice stacks on a target, delay all its art timers by 2 s (once per 15 s).",
                 "Your arts deal 30% less hit damage (L2 -30)."),
            _cap("suong_gia", "Hàn Tâm (Heart of Ice)", "Heart of Ice", "keystone",
                 "Your Ice batches never expire while the target is below 50% linh lực.",
                 "You gain no Water buff stacks."),
            _cap("bang_xuyen", "Vĩnh Băng (Eternal Glacier)", "Eternal Glacier", "keystone",
                 "Your ward shields do not break: past 0 they keep stopping 25% of what they stopped.",
                 "Your linh lực regeneration is 0."),
            _cap("dong_ket", "Tuyệt Đối Linh Độ (Absolute Zero)", "Absolute Zero", "enabler",
                 "Your Ice stacks on a foe also raise the drain bills its wards pay against your hits and ticks.",
                 "Your Ice stacks' art-cost raise on that foe is halved."),
        ],
    },
    # 14. Cầm Đạo (open #7) — silhouette: zither_harp (sweeping arched harp curving up-right)
    {
        "id": "cam",
        "name": "Cầm Đạo",
        "title": "Thiên Lại",
        "gloss": "Music — the Pipes of Heaven",
        "summary": "Resonance streaks, Force-and-Soul zither cadence, War Drum companion tempo, calming flutes, and timed Silence.",
        "category": "arts",
        "accent": "#E6A8D7",
        "req": {},
        "silhouette": "zither_harp",
        "origin": (-6.0, -4.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "j1_r": 4.1,
        "j2_r": 8.1,
        "j2_bend": [-6.0, -3.0, 0.0, 3.0, 6.0],
        "road_name": "Cầm Lộ",
        "road_spec": [("attack_pct", ["force"], 2.0)],
        "start_name": "Kiến Thiên Lại (Glimpse of Music)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "companion_power_pct", "companion_speed_pct",
            "crit_damage_pct", "khi_huyet_pct", "soul_res_pct", "status_duration_pct",
            "tam_ma_resist_pct", "than_thuc_pct", "x_soul",
        ],
        "facets": [
            {
                "id": "cam_day", "name": "Cầm", "gloss": "The Zither", "angle_deg": -18.0,
                "shapes": ("lens", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Cầm Huyền", "small": [("attack_pct", ["force"], 1.2), ("than_thuc_pct", [], 0.8)],
                "notables": [
                    ("Bảy Dây (Seven Strings)", [("attack_pct", ["force"], 2.0)]),
                    ("Dây Tơ (Silk Strings)", [("than_thuc_pct", [], 2.0)]),
                    ("Cổ Cầm (Ancient Zither)", [("x_soul", [], 2.0)]),
                ],
                "major": _eff("Huyền Âm Nhiếp Hồn (Strings of the Soul)", "Strings of the Soul", "major", "Every 3rd Force hit applies 1 Slackened Soul stack; soul parts gain +2% x_soul per 5 Resonance (cap +8%)."),
                "minors": [
                    _art("Thiên Lại Khúc (Song of Heaven's Pipes)", "song-of-heavens-pipes", "Way art (70% Force + 30% Soul, 8% linh lực, 6 s cd, +3 Resonance rider)."),
                    _eff("Lên Dây (Tuning)", "Tuning", "minor", "You start each fight with 5 Resonance."),
                ],
            },
            {
                "id": "chien_co", "name": "Chiến Cổ", "gloss": "The War Drum", "angle_deg": 18.0,
                "shapes": ("coin", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Cổ Nhịp", "small": [("companion_power_pct", [], 1.2), ("art_speed_pct", [], 0.8)],
                "notables": [
                    ("Trống Trận (War Drum)", [("companion_power_pct", [], 2.0)]),
                    ("Nhịp Hành Quân (Marching Beat)", [("art_speed_pct", [], 2.0)]),
                    ("Da Trống (Drum Skin)", [("khi_huyet_pct", [], 1.0), ("companion_speed_pct", [], 1.0)]),
                ],
                "major": _eff("Lôi Cổ (Beat the Drum)", "Beat the Drum", "major", "Every second art you fire triggers an extra companion strike (once per 2 s)."),
                "minors": [
                    _eff("Hiệu Triệu (Rally)", "Rally", "minor", "Your companion's power share rises by +5%."),
                    _eff("Hồi Trống (Drum Roll)", "Drum Roll", "minor", "After 3 companion hits in 4 s, your next art deals L5 +15."),
                ],
            },
            {
                "id": "tieu", "name": "Tiêu", "gloss": "The Flute", "angle_deg": 54.0,
                "shapes": ("theta", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tiêu Thanh", "small": [("tam_ma_resist_pct", [], 1.0), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Sáo Trúc (Bamboo Flute)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Nốt Dài (Long Note)", [("status_duration_pct", [], 2.0)]),
                    ("Tiêu Trăng (Moon Flute)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": _eff("Tiêu Tĩnh (Flute of Calm)", "Flute of Calm", "major", "While you fired an art in the last 3 s, strip 1 stack per pulse from the foe's growing counters and buffs."),
                "minors": [
                    _eff("Khúc Êm (Soothing Air)", "Soothing Air", "minor", "Heart demon gained from fights is 20% lower."),
                    _eff("Ru (Lull)", "Lull", "minor", "While holding 10+ Resonance, your hits apply 1 Slowed Time stack for 3 pulses."),
                ],
            },
            {
                "id": "cong_huong", "name": "Cộng Hưởng", "gloss": "Resonance", "angle_deg": 90.0,
                "shapes": ("concentric", "outer_arrow", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Vang Âm", "small": [("attack_pct", [], 1.2), ("art_speed_pct", [], 0.8)],
                "notables": [
                    ("Sảnh Vang (Echoing Hall)", [("attack_pct", [], 2.0)]),
                    ("Hòa Âm (Harmony)", [("art_speed_pct", [], 2.0)]),
                    ("Bội Âm (Overtone)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": _eff("Cộng Hưởng (Resonance)", "Resonance", "major", "Consecutive art hits build Resonance (cap 20): L5 +2 each; decays by 1/s after 3 s idle."),
                "minors": [
                    _eff("Giữ Nốt (Sustain the Note)", "Sustain the Note", "minor", "Resonance holds for 5 s without a counting hit before decaying."),
                    _eff("Cao Trào (Crescendo)", "Crescendo", "minor", "At 20 Resonance, your next hit crits for certain and Resonance drops to 10."),
                ],
            },
            {
                "id": "vo_thanh", "name": "Vô Thanh", "gloss": "Silence", "angle_deg": 126.0,
                "shapes": ("eye", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tĩnh Âm", "small": [("status_duration_pct", ["curse"], 1.0), ("x_soul", [], 1.0)],
                "notables": [
                    ("Im Lặng (Hush)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Vô Âm (Soundless)", [("x_soul", [], 2.0)]),
                    ("Không Khí Tĩnh (Still Air)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": _eff("Đại Âm Hi Thanh (The Great Sound Is Silent)", "The Great Sound Is Silent", "major", "Every 10 s Silence the foe for 2 pulses; while Silenced its arts cost 20% more."),
                "minors": [
                    _eff("Nghỉ Nhịp (Rest)", "Rest", "minor", "Your first Silence each fight lasts 1 pulse longer."),
                    _eff("Lặng Ngân (Ringing Silence)", "Ringing Silence", "minor", "While the foe is Silenced, your hits gain +2 Resonance instead of decaying."),
                ],
            },
        ],
        "capstones": [
            _cap("cong_huong", "Khúc Định Thắng Bại (The Song Decides the Fight)", "The Song Decides the Fight", "keystone",
                 "Resonance's cap rises from 20 to 40.",
                 "A hit of a different form tag resets Resonance to 0."),
            _cap("cam_day", "Thiên Lại (Pipes of Heaven)", "Pipes of Heaven", "keystone",
                 "Song of Heaven's Pipes fires every 4 s with double Force-Soul harmonic power.",
                 "You cannot slot any other damaging art."),
            _cap("chien_co", "Vạn Cổ Tề Minh (Ten-Thousand-Drum Charge)", "Ten-Thousand-Drum Charge", "keystone",
                 "Beat the Drum fires on every art (once per 1 s).",
                 "Your own hits deal 25% less (L2 -25)."),
        ],
    },
    # 15. Đan Đạo (Wood or Fire >= 30) — silhouette: alchemy_cauldron (tripod cauldron: 3 plumes up, 2 legs down)
    {
        "id": "dan",
        "name": "Đan Đạo",
        "title": "Cửu Chuyển",
        "gloss": "Alchemy — the Nine Turnings",
        "summary": "Combat pill belts, thriving spirit fields, thrown Cold/Poison/Fire pills, spirit cuisine, and cleansing medicine.",
        "category": "craft",
        "accent": "#E8B84B",
        "req": {"elements_any": {"moc": 30, "hoa": 30}},
        "silhouette": "alchemy_cauldron",
        "origin": (0.0, 1.0),
        "ring_bridge": [(0, 1), (1, 2), (0, 3), (2, 4)],
        "j1_r": 3.9,
        "j2_r": 7.5,
        "j2_bend": [8.0, 0.0, -8.0, -6.0, 6.0],
        "road_name": "Đan Lộ",
        "road_spec": [("alchemy_success", [], 2.0)],
        "start_name": "Kiến Cửu Chuyển (Glimpse of Alchemy)",
        "theme_stats": [
            "alchemy_success", "attack_pct", "dan_doc_resist_pct", "healing_pct",
            "health_regen_pct", "herb_growth_pct", "khi_huyet_pct", "pill_effect_pct",
            "pill_quality_chance", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "dan_lo", "name": "Đan Lô", "gloss": "The Furnace", "angle_deg": -44.0,
                "shapes": ("concentric", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Đan Hỏa Khí", "small": [("alchemy_success", [], 1.0), ("pill_effect_pct", [], 1.0)],
                "notables": [
                    ("Lửa Đều (Steady Fire)", [("alchemy_success", [], 2.0)]),
                    ("Đan Mạnh (Potent Pill)", [("pill_effect_pct", [], 2.0)]),
                    ("Mây Đan (Pill Cloud)", [("dan_doc_resist_pct", [], 1.0), ("pill_quality_chance", [], 1.0)]),
                ],
                "major": _eff("Đai Đan (Pill Belt)", "Pill Belt", "major", "Carry up to 3 combat pills in free pill slots that fire at your chosen guard."),
                "minors": [
                    _eff("Tay Lò Đan (Furnace Hand)", "Furnace Hand", "minor", "Pills you brew have a 1-in-5 chance for +1 quality step."),
                    _eff("Mẻ Đôi (Double Batch)", "Double Batch", "minor", "Brewing yields +1 extra pill 1 time in 3."),
                ],
            },
            {
                "id": "linh_dien", "name": "Linh Điền", "gloss": "Spirit Fields", "angle_deg": 0.0,
                "shapes": ("theta", "lollipop", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Điền Khí", "small": [("herb_growth_pct", [], 1.3), ("alchemy_success", [], 0.7)],
                "notables": [
                    ("Tay Xanh (Green Thumb)", [("herb_growth_pct", [], 2.0)]),
                    ("Đất Màu (Rich Soil)", [("herb_growth_pct", [], 1.0), ("alchemy_success", [], 1.0)]),
                    ("Suối Linh (Spirit Spring)", [("herb_growth_pct", [], 1.2), ("pill_quality_chance", [], 0.8)]),
                ],
                "major": _eff("Linh Điền (Spirit Fields)", "Spirit Fields", "major", "Your fields gain +30% herb growth and each plot may grow 2 herbs at once."),
                "minors": [
                    _eff("Mới Hái (Fresh Picked)", "Fresh Picked", "minor", "Herbs used within a month of harvest grant +10% pill effect."),
                    _eff("Lợi Ruộng (Field Income)", "Field Income", "minor", "Your spirit fields sell surplus herbs for spirit stones each season."),
                ],
            },
            {
                "id": "han_dan", "name": "Hàn Đan", "gloss": "Cold Pill", "angle_deg": 44.0,
                "shapes": ("snowflake", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Hàn Đan Khí", "small": [("attack_pct", ["cold"], 1.0), ("pill_effect_pct", [], 1.0)],
                "notables": [
                    ("Đan Sương (Frost Pill)", [("attack_pct", ["cold"], 2.0)]),
                    ("Thuốc Mát (Cooling Draught)", [("pill_effect_pct", [], 2.0)]),
                    ("Máu Mát (Calm Blood)", [("dan_doc_resist_pct", [], 2.0)]),
                ],
                "major": _eff("Ném Đan (Thrown Pill)", "Thrown Pill", "major", "Every 8 s throw a combat pill for zero linh lực applying 6 Ice, Poison, or Burn stacks for 6 pulses."),
                "minors": [
                    _eff("Đầu Mát (Cool Head)", "Cool Head", "minor", "Pill toxicity gained from cold pills is 50% lower."),
                    _eff("Giữ Lạnh (Frost-Kept)", "Frost-Kept", "minor", "Pills you carry do not lose potency over time."),
                ],
            },
            {
                "id": "linh_thien", "name": "Linh Thiện", "gloss": "Spirit Food", "angle_deg": -132.0,
                "shapes": ("coin", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thiện Khí", "small": [("healing_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Bữa No (Hearty Meal)", [("khi_huyet_pct", [], 2.0)]),
                    ("Nấu Khéo (Fine Cooking)", [("healing_pct", [], 2.0)]),
                    ("Yến Tiệc (Banquet)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": _eff("Linh Thiện (Spirit Feast)", "Spirit Feast", "major", "Cook spirit meals granting 7-day +5% stat buffs; hold up to 2 meal buffs at once."),
                "minors": [
                    _eff("Nếm Thử (Taste Test)", "Taste Test", "minor", "Spirit food buffs are 25% stronger."),
                    _eff("No Đủ (Well Fed)", "Well Fed", "minor", "With a meal buff active, heart demon decays by 1 each week."),
                ],
            },
            {
                "id": "y_dao", "name": "Y Đạo", "gloss": "Medicine", "angle_deg": 132.0,
                "shapes": ("lens", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Dược Khí", "small": [("healing_pct", [], 1.2), ("status_resist_pct", [], 0.8)],
                "notables": [
                    ("Tay Lương Y (Healer's Hands)", [("healing_pct", [], 2.0)]),
                    ("Biết Thuốc Giải (Antidote Lore)", [("status_resist_pct", [], 2.0)]),
                    ("Châm Cứu (Needle Craft)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": _eff("Thầy Thuốc (Physician)", "Physician", "major", "Your heals cleanse 1 debuff stack per 2% max health healed (cap 5/heal) and halve grave wound recovery."),
                "minors": [
                    _eff("Băng Bó (Bandage)", "Bandage", "minor", "Restore 10% health after each fight (and heal 3% at fight opening if wounded)."),
                    _eff("Chữa Bệnh (Cure the Sick)", "Cure the Sick", "minor", "Cure sickness events in the world for renown and merit."),
                ],
            },
        ],
        "capstones": [
            _cap("dan_lo", "Đan Vô Phế (Every Pill Is Perfect)", "Every Pill Is Perfect", "keystone",
                 "Your pill brewing never fails.",
                 "Your pill yield per brew is always 1."),
            _cap("dan_lo", "Cửu Chuyển Hoàn Đan (Nine Turnings)", "Nine Turnings", "keystone",
                 "Pill Belt holds 6 combat pills instead of 3.",
                 "Your arts cost 25% more linh lực."),
            _cap("han_dan", "Ném Đan Thủ (The Pill Thrower)", "The Pill Thrower", "keystone",
                 "Thrown Pill's cooldown drops to 4 s and applies 10 stacks.",
                 "Pill Belt holds only thrown pills: you cannot drink pills in fights."),
        ],
    },
    # 16. Họa Đạo (open #8) — silhouette: unrolled_scroll (horizontal scroll fanning leftward from right roller)
    {
        "id": "hoa_paint",
        "name": "Họa Đạo",
        "title": "Thi Họa",
        "gloss": "Painting — Poetry and Painting",
        "summary": "Ink-painted companions, unrolled landscape grounds, stat-copying portraits, cyclic brushstroke combos, and living scrolls.",
        "category": "arts",
        "accent": "#6E98B8",
        "req": {},
        "silhouette": "unrolled_scroll",
        "origin": (10.0, 0.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "j1_r": 4.2,
        "j2_r": 8.2,
        "j2_bend": [-8.0, -4.0, 0.0, 4.0, 8.0],
        "road_name": "Mặc Lộ",
        "road_spec": [("than_thuc_pct", [], 2.0)],
        "start_name": "Kiến Thi Họa (Glimpse of Painting)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "attack_pct", "companion_power_pct",
            "crit_chance_pct", "crit_damage_pct", "defense_pct", "formation_power_pct",
            "ngo_tinh", "soul_res_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "mac_thu", "name": "Mặc Thú", "gloss": "Ink Beasts", "angle_deg": -24.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Mặc Khí", "small": [("companion_power_pct", [], 1.2), ("than_thuc_pct", [], 0.8)],
                "notables": [
                    ("Hổ Mực (Ink Tiger)", [("companion_power_pct", [], 2.0)]),
                    ("Bút Ướt (Wet Brush)", [("than_thuc_pct", [], 2.0)]),
                    ("Rồng Mực (Ink Dragon)", [("attack_pct", ["chaos"], 2.0)]),
                ],
                "major": _eff("Mặc Thú (Ink Beast)", "Ink Beast", "major", "Paint a flexible ink companion before a fight scaled by your thần thức lead over the foe."),
                "minors": [
                    _eff("Mực Mới (Fresh Ink)", "Fresh Ink", "minor", "Your companion's first hit each fight lands at 0.5 s (+10% opening companion speed)."),
                    _eff("Mực Bắn (Ink Splash)", "Ink Splash", "minor", "Your companion's hits apply 1 Earth debuff stack for 4 pulses."),
                ],
            },
            {
                "id": "son_thuy", "name": "Sơn Thủy", "gloss": "Landscape", "angle_deg": -58.0,
                "shapes": ("window", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Sơn Thủy Ý", "small": [("formation_power_pct", [], 1.2), ("defense_pct", [], 0.8)],
                "notables": [
                    ("Núi Sông (Mountain and River)", [("formation_power_pct", [], 2.0)]),
                    ("Tranh Sương (Mist Scroll)", [("defense_pct", [], 2.0)]),
                    ("Thủy Mặc (Ink Wash)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": _eff("Trải Tranh (Unroll the Landscape)", "Unroll the Landscape", "major", "At 3 s into any fight unroll a painted landscape, granting +10 L4 ground resonance."),
                "minors": [
                    _eff("Phác Nhanh (Quick Sketch)", "Quick Sketch", "minor", "Your painted landscape unrolls at 1 s instead of 3 s."),
                    _eff("Sương Vẽ (Painted Mist)", "Painted Mist", "minor", "Once your landscape unrolls, gain +5 pp evade."),
                ],
            },
            {
                "id": "chan_dung", "name": "Chân Dung", "gloss": "Portrait", "angle_deg": -90.0,
                "shapes": ("eye", "lollipop", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Chân Dung Ý", "small": [("than_thuc_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Giống Thật (True Likeness)", [("than_thuc_pct", [], 2.0)]),
                    ("Mắt Họa Sĩ (Painter's Eye)", [("attack_pct", [], 2.0)]),
                    ("Nét Mảnh (Fine Line)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": _eff("Vẽ Chân Dung (Paint Their Portrait)", "Paint Their Portrait", "major", "At 5 s copy 15% of the foe's strongest multiplier layer (L2/L4/L5) as your own L5 bonus."),
                "minors": [
                    _eff("Nhìn Mặt (Study the Face)", "Study the Face", "minor", "Reveal the foe's layer totals at fight start and gain +4 pp accuracy."),
                    _eff("Vẽ Lần Hai (Second Sitting)", "Second Sitting", "minor", "At 20 s update the portrait for an additional L5 +10."),
                ],
            },
            {
                "id": "but_phap", "name": "Bút Pháp", "gloss": "Brushstroke", "angle_deg": -122.0,
                "shapes": ("lens", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Bút Ý", "small": [("art_speed_pct", [], 1.0), ("art_cost_pct", [], 1.0)],
                "notables": [
                    ("Bút Nhanh (Swift Brush)", [("art_speed_pct", [], 2.0)]),
                    ("Nét Tiết Kiệm (Economy of Stroke)", [("art_cost_pct", [], 2.0)]),
                    ("Cuồng Thảo (Wild Cursive)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": _eff("Viết Chữ (Write the Character)", "Write the Character", "major", "Every 3 consecutive art firings completes a character and launches a finishing stroke trigger hit."),
                "minors": [
                    _eff("Tay Quen (Practised Hand)", "Practised Hand", "minor", "A broken character streak retains its count for 2 s (+5% art speed)."),
                    _eff("Chữ Ký (Signature)", "Signature", "minor", "Your finishing stroke applies Sundered."),
                ],
            },
            {
                "id": "thi_quyen", "name": "Thi Quyển", "gloss": "The Living Scroll", "angle_deg": -156.0,
                "shapes": ("concentric", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thi Khí", "small": [("ngo_tinh", [], 1.0), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Cuộn Dài (Long Scroll)", [("ngo_tinh", [], 2.0)]),
                    ("Thơ Mực (Poem in Ink)", [("than_thuc_pct", [], 2.0)]),
                    ("Ấn Thơ (Verse Seal)", [("art_cost_pct", [], 2.0)]),
                ],
                "major": _eff("Thi Quyển Sống (The Living Scroll)", "The Living Scroll", "major", "Store up to 2 arts before a foreseen fight; each releases at 1 s+ with zero cooldown and zero cost."),
                "minors": [
                    _eff("Mực Khô Chậm (Ink Dries Slowly)", "Ink Dries Slowly", "minor", "Stored arts in your living scroll keep their potency for a full week."),
                    _eff("Hơi Thi Nhân (Poet's Breath)", "Poet's Breath", "minor", "Arts released from your living scroll (and your first 2 arts) deal L5 +15."),
                ],
            },
        ],
        "capstones": [
            _cap("mac_thu", "Họa Long Điểm Tinh (What Is Drawn Becomes Real)", "What Is Drawn Becomes Real", "keystone",
                 "Your ink beast's power share rises to 25% of your thần thức ratio and splits across two damage types.",
                 "Your own arts deal 25% less (L2 -25)."),
            _cap("son_thuy", "Thế Giới Trong Tranh (The Painted World)", "The Painted World", "keystone",
                 "Your landscape unrolls at 0 s and holds 2 painted grounds at once.",
                 "You cannot lay real formations."),
            _cap("thi_quyen", "Vạn Thi Quyển (The Scroll of Ten Thousand Verses)", "The Scroll of Ten Thousand Verses", "keystone",
                 "The Living Scroll stores 4 arts instead of 2.",
                 "Your slotted arts cost 25% more linh lực."),
        ],
    },
    # 17. Hỗn Độn Đạo (Primordial Chaos variant >= 30) — silhouette: primal_vortex (swirling 5-arm spiral vortex)
    {
        "id": "hon_don",
        "name": "Hỗn Độn Đạo",
        "title": "Hồng Mông",
        "gloss": "Primordial Chaos — the Primal Haze",
        "summary": "Ward-bypassing Chaos damage, all-element Unformed arts, resistance-shredding Erosion, and merged Chaos stacks.",
        "category": "element",
        "accent": "#9A6BBF",
        "req": {"variants": {"hon_don": 30}},
        "silhouette": "primal_vortex",
        "origin": (0.0, 0.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "j1_r": 3.7,
        "j2_r": 7.3,
        "j2_bend": [18.0, 18.0, 18.0, 18.0, 18.0],
        "road_name": "Hồng Mông Lộ",
        "road_spec": [("attack_pct", ["chaos"], 2.0)],
        "start_name": "Kiến Hồng Mông (Glimpse of Primordial Chaos)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "cultivation_speed_pct", "element_affinity_pct",
            "linh_luc_pct", "linh_luc_regen_pct", "ngo_tinh", "resist_pen_pct",
            "stack_duration_pct", "stack_effect_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "hon_don_sat", "name": "Hỗn Độn", "gloss": "Chaos Damage", "angle_deg": 10.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Hỗn Độn Khí", "small": [("attack_pct", ["chaos"], 1.3), ("resist_pen_pct", ["chaos"], 0.7)],
                "notables": [
                    ("Mù Mịt (Primal Murk)", [("attack_pct", ["chaos"], 2.0)]),
                    ("Lưỡi Vô Hình (Formless Edge)", [("resist_pen_pct", ["chaos"], 2.0)]),
                    ("Lửa Xám (Grey Fire)", [("attack_pct", ["chaos"], 1.0), ("crit_damage_pct", [], 1.0)]),
                ],
                "major": _eff("Tiên Hình (Before the Forms)", "Before the Forms", "major", "20% of your Chaos damage bypasses ward shields (bypass_share 20%, cap 50%)."),
                "minors": [
                    _eff("Nhiễm Hỗn (Chaos Taint)", "Chaos Taint", "minor", "Your Chaos hits apply 2 Poison stacks for 6 pulses."),
                    _eff("Cuộn Xoáy (Churning)", "Churning", "minor", "Your Chaos crits strip 2 buff stacks from the foe (once per pulse)."),
                ],
            },
            {
                "id": "vo_hinh", "name": "Vô Hình", "gloss": "Unformed", "angle_deg": 82.0,
                "shapes": ("lens", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Vô Hình Ý", "small": [("element_affinity_pct", [], 1.1), ("attack_pct", [], 0.9)],
                "notables": [
                    ("Vô Dạng (Shapeless)", [("element_affinity_pct", [], 2.0)]),
                    ("Mọi Sắc (All Colours)", [("attack_pct", [], 2.0)]),
                    ("Vạn Căn (Every Root)", [("stack_effect_pct", [], 2.0)]),
                ],
                "major": _eff("Vô Hình (Unformed)", "Unformed", "major", "Your arts count as every base element for element-scoped bonuses, taking the largest bonus per layer."),
                "minors": [
                    _eff("Tùy Dạng (Any Shape)", "Any Shape", "minor", "Your arts grant buff stacks of your highest-purity element."),
                    _eff("Vân Đổi (Shifting Grain)", "Shifting Grain", "minor", "Each pulse your basic attack cycles through the five generating elements (+10 L5 basic)."),
                ],
            },
            {
                "id": "xam_thuc", "name": "Xâm Thực", "gloss": "Erosion", "angle_deg": 154.0,
                "shapes": ("hourglass", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Xâm Thực Khí", "small": [("resist_pen_pct", [], 1.0), ("attack_pct", ["chaos"], 1.0)],
                "notables": [
                    ("Ăn Mòn (Corrode)", [("resist_pen_pct", [], 2.0)]),
                    ("Mục Dần (Slow Rot)", [("attack_pct", ["chaos"], 1.0), ("resist_pen_pct", [], 1.0)]),
                    ("Tan Rã (Unmake)", [("crit_damage_pct", ["chaos"], 2.0)]),
                ],
                "major": _eff("Xâm Thực (Erosion)", "Erosion", "major", "Your Chaos hits apply Eroded (-12 all resistance per stack, cap 5, 4 pulses)."),
                "minors": [
                    _eff("Mòn (Wear)", "Wear", "minor", "Each Eroded stack on the target also lowers its block rating by 4."),
                    _eff("Hộ Vỡ Vụn (Crumbling Ward)", "Crumbling Ward", "minor", "A target at 5 Eroded stacks suffers -10% ward efficiency."),
                ],
            },
            {
                "id": "tien_thien", "name": "Tiên Thiên", "gloss": "Before Heaven", "angle_deg": -134.0,
                "shapes": ("eye", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tiên Thiên Ý", "small": [("ngo_tinh", [], 1.2), ("than_thuc_pct", [], 0.8)],
                "notables": [
                    ("Ngộ Sơ (Primal Insight)", [("ngo_tinh", [], 2.0)]),
                    # Single cultivation_speed_pct notable: 8 W / 2.2 = 3.6% <= 10.0% cap!
                    ("Mầm Trời (Seed of Heaven)", [("ngo_tinh", [], 1.0), ("cultivation_speed_pct", [], 1.0)]),
                    ("Tiên Thiên Khí (Prenatal Qi)", [("linh_luc_pct", [], 2.0)]),
                ],
                "major": _eff("Tiên Thiên Ngộ (Innate Understanding)", "Innate Understanding", "major", "Glimpses offer 4 Ways instead of 3, and your first node in each Way is free."),
                "minors": [
                    _eff("Hỗn Nguyên Khí (Primordial Breath)", "Primordial Breath", "minor", "+0.1 pp linh lực regeneration per distinct element whose buff stacks you hold."),
                    _eff("Chưa Viết (Unwritten)", "Unwritten", "minor", "Technique mastery gain is +15%."),
                ],
            },
            {
                "id": "hon_hop", "name": "Hỗn Hợp", "gloss": "Mixing", "angle_deg": -62.0,
                "shapes": ("concentric", "lollipop", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Hỗn Hợp Khí", "small": [("stack_effect_pct", [], 1.0), ("stack_duration_pct", [], 1.0)],
                "notables": [
                    ("Hòa Trộn (Blend)", [("stack_effect_pct", [], 2.0)]),
                    ("Trộn Lâu (Long Mix)", [("stack_duration_pct", [], 2.0)]),
                    ("Ao Đục (Murky Pool)", [("linh_luc_regen_pct", [], 2.0)]),
                ],
                "major": _eff("Hồng Mông Hợp (Primal Mixing)", "Primal Mixing", "major", "Every 5 s merge all held element buffs into a 10-pulse Chaos batch scaling all elements at 0.3x."),
                "minors": [
                    _eff("Đục (Muddy)", "Muddy", "minor", "Merged Chaos stacks last 2 pulses longer."),
                    _eff("Vạn Hợp (All in One)", "All in One", "minor", "Your hits deal L5 +5 per distinct element merged in your last Chaos batch."),
                ],
            },
        ],
        "capstones": [
            _cap("vo_hinh", "Ngũ Hành Giai Vô (All Five, None of Them)", "All Five, None of Them", "keystone",
                 "Your arts grant only Chaos stacks at 1.3x size.",
                 "Your arts cannot deal non-Chaos damage: all hits convert to Chaos."),
            _cap("xam_thuc", "Hồng Mông (Primal Haze)", "Primal Haze", "keystone",
                 "Eroded stacks up to 8 instead of 5.",
                 "Your max health is 25% lower."),
            _cap("hon_don_sat", "Hỗn Độn Vô Câu (Chaos Unbound)", "Chaos Unbound", "keystone",
                 "Before the Forms bypasses 45% of ward shields (inside the 50% cap).",
                 "Your Chaos resistance is -40."),
            _cap("hon_hop", "Vạn Tố Chi Mẫu (Mother of Elements)", "Mother of Elements", "keystone",
                 "Chaos stacks count as 0.5 of each merged element.",
                 "You cannot hold element buff stacks except as Chaos stacks."),
        ],
    },
    # 18. Kỹ Đạo (open #9) — silhouette: compass_square (artisan's compass & square T-frame)
    {
        "id": "ky_craft",
        "name": "Kỹ Đạo",
        "title": "Thiên Công",
        "gloss": "Craft — Heaven's Craftsmanship",
        "summary": "Self-made gear premiums, talisman ink mastery, puppet crafting, fast folding arrays, and spirit stones as fuel.",
        "category": "craft",
        "accent": "#D99B52",
        "req": {},
        "silhouette": "compass_square",
        "origin": (0.0, 2.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3)],
        "j1_r": 3.9,
        "j2_r": 7.6,
        "j2_bend": [0.0, 0.0, 0.0, 0.0, 0.0],
        "road_name": "Kỹ Lộ",
        "road_spec": [("artifact_power_pct", [], 2.0)],
        "start_name": "Kiến Thiên Công (Glimpse of Craft)",
        "theme_stats": [
            "artifact_attack_pct", "artifact_defense_pct", "artifact_power_pct", "co_duyen_pct",
            "defense_pct", "formation_power_pct", "formation_upkeep_pct", "khi_van",
            "mission_income_pct", "refine_grade_chance", "refining_success", "talisman_ink_pct",
            "talisman_keep_pct", "talisman_success", "than_thuc_cost_pct",
        ],
        "facets": [
            {
                "id": "luyen_bao", "name": "Luyện Bảo", "gloss": "Refining", "angle_deg": -90.0,
                "shapes": ("coin", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Luyện Bảo Khí", "small": [("refining_success", [], 1.0), ("artifact_power_pct", [], 1.0)],
                "notables": [
                    ("Búa Vững (Steady Hammer)", [("refining_success", [], 2.0)]),
                    ("Tôi Đúng (True Temper)", [("artifact_power_pct", [], 2.0)]),
                    ("Dấu Thợ Cả (Master's Seal)", [("artifact_attack_pct", [], 1.0), ("refine_grade_chance", [], 1.0)]),
                ],
                "major": _eff("Tự Tay Rèn (Made by My Hand)", "Made by My Hand", "major", "Artifacts you refined yourself gain +20% artifact power when worn and +1 quality step chance."),
                "minors": [
                    _eff("Thu Hồi (Salvage)", "Salvage", "minor", "Dismantling an artifact returns 30% more materials."),
                    _eff("Rèn Nhanh (Quick Forge)", "Quick Forge", "minor", "Artifact refining takes 20% less time."),
                ],
            },
            {
                "id": "hoa_phu", "name": "Họa Phù", "gloss": "The Talisman Brush", "angle_deg": -36.0,
                "shapes": ("lens", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Họa Phù Ý", "small": [("talisman_ink_pct", [], 1.0), ("talisman_success", [], 1.0)],
                "notables": [
                    ("Bút Vững (Steady Brush)", [("talisman_success", [], 2.0)]),
                    ("Mực Đậm (Rich Ink)", [("talisman_ink_pct", [], 2.0)]),
                    ("Kho Giấy (Paper Stock)", [("talisman_keep_pct", [], 1.0), ("talisman_ink_pct", [], 1.0)]),
                ],
                "major": _eff("Tay Mực Thầy (Master Inkmaker)", "Master Inkmaker", "major", "Self-made ink grants 50% chance for +1 talisman quality step; failed draws refund half their ink."),
                "minors": [
                    _eff("Bản Thêm (Extra Copy)", "Extra Copy", "minor", "Each talisman batch you draw yields +1 extra copy."),
                    _eff("Bút Nhanh (Quick Brush)", "Quick Brush", "minor", "Drawing a talisman takes 20% less time."),
                ],
            },
            {
                "id": "khoi_loi_thuat", "name": "Khôi Lỗi Thuật", "gloss": "Puppets", "angle_deg": 36.0,
                "shapes": ("window", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Khôi Lỗi Khí", "small": [("artifact_attack_pct", [], 1.0), ("than_thuc_cost_pct", [], 1.0)],
                "notables": [
                    ("Gỗ Khớp (Jointed Wood)", [("artifact_attack_pct", [], 2.0)]),
                    ("Khung Nhẹ (Light Frame)", [("than_thuc_cost_pct", [], 2.0)]),
                    ("Rối Sắt (Iron Puppet)", [("artifact_defense_pct", [], 2.0)]),
                ],
                "major": _eff("Chế Khôi Lỗi (Craft Puppets)", "Craft Puppets", "major", "Refine autonomous puppet artifacts; one puppet acts as a companion at 60% power without Puppet Theatre."),
                "minors": [
                    _eff("Rối Dự Phòng (Spare Puppet)", "Spare Puppet", "minor", "A broken puppet repairs itself after the fight."),
                    _eff("Giáp Rối (Puppet Armour)", "Puppet Armour", "minor", "Each equipped puppet grants +5 block rating."),
                ],
            },
            {
                "id": "che_tran", "name": "Chế Trận", "gloss": "Formation Making", "angle_deg": 90.0,
                "shapes": ("theta", "outer_hex", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Chế Trận Khí", "small": [("formation_power_pct", [], 1.0), ("formation_upkeep_pct", [], 1.0)],
                "notables": [
                    ("Nghề Trận (Array Craft)", [("formation_power_pct", [], 2.0)]),
                    ("Đá Rẻ (Cheap Stones)", [("formation_upkeep_pct", [], 2.0)]),
                    ("Cờ Trận (Array Flags)", [("defense_pct", [], 2.0)]),
                ],
                "major": _eff("Trận Gấp (Folding Array)", "Folding Array", "major", "Formations you crafted are laid in half the time (floor 1 s; preparation benefit only)."),
                "minors": [
                    _eff("Đĩa Trận (Array Discs)", "Array Discs", "minor", "Formation crafting materials cost 20% less."),
                    _eff("Trận Tự Vận (Self-Running Array)", "Self-Running Array", "minor", "Your crafted formations require zero upkeep during their first season."),
                ],
            },
            {
                "id": "giam_bao", "name": "Giám Bảo", "gloss": "Appraisal", "angle_deg": 180.0,
                "shapes": ("eye", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Giám Bảo Ý", "small": [("mission_income_pct", [], 1.0), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Mắt Tinh (Keen Eye)", [("refine_grade_chance", [], 2.0)]),
                    ("Giá Đúng (Fair Price)", [("mission_income_pct", [], 2.0)]),
                    ("Cảm Bảo (Treasure Sense)", [("co_duyen_pct", [], 1.0), ("khi_van", [], 1.0)]),
                ],
                "major": _eff("Linh Thạch Làm Khí (Stones as Fuel)", "Stones as Fuel", "major", "Pay artifact actives with carried spirit stones (1/3/10/30/100 per 1% max linh lực from Luyện Khí to Hóa Thần); stone-paid cycles run 25% slower."),
                "minors": [
                    _eff("Biết Giá (Know the Value)", "Know the Value", "minor", "Inspect items' true quality before buying."),
                    _eff("Nhặt Được Bảo (Lucky Find)", "Lucky Find", "minor", "Loot drops have a 1-in-10 chance to roll +1 quality step."),
                ],
            },
        ],
        "capstones": [
            _cap("luyen_bao", "Vạn Vật Tự Chế (Everything Carried Is Self-Made)", "Everything Carried Is Self-Made", "keystone",
                 "Every item you crafted yourself gains +30% artifact power (stacks with Made by My Hand to +50%).",
                 "Items you did not craft suffer -20% artifact power."),
            _cap("hoa_phu", "Mực Nhuộm Tay (Hands Stained with Ink)", "Hands Stained with Ink", "keystone",
                 "Every talisman draw yields +2 extra copies and Master Inkmaker's quality upgrade is guaranteed.",
                 "Each talisman draw consumes double ink."),
            _cap("luyen_bao", "Thiên Công Khai Vật (Heaven's Craftsmanship)", "Heaven's Craftsmanship", "keystone",
                 "Every successful craft automatically gains +1 quality step.",
                 "Crafting takes twice as long."),
        ],
    },
    # 19. Nhân Quả Đạo (open #10) — silhouette: karma_scales (balanced karmic scales / double pendulum)
    {
        "id": "nhan_qua",
        "name": "Nhân Quả Đạo",
        "title": "Gieo Nhân Gặt Quả",
        "gloss": "Karma — Sow the Cause, Reap the Fruit",
        "summary": "Delayed Karma Chaos payouts, front-loaded Borrowed Power loans, Retribution vengeance, fated causes, and Sever cleanses.",
        "category": "rules",
        "accent": "#E09F5A",
        "req": {},
        "silhouette": "karma_scales",
        "origin": (0.0, 3.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "j1_r": 4.0,
        "j2_r": 7.8,
        "j2_bend": [-8.0, 8.0, 0.0, -8.0, 8.0],
        "road_name": "Nhân Quả Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Kiến Nhân Quả (Glimpse of Karma)",
        "theme_stats": [
            "attack_pct", "block_rating", "co_duyen_pct", "companion_power_pct",
            "crit_damage_pct", "healing_pct", "khi_huyet_pct", "soul_res_pct",
            "status_resist_pct",
        ],
        "facets": [
            {
                "id": "nghiep", "name": "Nghiệp", "gloss": "Karma", "angle_deg": -118.0,
                "shapes": ("hourglass", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Nghiệp Khí", "small": [("attack_pct", [], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Nghiệp Nặng (Heavy Karma)", [("attack_pct", [], 2.0)]),
                    ("Mầm Họa (Seed of Ruin)", [("crit_damage_pct", [], 2.0)]),
                    ("Nhân Chờ (Patient Cause)", [("attack_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                ],
                "major": _eff("Nghiệp (Karma)", "Karma", "major", "20% of hit damage dealt banks as Karma; every 8 s pay out Karma as Chaos damage bypassing 50% of ward shields."),
                "minors": [
                    _eff("Chín (Ripening)", "Ripening", "minor", "Karma payouts occurring after 20 s of fight are 30% stronger."),
                    _eff("Lãi Mẹ Đẻ Lãi Con (Compounding)", "Compounding", "minor", "Each Karma payout grows +10% per prior payout this fight (cap +50%)."),
                ],
            },
            {
                "id": "no_luc", "name": "Nợ", "gloss": "Debts", "angle_deg": -74.0,
                "shapes": ("coin", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Nợ Khí", "small": [("attack_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Lực Vay (Borrowed Strength)", [("attack_pct", [], 2.0)]),
                    ("Hạn Trả (Grace Period)", [("healing_pct", [], 2.0)]),
                    ("Lãi (Interest)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": _eff("Mượn Lực (Borrowed Power)", "Borrowed Power", "major", "Deal L5 +40 during the first 15 s of a fight, then repay with L2 -20 from 15 s to 30 s."),
                "minors": [
                    _eff("Ân Hạn (Debtor's Grace)", "Debtor's Grace", "minor", "Borrowed Power's bonus window extends from 15 s to 18 s."),
                    _eff("Quịt (Default)", "Default", "minor", "Winning a fight before repayment ends grants +1 khí vận for the season."),
                ],
            },
            {
                "id": "bao_ung", "name": "Báo Ứng", "gloss": "Retribution", "angle_deg": 0.0,
                "shapes": ("theta", "outer_arrow", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Báo Ứng Khí", "small": [("block_rating", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Ăn Miếng Trả Miếng (Eye for an Eye)", [("khi_huyet_pct", [], 2.0)]),
                    ("Ghi Nhớ (Hold the Grudge)", [("block_rating", [], 2.0)]),
                    ("Trả Đúng (Measured Return)", [("block_rating", [], 1.0), ("attack_pct", [], 1.0)]),
                ],
                "major": _eff("Báo Ứng (Retribution)", "Retribution", "major", "Health damage you take banks as Owed; your next art deals L5 +1 per 1% max health Owed (cap +50) and resets."),
                "minors": [
                    _eff("Trả Lễ (Returned in Kind)", "Returned in Kind", "minor", "When a curse lands on you, reflect 1 pulse of that curse back onto the foe."),
                    _eff("Nợ Lãi (Interest Owed)", "Interest Owed", "minor", "Owed held unspent for 5 s grows by 20%."),
                ],
            },
            {
                "id": "duyen", "name": "Duyên", "gloss": "Affinity", "angle_deg": 74.0,
                "shapes": ("lens", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Duyên Khí", "small": [("co_duyen_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Hội Ngộ (Fated Meeting)", [("co_duyen_pct", [], 2.0)]),
                    ("Chỉ Hồng (Red Thread)", [("healing_pct", [], 2.0)]),
                    ("Duyên Cũ (Old Bond)", [("companion_power_pct", [], 2.0)]),
                ],
                "major": _eff("Thiện Nhân Thiện Quả (Good Cause, Good Fruit)", "Good Cause, Good Fruit", "major", "Helping an NPC records a Cause; once per realm cash it into a guaranteed cơ duyên encounter."),
                "minors": [
                    _eff("Đồng Mệnh (Bound Fates)", "Bound Fates", "minor", "Your companion's power share rises by +5%."),
                    _eff("Nhân May (Lucky Cause)", "Lucky Cause", "minor", "Your khí vận shifts status resistance and status chances by +25% more."),
                ],
            },
            {
                "id": "doan_nhan_qua", "name": "Đoạn Nhân Quả", "gloss": "Cutting Karma", "angle_deg": 118.0,
                "shapes": ("star", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Đoạn Nghiệp Ý", "small": [("status_resist_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Bảng Trắng (Clean Slate)", [("status_resist_pct", [], 2.0)]),
                    ("Cắt Đứt (Severing)", [("attack_pct", [], 2.0)]),
                    ("Vô Nhân (Free of Cause)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": _eff("Đoạn (Sever)", "Sever", "major", "Delayed and tick damage on you resolves at half; your cleanses also strip 1 foe growing counter."),
                "minors": [
                    _eff("Không Neo (Untethered)", "Untethered", "minor", "Curses placed on you last 1 pulse less (clamped 1-5 pulses)."),
                    _eff("Cắt Chỉ (Cut the Thread)", "Cut the Thread", "minor", "Enemy companion hits deal 20% less damage to you."),
                ],
            },
        ],
        "capstones": [
            _cap("nghiep", "Nhân Quả Tuần Hoàn (Every Blow Comes Home)", "Every Blow Comes Home", "keystone",
                 "Karma records 40% and pays out every 5 s as an unevadable Chaos burst bypassing 50% of ward shields.",
                 "Your hits deal 15% less directly (L2 -15)."),
            _cap("bao_ung", "Thiên Ký Sổ (Heaven Keeps Accounts)", "Heaven Keeps Accounts", "keystone",
                 "Retribution's cap rises to the full L5 cap (+100) and Owed never resets until spent.",
                 "You cannot block or evade (block 0, evade 0)."),
            _cap("no_luc", "Nợ Bất Hoàn (Debt Never Paid)", "Debt Never Paid", "keystone",
                 "Borrowed Power's repayment lasts only 7 s instead of 15 s.",
                 "Every fight, win or lose, costs 2 months of lifespan."),
            _cap("doan_nhan_qua", "Siêu Nhân Quả (Outside Karma)", "Outside Karma", "keystone",
                 "You are immune to Karma, Owed, Internal Injury, Corpse Rot, and delayed damage effects.",
                 "You cannot use Karma, Owed, or any stored-damage Effect yourself."),
        ],
    },
    # 20. Thú Đạo (open #11) — silhouette: beast_paw (five-clawed beast paw sweeping upward-left)
    {
        "id": "thu",
        "name": "Thú Đạo",
        "title": "Bách Thú",
        "gloss": "Beasts — a Hundred Beasts",
        "summary": "Companion-carry power caps, home Pack scaling, Beast Body morphs, lifelong Beast Soul bonds, and creature hunting.",
        "category": "companion",
        "accent": "#C97A4A",
        "req": {},
        "silhouette": "beast_paw",
        "origin": (4.0, -3.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "j1_r": 4.1,
        "j2_r": 8.1,
        "j2_bend": [-6.0, -3.0, 0.0, 3.0, 6.0],
        "road_name": "Thú Lộ",
        "road_spec": [("companion_power_pct", [], 2.0)],
        "start_name": "Kiến Bách Thú (Glimpse of Beasts)",
        "theme_stats": [
            "attack_pct", "companion_health_pct", "companion_power_pct", "companion_speed_pct",
            "crit_damage_pct", "health_regen_pct", "khi_huyet_pct", "taming_chance",
            "than_thuc_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "linh_khe", "name": "Linh Khế", "gloss": "Spirit Bond", "angle_deg": -106.0,
                "shapes": ("concentric", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Khế Khí", "small": [("companion_power_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Khế Huyết (Blood Pact)", [("companion_power_pct", [], 2.0)]),
                    ("Cùng Hơi (Shared Breath)", [("khi_huyet_pct", [], 2.0)]),
                    ("Dấu Khế (Bond Mark)", [("companion_speed_pct", [], 2.0)]),
                ],
                "major": _eff("Nhất Tâm Song Thể (One Heart in Two Bodies)", "One Heart in Two Bodies", "major", "Raise companion power cap +20% and shift 10% of incoming hit damage onto your companion."),
                "minors": [
                    _eff("Trung Thành (Loyal)", "Loyal", "minor", "Your companion's loyalty never drops below its floor."),
                    _eff("Gọi Tên (Called by Name)", "Called by Name", "minor", "Your companion's first strike each fight lands at 0.5 s (+10% companion speed)."),
                ],
            },
            {
                "id": "bay", "name": "Bầy", "gloss": "The Pack", "angle_deg": -68.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Bầy Khí", "small": [("companion_power_pct", [], 1.2), ("attack_pct", ["creature"], 0.8)],
                "notables": [
                    ("Đầu Đàn (Pack Leader)", [("companion_power_pct", [], 2.0)]),
                    ("Nhiều Chân (Many Paws)", [("companion_speed_pct", [], 2.0)]),
                    ("Hang (Den)", [("companion_health_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                ],
                "major": _eff("Bầy Đàn (The Pack)", "The Pack", "major", "Each tamed beast kept at home (cap 5) grants your fighting companion +2% power share and +5% damage."),
                "minors": [
                    _eff("Tru Bầy (Pack Howl)", "Pack Howl", "minor", "Your companion's hits apply 1 Earth debuff stack for 4 pulses."),
                    _eff("Thay Phiên (Rotation)", "Rotation", "minor", "Swap your active companion for any kept home beast between fights at zero cost."),
                ],
            },
            {
                "id": "thu_the", "name": "Thú Thể", "gloss": "Beast Body", "angle_deg": -30.0,
                "shapes": ("theta", "outer_arrow", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Thú Cốt", "small": [("attack_pct", ["beast"], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Vuốt (Claws)", [("attack_pct", ["beast"], 2.0)]),
                    ("Nanh (Fangs)", [("attack_pct", ["beast"], 1.0), ("crit_damage_pct", [], 1.0)]),
                    ("Máu Thú (Beast Blood)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": _eff("Mượn Thú (Borrow the Beast)", "Borrow the Beast", "major", "Your basic attack gains the beast tag and L5 up to +25 from your companion's share (companion stops attacking)."),
                "minors": [
                    _eff("Thú Cảm (Beast Sense)", "Beast Sense", "minor", "Gain +3 pp evade while a companion is bound to your loadout."),
                    _eff("Chung Da (Shared Hide)", "Shared Hide", "minor", "Start each fight with 5 element buff stacks matching your companion's element."),
                ],
            },
            {
                "id": "thu_hon", "name": "Thú Hồn", "gloss": "Beast Souls", "angle_deg": 8.0,
                "shapes": ("lens", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thú Hồn Khí", "small": [("companion_power_pct", [], 1.2), ("than_thuc_pct", [], 0.8)],
                "notables": [
                    ("Hồn Khế (Soul Bond)", [("companion_power_pct", [], 2.0)]),
                    ("Thú Khôn (Wise Beast)", [("than_thuc_pct", [], 2.0)]),
                    ("Thức Ăn Linh (Spirit Food)", [("companion_speed_pct", [], 2.0)]),
                ],
                "major": _eff("Cùng Lớn (Grow Together)", "Grow Together", "major", "Your companion gains +1% power share per year spent at your side (cap +15%)."),
                "minors": [
                    _eff("Tiệc Nội Đan (Beast Core Feast)", "Beast Core Feast", "minor", "Beast cores fed to your companion grant double growth."),
                    _eff("Quà Cuối (Last Gift)", "Last Gift", "minor", "When a bonded companion dies of age or battle in the world, gain +3% of its share as permanent attack."),
                ],
            },
            {
                "id": "san", "name": "Săn", "gloss": "The Hunt", "angle_deg": 46.0,
                "shapes": ("window", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Săn Khí", "small": [("attack_pct", ["creature"], 1.2), ("travel_speed_pct", [], 0.8)],
                "notables": [
                    ("Thợ Lần (Tracker)", [("attack_pct", ["creature"], 2.0)]),
                    ("Đường Săn (Hunter's Road)", [("travel_speed_pct", [], 2.0)]),
                    ("Bẫy Thú (Snare)", [("taming_chance", [], 2.0)]),
                ],
                "major": _eff("Thuần Thú (Tame the Beaten)", "Tame the Beaten", "major", "Tame a beaten creature without a roll once per season; all other taming rolls gain +25%."),
                "minors": [
                    _eff("Săn Được (Good Hunt)", "Good Hunt", "minor", "Every 3rd slain creature yields an extra material drop."),
                    _eff("Biết Thú (Beast Lore)", "Beast Lore", "minor", "Inspect a creature's element and weakness before battle."),
                ],
            },
        ],
        "capstones": [
            _cap("linh_khe", "Nhất Tâm Vạn Thể (One Heart in Many Bodies)", "One Heart in Many Bodies", "keystone",
                 "Your companion's power share cap increases by +50%.",
                 "Your own hits deal 40% less (L2 -40)."),
            _cap("bay", "Bách Thú Chi Vương (King of Beasts)", "King of Beasts", "keystone",
                 "The Pack counts up to 10 home beasts instead of 5.",
                 "You cannot slot more than 3 arts."),
            _cap("thu_the", "Dã Hình (Wild Shape)", "Wild Shape", "keystone",
                 "Borrow the Beast grants L5 = 0.5x companion share (cap +40).",
                 "Your arts other than basic attack deal 20% less (L2 -20)."),
        ],
    },
    # 21. Thủ Đạo (open #12) — silhouette: bastion_shield (broad fortress kite-shield pointing down)
    {
        "id": "thu_keep",
        "name": "Thủ Đạo",
        "title": "Thủ Hộ",
        "gloss": "Keeping — the Keeper",
        "summary": "Mutual-reinforcing Shield Wall wards, sworn Gatekeeper bastions, full-stop Guarded Counters, and Vigil shield refills.",
        "category": "defense",
        "accent": "#8BA4B5",
        "req": {},
        "silhouette": "bastion_shield",
        "origin": (0.0, 5.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "j1_r": 4.1,
        "j2_r": 7.9,
        "j2_bend": [6.0, 3.0, 0.0, -3.0, -6.0],
        "road_name": "Thủ Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Kiến Thủ Hộ (Glimpse of the Keeper)",
        "theme_stats": [
            "attack_pct", "block_rating", "body_shield_pct", "defense_pct",
            "formation_power_pct", "health_regen_pct", "khi_huyet_pct", "resist_pct",
            "status_resist_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "thuan_tuong", "name": "Thuẫn Tường", "gloss": "Shield Wall", "angle_deg": -94.0,
                "shapes": ("window", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thuẫn Khí", "small": [("defense_pct", [], 1.0), ("ward_efficiency_pct", [], 1.0)],
                "notables": [
                    ("Tường Khiên (Wall of Shields)", [("defense_pct", [], 2.0)]),
                    ("Khiên Khóa (Locked Shields)", [("ward_efficiency_pct", [], 2.0)]),
                    ("Tường Sắt (Iron Wall)", [("resist_pct", [], 2.0)]),
                ],
                "major": _eff("Thuẫn Tường (Shield Wall)", "Shield Wall", "major", "Each ward you have slotted strengthens every other slotted ward by +10%."),
                "minors": [
                    _eff("Khiên Sẵn (Ready Shield)", "Ready Shield", "minor", "Your first ward each fight activates at 0.5 s."),
                    _eff("Chồng Khiên (Overlap)", "Overlap", "minor", "While 3+ wards are active, ward shields stop 5% more damage."),
                ],
            },
            {
                "id": "canh_cong", "name": "Canh Cổng", "gloss": "The Gatekeeper", "angle_deg": -136.0,
                "shapes": ("coin", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Cổng Khí", "small": [("block_rating", [], 1.0), ("formation_power_pct", [], 1.0)],
                "notables": [
                    ("Lính Gác Cổng (Gate Guard)", [("block_rating", [], 2.0)]),
                    ("Trận Cổng (Gate Array)", [("formation_power_pct", [], 2.0)]),
                    ("Chìa Khóa (Keys)", [("defense_pct", [], 2.0)]),
                ],
                "major": _eff("Giữ Cổng (Hold the Gate)", "Hold the Gate", "major", "At a sworn guarded place (or with a standing formation), your wards gain +25% strength."),
                "minors": [
                    _eff("Người Canh (Watchman)", "Watchman", "minor", "Detect intruders at your guarded place one turn early."),
                    _eff("Cổng Không Mở (Gate Never Opens)", "Gate Never Opens", "minor", "At your guarded place, foes cannot escape."),
                ],
            },
            {
                "id": "phan_thu", "name": "Phản Thủ", "gloss": "Guarded Counter", "angle_deg": 180.0,
                "shapes": ("star", "outer_arrow", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Phản Khí", "small": [("block_rating", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Đập Khiên (Shield Bash)", [("attack_pct", [], 2.0)]),
                    ("Thủ Phản (Riposte Guard)", [("block_rating", [], 2.0)]),
                    ("Đòn Chống (Bracing Blow)", [("attack_pct", ["force"], 2.0)]),
                ],
                "major": _eff("Phản Thủ (Guarded Counter)", "Guarded Counter", "major", "Each hit fully stopped by your wards fires a Force counter trigger (c_trig 0.4)."),
                "minors": [
                    _eff("Viền Khiên (Shield Edge)", "Shield Edge", "minor", "Your Guarded Counters apply 1 Earth debuff stack for 4 pulses."),
                    _eff("Phạt Kẻ Liều (Punish the Reckless)", "Punish the Reckless", "minor", "Your counters against slow-tagged arts deal L5 +30."),
                ],
            },
            {
                "id": "canh_giu", "name": "Canh Giữ", "gloss": "Vigil", "angle_deg": 136.0,
                "shapes": ("hourglass", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Canh Khí", "small": [("ward_efficiency_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Canh Dài (Long Watch)", [("ward_efficiency_pct", [], 2.0)]),
                    ("Lửa Canh (Night Fire)", [("health_regen_pct", [], 2.0)]),
                    ("Không Ngủ (Unsleeping)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": _eff("Canh Giữ (Vigil)", "Vigil", "major", "After 20 s of fight, your ward shields refill 5% of their value each pulse."),
                "minors": [
                    _eff("Canh Đầu (First Watch)", "First Watch", "minor", "During the first 10 s of a fight, your ward shields are +15% stronger."),
                    _eff("Đổi Canh (Dawn Relief)", "Dawn Relief", "minor", "At 30 s of fight, restore 15% of max linh lực."),
                ],
            },
            {
                "id": "bat_khuat", "name": "Bất Khuất", "gloss": "Unbroken", "angle_deg": 94.0,
                "shapes": ("theta", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Kiên Cốt", "small": [("khi_huyet_pct", [], 1.0), ("body_shield_pct", [], 1.0)],
                "notables": [
                    ("Không Khuất (Unbowed)", [("khi_huyet_pct", [], 2.0)]),
                    ("Khiên Cuối (Last Shield)", [("body_shield_pct", [], 2.0)]),
                    ("Xương Sống Sắt (Iron Spine)", [("block_rating", [], 2.0)]),
                ],
                "major": _eff("Tường Đổ Người Còn (The Wall Falls, the Keeper Stands)", "The Wall Falls, the Keeper Stands", "major", "When your last ward shield breaks, gain a 30%-value body shield (once per 15 s)."),
                "minors": [
                    _eff("Quyết Tâm (Grim Resolve)", "Grim Resolve", "minor", "While below 30% health, gain +15 block rating."),
                    _eff("Dựng Lại (Rebuild)", "Rebuild", "minor", "After your body shield breaks, your next ward cast costs zero linh lực."),
                ],
            },
        ],
        "capstones": [
            _cap("thuan_tuong", "Nhất Phu Đương Quan (Nothing Passes You)", "Nothing Passes You", "keystone",
                 "Shield Wall grants +15% per other slotted ward instead of +10%.",
                 "You cannot slot more than 2 damaging arts."),
            _cap("canh_giu", "Vĩnh Canh (Eternal Vigil)", "Eternal Vigil", "keystone",
                 "Vigil begins at 10 s and refills 8% per pulse.",
                 "Your arts cost 25% more linh lực."),
            _cap("phan_thu", "Khiên Và Giáo (Shield and Spear)", "Shield and Spear", "keystone",
                 "Guarded Counter scales to c_trig 0.7 and triggers whenever a ward stops 80%+ of a hit.",
                 "Your arts deal 30% less (L2 -30)."),
        ],
    },
    # 22. Tiêu Dao Đạo (open #13) — silhouette: crane_wings (soaring crane wings V-spread)
    {
        "id": "tieu_dao",
        "name": "Tiêu Dao Đạo",
        "title": "Tiêu Dao Du",
        "gloss": "Free Wandering — Free and Easy Wandering",
        "summary": "Sect-free market access, soaring cloud travel, road cơ duyên fortune, carefree heart-demon decay, and unstoppable escape.",
        "category": "life",
        "accent": "#76D7C4",
        "req": {},
        "silhouette": "crane_wings",
        "origin": (0.0, -1.0),
        "ring_bridge": [(0, 1), (3, 4)],
        "j1_r": 4.0,
        "j2_r": 7.8,
        "j2_bend": [-12.0, -6.0, 0.0, 6.0, 12.0],
        "road_name": "Tiêu Dao Lộ",
        "road_spec": [("travel_speed_pct", [], 2.0)],
        "start_name": "Kiến Tiêu Dao (Glimpse of Free Wandering)",
        "theme_stats": [
            "art_speed_pct", "co_duyen_pct", "escape_pct", "evade_pct",
            "health_regen_pct", "khi_van", "mission_income_pct", "ngo_tinh",
            "status_resist_pct", "stealth", "tam_ma_resist_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "vo_mon", "name": "Vô Môn", "gloss": "No Sect", "angle_deg": -112.0,
                "shapes": ("lens", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Vô Môn Ý", "small": [("ngo_tinh", [], 1.0), ("mission_income_pct", [], 1.0)],
                "notables": [
                    ("Cửa Mở (Open Door)", [("ngo_tinh", [], 2.0)]),
                    ("Chợ Vạn Môn (Any Market)", [("mission_income_pct", [], 2.0)]),
                    ("Người Tự Do (Nobody's Man)", [("co_duyen_pct", [], 1.0), ("khi_van", [], 1.0)]),
                ],
                "major": _eff("Khách Vạn Môn (Guest of Every Sect)", "Guest of Every Sect", "major", "With no sect, trade at every sect market at outer-disciple prices and learn one sect technique per realm."),
                "minors": [
                    _eff("Không Nộp (No Dues)", "No Dues", "minor", "While unaffiliated with any sect, mission income is +10%."),
                    _eff("Qua Tự Do (Free Pass)", "Free Pass", "minor", "Sect territories never flag you as an intruder."),
                ],
            },
            {
                "id": "van_hac", "name": "Vân Hạc", "gloss": "Clouds and Cranes", "angle_deg": -56.0,
                "shapes": ("star", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Vân Hạc Khí", "small": [("travel_speed_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Hạc Bay (Crane's Flight)", [("travel_speed_pct", [], 2.0)]),
                    ("Cưỡi Mây (Cloud Rider)", [("evade_pct", [], 2.0)]),
                    ("Gió Cao (High Wind)", [("art_speed_pct", [], 2.0)]),
                ],
                "major": _eff("Nhàn Vân Dã Hạc (Clouds and Cranes)", "Clouds and Cranes", "major", "Travel is 30% faster and road encounters you choose to sidestep are always avoided."),
                "minors": [
                    _eff("Chân Lang Thang (Wandering Feet)", "Wandering Feet", "minor", "+5% travel speed per region visited this year (cap +25%)."),
                    _eff("Thế Hạc (Crane Stance)", "Crane Stance", "minor", "In fights, gain +3 pp evade while above 80% health."),
                ],
            },
            {
                "id": "ky_ngo", "name": "Kỳ Ngộ", "gloss": "Chance Meetings", "angle_deg": 0.0,
                "shapes": ("eye", "lollipop", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Kỳ Ngộ Ý", "small": [("co_duyen_pct", [], 1.0), ("ngo_tinh", [], 1.0)],
                "notables": [
                    ("Đường May (Lucky Road)", [("co_duyen_pct", [], 2.0)]),
                    ("Động Ẩn (Hidden Cave)", [("khi_van", [], 2.0)]),
                    ("Quà Ẩn Sĩ (Old Hermit's Gift)", [("ngo_tinh", [], 2.0)]),
                ],
                "major": _eff("Kỳ Ngộ Trên Đường (Fortune on the Road)", "Fortune on the Road", "major", "Every 3rd new region you enter guarantees a fortunate encounter."),
                "minors": [
                    _eff("Mắt Bảo (Eye for Treasure)", "Eye for Treasure", "minor", "Fortunate encounters grant one additional reward roll."),
                    _eff("Lòng Tốt Người Lạ (Stranger's Kindness)", "Stranger's Kindness", "minor", "NPCs met on the road start with warmer disposition."),
                ],
            },
            {
                "id": "tu_tai", "name": "Tự Tại", "gloss": "A Carefree Heart", "angle_deg": 56.0,
                "shapes": ("concentric", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tự Tại Khí", "small": [("tam_ma_resist_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Tâm Nhàn (Easy Mind)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Cười Xòa (Laugh It Off)", [("health_regen_pct", [], 2.0)]),
                    ("Rượu Và Ca (Wine and Song)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": _eff("Tiêu Dao Tự Tại (Carefree)", "Carefree", "major", "Heart demon decays 1/week while travelling, and breakthrough heart-demon checks gain +1 pp if you travelled this season."),
                "minors": [
                    _eff("Lòng Nhẹ (Light Heart)", "Light Heart", "minor", "Fear and Charmed curses on you last 1 pulse less (clamped 1-5)."),
                    _eff("Hồn Tự Do (Free Spirit)", "Free Spirit", "minor", "While above 50% health in fights, curses on you last 1 pulse less."),
                ],
            },
            {
                "id": "thoat", "name": "Thoát", "gloss": "Escape", "angle_deg": 112.0,
                "shapes": ("lens", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thoát Thân Ý", "small": [("escape_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Trơn Tuột (Slippery)", [("escape_pct", [], 2.0)]),
                    ("Lối Thoát Nhanh (Quick Exit)", [("evade_pct", [], 2.0)]),
                    ("Biến Mất (Vanish)", [("stealth", [], 1.0), ("travel_speed_pct", [], 1.0)]),
                ],
                "major": _eff("Vô Câu Vô Thúc (Unbound)", "Unbound", "major", "Your escape art ignores pursuer realm and tags, and anti-escape effects only halve its chance."),
                "minors": [
                    _eff("Sẵn Chạy (Ready to Run)", "Ready to Run", "minor", "Your escape art's cooldown is 30% shorter."),
                    _eff("Không Ngại (No Shame)", "No Shame", "minor", "Fleeing a fight inflicts zero heart demon."),
                ],
            },
        ],
        "capstones": [
            _cap("thoat", "Tiêu Dao Du (Bound by Nothing)", "Bound by Nothing", "keystone",
                 "Anti-escape locks and Bound cannot stop your escape art.",
                 "You can never join a sect, and fights you flee grant the pursuer renown."),
            _cap("ky_ngo", "Du Thiên Địa (Wanderer of Heaven and Earth)", "Wanderer of Heaven and Earth", "keystone",
                 "Fortune on the Road guarantees an encounter every 2nd new region.",
                 "You cannot own a cave abode or spirit fields."),
            _cap("tu_tai", "Tiêu Dao Tiên (Carefree Immortal)", "Carefree Immortal", "keystone",
                 "Carefree decays heart demon by 1 per day while travelling.",
                 "Seclusion cultivation is 30% slower."),
        ],
    },
    # 23. Trận Đạo (open #14) — silhouette: bagua_compass (geomantic Luopan compass star)
    {
        "id": "tran_array",
        "name": "Trận Đạo",
        "title": "Phong Thủy",
        "gloss": "Arrays — Wind and Water",
        "summary": "Linked dual formations, spirit-vein tapping, Talisman Sleeve barrages, reserved Ward Arrays, and Home Ground fortresses.",
        "category": "craft",
        "accent": "#5EB8A6",
        "req": {},
        "silhouette": "bagua_compass",
        "origin": (0.0, 0.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "j1_r": 3.9,
        "j2_r": 7.7,
        "j2_bend": [0.0, 0.0, 0.0, 0.0, 0.0],
        "road_name": "Trận Lộ",
        "road_spec": [("formation_power_pct", [], 2.0)],
        "start_name": "Kiến Phong Thủy (Glimpse of Arrays)",
        "theme_stats": [
            "attack_pct", "cultivation_speed_pct", "defense_pct", "formation_power_pct",
            "formation_upkeep_pct", "health_regen_pct", "herb_growth_pct", "linh_luc_pct",
            "linh_luc_regen_pct", "resist_pct", "talisman_ink_pct", "talisman_power_pct",
        ],
        "facets": [
            {
                "id": "tran_phap", "name": "Trận Pháp", "gloss": "Arrays", "angle_deg": -162.0,
                "shapes": ("window", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Trận Khí", "small": [("formation_power_pct", [], 1.0), ("formation_upkeep_pct", [], 1.0)],
                "notables": [
                    ("Bát Môn (Eight Gates)", [("formation_power_pct", [], 2.0)]),
                    ("Cờ Rẻ (Cheap Flags)", [("formation_upkeep_pct", [], 2.0)]),
                    ("Sát Trận (Killing Array)", [("attack_pct", ["formation"], 2.0)]),
                ],
                "major": _eff("Liên Trận (Linked Arrays)", "Linked Arrays", "major", "Lay up to 2 formations on one ground; their L4 bonuses stack inside the cap."),
                "minors": [
                    _eff("Bày Nhanh (Quick Setup)", "Quick Setup", "minor", "Laying a formation takes half the time."),
                    _eff("Mắt Trận (Array Eye)", "Array Eye", "minor", "Your formations grant L4 +5 per formation laid (up to +10)."),
                ],
            },
            {
                "id": "linh_mach", "name": "Linh Mạch", "gloss": "Spirit Veins", "angle_deg": -90.0,
                "shapes": ("theta", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Mạch Khí", "small": [("linh_luc_regen_pct", [], 1.0), ("linh_luc_pct", [], 1.0)],
                "notables": [
                    ("Dò Mạch (Dowsing)", [("linh_luc_regen_pct", [], 2.0)]),
                    # Single cultivation_speed_pct notable: 16 W / 2.2 = 7.2% <= 10.0% cap!
                    ("Chích Mạch (Vein Tap)", [("cultivation_speed_pct", [], 2.0)]),
                    ("Mạch Đất (Earth's Pulse)", [("linh_luc_pct", [], 2.0)]),
                ],
                "major": _eff("Dẫn Linh Mạch (Tap the Vein)", "Tap the Vein", "major", "With a spirit vein or standing array, double linh lực regeneration in fights and gain +10% seclusion rate."),
                "minors": [
                    _eff("Tìm Mạch (Find the Vein)", "Find the Vein", "minor", "Reveal hidden spirit veins on the world map."),
                    _eff("Hộ Mạch (Vein Ward)", "Vein Ward", "minor", "Formations placed on a spirit vein require zero upkeep."),
                ],
            },
            {
                "id": "phu_luc", "name": "Phù Lục", "gloss": "Talismans", "angle_deg": -18.0,
                "shapes": ("star", "outer_arrow", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Phù Khí", "small": [("talisman_power_pct", [], 1.2), ("talisman_ink_pct", [], 0.8)],
                "notables": [
                    ("Phù Lôi (Thunder Talisman)", [("talisman_power_pct", [], 2.0)]),
                    ("Tiết Kiệm Mực (Ink Saver)", [("talisman_ink_pct", [], 2.0)]),
                    ("Giấy Phong (Sealed Paper)", [("defense_pct", [], 2.0)]),
                ],
                "major": _eff("Phù Trận (Talisman Barrage)", "Talisman Barrage", "major", "Each talisman fired grants L4 +8 to later talismans (cap +24); slotted talismans gain +1 stock and 2 free talisman slots."),
                "minors": [
                    _eff("Phù Sẵn (Ready Talisman)", "Ready Talisman", "minor", "Your first talisman each fight readies at 1 s."),
                    _eff("Phù Đôi (Twin Talisman)", "Twin Talisman", "minor", "Talismans fired in quick succession deal L5 +15."),
                ],
            },
            {
                "id": "ho_tran", "name": "Hộ Trận", "gloss": "Ward Arrays", "angle_deg": 54.0,
                "shapes": ("concentric", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Hộ Trận Khí", "small": [("defense_pct", [], 1.0), ("formation_power_pct", [], 1.0)],
                "notables": [
                    ("Vòng Hộ (Protective Ring)", [("defense_pct", [], 2.0)]),
                    ("Cờ Hộ (Ward Flags)", [("formation_power_pct", [], 2.0)]),
                    ("Hộ Sơn Trận (Mountain-Guard Array)", [("resist_pct", [], 2.0)]),
                ],
                "major": _eff("Hộ Trận (Ward Array)", "Ward Array", "major", "A standing ward formation grants a 10% max-linh-lực shield that refreshes every 10 s via reservation."),
                "minors": [
                    _eff("Trận Che (Array Shelter)", "Array Shelter", "minor", "With a formation standing, curses on you last 1 pulse less."),
                    _eff("Gia Cố (Reinforce)", "Reinforce", "minor", "Ward Array refreshes every 8 s instead of 10 s."),
                ],
            },
            {
                "id": "dong_phu", "name": "Động Phủ", "gloss": "The Cave Abode", "angle_deg": 126.0,
                "shapes": ("coin", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Động Phủ Khí", "small": [("formation_power_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Động Nhà (Home Cave)", [("formation_power_pct", [], 2.0)]),
                    ("Thất Tĩnh (Quiet Chamber)", [("health_regen_pct", [], 2.0)]),
                    ("Vườn Linh (Spirit Garden)", [("herb_growth_pct", [], 2.0)]),
                ],
                "major": _eff("Động Phủ (Home Ground)", "Home Ground", "major", "Fights at your cave abode are always foreseen and your formations there run at +25% strength."),
                "minors": [
                    _eff("Cửa Có Canh (Guarded Door)", "Guarded Door", "minor", "At your cave abode, your formation ground grants L4 +3."),
                    _eff("Động Yên (Restful Cave)", "Restful Cave", "minor", "Seclusion at your cave abode clears heart demon 20% faster."),
                ],
            },
        ],
        "capstones": [
            _cap("tran_phap", "Thân Trung Hữu Trận (A Formation within the Body)", "A Formation within the Body", "keystone",
                 "Carry one formation inside your body: 100% foreseen, 70% ambush, 50% blind.",
                 "You cannot lay ground formations."),
            _cap("linh_mach", "Phong Thủy (Wind and Water)", "Wind and Water", "keystone",
                 "Tap the Vein works on any ground where you have laid a formation.",
                 "Your formations cost double upkeep."),
            _cap("phu_luc", "Vạn Phù (Ten Thousand Talismans)", "Ten Thousand Talismans", "keystone",
                 "Talisman Barrage's cap doubles to +48 and Talisman Sleeve covers 4 free talisman slots.",
                 "Your non-talisman arts deal 30% less (L2 -30)."),
        ],
    },
    # 24. Vô Vi Đạo (open #15) — silhouette: still_pond (calm concentric ripple basin)
    {
        "id": "vo_vi",
        "name": "Vô Vi Đạo",
        "title": "Vô Vi Nhi Trị",
        "gloss": "Non-Action — Rule by Not Acting",
        "summary": "Stillness stacks from not casting, non-art passive amplification, yielding Force returns, soft dampening, and trigger immunity.",
        "category": "rules",
        "accent": "#B4D4C8",
        "req": {},
        "silhouette": "still_pond",
        "origin": (0.0, 2.0),
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "j1_r": 3.9,
        "j2_r": 7.5,
        "j2_bend": [10.0, 0.0, -6.0, 6.0, 0.0],
        "road_name": "Vô Vi Lộ",
        "road_spec": [("ward_efficiency_pct", [], 2.0)],
        "start_name": "Kiến Vô Vi (Glimpse of Non-Action)",
        "theme_stats": [
            "attack_pct", "block_rating", "body_shield_pct", "defense_pct",
            "evade_pct", "formation_power_pct", "health_regen_pct", "linh_luc_regen_pct",
            "status_resist_pct", "tam_ma_resist_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "bat_dong_thu", "name": "Bất Động Thủ", "gloss": "Not Striking", "angle_deg": -160.0,
                "shapes": ("hourglass", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Tĩnh Thủ Khí", "small": [("defense_pct", [], 1.0), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("Khoanh Tay (Folded Hands)", [("defense_pct", [], 2.0)]),
                    ("Lúc Rảnh (Empty Moment)", [("linh_luc_regen_pct", [], 2.0)]),
                    ("Lực Chờ (Waiting Power)", [("attack_pct", [], 2.0)]),
                ],
                "major": _eff("Bất Xuất Thủ (Not Striking)", "Not Striking", "major", "Each second no art fires grants 1 Stillness (cap 20): +2% ward strength each; your next art consumes all for L5 +3 each."),
                "minors": [
                    _eff("Hơi Rảnh (Idle Breath)", "Idle Breath", "minor", "While no art has fired for 2 s, double your linh lực regeneration."),
                    _eff("Tay Nhẫn (Patient Hand)", "Patient Hand", "minor", "Your arts with cooldown >= 10 s cost 25% less linh lực."),
                ],
            },
            {
                "id": "tu_nhien", "name": "Tự Nhiên", "gloss": "Let It Happen", "angle_deg": -104.0,
                "shapes": ("concentric", "lollipop", "bowtie", "kite_stat"), "outer_stem": 1,
                "small_name": "Tự Nhiên Khí", "small": [("attack_pct", ["over_time"], 1.0), ("ward_efficiency_pct", [], 1.0)],
                "notables": [
                    ("Lẽ Tự Nhiên (Nature's Course)", [("attack_pct", ["over_time"], 2.0)]),
                    ("Tự Vận (Self-Running)", [("ward_efficiency_pct", [], 2.0)]),
                    ("Không Ép (Unforced)", [("formation_power_pct", [], 2.0)]),
                ],
                "major": _eff("Vạn Vật Tự Hóa (Things Happen of Themselves)", "Things Happen of Themselves", "major", "Non-art damage (ticks, triggers, companions, formations) gains +30% (L4 +30 ticks, L5 +30 triggers)."),
                "minors": [
                    _eff("Tự Lành (Self-Mending)", "Self-Mending", "minor", "Whenever your wards fully stop a hit, heal 0.5% of max health."),
                    _eff("Trật Tự Tự Nhiên (Natural Order)", "Natural Order", "minor", "Your damage-over-time batches last 1 pulse longer."),
                ],
            },
            {
                "id": "thuan", "name": "Thuận", "gloss": "Yielding", "angle_deg": -42.0,
                "shapes": ("lens", "outer_arrow", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Thuận Khí", "small": [("block_rating", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Uốn (Bend)", [("block_rating", [], 2.0)]),
                    ("Nhường (Give Way)", [("evade_pct", [], 2.0)]),
                    ("Đẩy Lại (Return Push)", [("attack_pct", ["force"], 2.0)]),
                ],
                "major": _eff("Thuận Thế Hoàn Lực (Yield and Return)", "Yield and Return", "major", "Dampen incoming hits by 15% before ward shields and return the softened damage as a Force trigger."),
                "minors": [
                    _eff("Đỡ Mềm (Soft Catch)", "Soft Catch", "minor", "The first hit that lands on you each fight is dampened by 30%."),
                    _eff("Chuyển Lực (Turn the Force)", "Turn the Force", "minor", "Returned Force hits apply 1 Qi Disruption stack."),
                ],
            },
            {
                "id": "thu_nhu", "name": "Thủ Nhu", "gloss": "Keeping Soft", "angle_deg": 42.0,
                "shapes": ("theta", "outer_hex", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Nhu Khí", "small": [("health_regen_pct", [], 1.0), ("body_shield_pct", [], 1.0)],
                "notables": [
                    ("Nước Mềm (Soft Water)", [("health_regen_pct", [], 2.0)]),
                    ("Mềm Dẻo (Supple)", [("body_shield_pct", [], 2.0)]),
                    ("Hiền (Gentle)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": _eff("Nhu Năng Khắc Cương (The Soft Overcomes the Hard)", "The Soft Overcomes the Hard", "major", "Dampen incoming damage by 20% before ward shields, plus 10% more while you hold no ward shield."),
                "minors": [
                    _eff("Nước Nhận Đòn (Water Takes the Blow)", "Water Takes the Blow", "minor", "Crits against you deal 20% less bonus crit damage."),
                    _eff("Cong Không Gãy (Bend, Don't Break)", "Bend, Don't Break", "minor", "While holding no ward shield, regenerate 1% body shield each pulse."),
                ],
            },
            {
                "id": "vo_vi_tam", "name": "Vô Vi Tâm", "gloss": "The Non-Acting Heart", "angle_deg": 104.0,
                "shapes": ("eye", "lollipop", "double_kite", "kite_stat"), "outer_stem": 1,
                "small_name": "Vô Vi Ý", "small": [("tam_ma_resist_pct", [], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Tâm Không (Empty Heart)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Vô Dục (No Desire)", [("defense_pct", [], 2.0)]),
                    ("Tâm Đơn (Simple Heart)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": _eff("Bất Tranh (Not Contending)", "Not Contending", "major", "Refuse enemy on-hit trigger reactions against you and gain +10% status resistance."),
                "minors": [
                    _eff("Không Tranh Giành (No Struggle)", "No Struggle", "minor", "Heart demon gained from fights you lose is halved."),
                    _eff("Tri Túc (Contentment)", "Contentment", "minor", "While above 50% health, gain +5% to health and linh lực regeneration."),
                ],
            },
        ],
        "capstones": [
            _cap("tu_nhien", "Bất Động Nhi Thắng (It Wins without Moving)", "It Wins without Moving", "keystone",
                 "Things Happen of Themselves doubles its bonus to +60%.",
                 "Your arts and basic attack deal 50% less (L2 -50)."),
            _cap("bat_dong_thu", "Vô Vi Nhi Trị (Rule by Not Acting)", "Rule by Not Acting", "keystone",
                 "Not Striking's cap rises to 33 (L5 +99) and Stillness grants +1% regeneration per stack.",
                 "You may slot at most 2 arts."),
            _cap("thuan", "Thượng Thiện (The Highest Good)", "The Highest Good", "keystone",
                 "Yield and Return dampens and returns 30% instead of 15%.",
                 "Your max health is 20% lower."),
        ],
    },
]

# Symmetric rival pairs declared by (way_a, effect_a) <-> (way_b, effect_b).
# Covers both intra-Way and cross-Way rivals (AC-DAO-28).
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("kiem", "One Sword"), ("kiem", "Ten Thousand Swords")),
    (("moc", "The Forest Outlives Everything"), ("moc", "Wither and Bloom")),
    (("am_duong", "Perfect Balance"), ("am_duong", "Eternal Day")),
    (("am_duong", "The Two Fish Turn"), ("kim", "Sole Edge")),
    (("am_duong", "The Two Fish Turn"), ("hon_don", "All Five, None of Them")),
    (("kim", "Sole Edge"), ("hon_don", "All Five, None of Them")),
    (("hoa_paint", "The Painted World"), ("tran_array", "Wind and Water")),
    (("tran_array", "A Formation within the Body"), ("tran_array", "Wind and Water")),
    (("nhan_qua", "Outside Karma"), ("nhan_qua", "Every Blow Comes Home")),
    (("nhan_qua", "Outside Karma"), ("nhan_qua", "Heaven Keeps Accounts")),
    (("thu", "One Heart in Many Bodies"), ("thu", "Wild Shape")),
]


def _silhouette_helpers() -> dict[str, Any]:
    """Bundle of planar construction helpers passed to custom SILHOUETTES generators."""
    return {
        "WayBuilder": WayBuilder,
        "SHAPES": SHAPES,
        "price_spec": price_spec,
        "price_mod": price_mod,
        "W_SMALL_TARGET": W_SMALL_TARGET,
        "W_NOTABLE_TARGET": W_NOTABLE_TARGET,
        "rot": _rot,
        "place_local": _place_local,
        "build_way_from_layout": build_way_from_layout,
        "silhouette_lib": silhouette_lib,
    }


def _invoke_silhouette_generator(fn: Callable[..., dict[str, Any]], spec: dict[str, Any]) -> dict[str, Any]:
    """Invoke a custom silhouette callable supporting both `fn(spec)` and `fn(spec, helpers)`."""
    sig = inspect.signature(fn)
    params = [
        p for p in sig.parameters.values()
        if p.kind in (inspect.Parameter.POSITIONAL_ONLY, inspect.Parameter.POSITIONAL_OR_KEYWORD)
    ]
    has_varargs = any(p.kind == inspect.Parameter.VAR_POSITIONAL for p in sig.parameters.values())
    if has_varargs or len(params) >= 2:
        return fn(spec, _silhouette_helpers())
    return fn(spec)


def build_way_from_layout(spec: dict[str, Any]) -> dict[str, Any]:
    """Build one planar Way graph from a declarative Way spec (exact geometry for baseline 24 Ways)."""
    wid = spec["id"]
    wb = WayBuilder(wid, min_spacing=0.68, graze=0.33)
    ox, oy = spec["origin"]
    start_id = wb.add_node(ox, oy, "start", "root", spec["start_name"], [])
    assert start_id == 0

    j1_ids: list[int] = []
    j2_ids: list[int] = []
    road_mods = price_spec(spec["road_spec"], W_SMALL_TARGET)
    r1_default = float(spec["j1_r"])
    r2_default = float(spec["j2_r"])
    r1_per_facet = spec.get("r1_per_facet")
    r2_per_facet = spec.get("r2_per_facet")
    bends = spec["j2_bend"]
    facets = spec["facets"]

    for idx, f in enumerate(facets):
        ang = float(f["angle_deg"])
        r1 = float(r1_per_facet[idx]) if r1_per_facet is not None else r1_default
        r2 = float(r2_per_facet[idx]) if r2_per_facet is not None else r2_default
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
        if not minor_out.get("art") and minor_out.get("host_dao") is None:
            minor_out["host_dao"] = [wid]
        minor_comp = dict(f["minors"][1])
        if not minor_comp.get("art") and minor_comp.get("host_dao") is None:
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
    for cap_item in spec["capstones"]:
        caps_by_facet[cap_item["facet"]].append(cap_item)
    for fid, cap_list in caps_by_facet.items():
        tip, ang = outer_tips[fid]
        if len(cap_list) == 1:
            wb.place_capstone(tip, ang, fid, cap_list[0], dist=1.65)
        else:
            spread = 22.0
            for k, cap_item in enumerate(cap_list):
                offset = -spread + (2.0 * spread * k / max(1, len(cap_list) - 1))
                wb.place_capstone(tip, ang + offset, fid, cap_item, dist=1.8)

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


def _build_way(
    spec: dict[str, Any],
    silhouettes: dict[str, Callable[..., dict[str, Any]]] | None = None,
) -> dict[str, Any]:
    """Build a Way graph via the unified V3 Winged Sword-Crest Fan pattern."""
    _ = silhouettes
    sys.modules.setdefault("export_dao", sys.modules[__name__])
    import pattern_lib
    return pattern_lib.build_v3_upward_fan(spec)


# ---- Modular wave discovery & normalization (tools/design/dao/waves/wave*.py) ----
def discover_wave_paths(waves_dir: str = WAVES_DIR) -> list[str]:
    """Return sorted absolute paths of all wave modules (`wave*.py`) under `waves_dir`."""
    if not os.path.isdir(waves_dir):
        return []
    pattern = os.path.join(waves_dir, "wave*.py")
    return sorted(os.path.abspath(p) for p in glob.glob(pattern) if os.path.isfile(p))


def discover_pattern_paths(patterns_dir: str = PATTERNS_DIR) -> list[str]:
    """Return sorted absolute paths of all pattern modules (`p_*.py`) under `patterns_dir`."""
    if not os.path.isdir(patterns_dir):
        return []
    pattern = os.path.join(patterns_dir, "p_*.py")
    return sorted(os.path.abspath(p) for p in glob.glob(pattern) if os.path.isfile(p))


def resolve_wave_module_path(module_arg: str, waves_dir: str = WAVES_DIR) -> str:
    """Resolve a module name (`wave3_elements`), filename (`wave3_elements.py`), or path."""
    if os.path.isfile(module_arg):
        return os.path.abspath(module_arg)
    cand = module_arg if module_arg.endswith(".py") else f"{module_arg}.py"
    in_waves = os.path.join(waves_dir, cand)
    if os.path.isfile(in_waves):
        return os.path.abspath(in_waves)
    raise FileNotFoundError(f"Wave module {module_arg!r} not found (checked {module_arg!r} and {in_waves!r})")


def load_wave_module(path: str) -> Any:
    """Dynamically load a wave module while ensuring `import export_dao` resolves to this module."""
    sys.modules.setdefault("export_dao", sys.modules[__name__])
    mod_stem = os.path.splitext(os.path.basename(path))[0]
    mod_name = f"_dao_wave_{mod_stem}"
    spec = importlib.util.spec_from_file_location(mod_name, path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Could not create module spec for {path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _parse_cap_endpoint(
    item: Any,
    effect_to_way: dict[str, str],
) -> tuple[str, str] | None:
    """Normalize a rival/capstone endpoint to `(way_id, effect_name)`.

    Accepts:
      - `(way_id, effect_name)` tuple/list
      - `"way_id:effect_name"` string
      - `"effect_name"` string (resolved via unique capstone effect map)
    """
    if isinstance(item, (tuple, list)) and len(item) == 2:
        return (str(item[0]), str(item[1]))
    if isinstance(item, str):
        if ":" in item:
            wid, eff_name = item.split(":", 1)
            return (wid.strip(), eff_name.strip())
        eff_name = item.strip()
        if eff_name in effect_to_way:
            return (effect_to_way[eff_name], eff_name)
        return None
    raise ValueError(f"Unsupported capstone endpoint format: {item!r}")


def _normalize_capstone_tags(
    raw_entries: list[tuple[str, dict[Any, Any]]],
    effect_to_way: dict[str, str],
) -> dict[tuple[str, str], tuple[list[str], list[str]]]:
    """Merge baseline CAPSTONE_TAGS with wave module CAPSTONE_TAGS dicts."""
    merged: dict[tuple[str, str], tuple[list[str], list[str]]] = {
        k: (list(v[0]), list(v[1])) for k, v in CAPSTONE_TAGS.items()
    }
    for src_label, raw_map in raw_entries:
        if not raw_map:
            continue
        if not isinstance(raw_map, dict):
            raise TypeError(f"{src_label}: CAPSTONE_TAGS must be a dict")
        for key, val in raw_map.items():
            ep = _parse_cap_endpoint(key, effect_to_way)
            if ep is None:
                continue
            if isinstance(val, dict):
                c_tags = [str(t) for t in val.get("closes", [])]
                r_tags = [str(t) for t in val.get("requires", [])]
            elif isinstance(val, tuple) and len(val) == 2 and isinstance(val[0], (list, tuple)) and isinstance(val[1], (list, tuple)):
                c_tags = [str(t) for t in val[0]]
                r_tags = [str(t) for t in val[1]]
            elif isinstance(val, list):
                if len(val) == 2 and isinstance(val[0], (list, tuple)) and isinstance(val[1], (list, tuple)):
                    c_tags = [str(t) for t in val[0]]
                    r_tags = [str(t) for t in val[1]]
                else:
                    c_tags = [str(t) for t in val]
                    r_tags = []
            else:
                raise ValueError(f"{src_label}: CAPSTONE_TAGS[{key!r}] invalid value {val!r}")
            prev_c, prev_r = merged.get(ep, ([], []))
            for t in c_tags:
                if t not in prev_c:
                    prev_c.append(t)
            for t in r_tags:
                if t not in prev_r:
                    prev_r.append(t)
            merged[ep] = (prev_c, prev_r)
    return merged


def _collect_wave_inputs(
    wave_paths: list[str],
) -> dict[str, Any]:
    """Load wave modules and validate zero ID/silhouette/generator collisions."""
    base_ids = {s["id"] for s in WAY_SPECS}
    base_sils = {s["silhouette"]: s["id"] for s in WAY_SPECS}

    extra_ways: list[dict[str, Any]] = []
    extra_rivals: list[tuple[str, Any]] = []
    extra_cap_tags: list[tuple[str, dict[Any, Any]]] = []
    stat_prices_extra: dict[str, tuple[float, float, int, str | None]] = {}
    tier_extra: dict[str, str] = {}
    silhouettes: dict[str, Callable[..., dict[str, Any]]] = dict(silhouette_lib.SILHOUETTES)
    mod_effects: dict[str, Any] = {}

    seen_ids: dict[str, str] = {wid: "export_dao.py" for wid in base_ids}
    seen_sils: dict[str, str] = dict(base_sils)
    seen_sil_gens: dict[str, str] = {k: "silhouette_lib.py" for k in silhouettes}

    for path in wave_paths:
        label = os.path.basename(path)
        mod = load_wave_module(path)

        m_tiers = getattr(mod, "TIER_EXTRA", None) or {}
        for tag, tval in m_tiers.items():
            if tag in tier_extra and tier_extra[tag] != tval:
                raise ValueError(f"{label}: TIER_EXTRA[{tag!r}] conflicts across waves")
            tier_extra[tag] = tval

        m_prices = getattr(mod, "STAT_PRICES_EXTRA", None) or {}
        for stat, pval in m_prices.items():
            norm = tuple(pval)
            if stat in stat_prices_extra and stat_prices_extra[stat] != norm:
                raise ValueError(f"{label}: STAT_PRICES_EXTRA[{stat!r}] conflicts across waves")
            stat_prices_extra[stat] = norm  # type: ignore[assignment]

        m_sils = getattr(mod, "SILHOUETTES", None) or {}
        for sname, sfn in m_sils.items():
            if not callable(sfn):
                raise TypeError(f"{label}: SILHOUETTES[{sname!r}] must be callable")
            if sname in seen_sil_gens:
                raise ValueError(f"{label}: duplicate silhouette generator {sname!r} (already in {seen_sil_gens[sname]})")
            silhouettes[sname] = sfn
            seen_sil_gens[sname] = label

        m_ways = getattr(mod, "WAYS", None) or []
        for wspec in m_ways:
            wid = str(wspec.get("id", ""))
            if not wid:
                raise ValueError(f"{label}: Way spec missing 'id'")
            if wid in seen_ids:
                raise ValueError(f"{label}: duplicate Way id {wid!r} (already in {seen_ids[wid]})")
            seen_ids[wid] = label
            sil = str(wspec.get("silhouette", "")).strip()
            if sil:
                if sil in seen_sils:
                    raise ValueError(f"{label}: Way {wid!r} reuses silhouette {sil!r} (already on {seen_sils[sil]!r})")
                seen_sils[sil] = wid
            extra_ways.append(wspec)

        m_rivals = getattr(mod, "RIVAL_PAIRS", None) or []
        for rp in m_rivals:
            extra_rivals.append((label, rp))

        m_ctags = getattr(mod, "CAPSTONE_TAGS", None) or {}
        if m_ctags:
            extra_cap_tags.append((label, m_ctags))

        m_effs = getattr(mod, "EFFECTS", None) or {}
        if isinstance(m_effs, dict):
            mod_effects.update(m_effs)

    for ppath in discover_pattern_paths():
        plabel = os.path.basename(ppath)
        pmod = load_wave_module(ppath)
        p_sils = getattr(pmod, "SILHOUETTES", None) or {}
        for sname, sfn in p_sils.items():
            if not callable(sfn):
                raise TypeError(f"{plabel}: SILHOUETTES[{sname!r}] must be callable")
            silhouettes[sname] = sfn

    return {
        "extra_ways": extra_ways,
        "extra_rivals": extra_rivals,
        "extra_cap_tags": extra_cap_tags,
        "stat_prices_extra": stat_prices_extra,
        "tier_extra": tier_extra,
        "silhouettes": silhouettes,
        "mod_effects": mod_effects,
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
    ("am_duong", "The Two Fish Turn"): (["physical_art", "chaos_only"], []),
    ("kim", "Sole Edge"): (["chaos_only"], ["physical_art"]),
    ("hon_don", "All Five, None of Them"): (["physical_art"], ["chaos_only"]),
    ("kiem", "One Sword"): (["multi_sword_art"], []),
    ("kiem", "Ten Thousand Swords"): ([], ["multi_sword_art"]),
    ("hoa_paint", "The Painted World"): (["laid_formation"], []),
    ("tran_array", "A Formation within the Body"): (["laid_formation"], []),
    ("tran_array", "Wind and Water"): ([], ["laid_formation"]),
}


def pack_way(
    w: dict[str, Any],
    capstone_tags: dict[tuple[str, str], tuple[list[str], list[str]]] | None = None,
) -> dict[str, Any]:
    """Pack a built Way into flat-indexed pure-JSON strings (`mods_pack`, `nodes_pack`, `edges_pack`)
    so 94-Way (~14,100-node) parse + validate + freeze + index stays < 15 ms and <= 4 MB RAM in Godot 4.7."""
    wid = w["id"]
    ctags_map = CAPSTONE_TAGS if capstone_tags is None else capstone_tags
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
        eff_name = n.get("effect", "")
        art_val = n.get("art", "")
        art_id = art_val["id"] if isinstance(art_val, dict) else (str(art_val) if art_val else "")
        if not eff_name:
            if art_id:
                nrows.append(f"{head}\t{nm}\t\t\t\t\t\t\t{art_id}")
            else:
                nrows.append(head if not nm else f"{head}\t{nm}")
        else:
            tc = _TIER_CODE[n["effect_tier"]]
            hdao_list = n.get("host_dao", [wid])
            hdao_s = "" if hdao_list == [wid] else ",".join(hdao_list)
            closes = n.get("closes", "")
            rivals = ",".join(n.get("rivals", []))
            c_tags, r_tags = ctags_map.get((wid, eff_name), ([], []))
            tag_s = "" if (not c_tags and not r_tags) else f"{','.join(c_tags)}|{','.join(r_tags)}"
            if art_id:
                nrows.append(f"{head}\t{nm}\t{eff_name}\t{tc}\t{hdao_s}\t{closes}\t{rivals}\t{tag_s}\t{art_id}")
            elif tag_s:
                nrows.append(f"{head}\t{nm}\t{eff_name}\t{tc}\t{hdao_s}\t{closes}\t{rivals}\t{tag_s}")
            elif closes or rivals or hdao_s:
                nrows.append(f"{head}\t{nm}\t{eff_name}\t{tc}\t{hdao_s}\t{closes}\t{rivals}")
            else:
                nrows.append(f"{head}\t{nm}\t{eff_name}\t{tc}")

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


def _wire_rivals(
    ways: list[dict[str, Any]],
    extra_rivals: list[tuple[str, Any]],
    *,
    allow_deferred_external: bool = False,
) -> list[str]:
    """Wire symmetric rival references (`<way_id>:<node_id>`) on capstone nodes.

    Returns a list of deferred cross-wave rival descriptions (non-empty only when
    `allow_deferred_external=True`, e.g. in `--only-module` dry-run mode).
    """
    loaded_way_ids = {w["id"] for w in ways}
    cap_lookup: dict[tuple[str, str], dict[str, Any]] = {}
    effect_to_way: dict[str, str] = {}
    for w in ways:
        for n in w["nodes"]:
            if n["kind"] == "capstone":
                cap_lookup[(w["id"], n["effect"])] = n
                effect_to_way[n["effect"]] = w["id"]

    all_pairs: list[tuple[str, tuple[str, str], tuple[str, str]]] = [
        ("export_dao.py", a, b) for a, b in RIVAL_PAIRS
    ]
    deferred: list[str] = []
    for src_label, raw_pair in extra_rivals:
        if not isinstance(raw_pair, (tuple, list)) or len(raw_pair) != 2:
            raise ValueError(f"{src_label}: invalid RIVAL_PAIRS entry {raw_pair!r}")
        ep_a = _parse_cap_endpoint(raw_pair[0], effect_to_way)
        ep_b = _parse_cap_endpoint(raw_pair[1], effect_to_way)
        if ep_a is None or ep_b is None:
            if allow_deferred_external:
                deferred.append(f"{src_label}: {raw_pair!r}")
                continue
            raise KeyError(f"{src_label}: unresolved RIVAL_PAIRS entry {raw_pair!r}")
        if (ep_a[0] not in loaded_way_ids or ep_b[0] not in loaded_way_ids) and allow_deferred_external:
            deferred.append(f"{src_label}: {ep_a} <-> {ep_b}")
            continue
        all_pairs.append((src_label, ep_a, ep_b))

    for src_label, (wa, ea), (wb, eb) in all_pairs:
        if (wa, ea) not in cap_lookup:
            raise KeyError(f"{src_label}: rival capstone ({wa!r}, {ea!r}) not found")
        if (wb, eb) not in cap_lookup:
            raise KeyError(f"{src_label}: rival capstone ({wb!r}, {eb!r}) not found")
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
    return deferred


def build_catalog(
    wave_paths: list[str] | None = None,
    *,
    allow_deferred_external_rivals: bool = False,
) -> dict[str, Any]:
    """Build the full packed catalog from baseline 24 Ways + discovered (or explicit) wave modules."""
    paths = discover_wave_paths() if wave_paths is None else list(wave_paths)
    if not paths:
        # Fast exact baseline path (zero extra work, byte-identical on 24 live Ways)
        ways = [_build_way(spec) for spec in sorted(WAY_SPECS, key=lambda s: s["id"])]
        _wire_rivals(ways, [])
        return {
            "schema_version": SCHEMA_VERSION,
            "baseline": BASELINE,
            "constants": CONSTANTS,
            "ways": [pack_way(w) for w in ways],
            "prep_choices": PREP_CHOICES,
        }

    bundle = _collect_wave_inputs(paths)
    all_specs = list(WAY_SPECS) + bundle["extra_ways"]
    with _with_extra_pricing(bundle["stat_prices_extra"], bundle["tier_extra"]):
        ways = [
            _build_way(spec, silhouettes=bundle["silhouettes"])
            for spec in sorted(all_specs, key=lambda s: s["id"])
        ]

    _wire_rivals(ways, bundle["extra_rivals"], allow_deferred_external=allow_deferred_external_rivals)
    effect_to_way = {
        n["effect"]: w["id"]
        for w in ways
        for n in w["nodes"]
        if n["kind"] == "capstone"
    }
    ctags_map = _normalize_capstone_tags(bundle["extra_cap_tags"], effect_to_way)
    return {
        "schema_version": SCHEMA_VERSION,
        "baseline": BASELINE,
        "constants": CONSTANTS,
        "ways": [pack_way(w, capstone_tags=ctags_map) for w in ways],
        "prep_choices": PREP_CHOICES,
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
    prep_choices = data.get("prep_choices")
    if prep_choices is not None:
        lines.append("  ],")
        lines.append('  "prep_choices": [')
        for pi, pc in enumerate(prep_choices):
            pcomma = "," if pi + 1 < len(prep_choices) else ""
            lines.append(f'    {json.dumps(pc, ensure_ascii=False, separators=(", ", ": "))}{pcomma}')
        lines.append("  ]")
    else:
        lines.append("  ]")
    lines.append("}")
    return "\n".join(lines) + "\n"


def _run_only_module(module_arg: str) -> int:
    """Dry-run build + inline planarity/budget/lint verification of one wave module (never writes dao.json)."""
    path = resolve_wave_module_path(module_arg)
    bundle = _collect_wave_inputs([path])
    mod_way_ids = {s["id"] for s in bundle["extra_ways"]}
    if not mod_way_ids:
        print(f"DRY-RUN OK: {path} defines 0 Ways.")
        return 0

    all_specs = list(WAY_SPECS) + bundle["extra_ways"]
    with _with_extra_pricing(bundle["stat_prices_extra"], bundle["tier_extra"]):
        ways_unpacked = [
            _build_way(spec, silhouettes=bundle["silhouettes"])
            for spec in sorted(all_specs, key=lambda s: s["id"])
        ]

    deferred = _wire_rivals(ways_unpacked, bundle["extra_rivals"], allow_deferred_external=True)
    effect_to_way = {
        n["effect"]: w["id"]
        for w in ways_unpacked
        for n in w["nodes"]
        if n["kind"] == "capstone"
    }
    ctags_map = _normalize_capstone_tags(bundle["extra_cap_tags"], effect_to_way)
    catalog = {
        "schema_version": SCHEMA_VERSION,
        "baseline": BASELINE,
        "constants": CONSTANTS,
        "ways": [pack_way(w, capstone_tags=ctags_map) for w in ways_unpacked],
    }

    # Print concise per-Way build metrics for this module's Ways
    c_cost = int(CONSTANTS["dao_node_cost"])
    for w in ways_unpacked:
        if w["id"] not in mod_way_ids:
            continue
        adj: dict[int, list[int]] = collections.defaultdict(list)
        for u, v in w["edges"]:
            adj[u].append(v)
            adj[v].append(u)
        dist = {0: 0}
        q = collections.deque([0])
        while q:
            u = q.popleft()
            for v in adj[u]:
                if v not in dist:
                    dist[v] = dist[u] + 1
                    q.append(v)
        cap_depths = [dist.get(n["id"], -1) for n in w["nodes"] if n["kind"] == "capstone"]
        priced = [
            sum(float(m["w"]) for m in n.get("mods", []))
            for n in w["nodes"]
            if n["kind"] in ("road", "small") or (n["kind"] == "notable" and not n.get("effect") and not n.get("art"))
        ]
        mean_wpt = (sum(priced) / float(c_cost)) / max(1, len(priced))
        print(
            f"  {w['id']:16s} sil={w['silhouette']:24s} nodes={len(w['nodes']):3d} "
            f"edges={len(w['edges']):3d} caps={len(cap_depths)} min_depth={min(cap_depths) if cap_depths else -1:2d} "
            f"mean={mean_wpt:.3f} W/pt"
        )
    for note in deferred:
        print(f"  DEFERRED cross-wave rival: {note}")

    lint_path = os.path.join(HERE, "lint_dao.py")
    if os.path.exists(lint_path):
        import lint_dao  # type: ignore
        known_stats = lint_dao._load_known_stats()
        library_arts = lint_dao._load_library_arts()
        base_effects = lint_dao._load_combat_effects()
        known_effects = (base_effects | set(bundle["mod_effects"].keys())) if base_effects is not None else None
        errors, summary = lint_dao.lint_catalog(
            catalog,
            known_stats=known_stats,
            library_arts=library_arts,
            known_effects=known_effects,
        )
        if errors:
            for err in errors:
                print(f"LINT ERROR: {err}", file=sys.stderr)
            return 1
        print(f"DRY-RUN PASS ({os.path.basename(path)}: {len(mod_way_ids)} Ways): {summary}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Export assets/data/dao.json deterministically.")
    parser.add_argument("--check", action="store_true", help="Verify assets/data/dao.json matches generated output without writing.")
    parser.add_argument("--only-module", default=None, help="Dry-run build + inline planarity/budget lint of a single wave module without writing dao.json.")
    parser.add_argument("--out", default=OUT_PATH, help="Output path (default: assets/data/dao.json).")
    args = parser.parse_args()

    if args.only_module:
        return _run_only_module(args.only_module)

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
