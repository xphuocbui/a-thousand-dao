#!/usr/bin/env python3
"""Render an HTML+SVG contact sheet of all Ways in assets/data/dao.json.

Usage:
  python -I tools/design/dao/render_patterns.py
  python -I tools/design/dao/render_patterns.py --out production/drafts/dao_patterns_preview.html
  python -I tools/design/dao/render_patterns.py --build --out production/drafts/dao_patterns_preview.html

Standard-library Python 3 only; compatible with `python -I`.
"""
from __future__ import annotations

import argparse
import collections
import html
import json
import os
import sys
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
DEFAULT_DAO_JSON = os.path.join(ROOT, "assets", "data", "dao.json")
DEFAULT_OUT = os.path.join(ROOT, "production", "drafts", "dao_patterns_preview.html")


def _unpack_graph(way: dict[str, Any]) -> tuple[list[tuple[float, float, str]], list[tuple[int, int]], int]:
    """Return (nodes=[(x, y, kind_code)], edges=[(u, v)], min_capstone_depth)."""
    if "nodes_pack" in way and "edges_pack" in way:
        nodes: list[tuple[float, float, str]] = []
        for line in way["nodes_pack"].splitlines():
            head = line.split("\t", 1)[0]
            parts = head.split(",")
            nodes.append((float(parts[0]), float(parts[1]), parts[2]))
        edges: list[tuple[int, int]] = []
        for u, row in enumerate(way["edges_pack"].split(";")):
            if not row:
                continue
            for v_s in row.split(","):
                edges.append((u, int(v_s)))
    else:
        kind_map = {"start": "S", "road": "R", "small": "s", "notable": "N", "capstone": "K"}
        nodes = [(float(n["x"]), float(n["y"]), kind_map.get(n["kind"], "s")) for n in way["nodes"]]
        edges = [(int(u), int(v)) for u, v in way["edges"]]

    start_id = int(way.get("start_id", 0))
    adj: dict[int, list[int]] = collections.defaultdict(list)
    for u, v in edges:
        adj[u].append(v)
        adj[v].append(u)
    dist = {start_id: 0}
    q = collections.deque([start_id])
    while q:
        u = q.popleft()
        for v in adj[u]:
            if v not in dist:
                dist[v] = dist[u] + 1
                q.append(v)
    cap_depths = [dist[i] for i, (_, _, kc) in enumerate(nodes) if kc == "K" and i in dist]
    min_cap_depth = min(cap_depths) if cap_depths else -1
    return nodes, edges, min_cap_depth


def _render_way_svg(way: dict[str, Any], size: int = 220) -> tuple[str, int]:
    nodes, edges, min_cap_depth = _unpack_graph(way)
    if not nodes:
        return f'<svg width="{size}" height="{size}"></svg>', min_cap_depth

    xs = [x for x, _, _ in nodes]
    ys = [-y for _, y, _ in nodes]  # Flip Y so +Y points upward in SVG
    min_x, max_x = min(xs), max(xs)
    min_y, max_y = min(ys), max(ys)
    span = max(max_x - min_x, max_y - min_y, 1.0)
    pad = 14.0
    scale = (size - 2.0 * pad) / span
    cx = (min_x + max_x) * 0.5
    cy = (min_y + max_y) * 0.5
    half = size * 0.5

    def sx(x: float) -> float:
        return half + (x - cx) * scale

    def sy(y_flip: float) -> float:
        return half + (y_flip - cy) * scale

    accent = str(way.get("accent", "#d9b44a"))
    parts: list[str] = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">'
    ]
    # Edges
    edge_lines = []
    for u, v in edges:
        x1, y1 = sx(xs[u]), sy(ys[u])
        x2, y2 = sx(xs[v]), sy(ys[v])
        edge_lines.append(f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" stroke="#475569" stroke-width="0.9" stroke-opacity="0.75"/>')
    parts.extend(edge_lines)

    # Nodes
    for x, yf, kc in zip(xs, ys, (k for _, _, k in nodes)):
        px, py = sx(x), sy(yf)
        if kc == "S":
            parts.append(f'<circle cx="{px:.1f}" cy="{py:.1f}" r="4.2" fill="#ffffff" stroke="{html.escape(accent)}" stroke-width="1.6"/>')
        elif kc == "K":
            parts.append(f'<circle cx="{px:.1f}" cy="{py:.1f}" r="3.6" fill="#fef08a" stroke="#f59e0b" stroke-width="1.1"/>')
        elif kc == "N":
            parts.append(f'<circle cx="{px:.1f}" cy="{py:.1f}" r="2.4" fill="{html.escape(accent)}"/>')
        elif kc == "R":
            parts.append(f'<circle cx="{px:.1f}" cy="{py:.1f}" r="1.8" fill="#cbd5e1"/>')
        else:
            parts.append(f'<circle cx="{px:.1f}" cy="{py:.1f}" r="1.2" fill="#94a3b8"/>')

    parts.append("</svg>")
    return "".join(parts), min_cap_depth


def render_contact_sheet(catalog: dict[str, Any], out_path: str) -> None:
    ways = catalog.get("ways", [])
    cards: list[str] = []
    for w in ways:
        svg, min_depth = _render_way_svg(w)
        wid = html.escape(str(w.get("id", "")))
        sil = html.escape(str(w.get("silhouette", "")))
        cat = html.escape(str(w.get("category", "")))
        nc = int(w.get("node_count", len(w.get("nodes", []))))
        ec = int(w.get("edge_count", len(w.get("edges", []))))
        accent = html.escape(str(w.get("accent", "#d9b44a")))
        cards.append(
            f'<div class="card" style="border-top: 3px solid {accent}">'
            f'<div class="svg-wrap">{svg}</div>'
            f'<div class="meta">'
            f'<div class="title"><strong>{wid}</strong> <span class="cat">{cat}</span></div>'
            f'<div class="sub">sil: <code>{sil}</code></div>'
            f'<div class="stats">N={nc} E={ec} cap_depth&ge;{min_depth}</div>'
            f'</div></div>'
        )

    doc = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8"/>
<title>Dao Pattern Contact Sheet ({len(ways)} Ways)</title>
<style>
  body {{ background: #0f172a; color: #e2e8f0; font-family: ui-sans-serif, system-ui, sans-serif; margin: 20px; }}
  h1 {{ font-size: 1.25rem; margin-bottom: 14px; }}
  .grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(236px, 1fr)); gap: 12px; }}
  .card {{ background: #1e293b; border-radius: 8px; padding: 8px; display: flex; flex-direction: column; align-items: center; }}
  .svg-wrap {{ background: #0b1120; border-radius: 6px; padding: 4px; }}
  .meta {{ width: 100%; margin-top: 6px; font-size: 12px; line-height: 1.35; }}
  .title {{ display: flex; justify-content: space-between; align-items: center; }}
  .cat {{ color: #94a3b8; font-size: 11px; }}
  .sub {{ color: #cbd5e1; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }}
  .stats {{ color: #94a3b8; font-size: 11px; }}
  code {{ color: #7dd3fc; }}
</style>
</head>
<body>
<h1>Dao Pattern Contact Sheet — {len(ways)} Ways</h1>
<div class="grid">
{"".join(cards)}
</div>
</body>
</html>
"""
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    with open(out_path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(doc)


def main() -> int:
    parser = argparse.ArgumentParser(description="Render HTML+SVG contact sheet of Dao Way patterns.")
    parser.add_argument("--in", dest="in_path", default=DEFAULT_DAO_JSON, help="Input dao.json path.")
    parser.add_argument("--out", default=DEFAULT_OUT, help="Output HTML path.")
    parser.add_argument("--build", action="store_true", help="Build catalog via export_dao.build_catalog() instead of reading dao.json.")
    args = parser.parse_args()

    if args.build or not os.path.exists(args.in_path):
        import export_dao
        catalog = export_dao.build_catalog()
    else:
        with open(args.in_path, encoding="utf-8") as fh:
            catalog = json.load(fh)

    render_contact_sheet(catalog, args.out)
    print(f"Wrote {args.out} ({len(catalog.get('ways', []))} Ways).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
