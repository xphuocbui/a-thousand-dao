#!/usr/bin/env python3
"""Parametric planar silhouette archetypes and custom silhouette helpers for The Way (Đạo).

Every Way in `assets/data/dao.json` must have a unique `silhouette` name and a strictly
planar, zero-crossing, zero-grazing graph (`dao.md` Rule 1, AC-DAO-27).

Wave modules under `tools/design/dao/waves/wave*.py` can use this library in three ways:
1. Reference an archetype directly in a Way spec via `silhouette_archetype`:
       "silhouette": "wind_pinwheel",
       "silhouette_archetype": {"archetype": "radial_swirl", "rotate_deg": 12.0, "shape_variant": 2},
2. Call `make_layout(...)` / `apply_layout(spec, ...)` directly when authoring a Way spec.
3. Register a custom callable in the wave module's `SILHOUETTES = {"my_shape": fn}`:
   - `fn(spec)` or `fn(spec, helpers)` may return either:
     - a layout dict (keys: `origin`, `j1_r`, `j2_r`, `j2_bend`, `ring_bridge`, `facet_angles`,
       `facet_shapes`, optional `r1_per_facet`, `r2_per_facet`, `outer_stems`), which
       `export_dao.build_way_from_layout` compiles into nodes/edges; OR
     - a complete built Way dict containing `"nodes"` and `"edges"`.

Standard-library Python 3 only; compatible with `python -I`.
"""
from __future__ import annotations

from typing import Any, Callable

# Safe shape pools from export_dao.SHAPES:
# - BIG: 9-10 nodes, 1 stat notable 'N', 1 major effect 'E' (depth 4-5 from entry to exit)
# - OUTER: 4-7 nodes, 0 stat notables, 1 minor effect 'E' (safe with stat_notables=[])
# - COMP: 7-8 nodes, 1 stat notable 'N', 1 minor effect 'E'
# - SIDE: 4-6 nodes, 1 stat notable 'N', 0 effects
BIG_SHAPES: tuple[str, ...] = (
    "concentric", "theta", "star", "snowflake", "eye", "coin", "window", "hourglass", "lens",
)
OUTER_SHAPES: tuple[str, ...] = (
    "lollipop", "outer_hex", "outer_arrow", "outer_kite", "outer_diamond5", "lollipop_long",
)
COMP_SHAPES: tuple[str, ...] = (
    "double_kite", "bowtie", "fork_twin",
)
SIDE_SHAPES: tuple[str, ...] = (
    "kite_stat", "trident_stat", "hex_stat",
)

# 8 balanced 5-facet shape palettes keeping total Way node count comfortably inside [142, 162].
SHAPE_PALETTES: tuple[tuple[tuple[str, str, str, str], ...], ...] = (
    (
        ("lens", "outer_hex", "double_kite", "kite_stat"),
        ("star", "lollipop", "double_kite", "kite_stat"),
        ("concentric", "outer_arrow", "bowtie", "kite_stat"),
        ("hourglass", "outer_hex", "double_kite", "trident_stat"),
        ("theta", "lollipop", "double_kite", "kite_stat"),
    ),
    (
        ("coin", "outer_arrow", "double_kite", "kite_stat"),
        ("eye", "outer_hex", "bowtie", "kite_stat"),
        ("window", "lollipop", "double_kite", "trident_stat"),
        ("star", "outer_diamond5", "double_kite", "kite_stat"),
        ("lens", "outer_hex", "fork_twin", "kite_stat"),
    ),
    (
        ("snowflake", "outer_kite", "double_kite", "kite_stat"),
        ("theta", "outer_arrow", "double_kite", "trident_stat"),
        ("eye", "lollipop", "bowtie", "kite_stat"),
        ("concentric", "outer_hex", "double_kite", "kite_stat"),
        ("hourglass", "outer_diamond5", "double_kite", "kite_stat"),
    ),
    (
        ("window", "outer_hex", "double_kite", "kite_stat"),
        ("lens", "outer_arrow", "fork_twin", "kite_stat"),
        ("star", "lollipop", "double_kite", "kite_stat"),
        ("coin", "outer_hex", "double_kite", "trident_stat"),
        ("eye", "outer_diamond5", "bowtie", "kite_stat"),
    ),
    (
        ("hourglass", "lollipop", "double_kite", "kite_stat"),
        ("concentric", "outer_arrow", "double_kite", "trident_stat"),
        ("theta", "outer_hex", "bowtie", "kite_stat"),
        ("lens", "outer_diamond5", "double_kite", "kite_stat"),
        ("coin", "lollipop", "fork_twin", "kite_stat"),
    ),
    (
        ("star", "outer_hex", "bowtie", "kite_stat"),
        ("window", "lollipop", "double_kite", "kite_stat"),
        ("snowflake", "outer_kite", "double_kite", "trident_stat"),
        ("eye", "outer_arrow", "double_kite", "kite_stat"),
        ("concentric", "outer_hex", "double_kite", "kite_stat"),
    ),
    (
        ("theta", "outer_diamond5", "double_kite", "trident_stat"),
        ("coin", "outer_hex", "fork_twin", "kite_stat"),
        ("lens", "lollipop", "double_kite", "kite_stat"),
        ("hourglass", "outer_arrow", "bowtie", "kite_stat"),
        ("window", "outer_hex", "double_kite", "kite_stat"),
    ),
    (
        ("eye", "lollipop", "double_kite", "kite_stat"),
        ("star", "outer_diamond5", "bowtie", "kite_stat"),
        ("coin", "outer_arrow", "double_kite", "trident_stat"),
        ("theta", "outer_hex", "double_kite", "kite_stat"),
        ("lens", "lollipop", "double_kite", "kite_stat"),
    ),
)

# 22 distinct, planar-tested 5-facet silhouette archetypes.
# Every archetype guarantees generous angular separation, zero crossings, and BFS capstone depth >= 10.
ARCHETYPES: dict[str, dict[str, Any]] = {
    "radial_pentagon": {
        "origin": (0.0, 0.0),
        "j1_r": 3.8,
        "j2_r": 7.4,
        "j2_bend": [0.0, 0.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "facet_angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "outer_stem": 1,
    },
    "radial_swirl": {
        "origin": (0.0, 0.0),
        "j1_r": 3.9,
        "j2_r": 7.6,
        "j2_bend": [15.0, 15.0, 15.0, 15.0, 15.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "facet_angles": [-160.0, -88.0, -16.0, 56.0, 128.0],
        "outer_stem": 1,
    },
    "counter_swirl": {
        "origin": (0.0, 0.0),
        "j1_r": 3.9,
        "j2_r": 7.6,
        "j2_bend": [-15.0, -15.0, -15.0, -15.0, -15.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "facet_angles": [-128.0, -56.0, 16.0, 88.0, 160.0],
        "outer_stem": 1,
    },
    "upward_crown": {
        "origin": (0.0, -3.0),
        "j1_r": 4.2,
        "j2_r": 8.2,
        "j2_bend": [8.0, 4.0, 0.0, -4.0, -8.0],
        "ring_bridge": [],
        "facet_angles": [-82.0, -41.0, 0.0, 41.0, 82.0],
        "outer_stem": 1,
    },
    "downward_cascade": {
        "origin": (0.0, 10.0),
        "j1_r": 4.2,
        "j2_r": 8.3,
        "j2_bend": [-8.0, -4.0, 0.0, 4.0, 8.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "facet_angles": [104.0, 142.0, 180.0, 218.0, 256.0],
        "outer_stem": 1,
    },
    "crescent_east": {
        "origin": (-8.0, 0.0),
        "j1_r": 4.2,
        "j2_r": 8.2,
        "j2_bend": [-8.0, -4.0, 0.0, 4.0, 8.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "facet_angles": [14.0, 52.0, 90.0, 128.0, 166.0],
        "outer_stem": 1,
    },
    "crescent_west": {
        "origin": (8.0, 0.0),
        "j1_r": 4.2,
        "j2_r": 8.2,
        "j2_bend": [8.0, 4.0, 0.0, -4.0, -8.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "facet_angles": [-14.0, -52.0, -90.0, -128.0, -166.0],
        "outer_stem": 1,
    },
    "twin_wings": {
        "origin": (0.0, -1.5),
        "j1_r": 4.0,
        "j2_r": 7.9,
        "j2_bend": [-10.0, -5.0, 0.0, 5.0, 10.0],
        "ring_bridge": [(0, 1), (3, 4)],
        "facet_angles": [-116.0, -58.0, 0.0, 58.0, 116.0],
        "outer_stem": 1,
    },
    "hourglass_split": {
        "origin": (0.0, 0.0),
        "j1_r": 3.8,
        "j2_r": 7.5,
        "j2_bend": [-6.0, 6.0, 0.0, -6.0, 6.0],
        "ring_bridge": [(0, 1), (3, 4)],
        "facet_angles": [-42.0, 42.0, 90.0, 138.0, -138.0],
        "outer_stem": 1,
    },
    "canopy_tree": {
        "origin": (0.0, 0.0),
        "j1_r": 3.8,
        "j2_r": 7.5,
        "j2_bend": [-8.0, 0.0, 8.0, 10.0, -10.0],
        "ring_bridge": [(0, 1), (1, 2), (3, 4)],
        "facet_angles": [-54.0, 0.0, 54.0, -138.0, 138.0],
        "outer_stem": 1,
    },
    "pagoda_tiers": {
        "origin": (0.0, -3.5),
        "j1_r": 4.0,
        "j2_r": 7.8,
        "r1_per_facet": [4.3, 3.9, 4.6, 3.9, 4.3],
        "r2_per_facet": [8.6, 7.6, 9.4, 7.6, 8.6],
        "j2_bend": [-10.0, -6.0, 0.0, 6.0, 10.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "facet_angles": [-108.0, -52.0, 0.0, 52.0, 108.0],
        "outer_stem": 1,
    },
    "trident_lance": {
        "origin": (0.0, -4.0),
        "j1_r": 4.1,
        "j2_r": 8.0,
        "r1_per_facet": [4.2, 4.0, 4.7, 4.0, 4.2],
        "r2_per_facet": [8.0, 8.2, 9.6, 8.2, 8.0],
        "j2_bend": [-12.0, -4.0, 0.0, 4.0, 12.0],
        "ring_bridge": [(1, 2), (2, 3)],
        "facet_angles": [-128.0, -42.0, 0.0, 42.0, 128.0],
        "outer_stem": 1,
    },
    "scales_balance": {
        "origin": (0.0, 2.5),
        "j1_r": 4.0,
        "j2_r": 7.8,
        "r1_per_facet": [3.8, 4.3, 3.7, 4.3, 3.8],
        "r2_per_facet": [7.5, 8.6, 7.2, 8.6, 7.5],
        "j2_bend": [10.0, 4.0, 0.0, -4.0, -10.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "facet_angles": [-142.0, -84.0, 0.0, 84.0, 142.0],
        "outer_stem": 1,
    },
    "cauldron_tripod": {
        "origin": (0.0, 1.0),
        "j1_r": 3.9,
        "j2_r": 7.6,
        "r1_per_facet": [4.0, 3.8, 4.0, 4.2, 4.2],
        "r2_per_facet": [7.9, 7.4, 7.9, 8.4, 8.4],
        "j2_bend": [-6.0, 0.0, 6.0, 12.0, -12.0],
        "ring_bridge": [(0, 1), (1, 2), (0, 3), (2, 4)],
        "facet_angles": [-48.0, 0.0, 48.0, -132.0, 132.0],
        "outer_stem": 1,
    },
    "compass_cross": {
        "origin": (0.0, 0.0),
        "j1_r": 4.0,
        "j2_r": 7.9,
        "r1_per_facet": [4.2, 3.9, 4.2, 4.0, 4.2],
        "r2_per_facet": [8.4, 7.5, 8.4, 7.9, 8.4],
        "j2_bend": [0.0, 4.0, 0.0, 0.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "facet_angles": [0.0, 48.0, 102.0, 180.0, -84.0],
        "outer_stem": 1,
    },
    "asymmetric_claw": {
        "origin": (3.5, -2.5),
        "j1_r": 4.2,
        "j2_r": 8.3,
        "j2_bend": [-8.0, -4.0, 0.0, 4.0, 8.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "facet_angles": [-124.0, -84.0, -44.0, -4.0, 36.0],
        "outer_stem": 1,
    },
    "bastion_arch": {
        "origin": (0.0, 4.5),
        "j1_r": 4.1,
        "j2_r": 8.0,
        "j2_bend": [8.0, 4.0, 0.0, -4.0, -8.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "facet_angles": [-96.0, -138.0, 180.0, 138.0, 96.0],
        "outer_stem": 1,
    },
    "lotus_bloom": {
        "origin": (0.0, -0.5),
        "j1_r": 3.9,
        "j2_r": 7.7,
        "r1_per_facet": [3.7, 4.4, 3.7, 4.4, 3.9],
        "r2_per_facet": [7.2, 8.8, 7.2, 8.8, 7.6],
        "j2_bend": [6.0, -6.0, 6.0, -6.0, 0.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)],
        "facet_angles": [-144.0, -72.0, 0.0, 72.0, 144.0],
        "outer_stem": 1,
    },
    "halberd_sweep": {
        "origin": (-2.0, -2.0),
        "j1_r": 4.0,
        "j2_r": 7.9,
        "r1_per_facet": [4.5, 4.0, 4.2, 3.9, 4.1],
        "r2_per_facet": [9.2, 7.8, 8.4, 7.6, 8.0],
        "j2_bend": [0.0, 10.0, 14.0, -8.0, -10.0],
        "ring_bridge": [(0, 1), (1, 2), (3, 4)],
        "facet_angles": [0.0, 44.0, 96.0, 168.0, -76.0],
        "outer_stem": 1,
    },
    "serpent_coil": {
        "origin": (0.0, 0.0),
        "j1_r": 4.0,
        "j2_r": 7.8,
        "j2_bend": [16.0, -14.0, 16.0, -14.0, 16.0],
        "ring_bridge": [(0, 1), (1, 2), (2, 3), (3, 4)],
        "facet_angles": [-150.0, -78.0, -6.0, 66.0, 138.0],
        "outer_stem": 1,
    },
    "gourd_vessel": {
        "origin": (0.0, 0.0),
        "j1_r": 3.9,
        "j2_r": 7.7,
        "r1_per_facet": [4.0, 4.4, 4.0, 4.2, 4.2],
        "r2_per_facet": [7.8, 9.0, 7.8, 8.4, 8.4],
        "j2_bend": [-12.0, 0.0, 12.0, 10.0, -10.0],
        "ring_bridge": [(0, 1), (1, 2), (3, 4)],
        "facet_angles": [-58.0, 0.0, 58.0, -138.0, 138.0],
        "outer_stem": 1,
    },
    "lantern_halo": {
        "origin": (0.0, 3.5),
        "j1_r": 4.0,
        "j2_r": 7.9,
        "r1_per_facet": [4.2, 4.0, 3.8, 4.0, 4.2],
        "r2_per_facet": [8.4, 7.8, 7.4, 7.8, 8.4],
        "j2_bend": [12.0, 6.0, 0.0, -6.0, -12.0],
        "ring_bridge": [(0, 1), (3, 4), (4, 0)],
        "facet_angles": [-134.0, -70.0, 0.0, 70.0, 134.0],
        "outer_stem": 1,
    },
}

# Optional built-in named custom silhouette generators (merged with wave module SILHOUETTES).
SILHOUETTES: dict[str, Callable[..., dict[str, Any]]] = {}


def list_archetypes() -> list[str]:
    """Return sorted names of all built-in parametric planar silhouette archetypes."""
    return sorted(ARCHETYPES.keys())


def _norm_deg(a: float) -> float:
    a = ((a + 180.0) % 360.0) - 180.0
    return 180.0 if abs(a + 180.0) < 1e-9 else round(a, 2)


def make_layout(
    archetype: str,
    *,
    rotate_deg: float = 0.0,
    mirror_x: bool = False,
    r_scale: float = 1.0,
    bend_delta: float = 0.0,
    origin_offset: tuple[float, float] = (0.0, 0.0),
    bridge_mode: str | list[tuple[int, int]] | None = None,
    shape_variant: int = 0,
    outer_stem: int | None = None,
) -> dict[str, Any]:
    """Produce a deterministic, planar layout dict from a named archetype.

    Parameters
    ----------
    archetype:
        One of `list_archetypes()`.
    rotate_deg:
        Clockwise rotation in degrees applied to all 5 facet spokes.
    mirror_x:
        Mirror spoke angles, bend signs, and origin X across the vertical Y axis.
    r_scale:
        Uniform multiplier on `j1_r`, `j2_r`, `r1_per_facet`, and `r2_per_facet`
        (clamped safely to `[0.92, 1.35]` to preserve minimum node spacing).
    bend_delta:
        Additive adjustment in degrees applied to every `j2_bend[i]`.
    origin_offset:
        `(dx, dy)` translation added to `origin`.
    bridge_mode:
        Override `ring_bridge`: `"none"`, `"arc"`, `"full"`, `"wings"`, `"tri"`,
        or an explicit `list[tuple[int, int]]`. `None` keeps the archetype default.
    shape_variant:
        Deterministic index into `SHAPE_PALETTES` (0..7).
    outer_stem:
        Override `outer_stem` for all 5 facets (default: archetype value, typically 1).
    """
    if archetype not in ARCHETYPES:
        raise KeyError(f"Unknown silhouette archetype {archetype!r}; choose from {list_archetypes()}")
    base = ARCHETYPES[archetype]
    sc = max(0.92, min(1.35, float(r_scale)))

    ox, oy = base["origin"]
    if mirror_x:
        ox = -ox
    ox = round(float(ox) + float(origin_offset[0]), 3)
    oy = round(float(oy) + float(origin_offset[1]), 3)

    angles: list[float] = []
    bends: list[float] = []
    for ang, bnd in zip(base["facet_angles"], base["j2_bend"]):
        a = -float(ang) if mirror_x else float(ang)
        b = -float(bnd) if mirror_x else float(bnd)
        angles.append(_norm_deg(a + float(rotate_deg)))
        bends.append(round(b + float(bend_delta), 2))

    if bridge_mode is None:
        ring_bridge = [tuple(p) for p in base["ring_bridge"]]
    elif isinstance(bridge_mode, str):
        bm = bridge_mode.lower()
        if bm == "none":
            ring_bridge = []
        elif bm == "arc":
            ring_bridge = [(0, 1), (1, 2), (2, 3), (3, 4)]
        elif bm == "full":
            ring_bridge = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)]
        elif bm == "wings":
            ring_bridge = [(0, 1), (3, 4)]
        elif bm == "tri":
            ring_bridge = [(0, 1), (1, 2), (3, 4)]
        else:
            raise ValueError(f"Unknown bridge_mode {bridge_mode!r}")
    else:
        ring_bridge = [(int(u), int(v)) for u, v in bridge_mode]

    palette = SHAPE_PALETTES[int(shape_variant) % len(SHAPE_PALETTES)]
    stem_val = int(base.get("outer_stem", 1)) if outer_stem is None else int(outer_stem)

    out: dict[str, Any] = {
        "origin": (ox, oy),
        "j1_r": round(float(base["j1_r"]) * sc, 3),
        "j2_r": round(float(base["j2_r"]) * sc, 3),
        "j2_bend": bends,
        "ring_bridge": ring_bridge,
        "facet_angles": angles,
        "facet_shapes": list(palette),
        "outer_stems": [stem_val] * 5,
    }
    if "r1_per_facet" in base:
        out["r1_per_facet"] = [round(float(v) * sc, 3) for v in base["r1_per_facet"]]
    if "r2_per_facet" in base:
        out["r2_per_facet"] = [round(float(v) * sc, 3) for v in base["r2_per_facet"]]
    return out


def apply_layout(spec: dict[str, Any], layout: dict[str, Any]) -> dict[str, Any]:
    """Return a copy of `spec` with missing geometry fields filled from `layout`.

    Explicit fields already present on `spec` (or on individual facet dicts) win over `layout`.
    """
    out = dict(spec)
    for k in ("origin", "j1_r", "j2_r", "j2_bend", "ring_bridge", "r1_per_facet", "r2_per_facet"):
        if k in layout and k not in out:
            out[k] = layout[k]

    angles = layout.get("facet_angles")
    shapes = layout.get("facet_shapes")
    stems = layout.get("outer_stems")
    if "facets" in out and (angles is not None or shapes is not None or stems is not None):
        new_facets: list[dict[str, Any]] = []
        for idx, f in enumerate(out["facets"]):
            nf = dict(f)
            if "angle_deg" not in nf and angles is not None:
                nf["angle_deg"] = float(angles[idx])
            if "shapes" not in nf and shapes is not None:
                nf["shapes"] = tuple(shapes[idx])
            if "outer_stem" not in nf and stems is not None:
                nf["outer_stem"] = int(stems[idx])
            new_facets.append(nf)
        out["facets"] = new_facets
    return out


def resolve_layout(spec: dict[str, Any]) -> dict[str, Any]:
    """If `spec` declares `silhouette_archetype` (or `layout`), expand it into geometry fields."""
    arch = spec.get("silhouette_archetype")
    if arch is None:
        arch = spec.get("layout")
    if arch is None:
        return spec
    if isinstance(arch, str):
        layout = make_layout(arch)
    elif isinstance(arch, dict):
        if "archetype" in arch:
            kw = {k: v for k, v in arch.items() if k != "archetype"}
            layout = make_layout(str(arch["archetype"]), **kw)
        else:
            layout = arch
    else:
        raise TypeError(f"{spec.get('id', '?')}: silhouette_archetype must be str or dict, got {type(arch).__name__}")
    return apply_layout(spec, layout)
