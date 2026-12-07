#!/usr/bin/env python3
"""Painted Song-Ming Xianxia Multi-Layer Rig Generator (Path 2) via Gemini Image + Chroma-Key Despill.

Generates 7 crisp, full-color Song-Ming painterly Xianxia VFX rig pieces under `assets/vfx/xianxia/`:
  1. bagua_ring_outer.webp   (512x512 RGBA) — hollow antique-brass & sumi-ink Bagua outer ring
  2. bagua_ring_inner.webp   (512x512 RGBA) — hollow tarnished-gold & pale-jade inner compass filigree ring
  3. jade_lotus_base.webp    (512x512 RGBA) — lush low 3/4 Sacred Jade Lotus cupping golden dew
  4. sword_intent_blade.webp (256x256 RGBA) — sleek upright golden-jade spirit flying sword
  5. iron_chain_link.webp    (512x128 RGBA) — horizontal forged black-iron spirit chain (hollow links)
  6. curse_seal_lock.webp    (256x256 RGBA) — cinnabar-and-obsidian Daoist spirit binding seal lock
  7. golden_temple_bell.webp (512x512 RGBA) — upright antique-brass Daoist temple bell (crown loop top)

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_xianxia_rigs.py
  python -I tools/asset-pipeline/vfx/gen_xianxia_rigs.py --only bagua_ring_outer iron_chain_link
  python -I tools/asset-pipeline/vfx/gen_xianxia_rigs.py --reprocess-only
"""

from __future__ import annotations

import argparse
import base64
import collections
import io
import os
import sys
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageFilter

REPO_ROOT = Path(__file__).resolve().parents[3]
OUT_DIR = REPO_ROOT / "assets" / "vfx" / "xianxia"
RAW_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "xianxia-raw"

GEMINI_MODEL_PREFERENCE: tuple[str, ...] = (
    "gemini-nano-banana-2.1",
    "gemini-3.1-flash-image",
    "gemini-3.1-flash-image-preview",
    "gemini-2.5-flash-image",
    "gemini-3-pro-image",
)

WEBP_QUALITY = 92


@dataclass(frozen=True)
class RigSpec:
    """Specification for a single painted Xianxia rig asset."""

    rig_id: str
    description: str
    target_size: tuple[int, int] = (512, 512)
    aspect_ratio: str = "1:1"
    padding_x_frac: float = 0.06
    padding_y_frac: float = 0.06
    min_coverage: float = 0.08
    max_coverage: float = 0.72
    allow_interior_holes: bool = False
    min_center_hole_frac: float = 0.0
    extra_rules: str = ""


RIG_SPECS: tuple[RigSpec, ...] = (
    RigSpec(
        rig_id="bagua_ring_outer",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.04,
        padding_y_frac=0.04,
        min_coverage=0.14,
        max_coverage=0.52,
        allow_interior_holes=True,
        min_center_hole_frac=0.60,
        description=(
            "One single ornate circular antique-brass and dark sumi-ink Chinese Daoist Bagua Formation Outer Ring "
            "viewed strictly flat straight-on orthographic top-down (a PERFECT geometric circle, ZERO perspective tilt). "
            "The ring MUST be a VERY SLENDER, THIN sculpted antique-brass circular halo hoop around the outer rim "
            "(total band radial thickness strictly narrow — ONLY 9% to 11% of the total outer diameter, like a delicate "
            "astrological halo hoop, NOT a thick heavy donut!), inlaid along the thin hoop with eight crisp evenly spaced "
            "traditional abstract 3-bar trigram line segments (solid and broken brass bars only — ZERO readable Chinese "
            "characters, ZERO English letters, ZERO numbers) and fine gilded cloud-scroll rim engraving with warm luminous "
            "gold highlights and dark sumi-ink recesses. "
            "CRITICAL: The entire open circular interior inside the slender ring MUST be HUGE — at least 74% to 78% of "
            "the total outer diameter — 100% COMPLETELY EMPTY AND HOLLOW, filled strictly with uniform flat #FF00FF "
            "chroma-key magenta (ZERO yin-yang taiji symbol, ZERO center disc, ZERO spokes, ZERO crossbars, ZERO inner mist)"
        ),
        extra_rules="Very thin slender circular halo hoop (<= 11% radial band thickness); huge >= 74% empty #FF00FF hollow center.",
    ),
    RigSpec(
        rig_id="bagua_ring_inner",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.05,
        padding_y_frac=0.05,
        min_coverage=0.12,
        max_coverage=0.52,
        allow_interior_holes=True,
        min_center_hole_frac=0.58,
        description=(
            "One single ornate delicate Inner Daoist Compass Filigree Ring viewed strictly flat straight-on orthographic "
            "top-down (a PERFECT geometric circle, ZERO perspective tilt). "
            "A slender sculpted tarnished-gold and pale celadon-jade etched circular ring band (band thickness about "
            "15% of the outer diameter) engraved with crisp fine radiating compass tick-notches, delicate Daoist cloud-scroll "
            "filigree, and tiny burnished bronze star-studs with luminous pale-gold highlights (strictly abstract ornamental "
            "filigree and geometric tick marks — ZERO readable Chinese characters, ZERO English letters, ZERO numbers). "
            "CRITICAL: The entire interior inside the ring (at least 62% of the total diameter) MUST be 100% COMPLETELY "
            "EMPTY AND HOLLOW, filled strictly with the uniform flat #FF00FF chroma-key magenta background — "
            "ZERO center emblem, ZERO needle, ZERO spokes, ZERO inner glow or mist inside the hollow center"
        ),
        extra_rules="Strictly a hollow circular filigree ring band only; the whole inner circle must be pure flat #FF00FF magenta.",
    ),
    RigSpec(
        rig_id="jade_lotus_base",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.06,
        padding_y_frac=0.06,
        min_coverage=0.18,
        max_coverage=0.72,
        allow_interior_holes=False,
        description=(
            "One single lush full-color Song-Ming painterly Sacred Jade Lotus blossom viewed from a graceful low 3/4 "
            "front angle (sitting horizontally like a blooming lotus throne/pedestal base). "
            "Richly layered translucent celadon-jade, emerald-jade, and warm pearlescent-ivory lotus petals fanning gracefully "
            "outward and cupping a softly glowing warm golden-amber dew and golden stamen heart at the center, "
            "with crisp painterly oil-and-ink brushwork, fine petal venation, and luminous ivory-gold rim highlights. "
            "STRICT COLOR RULE: Strictly jade, emerald, celadon, pearlescent ivory, and warm gold — ZERO pink, ZERO rose, "
            "ZERO purple, ZERO magenta tint anywhere on the petals; NO stem, NO lily pad, NO water ripples beneath"
        ),
    ),
    RigSpec(
        rig_id="sword_intent_blade",
        target_size=(256, 256),
        aspect_ratio="1:1",
        padding_x_frac=0.10,
        padding_y_frac=0.08,
        min_coverage=0.025,
        max_coverage=0.45,
        allow_interior_holes=True,
        description=(
            "One single sleek, clean celestial painterly Golden-Jade Spirit Flying Sword (classical double-edged Chinese jian) "
            "pointing strictly straight UPWARD (razor-sharp sword tip centered at 12 o'clock top, short hilt and neat "
            "straight hanging golden silk tassel centered at 6 o'clock bottom, strictly vertical straight alignment with ZERO tilt). "
            "Broad, clearly readable luminous pale-gold and jade-ivory energy-forged double-edged straight blade with a gleaming "
            "antique-gold central ridge spine, bright luminous celadon-ivory beveled cutting edges, a clean sculpted antique-brass "
            "lotus crossguard, and a wrapped jade-and-gold grip. "
            "STRICT SILHOUETTE RULE: Clean solid double-edged sword silhouette ONLY — NO vines, NO ribbons, NO energy spirals, "
            "NO floating wisps wrapping around the blade, ZERO outer glow bleeding onto the #FF00FF magenta background, "
            "rich full-color Song-Ming painterly xianxia game art, strictly ONE single upright sword"
        ),
        extra_rules="Strictly vertical 12-to-6 o'clock alignment; completely clean blade with NO wrapped ribbons or vines.",
    ),
    RigSpec(
        rig_id="iron_chain_link",
        target_size=(512, 128),
        aspect_ratio="16:9",
        padding_x_frac=0.03,
        padding_y_frac=0.12,
        min_coverage=0.16,
        max_coverage=0.68,
        allow_interior_holes=True,
        description=(
            "One single straight horizontal Heavy Forged Black-Iron Spirit Chain stretching completely straight left-to-right "
            "across the full horizontal width of the image (strictly horizontal straight line, ZERO curve, ZERO sag, ZERO diagonal tilt). "
            "Composed of 7 interlocking heavy thick forged dark charcoal-iron oval chain links viewed straight-on from the front, "
            "weathered hammered obsidian-iron steel with crisp specular bevel highlights and faint glowing cinnabar-amber "
            "abstract etched rune glints on the metal links. "
            "CRITICAL: The open interior hole inside every oval iron link MUST cleanly show the flat solid #FF00FF chroma-key "
            "magenta background through the hole, ZERO purple or magenta reflections on the iron metal"
        ),
        extra_rules="Strictly straight horizontal 7-link chain centered vertically; clean open #FF00FF holes inside each link.",
    ),
    RigSpec(
        rig_id="curse_seal_lock",
        target_size=(256, 256),
        aspect_ratio="1:1",
        padding_x_frac=0.08,
        padding_y_frac=0.08,
        min_coverage=0.22,
        max_coverage=0.72,
        allow_interior_holes=False,
        description=(
            "One single ornate heavy circular/octagonal Cinnabar-and-Obsidian Spirit Binding Seal Lock medallion viewed "
            "strictly flat straight-on from the front. "
            "Forged dark obsidian-iron octagonal amulet plate rimmed with weathered tarnished-bronze bezel and eight small "
            "bronze corner rivets, deeply inlaid at the center with bold glowing crimson-vermilion and molten-amber abstract "
            "Daoist binding knotwork sigil bands (strictly abstract symmetrical geometric knotwork — ZERO readable Chinese "
            "characters, ZERO English letters, ZERO numbers), rich Song-Ming dark-fantasy painterly oil-and-ink metalwork "
            "with crisp dark sumi-ink bevels and warm bronze rim highlights"
        ),
    ),
    RigSpec(
        rig_id="golden_temple_bell",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.08,
        padding_y_frac=0.06,
        min_coverage=0.20,
        max_coverage=0.72,
        allow_interior_holes=True,
        description=(
            "One single ornate painted Antique-Brass Daoist Temple Bell (classical Chinese ritual hanging bell) hanging "
            "strictly straight UPRIGHT straight-on front view (ZERO tilt). "
            "Features a sculpted antique-bronze double-dragon/cloud suspension crown loop at the very top center (12 o'clock) "
            "with a clean hollow opening inside the top loop, a richly textured weathered antique-brass and burnished-gold "
            "bell body engraved with classical raised cloud-scroll and dragon-scale relief bands (strictly ornamental reliefs — "
            "ZERO readable Chinese characters, ZERO English letters, ZERO numbers), flaring into a graceful scalloped "
            "bronze lower rim at the bottom with warm luminous gilded highlights along the flared rim edge. "
            "Rich Song-Ming painterly oil-and-ink game illustration style, NO wooden beam, NO rope, NO clapper hanging outside"
        ),
        extra_rules="Strictly upright centered hanging bell with crown suspension loop at top center and scalloped rim at bottom.",
    ),
)


def read_gemini_api_key() -> str:
    """Read GEMINI_API_KEY from Windows HKCU\\Environment via winreg (fallback to process env).

    Never prints or logs the key value.
    """
    if sys.platform == "win32":
        try:
            import winreg  # type: ignore[import-not-found]

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as reg_key:
                val, _ = winreg.QueryValueEx(reg_key, "GEMINI_API_KEY")
                if isinstance(val, str) and val.strip():
                    return val.strip()
        except OSError:
            pass
    env_val = os.environ.get("GEMINI_API_KEY", "").strip()
    if env_val:
        return env_val
    raise RuntimeError("GEMINI_API_KEY was not found in HKCU\\Environment or process environment.")


def resolve_gemini_model(api_key: str) -> str:
    """Resolve `gemini-nano-banana-2.1` or best available Gemini image model."""
    from google import genai  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    available: set[str] = set()
    for m in client.models.list():
        name = str(getattr(m, "name", "") or "").strip()
        if not name:
            continue
        short = name[len("models/") :] if name.startswith("models/") else name
        available.add(short)
    for pref in GEMINI_MODEL_PREFERENCE:
        if pref in available:
            return pref
    for cand in sorted(available):
        low = cand.lower()
        if any(tok in low for tok in ("banana", "image")):
            return cand
    raise RuntimeError("No Gemini image generation model found via client.models.list().")


def build_rig_prompt(spec: RigSpec) -> str:
    """Build a chroma-key magenta isolation prompt for a full-color Song-Ming Xianxia rig piece."""
    return (
        "Single isolated full-color 2D game VFX asset painted in high-craft Song-Ming Chinese dark-fantasy xianxia "
        "painterly oil-and-ink illustration style (matching rich burnished antique-brass, celadon jade, weathered iron, "
        "and cinnabar lacquer game assets — NEVER monochrome white mask, NEVER flat vector clip-art). "
        "Flat, completely uniform, solid bright chroma-key magenta (#FF00FF) studio background filling the entire "
        "canvas edge-to-edge with a clean empty solid #FF00FF magenta margin around all four sides. "
        f"Centered subject: {spec.description}. "
        "Crisp clean silhouette edges against the flat #FF00FF magenta background so it keys out cleanly. "
        "STRICT RULES: ONLY this single isolated painted object in the center — "
        "ZERO drop shadow on the background, ZERO cast shadow, ZERO glowing aura halo bleeding onto the magenta, "
        "ZERO gradient in the background, ZERO vignette, ZERO frame, ZERO border, ZERO pedestal, "
        "ZERO readable English letters, ZERO readable Chinese characters, ZERO numbers, ZERO watermark, "
        "ZERO extra floating particles or debris."
        + (f" {spec.extra_rules}" if spec.extra_rules else "")
    )


def _extract_image_bytes(response: Any) -> bytes:
    candidates = getattr(response, "candidates", None) or []
    for cand in candidates:
        content = getattr(cand, "content", None)
        parts = getattr(content, "parts", None) or []
        for part in parts:
            inline = getattr(part, "inline_data", None)
            if inline is None:
                continue
            raw = getattr(inline, "data", None)
            if isinstance(raw, (bytes, bytearray)) and raw:
                return bytes(raw)
            if isinstance(raw, str) and raw.strip():
                return base64.b64decode(raw)
    raise RuntimeError("Gemini response contained no image inline_data.")


def generate_raw_rig(spec: RigSpec, model_id: str, api_key: str) -> bytes:
    """Call Gemini image model to generate one raw rig PNG on chroma-key magenta."""
    from google import genai  # type: ignore[import-not-found]
    from google.genai import types  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    prompt = build_rig_prompt(spec)
    use_image_config = True
    last_err = ""

    for attempt in range(4):
        try:
            cfg_kwargs: dict[str, Any] = {"response_modalities": ["IMAGE"]}
            if use_image_config:
                cfg_kwargs["image_config"] = types.ImageConfig(aspect_ratio=spec.aspect_ratio)
            resp = client.models.generate_content(
                model=model_id,
                contents=prompt,
                config=types.GenerateContentConfig(**cfg_kwargs),
            )
            return _extract_image_bytes(resp)
        except Exception as exc:
            err_s = str(exc)
            last_err = err_s[:400]
            if use_image_config and ("image_config" in err_s.lower() or "aspect_ratio" in err_s.lower()):
                use_image_config = False
                continue
            if attempt < 3:
                time.sleep(6 * (attempt + 1))
                continue
            raise RuntimeError(f"Gemini generation failed for {spec.rig_id}: {last_err}") from exc
    raise RuntimeError(f"Gemini generation failed for {spec.rig_id}: {last_err}")


def _rgb_to_hsv_np(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Vectorized RGB [0..1] -> (H [0..360], S [0..1], V [0..1])."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    cmax = np.maximum(np.maximum(r, g), b)
    cmin = np.minimum(np.minimum(r, g), b)
    delta = cmax - cmin

    h = np.zeros_like(cmax)
    nz = delta > 1e-6
    rm = nz & (cmax == r)
    gm = nz & (cmax == g) & (~rm)
    bm = nz & (~rm) & (~gm)
    h[rm] = (60.0 * (((g[rm] - b[rm]) / delta[rm]) % 6.0)) % 360.0
    h[gm] = (60.0 * (((b[gm] - r[gm]) / delta[gm]) + 2.0)) % 360.0
    h[bm] = (60.0 * (((r[bm] - g[bm]) / delta[bm]) + 4.0)) % 360.0

    s = np.where(cmax > 1e-6, delta / np.maximum(cmax, 1e-6), 0.0)
    return h, s, cmax


def _dilate_bool(mask: np.ndarray, radius: int = 1) -> np.ndarray:
    """Fast 3x3 morphological dilation repeated `radius` times."""
    out = mask.copy()
    for _ in range(radius):
        p = np.pad(out, 1, mode="edge")
        out = (
            p[:-2, :-2] | p[:-2, 1:-1] | p[:-2, 2:]
            | p[1:-1, :-2] | p[1:-1, 1:-1] | p[1:-1, 2:]
            | p[2:, :-2] | p[2:, 1:-1] | p[2:, 2:]
        )
    return out


def _flood_fill_from_seeds(bg_candidate: np.ndarray, seeds: np.ndarray) -> np.ndarray:
    """4-connected BFS flood-fill over `bg_candidate` starting from all True cells in `seeds`."""
    h, w = bg_candidate.shape
    visited = np.zeros((h, w), dtype=bool)
    queue: collections.deque[tuple[int, int]] = collections.deque()

    sy, sx = np.where(seeds & bg_candidate)
    for y, x in zip(sy.tolist(), sx.tolist()):
        visited[y, x] = True
        queue.append((y, x))

    while queue:
        cy, cx = queue.popleft()
        if cy > 0 and bg_candidate[cy - 1, cx] and not visited[cy - 1, cx]:
            visited[cy - 1, cx] = True
            queue.append((cy - 1, cx))
        if cy + 1 < h and bg_candidate[cy + 1, cx] and not visited[cy + 1, cx]:
            visited[cy + 1, cx] = True
            queue.append((cy + 1, cx))
        if cx > 0 and bg_candidate[cy, cx - 1] and not visited[cy, cx - 1]:
            visited[cy, cx - 1] = True
            queue.append((cy, cx - 1))
        if cx + 1 < w and bg_candidate[cy, cx + 1] and not visited[cy, cx + 1]:
            visited[cy, cx + 1] = True
            queue.append((cy, cx + 1))

    return visited


def chroma_key_and_despill(
    raw_img: Image.Image,
    allow_interior_holes: bool = False,
) -> Image.Image:
    """Remove chroma-key magenta via border-seeded (+ optional interior-hole) flood-fill & despill."""
    rgb_img = raw_img.convert("RGB")
    rgb = np.asarray(rgb_img, dtype=np.float32) / 255.0
    h, w, _ = rgb.shape

    cs = max(4, min(16, h // 16, w // 16))
    corners = np.concatenate(
        [
            rgb[:cs, :cs].reshape(-1, 3),
            rgb[:cs, -cs:].reshape(-1, 3),
            rgb[-cs:, :cs].reshape(-1, 3),
            rgb[-cs:, -cs:].reshape(-1, 3),
        ],
        axis=0,
    )
    bg_color = np.median(corners, axis=0)

    dist_bg = np.linalg.norm(rgb - bg_color[None, None, :], axis=-1)
    hue, sat, val = _rgb_to_hsv_np(rgb)
    in_magenta_hue = (hue >= 272.0) & (hue <= 332.0)
    magenta_excess = np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]

    bg_candidate = (dist_bg < 0.34) | (in_magenta_hue & (sat > 0.38) & (val > 0.30) & (magenta_excess > 0.16))

    border_seeds = np.zeros((h, w), dtype=bool)
    border_seeds[0, :] = True
    border_seeds[h - 1, :] = True
    border_seeds[:, 0] = True
    border_seeds[:, w - 1] = True

    if allow_interior_holes:
        interior_seeds = (dist_bg < 0.28) & in_magenta_hue & (sat > 0.42) & (val > 0.32) & (magenta_excess > 0.20)
        seeds = border_seeds | interior_seeds
    else:
        seeds = border_seeds

    bg_mask = _flood_fill_from_seeds(bg_candidate, seeds)

    fringe_outer = _dilate_bool(bg_mask, radius=3) & (~bg_mask)
    fringe_tight = _dilate_bool(bg_mask, radius=2) & (~bg_mask)

    alpha = np.where(bg_mask, 0.0, 1.0).astype(np.float32)

    fringe_mag_score = np.clip((magenta_excess - 0.02) / 0.34, 0.0, 1.0) * np.where(in_magenta_hue, 1.0, 0.35)
    fringe_dist_alpha = np.clip((dist_bg - 0.16) / 0.44, 0.0, 1.0)
    fringe_alpha = np.minimum(fringe_dist_alpha, 1.0 - fringe_mag_score * 0.92)
    alpha = np.where(fringe_tight, np.minimum(alpha, fringe_alpha), alpha)
    alpha = np.where(alpha < 0.08, 0.0, alpha)

    # Despill magenta excess on outer fringe and any semi-transparent pixels.
    clean_rgb = rgb.copy()
    spill = np.maximum(0.0, np.minimum(clean_rgb[..., 0], clean_rgb[..., 2]) - clean_rgb[..., 1])
    despill_zone = fringe_outer | (alpha < 0.96)
    clean_rgb[..., 0] = np.where(
        despill_zone, np.maximum(clean_rgb[..., 1], clean_rgb[..., 0] - spill * 0.98), clean_rgb[..., 0]
    )
    clean_rgb[..., 2] = np.where(
        despill_zone, np.maximum(clean_rgb[..., 1], clean_rgb[..., 2] - spill * 0.98), clean_rgb[..., 2]
    )

    # Iteratively bleed clean interior RGB outward into fringe & transparent pixels (zero pink mipmaps).
    solid = (alpha >= 0.92) & (~fringe_tight)
    cur_rgb = clean_rgb.copy()
    known = solid.copy()
    for _ in range(8):
        if np.all(known):
            break
        acc = np.zeros_like(cur_rgb)
        cnt = np.zeros((h, w), dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            y0_s = max(0, -dy)
            y1_s = h - max(0, dy)
            x0_s = max(0, -dx)
            x1_s = w - max(0, dx)
            y0_d = max(0, dy)
            y1_d = h - max(0, -dy)
            x0_d = max(0, dx)
            x1_d = w - max(0, -dx)
            k_slice = known[y0_s:y1_s, x0_s:x1_s]
            acc[y0_d:y1_d, x0_d:x1_d] += cur_rgb[y0_s:y1_s, x0_s:x1_s] * k_slice[..., None]
            cnt[y0_d:y1_d, x0_d:x1_d] += k_slice.astype(np.float32)
        fill_mask = (~known) & (cnt > 0.0)
        if not np.any(fill_mask):
            break
        avg = acc[fill_mask] / cnt[fill_mask, None]
        cur_rgb[fill_mask] = avg
        non_spill_semi = fill_mask & (alpha > 0.25) & (spill <= 0.03)
        cur_rgb[non_spill_semi] = clean_rgb[non_spill_semi] * 0.65 + cur_rgb[non_spill_semi] * 0.35
        known[fill_mask] = True

    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[..., :3] = np.clip(np.rint(cur_rgb * 255.0), 0, 255).astype(np.uint8)
    rgba[..., 3] = np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8)
    return Image.fromarray(rgba, mode="RGBA")


def trim_and_fit(
    rgba_img: Image.Image,
    target_size: tuple[int, int],
    padding_x_frac: float = 0.06,
    padding_y_frac: float = 0.06,
) -> Image.Image:
    """Auto-trim transparent margins and fit centered into `target_size` (W, H) preserving aspect ratio."""
    arr = np.asarray(rgba_img, dtype=np.uint8)
    ys, xs = np.where(arr[..., 3] > 20)
    if ys.size == 0 or xs.size == 0:
        raise RuntimeError("Chroma-key produced a completely empty transparent image.")

    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    cropped = rgba_img.crop((x0, y0, x1, y1))

    tw, th = target_size
    cw, ch = cropped.size
    inner_w = max(32, int(round(tw * (1.0 - 2.0 * padding_x_frac))))
    inner_h = max(32, int(round(th * (1.0 - 2.0 * padding_y_frac))))
    scale = min(inner_w / float(cw), inner_h / float(ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))

    # Premultiplied-alpha LANCZOS resize so zero dark or pink edge fringes appear.
    c_arr = np.asarray(cropped, dtype=np.float32)
    a_f = c_arr[..., 3:4] / 255.0
    premult = np.concatenate([c_arr[..., :3] * a_f, c_arr[..., 3:4]], axis=-1)
    pm_img = Image.fromarray(np.clip(np.rint(premult), 0, 255).astype(np.uint8), mode="RGBA")
    pm_resized = pm_img.resize((nw, nh), Image.LANCZOS)
    r_arr = np.asarray(pm_resized, dtype=np.float32)
    ra = r_arr[..., 3:4] / 255.0
    unpremult_rgb = np.where(ra > 1e-3, r_arr[..., :3] / np.maximum(ra, 1e-3), 0.0)
    rgb_u8 = np.clip(np.rint(unpremult_rgb), 0, 255).astype(np.uint8)
    sharp_rgb = np.asarray(
        Image.fromarray(rgb_u8, mode="RGB").filter(ImageFilter.UnsharpMask(radius=0.8, percent=50, threshold=2)),
        dtype=np.uint8,
    )
    a_u8 = np.clip(np.rint(r_arr[..., 3]), 0, 255).astype(np.uint8)
    a_u8 = np.where(a_u8 < 8, 0, a_u8).astype(np.uint8)

    # Bleed solid RGB 2px into transparent canvas around resized sprite so linear filtering never samples black.
    final_prop = Image.fromarray(np.dstack([sharp_rgb, a_u8]), mode="RGBA")
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    ox = (tw - nw) // 2
    oy = (th - nh) // 2
    canvas.paste(final_prop, (ox, oy))
    return canvas


def _measure_hollow_center_frac(alpha: np.ndarray) -> float:
    """Measure the largest transparent centered circle diameter as a fraction of outer non-empty diameter."""
    h, w = alpha.shape
    ys, xs = np.where(alpha > 20)
    if ys.size == 0:
        return 0.0
    outer_diam = max(float(ys.max() - ys.min() + 1), float(xs.max() - xs.min() + 1))
    cy = 0.5 * (ys.min() + ys.max())
    cx = 0.5 * (xs.min() + xs.max())
    yy, xx = np.ogrid[:h, :w]
    dist = np.sqrt((yy - cy) ** 2 + (xx - cx) ** 2)
    opaque_dists = dist[alpha > 20]
    if opaque_dists.size == 0 or outer_diam <= 1.0:
        return 0.0
    # Use 0.5th percentile to ignore 1-2 stray speckles while measuring true inner hole radius.
    inner_r = float(np.percentile(opaque_dists, 0.5))
    return (2.0 * inner_r) / outer_diam


def qc_rig(webp_path: Path, spec: RigSpec) -> dict[str, Any]:
    """Run automated QC checks on a saved Xianxia rig RGBA WebP."""
    img = Image.open(webp_path).convert("RGBA")
    arr = np.asarray(img, dtype=np.uint8)
    h, w, _ = arr.shape
    alpha = arr[..., 3]
    coverage = float(np.mean(alpha > 20))
    corners = [int(alpha[0, 0]), int(alpha[0, w - 1]), int(alpha[h - 1, 0]), int(alpha[h - 1, w - 1])]
    corner_max = max(corners)
    border_max = int(max(alpha[0, :].max(), alpha[h - 1, :].max(), alpha[:, 0].max(), alpha[:, w - 1].max()))

    r = arr[..., 0].astype(np.int16)
    g = arr[..., 1].astype(np.int16)
    b = arr[..., 2].astype(np.int16)
    mag_halo = (alpha > 24) & (r > 185) & (b > 185) & (g < 85)
    halo_px = int(np.sum(mag_halo))

    center_hole_frac = _measure_hollow_center_frac(alpha) if spec.min_center_hole_frac > 0.0 else 0.0
    size_kb = round(webp_path.stat().st_size / 1024.0, 2)
    flags: list[str] = []
    if (w, h) != spec.target_size:
        flags.append(f"BAD_SIZE({w}x{h} != {spec.target_size[0]}x{spec.target_size[1]})")
    if corner_max != 0:
        flags.append(f"CORNER_ALPHA({corner_max})")
    if border_max > 12:
        flags.append(f"BORDER_CLIP({border_max})")
    if coverage < spec.min_coverage or coverage > spec.max_coverage:
        flags.append(f"COVERAGE_RANGE({coverage * 100:.1f}%)")
    if halo_px > 0:
        flags.append(f"MAGENTA_HALO({halo_px}px)")
    if spec.min_center_hole_frac > 0.0 and center_hole_frac < spec.min_center_hole_frac:
        flags.append(f"CENTER_HOLE_SMALL({center_hole_frac * 100:.1f}% < {spec.min_center_hole_frac * 100:.0f}%)")

    return {
        "path": str(webp_path.relative_to(REPO_ROOT).as_posix()),
        "size": [w, h],
        "size_kb": size_kb,
        "coverage_pct": round(coverage * 100.0, 1),
        "corner_alpha_max": corner_max,
        "border_alpha_max": border_max,
        "magenta_halo_px": halo_px,
        "center_hole_pct": round(center_hole_frac * 100.0, 1),
        "flags": flags,
        "pass": len(flags) == 0,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate 7 painted Song-Ming Xianxia VFX rig pieces (Path 2).")
    parser.add_argument("--only", nargs="*", default=None, help="Optional subset of rig IDs to generate.")
    parser.add_argument("--reprocess-only", action="store_true", help="Re-key existing raw PNGs without calling Gemini.")
    args = parser.parse_args()

    selected = list(RIG_SPECS)
    if args.only:
        wanted = set(args.only)
        selected = [s for s in RIG_SPECS if s.rig_id in wanted]
        if not selected:
            print(f"No matching rigs for --only {args.only}. Valid: {[s.rig_id for s in RIG_SPECS]}")
            return 1

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    api_key = ""
    model_id = ""
    if not args.reprocess_only:
        api_key = read_gemini_api_key()
        model_id = resolve_gemini_model(api_key)
        print(f"Using Gemini image model: {model_id}")

    all_pass = True
    for spec in selected:
        raw_path = RAW_DIR / f"{spec.rig_id}_raw.png"
        out_path = OUT_DIR / f"{spec.rig_id}.webp"

        if not args.reprocess_only:
            print(f"[GEN] {spec.rig_id} ({spec.target_size[0]}x{spec.target_size[1]}) ...", flush=True)
            img_bytes = generate_raw_rig(spec, model_id, api_key)
            raw_im = Image.open(io.BytesIO(img_bytes))
            raw_im.save(raw_path, format="PNG")
        else:
            if not raw_path.exists():
                print(f"[SKIP] Missing raw file: {raw_path}")
                all_pass = False
                continue
            raw_im = Image.open(raw_path)

        keyed = chroma_key_and_despill(raw_im, allow_interior_holes=spec.allow_interior_holes)
        final_img = trim_and_fit(
            keyed,
            target_size=spec.target_size,
            padding_x_frac=spec.padding_x_frac,
            padding_y_frac=spec.padding_y_frac,
        )
        final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)

        qc = qc_rig(out_path, spec)
        status = "PASS" if qc["pass"] else f"WARN {qc['flags']}"
        hole_str = f" | hole={qc['center_hole_pct']:4.1f}%" if spec.min_center_hole_frac > 0.0 else ""
        print(
            f"[QC]  {spec.rig_id:20s} | {qc['size'][0]}x{qc['size'][1]} | {qc['size_kb']:5.1f} KB "
            f"| cov={qc['coverage_pct']:4.1f}% | corner_a={qc['corner_alpha_max']} "
            f"| halo_px={qc['magenta_halo_px']}{hole_str} | {status}",
            flush=True,
        )
        if not qc["pass"]:
            all_pass = False

    return 0 if all_pass else 2


if __name__ == "__main__":
    raise SystemExit(main())
