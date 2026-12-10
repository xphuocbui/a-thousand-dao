#!/usr/bin/env python3
"""Track 1 UI Iconography Generator — 4x SSAA Enamel & Brass Inline Symbols ($0 API cost).

Generates 80 deterministic 64x64 RGBA PNG icons (drawn at 256x256, LANCZOS downsampled):
  - 22 Canonical Element Emblems (11 standard + 11 Okabe-Ito red-green CB) in assets/icons/symbols/
  -  2 Variant Root Emblems (elem_huyet, elem_hu_khong) in assets/icons/symbols/
  -  3 Damage-Type Badges (dmg_physical, dmg_force, dmg_soul) in assets/icons/symbols/
  - 47 Core Combat, Cultivation, Craft, World, Item & Semantic Inline Symbols (45 + 2 CB) in assets/icons/symbols/
  -  6 HD 64x64 Upgrades for legacy 32x32 status/zoom icons in assets/icons/ui/

Also builds a dual-surface visual QC contact sheet at:
  production/qa/evidence/ui-ux-overnight/qc_track1_inline_symbols.png
showing every icon at 18px, 24px, and 48px on both #E3D4AE parchment and #2A1A12 rosewood,
and programmatically asserts 64x64 RGBA, non-empty, and border_alpha == 0 across the outer 2px edge.

Art Bible compliance:
  - Element hues & Okabe-Ito CB swaps match src/ui/theme/rosewood_theme.gd 100%.
  - Element chips strictly use #0B0D10 obsidian backing + #1E2227 outer bevel + #F4F1E8 core.
  - sym_ward uses hatched chamfered shield (#7AB8D8) per Art Bible §4.
  - sym_time uses brass hourglass per Art Bible §4.
  - Kim (Metal) uses strictly silver-white (#FFFFFF), never gold.
"""

from __future__ import annotations

import math
import os
import sys
from pathlib import Path
from typing import Callable, Iterable, Sequence

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

# ---------------------------------------------------------------------------
# Workspace paths
# ---------------------------------------------------------------------------
REPO_ROOT = Path(__file__).resolve().parents[3]
SYMBOLS_DIR = REPO_ROOT / "assets" / "icons" / "symbols"
UI_ICONS_DIR = REPO_ROOT / "assets" / "icons" / "ui"
QC_DIR = REPO_ROOT / "production" / "qa" / "evidence" / "ui-ux-overnight"
QC_SHEET_PATH = QC_DIR / "qc_track1_inline_symbols.png"

S = 256  # 4x supersampling resolution
OUT_SZ = 64
HALF = S * 0.5

# ---------------------------------------------------------------------------
# Canonical Art Bible Palette (matches rosewood_theme.gd & art-bible.md §4/§7.5)
# ---------------------------------------------------------------------------
ELEMENT_CHIP_BG = (11, 13, 16)       # #0B0D10
ELEMENT_CHIP_BORDER = (30, 34, 39)   # #1E2227
ELEMENT_CORE_WHITE = (244, 241, 232) # #F4F1E8

INK_OUTLINE = (26, 16, 11)           # #1A100B
PARCHMENT_BG = (227, 212, 174)       # #E3D4AE
ROSEWOOD_BG = (42, 26, 18)           # #2A1A12

ELEMENT_ORDER = [
    "kim", "moc", "thuy", "hoa", "tho", "bang",
    "loi", "phong", "quang", "am", "hon_don",
]

ELEMENT_HUES: dict[str, tuple[int, int, int]] = {
    "kim": (0xFF, 0xFF, 0xFF),      # #FFFFFF Metal (strictly silver-white)
    "moc": (0x22, 0xB0, 0x7A),      # #22B07A Wood
    "thuy": (0x2A, 0x50, 0xE0),     # #2A50E0 Water
    "hoa": (0xFF, 0x7A, 0x1A),      # #FF7A1A Fire
    "tho": (0xB4, 0x7A, 0x40),      # #B47A40 Earth
    "bang": (0xC8, 0xF8, 0xFF),     # #C8F8FF Ice
    "loi": (0xB0, 0x60, 0xFF),      # #B060FF Lightning
    "phong": (0xB5, 0xF5, 0xE0),    # #B5F5E0 Wind
    "quang": (0xFF, 0xFB, 0xE0),    # #FFFBE0 Light
    "am": (0x8A, 0x3A, 0xB8),       # #8A3AB8 Darkness
    "hon_don": (0xC0, 0x2C, 0xA8),  # #C02CA8 Chaos
}

ELEMENT_HUES_CB: dict[str, tuple[int, int, int]] = {
    "kim": (0xFF, 0xFF, 0xFF),      # #FFFFFF
    "moc": (0x00, 0xB4, 0xD8),      # #00B4D8
    "thuy": (0x3B, 0x6E, 0xF5),     # #3B6EF5
    "hoa": (0xFF, 0x8C, 0x00),      # #FF8C00
    "tho": (0xD4, 0xA3, 0x59),      # #D4A359
    "bang": (0xD6, 0xF8, 0xFF),     # #D6F8FF
    "loi": (0xF0, 0xE4, 0x42),      # #F0E442
    "phong": (0x9A, 0xD0, 0xEC),    # #9AD0EC
    "quang": (0xFF, 0xFB, 0xE0),    # #FFFBE0
    "am": (0x9B, 0x59, 0xD0),       # #9B59D0
    "hon_don": (0xE0, 0x56, 0xB8),  # #E056B8
}

VARIANT_ROOT_HUES: dict[str, tuple[int, int, int]] = {
    "huyet": (0xC0, 0x40, 0x40),    # #C04040 Blood
    "hu_khong": (0x7A, 0x6B, 0xE0), # #7A6BE0 Void
}

DAMAGE_HUES: dict[str, tuple[int, int, int]] = {
    "physical": (0xBF, 0xB3, 0x9A), # #BFB39A Steel/Physical
    "force": (0xE5, 0x8F, 0xB5),    # #E58FB5 Force
    "soul": (0xCF, 0xC4, 0xFF),     # #CFC4FF Soul
}

# Material palette pairs: (top_light, bottom_dark)
BRASS = ((246, 218, 134), (154, 108, 40))
BRASS_BRIGHT = ((255, 236, 160), (192, 138, 48))
BRASS_DARK = ((196, 152, 82), (104, 72, 26))
STEEL = ((242, 246, 250), (138, 150, 166))
STEEL_DARK = ((176, 184, 194), (88, 96, 108))
IRON = ((146, 142, 138), (74, 70, 68))
BONE = ((252, 244, 222), (206, 186, 144))
PARCHMENT_SCROLL = ((248, 236, 202), (196, 172, 122))
WOOD = ((158, 92, 54), (82, 42, 22))
CRIMSON = ((242, 84, 80), (144, 24, 30))
CINNABAR = ((226, 64, 56), (132, 25, 27))
SAPPHIRE = ((120, 202, 255), (38, 96, 212))
WARD_CYAN = ((180, 232, 250), (88, 152, 192))  # Centered around #7AB8D8
JADE = ((96, 224, 154), (24, 118, 76))
EMERALD = ((82, 222, 132), (24, 126, 70))
AMETHYST = ((224, 204, 255), (118, 76, 202))
VIOLET_DARK = ((146, 114, 198), (64, 44, 110))
AMBER = ((255, 224, 108), (196, 118, 24))
SAFFRON = ((248, 214, 96), (196, 140, 32))
TOXIC_GREEN = ((166, 236, 84), (62, 138, 40))
OBSIDIAN = ((58, 56, 66), (22, 20, 28))

# Precomputed coordinate grids at 256x256
_YY, _XX = np.mgrid[0:S, 0:S].astype(np.float32)
_NX = (_XX + 0.5 - HALF) / HALF  # -1..1
_NY = (_YY + 0.5 - HALF) / HALF  # -1..1


# ---------------------------------------------------------------------------
# Fast exact capped Euclidean Distance Transform & Layer Shading Engine
# ---------------------------------------------------------------------------
def edt_capped(binary_mask: np.ndarray, max_r: int = 24) -> np.ndarray:
    """Exact 2-pass Euclidean distance transform for distances <= max_r (pure numpy)."""
    h, w = binary_mask.shape
    big = float((max_r + 2) ** 2 * 4)
    g = np.where(binary_mask, 0.0, big).astype(np.float32)

    # Pass 1: vertical min of g[y + dy, x] + dy^2
    v = g.copy()
    for dy in range(1, max_r + 1):
        d2 = float(dy * dy)
        v[dy:, :] = np.minimum(v[dy:, :], g[:-dy, :] + d2)
        v[:-dy, :] = np.minimum(v[:-dy, :], g[dy:, :] + d2)

    # Pass 2: horizontal min of v[y, x + dx] + dx^2
    out = v.copy()
    for dx in range(1, max_r + 1):
        d2 = float(dx * dx)
        out[:, dx:] = np.minimum(out[:, dx:], v[:, :-dx] + d2)
        out[:, :-dx] = np.minimum(out[:, :-dx], v[:, dx:] + d2)

    return np.sqrt(np.minimum(out, float((max_r + 1) ** 2)))


def shift_arr(arr: np.ndarray, dx: int, dy: int) -> np.ndarray:
    """Zero-padded 2D shift."""
    out = np.zeros_like(arr)
    h, w = arr.shape[:2]
    src_y0 = max(0, -dy)
    src_y1 = min(h, h - dy)
    dst_y0 = max(0, dy)
    dst_y1 = min(h, h + dy)
    src_x0 = max(0, -dx)
    src_x1 = min(w, w - dx)
    dst_x0 = max(0, dx)
    dst_x1 = min(w, w + dx)
    if src_y1 > src_y0 and src_x1 > src_x0:
        out[dst_y0:dst_y1, dst_x0:dst_x1] = arr[src_y0:src_y1, src_x0:src_x1]
    return out


def blur_mask(mask: np.ndarray, radius: float) -> np.ndarray:
    """Gaussian blur on a [0,1] float32 mask."""
    if radius <= 0.0:
        return mask
    img = Image.fromarray(np.clip(mask * 255.0, 0, 255).astype(np.uint8), mode="L")
    img = img.filter(ImageFilter.GaussianBlur(radius=radius))
    return np.asarray(img, dtype=np.float32) / 255.0


def new_canvas() -> np.ndarray:
    """Float32 RGBA canvas in [0, 1] at S x S."""
    return np.zeros((S, S, 4), dtype=np.float32)


def alpha_over(dst: np.ndarray, src: np.ndarray) -> np.ndarray:
    """Straight-alpha Porter-Duff 'src over dst' in float32 [0, 1]."""
    sa = src[..., 3:4]
    da = dst[..., 3:4]
    out_a = sa + da * (1.0 - sa)
    safe_a = np.where(out_a > 1e-6, out_a, 1.0)
    out_rgb = (src[..., :3] * sa + dst[..., :3] * da * (1.0 - sa)) / safe_a
    out = np.empty_like(dst)
    out[..., :3] = np.where(out_a > 1e-6, out_rgb, 0.0)
    out[..., 3:4] = out_a
    return out


def new_mask() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    img = Image.new("L", (S, S), 0)
    return img, ImageDraw.Draw(img)


def mask_arr(img: Image.Image, aa_blur: float = 0.65) -> np.ndarray:
    """Convert PIL L mask to smooth antialiased float32 [0, 1] array."""
    if aa_blur > 0.0:
        img = img.filter(ImageFilter.GaussianBlur(radius=aa_blur))
    return np.asarray(img, dtype=np.float32) / 255.0


def paint_layer(
    canvas: np.ndarray,
    mask: np.ndarray,
    palette: tuple[tuple[int, int, int], tuple[int, int, int]],
    *,
    bevel: float = 0.42,
    rim: float = 0.36,
    shadow: float = 0.30,
    gloss: tuple[float, float, float, float] | None = None,
    grad_angle: float = 15.0,
    stroke_px: float = 0.0,
    stroke_color: tuple[int, int, int] = INK_OUTLINE,
    opacity: float = 1.0,
) -> np.ndarray:
    """Render a sculpted metallic/enamel vector layer onto canvas."""
    m = np.clip(mask, 0.0, 1.0)
    if float(m.max()) < 1e-4:
        return canvas

    # Optional crisp dark separator stroke under this layer (for overlapping parts)
    if stroke_px > 0.0:
        d = edt_capped(m > 0.45, max_r=int(math.ceil(stroke_px + 2)))
        sm = np.clip(stroke_px + 0.6 - d, 0.0, 1.0) * opacity
        stroke_layer = np.zeros((S, S, 4), dtype=np.float32)
        stroke_layer[..., 0] = stroke_color[0] / 255.0
        stroke_layer[..., 1] = stroke_color[1] / 255.0
        stroke_layer[..., 2] = stroke_color[2] / 255.0
        stroke_layer[..., 3] = sm
        canvas = alpha_over(canvas, stroke_layer)

    ys, xs = np.where(m > 0.1)
    y0, y1 = float(ys.min()), float(max(ys.max(), ys.min() + 1))
    x0, x1 = float(xs.min()), float(max(xs.max(), xs.min() + 1))

    # Directional gradient across layer bounding box
    rad = math.radians(grad_angle)
    gx = (_XX - x0) / (x1 - x0)
    gy = (_YY - y0) / (y1 - y0)
    t = np.clip(gy * math.cos(rad) + gx * math.sin(rad), 0.0, 1.0)[..., None]

    c_top = np.array(palette[0], dtype=np.float32) / 255.0
    c_bot = np.array(palette[1], dtype=np.float32) / 255.0
    rgb = c_top * (1.0 - t) + c_bot * t

    # Top-left specular rim highlight & bottom-right inner depth shade
    if rim > 0.0 or shadow > 0.0:
        soft = blur_mask(m, 2.2)
        hi = np.clip(soft - shift_arr(soft, 5, 5), 0.0, 1.0)[..., None]
        lo = np.clip(soft - shift_arr(soft, -5, -5), 0.0, 1.0)[..., None]
        if rim > 0.0:
            rgb = rgb * (1.0 - hi * rim) + np.array([1.0, 0.985, 0.94], dtype=np.float32) * (hi * rim)
        if shadow > 0.0:
            rgb = rgb * (1.0 - lo * shadow)

    # Smooth interior dome bevel (slight lift in center, richer color near rim)
    if bevel > 0.0:
        inner_d = edt_capped(m <= 0.45, max_r=18)
        dome = np.clip(inner_d / 14.0, 0.0, 1.0)[..., None]
        rgb = rgb * (1.0 - bevel * 0.18 + bevel * 0.24 * dome)

    # Optional radial specular gloss spot (cx, cy, radius, strength)
    if gloss is not None:
        gcx, gcy, gr, gstr = gloss
        gd = np.sqrt((_XX - gcx) ** 2 + (_YY - gcy) ** 2)
        gs = np.exp(-0.5 * (gd / max(gr, 1.0)) ** 2)[..., None] * gstr
        rgb = rgb * (1.0 - gs) + np.array([1.0, 0.99, 0.96], dtype=np.float32) * gs

    layer = np.zeros((S, S, 4), dtype=np.float32)
    layer[..., :3] = np.clip(rgb, 0.0, 1.0)
    layer[..., 3] = m * opacity
    return alpha_over(canvas, layer)


def paint_flat(
    canvas: np.ndarray,
    mask: np.ndarray,
    color: tuple[int, int, int],
    opacity: float = 1.0,
) -> np.ndarray:
    """Flat antialiased solid layer."""
    m = np.clip(mask, 0.0, 1.0) * opacity
    layer = np.zeros((S, S, 4), dtype=np.float32)
    layer[..., 0] = color[0] / 255.0
    layer[..., 1] = color[1] / 255.0
    layer[..., 2] = color[2] / 255.0
    layer[..., 3] = m
    return alpha_over(canvas, layer)


def add_master_outline(
    canvas: np.ndarray,
    outline_px: float = 10.5,
    color: tuple[int, int, int] = INK_OUTLINE,
) -> np.ndarray:
    """Wrap foreground silhouette in a smooth antialiased dark #1A100B ink outline."""
    fg_a = canvas[..., 3]
    d = edt_capped(fg_a > 0.35, max_r=int(math.ceil(outline_px + 3)))
    out_m = np.clip(outline_px + 0.6 - d, 0.0, 1.0)
    bg = np.zeros((S, S, 4), dtype=np.float32)
    bg[..., 0] = color[0] / 255.0
    bg[..., 1] = color[1] / 255.0
    bg[..., 2] = color[2] / 255.0
    bg[..., 3] = out_m
    return alpha_over(bg, canvas)


def finalize_64(canvas: np.ndarray) -> Image.Image:
    """Downsample 256x256 float RGBA canvas via LANCZOS to 64x64 RGBA with clean 2px 0-alpha edge."""
    # Premultiply RGB by alpha before LANCZOS to prevent dark/colored fringe bleeding at edges!
    a = np.clip(canvas[..., 3:4], 0.0, 1.0)
    pm = np.empty_like(canvas)
    pm[..., :3] = np.clip(canvas[..., :3], 0.0, 1.0) * a
    pm[..., 3:4] = a

    pm_u8 = np.clip(np.round(pm * 255.0), 0, 255).astype(np.uint8)
    img_pm = Image.fromarray(pm_u8, mode="RGBA")
    down_pm = img_pm.resize((OUT_SZ, OUT_SZ), resample=Image.Resampling.LANCZOS)

    arr = np.asarray(down_pm, dtype=np.float32) / 255.0
    da = arr[..., 3:4]
    # Un-premultiply cleanly
    rgb = np.where(da > 1e-4, arr[..., :3] / np.maximum(da, 1e-4), 0.0)
    out = np.zeros((OUT_SZ, OUT_SZ, 4), dtype=np.float32)
    out[..., :3] = np.clip(rgb, 0.0, 1.0)
    out[..., 3:4] = np.clip(da, 0.0, 1.0)

    # Zero out any Lanczos ringing in the outer 2px border so border_alpha == 0 strictly
    out[:2, :, :] = 0.0
    out[-2:, :, :] = 0.0
    out[:, :2, :] = 0.0
    out[:, -2:, :] = 0.0

    # Zero RGB wherever alpha rounds to 0 for clean straight-alpha PNGs
    u8 = np.clip(np.round(out * 255.0), 0, 255).astype(np.uint8)
    zero_a = u8[..., 3] == 0
    u8[zero_a] = 0
    return Image.fromarray(u8, mode="RGBA")


# ---------------------------------------------------------------------------
# Vector drawing primitives (256x256 space)
# ---------------------------------------------------------------------------
def draw_thick_polyline(
    draw: ImageDraw.ImageDraw,
    pts: Sequence[tuple[float, float]],
    width: float,
    fill: int = 255,
    caps: bool = True,
) -> None:
    """Smooth polyline with circular joints & optional rounded end caps."""
    r = width * 0.5
    if len(pts) < 2:
        if len(pts) == 1:
            x, y = pts[0]
            draw.ellipse((x - r, y - r, x + r, y + r), fill=fill)
        return
    for i in range(len(pts) - 1):
        draw.line([pts[i], pts[i + 1]], fill=fill, width=int(round(width)))
    for i, (x, y) in enumerate(pts):
        if caps or (0 < i < len(pts) - 1):
            draw.ellipse((x - r, y - r, x + r, y + r), fill=fill)


def cubic_bezier(
    p0: tuple[float, float],
    p1: tuple[float, float],
    p2: tuple[float, float],
    p3: tuple[float, float],
    steps: int = 28,
) -> list[tuple[float, float]]:
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


def quad_bezier(
    p0: tuple[float, float],
    p1: tuple[float, float],
    p2: tuple[float, float],
    steps: int = 22,
) -> list[tuple[float, float]]:
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = mt * mt * p0[0] + 2 * mt * t * p1[0] + t * t * p2[0]
        y = mt * mt * p0[1] + 2 * mt * t * p1[1] + t * t * p2[1]
        pts.append((x, y))
    return pts


def draw_tapered_stroke(
    draw: ImageDraw.ImageDraw,
    pts: Sequence[tuple[float, float]],
    r_start: float,
    r_end: float,
    fill: int = 255,
) -> None:
    """Draw a smooth calligraphic tapered ribbon along sampled curve points."""
    n = len(pts)
    if n < 2:
        return
    for i in range(n):
        t = i / (n - 1)
        r = r_start * (1.0 - t) + r_end * t
        x, y = pts[i]
        draw.ellipse((x - r, y - r, x + r, y + r), fill=fill)
        if i + 1 < n:
            x2, y2 = pts[i + 1]
            r2 = r_start * (1.0 - (i + 1) / (n - 1)) + r_end * ((i + 1) / (n - 1))
            dx, dy = x2 - x, y2 - y
            dist = math.hypot(dx, dy)
            if dist > 0.5:
                nx, ny = -dy / dist, dx / dist
                poly = [
                    (x + nx * r, y + ny * r),
                    (x2 + nx * r2, y2 + ny * r2),
                    (x2 - nx * r2, y2 - ny * r2),
                    (x - nx * r, y - ny * r),
                ]
                draw.polygon(poly, fill=fill)


def star_poly(
    cx: float,
    cy: float,
    n_points: int,
    r_outer: float,
    r_inner: float,
    angle_deg: float = -90.0,
) -> list[tuple[float, float]]:
    pts = []
    for i in range(n_points * 2):
        ang = math.radians(angle_deg + i * 180.0 / n_points)
        r = r_outer if i % 2 == 0 else r_inner
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    return pts


def regular_poly(
    cx: float,
    cy: float,
    sides: int,
    r: float,
    angle_deg: float = -90.0,
) -> list[tuple[float, float]]:
    return [
        (
            cx + math.cos(math.radians(angle_deg + i * 360.0 / sides)) * r,
            cy + math.sin(math.radians(angle_deg + i * 360.0 / sides)) * r,
        )
        for i in range(sides)
    ]


def rot_pts(
    pts: Sequence[tuple[float, float]],
    angle_deg: float,
    cx: float = HALF,
    cy: float = HALF,
) -> list[tuple[float, float]]:
    rad = math.radians(angle_deg)
    ca, sa = math.cos(rad), math.sin(rad)
    return [
        (cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca)
        for x, y in pts
    ]


def chamfer_rect_poly(x0: float, y0: float, x1: float, y1: float, c: float) -> list[tuple[float, float]]:
    return [
        (x0 + c, y0), (x1 - c, y0),
        (x1, y0 + c), (x1, y1 - c),
        (x1 - c, y1), (x0 + c, y1),
        (x0, y1 - c), (x0, y0 + c),
    ]


# ---------------------------------------------------------------------------
# PART 1: Canonical Element Emblems & Damage-Type Badges (Art Bible §7.5)
# ---------------------------------------------------------------------------
def elem_shape_mask(shape: str) -> np.ndarray:
    """High-craft 256x256 silhouette mask for every element, variant root, and damage type."""
    img, d = new_mask()
    cx, cy = HALF, HALF

    if shape == "kim":  # Forged trapezoidal metal ingot (silver-white)
        # Main ingot body with subtle top bevel notch
        poly = [(80, 92), (176, 92), (198, 166), (58, 166)]
        d.polygon(poly, fill=255)
        # Subtle top chamfered crown
        d.polygon([(94, 78), (162, 78), (176, 92), (80, 92)], fill=255)
        # Crisp dark engraved bevel groove across upper face for forged depth
        d.line([(88, 108), (168, 108)], fill=0, width=7)
        d.polygon([(78, 154), (178, 154), (186, 166), (70, 166)], fill=255)

    elif shape == "moc":  # Pointed upright botanical leaf with stem & vein
        left = cubic_bezier((128, 54), (72, 86), (62, 148), (128, 178), 32)
        right = cubic_bezier((128, 178), (194, 148), (184, 86), (128, 54), 32)
        d.polygon(left + right, fill=255)
        # Curved stem
        stem = quad_bezier((128, 170), (126, 192), (114, 206), 16)
        draw_thick_polyline(d, stem, 12, fill=255)
        # Clean central midrib & two subtle diagonal veins (carved negative space)
        d.line([(128, 166), (128, 94)], fill=0, width=8)
        d.line([(128, 144), (104, 122)], fill=0, width=6)
        d.line([(128, 128), (152, 108)], fill=0, width=6)

    elif shape == "thuy":  # Sculpted teardrop water droplet
        left = cubic_bezier((128, 52), (112, 92), (72, 128), (74, 158), 28)
        bot = cubic_bezier((74, 158), (76, 204), (180, 204), (182, 158), 28)
        right = cubic_bezier((182, 158), (184, 128), (144, 92), (128, 52), 28)
        d.polygon(left + bot + right, fill=255)
        # Subtle inner specular crescent carve on lower-left so it reads like liquid
        cres = quad_bezier((98, 148), (94, 172), (116, 180), 16)
        draw_tapered_stroke(d, cres, 5.5, 2.5, fill=0)

    elif shape == "hoa":  # Dynamic twin-lick leaping flame
        # Outer main flame silhouette
        p_l = cubic_bezier((124, 48), (110, 92), (62, 114), (72, 164), 28)
        p_b = cubic_bezier((72, 164), (80, 208), (176, 208), (184, 160), 28)
        p_r1 = cubic_bezier((184, 160), (192, 122), (168, 96), (162, 82), 20)
        p_r2 = cubic_bezier((162, 82), (156, 102), (148, 108), (144, 102), 14)
        p_r3 = cubic_bezier((144, 102), (148, 76), (138, 60), (124, 48), 20)
        d.polygon(p_l + p_b + p_r1 + p_r2 + p_r3, fill=255)
        # Clean inner hollow teardrop ember cavity
        il = cubic_bezier((128, 126), (112, 148), (104, 164), (108, 178), 16)
        ib = cubic_bezier((108, 178), (114, 194), (142, 194), (148, 178), 16)
        ir = cubic_bezier((148, 178), (152, 164), (144, 148), (128, 126), 16)
        d.polygon(il + ib + ir, fill=0)

    elif shape == "tho":  # 3-peak stepped mountain ridge
        # Left peak
        d.polygon([(52, 184), (86, 114), (122, 184)], fill=255)
        # Right peak
        d.polygon([(134, 184), (170, 122), (204, 184)], fill=255)
        # Central tall peak (with crisp negative ridge separator)
        d.polygon([(78, 184), (128, 70), (178, 184)], fill=255)
        # Subtle shadow crease on right flank of central peak for sculptural readability
        d.polygon([(128, 88), (140, 124), (128, 116), (118, 134)], fill=0)
        # Solid earthen terrace bar at base
        d.rounded_rectangle((50, 176, 206, 190), radius=5, fill=255)

    elif shape == "bang":  # Crisp 6-point frost crystal
        for i in range(6):
            ang = math.radians(-90 + i * 60)
            ca, sa = math.cos(ang), math.sin(ang)
            ex, ey = cx + ca * 74, cy + sa * 74
            draw_thick_polyline(d, [(cx, cy), (ex, ey)], 13, fill=255)
            # Crisp V-barbs on each arm
            bx, by = cx + ca * 44, cy + sa * 44
            for side in (-1, 1):
                bang = ang + side * math.radians(52)
                tx = bx + math.cos(bang) * 24
                ty = by + math.sin(bang) * 24
                draw_thick_polyline(d, [(bx, by), (tx, ty)], 9.5, fill=255)
        # Hexagonal crystal core
        d.polygon(regular_poly(cx, cy, 6, 24, -90), fill=255)
        d.polygon(regular_poly(cx, cy, 6, 10, -90), fill=0)

    elif shape == "loi":  # Sharp zig-zag lightning bolt
        bolt = [
            (142, 50), (174, 50), (132, 114), (176, 114),
            (98, 208), (118, 136), (78, 136),
        ]
        d.polygon(bolt, fill=255)

    elif shape == "phong":  # 3 flowing curled wind streams (bolded for 18px clarity)
        # Top curl
        s1 = cubic_bezier((54, 92), (104, 88), (144, 92), (168, 86), 24)
        c1 = cubic_bezier((168, 86), (190, 78), (186, 54), (162, 60), 18)
        draw_tapered_stroke(d, s1, 7.0, 11.5, fill=255)
        draw_tapered_stroke(d, c1, 11.5, 6.5, fill=255)
        # Middle long stream
        s2 = cubic_bezier((48, 132), (106, 126), (156, 136), (194, 126), 26)
        c2 = cubic_bezier((194, 126), (212, 118), (208, 98), (188, 104), 16)
        draw_tapered_stroke(d, s2, 7.5, 12.0, fill=255)
        draw_tapered_stroke(d, c2, 12.0, 7.0, fill=255)
        # Bottom downward curl
        s3 = cubic_bezier((62, 170), (110, 166), (144, 170), (166, 176), 22)
        c3 = cubic_bezier((166, 176), (184, 184), (178, 202), (154, 198), 16)
        draw_tapered_stroke(d, s3, 7.0, 11.0, fill=255)
        draw_tapered_stroke(d, c3, 11.0, 6.5, fill=255)

    elif shape == "quang":  # Radiant sun disc + 4 long cardinal + 4 shorter diagonal rays
        d.ellipse((cx - 34, cy - 34, cx + 34, cy + 34), fill=255)
        for i in range(8):
            ang = math.radians(-90 + i * 45)
            r0 = 43.0
            r1 = 78.0 if i % 2 == 0 else 64.0
            hw = 11.0 if i % 2 == 0 else 8.0
            ca, sa = math.cos(ang), math.sin(ang)
            nx, ny = -sa, ca
            poly = [
                (cx + ca * r0 + nx * hw, cy + sa * r0 + ny * hw),
                (cx + ca * r1, cy + sa * r1),
                (cx + ca * r0 - nx * hw, cy + sa * r0 - ny * hw),
            ]
            d.polygon(poly, fill=255)

    elif shape == "am":  # Crisp crescent moon + small companion night star
        d.ellipse((58, 60, 190, 192), fill=255)
        d.ellipse((92, 52, 206, 166), fill=0)
        # Small 4-point star nested in crescent hollow for iconic readability
        d.polygon(star_poly(160, 102, 4, 22, 7.5, -90), fill=255)

    elif shape == "hon_don":  # Crisp twin-arm vortex spiral
        for arm in (0.0, math.pi):
            pts = []
            for k in range(42):
                t = k / 41.0
                ang = arm + t * 2.55 * math.pi
                r = 12.0 + t * 62.0
                pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
            draw_tapered_stroke(d, pts, 9.5, 4.5, fill=255)
        d.ellipse((cx - 17, cy - 17, cx + 17, cy + 17), fill=255)

    elif shape == "huyet":  # Blood variant: bold crimson drop + twin flanking micro-drops
        left = cubic_bezier((124, 54), (108, 92), (72, 126), (76, 158), 26)
        bot = cubic_bezier((76, 158), (80, 200), (168, 200), (172, 158), 26)
        right = cubic_bezier((172, 158), (176, 126), (140, 92), (124, 54), 26)
        d.polygon(left + bot + right, fill=255)
        # Flanking droplet top-right (gives distinct silhouette from Water!)
        d.polygon([(176, 68), (164, 94), (188, 94)], fill=255)
        d.ellipse((164, 84, 188, 108), fill=255)
        # Small secondary droplet lower-right
        d.ellipse((180, 122, 196, 138), fill=255)
        # Inner dark pulse crescent
        cres = quad_bezier((100, 150), (98, 172), (118, 178), 14)
        draw_tapered_stroke(d, cres, 5.0, 2.5, fill=0)

    elif shape == "hu_khong":  # Void variant: fractured ring + central void diamond + rift shards
        # Outer ring broken into 3 clean arcs
        for a0, a1 in ((-155, -35), (-5, 110), (135, 225)):
            pts = []
            for k in range(24):
                ang = math.radians(a0 + (a1 - a0) * (k / 23.0))
                pts.append((cx + math.cos(ang) * 60, cy + math.sin(ang) * 60))
            draw_thick_polyline(d, pts, 17, fill=255, caps=False)
        # Rift fracture diamond eye in center
        d.polygon([(128, 96), (154, 128), (128, 160), (102, 128)], fill=255)
        d.polygon([(128, 111), (140, 128), (128, 145), (116, 128)], fill=0)
        # Floating shard pips at gaps
        d.polygon(regular_poly(172, 78, 4, 10, 0), fill=255)
        d.polygon(regular_poly(78, 176, 4, 9, 0), fill=255)

    elif shape == "dmg_physical":  # Diagonal steel blade slash + impact sparks
        # Heavy diagonal blade from bottom-left to top-right
        blade = rot_pts([(128, 52), (146, 78), (142, 152), (114, 152), (110, 78)], 42)
        d.polygon(blade, fill=255)
        # Crossguard & grip
        guard = rot_pts([(96, 150), (160, 150), (156, 164), (100, 164)], 42)
        grip = rot_pts([(120, 164), (136, 164), (136, 198), (120, 198)], 42)
        d.polygon(guard, fill=255)
        d.polygon(grip, fill=255)
        # Two crisp impact slash ticks near top-left & bottom-right
        d.polygon([(62, 82), (96, 74), (74, 104)], fill=255)
        d.polygon([(188, 164), (162, 186), (194, 184)], fill=255)

    elif shape == "dmg_force":  # Concentric shockwave rings + dense kinetic core
        # Central kinetic core
        d.ellipse((cx - 24, cy - 24, cx + 24, cy + 24), fill=255)
        # Middle shockwave ring
        d.ellipse((cx - 50, cy - 50, cx + 50, cy + 50), outline=255, width=12)
        # Outer fragmented shockwave arcs (4 quadrants for energetic read)
        for q in range(4):
            a0 = -30 + q * 90
            a1 = 30 + q * 90
            pts = [
                (cx + math.cos(math.radians(a0 + (a1 - a0) * k / 14)) * 72,
                 cy + math.sin(math.radians(a0 + (a1 - a0) * k / 14)) * 72)
                for k in range(15)
            ]
            draw_thick_polyline(d, pts, 11, fill=255)

    elif shape == "dmg_soul":  # Ethereal S-curving spirit wisp + luminous spectral halo ring (distinct from water drop!)
        # Outer broken ethereal soul halo arcs flanking the wisp
        for a0, a1 in ((-155, -75), (25, 105)):
            pts = [
                (cx + math.cos(math.radians(a0 + (a1 - a0) * k / 18)) * 70,
                 cy + math.sin(math.radians(a0 + (a1 - a0) * k / 18)) * 70)
                for k in range(19)
            ]
            draw_tapered_stroke(d, pts, 4.5, 9.5, fill=255)
        # Graceful S-curving spirit wisp tail rising from bottom-left into luminous soul orb + crown spire
        tail = cubic_bezier((84, 200), (164, 192), (82, 134), (128, 114), 26)
        draw_tapered_stroke(d, tail, 4.5, 17.0, fill=255)
        # Central luminous spirit orb + twin upward spectral ears/flame tips
        d.ellipse((94, 82, 162, 150), fill=255)
        d.polygon([(128, 48), (154, 96), (102, 96)], fill=255)
        # Crisp hollow mystic eye inside the spirit core
        d.polygon([(128, 96), (144, 116), (128, 136), (112, 116)], fill=0)
        d.ellipse((122, 110, 134, 122), fill=255)

    else:
        raise ValueError(f"Unknown element/damage shape: {shape}")

    return mask_arr(img, aa_blur=0.65)


def render_obsidian_enamel_badge(
    shape_id: str,
    hue: tuple[int, int, int],
    *,
    chamfered: bool = False,
    is_kim: bool = False,
) -> Image.Image:
    """Render a 64x64 Art Bible §7.5 obsidian-enamel element or damage-type badge."""
    canvas = new_canvas()

    # 1. Outer tile silhouette (keeps 16px clear margin at 256 -> >=4px at 64 -> border alpha == 0)
    m_outer_img, d_out = new_mask()
    m_inner_img, d_in = new_mask()
    m_field_img, d_fld = new_mask()

    if chamfered:
        # Chamfered octagonal badge for Damage-Type badges
        d_out.polygon(chamfer_rect_poly(16, 16, 240, 240, 52), fill=255)
        d_in.polygon(chamfer_rect_poly(26, 26, 230, 230, 46), fill=255)
        d_fld.polygon(chamfer_rect_poly(34, 34, 222, 222, 41), fill=255)
    else:
        # Rounded square obsidian enamel tile for Element emblems
        d_out.rounded_rectangle((16, 16, 240, 240), radius=42, fill=255)
        d_in.rounded_rectangle((26, 26, 230, 230), radius=34, fill=255)
        d_fld.rounded_rectangle((34, 34, 222, 222), radius=28, fill=255)

    m_outer = mask_arr(m_outer_img, 0.7)
    m_inner = mask_arr(m_inner_img, 0.7)
    m_field = mask_arr(m_field_img, 0.7)

    # Outer dark ink edge + #1E2227 beveled slate frame
    canvas = paint_layer(
        canvas, m_outer,
        ((54, 60, 68), (18, 20, 24)),
        bevel=0.25, rim=0.42, shadow=0.40,
    )

    # Colored inner rim glow framing the obsidian interior
    hue_arr = np.array(hue, dtype=np.float32)
    rim_top = tuple(int(np.clip(c * 1.05, 0, 255)) for c in hue_arr)
    rim_bot = tuple(int(np.clip(c * 0.68, 0, 255)) for c in hue_arr)
    rim_ring = np.clip(m_inner - m_field, 0.0, 1.0)
    canvas = paint_layer(
        canvas, rim_ring, (rim_top, rim_bot),
        bevel=0.1, rim=0.25, shadow=0.2, opacity=0.92,
    )

    # Strictly #0B0D10 obsidian interior field
    canvas = paint_flat(canvas, m_field, ELEMENT_CHIP_BG, opacity=1.0)

    # 2. Silhouette mask + exact radial element glow strictly clipped to obsidian field
    sil = elem_shape_mask(shape_id)
    dist = edt_capped(sil > 0.45, max_r=36)

    # Tight vivid hue rim + soft ambient aura inside #0B0D10
    tight_glow = np.exp(-0.5 * (dist / 6.5) ** 2) * 0.90
    wide_glow = np.exp(-0.5 * (dist / 22.0) ** 2) * 0.42
    glow_alpha = np.clip(np.maximum(tight_glow, wide_glow), 0.0, 1.0) * m_field

    glow_layer = np.zeros((S, S, 4), dtype=np.float32)
    glow_layer[..., 0] = hue[0] / 255.0
    glow_layer[..., 1] = hue[1] / 255.0
    glow_layer[..., 2] = hue[2] / 255.0
    glow_layer[..., 3] = glow_alpha
    canvas = alpha_over(canvas, glow_layer)

    # 3. Luminous #F4F1E8 foreground core with subtle cloisonné relief
    if is_kim:
        # Kim (Metal): strictly pure silver-white metallic facet gradient, zero gold
        core_pal = ((255, 255, 255), (214, 222, 232))
    else:
        # Subtle warm ivory-to-ELEMENT_CORE_WHITE gradient with 10% bottom tint toward hue
        bot_c = tuple(int(ELEMENT_CORE_WHITE[i] * 0.86 + hue[i] * 0.14) for i in range(3))
        core_pal = ((252, 250, 244), bot_c)

    canvas = paint_layer(
        canvas, sil, core_pal,
        bevel=0.32, rim=0.35, shadow=0.20,
    )

    # Subtle top-left glass enamel sheen across upper curve of tile
    sheen_m = np.clip((1.0 - (_YY - 28.0) / 86.0), 0.0, 1.0) * m_field * 0.09
    canvas = paint_flat(canvas, sheen_m, (255, 255, 255), opacity=1.0)

    return finalize_64(canvas)


# ---------------------------------------------------------------------------
# PART 2: 45 (+2 CB) Core Combat, Cultivation & RPG Stat Inline Symbols
# ---------------------------------------------------------------------------
def build_sym_hp() -> Image.Image:
    """Crimson vital heart / blood essence."""
    c = new_canvas()
    img, d = new_mask()
    left = cubic_bezier((128, 214), (44, 162), (24, 96), (62, 60), 32)
    top_l = cubic_bezier((62, 60), (90, 36), (122, 54), (128, 78), 24)
    top_r = cubic_bezier((128, 78), (134, 54), (166, 36), (194, 60), 24)
    right = cubic_bezier((194, 60), (232, 96), (212, 162), (128, 214), 32)
    d.polygon(left + top_l + top_r + right, fill=255)
    c = paint_layer(c, mask_arr(img), ((248, 86, 82), (146, 20, 28)),
                    bevel=0.65, rim=0.42, shadow=0.36, gloss=(90, 92, 28, 0.55))
    # Crisp glossy crescent highlight on left lobe
    hi_img, hd = new_mask()
    arc = quad_bezier((64, 96), (70, 72), (96, 68), 16)
    draw_tapered_stroke(hd, arc, 7.5, 4.5, fill=255)
    c = paint_flat(c, mask_arr(hi_img, 1.0), (255, 224, 218), opacity=0.72)
    return finalize_64(add_master_outline(c, 11.0))


def build_sym_qi() -> Image.Image:
    """Luminous sapphire qi-orb with inner radiant vortex swirl."""
    c = new_canvas()
    # Outer brass clasp ring hints? Keep pure bold sapphire qi orb for max 18px clarity!
    img, d = new_mask()
    d.ellipse((34, 34, 222, 222), fill=255)
    c = paint_layer(c, mask_arr(img), ((136, 214, 255), (34, 82, 204)),
                    bevel=0.75, rim=0.45, shadow=0.42, gloss=(96, 86, 36, 0.65))
    # Inner glowing qi swirl ribbon
    sw_img, sd = new_mask()
    for arm in (0.0, math.pi):
        pts = []
        for k in range(28):
            t = k / 27.0
            ang = arm + t * 1.55 * math.pi - 0.5
            r = 12.0 + t * 56.0
            pts.append((HALF + math.cos(ang) * r, HALF + math.sin(ang) * r))
        draw_tapered_stroke(sd, pts, 11.0, 3.0, fill=255)
    sd.ellipse((108, 108, 148, 148), fill=255)
    c = paint_layer(c, mask_arr(sw_img, 1.1), ((244, 252, 255), (156, 226, 255)),
                    bevel=0.2, rim=0.2, shadow=0.0, opacity=0.92)
    return finalize_64(add_master_outline(c, 11.0))


def build_sym_than_thuc() -> Image.Image:
    """Luminous amethyst third-eye with radiant crown rays."""
    c = new_canvas()
    # Upper 3 radiant spiritual sense rays
    r_img, rd = new_mask()
    for ang_deg, r1 in ((-130, 96), (-90, 104), (-50, 96)):
        ang = math.radians(ang_deg)
        ca, sa = math.cos(ang), math.sin(ang)
        nx, ny = -sa, ca
        base_r = 56.0
        poly = [
            (HALF + ca * base_r + nx * 10, 138 + sa * base_r + ny * 10),
            (HALF + ca * r1, 138 + sa * r1),
            (HALF + ca * base_r - nx * 10, 138 + sa * base_r - ny * 10),
        ]
        rd.polygon(poly, fill=255)
    c = paint_layer(c, mask_arr(r_img), ((248, 232, 255), (172, 138, 240)),
                    bevel=0.3, rim=0.35, shadow=0.2)
    # Almond eye outer rim (luminous lavender-brass)
    e_img, ed = new_mask()
    top = cubic_bezier((28, 144), (78, 84), (178, 84), (228, 144), 28)
    bot = cubic_bezier((228, 144), (178, 204), (78, 204), (28, 144), 28)
    ed.polygon(top + bot, fill=255)
    c = paint_layer(c, mask_arr(e_img), ((246, 242, 255), (192, 180, 238)),
                    bevel=0.4, rim=0.35, shadow=0.25, stroke_px=5.0)
    # Amethyst iris
    i_img, idr = new_mask()
    idr.ellipse((90, 106, 166, 182), fill=255)
    c = paint_layer(c, mask_arr(i_img), ((188, 152, 255), (92, 50, 178)),
                    bevel=0.5, rim=0.3, shadow=0.3, stroke_px=4.0)
    # Deep pupil + bright starlight glint
    p_img, pd = new_mask()
    pd.ellipse((112, 128, 144, 160), fill=255)
    c = paint_flat(c, mask_arr(p_img), (32, 18, 56))
    g_img, gd = new_mask()
    gd.ellipse((106, 120, 124, 138), fill=255)
    c = paint_flat(c, mask_arr(g_img), (255, 255, 255))
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_atk() -> Image.Image:
    """Gleaming bold diagonal steel broadsword with antique brass crossguard."""
    c = new_canvas()
    # Broader blade (upper-right pointing, 45 deg) for bold 18px presence
    b_top = rot_pts([(128, 20), (152, 54), (148, 162), (128, 162)], 45)
    b_bot = rot_pts([(128, 20), (104, 54), (108, 162), (128, 162)], 45)
    m1, d1 = new_mask()
    d1.polygon(b_top, fill=255)
    m2, d2 = new_mask()
    d2.polygon(b_bot, fill=255)
    c = paint_layer(c, mask_arr(m2), ((252, 254, 255), (194, 204, 218)), bevel=0.25, rim=0.45, shadow=0.15)
    c = paint_layer(c, mask_arr(m1), ((198, 206, 218), (112, 122, 138)), bevel=0.25, rim=0.15, shadow=0.35)
    # Grip
    g_img, gd = new_mask()
    gd.polygon(rot_pts([(116, 172), (140, 172), (138, 216), (118, 216)], 45), fill=255)
    c = paint_layer(c, mask_arr(g_img), CRIMSON, bevel=0.3, rim=0.3, shadow=0.3, stroke_px=4.0)
    # Bold crossguard
    cg_img, cgd = new_mask()
    cgd.polygon(rot_pts([(74, 154), (182, 154), (172, 178), (84, 178)], 45), fill=255)
    c = paint_layer(c, mask_arr(cg_img), BRASS_BRIGHT, bevel=0.45, rim=0.45, shadow=0.35, stroke_px=5.0)
    # Pommel
    p_img, pd = new_mask()
    px, py = rot_pts([(128, 222)], 45)[0]
    pd.ellipse((px - 18, py - 18, px + 18, py + 18), fill=255)
    c = paint_layer(c, mask_arr(p_img), BRASS_BRIGHT, bevel=0.5, rim=0.45, shadow=0.35, stroke_px=4.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_def() -> Image.Image:
    """Iron & antique brass heater shield with vertical ridge and brass boss."""
    c = new_canvas()
    # Outer brass shield silhouette
    outer = [(128, 30), (210, 56), (206, 136), (178, 188), (128, 224), (78, 188), (50, 136), (46, 56)]
    o_img, od = new_mask()
    od.polygon(outer, fill=255)
    c = paint_layer(c, mask_arr(o_img), BRASS_BRIGHT, bevel=0.5, rim=0.45, shadow=0.38)
    # Inner steel field (left lighter facet, right darker facet)
    in_l = [(128, 48), (64, 68), (68, 132), (90, 176), (128, 204)]
    in_r = [(128, 48), (192, 68), (188, 132), (166, 176), (128, 204)]
    fl_img, fld = new_mask()
    fld.polygon(in_l, fill=255)
    fr_img, frd = new_mask()
    frd.polygon(in_r, fill=255)
    c = paint_layer(c, mask_arr(fl_img), ((204, 214, 228), (130, 142, 160)), bevel=0.3, rim=0.3, shadow=0.2, stroke_px=3.5)
    c = paint_layer(c, mask_arr(fr_img), ((148, 158, 174), (82, 92, 108)), bevel=0.3, rim=0.1, shadow=0.35)
    # Central brass boss diamond
    b_img, bd = new_mask()
    bd.polygon([(128, 92), (154, 122), (128, 152), (102, 122)], fill=255)
    c = paint_layer(c, mask_arr(b_img), BRASS_BRIGHT, bevel=0.5, rim=0.45, shadow=0.35, stroke_px=4.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_speed() -> Image.Image:
    """Winged swift-arrow pointing upper-right."""
    c = new_canvas()
    # Two aerodynamic swept silver-teal feathers/wings behind shaft
    w_img, wd = new_mask()
    wd.polygon([(38, 138), (132, 96), (112, 130), (46, 162)], fill=255)
    wd.polygon([(56, 176), (144, 134), (126, 164), (72, 198)], fill=255)
    wd.polygon([(88, 204), (152, 168), (140, 192), (104, 214)], fill=255)
    c = paint_layer(c, mask_arr(w_img), ((184, 246, 232), (70, 176, 164)), bevel=0.35, rim=0.4, shadow=0.25)
    # Bold gilded swift arrow diagonal NE
    a_img, ad = new_mask()
    draw_thick_polyline(ad, [(48, 206), (186, 68)], 22, fill=255)
    ad.polygon([(218, 38), (198, 114), (174, 82), (142, 58)], fill=255)
    c = paint_layer(c, mask_arr(a_img), BRASS_BRIGHT, bevel=0.45, rim=0.45, shadow=0.3, stroke_px=5.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_crit() -> Image.Image:
    """Explosive 8-point lethal starburst strike."""
    c = new_canvas()
    # Outer fiery crimson-orange 8-point star (asymmetric tall spikes)
    pts = []
    radii = [96, 36, 74, 34, 96, 36, 74, 34, 96, 36, 74, 34, 96, 36, 74, 34]
    for i, r in enumerate(radii):
        ang = math.radians(-90 + i * 22.5)
        pts.append((HALF + math.cos(ang) * r, HALF + math.sin(ang) * r))
    o_img, od = new_mask()
    od.polygon(pts, fill=255)
    c = paint_layer(c, mask_arr(o_img), ((255, 140, 48), (204, 38, 34)), bevel=0.35, rim=0.35, shadow=0.3)
    # Inner golden 4-point star
    in_img, ind = new_mask()
    ind.polygon(star_poly(HALF, HALF, 4, 62, 22, -90), fill=255)
    c = paint_layer(c, mask_arr(in_img), ((255, 246, 152), (246, 172, 34)), bevel=0.3, rim=0.4, shadow=0.15)
    # White-hot diamond center
    core_img, cd = new_mask()
    cd.polygon(regular_poly(HALF, HALF, 4, 22, -90), fill=255)
    c = paint_flat(c, mask_arr(core_img), (255, 254, 242))
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_penetration() -> Image.Image:
    """Piercing steel-and-crimson spearhead shattering cleanly through a curved armor plate."""
    c = new_canvas()
    # Thick curved steel shield-plate split cleanly in two
    p_img, pd = new_mask()
    pd.polygon([(104, 34), (144, 42), (148, 104), (112, 98)], fill=255)
    pd.polygon([(112, 158), (148, 152), (144, 214), (104, 222)], fill=255)
    c = paint_layer(c, mask_arr(p_img), ((188, 198, 212), (96, 106, 122)), bevel=0.45, rim=0.45, shadow=0.35)
    # Bright fiery shatter shards bursting outward on right side
    sh_img, shd = new_mask()
    shd.polygon([(152, 74), (196, 48), (178, 94)], fill=255)
    shd.polygon([(152, 182), (196, 208), (178, 162)], fill=255)
    c = paint_layer(c, mask_arr(sh_img), ((255, 226, 98), (228, 106, 28)), bevel=0.25, rim=0.35, shadow=0.15)
    # Bold piercing lance arrow blasting straight left -> right through the gap
    a_img, ad = new_mask()
    ad.rectangle((32, 112, 162, 144), fill=255)
    ad.polygon([(226, 128), (144, 80), (162, 128), (144, 176)], fill=255)
    c = paint_layer(c, mask_arr(a_img), ((252, 248, 236), (186, 196, 210)),
                    bevel=0.4, rim=0.48, shadow=0.3, stroke_px=5.5)
    # Crimson energy stripe on spearhead core
    st_img, std = new_mask()
    std.polygon([(208, 128), (156, 104), (166, 128), (156, 152)], fill=255)
    c = paint_layer(c, mask_arr(st_img), CRIMSON, bevel=0.2, rim=0.3, shadow=0.2)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_dodge() -> Image.Image:
    """Curving emerald-teal evasive afterimage arc with swift arrowhead."""
    c = new_canvas()
    # Trailing ghost afterimage arc (lower-left)
    g_img, gd = new_mask()
    g_pts = cubic_bezier((42, 192), (56, 128), (94, 88), (148, 76), 24)
    draw_tapered_stroke(gd, g_pts, 5.0, 13.0, fill=255)
    c = paint_layer(c, mask_arr(g_img), ((152, 238, 212), (48, 152, 132)),
                    bevel=0.2, rim=0.25, shadow=0.15, opacity=0.72)
    # Primary bold curving dodge swoop + arrowhead
    m_img, md = new_mask()
    m_pts = cubic_bezier((68, 210), (96, 146), (132, 104), (192, 84), 28)
    draw_tapered_stroke(md, m_pts, 8.0, 18.0, fill=255)
    md.polygon([(224, 72), (178, 122), (182, 86), (156, 56)], fill=255)
    c = paint_layer(c, mask_arr(m_img), ((154, 250, 198), (30, 152, 108)),
                    bevel=0.45, rim=0.45, shadow=0.28, stroke_px=5.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_regen() -> Image.Image:
    """Emerald vitality cross paired with a sprouting jade leaf."""
    c = new_canvas()
    # Bold rounded emerald cross
    cr_img, crd = new_mask()
    crd.rounded_rectangle((96, 44, 156, 212), radius=14, fill=255)
    crd.rounded_rectangle((42, 98, 210, 158), radius=14, fill=255)
    c = paint_layer(c, mask_arr(cr_img), EMERALD, bevel=0.5, rim=0.45, shadow=0.35)
    # Sprouting luminous leaf curving up-right
    lf_img, lfd = new_mask()
    l1 = cubic_bezier((132, 126), (136, 70), (176, 42), (218, 42), 24)
    l2 = cubic_bezier((218, 42), (216, 88), (186, 124), (132, 126), 24)
    lfd.polygon(l1 + l2, fill=255)
    c = paint_layer(c, mask_arr(lf_img), ((194, 252, 142), (56, 174, 76)),
                    bevel=0.35, rim=0.45, shadow=0.25, stroke_px=5.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_ward() -> Image.Image:
    """Art Bible §4 MANDATORY: Hatched chamfered ward shield (#7AB8D8)."""
    c = new_canvas()
    # Chamfered octagonal/shield silhouette with bold chamfered end-cap top & bottom
    outer = [
        (80, 34), (176, 34),
        (214, 72), (214, 156),
        (164, 218), (92, 218),
        (42, 156), (42, 72),
    ]
    o_img, od = new_mask()
    od.polygon(outer, fill=255)
    m_outer = mask_arr(o_img)
    c = paint_layer(c, m_outer, ((202, 240, 255), (102, 168, 206)),
                    bevel=0.45, rim=0.5, shadow=0.35)

    # Inner recessed field in canonical #7AB8D8
    inner = [
        (88, 50), (168, 50),
        (196, 78), (196, 150),
        (156, 200), (100, 200),
        (60, 150), (60, 78),
    ]
    in_img, ind = new_mask()
    ind.polygon(inner, fill=255)
    m_inner = mask_arr(in_img)
    c = paint_layer(c, m_inner, ((148, 208, 236), (86, 148, 184)),
                    bevel=0.25, rim=0.15, shadow=0.25, stroke_px=4.0)

    # Bold diagonal hatching bands strictly inside inner chamfered shield (Art Bible §4!)
    h_img, hd = new_mask()
    for offset in (-110, -56, -2, 52, 106):
        hd.line([(20 + offset, 220), (220 + offset, 20)], fill=255, width=15)
    m_hatch = mask_arr(h_img, 0.5) * m_inner
    c = paint_flat(c, m_hatch, (30, 68, 96), opacity=0.82)

    # Crisp specular chamfer rim line at top-left
    r_img, rd = new_mask()
    draw_thick_polyline(rd, [(64, 146), (64, 80), (90, 54), (166, 54)], 7.0, fill=255)
    c = paint_flat(c, mask_arr(r_img), (232, 248, 255), opacity=0.80)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_dao_mark() -> Image.Image:
    """Glowing golden Dao node-star inside antique brass compass ring."""
    c = new_canvas()
    # Brass ring
    r_img, rd = new_mask()
    rd.ellipse((46, 46, 210, 210), fill=255)
    rd.ellipse((70, 70, 186, 186), fill=0)
    c = paint_layer(c, mask_arr(r_img), BRASS, bevel=0.45, rim=0.4, shadow=0.35)
    # 4 diagonal node pips
    p_img, pd = new_mask()
    for ang_deg in (45, 135, 225, 315):
        ang = math.radians(ang_deg)
        px, py = HALF + math.cos(ang) * 70, HALF + math.sin(ang) * 70
        pd.ellipse((px - 12, py - 12, px + 12, py + 12), fill=255)
    c = paint_layer(c, mask_arr(p_img), BRASS_BRIGHT, bevel=0.3, rim=0.4, shadow=0.2)
    # Radiant 4-point Dao star spanning beyond the ring
    s_img, sd = new_mask()
    sd.polygon(star_poly(HALF, HALF, 4, 96, 28, -90), fill=255)
    c = paint_layer(c, mask_arr(s_img), ((255, 248, 196), (218, 158, 44)),
                    bevel=0.45, rim=0.45, shadow=0.28, stroke_px=4.5)
    # Luminous core gem
    g_img, gd = new_mask()
    gd.ellipse((110, 110, 146, 146), fill=255)
    c = paint_layer(c, mask_arr(g_img), ((255, 255, 244), (242, 206, 104)), bevel=0.3, rim=0.4, shadow=0.1)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_mastery() -> Image.Image:
    """Ascending 3-chevron gilded brass mastery rank stack."""
    c = new_canvas()
    pals = [
        ((216, 168, 78), (132, 88, 28)),
        ((244, 206, 108), (168, 116, 36)),
        ((255, 240, 156), (206, 148, 44)),
    ]
    y_tops = [152, 98, 44]
    for idx, y0 in enumerate(y_tops):
        img, d = new_mask()
        poly = [
            (128, y0), (212, y0 + 50), (196, y0 + 72),
            (128, y0 + 32),
            (60, y0 + 72), (44, y0 + 50),
        ]
        d.polygon(poly, fill=255)
        c = paint_layer(c, mask_arr(img), pals[idx], bevel=0.45, rim=0.45, shadow=0.35, stroke_px=4.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_bottleneck() -> Image.Image:
    """Cracked carved stone seal-gate split by a glowing amber-crimson bottleneck fissure."""
    c = new_canvas()
    # Heavy carved arched stone gate/stele (distinct silhouette — never looks like a crate!)
    s_img, sd = new_mask()
    sd.pieslice((46, 36, 210, 180), 180, 360, fill=255)
    sd.rectangle((46, 106, 210, 216), fill=255)
    # Wide jagged bottleneck crack splitting the arch cleanly top-to-bottom
    crack = [(128, 34), (150, 80), (106, 128), (148, 174), (120, 218)]
    draw_thick_polyline(sd, crack, 22, fill=0)
    c = paint_layer(c, mask_arr(s_img), ((188, 180, 168), (104, 96, 90)),
                    bevel=0.5, rim=0.45, shadow=0.4)
    # Glowing amber-cinnabar bottleneck tension crack shining through the split
    f_img, fd = new_mask()
    draw_thick_polyline(fd, [(128, 42), (148, 80), (108, 128), (146, 174), (122, 210)], 11, fill=255)
    c = paint_layer(c, mask_arr(f_img), ((255, 208, 92), (224, 54, 40)), bevel=0.15, rim=0.25, shadow=0.0)
    # Cinnabar X-seal / brass lock-clasp pin across the base to signify blocked passage
    b_img, bd = new_mask()
    bd.rounded_rectangle((36, 184, 220, 218), radius=10, fill=255)
    c = paint_layer(c, mask_arr(b_img), BRASS_DARK, bevel=0.4, rim=0.45, shadow=0.35, stroke_px=4.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_breakthrough() -> Image.Image:
    """Shattering golden aura burst ascending through a broken stone-bronze barrier."""
    c = new_canvas()
    # Radiant sunburst rays behind the ascending breakthrough arrow
    ry_img, ryd = new_mask()
    for ang_deg in (-145, -120, -60, -35):
        ang = math.radians(ang_deg)
        ca, sa = math.cos(ang), math.sin(ang)
        nx, ny = -sa, ca
        poly = [
            (128 + ca * 26 + nx * 10, 126 + sa * 26 + ny * 10),
            (128 + ca * 98, 126 + sa * 98),
            (128 + ca * 26 - nx * 10, 126 + sa * 26 - ny * 10),
        ]
        ryd.polygon(poly, fill=255)
    c = paint_layer(c, mask_arr(ry_img), ((255, 224, 114), (218, 124, 30)), bevel=0.2, rim=0.3, shadow=0.15)
    # Bright fractured stone-silver barrier shards flying outward left & right
    br_img, brd = new_mask()
    brd.polygon([(30, 150), (92, 138), (82, 178), (36, 184)], fill=255)
    brd.polygon([(164, 138), (226, 150), (220, 184), (174, 178)], fill=255)
    c = paint_layer(c, mask_arr(br_img), ((210, 198, 178), (126, 114, 98)), bevel=0.4, rim=0.45, shadow=0.3, stroke_px=4.0)
    # Ascending golden breakthrough pillar + sharp crown
    a_img, ad = new_mask()
    ad.polygon([
        (128, 26), (196, 112), (156, 106), (162, 222),
        (94, 222), (100, 106), (60, 112),
    ], fill=255)
    c = paint_layer(c, mask_arr(a_img), ((255, 250, 186), (228, 148, 32)),
                    bevel=0.5, rim=0.5, shadow=0.25, stroke_px=5.5)
    # White-gold inner ascending core spear
    co_img, cod = new_mask()
    cod.polygon([(128, 52), (156, 100), (140, 100), (142, 206), (114, 206), (116, 100), (100, 100)], fill=255)
    c = paint_flat(c, mask_arr(co_img), (255, 254, 240), opacity=0.90)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_tribulation() -> Image.Image:
    """Violet storm cloud with a jagged electric gold-violet heavenly bolt striking down."""
    c = new_canvas()
    # Storm cloud mass positioned slightly higher for clean silhouette separation
    cl_img, cld = new_mask()
    cld.ellipse((38, 52, 116, 122), fill=255)
    cld.ellipse((82, 28, 174, 114), fill=255)
    cld.ellipse((140, 52, 218, 122), fill=255)
    cld.rounded_rectangle((54, 76, 202, 122), radius=20, fill=255)
    c = paint_layer(c, mask_arr(cl_img), ((166, 134, 224), (74, 48, 126)),
                    bevel=0.55, rim=0.45, shadow=0.4)
    # Jagged electric gold-violet heavenly bolt striking cleanly downward
    b_img, bd = new_mask()
    bd.polygon([
        (132, 92), (172, 92), (138, 148), (176, 148),
        (100, 226), (118, 162), (82, 162),
    ], fill=255)
    c = paint_layer(c, mask_arr(b_img), ((255, 250, 152), (236, 148, 255)),
                    bevel=0.3, rim=0.45, shadow=0.15, stroke_px=6.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_karma() -> Image.Image:
    """Sculpted Yin-Yang Taiji fate wheel framed in antique brass."""
    c = new_canvas()
    # Outer brass bezel ring
    o_img, od = new_mask()
    od.ellipse((32, 32, 224, 224), fill=255)
    c = paint_layer(c, mask_arr(o_img), BRASS_BRIGHT, bevel=0.5, rim=0.45, shadow=0.38)
    # Dark Yin base circle
    in_img, ind = new_mask()
    ind.ellipse((46, 46, 210, 210), fill=255)
    m_in = mask_arr(in_img)
    c = paint_layer(c, m_in, ((68, 64, 82), (24, 22, 32)), bevel=0.3, rim=0.15, shadow=0.3, stroke_px=3.5)
    # Warm bone-ivory Yang half (right half + upper-center lobe - lower-center lobe)
    r = 82.0
    dx = _XX - HALF
    dy = _YY - HALF
    in_circ = (dx * dx + dy * dy) <= r * r
    top_lobe = (dx * dx + (dy + r * 0.5) ** 2) <= (r * 0.5) ** 2
    bot_lobe = (dx * dx + (dy - r * 0.5) ** 2) <= (r * 0.5) ** 2
    yang_bin = in_circ & (((dx >= 0) | top_lobe) & (~bot_lobe))
    m_yang = blur_mask(yang_bin.astype(np.float32), 0.9) * m_in
    c = paint_layer(c, m_yang, ((254, 248, 232), (214, 198, 164)), bevel=0.25, rim=0.35, shadow=0.15)
    # Two bold contrasting dots (large enough to read crisply at 18px!)
    d1_img, d1 = new_mask()
    d1.ellipse((112, 71, 144, 103), fill=255)
    c = paint_flat(c, mask_arr(d1_img), (30, 26, 38))
    d2_img, d2 = new_mask()
    d2.ellipse((112, 153, 144, 185), fill=255)
    c = paint_flat(c, mask_arr(d2_img), (250, 244, 226))
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_dan_doc() -> Image.Image:
    """Toxic green-violet pill poison vial with bubbling noxious fumes."""
    c = new_canvas()
    # Rising toxic violet-green bubbles above neck
    bu_img, bud = new_mask()
    bud.ellipse((142, 30, 174, 62), fill=255)
    bud.ellipse((104, 38, 128, 62), fill=255)
    bud.ellipse((168, 62, 190, 84), fill=255)
    c = paint_layer(c, mask_arr(bu_img), ((204, 134, 246), (118, 52, 168)),
                    bevel=0.4, rim=0.45, shadow=0.25, gloss=(152, 40, 8, 0.55))
    # Vial neck + flared lip + round flask body (glass rim)
    v_img, vd = new_mask()
    vd.rounded_rectangle((96, 68, 160, 88), radius=8, fill=255)
    vd.rectangle((108, 82, 148, 114), fill=255)
    vd.ellipse((54, 102, 202, 222), fill=255)
    m_vial = mask_arr(v_img)
    c = paint_layer(c, m_vial, ((186, 172, 214), (92, 74, 124)),
                    bevel=0.5, rim=0.45, shadow=0.35, stroke_px=4.0)
    # Glowing toxic lime-green elixir filling lower 2/3 of flask
    lq_img, lqd = new_mask()
    lqd.ellipse((64, 116, 192, 214), fill=255)
    lqd.rectangle((54, 102, 202, 144), fill=0)
    lqd.ellipse((68, 136, 188, 156), fill=255)
    c = paint_layer(c, mask_arr(lq_img) * m_vial, TOXIC_GREEN,
                    bevel=0.5, rim=0.35, shadow=0.3, gloss=(96, 168, 16, 0.5))
    # Subtle skull/bubble dots inside poison
    p_img, pd = new_mask()
    pd.ellipse((102, 162, 120, 180), fill=255)
    pd.ellipse((140, 174, 154, 188), fill=255)
    c = paint_flat(c, mask_arr(p_img), (222, 255, 168), opacity=0.85)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_heart_demon() -> Image.Image:
    """Cracked crimson-violet demon mask with curved horns & glowing slit eyes."""
    c = new_canvas()
    # Curved pale-bone horns at top-left & top-right
    h_img, hd = new_mask()
    hl = cubic_bezier((84, 82), (50, 62), (46, 36), (72, 28), 18)
    hl2 = cubic_bezier((72, 28), (64, 48), (74, 62), (102, 72), 18)
    hd.polygon(hl + hl2, fill=255)
    hr = [(S - x, y) for x, y in hl]
    hr2 = [(S - x, y) for x, y in hl2]
    hd.polygon(hr + hr2, fill=255)
    c = paint_layer(c, mask_arr(h_img), BONE, bevel=0.4, rim=0.4, shadow=0.35)
    # Sculpted angular crimson-violet opera mask face
    f_img, fd = new_mask()
    fd.polygon([
        (128, 52), (192, 76), (204, 136), (178, 194), (128, 224),
        (78, 194), (52, 136), (64, 76),
    ], fill=255)
    # Jagged forehead-to-cheek crack carved dark
    draw_thick_polyline(fd, [(144, 58), (132, 92), (146, 114), (134, 138)], 7.5, fill=0)
    c = paint_layer(c, mask_arr(f_img), ((216, 62, 96), (92, 24, 68)),
                    bevel=0.55, rim=0.4, shadow=0.4, stroke_px=4.5)
    # Fierce glowing slanted amber-white demon eyes
    e_img, ed = new_mask()
    ed.polygon([(74, 112), (116, 128), (106, 146), (78, 132)], fill=255)
    ed.polygon([(182, 112), (140, 128), (150, 146), (178, 132)], fill=255)
    c = paint_layer(c, mask_arr(e_img), ((255, 248, 178), (242, 176, 48)),
                    bevel=0.2, rim=0.3, shadow=0.0, stroke_px=4.0)
    # Fanged grimace mouth
    m_img, md = new_mask()
    md.polygon([(92, 174), (128, 166), (164, 174), (150, 196), (128, 188), (106, 196)], fill=255)
    c = paint_flat(c, mask_arr(m_img), (34, 12, 24))
    t_img, td = new_mask()
    td.polygon([(100, 174), (112, 172), (106, 190)], fill=255)
    td.polygon([(156, 174), (144, 172), (150, 190)], fill=255)
    c = paint_flat(c, mask_arr(t_img), (252, 244, 224))
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_formation() -> Image.Image:
    """Octagonal brass Bagua array with glowing azure geometric star core."""
    c = new_canvas()
    # Octagonal antique brass frame
    o_img, od = new_mask()
    od.polygon(regular_poly(HALF, HALF, 8, 98, 22.5), fill=255)
    c = paint_layer(c, mask_arr(o_img), BRASS_BRIGHT, bevel=0.45, rim=0.45, shadow=0.38)
    # Dark obsidian recessed octagon
    in_img, ind = new_mask()
    ind.polygon(regular_poly(HALF, HALF, 8, 76, 22.5), fill=255)
    c = paint_layer(c, mask_arr(in_img), OBSIDIAN, bevel=0.2, rim=0.1, shadow=0.3, stroke_px=3.5)
    # Luminous azure 6-point Dao array star + inner ring
    a_img, ad = new_mask()
    t1 = regular_poly(HALF, HALF, 3, 62, -90)
    t2 = regular_poly(HALF, HALF, 3, 62, 90)
    draw_thick_polyline(ad, t1 + [t1[0]], 10, fill=255)
    draw_thick_polyline(ad, t2 + [t2[0]], 10, fill=255)
    ad.ellipse((112, 112, 144, 144), fill=255)
    c = paint_layer(c, mask_arr(a_img), ((176, 244, 255), (56, 158, 232)), bevel=0.25, rim=0.35, shadow=0.1)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_alchemy() -> Image.Image:
    """Bronze 3-legged Daoist pill cauldron (đỉnh) with rising jade-amber elixir vapor."""
    c = new_canvas()
    # Rising jade-gold alchemy vapor plumes
    v_img, vd = new_mask()
    w1 = cubic_bezier((110, 96), (92, 72), (122, 56), (112, 32), 20)
    w2 = cubic_bezier((146, 96), (166, 74), (138, 58), (150, 36), 20)
    draw_tapered_stroke(vd, w1, 9.0, 4.5, fill=255)
    draw_tapered_stroke(vd, w2, 8.5, 4.0, fill=255)
    c = paint_layer(c, mask_arr(v_img), ((166, 248, 178), (44, 168, 108)), bevel=0.2, rim=0.3, shadow=0.1)
    # Twin curved cauldron ear handles
    h_img, hd = new_mask()
    hd.ellipse((40, 86, 84, 134), fill=255)
    hd.ellipse((54, 100, 74, 122), fill=0)
    hd.ellipse((172, 86, 216, 134), fill=255)
    hd.ellipse((182, 100, 202, 122), fill=0)
    c = paint_layer(c, mask_arr(h_img), BRASS_DARK, bevel=0.4, rim=0.35, shadow=0.35)
    # 3 sturdy legs
    l_img, ld = new_mask()
    ld.polygon([(74, 174), (96, 174), (84, 222), (62, 222)], fill=255)
    ld.polygon([(160, 174), (182, 174), (194, 222), (172, 222)], fill=255)
    ld.polygon([(118, 182), (138, 182), (136, 224), (120, 224)], fill=255)
    c = paint_layer(c, mask_arr(l_img), BRASS_DARK, bevel=0.4, rim=0.3, shadow=0.35)
    # Plump bronze cauldron belly + rim collar
    b_img, bd = new_mask()
    bd.ellipse((54, 98, 202, 198), fill=255)
    bd.rounded_rectangle((66, 86, 190, 114), radius=12, fill=255)
    c = paint_layer(c, mask_arr(b_img), ((234, 192, 104), (124, 78, 28)),
                    bevel=0.65, rim=0.45, shadow=0.4, gloss=(96, 132, 26, 0.45), stroke_px=4.5)
    # Glowing jade cauldron seal band in center
    g_img, gd = new_mask()
    gd.ellipse((110, 132, 146, 168), fill=255)
    c = paint_layer(c, mask_arr(g_img), EMERALD, bevel=0.3, rim=0.35, shadow=0.2, stroke_px=4.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_forge() -> Image.Image:
    """Smithing iron anvil paired with a raised brass-and-wood smithing hammer clearly above it."""
    c = new_canvas()
    # Raised smithing hammer poised cleanly above the anvil (handle upper-right, head upper-left)
    sh_img, shd = new_mask()
    draw_thick_polyline(shd, [(112, 80), (210, 44)], 18, fill=255)
    c = paint_layer(c, mask_arr(sh_img), ((188, 118, 72), (104, 54, 28)), bevel=0.35, rim=0.4, shadow=0.35)
    hh_img, hhd = new_mask()
    hhd.polygon(rot_pts([(74, 48), (146, 48), (146, 94), (74, 94)], -20, 110, 71), fill=255)
    c = paint_layer(c, mask_arr(hh_img), BRASS_BRIGHT, bevel=0.45, rim=0.48, shadow=0.35, stroke_px=5.0)
    # Heavy sculpted iron anvil below
    a_img, ad = new_mask()
    ad.polygon([
        (32, 134), (96, 126), (196, 126), (220, 136),
        (198, 166), (168, 170), (170, 194), (198, 214),
        (66, 214), (94, 194), (96, 170), (60, 160),
    ], fill=255)
    c = paint_layer(c, mask_arr(a_img), ((204, 210, 222), (96, 102, 114)),
                    bevel=0.5, rim=0.5, shadow=0.4, stroke_px=5.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_talisman() -> Image.Image:
    """Saffron-yellow rectangular Daoist paper talisman slip with bold cinnabar sigil."""
    c = new_canvas()
    # Wider slightly-tilted paper slip for crisp 18px presence
    slip = rot_pts([(66, 34), (190, 34), (190, 222), (66, 222)], -8)
    s_img, sd = new_mask()
    sd.polygon(slip, fill=255)
    c = paint_layer(c, mask_arr(s_img), ((252, 222, 108), (206, 148, 34)), bevel=0.3, rim=0.4, shadow=0.28)
    # Inner cinnabar border & bold Daoist calligraphy sigil
    fr_img, fd = new_mask()
    inner = rot_pts([(80, 48), (176, 48), (176, 208), (80, 208)], -8)
    draw_thick_polyline(fd, inner + [inner[0]], 8.0, fill=255)
    draw_thick_polyline(fd, rot_pts([(96, 74), (160, 74)], -8), 13.5, fill=255)
    draw_thick_polyline(fd, rot_pts([(128, 62), (128, 194)], -8), 13.5, fill=255)
    draw_thick_polyline(fd, rot_pts([(96, 108), (160, 108), (96, 144), (160, 144)], -8), 12.0, fill=255)
    draw_thick_polyline(fd, rot_pts([(102, 174), (154, 174)], -8), 12.0, fill=255)
    c = paint_layer(c, mask_arr(fr_img), ((220, 44, 40), (138, 18, 20)), bevel=0.15, rim=0.2, shadow=0.15)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_beast() -> Image.Image:
    """Bold amber-brass spirit-beast clawed paw crest."""
    c = new_canvas()
    # Main sculpted central paw pad
    p_img, pd = new_mask()
    pad = [
        (128, 114), (172, 136), (186, 178), (166, 212),
        (128, 198), (90, 212), (70, 178), (84, 136),
    ]
    pd.polygon(pad, fill=255)
    # 4 distinct clawed toe pads arcing across the top
    toes = [(56, 114, -28), (100, 74, -10), (156, 74, 10), (200, 114, 28)]
    for tx, ty, ang in toes:
        toe = rot_pts([(tx, ty - 28), (tx + 18, ty - 4), (tx + 14, ty + 20), (tx - 14, ty + 20), (tx - 18, ty - 4)], ang, tx, ty)
        pd.polygon(toe, fill=255)
    c = paint_layer(c, mask_arr(p_img), ((244, 192, 92), (156, 90, 28)),
                    bevel=0.55, rim=0.45, shadow=0.38)
    # Sharp ivory claw tips above each toe
    cl_img, cld = new_mask()
    for tx, ty, ang in toes:
        claw = rot_pts([(tx, ty - 44), (tx + 9, ty - 22), (tx - 9, ty - 22)], ang, tx, ty)
        cld.polygon(claw, fill=255)
    c = paint_layer(c, mask_arr(cl_img), BONE, bevel=0.3, rim=0.4, shadow=0.2, stroke_px=3.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_insect() -> Image.Image:
    """Iridescent jade & bronze horned spirit-beetle silhouette."""
    c = new_canvas()
    # 6 curled bronze legs
    lg_img, lgd = new_mask()
    for side in (-1, 1):
        draw_thick_polyline(lgd, [(HALF + side * 34, 112), (HALF + side * 74, 96), (HALF + side * 88, 72)], 12, fill=255)
        draw_thick_polyline(lgd, [(HALF + side * 42, 142), (HALF + side * 86, 142), (HALF + side * 96, 166)], 12, fill=255)
        draw_thick_polyline(lgd, [(HALF + side * 34, 174), (HALF + side * 74, 190), (HALF + side * 84, 214)], 12, fill=255)
    c = paint_layer(c, mask_arr(lg_img), BRASS_DARK, bevel=0.35, rim=0.35, shadow=0.3)
    # Twin curved rhinoceros mandibles / horn at top
    hn_img, hnd = new_mask()
    hnd.polygon([(112, 86), (92, 46), (110, 38), (124, 72)], fill=255)
    hnd.polygon([(144, 86), (164, 46), (146, 38), (132, 72)], fill=255)
    hnd.polygon([(128, 30), (138, 66), (118, 66)], fill=255)
    c = paint_layer(c, mask_arr(hn_img), BRASS_BRIGHT, bevel=0.4, rim=0.4, shadow=0.3, stroke_px=3.5)
    # Thorax / head shield
    hd_img, hdd = new_mask()
    hdd.ellipse((86, 68, 170, 124), fill=255)
    c = paint_layer(c, mask_arr(hd_img), ((72, 192, 144), (24, 96, 68)), bevel=0.5, rim=0.4, shadow=0.35, stroke_px=4.0)
    # Iridescent emerald-jade split wing-shell abdomen
    ab_img, abd = new_mask()
    abd.ellipse((74, 108, 182, 222), fill=255)
    abd.line([(128, 114), (128, 220)], fill=0, width=7)
    c = paint_layer(c, mask_arr(ab_img), ((110, 238, 168), (22, 114, 78)),
                    bevel=0.6, rim=0.45, shadow=0.35, gloss=(104, 146, 20, 0.45), stroke_px=4.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_quest() -> Image.Image:
    """Unrolled imperial parchment edict scroll with a prominent cinnabar wax seal."""
    c = new_canvas()
    # Main parchment sheet
    sh_img, shd = new_mask()
    shd.rounded_rectangle((62, 46, 194, 210), radius=10, fill=255)
    c = paint_layer(c, mask_arr(sh_img), PARCHMENT_SCROLL, bevel=0.25, rim=0.38, shadow=0.28)
    # Top & bottom brass scroll roller bars
    rl_img, rld = new_mask()
    rld.rounded_rectangle((46, 36, 210, 60), radius=11, fill=255)
    rld.rounded_rectangle((46, 196, 210, 220), radius=11, fill=255)
    c = paint_layer(c, mask_arr(rl_img), BRASS, bevel=0.5, rim=0.45, shadow=0.38, stroke_px=4.5)
    # Crisp dark ink text lines on parchment
    tx_img, txd = new_mask()
    txd.rounded_rectangle((84, 80, 172, 92), radius=4, fill=255)
    txd.rounded_rectangle((84, 106, 164, 118), radius=4, fill=255)
    txd.rounded_rectangle((84, 132, 134, 144), radius=4, fill=255)
    c = paint_flat(c, mask_arr(tx_img), (68, 48, 32), opacity=0.88)
    # Prominent cinnabar wax seal at bottom-right
    wx_img, wxd = new_mask()
    wxd.ellipse((134, 136, 198, 200), fill=255)
    c = paint_layer(c, mask_arr(wx_img), CRIMSON, bevel=0.55, rim=0.45, shadow=0.35, stroke_px=5.0)
    # Inner seal ring highlight
    wr_img, wrd = new_mask()
    wrd.ellipse((148, 150, 184, 186), outline=255, width=6)
    c = paint_flat(c, mask_arr(wr_img), (252, 214, 172), opacity=0.75)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_chronicle() -> Image.Image:
    """Bound antique annals tome with ivory pages & diagonal calligraphy quill."""
    c = new_canvas()
    # Bound rosewood book cover (slightly angled left)
    bk_img, bkd = new_mask()
    bkd.rounded_rectangle((42, 46, 178, 214), radius=14, fill=255)
    c = paint_layer(c, mask_arr(bk_img), ((166, 94, 58), (88, 42, 24)), bevel=0.45, rim=0.4, shadow=0.38)
    # Ivory page block edge along bottom/right
    pg_img, pgd = new_mask()
    pgd.rounded_rectangle((56, 184, 174, 206), radius=6, fill=255)
    c = paint_layer(c, mask_arr(pg_img), BONE, bevel=0.2, rim=0.3, shadow=0.2, stroke_px=3.5)
    # Brass spine clasps
    cl_img, cld = new_mask()
    cld.rectangle((42, 66, 68, 86), fill=255)
    cld.rectangle((42, 146, 68, 166), fill=255)
    cld.rounded_rectangle((86, 84, 148, 110), radius=5, fill=255)
    c = paint_layer(c, mask_arr(cl_img), BRASS_BRIGHT, bevel=0.35, rim=0.4, shadow=0.25, stroke_px=3.0)
    # Diagonal ivory calligraphy quill feather overlaid across right side
    q_img, qd = new_mask()
    f1 = cubic_bezier((122, 182), (144, 118), (180, 62), (222, 34), 26)
    f2 = cubic_bezier((222, 34), (218, 92), (186, 140), (138, 176), 26)
    qd.polygon(f1 + f2, fill=255)
    draw_thick_polyline(qd, [(112, 198), (194, 72)], 9.5, fill=255)
    c = paint_layer(c, mask_arr(q_img), ((255, 250, 236), (206, 190, 152)),
                    bevel=0.35, rim=0.45, shadow=0.28, stroke_px=5.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_event() -> Image.Image:
    """Radiant 4-point brass-and-ivory event spark inside a gilded lozenge."""
    c = new_canvas()
    # Tilted gilded lozenge frame
    lz_img, lzd = new_mask()
    lzd.polygon([(128, 36), (220, 128), (128, 220), (36, 128)], fill=255)
    lzd.polygon([(128, 66), (190, 128), (128, 190), (66, 128)], fill=0)
    c = paint_layer(c, mask_arr(lz_img), BRASS, bevel=0.45, rim=0.45, shadow=0.35)
    # Dark lacquer diamond backing inside
    bg_img, bgd = new_mask()
    bgd.polygon([(128, 64), (192, 128), (128, 192), (64, 128)], fill=255)
    c = paint_layer(c, mask_arr(bg_img), ((72, 40, 32), (34, 18, 16)), bevel=0.2, rim=0.1, shadow=0.3)
    # Luminous 4-point event star bursting outward
    st_img, std = new_mask()
    std.polygon(star_poly(HALF, HALF, 4, 88, 24, -90), fill=255)
    c = paint_layer(c, mask_arr(st_img), ((255, 250, 210), (236, 174, 58)),
                    bevel=0.4, rim=0.45, shadow=0.22, stroke_px=4.5)
    # Cinnabar jewel center pip
    gm_img, gmd = new_mask()
    gmd.polygon([(128, 108), (148, 128), (128, 148), (108, 128)], fill=255)
    c = paint_layer(c, mask_arr(gm_img), CRIMSON, bevel=0.3, rim=0.4, shadow=0.2, stroke_px=3.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_odds() -> Image.Image:
    """Isometric 3D antique ivory-and-brass 6-sided die with bold dark pips."""
    c = new_canvas()
    # Isometric hexagon cube vertices
    top_v = [(128, 34), (212, 80), (128, 126), (44, 80)]
    left_v = [(44, 80), (128, 126), (128, 220), (44, 174)]
    right_v = [(212, 80), (212, 174), (128, 220), (128, 126)]

    t_img, td = new_mask()
    td.polygon(top_v, fill=255)
    l_img, ld = new_mask()
    ld.polygon(left_v, fill=255)
    r_img, rd = new_mask()
    rd.polygon(right_v, fill=255)

    c = paint_layer(c, mask_arr(t_img), ((255, 250, 234), (236, 220, 184)), bevel=0.25, rim=0.4, shadow=0.1)
    c = paint_layer(c, mask_arr(l_img), ((232, 212, 168), (186, 162, 114)), bevel=0.25, rim=0.2, shadow=0.25, stroke_px=3.5)
    c = paint_layer(c, mask_arr(r_img), ((194, 168, 120), (142, 116, 76)), bevel=0.25, rim=0.1, shadow=0.35, stroke_px=3.5)

    # Crisp dark pips: 1 cinnabar pip on top, 3 dark pips on left, 2 on right
    p1_img, p1 = new_mask()
    p1.ellipse((113, 68, 143, 92), fill=255)
    c = paint_layer(c, mask_arr(p1_img), CINNABAR, bevel=0.2, rim=0.2, shadow=0.2)

    p2_img, p2 = new_mask()
    for px, py in [(66, 116), (86, 150), (106, 184)]:  # 3 diagonal on left face
        p2.ellipse((px - 10, py - 11, px + 10, py + 11), fill=255)
    for px, py in [(156, 172), (186, 130)]:            # 2 on right face
        p2.ellipse((px - 10, py - 11, px + 10, py + 11), fill=255)
    c = paint_flat(c, mask_arr(p2_img), (34, 22, 16))
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_cost() -> Image.Image:
    """Antique brass square-hole coin paired with a bold outgoing crimson arrow."""
    c = new_canvas()
    # Brass coin shifted slightly upper-left so outgoing arrow has maximum breathing room
    co_img, cod = new_mask()
    cod.ellipse((30, 30, 174, 174), fill=255)
    cod.rectangle((84, 84, 120, 120), fill=0)  # Classic square coin hole!
    c = paint_layer(c, mask_arr(co_img), BRASS_BRIGHT, bevel=0.55, rim=0.45, shadow=0.38)
    # Inner coin bevel ring
    ri_img, rid = new_mask()
    rid.ellipse((48, 48, 156, 156), outline=255, width=6)
    c = paint_flat(c, mask_arr(ri_img), (138, 92, 28), opacity=0.55)
    # Bold outgoing crimson downward-right arrow overlaid cleanly on lower-right
    ar_img, ard = new_mask()
    draw_thick_polyline(ard, [(126, 126), (192, 192)], 26, fill=255)
    ard.polygon([(224, 224), (218, 146), (186, 186), (146, 218)], fill=255)
    c = paint_layer(c, mask_arr(ar_img), ((252, 92, 86), (156, 24, 30)),
                    bevel=0.4, rim=0.48, shadow=0.3, stroke_px=7.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_reward() -> Image.Image:
    """Open brass-bound rosewood treasure coffer overflowing with golden radiance."""
    c = new_canvas()
    # Open raised lid behind
    ld_img, ldd = new_mask()
    ldd.rounded_rectangle((52, 44, 204, 104), radius=24, fill=255)
    c = paint_layer(c, mask_arr(ld_img), ((148, 82, 46), (78, 38, 20)), bevel=0.4, rim=0.35, shadow=0.35)
    # Overflowing golden treasure mound & radiant coins/gems
    tr_img, trd = new_mask()
    trd.ellipse((62, 80, 194, 154), fill=255)
    trd.polygon(star_poly(128, 72, 4, 34, 12, -90), fill=255)
    c = paint_layer(c, mask_arr(tr_img), ((255, 244, 150), (222, 154, 32)),
                    bevel=0.4, rim=0.45, shadow=0.2, stroke_px=4.5)
    # Rosewood coffer base box
    bx_img, bxd = new_mask()
    bxd.rounded_rectangle((46, 124, 210, 214), radius=14, fill=255)
    c = paint_layer(c, mask_arr(bx_img), WOOD, bevel=0.45, rim=0.35, shadow=0.4, stroke_px=5.0)
    # Brass corner bands & central lock clasp
    br_img, brd = new_mask()
    brd.rectangle((46, 124, 210, 142), fill=255)
    brd.rectangle((66, 124, 84, 214), fill=255)
    brd.rectangle((172, 124, 190, 214), fill=255)
    brd.rounded_rectangle((112, 134, 144, 170), radius=7, fill=255)
    c = paint_layer(c, mask_arr(br_img), BRASS_BRIGHT, bevel=0.4, rim=0.45, shadow=0.3, stroke_px=3.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_time() -> Image.Image:
    """Art Bible §4 MANDATORY: Sculpted brass hourglass with glowing amber sand."""
    c = new_canvas()
    # Slender vertical brass side pillars
    pl_img, pld = new_mask()
    pld.rectangle((66, 52, 82, 204), fill=255)
    pld.rectangle((174, 52, 190, 204), fill=255)
    c = paint_layer(c, mask_arr(pl_img), BRASS_DARK, bevel=0.35, rim=0.4, shadow=0.35)
    # Glass bulb silhouette (waisted figure-8)
    gl_img, gld = new_mask()
    top_b = cubic_bezier((80, 56), (80, 104), (114, 118), (118, 128), 20)
    bot_b = cubic_bezier((118, 128), (114, 138), (80, 152), (80, 200), 20)
    right_b = [(S - x, y) for x, y in reversed(top_b + bot_b)]
    gld.polygon(top_b + bot_b + right_b, fill=255)
    m_glass = mask_arr(gl_img)
    c = paint_layer(c, m_glass, ((226, 244, 250), (144, 178, 196)),
                    bevel=0.4, rim=0.5, shadow=0.25, stroke_px=4.0)
    # Glowing amber sand: upper funnel, crisp falling stream, lower mound
    sn_img, snd = new_mask()
    snd.polygon([(90, 78), (166, 78), (128, 126)], fill=255)
    snd.line([(128, 122), (128, 180)], fill=255, width=9)
    snd.polygon([(82, 198), (128, 150), (174, 198)], fill=255)
    c = paint_layer(c, mask_arr(sn_img) * m_glass, ((255, 236, 126), (224, 134, 26)),
                    bevel=0.3, rim=0.4, shadow=0.2)
    # Heavy sculpted brass top & bottom end caps
    cp_img, cpd = new_mask()
    cpd.rounded_rectangle((54, 34, 202, 60), radius=10, fill=255)
    cpd.rounded_rectangle((54, 196, 202, 222), radius=10, fill=255)
    c = paint_layer(c, mask_arr(cp_img), BRASS_BRIGHT, bevel=0.5, rim=0.5, shadow=0.38, stroke_px=5.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_travel() -> Image.Image:
    """Brass geomancer compass rose with cinnabar north needle."""
    c = new_canvas()
    # Outer brass compass housing
    o_img, od = new_mask()
    od.ellipse((34, 34, 222, 222), fill=255)
    c = paint_layer(c, mask_arr(o_img), BRASS_BRIGHT, bevel=0.5, rim=0.45, shadow=0.38)
    # Recessed dark rosewood-obsidian compass face
    f_img, fd = new_mask()
    fd.ellipse((54, 54, 202, 202), fill=255)
    c = paint_layer(c, mask_arr(f_img), ((66, 54, 48), (26, 20, 18)), bevel=0.2, rim=0.1, shadow=0.3, stroke_px=3.5)
    # 4 cardinal tick marks
    tk_img, tkd = new_mask()
    tkd.rectangle((123, 58, 133, 76), fill=255)
    tkd.rectangle((123, 180, 133, 198), fill=255)
    tkd.rectangle((58, 123, 76, 133), fill=255)
    tkd.rectangle((180, 123, 198, 133), fill=255)
    c = paint_flat(c, mask_arr(tk_img), (232, 204, 136))
    # Tilted diamond compass needle (NE Cinnabar North, SW Ivory South)
    n_img, nd = new_mask()
    nd.polygon(rot_pts([(128, 60), (148, 128), (108, 128)], 35), fill=255)
    s_img, sd = new_mask()
    sd.polygon(rot_pts([(128, 196), (148, 128), (108, 128)], 35), fill=255)
    c = paint_layer(c, mask_arr(n_img), CRIMSON, bevel=0.3, rim=0.4, shadow=0.25, stroke_px=4.0)
    c = paint_layer(c, mask_arr(s_img), BONE, bevel=0.3, rim=0.4, shadow=0.25, stroke_px=4.0)
    # Center brass pivot pin
    p_img, pd = new_mask()
    pd.ellipse((116, 116, 140, 140), fill=255)
    c = paint_layer(c, mask_arr(p_img), BRASS_BRIGHT, bevel=0.4, rim=0.4, shadow=0.2, stroke_px=3.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_reputation() -> Image.Image:
    """Twin golden laurel branches framing a central jade-and-brass honor seal."""
    c = new_canvas()
    # Bolder golden laurel wreath left & right so leaves pop on dark rosewood at 18px
    w_img, wd = new_mask()
    for side in (-1, 1):
        stem = cubic_bezier((HALF + side * 14, 208), (HALF + side * 80, 190), (HALF + side * 88, 112), (HALF + side * 48, 54), 24)
        draw_thick_polyline(wd, stem, 12.0, fill=255)
        leaf_centers = [
            (HALF + side * 56, 182, side * 45),
            (HALF + side * 80, 144, side * 20),
            (HALF + side * 78, 100, side * -12),
            (HALF + side * 54, 62, side * -38),
        ]
        for lx, ly, lang in leaf_centers:
            lf = rot_pts([(lx, ly - 24), (lx + 15, ly), (lx, ly + 24), (lx - 15, ly)], lang, lx, ly)
            wd.polygon(lf, fill=255)
    c = paint_layer(c, mask_arr(w_img), ((255, 232, 136), (178, 136, 44)), bevel=0.4, rim=0.48, shadow=0.3)
    # Central jade-and-brass honor medallion
    m_img, md = new_mask()
    md.ellipse((86, 78, 170, 162), fill=255)
    c = paint_layer(c, mask_arr(m_img), BRASS_BRIGHT, bevel=0.45, rim=0.45, shadow=0.35, stroke_px=5.0)
    in_img, ind = new_mask()
    ind.ellipse((98, 90, 158, 150), fill=255)
    c = paint_layer(c, mask_arr(in_img), JADE, bevel=0.4, rim=0.35, shadow=0.25)
    st_img, std = new_mask()
    std.polygon(star_poly(128, 120, 5, 22, 10, -90), fill=255)
    c = paint_flat(c, mask_arr(st_img), (255, 248, 212))
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_sect_rank() -> Image.Image:
    """Tiered carved celadon-jade waist tablet (ngọc bài) with brass arch & cinnabar tassel."""
    c = new_canvas()
    # Bolder cinnabar tassel hanging below
    ts_img, tsd = new_mask()
    tsd.polygon([(128, 178), (154, 224), (102, 224)], fill=255)
    c = paint_layer(c, mask_arr(ts_img), ((248, 86, 80), (146, 22, 28)), bevel=0.3, rim=0.4, shadow=0.3)
    # Brass suspension loop at top
    lp_img, lpd = new_mask()
    lpd.ellipse((100, 28, 156, 74), fill=255)
    lpd.ellipse((114, 40, 142, 62), fill=0)
    c = paint_layer(c, mask_arr(lp_img), BRASS_BRIGHT, bevel=0.4, rim=0.45, shadow=0.3)
    # Wider carved jade waist-tablet body for crisp 18px legibility
    tb_img, tbd = new_mask()
    tbd.polygon([
        (90, 56), (166, 56), (196, 86), (196, 170),
        (170, 192), (86, 192), (60, 170), (60, 86),
    ], fill=255)
    c = paint_layer(c, mask_arr(tb_img), ((134, 238, 184), (30, 132, 88)),
                    bevel=0.55, rim=0.45, shadow=0.35, stroke_px=4.5)
    # Bold carved gilded rank chevrons inside
    ch_img, chd = new_mask()
    chd.polygon([(128, 82), (170, 112), (158, 128), (128, 106), (98, 128), (86, 112)], fill=255)
    chd.polygon([(128, 124), (170, 154), (158, 170), (128, 148), (98, 170), (86, 154)], fill=255)
    c = paint_layer(c, mask_arr(ch_img), BRASS_BRIGHT, bevel=0.35, rim=0.45, shadow=0.2, stroke_px=3.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_scroll() -> Image.Image:
    """Diagonal rolled parchment scripture scroll tied with a cinnabar ribbon."""
    c = new_canvas()
    # Wooden roller end-knobs protruding at top-right & bottom-left
    kb_img, kbd = new_mask()
    kbd.polygon(rot_pts([(116, 30), (140, 30), (140, 226), (116, 226)], 45), fill=255)
    c = paint_layer(c, mask_arr(kb_img), WOOD, bevel=0.4, rim=0.4, shadow=0.35)
    # Rolled parchment cylinder body
    sc_img, scd = new_mask()
    scd.polygon(rot_pts([(96, 48), (160, 48), (160, 208), (96, 208)], 45), fill=255)
    c = paint_layer(c, mask_arr(sc_img), PARCHMENT_SCROLL, bevel=0.55, rim=0.45, shadow=0.35, stroke_px=4.5)
    # Prominent cinnabar tie-ribbon band wrapped around center + trailing ribbon tails
    rb_img, rbd = new_mask()
    rbd.polygon(rot_pts([(92, 112), (164, 112), (164, 144), (92, 144)], 45), fill=255)
    rbd.polygon([(140, 142), (176, 180), (156, 186), (132, 154)], fill=255)
    c = paint_layer(c, mask_arr(rb_img), CRIMSON, bevel=0.4, rim=0.45, shadow=0.3, stroke_px=4.5)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_herb() -> Image.Image:
    """Three-leaf spirit herb sprig with glowing golden bud."""
    c = new_canvas()
    # Curved emerald stem
    st_img, std = new_mask()
    stem = quad_bezier((128, 128), (124, 178), (104, 218), 20)
    draw_thick_polyline(std, stem, 14, fill=255)
    c = paint_layer(c, mask_arr(st_img), ((94, 198, 110), (30, 104, 52)), bevel=0.3, rim=0.35, shadow=0.3)
    # Side leaves (left & right)
    sl_img, sld = new_mask()
    ll1 = cubic_bezier((124, 154), (72, 156), (40, 128), (38, 90), 20)
    ll2 = cubic_bezier((38, 90), (76, 86), (112, 112), (124, 154), 20)
    sld.polygon(ll1 + ll2, fill=255)
    rl1 = [(S - x, y) for x, y in ll1]
    rl2 = [(S - x, y) for x, y in ll2]
    sld.polygon(rl1 + rl2, fill=255)
    c = paint_layer(c, mask_arr(sl_img), ((112, 232, 134), (26, 132, 68)),
                    bevel=0.45, rim=0.4, shadow=0.3, stroke_px=4.5)
    # Tall central upright spirit leaf
    cl_img, cld = new_mask()
    c1 = cubic_bezier((128, 42), (82, 76), (86, 134), (128, 160), 22)
    c2 = cubic_bezier((128, 160), (170, 134), (174, 76), (128, 42), 22)
    cld.polygon(c1 + c2, fill=255)
    c = paint_layer(c, mask_arr(cl_img), ((154, 248, 158), (34, 154, 78)),
                    bevel=0.5, rim=0.45, shadow=0.3, stroke_px=5.0)
    # Glowing golden spirit bud at crown
    bd_img, bdd = new_mask()
    bdd.ellipse((114, 28, 142, 56), fill=255)
    c = paint_layer(c, mask_arr(bd_img), ((255, 246, 158), (228, 156, 36)),
                    bevel=0.35, rim=0.45, shadow=0.15, stroke_px=4.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_pill() -> Image.Image:
    """Glossy spherical golden-jade elixir pill with meridian luster band."""
    c = new_canvas()
    # Spherical elixir pill body
    o_img, od = new_mask()
    od.ellipse((42, 42, 214, 214), fill=255)
    m_orb = mask_arr(o_img)
    c = paint_layer(c, m_orb, ((255, 234, 138), (192, 114, 24)),
                    bevel=0.8, rim=0.45, shadow=0.45, gloss=(94, 88, 34, 0.72))
    # Subtle swirling jade-white elixir meridian band (đan văn) across equator
    bn_img, bnd = new_mask()
    arc = quad_bezier((44, 150), (128, 184), (212, 106), 24)
    draw_tapered_stroke(bnd, arc, 4.0, 11.0, fill=255)
    c = paint_layer(c, mask_arr(bn_img, 1.0) * m_orb, ((248, 255, 232), (128, 234, 174)),
                    bevel=0.1, rim=0.2, shadow=0.0, opacity=0.82)
    # Crisp bright specular crescent on top-left
    hi_img, hd = new_mask()
    har = quad_bezier((74, 102), (82, 74), (114, 68), 16)
    draw_tapered_stroke(hd, har, 8.0, 4.5, fill=255)
    c = paint_flat(c, mask_arr(hi_img, 1.0), (255, 254, 244), opacity=0.85)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_artifact() -> Image.Image:
    """Heroic upright Daoist relic jian blade with winged brass guard, glowing jade gem & crimson tassel."""
    c = new_canvas()
    # Subtle radiant turquoise spirit-relic aura diamond behind guard for bold 18px presence
    au_img, aud = new_mask()
    aud.polygon([(128, 92), (184, 148), (128, 196), (72, 148)], fill=255)
    c = paint_layer(c, mask_arr(au_img), ((144, 246, 222), (42, 156, 146)), bevel=0.3, rim=0.35, shadow=0.2, opacity=0.78)
    # Broader upright gleaming double-edged blade (left light facet, right shaded facet)
    bl_img, bld = new_mask()
    bld.polygon([(128, 24), (98, 62), (102, 154), (128, 154)], fill=255)
    br_img, brd = new_mask()
    brd.polygon([(128, 24), (158, 62), (154, 154), (128, 154)], fill=255)
    c = paint_layer(c, mask_arr(bl_img), ((252, 254, 255), (194, 208, 226)), bevel=0.25, rim=0.48, shadow=0.1, stroke_px=4.0)
    c = paint_layer(c, mask_arr(br_img), ((194, 206, 222), (108, 122, 142)), bevel=0.25, rim=0.1, shadow=0.35)
    # Grip + bold crimson tassel flowing right from pommel
    gr_img, grd = new_mask()
    grd.rectangle((115, 168, 141, 208), fill=255)
    c = paint_layer(c, mask_arr(gr_img), WOOD, bevel=0.35, rim=0.3, shadow=0.35, stroke_px=4.0)
    ts_img, tsd = new_mask()
    tsd.polygon([(136, 198), (198, 212), (180, 226), (132, 216)], fill=255)
    c = paint_layer(c, mask_arr(ts_img), CRIMSON, bevel=0.3, rim=0.4, shadow=0.25, stroke_px=3.5)
    # Ornate winged antique-brass crossguard + pommel
    cg_img, cgd = new_mask()
    cgd.polygon([(56, 142), (128, 134), (200, 142), (184, 174), (128, 168), (72, 174)], fill=255)
    cgd.ellipse((108, 196, 148, 226), fill=255)
    c = paint_layer(c, mask_arr(cg_img), BRASS_BRIGHT, bevel=0.48, rim=0.48, shadow=0.35, stroke_px=5.0)
    # Glowing turquoise-jade relic gem in center of crossguard
    gm_img, gmd = new_mask()
    gmd.polygon([(128, 136), (148, 154), (128, 172), (108, 154)], fill=255)
    c = paint_layer(c, mask_arr(gm_img), ((166, 255, 232), (34, 176, 152)), bevel=0.35, rim=0.45, shadow=0.15, stroke_px=4.0)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_rarity_star() -> Image.Image:
    """Sculpted 5-point gilded brass star with beveled 3D facets."""
    c = new_canvas()
    pts = star_poly(HALF, HALF + 6, 5, 96, 42, -90)
    s_img, sd = new_mask()
    sd.polygon(pts, fill=255)
    c = paint_layer(c, mask_arr(s_img), ((255, 244, 156), (206, 140, 34)), bevel=0.6, rim=0.48, shadow=0.36)
    # Alternating shaded star facets radiating from center for true 3D metallic sparkle
    fc_img, fcd = new_mask()
    cx, cy = HALF, HALF + 6
    for i in range(0, 10, 2):
        fcd.polygon([(cx, cy), pts[i], pts[(i + 1) % 10]], fill=255)
    c = paint_flat(c, mask_arr(fc_img, 0.4), (148, 92, 18), opacity=0.30)
    # Bright center sparkle
    hi_img, hd = new_mask()
    hd.polygon(star_poly(cx, cy, 5, 34, 14, -90), fill=255)
    c = paint_flat(c, mask_arr(hi_img, 1.0), (255, 252, 224), opacity=0.55)
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_chevron(direction: str, palette: tuple[tuple[int, int, int], tuple[int, int, int]]) -> Image.Image:
    """Crisp sculpted polarity chevron/arrow (up or down) with high contrast on both surfaces."""
    c = new_canvas()
    img, d = new_mask()
    if direction == "up":
        poly = [
            (128, 38), (218, 146), (170, 146), (170, 214),
            (86, 214), (86, 146), (38, 146),
        ]
    else:
        poly = [
            (128, 218), (218, 110), (170, 110), (170, 42),
            (86, 42), (86, 110), (38, 110),
        ]
    d.polygon(poly, fill=255)
    c = paint_layer(c, mask_arr(img), palette, bevel=0.55, rim=0.52, shadow=0.35)
    return finalize_64(add_master_outline(c, 11.0))


def build_sym_warning() -> Image.Image:
    """Amber-gold rounded warning triangle with bold dark exclamation mark."""
    c = new_canvas()
    # Rounded-corner equilateral warning triangle
    tri = [(128, 36), (222, 206), (34, 206)]
    t_img, td = new_mask()
    td.polygon(tri, fill=255)
    draw_thick_polyline(td, tri + [tri[0]], 20, fill=255)
    c = paint_layer(c, mask_arr(t_img), ((255, 228, 106), (206, 122, 22)),
                    bevel=0.5, rim=0.48, shadow=0.35)
    # Crisp dark obsidian exclamation mark
    ex_img, exd = new_mask()
    exd.rounded_rectangle((115, 84, 141, 152), radius=9, fill=255)
    exd.ellipse((114, 166, 142, 194), fill=255)
    c = paint_flat(c, mask_arr(ex_img), (28, 18, 12))
    return finalize_64(add_master_outline(c, 10.5))


def build_sym_seal(kind: str) -> Image.Image:
    """Sculpted circular jade checkmark or cinnabar cross seal."""
    c = new_canvas()
    # Brass outer thin rim
    r_img, rd = new_mask()
    rd.ellipse((32, 32, 224, 224), fill=255)
    c = paint_layer(c, mask_arr(r_img), BRASS_BRIGHT, bevel=0.45, rim=0.45, shadow=0.35)
    # Enamel disc
    d_img, dd = new_mask()
    dd.ellipse((46, 46, 210, 210), fill=255)
    pal = EMERALD if kind == "check" else CRIMSON
    c = paint_layer(c, mask_arr(d_img), pal, bevel=0.5, rim=0.38, shadow=0.35, stroke_px=3.5)
    # Crisp ivory symbol inside
    g_img, gd = new_mask()
    if kind == "check":
        draw_thick_polyline(gd, [(78, 130), (112, 166), (180, 92)], 24, fill=255)
    else:
        draw_thick_polyline(gd, [(84, 84), (172, 172)], 24, fill=255)
        draw_thick_polyline(gd, [(172, 84), (84, 172)], 24, fill=255)
    c = paint_layer(c, mask_arr(g_img), ((255, 253, 246), (232, 224, 204)),
                    bevel=0.25, rim=0.35, shadow=0.2, stroke_px=4.5)
    return finalize_64(add_master_outline(c, 10.5))


# ---------------------------------------------------------------------------
# PART 3: 6 HD 64x64 Upgrades for legacy 32x32 assets/icons/ui/
# ---------------------------------------------------------------------------
def render_ui_brass_tile(draw_interior_fn: Callable[[np.ndarray], np.ndarray]) -> Image.Image:
    """Rounded dark obsidian lacquer square with sculpted antique brass bezel (matches legacy ui/*)."""
    c = new_canvas()
    # Outer antique brass bezel [18..238] -> >=4.5px margin at 64 -> border_alpha == 0
    o_img, od = new_mask()
    od.rounded_rectangle((18, 18, 238, 238), radius=36, fill=255)
    c = paint_layer(c, mask_arr(o_img), BRASS_BRIGHT, bevel=0.5, rim=0.5, shadow=0.42)
    # Inner recessed obsidian lacquer field
    f_img, fd = new_mask()
    fd.rounded_rectangle((34, 34, 222, 222), radius=24, fill=255)
    m_field = mask_arr(f_img)
    c = paint_layer(c, m_field, ((28, 26, 30), (10, 11, 14)), bevel=0.2, rim=0.05, shadow=0.35, stroke_px=4.0)
    # Interior emblem
    c = draw_interior_fn(c)
    # Subtle top-left glass enamel sheen
    sheen_m = np.clip((1.0 - (_YY - 34.0) / 74.0), 0.0, 1.0) * m_field * 0.08
    c = paint_flat(c, sheen_m, (255, 248, 230), opacity=1.0)
    return finalize_64(add_master_outline(c, 6.0))


def build_ui_status_combat() -> Image.Image:
    def interior(c: np.ndarray) -> np.ndarray:
        for angle in (-45, 45):
            # Bone-steel blade
            b_img, bd = new_mask()
            bd.polygon(rot_pts([(128, 48), (141, 66), (138, 162), (118, 162), (115, 66)], angle), fill=255)
            c = paint_layer(c, mask_arr(b_img), ((254, 248, 232), (206, 194, 166)),
                            bevel=0.35, rim=0.4, shadow=0.25, stroke_px=4.0)
            # Brass crossguard & hilt
            h_img, hd = new_mask()
            hd.polygon(rot_pts([(96, 158), (160, 158), (156, 174), (100, 174)], angle), fill=255)
            hd.polygon(rot_pts([(120, 174), (136, 174), (136, 206), (120, 206)], angle), fill=255)
            c = paint_layer(c, mask_arr(h_img), BRASS_BRIGHT, bevel=0.4, rim=0.4, shadow=0.3, stroke_px=3.5)
        return c
    return render_ui_brass_tile(interior)


def build_ui_status_lock() -> Image.Image:
    def interior(c: np.ndarray) -> np.ndarray:
        # Bone-ivory U-shackle
        sh_img, shd = new_mask()
        shd.ellipse((84, 52, 172, 144), fill=255)
        shd.ellipse((104, 72, 152, 126), fill=0)
        shd.rectangle((84, 102, 104, 134), fill=255)
        shd.rectangle((152, 102, 172, 134), fill=255)
        c = paint_layer(c, mask_arr(sh_img), BONE, bevel=0.4, rim=0.45, shadow=0.3, stroke_px=4.0)
        # Sculpted brass padlock body
        bd_img, bdd = new_mask()
        bdd.rounded_rectangle((68, 118, 188, 204), radius=16, fill=255)
        c = paint_layer(c, mask_arr(bd_img), BRASS_BRIGHT, bevel=0.5, rim=0.45, shadow=0.38, stroke_px=4.5)
        # Crisp obsidian keyhole
        kh_img, khd = new_mask()
        khd.ellipse((114, 138, 142, 166), fill=255)
        khd.polygon([(120, 156), (136, 156), (140, 188), (116, 188)], fill=255)
        c = paint_flat(c, mask_arr(kh_img), (22, 16, 12))
        return c
    return render_ui_brass_tile(interior)


def build_ui_status_shield() -> Image.Image:
    def interior(c: np.ndarray) -> np.ndarray:
        # Bone-ivory heater shield rim
        o_img, od = new_mask()
        od.polygon([(128, 52), (190, 74), (186, 138), (164, 178), (128, 206), (92, 178), (70, 138), (66, 74)], fill=255)
        c = paint_layer(c, mask_arr(o_img), BONE, bevel=0.4, rim=0.45, shadow=0.3, stroke_px=4.0)
        # Dark rosewood inner field
        in_img, ind = new_mask()
        ind.polygon([(128, 68), (174, 84), (172, 134), (154, 168), (128, 188), (102, 168), (84, 134), (82, 84)], fill=255)
        c = paint_layer(c, mask_arr(in_img), ((68, 44, 30), (32, 20, 14)), bevel=0.2, rim=0.1, shadow=0.3)
        # Antique brass cross across shield
        cr_img, crd = new_mask()
        crd.rectangle((119, 68, 137, 188), fill=255)
        crd.rectangle((82, 110, 174, 128), fill=255)
        c = paint_layer(c, mask_arr(cr_img), BRASS_BRIGHT, bevel=0.35, rim=0.4, shadow=0.25)
        return c
    return render_ui_brass_tile(interior)


def build_ui_status_star() -> Image.Image:
    def interior(c: np.ndarray) -> np.ndarray:
        # Radiant 4-point brass-and-ivory star
        s_img, sd = new_mask()
        sd.polygon(star_poly(HALF, HALF, 4, 82, 24, -90), fill=255)
        c = paint_layer(c, mask_arr(s_img), ((255, 244, 182), (208, 146, 44)),
                        bevel=0.5, rim=0.48, shadow=0.3, stroke_px=4.0)
        # Bright ivory inner star
        in_img, ind = new_mask()
        ind.polygon(star_poly(HALF, HALF, 4, 46, 14, -90), fill=255)
        c = paint_flat(c, mask_arr(in_img), (255, 252, 236), opacity=0.72)
        return c
    return render_ui_brass_tile(interior)


def build_ui_status_warn() -> Image.Image:
    def interior(c: np.ndarray) -> np.ndarray:
        # Larger ivory-rimmed amber warning triangle for crisp 18px exclamation mark
        tri = [(128, 48), (204, 196), (52, 196)]
        o_img, od = new_mask()
        od.polygon(tri, fill=255)
        draw_thick_polyline(od, tri + [tri[0]], 16, fill=255)
        c = paint_layer(c, mask_arr(o_img), BONE, bevel=0.3, rim=0.4, shadow=0.2, stroke_px=4.0)
        in_tri = [(128, 70), (188, 184), (68, 184)]
        i_img, idr = new_mask()
        idr.polygon(in_tri, fill=255)
        c = paint_layer(c, mask_arr(i_img), ((255, 222, 96), (208, 126, 24)), bevel=0.35, rim=0.35, shadow=0.25)
        # Bold dark exclamation mark
        ex_img, exd = new_mask()
        exd.rounded_rectangle((117, 96, 139, 148), radius=7, fill=255)
        exd.ellipse((116, 156, 140, 180), fill=255)
        c = paint_flat(c, mask_arr(ex_img), (22, 14, 10))
        return c
    return render_ui_brass_tile(interior)


def build_ui_zoom_fit() -> Image.Image:
    def interior(c: np.ndarray) -> np.ndarray:
        # 4 outward brass shafts + crisp bone corner arrowheads
        sh_img, shd = new_mask()
        ar_img, ard = new_mask()
        for sx in (-1, 1):
            for sy in (-1, 1):
                cx0, cy0 = HALF + sx * 18, HALF + sy * 18
                cx1, cy1 = HALF + sx * 60, HALF + sy * 60
                draw_thick_polyline(shd, [(cx0, cy0), (cx1, cy1)], 14, fill=255)
                # L-shaped corner bracket arrowhead
                tx, ty = HALF + sx * 68, HALF + sy * 68
                draw_thick_polyline(ard, [(tx - sx * 36, ty), (tx, ty), (tx, ty - sy * 36)], 16, fill=255)
        c = paint_layer(c, mask_arr(sh_img), BRASS_BRIGHT, bevel=0.35, rim=0.4, shadow=0.25)
        c = paint_layer(c, mask_arr(ar_img), BONE, bevel=0.35, rim=0.45, shadow=0.25, stroke_px=3.5)
        return c
    return render_ui_brass_tile(interior)


# ---------------------------------------------------------------------------
# Build manifest & execution
# ---------------------------------------------------------------------------
def build_all_icons() -> list[tuple[str, str, Path, Image.Image]]:
    """Generate all 80 Track 1 icons and return [(section, name, path, image)]."""
    results: list[tuple[str, str, Path, Image.Image]] = []

    # 1A. 11 Canonical Element Emblems (Standard)
    for eid in ELEMENT_ORDER:
        img = render_obsidian_enamel_badge(eid, ELEMENT_HUES[eid], chamfered=False, is_kim=(eid == "kim"))
        results.append(("ELEMENTS (Standard)", f"elem_{eid}", SYMBOLS_DIR / f"elem_{eid}.png", img))

    # 1B. 11 Canonical Element Emblems (Okabe-Ito Red-Green CB)
    for eid in ELEMENT_ORDER:
        img = render_obsidian_enamel_badge(eid, ELEMENT_HUES_CB[eid], chamfered=False, is_kim=(eid == "kim"))
        results.append(("ELEMENTS (Colorblind CB)", f"elem_{eid}_cb", SYMBOLS_DIR / f"elem_{eid}_cb.png", img))

    # 1C. 2 Variant Root Emblems + 3 Damage-Type Badges
    for vid, hue in VARIANT_ROOT_HUES.items():
        img = render_obsidian_enamel_badge(vid, hue, chamfered=False)
        results.append(("VARIANTS & DAMAGE", f"elem_{vid}", SYMBOLS_DIR / f"elem_{vid}.png", img))
    for did, hue in DAMAGE_HUES.items():
        img = render_obsidian_enamel_badge(f"dmg_{did}", hue, chamfered=True)
        results.append(("VARIANTS & DAMAGE", f"dmg_{did}", SYMBOLS_DIR / f"dmg_{did}.png", img))

    # 2. 45 (+2 CB) Core Combat, Cultivation & RPG Stat Inline Symbols
    sym_specs: list[tuple[str, str, Callable[[], Image.Image]]] = [
        # Vitals & Combat (11)
        ("VITALS & COMBAT", "sym_hp", build_sym_hp),
        ("VITALS & COMBAT", "sym_qi", build_sym_qi),
        ("VITALS & COMBAT", "sym_than_thuc", build_sym_than_thuc),
        ("VITALS & COMBAT", "sym_atk", build_sym_atk),
        ("VITALS & COMBAT", "sym_def", build_sym_def),
        ("VITALS & COMBAT", "sym_speed", build_sym_speed),
        ("VITALS & COMBAT", "sym_crit", build_sym_crit),
        ("VITALS & COMBAT", "sym_penetration", build_sym_penetration),
        ("VITALS & COMBAT", "sym_dodge", build_sym_dodge),
        ("VITALS & COMBAT", "sym_regen", build_sym_regen),
        ("VITALS & COMBAT", "sym_ward", build_sym_ward),
        # Cultivation & Fate (8)
        ("CULTIVATION & FATE", "sym_dao_mark", build_sym_dao_mark),
        ("CULTIVATION & FATE", "sym_mastery", build_sym_mastery),
        ("CULTIVATION & FATE", "sym_bottleneck", build_sym_bottleneck),
        ("CULTIVATION & FATE", "sym_breakthrough", build_sym_breakthrough),
        ("CULTIVATION & FATE", "sym_tribulation", build_sym_tribulation),
        ("CULTIVATION & FATE", "sym_karma", build_sym_karma),
        ("CULTIVATION & FATE", "sym_dan_doc", build_sym_dan_doc),
        ("CULTIVATION & FATE", "sym_heart_demon", build_sym_heart_demon),
        # Craft & Domains (6)
        ("CRAFT & DOMAINS", "sym_formation", build_sym_formation),
        ("CRAFT & DOMAINS", "sym_alchemy", build_sym_alchemy),
        ("CRAFT & DOMAINS", "sym_forge", build_sym_forge),
        ("CRAFT & DOMAINS", "sym_talisman", build_sym_talisman),
        ("CRAFT & DOMAINS", "sym_beast", build_sym_beast),
        ("CRAFT & DOMAINS", "sym_insect", build_sym_insect),
        # World, Action & Meta (10)
        ("WORLD & META", "sym_quest", build_sym_quest),
        ("WORLD & META", "sym_chronicle", build_sym_chronicle),
        ("WORLD & META", "sym_event", build_sym_event),
        ("WORLD & META", "sym_odds", build_sym_odds),
        ("WORLD & META", "sym_cost", build_sym_cost),
        ("WORLD & META", "sym_reward", build_sym_reward),
        ("WORLD & META", "sym_time", build_sym_time),
        ("WORLD & META", "sym_travel", build_sym_travel),
        ("WORLD & META", "sym_reputation", build_sym_reputation),
        ("WORLD & META", "sym_sect_rank", build_sym_sect_rank),
        # Item Kind Micro-Icons (4)
        ("ITEMS & SEMANTIC", "sym_scroll", build_sym_scroll),
        ("ITEMS & SEMANTIC", "sym_herb", build_sym_herb),
        ("ITEMS & SEMANTIC", "sym_pill", build_sym_pill),
        ("ITEMS & SEMANTIC", "sym_artifact", build_sym_artifact),
        # Semantic Polarity & Seals (6 + 2 CB)
        ("ITEMS & SEMANTIC", "sym_rarity_star", build_sym_rarity_star),
        ("ITEMS & SEMANTIC", "sym_positive_up", lambda: build_sym_chevron("up", ((94, 232, 146), (22, 128, 72)))),
        ("ITEMS & SEMANTIC", "sym_negative_down", lambda: build_sym_chevron("down", ((246, 92, 98), (154, 24, 34)))),
        ("ITEMS & SEMANTIC", "sym_positive_up_cb", lambda: build_sym_chevron("up", ((116, 198, 250), (27, 90, 140)))),
        ("ITEMS & SEMANTIC", "sym_negative_down_cb", lambda: build_sym_chevron("down", ((255, 164, 72), (200, 80, 0)))),
        ("ITEMS & SEMANTIC", "sym_warning", build_sym_warning),
        ("ITEMS & SEMANTIC", "sym_check_ok", lambda: build_sym_seal("check")),
        ("ITEMS & SEMANTIC", "sym_cross_no", lambda: build_sym_seal("cross")),
    ]

    for section, name, fn in sym_specs:
        results.append((section, name, SYMBOLS_DIR / f"{name}.png", fn()))

    # 3. 6 HD 64x64 Upgrades for legacy 32x32 assets/icons/ui/
    ui_specs: list[tuple[str, Callable[[], Image.Image]]] = [
        ("UI 64px UPGRADES", build_ui_status_combat),
        ("UI 64px UPGRADES", build_ui_status_lock),
        ("UI 64px UPGRADES", build_ui_status_shield),
        ("UI 64px UPGRADES", build_ui_status_star),
        ("UI 64px UPGRADES", build_ui_status_warn),
        ("UI 64px UPGRADES", build_ui_zoom_fit),
    ]
    ui_names = ["status_combat", "status_lock", "status_shield", "status_star", "status_warn", "zoom_fit"]
    for name, (section, fn) in zip(ui_names, ui_specs):
        results.append((section, f"ui/{name}", UI_ICONS_DIR / f"{name}.png", fn()))

    return results


def validate_png(path: Path) -> None:
    """Programmatic assertions: 64x64 RGBA, non-empty, outer 2px border alpha == 0."""
    assert path.exists(), f"Missing output PNG: {path}"
    img = Image.open(path)
    assert img.size == (OUT_SZ, OUT_SZ), f"{path.name}: expected 64x64, got {img.size}"
    assert img.mode == "RGBA", f"{path.name}: expected RGBA, got {img.mode}"
    arr = np.asarray(img)
    alpha = arr[..., 3]
    opaque_frac = float((alpha > 32).mean())
    assert opaque_frac > 0.08, f"{path.name}: icon appears empty (opaque_frac={opaque_frac:.3f})"

    top = int(alpha[:2, :].max())
    bot = int(alpha[-2:, :].max())
    left = int(alpha[:, :2].max())
    right = int(alpha[:, -2:].max())
    bmax = max(top, bot, left, right)
    assert bmax == 0, f"{path.name}: outer 2px border alpha must be 0, got max={bmax} (T={top},B={bot},L={left},R={right})"


def load_label_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        REPO_ROOT / "assets" / "fonts" / "literata" / "Literata-Regular.ttf",
        Path("C:/Windows/Fonts/consola.ttf"),
        Path("C:/Windows/Fonts/segoeui.ttf"),
        Path("C:/Windows/Fonts/arial.ttf"),
    ]
    for fp in candidates:
        if fp.exists():
            try:
                return ImageFont.truetype(str(fp), size=size)
            except OSError:
                pass
    return ImageFont.load_default()


def build_qc_sheet(items: list[tuple[str, str, Path, Image.Image]], out_path: Path) -> None:
    """Render dual-surface QC sheet showing every icon at 48px, 24px, 18px on Parchment & Rosewood."""
    cols = 4
    cell_w = 296
    cell_h = 84
    margin = 16
    sec_h = 30
    header_h = 46

    # Group sequentially by section
    sections: list[tuple[str, list[tuple[str, Path, Image.Image]]]] = []
    for sec, name, path, img in items:
        if not sections or sections[-1][0] != sec:
            sections.append((sec, []))
        sections[-1][1].append((name, path, img))

    total_h = margin + header_h
    for _, sec_items in sections:
        rows = (len(sec_items) + cols - 1) // cols
        total_h += sec_h + rows * cell_h + 10
    total_h += margin
    total_w = margin * 2 + cols * cell_w

    sheet = Image.new("RGB", (total_w, total_h), (24, 18, 15))
    draw = ImageDraw.Draw(sheet)
    f_title = load_label_font(18)
    f_sec = load_label_font(14)
    f_lbl = load_label_font(12)

    # Top title banner
    draw.text(
        (margin, margin + 8),
        f"Track 1 Inline Symbols Dual-Surface QC ({len(items)} icons | 48px / 24px / 18px | Parchment #E3D4AE vs Rosewood #2A1A12)",
        fill=(232, 217, 181),
        font=f_title,
    )

    y = margin + header_h
    for sec_name, sec_items in sections:
        draw.rectangle((margin, y, total_w - margin, y + sec_h - 4), fill=(52, 34, 24))
        draw.text((margin + 10, y + 5), f"{sec_name} ({len(sec_items)})", fill=(201, 162, 90), font=f_sec)
        y += sec_h

        for idx, (name, _path, img) in enumerate(sec_items):
            col = idx % cols
            row = idx // cols
            cx = margin + col * cell_w
            cy = y + row * cell_h

            # Cell card frame
            draw.rectangle((cx + 2, cy + 2, cx + cell_w - 4, cy + cell_h - 4), fill=(36, 26, 20), outline=(74, 54, 40))
            draw.text((cx + 8, cy + 4), name, fill=(238, 224, 192), font=f_lbl)

            # Swatch geometry: Left = Parchment #E3D4AE, Right = Rosewood #2A1A12
            sw_y0 = cy + 22
            sw_y1 = cy + cell_h - 8
            sw_h = sw_y1 - sw_y0
            sw_w = (cell_w - 18) // 2

            for s_idx, bg_col in enumerate((PARCHMENT_BG, ROSEWOOD_BG)):
                sx0 = cx + 6 + s_idx * (sw_w + 4)
                draw.rectangle((sx0, sw_y0, sx0 + sw_w, sw_y1), fill=bg_col)
                # Paste 48px, 24px, 18px side by side
                px_cursor = sx0 + 6
                for sz in (48, 24, 18):
                    scaled = img.resize((sz, sz), resample=Image.Resampling.LANCZOS)
                    py = sw_y0 + (sw_h - sz) // 2
                    sheet.paste(scaled, (px_cursor, py), scaled)
                    px_cursor += sz + 10

        rows = (len(sec_items) + cols - 1) // cols
        y += rows * cell_h + 10

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, format="PNG", optimize=True)


def main() -> int:
    SYMBOLS_DIR.mkdir(parents=True, exist_ok=True)
    UI_ICONS_DIR.mkdir(parents=True, exist_ok=True)

    items = build_all_icons()
    for _sec, _name, path, img in items:
        img.save(path, format="PNG", optimize=True)
        validate_png(path)

    build_qc_sheet(items, QC_SHEET_PATH)
    print(f"OK: Generated & verified {len(items)} 64x64 RGBA PNG icons (outer 2px border alpha == 0).")
    print(f"QC sheet: {QC_SHEET_PATH}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
