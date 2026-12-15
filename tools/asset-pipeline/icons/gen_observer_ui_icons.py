"""Procedural painted 128x128 RGBA UI icon generator for Observer Mode, God Mode & World Chronicle.

Produces 27 high-craft painted medallion/seal/medal icons under `assets/icons/ui/` using 4x
supersampling (512x512 -> 128x128 LANCZOS), heightmap bevel shading, upper-left directional
lighting, engraved antique brass (#C9A25A) bezels, and deep enamel / rosewood / jade / vermilion
fields matching the visual grammar of `badge_lock_brass.png`, `badge_star_dao.png`,
`seal_way_mastered.png`, and `medal_rank_1_gold.png`.

Existing `badge_lock_brass.png` is preserved untouched (27 generated + 1 existing = 28 icons total).
Zero text, letters, numbers, or tofu glyphs; clean anti-aliased transparent corners.

Usage (repo root):
    python -I tools/asset-pipeline/icons/gen_observer_ui_icons.py [--verify] [--sheet <path>]
"""

from __future__ import annotations

import argparse
import math
import os
import sys
from typing import Callable

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "icons", "ui")

S = 512  # 4x supersampled canvas
OUT_SIZE = 128
CX = S / 2.0
CY = S / 2.0

# Precomputed normalized coordinate grids [-1, 1]
_YY, _XX = np.mgrid[0:S, 0:S].astype(np.float32)
_NX = (_XX - CX) / (S / 2.0)
_NY = (_YY - CY) / (S / 2.0)
_RR = np.sqrt(_NX * _NX + _NY * _NY)
_ANG = np.arctan2(_NY, _NX)

# Light direction (upper-left)
_LX, _LY, _LZ = -0.58, -0.66, 0.48
_LN = math.sqrt(_LX * _LX + _LY * _LY + _LZ * _LZ)
_LX, _LY, _LZ = _LX / _LN, _LY / _LN, _LZ / _LN

# Half-vector for Blinn-Phong specular (view = (0, 0, 1))
_HX, _HY, _HZ = _LX, _LY, _LZ + 1.0
_HN = math.sqrt(_HX * _HX + _HY * _HY + _HZ * _HZ)
_HX, _HY, _HZ = _HX / _HN, _HY / _HN, _HZ / _HN


def _hex(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)], dtype=np.float32)


# Art Bible material palettes: (dark_shadow, midtone, lit_highlight, specular_tint)
PAL_RIM_ANTIQUE = (_hex("#35220E"), _hex("#A68142"), _hex("#DEC17D"), _hex("#F8EAC2"))
PAL_BRASS = (_hex("#4A3214"), _hex("#C9A25A"), _hex("#F4DC9A"), _hex("#FFF5D4"))
PAL_GOLD = (_hex("#5E3C0E"), _hex("#DFB24D"), _hex("#FCE69C"), _hex("#FFFBE6"))
PAL_BRONZE = (_hex("#3A2411"), _hex("#9D7440"), _hex("#D4AF72"), _hex("#F2DFB4"))
PAL_JADE = (_hex("#103329"), _hex("#2E866B"), _hex("#78CFAF"), _hex("#D8FFF0"))
PAL_JADE_LIGHT = (_hex("#1A4A3B"), _hex("#52AE8E"), _hex("#A8EBD0"), _hex("#E8FFF6"))
PAL_IVORY = (_hex("#584938"), _hex("#D8C7A0"), _hex("#F4EBD6"), _hex("#FFFFFF"))
PAL_STEEL = (_hex("#333B47"), _hex("#A9B6C4"), _hex("#E4EDF5"), _hex("#FFFFFF"))
PAL_CRIMSON = (_hex("#3D080B"), _hex("#A32124"), _hex("#E04F48"), _hex("#FFB8B0"))
PAL_PLUM = (_hex("#2A0A17"), _hex("#73213D"), _hex("#B54B6B"), _hex("#F0B8C8"))
PAL_STONE = (_hex("#2B2F34"), _hex("#8C9194"), _hex("#CFD3D0"), _hex("#EEF1EE"))
PAL_DARK_LACQUER = (_hex("#140D0B"), _hex("#36221B"), _hex("#6B4A3A"), _hex("#B89882"))
PAL_CRYSTAL = (_hex("#1A4052"), _hex("#6AB4CC"), _hex("#C4EEFA"), _hex("#FFFFFF"))
PAL_LIGHTNING = (_hex("#6A4B0E"), _hex("#F5CC54"), _hex("#FFF5B8"), _hex("#FFFFFF"))
PAL_PARCHMENT = (_hex("#5E4B2F"), _hex("#D8C59B"), _hex("#F2E6C8"), _hex("#FFFDF5"))


def _smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / (edge1 - edge0 + 1e-8), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _fbm_noise(seed: int, scale_x: float = 1.0, scale_y: float = 1.0) -> np.ndarray:
    """Deterministic smooth multi-octave value noise in [0, 1] at SxS."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((S, S), dtype=np.float32)
    amp = 0.55
    total = 0.0
    for grid in (8, 16, 32, 64):
        gx = max(2, int(round(grid * scale_x)))
        gy = max(2, int(round(grid * scale_y)))
        small = rng.random((gy, gx), dtype=np.float32)
        im = Image.fromarray((small * 255).astype(np.uint8), mode="L").resize(
            (S, S), Image.Resampling.BICUBIC
        )
        acc += (np.asarray(im, dtype=np.float32) / 255.0) * amp
        total += amp
        amp *= 0.5
    return np.clip(acc / total, 0.0, 1.0)


def _shade_heightmap(
    height: np.ndarray,
    palette: tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray],
    slope_scale: float = 34.0,
    spec_power: float = 28.0,
    spec_strength: float = 0.42,
    ambient: float = 0.16,
    bounce: float = 0.14,
) -> np.ndarray:
    """Shades a [0, 1] heightmap into RGB float32 [0, 255] with Blinn-Phong lighting."""
    gy, gx = np.gradient(height)
    nx = -gx * slope_scale
    ny = -gy * slope_scale
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nx *= inv_len
    ny *= inv_len
    nz *= inv_len

    ndotl = np.clip(nx * _LX + ny * _LY + nz * _LZ, 0.0, 1.0)
    # Warm rim bounce from lower-right
    ndotb = np.clip(nx * (-_LX) + ny * (-_LY) + nz * 0.35, 0.0, 1.0)
    ndoth = np.clip(nx * _HX + ny * _HY + nz * _HZ, 0.0, 1.0)
    spec = np.power(ndoth, spec_power) * spec_strength

    # Diffuse factor combines height AO + directional light + subtle bounce
    ao = 0.55 + 0.45 * np.clip(height, 0.0, 1.0)
    t = np.clip((ambient + (1.0 - ambient) * ndotl + bounce * ndotb * 0.5) * ao, 0.0, 1.0)

    c_dark, c_mid, c_hi, c_spec = palette
    rgb = np.empty((S, S, 3), dtype=np.float32)
    low_t = np.clip(t * 2.0, 0.0, 1.0)[..., None]
    hi_t = np.clip((t - 0.5) * 2.0, 0.0, 1.0)[..., None]
    below = c_dark[None, None, :] * (1.0 - low_t) + c_mid[None, None, :] * low_t
    above = c_mid[None, None, :] * (1.0 - hi_t) + c_hi[None, None, :] * hi_t
    rgb = np.where((t < 0.5)[..., None], below, above)
    rgb += c_spec[None, None, :] * spec[..., None]
    return np.clip(rgb, 0.0, 255.0)


def _alpha_composite_np(dst: np.ndarray, src: np.ndarray) -> np.ndarray:
    """Standard Porter-Duff source-over composite on float32 RGBA arrays in [0, 255]."""
    sa = (src[..., 3:4] / 255.0).clip(0.0, 1.0)
    da = (dst[..., 3:4] / 255.0).clip(0.0, 1.0)
    out_a = sa + da * (1.0 - sa)
    safe_a = np.where(out_a > 1e-6, out_a, 1.0)
    out_rgb = (src[..., :3] * sa + dst[..., :3] * da * (1.0 - sa)) / safe_a
    out = np.empty_like(dst)
    out[..., :3] = np.clip(out_rgb, 0.0, 255.0)
    out[..., 3:4] = np.clip(out_a * 255.0, 0.0, 255.0)
    return out


def _make_field(kind: str, seed: int) -> np.ndarray:
    """Generates SxS RGB float32 background field texture."""
    # Upper-left directional illumination gradient across inner disc
    light_grad = np.clip(0.55 - 0.36 * _NX - 0.40 * _NY, 0.0, 1.0)
    vignette = 1.0 - 0.42 * _smoothstep(0.35, 0.78, _RR)

    if kind == "ink_blue":
        base = _hex("#162231")
        hi = _hex("#273D58")
        lo = _hex("#0B121D")
        n = _fbm_noise(seed, 1.0, 1.0)
        t = np.clip(light_grad * 0.72 + n * 0.14, 0.0, 1.0)
        rgb = lo[None, None, :] * (1.0 - t[..., None]) + hi[None, None, :] * t[..., None]
        rgb = rgb * 0.65 + base[None, None, :] * 0.35
        # Soft enamel dome highlight
        dome = np.exp(-((_NX + 0.25) ** 2 + (_NY + 0.28) ** 2) / 0.18) * 26.0
        rgb += dome[..., None] * np.array([0.65, 0.82, 1.0], dtype=np.float32)
        rgb *= vignette[..., None]
        return np.clip(rgb, 0.0, 255.0)

    if kind == "rosewood":
        lo = _hex("#1C100C")
        mid = _hex("#2E1C15")
        hi = _hex("#4A2D21")
        # Vertical subtle wood grain
        grain = _fbm_noise(seed, 3.2, 0.45)
        wave = 0.5 + 0.5 * np.sin((_NX * 16.0 + grain * 4.2) * math.pi)
        wood = grain * 0.65 + wave * 0.35
        t = np.clip(light_grad * 0.55 + wood * 0.35, 0.0, 1.0)
        rgb = lo[None, None, :] * (1.0 - t[..., None]) + hi[None, None, :] * t[..., None]
        rgb = rgb * 0.7 + mid[None, None, :] * 0.3
        rgb *= vignette[..., None]
        return np.clip(rgb, 0.0, 255.0)

    if kind == "vermilion":
        lo = _hex("#440B0D")
        mid = _hex("#84191B")
        hi = _hex("#B5292B")
        n = _fbm_noise(seed, 1.2, 1.2)
        t = np.clip(light_grad * 0.75 + n * 0.15, 0.0, 1.0)
        rgb = lo[None, None, :] * (1.0 - t[..., None]) + hi[None, None, :] * t[..., None]
        rgb = rgb * 0.68 + mid[None, None, :] * 0.32
        rgb *= vignette[..., None]
        return np.clip(rgb, 0.0, 255.0)

    if kind == "plum_cinnabar":
        lo = _hex("#360A16")
        mid = _hex("#78182A")
        hi = _hex("#A82C40")
        n = _fbm_noise(seed, 1.4, 1.4)
        t = np.clip(light_grad * 0.72 + n * 0.18, 0.0, 1.0)
        rgb = lo[None, None, :] * (1.0 - t[..., None]) + hi[None, None, :] * t[..., None]
        rgb = rgb * 0.68 + mid[None, None, :] * 0.32
        dome = np.exp(-((_NX + 0.22) ** 2 + (_NY + 0.25) ** 2) / 0.16) * 28.0
        rgb += dome[..., None] * np.array([1.0, 0.78, 0.80], dtype=np.float32)
        rgb *= vignette[..., None]
        return np.clip(rgb, 0.0, 255.0)

    if kind == "imperial_jade":
        lo = _hex("#0F3128")
        mid = _hex("#255B4A")
        hi = _hex("#4B9C80")
        n1 = _fbm_noise(seed, 1.3, 1.3)
        n2 = _fbm_noise(seed + 71, 2.2, 1.1)
        vein = np.abs(np.sin((_NX * 2.5 - _NY * 2.0 + n1 * 2.8) * math.pi))
        marble = np.clip(n2 * 0.55 + (1.0 - vein) * 0.35 + light_grad * 0.45, 0.0, 1.0)
        rgb = lo[None, None, :] * (1.0 - marble[..., None]) + hi[None, None, :] * marble[..., None]
        rgb = rgb * 0.72 + mid[None, None, :] * 0.28
        # Curved jade cabochon gloss (upper-left arc)
        gloss = np.exp(-((_NX + 0.27) ** 2 + (_NY + 0.29) ** 2) / 0.09) * 58.0
        rgb += gloss[..., None] * np.array([0.78, 1.0, 0.92], dtype=np.float32)
        rgb *= vignette[..., None]
        return np.clip(rgb, 0.0, 255.0)

    # slate_stone
    lo = _hex("#111720")
    mid = _hex("#1E2836")
    hi = _hex("#344458")
    n = _fbm_noise(seed, 1.5, 1.5)
    t = np.clip(light_grad * 0.65 + n * 0.2, 0.0, 1.0)
    rgb = lo[None, None, :] * (1.0 - t[..., None]) + hi[None, None, :] * t[..., None]
    rgb = rgb * 0.65 + mid[None, None, :] * 0.35
    rgb *= vignette[..., None]
    return np.clip(rgb, 0.0, 255.0)


def _make_round_medallion_base(
    field_kind: str,
    seed: int,
    rim_palette: tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray] = PAL_RIM_ANTIQUE,
    ornate_scallops: bool = False,
) -> np.ndarray:
    """Creates a 512x512 RGBA round carved antique-brass medallion base."""
    # Optional gentle lotus-petal scallop modulation for elite medal
    if ornate_scallops:
        scallop = 0.022 * np.cos(_ANG * 16.0)
        r_eff = _RR - scallop
    else:
        r_eff = _RR

    outer_r = 0.945 if not ornate_scallops else 0.932
    alpha = 1.0 - _smoothstep(outer_r - 0.010, outer_r + 0.008, r_eff)

    # Construct multi-bevel brass rim heightfield
    # Outer rim bead: 0.875..0.945
    outer_bead = np.exp(-((r_eff - 0.908) / 0.032) ** 2)
    # Recessed filigree channel: 0.755..0.875
    channel_mask = _smoothstep(0.750, 0.770, r_eff) * (1.0 - _smoothstep(0.862, 0.882, r_eff))
    # Engraved key-fret / auspicious scroll filigree pattern around bezel
    n_motifs = 16.0 if ornate_scallops else 18.0
    ang_mod = _ANG * n_motifs
    radial_phase = (r_eff - 0.765) / 0.105
    scroll_a = 0.5 + 0.5 * np.sin(ang_mod) * np.sin(radial_phase * math.pi)
    scroll_b = 0.5 + 0.5 * np.cos(ang_mod * 2.0 + radial_phase * 4.2) * np.sin(radial_phase * math.pi)
    filigree = np.clip(0.45 * scroll_a + 0.55 * scroll_b, 0.0, 1.0)
    filigree = _smoothstep(0.36, 0.76, filigree) * channel_mask

    # Inner brass bead ring: 0.712..0.760
    inner_bead = np.exp(-((r_eff - 0.736) / 0.024) ** 2)

    rim_height = np.clip(
        0.18 + 0.80 * outer_bead + 0.72 * inner_bead + 0.48 * filigree,
        0.0,
        1.0,
    )
    rim_rgb = _shade_heightmap(
        rim_height, rim_palette, slope_scale=28.0, spec_power=26.0, spec_strength=0.45, ambient=0.20
    )

    # Inner field disc inside r = 0.715
    inner_mask = 1.0 - _smoothstep(0.708, 0.724, r_eff)
    field_rgb = _make_field(field_kind, seed)
    # Recessed shadow cast by the inner brass rim onto the enamel field
    rim_shadow = 1.0 - 0.52 * _smoothstep(0.615, 0.718, r_eff)
    field_rgb = field_rgb * rim_shadow[..., None]

    # Thin bright golden inner hairline highlight on upper-left of inner recess
    bevel_edge = np.exp(-((r_eff - 0.716) / 0.008) ** 2)
    rim_rgb = np.clip(rim_rgb + bevel_edge[..., None] * 18.0, 0.0, 255.0)

    rgb = rim_rgb * (1.0 - inner_mask[..., None]) + field_rgb * inner_mask[..., None]
    # Darken very outer 1.5% edge slightly for crisp metal rim definition (not a black sticker outline)
    outer_edge_shade = 1.0 - 0.34 * _smoothstep(outer_r - 0.022, outer_r, r_eff)
    rgb *= outer_edge_shade[..., None]

    rgba = np.empty((S, S, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0.0, 255.0)
    rgba[..., 3] = np.clip(alpha * 255.0, 0.0, 255.0)
    return rgba


def _make_octagonal_seal_base(
    field_kind: str,
    seed: int,
    rim_palette: tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray] = PAL_RIM_ANTIQUE,
) -> np.ndarray:
    """Creates a 512x512 RGBA carved octagonal imperial brass seal (like seal_way_mastered.png)."""
    # Octagonal distance metric (flat-topped rotated 22.5 deg so points at N/E/S/W like seal_way_mastered)
    ax = np.abs(_NX)
    ay = np.abs(_NY)
    d_oct = np.maximum(np.maximum(ax, ay), (ax + ay) / math.sqrt(2.0))
    # Add ornate scalloped cloud crests along the 8 sides
    petal = 0.024 * np.cos(_ANG * 8.0) + 0.010 * np.cos(_ANG * 16.0)
    d_frame = d_oct - petal

    outer_d = 0.895
    alpha = 1.0 - _smoothstep(outer_d - 0.010, outer_d + 0.008, d_frame)

    # Outer carved frame bead + inner circular cabochon bezel
    outer_bead = np.exp(-((d_frame - 0.860) / 0.030) ** 2)
    # Filigree scrolls between inner circle r=0.68 and outer octagon d=0.85
    frame_band = _smoothstep(0.675, 0.700, _RR) * (1.0 - _smoothstep(0.835, 0.865, d_frame))
    ang8 = _ANG * 8.0
    scroll = 0.5 + 0.5 * np.cos(ang8 * 2.0 + _RR * 20.0) * np.sin((_RR - 0.68) * 18.0)
    filigree = _smoothstep(0.32, 0.75, scroll) * frame_band
    inner_bead = np.exp(-((_RR - 0.670) / 0.026) ** 2)

    rim_height = np.clip(0.20 + 0.76 * outer_bead + 0.76 * inner_bead + 0.50 * filigree, 0.0, 1.0)
    rim_rgb = _shade_heightmap(
        rim_height, rim_palette, slope_scale=28.0, spec_power=26.0, spec_strength=0.45, ambient=0.22
    )

    inner_mask = 1.0 - _smoothstep(0.640, 0.658, _RR)
    field_rgb = _make_field(field_kind, seed)
    rim_shadow = 1.0 - 0.48 * _smoothstep(0.550, 0.652, _RR)
    field_rgb *= rim_shadow[..., None]

    rgb = rim_rgb * (1.0 - inner_mask[..., None]) + field_rgb * inner_mask[..., None]
    outer_shade = 1.0 - 0.30 * _smoothstep(outer_d - 0.020, outer_d, d_frame)
    rgb *= outer_shade[..., None]

    rgba = np.empty((S, S, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0.0, 255.0)
    rgba[..., 3] = np.clip(alpha * 255.0, 0.0, 255.0)
    return rgba


def _emboss_layer(
    canvas: np.ndarray,
    mask_img: Image.Image,
    palette: tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray],
    bevel_r: float = 9.0,
    slope_scale: float = 34.0,
    spec_power: float = 28.0,
    spec_strength: float = 0.45,
    shadow_dx: int = 5,
    shadow_dy: int = 9,
    shadow_blur: float = 11.0,
    shadow_opacity: float = 0.68,
    glow_color: np.ndarray | None = None,
    glow_blur: float = 18.0,
    glow_strength: float = 0.45,
    detail_img: Image.Image | None = None,
    detail_depth: float = 0.25,
) -> np.ndarray:
    """Shades an antialiased L-mode mask into a 3D beveled embossed metallic/enamel layer."""
    m = np.asarray(mask_img, dtype=np.float32) / 255.0

    # Optional luminous halo behind emblem
    if glow_color is not None and glow_strength > 0.0:
        g_img = mask_img.filter(ImageFilter.GaussianBlur(radius=glow_blur))
        ga = (np.asarray(g_img, dtype=np.float32) / 255.0) * glow_strength
        glow = np.empty((S, S, 4), dtype=np.float32)
        glow[..., :3] = glow_color[None, None, :]
        glow[..., 3] = np.clip(ga * 255.0, 0.0, 255.0)
        canvas = _alpha_composite_np(canvas, glow)

    # Drop shadow
    if shadow_opacity > 0.0:
        sh_img = Image.new("L", (S, S), 0)
        sh_img.paste(mask_img, (shadow_dx, shadow_dy))
        sh_img = sh_img.filter(ImageFilter.GaussianBlur(radius=shadow_blur))
        sa = (np.asarray(sh_img, dtype=np.float32) / 255.0) * shadow_opacity
        shadow = np.zeros((S, S, 4), dtype=np.float32)
        shadow[..., :3] = np.array([10.0, 6.0, 4.0], dtype=np.float32)
        shadow[..., 3] = np.clip(sa * 255.0, 0.0, 255.0)
        canvas = _alpha_composite_np(canvas, shadow)

    # Multi-scale smooth heightfield inside mask for rich rounded bevel
    b1 = np.asarray(mask_img.filter(ImageFilter.GaussianBlur(radius=max(1.5, bevel_r * 0.42))), dtype=np.float32) / 255.0
    b2 = np.asarray(mask_img.filter(ImageFilter.GaussianBlur(radius=max(3.0, bevel_r * 1.15))), dtype=np.float32) / 255.0
    height = np.clip((0.52 * b1 + 0.48 * b2) * np.clip(m * 1.3, 0.0, 1.0), 0.0, 1.0)
    if detail_img is not None:
        det = np.asarray(detail_img.filter(ImageFilter.GaussianBlur(radius=1.8)), dtype=np.float32) / 255.0
        height = np.clip(height - det * detail_depth, 0.0, 1.0)

    rgb = _shade_heightmap(
        height,
        palette,
        slope_scale=slope_scale,
        spec_power=spec_power,
        spec_strength=spec_strength,
    )
    layer = np.empty((S, S, 4), dtype=np.float32)
    layer[..., :3] = rgb
    layer[..., 3] = np.clip(m * 255.0, 0.0, 255.0)
    return _alpha_composite_np(canvas, layer)


def _new_mask() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    im = Image.new("L", (S, S), 0)
    return im, ImageDraw.Draw(im)


def _star_points(cx: float, cy: float, r_out: float, r_in: float, n: int = 5, rot_deg: float = -90.0) -> list[tuple[float, float]]:
    pts: list[tuple[float, float]] = []
    for i in range(n * 2):
        ang = math.radians(rot_deg + i * 180.0 / n)
        r = r_out if i % 2 == 0 else r_in
        pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    return pts


def _rounded_rect(draw: ImageDraw.ImageDraw, box: tuple[float, float, float, float], r: float, fill: int = 255) -> None:
    draw.rounded_rectangle(box, radius=r, fill=fill)


def _rot_pt(x: float, y: float, cx: float, cy: float, deg: float) -> tuple[float, float]:
    rad = math.radians(deg)
    dx, dy = x - cx, y - cy
    return (cx + dx * math.cos(rad) - dy * math.sin(rad), cy + dx * math.sin(rad) + dy * math.cos(rad))


def _rot_poly(pts: list[tuple[float, float]], cx: float, cy: float, deg: float) -> list[tuple[float, float]]:
    return [_rot_pt(x, y, cx, cy, deg) for x, y in pts]


# ==============================================================================
# 27 Icon Drawing Functions
# ==============================================================================


def draw_badge_clock_pause() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 101)
    # Subtle brass trim brackets around bars
    m_rim, d_rim = _new_mask()
    _rounded_rect(d_rim, (166, 146, 232, 366), 18)
    _rounded_rect(d_rim, (280, 146, 346, 366), 18)
    c = _emboss_layer(c, m_rim, PAL_BRASS, bevel_r=7.0, shadow_opacity=0.72)
    # Twin imperial jade / ivory vertical pause bars
    m_in, d_in = _new_mask()
    _rounded_rect(d_in, (176, 158, 222, 354), 12)
    _rounded_rect(d_in, (290, 158, 336, 354), 12)
    c = _emboss_layer(c, m_in, PAL_JADE_LIGHT, bevel_r=8.0, shadow_opacity=0.35, glow_color=_hex("#78CFAF"), glow_strength=0.18)
    return c


def draw_badge_clock_play() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 102)
    # Sharp gilded play arrowhead with subtle inner recess
    m, d = _new_mask()
    d.polygon([(188, 138), (376, 256), (188, 374), (206, 256)], fill=255)
    m_det, d_det = _new_mask()
    d_det.polygon([(214, 178), (334, 256), (214, 334), (226, 256)], fill=255)
    c = _emboss_layer(c, m, PAL_GOLD, bevel_r=10.0, detail_img=m_det, detail_depth=0.22, glow_color=_hex("#F4DC9A"), glow_strength=0.20)
    return c


def draw_badge_clock_step() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 103)
    # Play arrowhead + vertical stop bar
    m, d = _new_mask()
    d.polygon([(156, 150), (308, 256), (156, 362), (174, 256)], fill=255)
    c = _emboss_layer(c, m, PAL_GOLD, bevel_r=9.0, glow_color=_hex("#F4DC9A"), glow_strength=0.16)
    m_bar, d_bar = _new_mask()
    _rounded_rect(d_bar, (318, 150, 362, 362), 14)
    c = _emboss_layer(c, m_bar, PAL_JADE_LIGHT, bevel_r=8.0, shadow_opacity=0.62)
    return c


def draw_badge_clock_run_until() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 104)
    # Double forward gilded chevrons + vertical stop bar
    m1, d1 = _new_mask()
    d1.polygon([(134, 162), (242, 256), (134, 350), (156, 256)], fill=255)
    d1.polygon([(226, 162), (334, 256), (226, 350), (248, 256)], fill=255)
    c = _emboss_layer(c, m1, PAL_GOLD, bevel_r=8.0, glow_color=_hex("#F4DC9A"), glow_strength=0.16)
    m2, d2 = _new_mask()
    _rounded_rect(d2, (340, 158, 378, 354), 12)
    c = _emboss_layer(c, m2, PAL_JADE_LIGHT, bevel_r=7.0, shadow_opacity=0.60)
    return c


def draw_badge_watch_star() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 105)
    # Faint auspicious ring behind star
    m_ring, d_ring = _new_mask()
    d_ring.ellipse((146, 146, 366, 366), outline=255, width=10)
    c = _emboss_layer(c, m_ring, PAL_BRONZE, bevel_r=4.0, shadow_opacity=0.45)
    # Single carved 5-point antique gold star
    m, d = _new_mask()
    d.polygon(_star_points(CX, CY + 6, 134, 54, 5, -90.0), fill=255)
    m_det, d_det = _new_mask()
    for i in range(5):
        a = math.radians(-90.0 + i * 72.0)
        d_det.line([(CX, CY + 6), (CX + 124 * math.cos(a), CY + 6 + 124 * math.sin(a))], fill=255, width=5)
    c = _emboss_layer(c, m, PAL_GOLD, bevel_r=11.0, detail_img=m_det, detail_depth=0.22, glow_color=_hex("#F5D882"), glow_strength=0.22)
    return c


def draw_badge_watch_star_double() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 106)
    # Back jade star (upper-right)
    m_back, d_back = _new_mask()
    d_back.polygon(_star_points(302, 214, 98, 40, 5, -78.0), fill=255)
    c = _emboss_layer(c, m_back, PAL_JADE_LIGHT, bevel_r=9.0, glow_color=_hex("#78CFAF"), glow_strength=0.22)
    # Front bright gold star (lower-left, larger)
    m_front, d_front = _new_mask()
    d_front.polygon(_star_points(218, 282, 114, 46, 5, -92.0), fill=255)
    c = _emboss_layer(c, m_front, PAL_GOLD, bevel_r=10.0, glow_color=_hex("#FCE69C"), glow_strength=0.26)
    return c


def draw_badge_auto_pause_gear() -> np.ndarray:
    c = _make_round_medallion_base("rosewood", 107)
    # Bronze astrolabe cogwheel with 8 teeth + spokes + inner jade jewel
    m, d = _new_mask()
    for i in range(8):
        ang = i * 45.0
        tooth = _rot_poly([(CX - 22, CY - 140), (CX + 22, CY - 140), (CX + 28, CY - 98), (CX - 28, CY - 98)], CX, CY, ang)
        d.polygon(tooth, fill=255)
    d.ellipse((CX - 112, CY - 112, CX + 112, CY + 112), fill=255)
    # Cut interior ring leaving 4 astrolabe cross-spokes
    d.ellipse((CX - 76, CY - 76, CX + 76, CY + 76), fill=0)
    for ang in (0, 45, 90, 135):
        spoke = _rot_poly([(CX - 11, CY - 82), (CX + 11, CY - 82), (CX + 11, CY + 82), (CX - 11, CY + 82)], CX, CY, ang)
        d.polygon(spoke, fill=255)
    d.ellipse((CX - 42, CY - 42, CX + 42, CY + 42), fill=255)
    c = _emboss_layer(c, m, PAL_BRASS, bevel_r=8.0, shadow_opacity=0.72)
    # Center imperial jade pivot jewel
    m_j, d_j = _new_mask()
    d_j.ellipse((CX - 24, CY - 24, CX + 24, CY + 24), fill=255)
    c = _emboss_layer(c, m_j, PAL_JADE_LIGHT, bevel_r=7.0, shadow_opacity=0.40)
    return c


def draw_badge_world_legends() -> np.ndarray:
    c = _make_round_medallion_base("rosewood", 108)
    # Unrolled warm silk scroll with brass rollers (horizontal grand chronicle)
    m_scroll, d_scroll = _new_mask()
    _rounded_rect(d_scroll, (152, 166, 360, 346), 14)
    # Subtle engraved abstract chronicle lines (pure geometric bars, zero letters)
    m_det, d_det = _new_mask()
    for y in (198, 224, 250, 276, 302):
        w = 136 if y != 302 else 92
        d_det.rounded_rectangle((188, y, 188 + w, y + 10), radius=4, fill=255)
    c = _emboss_layer(c, m_scroll, PAL_PARCHMENT, bevel_r=9.0, detail_img=m_det, detail_depth=0.28, shadow_opacity=0.68)

    # Turned brass scroll rollers on left & right
    m_rol, d_rol = _new_mask()
    _rounded_rect(d_rol, (128, 152, 162, 360), 14)
    _rounded_rect(d_rol, (350, 152, 384, 360), 14)
    # Finial knobs
    for rx in (145, 367):
        d_rol.ellipse((rx - 15, 134, rx + 15, 162), fill=255)
        d_rol.ellipse((rx - 15, 350, rx + 15, 378), fill=255)
    c = _emboss_layer(c, m_rol, PAL_GOLD, bevel_r=7.0, shadow_opacity=0.65)

    # Small vermilion wax seal dot at bottom-right of scroll
    m_seal, d_seal = _new_mask()
    d_seal.ellipse((302, 294, 336, 328), fill=255)
    c = _emboss_layer(c, m_seal, PAL_CRIMSON, bevel_r=5.0, shadow_opacity=0.45)
    return c


def draw_seal_thien_dao() -> np.ndarray:
    c = _make_octagonal_seal_base("imperial_jade", 109, rim_palette=PAL_GOLD)
    # Celestial compass halo ring + 8 cardinal rays
    m_comp, d_comp = _new_mask()
    d_comp.ellipse((142, 142, 370, 370), outline=255, width=10)
    for i in range(8):
        ang = i * 45.0
        length = 148 if i % 2 == 0 else 118
        w = 13 if i % 2 == 0 else 8
        ray = _rot_poly([(CX, CY - length), (CX + w, CY - 34), (CX, CY - 20), (CX - w, CY - 34)], CX, CY, ang)
        d_comp.polygon(ray, fill=255)
    c = _emboss_layer(c, m_comp, PAL_GOLD, bevel_r=6.0, glow_color=_hex("#FCE69C"), glow_strength=0.24)

    # Central serene celestial eye silhouette
    m_eye, d_eye = _new_mask()
    pts_top = [(164 + t * 184, CY - 54 * math.sin(t * math.pi)) for t in np.linspace(0, 1, 25)]
    pts_bot = [(348 - t * 184, CY + 54 * math.sin(t * math.pi)) for t in np.linspace(0, 1, 25)]
    d_eye.polygon(pts_top + pts_bot, fill=255)
    c = _emboss_layer(c, m_eye, PAL_IVORY, bevel_r=7.0, shadow_opacity=0.55)

    # Gold outer iris + deep jade pupil
    m_ir, d_ir = _new_mask()
    d_ir.ellipse((CX - 38, CY - 38, CX + 38, CY + 38), fill=255)
    c = _emboss_layer(c, m_ir, PAL_GOLD, bevel_r=6.0, shadow_opacity=0.35)
    m_pu, d_pu = _new_mask()
    d_pu.ellipse((CX - 18, CY - 18, CX + 18, CY + 18), fill=255)
    c = _emboss_layer(c, m_pu, PAL_JADE, bevel_r=4.0, shadow_opacity=0.30)
    return c


def draw_seal_sandbox() -> np.ndarray:
    c = _make_octagonal_seal_base("plum_cinnabar", 110, rim_palette=PAL_BRASS)
    # Celestial gold ring around wax crest shield
    m_ring, d_ring = _new_mask()
    d_ring.ellipse((142, 142, 370, 370), outline=255, width=12)
    c = _emboss_layer(c, m_ring, PAL_GOLD, bevel_r=6.0, glow_color=_hex("#FCE69C"), glow_strength=0.18)

    # Heater-style cultivation crest shield in carved gold/crimson
    m_sh, d_sh = _new_mask()
    shield_pts = [
        (CX, 146),
        (338, 174),
        (332, 266),
        (304, 326),
        (CX, 374),
        (208, 326),
        (180, 266),
        (174, 174),
    ]
    d_sh.polygon(shield_pts, fill=255)
    c = _emboss_layer(c, m_sh, PAL_GOLD, bevel_r=9.0, shadow_opacity=0.70)

    # Inner cinnabar enamel shield field
    m_in, d_in = _new_mask()
    inner_pts = [(CX + (x - CX) * 0.80, CY + (y - CY) * 0.80 + 2) for x, y in shield_pts]
    d_in.polygon(inner_pts, fill=255)
    c = _emboss_layer(c, m_in, PAL_CRIMSON, bevel_r=6.0, shadow_opacity=0.35)

    # 4-pointed Dao diamond star inside shield
    m_st, d_st = _new_mask()
    d_st.polygon(_star_points(CX, CY + 2, 58, 20, 4, -90.0), fill=255)
    c = _emboss_layer(c, m_st, PAL_GOLD, bevel_r=5.0, glow_color=_hex("#FFF2C2"), glow_strength=0.25)
    return c


def draw_badge_observer_eye() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 111)
    # Cloud curls framing top and bottom
    m_cl, d_cl = _new_mask()
    for cx, cy, rx, ry in [
        (182, 176, 36, 18), (256, 162, 52, 22), (330, 176, 36, 18),
        (182, 336, 36, 18), (256, 350, 52, 22), (330, 336, 36, 18),
    ]:
        d_cl.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=255)
    c = _emboss_layer(c, m_cl, PAL_BRONZE, bevel_r=7.0, shadow_opacity=0.55)

    # Brass eye frame
    m_out, d_out = _new_mask()
    top = [(134 + t * 244, CY - 74 * math.sin(t * math.pi)) for t in np.linspace(0, 1, 30)]
    bot = [(378 - t * 244, CY + 74 * math.sin(t * math.pi)) for t in np.linspace(0, 1, 30)]
    d_out.polygon(top + bot, fill=255)
    c = _emboss_layer(c, m_out, PAL_GOLD, bevel_r=9.0, shadow_opacity=0.72)

    # Ivory sclera
    m_sc, d_sc = _new_mask()
    top_i = [(158 + t * 196, CY - 54 * math.sin(t * math.pi)) for t in np.linspace(0, 1, 25)]
    bot_i = [(354 - t * 196, CY + 54 * math.sin(t * math.pi)) for t in np.linspace(0, 1, 25)]
    d_sc.polygon(top_i + bot_i, fill=255)
    c = _emboss_layer(c, m_sc, PAL_IVORY, bevel_r=6.0, shadow_opacity=0.30)

    # Jade luminous iris + dark pupil + tiny highlight dot
    m_ir, d_ir = _new_mask()
    d_ir.ellipse((CX - 48, CY - 48, CX + 48, CY + 48), fill=255)
    c = _emboss_layer(c, m_ir, PAL_JADE_LIGHT, bevel_r=7.0, glow_color=_hex("#78CFAF"), glow_strength=0.22)
    m_pu, d_pu = _new_mask()
    d_pu.ellipse((CX - 22, CY - 22, CX + 22, CY + 22), fill=255)
    c = _emboss_layer(c, m_pu, PAL_DARK_LACQUER, bevel_r=4.0, shadow_opacity=0.25)
    m_hl, d_hl = _new_mask()
    d_hl.ellipse((CX - 18, CY - 20, CX - 4, CY - 6), fill=255)
    c = _emboss_layer(c, m_hl, PAL_IVORY, bevel_r=2.0, shadow_opacity=0.0)
    return c


def draw_badge_biography_scroll() -> np.ndarray:
    c = _make_round_medallion_base("rosewood", 112)
    # Vertical parchment scroll body
    m_p, d_p = _new_mask()
    _rounded_rect(d_p, (166, 148, 314, 364), 12)
    m_det, d_det = _new_mask()
    for x in (198, 224, 250, 276):
        h = 148 if x != 276 else 108
        d_det.rounded_rectangle((x, 180, x + 10, 180 + h), radius=4, fill=255)
    c = _emboss_layer(c, m_p, PAL_PARCHMENT, bevel_r=8.0, detail_img=m_det, detail_depth=0.26)

    # Top and bottom brass scroll rollers
    m_r, d_r = _new_mask()
    _rounded_rect(d_r, (148, 134, 332, 160), 12)
    _rounded_rect(d_r, (148, 352, 332, 378), 12)
    c = _emboss_layer(c, m_r, PAL_GOLD, bevel_r=6.0)

    # Angled calligraphy brush across lower-right
    m_br, d_br = _new_mask()
    shaft = _rot_poly([(330, 152), (350, 152), (347, 322), (333, 322)], 340, 260, 26)
    d_br.polygon(shaft, fill=255)
    c = _emboss_layer(c, m_br, PAL_BRASS, bevel_r=5.0, shadow_opacity=0.65)
    # Brush ink tip
    m_tip, d_tip = _new_mask()
    tip = _rot_poly([(330, 318), (350, 318), (354, 344), (340, 376), (326, 344)], 340, 260, 26)
    d_tip.polygon(tip, fill=255)
    c = _emboss_layer(c, m_tip, PAL_CRIMSON, bevel_r=5.0, shadow_opacity=0.50)
    return c


def draw_badge_search_lens() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 113)
    # Turned rosewood + brass handle (lower-right diagonal)
    m_h, d_h = _new_mask()
    handle = _rot_poly([(CX - 17, CY + 62), (CX + 17, CY + 62), (CX + 22, CY + 176), (CX - 22, CY + 176)], CX, CY, -42)
    d_h.polygon(handle, fill=255)
    c = _emboss_layer(c, m_h, PAL_BRONZE, bevel_r=7.0, shadow_opacity=0.72)

    # Crystal lens glass fill
    lcx, lcy = 232, 230
    m_gl, d_gl = _new_mask()
    d_gl.ellipse((lcx - 86, lcy - 86, lcx + 86, lcy + 86), fill=255)
    c = _emboss_layer(c, m_gl, PAL_CRYSTAL, bevel_r=14.0, spec_strength=0.65, glow_color=_hex("#9AE4FA"), glow_strength=0.18)

    # Crescent specular reflection inside glass
    m_sp, d_sp = _new_mask()
    d_sp.arc((lcx - 66, lcy - 66, lcx + 66, lcy + 66), start=200, end=275, fill=255, width=14)
    c = _emboss_layer(c, m_sp, PAL_IVORY, bevel_r=3.0, shadow_opacity=0.0)

    # Thick carved antique brass bezel ring around lens
    m_b, d_b = _new_mask()
    d_b.ellipse((lcx - 102, lcy - 102, lcx + 102, lcy + 102), fill=255)
    d_b.ellipse((lcx - 76, lcy - 76, lcx + 76, lcy + 76), fill=0)
    c = _emboss_layer(c, m_b, PAL_GOLD, bevel_r=7.0, shadow_opacity=0.60)
    return c


def draw_badge_war_banner() -> np.ndarray:
    c = _make_round_medallion_base("rosewood", 114)
    # Fluttering cinnabar silk war pennant with forked swallow-tail
    m_fl, d_fl = _new_mask()
    d_fl.polygon([
        (192, 166), (268, 174), (358, 160),
        (334, 218), (366, 266), (296, 294),
        (246, 286), (192, 304),
    ], fill=255)
    m_det, d_det = _new_mask()
    d_det.line([(204, 200), (332, 192)], fill=255, width=8)
    d_det.line([(204, 268), (324, 256)], fill=255, width=8)
    c = _emboss_layer(c, m_fl, PAL_CRIMSON, bevel_r=9.0, detail_img=m_det, detail_depth=0.22, glow_color=_hex("#D8423D"), glow_strength=0.15)

    # Golden trim emblem on pennant
    m_em, d_em = _new_mask()
    d_em.polygon(_star_points(260, 232, 32, 13, 4, -90.0), fill=255)
    c = _emboss_layer(c, m_em, PAL_GOLD, bevel_r=4.0, shadow_opacity=0.35)

    # Gilt-tipped spear shaft
    m_sp, d_sp = _new_mask()
    _rounded_rect(d_sp, (176, 152, 196, 382), 8)
    # Spearhead
    d_sp.polygon([(186, 112), (206, 158), (186, 170), (166, 158)], fill=255)
    c = _emboss_layer(c, m_sp, PAL_GOLD, bevel_r=6.0, shadow_opacity=0.70)
    return c


def draw_badge_cat_death() -> np.ndarray:
    c = _make_round_medallion_base("slate_stone", 115)
    # Tiered ancestral pedestal base
    m_bs, d_bs = _new_mask()
    _rounded_rect(d_bs, (158, 342, 354, 376), 10)
    _rounded_rect(d_bs, (182, 318, 330, 350), 8)
    c = _emboss_layer(c, m_bs, PAL_BRASS, bevel_r=7.0, shadow_opacity=0.72)

    # Upright ancestral memorial tablet with gilt arch border
    m_tb, d_tb = _new_mask()
    _rounded_rect(d_tb, (198, 198, 314, 326), 20)
    d_tb.chord((198, 176, 314, 248), start=180, end=360, fill=255)
    c = _emboss_layer(c, m_tb, PAL_GOLD, bevel_r=8.0, shadow_opacity=0.68)

    # Inner dark lacquer face + vertical gilt crest line
    m_fc, d_fc = _new_mask()
    _rounded_rect(d_fc, (214, 210, 298, 312), 14)
    c = _emboss_layer(c, m_fc, PAL_DARK_LACQUER, bevel_r=5.0, shadow_opacity=0.35)
    m_ln, d_ln = _new_mask()
    _rounded_rect(d_ln, (249, 224, 263, 298), 5)
    d_ln.ellipse((244, 212, 268, 236), fill=255)
    c = _emboss_layer(c, m_ln, PAL_IVORY, bevel_r=3.0, shadow_opacity=0.25)

    # Clearly visible drifting pale incense wisps curling above tablet
    m_wi, d_wi = _new_mask()
    d_wi.polygon([
        (256, 178), (274, 158), (242, 134), (264, 114),
        (252, 110), (226, 136), (256, 158), (242, 178),
    ], fill=255)
    d_wi.polygon([
        (294, 186), (316, 162), (294, 138),
        (284, 144), (300, 162), (284, 182),
    ], fill=255)
    c = _emboss_layer(c, m_wi, PAL_IVORY, bevel_r=5.0, shadow_opacity=0.30, glow_color=_hex("#DCE4EA"), glow_strength=0.30)
    return c


def draw_badge_cat_duel() -> np.ndarray:
    c = _make_round_medallion_base("rosewood", 116)
    # Two crossed jian swords (blades in bright steel, guards & pommels in antique gold)
    for deg in (-42.0, 42.0):
        # Steel blade
        m_bl, d_bl = _new_mask()
        blade = _rot_poly([
            (CX, CY - 144),
            (CX + 16, CY - 96),
            (CX + 14, CY + 54),
            (CX - 14, CY + 54),
            (CX - 16, CY - 96),
        ], CX, CY, deg)
        d_bl.polygon(blade, fill=255)
        m_ridge, d_ridge = _new_mask()
        ridge = _rot_poly([(CX - 3, CY - 122), (CX + 3, CY - 122), (CX + 3, CY + 48), (CX - 3, CY + 48)], CX, CY, deg)
        d_ridge.polygon(ridge, fill=255)
        c = _emboss_layer(c, m_bl, PAL_STEEL, bevel_r=7.0, detail_img=m_ridge, detail_depth=0.20)

        # Gold crossguard + grip + pommel
        m_gd, d_gd = _new_mask()
        guard = _rot_poly([
            (CX - 42, CY + 46), (CX + 42, CY + 46),
            (CX + 32, CY + 68), (CX - 32, CY + 68),
        ], CX, CY, deg)
        grip = _rot_poly([
            (CX - 10, CY + 66), (CX + 10, CY + 66),
            (CX + 10, CY + 118), (CX - 10, CY + 118),
        ], CX, CY, deg)
        pommel = _rot_poly([
            (CX - 18, CY + 116), (CX + 18, CY + 116),
            (CX + 14, CY + 138), (CX - 14, CY + 138),
        ], CX, CY, deg)
        d_gd.polygon(guard, fill=255)
        d_gd.polygon(grip, fill=255)
        d_gd.polygon(pommel, fill=255)
        c = _emboss_layer(c, m_gd, PAL_GOLD, bevel_r=6.0)

    # Radiant golden clash spark at intersection
    m_sp, d_sp = _new_mask()
    d_sp.polygon(_star_points(CX, CY - 8, 52, 16, 4, -90.0), fill=255)
    c = _emboss_layer(c, m_sp, PAL_LIGHTNING, bevel_r=5.0, shadow_opacity=0.20, glow_color=_hex("#FFE680"), glow_strength=0.45)
    return c


def draw_badge_cat_relic() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 117)
    # Radiant halo rays behind jewel
    m_ray, d_ray = _new_mask()
    for i in range(8):
        ray = _rot_poly([(CX, CY - 144), (CX + 11, CY - 70), (CX - 11, CY - 70)], CX, CY, i * 45.0)
        d_ray.polygon(ray, fill=255)
    c = _emboss_layer(c, m_ray, PAL_GOLD, bevel_r=5.0, shadow_opacity=0.45, glow_color=_hex("#F4DC9A"), glow_strength=0.22)

    # Filigree gold claw setting
    m_set, d_set = _new_mask()
    d_set.polygon([(CX, 140), (350, CY), (CX, 372), (162, CY)], fill=255)
    c = _emboss_layer(c, m_set, PAL_GOLD, bevel_r=8.0, shadow_opacity=0.72)

    # Faceted imperial jade talisman jewel
    m_jw, d_jw = _new_mask()
    d_jw.polygon([(CX, 162), (330, CY), (CX, 350), (182, CY)], fill=255)
    m_fac, d_fac = _new_mask()
    d_fac.polygon([(CX, 196), (300, CY), (CX, 316), (212, CY)], outline=255, width=6)
    d_fac.line([(CX, 162), (CX, 196)], fill=255, width=5)
    d_fac.line([(CX, 316), (CX, 350)], fill=255, width=5)
    d_fac.line([(182, CY), (212, CY)], fill=255, width=5)
    d_fac.line([(300, CY), (330, CY)], fill=255, width=5)
    c = _emboss_layer(c, m_jw, PAL_JADE_LIGHT, bevel_r=11.0, detail_img=m_fac, detail_depth=0.24, spec_strength=0.60, glow_color=_hex("#78CFAF"), glow_strength=0.28)
    return c


def draw_badge_cat_realm() -> np.ndarray:
    c = _make_round_medallion_base("imperial_jade", 118)
    # Wide blooming golden lotus base
    m_lot, d_lot = _new_mask()
    for deg, sc in ((-62, 0.92), (62, 0.92), (-32, 1.02), (32, 1.02), (0, 1.12)):
        pet = _rot_poly([
            (CX, 350),
            (CX + 26 * sc, 304),
            (CX, 256 - 20 * sc),
            (CX - 26 * sc, 304),
        ], CX, 354, deg)
        d_lot.polygon(pet, fill=255)
    c = _emboss_layer(c, m_lot, PAL_GOLD, bevel_r=7.0, shadow_opacity=0.68)

    # Bold cloud-piercing ascending golden chevron soaring above lotus
    m_ch, d_ch = _new_mask()
    d_ch.polygon([
        (CX, 122), (352, 224), (322, 252), (CX, 174), (190, 252), (160, 224),
    ], fill=255)
    d_ch.polygon([
        (CX, 194), (318, 272), (294, 294), (CX, 236), (218, 294), (194, 272),
    ], fill=255)
    c = _emboss_layer(c, m_ch, PAL_GOLD, bevel_r=8.0, glow_color=_hex("#FCE69C"), glow_strength=0.28)
    return c


def draw_badge_cat_bond() -> np.ndarray:
    c = _make_round_medallion_base("rosewood", 119)
    # Intertwined twin crimson & gold silk rings / Chinese knot
    m_r1, d_r1 = _new_mask()
    d_r1.ellipse((134, 174, 298, 338), outline=255, width=30)
    c = _emboss_layer(c, m_r1, PAL_CRIMSON, bevel_r=8.0, shadow_opacity=0.70, glow_color=_hex("#E04F48"), glow_strength=0.14)

    m_r2, d_r2 = _new_mask()
    d_r2.ellipse((214, 174, 378, 338), outline=255, width=30)
    c = _emboss_layer(c, m_r2, PAL_GOLD, bevel_r=8.0, shadow_opacity=0.62, glow_color=_hex("#FCE69C"), glow_strength=0.16)

    # Over-under interlock arc from crimson ring at top crossing
    m_over, d_over = _new_mask()
    d_over.arc((134, 174, 298, 338), start=-60, end=25, fill=255, width=30)
    c = _emboss_layer(c, m_over, PAL_CRIMSON, bevel_r=7.0, shadow_opacity=0.45)

    # Small central silk-knot diamond bead
    m_b, d_b = _new_mask()
    d_b.polygon([(CX, CY - 26), (CX + 26, CY), (CX, CY + 26), (CX - 26, CY)], fill=255)
    c = _emboss_layer(c, m_b, PAL_JADE_LIGHT, bevel_r=5.0, shadow_opacity=0.45)
    return c


def draw_badge_cat_era() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 120)
    # Era hourglass with glowing celestial sands + cardinal compass points
    m_gl, d_gl = _new_mask()
    # Upper and lower sand chambers
    d_gl.polygon([(188, 162), (324, 162), (266, 250), (246, 250)], fill=255)
    d_gl.polygon([(246, 262), (266, 262), (324, 350), (188, 350)], fill=255)
    c = _emboss_layer(c, m_gl, PAL_CRYSTAL, bevel_r=8.0, shadow_opacity=0.55)

    # Golden sand mound in lower & trickling upper chamber
    m_sn, d_sn = _new_mask()
    d_sn.polygon([(216, 198), (296, 198), (260, 248), (252, 248)], fill=255)
    d_sn.polygon([(256, 286), (312, 344), (200, 344)], fill=255)
    d_sn.line([(256, 246), (256, 294)], fill=255, width=8)
    c = _emboss_layer(c, m_sn, PAL_LIGHTNING, bevel_r=5.0, shadow_opacity=0.20, glow_color=_hex("#FCE69C"), glow_strength=0.25)

    # Antique gold hourglass frame caps & twin side pillars
    m_fr, d_fr = _new_mask()
    _rounded_rect(d_fr, (164, 138, 348, 168), 12)
    _rounded_rect(d_fr, (164, 344, 348, 374), 12)
    _rounded_rect(d_fr, (176, 160, 194, 352), 7)
    _rounded_rect(d_fr, (318, 160, 336, 352), 7)
    c = _emboss_layer(c, m_fr, PAL_GOLD, bevel_r=6.0, shadow_opacity=0.68)
    return c


def draw_badge_cat_travel() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 121)
    # Layered misty jade mountain peaks in lower half
    m_mt, d_mt = _new_mask()
    d_mt.polygon([(128, 354), (206, 256), (264, 312), (320, 238), (384, 354)], fill=255)
    m_clip, d_clip = _new_mask()
    d_clip.ellipse((86, 86, 426, 426), fill=255)
    m_mt = Image.fromarray(np.minimum(np.asarray(m_mt), np.asarray(m_clip)), mode="L")
    c = _emboss_layer(c, m_mt, PAL_JADE, bevel_r=9.0, shadow_opacity=0.55)

    # Sweeping mist ribbon across peak base
    m_mi, d_mi = _new_mask()
    d_mi.rounded_rectangle((146, 316, 366, 338), radius=11, fill=255)
    c = _emboss_layer(c, m_mi, PAL_IVORY, bevel_r=6.0, shadow_opacity=0.30)

    # Gleaming gilded flying jian sword soaring cleanly above mist peaks
    scx, scy = CX - 4, CY - 46
    m_sw, d_sw = _new_mask()
    blade = _rot_poly([
        (scx, scy - 122),
        (scx + 17, scy - 74),
        (scx + 13, scy + 42),
        (scx - 13, scy + 42),
        (scx - 17, scy - 74),
    ], scx, scy, 56)
    d_sw.polygon(blade, fill=255)
    c = _emboss_layer(c, m_sw, PAL_STEEL, bevel_r=7.0, glow_color=_hex("#C4EEFA"), glow_strength=0.24)

    m_gd, d_gd = _new_mask()
    guard = _rot_poly([(scx - 38, scy + 36), (scx + 38, scy + 36), (scx + 28, scy + 54), (scx - 28, scy + 54)], scx, scy, 56)
    grip = _rot_poly([(scx - 10, scy + 52), (scx + 10, scy + 52), (scx + 10, scy + 96), (scx - 10, scy + 96)], scx, scy, 56)
    d_gd.polygon(guard, fill=255)
    d_gd.polygon(grip, fill=255)
    c = _emboss_layer(c, m_gd, PAL_GOLD, bevel_r=5.0, shadow_opacity=0.60)
    return c


def draw_badge_cat_tribulation() -> np.ndarray:
    c = _make_round_medallion_base("ink_blue", 122)
    # Dark stylized storm cloud crown at top
    m_cl, d_cl = _new_mask()
    for cx, cy, r in [(194, 174, 38), (246, 156, 48), (308, 174, 40)]:
        d_cl.ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    d_cl.rounded_rectangle((164, 168, 344, 208), radius=18, fill=255)
    c = _emboss_layer(c, m_cl, PAL_STONE, bevel_r=8.0, shadow_opacity=0.65)

    # Jagged golden-white heavenly lightning bolt
    m_lt, d_lt = _new_mask()
    d_lt.polygon([
        (288, 134), (218, 250), (264, 250), (222, 378),
        (322, 234), (272, 234), (318, 148),
    ], fill=255)
    c = _emboss_layer(
        c, m_lt, PAL_LIGHTNING, bevel_r=8.0, spec_strength=0.65,
        shadow_opacity=0.72, glow_color=_hex("#FFE878"), glow_blur=22.0, glow_strength=0.50,
    )
    return c


def draw_badge_warn_brass() -> np.ndarray:
    c = _make_round_medallion_base("vermilion", 123)
    # Carved antique brass warning triangle with rounded vertices
    m_tr, d_tr = _new_mask()
    d_tr.polygon([(CX, 132), (376, 352), (136, 352)], fill=255)
    d_tr.ellipse((CX - 18, 124, CX + 18, 160), fill=255)
    d_tr.ellipse((356, 330, 392, 366), fill=255)
    d_tr.ellipse((120, 330, 156, 366), fill=255)
    c = _emboss_layer(c, m_tr, PAL_GOLD, bevel_r=9.0, shadow_opacity=0.75)

    # Inner dark rosewood triangle recess
    m_in, d_in = _new_mask()
    d_in.polygon([(CX, 174), (338, 330), (174, 330)], fill=255)
    c = _emboss_layer(c, m_in, PAL_DARK_LACQUER, bevel_r=5.0, shadow_opacity=0.35)

    # Bold geometric exclamation silhouette (tapered bar + round bead, zero text)
    m_ex, d_ex = _new_mask()
    d_ex.polygon([(242, 206), (270, 206), (265, 278), (247, 278)], fill=255)
    d_ex.ellipse((241, 290, 271, 320), fill=255)
    c = _emboss_layer(c, m_ex, PAL_GOLD, bevel_r=5.0, glow_color=_hex("#FCE69C"), glow_strength=0.22)
    return c


def draw_badge_verdict_yes() -> np.ndarray:
    c = _make_round_medallion_base("rosewood", 124)
    # Bold calligraphic imperial jade checkmark stroke
    m, d = _new_mask()
    d.polygon([
        (146, 258), (178, 228), (232, 286), (344, 156), (376, 184), (234, 348),
    ], fill=255)
    c = _emboss_layer(
        c, m, PAL_JADE_LIGHT, bevel_r=9.0, shadow_opacity=0.72,
        glow_color=_hex("#78CFAF"), glow_blur=18.0, glow_strength=0.28,
    )
    return c


def draw_badge_verdict_no() -> np.ndarray:
    c = _make_round_medallion_base("rosewood", 125)
    # Bold crossed cinnabar calligraphic brush strokes
    m, d = _new_mask()
    s1 = _rot_poly([(CX - 22, CY - 134), (CX + 22, CY - 134), (CX + 22, CY + 134), (CX - 22, CY + 134)], CX, CY, 45.0)
    s2 = _rot_poly([(CX - 22, CY - 134), (CX + 22, CY - 134), (CX + 22, CY + 134), (CX - 22, CY + 134)], CX, CY, -45.0)
    d.polygon(s1, fill=255)
    d.polygon(s2, fill=255)
    c = _emboss_layer(
        c, m, PAL_CRIMSON, bevel_r=9.0, shadow_opacity=0.72,
        glow_color=_hex("#E04F48"), glow_blur=16.0, glow_strength=0.24,
    )
    return c


def draw_badge_memorial_tablet() -> np.ndarray:
    c = _make_round_medallion_base("slate_stone", 126)
    # Weathered carved stone stele on stepped stone pedestal
    m_ped, d_ped = _new_mask()
    _rounded_rect(d_ped, (150, 338, 362, 374), 10)
    _rounded_rect(d_ped, (176, 310, 336, 346), 8)
    c = _emboss_layer(c, m_ped, PAL_STONE, bevel_r=8.0, shadow_opacity=0.72)

    # Stele monolith with arched cap and carved stone crack/tablet recess
    m_st, d_st = _new_mask()
    _rounded_rect(d_st, (192, 166, 320, 318), 16)
    d_st.chord((186, 134, 326, 214), start=180, end=360, fill=255)
    m_det, d_det = _new_mask()
    d_det.rounded_rectangle((212, 186, 300, 294), radius=8, outline=255, width=7)
    # Subtle weather crack + abstract carved relief bar
    d_det.line([(256, 204), (256, 276)], fill=255, width=10)
    d_det.line([(298, 220), (274, 240), (282, 256)], fill=255, width=5)
    c = _emboss_layer(c, m_st, PAL_STONE, bevel_r=10.0, detail_img=m_det, detail_depth=0.30, shadow_opacity=0.68)

    # Faint jade moss / memorial incense wisp at pedestal corner
    m_mo, d_mo = _new_mask()
    d_mo.ellipse((174, 316, 214, 342), fill=255)
    d_mo.ellipse((302, 318, 336, 342), fill=255)
    c = _emboss_layer(c, m_mo, PAL_JADE, bevel_r=5.0, shadow_opacity=0.30)
    return c


def draw_medal_observer_elite() -> np.ndarray:
    c = _make_round_medallion_base("vermilion", 127, rim_palette=PAL_GOLD, ornate_scallops=True)
    # Radiant golden halo ring + 12 sunbeams
    m_halo, d_halo = _new_mask()
    d_halo.ellipse((142, 142, 370, 370), outline=255, width=10)
    for i in range(12):
        ray = _rot_poly([(CX, CY - 144), (CX + 9, CY - 92), (CX - 9, CY - 92)], CX, CY, i * 30.0)
        d_halo.polygon(ray, fill=255)
    c = _emboss_layer(c, m_halo, PAL_GOLD, bevel_r=5.0, glow_color=_hex("#FCE69C"), glow_strength=0.30)

    # Full blooming embossed golden lotus (back & front petals)
    m_back, d_back = _new_mask()
    for deg in (-60, -30, 30, 60, -135, 135):
        pet = _rot_poly([
            (CX, CY + 24),
            (CX + 30, CY - 26),
            (CX, CY - 104),
            (CX - 30, CY - 26),
        ], CX, CY + 26, deg)
        d_back.polygon(pet, fill=255)
    c = _emboss_layer(c, m_back, PAL_BRASS, bevel_r=8.0, shadow_opacity=0.65)

    m_front, d_front = _new_mask()
    for deg, sc in ((-38, 0.92), (38, 0.92), (0, 1.08)):
        pet = _rot_poly([
            (CX, CY + 34),
            (CX + 34 * sc, CY - 22),
            (CX, CY - 108 * sc),
            (CX - 34 * sc, CY - 22),
        ], CX, CY + 34, deg)
        d_front.polygon(pet, fill=255)
    c = _emboss_layer(c, m_front, PAL_GOLD, bevel_r=9.0, glow_color=_hex("#FFF0B0"), glow_strength=0.25)

    # Central imperial jade & gold lotus heart jewel
    m_core, d_core = _new_mask()
    d_core.ellipse((CX - 28, CY - 8, CX + 28, CY + 48), fill=255)
    c = _emboss_layer(c, m_core, PAL_JADE_LIGHT, bevel_r=7.0, spec_strength=0.60)
    return c


ICON_BUILDERS: dict[str, Callable[[], np.ndarray]] = {
    "badge_clock_pause": draw_badge_clock_pause,
    "badge_clock_play": draw_badge_clock_play,
    "badge_clock_step": draw_badge_clock_step,
    "badge_clock_run_until": draw_badge_clock_run_until,
    "badge_watch_star": draw_badge_watch_star,
    "badge_watch_star_double": draw_badge_watch_star_double,
    "badge_auto_pause_gear": draw_badge_auto_pause_gear,
    "badge_world_legends": draw_badge_world_legends,
    "seal_thien_dao": draw_seal_thien_dao,
    "seal_sandbox": draw_seal_sandbox,
    "badge_observer_eye": draw_badge_observer_eye,
    "badge_biography_scroll": draw_badge_biography_scroll,
    "badge_search_lens": draw_badge_search_lens,
    "badge_war_banner": draw_badge_war_banner,
    "badge_cat_death": draw_badge_cat_death,
    "badge_cat_duel": draw_badge_cat_duel,
    "badge_cat_relic": draw_badge_cat_relic,
    "badge_cat_realm": draw_badge_cat_realm,
    "badge_cat_bond": draw_badge_cat_bond,
    "badge_cat_era": draw_badge_cat_era,
    "badge_cat_travel": draw_badge_cat_travel,
    "badge_cat_tribulation": draw_badge_cat_tribulation,
    "badge_warn_brass": draw_badge_warn_brass,
    "badge_verdict_yes": draw_badge_verdict_yes,
    "badge_verdict_no": draw_badge_verdict_no,
    "badge_memorial_tablet": draw_badge_memorial_tablet,
    "medal_observer_elite": draw_medal_observer_elite,
}

# Existing asset verified alongside the 27 generated icons (never overwritten).
EXISTING_PRESERVED = ("badge_lock_brass",)


def generate_all(out_dir: str = OUT_DIR) -> list[str]:
    os.makedirs(out_dir, exist_ok=True)
    written: list[str] = []
    for key, builder in ICON_BUILDERS.items():
        if key in EXISTING_PRESERVED:
            raise RuntimeError(f"Refusing to overwrite preserved icon: {key}")
        hi = builder()
        hi_img = Image.fromarray(np.clip(hi, 0, 255).astype(np.uint8), mode="RGBA")
        lo_img = hi_img.resize((OUT_SIZE, OUT_SIZE), Image.Resampling.LANCZOS)
        # Ensure pure transparent corners (0 alpha)
        px = lo_img.load()
        for cx, cy in ((0, 0), (OUT_SIZE - 1, 0), (0, OUT_SIZE - 1), (OUT_SIZE - 1, OUT_SIZE - 1)):
            r, g, b, _ = px[cx, cy]
            px[cx, cy] = (r, g, b, 0)
        dest = os.path.join(out_dir, f"{key}.png")
        lo_img.save(dest, format="PNG", optimize=True)
        written.append(dest)
    return written


def verify_all(out_dir: str = OUT_DIR) -> tuple[bool, list[str]]:
    errors: list[str] = []
    all_keys = list(ICON_BUILDERS.keys()) + list(EXISTING_PRESERVED)
    for key in all_keys:
        path = os.path.join(out_dir, f"{key}.png")
        if not os.path.isfile(path):
            errors.append(f"MISSING: {path}")
            continue
        with Image.open(path) as im:
            if im.size != (OUT_SIZE, OUT_SIZE):
                errors.append(f"BAD_SIZE {key}: {im.size}")
            if im.mode != "RGBA":
                errors.append(f"BAD_MODE {key}: {im.mode}")
            arr = np.asarray(im)
            if arr[..., 3].max() < 200:
                errors.append(f"EMPTY_ALPHA {key}")
            if arr[..., :3].std() < 5.0:
                errors.append(f"FLAT_IMAGE {key}")
            for cx, cy in ((0, 0), (OUT_SIZE - 1, 0), (0, OUT_SIZE - 1), (OUT_SIZE - 1, OUT_SIZE - 1)):
                if int(arr[cy, cx, 3]) != 0:
                    errors.append(f"OPAQUE_CORNER {key} at ({cx},{cy}) alpha={arr[cy, cx, 3]}")
    return len(errors) == 0, errors


def build_contact_sheet(sheet_path: str, out_dir: str = OUT_DIR) -> None:
    keys = list(ICON_BUILDERS.keys()) + list(EXISTING_PRESERVED)
    cols = 7
    rows = math.ceil(len(keys) / cols)
    cell = 148
    sheet = Image.new("RGBA", (cols * cell, rows * cell), (42, 26, 18, 255))
    for i, key in enumerate(keys):
        p = os.path.join(out_dir, f"{key}.png")
        if not os.path.isfile(p):
            continue
        with Image.open(p) as im:
            r, c = divmod(i, cols)
            sheet.alpha_composite(im.convert("RGBA"), (c * cell + 10, r * cell + 10))
    os.makedirs(os.path.dirname(os.path.abspath(sheet_path)), exist_ok=True)
    sheet.save(sheet_path, format="PNG")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--verify", action="store_true", help="Verify all 28 icons without regenerating")
    ap.add_argument("--sheet", type=str, default="", help="Optional contact sheet PNG output path")
    args = ap.parse_args()

    if not args.verify:
        written = generate_all(OUT_DIR)
        print(f"Generated {len(written)} icons in {OUT_DIR}")

    ok, errs = verify_all(OUT_DIR)
    if args.sheet:
        build_contact_sheet(args.sheet, OUT_DIR)
        print(f"Wrote contact sheet: {args.sheet}")
    if not ok:
        for e in errs:
            print("ERROR:", e, file=sys.stderr)
        return 1
    total = len(ICON_BUILDERS) + len(EXISTING_PRESERVED)
    print(f"Verified {total}/{total} icons (128x128 RGBA, non-empty, transparent corners).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
