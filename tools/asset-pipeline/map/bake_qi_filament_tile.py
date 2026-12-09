#!/usr/bin/env python3
"""Bake a 100% seamless tileable RGB smoke-strand filament texture for map qi ribbons.

Output:
    assets/vfx/map/map_qi_filament_tile.webp (512x256 lossless RGB WebP)

Channels:
    R — Heavy billowing turbulent curl-smoke plumes (double domain-warped fluid fBm:
        soft feathery cloudy gradients alternating between heavy dense smoke billows,
        sheer wispy vapor, and soft transparent air pockets — zero hard plastic blobs)
    G — Mixed-thickness luminous curling silk threads + soft glowing vapor halos
        (heavier luminous smoke-streaks + medium braided filaments + hair-thin curling wisps,
        each with a soft radiant glow halo and clean dark valleys between separated bundles)
    B — Smooth multi-scale periodic curl-turbulence warp field (centered around 0.5)

Usage:
    python -I tools/asset-pipeline/map/bake_qi_filament_tile.py
"""

from __future__ import annotations

from pathlib import Path
import numpy as np
from PIL import Image


WIDTH = 512
HEIGHT = 256
OUT_PATH = Path("assets/vfx/map/map_qi_filament_tile.webp")


def _fade(t: np.ndarray) -> np.ndarray:
    """Quintic Perlin fade curve for C2-continuous interpolation."""
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


def _smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / max(edge1 - edge0, 1e-8), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def periodic_value_noise(
    u: np.ndarray,
    v: np.ndarray,
    nx: int,
    ny: int,
    rng: np.random.Generator,
) -> np.ndarray:
    """100% periodic 2D value noise on an (nx, ny) toroidal lattice in [0, 1]."""
    grid = rng.random((ny, nx), dtype=np.float64)
    gx = (u * nx) % nx
    gy = (v * ny) % ny

    x0 = np.floor(gx).astype(np.int32) % nx
    y0 = np.floor(gy).astype(np.int32) % ny
    x1 = (x0 + 1) % nx
    y1 = (y0 + 1) % ny

    fx = _fade(gx - np.floor(gx))
    fy = _fade(gy - np.floor(gy))

    c00 = grid[y0, x0]
    c10 = grid[y0, x1]
    c01 = grid[y1, x0]
    c11 = grid[y1, x1]

    cx0 = c00 + (c10 - c00) * fx
    cx1 = c01 + (c11 - c01) * fx
    return cx0 + (cx1 - cx0) * fy


def periodic_fbm(
    u: np.ndarray,
    v: np.ndarray,
    octaves: list[tuple[int, int, float]],
    rng: np.random.Generator,
) -> np.ndarray:
    """Multi-octave periodic fBm normalized to [0, 1]."""
    acc = np.zeros_like(u, dtype=np.float64)
    w_sum = 0.0
    for nx, ny, w in octaves:
        acc += w * periodic_value_noise(u, v, nx, ny, rng)
        w_sum += w
    return acc / max(w_sum, 1e-8)


def periodic_ridged_fbm(
    u: np.ndarray,
    v: np.ndarray,
    octaves: list[tuple[int, int, float]],
    rng: np.random.Generator,
    power: float = 2.4,
) -> np.ndarray:
    """Multi-octave periodic ridged noise producing wispy curling fibrils."""
    acc = np.zeros_like(u, dtype=np.float64)
    w_sum = 0.0
    for nx, ny, w in octaves:
        n = periodic_value_noise(u, v, nx, ny, rng)
        ridge = np.power(np.clip(1.0 - np.abs(2.0 * n - 1.0), 0.0, 1.0), power)
        acc += w * ridge
        w_sum += w
    return acc / max(w_sum, 1e-8)


def normalize_percentile(arr: np.ndarray, lo_pct: float = 2.0, hi_pct: float = 99.5) -> np.ndarray:
    lo = float(np.percentile(arr, lo_pct))
    hi = float(np.percentile(arr, hi_pct))
    return np.clip((arr - lo) / max(hi - lo, 1e-6), 0.0, 1.0)


def _curl_from_streamfunction(psi: np.ndarray, scale_u: float, scale_v: float) -> tuple[np.ndarray, np.ndarray]:
    """Divergence-free 2D curl velocity (dpsi/dv, -dpsi/du) on the periodic torus."""
    dpsi_dv = (np.roll(psi, -1, axis=0) - np.roll(psi, 1, axis=0)) * (HEIGHT * 0.5)
    dpsi_du = (np.roll(psi, -1, axis=1) - np.roll(psi, 1, axis=1)) * (WIDTH * 0.5)
    cu = (dpsi_dv / (np.std(dpsi_dv) + 1e-6)) * scale_u
    cv = (-dpsi_du / (np.std(dpsi_du) + 1e-6)) * scale_v
    return cu, cv


def bake_filament_tile(seed: int = 20261209) -> np.ndarray:
    rng = np.random.default_rng(seed)

    # Pixel-center normalized coordinates in [0, 1) so wrap-around step from W-1 -> 0 equals 1/W.
    u_1d = (np.arange(WIDTH, dtype=np.float64) + 0.5) / WIDTH
    v_1d = (np.arange(HEIGHT, dtype=np.float64) + 0.5) / HEIGHT
    u, v = np.meshgrid(u_1d, v_1d)

    # 1. B channel: smooth multi-scale periodic fluid curl-turbulence warp field (centered ~0.5).
    warp_raw = periodic_fbm(
        u,
        v,
        [(2, 2, 0.46), (4, 4, 0.30), (8, 8, 0.16), (14, 14, 0.08)],
        rng,
    )
    b_chan = normalize_percentile(warp_raw, 1.0, 99.0)
    b_chan = np.clip(0.5 + (b_chan - float(np.mean(b_chan))) * 0.94, 0.0, 1.0)

    # Double-stage divergence-free fluid curl advection for organic billowing incense smoke & graceful curling threads.
    psi_broad = periodic_fbm(u, v, [(2, 2, 0.64), (3, 3, 0.24), (4, 5, 0.12)], rng)
    curl1_u, curl1_v = _curl_from_streamfunction(psi_broad, 0.040, 0.062)
    u_s1 = (u + curl1_u) % 1.0
    v_s1 = (v + curl1_v) % 1.0

    # Second-stage gentle swirling eddies sampled on the stage-1 advected domain (smooth billowing curls, zero kinks).
    psi_eddy = periodic_fbm(u_s1, v_s1, [(3, 4, 0.56), (5, 7, 0.30), (8, 11, 0.14)], rng)
    curl2_u, curl2_v = _curl_from_streamfunction(psi_eddy, 0.018, 0.028)
    u_adv = (u_s1 + curl2_u) % 1.0
    v_adv = (v_s1 + curl2_v) % 1.0

    # Subtle micro-wisping curl for feathery smoke edges.
    psi_micro = periodic_fbm(u_adv, v_adv, [(5, 8, 0.62), (10, 14, 0.38)], rng)
    curl3_u, curl3_v = _curl_from_streamfunction(psi_micro, 0.008, 0.013)
    u_smoke = (u_adv + curl3_u) % 1.0
    v_smoke = (v_adv + curl3_v) % 1.0

    # 2. R channel: heavy billowing turbulent curl-smoke plumes (soft cloudy billows + sheer wispy mist + air pockets).
    # Primary cloudy billow body (stretched ~2.5:1 along flow X so puffs trail and curl smoothly).
    cloud_body = periodic_fbm(
        u_smoke,
        v_smoke,
        [
            (2, 3, 0.42),
            (4, 6, 0.28),
            (8, 12, 0.17),
            (14, 22, 0.09),
            (22, 32, 0.04),
        ],
        rng,
    )
    # Wind-sheared wispy smoke tendrils wrapping & feathering off the heavy billows.
    wispy_sheer = periodic_fbm(
        (u_adv - curl2_u * 0.6 + 0.31) % 1.0,
        (v_adv + curl2_v * 0.7 + 0.19) % 1.0,
        [
            (2, 5, 0.44),
            (4, 10, 0.30),
            (8, 18, 0.17),
            (14, 28, 0.09),
        ],
        rng,
    )
    # Low-frequency billow clumping envelope: alternating heavy dense smoke puffs, sheer mist & open air across full V.
    clump_env = periodic_fbm(
        (u + curl1_u * 0.45 + 0.17) % 1.0,
        (v + curl1_v * 0.50 + 0.43) % 1.0,
        [(2, 2, 0.55), (3, 3, 0.30), (5, 5, 0.15)],
        rng,
    )
    clump_env = normalize_percentile(clump_env, 6.0, 96.0)

    smoke_mix = normalize_percentile(cloud_body * 0.60 + wispy_sheer * 0.40, 4.0, 98.5)
    heavy_puff = smoke_mix * (0.46 + 0.76 * _smoothstep(0.16, 0.84, clump_env))
    sheer_tail = wispy_sheer * 0.56
    r_combined = normalize_percentile(np.maximum(heavy_puff, sheer_tail) * 0.80 + heavy_puff * 0.20, 6.0, 99.0)
    # Soft feathery foot starting at 0.14 leaves ~20% quiet transparent air while preserving long, gossamer smoke gradients.
    r_chan = np.power(np.clip((r_combined - 0.14) / 0.86, 0.0, 1.0), 1.06)

    # 3. G channel: mixed-thickness luminous curling silk threads + soft glowing vapor halos.
    # Advect lateral thread offsets smoothly with broad fluid curl so strands flow in graceful sweeping arcs (no kinks).
    lat_broad = curl1_v * 0.82 + (periodic_fbm(u, v, [(2, 2, 0.68), (4, 3, 0.32)], rng) - 0.5) * 0.11
    lat_eddy = curl2_v * 0.42 + (periodic_fbm((u + 0.37) % 1.0, (v + 0.21) % 1.0, [(4, 3, 0.64), (7, 5, 0.36)], rng) - 0.5) * 0.032
    surge_field = normalize_percentile(periodic_fbm(u_adv, v_adv, [(3, 4, 0.56), (6, 8, 0.44)], rng), 5.0, 95.0)

    braid = np.zeros_like(u, dtype=np.float64)
    halo_acc = np.zeros_like(u, dtype=np.float64)
    strand_specs = [
        # (y0, amp1, k1, ph1, amp2, k2, ph2, sigma_v, bright, pinch_k, pinch_ph, lat_scale, gap_bias, halo_w)
        # 2 heavier luminous smoky-core streaks (soft luminous vapor streams like Image 2 purple/orange/blue cores)
        (0.50, 0.105, 1, 0.06, 0.038, 2, 0.43, 0.034, 1.00, 2, 0.15, 0.95, 0.10, 0.46),
        (0.45, 0.120, 1, 0.54, 0.042, 3, 0.21, 0.025, 0.96, 3, 0.58, 1.05, 0.14, 0.40),
        # 2 crisp medium-fine luminous silk filaments weaving & crossing smoothly through the smoke
        (0.26, 0.098, 1, 0.81, 0.036, 2, 0.14, 0.017, 0.95, 2, 0.34, 1.12, 0.16, 0.36),
        (0.74, 0.096, 1, 0.33, 0.034, 2, 0.67, 0.016, 0.94, 2, 0.51, 1.12, 0.16, 0.36),
        # 2 delicate glowing stray hair-filaments peeling away & curling gracefully
        (0.57, 0.086, 2, 0.25, 0.032, 3, 0.79, 0.012, 0.92, 3, 0.74, 1.16, 0.20, 0.32),
        (0.37, 0.082, 2, 0.66, 0.030, 3, 0.11, 0.011, 0.90, 2, 0.88, 1.18, 0.22, 0.30),
    ]
    for y0, a1, k1, p1, a2, k2, p2, sig, bright, pk, pph, lsc, gbias, hw in strand_specs:
        y_path = (
            y0
            + a1 * np.sin(2.0 * np.pi * (k1 * u + p1))
            + a2 * np.sin(2.0 * np.pi * (k2 * u + p2))
            + (lat_broad + lat_eddy) * lsc
        ) % 1.0
        dv = np.abs(v - y_path)
        dv = np.minimum(dv, 1.0 - dv)
        pinch_wave = 0.5 + 0.5 * np.sin(2.0 * np.pi * (pk * u + pph) + 1.8 * (b_chan - 0.5))
        pinch = np.clip((pinch_wave * 0.62 + surge_field * 0.38 - gbias) / max(1.0 - gbias, 0.15), 0.0, 1.0)
        sig_u = sig * (0.58 + 0.72 * pinch)
        intensity = bright * (0.38 + 0.62 * np.power(pinch, 0.72))

        # Bright luminous filament core + wide soft glowing vapor halo so threads never look like dry wireframe scratches!
        core = np.exp(-0.5 * (dv / np.maximum(sig_u, 0.006)) ** 2) * intensity
        glow_halo = np.exp(-0.5 * (dv / np.maximum(sig_u * 2.65, 0.019)) ** 2) * intensity * hw
        braid = 1.0 - (1.0 - braid) * (1.0 - np.clip(core, 0.0, 0.98))
        halo_acc = 1.0 - (1.0 - halo_acc) * (1.0 - np.clip(glow_halo, 0.0, 0.78))

    # Fine fluid-advected wispy micro-fibrils fraying smoothly off the threads like incense smoke wisps.
    fibrils_a = periodic_ridged_fbm(
        u_adv,
        v_adv,
        [(3, 6, 0.52), (6, 12, 0.34), (10, 20, 0.14)],
        rng,
        power=2.4,
    )
    fibrils_b = periodic_ridged_fbm(
        (u_adv - curl2_u * 0.5 + 0.41) % 1.0,
        (v_adv + curl2_v * 0.6 + 0.23) % 1.0,
        [(4, 8, 0.54), (8, 16, 0.32), (12, 24, 0.14)],
        rng,
        power=2.6,
    )
    fibrils = normalize_percentile(fibrils_a * 0.58 + fibrils_b * 0.42, 34.0, 99.4)
    fibrils = np.power(np.clip((fibrils - 0.26) / 0.74, 0.0, 1.0), 1.25)

    g_raw = np.maximum(braid, np.maximum(halo_acc * 0.76, fibrils * 0.44)) + braid * fibrils * 0.22
    g_norm = normalize_percentile(g_raw, 10.0, 99.4)
    g_chan = np.power(np.clip((g_norm - 0.10) / 0.90, 0.0, 1.0), 1.06)

    rgb = np.stack([r_chan, g_chan, b_chan], axis=-1)
    return np.clip(np.round(rgb * 255.0), 0, 255).astype(np.uint8)


def verify_seam(rgb: np.ndarray) -> None:
    arr = rgb.astype(np.float64)
    seam_x = np.abs(arr[:, 0, :] - arr[:, -1, :])
    step_x = np.abs(arr[:, 1, :] - arr[:, 0, :])
    seam_y = np.abs(arr[0, :, :] - arr[-1, :, :])
    step_y = np.abs(arr[1, :, :] - arr[0, :, :])

    print(
        f"X seam mean={seam_x.mean():.3f} (interior 1px mean={step_x.mean():.3f}), "
        f"max={seam_x.max():.1f} (interior max={step_x.max():.1f})"
    )
    print(
        f"Y seam mean={seam_y.mean():.3f} (interior 1px mean={step_y.mean():.3f}), "
        f"max={seam_y.max():.1f} (interior max={step_y.max():.1f})"
    )
    assert seam_x.mean() <= step_x.mean() * 1.35 + 0.5, "X seam discontinuity detected!"
    assert seam_y.mean() <= step_y.mean() * 1.35 + 0.5, "Y seam discontinuity detected!"


def main() -> None:
    rgb = bake_filament_tile()
    verify_seam(rgb)
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    img = Image.fromarray(rgb, mode="RGB")
    img.save(OUT_PATH, format="WEBP", lossless=True, method=6)
    size_kb = OUT_PATH.stat().st_size / 1024.0
    print(f"Wrote {OUT_PATH} ({WIDTH}x{HEIGHT} lossless RGB WebP, {size_kb:.1f} KB)")


if __name__ == "__main__":
    main()
