#!/usr/bin/env python3
"""Lane R1-Art — Illustrated Event Card Banners (8), Tribulation Storm Banner (1),
& Supersampled Procedural Seals / Bagua Watermark (3).

Generates:
  1. 8 Painted Event Card Header Banners -> assets/art/ui_banners/event_*.png (960x260 RGB PNG)
     - event_ambush, event_market, event_hermitage, event_sect,
       event_spirit_vein, event_ruin, event_road, event_alchemy
  2. 1 Painted Heavenly Tribulation Storm Banner -> assets/art/ui_banners/tribulation_storm.png (960x220 RGB PNG)
  3. 3 $0 4x-SSAA Procedural Ornaments -> assets/ui/ornaments/*.png (RGBA PNG, border 2px alpha == 0)
     - seal_vermilion.png (128x128 RGBA)
     - seal_jade.png      (128x128 RGBA)
     - watermark_bagua.png (512x512 RGBA, max alpha ~10-16%)
  4. Visual QC Contact Sheet -> production/qa/evidence/ui-ux-overnight/qc_round1_eyecandy.png

STANDING POLICY (HARD-ENFORCED):
  - Endpoint: POST https://api.openai.com/v1/images/generations
  - Model:    "gpt-image-2.6-sunburst" ONLY
  - Quality:  "low" ONLY (NEVER medium or high)
  - Size:     "1536x1024", output_format="png", background="opaque"
  - Maximum:  9 OpenAI image calls per run (~$0.10 USD total)
  - Never prints or logs OPENAI_API_KEY.
  - Raw masters saved to build/ui-eyecandy-raw/round1/ (with .gdignore).

Usage (repo root):
  python -I tools/asset-pipeline/ui/gen_round1_eyecandy.py
  python -I tools/asset-pipeline/ui/gen_round1_eyecandy.py --dry
  python -I tools/asset-pipeline/ui/gen_round1_eyecandy.py --rebuild-only
  python -I tools/asset-pipeline/ui/gen_round1_eyecandy.py --ornaments-only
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
RAW_DIR = REPO_ROOT / "build" / "ui-eyecandy-raw" / "round1"
BANNERS_DIR = REPO_ROOT / "assets" / "art" / "ui_banners"
ORNAMENTS_DIR = REPO_ROOT / "assets" / "ui" / "ornaments"
QC_OUT = REPO_ROOT / "production" / "qa" / "evidence" / "ui-ux-overnight" / "qc_round1_eyecandy.png"
RUN_LOG = RAW_DIR / "api_calls_log.jsonl"

OPENAI_URL = "https://api.openai.com/v1/images/generations"
OPENAI_MODEL = "gpt-image-2.6-sunburst"
OPENAI_QUALITY = "low"  # HARD INVARIANT: strictly "low" ONLY
OPENAI_SIZE = "1536x1024"
OPENAI_OUTPUT_FORMAT = "png"
OPENAI_BACKGROUND = "opaque"
MAX_API_CALLS = 9
EST_COST_PER_IMAGE_USD = 0.011

_PACE_LOCK = threading.Lock()
_NEXT_TS = 0.0
_LOG_LOCK = threading.Lock()
_CALL_COUNT_LOCK = threading.Lock()
_API_CALLS_MADE = 0
_MIN_INTERVAL = 0.70

# =============================================================================
# Banner Specs (8 Event Banners @ 960x260 + 1 Tribulation Storm @ 960x220)
# =============================================================================
EVENT_BANNER_STYLE = (
    "A breathtaking wide panoramic East Asian xianxia ink-and-mineral landscape illustration "
    "(classical qinglu shanshui brushwork blended with refined grand-strategy event plate painting "
    "matching warm antique parchment, carved rosewood, mineral jade, and burnished antique gold tones): "
    "{subject}. "
    "COMPOSITION CRITICAL: Wide cinematic horizontal composition where the primary focal landmarks, "
    "architecture, dramatic lighting, and focal silhouettes sit squarely across the CENTRAL HORIZONTAL BAND "
    "(middle 40% vertically of the image), with atmospheric mist or sky above and soft shadowy foreground "
    "mist or terrain below so a wide 3.7:1 horizontal center crop frames the entire hero scene cleanly "
    "without clipping roofs, spires, or focal subjects. "
    "Full-bleed edge-to-edge painting with rich atmospheric depth, delicate painterly brushwork, and cohesive "
    "warm-umber and mineral-jade palette. "
    "STRICTLY FORBIDDEN: ZERO text, ZERO letters, ZERO Chinese characters, ZERO calligraphy, ZERO red ink stamps, "
    "ZERO borders, ZERO picture frames, ZERO UI elements, ZERO vignette box, ZERO watermarks."
)

TRIBULATION_BANNER_STYLE = (
    "A dramatic ultra-wide panoramic East Asian xianxia cultivation ink-and-mineral painting of a Heavenly "
    "Tribulation lightning storm: {subject}. "
    "COMPOSITION CRITICAL: Ultra-wide cinematic horizontal tableau where the swirling storm cloud vortex eye, "
    "descending golden-crimson lightning bolts, silhouetted jagged mountain peaks, and the lone glowing golden "
    "geometric formation circle below are ALL arranged cleanly within the CENTRAL HORIZONTAL BAND "
    "(middle 35% vertically of the image), with deep dark storm clouds extending above and dark rocky precipice "
    "extending below so an ultra-wide 4.4:1 horizontal center crop frames vortex, lightning, peaks, and formation "
    "circle in one awe-inspiring composition. "
    "Full-bleed edge-to-edge painterly brushwork, intense contrast, deep obsidian-indigo storm atmosphere lit by "
    "blazing golden-crimson heavenly fire. "
    "STRICTLY FORBIDDEN: ZERO text, ZERO letters, ZERO Chinese characters, ZERO borders, ZERO frames, "
    "ZERO UI chrome, ZERO health bars, ZERO watermarks."
)

BANNER_SPECS: list[dict] = [
    {
        "key": "event_ambush",
        "label": "Event: Ambush",
        "target_size": (960, 260),
        "crop_y": 0.50,
        "kind": "event",
        "subject": (
            "a misty pine-clad mountain gorge at deep twilight, sheer craggy dark cliffs framing a fog-filled ravine, "
            "luminous pale-jade sword-qi arcs glinting razor-sharp through drifting valley fog across the center gap, "
            "and shadowy cloaked silhouettes perched silently atop the gnarled cliffside pines"
        ),
    },
    {
        "key": "event_market",
        "label": "Event: Market",
        "target_size": (960, 260),
        "crop_y": 0.44,
        "kind": "event",
        "subject": (
            "a bustling lantern-lit xianxia bazaar pavilion courtyard at warm indigo dusk, strings of glowing amber "
            "and vermilion paper lanterns arching over embroidered crimson-and-ochre silk awnings, glowing turquoise "
            "spirit-stone and celadon apothecary stalls lined across the center vista, with tiered jade-tiled pagoda "
            "eaves rising into evening mist behind (strictly blank awnings and banners with zero text or symbols)"
        ),
    },
    {
        "key": "event_hermitage",
        "label": "Event: Hermitage",
        "target_size": (960, 260),
        "crop_y": 0.50,
        "kind": "event",
        "subject": (
            "a serene misty mountain cliffside immortal cave-abode hermitage carved into ancient weathered granite, "
            "a single ancient gnarled twisted pine tree overhanging a stone ledge beside a recessed carved-wood "
            "hermitage doorway emitting warm amber lantern light, surrounded by floating ivory cloud seas and "
            "distant hazy mineral-blue peaks"
        ),
    },
    {
        "key": "event_sect",
        "label": "Event: Sect",
        "target_size": (960, 260),
        "crop_y": 0.42,
        "kind": "event",
        "subject": (
            "a grand carved dark-rosewood and vermilion-tiled cultivation sect courtyard perched atop a cloud-piercing "
            "mountain peak, sweeping upturned palace roofs and colonnades spanning the central vista, sculpted "
            "antique-bronze tripod incense braziers sending graceful plumes of ivory smoke into golden dawn sunlight "
            "breaking over a sea of clouds"
        ),
    },
    {
        "key": "event_spirit_vein",
        "label": "Event: Spirit Vein",
        "target_size": (960, 260),
        "crop_y": 0.50,
        "kind": "event",
        "subject": (
            "a luminous subterranean spirit-vein cavern with towering clusters of faceted luminescent turquoise and "
            "celadon spirit crystals glowing intensely beneath a cascading jade-lit underground waterfall, "
            "ethereal swirling ribbons of azure-and-pale-gold qi mist drifting across dark mineral cavern rock "
            "and reflecting in an illuminated emerald subterranean pool"
        ),
    },
    {
        "key": "event_ruin",
        "label": "Event: Ruin",
        "target_size": (960, 260),
        "crop_y": 0.50,
        "kind": "event",
        "subject": (
            "ancient moss-covered weathered monolithic stone steles and a broken sunken circular Daoist formation "
            "array resting in a quiet misty mountain valley, faint antique-gold geometric array lines and mystical "
            "luminous cracks glowing softly across weathered mossy flagstones (pure abstract geometric circles and "
            "arcs only, zero written characters), gnarled roots and drifting silver fog"
        ),
    },
    {
        "key": "event_road",
        "label": "Event: Road",
        "target_size": (960, 260),
        "crop_y": 0.50,
        "kind": "event",
        "subject": (
            "an ancient winding mountain flagstone road curving through golden autumn mist along a highland ridge "
            "bordered by crimson-and-ochre autumn maples and weathered mossy stone lanterns, opening onto distant "
            "mist-veiled pagoda spires and a graceful flock of white cranes gliding across warm sunset clouds"
        ),
    },
    {
        "key": "event_alchemy",
        "label": "Event: Alchemy",
        "target_size": (960, 260),
        "crop_y": 0.50,
        "kind": "event",
        "subject": (
            "an atmospheric dimly lit xianxia bronze alchemy furnace hall, an ornate carved antique-bronze tripod "
            "pill furnace centered on a stone hearth glowing with warm cinnabar-orange embers underneath, luminous "
            "iridescent jade-and-gold herbal vapor ribbons curling gracefully from the furnace, flanked by carved "
            "dark-rosewood apothecary shelves lined with glowing celadon jade phials and warm hanging lanterns"
        ),
    },
    {
        "key": "tribulation_storm",
        "label": "Tribulation Storm",
        "target_size": (960, 220),
        "crop_y": 0.46,
        "kind": "tribulation",
        "subject": (
            "dramatic dark indigo-obsidian thunderclouds swirling in a colossal ominous vortex above silhouetted "
            "jagged mountain peaks, fierce jagged golden-crimson heavenly lightning bolts descending diagonally and "
            "vertically from the vortex eye toward a lone radiant glowing golden geometric formation circle etched "
            "atop a dark mountain summit below, sparks and storm-blown mist swirling violently around the ridge"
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
            # If the endpoint rejects output_format/background specifically with 400, retry once without them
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


def build_banner_prompt(spec: dict) -> str:
    if spec["kind"] == "tribulation":
        return TRIBULATION_BANNER_STYLE.format(subject=spec["subject"])
    return EVENT_BANNER_STYLE.format(subject=spec["subject"])


def generate_one_banner(spec: dict, api_key: str, force: bool = False) -> tuple[str, str, dict]:
    key = spec["key"]
    raw_path = RAW_DIR / f"{key}.png"
    if raw_path.exists() and not force:
        return key, "skip", {}

    slot = _reserve_api_call_slot()
    prompt = build_banner_prompt(spec)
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


def process_banner(spec: dict, crop_y_override: float | None = None) -> dict:
    """Center-crop raw 1536x1024 master to target aspect ratio and Lanczos-resize to crisp RGB PNG."""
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
        # Source is taller than target (1.5 vs 3.69/4.36) -> crop vertically using full width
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

    BANNERS_DIR.mkdir(parents=True, exist_ok=True)
    dst_path = BANNERS_DIR / f"{key}.png"
    resized.save(dst_path, format="PNG", optimize=True)
    return {
        "key": key,
        "path": str(dst_path),
        "raw_size": [sw, sh],
        "crop_box": list(box),
        "size": [tw, th],
    }


# =============================================================================
# $0 Procedural 4x SSAA Ornaments (Seals + Bagua Watermark)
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


def _compute_shading(height: np.ndarray, light_dir: tuple[float, float, float] = (-0.58, -0.62, 0.53)) -> tuple[np.ndarray, np.ndarray]:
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
    # Halfway vector with view = (0, 0, 1)
    hx, hy, hz = lx, ly, lz + 1.0
    h_norm = math.sqrt(hx * hx + hy * hy + hz * hz)
    hx, hy, hz = hx / h_norm, hy / h_norm, hz / h_norm
    spec = np.clip(nx * hx + ny * hy + nz * hz, 0.0, 1.0) ** 28.0
    return diffuse, spec


def _finalize_ssaa_rgba(rgba_hi: np.ndarray, target_size: tuple[int, int], border_pad: int = 2) -> np.ndarray:
    """Premultiplied-safe Lanczos downsample from 4x SSAA and strictly zero outer border_pad px alpha."""
    # Premultiply RGB by alpha before Lanczos downscale to prevent dark/color fringe bleed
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


def generate_seal_vermilion() -> dict:
    """Carved rounded-square Chinese vermilion cinnabar lacquer seal (128x128 RGBA via 4x SSAA 512x512)."""
    N = 512
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    cx = cy = (N - 1) * 0.5
    ux = (xx - cx) / (N * 0.5)  # [-1, 1]
    uy = (yy - cy) / (N * 0.5)
    theta = np.arctan2(uy, ux)

    # Organic hand-carved lacquer edge wobble (subtle & authentic)
    noise_hi = _fbm_noise(N, seed=10101, octaves=[(1.8, 0.55), (0.9, 0.30), (0.45, 0.15)])
    noise_chip = _fbm_noise(N, seed=10102, octaves=[(1.1, 0.6), (0.5, 0.4)])
    edge_wobble = (
        0.008 * np.sin(theta * 5.0 + 0.6)
        + 0.005 * np.cos(theta * 9.0 - 0.9)
        + 0.004 * np.sin(theta * 15.0 + 1.4)
        + (noise_chip - 0.5) * 0.016
    )

    # Rounded-square SDF: half-extent b = 0.80, corner radius r = 0.24
    b = 0.80
    r_corner = 0.24
    qx = np.abs(ux) - (b - r_corner)
    qy = np.abs(uy) - (b - r_corner)
    outside = np.sqrt(np.maximum(qx, 0.0) ** 2 + np.maximum(qy, 0.0) ** 2)
    inside = np.minimum(np.maximum(qx, qy), 0.0)
    sdf = outside + inside - r_corner + edge_wobble

    # Crisp antialiased silhouette alpha (generous margin -> outer 2px at 128px strictly 0)
    alpha = 1.0 - _smoothstep(-0.008, 0.008, sdf)

    # Sculpted lacquer relief heightfield: raised beveled rim + slightly recessed carved tablet interior
    rim_outer = 1.0 - _smoothstep(-0.02, 0.01, sdf)
    rim_bevel = _smoothstep(-0.16, -0.045, sdf) * (1.0 - _smoothstep(-0.035, 0.005, sdf))
    inner_recess = 1.0 - _smoothstep(-0.19, -0.13, sdf)
    height = (
        18.0 * rim_outer
        + 10.0 * rim_bevel
        - 7.5 * inner_recess
        + (noise_hi - 0.5) * 2.2
    )

    # --- Pure abstract Daoist geometric seal-script ornament (NO readable text/CJK) ---
    orn_img = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(orn_img)

    # 1. Inner engraved rounded-square border rule
    m1 = 104
    d.rounded_rectangle((m1, m1, N - 1 - m1, N - 1 - m1), radius=42, outline=255, width=10)
    # 2. Inner fine parallel double border
    m2 = 126
    d.rounded_rectangle((m2, m2, N - 1 - m2, N - 1 - m2), radius=30, outline=220, width=5)

    # 3. Four symmetrical corner Chinese key-fret (huiwen) spirals — 100% pure geometry
    def draw_corner_fret(sx: int, sy: int) -> None:
        # Local coordinates anchored from corner (m2+14, m2+14) inward
        pts = [
            (0, 0),
            (54, 0),
            (54, 34),
            (22, 34),
            (22, 18),
            (38, 18),
        ]
        # Mirror both horizontally and vertically from center
        c = N * 0.5
        base = c - (m2 + 18)
        poly = [(c + sx * (base - px), c + sy * (base - py)) for (px, py) in pts]
        d.line(poly, fill=245, width=8, joint="curve")
        poly2 = [(c + sx * (base - py), c + sy * (base - px)) for (px, py) in pts]
        d.line(poly2, fill=245, width=8, joint="curve")

    for sx in (-1, 1):
        for sy in (-1, 1):
            draw_corner_fret(sx, sy)

    # 4. Cardinal Daoist cloud-bracket bars linking outer inner-frame to center
    c = N // 2
    for angle_deg in (0, 90, 180, 270):
        ang = math.radians(angle_deg)
        ca, sa = math.cos(ang), math.sin(ang)
        # Stem from r=68 to r=112 with T-crossbar at r=96
        p0 = (c + ca * 64, c + sa * 64)
        p1 = (c + ca * 114, c + sa * 114)
        d.line([p0, p1], fill=255, width=9)
        tx, ty = -sa, ca
        c_mid = (c + ca * 94, c + sa * 94)
        d.line([(c_mid[0] - tx * 28, c_mid[1] - ty * 28), (c_mid[0] + tx * 28, c_mid[1] + ty * 28)], fill=245, width=7)
        # Tiny inward hooks at crossbar ends
        for sgn in (-1, 1):
            e0 = (c_mid[0] + sgn * tx * 28, c_mid[1] + sgn * ty * 28)
            e1 = (e0[0] - ca * 14, e0[1] - sa * 14)
            d.line([e0, e1], fill=235, width=6)

    # 5. Central symmetrical Daoist octagonal lotus-diamond knot
    oct_pts = []
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        oct_pts.append((c + math.cos(a) * 66, c + math.sin(a) * 66))
    d.polygon(oct_pts, outline=255, width=9)

    dia_pts = [(c, c - 44), (c + 44, c), (c, c + 44), (c - 44, c)]
    d.polygon(dia_pts, outline=255, width=8)

    # Inner rotated square interlocking with diamond (8-point star geometry)
    sq_r = 31
    d.rectangle((c - sq_r, c - sq_r, c + sq_r, c + sq_r), outline=245, width=7)
    d.ellipse((c - 12, c - 12, c + 12, c + 12), fill=255)

    # Slight blur for smooth relief bevel on the gold motif
    orn_mask = np.asarray(orn_img, dtype=np.float32) / 255.0
    orn_soft = np.asarray(orn_img.filter(ImageFilter.GaussianBlur(radius=1.6)), dtype=np.float32) / 255.0
    height += orn_soft * 9.5

    diffuse, spec = _compute_shading(height)

    # Color synthesis: deep cinnabar lacquer (#8E1E1E to #B82B2B) with warm carved highlights
    c_deep = _hex_rgb("#681212")
    c_mid = _hex_rgb("#8E1E1E")
    c_hi = _hex_rgb("#C4342F")
    c_rim = _hex_rgb("#D8493B")

    # Lacquer base varies subtly with mottled grain & radial warmth
    grain_t = np.clip(0.38 + 0.45 * noise_hi + 0.17 * rim_bevel, 0.0, 1.0)
    lacquer = c_mid[None, None, :] * (1.0 - grain_t[..., None]) + c_hi[None, None, :] * grain_t[..., None]
    lacquer = np.where(rim_bevel[..., None] > 0.35, lacquer * 0.82 + c_rim[None, None, :] * 0.18, lacquer)

    # Apply directional lighting & dark carved outer edge contour for dual-surface pop
    lit = lacquer * (0.48 + 0.72 * diffuse[..., None]) + np.array([255.0, 215.0, 190.0], dtype=np.float32) * (spec[..., None] * 0.32)

    # Dark carved sepia-crimson rim outline so silhouette pops on BOTH parchment (#E3D4AE) and rosewood (#24150E)
    outer_edge_band = _smoothstep(-0.045, -0.005, sdf)
    lit = lit * (1.0 - 0.62 * outer_edge_band[..., None]) + c_deep[None, None, :] * (0.62 * outer_edge_band[..., None])

    # Recessed groove ambient occlusion right around the gold inlay
    orn_halo = np.asarray(orn_img.filter(ImageFilter.GaussianBlur(radius=3.5)), dtype=np.float32) / 255.0
    ao_ring = np.clip(orn_halo - orn_mask, 0.0, 1.0)
    lit *= (1.0 - 0.45 * ao_ring[..., None])

    # Antique-gold geometric seal-script inlay (#C9A25A -> #EED38B lit, #7D5C22 shaded)
    g_dark = _hex_rgb("#7A5922")
    g_mid = _hex_rgb("#C9A25A")
    g_hi = _hex_rgb("#F2DA96")
    gold = (
        g_dark[None, None, :] * (1.0 - diffuse[..., None]) * 0.65
        + g_mid[None, None, :] * (0.35 + 0.65 * diffuse[..., None])
        + g_hi[None, None, :] * (spec[..., None] * 0.85)
    )

    rgb = lit * (1.0 - orn_mask[..., None]) + gold * orn_mask[..., None]
    rgba_hi = np.dstack([np.clip(rgb, 0.0, 255.0), np.clip(alpha * 255.0, 0.0, 255.0)])
    out = _finalize_ssaa_rgba(rgba_hi, (128, 128), border_pad=2)

    ORNAMENTS_DIR.mkdir(parents=True, exist_ok=True)
    dst = ORNAMENTS_DIR / "seal_vermilion.png"
    Image.fromarray(out, mode="RGBA").save(dst, optimize=True)
    return {
        "name": "seal_vermilion",
        "path": str(dst),
        "size": [128, 128],
        "border2px_alpha": _border_max_alpha(out, 2),
        "max_alpha": int(out[..., 3].max()),
    }


def generate_seal_jade() -> dict:
    """Carved circular imperial jade seal (128x128 RGBA via 4x SSAA 512x512)."""
    N = 512
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    cx = cy = (N - 1) * 0.5
    ux = (xx - cx) / (N * 0.5)
    uy = (yy - cy) / (N * 0.5)
    rad = np.sqrt(ux * ux + uy * uy)
    theta = np.arctan2(uy, ux)

    noise_vein = _fbm_noise(N, seed=20201, octaves=[(2.1, 0.55), (1.1, 0.30), (0.55, 0.15)])
    noise_fine = _fbm_noise(N, seed=20202, octaves=[(1.4, 0.6), (0.6, 0.4)])
    edge_wobble = 0.005 * np.sin(theta * 6.0 + 0.4) + 0.003 * np.cos(theta * 11.0 - 0.7) + (noise_fine - 0.5) * 0.008

    # Circular seal radius 0.84 (leaves ~16% margin -> strict border 2px alpha == 0)
    sdf = rad - 0.84 + edge_wobble
    alpha = 1.0 - _smoothstep(-0.008, 0.008, sdf)

    # Domed translucent imperial jade rim + recessed inner medallion well
    rim_dome = np.clip(1.0 - ((rad - 0.70) / 0.15) ** 2, 0.0, 1.0)
    inner_dish = 1.0 - _smoothstep(0.55, 0.62, rad)
    outer_step = 1.0 - _smoothstep(-0.02, 0.01, sdf)
    height = (
        16.0 * outer_step
        + 12.0 * rim_dome
        - 6.5 * inner_dish
        + (noise_vein - 0.5) * 1.8
    )

    # --- Inner antique-gold geometric imperial seal motif (pure abstract geometry) ---
    orn_img = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(orn_img)
    c = N // 2

    # 1. Outer fine gold ring separating jade rim from recessed dish
    r1 = 152
    d.ellipse((c - r1, c - r1, c + r1, c + r1), outline=255, width=9)
    r2 = 132
    d.ellipse((c - r2, c - r2, c + r2, c + r2), outline=230, width=5)

    # 2. 16 tiny gold pearl rivets / studs nestled cleanly in the jade ring band
    for i in range(16):
        a = math.radians(i * 22.5)
        px = c + math.cos(a) * 142
        py = c + math.sin(a) * 142
        rr = 5 if i % 2 == 0 else 3
        d.ellipse((px - rr, py - rr, px + rr, py + rr), fill=240)

    # 3. 8-fold symmetrical lotus-cloud petal ring inside r2
    for i in range(8):
        a = math.radians(i * 45)
        a_l = math.radians(i * 45 - 16)
        a_r = math.radians(i * 45 + 16)
        tip = (c + math.cos(a) * 124, c + math.sin(a) * 124)
        mid_l = (c + math.cos(a_l) * 92, c + math.sin(a_l) * 92)
        mid_r = (c + math.cos(a_r) * 92, c + math.sin(a_r) * 92)
        base = (c + math.cos(a) * 68, c + math.sin(a) * 68)
        d.line([base, mid_l, tip, mid_r, base], fill=250, width=7, joint="curve")

    # 4. Central inner circular ring + 4-fold Daoist celestial compass cross + jade-gold core
    r3 = 66
    d.ellipse((c - r3, c - r3, c + r3, c + r3), outline=255, width=8)
    for i in range(4):
        a = math.radians(i * 90 + 45)
        p0 = (c + math.cos(a) * 26, c + math.sin(a) * 26)
        p1 = (c + math.cos(a) * 64, c + math.sin(a) * 64)
        d.line([p0, p1], fill=245, width=7)
    for i in range(4):
        a = math.radians(i * 90)
        tip = (c + math.cos(a) * 52, c + math.sin(a) * 52)
        left = (c + math.cos(a - 0.35) * 28, c + math.sin(a - 0.35) * 28)
        right = (c + math.cos(a + 0.35) * 28, c + math.sin(a + 0.35) * 28)
        d.line([left, tip, right], fill=255, width=8, joint="curve")

    d.ellipse((c - 22, c - 22, c + 22, c + 22), outline=255, width=7)
    d.ellipse((c - 9, c - 9, c + 9, c + 9), fill=255)

    orn_mask = np.asarray(orn_img, dtype=np.float32) / 255.0
    orn_soft = np.asarray(orn_img.filter(ImageFilter.GaussianBlur(radius=1.5)), dtype=np.float32) / 255.0
    height += orn_soft * 8.5

    diffuse, spec = _compute_shading(height)

    # Translucent imperial jade palette (#1E5E48 to #3A9A78 + subsurface glow)
    j_deep = _hex_rgb("#113A2C")
    j_mid = _hex_rgb("#1E5E48")
    j_bright = _hex_rgb("#3A9A78")
    j_lume = _hex_rgb("#68CCA6")

    # Natural jade clouding & subtle subsurface glow toward upper-left & translucent rim
    subsurface = np.clip(0.5 - 0.35 * ux - 0.35 * uy, 0.0, 1.0)
    vein_t = np.clip(0.25 + 0.55 * noise_vein + 0.25 * subsurface * rim_dome, 0.0, 1.0)
    jade = j_mid[None, None, :] * (1.0 - vein_t[..., None]) + j_bright[None, None, :] * vein_t[..., None]
    # Add glassy translucency highlight on the curved upper-left jade torus rim
    rim_glow = rim_dome * np.clip(0.5 - 0.6 * ux - 0.6 * uy, 0.0, 1.0)
    jade = jade * (1.0 - 0.28 * rim_glow[..., None]) + j_lume[None, None, :] * (0.28 * rim_glow[..., None])

    lit = jade * (0.48 + 0.72 * diffuse[..., None]) + np.array([220.0, 255.0, 240.0], dtype=np.float32) * (spec[..., None] * 0.45)

    # Crisp dark emerald-ink outer rim contour for clean silhouette on parchment & rosewood
    outer_edge_band = _smoothstep(-0.045, -0.005, sdf)
    lit = lit * (1.0 - 0.65 * outer_edge_band[..., None]) + j_deep[None, None, :] * (0.65 * outer_edge_band[..., None])

    # Subtle AO around gold inlay
    orn_halo = np.asarray(orn_img.filter(ImageFilter.GaussianBlur(radius=3.5)), dtype=np.float32) / 255.0
    ao_ring = np.clip(orn_halo - orn_mask, 0.0, 1.0)
    lit *= (1.0 - 0.42 * ao_ring[..., None])

    # Antique-gold inlay (#C9A25A)
    g_dark = _hex_rgb("#7A5A23")
    g_mid = _hex_rgb("#C9A25A")
    g_hi = _hex_rgb("#F4DD9A")
    gold = (
        g_dark[None, None, :] * (1.0 - diffuse[..., None]) * 0.60
        + g_mid[None, None, :] * (0.40 + 0.60 * diffuse[..., None])
        + g_hi[None, None, :] * (spec[..., None] * 0.88)
    )

    rgb = lit * (1.0 - orn_mask[..., None]) + gold * orn_mask[..., None]
    rgba_hi = np.dstack([np.clip(rgb, 0.0, 255.0), np.clip(alpha * 255.0, 0.0, 255.0)])
    out = _finalize_ssaa_rgba(rgba_hi, (128, 128), border_pad=2)

    ORNAMENTS_DIR.mkdir(parents=True, exist_ok=True)
    dst = ORNAMENTS_DIR / "seal_jade.png"
    Image.fromarray(out, mode="RGBA").save(dst, optimize=True)
    return {
        "name": "seal_jade",
        "path": str(dst),
        "size": [128, 128],
        "border2px_alpha": _border_max_alpha(out, 2),
        "max_alpha": int(out[..., 3].max()),
    }


def generate_watermark_bagua() -> dict:
    """Ultra-subtle antique-brass (#C9A25A) octagonal Bagua + celestial astrolabe watermark
    (512x512 RGBA via 4x SSAA 2048x2048, max alpha ~10-16%, border 2px alpha == 0).
    """
    N = 2048
    c = N * 0.5
    # Draw grayscale intensity mask at full precision [0..255], then map strictly to antique brass @ <=15% alpha!
    mask_img = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(mask_img)

    def circle(r: float, width: int, val: int) -> None:
        d.ellipse((c - r, c - r, c + r, c + r), outline=val, width=width)

    def octagon(r: float, width: int, val: int, offset_deg: float = 22.5) -> list[tuple[float, float]]:
        pts = []
        for i in range(8):
            a = math.radians(i * 45.0 + offset_deg)
            pts.append((c + math.cos(a) * r, c + math.sin(a) * r))
        d.polygon(pts, outline=val, width=width)
        return pts

    # 1. Outer celestial astrolabe rings (safe margin: r_max = 948 of 1024 -> 19px clear margin at 512px)
    circle(940, width=8, val=220)
    circle(918, width=4, val=160)
    circle(842, width=6, val=195)
    circle(822, width=3, val=140)

    # 2. Celestial degree tick marks between r=842 and r=918 (64 fine ticks, 24 medium, 8 cardinal diamonds)
    for i in range(64):
        a = math.radians(i * (360.0 / 64.0))
        ca, sa = math.cos(a), math.sin(a)
        if i % 8 == 0:
            # Cardinal celestial diamond accent
            r_mid = 880.0
            tx, ty = -sa, ca
            p_out = (c + ca * 912, c + sa * 912)
            p_in = (c + ca * 848, c + sa * 848)
            p_l = (c + ca * r_mid - tx * 16, c + sa * r_mid - ty * 16)
            p_r = (c + ca * r_mid + tx * 16, c + sa * r_mid + ty * 16)
            d.polygon([p_out, p_r, p_in, p_l], outline=240, width=5)
        elif i % 4 == 0:
            d.line([(c + ca * 848, c + sa * 848), (c + ca * 912, c + sa * 912)], fill=195, width=5)
        else:
            d.line([(c + ca * 866, c + sa * 866), (c + ca * 900, c + sa * 900)], fill=145, width=3)

    # 3. Outer & inner octagonal Bagua frame
    pts_outer = octagon(814, width=9, val=235, offset_deg=22.5)
    pts_mid = octagon(776, width=4, val=170, offset_deg=22.5)
    octagon(534, width=8, val=225, offset_deg=22.5)
    octagon(506, width=4, val=160, offset_deg=22.5)

    # Subtle radial miter lines connecting octagon vertices
    for i in range(8):
        a = math.radians(i * 45.0 + 22.5)
        ca, sa = math.cos(a), math.sin(a)
        d.line([(c + ca * 534, c + sa * 534), (c + ca * 814, c + sa * 814)], fill=150, width=4)
        # Small corner rivet circle at outer octagon vertices
        vx, vy = pts_outer[i]
        d.ellipse((vx - 11, vy - 11, vx + 11, vy + 11), outline=215, width=4)

    # 4. Authentic 8 Bagua Trigrams (Prior Heaven / Xiantian arrangement, solid=1, broken=0, inner->outer)
    trigrams = [
        (1, 1, 1),  # Qian
        (1, 1, 0),  # Dui
        (1, 0, 1),  # Li
        (1, 0, 0),  # Zhen
        (0, 1, 1),  # Xun
        (0, 1, 0),  # Kan
        (0, 0, 1),  # Gen
        (0, 0, 0),  # Kun
    ]

    def draw_rot_rect(cx0: float, cy0: float, angle_rad: float, half_len: float, half_thick: float, val: int) -> None:
        # Tangent along bar = (-sin, cos), normal outward = (cos, sin)
        nx, ny = math.cos(angle_rad), math.sin(angle_rad)
        tx, ty = -ny, nx
        corners = [
            (cx0 - tx * half_len - nx * half_thick, cy0 - ty * half_len - ny * half_thick),
            (cx0 + tx * half_len - nx * half_thick, cy0 + ty * half_len - ny * half_thick),
            (cx0 + tx * half_len + nx * half_thick, cy0 + ty * half_len + ny * half_thick),
            (cx0 - tx * half_len + nx * half_thick, cy0 - ty * half_len + ny * half_thick),
        ]
        d.polygon(corners, fill=val)

    bar_radii = (590.0, 646.0, 702.0)
    bar_half_thick = 11.5
    solid_half_len = 112.0
    gap_half = 17.0
    seg_half_len = (solid_half_len - gap_half) * 0.5
    seg_offset = gap_half + seg_half_len

    for i, bars in enumerate(trigrams):
        ang = math.radians(i * 45.0)
        nx, ny = math.cos(ang), math.sin(ang)
        tx, ty = -ny, nx
        for b_idx, is_solid in enumerate(bars):
            r_bar = bar_radii[b_idx]
            bx = c + nx * r_bar
            by = c + ny * r_bar
            if is_solid:
                draw_rot_rect(bx, by, ang, solid_half_len, bar_half_thick, val=245)
            else:
                draw_rot_rect(bx - tx * seg_offset, by - ty * seg_offset, ang, seg_half_len, bar_half_thick, val=245)
                draw_rot_rect(bx + tx * seg_offset, by + ty * seg_offset, ang, seg_half_len, bar_half_thick, val=245)

    # 5. Inner concentric astrolabe rings & 8-pointed compass star geometry
    circle(446, width=6, val=195)
    circle(426, width=3, val=135)
    circle(292, width=6, val=205)
    circle(272, width=3, val=145)

    # 8-fold celestial compass arcs & spokes between r=292 and r=426
    for i in range(8):
        a = math.radians(i * 45.0)
        a_next = math.radians((i + 1) * 45.0)
        a_mid = math.radians(i * 45.0 + 22.5)
        d.line([(c + math.cos(a) * 292, c + math.sin(a) * 292), (c + math.cos(a) * 446, c + math.sin(a) * 446)], fill=175, width=4)
        # Delicate pointed star petal tips
        p0 = (c + math.cos(a) * 298, c + math.sin(a) * 298)
        p1 = (c + math.cos(a_mid) * 412, c + math.sin(a_mid) * 412)
        p2 = (c + math.cos(a_next) * 298, c + math.sin(a_next) * 298)
        d.line([p0, p1, p2], fill=165, width=4)

    # 6. Central geometric Taiji / Daoist swirl (pure linework, airy & non-distracting)
    r_taiji = 216.0
    circle(r_taiji, width=8, val=225)
    # S-curve constructed from two smooth semicircles along vertical axis
    r_half = r_taiji * 0.5
    s_pts_top = []
    for k in range(65):
        ang = math.radians(-90.0 + 180.0 * (k / 64.0))
        s_pts_top.append((c + math.cos(ang) * r_half, c - r_half + math.sin(ang) * r_half))
    d.line(s_pts_top, fill=220, width=7, joint="curve")
    s_pts_bot = []
    for k in range(65):
        ang = math.radians(90.0 + 180.0 * (k / 64.0))
        s_pts_bot.append((c + math.cos(ang) * r_half, c + r_half + math.sin(ang) * r_half))
    d.line(s_pts_bot, fill=220, width=7, joint="curve")

    # Two serene twin eyes (rings rather than heavy solid blobs so background stays whisper-light)
    eye_r = 28.0
    d.ellipse((c - eye_r, c - r_half - eye_r, c + eye_r, c - r_half + eye_r), outline=235, width=7)
    d.ellipse((c - eye_r, c + r_half - eye_r, c + eye_r, c + r_half + eye_r), outline=235, width=7)
    d.ellipse((c - 9, c - r_half - 9, c + 9, c - r_half + 9), fill=210)
    d.ellipse((c - 9, c + r_half - 9, c + 9, c + r_half + 9), fill=210)

    # Convert to antique-brass #C9A25A RGBA with ultra-subtle low alpha (~14.5% max alpha -> ~37/255)
    mask_f = np.asarray(mask_img, dtype=np.float32) / 255.0

    # Gentle radial vignette so the center & mid-rings read softly and the outer rim tapers gracefully
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    rr = np.sqrt(((xx - c) / (N * 0.5)) ** 2 + ((yy - c) / (N * 0.5)) ** 2)
    radial_mod = 0.84 + 0.16 * (1.0 - _smoothstep(0.65, 0.96, rr))

    # Target max alpha: ~14% (36 / 255), clamped strictly <= 40 (15.7%) inside 10-16% spec
    TARGET_MAX_ALPHA = 36.0
    alpha_hi = mask_f * radial_mod * TARGET_MAX_ALPHA

    brass = _hex_rgb("#C9A25A")
    rgb_hi = np.broadcast_to(brass[None, None, :], (N, N, 3)).copy()
    rgba_hi = np.dstack([rgb_hi, alpha_hi])

    out = _finalize_ssaa_rgba(rgba_hi, (512, 512), border_pad=2)
    out[..., 3] = np.minimum(out[..., 3], 40)
    out[out[..., 3] == 0, :3] = 0

    ORNAMENTS_DIR.mkdir(parents=True, exist_ok=True)
    dst = ORNAMENTS_DIR / "watermark_bagua.png"
    Image.fromarray(out, mode="RGBA").save(dst, optimize=True)
    max_a = int(out[..., 3].max())
    return {
        "name": "watermark_bagua",
        "path": str(dst),
        "size": [512, 512],
        "border2px_alpha": _border_max_alpha(out, 2),
        "max_alpha": max_a,
        "max_alpha_pct": round(max_a / 255.0 * 100.0, 1),
    }


def build_all_ornaments() -> list[dict]:
    return [
        generate_seal_vermilion(),
        generate_seal_jade(),
        generate_watermark_bagua(),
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
    """Build visual QC contact sheet showing all 9 painted banners (exact aspect ratio)
    and all 3 procedural ornaments on both dark rosewood #24150E and parchment #E3D4AE.
    """
    BG = (18, 12, 9, 255)
    ROSEWOOD = (0x24, 0x15, 0x0E, 255)
    PARCHMENT = (0xE3, 0xD4, 0xAE, 255)
    BRASS = (0xC9, 0xA2, 0x5A, 255)
    BONE = (0xE8, 0xD9, 0xB5, 255)
    INK = (0x2B, 0x21, 0x18, 255)
    CARD_FOOTER = (32, 20, 14, 255)

    # Layout dimensions
    W = 1980
    H = 2160
    canvas = Image.new("RGBA", (W, H), BG)
    draw = ImageDraw.Draw(canvas)

    f_title = _load_font(28)
    f_sec = _load_font(20)
    f_lbl = _load_font(15)
    f_sm = _load_font(13)

    draw.text(
        (28, 18),
        "LANE R1-ART VISUAL QC — 8 Event Banners (960x260) + 1 Tribulation Storm (960x220) + 3 Procedural Ornaments",
        fill=BRASS,
        font=f_title,
    )

    y = 66
    # --- Section 1: 8 Event Banners (exact aspect ratio 960x260, 2 cols x 4 rows) ---
    draw.text((28, y), "1. PAINTED EVENT CARD HEADER BANNERS — Exact 1:1 960x260 (3.69:1) Center Crop", fill=BONE, font=f_sec)
    y += 32

    gap_x = 18
    gap_y = 14
    card_w = 954
    # Preserve exact 960:260 aspect ratio -> 948 x 257 inside 3px brass frame
    img_w = 948
    img_h = round(img_w * 260 / 960)  # 257
    footer_h = 26
    card_h = img_h + footer_h + 6

    event_specs = [s for s in BANNER_SPECS if s["kind"] == "event"]
    for idx, spec in enumerate(event_specs):
        col = idx % 2
        row = idx // 2
        cx = 28 + col * (card_w + gap_x)
        cy = y + row * (card_h + gap_y)
        draw.rectangle((cx, cy, cx + card_w - 1, cy + card_h - 1), fill=CARD_FOOTER, outline=BRASS, width=1)
        p = BANNERS_DIR / f"{spec['key']}.png"
        status = "MISSING"
        if p.exists():
            im = Image.open(p).convert("RGBA")
            disp = im.resize((img_w, img_h), Image.LANCZOS)
            canvas.alpha_composite(disp, (cx + 3, cy + 3))
            status = f"{im.width}x{im.height} (AR={im.width / im.height:.2f})"
        draw.text((cx + 8, cy + img_h + 6), f"{spec['key']}.png  —  {spec['label']}   [{status}]", fill=BONE, font=f_sm)

    y += 4 * (card_h + gap_y) + 14

    # --- Section 2: 1 Heavenly Tribulation Storm Banner (exact 960x220 aspect ratio) ---
    draw.text((28, y), "2. PAINTED HEAVENLY TRIBULATION STORM BANNER — Exact 960x220 (4.36:1) Showcase", fill=BONE, font=f_sec)
    y += 32

    trib_path = BANNERS_DIR / "tribulation_storm.png"
    # Display at 1:1 (960x220) on left + full-width aspect-preserving preview (954x219) on right?
    # Better: center it nicely at 1440x330 (exact 1.5x of 960x220, exact 4.36:1 aspect ratio) or 1:1 960x220!
    # Let's show exact 1:1 960x220 on the left AND dark-card frame simulation on the right so both exact pixels & context are visible!
    tw, th = 960, 220
    draw.rectangle((28, y, 28 + tw + 6, y + th + 32), fill=CARD_FOOTER, outline=BRASS, width=1)
    t_status = "MISSING"
    if trib_path.exists():
        tim = Image.open(trib_path).convert("RGBA")
        canvas.alpha_composite(tim.resize((tw, th), Image.LANCZOS), (31, y + 3))
        t_status = f"{tim.width}x{tim.height} (AR={tim.width / tim.height:.2f})"
    draw.text((36, y + th + 8), f"tribulation_storm.png  (1:1 Native 960x220)   [{t_status}]", fill=BONE, font=f_sm)

    # Right half: Rose-tinted / Dark rosewood modal header mockup at exact aspect ratio (930x213)
    rx = 28 + tw + 24
    rw = 936
    rh = round((rw - 6) * 220 / 960)
    draw.rectangle((rx, y, rx + rw, y + th + 32), fill=ROSEWOOD, outline=BRASS, width=1)
    if trib_path.exists():
        tim = Image.open(trib_path).convert("RGBA")
        canvas.alpha_composite(tim.resize((rw - 6, rh), Image.LANCZOS), (rx + 3, y + 3))
    draw.text((rx + 8, y + th + 8), "tribulation_storm.png  (In-Context Rosewood Modal Header Frame)", fill=BONE, font=f_sm)

    y += th + 54

    # --- Section 3: 3 Procedural 4x-SSAA Ornaments on Dark Rosewood #24150E & Parchment #E3D4AE ---
    draw.text(
        (28, y),
        "3. PROCEDURAL 4x-SSAA ORNAMENTS — On Dark Rosewood (#24150E) & Parchment (#E3D4AE)",
        fill=BONE,
        font=f_sec,
    )
    y += 32

    sec3_h = H - y - 24
    # Left panel: seals (vermilion & jade) on Rosewood + Parchment at 128px, 64px, 32px
    seal_panel_w = 880
    draw.rectangle((28, y, 28 + seal_panel_w, y + sec3_h), fill=CARD_FOOTER, outline=BRASS, width=1)

    seals = [
        ("seal_vermilion.png", ORNAMENTS_DIR / "seal_vermilion.png"),
        ("seal_jade.png", ORNAMENTS_DIR / "seal_jade.png"),
    ]
    half_h = (sec3_h - 12) // 2
    for s_idx, (sname, spath) in enumerate(seals):
        sy = y + 6 + s_idx * half_h
        sh = half_h - 6
        # Left half: Rosewood #24150E; Right half: Parchment #E3D4AE
        hw = (seal_panel_w - 12) // 2
        draw.rectangle((34, sy, 34 + hw - 2, sy + sh - 24), fill=ROSEWOOD)
        draw.rectangle((34 + hw + 2, sy, 34 + seal_panel_w - 12, sy + sh - 24), fill=PARCHMENT)
        draw.text((44, sy + 6), "Rosewood #24150E", fill=BRASS, font=f_sm)
        draw.text((44 + hw + 2, sy + 6), "Parchment #E3D4AE", fill=INK, font=f_sm)

        info_str = "MISSING"
        if spath.exists():
            sim = Image.open(spath).convert("RGBA")
            sarr = np.asarray(sim)
            b2 = _border_max_alpha(sarr, 2)
            # Composite at 128px (1:1), 64px, and 36px on each surface
            sizes_x = [(128, 36), (64, 184), (36, 268)]
            for sz, ox in sizes_x:
                r_im = sim.resize((sz, sz), Image.LANCZOS)
                cy_off = sy + 28 + (148 - sz) // 2
                canvas.alpha_composite(r_im, (34 + ox, cy_off))
                canvas.alpha_composite(r_im, (34 + hw + 2 + ox, cy_off))
            info_str = f"{sim.width}x{sim.height} RGBA  border2px_alpha={b2}  max_alpha={int(sarr[..., 3].max())}"
        draw.text((38, sy + sh - 20), f"{sname}   [{info_str}]", fill=BONE, font=f_sm)

    # Right panel: watermark_bagua.png on Rosewood #24150E (1:1 alpha) + Parchment #E3D4AE (1:1 alpha) + 4x Boosted Alpha Check
    wm_x = 28 + seal_panel_w + 18
    wm_w = W - wm_x - 28
    draw.rectangle((wm_x, y, wm_x + wm_w, y + sec3_h), fill=CARD_FOOTER, outline=BRASS, width=1)

    wm_path = ORNAMENTS_DIR / "watermark_bagua.png"
    wm_info = "MISSING"
    if wm_path.exists():
        wim = Image.open(wm_path).convert("RGBA")
        warr = np.asarray(wim)
        b2 = _border_max_alpha(warr, 2)
        max_a = int(warr[..., 3].max())
        max_pct = max_a / 255.0 * 100.0
        wm_info = f"{wim.width}x{wim.height} RGBA  border2px_alpha={b2}  max_alpha={max_a} ({max_pct:.1f}%)"

        col_w = (wm_w - 24) // 3
        box_h = sec3_h - 46
        disp_sz = min(col_w - 20, box_h - 36)
        w_disp = wim.resize((disp_sz, disp_sz), Image.LANCZOS)

        # Boosted 4x alpha copy solely for geometry sharpness inspection
        boosted = warr.copy()
        boosted[..., 3] = np.clip(boosted[..., 3].astype(np.float32) * 4.5, 0, 255).astype(np.uint8)
        w_boost = Image.fromarray(boosted, mode="RGBA").resize((disp_sz, disp_sz), Image.LANCZOS)

        panels = [
            ("1:1 Alpha on Rosewood #24150E", ROSEWOOD, BRASS, w_disp),
            ("1:1 Alpha on Parchment #E3D4AE", PARCHMENT, INK, w_disp),
            ("4.5x Alpha Boost (Geometry QC)", ROSEWOOD, BRASS, w_boost),
        ]
        for p_idx, (ptitle, pfill, ptxt, pim) in enumerate(panels):
            px = wm_x + 8 + p_idx * (col_w + 4)
            py = y + 8
            draw.rectangle((px, py, px + col_w - 1, py + box_h), fill=pfill)
            draw.text((px + 8, py + 6), ptitle, fill=ptxt, font=f_sm)
            ox = px + (col_w - disp_sz) // 2
            oy = py + 28 + (box_h - 32 - disp_sz) // 2
            canvas.alpha_composite(pim, (ox, oy))

    draw.text((wm_x + 10, y + sec3_h - 26), f"watermark_bagua.png   [{wm_info}]", fill=BONE, font=f_sm)

    QC_OUT.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(QC_OUT, format="PNG", optimize=True)
    return QC_OUT


# =============================================================================
# CLI Main
# =============================================================================
def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Lane R1-Art UI Eyecandy Generator")
    p.add_argument("--dry", action="store_true", help="Print plan & estimated cost without API calls.")
    p.add_argument("--rebuild-only", action="store_true", help="Skip OpenAI API calls; re-crop banners, rebuild ornaments & QC.")
    p.add_argument("--ornaments-only", action="store_true", help="Only regenerate procedural ornaments & QC sheet.")
    p.add_argument("--force", action="store_true", help="Force regenerate raw masters even if cached (still capped at 9 calls).")
    p.add_argument("--workers", type=int, default=4, help="Concurrent OpenAI worker threads (default: 4).")
    p.add_argument("--crop-y", action="append", default=[], help="Override crop_y center for a banner, e.g. --crop-y event_road=0.45")
    return p.parse_args()


def main() -> int:
    args = parse_args()
    crop_overrides: dict[str, float] = {}
    for item in args.crop_y:
        if "=" in item:
            k, v = item.split("=", 1)
            crop_overrides[k.strip()] = float(v.strip())

    if args.dry:
        to_gen = [s for s in BANNER_SPECS if args.force or not (RAW_DIR / f"{s['key']}.png").exists()]
        print(f"[DRY] Model={OPENAI_MODEL} quality={OPENAI_QUALITY} size={OPENAI_SIZE} format={OPENAI_OUTPUT_FORMAT} bg={OPENAI_BACKGROUND}")
        print(f"[DRY] Planned OpenAI calls: {len(to_gen)} / {MAX_API_CALLS} max (~${len(to_gen) * EST_COST_PER_IMAGE_USD:.3f} USD)")
        for s in BANNER_SPECS:
            cached = (RAW_DIR / f"{s['key']}.png").exists()
            print(f"  - {s['key']:20s} target={s['target_size']} cached={cached}")
        print("[DRY] Procedural ornaments ($0): seal_vermilion (128x128), seal_jade (128x128), watermark_bagua (512x512)")
        print(f"[DRY] QC Sheet: {QC_OUT}")
        return 0

    if not args.ornaments_only and not args.rebuild_only:
        to_gen = [s for s in BANNER_SPECS if args.force or not (RAW_DIR / f"{s['key']}.png").exists()]
        if len(to_gen) > MAX_API_CALLS:
            raise RuntimeError(f"Refusing to run: {len(to_gen)} calls exceed MAX_API_CALLS={MAX_API_CALLS}")
        if to_gen:
            api_key = read_openai_api_key()
            print(
                f"[OPENAI] Generating {len(to_gen)} painted banners via {OPENAI_MODEL} "
                f"(quality={OPENAI_QUALITY}, size={OPENAI_SIZE}, workers={args.workers})...",
                flush=True,
            )
            errors: list[tuple[str, str]] = []
            with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, min(args.workers, 6))) as ex:
                futs = {ex.submit(generate_one_banner, s, api_key, args.force): s["key"] for s in to_gen}
                for fut in concurrent.futures.as_completed(futs):
                    key = futs[fut]
                    try:
                        _, status, meta = fut.result()
                        if status == "ok":
                            print(f"  [OK]   {key:20s} ({meta['elapsed_sec']}s, slot {meta['slot']}/{MAX_API_CALLS})", flush=True)
                        else:
                            print(f"  [SKIP] {key:20s}", flush=True)
                    except Exception as exc:
                        print(f"  [FAIL] {key:20s}: {exc}", flush=True)
                        errors.append((key, str(exc)))
            if errors:
                print(f"[ERROR] {len(errors)} banner(s) failed to generate; aborting cleanly.", flush=True)
                return 1
        else:
            print("[OPENAI] All 9 raw banner masters already cached (0 API calls).", flush=True)

    if not args.ornaments_only:
        print("[CROP] Cropping & Lanczos-resizing 9 banners -> assets/art/ui_banners/ ...", flush=True)
        for s in BANNER_SPECS:
            info = process_banner(s, crop_overrides.get(s["key"]))
            print(f"  [BANNER] {info['key']:20s} -> {info['size'][0]}x{info['size'][1]} crop={info['crop_box']}", flush=True)

    print("[PROC] Building 3 procedural 4x-SSAA ornaments -> assets/ui/ornaments/ ...", flush=True)
    for info in build_all_ornaments():
        print(f"  [ORN]    {info['name']:20s} -> {info['size'][0]}x{info['size'][1]} border2px={info['border2px_alpha']} max_a={info['max_alpha']}", flush=True)

    qc_path = build_qc_sheet()
    print(f"[QC]   Contact sheet written -> {qc_path}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
