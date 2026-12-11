#!/usr/bin/env python3
"""Lane R2-Art — 3 Painted Duel Arena Backdrops + Gold-Rimmed Vermilion Seal + Crisp Faceted Rarity Gem.

Generates:
  1. 3 Painted Atmospheric Duel Arena Backdrops -> assets/art/ui_banners/arena_*.png (1280x440 RGB PNG)
     - arena_pine_ridge.png      (moonlit misty xianxia mountain pine ridge cliff terrace)
     - arena_sect_courtyard.png  (dusk carved stone sect dueling courtyard, distant lanterns & incense)
     - arena_tribulation_sky.png (dark indigo-violet heavenly tribulation summit, storm & lightning)
     Center-cropped from 1536x1024, pre-toned moody/atmospheric with subtle darkened left/right edge
     vignette so flanking fighter portraits and bright combat VFX pop cleanly at high contrast.
  2. Upgraded Gold-Rimmed Vermilion Seal -> assets/ui/ornaments/seal_vermilion.png (128x128 RGBA, $0 4x-SSAA)
     Preserves carved vermilion lacquer body & antique-gold geometric Daoist motif, wrapped in a crisp
     gleaming antique-gold outer rim bevel (#E8C670 -> #9E7632, ~5px at 128px) so it pops luminously
     on crimson-lacquer Confirm Attempt / Defy Heaven buttons (#7A1717) as well as dark rosewood (#24150E).
  3. Crisp Faceted Rarity Gem -> assets/icons/symbols/sym_rarity_gem.png (64x64 RGBA, $0 4x-SSAA)
     Faceted antique-gold diamond/lozenge jewel (#F4E2A8 -> #D4A84B -> #7C5318) with crisp dark #1A100B
     ink outline, readable cleanly even at 12x12 or 16x16 as an inventory rarity corner pip.
  4. Visual QC Contact Sheet -> production/qa/evidence/ui-ux-overnight/qc_round2_eyecandy.png

STANDING POLICY (HARD-ENFORCED):
  - Endpoint: POST https://api.openai.com/v1/images/generations
  - Model:    "gpt-image-2.6-sunburst" ONLY
  - Quality:  "low" ONLY (NEVER medium or high)
  - Size:     "1536x1024", output_format="png", background="opaque"
  - Maximum:  3 OpenAI image calls per run (~$0.033 USD total)
  - Never prints or logs OPENAI_API_KEY.
  - Raw masters saved to build/ui-eyecandy-raw/round2/ (with .gdignore).

Usage (repo root):
  python -I tools/asset-pipeline/ui/gen_round2_eyecandy.py
  python -I tools/asset-pipeline/ui/gen_round2_eyecandy.py --dry
  python -I tools/asset-pipeline/ui/gen_round2_eyecandy.py --rebuild-only
  python -I tools/asset-pipeline/ui/gen_round2_eyecandy.py --procedural-only
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import json
import math
import os
import random
import sys
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[3]
RAW_DIR = REPO_ROOT / "build" / "ui-eyecandy-raw" / "round2"
BANNERS_DIR = REPO_ROOT / "assets" / "art" / "ui_banners"
ORNAMENTS_DIR = REPO_ROOT / "assets" / "ui" / "ornaments"
SYMBOLS_DIR = REPO_ROOT / "assets" / "icons" / "symbols"
QC_OUT = REPO_ROOT / "production" / "qa" / "evidence" / "ui-ux-overnight" / "qc_round2_eyecandy.png"
RUN_LOG = RAW_DIR / "api_calls_log.jsonl"

OPENAI_URL = "https://api.openai.com/v1/images/generations"
OPENAI_MODEL = "gpt-image-2.6-sunburst"
OPENAI_QUALITY = "low"  # HARD INVARIANT: strictly "low" ONLY
OPENAI_SIZE = "1536x1024"
OPENAI_OUTPUT_FORMAT = "png"
OPENAI_BACKGROUND = "opaque"
MAX_API_CALLS = 3
EST_COST_PER_IMAGE_USD = 0.011

_PACE_LOCK = threading.Lock()
_NEXT_TS = 0.0
_LOG_LOCK = threading.Lock()
_CALL_COUNT_LOCK = threading.Lock()
_API_CALLS_MADE = 0
_MIN_INTERVAL = 0.70


# =============================================================================
# Duel Arena Backdrop Specs (3 Painted Backdrops @ 1280x440 RGB PNG)
# =============================================================================
ARENA_BACKDROP_STYLE = (
    "A breathtaking wide panoramic East Asian xianxia ink-and-mineral dueling arena backdrop painting "
    "(classical qinglu shanshui brushwork blended with refined moody dark-fantasy RPG battle stage background art): "
    "{subject}. "
    "COMPOSITION CRITICAL: Wide cinematic horizontal battle-stage composition where the flat open dueling ground "
    "spans the lower-middle band and the dramatic atmospheric horizon, sky, mist, and distant architecture span "
    "the central horizontal band (middle 52% vertically of the image), so a wide 2.9:1 horizontal center crop "
    "frames a balanced, unobstructed combat stage with deeper shadowed left and right edges framing an empty center. "
    "MOOD & LIGHTING: Pre-toned moody atmospheric low-key lighting with rich shadowed depth and subdued highlights "
    "so bright foreground spell effects and flanking fighter portraits read cleanly at high contrast. "
    "Full-bleed edge-to-edge painterly brushwork with cohesive atmospheric depth. "
    "STRICTLY FORBIDDEN: COMPLETELY EMPTY UNINHABITED STAGE — ZERO people, ZERO human figures, ZERO fighters, "
    "ZERO warriors, ZERO monks, ZERO silhouettes of people, ZERO statues of people, ZERO animals, ZERO text, "
    "ZERO letters, ZERO Chinese characters, ZERO calligraphy, ZERO red stamps, ZERO borders, ZERO frames, "
    "ZERO UI elements, ZERO health bars, ZERO watermarks."
)

ARENA_SPECS: list[dict] = [
    {
        "key": "arena_pine_ridge",
        "label": "Arena: Pine Ridge (Moonlit Night)",
        "target_size": (1280, 440),
        "crop_y": 0.48,
        "subject": (
            "a misty moonlit xianxia mountain pine ridge at night, an ancient flat weathered stone cliff terrace "
            "forming a broad empty foreground dueling platform overlooking a vast moonlit sea of clouds, gnarled "
            "dark cliffside mountain pines framing the shadowed far-left and far-right rock edges, cool indigo-teal "
            "valley mist drifting lazily across layered distant peaks bathed in faint silver moonlight under a "
            "hazy night sky"
        ),
    },
    {
        "key": "arena_sect_courtyard",
        "label": "Arena: Sect Courtyard (Dusk)",
        "target_size": (1280, 440),
        "crop_y": 0.49,
        "subject": (
            "a dusk xianxia stone dueling courtyard inside an ancient carved dark-rosewood and mineral-jade "
            "cultivation sect, broad weathered carved stone courtyard tiles forming a wide completely empty center "
            "dueling arena floor, sweeping carved rosewood pavilion colonnades and upturned dark jade-tiled roofs "
            "receding into cool twilight mist across the distant background, softly glowing distant warm amber "
            "paper lanterns (strictly blank lanterns with zero text), and shadowed antique-bronze tripod braziers "
            "near the far sides releasing thin curling wisps of incense mist"
        ),
    },
    {
        "key": "arena_tribulation_sky",
        "label": "Arena: Tribulation Sky (Storm Peak)",
        "target_size": (1280, 440),
        "crop_y": 0.44,
        "subject": (
            "a dramatic dark indigo-violet heavenly tribulation mountain peak under colossal swirling storm clouds "
            "and distant crackling golden lightning arcs across the tempestuous night sky, a broad empty weathered "
            "dark basalt stone formation platform spanning the open center dueling floor with softly glowing "
            "antique-gold abstract concentric geometric formation rings etched into the stone surface (pure geometric "
            "circles and arcs only, zero written characters or glyphs), silhouetted jagged mountain ridges in the "
            "storm-lit mist behind"
        ),
    },
]


# =============================================================================
# OpenAI Key Loader & Strictly Guarded Image API Client
# =============================================================================
def _read_dotenv_key(dotenv_path: Path) -> str:
    if not dotenv_path.exists():
        return ""
    try:
        for raw_line in dotenv_path.read_text(encoding="utf-8", errors="ignore").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k.strip() == "OPENAI_API_KEY":
                val = v.strip().strip('"').strip("'")
                if val:
                    return val
    except OSError:
        return ""
    return ""


def read_openai_api_key() -> str:
    """Read OPENAI_API_KEY from os.environ, repo .env, or Windows HKCU\\Environment. Never prints it."""
    env_val = os.environ.get("OPENAI_API_KEY", "").strip()
    if env_val:
        return env_val
    for cand in (REPO_ROOT / ".env", REPO_ROOT / ".env.local"):
        val = _read_dotenv_key(cand)
        if val:
            return val
    if sys.platform == "win32":
        try:
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as rk:
                val, _ = winreg.QueryValueEx(rk, "OPENAI_API_KEY")
                if isinstance(val, str) and val.strip():
                    return val.strip()
        except OSError:
            pass
    raise RuntimeError("OPENAI_API_KEY not found in environment, .env, or HKCU\\Environment.")


def _pace(extra_cooldown: float = 0.0) -> None:
    global _NEXT_TS
    with _PACE_LOCK:
        now = time.monotonic()
        if extra_cooldown > 0.0:
            _NEXT_TS = max(_NEXT_TS, now + extra_cooldown)
            return
        wait = max(0.0, _NEXT_TS - now)
        _NEXT_TS = max(now, _NEXT_TS) + _MIN_INTERVAL + random.uniform(0.05, 0.25)
    if wait > 0.0:
        time.sleep(wait)


def _record_call(entry: dict) -> None:
    with _LOG_LOCK:
        RAW_DIR.mkdir(parents=True, exist_ok=True)
        with open(RUN_LOG, "a", encoding="utf-8") as f:
            f.write(json.dumps(entry, ensure_ascii=False) + "\n")


def _reserve_api_call_slot() -> int:
    global _API_CALLS_MADE
    with _CALL_COUNT_LOCK:
        if _API_CALLS_MADE >= MAX_API_CALLS:
            raise RuntimeError(f"Hard cap reached: MAX_API_CALLS={MAX_API_CALLS} exceeded.")
        _API_CALLS_MADE += 1
        return _API_CALLS_MADE


def call_openai_image(api_key: str, prompt: str) -> dict:
    """Strictly invokes gpt-image-2.6-sunburst at quality='low', size='1536x1024', output_format='png', background='opaque'."""
    assert OPENAI_MODEL == "gpt-image-2.6-sunburst", f"Forbidden model: {OPENAI_MODEL}"
    assert OPENAI_QUALITY == "low", f"Forbidden quality: {OPENAI_QUALITY}"
    assert OPENAI_SIZE == "1536x1024", f"Forbidden size: {OPENAI_SIZE}"

    include_extra_opts = True
    last_err = ""
    for attempt in range(4):
        _pace()
        body_dict: dict[str, object] = {
            "model": OPENAI_MODEL,
            "prompt": prompt,
            "size": OPENAI_SIZE,
            "quality": OPENAI_QUALITY,
            "n": 1,
        }
        if include_extra_opts:
            body_dict["output_format"] = OPENAI_OUTPUT_FORMAT
            body_dict["background"] = OPENAI_BACKGROUND

        payload = json.dumps(body_dict).encode("utf-8")
        req = urllib.request.Request(
            OPENAI_URL,
            data=payload,
            method="POST",
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
                "Accept": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=240) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            body = ""
            try:
                body = e.read().decode("utf-8", errors="replace")[:400]
            except Exception:
                pass
            last_err = f"HTTP {e.code}: {body}"
            if e.code == 400 and include_extra_opts and ("output_format" in body or "background" in body):
                include_extra_opts = False
                continue
            if e.code in (429, 500, 502, 503, 504) and attempt < 3:
                backoff = min(45.0, (6.0 * (2**attempt)) + random.uniform(1.0, 3.0))
                _pace(extra_cooldown=backoff * 0.5)
                time.sleep(backoff)
                continue
            raise RuntimeError(last_err) from e
        except Exception as e:
            last_err = str(e)
            if attempt < 3:
                time.sleep(5.0 * (attempt + 1))
                continue
            raise RuntimeError(last_err) from e
    raise RuntimeError(last_err or "Unknown OpenAI error")


def ensure_raw_dir() -> None:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    gdignore = RAW_DIR / ".gdignore"
    if not gdignore.exists():
        gdignore.write_text("", encoding="utf-8")


def build_arena_prompt(spec: dict) -> str:
    return ARENA_BACKDROP_STYLE.format(subject=spec["subject"])


def generate_one_arena(spec: dict, api_key: str, force: bool = False) -> tuple[str, str, dict]:
    key = spec["key"]
    raw_path = RAW_DIR / f"{key}.png"
    if raw_path.exists() and not force:
        return key, "skip", {}

    slot = _reserve_api_call_slot()
    prompt = build_arena_prompt(spec)
    t0 = time.time()
    resp = call_openai_image(api_key, prompt)
    elapsed = round(time.time() - t0, 2)

    data_list = resp.get("data") or []
    if not data_list:
        raise RuntimeError(f"Empty data list returned for {key}")
    first = data_list[0]
    if first.get("b64_json"):
        img_bytes = base64.b64decode(first["b64_json"])
    elif first.get("url"):
        with urllib.request.urlopen(first["url"], timeout=120) as dl:
            img_bytes = dl.read()
    else:
        raise RuntimeError(f"Response missing b64_json and url for {key}")

    ensure_raw_dir()
    raw_path.write_bytes(img_bytes)
    usage = resp.get("usage") or {}
    meta = {
        "key": key,
        "slot": slot,
        "model": OPENAI_MODEL,
        "quality": OPENAI_QUALITY,
        "size": OPENAI_SIZE,
        "output_format": OPENAI_OUTPUT_FORMAT,
        "background": OPENAI_BACKGROUND,
        "target_size": list(spec["target_size"]),
        "elapsed_sec": elapsed,
        "usage": usage,
        "est_cost_usd": EST_COST_PER_IMAGE_USD,
        "prompt": prompt,
        "ts": time.strftime("%Y-%m-%dT%H:%M:%S"),
    }
    (RAW_DIR / f"{key}-meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    _record_call(
        {
            "key": key,
            "slot": slot,
            "model": OPENAI_MODEL,
            "quality": OPENAI_QUALITY,
            "size": OPENAI_SIZE,
            "est_cost_usd": EST_COST_PER_IMAGE_USD,
            "usage": usage,
            "ts": meta["ts"],
        }
    )
    return key, "ok", meta


# =============================================================================
# Shared Math / Shading / SSAA Utilities
# =============================================================================
def _hex_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)], dtype=np.float32)


def _smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / max(edge1 - edge0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _fbm_noise(size: int, seed: int, octaves: list[tuple[float, float]]) -> np.ndarray:
    """Deterministic smooth 2D fractal noise via FFT spectrum in [0, 1]."""
    rng = np.random.default_rng(seed)
    fx = np.fft.fftfreq(size)[None, :]
    fy = np.fft.fftfreq(size)[:, None]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1.0
    acc = np.zeros((size, size), dtype=np.float32)
    total_w = 0.0
    for power, weight in octaves:
        spec = (rng.normal(size=(size, size)) + 1j * rng.normal(size=(size, size))) / (f**power)
        spec[0, 0] = 0.0
        layer = np.real(np.fft.ifft2(spec)).astype(np.float32)
        layer -= layer.min()
        layer /= max(float(layer.max()), 1e-6)
        acc += layer * weight
        total_w += weight
    acc /= max(total_w, 1e-6)
    return acc


def _compute_shading(
    height: np.ndarray,
    light_dir: tuple[float, float, float] = (-0.58, -0.62, 0.53),
    spec_power: float = 28.0,
) -> tuple[np.ndarray, np.ndarray]:
    """Compute diffuse Lambertian and Blinn-Phong specular from a 2D scalar heightfield."""
    gy, gx = np.gradient(height)
    nx = -gx
    ny = -gy
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nx *= inv_len
    ny *= inv_len
    nz *= inv_len

    lx, ly, lz = light_dir
    l_norm = math.sqrt(lx * lx + ly * ly + lz * lz)
    lx, ly, lz = lx / l_norm, ly / l_norm, lz / l_norm

    diffuse = np.clip(nx * lx + ny * ly + nz * lz, 0.0, 1.0)
    hx, hy, hz = lx, ly, lz + 1.0
    h_norm = math.sqrt(hx * hx + hy * hy + hz * hz)
    hx, hy, hz = hx / h_norm, hy / h_norm, hz / h_norm
    spec = np.clip(nx * hx + ny * hy + nz * hz, 0.0, 1.0) ** spec_power
    return diffuse, spec


def _finalize_ssaa_rgba(rgba_hi: np.ndarray, target_size: tuple[int, int], border_pad: int = 2) -> np.ndarray:
    """Premultiplied-safe Lanczos downsample from 4x SSAA and strictly zero outer border_pad px alpha."""
    f = rgba_hi.astype(np.float32)
    a = f[..., 3:4] / 255.0
    pm = np.concatenate([f[..., :3] * a, f[..., 3:4]], axis=-1)

    tw, th = target_size
    ch_imgs = [
        Image.fromarray(np.clip(np.round(pm[..., c]), 0, 255).astype(np.uint8), mode="L").resize((tw, th), Image.LANCZOS)
        for c in range(4)
    ]
    ds = np.stack([np.asarray(ci, dtype=np.float32) for ci in ch_imgs], axis=-1)
    da = ds[..., 3:4]
    safe_a = np.maximum(da, 1.0)
    rgb = np.where(da > 0.5, np.clip(ds[..., :3] * 255.0 / safe_a, 0.0, 255.0), 0.0)
    out = np.concatenate([rgb, np.clip(da, 0.0, 255.0)], axis=-1)
    out = np.round(out).astype(np.uint8)

    if border_pad > 0:
        out[:border_pad, :, 3] = 0
        out[-border_pad:, :, 3] = 0
        out[:, :border_pad, 3] = 0
        out[:, -border_pad:, 3] = 0
    out[out[..., 3] == 0, :3] = 0
    return out


def _border_max_alpha(arr: np.ndarray, width: int = 2) -> int:
    a = arr[..., 3]
    return int(max(a[:width, :].max(), a[-width:, :].max(), a[:, :width].max(), a[:, -width:].max()))


# =============================================================================
# Arena Backdrop Crop + Atmospheric Pre-Tone & Flanking Edge Vignette
# =============================================================================
def process_arena_backdrop(spec: dict, crop_y_override: float | None = None) -> dict:
    """Center-crop 1536x1024 master to 1280x440 RGB PNG with moody atmospheric tone and
    subtle darkened left/right edge vignette so flanking fighter portraits & combat VFX pop.
    """
    key = spec["key"]
    tw, th = spec["target_size"]
    crop_y = spec["crop_y"] if crop_y_override is None else crop_y_override

    raw_path = RAW_DIR / f"{key}.png"
    if not raw_path.exists():
        raise FileNotFoundError(f"Missing raw master: {raw_path}")

    im = Image.open(raw_path).convert("RGB")
    sw, sh = im.size
    target_ar = tw / th
    src_ar = sw / sh

    if src_ar < target_ar:
        crop_w = sw
        crop_h = int(round(sw / target_ar))
        y_center = int(round(sh * crop_y))
        y0 = max(0, min(sh - crop_h, y_center - crop_h // 2))
        box = (0, y0, crop_w, y0 + crop_h)
    else:
        crop_h = sh
        crop_w = int(round(sh * target_ar))
        x0 = max(0, (sw - crop_w) // 2)
        box = (x0, 0, x0 + crop_w, crop_h)

    cropped = im.crop(box)
    resized = cropped.resize((tw, th), Image.LANCZOS)

    arr = np.asarray(resized, dtype=np.float32) / 255.0

    # 1. Subtle moody atmospheric pre-toning (keeps painterly color richness while preventing
    #    over-bright midtones/highlights from competing with bright foreground combat VFX)
    arr = np.power(np.clip(arr, 0.0, 1.0), 1.12) * 0.88

    # Soft highlight rolloff above 0.72 so lanterns/moon/lightning glow without harsh white clipping
    arr = np.where(arr > 0.72, 0.72 + (arr - 0.72) * 0.55, arr)

    # 2. Subtle darkened left/right flanking edge vignette + soft top/bottom grounding
    yy, xx = np.mgrid[0:th, 0:tw].astype(np.float32)
    ax = np.abs((xx - (tw - 1) * 0.5) / (tw * 0.5))  # 0 at center, 1 at left/right edges
    ay = np.abs((yy - (th - 1) * 0.5) / (th * 0.5))  # 0 at center, 1 at top/bottom edges

    # Flanking zones (outer ~30% on each side) darken smoothly down to ~0.46 at edge
    lr_vig = 1.0 - 0.54 * _smoothstep(0.42, 1.0, ax)
    # Soft top/bottom edge grounding down to ~0.78 so arena settles cleanly inside dark UI frames
    tb_vig = 1.0 - 0.22 * _smoothstep(0.62, 1.0, ay)
    vig = lr_vig * tb_vig

    # Apply vignette with slight atmospheric shadow cool-darkness preservation
    toned = arr * vig[..., None]
    out_u8 = np.clip(np.round(toned * 255.0), 0, 255).astype(np.uint8)

    BANNERS_DIR.mkdir(parents=True, exist_ok=True)
    dst_path = BANNERS_DIR / f"{key}.png"
    Image.fromarray(out_u8, mode="RGB").save(dst_path, format="PNG", optimize=True)

    # Compute luminance stats for verification
    lum = 0.2126 * out_u8[..., 0] + 0.7152 * out_u8[..., 1] + 0.0722 * out_u8[..., 2]
    center_lum = float(lum[:, int(tw * 0.30): int(tw * 0.70)].mean())
    edge_lum = float(np.concatenate([lum[:, : int(tw * 0.14)], lum[:, int(tw * 0.86):]], axis=1).mean())

    return {
        "key": key,
        "path": str(dst_path),
        "raw_size": [sw, sh],
        "crop_box": list(box),
        "size": [tw, th],
        "center_lum": round(center_lum, 1),
        "edge_lum": round(edge_lum, 1),
    }


# =============================================================================
# $0 Procedural 4x-SSAA Ornament 1: Upgraded Gold-Rimmed Vermilion Seal (128x128)
# =============================================================================
def generate_seal_vermilion_gold_rimmed() -> dict:
    """Upgraded carved rounded-square Chinese vermilion cinnabar lacquer seal wrapped in a crisp
    gleaming antique-gold outer rim bevel (#E8C670 -> #9E7632, ~5px at 128px) so it pops luminously
    even on top of crimson-lacquer Confirm Attempt / Defy Heaven buttons (#7A1717).
    128x128 RGBA via 4x SSAA (512x512). Asserts border2px_alpha == 0.
    """
    N = 512
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    cx = cy = (N - 1) * 0.5
    ux = (xx - cx) / (N * 0.5)  # [-1, 1]
    uy = (yy - cy) / (N * 0.5)
    theta = np.arctan2(uy, ux)

    noise_hi = _fbm_noise(N, seed=10101, octaves=[(1.8, 0.55), (0.9, 0.30), (0.45, 0.15)])
    noise_chip = _fbm_noise(N, seed=10102, octaves=[(1.1, 0.6), (0.5, 0.4)])
    noise_metal = _fbm_noise(N, seed=10109, octaves=[(2.2, 0.5), (1.0, 0.35), (0.45, 0.15)])

    # Refined subtle hand-forged bezel contour wobble (keeps authentic seal character while keeping gold bevel crisp)
    edge_wobble = (
        0.0038 * np.sin(theta * 5.0 + 0.6)
        + 0.0024 * np.cos(theta * 9.0 - 0.9)
        + 0.0016 * np.sin(theta * 15.0 + 1.4)
        + (noise_chip - 0.5) * 0.0065
    )

    # Rounded-square SDF: half-extent b = 0.85 (~9.5px margin at 128px -> border2px_alpha == 0)
    b = 0.85
    r_corner = 0.25
    qx = np.abs(ux) - (b - r_corner)
    qy = np.abs(uy) - (b - r_corner)
    outside = np.sqrt(np.maximum(qx, 0.0) ** 2 + np.maximum(qy, 0.0) ** 2)
    inside = np.minimum(np.maximum(qx, qy), 0.0)
    sdf = outside + inside - r_corner + edge_wobble

    # Crisp antialiased silhouette alpha
    alpha = 1.0 - _smoothstep(-0.006, 0.006, sdf)

    # --- Gleaming Antique-Gold Outer Rim Bevel (~5px at 128px = ~20.5px at 512px -> 0.080 SDF width) ---
    # Outer dark-bronze hairline: sdf in [-0.011, 0.000] (~0.7px at 128px)
    # Gold bevel band:            sdf in [-0.092, -0.011] (~5.2px at 128px)
    # Recessed bezel channel:     sdf in [-0.106, -0.088] (~1.1px shadow seam)
    # Vermilion lacquer body:     sdf < -0.094
    gold_rim_mask = _smoothstep(-0.098, -0.086, sdf) * (1.0 - _smoothstep(-0.011, -0.002, sdf))
    outer_hairline = _smoothstep(-0.014, -0.004, sdf) * (1.0 - _smoothstep(0.000, 0.006, sdf))

    # Sculpted bevel dome height across the gold rim (peaks cleanly at sdf = -0.050)
    bevel_u = np.clip((sdf - (-0.094)) / (0.084), 0.0, 1.0)  # 0 at inner edge, 1 at outer edge
    bevel_dome = np.maximum(np.sin(bevel_u * math.pi), 0.0) ** 0.72
    # Crisp inner step-down from gold bezel into carved cinnabar lacquer tablet
    inner_lacquer_dish = 1.0 - _smoothstep(-0.155, -0.105, sdf)
    bezel_seam_ao = np.exp(-((sdf - (-0.098)) / 0.015) ** 2)

    height = (
        22.0 * (1.0 - _smoothstep(-0.015, 0.005, sdf))
        + 19.0 * bevel_dome * gold_rim_mask
        - 7.5 * inner_lacquer_dish
        + (noise_hi - 0.5) * 2.0 * (1.0 - gold_rim_mask)
        + (noise_metal - 0.5) * 0.8 * gold_rim_mask
    )

    # --- Pure abstract Daoist geometric seal-script ornament (NO readable text/CJK) ---
    orn_img = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(orn_img)

    # 1. Inner engraved rounded-square border rule (inset nicely inside the vermilion lacquer body)
    m1 = 110
    d.rounded_rectangle((m1, m1, N - 1 - m1, N - 1 - m1), radius=40, outline=255, width=10)
    # 2. Inner fine parallel double border
    m2 = 131
    d.rounded_rectangle((m2, m2, N - 1 - m2, N - 1 - m2), radius=28, outline=220, width=5)

    # 3. Four symmetrical corner Chinese key-fret (huiwen) spirals — 100% pure geometry
    def draw_corner_fret(sx: int, sy: int) -> None:
        pts = [
            (0, 0),
            (50, 0),
            (50, 32),
            (20, 32),
            (20, 17),
            (35, 17),
        ]
        c_f = N * 0.5
        base = c_f - (m2 + 17)
        poly = [(c_f + sx * (base - px), c_f + sy * (base - py)) for (px, py) in pts]
        d.line(poly, fill=245, width=8, joint="curve")
        poly2 = [(c_f + sx * (base - py), c_f + sy * (base - px)) for (px, py) in pts]
        d.line(poly2, fill=245, width=8, joint="curve")

    for sx in (-1, 1):
        for sy in (-1, 1):
            draw_corner_fret(sx, sy)

    # 4. Cardinal Daoist cloud-bracket bars linking outer inner-frame to center
    c = N // 2
    for angle_deg in (0, 90, 180, 270):
        ang = math.radians(angle_deg)
        ca, sa = math.cos(ang), math.sin(ang)
        p0 = (c + ca * 62, c + sa * 62)
        p1 = (c + ca * 109, c + sa * 109)
        d.line([p0, p1], fill=255, width=9)
        tx, ty = -sa, ca
        c_mid = (c + ca * 90, c + sa * 90)
        d.line(
            [(c_mid[0] - tx * 26, c_mid[1] - ty * 26), (c_mid[0] + tx * 26, c_mid[1] + ty * 26)],
            fill=245,
            width=7,
        )
        for sgn in (-1, 1):
            e0 = (c_mid[0] + sgn * tx * 26, c_mid[1] + sgn * ty * 26)
            e1 = (e0[0] - ca * 13, e0[1] - sa * 13)
            d.line([e0, e1], fill=235, width=6)

    # 5. Central symmetrical Daoist octagonal lotus-diamond knot
    oct_pts = []
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        oct_pts.append((c + math.cos(a) * 63, c + math.sin(a) * 63))
    d.polygon(oct_pts, outline=255, width=9)

    dia_pts = [(c, c - 42), (c + 42, c), (c, c + 42), (c - 42, c)]
    d.polygon(dia_pts, outline=255, width=8)

    sq_r = 29
    d.rectangle((c - sq_r, c - sq_r, c + sq_r, c + sq_r), outline=245, width=7)
    d.ellipse((c - 12, c - 12, c + 12, c + 12), fill=255)

    orn_mask = np.asarray(orn_img, dtype=np.float32) / 255.0
    orn_soft = np.asarray(orn_img.filter(ImageFilter.GaussianBlur(radius=1.6)), dtype=np.float32) / 255.0
    height += orn_soft * 9.5

    diffuse, spec = _compute_shading(height, light_dir=(-0.56, -0.60, 0.57), spec_power=26.0)
    # Secondary gentle bounce light from lower-right so the gold bezel glows around ALL 4 sides
    diffuse_bounce, spec_bounce = _compute_shading(height, light_dir=(0.48, 0.52, 0.70), spec_power=18.0)

    # --- 1. Carved Vermilion Cinnabar Lacquer Body ---
    c_mid = _hex_rgb("#8E1E1E")
    c_hi = _hex_rgb("#C4342F")
    c_rim = _hex_rgb("#D6483A")
    lacquer_rim = _smoothstep(-0.18, -0.10, sdf) * (1.0 - gold_rim_mask)
    grain_t = np.clip(0.36 + 0.46 * noise_hi + 0.18 * lacquer_rim, 0.0, 1.0)
    lacquer = c_mid[None, None, :] * (1.0 - grain_t[..., None]) + c_hi[None, None, :] * grain_t[..., None]
    lacquer = np.where(lacquer_rim[..., None] > 0.3, lacquer * 0.85 + c_rim[None, None, :] * 0.15, lacquer)

    lit = (
        lacquer * (0.50 + 0.70 * diffuse[..., None])
        + np.array([255.0, 215.0, 190.0], dtype=np.float32) * (spec[..., None] * 0.28)
    )

    # Dark recessed channel AO right inside the gold bezel rim + around gold inlay
    lit *= (1.0 - 0.52 * bezel_seam_ao[..., None] * (1.0 - gold_rim_mask[..., None]))
    orn_halo = np.asarray(orn_img.filter(ImageFilter.GaussianBlur(radius=3.5)), dtype=np.float32) / 255.0
    ao_ring = np.clip(orn_halo - orn_mask, 0.0, 1.0)
    lit *= (1.0 - 0.46 * ao_ring[..., None])

    # --- 2. Inner Antique-Gold Daoist Motif ---
    g_dark = _hex_rgb("#7A5922")
    g_mid = _hex_rgb("#C9A25A")
    g_hi = _hex_rgb("#F4DD9A")
    gold_inlay = (
        g_dark[None, None, :] * (1.0 - diffuse[..., None]) * 0.58
        + g_mid[None, None, :] * (0.42 + 0.58 * diffuse[..., None])
        + g_hi[None, None, :] * (spec[..., None] * 0.88)
    )
    rgb = lit * (1.0 - orn_mask[..., None]) + gold_inlay * orn_mask[..., None]

    # --- 3. Gleaming Antique-Gold Outer Rim Bevel (#E8C670 -> #9E7632) ---
    rim_shadow = _hex_rgb("#9E7632")
    rim_mid = _hex_rgb("#C99E48")
    rim_bright = _hex_rgb("#E8C670")
    rim_spec_c = _hex_rgb("#FFF0B8")
    rim_dark_edge = _hex_rgb("#3A240E")

    # Directional metallic sheen gradient across the seal (top-left bright #E8C670, bottom-right rich #9E7632)
    diag_t = np.clip(0.52 - 0.42 * ux - 0.42 * uy, 0.0, 1.0)
    # Sculpted 3D metallic bevel lighting: distinct outer/inner slope contrast around crown ridge
    bevel_lit = np.clip(
        0.38 * diag_t + 0.48 * diffuse + 0.14 * diffuse_bounce,
        0.0,
        1.0,
    )
    # Two-stop antique-gold ramp (#9E7632 -> #C99E48 -> #E8C670) for rich gold saturation
    gold_lo = rim_shadow[None, None, :] * (1.0 - np.clip(bevel_lit * 2.0, 0.0, 1.0)[..., None]) + rim_mid[None, None, :] * np.clip(bevel_lit * 2.0, 0.0, 1.0)[..., None]
    gold_hi = rim_mid[None, None, :] * (1.0 - np.clip((bevel_lit - 0.5) * 2.0, 0.0, 1.0)[..., None]) + rim_bright[None, None, :] * np.clip((bevel_lit - 0.5) * 2.0, 0.0, 1.0)[..., None]
    gold_base = np.where(bevel_lit[..., None] < 0.5, gold_lo, gold_hi)

    # Crisp narrow specular crown ridge along the bevel crest
    crown_ridge = np.exp(-((bevel_u - 0.52) / 0.15) ** 2)
    spec_strength = np.clip(spec * 0.80 + spec_bounce * 0.22 + crown_ridge * (0.14 + 0.30 * diag_t), 0.0, 0.58)
    gold_bevel = gold_base * (1.0 - spec_strength[..., None]) + rim_spec_c[None, None, :] * spec_strength[..., None]
    # Subtle brushed metallic micro-variation
    gold_bevel *= (0.96 + 0.08 * noise_metal[..., None])

    # Composite gleaming gold outer bevel cleanly over outer rim
    rgb = rgb * (1.0 - gold_rim_mask[..., None]) + gold_bevel * gold_rim_mask[..., None]

    # Whisper-thin crisp dark-bronze outer contour (~0.7px at 128px) so silhouette stays surgical on parchment too
    rgb = rgb * (1.0 - 0.78 * outer_hairline[..., None]) + rim_dark_edge[None, None, :] * (0.78 * outer_hairline[..., None])

    rgba_hi = np.dstack([np.clip(rgb, 0.0, 255.0), np.clip(alpha * 255.0, 0.0, 255.0)])
    out = _finalize_ssaa_rgba(rgba_hi, (128, 128), border_pad=2)

    b2 = _border_max_alpha(out, 2)
    assert b2 == 0, f"seal_vermilion border2px_alpha expected 0, got {b2}"

    ORNAMENTS_DIR.mkdir(parents=True, exist_ok=True)
    dst = ORNAMENTS_DIR / "seal_vermilion.png"
    Image.fromarray(out, mode="RGBA").save(dst, optimize=True)
    return {
        "name": "seal_vermilion",
        "path": str(dst),
        "size": [128, 128],
        "border2px_alpha": b2,
        "max_alpha": int(out[..., 3].max()),
    }


# =============================================================================
# $0 Procedural 4x-SSAA Symbol: Crisp Faceted Rarity Gem (64x64 RGBA)
# =============================================================================
def _sd_diamond(ux: np.ndarray, uy: np.ndarray, rx: float, ry: float) -> np.ndarray:
    """Exact Euclidean signed distance field of a diamond (lozenge) with half-axes (rx, ry)."""
    px = np.abs(ux)
    py = np.abs(uy)
    # Segment from A=(0, ry) to B=(rx, 0)
    ax, ay = 0.0, ry
    bx, by = rx, 0.0
    abx, aby = bx - ax, by - ay
    ab_len2 = abx * abx + aby * aby
    t = np.clip(((px - ax) * abx + (py - ay) * aby) / ab_len2, 0.0, 1.0)
    cx = ax + t * abx
    cy = ay + t * aby
    dist = np.sqrt((px - cx) ** 2 + (py - cy) ** 2)
    # Sign: negative inside (px/rx + py/ry < 1), positive outside
    sign = np.where((px / rx + py / ry) <= 1.0, -1.0, 1.0)
    return dist * sign


def generate_sym_rarity_gem() -> dict:
    """Crisp faceted antique-gold diamond/lozenge jewel emblem (64x64 RGBA via 4x SSAA 256x256).
    Palette: #F4E2A8 specular highlight -> #D4A84B antique gold -> #7C5318 shadow,
    crisp dark #1A100B ink outline, border2px_alpha == 0. Designed to read cleanly at 12x12 and 16x16.
    """
    N = 256
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    c = (N - 1) * 0.5
    ux = (xx - c) / (N * 0.5)  # [-1, 1]
    uy = (yy - c) / (N * 0.5)

    # Outer jewel half-axes (~3.8px clear margin at 64px so border2px_alpha == 0 naturally and 12px/16px pips stay bold)
    rx = 0.74
    ry = 0.88

    # Exact Euclidean SDF with tiny corner fillet (0.022) so the ink tips stay crisp yet never needle-aliased
    sdf_out = _sd_diamond(ux, uy, rx, ry) - 0.022
    alpha = 1.0 - _smoothstep(-0.010, 0.010, sdf_out)

    # Crisp dark #1A100B ink outline (~3.6px at 64px = ~14.4px at 256px -> 0.112 normalized width)
    outline_w = 0.112
    sdf_gem = sdf_out + outline_w  # <= 0 inside the faceted gold jewel
    gem_mask = 1.0 - _smoothstep(-0.010, 0.010, sdf_gem)

    # Inner table facet lozenge (scaled ~0.46 of inner jewel)
    rx_in = rx - outline_w * 1.15
    ry_in = ry - outline_w * 1.15
    sdf_table = _sd_diamond(ux, uy, rx_in * 0.46, ry_in * 0.46) - 0.005
    table_mask = 1.0 - _smoothstep(-0.010, 0.010, sdf_table)

    # Palette anchors matching spec exactly
    c_ink = _hex_rgb("#1A100B")
    c_spec_peak = _hex_rgb("#FFF8DC")
    c_spec = _hex_rgb("#F4E2A8")
    c_gold_hi = _hex_rgb("#E5C068")
    c_gold = _hex_rgb("#D4A84B")
    c_gold_warm = _hex_rgb("#B88930")
    c_shadow = _hex_rgb("#7C5318")
    c_deep = _hex_rgb("#5A390E")

    # Normalized local coords inside the jewel for directional facet gradients
    nx_u = np.clip(ux / max(rx_in, 1e-4), -1.0, 1.0)
    ny_u = np.clip(uy / max(ry_in, 1e-4), -1.0, 1.0)
    # Radial progression from center (0) to outer gem rim (1)
    rad_d = np.clip(np.abs(ux) / rx_in + np.abs(uy) / ry_in, 0.0, 1.0)

    # 4 crisp quadrant bevel facets (NW, NE, SW, SE) with distinct plane luminance so cut reads even at 12x12!
    # 1. NW (top-left): bright specular catchlight facet (#F4E2A8 -> #FFF8DC near top ridge)
    t_nw = np.clip(0.50 - 0.35 * nx_u - 0.45 * ny_u, 0.0, 1.0)
    col_nw = c_gold_hi[None, None, :] * (1.0 - t_nw[..., None]) + c_spec_peak[None, None, :] * t_nw[..., None]

    # 2. NE (top-right): gleaming burnished antique gold (#D4A84B -> #E5C068 near top)
    t_ne = np.clip(0.65 - 0.45 * nx_u - 0.35 * ny_u, 0.0, 1.0)
    col_ne = c_gold_warm[None, None, :] * (1.0 - t_ne[..., None]) + c_gold_hi[None, None, :] * t_ne[..., None]

    # 3. SW (bottom-left): rich antique gold (#D4A84B -> #9B6C20 toward bottom)
    t_sw = np.clip(0.55 - 0.35 * nx_u - 0.45 * ny_u, 0.0, 1.0)
    col_sw = c_shadow[None, None, :] * (1.0 - t_sw[..., None]) + c_gold[None, None, :] * t_sw[..., None]

    # 4. SE (bottom-right): deep shadow bronze (#7C5318 -> #5A390E) with subtle internal jewel bounce near outer tip
    t_se = np.clip(0.42 + 0.35 * rad_d - 0.20 * nx_u, 0.0, 1.0)
    col_se = c_deep[None, None, :] * (1.0 - t_se[..., None]) + c_shadow[None, None, :] * t_se[..., None]
    # Tiny warm golden internal refraction flash along lower SE edge so it sparkles like a jewel, not flat brown
    refract = np.exp(-((rad_d - 0.80) / 0.14) ** 2) * _smoothstep(0.05, 0.45, nx_u) * _smoothstep(0.05, 0.45, ny_u)
    col_se = col_se * (1.0 - 0.38 * refract[..., None]) + c_gold[None, None, :] * (0.38 * refract[..., None])

    # Crisp antialiased quadrant masks along ux=0 and uy=0 axes
    m_right = _smoothstep(-0.012, 0.012, ux)
    m_bot = _smoothstep(-0.012, 0.012, uy)
    top_col = col_nw * (1.0 - m_right[..., None]) + col_ne * m_right[..., None]
    bot_col = col_sw * (1.0 - m_right[..., None]) + col_se * m_right[..., None]
    bevel_col = top_col * (1.0 - m_bot[..., None]) + bot_col * m_bot[..., None]

    # Crisp diagonal/axis facet ridge lines separating the 4 crown facets
    ridge_v = np.exp(-(ux / 0.020) ** 2) * (1.0 - table_mask)
    ridge_h = np.exp(-(uy / 0.020) ** 2) * (1.0 - table_mask)
    # Upper vertical & left horizontal ridges catch bright specular; lower & right ridges catch warm dark edge
    bright_ridge = np.clip(
        ridge_v * (1.0 - m_bot) * 0.72 + ridge_h * (1.0 - m_right) * 0.55,
        0.0,
        1.0,
    )
    dark_ridge = np.clip(
        ridge_v * m_bot * 0.42 + ridge_h * m_right * 0.35,
        0.0,
        1.0,
    )
    bevel_col = bevel_col * (1.0 - bright_ridge[..., None]) + c_spec_peak[None, None, :] * bright_ridge[..., None]
    bevel_col = bevel_col * (1.0 - dark_ridge[..., None]) + c_deep[None, None, :] * dark_ridge[..., None]

    # Central elevated table facet (luminous antique-gold-to-champagne specular core)
    t_tab = np.clip(0.46 - 0.88 * nx_u - 0.92 * ny_u, 0.0, 1.0)
    table_col = c_gold_warm[None, None, :] * (1.0 - t_tab[..., None]) + c_spec[None, None, :] * t_tab[..., None]
    # Crisp bright catchlight band along upper-left edge & dark cut edge along lower-right of central table
    tab_rim = np.exp(-((sdf_table + 0.010) / 0.020) ** 2)
    tab_nw_rim = tab_rim * (1.0 - m_right * 0.75) * (1.0 - m_bot * 0.75)
    tab_se_rim = tab_rim * m_right * m_bot
    table_col = table_col * (1.0 - 0.78 * tab_nw_rim[..., None]) + c_spec_peak[None, None, :] * (0.78 * tab_nw_rim[..., None])
    table_col = table_col * (1.0 - 0.52 * tab_se_rim[..., None]) + c_shadow[None, None, :] * (0.52 * tab_se_rim[..., None])

    # Subtle pinpoint specular star glint inside upper-left of the table facet
    glint_r = np.sqrt(((ux + 0.065) / 0.11) ** 2 + ((uy + 0.095) / 0.11) ** 2)
    glint = np.exp(-(glint_r ** 2) * 2.2) * table_mask
    table_col = table_col * (1.0 - 0.75 * glint[..., None]) + c_spec_peak[None, None, :] * (0.75 * glint[..., None])

    gem_col = bevel_col * (1.0 - table_mask[..., None]) + table_col * table_mask[..., None]

    # Inner dark hairline rim right against the #1A100B ink outline for crisp bevel depth
    inner_bevel_lip = np.exp(-((sdf_gem + 0.018) / 0.022) ** 2) * gem_mask
    # Catchlight along NW inner edge, dark bevel along SE inner edge
    gem_col = gem_col * (1.0 - 0.32 * inner_bevel_lip[..., None] * m_right[..., None] * m_bot[..., None])

    # Composite jewel body inside the crisp #1A100B ink outline
    rgb = c_ink[None, None, :] * (1.0 - gem_mask[..., None]) + gem_col * gem_mask[..., None]

    rgba_hi = np.dstack([np.clip(rgb, 0.0, 255.0), np.clip(alpha * 255.0, 0.0, 255.0)])
    out = _finalize_ssaa_rgba(rgba_hi, (64, 64), border_pad=2)

    b2 = _border_max_alpha(out, 2)
    assert b2 == 0, f"sym_rarity_gem border2px_alpha expected 0, got {b2}"

    SYMBOLS_DIR.mkdir(parents=True, exist_ok=True)
    dst = SYMBOLS_DIR / "sym_rarity_gem.png"
    Image.fromarray(out, mode="RGBA").save(dst, optimize=True)
    return {
        "name": "sym_rarity_gem",
        "path": str(dst),
        "size": [64, 64],
        "border2px_alpha": b2,
        "max_alpha": int(out[..., 3].max()),
    }


def build_all_procedural() -> list[dict]:
    return [
        generate_seal_vermilion_gold_rimmed(),
        generate_sym_rarity_gem(),
    ]


# =============================================================================
# Visual QC Contact Sheet
# =============================================================================
def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for cand in (
        REPO_ROOT / "assets" / "fonts" / "Literata-Variable.ttf",
        Path("C:/Windows/Fonts/segoeui.ttf"),
        Path("C:/Windows/Fonts/arial.ttf"),
    ):
        if cand.exists():
            try:
                return ImageFont.truetype(str(cand), size)
            except Exception:
                pass
    return ImageFont.load_default()


def build_qc_sheet() -> Path:
    """Build visual QC contact sheet showing:
    1. All 3 arena backdrops (1:1 aspect ratio + 50% darkened preview side-by-side)
    2. Upgraded seal_vermilion.png on crimson button #7A1717, dark rosewood #24150E, and parchment #E3D4AE
    3. New sym_rarity_gem.png at 48px, 24px, 16px, and 12px on dark & parchment (+ 64px native & slot pip preview)
    """
    BG = (18, 12, 9, 255)
    ROSEWOOD = (0x24, 0x15, 0x0E, 255)
    CRIMSON_BTN = (0x7A, 0x17, 0x17, 255)
    CRIMSON_BORDER = (0xC9, 0xA2, 0x5A, 255)
    SLOT_DARK = (0x16, 0x10, 0x0C, 255)
    PARCHMENT = (0xE3, 0xD4, 0xAE, 255)
    BRASS = (0xC9, 0xA2, 0x5A, 255)
    BONE = (0xE8, 0xD9, 0xB5, 255)
    INK = (0x2B, 0x21, 0x18, 255)
    CARD_FOOTER = (32, 20, 14, 255)

    W = 1980
    H = 1760
    canvas = Image.new("RGBA", (W, H), BG)
    draw = ImageDraw.Draw(canvas)

    f_title = _load_font(28)
    f_sec = _load_font(20)
    f_btn = _load_font(17)
    f_sm = _load_font(13)
    f_xs = _load_font(11)

    draw.text(
        (28, 18),
        "LANE R2-ART VISUAL QC — 3 Painted Duel Arena Backdrops (1280x440) + Gold-Rimmed Vermilion Seal + Faceted Rarity Gem",
        fill=BRASS,
        font=f_title,
    )

    y = 66
    # --- Section 1: 3 Painted Arena Backdrops (Left: 1:1 Aspect, Right: 50% Darkened Preview) ---
    draw.text(
        (28, y),
        "1. PAINTED DUEL ARENA BACKDROPS (1280x440, 2.91:1) — Left: Exact Aspect Pre-Toned  |  Right: 50% Darkened VFX Preview",
        fill=BONE,
        font=f_sec,
    )
    y += 32

    gap_x = 18
    gap_y = 14
    card_w = 953
    img_w = 947
    img_h = round(img_w * 440 / 1280)  # 326px (exact 2.905:1 aspect)
    footer_h = 26
    card_h = img_h + footer_h + 6

    for idx, spec in enumerate(ARENA_SPECS):
        cy = y + idx * (card_h + gap_y)
        p = BANNERS_DIR / f"{spec['key']}.png"

        # Left card: 1:1 aspect pre-toned
        lx = 28
        draw.rectangle((lx, cy, lx + card_w - 1, cy + card_h - 1), fill=CARD_FOOTER, outline=BRASS, width=1)
        # Right card: 50% darkened preview
        rx = 28 + card_w + gap_x
        draw.rectangle((rx, cy, rx + card_w - 1, cy + card_h - 1), fill=CARD_FOOTER, outline=BRASS, width=1)

        status_l = "MISSING"
        status_r = "MISSING"
        if p.exists():
            im = Image.open(p).convert("RGB")
            arr = np.asarray(im, dtype=np.float32)
            lum = 0.2126 * arr[..., 0] + 0.7152 * arr[..., 1] + 0.0722 * arr[..., 2]
            c_lum = float(lum[:, int(im.width * 0.30): int(im.width * 0.70)].mean())
            e_lum = float(np.concatenate([lum[:, : int(im.width * 0.14)], lum[:, int(im.width * 0.86):]], axis=1).mean())

            disp = im.resize((img_w, img_h), Image.LANCZOS).convert("RGBA")
            canvas.alpha_composite(disp, (lx + 3, cy + 3))
            status_l = f"{im.width}x{im.height} AR={im.width / im.height:.2f}  centerL={c_lum:.0f} edgeL={e_lum:.0f}"

            dark_arr = np.clip(np.round(arr * 0.50), 0, 255).astype(np.uint8)
            dark_im = Image.fromarray(dark_arr, mode="RGB").resize((img_w, img_h), Image.LANCZOS).convert("RGBA")
            canvas.alpha_composite(dark_im, (rx + 3, cy + 3))
            status_r = "50% darkened preview (high-contrast VFX & portrait check)"

        draw.text((lx + 8, cy + img_h + 6), f"{spec['key']}.png — {spec['label']}  [{status_l}]", fill=BONE, font=f_sm)
        draw.text((rx + 8, cy + img_h + 6), f"{spec['key']}.png (50% Darkened)  [{status_r}]", fill=BONE, font=f_sm)

    y += 3 * (card_h + gap_y) + 18

    # --- Section 2 (Left) & Section 3 (Right) ---
    sec_h = H - y - 24
    left_w = 1040
    right_x = 28 + left_w + 18
    right_w = W - right_x - 28

    draw.text(
        (28, y),
        "2. UPGRADED seal_vermilion.png (128x128 RGBA) — Gold Rim Bevel on Crimson #7A1717 & Rosewood #24150E",
        fill=BONE,
        font=f_sec,
    )
    draw.text(
        (right_x, y),
        "3. NEW sym_rarity_gem.png (64x64 RGBA) — 48px / 24px / 16px / 12px",
        fill=BONE,
        font=f_sec,
    )
    y += 32
    panel_h = H - y - 24

    # --- Panel 2: Upgraded seal_vermilion.png ---
    draw.rectangle((28, y, 28 + left_w, y + panel_h), fill=CARD_FOOTER, outline=BRASS, width=1)
    seal_path = ORNAMENTS_DIR / "seal_vermilion.png"
    seal_info = "MISSING"
    if seal_path.exists():
        sim = Image.open(seal_path).convert("RGBA")
        sarr = np.asarray(sim)
        b2 = _border_max_alpha(sarr, 2)
        seal_info = f"{sim.width}x{sim.height} RGBA  border2px_alpha={b2}  max_alpha={int(sarr[..., 3].max())}"

        # 3 horizontal surface swatches: Crimson #7A1717 (wide), Dark Rosewood #24150E, Parchment #E3D4AE
        sw_y = y + 10
        sw_h = 228
        sw_w = (left_w - 28) // 3
        surfaces = [
            ("Crimson Button #7A1717", CRIMSON_BTN, BONE),
            ("Dark Rosewood #24150E", ROSEWOOD, BRASS),
            ("Parchment #E3D4AE", PARCHMENT, INK),
        ]
        for s_idx, (stitle, sfill, stxt) in enumerate(surfaces):
            sx = 38 + s_idx * (sw_w + 4)
            draw.rectangle((sx, sw_y, sx + sw_w - 1, sw_y + sw_h), fill=sfill, outline=(90, 68, 42, 255), width=1)
            draw.text((sx + 10, sw_y + 8), stitle, fill=stxt, font=f_sm)
            # Composite at 128px (1:1), 64px, 36px, 24px
            placements = [(128, 12), (64, 154), (36, 232), (24, 280)]
            for sz, ox in placements:
                r_im = sim.resize((sz, sz), Image.LANCZOS)
                oy = sw_y + 40 + (152 - sz) // 2
                canvas.alpha_composite(r_im, (sx + ox, oy))
                draw.text((sx + ox + max(0, sz // 2 - 12), sw_y + 202), f"{sz}px", fill=stxt, font=f_xs)

        # Bottom row inside Panel 2: Realistic Button Mockups (Confirm Attempt + Defy Heaven on #7A1717)
        btn_y = sw_y + sw_h + 16
        btn_h = 62
        mock_buttons = [
            ("Confirm Attempt", 56, 320),
            ("Defy Heaven", 412, 300),
            ("Seal Decree (24px)", 748, 286),
        ]
        for b_idx, (btxt, bx_off, bw) in enumerate(mock_buttons):
            bx = 28 + bx_off
            draw.rounded_rectangle(
                (bx, btn_y, bx + bw, btn_y + btn_h),
                radius=8,
                fill=CRIMSON_BTN,
                outline=CRIMSON_BORDER,
                width=2,
            )
            icon_sz = 24 if b_idx == 2 else 34
            ico = sim.resize((icon_sz, icon_sz), Image.LANCZOS)
            canvas.alpha_composite(ico, (bx + 16, btn_y + (btn_h - icon_sz) // 2))
            draw.text((bx + 26 + icon_sz, btn_y + (btn_h - 20) // 2), btxt, fill=BONE, font=f_btn)

    draw.text((38, y + panel_h - 24), f"seal_vermilion.png  [{seal_info}]", fill=BONE, font=f_sm)

    # --- Panel 3: New sym_rarity_gem.png ---
    draw.rectangle((right_x, y, right_x + right_w, y + panel_h), fill=CARD_FOOTER, outline=BRASS, width=1)
    gem_path = SYMBOLS_DIR / "sym_rarity_gem.png"
    gem_info = "MISSING"
    if gem_path.exists():
        gim = Image.open(gem_path).convert("RGBA")
        garr = np.asarray(gim)
        b2 = _border_max_alpha(garr, 2)
        gem_info = f"{gim.width}x{gim.height} RGBA  border2px_alpha={b2}  max_alpha={int(garr[..., 3].max())}"

        # Top two boxes: Dark Rosewood (#24150E) & Parchment (#E3D4AE) showing 64px, 48px, 24px, 16px, 12px
        box_h = 178
        half_w = (right_w - 22) // 2
        gem_surfaces = [
            ("Dark Rosewood #24150E", ROSEWOOD, BRASS),
            ("Parchment #E3D4AE", PARCHMENT, INK),
        ]
        gem_sizes = [(64, 18), (48, 102), (24, 174), (16, 224), (12, 266)]
        for g_idx, (gtitle, gfill, gtxt) in enumerate(gem_surfaces):
            gx = right_x + 8 + g_idx * (half_w + 6)
            gy = y + 10
            draw.rectangle((gx, gy, gx + half_w - 1, gy + box_h), fill=gfill, outline=(90, 68, 42, 255), width=1)
            draw.text((gx + 10, gy + 8), gtitle, fill=gtxt, font=f_sm)
            for sz, ox in gem_sizes:
                rim = gim.resize((sz, sz), Image.LANCZOS)
                oy = gy + 44 + (86 - sz) // 2
                canvas.alpha_composite(rim, (gx + ox, oy))
                draw.text((gx + ox + max(0, sz // 2 - 12), gy + 148), f"{sz}px", fill=gtxt, font=f_xs)

        # Bottom strip: 2x Pixel Zoom + Inventory Slot Corner Pip Mockups (16px & 12px on dark & crimson & jade)
        bot_y = y + 10 + box_h + 14
        bot_h = panel_h - (box_h + 52)
        draw.rectangle((right_x + 8, bot_y, right_x + right_w - 8, bot_y + bot_h), fill=ROSEWOOD, outline=(90, 68, 42, 255), width=1)
        draw.text((right_x + 18, bot_y + 8), "2x Zoom QC + Inventory Slot Corner Pip Check (16px & 12px)", fill=BRASS, font=f_sm)

        # 2x crisp zoom (128x128)
        zoom = gim.resize((96, 96), Image.NEAREST)
        canvas.alpha_composite(zoom, (right_x + 24, bot_y + 32))
        draw.text((right_x + 42, bot_y + 130), "1.5x Nearest", fill=BONE, font=f_xs)

        # 4 Inventory item slot mockups with rarity corner pips (16px and 12px, including 1x..3x rarity tiers)
        slot_specs = [
            ("16px pip (1x)", 16, 1, (0x8F, 0xB8, 0x8F, 255)),
            ("16px pip (2x)", 16, 2, (0x6B, 0xA8, 0xD6, 255)),
            ("12px pip (3x)", 12, 3, (0xC9, 0xA2, 0x5A, 255)),
            ("12px pip (1x)", 12, 1, (0xD8, 0x6A, 0x5B, 255)),
        ]
        for s_idx, (slbl, psz, count, rim_col) in enumerate(slot_specs):
            sx = right_x + 165 + s_idx * 172
            sy = bot_y + 38
            sw_s = 148
            sh_s = 76
            draw.rounded_rectangle((sx, sy, sx + sw_s, sy + sh_s), radius=6, fill=SLOT_DARK, outline=rim_col, width=2)
            # Placeholder subtle item box on left
            draw.rounded_rectangle((sx + 10, sy + 14, sx + 56, sy + 60), radius=4, fill=(38, 28, 22, 255), outline=(92, 74, 52, 255), width=1)
            pip = gim.resize((psz, psz), Image.LANCZOS)
            for k in range(count):
                px_pip = sx + sw_s - 8 - (k + 1) * (psz + 2)
                canvas.alpha_composite(pip, (px_pip, sy + 7))
            draw.text((sx + 66, sy + 32), "Spirit Pill", fill=BONE, font=f_xs)
            draw.text((sx + 20, sy + sh_s + 8), slbl, fill=BONE, font=f_xs)

    draw.text((right_x + 10, y + panel_h - 24), f"sym_rarity_gem.png  [{gem_info}]", fill=BONE, font=f_sm)

    QC_OUT.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(QC_OUT, format="PNG", optimize=True)
    return QC_OUT


# =============================================================================
# CLI Main
# =============================================================================
def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Lane R2-Art UI Eyecandy Generator")
    p.add_argument("--dry", action="store_true", help="Print plan & estimated cost without API calls.")
    p.add_argument("--rebuild-only", action="store_true", help="Skip OpenAI API calls; re-crop arenas, rebuild procedural art & QC.")
    p.add_argument("--procedural-only", action="store_true", help="Only regenerate procedural seal/gem & QC sheet.")
    p.add_argument("--force", action="store_true", help="Force regenerate raw masters even if cached (still capped at 3 calls).")
    p.add_argument("--workers", type=int, default=3, help="Concurrent OpenAI worker threads (default: 3).")
    p.add_argument("--crop-y", action="append", default=[], help="Override crop_y center for an arena, e.g. --crop-y arena_pine_ridge=0.48")
    return p.parse_args()


def main() -> int:
    args = parse_args()
    crop_overrides: dict[str, float] = {}
    for item in args.crop_y:
        if "=" in item:
            k, v = item.split("=", 1)
            crop_overrides[k.strip()] = float(v.strip())

    if args.dry:
        to_gen = [s for s in ARENA_SPECS if args.force or not (RAW_DIR / f"{s['key']}.png").exists()]
        print(f"[DRY] Model={OPENAI_MODEL} quality={OPENAI_QUALITY} size={OPENAI_SIZE} format={OPENAI_OUTPUT_FORMAT} bg={OPENAI_BACKGROUND}")
        print(f"[DRY] Planned OpenAI calls: {len(to_gen)} / {MAX_API_CALLS} max (~${len(to_gen) * EST_COST_PER_IMAGE_USD:.3f} USD)")
        for s in ARENA_SPECS:
            cached = (RAW_DIR / f"{s['key']}.png").exists()
            print(f"  - {s['key']:24s} target={s['target_size']} cached={cached}")
        print("[DRY] Procedural ($0): seal_vermilion (128x128 RGBA), sym_rarity_gem (64x64 RGBA)")
        print(f"[DRY] QC Sheet: {QC_OUT}")
        return 0

    if not args.procedural_only and not args.rebuild_only:
        to_gen = [s for s in ARENA_SPECS if args.force or not (RAW_DIR / f"{s['key']}.png").exists()]
        if len(to_gen) > MAX_API_CALLS:
            raise RuntimeError(f"Refusing to run: {len(to_gen)} calls exceed MAX_API_CALLS={MAX_API_CALLS}")
        if to_gen:
            api_key = read_openai_api_key()
            print(
                f"[OPENAI] Generating {len(to_gen)} painted duel arena backdrops via {OPENAI_MODEL} "
                f"(quality={OPENAI_QUALITY}, size={OPENAI_SIZE}, workers={args.workers})...",
                flush=True,
            )
            errors: list[tuple[str, str]] = []
            with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, min(args.workers, 3))) as ex:
                futs = {ex.submit(generate_one_arena, s, api_key, args.force): s["key"] for s in to_gen}
                for fut in concurrent.futures.as_completed(futs):
                    key = futs[fut]
                    try:
                        _, status, meta = fut.result()
                        if status == "ok":
                            print(f"  [OK]   {key:24s} ({meta['elapsed_sec']}s, slot {meta['slot']}/{MAX_API_CALLS})", flush=True)
                        else:
                            print(f"  [SKIP] {key:24s}", flush=True)
                    except Exception as exc:
                        print(f"  [FAIL] {key:24s}: {exc}", flush=True)
                        errors.append((key, str(exc)))
            if errors:
                print(f"[ERROR] {len(errors)} arena(s) failed to generate; aborting cleanly.", flush=True)
                return 1
        else:
            print("[OPENAI] All 3 raw arena masters already cached (0 API calls).", flush=True)

    if not args.procedural_only:
        print("[CROP] Cropping, pre-toning & edge-vignetting 3 duel arenas -> assets/art/ui_banners/ ...", flush=True)
        for s in ARENA_SPECS:
            info = process_arena_backdrop(s, crop_overrides.get(s["key"]))
            print(
                f"  [ARENA]  {info['key']:24s} -> {info['size'][0]}x{info['size'][1]} "
                f"crop={info['crop_box']} centerL={info['center_lum']} edgeL={info['edge_lum']}",
                flush=True,
            )

    print("[PROC] Building procedural 4x-SSAA seal_vermilion & sym_rarity_gem ...", flush=True)
    for info in build_all_procedural():
        print(
            f"  [PROC]   {info['name']:24s} -> {info['size'][0]}x{info['size'][1]} "
            f"border2px={info['border2px_alpha']} max_a={info['max_alpha']}",
            flush=True,
        )

    qc_path = build_qc_sheet()
    print(f"[QC]   Contact sheet written -> {qc_path}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
