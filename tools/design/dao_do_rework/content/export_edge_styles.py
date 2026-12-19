"""Export display-only Đạo Đồ edge styles (colored motif edges + smooth circular arcs).

Reads the frozen v5 map, layout overrides, and shipped assets/data/dao_do_map.json
(without ever touching dao_do_map.json) and writes a lightweight display-only
assets/data/dao_do_edge_styles.json for DaoDoCanvas.

Run:
  python -I tools/design/dao_do_rework/content/export_edge_styles.py          write the file
  python -I tools/design/dao_do_rework/content/export_edge_styles.py --check  verify no drift (exit 1 on drift)
"""
from __future__ import annotations

import collections
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", "..", ".."))

V5_MAP = os.path.join(ROOT, "design", "dao-do", "cells", "versions", "v5-frozen-2026-11-19", "dao-do-map.json")
LAYOUT = os.path.join(ROOT, "design", "dao-do", "layout", "v5-layout-2026-11-20.json")
GAME_MAP = os.path.join(ROOT, "assets", "data", "dao_do_map.json")
OUT = os.path.join(ROOT, "assets", "data", "dao_do_edge_styles.json")

# Canonical swirl magenta-violet matching the dominant hue of the healthy Chaos swirl arms.
CHAOS_SWIRL_CANONICAL_COLOR = "#dd44ee"
CHAOS_SWIRL_NODE_PREFIXES: tuple[str, ...] = (
    "c79 swirl_arm",
    "c79 keystone_yang",
    "c79 keystone_yin",
)

# Chaos -> 5-Element transition motif pieces missed by colour_links.py's strict prefix filter.
# Mapped to their parent element's dominant motif color (including ring-connector edges).
TRANSITION_MOTIF_PREFIX_COLORS: tuple[tuple[str, str], ...] = (
    ("c3 A_wing", "#ff5544"),       # Fire transition (c3 flames_ crimson-ember)
    ("c3 B_wing", "#ff5544"),       # Fire transition (c3 flames_ crimson-ember)
    ("c2 c2", "#eecc55"),           # Earth transition (c2 ridges_ golden-ochre)
    ("c2 d2", "#eecc55"),           # Earth transition (c2 ridges_ golden-ochre)
    ("c5 C_crescent1", "#55ccff"),  # Water transition (c5 waves_ azure-cyan)
    ("c5 C_crescent2", "#55ccff"),  # Water transition (c5 waves_ azure-cyan)
)

# Uncolored inner start-cluster figures inside Sun (var:quang) and Moon (var:am).
START_CLUSTER_AREA_COLORS: dict[str, str] = {
    "var:quang": "#f0b848",  # Inner Sun star rays (warm solar gold)
    "var:am": "#b8cce8",     # Inner Moon crescent (pale moonlight silver-blue)
}


def normalize_hex(raw: str) -> str:
    """Normalize a 3-digit or 6-digit hex color string to lowercase #rrggbb."""
    c = raw.strip().lower()
    if len(c) == 4 and c.startswith("#"):
        return f"#{c[1] * 2}{c[2] * 2}{c[3] * 2}"
    if len(c) == 7 and c.startswith("#"):
        return c
    raise ValueError(f"Unsupported edge color format: {raw!r}")


def is_non_magenta_hue(hex_col: str) -> bool:
    """Return True if #rrggbb is not a magenta/violet hue (catches mis-sampled yellow/tan)."""
    r = int(hex_col[1:3], 16)
    g = int(hex_col[3:5], 16)
    b = int(hex_col[5:7], 16)
    return b < r - 0x20 or g > b


def _matches_piece_prefix(node_name: str, prefix: str) -> bool:
    return node_name == prefix or node_name.startswith(prefix + " ")


def _touches_chaos_swirl(na: str, nb: str) -> bool:
    return any(
        na.startswith(p) or nb.startswith(p) for p in CHAOS_SWIRL_NODE_PREFIXES
    )


def _transition_motif_color(na: str, nb: str) -> str | None:
    for prefix, color in TRANSITION_MOTIF_PREFIX_COLORS:
        if _matches_piece_prefix(na, prefix) or _matches_piece_prefix(nb, prefix):
            return color
    return None


def parse_layout_edge_key(key: str) -> tuple[int, int]:
    """Parse a layout arcs key like '521-522' into canonical (min, max) ints."""
    parts = key.split("-")
    if len(parts) != 2:
        raise ValueError(f"Invalid layout arc key: {key!r}")
    a, b = int(parts[0]), int(parts[1])
    return (a, b) if a < b else (b, a)


def build_payload() -> dict:
    with open(V5_MAP, encoding="utf-8") as f:
        v5 = json.load(f)
    with open(LAYOUT, encoding="utf-8") as f:
        layout = json.load(f)
    with open(GAME_MAP, encoding="utf-8") as f:
        game_map = json.load(f)

    pos: dict[int, tuple[float, float]] = {
        int(n["id"]): (float(n["x"]), float(n["y"])) for n in game_map["nodes"]
    }
    v5_names: dict[int, str] = {
        int(n["id"]): str(n.get("name") or "") for n in v5["nodes"]
    }
    game_nodes: dict[int, dict] = {
        int(n["id"]): n for n in game_map["nodes"]
    }

    v5_colors: dict[tuple[int, int], str] = {}
    v5_arcs: dict[tuple[int, int], list[float]] = {}
    incident_colors: dict[int, list[str]] = collections.defaultdict(list)

    for edge in v5["edges"]:
        a = int(edge["a"])
        b = int(edge["b"])
        key = (a, b) if a < b else (b, a)
        raw_col = edge.get("color")
        if raw_col:
            col = normalize_hex(str(raw_col))
            v5_colors[key] = col
            incident_colors[a].append(col)
            incident_colors[b].append(col)
        raw_arc = edge.get("arc")
        if raw_arc is not None:
            v5_arcs[key] = [float(raw_arc[0]), float(raw_arc[1])]

    layout_arcs: dict[tuple[int, int], list[float] | None] = {}
    for raw_key, raw_val in layout.get("arcs", {}).items():
        key = parse_layout_edge_key(str(raw_key))
        if raw_val is None:
            layout_arcs[key] = None
        else:
            layout_arcs[key] = [float(raw_val[0]), float(raw_val[1])]

    added_edges: set[tuple[int, int]] = set()
    for pair in layout.get("added_edges", []):
        a, b = int(pair[0]), int(pair[1])
        added_edges.add((a, b) if a < b else (b, a))

    canonical_edges: list[tuple[int, int]] = []
    seen: set[tuple[int, int]] = set()
    for pair in game_map["edges"]:
        a, b = int(pair[0]), int(pair[1])
        key = (a, b) if a < b else (b, a)
        if key not in seen:
            seen.add(key)
            canonical_edges.append(key)
    canonical_edges.sort()

    out_colors: dict[str, str] = {}
    out_arcs: dict[str, list[float]] = {}

    for a, b in canonical_edges:
        key = (a, b)
        skey = f"{a}:{b}"

        # 1. Motif colors (v5 sampled colors + added_edges + targeted repairs)
        col: str | None = None
        if key in v5_colors:
            col = v5_colors[key]
        elif key in added_edges and incident_colors[a] and incident_colors[b]:
            counts = collections.Counter(incident_colors[a] + incident_colors[b])
            col = sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))[0][0]

        na = v5_names.get(a, "")
        nb = v5_names.get(b, "")

        # 1a. Repair mis-sampled yellow/tan pixels & 2 uncolored keystone stubs in Chaos swirl (c79)
        if _touches_chaos_swirl(na, nb):
            if col is None or is_non_magenta_hue(col):
                col = CHAOS_SWIRL_CANONICAL_COLOR

        # 1b. Color the 46 missing Chaos -> 5-Element transition motif edges (including ring connectors)
        if col is None:
            col = _transition_motif_color(na, nb)

        # 1c. Color uncolored inner start-cluster figures inside Sun (var:quang) and Moon (var:am)
        if col is None:
            ga = game_nodes.get(a, {})
            gb = game_nodes.get(b, {})
            if not (ga.get("kind") == "road" and gb.get("kind") == "road"):
                area_a = str(ga.get("area") or "")
                area_b = str(gb.get("area") or "")
                if area_a in START_CLUSTER_AREA_COLORS:
                    col = START_CLUSTER_AREA_COLORS[area_a]
                elif area_b in START_CLUSTER_AREA_COLORS:
                    col = START_CLUSTER_AREA_COLORS[area_b]

        if col is not None:
            out_colors[skey] = col

        # 2. Circular arcs (v5 + layout overrides, strictly validated against dao_do_map.json coords)
        arc = layout_arcs[key] if key in layout_arcs else v5_arcs.get(key)
        if arc is not None and a in pos and b in pos:
            cx, cy = float(arc[0]), float(arc[1])
            ax, ay = pos[a]
            bx, by = pos[b]
            ra = math.hypot(ax - cx, ay - cy)
            rb = math.hypot(bx - cx, by - cy)
            if 0.25 <= ra <= 500.0 and abs(ra - rb) < 0.08:
                out_arcs[skey] = [round(cx, 3), round(cy, 3)]

    return {
        "schema_version": 1,
        "_doc": (
            "Display-only Đạo Đồ motif edge colors and smooth circular arc centers derived from "
            "design/dao-do/cells/versions/v5-frozen-2026-11-19/dao-do-map.json and "
            "design/dao-do/layout/v5-layout-2026-11-20.json, validated against assets/data/dao_do_map.json. "
            "Regenerate with: python -I tools/design/dao_do_rework/content/export_edge_styles.py"
        ),
        "colors": out_colors,
        "arcs": out_arcs,
    }


def serialize_payload(payload: dict) -> str:
    """Deterministic multi-line JSON: one edge entry per line for readable diffs."""
    lines = [
        "{",
        f'  "schema_version": {json.dumps(payload["schema_version"], ensure_ascii=False)},',
        f'  "_doc": {json.dumps(payload["_doc"], ensure_ascii=False)},',
        '  "colors": {',
    ]
    colors = list(payload["colors"].items())
    for i, (k, v) in enumerate(colors):
        comma = "," if i + 1 < len(colors) else ""
        lines.append(f"    {json.dumps(k, ensure_ascii=False)}: {json.dumps(v, ensure_ascii=False)}{comma}")
    lines.append("  },")
    lines.append('  "arcs": {')
    arcs = list(payload["arcs"].items())
    for i, (k, v) in enumerate(arcs):
        comma = "," if i + 1 < len(arcs) else ""
        lines.append(
            f'    {json.dumps(k, ensure_ascii=False)}: {json.dumps(v, ensure_ascii=False, separators=(", ", ": "))}{comma}'
        )
    lines.append("  }")
    lines.append("}")
    return "\n".join(lines) + "\n"


def main(argv: list[str]) -> int:
    check = "--check" in argv
    payload = build_payload()
    text = serialize_payload(payload)
    n_colors = len(payload["colors"])
    n_arcs = len(payload["arcs"])

    if check:
        if not os.path.isfile(OUT):
            print(f"DRIFT: missing {OUT}", file=sys.stderr)
            return 1
        with open(OUT, encoding="utf-8") as f:
            existing = f.read()
        if existing != text:
            print(
                f"DRIFT: {OUT} does not match generated output "
                f"(expected {n_colors} colors, {n_arcs} arcs). "
                "Re-run export_edge_styles.py without --check.",
                file=sys.stderr,
            )
            return 1
        print(f"OK: {OUT} up to date ({n_colors} colored motif edges, {n_arcs} curved arcs)")
        return 0

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print(f"Wrote {OUT} ({n_colors} colored motif edges, {n_arcs} curved arcs, {len(text.encode('utf-8'))} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
