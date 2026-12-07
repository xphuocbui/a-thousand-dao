#!/usr/bin/env python3
"""Painted VFX Micro-Prop Generator (Prototype A) via Gemini Image + Chroma-Key Despill.

Generates 5 crisp Song-Ming painterly xianxia combat VFX micro-props (256x256 RGBA WebP)
under `assets/vfx/props/`:
  1. talisman_slip.webp  — vertical Daoist paper talisman scroll with glowing seal brushwork
  2. rock_shard_01.webp  — angular dark basalt & warm-ochre fractured stone chunk
  3. rock_shard_02.webp  — irregular cracked sandstone/granite fragment with amber fissures
  4. lotus_petal.webp    — delicate pale-ivory/celadon curved lotus petal (tints cleanly)
  5. spirit_sword.webp   — sleek classical Chinese jian spirit sword pointing strictly UPWARD

Each prop is generated isolated on a flat chroma-key magenta (#FF00FF) background, keyed via
border-seeded flood-fill (preserving all internal colors), despilled with interior color bleed
for zero pink halo under mipmaps, auto-trimmed, centered with generous padding into 256x256
RGBA WebP, and validated by automated QC metrics.

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_vfx_props.py
  python -I tools/asset-pipeline/vfx/gen_vfx_props.py --only spirit_sword
  python -I tools/asset-pipeline/vfx/gen_vfx_props.py --reprocess-only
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
OUT_DIR = REPO_ROOT / "assets" / "vfx" / "props"
RAW_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "props-raw"

GEMINI_MODEL_PREFERENCE: tuple[str, ...] = (
    "gemini-nano-banana-2.1",
    "gemini-3.1-flash-image",
    "gemini-3.1-flash-image-preview",
    "gemini-2.5-flash-image",
    "gemini-3-pro-image",
)

TARGET_SIZE = 256
WEBP_QUALITY = 92


@dataclass(frozen=True)
class PropSpec:
    """Specification for a single painted VFX micro-prop."""

    prop_id: str
    description: str
    padding_frac: float = 0.09
    min_coverage: float = 0.08
    extra_rules: str = ""
    allow_interior_holes: bool = False
    soft_translucent_despill: bool = False


PROP_SPECS: tuple[PropSpec, ...] = (
    PropSpec(
        prop_id="talisman_slip",
        description=(
            "One single ornate vertical rectangular Daoist paper talisman scroll standing upright "
            "(narrow 2:5 vertical proportion centered upright inside the square frame), aged warm parchment paper "
            "painted with intricate glowing cinnabar-vermilion and pale antique-gold abstract Daoist seal brushwork, "
            "mystical swirling ribbon-like geometric knotwork and wave flourishes (strictly abstract ornamental strokes, "
            "NO readable letters, NO readable Chinese characters, NO numbers), slightly tattered deckled paper edges, "
            "subtle dark sumi-ink edge shading, rich Song-Ming painterly xianxia oil-and-ink game art"
        ),
        padding_frac=0.08,
    ),
    PropSpec(
        prop_id="rock_shard_01",
        description=(
            "One single sharp angular fractured stone chunk of dark basalt and warm-ochre slate, "
            "faceted jagged chiseled rock planes with dramatic warm antique-gold rim-lighting along the sharp "
            "fractured ridges, tactile painterly brush strokes, Song-Ming xianxia game VFX prop"
        ),
        padding_frac=0.10,
    ),
    PropSpec(
        prop_id="rock_shard_02",
        description=(
            "One single irregular cracked weathered sandstone and dark granite boulder fragment "
            "with glowing molten amber-gold mineral fissure veins running along one fractured edge, "
            "crisp painterly brushwork and dark sumi-ink crevice shading, Song-Ming xianxia game VFX prop"
        ),
        padding_frac=0.10,
    ),
    PropSpec(
        prop_id="lotus_petal",
        description=(
            "One single delicate gently curved painterly pale-ivory and soft celadon-jade lotus flower petal "
            "oriented cleanly upright at a slight natural angle, subtle luminous translucent pearl veins and soft "
            "pearlescent rim highlight, neutral pale jade-ivory mineral tones (so it can be tinted emerald or crimson), "
            "refined Song-Ming xianxia painterly game VFX prop"
        ),
        padding_frac=0.10,
    ),
    PropSpec(
        prop_id="spirit_sword",
        description=(
            "One single sleek straight classical Chinese jian spirit sword pointing strictly straight UPWARD "
            "(razor-sharp blade tip at the very top center, slender double-edged glowing moonlit silver-steel blade "
            "with a fine central fuller groove and subtle pale-jade metallic sheen, ornate antique-brass lotus crossguard, "
            "wrapped dark-lacquer hilt, and a short neat antique-gold pommel tassel at the very bottom), "
            "strictly vertical alignment, crisp Song-Ming xianxia painterly game VFX prop"
        ),
        padding_frac=0.07,
        min_coverage=0.025,
    ),
    # --- 8 Soft, Translucent, Ethereal Painted Particle Props (lotus_petal.webp aesthetic) ---
    PropSpec(
        prop_id="phoenix_feather",
        description=(
            "One single graceful curving painterly luminous golden-ivory and soft warm-amber phoenix plume feather, "
            "delicate silky feathered barbs sweeping along a slender curved ivory rachis with a translucent pearlescent "
            "glowing tip, soft neutral warm pearlescent gold-ivory mineral tones (so it tints cleanly to cinnabar, scarlet, "
            "gold, or violet), delicate organic translucent Song-Ming gongbi watercolor-and-silk painterly game VFX prop, "
            "NO heavy dark outline, NO stiff vector cutout"
        ),
        padding_frac=0.09,
        min_coverage=0.05,
    ),
    PropSpec(
        prop_id="ice_shard",
        description=(
            "One single slender faceted translucent pale celadon-white and moonlit frost ice crystal sliver, "
            "gently tapered diamond-needle silhouette with delicate luminous frost refraction edges, silky pearlescent "
            "internal light streaks, and a soft glowing pure ivory-white heart, soft ethereal crystalline elegance "
            "matching a translucent porcelain petal, Song-Ming xianxia painterly game VFX prop, "
            "NOT a clunky cartoon rock, NO harsh dark outline"
        ),
        padding_frac=0.09,
        min_coverage=0.05,
    ),
    PropSpec(
        prop_id="bamboo_leaf",
        description=(
            "One single slender gracefully curving painterly pale jade-ivory and soft celadon bamboo leaf, "
            "tapered organic calligraphic silhouette with delicate translucent pale veins and a soft luminous pearlescent "
            "dew-lit edge, neutral pale celadon-ivory mineral tones (so it tints richly to jade, emerald, mist, or gold), "
            "delicate Song-Ming gongbi watercolor-on-silk painterly game VFX prop, NO harsh outline"
        ),
        padding_frac=0.09,
        min_coverage=0.05,
    ),
    PropSpec(
        prop_id="gold_coin",
        description=(
            "One single gleaming painted antique Chinese xianxia round brass-gold cash coin at a slight graceful 3/4 tilt, "
            "with a clean crisp open square hole in the exact center (showing the flat #FF00FF chroma-key magenta right "
            "through the square center hole), soft luminous warm-gold rim highlight, subtle hammered bronze patina and "
            "delicate abstract rim beading (strictly NO readable Chinese characters or letters on the coin face), "
            "refined luminous Song-Ming painterly game VFX prop"
        ),
        padding_frac=0.10,
        min_coverage=0.08,
        allow_interior_holes=True,
    ),
    PropSpec(
        prop_id="soul_wisp",
        description=(
            "One single ethereal translucent pearlescent pale-ivory and soft moonlit ice-celadon teardrop spirit-flame wisp "
            "curling gently upward into a delicate S-curve with a luminous bright warm-ivory inner core and silky feathered "
            "wispy mist-white flame tail, strictly neutral pearlescent ivory and cool pale-cyan mist tones (ZERO purple, "
            "ZERO violet, ZERO pink, ZERO magenta anywhere on the flame so it keys out cleanly and tints to any color), "
            "soft organic Song-Ming painterly xianxia game VFX prop, NO dark outline, NO hazy outer glow on the background"
        ),
        padding_frac=0.09,
        min_coverage=0.05,
        allow_interior_holes=True,
        soft_translucent_despill=True,
    ),
    PropSpec(
        prop_id="star_spark",
        description=(
            "One single delicate painterly four-point celestial starlight diamond spark (tall vertical and slender horizontal "
            "tapered pearlescent-gold light-ray points meeting at a luminous glowing pure-ivory diamond heart), "
            "silky feathered pale-champagne gold highlights and translucent crisp diamond facets, "
            "refined Song-Ming xianxia painterly game VFX prop, clean crisp silhouette against solid magenta with ZERO hazy bloom"
        ),
        padding_frac=0.09,
        min_coverage=0.04,
    ),
    PropSpec(
        prop_id="water_splash",
        description=(
            "One single fluid curving painterly translucent pale-cerulean and pearlescent-ivory water-wave droplet curl "
            "and ink-water splash wisp shaped like a graceful crescent wave crest with delicate luminous white seafoam "
            "edges and silky translucent aqua-ivory ripples, organic Song-Ming watercolor-on-silk xianxia painterly game VFX prop, "
            "NO harsh black outline, NO scattered detached droplets"
        ),
        padding_frac=0.09,
        min_coverage=0.06,
    ),
    PropSpec(
        prop_id="rune_mote",
        description=(
            "One single small glowing painterly pale-gold and luminous warm-ivory abstract Daoist seal-glyph knot spark, "
            "continuous flowing calligraphic golden ribbon brushwork forming a compact balanced mystical ornamental sigil "
            "(strictly abstract decorative Daoist knotwork flourishes — ZERO readable Chinese characters, ZERO English letters, "
            "ZERO numbers), pearlescent glowing gilded edges over warm ivory core, Song-Ming xianxia painterly game VFX prop, "
            "clean open gaps showing flat #FF00FF magenta cleanly inside any loops"
        ),
        padding_frac=0.09,
        min_coverage=0.05,
        allow_interior_holes=True,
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


def build_prop_prompt(spec: PropSpec) -> str:
    """Build a chroma-key magenta isolation prompt for a single painted VFX micro-prop."""
    return (
        "Single isolated 2D game VFX prop icon painted in high-craft Song-Ming Chinese xianxia painterly style. "
        "Flat, completely uniform, solid bright chroma-key magenta (#FF00FF) studio background filling the entire "
        "canvas edge-to-edge with a generous empty 18% solid #FF00FF magenta margin around all four sides. "
        f"Centered subject: {spec.description}. "
        "Crisp clean silhouette edges against the flat #FF00FF magenta background so it keys out cleanly. "
        "STRICT RULES: ONLY this single isolated painted object in the center — "
        "ZERO drop shadow on the background, ZERO cast shadow, ZERO glowing aura halo bleeding onto the magenta, "
        "ZERO gradient in the background, ZERO vignette, ZERO frame, ZERO border, ZERO pedestal, "
        "ZERO text, ZERO letters, ZERO numbers, ZERO watermark, ZERO extra floating particles or debris."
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


def generate_raw_prop(spec: PropSpec, model_id: str, api_key: str) -> bytes:
    """Call Gemini image model to generate one raw prop PNG on chroma-key magenta."""
    from google import genai  # type: ignore[import-not-found]
    from google.genai import types  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    prompt = build_prop_prompt(spec)
    use_image_config = True
    last_err = ""

    for attempt in range(4):
        try:
            cfg_kwargs: dict[str, Any] = {"response_modalities": ["IMAGE"]}
            if use_image_config:
                cfg_kwargs["image_config"] = types.ImageConfig(aspect_ratio="1:1")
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
            raise RuntimeError(f"Gemini generation failed for {spec.prop_id}: {last_err}") from exc
    raise RuntimeError(f"Gemini generation failed for {spec.prop_id}: {last_err}")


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


def _flood_fill_background(bg_candidate: np.ndarray) -> np.ndarray:
    """4-connected BFS flood-fill from all 4 image border edges over `bg_candidate`."""
    h, w = bg_candidate.shape
    visited = np.zeros((h, w), dtype=bool)
    queue: collections.deque[tuple[int, int]] = collections.deque()

    for x in range(w):
        if bg_candidate[0, x] and not visited[0, x]:
            visited[0, x] = True
            queue.append((0, x))
        if bg_candidate[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            queue.append((h - 1, x))
    for y in range(h):
        if bg_candidate[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            queue.append((y, 0))
        if bg_candidate[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            queue.append((y, w - 1))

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
    soft_translucent_despill: bool = False,
) -> Image.Image:
    """Remove chroma-key magenta background via border-seeded flood-fill + clean edge despill."""
    rgb_img = raw_img.convert("RGB")
    rgb = np.asarray(rgb_img, dtype=np.float32) / 255.0
    h, w, _ = rgb.shape

    # Sample actual corner patches (16x16) to determine exact generated chroma-key color.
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

    # Euclidean distance from sampled background + HSV magenta detection.
    dist_bg = np.linalg.norm(rgb - bg_color[None, None, :], axis=-1)
    hue, sat, val = _rgb_to_hsv_np(rgb)
    in_magenta_hue = (hue >= 272.0) & (hue <= 332.0)
    magenta_excess = np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]

    # Candidate background pixels: close to sampled corner color OR strong chroma-key magenta.
    bg_candidate = (dist_bg < 0.34) | (in_magenta_hue & (sat > 0.38) & (val > 0.30) & (magenta_excess > 0.16))

    # Flood-fill strictly from image borders so interior colors are never punched out.
    bg_mask = _flood_fill_background(bg_candidate)
    if allow_interior_holes:
        # Punch out enclosed strong chroma-key magenta holes (e.g. square coin hole, rune knot loops).
        interior_mag = (dist_bg < 0.28) & in_magenta_hue & (sat > 0.42) & (val > 0.32) & (magenta_excess > 0.20)
        bg_mask = bg_mask | interior_mag

    # Identify a 3px transition fringe immediately adjacent to flood-filled background.
    fringe_outer = _dilate_bool(bg_mask, radius=3) & (~bg_mask)
    fringe_tight = _dilate_bool(bg_mask, radius=2) & (~bg_mask)

    # Build smooth alpha channel: 0 on background, soft ramp on magenta-tinted fringe, 1 on interior.
    alpha = np.where(bg_mask, 0.0, 1.0).astype(np.float32)

    # Soft alpha attenuation on the 2px boundary fringe where magenta bleeds into anti-aliased edge.
    fringe_mag_score = np.clip((magenta_excess - 0.02) / 0.34, 0.0, 1.0) * np.where(in_magenta_hue, 1.0, 0.35)
    fringe_dist_alpha = np.clip((dist_bg - 0.16) / 0.44, 0.0, 1.0)
    fringe_alpha = np.minimum(fringe_dist_alpha, 1.0 - fringe_mag_score * 0.92)
    alpha = np.where(fringe_tight, np.minimum(alpha, fringe_alpha), alpha)

    if soft_translucent_despill:
        # For wispy translucent props (e.g. soul_wisp) that naturally blend softly over #FF00FF,
        # convert magenta-spill intensity into smooth translucent alpha and strip all pink cast.
        wide_fringe = _dilate_bool(bg_mask, radius=10) & (~bg_mask)
        mag_soft = np.clip((magenta_excess - 0.015) / 0.24, 0.0, 1.0)
        soft_a = np.where(wide_fringe & (magenta_excess > 0.015), np.clip(1.0 - mag_soft * 1.15, 0.0, 1.0), alpha)
        alpha = np.minimum(alpha, soft_a)

    # Drop whisper-thin stray fringe pixels (< 0.08).
    alpha = np.where(alpha < 0.08, 0.0, alpha)

    # Clean RGB edge despill on outer 3px fringe: suppress magenta excess (R & B above G)
    # and bleed clean interior pixel RGB outward into semi-transparent/transparent edges so
    # linear filtering & mipmaps never sample #FF00FF pink!
    clean_rgb = rgb.copy()
    spill = np.maximum(0.0, np.minimum(clean_rgb[..., 0], clean_rgb[..., 2]) - clean_rgb[..., 1])
    despill_zone = fringe_outer | (alpha < 0.96)
    if soft_translucent_despill:
        despill_zone = despill_zone | (spill > 0.01)
    # Remove magenta component while preserving luminance smoothly.
    r_sub = np.where(despill_zone, np.maximum(clean_rgb[..., 1], clean_rgb[..., 0] - spill * 0.98), clean_rgb[..., 0])
    b_sub = np.where(despill_zone, np.maximum(clean_rgb[..., 1], clean_rgb[..., 2] - spill * 0.98), clean_rgb[..., 2])
    clean_rgb[..., 0] = r_sub
    clean_rgb[..., 2] = b_sub

    # Alpha color-bleed: iteratively propagate clean solid interior RGB outward into fringe & transparent pixels.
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
        # On semi-transparent fringe pixels with magenta tint, blend strongly toward clean interior color.
        is_fringe_fill = fill_mask & (alpha > 0.0) & (spill > 0.03)
        cur_rgb[fill_mask] = avg
        # Keep non-spilled semi-transparent detail gently blended if no magenta spill.
        non_spill_semi = fill_mask & (alpha > 0.25) & (spill <= 0.03)
        cur_rgb[non_spill_semi] = clean_rgb[non_spill_semi] * 0.65 + cur_rgb[non_spill_semi] * 0.35
        known[fill_mask] = True
        _ = is_fringe_fill

    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[..., :3] = np.clip(np.rint(cur_rgb * 255.0), 0, 255).astype(np.uint8)
    rgba[..., 3] = np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8)
    return Image.fromarray(rgba, mode="RGBA")


def trim_and_center(rgba_img: Image.Image, target_size: int = TARGET_SIZE, padding_frac: float = 0.10) -> Image.Image:
    """Auto-trim transparent margins and re-center with crisp padding inside a square RGBA canvas."""
    arr = np.asarray(rgba_img, dtype=np.uint8)
    ys, xs = np.where(arr[..., 3] > 20)
    if ys.size == 0 or xs.size == 0:
        raise RuntimeError("Chroma-key produced a completely empty transparent image.")

    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    cropped = rgba_img.crop((x0, y0, x1, y1))

    # Downscale with premultiplied alpha so LANCZOS never bleeds transparent RGB into edges.
    cw, ch = cropped.size
    inner_max = max(32, int(round(target_size * (1.0 - 2.0 * padding_frac))))
    scale = inner_max / float(max(cw, ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))

    c_arr = np.asarray(cropped, dtype=np.float32)
    a_f = c_arr[..., 3:4] / 255.0
    premult = np.concatenate([c_arr[..., :3] * a_f, c_arr[..., 3:4]], axis=-1)
    pm_img = Image.fromarray(np.clip(np.rint(premult), 0, 255).astype(np.uint8), mode="RGBA")
    pm_resized = pm_img.resize((nw, nh), Image.LANCZOS)
    r_arr = np.asarray(pm_resized, dtype=np.float32)
    ra = r_arr[..., 3:4] / 255.0
    unpremult_rgb = np.where(ra > 1e-3, r_arr[..., :3] / np.maximum(ra, 1e-3), 0.0)
    # Apply subtle UnsharpMask on RGB only for crisp painterly detail at 256x256.
    rgb_u8 = np.clip(np.rint(unpremult_rgb), 0, 255).astype(np.uint8)
    sharp_rgb = np.asarray(
        Image.fromarray(rgb_u8, mode="RGB").filter(ImageFilter.UnsharpMask(radius=0.8, percent=55, threshold=2)),
        dtype=np.uint8,
    )
    a_u8 = np.clip(np.rint(r_arr[..., 3]), 0, 255).astype(np.uint8)
    # Zero out micro-alpha noise (< 8) cleanly.
    a_u8 = np.where(a_u8 < 8, 0, a_u8).astype(np.uint8)

    final_prop = Image.fromarray(np.dstack([sharp_rgb, a_u8]), mode="RGBA")
    canvas = Image.new("RGBA", (target_size, target_size), (0, 0, 0, 0))
    ox = (target_size - nw) // 2
    oy = (target_size - nh) // 2
    canvas.paste(final_prop, (ox, oy))
    return canvas


def qc_prop(webp_path: Path, min_coverage: float = 0.08) -> dict[str, Any]:
    """Run automated QC checks on a saved 256x256 RGBA WebP prop."""
    img = Image.open(webp_path).convert("RGBA")
    arr = np.asarray(img, dtype=np.uint8)
    h, w, _ = arr.shape
    alpha = arr[..., 3]
    coverage = float(np.mean(alpha > 20))
    corners = [int(alpha[0, 0]), int(alpha[0, w - 1]), int(alpha[h - 1, 0]), int(alpha[h - 1, w - 1])]
    corner_max = max(corners)
    border_max = int(max(alpha[0, :].max(), alpha[h - 1, :].max(), alpha[:, 0].max(), alpha[:, w - 1].max()))

    # Detect any residual hot-magenta halo pixels.
    r = arr[..., 0].astype(np.int16)
    g = arr[..., 1].astype(np.int16)
    b = arr[..., 2].astype(np.int16)
    mag_halo = (alpha > 24) & (r > 185) & (b > 185) & (g < 85)
    halo_px = int(np.sum(mag_halo))

    size_kb = round(webp_path.stat().st_size / 1024.0, 2)
    flags: list[str] = []
    if (w, h) != (TARGET_SIZE, TARGET_SIZE):
        flags.append(f"BAD_SIZE({w}x{h})")
    if corner_max != 0:
        flags.append(f"CORNER_ALPHA({corner_max})")
    if border_max > 12:
        flags.append(f"BORDER_CLIP({border_max})")
    if coverage < min_coverage or coverage > 0.65:
        flags.append(f"COVERAGE_RANGE({coverage * 100:.1f}%)")
    if halo_px > 12:
        flags.append(f"MAGENTA_HALO({halo_px}px)")

    return {
        "path": str(webp_path.relative_to(REPO_ROOT).as_posix()),
        "size": [w, h],
        "size_kb": size_kb,
        "coverage_pct": round(coverage * 100.0, 1),
        "corner_alpha_max": corner_max,
        "border_alpha_max": border_max,
        "magenta_halo_px": halo_px,
        "flags": flags,
        "pass": len(flags) == 0,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate 5 painted VFX micro-props (Prototype A).")
    parser.add_argument("--only", nargs="*", default=None, help="Optional subset of prop IDs to generate.")
    parser.add_argument("--reprocess-only", action="store_true", help="Re-key existing raw PNGs without calling Gemini.")
    args = parser.parse_args()

    selected = list(PROP_SPECS)
    if args.only:
        wanted = set(args.only)
        selected = [s for s in PROP_SPECS if s.prop_id in wanted]
        if not selected:
            print(f"No matching props for --only {args.only}. Valid: {[s.prop_id for s in PROP_SPECS]}")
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
        raw_path = RAW_DIR / f"{spec.prop_id}_raw.png"
        out_path = OUT_DIR / f"{spec.prop_id}.webp"

        if not args.reprocess_only:
            print(f"[GEN] {spec.prop_id} ...", flush=True)
            img_bytes = generate_raw_prop(spec, model_id, api_key)
            raw_im = Image.open(io.BytesIO(img_bytes))
            raw_im.save(raw_path, format="PNG")
        else:
            if not raw_path.exists():
                print(f"[SKIP] Missing raw file: {raw_path}")
                all_pass = False
                continue
            raw_im = Image.open(raw_path)

        keyed = chroma_key_and_despill(
            raw_im,
            allow_interior_holes=spec.allow_interior_holes,
            soft_translucent_despill=spec.soft_translucent_despill,
        )
        final_img = trim_and_center(keyed, target_size=TARGET_SIZE, padding_frac=spec.padding_frac)
        final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)

        qc = qc_prop(out_path, min_coverage=spec.min_coverage)
        status = "PASS" if qc["pass"] else f"WARN {qc['flags']}"
        print(
            f"[QC]  {spec.prop_id:15s} | {qc['size'][0]}x{qc['size'][1]} | {qc['size_kb']:5.1f} KB "
            f"| cov={qc['coverage_pct']:4.1f}% | corner_a={qc['corner_alpha_max']} "
            f"| halo_px={qc['magenta_halo_px']} | {status}"
        )
        if not qc["pass"]:
            all_pass = False

    return 0 if all_pass else 2


if __name__ == "__main__":
    raise SystemExit(main())
