#!/usr/bin/env python3
"""Combat VFX Grayscale Luminance Mask Generator & Provider A/B Bake-Off CLI.

Generates high-contrast monochrome white/silver Chinese ink brushwork VFX masks
on a pure solid `#000000` jet-black background for Godot 4 combat shaders
(`vfx_uv_sweep.gdshader`, `vfx_ink_dissolve.gdshader`, `vfx_ward_mandala.gdshader`,
`vfx_domain_wash.gdshader`).

Supports:
  - OpenAI `gpt-image-2` (`quality="low"` strictly asserted; hard spend cap <= $2.00)
  - Google Gemini Image (`google-genai`, auto-resolving `gemini-nano-banana-2.1` or
    best available Gemini image generation model via `client.models.list()`)
  - Side-by-side provider A/B bake-off across 16 standardized subjects:
      * 10 regular strike/sigil masks (512x512 HD WebP q=88; optional 256x256 for T0/1)
      *  2 hollow Ward Mandala masks  (512x512 HD WebP q=88)
      *  4 Tier-3 Panoramic Domains   (1376x512 HD WebP q=88, native Gemini width)
  - Automated QC validator (`qc_report.json`) + side-by-side PNG contact sheets:
      * `sheet_ab_regular_and_wards.png`
      * `sheet_ab_domains.png`

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_vfx_masks.py --provider both --set ab_test --plan
  python -I tools/asset-pipeline/vfx/gen_vfx_masks.py --provider both --set ab_test --confirm-spend
  python -I tools/asset-pipeline/vfx/gen_vfx_masks.py --provider gemini --set ab_test --reprocess-only
  python -I tools/asset-pipeline/vfx/gen_vfx_masks.py --provider both --set ab_test --qc
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import datetime as dt
import io
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[3]
DEFAULT_OUT_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "ab-test"

# Hard OpenAI policy & spend guardrails
OPENAI_MODEL = "gpt-image-2"
OPENAI_QUALITY = "low"  # NEVER change to "medium" or "high"
OPENAI_MAX_SPEND_USD = 2.00
OPENAI_EST_COST_1024_LOW_USD = 0.011   # Conservative upper-bound estimate for gpt-image-2 low 1024x1024
OPENAI_EST_COST_1536_LOW_USD = 0.016   # Conservative upper-bound estimate for gpt-image-2 low 1536x1024

# Gemini model preference order when probing `client.models.list()`
GEMINI_MODEL_PREFERENCE: tuple[str, ...] = (
    "gemini-nano-banana-2.1",
    "gemini-3.1-flash-image",
    "gemini-3.1-flash-image-preview",
    "gemini-2.5-flash-image",
    "gemini-3-pro-image",
    "imagen-3.0-generate-002",
)
GEMINI_EST_COST_PER_IMAGE_USD = 0.0  # Covered by AI Studio Developer Program credits (informational only)

WEBP_QUALITY = 88
BLACK_FLOOR_CRUSH = 14.0
EDGE_FEATHER_FRAC = 0.04
UNSHARP_RADIUS = 1.0
UNSHARP_PERCENT = 75
UNSHARP_THRESHOLD = 2

DOMAIN_TARGET_SIZE: tuple[int, int] = (1376, 512)
WARD_TARGET_SIZE: tuple[int, int] = (512, 512)
REGULAR_TARGET_SIZE: tuple[int, int] = (512, 512)
LIGHTWEIGHT_REGULAR_SIZE: tuple[int, int] = (256, 256)


@dataclass(frozen=True)
class MaskSubject:
    """Definition of one VFX mask subject."""

    subject_id: str
    kind: str  # "regular" | "ward" | "domain"
    short_title: str
    description: str
    size_override: tuple[int, int] | None = None

    @property
    def target_size(self) -> tuple[int, int]:
        if self.size_override is not None:
            return self.size_override
        if self.kind == "domain":
            return DOMAIN_TARGET_SIZE
        if self.kind == "ward":
            return WARD_TARGET_SIZE
        return REGULAR_TARGET_SIZE

    @property
    def openai_size(self) -> str:
        return "1536x1024" if self.kind == "domain" else "1024x1024"

    @property
    def gemini_aspect_ratio(self) -> str:
        return "16:9" if self.kind == "domain" else "1:1"

    @property
    def openai_est_cost_usd(self) -> float:
        return OPENAI_EST_COST_1536_LOW_USD if self.kind == "domain" else OPENAI_EST_COST_1024_LOW_USD


# Exact 16 Phase-3A A/B Bake-Off Subjects
AB_TEST_SUBJECTS: tuple[MaskSubject, ...] = (
    # --- 10 Regular Strike / Sigil Masks (256x256) ---
    MaskSubject(
        "01_slash",
        "regular",
        "Sword-Qi Ink Slash",
        "a sweeping single xianxia sword-qi ink slash arc slicing diagonally with razor-bright inner edge, dynamic calligraphic dry-brush tail, and flying white ink droplets",
    ),
    MaskSubject(
        "02_lightning",
        "regular",
        "Heavenly Thunderbolt",
        "a jagged descending heavenly thunderbolt pillar striking vertically down the center with fierce branching crackling electrical arcs and luminous shock sparks",
    ),
    MaskSubject(
        "03_frost_bloom",
        "regular",
        "Frost Lotus & Ice-Lance",
        "a crystalline frost lotus flower blooming explosively outward with razor-sharp faceted ice-lance shards and delicate frosted ink-mist wisps",
    ),
    MaskSubject(
        "04_calligraphy_seal",
        "regular",
        "Daoist Talisman Seal",
        "an ornate circular Daoist talisman sigil ring composed strictly of pure abstract geometric knotwork, symmetrical brush flourishes, and constellation dots — ZERO readable text, ZERO Chinese characters, ZERO letters",
    ),
    MaskSubject(
        "05_beast_motif",
        "regular",
        "Spirit-Beast Ink Swoop",
        "a fierce mythical spirit-beast crane and tiger qi-spirit swooping silhouette painted in dramatic flowing white sumi ink brushwork with trailing spirit-feather energy ribbons",
    ),
    MaskSubject(
        "06_dark_tendril",
        "regular",
        "Chaos Shadow Tendrils",
        "curling sinuous chaos and shadow ink tendrils spiraling and tearing inward toward a glowing vortex core with smoky jagged calligraphy wisps",
    ),
    MaskSubject(
        "07_palm_imprint",
        "regular",
        "Monumental Palm Imprint",
        "a monumental glowing open Buddha and Daoist palm strike handprint radiating concentric impact shockwave rings and dynamic ink-force ripples",
    ),
    MaskSubject(
        "08_acoustic_ripple",
        "regular",
        "Guqin Acoustic Ripples",
        "concentric vibrating guqin soundwave rings intersected by graceful taut resonant string-wave arcs and airy bamboo-ink vibration ripples",
    ),
    MaskSubject(
        "09_blood_lotus",
        "regular",
        "Sharp Ink Lotus Burst",
        "a fiercely blooming sharp-petaled mystical lotus burst with layered pointed calligraphy petals and radiant luminous energy veins exploding outward",
    ),
    MaskSubject(
        "10_blade_flurry",
        "regular",
        "Flying Spirit-Sword Rain",
        "a cascading diagonal rain flurry of slender Chinese jian flying spirit-swords trailing bright luminous white motion-streak brushwork tails",
    ),
    # --- 2 Hollow Ward Mandalas (256x256) ---
    MaskSubject(
        "11_ward_bagua",
        "ward",
        "Bagua Ward Ring (Hollow)",
        "an ornate hollow concentric Daoist octagonal Bagua protective ward ring made of crisp symmetrical abstract geometric bars, interlocking cloud corners, and luminous outer energy halo — strictly abstract geometric lines only, NO readable characters, with a completely empty solid jet-black circular hollow center",
    ),
    MaskSubject(
        "12_ward_lotus",
        "ward",
        "Frost-Lotus Ward (Hollow)",
        "an ornate hollow circular protective ward ring woven from symmetrical crystalline frost-lotus petals, delicate Chinese cloud-scroll filigree, and luminous energy lace along the outer ring — with a completely empty solid jet-black circular hollow center",
    ),
    # --- 4 Tier-3 Panoramic Domains (512x256) ---
    MaskSubject(
        "13_domain_eclipsed_sun",
        "domain",
        "Domain: Eclipsed Sun",
        "a panoramic wide-angle eclipsed dark black sun disk ringed by a blazing luminous white solar-flame corona and sweeping horizontal swirling Chinese ink clouds across the sky",
    ),
    MaskSubject(
        "14_domain_sea_of_blades",
        "domain",
        "Domain: Sea of Blades",
        "a panoramic wide-angle expanse of sky filled with a sweeping swirling vortex of hundreds of luminous flying Chinese spirit-swords radiating outward in curved ink-brush streams",
    ),
    MaskSubject(
        "15_domain_frozen_mirror_sky",
        "domain",
        "Domain: Frozen Mirror Sky",
        "a panoramic wide-angle shattered crystalline ice-mirror sky canopy fractured into glowing geometric glass-ice shards with drifting luminous snow-ink frost gusts",
    ),
    MaskSubject(
        "16_domain_tribulation_storm",
        "domain",
        "Domain: Tribulation Storm",
        "a panoramic wide-angle swirling Heavenly Tribulation thundercloud eye vortex overhead with multiple dramatic descending jagged lightning arcs and turbulent ink storm clouds",
    ),
)


def resolve_api_key(env_name: str) -> str:
    """Resolve an API key from `os.environ` with Windows HKCU/HKLM Environment fallback.

    Never prints or logs the key value.
    """
    val = os.environ.get(env_name, "").strip()
    if val:
        return val
    try:
        import winreg  # type: ignore[import-not-found]

        hives = (
            (winreg.HKEY_CURRENT_USER, r"Environment"),
            (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
        )
        for hive, subkey in hives:
            try:
                with winreg.OpenKey(hive, subkey) as kh:
                    reg_val, _ = winreg.QueryValueEx(kh, env_name)
                    if isinstance(reg_val, str) and reg_val.strip():
                        return reg_val.strip()
            except OSError:
                continue
    except ImportError:
        pass
    raise RuntimeError(f"{env_name} was not found in environment variables or Windows registry.")


def build_mask_prompt(subject: MaskSubject) -> str:
    """Build the strict shader luminance mask prompt for a given subject."""
    if subject.kind == "ward":
        return (
            "Monochrome white-on-black VFX shader luminance mask for a Chinese xianxia RPG. "
            "Pure solid #000000 jet-black background edge-to-edge with a generous clean empty pure-black outer margin "
            "(at least 12% solid pure #000000 black around all four edges so nothing touches or clips the edges). "
            "Composition: a centered symmetrical hollow circular/octagonal protective ward ring placed strictly between "
            "54% and 84% radius from center. CRITICAL: the entire central interior circle (inner 50% diameter) MUST be "
            "100% empty solid #000000 jet black with ZERO lines, ZERO glow, ZERO mist, and ZERO symbols inside the hollow center "
            "so a character portrait shows through cleanly. "
            f"Subject: {subject.description}. "
            "Crisp high-contrast luminous white and glowing silver Chinese ink brushwork and fine filigree fading cleanly into pure black. "
            "STRICTLY pure monochrome grayscale luminance only (white, silver, gray on #000000 black) — "
            "ZERO color, ZERO tint, ZERO square border frame, ZERO outer box, ZERO text, ZERO letters, "
            "ZERO Chinese characters, ZERO hanzi, ZERO numbers, ZERO watermark."
        )
    if subject.kind == "domain":
        return (
            "Wide panoramic 2:1 monochrome white-on-black VFX shader luminance mask for a Chinese xianxia RPG ultimate domain backdrop. "
            "Pure solid #000000 jet-black background edge-to-edge with clean pure-black border margin "
            "(at least 10% empty #000000 black rim along top, bottom, left, and right edges fading cleanly to pure black so nothing hard-clips). "
            f"Subject: {subject.description}. "
            "Crisp high-contrast luminous pure white and silver Chinese ink brushwork, dramatic atmospheric energy clouds, and fine ink splatter wisps "
            "with deep pure #000000 black negative space. "
            "STRICTLY pure monochrome grayscale luminance only (white, silver, gray on #000000 black) — "
            "ZERO color, ZERO hue, ZERO frame, ZERO vignette box, ZERO text, ZERO letters, "
            "ZERO Chinese characters, ZERO hanzi, ZERO numbers, ZERO watermark."
        )
    # Regular strike / sigil mask
    return (
        "Monochrome white-on-black VFX shader luminance mask for a Chinese xianxia martial-arts RPG. "
        "Pure solid #000000 jet-black background edge-to-edge with a generous clean empty pure-black border margin "
        "(at least 12% solid pure #000000 black around all four edges so nothing touches or clips any edge). "
        f"Centered subject: {subject.description}. "
        "Crisp high-contrast luminous pure white and glowing silver Chinese ink brushwork and xianxia calligraphy energy, "
        "with incandescent white inner energy core and delicate tapered ink wisps fading cleanly into pure #000000 black. "
        "STRICTLY pure monochrome grayscale luminance only (white, silver, gray on #000000 black) — "
        "ZERO color, ZERO hue, ZERO sepia, ZERO frame, ZERO border box, ZERO background glow haze, "
        "ZERO text, ZERO letters, ZERO Chinese characters, ZERO hanzi, ZERO numbers, ZERO watermark."
    )


def call_openai_mask(prompt: str, size: str, api_key: str) -> tuple[bytes, dict[str, Any]]:
    """Invoke OpenAI /v1/images/generations with `gpt-image-2` and strictly asserted `quality="low"`."""
    assert OPENAI_QUALITY == "low", f"Policy violation: OpenAI quality must be 'low', got {OPENAI_QUALITY!r}"
    include_output_format = True
    last_err: str | None = None

    for attempt in range(4):
        payload: dict[str, Any] = {
            "model": OPENAI_MODEL,
            "prompt": prompt,
            "n": 1,
            "size": size,
            "quality": OPENAI_QUALITY,
            "background": "opaque",
        }
        assert payload["quality"] == "low", "OpenAI quality must strictly be 'low'"
        if include_output_format:
            payload["output_format"] = "png"

        req = urllib.request.Request(
            "https://api.openai.com/v1/images/generations",
            data=json.dumps(payload).encode("utf-8"),
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=300) as resp:
                data = json.load(resp)
            b64 = data["data"][0]["b64_json"]
            img_bytes = base64.b64decode(b64)
            meta = {
                "model": OPENAI_MODEL,
                "quality": OPENAI_QUALITY,
                "size": size,
                "output_format_sent": "png" if include_output_format else None,
                "usage": data.get("usage"),
            }
            return img_bytes, meta
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")[:500]
            last_err = f"OpenAI HTTP {exc.code}: {err_body}"
            if exc.code == 400 and include_output_format and "output_format" in err_body:
                include_output_format = False
                continue
            if exc.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            raise RuntimeError(last_err) from exc
        except Exception as exc:
            last_err = f"OpenAI error: {exc}"
            if attempt < 3:
                time.sleep(8 * (attempt + 1))
                continue
            raise RuntimeError(last_err) from exc

    raise RuntimeError(last_err or "OpenAI unknown error")


def resolve_gemini_image_model(api_key: str) -> tuple[str, list[str]]:
    """Query `client.models.list()` and resolve the preferred Gemini image generation model ID."""
    from google import genai  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    available_raw: list[str] = []
    available_short: dict[str, str] = {}
    for m in client.models.list():
        name = str(getattr(m, "name", "") or "").strip()
        if not name:
            continue
        short = name[len("models/") :] if name.startswith("models/") else name
        low = short.lower()
        if any(tok in low for tok in ("image", "imagen", "banana")):
            available_raw.append(name)
            available_short[short] = name

    for pref in GEMINI_MODEL_PREFERENCE:
        if pref in available_short:
            return pref, sorted(available_raw)

    if available_short:
        first_short = sorted(available_short.keys())[0]
        return first_short, sorted(available_raw)

    raise RuntimeError("No Gemini image generation model was found via client.models.list().")


def _extract_gemini_image_bytes(response: Any) -> tuple[bytes, str]:
    """Extract raw image bytes and MIME type from a `google-genai` generate_content response."""
    candidates = getattr(response, "candidates", None) or []
    for cand in candidates:
        content = getattr(cand, "content", None)
        parts = getattr(content, "parts", None) or []
        for part in parts:
            inline = getattr(part, "inline_data", None)
            if inline is None:
                continue
            mime = str(getattr(inline, "mime_type", "") or "image/png")
            raw = getattr(inline, "data", None)
            if isinstance(raw, (bytes, bytearray)) and raw:
                return bytes(raw), mime
            if isinstance(raw, str) and raw.strip():
                return base64.b64decode(raw), mime
    raise RuntimeError("Gemini response contained no image inline_data part.")


def call_gemini_mask(
    prompt: str,
    aspect_ratio: str,
    model_id: str,
    api_key: str,
) -> tuple[bytes, dict[str, Any]]:
    """Invoke Google Gemini image generation (`generate_content` or `generate_images` for Imagen)."""
    from google import genai  # type: ignore[import-not-found]
    from google.genai import types  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    last_err: str | None = None
    use_image_config = True

    for attempt in range(4):
        try:
            if model_id.startswith("imagen-"):
                resp = client.models.generate_images(
                    model=model_id,
                    prompt=prompt,
                    config=types.GenerateImagesConfig(
                        number_of_images=1,
                        aspect_ratio=aspect_ratio,
                        output_mime_type="image/png",
                    ),
                )
                gen_imgs = getattr(resp, "generated_images", None) or []
                if not gen_imgs:
                    raise RuntimeError("Imagen returned no generated_images.")
                img_obj = gen_imgs[0].image
                img_bytes = getattr(img_obj, "image_bytes", None)
                if not isinstance(img_bytes, (bytes, bytearray)):
                    raise RuntimeError("Imagen image_bytes missing.")
                return bytes(img_bytes), {
                    "model": model_id,
                    "api": "generate_images",
                    "aspect_ratio": aspect_ratio,
                    "mime_type": "image/png",
                }

            cfg_kwargs: dict[str, Any] = {"response_modalities": ["IMAGE"]}
            if use_image_config:
                cfg_kwargs["image_config"] = types.ImageConfig(aspect_ratio=aspect_ratio)
            resp = client.models.generate_content(
                model=model_id,
                contents=prompt,
                config=types.GenerateContentConfig(**cfg_kwargs),
            )
            img_bytes, mime = _extract_gemini_image_bytes(resp)
            usage_meta = getattr(resp, "usage_metadata", None)
            usage_dict: dict[str, Any] | None = None
            if usage_meta is not None:
                usage_dict = {
                    "prompt_token_count": getattr(usage_meta, "prompt_token_count", None),
                    "candidates_token_count": getattr(usage_meta, "candidates_token_count", None),
                    "total_token_count": getattr(usage_meta, "total_token_count", None),
                }
            return img_bytes, {
                "model": model_id,
                "api": "generate_content",
                "aspect_ratio": aspect_ratio,
                "used_image_config": use_image_config,
                "mime_type": mime,
                "usage": usage_dict,
            }
        except Exception as exc:
            err_s = str(exc)
            last_err = f"Gemini error: {err_s[:500]}"
            if use_image_config and ("image_config" in err_s.lower() or "aspect_ratio" in err_s.lower()):
                use_image_config = False
                continue
            if attempt < 3:
                time.sleep(8 * (attempt + 1))
                continue
            raise RuntimeError(last_err) from exc

    raise RuntimeError(last_err or "Gemini unknown error")


def _center_crop_to_aspect(im: Image.Image, target_w: int, target_h: int) -> Image.Image:
    """Center-crop `im` cleanly to the exact aspect ratio `target_w / target_h`."""
    w, h = im.size
    target_ratio = target_w / float(target_h)
    cur_ratio = w / float(h)
    if abs(cur_ratio - target_ratio) < 1e-4:
        return im
    if cur_ratio > target_ratio:
        new_w = max(1, int(round(h * target_ratio)))
        left = (w - new_w) // 2
        return im.crop((left, 0, left + new_w, h))
    new_h = max(1, int(round(w / target_ratio)))
    top = (h - new_h) // 2
    return im.crop((0, top, w, top + new_h))


def _smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / max(edge1 - edge0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _edge_feather_mask(h: int, w: int, feather_frac: float = EDGE_FEATHER_FRAC) -> np.ndarray:
    """Return a 2D [0, 1] feathering mask that is strictly 0.0 on the outermost rim and 1.0 inside."""
    ys = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    xs = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :]
    dx = np.minimum(xs, 1.0 - xs)
    dy = np.minimum(ys, 1.0 - ys)
    # Guarantee outer ~1% is strictly zero, smoothly ramping to 1.0 by `feather_frac` (4%).
    fx = _smoothstep(0.008, feather_frac, dx)
    fy = _smoothstep(0.008, feather_frac, dy)
    return fx * fy


def postprocess_and_qc_mask(
    raw_path: Path,
    out_webp_path: Path,
    subject: MaskSubject,
    target_size_override: tuple[int, int] | None = None,
) -> dict[str, Any]:
    """Post-process raw provider output into clean grayscale WebP luminance mask and compute QC metrics."""
    raw_rgb = Image.open(raw_path).convert("RGB")
    raw_orig_size = raw_rgb.size

    # Measure raw color saturation leak before grayscale conversion
    hsv = np.asarray(raw_rgb.convert("HSV"), dtype=np.float32)
    sat_norm = hsv[..., 1] / 255.0
    val_norm = hsv[..., 2] / 255.0
    lit_pixels = val_norm > 0.12
    raw_color_leak = float(sat_norm[lit_pixels].mean()) if np.any(lit_pixels) else 0.0

    tw, th = target_size_override if target_size_override is not None else subject.target_size
    cropped_rgb = _center_crop_to_aspect(raw_rgb, tw, th)
    cropped_l = cropped_rgb.convert("L")
    resized_l = cropped_l if cropped_l.size == (tw, th) else cropped_l.resize((tw, th), Image.LANCZOS)
    raw_arr = np.asarray(resized_l, dtype=np.float32)

    # Pre-feather border & clipping measurements (outer 4% rim)
    bx = max(2, int(round(tw * EDGE_FEATHER_FRAC)))
    by = max(2, int(round(th * EDGE_FEATHER_FRAC)))
    border_mask = np.zeros((th, tw), dtype=bool)
    border_mask[:by, :] = True
    border_mask[-by:, :] = True
    border_mask[:, :bx] = True
    border_mask[:, -bx:] = True

    raw_border_vals = raw_arr[border_mask]
    raw_border_max = int(np.max(raw_border_vals))
    raw_border_mean = float(np.mean(raw_border_vals))
    edge_clip_ratio = float(np.mean(raw_border_vals > 24.0))

    # Post-processing: crush near-black floor (<14 -> 0), normalize highlight peak cleanly,
    # apply gentle UnsharpMask for razor-sharp Chinese ink strokes, then apply 4% edge feather.
    clean = np.where(raw_arr < BLACK_FLOOR_CRUSH, 0.0, raw_arr - BLACK_FLOOR_CRUSH)
    p995 = float(np.percentile(clean, 99.5))
    scale_ref = max(p995, 110.0)
    clean = np.clip((clean / scale_ref) * 255.0, 0.0, 255.0)
    sharpened_img = Image.fromarray(np.clip(np.rint(clean), 0, 255).astype(np.uint8), mode="L").filter(
        ImageFilter.UnsharpMask(radius=UNSHARP_RADIUS, percent=UNSHARP_PERCENT, threshold=UNSHARP_THRESHOLD)
    )
    clean = np.asarray(sharpened_img, dtype=np.float32)
    clean *= _edge_feather_mask(th, tw, EDGE_FEATHER_FRAC)
    clean = np.where(clean < 4.0, 0.0, clean)
    clean_u8 = np.clip(np.rint(clean), 0, 255).astype(np.uint8)

    out_webp_path.parent.mkdir(parents=True, exist_ok=True)
    out_img = Image.fromarray(clean_u8, mode="L")
    out_img.save(out_webp_path, format="WEBP", quality=WEBP_QUALITY, method=6)

    # Re-read actual saved WebP to validate final on-disk asset
    saved_l = Image.open(out_webp_path).convert("L")
    saved_arr = np.asarray(saved_l, dtype=np.float32)
    webp_bytes = out_webp_path.stat().st_size

    # Outermost 2px border & 4% border after WebP compression
    outer_rim = np.zeros((th, tw), dtype=bool)
    outer_rim[:2, :] = True
    outer_rim[-2:, :] = True
    outer_rim[:, :2] = True
    outer_rim[:, -2:] = True
    post_outer_border_max = int(np.max(saved_arr[outer_rim]))
    post_border4_max = int(np.max(saved_arr[border_mask]))

    p05 = float(np.percentile(saved_arr, 5.0))
    p99 = float(np.percentile(saved_arr, 99.0))
    dynamic_contrast = p99 - p05
    active_coverage = float(np.mean(saved_arr > 24.0))

    # Center hollowness metric for Ward Mandalas (inner 48% diameter -> r <= 0.24)
    center_hollowness: float | None = None
    center_mean_luma: float | None = None
    if subject.kind == "ward":
        yy, xx = np.mgrid[0:th, 0:tw]
        rr = np.sqrt(((xx / float(tw)) - 0.5) ** 2 + ((yy / float(th)) - 0.5) ** 2)
        center_disk = rr <= 0.24
        center_vals = saved_arr[center_disk]
        center_hollowness = float(np.mean(center_vals < 18.0))
        center_mean_luma = float(np.mean(center_vals))

    flags: list[str] = []
    if post_outer_border_max > 2:
        flags.append(f"OUTER_BORDER_NONZERO({post_outer_border_max})")
    if edge_clip_ratio > 0.12:
        flags.append(f"EDGE_CLIP({edge_clip_ratio * 100:.1f}%)")
    if dynamic_contrast < 160.0:
        flags.append(f"LOW_CONTRAST({dynamic_contrast:.0f})")
    if active_coverage < 0.025:
        flags.append(f"TOO_SPARSE({active_coverage * 100:.1f}%)")
    if active_coverage > 0.80:
        flags.append(f"TOO_DENSE({active_coverage * 100:.1f}%)")
    if subject.kind == "ward" and center_hollowness is not None and center_hollowness < 0.85:
        flags.append(f"WARD_CENTER_FILLED({center_hollowness * 100:.0f}% hollow)")
    if raw_color_leak > 0.22:
        flags.append(f"RAW_COLOR_LEAK({raw_color_leak:.2f})")

    qc_pass = not any(
        f.startswith(("OUTER_BORDER_NONZERO", "LOW_CONTRAST", "TOO_SPARSE", "WARD_CENTER_FILLED"))
        for f in flags
    )

    return {
        "subject_id": subject.subject_id,
        "kind": subject.kind,
        "raw_orig_size": list(raw_orig_size),
        "target_size": [tw, th],
        "webp_path": str(out_webp_path.relative_to(REPO_ROOT).as_posix()),
        "webp_size_kb": round(webp_bytes / 1024.0, 2),
        "raw_border4_max_luma": raw_border_max,
        "raw_border4_mean_luma": round(raw_border_mean, 2),
        "edge_clip_ratio": round(edge_clip_ratio, 4),
        "post_outer_border_max_luma": post_outer_border_max,
        "post_border4_max_luma": post_border4_max,
        "p05_luma": round(p05, 1),
        "p99_luma": round(p99, 1),
        "dynamic_contrast": round(dynamic_contrast, 1),
        "active_coverage": round(active_coverage, 4),
        "raw_color_leak": round(raw_color_leak, 3),
        "center_hollowness": round(center_hollowness, 4) if center_hollowness is not None else None,
        "center_mean_luma": round(center_mean_luma, 2) if center_mean_luma is not None else None,
        "qc_pass": qc_pass,
        "qc_flags": flags,
    }


def _load_font(size: int) -> Any:
    for name in ("arial.ttf", "DejaVuSans.ttf", "segoeui.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except Exception:
            pass
    try:
        return ImageFont.load_default(size=size)
    except Exception:
        return ImageFont.load_default()


def _format_qc_lines(qc: dict[str, Any] | None, provider_label: str) -> list[tuple[str, tuple[int, int, int]]]:
    if not qc:
        return [(f"{provider_label}: MISSING", (235, 92, 92))]
    status = "PASS" if qc["qc_pass"] else "WARN"
    col = (110, 224, 130) if qc["qc_pass"] else (245, 186, 84)
    lines: list[tuple[str, tuple[int, int, int]]] = [
        (
            f"{provider_label}: {status}  |  {qc['webp_size_kb']:.1f} KB",
            col,
        ),
        (
            f"  Contrast: {qc['dynamic_contrast']:.0f}  |  BorderMax(post/raw): {qc['post_outer_border_max_luma']}/{qc['raw_border4_max_luma']}",
            (205, 208, 218),
        ),
        (
            f"  Clip: {qc['edge_clip_ratio'] * 100:.1f}%  |  Cov: {qc['active_coverage'] * 100:.1f}%  |  ColLeak: {qc['raw_color_leak']:.2f}",
            (175, 180, 194),
        ),
    ]
    if qc.get("center_hollowness") is not None:
        lines.append(
            (
                f"  Ward Hollow: {qc['center_hollowness'] * 100:.1f}% (center mean {qc['center_mean_luma']:.1f})",
                (155, 215, 245),
            )
        )
    if qc.get("qc_flags"):
        lines.append((f"  Flags: {', '.join(qc['qc_flags'][:3])}", (245, 160, 92)))
    return lines


def build_contact_sheets(
    out_dir: Path,
    subjects: list[MaskSubject],
    qc_by_provider: dict[str, dict[str, dict[str, Any]]],
    manifest: dict[str, Any],
) -> tuple[Path | None, Path | None]:
    """Render both side-by-side A/B comparison contact sheets."""
    font_title = _load_font(24)
    font_sub = _load_font(14)
    font_hdr = _load_font(15)
    font_lbl = _load_font(13)
    font_sm = _load_font(11)

    bg_sheet = (18, 20, 26)
    bg_row_a = (26, 29, 38)
    bg_row_b = (22, 25, 33)
    col_gold = (238, 218, 172)
    col_text = (228, 232, 240)
    col_muted = (158, 166, 184)
    col_frame = (78, 86, 108)
    col_openai = (128, 218, 190)
    col_gemini = (146, 188, 255)

    openai_info = manifest.get("providers", {}).get("openai", {})
    gemini_info = manifest.get("providers", {}).get("gemini", {})
    oa_model = openai_info.get("model", OPENAI_MODEL)
    oa_cost = openai_info.get("est_cost_usd", 0.0)
    gm_model = gemini_info.get("model", "gemini-nano-banana-2.1")
    gm_cost_note = "AI Studio credits ($0 incremental)"

    def _paste_thumb(sheet: Image.Image, draw: ImageDraw.ImageDraw, path: Path, x: int, y: int, w: int, h: int, caption: str) -> None:
        draw.rectangle((x - 1, y - 1, x + w, y + h), fill=(0, 0, 0), outline=col_frame, width=1)
        if path.is_file():
            im = Image.open(path).convert("RGB").resize((w, h), Image.LANCZOS)
            sheet.paste(im, (x, y))
        else:
            draw.text((x + 12, y + h // 2 - 8), "MISSING", fill=(235, 92, 92), font=font_lbl)
        draw.text((x + 2, y + h + 3), caption, fill=col_muted, font=font_sm)

    # --- Sheet 1: 10 Regular + 2 Wards (12 rows) ---
    reg_subjects = [s for s in subjects if s.kind in ("regular", "ward")]
    sheet1_path: Path | None = None
    if reg_subjects:
        pad = 24
        hdr_h = 92
        col_hdr_h = 30
        thumb = 160
        row_h = 196
        col_subj_w = 240
        col_oa_w = thumb * 2 + 24
        col_gm_w = thumb * 2 + 24
        col_qc_w = 390
        gap = 16
        sheet_w = pad * 2 + col_subj_w + col_oa_w + col_gm_w + col_qc_w + gap * 3
        sheet_h = pad * 2 + hdr_h + col_hdr_h + len(reg_subjects) * row_h

        sheet = Image.new("RGB", (sheet_w, sheet_h), bg_sheet)
        draw = ImageDraw.Draw(sheet)

        draw.text(
            (pad, pad),
            f"VFX Mask Provider A/B Bake-Off — 10 Regular Strikes/Sigils + 2 Hollow Ward Mandalas (HD WebP q={WEBP_QUALITY})",
            fill=col_gold,
            font=font_title,
        )
        draw.text(
            (pad, pad + 34),
            f"OpenAI: {oa_model} (quality={OPENAI_QUALITY}, est. ${oa_cost:.3f} total for 16)   vs.   Gemini: {gm_model} ({gm_cost_note})",
            fill=col_text,
            font=font_sub,
        )
        oa_pass = sum(1 for s in reg_subjects if qc_by_provider.get("openai", {}).get(s.subject_id, {}).get("qc_pass"))
        gm_pass = sum(1 for s in reg_subjects if qc_by_provider.get("gemini", {}).get(s.subject_id, {}).get("qc_pass"))
        draw.text(
            (pad, pad + 56),
            f"Auto-QC Pass (12 square masks): OpenAI {oa_pass}/{len(reg_subjects)}   |   Gemini {gm_pass}/{len(reg_subjects)}   |   Thin gray border frames exact #000000 edges",
            fill=col_muted,
            font=font_lbl,
        )

        x_subj = pad
        x_oa = x_subj + col_subj_w + gap
        x_gm = x_oa + col_oa_w + gap
        x_qc = x_gm + col_gm_w + gap
        y0 = pad + hdr_h

        draw.text((x_subj + 6, y0 + 6), "Subject", fill=col_gold, font=font_hdr)
        draw.text((x_oa + 6, y0 + 6), f"OpenAI ({oa_model} low) — Raw | Post WebP", fill=col_openai, font=font_hdr)
        draw.text((x_gm + 6, y0 + 6), f"Gemini ({gm_model}) — Raw | Post HD WebP", fill=col_gemini, font=font_hdr)
        draw.text((x_qc + 6, y0 + 6), "Automated QC Metrics", fill=col_gold, font=font_hdr)
        draw.line((pad, y0 + col_hdr_h - 2, sheet_w - pad, y0 + col_hdr_h - 2), fill=col_frame, width=1)

        y = y0 + col_hdr_h
        for idx, subj in enumerate(reg_subjects):
            row_bg = bg_row_a if idx % 2 == 0 else bg_row_b
            draw.rectangle((pad, y, sheet_w - pad, y + row_h - 4), fill=row_bg, outline=(42, 46, 58), width=1)

            badge_col = (112, 190, 245) if subj.kind == "ward" else (218, 178, 110)
            draw.rectangle((x_subj + 8, y + 12, x_subj + 14, y + 54), fill=badge_col)
            draw.text((x_subj + 22, y + 12), subj.subject_id, fill=col_gold, font=font_hdr)
            draw.text((x_subj + 22, y + 32), subj.short_title, fill=col_text, font=font_lbl)
            tw_s, th_s = subj.target_size
            draw.text((x_subj + 22, y + 52), f"{subj.kind.upper()} · {tw_s}x{th_s}", fill=badge_col, font=font_sm)

            oa_raw = out_dir / "openai" / "raw" / f"{subj.subject_id}.png"
            oa_post = out_dir / "openai" / "post" / f"{subj.subject_id}.webp"
            gm_raw = out_dir / "gemini" / "raw" / f"{subj.subject_id}.png"
            gm_post = out_dir / "gemini" / "post" / f"{subj.subject_id}.webp"

            _paste_thumb(sheet, draw, oa_raw, x_oa + 6, y + 10, thumb, thumb, "OpenAI raw")
            _paste_thumb(sheet, draw, oa_post, x_oa + 16 + thumb, y + 10, thumb, thumb, "OpenAI post WebP")
            _paste_thumb(sheet, draw, gm_raw, x_gm + 6, y + 10, thumb, thumb, "Gemini raw")
            _paste_thumb(sheet, draw, gm_post, x_gm + 16 + thumb, y + 10, thumb, thumb, "Gemini post WebP")

            qy = y + 12
            for text, fill in _format_qc_lines(qc_by_provider.get("openai", {}).get(subj.subject_id), "OpenAI"):
                draw.text((x_qc + 6, qy), text, fill=fill, font=font_sm)
                qy += 17
            qy += 6
            for text, fill in _format_qc_lines(qc_by_provider.get("gemini", {}).get(subj.subject_id), "Gemini"):
                draw.text((x_qc + 6, qy), text, fill=fill, font=font_sm)
                qy += 17

            y += row_h

        sheet1_path = out_dir / "sheet_ab_regular_and_wards.png"
        sheet.save(sheet1_path, format="PNG")

    # --- Sheet 2: 4 Tier-3 Panoramic Domains (1376x512 HD) ---
    dom_subjects = [s for s in subjects if s.kind == "domain"]
    sheet2_path: Path | None = None
    if dom_subjects:
        pad = 24
        hdr_h = 92
        col_hdr_h = 30
        pan_w, pan_h = 540, 200
        row_h = pan_h + 44
        col_subj_w = 240
        col_oa_w = pan_w + 16
        col_gm_w = pan_w + 16
        col_qc_w = 390
        gap = 16
        sheet_w = pad * 2 + col_subj_w + col_oa_w + col_gm_w + col_qc_w + gap * 3
        sheet_h = pad * 2 + hdr_h + col_hdr_h + len(dom_subjects) * row_h

        sheet = Image.new("RGB", (sheet_w, sheet_h), bg_sheet)
        draw = ImageDraw.Draw(sheet)

        draw.text(
            (pad, pad),
            f"VFX Mask Provider A/B Bake-Off — 4 Tier-3 Panoramic Domain Masks ({DOMAIN_TARGET_SIZE[0]}x{DOMAIN_TARGET_SIZE[1]} HD WebP q={WEBP_QUALITY})",
            fill=col_gold,
            font=font_title,
        )
        draw.text(
            (pad, pad + 34),
            f"OpenAI: {oa_model} (quality={OPENAI_QUALITY})   vs.   Gemini: {gm_model} (native 1376w -> 1376x512 HD)",
            fill=col_text,
            font=font_sub,
        )
        oa_pass = sum(1 for s in dom_subjects if qc_by_provider.get("openai", {}).get(s.subject_id, {}).get("qc_pass"))
        gm_pass = sum(1 for s in dom_subjects if qc_by_provider.get("gemini", {}).get(s.subject_id, {}).get("qc_pass"))
        draw.text(
            (pad, pad + 56),
            f"Auto-QC Pass (4 domains): OpenAI {oa_pass}/{len(dom_subjects)}   |   Gemini {gm_pass}/{len(dom_subjects)}   |   Scaled preview of HD WebPs",
            fill=col_muted,
            font=font_lbl,
        )

        x_subj = pad
        x_oa = x_subj + col_subj_w + gap
        x_gm = x_oa + col_oa_w + gap
        x_qc = x_gm + col_gm_w + gap
        y0 = pad + hdr_h

        draw.text((x_subj + 6, y0 + 6), "Domain Subject", fill=col_gold, font=font_hdr)
        draw.text((x_oa + 6, y0 + 6), f"OpenAI ({oa_model} low) — Post WebP", fill=col_openai, font=font_hdr)
        draw.text((x_gm + 6, y0 + 6), f"Gemini ({gm_model}) — {DOMAIN_TARGET_SIZE[0]}x{DOMAIN_TARGET_SIZE[1]} HD WebP", fill=col_gemini, font=font_hdr)
        draw.text((x_qc + 6, y0 + 6), "Automated QC Metrics", fill=col_gold, font=font_hdr)
        draw.line((pad, y0 + col_hdr_h - 2, sheet_w - pad, y0 + col_hdr_h - 2), fill=col_frame, width=1)

        y = y0 + col_hdr_h
        for idx, subj in enumerate(dom_subjects):
            row_bg = bg_row_a if idx % 2 == 0 else bg_row_b
            draw.rectangle((pad, y, sheet_w - pad, y + row_h - 6), fill=row_bg, outline=(42, 46, 58), width=1)

            draw.rectangle((x_subj + 8, y + 14, x_subj + 14, y + 66), fill=(195, 138, 255))
            draw.text((x_subj + 22, y + 14), subj.subject_id, fill=col_gold, font=font_hdr)
            draw.text((x_subj + 22, y + 36), subj.short_title, fill=col_text, font=font_lbl)
            draw.text((x_subj + 22, y + 56), f"DOMAIN · {DOMAIN_TARGET_SIZE[0]}x{DOMAIN_TARGET_SIZE[1]}", fill=(195, 138, 255), font=font_sm)

            oa_post = out_dir / "openai" / "post" / f"{subj.subject_id}.webp"
            gm_post = out_dir / "gemini" / "post" / f"{subj.subject_id}.webp"

            _paste_thumb(sheet, draw, oa_post, x_oa + 8, y + 12, pan_w, pan_h, "OpenAI Post WebP")
            _paste_thumb(sheet, draw, gm_post, x_gm + 8, y + 12, pan_w, pan_h, f"Gemini {DOMAIN_TARGET_SIZE[0]}x{DOMAIN_TARGET_SIZE[1]} HD WebP")

            qy = y + 18
            for text, fill in _format_qc_lines(qc_by_provider.get("openai", {}).get(subj.subject_id), "OpenAI"):
                draw.text((x_qc + 6, qy), text, fill=fill, font=font_sm)
                qy += 18
            qy += 12
            for text, fill in _format_qc_lines(qc_by_provider.get("gemini", {}).get(subj.subject_id), "Gemini"):
                draw.text((x_qc + 6, qy), text, fill=fill, font=font_sm)
                qy += 18

            y += row_h

        sheet2_path = out_dir / "sheet_ab_domains.png"
        sheet.save(sheet2_path, format="PNG")

    return sheet1_path, sheet2_path


def load_subjects(args: argparse.Namespace) -> list[MaskSubject]:
    if args.set == "ab_test":
        subjects = list(AB_TEST_SUBJECTS)
    else:
        if args.custom_file:
            raw_list = json.loads(Path(args.custom_file).read_text(encoding="utf-8"))
            subjects = [
                MaskSubject(
                    subject_id=str(item["id"]),
                    kind=str(item.get("kind", "regular")),
                    short_title=str(item.get("short_title", item["id"])),
                    description=str(item["description"]),
                    size_override=(int(item["size"][0]), int(item["size"][1])) if item.get("size") else None,
                )
                for item in raw_list
            ]
        elif args.custom_name and args.custom_desc:
            subjects = [
                MaskSubject(
                    subject_id=args.custom_name.strip(),
                    kind=args.custom_kind,
                    short_title=args.custom_name.strip(),
                    description=args.custom_desc.strip(),
                )
            ]
        else:
            raise ValueError("--set custom requires either --custom-file <json> or both --custom-name and --custom-desc.")

    if args.only:
        wanted = [s.strip() for s in args.only.split(",") if s.strip()]
        by_id = {s.subject_id: s for s in subjects}
        missing = [w for w in wanted if w not in by_id]
        if missing:
            raise ValueError(f"Unknown subject IDs in --only: {missing}")
        subjects = [by_id[w] for w in wanted]
    return subjects


def _guard_out_dir_not_in_assets(out_dir: Path) -> None:
    assets_dir = (REPO_ROOT / "assets").resolve()
    try:
        out_dir.resolve().relative_to(assets_dir)
        raise ValueError(
            f"Refusing to write staging/A-B outputs inside assets/: {out_dir}. "
            "Use gitignored build/vfx-sfx-staging/ until Gate 3 approval."
        )
    except ValueError as exc:
        if "Refusing to write" in str(exc):
            raise


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    ap = argparse.ArgumentParser(
        description="Generate grayscale shader-ready VFX masks and run OpenAI vs. Gemini A/B bake-offs.",
    )
    ap.add_argument(
        "--provider",
        choices=("openai", "gemini", "both"),
        default="both",
        help="Image provider(s) to run (default: both).",
    )
    ap.add_argument(
        "--set",
        choices=("ab_test", "custom"),
        default="ab_test",
        help="Subject set to generate (default: ab_test = 16 Phase-3A bake-off masks).",
    )
    ap.add_argument(
        "--out",
        default=str(DEFAULT_OUT_DIR.relative_to(REPO_ROOT).as_posix()),
        help="Output staging directory (default: build/vfx-sfx-staging/ab-test).",
    )
    ap.add_argument(
        "--plan",
        action="store_true",
        help="Dry-run cost and subject plan with 0 API calls.",
    )
    ap.add_argument(
        "--confirm-spend",
        action="store_true",
        help="Required to invoke live OpenAI/Gemini API calls.",
    )
    ap.add_argument(
        "--workers",
        type=int,
        default=4,
        help="ThreadPoolExecutor worker count per provider (default: 4).",
    )
    ap.add_argument(
        "--qc",
        action="store_true",
        help="Run post-processing, automated QC validator (qc_report.json), and build contact sheets.",
    )
    ap.add_argument(
        "--reprocess-only",
        action="store_true",
        help="Reprocess existing raw images into HD WebP masks and update qc_report.json with 0 API calls.",
    )
    ap.add_argument(
        "--regular-size",
        type=int,
        choices=(256, 512),
        default=512,
        help="Target square dimension for regular strike masks (default: 512 HD; use 256 for lightweight T0/1 strikes).",
    )
    ap.add_argument(
        "--force",
        action="store_true",
        help="Regenerate raw images even when cached raw files already exist.",
    )
    ap.add_argument(
        "--only",
        default="",
        help="Comma-separated subset of subject IDs to process.",
    )
    ap.add_argument("--custom-file", default="", help="JSON spec list for --set custom.")
    ap.add_argument("--custom-name", default="", help="Single custom subject ID for --set custom.")
    ap.add_argument("--custom-desc", default="", help="Single custom subject description for --set custom.")
    ap.add_argument(
        "--custom-kind",
        choices=("regular", "ward", "domain"),
        default="regular",
        help="Single custom subject kind for --set custom.",
    )
    return ap.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    assert OPENAI_QUALITY == "low", "Hard guardrail: OPENAI_QUALITY must always be 'low'."
    args = parse_args(argv)
    subjects = load_subjects(args)

    out_dir = Path(args.out)
    if not out_dir.is_absolute():
        out_dir = (REPO_ROOT / out_dir).resolve()
    _guard_out_dir_not_in_assets(out_dir)

    providers = ["openai", "gemini"] if args.provider == "both" else [args.provider]

    # Count pending generations per provider
    pending_by_provider: dict[str, list[MaskSubject]] = {}
    for prov in providers:
        raw_dir = out_dir / prov / "raw"
        pending_by_provider[prov] = [
            s for s in subjects if args.force or not (raw_dir / f"{s.subject_id}.png").is_file()
        ]

    openai_pending = pending_by_provider.get("openai", [])
    openai_est_usd = sum(s.openai_est_cost_usd for s in openai_pending)
    openai_full_usd = sum(s.openai_est_cost_usd for s in subjects) if "openai" in providers else 0.0

    # Plan / Cost Guard check
    if args.plan or (not args.confirm_spend and not args.qc and not args.reprocess_only):
        print("=== VFX Mask Generator Plan (Dry Run — 0 API Calls) ===")
        print(f"Set:             {args.set} ({len(subjects)} subjects)")
        print(f"Providers:       {', '.join(providers)}")
        print(f"Output dir:      {out_dir}")
        print(f"Workers:         {args.workers}")
        if "openai" in providers:
            print(
                f"OpenAI model:    {OPENAI_MODEL} (quality={OPENAI_QUALITY!r} [ASSERTED], "
                f"pending={len(openai_pending)}/{len(subjects)}, est. ${openai_est_usd:.3f} / cap ${OPENAI_MAX_SPEND_USD:.2f})"
            )
        if "gemini" in providers:
            gm_pending = pending_by_provider.get("gemini", [])
            print(
                f"Gemini model:    auto-resolve preferred {GEMINI_MODEL_PREFERENCE[0]} "
                f"(pending={len(gm_pending)}/{len(subjects)}, est. $0.00 incremental / AI Studio credits)"
            )
        print()
        for s in subjects:
            w, h = (args.regular_size, args.regular_size) if (s.kind == "regular" and s.size_override is None) else s.target_size
            print(f"  - {s.subject_id:<28} [{s.kind:<7}] target={w}x{h}  openai={s.openai_size}  gemini={s.gemini_aspect_ratio}")
        if not args.plan:
            print("\nNo API calls made. Pass `--confirm-spend` to run live generation, `--reprocess-only` to re-export existing raw images, or `--qc` to re-run QC.")
        return 0

    if not args.reprocess_only and "openai" in providers and openai_est_usd > OPENAI_MAX_SPEND_USD:
        raise RuntimeError(
            f"Estimated OpenAI spend ${openai_est_usd:.3f} exceeds hard cap ${OPENAI_MAX_SPEND_USD:.2f}. Aborting."
        )

    manifest_path = out_dir / "ab_manifest.json"
    manifest: dict[str, Any] = {}
    if manifest_path.is_file():
        try:
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        except Exception:
            manifest = {}
    manifest.setdefault("providers", {})
    manifest["updated_utc"] = dt.datetime.now(dt.timezone.utc).isoformat()
    manifest["set"] = args.set
    manifest["subject_count"] = len(subjects)
    manifest["subjects"] = [s.subject_id for s in subjects]

    # --- Live Generation (strictly skipped under --reprocess-only) ---
    if args.confirm_spend and not args.reprocess_only:
        out_dir.mkdir(parents=True, exist_ok=True)
        lock = threading.Lock()
        errors: list[tuple[str, str, str]] = []

        if "openai" in providers:
            oa_key = resolve_api_key("OPENAI_API_KEY")
            oa_raw_dir = out_dir / "openai" / "raw"
            oa_raw_dir.mkdir(parents=True, exist_ok=True)
            oa_calls_made = 0
            oa_total_tokens = 0
            oa_input_tokens = 0
            oa_output_tokens = 0
            oa_fatal_auth_err: str | None = None
            oa_abort_event = threading.Event()

            def _run_openai(subj: MaskSubject) -> tuple[str, str]:
                nonlocal oa_calls_made, oa_total_tokens, oa_input_tokens, oa_output_tokens, oa_fatal_auth_err
                if oa_abort_event.is_set():
                    return subj.subject_id, "aborted_auth"
                raw_path = oa_raw_dir / f"{subj.subject_id}.png"
                if not args.force and raw_path.is_file():
                    return subj.subject_id, "cached"
                prompt = build_mask_prompt(subj)
                try:
                    img_bytes, meta = call_openai_mask(prompt, subj.openai_size, oa_key)
                except RuntimeError as exc:
                    msg = str(exc)
                    if "HTTP 401" in msg or "HTTP 403" in msg or "expired_secret_key" in msg:
                        with lock:
                            if oa_fatal_auth_err is None:
                                oa_fatal_auth_err = msg
                        oa_abort_event.set()
                    raise
                raw_path.write_bytes(img_bytes)
                meta["subject_id"] = subj.subject_id
                meta["kind"] = subj.kind
                meta["prompt"] = prompt
                meta["generated_utc"] = dt.datetime.now(dt.timezone.utc).isoformat()
                (oa_raw_dir / f"{subj.subject_id}-meta.json").write_text(
                    json.dumps(meta, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
                )
                usage = meta.get("usage") or {}
                with lock:
                    oa_calls_made += 1
                    oa_total_tokens += int(usage.get("total_tokens", 0) or 0)
                    oa_input_tokens += int(usage.get("input_tokens", 0) or 0)
                    oa_output_tokens += int(usage.get("output_tokens", 0) or 0)
                return subj.subject_id, "generated"

            print(
                f"\n[OpenAI] Generating {len(openai_pending)}/{len(subjects)} masks "
                f"via {OPENAI_MODEL} (quality={OPENAI_QUALITY}, workers={args.workers}, est. ${openai_est_usd:.3f})...",
                flush=True,
            )
            t0 = time.time()
            with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as ex:
                futs = {ex.submit(_run_openai, s): s.subject_id for s in subjects}
                done = 0
                for fut in concurrent.futures.as_completed(futs):
                    sid = futs[fut]
                    done += 1
                    try:
                        _, status = fut.result()
                        print(f"  [OpenAI {done:02d}/{len(subjects):02d}] {sid}: {status}", flush=True)
                    except Exception as exc:
                        print(f"  [OpenAI {done:02d}/{len(subjects):02d}] {sid}: ERROR {exc}", flush=True)
                        errors.append(("openai", sid, str(exc)))
            elapsed = time.time() - t0
            print(
                f"[OpenAI] Finished in {elapsed:.1f}s | calls={oa_calls_made} | "
                f"est_spend=${oa_calls_made * (openai_est_usd / max(1, len(openai_pending)) if openai_pending else 0.0):.3f}",
                flush=True,
            )
            manifest["providers"]["openai"] = {
                "model": OPENAI_MODEL,
                "quality": OPENAI_QUALITY,
                "generated_this_run": oa_calls_made,
                "est_cost_usd": round(openai_full_usd, 4),
                "est_cost_this_run_usd": round(
                    sum(s.openai_est_cost_usd for s in openai_pending) if oa_calls_made == len(openai_pending) else oa_calls_made * OPENAI_EST_COST_1024_LOW_USD,
                    4,
                ),
                "usage_tokens_this_run": {
                    "input_tokens": oa_input_tokens,
                    "output_tokens": oa_output_tokens,
                    "total_tokens": oa_total_tokens,
                },
                "auth_error": oa_fatal_auth_err,
                "elapsed_sec": round(elapsed, 2),
            }

        if "gemini" in providers:
            gm_key = resolve_api_key("GEMINI_API_KEY")
            resolved_gm_model, available_gm_models = resolve_gemini_image_model(gm_key)
            gm_raw_dir = out_dir / "gemini" / "raw"
            gm_raw_dir.mkdir(parents=True, exist_ok=True)
            gm_pending = pending_by_provider.get("gemini", [])
            gm_calls_made = 0

            def _run_gemini(subj: MaskSubject) -> tuple[str, str]:
                nonlocal gm_calls_made
                raw_path = gm_raw_dir / f"{subj.subject_id}.png"
                if not args.force and raw_path.is_file():
                    return subj.subject_id, "cached"
                prompt = build_mask_prompt(subj)
                img_bytes, meta = call_gemini_mask(prompt, subj.gemini_aspect_ratio, resolved_gm_model, gm_key)
                # Normalize raw save to PNG regardless of returned MIME type
                im = Image.open(io.BytesIO(img_bytes))
                im.save(raw_path, format="PNG")
                meta["subject_id"] = subj.subject_id
                meta["kind"] = subj.kind
                meta["prompt"] = prompt
                meta["generated_utc"] = dt.datetime.now(dt.timezone.utc).isoformat()
                (gm_raw_dir / f"{subj.subject_id}-meta.json").write_text(
                    json.dumps(meta, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
                )
                with lock:
                    gm_calls_made += 1
                return subj.subject_id, "generated"

            print(
                f"\n[Gemini] Resolved model={resolved_gm_model!r} (available={available_gm_models}). "
                f"Generating {len(gm_pending)}/{len(subjects)} masks (workers={args.workers})...",
                flush=True,
            )
            t0 = time.time()
            with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as ex:
                futs = {ex.submit(_run_gemini, s): s.subject_id for s in subjects}
                done = 0
                for fut in concurrent.futures.as_completed(futs):
                    sid = futs[fut]
                    done += 1
                    try:
                        _, status = fut.result()
                        print(f"  [Gemini {done:02d}/{len(subjects):02d}] {sid}: {status}", flush=True)
                    except Exception as exc:
                        print(f"  [Gemini {done:02d}/{len(subjects):02d}] {sid}: ERROR {exc}", flush=True)
                        errors.append(("gemini", sid, str(exc)))
            elapsed = time.time() - t0
            print(f"[Gemini] Finished in {elapsed:.1f}s | calls={gm_calls_made}", flush=True)
            manifest["providers"]["gemini"] = {
                "model": resolved_gm_model,
                "available_image_models": available_gm_models,
                "generated_this_run": gm_calls_made,
                "est_cost_usd": 0.0,
                "cost_note": "Included in Google AI Studio Developer Program credits",
                "elapsed_sec": round(elapsed, 2),
            }

        manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        if errors:
            print(f"\nGeneration finished with {len(errors)} error(s):", file=sys.stderr)
            for prov, sid, msg in errors:
                print(f"  - [{prov}] {sid}: {msg}", file=sys.stderr)

    # --- Post-Processing, Automated QC & Contact Sheets ---
    qc_report_path = out_dir / "qc_report.json"
    qc_by_provider: dict[str, dict[str, dict[str, Any]]] = {}
    summary_by_provider: dict[str, Any] = {}
    if qc_report_path.is_file():
        try:
            prev_report = json.loads(qc_report_path.read_text(encoding="utf-8"))
            if isinstance(prev_report.get("masks"), dict):
                qc_by_provider.update(prev_report["masks"])
            if isinstance(prev_report.get("summary"), dict):
                summary_by_provider.update(prev_report["summary"])
        except Exception:
            pass

    target_providers = providers if args.reprocess_only else ["openai", "gemini"]
    for prov in target_providers:
        raw_dir = out_dir / prov / "raw"
        post_dir = out_dir / prov / "post"
        if not raw_dir.is_dir():
            continue
        prov_qc: dict[str, dict[str, Any]] = {}
        for subj in subjects:
            raw_path = raw_dir / f"{subj.subject_id}.png"
            if not raw_path.is_file():
                continue
            post_path = post_dir / f"{subj.subject_id}.webp"
            size_ovr: tuple[int, int] | None = None
            if subj.kind == "regular" and subj.size_override is None and args.regular_size != REGULAR_TARGET_SIZE[0]:
                size_ovr = (args.regular_size, args.regular_size)
            prov_qc[subj.subject_id] = postprocess_and_qc_mask(raw_path, post_path, subj, target_size_override=size_ovr)
        qc_by_provider[prov] = prov_qc

        items = list(prov_qc.values())
        passed = sum(1 for item in items if item["qc_pass"])
        avg_contrast = round(float(np.mean([i["dynamic_contrast"] for i in items])), 1) if items else 0.0
        avg_clip = round(float(np.mean([i["edge_clip_ratio"] for i in items])), 4) if items else 0.0
        avg_kb = round(float(np.mean([i["webp_size_kb"] for i in items])), 2) if items else 0.0
        avg_color_leak = round(float(np.mean([i["raw_color_leak"] for i in items])), 3) if items else 0.0
        dom_items = [i for i in items if i["kind"] == "domain"]
        ward_items = [i for i in items if i["kind"] == "ward" and i["center_hollowness"] is not None]
        reg_items = [i for i in items if i["kind"] == "regular"]
        avg_domain_kb = round(float(np.mean([i["webp_size_kb"] for i in dom_items])), 2) if dom_items else None
        avg_ward_kb = round(float(np.mean([i["webp_size_kb"] for i in ward_items])), 2) if ward_items else None
        avg_regular_kb = round(float(np.mean([i["webp_size_kb"] for i in reg_items])), 2) if reg_items else None
        avg_ward_hollow = (
            round(float(np.mean([i["center_hollowness"] for i in ward_items])), 4) if ward_items else None
        )
        summary_by_provider[prov] = {
            "model": manifest.get("providers", {}).get(prov, {}).get("model", prov),
            "total": len(items),
            "qc_passed": passed,
            "qc_pass_rate": round(passed / float(len(items)), 4) if items else 0.0,
            "avg_dynamic_contrast": avg_contrast,
            "avg_edge_clip_ratio": avg_clip,
            "avg_webp_size_kb": avg_kb,
            "avg_domain_webp_kb": avg_domain_kb,
            "avg_ward_webp_kb": avg_ward_kb,
            "avg_regular_webp_kb": avg_regular_kb,
            "avg_raw_color_leak": avg_color_leak,
            "avg_ward_center_hollowness": avg_ward_hollow,
            "webp_quality": WEBP_QUALITY,
            "unsharp_mask": {"radius": UNSHARP_RADIUS, "percent": UNSHARP_PERCENT, "threshold": UNSHARP_THRESHOLD},
        }

    qc_report = {
        "generated_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "set": args.set,
        "manifest_providers": manifest.get("providers", {}),
        "summary": summary_by_provider,
        "masks": qc_by_provider,
    }
    out_dir.mkdir(parents=True, exist_ok=True)
    qc_report_path.write_text(json.dumps(qc_report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    sheet1, sheet2 = build_contact_sheets(out_dir, subjects, qc_by_provider, manifest)
    print(f"\nWrote QC report:      {qc_report_path}")
    if sheet1:
        print(f"Wrote contact sheet:  {sheet1}")
    if sheet2:
        print(f"Wrote contact sheet:  {sheet2}")

    for prov, stats in summary_by_provider.items():
        print(
            f"  [{prov}] {stats['model']}: {stats['qc_passed']}/{stats['total']} PASS "
            f"| contrast={stats['avg_dynamic_contrast']} | clip={stats['avg_edge_clip_ratio'] * 100:.1f}% "
            f"| avg={stats['avg_webp_size_kb']} KB (dom={stats.get('avg_domain_webp_kb')} KB, "
            f"ward={stats.get('avg_ward_webp_kb')} KB, reg={stats.get('avg_regular_webp_kb')} KB) "
            f"| ward_hollow={stats['avg_ward_center_hollowness']}"
        )

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
