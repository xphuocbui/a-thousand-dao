#!/usr/bin/env python3
"""Generate and visually verify a luminous Xianxia Daoist Spirit-Barrier texture via OpenAI.

Phase 1A — Luminous Xianxia Spirit-Barrier (Ho The Linh Trao):
  - Calls OpenAI Image API (`POST https://api.openai.com/v1/images/generations`) with
    `gpt-image-2.6-sunburst`, `quality="low"` ONLY (zero Google / Gemini calls).
  - Generates 2 varied candidates (`cand_a`, `cand_b`), caches raw PNGs under
    `build/vfx-sfx-staging/ward_barrier_raw/`, and deterministically post-processes both
    into `384x512` (3:4 vertical) additive-ready RGB WebP (`quality=92`) textures on pure
    `#000000` with `max(0, px - 8)` black-floor cleanup and smooth 6% edge feathering
    guaranteeing `max_border_rgb == 0`.
  - Saves the selected winner to `assets/vfx/wards/ward_spirit_barrier.webp`.
  - Builds a side-by-side inspection sheet at
    `build/vfx-sfx-staging/ward_barrier_candidates.png` showing both candidates at native
    `384x512`, a 12x-boosted border-seam audit of the winner, and simulated additive
    Azure / Jade / Gold tinted previews next to `assets/portraits/training_dummy.webp`
    over a dark Xuan-paper backdrop.

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_ward_spirit_barrier_openai.py
  python -I tools/asset-pipeline/vfx/gen_ward_spirit_barrier_openai.py --select cand_b --rebuild-only
  python -I tools/asset-pipeline/vfx/gen_ward_spirit_barrier_openai.py --flip-h cand_a --select cand_a --rebuild-only
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import io
import json
import os
import random
import sys
import threading
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[3]
OUTPUT_WEBP_PATH = REPO_ROOT / "assets" / "vfx" / "wards" / "ward_spirit_barrier.webp"
STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging"
RAW_DIR = STAGING_DIR / "ward_barrier_raw"
CONTACT_SHEET_PATH = STAGING_DIR / "ward_barrier_candidates.png"
DUMMY_PORTRAIT_PATH = REPO_ROOT / "assets" / "portraits" / "training_dummy.webp"

OPENAI_GENERATIONS_URL = "https://api.openai.com/v1/images/generations"
OPENAI_PRIMARY_MODEL = "gpt-image-2.6-sunburst"
OPENAI_FALLBACK_MODEL = "gpt-image-2"
OPENAI_PORTRAIT_SIZE = "1024x1536"
OPENAI_SQUARE_SIZE = "1024x1024"
OPENAI_DEFAULT_QUALITY = "low"
OPENAI_MIN_REQUEST_INTERVAL_SEC = 1.2

OUT_WIDTH = 384
OUT_HEIGHT = 512
WEBP_QUALITY = 92
PEDESTAL_FLOOR = 8.0
LUMA_CROP_THRESHOLD = 16.0
BORDER_FEATHER_FRAC = 0.06
BORDER_ZERO_MARGIN_PX = 8.0
TARGET_ARC_CENTER_X_FRAC = 0.64  # Centered cleanly inside 55%..72%

_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0


@dataclass(frozen=True)
class BarrierCandidateSpec:
    """Specification for one Spirit-Barrier candidate painting."""

    candidate_id: str
    title: str
    motif_prompt: str

    @property
    def raw_path(self) -> Path:
        return RAW_DIR / f"{self.candidate_id}_raw.png"

    @property
    def processed_webp_path(self) -> Path:
        return RAW_DIR / f"{self.candidate_id}_384x512.webp"


BARRIER_STYLE_HEADER = (
    "Single 2D game VFX sprite texture for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Xianxia painterly Daoist spirit-energy art style. "
    "CRITICAL SUBJECT & CURVATURE ORIENTATION: A single majestic vertical curved translucent "
    "Xianxia Daoist Energy Barrier Shield (Ho The Linh Trao) shaped as a graceful tall "
    "vertical crescent arc curving CONVEXLY TO THE RIGHT (like a large closing parenthesis ')'), "
    "bowing outward toward the right side of the frame so it protects an unseen cultivator "
    "standing to its left from incoming attacks arriving from the right. "
    "Its razor-crisp, brightest glowing outer leading arc runs vertically along the RIGHT "
    "convex edge and tapers smoothly into elegant, pointed Song-Ming calligraphic energy tips "
    "at both the top and bottom. Translucent spiritual mist and ethereal smoke wisps flow "
    "inward from the curved shield and fade softly toward the LEFT into pure pitch blackness. "
    "CRITICAL FRAMING & MARGINS: Compose the vertical curved barrier centered in the portrait "
    "frame with its glowing convex arc spine slightly right of center; leave GENEROUS empty "
    "uniform solid pure black margin on ALL FOUR SIDES (top, bottom, left, right) so neither "
    "the top tip, bottom tip, nor any mist wisps ever touch or get cropped by the image edges. "
    "CRITICAL PALETTE & MATERIAL: Purely self-illuminated translucent spirit-energy painted "
    "in incandescent pure-white hot leading edge fading into luminous silver-ivory and subtle "
    "pale champagne-gold ink-wash brushwork, delicate qi filaments, and fine drifting sparks "
    "(high-contrast monochrome ivory spirit-light so a shader can dynamically tint it azure, "
    "jade, or gold). "
    "CRITICAL BACKGROUND & STRICT NEGATIVES: Floating completely isolated on 100% uniform "
    "solid pure pitch-black (#000000) void. STRICTLY NO human character, NO person, NO warrior, "
    "NO silhouette, NO opaque solid metal/stone/wood shield fills, NO flat vector clip-art, "
    "NO dark outlines, NO grey or colored background, NO rectangular border or frame, "
    "NO cropped tips, NO text, NO letters, NO Chinese/Vietnamese characters, NO numbers, "
    "NO watermarks."
)

CANDIDATES: tuple[BarrierCandidateSpec, ...] = (
    BarrierCandidateSpec(
        candidate_id="cand_a",
        title="Candidate A — Celestial Spirit-Mist & Lotus-Seal",
        motif_prompt=(
            "Sleek curved celestial spirit-mist shield curving convexly to the right (')' arc): "
            "an incandescent razor-crisp pure-white outer crescent arc along the right edge "
            "tapering into slender, graceful calligraphy brush tips at top and bottom; woven "
            "lightly across the translucent curved energy veil are delicate Song-Ming auspicious "
            "cloud-scroll wisps (Van Van / ruyi cloud curls) and a subtle luminous Daoist "
            "lotus-seal energy filigree glowing softly near the right-center apex of the arc, "
            "dissolving smoothly leftward into airy ink-wash spirit smoke and fine glowing motes."
        ),
    ),
    BarrierCandidateSpec(
        candidate_id="cand_b",
        title="Candidate B — Hexagonal-Cloud Spirit-Veil & Qi Ribbons",
        motif_prompt=(
            "Graceful vertical arched Daoist energy ward curving convexly to the right (')' arc): "
            "a brilliant razor-sharp incandescent white-ivory outer leading arc bowing outward to "
            "the right with flowing tapered calligraphic tips at top and bottom; woven delicately "
            "into the curved translucent barrier body are faint luminous hexagonal-cloud spirit-veils, "
            "subtle curved Daoist formation-ring energy arcs, and crisp sweeping inner qi ribbons "
            "following the crescent contour, fading softly into ethereal pale-gold and silver "
            "spiritual mist wisps toward the left."
        ),
    ),
)


def read_openai_api_key() -> str:
    """Read OPENAI_API_KEY from Windows HKCU\\Environment via winreg (fallback to process env).

    Never prints or logs the key value.
    """
    if sys.platform == "win32":
        try:
            import winreg  # type: ignore[import-not-found]

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as reg_key:
                val, _ = winreg.QueryValueEx(reg_key, "OPENAI_API_KEY")
                if isinstance(val, str) and val.strip():
                    return val.strip()
        except OSError:
            pass
    env_val = os.environ.get("OPENAI_API_KEY", "").strip()
    if env_val:
        return env_val
    raise RuntimeError("OPENAI_API_KEY was not found in HKCU\\Environment or process environment.")


def _wait_for_request_slot(extra_cooldown: float = 0.0) -> None:
    """Thread-safe RPM pacer across worker threads."""
    global _NEXT_REQUEST_TS
    with _PACE_LOCK:
        now = time.monotonic()
        if extra_cooldown > 0.0:
            _NEXT_REQUEST_TS = max(_NEXT_REQUEST_TS, now + extra_cooldown)
            return
        wait_sec = max(0.0, _NEXT_REQUEST_TS - now)
        _NEXT_REQUEST_TS = (
            max(now, _NEXT_REQUEST_TS)
            + OPENAI_MIN_REQUEST_INTERVAL_SEC
            + random.uniform(0.15, 0.45)
        )
    if wait_sec > 0.0:
        time.sleep(wait_sec)


def build_prompt(spec: BarrierCandidateSpec) -> str:
    """Assemble the full OpenAI image prompt for one barrier candidate."""
    return f"{BARRIER_STYLE_HEADER}\n\nVARIANT MOTIF:\n{spec.motif_prompt}"


def _call_openai_generations_once(
    api_key: str,
    model_name: str,
    prompt: str,
    quality: str,
    size: str,
) -> bytes:
    """Invoke OpenAI POST /v1/images/generations using stdlib urllib.request ONLY."""
    payload = json.dumps(
        {
            "model": model_name,
            "prompt": prompt,
            "size": size,
            "quality": quality,
            "n": 1,
        }
    ).encode("utf-8")
    req = urllib.request.Request(
        OPENAI_GENERATIONS_URL,
        data=payload,
        method="POST",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=180) as resp:
        resp_doc = json.loads(resp.read().decode("utf-8"))
    data_list = resp_doc.get("data") or []
    if not data_list:
        raise RuntimeError(f"OpenAI images/generations returned empty data for {model_name}")
    first = data_list[0]
    b64_val = first.get("b64_json")
    if isinstance(b64_val, str) and b64_val:
        return base64.b64decode(b64_val)
    url_val = first.get("url")
    if isinstance(url_val, str) and url_val:
        with urllib.request.urlopen(url_val, timeout=120) as dl:
            return dl.read()
    raise RuntimeError(f"OpenAI images/generations response missing b64_json/url for {model_name}")


def generate_openai_image_with_backoff(
    spec: BarrierCandidateSpec,
    api_key: str,
    model_name: str,
    quality: str,
    size: str = OPENAI_PORTRAIT_SIZE,
    max_api_attempts: int = 8,
) -> tuple[bytes, str, str]:
    """Call OpenAI images/generations with size/model fallback and transient backoff."""
    prompt = build_prompt(spec)
    active_model = model_name
    active_size = size
    model_fallback_used = False
    size_fallback_used = False
    last_err = ""

    for attempt in range(max_api_attempts):
        _wait_for_request_slot()
        try:
            raw_bytes = _call_openai_generations_once(
                api_key=api_key,
                model_name=active_model,
                prompt=prompt,
                quality=quality,
                size=active_size,
            )
            return raw_bytes, active_model, active_size
        except urllib.error.HTTPError as exc:
            status_code = exc.code
            err_body = exc.read().decode("utf-8", errors="replace")[:320]
            last_err = f"{active_model} ({active_size}) HTTP {status_code}: {err_body}"
            if (
                status_code == 400
                and "size" in err_body.lower()
                and not size_fallback_used
                and active_size != OPENAI_SQUARE_SIZE
            ):
                print(
                    f"[{spec.candidate_id}] Size '{active_size}' rejected; "
                    f"falling back to '{OPENAI_SQUARE_SIZE}'...",
                    flush=True,
                )
                active_size = OPENAI_SQUARE_SIZE
                size_fallback_used = True
                continue
            if (
                status_code in (400, 404)
                and not model_fallback_used
                and active_model != OPENAI_FALLBACK_MODEL
            ):
                print(
                    f"[{spec.candidate_id}] Model '{active_model}' returned HTTP {status_code}; "
                    f"falling back to '{OPENAI_FALLBACK_MODEL}'...",
                    flush=True,
                )
                active_model = OPENAI_FALLBACK_MODEL
                model_fallback_used = True
                continue
            if status_code in (429, 500, 502, 503, 504) and attempt < max_api_attempts - 1:
                base = 8.0 if status_code == 429 else 4.0
                delay = min(90.0, (base * (2**attempt)) + random.uniform(0.8, 2.5))
                if status_code == 429:
                    _wait_for_request_slot(extra_cooldown=min(25.0, delay * 0.5))
                print(
                    f"[{spec.candidate_id}] OpenAI transient HTTP {status_code} "
                    f"(attempt {attempt + 1}/{max_api_attempts}); backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break
        except Exception as exc:
            last_err = f"{active_model}: {str(exc)[:260]}"
            if attempt < max_api_attempts - 1:
                delay = min(60.0, (4.0 * (2**attempt)) + random.uniform(0.5, 2.0))
                print(
                    f"[{spec.candidate_id}] OpenAI transient error "
                    f"(attempt {attempt + 1}/{max_api_attempts}); backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break

    raise RuntimeError(f"OpenAI image generation failed for {spec.candidate_id}: {last_err}")


def _rgb_to_luma(arr: np.ndarray) -> np.ndarray:
    return 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]


def _clean_black_pedestal(arr: np.ndarray, floor: float = PEDESTAL_FLOOR) -> np.ndarray:
    """Apply max(0, px - floor) pedestal cleanup and rescale cleanly to [0, 255]."""
    scale = 255.0 / (255.0 - floor)
    return np.clip((arr - floor) * scale, 0.0, 255.0)


def _find_luminous_bbox(
    luma: np.ndarray,
    threshold: float = LUMA_CROP_THRESHOLD,
) -> tuple[int, int, int, int]:
    """Find (x0, y0, x1, y1) bounding box of luminous content (luma > threshold)."""
    h, w = luma.shape
    mask = luma > threshold
    if not np.any(mask):
        return 0, 0, w, h

    row_counts = mask.sum(axis=1)
    col_counts = mask.sum(axis=0)
    ys = np.where(row_counts >= 2)[0]
    xs = np.where(col_counts >= 2)[0]
    if ys.size == 0 or xs.size == 0:
        ys, xs = np.where(mask)

    x0 = int(xs[0])
    x1 = int(xs[-1]) + 1
    y0 = int(ys[0])
    y1 = int(ys[-1]) + 1

    pad_x = max(4, int(round((x1 - x0) * 0.02)))
    pad_y = max(4, int(round((y1 - y0) * 0.02)))
    return (
        max(0, x0 - pad_x),
        max(0, y0 - pad_y),
        min(w, x1 + pad_x),
        min(h, y1 + pad_y),
    )


def _apply_border_feather(
    arr: np.ndarray,
    frac: float = BORDER_FEATHER_FRAC,
    zero_margin: float = BORDER_ZERO_MARGIN_PX,
) -> np.ndarray:
    """Apply smooth 6% edge feathering on all 4 borders so max outer border RGB == 0."""
    h, w, _ = arr.shape
    fx = max(zero_margin + 4.0, w * frac)
    fy = max(zero_margin + 4.0, h * frac)

    xs = np.arange(w, dtype=np.float32)
    ys = np.arange(h, dtype=np.float32)
    dx = np.minimum(xs, (w - 1) - xs)
    dy = np.minimum(ys, (h - 1) - ys)

    tx = np.clip((dx - zero_margin) / max(1.0, fx - zero_margin), 0.0, 1.0)
    ty = np.clip((dy - zero_margin) / max(1.0, fy - zero_margin), 0.0, 1.0)
    sx = tx * tx * (3.0 - 2.0 * tx)
    sy = ty * ty * (3.0 - 2.0 * ty)
    mask = sy[:, None] * sx[None, :]
    return arr * mask[:, :, None]


def _measure_max_border_value(arr_u8: np.ndarray) -> int:
    """Return the maximum RGB channel value across all 4 single-pixel outer borders."""
    top = int(arr_u8[0, :, :].max())
    bottom = int(arr_u8[-1, :, :].max())
    left = int(arr_u8[:, 0, :].max())
    right = int(arr_u8[:, -1, :].max())
    return max(top, bottom, left, right)


def _measure_arc_x_center_pct(arr_f32: np.ndarray) -> float:
    """Measure the luminance-weighted horizontal center (%) of the bright arc core."""
    luma = _rgb_to_luma(arr_f32)
    max_l = float(luma.max())
    if max_l <= 1.0:
        return 50.0
    thresh = max(48.0, max_l * 0.45)
    weights = np.where(luma >= thresh, luma, 0.0)
    total = float(weights.sum())
    if total <= 0.0:
        return 50.0
    xs = np.arange(luma.shape[1], dtype=np.float32)[None, :]
    cx = float((weights * xs).sum() / total)
    return round(100.0 * cx / luma.shape[1], 1)


def postprocess_barrier(
    raw_img: Image.Image,
    flip_horizontal: bool = False,
) -> tuple[Image.Image, dict[str, Any]]:
    """Frame luminous spirit-barrier into 384x512 RGB on pure #000000 preserving aspect ratio.

    - Applies `max(0, px - 8)` black-floor pedestal cleanup.
    - Frames luminous content cleanly with generous breathing margins on all 4 sides,
      anchoring the bright curved arc core around `x = 55%..72%` (`target = 64%`) so zero
      tips ever approach the canvas edges.
    - Samples a continuous `#000000`-padded source window to eliminate any internal
      rectangular crop seam on soft bloom halos.
    - Applies smooth 6% edge feathering on all 4 edges with an 8px zero margin so
      `max_border_rgb == 0` even after lossy WebP compression (`quality=92`).
    """
    src = raw_img.convert("RGB")
    if flip_horizontal:
        src = src.transpose(Image.Transpose.FLIP_LEFT_RIGHT)

    raw_arr = np.asarray(src, dtype=np.float32)
    cleaned_arr = _clean_black_pedestal(raw_arr, PEDESTAL_FLOOR)
    luma = _rgb_to_luma(cleaned_arr)
    x0, y0, x1, y1 = _find_luminous_bbox(luma, LUMA_CROP_THRESHOLD)
    cw = max(1, x1 - x0)
    ch = max(1, y1 - y0)

    # Locate the bright arc's weighted horizontal centroid inside the source image.
    max_l = float(luma.max())
    core_thresh = max(48.0, max_l * 0.45)
    core_w = np.where(luma >= core_thresh, luma, 0.0)
    core_sum = float(core_w.sum())
    if core_sum > 0.0:
        xs_src = np.arange(src.width, dtype=np.float32)[None, :]
        src_arc_cx = float((core_w * xs_src).sum() / core_sum)
    else:
        src_arc_cx = 0.5 * (x0 + x1)

    # Preserve aspect ratio with generous breathing margin on all 4 sides (8%+ vertical, 8%+ horizontal).
    max_tw = int(round(OUT_WIDTH * 0.78))   # ~300 px
    max_th = int(round(OUT_HEIGHT * 0.82))  # ~420 px -> y = 9%..91%
    scale = min(max_tw / cw, max_th / ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))

    # Anchor bright arc core at TARGET_ARC_CENTER_X_FRAC (64%), clamped to safe margins.
    target_arc_x = OUT_WIDTH * TARGET_ARC_CENTER_X_FRAC
    paste_x = int(round(target_arc_x - (src_arc_cx - x0) * scale))
    min_left = int(round(OUT_WIDTH * 0.08))
    max_right = int(round(OUT_WIDTH * 0.91))
    if paste_x + nw > max_right:
        paste_x = max_right - nw
    if paste_x < min_left:
        paste_x = min_left
    paste_y = (OUT_HEIGHT - nh) // 2

    # Continuous source window corresponding to the full 384x512 output canvas (no hard bbox seam).
    sx0 = int(round(x0 - paste_x / scale))
    sy0 = int(round(y0 - paste_y / scale))
    sx1 = int(round(x0 + (OUT_WIDTH - paste_x) / scale))
    sy1 = int(round(y0 + (OUT_HEIGHT - paste_y) / scale))
    win_w = max(1, sx1 - sx0)
    win_h = max(1, sy1 - sy0)

    cleaned_img = Image.fromarray(np.rint(cleaned_arr).astype(np.uint8), mode="RGB")
    win_canvas = Image.new("RGB", (win_w, win_h), (0, 0, 0))
    src_left = max(0, sx0)
    src_top = max(0, sy0)
    src_right = min(cleaned_img.width, sx1)
    src_bottom = min(cleaned_img.height, sy1)
    if src_right > src_left and src_bottom > src_top:
        region = cleaned_img.crop((src_left, src_top, src_right, src_bottom))
        win_canvas.paste(region, (src_left - sx0, src_top - sy0))

    canvas = win_canvas.resize((OUT_WIDTH, OUT_HEIGHT), Image.Resampling.LANCZOS)

    out_arr = np.asarray(canvas, dtype=np.float32)
    out_arr = _apply_border_feather(out_arr, BORDER_FEATHER_FRAC, BORDER_ZERO_MARGIN_PX)
    out_u8 = np.clip(np.rint(out_arr), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")

    metrics = {
        "src_size": [src.width, src.height],
        "crop_bbox": [x0, y0, x1, y1],
        "placed_rect": [paste_x, paste_y, paste_x + nw, paste_y + nh],
        "x_span_pct": [
            round(100.0 * paste_x / OUT_WIDTH, 1),
            round(100.0 * (paste_x + nw) / OUT_WIDTH, 1),
        ],
        "y_span_pct": [
            round(100.0 * paste_y / OUT_HEIGHT, 1),
            round(100.0 * (paste_y + nh) / OUT_HEIGHT, 1),
        ],
        "arc_cx_pct": _measure_arc_x_center_pct(out_arr),
        "max_border_rgb": _measure_max_border_value(out_u8),
        "mean_luma": round(float(_rgb_to_luma(out_arr).mean()), 2),
        "flipped_h": flip_horizontal,
    }
    return final_img, metrics


def measure_saved_webp(path: Path) -> dict[str, Any]:
    """Read back a saved WebP file and measure exact dimensions, border RGB, and arc center."""
    img = Image.open(path).convert("RGB")
    arr_u8 = np.asarray(img, dtype=np.uint8)
    arr_f32 = arr_u8.astype(np.float32)
    return {
        "width": img.width,
        "height": img.height,
        "size_kb": round(path.stat().st_size / 1024.0, 2),
        "max_border_rgb": _measure_max_border_value(arr_u8),
        "mean_luma": round(float(_rgb_to_luma(arr_f32).mean()), 2),
        "arc_cx_pct": _measure_arc_x_center_pct(arr_f32),
    }


def _make_dark_xuan_backdrop(w: int, h: int, seed: int = 42) -> np.ndarray:
    """Synthesize a warm dark Xuan-paper ink-wash combat backdrop (float32 RGB 0..255)."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx / max(1, w - 1)) * 2.0 - 1.0
    ny = (yy / max(1, h - 1)) * 2.0 - 1.0
    radial = np.clip(1.0 - 0.42 * (nx * nx + ny * ny), 0.35, 1.0)

    # Low-frequency ink mottling
    coarse_h, coarse_w = max(8, h // 18), max(8, w // 18)
    coarse = rng.normal(0.0, 1.0, (coarse_h, coarse_w)).astype(np.float32)
    coarse_img = Image.fromarray(
        np.clip((coarse * 40.0 + 128.0), 0, 255).astype(np.uint8), mode="L"
    ).resize((w, h), Image.Resampling.BICUBIC)
    mottle = (np.asarray(coarse_img, dtype=np.float32) - 128.0) / 128.0

    # Fine Xuan fiber grain
    grain = rng.normal(0.0, 1.8, (h, w)).astype(np.float32)

    base_r = (30.0 + 9.0 * mottle) * radial + grain
    base_g = (24.0 + 7.5 * mottle) * radial + grain
    base_b = (19.0 + 6.0 * mottle) * radial + grain
    return np.clip(np.stack([base_r, base_g, base_b], axis=-1), 0.0, 255.0)


def _render_tinted_preview_tile(
    ward_img: Image.Image,
    tint_rgb: tuple[float, float, float],
    tile_w: int = 384,
    tile_h: int = 336,
    seed: int = 42,
) -> Image.Image:
    """Composite the spirit-barrier additively next to training_dummy.webp on dark Xuan paper."""
    bg = _make_dark_xuan_backdrop(tile_w, tile_h, seed=seed)

    # Place training_dummy.webp in a gold-bordered square portrait on the left
    portrait_sz = 216
    px0 = 42
    py0 = (tile_h - portrait_sz) // 2

    if DUMMY_PORTRAIT_PATH.exists():
        dummy = Image.open(DUMMY_PORTRAIT_PATH).convert("RGB")
        # Crop upper-center square so the wooden dummy head & arms frame cleanly
        dw, dh = dummy.size
        side = min(dw, dh)
        cx0 = (dw - side) // 2
        cy0 = max(0, int((dh - side) * 0.25))
        dummy_sq = dummy.crop((cx0, cy0, cx0 + side, cy0 + side)).resize(
            (portrait_sz, portrait_sz), Image.Resampling.LANCZOS
        )
        bg[py0 : py0 + portrait_sz, px0 : px0 + portrait_sz] = np.asarray(
            dummy_sq, dtype=np.float32
        )

    # Subtle antique-gold portrait border
    border_col = np.array([198.0, 152.0, 78.0], dtype=np.float32)
    b = 2
    bg[py0 - b : py0, px0 - b : px0 + portrait_sz + b] = border_col
    bg[py0 + portrait_sz : py0 + portrait_sz + b, px0 - b : px0 + portrait_sz + b] = border_col
    bg[py0 - b : py0 + portrait_sz + b, px0 - b : px0] = border_col
    bg[py0 - b : py0 + portrait_sz + b, px0 + portrait_sz : px0 + portrait_sz + b] = border_col

    # Scale ward (384x512 -> 228x304) so its curved arc wraps protectively right of the portrait
    ward_h = 304
    ward_w = int(round(ward_h * (OUT_WIDTH / OUT_HEIGHT)))  # 228
    ward_scaled = ward_img.resize((ward_w, ward_h), Image.Resampling.LANCZOS)
    w_arr = np.asarray(ward_scaled, dtype=np.float32) / 255.0

    # Shader-like additive tint: preserve incandescent white-hot leading edge while tinting body
    luma = _rgb_to_luma(w_arr)
    core_white = np.power(np.clip(luma, 0.0, 1.0), 2.4)[:, :, None]
    tint_vec = np.array(tint_rgb, dtype=np.float32)[None, None, :]
    tinted = w_arr * tint_vec + core_white * 0.42
    tinted_255 = np.clip(tinted * 255.0, 0.0, 255.0)

    # Position barrier so its mist slightly embraces the portrait's right rim and arc bows right
    wx0 = px0 + portrait_sz - int(round(ward_w * 0.44))
    wy0 = (tile_h - ward_h) // 2

    # Additive composite (BLEND_MODE_ADD)
    dst_x0 = max(0, wx0)
    dst_y0 = max(0, wy0)
    dst_x1 = min(tile_w, wx0 + ward_w)
    dst_y1 = min(tile_h, wy0 + ward_h)
    src_x0 = dst_x0 - wx0
    src_y0 = dst_y0 - wy0
    src_x1 = src_x0 + (dst_x1 - dst_x0)
    src_y1 = src_y0 + (dst_y1 - dst_y0)

    if dst_x1 > dst_x0 and dst_y1 > dst_y0:
        bg[dst_y0:dst_y1, dst_x0:dst_x1] = np.clip(
            bg[dst_y0:dst_y1, dst_x0:dst_x1] + tinted_255[src_y0:src_y1, src_x0:src_x1],
            0.0,
            255.0,
        )

    return Image.fromarray(np.rint(bg).astype(np.uint8), mode="RGB")


def build_contact_sheet(
    winner_id: str,
    cand_stats: dict[str, dict[str, Any]],
    out_path: Path = CONTACT_SHEET_PATH,
) -> Path:
    """Build side-by-side contact sheet of both candidates + tinted previews on dark Xuan paper."""
    out_path.parent.mkdir(parents=True, exist_ok=True)

    col_w = OUT_WIDTH  # 384
    top_h = OUT_HEIGHT  # 512
    bot_h = 336
    label_h = 30
    gap = 24
    pad = 24
    title_h = 54

    canvas_w = pad * 2 + 3 * col_w + 2 * gap  # 1248
    canvas_h = title_h + pad + label_h + top_h + gap + label_h + bot_h + pad  # 1020

    sheet = Image.new("RGB", (canvas_w, canvas_h), (8, 8, 10))
    draw = ImageDraw.Draw(sheet)

    try:
        font_title = ImageFont.truetype("arial.ttf", 21)
        font_label = ImageFont.truetype("arial.ttf", 14)
        font_sub = ImageFont.truetype("arial.ttf", 12)
    except OSError:
        font_title = ImageFont.load_default()
        font_label = ImageFont.load_default()
        font_sub = ImageFont.load_default()

    draw.text(
        (pad, 15),
        f"Phase 1A — Xianxia Spirit-Barrier (Ho The Linh Trao) | 384x512 RGB WebP | Selected: {winner_id.upper()}",
        fill=(242, 238, 226),
        font=font_title,
    )

    row1_y_label = title_h + pad
    row1_y_tile = row1_y_label + label_h

    # Columns 1 & 2: Candidate A and Candidate B at native 384x512 on pure #000000
    for idx, spec in enumerate(CANDIDATES):
        x = pad + idx * (col_w + gap)
        is_winner = spec.candidate_id == winner_id
        tag = " [WINNER]" if is_winner else ""
        header_col = (255, 224, 130) if is_winner else (225, 228, 236)
        draw.text(
            (x, row1_y_label + 5),
            f"{spec.candidate_id.upper()}{tag}",
            fill=header_col,
            font=font_label,
        )

        st = cand_stats.get(spec.candidate_id, {})
        meta = (
            f"{st.get('width', '?')}x{st.get('height', '?')} | "
            f"b={st.get('max_border_rgb', '?')} | arcX={st.get('arc_cx_pct', '?')}%"
        )
        draw.text((x + 145, row1_y_label + 7), meta, fill=(176, 186, 202), font=font_sub)

        if spec.processed_webp_path.exists():
            img = Image.open(spec.processed_webp_path).convert("RGB")
            sheet.paste(img, (x, row1_y_tile))
        else:
            draw.rectangle(
                [x, row1_y_tile, x + col_w - 1, row1_y_tile + top_h - 1],
                fill=(35, 12, 12),
            )
            draw.text((x + 20, row1_y_tile + 240), "MISSING", fill=(255, 120, 120), font=font_label)

        frame_col = (212, 174, 88) if is_winner else (58, 62, 72)
        draw.rectangle(
            [x - 1, row1_y_tile - 1, x + col_w, row1_y_tile + top_h],
            outline=frame_col,
            width=2 if is_winner else 1,
        )
        # Subtle exterior tick marks showing the 55%..72% target arc band on bottom rim
        for frac in (0.55, 0.72):
            tx = x + int(round(col_w * frac))
            draw.line([(tx, row1_y_tile + top_h + 2), (tx, row1_y_tile + top_h + 7)], fill=(120, 135, 155), width=1)

    # Column 3 (Row 1): Winner 12x Seam Audit + Metrics Card
    col3_x = pad + 2 * (col_w + gap)
    draw.text(
        (col3_x, row1_y_label + 5),
        f"WINNER SEAM AUDIT (12x BOOST) & SPECS",
        fill=(215, 224, 238),
        font=font_label,
    )
    draw.rectangle(
        [col3_x - 1, row1_y_tile - 1, col3_x + col_w, row1_y_tile + top_h],
        fill=(12, 13, 16),
        outline=(58, 62, 72),
        width=1,
    )

    winner_spec = next(s for s in CANDIDATES if s.candidate_id == winner_id)
    winner_img = Image.open(winner_spec.processed_webp_path).convert("RGB")

    # Top sub-panel: 12x brightness boost of winner to visually expose any edge/box seam
    boost_h = 280
    boost_w = int(round(boost_h * (OUT_WIDTH / OUT_HEIGHT)))  # 210
    w_arr = np.asarray(winner_img, dtype=np.float32)
    boosted_u8 = np.clip(w_arr * 12.0, 0.0, 255.0).astype(np.uint8)
    boosted_img = Image.fromarray(boosted_u8, mode="RGB").resize(
        (boost_w, boost_h), Image.Resampling.LANCZOS
    )
    bx = col3_x + (col_w - boost_w) // 2
    by = row1_y_tile + 14
    sheet.paste(boosted_img, (bx, by))
    draw.rectangle([bx - 1, by - 1, bx + boost_w, by + boost_h], outline=(90, 96, 112), width=1)
    draw.text(
        (col3_x + 14, by + boost_h + 8),
        "12x exposure check: outer rim must remain pure #000000",
        fill=(165, 178, 198),
        font=font_sub,
    )

    # Bottom sub-panel: structured summary metrics
    win_st = cand_stats.get(winner_id, {})
    saved_st = measure_saved_webp(OUTPUT_WEBP_PATH) if OUTPUT_WEBP_PATH.exists() else win_st
    spec_lines = [
        f"Output: assets/vfx/wards/ward_spirit_barrier.webp",
        f"Winner: {winner_id.upper()} ({winner_spec.title.split('—')[-1].strip()})",
        f"Dimensions: {saved_st.get('width')}x{saved_st.get('height')} RGB WebP (q={WEBP_QUALITY})",
        f"File size: {saved_st.get('size_kb')} KB",
        f"Max border RGB: {saved_st.get('max_border_rgb')} (target: 0)",
        f"Bright arc X center: {saved_st.get('arc_cx_pct')}% (target: 55%..72%)",
        f"Mean luma: {saved_st.get('mean_luma')} | Pedestal: -8 | Feather: 6%",
    ]
    text_y = by + boost_h + 34
    for i, line in enumerate(spec_lines):
        col = (240, 224, 162) if i in (1, 4) else (196, 204, 218)
        draw.text((col3_x + 14, text_y + i * 24), line, fill=col, font=font_sub)

    # Row 2: Three simulated additive tinted previews next to training_dummy.webp
    row2_y_label = row1_y_tile + top_h + gap
    row2_y_tile = row2_y_label + label_h

    tint_specs = [
        ("Azure Tint (Thuy / Kiem Thanh) — ADD", (0.42, 0.86, 1.22), 101),
        ("Jade Tint (Moc / Bich Ngoc) — ADD", (0.34, 1.12, 0.72), 202),
        ("Gold Tint (Kim / Kim Quang) — ADD", (1.22, 0.90, 0.34), 303),
    ]
    for idx, (label, tint_rgb, seed) in enumerate(tint_specs):
        x = pad + idx * (col_w + gap)
        draw.text((x, row2_y_label + 5), label, fill=(224, 230, 240), font=font_label)
        preview = _render_tinted_preview_tile(
            ward_img=winner_img,
            tint_rgb=tint_rgb,
            tile_w=col_w,
            tile_h=bot_h,
            seed=seed,
        )
        sheet.paste(preview, (x, row2_y_tile))
        draw.rectangle(
            [x - 1, row2_y_tile - 1, x + col_w, row2_y_tile + bot_h],
            outline=(72, 66, 56),
            width=1,
        )

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def process_candidate(
    spec: BarrierCandidateSpec,
    api_key: str,
    model_name: str,
    quality: str,
    rebuild_only: bool,
    flip_horizontal: bool,
) -> dict[str, Any]:
    """Generate (or reuse raw), post-process, and save one barrier candidate."""
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    t0 = time.perf_counter()
    model_used = "raw_cache"
    size_used = "-"

    if rebuild_only:
        if not spec.raw_path.exists():
            raise FileNotFoundError(f"Cached raw PNG not found: {spec.raw_path}")
        raw_img = Image.open(spec.raw_path).convert("RGB")
        size_used = f"{raw_img.width}x{raw_img.height}"
    else:
        raw_bytes, model_used, size_used = generate_openai_image_with_backoff(
            spec=spec,
            api_key=api_key,
            model_name=model_name,
            quality=quality,
            size=OPENAI_PORTRAIT_SIZE,
        )
        raw_img = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
        raw_img.save(spec.raw_path, format="PNG")

    final_img, pp_metrics = postprocess_barrier(raw_img, flip_horizontal=flip_horizontal)
    final_img.save(spec.processed_webp_path, format="WEBP", quality=WEBP_QUALITY, method=6)
    saved_stats = measure_saved_webp(spec.processed_webp_path)
    elapsed = round(time.perf_counter() - t0, 1)

    return {
        "candidate_id": spec.candidate_id,
        "status": "reprocessed" if rebuild_only else "generated",
        "model_used": model_used,
        "size_used": size_used,
        "elapsed_sec": elapsed,
        "pp_metrics": pp_metrics,
        **saved_stats,
    }


def _parse_id_list(values: list[str] | None) -> set[str]:
    if not values:
        return set()
    out: set[str] = set()
    for v in values:
        for part in v.split(","):
            cleaned = part.strip().lower()
            if cleaned:
                out.add(cleaned)
    return out


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate 2 luminous Xianxia Spirit-Barrier candidates via OpenAI Image API."
    )
    parser.add_argument(
        "--model",
        default=OPENAI_PRIMARY_MODEL,
        help=f"OpenAI image model (default: {OPENAI_PRIMARY_MODEL}).",
    )
    parser.add_argument(
        "--quality",
        choices=("low", "medium", "high"),
        default=OPENAI_DEFAULT_QUALITY,
        help=f"OpenAI image quality (default: {OPENAI_DEFAULT_QUALITY}).",
    )
    parser.add_argument(
        "--select",
        choices=("cand_a", "cand_b"),
        default="cand_a",
        help="Candidate to promote to assets/vfx/wards/ward_spirit_barrier.webp (default: cand_a).",
    )
    parser.add_argument(
        "--rebuild-only",
        action="store_true",
        help="Skip OpenAI API calls; reprocess cached raw PNGs, export winner, and rebuild contact sheet.",
    )
    parser.add_argument(
        "--flip-h",
        nargs="+",
        default=None,
        help="Candidate ID(s) to flip horizontally from raw PNG (e.g. --flip-h cand_a).",
    )
    args = parser.parse_args()

    flip_ids = _parse_id_list(args.flip_h)
    valid_ids = {s.candidate_id for s in CANDIDATES}
    unknown = sorted(flip_ids - valid_ids)
    if unknown:
        print(f"Unknown candidate ID(s): {', '.join(unknown)}", file=sys.stderr)
        return 2

    api_key = "" if args.rebuild_only else read_openai_api_key()
    print(
        f"Spirit-Barrier Generator (OpenAI ONLY): {len(CANDIDATES)} candidates | "
        f"model={args.model} | quality={args.quality} | select={args.select} | "
        f"rebuild_only={args.rebuild_only}",
        flush=True,
    )

    cand_stats: dict[str, dict[str, Any]] = {}
    errors: list[tuple[str, str]] = []

    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        future_map = {
            pool.submit(
                process_candidate,
                spec,
                api_key,
                args.model,
                args.quality,
                args.rebuild_only,
                spec.candidate_id in flip_ids,
            ): spec
            for spec in CANDIDATES
        }
        for fut in concurrent.futures.as_completed(future_map):
            spec = future_map[fut]
            try:
                res = fut.result()
                cand_stats[spec.candidate_id] = res
                pp = res["pp_metrics"]
                print(
                    f"[{res['status'].upper():11s}] {spec.candidate_id} | "
                    f"model={res['model_used']} ({res['size_used']}) | "
                    f"{res['width']}x{res['height']} | {res['size_kb']:5.2f} KB | "
                    f"max_border={res['max_border_rgb']} | arc_x={res['arc_cx_pct']}% | "
                    f"x={pp['x_span_pct']} y={pp['y_span_pct']} | luma={res['mean_luma']:.2f} | "
                    f"{res['elapsed_sec']}s",
                    flush=True,
                )
            except Exception as exc:
                errors.append((spec.candidate_id, str(exc)))
                print(f"[ERROR      ] {spec.candidate_id} | {exc}", file=sys.stderr, flush=True)

    if errors:
        print(f"Failed with {len(errors)} error(s).", file=sys.stderr)
        return 1

    # Promote selected winner to assets/vfx/wards/ward_spirit_barrier.webp
    winner_spec = next(s for s in CANDIDATES if s.candidate_id == args.select)
    OUTPUT_WEBP_PATH.parent.mkdir(parents=True, exist_ok=True)
    winner_img = Image.open(winner_spec.processed_webp_path).convert("RGB")
    winner_img.save(OUTPUT_WEBP_PATH, format="WEBP", quality=WEBP_QUALITY, method=6)
    final_stats = measure_saved_webp(OUTPUT_WEBP_PATH)

    sheet_path = build_contact_sheet(
        winner_id=args.select,
        cand_stats=cand_stats,
        out_path=CONTACT_SHEET_PATH,
    )

    print(
        f"\nWinner promoted -> {OUTPUT_WEBP_PATH}\n"
        f"  dims={final_stats['width']}x{final_stats['height']} | "
        f"size={final_stats['size_kb']} KB | max_border_rgb={final_stats['max_border_rgb']} | "
        f"arc_cx={final_stats['arc_cx_pct']}% | mean_luma={final_stats['mean_luma']}\n"
        f"Contact sheet -> {sheet_path}",
        flush=True,
    )
    if final_stats["max_border_rgb"] != 0:
        print(
            f"WARNING: max_border_rgb={final_stats['max_border_rgb']} (expected 0)",
            file=sys.stderr,
        )
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
