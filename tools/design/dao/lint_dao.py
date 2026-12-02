#!/usr/bin/env python3
"""Schema, geometry, slot-table & Locked Ruling A1 parity linter for assets/data/dao.json.

Validates every AC-DAO-01, 02, 03, 21, 22, 23, 26, 27, 28 invariant from design/gdd/dao.md
and ADR-0016 Decision 1, plus an exhaustive `--selftest` suite proving rejection of intentionally
malformed negative fixtures.

Usage:
  python -I tools/design/dao/lint_dao.py --check
  python -I tools/design/dao/lint_dao.py --check --selftest
"""
from __future__ import annotations

import argparse
import collections
import copy
import json
import math
import os
import re
import sys
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
DEFAULT_DAO_PATH = os.path.join(ROOT, "assets", "data", "dao.json")
LABELS_PATH = os.path.join(ROOT, "assets", "data", "character_stat_labels.json")
COMBAT_LIBRARY_PATH = os.path.join(ROOT, "assets", "data", "combat_library.json")
COMBAT_EFFECTS_PATH = os.path.join(ROOT, "assets", "data", "combat_effects.json")

GRADE_SMALL = 1.2
GRADE_NOTABLE = 8.0
W_BAR_TARGET = 2.58
MEAN_FLOOR_FACTOR = 0.72
MIN_SPACING = 0.6
GRAZE_THRESHOLD = 0.25

VALID_KINDS = {"start", "road", "small", "notable", "capstone"}
VALID_CAPSTONE_TIERS = {"keystone", "enabler"}
VALID_NOTABLE_EFFECT_TIERS = {"major", "minor"}
VALID_DAMAGE_TYPES = {"physical", "force", "fire", "cold", "lightning", "light", "chaos", "soul"}

RARE_STATS = {
    "bonus_slots", "free_slots", "field_plots", "alchemy_yield", "stack_grant",
    "bonus_ward_slots", "beast_slots", "talisman_stock", "artifact_slots", "status_stack_cap",
}
FORBIDDEN_CAP_OR_MULT_EXACT = {
    "resist_cap_pct", "crit_cap_pct", "crit_mult_cap", "c_comp_cap", "q_extras_ceiling_pp",
    "evade_cap", "pierce_cap", "stack_cap", "status_stack_cap",
    "cultivation_speed_mult", "lifespan_mult", "breakthrough_mult", "root_mult", "purity_mult",
}
REQUIRED_CONSTANTS = (
    "dao_node_cost", "dao_premium", "dao_node_count", "dao_node_min", "dao_node_max",
    "dao_keystone_min", "dao_keystone_max", "dao_capstone_depth", "dao_node_tol",
    "dao_rate_cap_pct", "dao_req_purity_min", "dao_shared_minor_max",
    "dao_art_share_max", "dao_two_art_max", "dao_glimpses_per_realm",
    "dao_glimpse_realm_min", "dao_offer_size", "dao_open_min",
    "npc_dao_chance", "npc_dao_share",
)
EFFECT_KEY_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9 '\-,.:/]{1,80}$")


def _is_int(v: Any) -> bool:
    return isinstance(v, int) and not isinstance(v, bool)


def _is_num(v: Any) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(float(v))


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


def _is_forbidden_stat(stat: str) -> bool:
    if stat in FORBIDDEN_CAP_OR_MULT_EXACT:
        return True
    if stat.endswith("_mult") or stat.endswith("_cap") or stat.endswith("_cap_pct") or "_ceiling" in stat:
        return True
    return False


def _is_open_way(way: dict[str, Any]) -> bool:
    req = way.get("req", {})
    if not isinstance(req, dict) or not req:
        return True
    for k in ("elements", "elements_any", "elements_at_least", "variants", "variant", "tech_kinds"):
        v = req.get(k)
        if v:
            return False
    if int(req.get("min_base_elements", 0) or 0) > 0:
        return False
    return True


def _validate_art_record(art: Any, where: str, errors: list[str], library_arts: set[str] | None) -> int:
    """Validate an art node payload (Combat rule 13). Returns 1 if art carries a rider Effect."""
    if isinstance(art, str):
        if not art.strip():
            errors.append(f"{where}: art id string is empty")
        elif library_arts is not None and art not in library_arts:
            errors.append(f"{where}: art '{art}' not found in combat_library.json")
        return 0
    if not isinstance(art, dict):
        errors.append(f"{where}: art must be a string id or Combat art object")
        return 0
    for req_k in ("id", "name", "cost", "cooldown", "parts"):
        if req_k not in art:
            errors.append(f"{where}: art record missing '{req_k}'")
    if not _is_num(art.get("cost")) or float(art.get("cost", -1)) < 0.0:
        errors.append(f"{where}: art cost must be a finite number >= 0")
    if not _is_num(art.get("cooldown")) or float(art.get("cooldown", 0)) <= 0.0:
        errors.append(f"{where}: art cooldown must be > 0")
    parts = art.get("parts")
    if not isinstance(parts, list) or not parts:
        errors.append(f"{where}: art parts must be a non-empty list")
    else:
        for pi, part in enumerate(parts):
            if not isinstance(part, dict):
                errors.append(f"{where}: art.parts[{pi}] must be an object")
                continue
            dtype = str(part.get("type", part.get("dtype", ""))).lower()
            if dtype not in VALID_DAMAGE_TYPES:
                errors.append(f"{where}: art.parts[{pi}] invalid damage type '{dtype}'")
            weight = part.get("share", part.get("coef", part.get("c")))
            if not _is_num(weight) or float(weight) <= 0.0:
                errors.append(f"{where}: art.parts[{pi}] must have positive share/coef")
    return 1 if art.get("rider") else 0


def _capstone_contradicts(a: dict[str, Any], b: dict[str, Any]) -> bool:
    """Detect cross-Way capstone closes vs payload contradictions (AC-DAO-28)."""
    a_closes_tags = set(a.get("closes_tags", []) or [])
    a_req_tags = set(a.get("requires_tags", []) or [])
    b_closes_tags = set(b.get("closes_tags", []) or [])
    b_req_tags = set(b.get("requires_tags", []) or [])
    if (a_closes_tags & b_req_tags) or (b_closes_tags & a_req_tags):
        return True

    ac = str(a.get("closes", "")).lower()
    ar = str(a.get("rule", "")).lower()
    bc = str(b.get("closes", "")).lower()
    br = str(b.get("rule", "")).lower()

    # Pattern 1: single sword art vs requires multiple sword arts / only sword arts
    if ("only one sword art" in ac and ("several sword art" in br or "multiple sword art" in br or "each sword art" in br)) or (
        "only one sword art" in bc and ("several sword art" in ar or "multiple sword art" in ar or "each sword art" in ar)
    ):
        return True
    # Pattern 2: cannot slot Physical arts vs converts all/largest hits to Physical
    if ("cannot slot arts that deal physical" in ac and "convert to physical" in br) or (
        "cannot slot arts that deal physical" in bc and "convert to physical" in ar
    ):
        return True
    # Pattern 3: cannot equip weapon artifact vs requires weapon artifact
    if ("cannot equip a weapon artifact" in ac and "weapon artifact" in br) or (
        "cannot equip a weapon artifact" in bc and "weapon artifact" in ar
    ):
        return True
    return False


def _load_known_stats() -> set[str] | None:
    if not os.path.exists(LABELS_PATH):
        return None
    data = json.load(open(LABELS_PATH, encoding="utf-8"))
    labels = data.get("labels", {})
    return set(labels.keys()) if isinstance(labels, dict) else None


def _load_library_arts() -> set[str] | None:
    if not os.path.exists(COMBAT_LIBRARY_PATH):
        return None
    data = json.load(open(COMBAT_LIBRARY_PATH, encoding="utf-8"))
    arts = data.get("arts", {})
    if isinstance(arts, dict):
        return set(arts.keys())
    if isinstance(arts, list):
        return {str(a.get("id", "")) for a in arts if isinstance(a, dict)}
    return None


def _load_combat_effects() -> set[str] | None:
    if not os.path.exists(COMBAT_EFFECTS_PATH):
        return None
    data = json.load(open(COMBAT_EFFECTS_PATH, encoding="utf-8"))
    effects = data.get("effects", {})
    return set(effects.keys()) if isinstance(effects, dict) else None


_CODE_KIND = {"S": "start", "R": "road", "s": "small", "N": "notable", "K": "capstone"}
_CODE_TIER = {"M": "major", "m": "minor", "K": "keystone", "E": "enabler"}


def unpack_way(way: dict[str, Any]) -> dict[str, Any]:
    """Return a Way dict with expanded `nodes` and `edges` (no-op if already expanded)."""
    if "nodes" in way and "edges" in way:
        return way
    out = dict(way)
    wid = str(way.get("id", ""))
    facets = way.get("facets", [])
    road_name = str(way.get("road_name", ""))
    mod_pal: list[list[dict[str, Any]]] = []
    mp_str = str(way.get("mods_pack", ""))
    if mp_str:
        for line in mp_str.split("\n"):
            mods_list: list[dict[str, Any]] = []
            if line:
                for entry in line.split(";"):
                    parts = entry.split(":")
                    if len(parts) >= 3:
                        m: dict[str, Any] = {
                            "stat": parts[0],
                            "value": float(parts[1]),
                            "w": float(parts[2]),
                        }
                        if len(parts) >= 4 and parts[3]:
                            m["scope"] = parts[3].split(",")
                        mods_list.append(m)
            mod_pal.append(mods_list)

    nodes: list[dict[str, Any]] = []
    np_str = str(way.get("nodes_pack", ""))
    if np_str:
        for nid, line in enumerate(np_str.split("\n")):
            cols = line.split("\t")
            head = cols[0].split(",")
            x = float(head[0])
            y = float(head[1])
            kind = _CODE_KIND.get(head[2], head[2])
            fi_s = head[3] if len(head) > 3 else ""
            mi_s = head[4] if len(head) > 4 else ""
            if fi_s == "":
                facet_id = "root"
                default_sm_name = ""
            else:
                fi = int(fi_s)
                facet_id = str(facets[fi]["id"]) if 0 <= fi < len(facets) else f"bad_facet_{fi}"
                default_sm_name = str(facets[fi].get("small_name", "")) if 0 <= fi < len(facets) else ""
            nm = cols[1] if len(cols) > 1 and cols[1] else (road_name if kind == "road" else (default_sm_name if kind == "small" else ""))
            mods = [dict(m) for m in mod_pal[int(mi_s)]] if mi_s != "" and int(mi_s) < len(mod_pal) else []
            rec: dict[str, Any] = {
                "id": nid, "x": x, "y": y, "kind": kind, "facet": facet_id, "name": nm, "mods": mods,
            }
            if len(cols) > 2 and cols[2]:
                rec["effect"] = cols[2]
                tc = cols[3] if len(cols) > 3 else ""
                rec["effect_tier"] = _CODE_TIER.get(tc, tc)
                rec["hosts"] = ["dao"]
                hdao_s = cols[4] if len(cols) > 4 else ""
                hdao = [wid] if not hdao_s else hdao_s.split(",")
                rec["host_dao"] = hdao
                if len(hdao) > 1:
                    rec["shared_minor"] = True
                if len(cols) > 5 and cols[5]:
                    rec["closes"] = cols[5]
                if len(cols) > 6 and cols[6]:
                    rec["rivals"] = cols[6].split(",")
                if len(cols) > 7 and cols[7]:
                    ct_s, _, rt_s = cols[7].partition("|")
                    if ct_s:
                        rec["closes_tags"] = ct_s.split(",")
                    if rt_s:
                        rec["requires_tags"] = rt_s.split(",")
            if len(cols) > 8 and cols[8]:
                rec["art"] = cols[8]
            nodes.append(rec)

    edges: list[list[int]] = []
    ep_str = str(way.get("edges_pack", ""))
    if ep_str:
        for u, row in enumerate(ep_str.split(";")):
            if not row:
                continue
            for vs in row.split(","):
                if vs:
                    edges.append([u, int(vs)])

    out["nodes"] = nodes
    out["edges"] = edges
    return out


def unpack_catalog(data: dict[str, Any]) -> dict[str, Any]:
    out = dict(data)
    out["ways"] = [unpack_way(w) if isinstance(w, dict) else w for w in data.get("ways", [])]
    return out


def lint_catalog(
    data: dict[str, Any],
    known_stats: set[str] | None = None,
    library_arts: set[str] | None = None,
    known_effects: set[str] | None = None,
) -> tuple[list[str], str]:
    errors: list[str] = []
    if not isinstance(data, dict):
        return ["Top-level dao.json must be a JSON object"], "0 Ways"

    # Validate packed counts before expanding
    raw_ways = data.get("ways")
    if isinstance(raw_ways, list):
        unpacked_ways: list[Any] = []
        for wi, rw in enumerate(raw_ways):
            if isinstance(rw, dict) and "nodes_pack" in rw and "nodes" not in rw:
                uw = unpack_way(rw)
                if "node_count" in rw and int(rw["node_count"]) != len(uw["nodes"]):
                    errors.append(f"{rw.get('id', wi)}: node_count {rw['node_count']} != unpacked {len(uw['nodes'])}")
                if "edge_count" in rw and int(rw["edge_count"]) != len(uw["edges"]):
                    errors.append(f"{rw.get('id', wi)}: edge_count {rw['edge_count']} != unpacked {len(uw['edges'])}")
                unpacked_ways.append(uw)
            else:
                unpacked_ways.append(rw)
        data = {**data, "ways": unpacked_ways}

    sv = data.get("schema_version")
    if not _is_int(sv) or sv < 1:
        errors.append(f"schema_version must be integer >= 1 (got {sv!r})")
    if not isinstance(data.get("baseline"), str) or not data["baseline"].strip():
        errors.append("baseline must be a non-empty string")

    consts = data.get("constants")
    if not isinstance(consts, dict):
        errors.append("constants must be an object")
        return errors, "0 Ways"
    for ck in REQUIRED_CONSTANTS:
        if ck not in consts or not _is_num(consts[ck]):
            errors.append(f"constants.{ck} missing or non-numeric")
    if errors:
        return errors, "0 Ways"

    c_cost = int(consts["dao_node_cost"])
    m_prem = float(consts["dao_premium"])
    n_min = int(consts["dao_node_min"])
    n_max = int(consts["dao_node_max"])
    k_min = int(consts["dao_keystone_min"])
    k_max = int(consts["dao_keystone_max"])
    cap_depth_min = int(consts["dao_capstone_depth"])
    tol = float(consts["dao_node_tol"])
    rate_cap = float(consts["dao_rate_cap_pct"])
    req_purity_min = int(consts["dao_req_purity_min"])
    shared_minor_max = int(consts["dao_shared_minor_max"])
    art_share_max = float(consts["dao_art_share_max"])
    two_art_max = int(consts["dao_two_art_max"])
    glimpses_per_realm = int(consts["dao_glimpses_per_realm"])
    offer_size = int(consts["dao_offer_size"])
    open_min = int(consts["dao_open_min"])

    if c_cost < 1 or m_prem <= 0.0 or tol <= 0.0:
        errors.append("constants dao_node_cost, dao_premium, dao_node_tol must be positive")

    # AC-DAO-21 invariant on open_min
    required_open_min = offer_size + 4 * glimpses_per_realm - 1
    if open_min < required_open_min:
        errors.append(
            f"AC-DAO-21: dao_open_min ({open_min}) < dao_offer_size + 4*dao_glimpses_per_realm - 1 ({required_open_min})"
        )

    w_small = m_prem * c_cost * GRADE_SMALL
    w_small_lo, w_small_hi = w_small * (1.0 - tol) - 1e-6, w_small * (1.0 + tol) + 1e-6
    w_notable = m_prem * c_cost * GRADE_NOTABLE
    w_notable_lo, w_notable_hi = w_notable * (1.0 - tol) - 1e-6, w_notable * (1.0 + tol) + 1e-6
    mean_floor = MEAN_FLOOR_FACTOR * m_prem * W_BAR_TARGET - 1e-6

    ways = data.get("ways")
    if not isinstance(ways, list) or not ways:
        errors.append("ways must be a non-empty list")
        return errors, "0 Ways"

    # Canonical sorted id order + unique ids + unique silhouettes
    seen_ids: set[str] = set()
    prev_id: str | None = None
    seen_silhouettes: dict[str, str] = {}
    open_count = 0
    ways_with_art = 0
    ways_with_two_arts = 0

    # Cross-Way Effect & capstone tracking
    unique_effects: dict[str, tuple[str, str]] = {}         # effect_key -> (way_id, tier)
    minor_effect_hosts: dict[str, set[str]] = collections.defaultdict(set)
    minor_effect_declared_hosts: list[tuple[str, str, list[str]]] = []
    capstones_by_ref: dict[str, dict[str, Any]] = {}        # "way_id:node_id" -> node
    capstones_meta: list[tuple[str, str, dict[str, Any]]] = []  # (way_id, ref, node)

    total_nodes = 0
    for wi, way in enumerate(ways):
        if not isinstance(way, dict):
            errors.append(f"ways[{wi}] must be an object")
            continue
        wid = str(way.get("id", ""))
        if not wid:
            errors.append(f"ways[{wi}]: missing id")
            continue
        if wid in seen_ids:
            errors.append(f"duplicate Way id '{wid}'")
        seen_ids.add(wid)
        if prev_id is not None and wid < prev_id:
            errors.append(f"ways not in canonical sorted id order: '{wid}' after '{prev_id}'")
        prev_id = wid

        for req_str in ("name", "title", "gloss", "summary", "category", "accent"):
            if not isinstance(way.get(req_str), str) or not str(way[req_str]).strip():
                errors.append(f"{wid}: missing or empty '{req_str}'")

        sil = way.get("silhouette")
        if sil is not None:
            sil_s = str(sil).strip()
            if not sil_s:
                errors.append(f"{wid}: empty silhouette")
            elif sil_s in seen_silhouettes:
                errors.append(f"{wid}: reuses silhouette '{sil_s}' already used by '{seen_silhouettes[sil_s]}'")
            else:
                seen_silhouettes[sil_s] = wid

        if _is_open_way(way):
            open_count += 1
        else:
            req = way.get("req", {})
            for grp in ("elements", "elements_any", "variants", "variant"):
                if grp in req and req[grp] is not None:
                    if not isinstance(req[grp], dict):
                        errors.append(f"{wid}: req.{grp} must be an object")
                    else:
                        for ek, pv in req[grp].items():
                            if not _is_num(pv) or float(pv) < req_purity_min:
                                errors.append(f"{wid}: req.{grp}.{ek} ({pv}) < dao_req_purity_min ({req_purity_min})")
            if "elements_at_least" in req and req["elements_at_least"] is not None:
                eal = req["elements_at_least"]
                if not isinstance(eal, dict):
                    errors.append(f"{wid}: req.elements_at_least must be an object")
                else:
                    cnt = eal.get("count")
                    pur = eal.get("purity")
                    if not _is_int(cnt) or cnt < 1 or cnt > 5:
                        errors.append(f"{wid}: req.elements_at_least.count ({cnt!r}) must be integer in [1, 5]")
                    if not _is_num(pur) or float(pur) < req_purity_min:
                        errors.append(f"{wid}: req.elements_at_least.purity ({pur!r}) < dao_req_purity_min ({req_purity_min})")

        facets = way.get("facets")
        facet_ids: set[str] = set()
        if not isinstance(facets, list) or len(facets) != 5:
            errors.append(f"{wid}: must have exactly 5 facets")
        else:
            for fi, f in enumerate(facets):
                if not isinstance(f, dict) or not str(f.get("id", "")).strip():
                    errors.append(f"{wid}: facets[{fi}] missing id")
                    continue
                fid = str(f["id"])
                if fid in facet_ids:
                    errors.append(f"{wid}: duplicate facet id '{fid}'")
                facet_ids.add(fid)
                if not str(f.get("name", "")).strip() or not str(f.get("gloss", "")).strip():
                    errors.append(f"{wid}: facet '{fid}' missing name or gloss")

        theme_stats = way.get("theme_stats")
        if not isinstance(theme_stats, list) or not theme_stats:
            errors.append(f"{wid}: theme_stats must be a non-empty list")
            theme_stat_set: set[str] = set()
        else:
            theme_stat_set = {str(s) for s in theme_stats}

        nodes = way.get("nodes")
        edges = way.get("edges")
        start_id = way.get("start_id", 0)
        if not isinstance(nodes, list) or not isinstance(edges, list):
            errors.append(f"{wid}: nodes and edges must be lists")
            continue

        n_count = len(nodes)
        total_nodes += n_count
        if n_count < n_min or n_count > n_max:
            errors.append(f"{wid}: AC-DAO-01 node count {n_count} outside [{n_min}, {n_max}]")

        node_by_id: dict[int, dict[str, Any]] = {}
        starts = 0
        for ni, n in enumerate(nodes):
            if not isinstance(n, dict):
                errors.append(f"{wid}: nodes[{ni}] must be an object")
                continue
            nid = n.get("id")
            if not _is_int(nid) or nid < 0:
                errors.append(f"{wid}: nodes[{ni}] invalid id {nid!r}")
                continue
            if nid in node_by_id:
                errors.append(f"{wid}: duplicate node id {nid}")
            node_by_id[nid] = n
            if not _is_num(n.get("x")) or not _is_num(n.get("y")):
                errors.append(f"{wid}#{nid}: invalid x/y coordinates")
            kind = str(n.get("kind", ""))
            if kind not in VALID_KINDS:
                errors.append(f"{wid}#{nid}: invalid kind '{kind}'")
            if kind == "start":
                starts += 1
            elif str(n.get("facet", "")) not in facet_ids:
                errors.append(f"{wid}#{nid}: unknown facet '{n.get('facet')}'")

        if starts != 1:
            errors.append(f"{wid}: expected exactly 1 start node, got {starts}")
        if not _is_int(start_id) or start_id not in node_by_id or node_by_id[start_id].get("kind") != "start":
            errors.append(f"{wid}: start_id {start_id!r} must reference the start node")

        # Adjacency & edge integrity
        adj: dict[int, list[int]] = collections.defaultdict(list)
        edge_pairs: list[tuple[int, int]] = []
        seen_edges: set[tuple[int, int]] = set()
        for ei, e in enumerate(edges):
            if not isinstance(e, list) or len(e) != 2 or not _is_int(e[0]) or not _is_int(e[1]):
                errors.append(f"{wid}: edges[{ei}] invalid pair {e!r}")
                continue
            u, v = int(e[0]), int(e[1])
            if u == v or u not in node_by_id or v not in node_by_id:
                errors.append(f"{wid}: edges[{ei}] references invalid node ({u}, {v})")
                continue
            key = (u, v) if u < v else (v, u)
            if key in seen_edges:
                errors.append(f"{wid}: duplicate edge {key}")
                continue
            seen_edges.add(key)
            edge_pairs.append(key)
            adj[u].append(v)
            adj[v].append(u)

        # BFS reachability & distances from start_id (AC-DAO-27)
        dist: dict[int, int] = {}
        if _is_int(start_id) and start_id in node_by_id:
            dist[start_id] = 0
            q = collections.deque([start_id])
            while q:
                u = q.popleft()
                for v in adj[u]:
                    if v not in dist:
                        dist[v] = dist[u] + 1
                        q.append(v)
            unreached = [nid for nid in node_by_id if nid not in dist]
            if unreached:
                errors.append(f"{wid}: AC-DAO-27 {len(unreached)} unreachable nodes from start (e.g. #{unreached[0]})")

        # Geometry: pairwise spacing >= 0.6, zero edge crossings, zero node-on-edge grazing (AC-DAO-27)
        pts = {nid: (float(n["x"]), float(n["y"])) for nid, n in node_by_id.items() if _is_num(n.get("x")) and _is_num(n.get("y"))}
        nid_list = sorted(pts.keys())
        spacing_bad = 0
        for i in range(len(nid_list)):
            a = nid_list[i]
            pa = pts[a]
            for j in range(i + 1, len(nid_list)):
                b = nid_list[j]
                d_ab = math.dist(pa, pts[b])
                if d_ab < MIN_SPACING - 1e-6:
                    spacing_bad += 1
                    if spacing_bad <= 3:
                        errors.append(f"{wid}: AC-DAO-27 spacing {d_ab:.3f} < {MIN_SPACING} between #{a} and #{b}")
        if spacing_bad > 3:
            errors.append(f"{wid}: AC-DAO-27 total {spacing_bad} node pairs closer than {MIN_SPACING}")

        crossings = 0
        for i in range(len(edge_pairs)):
            u1, v1 = edge_pairs[i]
            if u1 not in pts or v1 not in pts:
                continue
            p1, p2 = pts[u1], pts[v1]
            minx1, maxx1 = (p1[0], p2[0]) if p1[0] < p2[0] else (p2[0], p1[0])
            miny1, maxy1 = (p1[1], p2[1]) if p1[1] < p2[1] else (p2[1], p1[1])
            for j in range(i + 1, len(edge_pairs)):
                u2, v2 = edge_pairs[j]
                if u1 == u2 or u1 == v2 or v1 == u2 or v1 == v2:
                    continue
                if u2 not in pts or v2 not in pts:
                    continue
                p3, p4 = pts[u2], pts[v2]
                if maxx1 < min(p3[0], p4[0]) or max(p3[0], p4[0]) < minx1 or maxy1 < min(p3[1], p4[1]) or max(p3[1], p4[1]) < miny1:
                    continue
                if _seg_cross(p1, p2, p3, p4):
                    crossings += 1
                    if crossings <= 3:
                        errors.append(f"{wid}: AC-DAO-27 crossing edges ({u1},{v1}) x ({u2},{v2})")
        if crossings > 3:
            errors.append(f"{wid}: AC-DAO-27 total {crossings} edge crossings")

        grazings = 0
        for u, v in edge_pairs:
            if u not in pts or v not in pts:
                continue
            pu, pv = pts[u], pts[v]
            for nid in nid_list:
                if nid == u or nid == v:
                    continue
                if _pseg(pts[nid], pu, pv) < GRAZE_THRESHOLD:
                    grazings += 1
                    if grazings <= 3:
                        errors.append(f"{wid}: AC-DAO-27 node #{nid} sits on edge ({u},{v})")
        if grazings > 3:
            errors.append(f"{wid}: AC-DAO-27 total {grazings} grazing nodes")

        # Per-node W bands, slot table, rate cap, forbidden stats, theme_stats
        priced_w_sum = 0.0
        priced_count = 0
        cult_speed_sum = 0.0
        capstones_count = 0
        cap_shift_count = 0
        facet_majors: dict[str, int] = collections.Counter()
        facet_minors: dict[str, int] = collections.Counter()
        facet_arts: dict[str, int] = collections.Counter()
        way_arts = 0
        way_shared_minors = 0

        for nid in sorted(node_by_id.keys()):
            n = node_by_id[nid]
            kind = str(n.get("kind", ""))
            fid = str(n.get("facet", ""))
            where = f"{wid}#{nid}"
            mods = n.get("mods", [])
            if not isinstance(mods, list):
                errors.append(f"{where}: mods must be a list")
                mods = []

            has_effect = "effect" in n and n["effect"] not in (None, "")
            has_art = "art" in n and n["art"] not in (None, "")
            rare_count_on_node = 0
            node_w = 0.0

            for mi, m in enumerate(mods):
                if not isinstance(m, dict):
                    errors.append(f"{where}: mods[{mi}] must be an object")
                    continue
                st = str(m.get("stat", ""))
                val = m.get("value")
                w_val = m.get("w")
                if not st or not _is_num(val) or not _is_num(w_val):
                    errors.append(f"{where}: mods[{mi}] missing valid stat/value/w")
                    continue
                if _is_forbidden_stat(st):
                    errors.append(f"{where}: AC-DAO-22 forbidden cap-raise or root-multiplier stat '{st}'")
                if st in RARE_STATS:
                    rare_count_on_node += 1
                    if kind != "capstone":
                        errors.append(f"{where}: AC-DAO-22 rare stat '{st}' forbidden on {kind}")
                elif st not in theme_stat_set:
                    errors.append(f"{where}: AC-DAO-23 stat '{st}' not in {wid}.theme_stats")
                if known_stats is not None and st not in known_stats and st not in RARE_STATS:
                    errors.append(f"{where}: stat '{st}' not in character_stat_labels.json")
                if st == "cultivation_speed_pct":
                    cult_speed_sum += float(val)
                node_w += float(w_val)

            if isinstance(n.get("rare_mods"), list):
                rare_count_on_node += len(n["rare_mods"])
                if kind != "capstone" and len(n["rare_mods"]) > 0:
                    errors.append(f"{where}: rare_mods allowed only on capstones")

            if kind == "start":
                if has_effect or has_art:
                    errors.append(f"{where}: AC-DAO-28 start node cannot carry an Effect or art")
            elif kind in ("road", "small"):
                if has_effect or has_art:
                    errors.append(f"{where}: AC-DAO-28 {kind} node cannot carry an Effect or art")
                if not mods:
                    errors.append(f"{where}: AC-DAO-01 {kind} node must carry stat lines")
                elif node_w < w_small_lo or node_w > w_small_hi:
                    errors.append(
                        f"{where}: AC-DAO-01 {kind} W={node_w:.3f} outside [{w_small_lo:.2f}, {w_small_hi:.2f}]"
                    )
                priced_w_sum += node_w
                priced_count += 1
            elif kind == "notable":
                if has_effect and has_art:
                    errors.append(f"{where}: AC-DAO-28 notable cannot carry both Effect and art")
                elif has_effect:
                    eff = n["effect"]
                    if not isinstance(eff, str) or not EFFECT_KEY_RE.match(eff):
                        errors.append(f"{where}: invalid canonical English Effect key {eff!r}")
                    elif known_effects is not None and eff.split(" (")[0] not in known_effects:
                        errors.append(f"{where}: AC-DAO-22 Effect '{eff}' not found in combat_effects.json")
                    tier = str(n.get("effect_tier", ""))
                    if tier not in VALID_NOTABLE_EFFECT_TIERS:
                        errors.append(f"{where}: AC-DAO-28 notable Effect tier must be major/minor (got '{tier}')")
                    hosts = n.get("hosts", [])
                    if not isinstance(hosts, list) or "dao" not in hosts:
                        errors.append(f"{where}: AC-DAO-28 Effect '{eff}' must list 'dao' in hosts")
                    hdao = n.get("host_dao", [wid])
                    if not isinstance(hdao, list) or wid not in hdao:
                        errors.append(f"{where}: AC-DAO-23 Effect '{eff}' host_dao must include '{wid}'")
                    if tier == "major":
                        facet_majors[fid] += 1
                        if isinstance(eff, str):
                            if eff in unique_effects:
                                prev_w, prev_t = unique_effects[eff]
                                errors.append(f"{where}: AC-DAO-23 major Effect '{eff}' duplicates {prev_t} in '{prev_w}'")
                            else:
                                unique_effects[eff] = (wid, "major")
                        if isinstance(hdao, list) and len(hdao) > 1:
                            errors.append(f"{where}: AC-DAO-23 major Effect '{eff}' cannot be shared across Ways")
                    elif tier == "minor":
                        facet_minors[fid] += 1
                        if isinstance(eff, str):
                            if eff in unique_effects:
                                prev_w, prev_t = unique_effects[eff]
                                errors.append(f"{where}: AC-DAO-23 minor Effect '{eff}' collides with {prev_t} in '{prev_w}'")
                            minor_effect_hosts[eff].add(wid)
                            if isinstance(hdao, list):
                                minor_effect_declared_hosts.append((where, eff, sorted(str(x) for x in hdao)))
                            is_shared = bool(n.get("shared_minor", False)) or (isinstance(hdao, list) and len(hdao) > 1)
                            if is_shared:
                                way_shared_minors += 1
                elif has_art:
                    facet_arts[fid] += 1
                    way_arts += 1
                    rider_count = _validate_art_record(n["art"], where, errors, library_arts)
                    facet_minors[fid] += rider_count
                else:
                    if not mods:
                        errors.append(f"{where}: AC-DAO-01 stat notable must carry stat lines")
                    elif node_w < w_notable_lo or node_w > w_notable_hi:
                        errors.append(
                            f"{where}: AC-DAO-01 notable W={node_w:.3f} outside [{w_notable_lo:.2f}, {w_notable_hi:.2f}]"
                        )
                    priced_w_sum += node_w
                    priced_count += 1
            elif kind == "capstone":
                capstones_count += 1
                if nid in dist and dist[nid] < cap_depth_min:
                    errors.append(
                        f"{where}: AC-DAO-27 capstone depth {dist[nid]} < dao_capstone_depth ({cap_depth_min})"
                    )
                eff = n.get("effect")
                if not isinstance(eff, str) or not EFFECT_KEY_RE.match(eff):
                    errors.append(f"{where}: AC-DAO-28 capstone must carry exactly one valid Effect key")
                elif known_effects is not None and eff.split(" (")[0] not in known_effects:
                    errors.append(f"{where}: AC-DAO-22 capstone Effect '{eff}' not found in combat_effects.json")
                if n.get("extra_effects"):
                    errors.append(f"{where}: AC-DAO-28 capstone cannot carry multiple Effects")
                tier = str(n.get("effect_tier", ""))
                if tier not in VALID_CAPSTONE_TIERS:
                    errors.append(f"{where}: AC-DAO-28 capstone effect_tier must be keystone/enabler (got '{tier}')")
                if not isinstance(n.get("closes"), str) or not n["closes"].strip():
                    errors.append(f"{where}: AC-DAO-28 capstone must declare non-empty 'closes'")
                hosts = n.get("hosts", [])
                if not isinstance(hosts, list) or "dao" not in hosts:
                    errors.append(f"{where}: AC-DAO-28 capstone Effect '{eff}' must list 'dao' in hosts")
                if rare_count_on_node > 1:
                    errors.append(f"{where}: AC-DAO-28 capstone has {rare_count_on_node} rare modifiers (max 1)")
                if n.get("cap_shift"):
                    cap_shift_count += 1
                if isinstance(eff, str):
                    if eff in unique_effects:
                        prev_w, prev_t = unique_effects[eff]
                        errors.append(f"{where}: AC-DAO-23 capstone Effect '{eff}' duplicates {prev_t} in '{prev_w}'")
                    else:
                        unique_effects[eff] = (wid, tier)
                ref = f"{wid}:{nid}"
                capstones_by_ref[ref] = n
                capstones_meta.append((wid, ref, n))

        # Per-Way aggregate invariants
        if capstones_count < k_min or capstones_count > k_max:
            errors.append(f"{wid}: AC-DAO-27 capstone count {capstones_count} outside [{k_min}, {k_max}]")
        if cap_shift_count > 1:
            errors.append(f"{wid}: Dao rule 4 allows at most 1 cap-shift capstone (got {cap_shift_count})")

        if priced_count == 0:
            errors.append(f"{wid}: AC-DAO-01 has 0 priced stat nodes")
        else:
            mean_wpt = (priced_w_sum / float(c_cost)) / float(priced_count)
            if mean_wpt < mean_floor:
                errors.append(
                    f"{wid}: AC-DAO-01 priced mean {mean_wpt:.3f} W/pt < floor {mean_floor:.3f} W/pt"
                )

        for fid in sorted(facet_ids):
            if facet_majors[fid] > 1:
                errors.append(f"{wid}.{fid}: AC-DAO-28 {facet_majors[fid]} major Effects (max 1)")
            if facet_minors[fid] > 2:
                errors.append(f"{wid}.{fid}: AC-DAO-28 {facet_minors[fid]} minor Effects (max 2)")
            if facet_arts[fid] > 1:
                errors.append(f"{wid}.{fid}: AC-DAO-28 {facet_arts[fid]} arts in one facet (max 1)")

        if way_shared_minors > shared_minor_max:
            errors.append(f"{wid}: AC-DAO-23 {way_shared_minors} shared minor Effects (max {shared_minor_max})")

        two_art_ok = bool(way.get("two_art_exception", False))
        if way_arts > 2 or (way_arts == 2 and not two_art_ok):
            errors.append(f"{wid}: AC-DAO-28 {way_arts} arts exceeds limit (two_art_exception={two_art_ok})")
        if way_arts >= 1:
            ways_with_art += 1
        if way_arts == 2:
            ways_with_two_arts += 1

        if cult_speed_sum > rate_cap + 1e-6:
            errors.append(f"{wid}: AC-DAO-26 cultivation_speed_pct sum {cult_speed_sum:.2f}% > {rate_cap:.2f}%")

    # Catalogue-wide checks
    if open_count < open_min:
        errors.append(f"AC-DAO-21: only {open_count} open Ways, need >= dao_open_min ({open_min})")

    art_share = ways_with_art / float(len(ways))
    if art_share > art_share_max + 1e-9:
        errors.append(f"AC-DAO-28: art-holding Way share {art_share:.3f} > dao_art_share_max ({art_share_max})")
    if ways_with_two_arts > two_art_max:
        errors.append(f"AC-DAO-28: {ways_with_two_arts} Ways hold 2 arts > dao_two_art_max ({two_art_max})")

    # Shared minor host_dao consistency across Ways (AC-DAO-23)
    for where, eff, declared in minor_effect_declared_hosts:
        actual = sorted(minor_effect_hosts[eff])
        if len(actual) > 1 and declared != actual:
            errors.append(f"{where}: AC-DAO-23 shared minor '{eff}' host_dao {declared} != actual hosting Ways {actual}")
        if eff in unique_effects:
            prev_w, prev_t = unique_effects[eff]
            errors.append(f"{where}: AC-DAO-23 minor Effect '{eff}' collides with {prev_t} in '{prev_w}'")

    # Symmetric rival declarations & cross-Way contradiction checks (AC-DAO-28)
    for wid, ref, cap_node in capstones_meta:
        rivals = cap_node.get("rivals", [])
        if not isinstance(rivals, list):
            errors.append(f"{ref}: rivals must be a list")
            continue
        for other_ref in rivals:
            if not isinstance(other_ref, str) or other_ref not in capstones_by_ref:
                errors.append(f"{ref}: AC-DAO-28 rival '{other_ref}' does not reference an existing capstone")
                continue
            if other_ref == ref:
                errors.append(f"{ref}: AC-DAO-28 capstone cannot be its own rival")
                continue
            other_rivals = capstones_by_ref[other_ref].get("rivals", [])
            if ref not in other_rivals:
                errors.append(f"{ref}: AC-DAO-28 asymmetric rival — '{other_ref}' does not list '{ref}' back")

    for i in range(len(capstones_meta)):
        wi, ref_i, ni = capstones_meta[i]
        rivals_i = set(ni.get("rivals", []) or [])
        for j in range(i + 1, len(capstones_meta)):
            wj, ref_j, nj = capstones_meta[j]
            if wi == wj:
                continue
            if _capstone_contradicts(ni, nj):
                rivals_j = set(nj.get("rivals", []) or [])
                if ref_j not in rivals_i or ref_i not in rivals_j:
                    errors.append(
                        f"AC-DAO-28: cross-Way contradictory capstones {ref_i} ('{ni.get('effect')}') and "
                        f"{ref_j} ('{nj.get('effect')}') must be marked symmetric rivals"
                    )

    summary = f"{len(ways)} Ways ({open_count} open), {total_nodes} nodes, {len(capstones_meta)} capstones, 0 errors"
    return errors, summary


# ---- Self-test negative & positive fixtures (AC-DAO-01, 21-23, 26-28) ----
def run_selftest(base_catalog: dict[str, Any]) -> list[str]:
    base_catalog = unpack_catalog(base_catalog)
    failures: list[str] = []

    def expect_fail(label: str, mutated: dict[str, Any], needle: str) -> None:
        errs, _ = lint_catalog(mutated)
        if not errs:
            failures.append(f"selftest '{label}': expected failure containing '{needle}', got PASS")
        elif not any(needle in e for e in errs):
            failures.append(f"selftest '{label}': expected '{needle}' in errors, got {errs[:3]}")

    def expect_pass(label: str, mutated: dict[str, Any]) -> None:
        errs, _ = lint_catalog(mutated)
        if errs:
            failures.append(f"selftest '{label}': expected PASS, got {errs[:3]}")

    def kiem_of(cat: dict[str, Any]) -> dict[str, Any]:
        return next(w for w in cat["ways"] if w["id"] == "kiem")

    # 1. Small node at 1.8 W fails; 3.0 W fails (AC-DAO-01)
    for bad_w in (1.8, 3.0):
        c = copy.deepcopy(base_catalog)
        sm = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "small")
        sm["mods"] = [{"stat": "attack_pct", "value": bad_w, "w": bad_w}]
        expect_fail(f"small_{bad_w}W", c, "AC-DAO-01")

    # 2. Notable at 12 W fails; 20 W fails (AC-DAO-01)
    for bad_w in (12.0, 20.0):
        c = copy.deepcopy(base_catalog)
        nt = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "notable" and not n.get("effect"))
        nt["mods"] = [{"stat": "attack_pct", "value": bad_w, "w": bad_w}]
        expect_fail(f"notable_{bad_w}W", c, "AC-DAO-01")

    # 3. dao_premium = 1.5 band scaling (AC-DAO-01)
    c = copy.deepcopy(base_catalog)
    c["constants"]["dao_premium"] = 1.5
    for w in c["ways"]:
        for n in w["nodes"]:
            for m in n.get("mods", []):
                m["w"] = round(float(m["w"]) * 1.5, 4)
    expect_pass("dao_premium_1.5_scaled", c)

    # 4. Priced mean below floor fails (AC-DAO-01)
    c = copy.deepcopy(base_catalog)
    for n in kiem_of(c)["nodes"]:
        if n["kind"] == "notable" and not n.get("effect"):
            n["mods"] = [{"stat": "attack_pct", "value": 12.8, "w": 12.8}]
        elif n["kind"] in ("small", "road"):
            n["mods"] = [{"stat": "attack_pct", "value": 1.92, "w": 1.92}]
    expect_fail("low_priced_mean", c, "priced mean")

    # 5. Unreachable node fails (AC-DAO-27)
    c = copy.deepcopy(base_catalog)
    kw = kiem_of(c)
    sm = next(n for n in kw["nodes"] if n["kind"] == "small")
    kw["edges"] = [e for e in kw["edges"] if sm["id"] not in e]
    expect_fail("unreachable_node", c, "unreachable")

    # 6. Crossing edges fail (AC-DAO-27)
    c = copy.deepcopy(base_catalog)
    kw = kiem_of(c)
    nid0 = len(kw["nodes"])
    base_sm = {"kind": "small", "facet": "intent", "name": "X", "mods": [{"stat": "attack_pct", "value": 2.4, "w": 2.4}]}
    kw["nodes"].append({**base_sm, "id": nid0, "x": 100.0, "y": 100.0})
    kw["nodes"].append({**base_sm, "id": nid0 + 1, "x": 102.0, "y": 102.0})
    kw["nodes"].append({**base_sm, "id": nid0 + 2, "x": 100.0, "y": 102.0})
    kw["nodes"].append({**base_sm, "id": nid0 + 3, "x": 102.0, "y": 100.0})
    kw["edges"].extend([[0, nid0], [nid0, nid0 + 1], [nid0, nid0 + 2], [nid0 + 2, nid0 + 3]])
    expect_fail("crossing_edges", c, "crossing edges")

    # 7. Spacing < 0.6 fails (AC-DAO-27)
    c = copy.deepcopy(base_catalog)
    kw = kiem_of(c)
    kw["nodes"][2]["x"] = kw["nodes"][1]["x"] + 0.3
    kw["nodes"][2]["y"] = kw["nodes"][1]["y"]
    expect_fail("spacing_lt_0.6", c, "spacing")

    # 8. Capstone at depth 9 fails (AC-DAO-27)
    c = copy.deepcopy(base_catalog)
    kw = kiem_of(c)
    cap = next(n for n in kw["nodes"] if n["kind"] == "capstone")
    # Connect start -> chain of 8 nodes -> cap (depth 9)
    chain = [0]
    for step in range(8):
        nid = len(kw["nodes"])
        kw["nodes"].append({
            "id": nid, "x": -100.0 - step * 1.5, "y": -100.0,
            "kind": "small", "facet": "intent", "name": f"Short{step}",
            "mods": [{"stat": "attack_pct", "value": 2.4, "w": 2.4}],
        })
        kw["edges"].append([chain[-1], nid])
        chain.append(nid)
    kw["edges"].append([chain[-1], cap["id"]])
    expect_fail("capstone_depth_9", c, "capstone depth")

    # 9. 1 capstone or 7 capstones fails (AC-DAO-27)
    c = copy.deepcopy(base_catalog)
    kw = kiem_of(c)
    caps = [n for n in kw["nodes"] if n["kind"] == "capstone"]
    for extra_cap in caps[1:]:
        extra_cap["kind"] = "small"
        extra_cap["mods"] = [{"stat": "attack_pct", "value": 2.4, "w": 2.4}]
        for k in ("effect", "effect_tier", "hosts", "host_dao", "rule", "closes", "rivals"):
            extra_cap.pop(k, None)
    expect_fail("only_1_capstone", c, "capstone count 1")

    c = copy.deepcopy(base_catalog)
    kw = kiem_of(c)
    cap_anchor = next(n for n in kw["nodes"] if n["kind"] == "capstone")
    nid_new = len(kw["nodes"])
    kw["nodes"].append({
        "id": nid_new, "x": cap_anchor["x"] + 1.5, "y": cap_anchor["y"] + 1.5,
        "kind": "capstone", "facet": "body", "name": "Extra Cap", "mods": [],
        "effect": "Seventh Blade", "effect_tier": "keystone", "hosts": ["dao"],
        "host_dao": ["kiem"], "rule": "Extra.", "closes": "Something.",
    })
    kw["edges"].append([cap_anchor["id"], nid_new])
    expect_fail("seven_capstones", c, "capstone count 7")

    # 10. 2 major or 3 minor Effects in one facet fail (AC-DAO-28)
    c = copy.deepcopy(base_catalog)
    nt = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "notable" and not n.get("effect") and n["facet"] == "intent")
    nt["mods"] = []
    nt["effect"] = "Extra Major Test"
    nt["effect_tier"] = "major"
    nt["hosts"] = ["dao"]
    nt["host_dao"] = ["kiem"]
    expect_fail("two_majors_in_facet", c, "2 major Effects")

    c = copy.deepcopy(base_catalog)
    nt = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "notable" and not n.get("effect") and n["facet"] == "intent")
    nt["mods"] = []
    nt["effect"] = "Extra Minor Test"
    nt["effect_tier"] = "minor"
    nt["hosts"] = ["dao"]
    nt["host_dao"] = ["kiem"]
    expect_fail("three_minors_in_facet", c, "3 minor Effects")

    # 11. Small/road node holding Effect fails (AC-DAO-28)
    c = copy.deepcopy(base_catalog)
    rd = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "road")
    rd["effect"] = "Bad Road Effect"
    expect_fail("road_effect", c, "road node cannot carry")

    # 12. Capstone with tier=major or 2 rare modifiers fails (AC-DAO-28)
    c = copy.deepcopy(base_catalog)
    cap = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "capstone")
    cap["effect_tier"] = "major"
    expect_fail("capstone_tier_major", c, "capstone effect_tier")

    c = copy.deepcopy(base_catalog)
    cap = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "capstone")
    cap["mods"] = [
        {"stat": "bonus_slots", "value": 1, "w": 20.0},
        {"stat": "artifact_slots", "value": 1, "w": 25.0},
    ]
    expect_fail("capstone_two_rare_mods", c, "rare modifiers")

    # 13. 5 shared minors in one Way fails (AC-DAO-23)
    c = copy.deepcopy(base_catalog)
    kw = kiem_of(c)
    minors = [n for n in kw["nodes"] if n["kind"] == "notable" and n.get("effect_tier") == "minor"]
    for mn in minors[:5]:
        mn["shared_minor"] = True
    expect_fail("five_shared_minors", c, "5 shared minor Effects")

    # 14. Shared major across two Ways fails (AC-DAO-23)
    c = copy.deepcopy(base_catalog)
    maj_kiem = next(n for n in kiem_of(c)["nodes"] if n.get("effect_tier") == "major")
    maj_kim = next(n for n in next(w for w in c["ways"] if w["id"] == "kim")["nodes"] if n.get("effect_tier") == "major")
    maj_kim["effect"] = maj_kiem["effect"]
    expect_fail("shared_major", c, "duplicates major")

    # 15. Asymmetric rival fails (AC-DAO-28)
    c = copy.deepcopy(base_catalog)
    cap_with_rival = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "capstone" and n.get("rivals"))
    other_ref = cap_with_rival["rivals"][0]
    other_wid, other_nid_s = other_ref.split(":")
    other_way = next(w for w in c["ways"] if w["id"] == other_wid)
    other_node = next(n for n in other_way["nodes"] if n["id"] == int(other_nid_s))
    other_node["rivals"] = []
    expect_fail("asymmetric_rival", c, "asymmetric rival")

    # 16. Cross-Way contradictory capstones without rival marks fail (AC-DAO-28)
    c = copy.deepcopy(base_catalog)
    for w in c["ways"]:
        for n in w["nodes"]:
            if n.get("effect") in ("The Two Fish Turn", "Sole Edge"):
                n["rivals"] = []
    expect_fail("cross_way_unmarked_contradiction", c, "cross-Way contradictory capstones")

    # 17. Rate cap: 11% cultivation_speed_pct fails; exactly 10% passes; 12 alchemy_success lines pass (AC-DAO-26)
    c = copy.deepcopy(base_catalog)
    thoi = next(w for w in c["ways"] if w["id"] == "thoi")
    sm_nodes = [n for n in thoi["nodes"] if n["kind"] == "small"]
    for sn in sm_nodes[:4]:
        sn["mods"] = [{"stat": "cultivation_speed_pct", "value": 1.0, "w": 2.2}]
    expect_fail("cultivation_speed_11pct", c, "AC-DAO-26")

    c = copy.deepcopy(base_catalog)
    thoi = next(w for w in c["ways"] if w["id"] == "thoi")
    for n in thoi["nodes"]:
        if n["kind"] == "notable" and any(m["stat"] == "cultivation_speed_pct" for m in n.get("mods", [])):
            n["mods"] = [{"stat": "cultivation_speed_pct", "value": 6.0, "w": 13.2}]
    for sn in [n for n in thoi["nodes"] if n["kind"] == "small"][:4]:
        sn["mods"] = [{"stat": "cultivation_speed_pct", "value": 1.0, "w": 2.2}]
    expect_pass("cultivation_speed_exact_10pct", c)

    c = copy.deepcopy(base_catalog)
    hoa = next(w for w in c["ways"] if w["id"] == "hoa")
    for sn in [n for n in hoa["nodes"] if n["kind"] == "small"][:12]:
        sn["mods"] = [{"stat": "alchemy_success", "value": 0.9, "w": 2.43}]
    expect_pass("twelve_alchemy_lines_uncapped", c)

    # 18. Forbidden cap raise / root multiplier fails; off-theme stat fails (AC-DAO-22, AC-DAO-23)
    c = copy.deepcopy(base_catalog)
    sm = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "small")
    sm["mods"] = [{"stat": "resist_cap_pct", "value": 2.4, "w": 2.4}]
    expect_fail("forbidden_cap_raise", c, "AC-DAO-22")

    c = copy.deepcopy(base_catalog)
    sm = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "small")
    sm["mods"] = [{"stat": "alchemy_success", "value": 0.9, "w": 2.43}]
    expect_fail("off_theme_stat", c, "AC-DAO-23")

    # 19. < 6 open Ways fails (AC-DAO-21), including when a Way uses req.elements_any
    c = copy.deepcopy(base_catalog)
    open_ws = [w for w in c["ways"] if _is_open_way(w)]
    open_min_val = int(c["constants"]["dao_open_min"])
    for idx_w, w in enumerate(open_ws[max(0, open_min_val - 1):]):
        if idx_w == 0:
            w["req"] = {"elements_any": {"moc": 30, "hoa": 30}}
        else:
            w["req"] = {"elements": {"kim": 30}}
    expect_fail("open_ways_lt_6", c, "AC-DAO-21")

    # 19b. req.elements_any purity below dao_req_purity_min fails
    c = copy.deepcopy(base_catalog)
    kiem_of(c)["req"] = {"elements_any": {"moc": 15, "hoa": 30}}
    expect_fail("elements_any_low_purity", c, "req.elements_any.moc")

    # 19c. req.elements_at_least validation (valid passes, low purity / bad count fail)
    c = copy.deepcopy(base_catalog)
    kiem_of(c)["req"] = {"elements_at_least": {"count": 3, "purity": 30}}
    expect_pass("elements_at_least_valid", c)

    c = copy.deepcopy(base_catalog)
    kiem_of(c)["req"] = {"elements_at_least": {"count": 3, "purity": 15}}
    expect_fail("elements_at_least_low_purity", c, "req.elements_at_least.purity")

    c = copy.deepcopy(base_catalog)
    kiem_of(c)["req"] = {"elements_at_least": {"count": 6, "purity": 30}}
    expect_fail("elements_at_least_bad_count", c, "req.elements_at_least.count")

    # 19d. req.variant / req.variants validation for phong / bang / loi
    c = copy.deepcopy(base_catalog)
    kiem_of(c)["req"] = {"variant": {"phong": 30}}
    expect_pass("variant_phong_valid", c)

    c = copy.deepcopy(base_catalog)
    kiem_of(c)["req"] = {"variant": {"phong": 15}}
    expect_fail("variant_phong_low_purity", c, "req.variant.phong")

    # 20. > 20% Ways with arts or 2 arts without exception fails (AC-DAO-28)
    c = copy.deepcopy(base_catalog)
    kw = kiem_of(c)
    st_nots = [n for n in kw["nodes"] if n["kind"] == "notable" and not n.get("effect")]
    for idx in range(2):
        st_nots[idx]["mods"] = []
        st_nots[idx]["art"] = {"id": f"art_{idx}", "name": f"Art {idx}", "cost": 10, "cooldown": 4.0, "parts": [{"type": "physical", "share": 1.0}]}
    expect_fail("two_arts_no_exception", c, "two_art_exception=False")

    # 21. Dangling Effect key not present in combat_effects.json fails (AC-DAO-22)
    ce_keys = _load_combat_effects()
    if ce_keys is not None:
        c = copy.deepcopy(base_catalog)
        cap = next(n for n in kiem_of(c)["nodes"] if n["kind"] == "capstone")
        cap["effect"] = "Nonexistent Phantom Capstone"
        errs_ce, _ = lint_catalog(c, known_effects=ce_keys)
        if not any("not found in combat_effects.json" in e for e in errs_ce):
            failures.append(f"selftest 'dangling_effect': expected combat_effects.json error, got {errs_ce[:3]}")

    return failures


def main() -> int:
    parser = argparse.ArgumentParser(description="Lint assets/data/dao.json against Formulas D1 & Locked Ruling A1.")
    parser.add_argument("--check", action="store_true", help="Lint the target dao.json file.")
    parser.add_argument("--selftest", action="store_true", help="Run all negative & positive fixture self-tests.")
    parser.add_argument("--path", default=DEFAULT_DAO_PATH, help="Path to dao.json.")
    args = parser.parse_args()

    if not args.check and not args.selftest:
        args.check = True

    if not os.path.exists(args.path):
        print(f"FAIL: {args.path} does not exist.", file=sys.stderr)
        return 1

    data = json.load(open(args.path, encoding="utf-8"))
    known_stats = _load_known_stats()
    library_arts = _load_library_arts()
    known_effects = _load_combat_effects()

    exit_code = 0
    if args.check:
        errors, summary = lint_catalog(
            data,
            known_stats=known_stats,
            library_arts=library_arts,
            known_effects=known_effects,
        )
        if errors:
            for e in errors:
                print(f"FAIL: {e}", file=sys.stderr)
            exit_code = 1
        else:
            print(f"PASS: {args.path} — {summary}")

    if args.selftest:
        st_failures = run_selftest(data)
        if st_failures:
            for f in st_failures:
                print(f"SELFTEST FAIL: {f}", file=sys.stderr)
            exit_code = 1
        else:
            print("SELFTEST PASS: all 29 negative & positive fixtures behaved as expected.")

    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
