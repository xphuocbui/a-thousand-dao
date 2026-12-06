#!/usr/bin/env python3
"""Generate procedural grayscale ink/brushstroke starter VFX masks (WebP).

Pure Python (Pillow + math), deterministic seed, $0 cost, zero external APIs.
Produces 33 square 256x256 archetype/sigil/ward masks and 12 panoramic 512x256
Tier-3 Domain masks under assets/vfx/masks/base/.

Design invariants:
  - Pure #000000 black background and guaranteed >= 8% pure-black border margin.
  - High-contrast luminous white/silver anti-aliased silhouettes (2x supersampled).
  - Zero text/characters; expressive xianxia ink brushwork & sacred geometry.
"""

from __future__ import annotations

import hashlib
import math
import random
from pathlib import Path
from typing import Callable, Iterable, List, Sequence, Tuple

from PIL import Image, ImageChops, ImageDraw, ImageFilter

Point = Tuple[float, float]

REPO_ROOT = Path(__file__).resolve().parents[3]
OUT_DIR = REPO_ROOT / "assets" / "vfx" / "masks" / "base"

# 2x supersampling factor for crisp anti-aliased calligraphy and filigree
SS = 2


def _rng(name: str) -> random.Random:
    digest = hashlib.sha256(f"xianxia-vfx-mask-v1:{name}".encode("utf-8")).digest()
    return random.Random(int.from_bytes(digest[:8], "big"))


def _new_canvas(w: int, h: int) -> Tuple[Image.Image, ImageDraw.ImageDraw]:
    img = Image.new("L", (w * SS, h * SS), 0)
    return img, ImageDraw.Draw(img)


def _bezier(p0: Point, p1: Point, p2: Point, p3: Point, steps: int = 64) -> List[Point]:
    pts: List[Point] = []
    for i in range(steps + 1):
        t = i / steps
        u = 1.0 - t
        x = (u**3) * p0[0] + 3 * (u**2) * t * p1[0] + 3 * u * (t**2) * p2[0] + (t**3) * p3[0]
        y = (u**3) * p0[1] + 3 * (u**2) * t * p1[1] + 3 * u * (t**2) * p2[1] + (t**3) * p3[1]
        pts.append((x, y))
    return pts


def _quad_bezier(p0: Point, p1: Point, p2: Point, steps: int = 48) -> List[Point]:
    pts: List[Point] = []
    for i in range(steps + 1):
        t = i / steps
        u = 1.0 - t
        x = (u**2) * p0[0] + 2 * u * t * p1[0] + (t**2) * p2[0]
        y = (u**2) * p0[1] + 2 * u * t * p1[1] + (t**2) * p2[1]
        pts.append((x, y))
    return pts


def _tapered_ribbon(
    draw: ImageDraw.ImageDraw,
    pts: Sequence[Point],
    width_fn: Callable[[float], float],
    fill: int = 255,
) -> None:
    """Draw a smooth tapered ink brushstroke polygon along a polyline."""
    n = len(pts)
    if n < 2:
        return
    left: List[Point] = []
    right: List[Point] = []
    for i, (x, y) in enumerate(pts):
        t = i / (n - 1)
        if i == 0:
            dx, dy = pts[1][0] - x, pts[1][1] - y
        elif i == n - 1:
            dx, dy = x - pts[i - 1][0], y - pts[i - 1][1]
        else:
            dx, dy = pts[i + 1][0] - pts[i - 1][0], pts[i + 1][1] - pts[i - 1][1]
        length = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / length, dx / length
        w = max(0.0, width_fn(t))
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    poly = left + list(reversed(right))
    if len(poly) >= 3:
        draw.polygon(poly, fill=fill)


def _brush_stroke(
    draw: ImageDraw.ImageDraw,
    pts: Sequence[Point],
    max_half_w: float,
    rng: random.Random,
    peak_t: float = 0.45,
    core_fill: int = 255,
    bristles: int = 5,
    splatter: int = 10,
) -> None:
    """Draw a calligraphic stroke with tapered body, dry-brush wisps, and ink droplets."""
    def main_profile(t: float) -> float:
        if t <= peak_t:
            u = t / max(peak_t, 1e-4)
            return max_half_w * (math.sin(u * math.pi * 0.5) ** 1.15)
        u = (1.0 - t) / max(1.0 - peak_t, 1e-4)
        return max_half_w * (math.sin(u * math.pi * 0.5) ** 1.6)

    # Soft outer ink wash
    _tapered_ribbon(draw, pts, lambda t: main_profile(t) * 1.18, fill=int(core_fill * 0.58))
    # Crisp luminous core
    _tapered_ribbon(draw, pts, lambda t: main_profile(t) * 0.85, fill=core_fill)

    # Dry-brush parallel bristle wisps
    n = len(pts)
    for b in range(bristles):
        offset = rng.uniform(-1.35, 1.35) * max_half_w
        start_i = int(rng.uniform(0.05, 0.35) * (n - 1))
        end_i = int(rng.uniform(0.65, 0.98) * (n - 1))
        if end_i - start_i < 3:
            continue
        sub: List[Point] = []
        for i in range(start_i, end_i + 1):
            x, y = pts[i]
            j = min(i + 1, n - 1)
            k = max(i - 1, 0)
            dx, dy = pts[j][0] - pts[k][0], pts[j][1] - pts[k][1]
            length = math.hypot(dx, dy) or 1.0
            nx, ny = -dy / length, dx / length
            wobble = offset + math.sin(i * 0.35 + b) * (max_half_w * 0.14)
            sub.append((x + nx * wobble, y + ny * wobble))
        wisp_w = max_half_w * rng.uniform(0.08, 0.22)
        wisp_fill = int(core_fill * rng.uniform(0.45, 0.82))
        _tapered_ribbon(draw, sub, lambda t, ww=wisp_w: ww * math.sin(t * math.pi), fill=wisp_fill)

    # Ink splatter droplets along trajectory
    for _ in range(splatter):
        idx = rng.randint(int(n * 0.12), max(int(n * 0.92), 1))
        x, y = pts[idx]
        spread = max_half_w * rng.uniform(0.9, 2.4)
        ang = rng.uniform(0.0, math.tau)
        sx = x + math.cos(ang) * spread
        sy = y + math.sin(ang) * spread
        r = rng.uniform(1.5, 4.5) * SS * 0.5
        val = int(core_fill * rng.uniform(0.55, 0.95))
        draw.ellipse((sx - r, sy - r, sx + r, sy + r), fill=val)


def _draw_bolt(
    draw: ImageDraw.ImageDraw,
    p0: Point,
    p1: Point,
    width: float,
    jitter: float,
    segments: int,
    rng: random.Random,
    fill: int = 255,
    branches: int = 2,
) -> None:
    pts: List[Point] = [p0]
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    length = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / length, dx / length
    for i in range(1, segments):
        t = i / segments
        env = math.sin(t * math.pi)
        off = rng.uniform(-jitter, jitter) * env
        pts.append((p0[0] + dx * t + nx * off, p0[1] + dy * t + ny * off))
    pts.append(p1)
    _tapered_ribbon(draw, pts, lambda t: width * (0.45 + 0.55 * math.sin(t * math.pi)), fill=int(fill * 0.65))
    _tapered_ribbon(draw, pts, lambda t: width * 0.45 * (0.5 + 0.5 * math.sin(t * math.pi)), fill=fill)

    for _ in range(branches):
        if len(pts) < 4:
            break
        idx = rng.randint(1, len(pts) - 2)
        bx, by = pts[idx]
        ang = math.atan2(dy, dx) + rng.choice([-1, 1]) * rng.uniform(0.35, 0.85)
        blen = length * rng.uniform(0.22, 0.44)
        ep = (bx + math.cos(ang) * blen, by + math.sin(ang) * blen)
        _draw_bolt(draw, (bx, by), ep, width * 0.55, jitter * 0.48, max(3, segments // 2), rng, int(fill * 0.85), 0)


def _draw_sword(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    length: float,
    width: float,
    angle_rad: float,
    fill: int = 255,
) -> None:
    ca, sa = math.cos(angle_rad), math.sin(angle_rad)

    def xform(lx: float, ly: float) -> Point:
        return (cx + lx * ca - ly * sa, cy + lx * sa + ly * ca)

    # Blade body (pointing along +local_x)
    tip = xform(length * 0.55, 0)
    shoulder_l = xform(length * 0.36, -width * 0.52)
    shoulder_r = xform(length * 0.36, width * 0.52)
    base_l = xform(-length * 0.25, -width * 0.68)
    base_r = xform(-length * 0.25, width * 0.68)
    draw.polygon([tip, shoulder_r, base_r, base_l, shoulder_l], fill=int(fill * 0.85))
    # Bright center fuller ridge
    ridge = [xform(length * 0.52, 0), xform(-length * 0.22, -width * 0.16), xform(-length * 0.22, width * 0.16)]
    draw.polygon(ridge, fill=fill)
    # Crossguard
    g1 = xform(-length * 0.25, -width * 1.9)
    g2 = xform(-length * 0.30, -width * 1.4)
    g3 = xform(-length * 0.30, width * 1.4)
    g4 = xform(-length * 0.25, width * 1.9)
    draw.polygon([g1, g2, g3, g4], fill=fill)
    # Hilt & pommel
    h1 = xform(-length * 0.29, -width * 0.30)
    h2 = xform(-length * 0.48, -width * 0.26)
    h3 = xform(-length * 0.48, width * 0.26)
    h4 = xform(-length * 0.29, width * 0.30)
    draw.polygon([h1, h2, h3, h4], fill=int(fill * 0.78))
    px, py = xform(-length * 0.51, 0)
    pr = width * 0.45
    draw.ellipse((px - pr, py - pr, px + pr, py + pr), fill=fill)


def _draw_petal(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    angle: float,
    length: float,
    width: float,
    fill: int = 230,
    rim: int = 255,
) -> None:
    ca, sa = math.cos(angle), math.sin(angle)

    def xform(lx: float, ly: float) -> Point:
        return (cx + lx * ca - ly * sa, cy + lx * sa + ly * ca)

    steps = 16
    top_pts = []
    bot_pts = []
    for i in range(steps + 1):
        t = i / steps
        lx = t * length
        wy = width * math.sin(t * math.pi) * ((1.0 - t * 0.25) ** 0.7)
        top_pts.append(xform(lx, -wy))
        bot_pts.append(xform(lx, wy))
    poly = top_pts + list(reversed(bot_pts))
    draw.polygon(poly, fill=fill)
    draw.line(top_pts, fill=rim, width=max(2, SS))
    draw.line(bot_pts, fill=rim, width=max(2, SS))
    # Central vein
    draw.line([xform(length * 0.1, 0), xform(length * 0.85, 0)], fill=int(rim * 0.65), width=max(1, SS // 2))


def _draw_ring(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    r: float,
    width: int,
    fill: int = 255,
) -> None:
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), outline=fill, width=width)


def _draw_dashed_ring(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    r: float,
    segments: int,
    duty: float,
    width: int,
    fill: int = 230,
    phase: float = 0.0,
) -> None:
    step = 360.0 / segments
    for i in range(segments):
        a0 = i * step + phase
        a1 = a0 + step * duty
        draw.arc((cx - r, cy - r, cx + r, cy + r), start=a0, end=a1, fill=fill, width=width)


def _draw_star(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    r_outer: float,
    r_inner: float,
    points: int = 4,
    rot: float = 0.0,
    fill: int = 255,
) -> None:
    verts: List[Point] = []
    for i in range(points * 2):
        ang = rot + i * math.pi / points
        rad = r_outer if i % 2 == 0 else r_inner
        verts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
    draw.polygon(verts, fill=fill)


def _apply_glow_and_margin(
    img_hi: Image.Image,
    out_w: int,
    out_h: int,
    glow_radius: float = 4.0,
    glow_gain: float = 0.55,
    margin_frac: float = 0.085,
) -> Image.Image:
    """Composite luminous glow, downsample 2x with LANCZOS, and enforce >= 8% black border."""
    glow = img_hi.filter(ImageFilter.GaussianBlur(radius=glow_radius * SS))
    glow = glow.point(lambda p: min(255, int(p * glow_gain)))
    comp = ImageChops.lighter(img_hi, glow)
    small = comp.resize((out_w, out_h), Image.Resampling.LANCZOS)

    # Build strict >= 8% pure-black border mask with smooth feather from 8.5% -> 12.5%
    mx0 = int(math.ceil(out_w * margin_frac))
    my0 = int(math.ceil(out_h * margin_frac))
    mx1 = int(math.ceil(out_w * (margin_frac + 0.04)))
    my1 = int(math.ceil(out_h * (margin_frac + 0.04)))

    px = small.load()
    for y in range(out_h):
        dy = min(y, out_h - 1 - y)
        if dy < my0:
            fy = 0.0
        elif dy < my1:
            fy = (dy - my0) / max(1, my1 - my0)
        else:
            fy = 1.0
        for x in range(out_w):
            dx = min(x, out_w - 1 - x)
            if dx < mx0 or fy == 0.0:
                px[x, y] = 0
            elif dx < mx1 or fy < 1.0:
                fx = 1.0 if dx >= mx1 else (dx - mx0) / max(1, mx1 - mx0)
                f = fx * fy
                px[x, y] = int(px[x, y] * f)

    # Normalize peak contrast so the hottest core is crisp white (248..255)
    lo, hi = small.getextrema()
    if hi > 0 and hi < 245:
        scale = 252.0 / hi
        small = small.point(lambda v: min(255, int(v * scale)))
    return small


# =============================================================================
# 28 ARCHETYPE MASKS (256x256, rendered at 512x512)
# =============================================================================

def draw_single_slash(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    pts = _bezier((w * 0.14, h * 0.78), (w * 0.35, h * 0.56), (w * 0.62, h * 0.34), (w * 0.86, h * 0.18), 72)
    _brush_stroke(draw, pts, w * 0.055, rng, peak_t=0.46, core_fill=255, bristles=7, splatter=14)
    # Companion trailing air-shear arc
    pts2 = _bezier((w * 0.22, h * 0.82), (w * 0.44, h * 0.62), (w * 0.68, h * 0.42), (w * 0.84, h * 0.28), 56)
    _brush_stroke(draw, pts2, w * 0.018, rng, peak_t=0.52, core_fill=190, bristles=3, splatter=6)


def draw_cross_x_cleave(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    p1 = _bezier((w * 0.16, h * 0.20), (w * 0.40, h * 0.44), (w * 0.62, h * 0.60), (w * 0.84, h * 0.80), 64)
    p2 = _bezier((w * 0.84, h * 0.18), (w * 0.60, h * 0.42), (w * 0.40, h * 0.60), (w * 0.16, h * 0.82), 64)
    _brush_stroke(draw, p1, w * 0.048, rng, peak_t=0.48, core_fill=245, bristles=5, splatter=10)
    _brush_stroke(draw, p2, w * 0.050, rng, peak_t=0.50, core_fill=255, bristles=5, splatter=10)
    _draw_star(draw, w * 0.50, h * 0.50, w * 0.12, w * 0.028, points=4, rot=math.pi / 4, fill=255)


def draw_crescent_wave(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    outer = _bezier((w * 0.24, h * 0.16), (w * 0.78, h * 0.26), (w * 0.80, h * 0.74), (w * 0.24, h * 0.84), 72)
    _brush_stroke(draw, outer, w * 0.068, rng, peak_t=0.50, core_fill=255, bristles=8, splatter=14)
    inner = _bezier((w * 0.28, h * 0.25), (w * 0.64, h * 0.34), (w * 0.64, h * 0.66), (w * 0.28, h * 0.75), 56)
    _brush_stroke(draw, inner, w * 0.022, rng, peak_t=0.50, core_fill=195, bristles=4, splatter=8)


def draw_triple_flurry(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    specs = [
        ((w * 0.14, h * 0.42), (w * 0.46, h * 0.28), (w * 0.72, h * 0.22), (w * 0.86, h * 0.26), 0.032, 235),
        ((w * 0.14, h * 0.62), (w * 0.42, h * 0.48), (w * 0.68, h * 0.44), (w * 0.88, h * 0.46), 0.042, 255),
        ((w * 0.18, h * 0.80), (w * 0.48, h * 0.68), (w * 0.70, h * 0.64), (w * 0.84, h * 0.72), 0.030, 225),
    ]
    for p0, p1, p2, p3, mw, fill in specs:
        pts = _bezier(p0, p1, p2, p3, 56)
        _brush_stroke(draw, pts, w * mw, rng, peak_t=0.52, core_fill=fill, bristles=4, splatter=8)


def draw_spear_pierce(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cy = h * 0.50
    # Razor lance beam
    poly = [
        (w * 0.88, cy),
        (w * 0.64, cy - h * 0.075),
        (w * 0.70, cy - h * 0.024),
        (w * 0.14, cy - h * 0.014),
        (w * 0.14, cy + h * 0.014),
        (w * 0.70, cy + h * 0.024),
        (w * 0.64, cy + h * 0.075),
    ]
    draw.polygon(poly, fill=240)
    core = [(w * 0.87, cy), (w * 0.16, cy - h * 0.008), (w * 0.16, cy + h * 0.008)]
    draw.polygon(core, fill=255)
    # Sonic shock rings along thrust
    for rx, ry, x in [(0.026, 0.14, 0.58), (0.020, 0.10, 0.42), (0.015, 0.065, 0.28)]:
        draw.ellipse((w * (x - rx), cy - h * ry, w * (x + rx), cy + h * ry), outline=215, width=3 * SS)
    # Speed streaks
    for _ in range(8):
        sy = cy + rng.uniform(-0.16, 0.16) * h
        x0 = w * rng.uniform(0.16, 0.42)
        x1 = x0 + w * rng.uniform(0.18, 0.36)
        _tapered_ribbon(draw, [(x0, sy), (x1, sy)], lambda t: 2.5 * SS * math.sin(t * math.pi), fill=185)


def draw_sword_rain_barrage(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    angle = math.radians(66)
    positions = [
        (0.28, 0.30, 0.28, 0.026, 200),
        (0.46, 0.24, 0.32, 0.030, 235),
        (0.66, 0.28, 0.28, 0.026, 210),
        (0.32, 0.56, 0.34, 0.032, 245),
        (0.52, 0.52, 0.38, 0.036, 255),
        (0.72, 0.54, 0.30, 0.028, 225),
        (0.44, 0.74, 0.30, 0.028, 235),
        (0.64, 0.76, 0.26, 0.024, 195),
    ]
    for fx, fy, fl, fw, fill in positions:
        cx, cy = w * fx, h * fy
        # Rain streak behind sword
        dx, dy = math.cos(angle), math.sin(angle)
        p0 = (cx - dx * w * 0.18, cy - dy * h * 0.18)
        p1 = (cx + dx * w * 0.04, cy + dy * h * 0.04)
        _tapered_ribbon(draw, [p0, p1], lambda t: w * 0.008 * t, fill=int(fill * 0.65))
        _draw_sword(draw, cx, cy, w * fl, w * fw, angle, fill=fill)


def draw_giant_descending_blade(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx = w * 0.50
    # Massive vertical broadsword silhouette descending from heaven
    blade = [
        (cx, h * 0.87),
        (cx + w * 0.105, h * 0.70),
        (cx + w * 0.095, h * 0.28),
        (cx - w * 0.095, h * 0.28),
        (cx - w * 0.105, h * 0.70),
    ]
    draw.polygon(blade, fill=215)
    inner = [
        (cx, h * 0.85),
        (cx + w * 0.045, h * 0.68),
        (cx + w * 0.040, h * 0.30),
        (cx - w * 0.040, h * 0.30),
        (cx - w * 0.045, h * 0.68),
    ]
    draw.polygon(inner, fill=255)
    # Ornate winged guard
    guard = [
        (cx - w * 0.24, h * 0.27),
        (cx - w * 0.12, h * 0.32),
        (cx + w * 0.12, h * 0.32),
        (cx + w * 0.24, h * 0.27),
        (cx + w * 0.16, h * 0.24),
        (cx - w * 0.16, h * 0.24),
    ]
    draw.polygon(guard, fill=245)
    draw.rectangle((cx - w * 0.032, h * 0.14, cx + w * 0.032, h * 0.25), fill=220)
    draw.ellipse((cx - w * 0.048, h * 0.11, cx + w * 0.048, h * 0.17), fill=255)
    # Descending air-cleave shock arcs
    for sign in (-1, 1):
        pts = _bezier(
            (cx + sign * w * 0.14, h * 0.22),
            (cx + sign * w * 0.20, h * 0.48),
            (cx + sign * w * 0.18, h * 0.68),
            (cx + sign * w * 0.08, h * 0.84),
            48,
        )
        _brush_stroke(draw, pts, w * 0.018, rng, peak_t=0.6, core_fill=185, bristles=3, splatter=6)


def draw_palm_imprint_slam(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.55
    # Shockwave aura ring
    _draw_ring(draw, cx, h * 0.50, w * 0.36, 4 * SS, fill=145)
    _draw_dashed_ring(draw, cx, h * 0.50, w * 0.31, 12, 0.55, 3 * SS, fill=180)
    # Palm heel / center mound
    draw.ellipse((cx - w * 0.15, cy - h * 0.12, cx + w * 0.15, cy + h * 0.17), fill=235)
    draw.ellipse((cx - w * 0.10, cy - h * 0.07, cx + w * 0.10, cy + h * 0.11), fill=255)
    # Five fingers radiating upward in a martial palm strike silhouette
    fingers = [
        (-0.18, 0.02, -0.26, -0.10, 0.034),  # thumb
        (-0.11, -0.08, -0.14, -0.29, 0.031),  # index
        (-0.02, -0.11, -0.02, -0.34, 0.033),  # middle
        (0.07, -0.10, 0.09, -0.31, 0.031),   # ring
        (0.14, -0.05, 0.20, -0.22, 0.027),   # pinky
    ]
    for bx, by, tx, ty, fw in fingers:
        p0 = (cx + w * bx, cy + h * by)
        p1 = (cx + w * ((bx + tx) * 0.5), cy + h * ((by + ty) * 0.5))
        p2 = (cx + w * tx, cy + h * ty)
        pts = _quad_bezier(p0, p1, p2, 24)
        _tapered_ribbon(draw, pts, lambda t, r=w * fw: r * (0.95 - 0.25 * t), fill=245)
        draw.ellipse((p2[0] - w * fw * 0.7, p2[1] - w * fw * 0.7, p2[0] + w * fw * 0.7, p2[1] + w * fw * 0.7), fill=255)
    # Radial pressure cracks
    for i in range(10):
        ang = i * math.tau / 10.0 + 0.2
        p0 = (cx + math.cos(ang) * w * 0.28, h * 0.50 + math.sin(ang) * h * 0.28)
        p1 = (cx + math.cos(ang) * w * 0.39, h * 0.50 + math.sin(ang) * h * 0.39)
        _tapered_ribbon(draw, [p0, p1], lambda t: 3.0 * SS * (1.0 - t), fill=200)


def draw_chain_bind_pull(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Two intersecting diagonal spirit-iron chains
    for curve in [
        _bezier((w * 0.14, h * 0.78), (w * 0.38, h * 0.62), (w * 0.60, h * 0.42), (w * 0.86, h * 0.20), 28),
        _bezier((w * 0.16, h * 0.24), (w * 0.42, h * 0.38), (w * 0.58, h * 0.62), (w * 0.84, h * 0.78), 28),
    ]:
        for i in range(0, len(curve) - 2, 2):
            x0, y0 = curve[i]
            x1, y1 = curve[i + 2]
            cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
            ang = math.atan2(y1 - y0, x1 - x0)
            link_len = math.hypot(x1 - x0, y1 - y0) * 0.85
            link_w = w * (0.032 if (i // 2) % 2 == 0 else 0.018)
            ca, sa = math.cos(ang), math.sin(ang)
            pts_oval = []
            for k in range(20):
                th = k * math.tau / 20.0
                lx = math.cos(th) * link_len * 0.75
                ly = math.sin(th) * link_w
                pts_oval.append((cx + lx * ca - ly * sa, cy + lx * sa + ly * ca))
            pts_oval.append(pts_oval[0])
            draw.line(pts_oval, fill=245 if (i // 2) % 2 == 0 else 195, width=4 * SS)
    # Central binding lock ring
    _draw_ring(draw, w * 0.50, h * 0.50, w * 0.12, 5 * SS, fill=255)
    _draw_star(draw, w * 0.50, h * 0.50, w * 0.08, w * 0.03, points=4, fill=255)


def draw_lightning_pillar(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx = w * 0.50
    # Pillar aura beam
    _tapered_ribbon(draw, [(cx, h * 0.12), (cx, h * 0.88)], lambda t: w * (0.07 + 0.04 * math.sin(t * math.pi)), fill=110)
    # Primary central thunderbolt + 2 flanking arcs
    _draw_bolt(draw, (cx, h * 0.12), (cx, h * 0.88), w * 0.042, w * 0.075, 11, rng, fill=255, branches=4)
    _draw_bolt(draw, (cx - w * 0.06, h * 0.14), (cx - w * 0.04, h * 0.85), w * 0.018, w * 0.085, 9, rng, fill=215, branches=2)
    _draw_bolt(draw, (cx + w * 0.06, h * 0.14), (cx + w * 0.04, h * 0.85), w * 0.018, w * 0.085, 9, rng, fill=215, branches=2)
    # Impact ground flash ring
    draw.ellipse((cx - w * 0.24, h * 0.78, cx + w * 0.24, h * 0.88), outline=230, width=4 * SS)


def draw_chain_lightning_fork(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    origin = (w * 0.14, h * 0.50)
    targets = [(w * 0.86, h * 0.24), (w * 0.86, h * 0.50), (w * 0.84, h * 0.76)]
    for idx, tgt in enumerate(targets):
        bw = w * (0.034 if idx == 1 else 0.022)
        _draw_bolt(draw, origin, tgt, bw, w * 0.07, 9, rng, fill=255 if idx == 1 else 225, branches=2)
    _draw_star(draw, origin[0] + w * 0.04, origin[1], w * 0.10, w * 0.03, points=6, fill=255)


def draw_phoenix_sweep(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Sweeping double phoenix wing plumage arcs
    main = _bezier((w * 0.14, h * 0.72), (w * 0.34, h * 0.20), (w * 0.66, h * 0.18), (w * 0.86, h * 0.52), 72)
    _brush_stroke(draw, main, w * 0.056, rng, peak_t=0.45, core_fill=255, bristles=8, splatter=12)
    # Feather plumes fanning outward from wing crest
    for i in range(7):
        t = 0.25 + i * 0.095
        idx = int(t * (len(main) - 1))
        bx, by = main[idx]
        ang = -math.pi * 0.65 + i * 0.22
        flen = w * (0.20 + 0.06 * math.sin(i * 0.6))
        p1 = (bx + math.cos(ang) * flen * 0.55, by + math.sin(ang) * flen * 0.55 - h * 0.04)
        p2 = (bx + math.cos(ang) * flen, by + math.sin(ang) * flen)
        fpts = _quad_bezier((bx, by), p1, p2, 24)
        _tapered_ribbon(draw, fpts, lambda u: w * 0.022 * math.sin(u * math.pi), fill=235)
    # Trailing tail ribbon
    tail = _bezier((w * 0.18, h * 0.78), (w * 0.44, h * 0.68), (w * 0.66, h * 0.76), (w * 0.84, h * 0.66), 56)
    _brush_stroke(draw, tail, w * 0.026, rng, peak_t=0.40, core_fill=215, bristles=5, splatter=10)


def draw_tidal_surge(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Curling Great Wave crest with swirling foam tendrils
    wave1 = _bezier((w * 0.14, h * 0.76), (w * 0.32, h * 0.22), (w * 0.72, h * 0.14), (w * 0.76, h * 0.46), 72)
    _brush_stroke(draw, wave1, w * 0.064, rng, peak_t=0.48, core_fill=255, bristles=9, splatter=18)
    # Inner curling spiral crest
    curl = _bezier((w * 0.76, h * 0.46), (w * 0.76, h * 0.60), (w * 0.58, h * 0.60), (w * 0.58, h * 0.45), 36)
    _brush_stroke(draw, curl, w * 0.032, rng, peak_t=0.35, core_fill=240, bristles=4, splatter=8)
    # Under-swell wave
    wave2 = _bezier((w * 0.16, h * 0.84), (w * 0.42, h * 0.66), (w * 0.68, h * 0.76), (w * 0.86, h * 0.64), 56)
    _brush_stroke(draw, wave2, w * 0.036, rng, peak_t=0.50, core_fill=200, bristles=6, splatter=10)


def draw_ice_lance_shatter(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    # Faceted crystalline ice lance shards radiating dynamically
    shards = [
        (-0.34, 0.20, 0.38, -0.22, 0.055, 255),
        (-0.22, -0.18, 0.30, 0.12, 0.036, 225),
        (-0.18, 0.30, 0.26, -0.32, 0.032, 215),
    ]
    for x0, y0, x1, y1, sw, fill in shards:
        p0 = (cx + w * x0, cy + h * y0)
        p1 = (cx + w * x1, cy + h * y1)
        mx, my = (p0[0] + p1[0]) * 0.5, (p0[1] + p1[1]) * 0.5
        ang = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
        nx, ny = -math.sin(ang), math.cos(ang)
        poly = [p1, (mx + nx * w * sw, my + ny * h * sw), p0, (mx - nx * w * sw, my - ny * h * sw)]
        draw.polygon(poly, fill=fill)
    # Six-fold frost star core & flying crystalline splinters
    _draw_star(draw, cx, cy, w * 0.16, w * 0.04, points=6, rot=0.1, fill=255)
    for i in range(12):
        ang = i * math.tau / 12.0 + rng.uniform(-0.15, 0.15)
        dist = w * rng.uniform(0.22, 0.37)
        sx, sy = cx + math.cos(ang) * dist, cy + math.sin(ang) * dist
        sl = w * rng.uniform(0.03, 0.065)
        sw = sl * 0.32
        ca, sa = math.cos(ang), math.sin(ang)
        tri = [
            (sx + ca * sl, sy + sa * sl),
            (sx - sa * sw, sy + ca * sw),
            (sx - ca * sl * 0.5, sy - sa * sl * 0.5),
            (sx + sa * sw, sy - ca * sw),
        ]
        draw.polygon(tri, fill=rng.randint(180, 250))


def draw_vine_snare_bloom(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    # Three spiraling thorny vine tendrils wrapping inward
    for k in range(3):
        base_ang = k * math.tau / 3.0
        pts: List[Point] = []
        for i in range(48):
            t = i / 47.0
            ang = base_ang + t * math.pi * 1.45
            rad = w * (0.37 * (1.0 - t * 0.72))
            pts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
        _tapered_ribbon(draw, pts, lambda t: w * 0.024 * (1.0 - 0.55 * t), fill=235)
        # Leaves & thorns along vine
        for i in range(6, 42, 8):
            vx, vy = pts[i]
            ang = base_ang + (i / 47.0) * math.pi * 1.45 + 0.85
            _draw_petal(draw, vx, vy, ang, w * 0.095, w * 0.032, fill=210, rim=255)
    # Central blooming blossom
    for p in range(6):
        _draw_petal(draw, cx, cy, p * math.tau / 6.0, w * 0.14, w * 0.052, fill=235, rim=255)
    draw.ellipse((cx - w * 0.04, cy - h * 0.04, cx + w * 0.04, cy + h * 0.04), fill=255)


def draw_meteor_stone_drop(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Fiery/earthen descent streaks from upper-left to lower-right
    for off_x, off_y, mw, fl in [(-0.08, -0.05, 0.032, 190), (0.0, 0.0, 0.052, 230), (0.08, 0.05, 0.028, 185)]:
        pts = _bezier(
            (w * (0.16 + off_x), h * (0.16 + off_y)),
            (w * (0.34 + off_x), h * (0.32 + off_y)),
            (w * (0.50 + off_x), h * (0.48 + off_y)),
            (w * (0.64 + off_x), h * (0.64 + off_y)),
            40,
        )
        _brush_stroke(draw, pts, w * mw, rng, peak_t=0.82, core_fill=fl, bristles=4, splatter=8)
    # Faceted boulder core at impact head
    cx, cy = w * 0.62, h * 0.64
    verts = []
    for i in range(9):
        ang = i * math.tau / 9.0
        rad = w * rng.uniform(0.13, 0.19)
        verts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
    draw.polygon(verts, fill=245)
    inner_verts = [(cx + (vx - cx) * 0.58, cy + (vy - cy) * 0.58) for vx, vy in verts]
    draw.polygon(inner_verts, fill=255)
    # Impact shock arc below boulder
    draw.arc((cx - w * 0.24, cy + h * 0.06, cx + w * 0.24, cy + h * 0.22), 0, 180, fill=225, width=4 * SS)


def draw_gale_vortex(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    for arm in range(4):
        base_ang = arm * math.tau / 4.0
        pts: List[Point] = []
        for i in range(60):
            t = i / 59.0
            ang = base_ang + t * math.pi * 1.9
            rad = w * (0.06 + 0.33 * t)
            pts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
        _brush_stroke(draw, pts, w * 0.028, rng, peak_t=0.58, core_fill=245 if arm % 2 == 0 else 205, bristles=4, splatter=7)
    _draw_ring(draw, cx, cy, w * 0.08, 4 * SS, fill=255)


def draw_eclipse_shadow_tear(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    # Luminous corona ring around black eclipsed sun
    _draw_ring(draw, cx, cy, w * 0.26, 8 * SS, fill=235)
    _draw_ring(draw, cx, cy, w * 0.28, 3 * SS, fill=165)
    # Jagged space-tear rift slashing diagonally across the eclipse
    rift = _bezier((w * 0.14, h * 0.80), (w * 0.38, h * 0.56), (w * 0.62, h * 0.44), (w * 0.86, h * 0.20), 64)
    _brush_stroke(draw, rift, w * 0.052, rng, peak_t=0.50, core_fill=255, bristles=7, splatter=14)
    # Dark eclipse void carved cleanly inside ring (leaving bright corona + bright rift intact)
    draw.ellipse((cx - w * 0.19, cy - h * 0.19, cx + w * 0.19, cy + h * 0.19), fill=0)
    # Re-draw razor bright rift core across the void
    _tapered_ribbon(draw, rift, lambda t: w * 0.026 * math.sin(t * math.pi), fill=255)


def draw_starlight_constellation_drop(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Big Dipper / Seven-Star Xianxia constellation geometry + descending starlight beams
    stars = [
        (0.22, 0.26, 0.055),
        (0.36, 0.22, 0.048),
        (0.49, 0.30, 0.052),
        (0.58, 0.44, 0.075),
        (0.75, 0.42, 0.055),
        (0.78, 0.62, 0.052),
        (0.56, 0.68, 0.062),
    ]
    # Connecting silk starlight threads
    for i in range(len(stars) - 1):
        p0 = (w * stars[i][0], h * stars[i][1])
        p1 = (w * stars[i + 1][0], h * stars[i + 1][1])
        draw.line([p0, p1], fill=170, width=3 * SS)
    draw.line([(w * stars[6][0], h * stars[6][1]), (w * stars[3][0], h * stars[3][1])], fill=150, width=2 * SS)
    # Descending light shafts
    for fx, fy, sr in stars:
        sx, sy = w * fx, h * fy
        _tapered_ribbon(draw, [(sx, sy), (sx, min(h * 0.86, sy + h * 0.22))], lambda t: w * 0.012 * (1.0 - t), fill=145)
        _draw_star(draw, sx, sy, w * sr, w * sr * 0.26, points=4, fill=255)
        draw.ellipse((sx - w * 0.015, sy - h * 0.015, sx + w * 0.015, sy + h * 0.015), fill=255)


def draw_bagua_array_lock(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    _draw_ring(draw, cx, cy, w * 0.37, 4 * SS, fill=235)
    _draw_ring(draw, cx, cy, w * 0.22, 3 * SS, fill=215)
    # Outer octagon
    oct_pts = [
        (cx + math.cos(i * math.tau / 8.0 + math.pi / 8.0) * w * 0.35,
         cy + math.sin(i * math.tau / 8.0 + math.pi / 8.0) * h * 0.35)
        for i in range(8)
    ]
    draw.polygon(oct_pts, outline=250, width=3 * SS)
    # Eight geometric trigram bar clusters (pure abstract bars, zero text)
    patterns = [(1, 1, 1), (0, 0, 0), (1, 0, 1), (0, 1, 0), (1, 1, 0), (0, 1, 1), (1, 0, 0), (0, 0, 1)]
    for i, pat in enumerate(patterns):
        ang = i * math.tau / 8.0
        ca, sa = math.cos(ang), math.sin(ang)
        tx, ty = -sa, ca
        for row, solid in enumerate(pat):
            r = w * (0.255 + row * 0.028)
            bx, by = cx + ca * r, cy + sa * r
            half = w * 0.048
            if solid:
                p0 = (bx - tx * half, by - ty * half)
                p1 = (bx + tx * half, by + ty * half)
                draw.line([p0, p1], fill=255, width=3 * SS)
            else:
                gap = w * 0.014
                draw.line([(bx - tx * half, by - ty * half), (bx - tx * gap, by - ty * gap)], fill=245, width=3 * SS)
                draw.line([(bx + tx * gap, by + ty * gap), (bx + tx * half, by + ty * half)], fill=245, width=3 * SS)
    # Inner geometric Yin-Yang swirl (abstract arcs)
    _draw_ring(draw, cx, cy, w * 0.13, 4 * SS, fill=255)
    draw.arc((cx - w * 0.065, cy - h * 0.13, cx + w * 0.065, cy), 270, 90, fill=255, width=4 * SS)
    draw.arc((cx - w * 0.065, cy, cx + w * 0.065, cy + h * 0.13), 90, 270, fill=255, width=4 * SS)
    draw.ellipse((cx - w * 0.022, cy - h * 0.085, cx + w * 0.022, cy - h * 0.041), fill=255)
    draw.ellipse((cx - w * 0.022, cy + h * 0.041, cx + w * 0.022, cy + h * 0.085), fill=255)


def draw_calligraphy_talisman_stamp(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Tall ornate talisman seal slip with abstract geometric knotwork (zero readable text)
    x0, y0, x1, y1 = w * 0.28, h * 0.14, w * 0.72, h * 0.86
    draw.rectangle((x0, y0, x1, y1), outline=245, width=5 * SS)
    draw.rectangle((x0 + w * 0.03, y0 + h * 0.03, x1 - w * 0.03, y1 - h * 0.03), outline=195, width=2 * SS)
    # Top three cloud-crest peaks
    for px in (0.39, 0.50, 0.61):
        draw.arc((w * (px - 0.05), h * 0.20, w * (px + 0.05), h * 0.28), 180, 360, fill=255, width=4 * SS)
    # Abstract winding Taoist lightning-ribbon sigil inside talisman
    ribbon = _bezier((w * 0.50, h * 0.27), (w * 0.34, h * 0.40), (w * 0.66, h * 0.52), (w * 0.42, h * 0.64), 48)
    _brush_stroke(draw, ribbon, w * 0.022, rng, peak_t=0.5, core_fill=255, bristles=3, splatter=5)
    ribbon2 = _bezier((w * 0.42, h * 0.64), (w * 0.62, h * 0.68), (w * 0.58, h * 0.76), (w * 0.50, h * 0.80), 32)
    _brush_stroke(draw, ribbon2, w * 0.020, rng, peak_t=0.4, core_fill=245, bristles=3, splatter=4)
    # Horizontal binding cross-bars (pure geometry)
    for fy in (0.37, 0.50, 0.61):
        draw.line([(w * 0.36, h * fy), (w * 0.64, h * fy)], fill=230, width=4 * SS)
    # Corner radiant sparks
    for cx, cy in [(x0, y0), (x1, y0), (x0, y1), (x1, y1)]:
        _draw_star(draw, cx, cy, w * 0.05, w * 0.015, points=4, fill=255)


def draw_guqin_acoustic_ripples(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cy = h * 0.50
    # Plucked vibrating zither strings across center
    for i, off in enumerate((-0.09, -0.045, 0.0, 0.045, 0.09)):
        pts = []
        amp = h * (0.045 - abs(off) * 0.25)
        for s in range(48):
            t = s / 47.0
            x = w * (0.14 + 0.72 * t)
            y = cy + h * off + math.sin(t * math.pi * (3 + i % 2)) * amp * math.sin(t * math.pi)
            pts.append((x, y))
        _tapered_ribbon(draw, pts, lambda t: 2.2 * SS * (0.5 + 0.5 * math.sin(t * math.pi)), fill=245 if i == 2 else 195)
    # Concentric sonic wave arcs expanding outward
    for r, fill, wd in [(0.14, 255, 4), (0.23, 225, 4), (0.32, 185, 3), (0.38, 135, 2)]:
        draw.arc((w * (0.5 - r), h * (0.5 - r), w * (0.5 + r), h * (0.5 + r)), -55, 55, fill=fill, width=wd * SS)
        draw.arc((w * (0.5 - r), h * (0.5 - r), w * (0.5 + r), h * (0.5 + r)), 125, 235, fill=fill, width=wd * SS)


def draw_bell_shockwave_toll(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    # Concentric bronze-bell shock rings
    for r, fill, wd in [(0.37, 175, 4), (0.29, 220, 5), (0.21, 255, 5)]:
        _draw_ring(draw, cx, cy, w * r, wd * SS, fill=fill)
    # Iconic ancient temple bell silhouette in the center
    bell = [
        (cx - w * 0.05, h * 0.27),
        (cx + w * 0.05, h * 0.27),
        (cx + w * 0.11, h * 0.42),
        (cx + w * 0.15, h * 0.64),
        (cx + w * 0.17, h * 0.68),
        (cx - w * 0.17, h * 0.68),
        (cx - w * 0.15, h * 0.64),
        (cx - w * 0.11, h * 0.42),
    ]
    draw.polygon(bell, fill=240)
    # Decorative bell ribs (cut slightly darker for relief)
    for fy in (0.44, 0.56):
        draw.line([(cx - w * 0.11, h * fy), (cx + w * 0.11, h * fy)], fill=120, width=3 * SS)
    # Top dragon-loop crown
    draw.arc((cx - w * 0.045, h * 0.21, cx + w * 0.045, h * 0.30), 180, 360, fill=255, width=4 * SS)
    # Clapper impact flash at bottom lip
    _draw_star(draw, cx, h * 0.68, w * 0.07, w * 0.02, points=4, fill=255)


def draw_soul_lantern_drain(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.46
    # Ornate hanging soul lantern body
    draw.polygon(
        [(cx - w * 0.08, h * 0.22), (cx + w * 0.08, h * 0.22), (cx + w * 0.13, h * 0.44),
         (cx + w * 0.09, h * 0.64), (cx - w * 0.09, h * 0.64), (cx - w * 0.13, h * 0.44)],
        fill=220,
    )
    draw.ellipse((cx - w * 0.055, cy - h * 0.08, cx + w * 0.055, cy + h * 0.08), fill=255)
    # Top cap & bottom tassel
    draw.rectangle((cx - w * 0.11, h * 0.19, cx + w * 0.11, h * 0.23), fill=250)
    draw.rectangle((cx - w * 0.09, h * 0.64, cx + w * 0.09, h * 0.67), fill=250)
    draw.line([(cx, h * 0.67), (cx, h * 0.82)], fill=225, width=4 * SS)
    # Draining ghostly soul-wisp ribbons spiraling into the lantern
    for sign in (-1, 1):
        wisp = _bezier(
            (cx + sign * w * 0.35, h * (0.30 if sign < 0 else 0.72)),
            (cx + sign * w * 0.28, h * 0.50),
            (cx + sign * w * 0.18, h * 0.38),
            (cx + sign * w * 0.06, cy),
            48,
        )
        _brush_stroke(draw, wisp, w * 0.028, rng, peak_t=0.35, core_fill=235, bristles=4, splatter=8)


def draw_blood_lotus_burst(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    # Outer 8 lotus petals
    for i in range(8):
        ang = i * math.tau / 8.0
        _draw_petal(draw, cx, cy, ang, w * 0.36, w * 0.085, fill=195, rim=245)
    # Inner 8 rotated luminous petals
    for i in range(8):
        ang = i * math.tau / 8.0 + math.pi / 8.0
        _draw_petal(draw, cx, cy, ang, w * 0.25, w * 0.065, fill=240, rim=255)
    # Radiant stamen burst & floating crimson droplets
    draw.ellipse((cx - w * 0.06, cy - h * 0.06, cx + w * 0.06, cy + h * 0.06), fill=255)
    for i in range(14):
        ang = i * math.tau / 14.0 + rng.uniform(-0.1, 0.1)
        r = w * rng.uniform(0.32, 0.39)
        px, py = cx + math.cos(ang) * r, cy + math.sin(ang) * r
        rad = rng.uniform(2.5, 5.5) * SS * 0.5
        draw.ellipse((px - rad, py - rad, px + rad, py + rad), fill=230)


def draw_spirit_beast_swoop(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Three savage sweeping beast-claw/fang arcs ripping diagonally
    offsets = [(-0.09, -0.08, 0.032, 225), (0.0, 0.0, 0.044, 255), (0.09, 0.08, 0.032, 225)]
    for ox, oy, mw, fill in offsets:
        pts = _bezier(
            (w * (0.16 + ox), h * (0.28 + oy)),
            (w * (0.42 + ox), h * (0.34 + oy)),
            (w * (0.64 + ox), h * (0.50 + oy)),
            (w * (0.80 + ox), h * (0.76 + oy)),
            56,
        )
        _brush_stroke(draw, pts, w * mw, rng, peak_t=0.45, core_fill=fill, bristles=5, splatter=9)
    # Sweeping spirit-wing silhouette crest behind claws
    wing = _bezier((w * 0.16, h * 0.68), (w * 0.30, h * 0.20), (w * 0.64, h * 0.18), (w * 0.84, h * 0.34), 56)
    _brush_stroke(draw, wing, w * 0.024, rng, peak_t=0.40, core_fill=180, bristles=4, splatter=6)


def draw_insect_swarm_cloud(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    # Swirling misty cloud ribbon
    for k in range(2):
        pts = _bezier(
            (w * 0.16, h * (0.62 - k * 0.18)),
            (w * 0.38, h * (0.28 + k * 0.30)),
            (w * 0.64, h * (0.70 - k * 0.30)),
            (w * 0.84, h * (0.36 + k * 0.18)),
            48,
        )
        _tapered_ribbon(draw, pts, lambda t: w * 0.035 * math.sin(t * math.pi), fill=115)
    # 34 crisp buzzing spirit-insect silhouettes (winged diamond + pair of wings)
    for i in range(34):
        ang = rng.uniform(0, math.tau)
        rad = w * (rng.random() ** 0.65) * 0.34
        ix = cx + math.cos(ang) * rad
        iy = cy + math.sin(ang) * rad
        heading = rng.uniform(-0.8, 0.4)
        sz = w * rng.uniform(0.016, 0.034)
        fill = rng.randint(185, 255)
        ca, sa = math.cos(heading), math.sin(heading)
        # Body
        body = [
            (ix + ca * sz, iy + sa * sz),
            (ix - sa * sz * 0.35, iy + ca * sz * 0.35),
            (ix - ca * sz, iy - sa * sz),
            (ix + sa * sz * 0.35, iy - ca * sz * 0.35),
        ]
        draw.polygon(body, fill=fill)
        # Wing pair
        for sgn in (-1, 1):
            wx = ix + (-sa * sgn) * sz * 0.9 - ca * sz * 0.15
            wy = iy + (ca * sgn) * sz * 0.9 - sa * sz * 0.15
            wr = sz * 0.55
            draw.ellipse((wx - wr, wy - wr * 0.65, wx + wr, wy + wr * 0.65), fill=int(fill * 0.82))


def draw_mirror_reflect_prism(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    # Faceted octagonal bronze-crystal spirit mirror
    outer = [(cx + math.cos(i * math.tau / 8.0) * w * 0.34, cy + math.sin(i * math.tau / 8.0) * h * 0.34) for i in range(8)]
    mid = [(cx + math.cos(i * math.tau / 8.0 + math.pi / 8.0) * w * 0.24, cy + math.sin(i * math.tau / 8.0 + math.pi / 8.0) * h * 0.24) for i in range(8)]
    draw.polygon(outer, outline=245, width=5 * SS)
    draw.polygon(mid, outline=210, width=3 * SS)
    # Prism facet rays from center to vertices
    for vx, vy in outer:
        draw.line([(cx, cy), (vx, vy)], fill=175, width=2 * SS)
    # Refracted luminous light-beam bounce
    _tapered_ribbon(draw, [(w * 0.14, h * 0.36), (cx, cy)], lambda t: w * 0.022 * (0.4 + 0.6 * t), fill=235)
    _tapered_ribbon(draw, [(cx, cy), (w * 0.86, h * 0.26)], lambda t: w * 0.026 * (1.0 - 0.5 * t), fill=255)
    _tapered_ribbon(draw, [(cx, cy), (w * 0.84, h * 0.70)], lambda t: w * 0.018 * (1.0 - 0.5 * t), fill=215)
    _draw_star(draw, cx, cy, w * 0.15, w * 0.04, points=4, fill=255)


# =============================================================================
# 5 UTILITY & WARD MANDALA MASKS (256x256)
# =============================================================================

def draw_cast_sigil_01(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    _draw_ring(draw, cx, cy, w * 0.36, 4 * SS, fill=240)
    _draw_dashed_ring(draw, cx, cy, w * 0.30, 16, 0.55, 3 * SS, fill=200)
    _draw_ring(draw, cx, cy, w * 0.22, 3 * SS, fill=245)
    # Interlocking sacred star hexagram
    for rot in (0.0, math.pi / 3.0):
        tri = [(cx + math.cos(rot + i * math.tau / 3.0) * w * 0.33, cy + math.sin(rot + i * math.tau / 3.0) * h * 0.33) for i in range(3)]
        draw.polygon(tri, outline=250, width=3 * SS)
    _draw_star(draw, cx, cy, w * 0.13, w * 0.045, points=6, fill=255)


def draw_impact_burst_01(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    cx, cy = w * 0.50, h * 0.50
    # Explosive radial ink-spark rays
    for i in range(18):
        ang = i * math.tau / 18.0 + rng.uniform(-0.08, 0.08)
        r0 = w * rng.uniform(0.05, 0.10)
        r1 = w * (0.37 if i % 3 == 0 else rng.uniform(0.22, 0.33))
        p0 = (cx + math.cos(ang) * r0, cy + math.sin(ang) * r0)
        p1 = (cx + math.cos(ang) * r1, cy + math.sin(ang) * r1)
        bw = w * (0.024 if i % 3 == 0 else 0.013)
        _tapered_ribbon(draw, [p0, p1], lambda t, b=bw: b * (1.0 - t), fill=255 if i % 2 == 0 else 215)
    _draw_star(draw, cx, cy, w * 0.16, w * 0.07, points=8, fill=255)
    _draw_ring(draw, cx, cy, w * 0.21, 3 * SS, fill=190)


def draw_ward_mandala_01(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    """8-fold Lotus & Sacred Knot Ward Mandala (open center to frame portraits)."""
    cx, cy = w * 0.50, h * 0.50
    _draw_ring(draw, cx, cy, w * 0.39, 5 * SS, fill=255)
    _draw_ring(draw, cx, cy, w * 0.35, 2 * SS, fill=195)
    _draw_dashed_ring(draw, cx, cy, w * 0.31, 16, 0.62, 4 * SS, fill=235)
    _draw_ring(draw, cx, cy, w * 0.26, 3 * SS, fill=215)
    # 8 lotus crest finials around perimeter
    for i in range(8):
        ang = i * math.tau / 8.0
        px = cx + math.cos(ang) * w * 0.27
        py = cy + math.sin(ang) * h * 0.27
        _draw_petal(draw, px, py, ang, w * 0.115, w * 0.042, fill=210, rim=255)
        nx = cx + math.cos(ang + math.pi / 8.0) * w * 0.35
        ny = cy + math.sin(ang + math.pi / 8.0) * h * 0.35
        _draw_star(draw, nx, ny, w * 0.032, w * 0.012, points=4, fill=255)


def draw_ward_mandala_02(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    """12-fold Celestial Astrolabe / Bell-Script Ward Mandala."""
    cx, cy = w * 0.50, h * 0.50
    _draw_ring(draw, cx, cy, w * 0.39, 4 * SS, fill=245)
    _draw_dashed_ring(draw, cx, cy, w * 0.355, 24, 0.50, 3 * SS, fill=215)
    _draw_ring(draw, cx, cy, w * 0.28, 4 * SS, fill=255)
    _draw_ring(draw, cx, cy, w * 0.24, 2 * SS, fill=175)
    # 12 radial bronze spokes & diamond nodes between inner and outer rings
    for i in range(12):
        ang = i * math.tau / 12.0
        p0 = (cx + math.cos(ang) * w * 0.24, cy + math.sin(ang) * h * 0.24)
        p1 = (cx + math.cos(ang) * w * 0.39, cy + math.sin(ang) * h * 0.39)
        draw.line([p0, p1], fill=225, width=3 * SS)
        mx = cx + math.cos(ang + math.pi / 12.0) * w * 0.33
        my = cy + math.sin(ang + math.pi / 12.0) * h * 0.33
        _draw_star(draw, mx, my, w * 0.036, w * 0.016, points=4, rot=ang, fill=255)


def draw_ward_mandala_03(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    """6-fold Crystalline Tortoise-Shell / Hexagonal Bastion Ward Mandala."""
    cx, cy = w * 0.50, h * 0.50
    for r, rot, wd, fill in [(0.39, 0.0, 5, 255), (0.35, math.pi / 6.0, 3, 220), (0.28, 0.0, 4, 245)]:
        pts = [(cx + math.cos(rot + i * math.tau / 6.0) * w * r, cy + math.sin(rot + i * math.tau / 6.0) * h * r) for i in range(6)]
        draw.polygon(pts, outline=fill, width=wd * SS)
    _draw_dashed_ring(draw, cx, cy, w * 0.32, 12, 0.65, 3 * SS, fill=200)
    # Corner crystalline shield crests
    for i in range(6):
        ang = i * math.tau / 6.0
        vx = cx + math.cos(ang) * w * 0.34
        vy = cy + math.sin(ang) * h * 0.34
        _draw_star(draw, vx, vy, w * 0.048, w * 0.020, points=6, rot=ang, fill=255)


# =============================================================================
# 12 PANORAMIC TIER-3 DOMAIN MASKS (512x256, rendered at 1024x512)
# =============================================================================

def draw_domain_fire(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Sweeping inferno plumes & giant rising phoenix flame wings across panorama
    for i in range(11):
        fx = 0.14 + i * 0.072
        base = (w * fx, h * 0.86)
        ctrl1 = (w * (fx + rng.uniform(-0.06, 0.06)), h * rng.uniform(0.45, 0.65))
        ctrl2 = (w * (fx + rng.uniform(-0.08, 0.08)), h * rng.uniform(0.24, 0.44))
        tip = (w * (fx + rng.uniform(-0.05, 0.05)), h * rng.uniform(0.14, 0.34))
        pts = _bezier(base, ctrl1, ctrl2, tip, 48)
        _brush_stroke(draw, pts, h * rng.uniform(0.045, 0.085), rng, peak_t=0.32, core_fill=235, bristles=5, splatter=7)
    # Radiant solar-flame crest in upper center
    _draw_ring(draw, w * 0.50, h * 0.46, h * 0.28, 6 * SS, fill=255)
    for sgn in (-1, 1):
        wing = _bezier((w * 0.50, h * 0.52), (w * (0.50 + sgn * 0.18), h * 0.22), (w * (0.50 + sgn * 0.32), h * 0.24), (w * (0.50 + sgn * 0.40), h * 0.46), 56)
        _brush_stroke(draw, wing, h * 0.068, rng, peak_t=0.45, core_fill=255, bristles=6, splatter=10)


def draw_domain_water(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Twin surging ocean tidal waves curling toward center + moon reflection
    for sgn in (-1, 1):
        w1 = _bezier(
            (w * (0.50 + sgn * 0.42), h * 0.82),
            (w * (0.50 + sgn * 0.28), h * 0.18),
            (w * (0.50 + sgn * 0.08), h * 0.18),
            (w * (0.50 + sgn * 0.04), h * 0.46),
            64,
        )
        _brush_stroke(draw, w1, h * 0.085, rng, peak_t=0.46, core_fill=255, bristles=8, splatter=14)
    # Layered horizontal rolling sea swells
    for row in range(4):
        fy = 0.56 + row * 0.09
        pts = []
        for s in range(64):
            t = s / 63.0
            x = w * (0.10 + 0.80 * t)
            y = h * fy + math.sin(t * math.tau * 2.5 + row) * h * 0.04
            pts.append((x, y))
        _tapered_ribbon(draw, pts, lambda t: h * 0.025 * math.sin(t * math.pi), fill=175 + row * 18)


def draw_domain_wood(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Towering ancient sacred tree canopy & sprawling boughs with blooming petals
    for sgn in (-1, 1):
        bough = _bezier(
            (w * (0.50 + sgn * 0.38), h * 0.84),
            (w * (0.50 + sgn * 0.24), h * 0.50),
            (w * (0.50 + sgn * 0.16), h * 0.24),
            (w * (0.50 + sgn * 0.02), h * 0.28),
            56,
        )
        _brush_stroke(draw, bough, h * 0.055, rng, peak_t=0.25, core_fill=230, bristles=5, splatter=6)
        # Hanging vine tendrils
        for k in range(5):
            vx = w * (0.50 + sgn * (0.08 + k * 0.065))
            vpts = _quad_bezier((vx, h * 0.24), (vx + sgn * w * 0.02, h * 0.52), (vx - sgn * w * 0.01, h * 0.78), 32)
            _tapered_ribbon(draw, vpts, lambda t: h * 0.014 * (1.0 - 0.6 * t), fill=195)
    # Drifting spirit-blossom petals across panorama
    for _ in range(28):
        px = w * rng.uniform(0.14, 0.86)
        py = h * rng.uniform(0.18, 0.80)
        _draw_petal(draw, px, py, rng.uniform(0, math.tau), h * rng.uniform(0.06, 0.12), h * 0.032, fill=215, rim=255)


def draw_domain_metal(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Ten-Thousand-Sword Array: radiating fan of floating swords framing the arena
    cx, cy = w * 0.50, h * 0.85
    for i in range(13):
        ang = -math.pi * 0.88 + i * (math.pi * 0.76 / 12.0)
        dist = h * (0.55 if i % 2 == 0 else 0.42)
        sx = cx + math.cos(ang) * dist * 1.45
        sy = cy + math.sin(ang) * dist
        _draw_sword(draw, sx, sy, h * (0.42 if i == 6 else 0.30), h * 0.034, ang, fill=255 if i % 2 == 0 else 210)
    # Grand concentric sword-formation halo
    _draw_ring(draw, w * 0.50, h * 0.50, h * 0.34, 4 * SS, fill=235)
    _draw_dashed_ring(draw, w * 0.50, h * 0.50, h * 0.40, 24, 0.55, 3 * SS, fill=195)


def draw_domain_earth(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Monolithic jagged mountain range silhouettes & floating monolith runes
    peaks = [
        [(0.10, 0.86), (0.22, 0.34), (0.34, 0.86)],
        [(0.26, 0.86), (0.42, 0.22), (0.56, 0.86)],
        [(0.46, 0.86), (0.62, 0.26), (0.76, 0.86)],
        [(0.66, 0.86), (0.79, 0.38), (0.90, 0.86)],
    ]
    for idx, tri in enumerate(peaks):
        poly = [(w * x, h * y) for x, y in tri]
        draw.polygon(poly, fill=165 + (idx % 2) * 35)
        # Luminous mountain ridge edge
        draw.line([poly[0], poly[1], poly[2]], fill=255, width=4 * SS)
    # Seismic golden-ink fissures across horizon
    for _ in range(5):
        p0 = (w * rng.uniform(0.14, 0.35), h * rng.uniform(0.55, 0.80))
        p1 = (w * rng.uniform(0.65, 0.86), h * rng.uniform(0.55, 0.80))
        _draw_bolt(draw, p0, p1, h * 0.018, h * 0.06, 8, rng, fill=245, branches=2)


def draw_domain_wind(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Sweeping celestial tempest ribbons & twin cyclones across the sky
    for row in range(6):
        fy = 0.20 + row * 0.12
        pts = _bezier(
            (w * 0.10, h * (fy + 0.08)),
            (w * 0.35, h * (fy - 0.12)),
            (w * 0.65, h * (fy + 0.14)),
            (w * 0.90, h * (fy - 0.06)),
            64,
        )
        _brush_stroke(draw, pts, h * (0.036 if row in (2, 3) else 0.022), rng, peak_t=0.50, core_fill=245 if row % 2 == 0 else 195, bristles=5, splatter=8)
    for cx_f in (0.28, 0.72):
        _draw_dashed_ring(draw, w * cx_f, h * 0.50, h * 0.22, 8, 0.6, 3 * SS, fill=215)


def draw_domain_lightning(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Storm cloud canopy + 5 descending heavenly thunderbolts
    for i in range(7):
        cx = w * (0.16 + i * 0.115)
        cy = h * (0.22 + (i % 2) * 0.05)
        rx, ry = w * 0.085, h * 0.09
        draw.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=150)
    for fx, bw in [(0.20, 0.022), (0.34, 0.028), (0.50, 0.042), (0.66, 0.028), (0.80, 0.022)]:
        _draw_bolt(draw, (w * fx, h * 0.16), (w * (fx + rng.uniform(-0.04, 0.04)), h * 0.86), h * bw, w * 0.04, 10, rng, fill=255, branches=3)


def draw_domain_ice(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Frozen mirror sky: jagged glacier spires rising from left/right + giant snow crystal
    spires = [
        (0.14, 0.86, 0.20, 0.22, 0.26, 0.86),
        (0.24, 0.86, 0.33, 0.34, 0.40, 0.86),
        (0.60, 0.86, 0.67, 0.34, 0.76, 0.86),
        (0.74, 0.86, 0.80, 0.22, 0.86, 0.86),
    ]
    for x0, y0, x1, y1, x2, y2 in spires:
        draw.polygon([(w * x0, h * y0), (w * x1, h * y1), (w * x2, h * y2)], fill=195)
        draw.line([(w * x0, h * y0), (w * x1, h * y1), (w * x2, h * y2)], fill=255, width=4 * SS)
    # Giant central frozen star mandala
    cx, cy = w * 0.50, h * 0.46
    _draw_star(draw, cx, cy, h * 0.32, h * 0.07, points=6, fill=255)
    _draw_ring(draw, cx, cy, h * 0.22, 3 * SS, fill=235)
    for i in range(16):
        px = w * rng.uniform(0.14, 0.86)
        py = h * rng.uniform(0.16, 0.74)
        _draw_star(draw, px, py, h * 0.045, h * 0.015, points=6, fill=220)


def draw_domain_chaos(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Primordial Chaos / Eclipse Void: swirling galaxies & torn space rifts
    cx, cy = w * 0.50, h * 0.50
    for arm in range(6):
        base_ang = arm * math.tau / 6.0
        pts = []
        for i in range(64):
            t = i / 63.0
            ang = base_ang + t * math.pi * 1.65
            rx = w * (0.06 + 0.36 * t)
            ry = h * (0.06 + 0.34 * t)
            pts.append((cx + math.cos(ang) * rx, cy + math.sin(ang) * ry))
        _brush_stroke(draw, pts, h * 0.032, rng, peak_t=0.55, core_fill=245 if arm % 2 == 0 else 190, bristles=4, splatter=8)
    _draw_ring(draw, cx, cy, h * 0.25, 6 * SS, fill=255)
    draw.ellipse((cx - h * 0.17, cy - h * 0.17, cx + h * 0.17, cy + h * 0.17), fill=0)


def draw_domain_soul(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # River of Souls: undulating spectral mist ribbons + floating soul lanterns
    for row in range(3):
        fy = 0.34 + row * 0.16
        pts = _bezier(
            (w * 0.10, h * (fy + 0.06)),
            (w * 0.34, h * (fy - 0.14)),
            (w * 0.66, h * (fy + 0.14)),
            (w * 0.90, h * (fy - 0.06)),
            64,
        )
        _brush_stroke(draw, pts, h * 0.040, rng, peak_t=0.50, core_fill=215, bristles=5, splatter=10)
    # 7 floating ghostly lanterns across panorama
    for fx, fy, sc in [(0.20, 0.34, 0.8), (0.34, 0.56, 0.9), (0.50, 0.38, 1.15), (0.66, 0.56, 0.9), (0.80, 0.34, 0.8)]:
        lx, ly = w * fx, h * fy
        r = h * 0.075 * sc
        draw.ellipse((lx - r * 0.7, ly - r, lx + r * 0.7, ly + r), fill=235)
        draw.ellipse((lx - r * 0.35, ly - r * 0.55, lx + r * 0.35, ly + r * 0.55), fill=255)
        draw.line([(lx, ly + r), (lx, ly + r * 1.8)], fill=200, width=2 * SS)


def draw_domain_phys(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Grand Martial Shockwave: explosive ink-brush radial burst & monumental impact rings
    cx, cy = w * 0.50, h * 0.50
    for rx, ry, wd, fill in [(0.38, 0.36, 5, 225), (0.28, 0.26, 6, 255), (0.18, 0.17, 4, 210)]:
        draw.ellipse((cx - w * rx, cy - h * ry, cx + w * rx, cy + h * ry), outline=fill, width=wd * SS)
    # Dramatic diagonal martial cleave ribbons
    for p0, p1, p2, p3 in [
        ((w * 0.12, h * 0.78), (w * 0.38, h * 0.52), (w * 0.62, h * 0.44), (w * 0.88, h * 0.22)),
        ((w * 0.14, h * 0.22), (w * 0.40, h * 0.44), (w * 0.62, h * 0.56), (w * 0.86, h * 0.78)),
    ]:
        pts = _bezier(p0, p1, p2, p3, 64)
        _brush_stroke(draw, pts, h * 0.062, rng, peak_t=0.50, core_fill=255, bristles=6, splatter=12)


def draw_domain_tribulation(draw: ImageDraw.ImageDraw, w: int, h: int, rng: random.Random) -> None:
    # Heavenly Tribulation: apocalyptic swirling sky-eye vortex + giant central & flanking lightning pillars
    cx, cy = w * 0.50, h * 0.30
    # Swirling celestial storm vortex eye at top
    for r_scale, fill, wd in [(1.0, 175, 4), (0.76, 215, 5), (0.52, 250, 5)]:
        rx = w * 0.34 * r_scale
        ry = h * 0.18 * r_scale
        draw.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), outline=fill, width=wd * SS)
    # Massive central Heavenly Judgement lightning pillar
    _tapered_ribbon(draw, [(cx, cy), (cx, h * 0.88)], lambda t: w * (0.045 + 0.03 * t), fill=140)
    _draw_bolt(draw, (cx, cy), (cx, h * 0.88), h * 0.055, w * 0.045, 11, rng, fill=255, branches=5)
    # Flanking judgement forks
    for sgn in (-1, 1):
        _draw_bolt(draw, (cx + sgn * w * 0.16, cy + h * 0.04), (cx + sgn * w * 0.28, h * 0.86), h * 0.030, w * 0.045, 9, rng, fill=235, branches=3)
        _draw_bolt(draw, (cx + sgn * w * 0.28, cy + h * 0.08), (cx + sgn * w * 0.38, h * 0.82), h * 0.020, w * 0.040, 8, rng, fill=200, branches=2)
    # Shockwave impact ring at bottom
    draw.ellipse((cx - w * 0.24, h * 0.78, cx + w * 0.24, h * 0.88), outline=245, width=4 * SS)


# =============================================================================
# REGISTRY & MAIN
# =============================================================================

SQUARE_SPECS: List[Tuple[str, Callable[[ImageDraw.ImageDraw, int, int, random.Random], None]]] = [
    ("single_slash", draw_single_slash),
    ("cross_x_cleave", draw_cross_x_cleave),
    ("crescent_wave", draw_crescent_wave),
    ("triple_flurry", draw_triple_flurry),
    ("spear_pierce", draw_spear_pierce),
    ("sword_rain_barrage", draw_sword_rain_barrage),
    ("giant_descending_blade", draw_giant_descending_blade),
    ("palm_imprint_slam", draw_palm_imprint_slam),
    ("chain_bind_pull", draw_chain_bind_pull),
    ("lightning_pillar", draw_lightning_pillar),
    ("chain_lightning_fork", draw_chain_lightning_fork),
    ("phoenix_sweep", draw_phoenix_sweep),
    ("tidal_surge", draw_tidal_surge),
    ("ice_lance_shatter", draw_ice_lance_shatter),
    ("vine_snare_bloom", draw_vine_snare_bloom),
    ("meteor_stone_drop", draw_meteor_stone_drop),
    ("gale_vortex", draw_gale_vortex),
    ("eclipse_shadow_tear", draw_eclipse_shadow_tear),
    ("starlight_constellation_drop", draw_starlight_constellation_drop),
    ("bagua_array_lock", draw_bagua_array_lock),
    ("calligraphy_talisman_stamp", draw_calligraphy_talisman_stamp),
    ("guqin_acoustic_ripples", draw_guqin_acoustic_ripples),
    ("bell_shockwave_toll", draw_bell_shockwave_toll),
    ("soul_lantern_drain", draw_soul_lantern_drain),
    ("blood_lotus_burst", draw_blood_lotus_burst),
    ("spirit_beast_swoop", draw_spirit_beast_swoop),
    ("insect_swarm_cloud", draw_insect_swarm_cloud),
    ("mirror_reflect_prism", draw_mirror_reflect_prism),
    ("cast_sigil_01", draw_cast_sigil_01),
    ("impact_burst_01", draw_impact_burst_01),
    ("ward_mandala_01", draw_ward_mandala_01),
    ("ward_mandala_02", draw_ward_mandala_02),
    ("ward_mandala_03", draw_ward_mandala_03),
]

DOMAIN_SPECS: List[Tuple[str, Callable[[ImageDraw.ImageDraw, int, int, random.Random], None]]] = [
    ("domain_fire", draw_domain_fire),
    ("domain_water", draw_domain_water),
    ("domain_wood", draw_domain_wood),
    ("domain_metal", draw_domain_metal),
    ("domain_earth", draw_domain_earth),
    ("domain_wind", draw_domain_wind),
    ("domain_lightning", draw_domain_lightning),
    ("domain_ice", draw_domain_ice),
    ("domain_chaos", draw_domain_chaos),
    ("domain_soul", draw_domain_soul),
    ("domain_phys", draw_domain_phys),
    ("domain_tribulation", draw_domain_tribulation),
]


def _verify_mask(path: Path, expected_w: int, expected_h: int) -> None:
    assert path.exists() and path.stat().st_size > 0, f"Missing or empty mask: {path}"
    with Image.open(path) as im:
        assert im.size == (expected_w, expected_h), f"Wrong size for {path.name}: {im.size}"
        gray = im.convert("L")
        lo, hi = gray.getextrema()
        assert hi >= 200, f"Low contrast in {path.name}: max={hi}"
        # Verify pure black outer margin (at least 8% on every edge)
        mx = int(expected_w * 0.08)
        my = int(expected_h * 0.08)
        px = gray.load()
        for y in range(my):
            for x in range(expected_w):
                assert px[x, y] <= 2, f"Non-black top border in {path.name} at ({x},{y})={px[x,y]}"
                assert px[x, expected_h - 1 - y] <= 2, f"Non-black bottom border in {path.name}"
        for x in range(mx):
            for y in range(expected_h):
                assert px[x, y] <= 2, f"Non-black left border in {path.name} at ({x},{y})={px[x,y]}"
                assert px[expected_w - 1 - x, y] <= 2, f"Non-black right border in {path.name}"


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    generated = 0

    for name, fn in SQUARE_SPECS:
        img_hi, draw = _new_canvas(256, 256)
        fn(draw, 256 * SS, 256 * SS, _rng(name))
        out = _apply_glow_and_margin(img_hi, 256, 256, glow_radius=3.5, glow_gain=0.58, margin_frac=0.085)
        out_path = OUT_DIR / f"{name}.webp"
        out.save(out_path, format="WEBP", quality=88, method=6)
        _verify_mask(out_path, 256, 256)
        generated += 1

    for name, fn in DOMAIN_SPECS:
        img_hi, draw = _new_canvas(512, 256)
        fn(draw, 512 * SS, 256 * SS, _rng(name))
        out = _apply_glow_and_margin(img_hi, 512, 256, glow_radius=4.5, glow_gain=0.62, margin_frac=0.085)
        out_path = OUT_DIR / f"{name}.webp"
        out.save(out_path, format="WEBP", quality=88, method=6)
        _verify_mask(out_path, 512, 256)
        generated += 1

    total_bytes = sum(p.stat().st_size for p in OUT_DIR.glob("*.webp"))
    print(
        f"Generated {generated} starter VFX masks ({len(SQUARE_SPECS)} x 256x256, "
        f"{len(DOMAIN_SPECS)} x 512x256) in {OUT_DIR} ({total_bytes / 1024:.1f} KB total)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
