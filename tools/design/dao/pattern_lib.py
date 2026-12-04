#!/usr/bin/env python3
"""Rich planar macro-pattern builder for The Way (Đạo).

Supports 9 distinct macro topologies (`pattern_def['macro']`):
  - custom_spokes
  - spine_ribs
  - dual_polar
  - tiered_strata
  - concentric_mandala
  - cascade_flow
  - winged_crest
  - tripod_vessel
  - constellation_chain

Every macro guarantees:
  - node 0 is 'start' ('root')
  - 10 'road' nodes (2 per facet, priced W_SMALL_TARGET)
  - exact slot table per facet (3 stat notables, 1 major, 2 minors or art)
  - capstones at BFS depth >= 10
  - 110 <= N <= 170 (target ~142..160)
  - zero crossings, min_spacing >= 0.68, graze >= 0.33

Standard-library Python 3 only; compatible with `python -I`.
"""
from __future__ import annotations

import collections
import math
import os
import sys
from typing import Any, Callable

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import export_dao

PATTERNS_DIR = os.path.join(HERE, "patterns")

MACRO_NAMES: tuple[str, ...] = (
    "custom_spokes",
    "spine_ribs",
    "dual_polar",
    "tiered_strata",
    "concentric_mandala",
    "cascade_flow",
    "winged_crest",
    "tripod_vessel",
    "constellation_chain",
)

DEFAULT_SHAPES: tuple[tuple[str, str, str, str], ...] = (
    ("double_ring", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
    ("chalice_cup", "forked_banner", "twin_leaf", "fan_tassel"),
    ("pagoda_3tier", "halo_arc", "double_diamond", "bridge_pod"),
    ("lantern_cage", "diamond_ring", "crescent_wing", "nested_tri"),
    ("lotus_core", "lotus_bud", "fork_splay", "wing_vane"),
)


def _rot_pt(origin: tuple[float, float], angle_deg: float, dist: float) -> tuple[float, float]:
    return export_dao._place_local(origin, angle_deg, 0.0, dist, 1.0)


def _vec_angle_deg(a: tuple[float, float], b: tuple[float, float]) -> float:
    """Clockwise angle in degrees from +Y axis for vector a -> b."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    return math.degrees(math.atan2(dx, dy))


def _norm_deg(a: float) -> float:
    a = ((a + 180.0) % 360.0) - 180.0
    return 180.0 if abs(a + 180.0) < 1e-9 else round(a, 2)


def _rotate_all(
    pts: list[tuple[float, float]],
    origin: tuple[float, float],
    rot_deg: float,
) -> list[tuple[float, float]]:
    if abs(rot_deg) < 1e-6:
        return pts
    ox, oy = origin
    out: list[tuple[float, float]] = []
    for x, y in pts:
        rx, ry = export_dao._rot(x - ox, y - oy, rot_deg)
        out.append((ox + rx, oy + ry))
    return out


def _build_skeleton(
    pdef: dict[str, Any],
) -> dict[str, Any]:
    """Compute start_pos, 5 j1_pts, 5 j2_pts, road_edges, and facet/flank angles."""
    macro = str(pdef.get("macro", "custom_spokes"))
    origin = tuple(float(v) for v in pdef.get("origin", (0.0, 0.0)))
    rot_deg = float(pdef.get("rotate_deg", 0.0))

    j1_pts: list[tuple[float, float]] = []
    j2_pts: list[tuple[float, float]] = []
    road_edges: list[tuple[Any, Any]] = []
    big_angles: list[float] = []
    comp_angles: list[float] = []
    side_angles: list[float] = []

    if macro == "custom_spokes":
        angles = [float(a) for a in pdef.get("angles", [-144.0, -72.0, 0.0, 72.0, 144.0])]
        r1_raw = pdef.get("r1", 4.0)
        r2_raw = pdef.get("r2", 8.0)
        r1_list = [float(r1_raw)] * 5 if isinstance(r1_raw, (int, float)) else [float(x) for x in r1_raw]
        r2_list = [float(r2_raw)] * 5 if isinstance(r2_raw, (int, float)) else [float(x) for x in r2_raw]
        bends = [float(b) for b in pdef.get("bends", [0.0, 0.0, 0.0, 0.0, 0.0])]
        for i in range(5):
            a1 = angles[i] + rot_deg
            a2 = a1 + bends[i]
            p1 = _rot_pt(origin, a1, r1_list[i])
            p2 = _rot_pt(p1, a2, r2_list[i] - r1_list[i])
            j1_pts.append(p1)
            j2_pts.append(p2)
            road_edges.append(("start", ("j1", i)))
            road_edges.append((("j1", i), ("j2", i)))
            big_angles.append(_norm_deg(a2))
            sign = -1.0 if i % 2 == 0 else 1.0
            comp_angles.append(_norm_deg(a1 + sign * 76.0))
            side_angles.append(_norm_deg(a2 - sign * 74.0))
        for a, b in pdef.get("ring_bridge", []):
            road_edges.append((("j1", int(a)), ("j1", int(b))))

    elif macro == "spine_ribs":
        spine_mode = str(pdef.get("spine_mode", "end"))
        step = float(pdef.get("spine_step", 3.5))
        rib_len = float(pdef.get("rib_len", 3.8))
        if spine_mode == "center":
            raw_j1 = [
                (origin[0], origin[1] - step),
                (origin[0], origin[1] - 2.0 * step),
                (origin[0], origin[1] + step),
                (origin[0], origin[1] + 2.0 * step),
                (origin[0], origin[1] + 3.0 * step),
            ]
            rib_angles = [float(a) for a in pdef.get("rib_angles", [-100.0, 100.0, -85.0, 85.0, 0.0])]
            road_edges = [
                ("start", ("j1", 0)), (("j1", 0), ("j1", 1)),
                ("start", ("j1", 2)), (("j1", 2), ("j1", 3)), (("j1", 3), ("j1", 4)),
            ]
        else:
            raw_j1 = [(origin[0], origin[1] + (i + 1) * step) for i in range(5)]
            rib_angles = [float(a) for a in pdef.get("rib_angles", [-90.0, 90.0, -86.0, 86.0, 0.0])]
            road_edges = [("start", ("j1", 0))] + [(("j1", i), ("j1", i + 1)) for i in range(4)]

        j1_pts = _rotate_all(raw_j1, origin, rot_deg)
        for i in range(5):
            ba = _norm_deg(rib_angles[i] + rot_deg)
            p2 = _rot_pt(j1_pts[i], ba, rib_len)
            j2_pts.append(p2)
            road_edges.append((("j1", i), ("j2", i)))
            big_angles.append(ba)
            sign = -1.0 if rib_angles[i] < 0 else (1.0 if rib_angles[i] > 0 else -1.0)
            comp_angles.append(_norm_deg(ba + sign * 65.0))
            side_angles.append(_norm_deg(ba - sign * 72.0))

    elif macro == "dual_polar":
        pole_r = float(pdef.get("pole_r", 4.1))
        r2_len = float(pdef.get("r2_len", 3.9))
        fan_angles = [float(a) for a in pdef.get("angles", [-56.0, 0.0, 56.0, 138.0, -138.0])]
        bends = [float(b) for b in pdef.get("bends", [-8.0, 0.0, 8.0, -8.0, 8.0])]
        for i in range(5):
            a1 = fan_angles[i] + rot_deg
            a2 = a1 + bends[i]
            p1 = _rot_pt(origin, a1, pole_r)
            p2 = _rot_pt(p1, a2, r2_len)
            j1_pts.append(p1)
            j2_pts.append(p2)
            road_edges.append(("start", ("j1", i)))
            road_edges.append((("j1", i), ("j2", i)))
            big_angles.append(_norm_deg(a2))
            sign = -1.0 if i % 2 == 0 else 1.0
            comp_angles.append(_norm_deg(a1 + sign * 72.0))
            side_angles.append(_norm_deg(a2 - sign * 72.0))
        for a, b in pdef.get("ring_bridge", [(0, 1), (1, 2), (3, 4)]):
            road_edges.append((("j1", int(a)), ("j1", int(b))))

    elif macro == "tiered_strata":
        ox, oy = origin
        raw_j1 = [
            (ox - 4.0, oy - 3.6),
            (ox - 3.4, oy + 1.0),
            (ox, oy + 4.6),
            (ox + 3.4, oy + 1.0),
            (ox + 4.0, oy - 3.6),
        ]
        raw_j2 = [
            (ox - 8.2, oy - 3.2),
            (ox - 7.5, oy + 1.8),
            (ox, oy + 8.8),
            (ox + 7.5, oy + 1.8),
            (ox + 8.2, oy - 3.2),
        ]
        j1_pts = _rotate_all(raw_j1, origin, rot_deg)
        j2_pts = _rotate_all(raw_j2, origin, rot_deg)
        road_edges = [
            ("start", ("j1", 0)), ("start", ("j1", 4)),
            (("j1", 0), ("j1", 4)),
            (("j1", 0), ("j1", 1)), (("j1", 4), ("j1", 3)),
            (("j1", 1), ("j1", 2)), (("j1", 3), ("j1", 2)),
        ] + [(("j1", i), ("j2", i)) for i in range(5)]
        for i in range(5):
            ba = _norm_deg(_vec_angle_deg(j1_pts[i], j2_pts[i]))
            big_angles.append(ba)
            sign = -1.0 if i < 2 else 1.0
            comp_angles.append(_norm_deg(ba + sign * 68.0))
            side_angles.append(_norm_deg(ba - sign * 70.0))

    elif macro == "concentric_mandala":
        r1 = float(pdef.get("r1", 4.2))
        r2 = float(pdef.get("r2", 8.3))
        twist = float(pdef.get("twist_deg", 12.0))
        angles = [float(a) for a in pdef.get("angles", [-144.0, -72.0, 0.0, 72.0, 144.0])]
        for i in range(5):
            a1 = angles[i] + rot_deg
            a2 = a1 + twist
            p1 = _rot_pt(origin, a1, r1)
            p2 = _rot_pt(p1, a2, r2 - r1)
            j1_pts.append(p1)
            j2_pts.append(p2)
            road_edges.append(("start", ("j1", i)))
            road_edges.append((("j1", i), ("j2", i)))
            big_angles.append(_norm_deg(a2))
            comp_angles.append(_norm_deg(a1 - 74.0))
            side_angles.append(_norm_deg(a2 + 74.0))
        for i in range(5):
            road_edges.append((("j1", i), ("j1", (i + 1) % 5)))

    elif macro == "cascade_flow":
        ox, oy = origin
        raw_j1 = [
            (ox - 3.0, oy - 3.0),
            (ox + 2.2, oy - 6.0),
            (ox - 2.4, oy - 9.2),
            (ox + 2.4, oy - 12.4),
            (ox - 1.5, oy - 15.8),
        ]
        flow_angles = [float(a) for a in pdef.get("angles", [-112.0, 108.0, -110.0, 112.0, -165.0])]
        r2_len = float(pdef.get("r2_len", 3.9))
        j1_pts = _rotate_all(raw_j1, origin, rot_deg)
        road_edges = [("start", ("j1", 0))] + [(("j1", i), ("j1", i + 1)) for i in range(4)]
        for i in range(5):
            ba = _norm_deg(flow_angles[i] + rot_deg)
            p2 = _rot_pt(j1_pts[i], ba, r2_len)
            j2_pts.append(p2)
            road_edges.append((("j1", i), ("j2", i)))
            big_angles.append(ba)
            sign = -1.0 if flow_angles[i] < 0 else 1.0
            comp_angles.append(_norm_deg(ba + sign * 66.0))
            side_angles.append(_norm_deg(ba - sign * 72.0))

    elif macro == "winged_crest":
        ox, oy = origin
        raw_j1 = [
            (ox - 3.8, oy - 3.0),
            (ox - 4.2, oy + 0.8),
            (ox, oy + 3.8),
            (ox + 4.2, oy + 0.8),
            (ox + 3.8, oy - 3.0),
        ]
        raw_j2 = [
            (ox - 7.8, oy - 4.8),
            (ox - 8.5, oy + 2.4),
            (ox, oy + 8.0),
            (ox + 8.5, oy + 2.4),
            (ox + 7.8, oy - 4.8),
        ]
        j1_pts = _rotate_all(raw_j1, origin, rot_deg)
        j2_pts = _rotate_all(raw_j2, origin, rot_deg)
        road_edges = [("start", ("j1", i)) for i in range(5)] + [
            (("j1", i), ("j2", i)) for i in range(5)
        ] + [(("j1", 0), ("j1", 1)), (("j1", 3), ("j1", 4))]
        for i in range(5):
            ba = _norm_deg(_vec_angle_deg(j1_pts[i], j2_pts[i]))
            big_angles.append(ba)
            sign = -1.0 if i < 2 else 1.0
            comp_angles.append(_norm_deg(ba + sign * 70.0))
            side_angles.append(_norm_deg(ba - sign * 72.0))

    elif macro == "tripod_vessel":
        ox, oy = origin
        raw_j1 = [
            (ox - 4.0, oy - 2.4),
            (ox - 3.8, oy + 3.2),
            (ox, oy - 4.0),
            (ox + 3.8, oy + 3.2),
            (ox + 4.0, oy - 2.4),
        ]
        raw_j2 = [
            (ox - 7.2, oy - 5.8),
            (ox - 6.2, oy + 7.2),
            (ox, oy - 8.2),
            (ox + 6.2, oy + 7.2),
            (ox + 7.2, oy - 5.8),
        ]
        j1_pts = _rotate_all(raw_j1, origin, rot_deg)
        j2_pts = _rotate_all(raw_j2, origin, rot_deg)
        road_edges = [("start", ("j1", i)) for i in range(5)] + [
            (("j1", i), ("j2", i)) for i in range(5)
        ] + [(("j1", 1), ("j1", 3)), (("j1", 0), ("j1", 2)), (("j1", 2), ("j1", 4))]
        for i in range(5):
            ba = _norm_deg(_vec_angle_deg(j1_pts[i], j2_pts[i]))
            big_angles.append(ba)
            sign = -1.0 if i % 2 == 0 else 1.0
            comp_angles.append(_norm_deg(ba + sign * 74.0))
            side_angles.append(_norm_deg(ba - sign * 74.0))

    elif macro == "constellation_chain":
        steps = pdef.get(
            "chain_steps",
            [(-75.0, 4.2), (-35.0, 4.2), (10.0, 4.2), (55.0, 4.2), (95.0, 4.2)],
        )
        branch_angles = [float(a) for a in pdef.get("angles", [-125.0, -75.0, -15.0, 45.0, 105.0])]
        r2_len = float(pdef.get("r2_len", 3.9))
        cur = origin
        for i in range(5):
            sa, sd = float(steps[i][0]) + rot_deg, float(steps[i][1])
            cur = _rot_pt(cur, sa, sd)
            j1_pts.append(cur)
            road_edges.append(("start" if i == 0 else ("j1", i - 1), ("j1", i)))
            ba = _norm_deg(branch_angles[i] + rot_deg)
            p2 = _rot_pt(cur, ba, r2_len)
            j2_pts.append(p2)
            road_edges.append((("j1", i), ("j2", i)))
            big_angles.append(ba)
            sign = -1.0 if i % 2 == 0 else 1.0
            comp_angles.append(_norm_deg(ba + sign * 72.0))
            side_angles.append(_norm_deg(ba - sign * 72.0))

    else:
        raise ValueError(f"Unknown macro topology {macro!r}; choose from {MACRO_NAMES}")

    return {
        "start_pos": origin,
        "j1_pts": j1_pts,
        "j2_pts": j2_pts,
        "road_edges": road_edges,
        "big_angles": big_angles,
        "comp_angles": comp_angles,
        "side_angles": side_angles,
    }


def _bfs_depth(wb: export_dao.WayBuilder, target: int) -> int:
    adj: dict[int, list[int]] = collections.defaultdict(list)
    for u, v in wb.edges:
        adj[u].append(v)
        adj[v].append(u)
    dist = {0: 0}
    q = collections.deque([0])
    while q:
        u = q.popleft()
        if u == target:
            return dist[u]
        for v in adj[u]:
            if v not in dist:
                dist[v] = dist[u] + 1
                q.append(v)
    return -1


def _shape_exit_depth(shape_name: str) -> int:
    coords, _, edges, exit_idx = export_dao.SHAPES[shape_name]
    adj: dict[int, list[int]] = collections.defaultdict(list)
    for u, v in edges:
        adj[u].append(v)
        adj[v].append(u)
    dist = {0: 0}
    q = collections.deque([0])
    while q:
        u = q.popleft()
        if u == exit_idx:
            return dist[u]
        for v in adj[u]:
            if v not in dist:
                dist[v] = dist[u] + 1
                q.append(v)
    return 0


def _try_place_cluster(
    wb: export_dao.WayBuilder,
    anchors: list[int],
    angles: list[float],
    shape_name: str,
    fid: str,
    small_name: str,
    small_spec: list[tuple[str, list[str], float]],
    stat_notables: list[tuple[str, list[tuple[str, list[str], float]]]],
    effect_notables: list[dict[str, Any]],
    *,
    scales: tuple[float, ...] = (0.90, 0.84, 0.78, 0.72),
    gap: float = 1.20,
    stem: int = 0,
) -> tuple[list[int], int]:
    turns = (0, 8, -8, 16, -16, 26, -26, 38, -38, 52, -52, 68, -68, 86, -86, 108, -108, 132, -132, 160, -160)
    last_err: Exception | None = None
    for anchor in anchors:
        for ang in angles:
            try:
                return wb.place_cluster(
                    anchor,
                    ang,
                    shape_name,
                    fid,
                    small_name,
                    small_spec,
                    stat_notables,
                    effect_notables,
                    scale=1.0,
                    gap=gap,
                    stem=stem,
                    turns=turns,
                    scales=scales,
                )
            except RuntimeError as exc:
                last_err = exc
                continue
    assert last_err is not None
    raise last_err


def build_patterned_way(spec: dict[str, Any], pattern_def: dict[str, Any]) -> dict[str, Any]:
    """Build a complete planar Way dict from a standard Way spec and a pattern_def."""
    wid = str(spec["id"])
    wb = export_dao.WayBuilder(
        wid,
        min_spacing=float(pattern_def.get("min_spacing", 0.68)),
        graze=float(pattern_def.get("graze", 0.33)),
    )
    skel = _build_skeleton(pattern_def)
    ox, oy = skel["start_pos"]
    start_id = wb.add_node(ox, oy, "start", "root", spec["start_name"], [])
    assert start_id == 0

    facets = spec["facets"]
    road_mods = export_dao.price_spec(spec["road_spec"], export_dao.W_SMALL_TARGET)
    j1_ids: list[int] = []
    j2_ids: list[int] = []
    for idx, f in enumerate(facets):
        p1 = skel["j1_pts"][idx]
        p2 = skel["j2_pts"][idx]
        j1 = wb.add_node(p1[0], p1[1], "road", f["id"], spec["road_name"], [dict(m) for m in road_mods])
        j2 = wb.add_node(p2[0], p2[1], "road", f["id"], spec["road_name"], [dict(m) for m in road_mods])
        j1_ids.append(j1)
        j2_ids.append(j2)

    def _resolve_ep(ep: Any) -> int:
        if ep == "start":
            return start_id
        kind, idx = ep
        return j1_ids[idx] if kind == "j1" else j2_ids[idx]

    for u_ep, v_ep in skel["road_edges"]:
        wb.add_edge(_resolve_ep(u_ep), _resolve_ep(v_ep))

    shapes_cfg = pattern_def.get("shapes", DEFAULT_SHAPES)
    outer_stems = list(pattern_def.get("outer_stems", [1, 1, 1, 1, 1]))
    comp_angles_ov = pattern_def.get("comp_angles")
    side_angles_ov = pattern_def.get("side_angles")
    comp_anchors_cfg = pattern_def.get("comp_anchors", ["j1"] * 5)
    side_anchors_cfg = pattern_def.get("side_anchors", ["j2"] * 5)

    outer_tips: dict[str, tuple[int, float]] = {}
    for idx, f in enumerate(facets):
        fid = f["id"]
        big_shape, outer_shape, comp_shape, side_shape = shapes_cfg[idx]

        major_eff = dict(f["major"])
        if major_eff.get("host_dao") is None:
            major_eff["host_dao"] = [wid]
        minor_out = dict(f["minors"][0])
        if not minor_out.get("art") and minor_out.get("host_dao") is None:
            minor_out["host_dao"] = [wid]
        minor_comp = dict(f["minors"][1])
        if not minor_comp.get("art") and minor_comp.get("host_dao") is None:
            minor_comp["host_dao"] = [wid]

        notables = f["notables"]
        bang = skel["big_angles"][idx]

        # 1. Big constellation off J2
        _, big_tip = _try_place_cluster(
            wb,
            [j2_ids[idx]],
            [bang],
            big_shape,
            fid,
            f["small_name"],
            f["small"],
            [notables[0]],
            [major_eff],
            scales=(0.94, 0.88, 0.82, 0.76),
            gap=1.30,
            stem=0,
        )

        # Guarantee capstone BFS depth >= 10
        big_depth = _bfs_depth(wb, big_tip)
        out_depth = _shape_exit_depth(outer_shape)
        stem = int(outer_stems[idx])
        while big_depth + stem + out_depth + 1 < 10:
            stem += 1

        # 2. Outer constellation off big_tip
        _, out_tip = _try_place_cluster(
            wb,
            [big_tip],
            [bang],
            outer_shape,
            fid,
            f["small_name"],
            f["small"],
            [],
            [minor_out],
            scales=(0.92, 0.85, 0.78, 0.72),
            gap=1.20,
            stem=stem,
        )
        outer_tips[fid] = (out_tip, bang)

        # 3. Companion cluster
        c_ang = float(comp_angles_ov[idx]) if comp_angles_ov is not None else skel["comp_angles"][idx]
        c_anc_name = comp_anchors_cfg[idx] if isinstance(comp_anchors_cfg, (list, tuple)) else str(comp_anchors_cfg)
        anc_map = {"j1": j1_ids[idx], "j2": j2_ids[idx], "big_tip": big_tip}
        primary_c_anc = anc_map.get(c_anc_name, j1_ids[idx])
        c_anchors = [primary_c_anc] + [a for a in (j1_ids[idx], j2_ids[idx], big_tip) if a != primary_c_anc]
        c_angles = [c_ang, _norm_deg(c_ang + 180.0), _norm_deg(bang + 72.0), _norm_deg(bang - 72.0)]
        _try_place_cluster(
            wb,
            c_anchors,
            c_angles,
            comp_shape,
            fid,
            f["small_name"],
            f["small"],
            [notables[1]],
            [minor_comp],
            scales=(0.82, 0.76, 0.70, 0.65),
            gap=1.15,
            stem=0,
        )

        # 4. Side stat cluster
        s_ang = float(side_angles_ov[idx]) if side_angles_ov is not None else skel["side_angles"][idx]
        s_anc_name = side_anchors_cfg[idx] if isinstance(side_anchors_cfg, (list, tuple)) else str(side_anchors_cfg)
        s_anc_map = {"j2": j2_ids[idx], "big_tip": big_tip, "out_tip": out_tip}
        primary_s_anc = s_anc_map.get(s_anc_name, j2_ids[idx])
        s_anchors = [primary_s_anc] + [a for a in (j2_ids[idx], big_tip, out_tip) if a != primary_s_anc]
        s_angles = [s_ang, _norm_deg(s_ang + 180.0), _norm_deg(bang - 72.0), _norm_deg(bang + 72.0)]
        _try_place_cluster(
            wb,
            s_anchors,
            s_angles,
            side_shape,
            fid,
            f["small_name"],
            f["small"],
            [notables[2]],
            [],
            scales=(0.84, 0.78, 0.72, 0.66),
            gap=1.15,
            stem=0,
        )

    # 5. Optional planar extra bridges
    for br in pattern_def.get("extra_bridges", []):
        if len(br) == 2 and isinstance(br[0], int):
            u, v = br
        elif len(br) == 4:
            u = _resolve_ep((br[0], int(br[1])))
            v = _resolve_ep((br[2], int(br[3])))
        else:
            continue
        if u != v and (min(u, v), max(u, v)) not in wb._edge_set:
            if wb.fits([], [(wb.pt(u), wb.pt(v))], skip={u, v}):
                wb.add_edge(u, v)

    # 6. Capstones off outer_tips
    cap_dists = pattern_def.get("cap_dists")
    caps_by_facet: dict[str, list[dict[str, Any]]] = collections.defaultdict(list)
    facet_idx_by_id = {f["id"]: i for i, f in enumerate(facets)}
    for cap_item in spec["capstones"]:
        caps_by_facet[cap_item["facet"]].append(cap_item)
    for fid, cap_list in caps_by_facet.items():
        tip, ang = outer_tips[fid]
        f_idx = facet_idx_by_id[fid]
        base_dist = float(cap_dists[f_idx]) if cap_dists is not None else 1.65
        if len(cap_list) == 1:
            _place_capstone_safe(wb, tip, ang, fid, cap_list[0], base_dist)
        else:
            spread = 22.0
            for k, cap_item in enumerate(cap_list):
                offset = -spread + (2.0 * spread * k / max(1, len(cap_list) - 1))
                _place_capstone_safe(wb, tip, ang + offset, fid, cap_item, max(1.6, base_dist + 0.15))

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
            {"id": f["id"], "name": f["name"], "gloss": f["gloss"], "angle_deg": float(f.get("angle_deg", skel["big_angles"][idx]))}
            for idx, f in enumerate(facets)
        ],
        "start_id": 0,
        "nodes": wb.nodes,
        "edges": [[u, v] for u, v in wb.edges],
    }


def _place_capstone_safe(
    wb: export_dao.WayBuilder,
    tip: int,
    angle_deg: float,
    facet: str,
    cap: dict[str, Any],
    dist: float,
) -> int:
    for d in (dist, dist * 0.85, dist * 1.18, 1.35):
        try:
            return wb.place_capstone(tip, angle_deg, facet, cap, dist=d)
        except RuntimeError:
            continue
    # Wider angle sweep fallback
    tp = wb.pt(tip)
    for d in (dist, 1.45, 1.95):
        for dt in (60, -60, 80, -80, 105, -105, 130, -130):
            pt = export_dao._place_local(tp, angle_deg + dt, 0.0, d, 1.0)
            if wb.fits([pt], [(tp, pt)], skip={tip}):
                extra: dict[str, Any] = {
                    "effect": cap["effect"],
                    "effect_tier": cap["tier"],
                    "hosts": ["dao"],
                    "host_dao": [wb.way_id],
                    "rule": cap["rule"],
                    "closes": cap["closes"],
                }
                cid = wb.add_node(pt[0], pt[1], "capstone", facet, cap["name"], [], **extra)
                wb.add_edge(tip, cid)
                return cid
    raise RuntimeError(f"{wb.way_id}: failed to place capstone {cap['effect']} from #{tip}")


def make_pattern_generator(pattern_def: dict[str, Any]) -> Callable[[dict[str, Any]], dict[str, Any]]:
    """Return a `fn(spec)` compatible with `export_dao.SILHOUETTES`."""
    def _gen(spec: dict[str, Any]) -> dict[str, Any]:
        return build_patterned_way(spec, pattern_def)
    return _gen


# ---------------------------------------------------------------------------
# Unified V3 — Winged Sword-Crest Fan (`upward_fan_v3_winged_crest`)
# ---------------------------------------------------------------------------
V3_UPWARD_FAN_CFG: dict[str, Any] = {
    "name": "V3 — Winged Sword-Crest Fan (High-Polish Silhouette)",
    "short": "V3: Winged Sword-Crest",
    "silhouette_name": "upward_fan_v3_winged_crest",
    # Outer sword-guard wings flare out at +/-86 deg then sweep back to +/-72 deg;
    # inner 3-spire crown rises cleanly at -34, 0, +34 deg
    "angles": [-86.0, -34.0, 0.0, 34.0, 86.0],
    "bends": [14.0, -2.0, 0.0, 2.0, -14.0],
    "r1": [4.8, 4.7, 5.0, 4.7, 4.8],
    "r2": [9.4, 9.2, 9.8, 9.2, 9.4],
    "center_mode": "double_pommel",
    # Varied complementary silhouettes per tier: wings (shield_kite), spires (prism_cut), blade crown (star_burst5)
    "big_shapes": ["shield_kite", "prism_cut", "star_burst5", "prism_cut", "shield_kite"],
    "big_scales": [0.94, 0.94, 0.95, 0.94, 0.94],
    "big_gaps": [1.30, 1.30, 1.32, 1.30, 1.30],
    "outer_shapes": ["arrow_barb", "twin_drop", "spire_finial", "twin_drop", "arrow_barb"],
    "outer_scales": [0.90, 0.92, 0.94, 0.92, 0.90],
    "outer_gaps": [1.20, 1.20, 1.22, 1.20, 1.20],
    "outer_stems": [0, 0, 0, 0, 0],
    # Quillon wings below j1[0/4], bisector medallions in wide wing-crown bays, ornate winged pommel at 180 deg
    "comp_anchors": ["j1", "j1", "hilt_tip", "j1", "j1"],
    "comp_angles": [-144.0, -70.0, 180.0, 70.0, 144.0],
    "comp_shapes": ["orbital_arc_ccw", "double_diamond", "stepped_wing", "double_diamond", "orbital_arc_cw"],
    "comp_scales": [0.85, 0.82, 0.84, 0.82, 0.85],
    "comp_gaps": [1.15, 1.15, 1.05, 1.15, 1.15],
    # Wing underside feathers on j2[0/4], crown inner jewels on j2[1/3], sword hilt grip at 180 deg off start
    "side_anchors": ["j2", "j2", "start", "j2", "j2"],
    "side_angles": [-146.0, 42.0, 180.0, -42.0, 146.0],
    "side_shapes": ["spear_fin", "nested_tri", "tri_cluster", "nested_tri", "spear_fin"],
    "side_scales": [0.85, 0.85, 0.86, 0.85, 0.85],
    "side_gaps": [1.15, 1.15, 1.10, 1.15, 1.15],
}


def _add_edge_checked(wb: export_dao.WayBuilder, u: int, v: int) -> None:
    """Add an edge only after confirming zero crossings and zero grazing."""
    pu, pv = wb.pt(u), wb.pt(v)
    existing_pts = [(n["x"], n["y"]) for n in wb.nodes]
    for a, b in wb.edges:
        if a in (u, v) or b in (u, v):
            continue
        if export_dao._seg_cross(pu, pv, existing_pts[a], existing_pts[b]):
            raise RuntimeError(f"{wb.way_id}: edge ({u},{v}) crosses ({a},{b})")
    for idx, ep in enumerate(existing_pts):
        if idx in (u, v):
            continue
        dist = export_dao._pseg(ep, pu, pv)
        if dist < wb.graze:
            raise RuntimeError(
                f"{wb.way_id}: edge ({u},{v}) grazes #{idx} at {dist:.3f} < {wb.graze}"
            )
    wb.add_edge(u, v)


def _place_cluster_strict(
    wb: export_dao.WayBuilder,
    anchor: int,
    angle_deg: float,
    shape_name: str,
    facet: str,
    small_name: str,
    small_spec: list[tuple[str, list[str], float]],
    stat_notables: list[tuple[str, list[tuple[str, list[str], float]]]],
    effect_notables: list[dict[str, Any]],
    *,
    scale: float = 1.0,
    gap: float = 1.25,
    stem: int = 0,
) -> tuple[list[int], int]:
    """Place a cluster strictly at its primary angle and scale (zero fallbacks)."""
    return wb.place_cluster(
        anchor,
        angle_deg,
        shape_name,
        facet,
        small_name,
        small_spec,
        stat_notables,
        effect_notables,
        scale=scale,
        gap=gap,
        stem=stem,
        turns=(0.0,),
        scales=(1.0,),
    )


def _place_capstone_strict(
    wb: export_dao.WayBuilder,
    tip: int,
    angle_deg: float,
    facet: str,
    cap: dict[str, Any],
    dist: float = 1.65,
) -> int:
    """Place a capstone strictly at its primary angle and distance (zero fallbacks)."""
    tp = wb.pt(tip)
    pt = export_dao._place_local(tp, angle_deg, 0.0, dist, 1.0)
    if not wb.fits([pt], [(tp, pt)], skip={tip}):
        raise RuntimeError(
            f"{wb.way_id}: primary capstone placement failed for {cap['effect']} "
            f"from #{tip} at {angle_deg:.1f} deg dist={dist}"
        )
    extra: dict[str, Any] = {
        "effect": cap["effect"],
        "effect_tier": cap["tier"],
        "hosts": ["dao"],
        "host_dao": [wb.way_id],
        "rule": cap["rule"],
        "closes": cap["closes"],
    }
    cid = wb.add_node(pt[0], pt[1], "capstone", facet, cap["name"], [], **extra)
    wb.add_edge(tip, cid)
    return cid


def _prep_facet_effects(
    wid: str,
    f: dict[str, Any],
) -> tuple[dict[str, Any], dict[str, Any], dict[str, Any]]:
    """Copy a facet's major and minor effect/art descriptors and populate default host_dao."""
    major_eff = dict(f["major"])
    if not major_eff.get("art") and major_eff.get("host_dao") is None:
        major_eff["host_dao"] = [wid]
    minor_out = dict(f["minors"][0])
    if not minor_out.get("art") and minor_out.get("host_dao") is None:
        minor_out["host_dao"] = [wid]
    minor_comp = dict(f["minors"][1])
    if not minor_comp.get("art") and minor_comp.get("host_dao") is None:
        minor_comp["host_dao"] = [wid]
    return major_eff, minor_out, minor_comp


def _place_capstones_strict(
    wb: export_dao.WayBuilder,
    spec: dict[str, Any],
    outer_tips: dict[str, tuple[int, float]],
) -> None:
    """Place all capstones strictly at primary angles off each facet's outer tip."""
    caps_by_facet: dict[str, list[dict[str, Any]]] = collections.defaultdict(list)
    for cap_item in spec["capstones"]:
        caps_by_facet[cap_item["facet"]].append(cap_item)
    for fid, cap_list in caps_by_facet.items():
        tip, ang = outer_tips[fid]
        n_caps = len(cap_list)
        if n_caps == 1:
            _place_capstone_strict(wb, tip, ang, fid, cap_list[0], dist=1.65)
        elif n_caps == 2:
            spread = 22.0
            for k, cap_item in enumerate(cap_list):
                offset = -spread + 2.0 * spread * k
                _place_capstone_strict(wb, tip, ang + offset, fid, cap_item, dist=1.80)
        else:
            spread = 28.0 if n_caps == 3 else 34.0
            dist = 1.90 if n_caps == 3 else 2.05
            for k, cap_item in enumerate(cap_list):
                offset = -spread + (2.0 * spread * k / max(1, n_caps - 1))
                _place_capstone_strict(wb, tip, ang + offset, fid, cap_item, dist=dist)


def build_v3_upward_fan(
    spec: dict[str, Any],
    cfg: dict[str, Any] = V3_UPWARD_FAN_CFG,
) -> dict[str, Any]:
    """Build a strictly symmetric, zero-fallback V3 Winged Sword-Crest Fan Way.

    Preserves `spec["silhouette"]` verbatim so catalog-wide unique silhouette IDs remain intact.
    """
    wid = str(spec["id"])
    wb = export_dao.WayBuilder(wid, min_spacing=0.70, graze=0.34)
    ox, oy = (0.0, 0.0)
    start_id = wb.add_node(ox, oy, "start", "root", spec["start_name"], [])
    assert start_id == 0

    road_mods = export_dao.price_spec(spec["road_spec"], export_dao.W_SMALL_TARGET)
    facets = spec["facets"]
    assert len(facets) == 5, f"{wid}: expected 5 facets"

    angles = cfg["angles"]
    bends = cfg["bends"]
    r1_list = cfg["r1"]
    r2_list = cfg["r2"]
    center_mode = cfg["center_mode"]

    # 1. Place j1 road nodes and connect from start
    j1_ids: list[int] = []
    for idx, f in enumerate(facets):
        p1 = export_dao._place_local((ox, oy), angles[idx], 0.0, r1_list[idx], 1.0)
        j1 = wb.add_node(p1[0], p1[1], "road", f["id"], spec["road_name"], [dict(m) for m in road_mods])
        wb.add_edge(start_id, j1)
        j1_ids.append(j1)

    # 2. Inner ring bridge across j1[0]-j1[1]-j1[2]-j1[3]-j1[4]
    for a_idx, b_idx in ((0, 1), (1, 2), (2, 3), (3, 4)):
        _add_edge_checked(wb, j1_ids[a_idx], j1_ids[b_idx])

    # 3. Place j2 road nodes (and inline center SIDE if configured)
    j2_ids: list[int] = []
    for idx, f in enumerate(facets):
        p1 = wb.pt(j1_ids[idx])
        spoke_ang = angles[idx] + bends[idx]
        if idx == 2 and center_mode == "inline_side_pommel_comp":
            _, side_exit = _place_cluster_strict(
                wb,
                j1_ids[2],
                0.0,
                cfg["side_shapes"][2],
                f["id"],
                f["small_name"],
                f["small"],
                [f["notables"][2]],
                [],
                scale=cfg["side_scales"][2],
                gap=cfg["side_gaps"][2],
            )
            exit_pt = wb.pt(side_exit)
            j2_y = max(r2_list[2], exit_pt[1] + cfg.get("inline_exit_gap", 1.15))
            j2 = wb.add_node(0.0, j2_y, "road", f["id"], spec["road_name"], [dict(m) for m in road_mods])
            _add_edge_checked(wb, side_exit, j2)
            j2_ids.append(j2)
        else:
            p2 = export_dao._place_local(p1, spoke_ang, 0.0, r2_list[idx] - r1_list[idx], 1.0)
            j2 = wb.add_node(p2[0], p2[1], "road", f["id"], spec["road_name"], [dict(m) for m in road_mods])
            _add_edge_checked(wb, j1_ids[idx], j2)
            j2_ids.append(j2)

    # 4. Place BIG and OUTER constellations along each spoke axis
    outer_tips: dict[str, tuple[int, float]] = {}
    for idx, f in enumerate(facets):
        fid = f["id"]
        spoke_ang = angles[idx] + bends[idx]
        major_eff, minor_out, _ = _prep_facet_effects(wid, f)

        _, big_tip = _place_cluster_strict(
            wb,
            j2_ids[idx],
            spoke_ang,
            cfg["big_shapes"][idx],
            fid,
            f["small_name"],
            f["small"],
            [f["notables"][0]],
            [major_eff],
            scale=cfg["big_scales"][idx],
            gap=cfg["big_gaps"][idx],
        )
        _, out_tip = _place_cluster_strict(
            wb,
            big_tip,
            spoke_ang,
            cfg["outer_shapes"][idx],
            fid,
            f["small_name"],
            f["small"],
            [],
            [minor_out],
            scale=cfg["outer_scales"][idx],
            gap=cfg["outer_gaps"][idx],
            stem=cfg["outer_stems"][idx],
        )
        outer_tips[fid] = (out_tip, spoke_ang)

    # 5. Place COMP and SIDE clusters at exact mirror-symmetric angles (zero fallbacks)
    for idx, f in enumerate(facets):
        fid = f["id"]
        _, _, minor_comp = _prep_facet_effects(wid, f)
        notables = f["notables"]

        if idx == 2:
            if center_mode == "inline_side_pommel_comp":
                _place_cluster_strict(
                    wb,
                    start_id,
                    180.0,
                    cfg["comp_shapes"][2],
                    fid,
                    f["small_name"],
                    f["small"],
                    [notables[1]],
                    [minor_comp],
                    scale=cfg["comp_scales"][2],
                    gap=cfg["comp_gaps"][2],
                )
            elif center_mode == "double_pommel":
                _, hilt_tip = _place_cluster_strict(
                    wb,
                    start_id,
                    180.0,
                    cfg["side_shapes"][2],
                    fid,
                    f["small_name"],
                    f["small"],
                    [notables[2]],
                    [],
                    scale=cfg["side_scales"][2],
                    gap=cfg["side_gaps"][2],
                )
                _place_cluster_strict(
                    wb,
                    hilt_tip,
                    180.0,
                    cfg["comp_shapes"][2],
                    fid,
                    f["small_name"],
                    f["small"],
                    [notables[1]],
                    [minor_comp],
                    scale=cfg["comp_scales"][2],
                    gap=cfg["comp_gaps"][2],
                )
            else:
                raise ValueError(f"{wid}: unknown center_mode {center_mode!r}")
        else:
            comp_anchor = j1_ids[idx] if cfg["comp_anchors"][idx] == "j1" else j2_ids[idx]
            _place_cluster_strict(
                wb,
                comp_anchor,
                cfg["comp_angles"][idx],
                cfg["comp_shapes"][idx],
                fid,
                f["small_name"],
                f["small"],
                [notables[1]],
                [minor_comp],
                scale=cfg["comp_scales"][idx],
                gap=cfg["comp_gaps"][idx],
            )
            side_anchor = j2_ids[idx] if cfg["side_anchors"][idx] == "j2" else j1_ids[idx]
            _place_cluster_strict(
                wb,
                side_anchor,
                cfg["side_angles"][idx],
                cfg["side_shapes"][idx],
                fid,
                f["small_name"],
                f["small"],
                [notables[2]],
                [],
                scale=cfg["side_scales"][idx],
                gap=cfg["side_gaps"][idx],
            )

    # 6. Place capstones strictly at primary angles
    _place_capstones_strict(wb, spec, outer_tips)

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
            {
                "id": f["id"],
                "name": f["name"],
                "gloss": f["gloss"],
                "angle_deg": float(angles[idx]),
            }
            for idx, f in enumerate(facets)
        ],
        "start_id": 0,
        "nodes": wb.nodes,
        "edges": [[u, v] for u, v in wb.edges],
    }


def _dummy_spec(wid: str, sil: str, tag: str) -> dict[str, Any]:
    facets = []
    tags = ["Alpha", "Beta", "Gamma", "Delta", "Epsilon"]
    for i in range(5):
        fid = f"f{i}"
        ft = tags[i]
        facets.append({
            "id": fid,
            "name": f"Facet {i}",
            "gloss": f"Gloss {i}",
            "angle_deg": -144.0 + i * 72.0,
            "small_name": f"Small {i}",
            "small": [("attack_pct", ["sword"], 1.0)],
            "notables": [
                (f"NotA {i}", [("attack_pct", ["sword"], 1.0)]),
                (f"NotB {i}", [("attack_pct", ["sword"], 1.0)]),
                (f"NotC {i}", [("attack_pct", ["sword"], 1.0)]),
            ],
            "major": export_dao.eff(f"Maj {i}", f"Test {tag} Major {ft}", "major", "Rule."),
            "minors": [
                export_dao.eff(f"MinA {i}", f"Test {tag} Minor One {ft}", "minor", "Rule."),
                export_dao.eff(f"MinB {i}", f"Test {tag} Minor Two {ft}", "minor", "Rule."),
            ],
            "shapes": ("double_ring", "orb_ring5", "orbital_arc_cw", "tri_cluster"),
        })
    return {
        "id": wid,
        "name": f"Way {wid}",
        "title": f"Title {wid}",
        "gloss": "Test",
        "summary": "Test summary.",
        "category": "orthodox",
        "accent": "#d9b44a",
        "req": {"sword": 30},
        "silhouette": sil,
        "road_name": "Road",
        "road_spec": [("attack_pct", ["sword"], 1.0)],
        "start_name": "Origin",
        "theme_stats": ["attack_pct"],
        "facets": facets,
        "capstones": [
            export_dao.cap("f0", "Cap 0", f"Test {tag} Cap Alpha", "keystone", "Rule.", "Build A"),
            export_dao.cap("f2", "Cap 2", f"Test {tag} Cap Beta", "enabler", "Rule.", "Build B"),
        ],
    }


if __name__ == "__main__":
    import lint_dao

    alpha_tags = ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]
    ways = []
    for idx, mname in enumerate(sorted(MACRO_NAMES)):
        wid = f"test_{mname}"
        spec = _dummy_spec(wid, f"sil_{mname}", alpha_tags[idx])
        w = build_patterned_way(spec, {"macro": mname})
        ways.append(export_dao.pack_way(w))

    v3_spec = _dummy_spec("test_v3_upward_fan", "sil_v3_upward_fan", "Ten")
    v3_way = build_v3_upward_fan(v3_spec)
    ways.append(export_dao.pack_way(v3_way))
    ways.sort(key=lambda w: w["id"])

    catalog = {
        "schema_version": export_dao.SCHEMA_VERSION,
        "baseline": export_dao.BASELINE,
        "constants": dict(export_dao.CONSTANTS, dao_open_min=6),
        "ways": ways,
    }
    errors, summary = lint_dao.lint_catalog(
        catalog,
        known_stats={"attack_pct"},
        library_arts=set(),
        known_effects=None,
    )
    if errors:
        for e in errors:
            print(f"LINT ERROR: {e}")
        raise SystemExit(1)
    print(f"OK: all {len(MACRO_NAMES)} macros + v3_upward_fan passed lint_dao.lint_catalog() -> {summary}")
