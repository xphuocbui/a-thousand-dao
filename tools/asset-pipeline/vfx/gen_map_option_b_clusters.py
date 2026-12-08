#!/usr/bin/env python3
"""Generate 12 hand-painted elemental Option-B map spirit-vein sparkle & wisp cluster sprites.

STANDING POLICY (MANDATORY):
  - STRICTLY OpenAI `POST https://api.openai.com/v1/images/generations`
  - STRICTLY `model="gpt-image-2.6-sunburst"`, `size="1024x1024"`, `quality="low"` ONLY.
  - NEVER `"medium"` or `"high"`, NEVER `/v1/images/edits`, NEVER Gemini.
  - Reads `OPENAI_API_KEY` from Windows `HKCU\\Environment` (fallback `os.environ`);
    NEVER prints or logs the key.

Outputs:
  - Raw 1024x1024 PNG cache: `build/vfx-sfx-staging/map_option_b/raw/<stem>.png`
  - Final 512x512 RGB WebP (q=90, bdr==0, dr==255): `assets/vfx/map/<stem>.webp`
  - 3x4 labeled contact sheet: `build/vfx-sfx-staging/map_option_b/map_b_clusters_sheet.png`

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_map_option_b_clusters.py --plan
  python -I tools/asset-pipeline/vfx/gen_map_option_b_clusters.py --workers 6
  python -I tools/asset-pipeline/vfx/gen_map_option_b_clusters.py --only map_b_hoa_ember,map_b_loi_thunder
  python -I tools/asset-pipeline/vfx/gen_map_option_b_clusters.py --rebuild-only
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import io
import json
import math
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
ASSETS_DIR = REPO_ROOT / "assets" / "vfx" / "map"
STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "map_option_b"
RAW_DIR = STAGING_DIR / "raw"
SHEET_PATH = STAGING_DIR / "map_b_clusters_sheet.png"
METRICS_PATH = STAGING_DIR / "metrics.json"

OPENAI_GENERATIONS_URL = "https://api.openai.com/v1/images/generations"
OPENAI_MODEL = "gpt-image-2.6-sunburst"
OPENAI_SIZE = "1024x1024"
OPENAI_QUALITY = "low"  # MANDATORY: strictly "low" ONLY
MIN_REQUEST_INTERVAL_SEC = 0.8

FINAL_SIZE = 512
WEBP_QUALITY = 90
MIN_DYNAMIC_RANGE = 250

_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0


@dataclass(frozen=True)
class ClusterSpec:
    stem: str
    element: str
    label: str
    motif: str
    flow_note: str
    radial_start: float = 0.74
    radial_end: float = 0.95

    @property
    def raw_path(self) -> Path:
        return RAW_DIR / f"{self.stem}.png"

    @property
    def out_path(self) -> Path:
        return ASSETS_DIR / f"{self.stem}.webp"


STYLE_HEADER = (
    "Single 2D game VFX atmospheric overlay sprite texture in Song-Ming Chinese Xianxia "
    "hand-painted ink-wash and glowing silk-spirit style, designed to composite cleanly "
    "over a bright painted parchment world map without obscuring terrain details. "
    "EXACT COMPOSITION STRUCTURE: An airy, organic, asymmetrical cluster occupying the "
    "central 68% circular area of the square canvas, leaving 70%+ of the total image as "
    "completely empty uniform solid PURE PITCH-BLACK (#000000) void and AT LEAST 15% pure "
    "pitch-black empty margin around ALL FOUR EDGES and corners so ZERO wisps, stars, or "
    "glow ever touch or clip any edge. "
    "Inside the central cluster, weave together ONLY three delicate elements: "
    "(1) 2 to 3 razor-delicate, airy, translucent S-curving painterly spirit-qi silk ribbons "
    "and gossamer vapor filaments flowing in varied diagonal/curved multidirectional arcs "
    "with fine luminous stardust trails along their edges; "
    "(2) 3 to 5 crisp sparkling 4-point starlight glints of varied sizes; "
    "(3) 12 to 18 tiny scattered luminous diamond firefly motes and fine twinkling dust specks. "
    "CRITICAL LIGHTNESS & CLARITY: Pure self-illuminated jewel-toned energy brushwork with "
    "high contrast against pure #000000 black void, ultra-airy and delicate so painted map "
    "mountains and rivers shine clearly right through the gaps between ribbons and sparkles. "
    "STRICT PROHIBITIONS: ZERO heavy opaque cloud blobs, ZERO solid smoke puffs, ZERO circular "
    "rings or mandala frames, ZERO geometric grids or straight vertical lines, ZERO icons or "
    "objects, ZERO mountains/terrain/characters, ZERO grey background haze, ZERO borders, "
    "ZERO text, ZERO Chinese/hanzi characters, ZERO letters, ZERO numbers, ZERO watermarks — "
    "strictly uniform solid pure #000000 black void background."
)


CLUSTERS_12: tuple[ClusterSpec, ...] = (
    ClusterSpec(
        stem="map_b_quang_gold",
        element="quang",
        label="1. Quang (Light) — Imperial Champagne-Gold",
        motif=(
            "Radiant Light (Quang) spirit-vein sparkle cluster: luminous imperial champagne-gold, "
            "warm sunlit amber-gold, and incandescent pearl-white gossamer silk-wisps weaving gently "
            "with crisp golden-white 4-point starlight glints, floating warm-gold diamond firefly motes, "
            "and airy sunlit stardust trails."
        ),
        flow_note="Asymmetrical graceful S-curving sweep flowing diagonally from lower-left toward upper-right with a smaller counter-curling upper wisp.",
    ),
    ClusterSpec(
        stem="map_b_moc_jade_a",
        element="moc",
        label="2. Moc (Wood A) — Celadon-Emerald Jade",
        motif=(
            "Ethereal Wood (Moc) spirit-vein sparkle cluster: luminous celadon-emerald, fresh jade-green, "
            "and soft chartreuse-gold winding spirit-qi ribbons weaving organically with glowing tiny "
            "emerald-white forest firefly diamonds, crisp pale-jade 4-point star glints, and delicate "
            "leaf-sparkle stardust."
        ),
        flow_note="Two intertwined serpentine S-curving ribbons drifting diagonally from lower-left to upper-right with lively scattered fireflies around the curves.",
    ),
    ClusterSpec(
        stem="map_b_moc_jade_b",
        element="moc",
        label="3. Moc (Wood B) — Viridian-Jade & Spring-Gold",
        motif=(
            "Distinct Wood (Moc) spirit-vein sparkle cluster variation: airy viridian-jade, translucent "
            "seafoam-emerald, and pale spring-gold diagonal curling vapor threads with scattered "
            "bright emerald-white diamond glints, delicate 4-point stars, and fine floating spirit dust."
        ),
        flow_note="Distinct asymmetrical sweeping flow curving from upper-left down-and-across to lower-right with a wispy curling fork toward the top.",
    ),
    ClusterSpec(
        stem="map_b_hoa_ember",
        element="hoa",
        label="4. Hoa (Fire) — Molten Vermilion & Amber-Gold",
        motif=(
            "Luminous Fire (Hoa) spirit-vein ember cluster: sinuous curling molten vermilion-orange, "
            "glowing cinnabar-crimson, and warm incandescent amber-gold ember silk ribbons, dancing "
            "fiery golden-white 4-point star-sparks, floating bright orange-gold diamond cinders, "
            "and delicate trailing ember stardust."
        ),
        flow_note="Lively curling flame-silk arcs sweeping diagonally upward-right and curling back in airy S-scrolls, strictly gossamer wisps with zero bulky fireballs.",
    ),
    ClusterSpec(
        stem="map_b_thuy_aqua",
        element="thuy",
        label="5. Thuy (Water) — Aquamarine-Cyan & Silver-Turquoise",
        motif=(
            "Flowing Water (Thuy) spirit-vein mist-sparkle cluster: undulating aquamarine-cyan, "
            "clear cerulean-turquoise, and shimmering silver-aqua liquid mist-silk ribbons with "
            "sparkling aqua-white dew-droplet diamond glints, crisp ice-cyan 4-point stars, and "
            "soft drifting liquid stardust."
        ),
        flow_note="Graceful undulating wave-like ribbons gliding smoothly across a gentle horizontal-diagonal S-curve with shimmering water motes.",
    ),
    ClusterSpec(
        stem="map_b_kim_sword_a",
        element="kim",
        label="6. Kim (Metal A) — Sword-Silver & Champagne-Gold",
        motif=(
            "Refined Metal (Kim) sword-qi sparkle cluster: graceful sweeping sword-silver, luminous "
            "platinum-white, and pale champagne-gold razor-delicate qi-streams with crisp needle-sharp "
            "white-gold 4-point starlight glints, gleaming pale-gold diamond motes, and fine metallic dust."
        ),
        flow_note="Sweeping taut crescent-curved blade-qi ribbons arcing gracefully in complementary diagonal strokes with sharp luminous glints.",
    ),
    ClusterSpec(
        stem="map_b_kim_sword_b",
        element="kim",
        label="7. Kim (Metal B) — Platinum-White & Warm Brass-Gold",
        motif=(
            "Distinct Metal (Kim) spirit-qi sparkle cluster variation: slender gleaming platinum-white, "
            "cool silver-blue, and warm antique brass-gold curved spirit trails with scattered bright "
            "metallic diamond sparkles, crisp white-gold 4-point stars, and delicate luminous shimmer."
        ),
        flow_note="Asymmetrical crossed sweeping arcs curving gracefully in opposite diagonal arcs with airy separation and crisp sparks.",
    ),
    ClusterSpec(
        stem="map_b_tho_amber",
        element="tho",
        label="8. Tho (Earth) — Imperial Amber-Ochre & Antique Gold",
        motif=(
            "Grounded Earth (Tho) spirit-vein dust cluster: swirling warm imperial amber-ochre, "
            "honeyed topaz, and glowing antique-gold spirit-vein ribbons with faceted golden-ivory "
            "diamond mineral glints, warm sunlit 4-point stars, and drifting golden dust specks."
        ),
        flow_note="Rolling, sinuous mountain-vein ribbon curls drifting lazily along gentle diagonal S-bends with rich warm mineral sparkles.",
    ),
    ClusterSpec(
        stem="map_b_loi_thunder",
        element="loi",
        label="9. Loi (Thunder) — Electric-Violet & Sky-Cyan",
        motif=(
            "Crackling Thunder (Loi) spirit-vein sparkle cluster: delicate wispy branching electric-violet, "
            "amethyst-indigo, and bright sky-cyan crackling spirit-filaments woven with airy storm-wisps, "
            "crisp pale-violet and cyan-white 4-point static stars, and tiny sharp electric diamond sparks."
        ),
        flow_note="Dynamic asymmetrical arcing storm-filaments curving diagonally with delicate branching wisps and lively crisp sparks, zero thick solid lightning bolts.",
    ),
    ClusterSpec(
        stem="map_b_bang_frost",
        element="bang",
        label="10. Bang (Ice) — Glacier-White & Icy Frost-Blue",
        motif=(
            "Crystalline Ice (Bang) frost-vein sparkle cluster: sweeping glacier-white, luminous "
            "icy frost-blue, and pale crystal-azure spindrift mist curls with tiny twinkling 4-point "
            "snowflake starlight glints, drifting icy-white diamond frost crystals, and delicate frost dust."
        ),
        flow_note="Gentle sweeping glacier-wind ribbons curling diagonally downward-right in airy frost tendrils with crisp sparkling ice crystals.",
    ),
    ClusterSpec(
        stem="map_b_am_shadow",
        element="am",
        label="11. Am (Darkness) — Lunar-Lavender & Amethyst-Indigo",
        motif=(
            "Mystic Darkness (Am) lunar spirit-vein cluster: coiling luminous lunar-lavender, "
            "ethereal amethyst-violet, and twilight indigo-plum incense wisps with ghostly pale-violet "
            "and silver-lavender diamond lantern motes, soft silver-plum 4-point stars, and fine twilight dust."
        ),
        flow_note="Hypnotic coiling incense-smoke S-curls winding organically in graceful asymmetrical loops with luminous ghostly violet fireflies.",
    ),
    ClusterSpec(
        stem="map_b_phong_wind",
        element="phong",
        label="12. Phong (Wind) — Sky-Mint & Celadon-White",
        motif=(
            "Sweeping Wind (Phong) spirit-current cluster: airy sky-mint, translucent pale celadon-white, "
            "and luminous sea-breeze turquoise wind-stream silk ribbons with fluttering mint-white "
            "diamond wind-motes, crisp silver-mint 4-point starlight glints, and swift wispy trails."
        ),
        flow_note="Long, swift, billowing breeze ribbons streaming fluidly across a sweeping curved arc with airy fluttering motes trailing behind.",
    ),
)

SPECS_BY_STEM = {s.stem: s for s in CLUSTERS_12}


def build_prompt(spec: ClusterSpec) -> str:
    return f"{STYLE_HEADER} MOTIF: {spec.motif} FLOW DIRECTION: {spec.flow_note}"


def load_openai_api_key() -> str:
    """Read OPENAI_API_KEY from Windows HKCU\\Environment, falling back to os.environ."""
    if sys.platform == "win32":
        try:
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Environment") as key:
                val, _ = winreg.QueryValueEx(key, "OPENAI_API_KEY")
                if isinstance(val, str) and val.strip():
                    return val.strip()
        except OSError:
            pass
    env_val = os.environ.get("OPENAI_API_KEY", "").strip()
    if env_val:
        return env_val
    raise RuntimeError("OPENAI_API_KEY was not found in HKCU\\Environment or process environment.")


def _pace_request() -> None:
    global _NEXT_REQUEST_TS
    with _PACE_LOCK:
        now = time.monotonic()
        if now < _NEXT_REQUEST_TS:
            time.sleep(_NEXT_REQUEST_TS - now)
        _NEXT_REQUEST_TS = time.monotonic() + MIN_REQUEST_INTERVAL_SEC


def call_openai_with_backoff(api_key: str, prompt: str, stem: str, max_attempts: int = 6) -> bytes:
    """Invoke OpenAI POST /v1/images/generations strictly with gpt-image-2.6-sunburst & quality='low'."""
    assert OPENAI_MODEL == "gpt-image-2.6-sunburst"
    assert OPENAI_QUALITY == "low"
    assert OPENAI_SIZE == "1024x1024"

    payload = json.dumps(
        {
            "model": OPENAI_MODEL,
            "prompt": prompt,
            "size": OPENAI_SIZE,
            "quality": OPENAI_QUALITY,
            "n": 1,
        }
    ).encode("utf-8")

    last_err = ""
    for attempt in range(max_attempts):
        _pace_request()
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
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                resp_doc = json.loads(resp.read().decode("utf-8"))
            data_list = resp_doc.get("data") or []
            if not data_list:
                raise RuntimeError("OpenAI images/generations returned empty data")
            first = data_list[0]
            b64_val = first.get("b64_json")
            if isinstance(b64_val, str) and b64_val:
                return base64.b64decode(b64_val)
            url_val = first.get("url")
            if isinstance(url_val, str) and url_val:
                with urllib.request.urlopen(url_val, timeout=120) as dl:
                    return dl.read()
            raise RuntimeError("OpenAI response missing b64_json and url")
        except urllib.error.HTTPError as exc:
            status_code = exc.code
            err_body = exc.read().decode("utf-8", errors="replace")[:320]
            last_err = f"HTTP {status_code}: {err_body}"
            if status_code in (429, 500, 502, 503, 504) and attempt < max_attempts - 1:
                delay = min(60.0, (4.0 * (2**attempt)) + random.uniform(0.5, 1.8))
                print(f"[{stem}] HTTP {status_code} retry in {delay:.1f}s...", flush=True)
                time.sleep(delay)
                continue
            break
        except Exception as exc:
            last_err = str(exc)[:260]
            if attempt < max_attempts - 1:
                delay = min(45.0, (3.0 * (2**attempt)) + random.uniform(0.4, 1.4))
                print(f"[{stem}] transient error retry in {delay:.1f}s...", flush=True)
                time.sleep(delay)
                continue
            break
    raise RuntimeError(f"OpenAI generation failed for {stem}: {last_err}")


def _build_radial_feather_mask(size: int, r_start: float = 0.74, r_end: float = 0.95) -> np.ndarray:
    """Smooth circular cosine feathering so sprites rotate cleanly 0..360 deg with zero box clipping."""
    coords = (np.arange(size, dtype=np.float32) + 0.5) / (size * 0.5) - 1.0
    yy, xx = np.meshgrid(coords, coords, indexing="ij")
    rr = np.sqrt(xx * xx + yy * yy)
    t = np.clip((rr - r_start) / max(1e-6, r_end - r_start), 0.0, 1.0)
    mask = 0.5 * (1.0 + np.cos(math.pi * t))
    mask[rr >= r_end] = 0.0
    return mask.astype(np.float32)


def _measure_border_max(arr_u8: np.ndarray) -> int:
    return int(
        max(
            arr_u8[0, :, :].max(),
            arr_u8[-1, :, :].max(),
            arr_u8[:, 0, :].max(),
            arr_u8[:, -1, :].max(),
        )
    )


def _measure_dynamic_range(arr_u8: np.ndarray) -> int:
    return int(arr_u8.max()) - int(arr_u8.min())


def postprocess_cluster(raw_img: Image.Image, spec: ClusterSpec) -> tuple[Image.Image, dict[str, Any]]:
    """Convert raw 1024x1024 PNG into clean 512x512 RGB WebP source (bdr==0, dr==255)."""
    resized = raw_img.convert("RGB").resize((FINAL_SIZE, FINAL_SIZE), Image.Resampling.LANCZOS)
    arr = np.asarray(resized, dtype=np.float32)

    # Adaptive corner-floor subtraction so background becomes pure #000000
    c = 28
    corners = np.concatenate(
        [
            arr[:c, :c, :].reshape(-1, 3),
            arr[:c, -c:, :].reshape(-1, 3),
            arr[-c:, :c, :].reshape(-1, 3),
            arr[-c:, -c:, :].reshape(-1, 3),
        ],
        axis=0,
    )
    corner_p95 = np.percentile(corners, 95, axis=0)
    floor = np.clip(np.maximum(corner_p95 + 3.0, 8.0), 8.0, 36.0)
    scale = 255.0 / (255.0 - floor)
    cleaned = np.clip((arr - floor[None, None, :]) * scale[None, None, :], 0.0, 255.0)

    # Circular radial feathering for seamless 360-degree rotation
    mask = _build_radial_feather_mask(FINAL_SIZE, spec.radial_start, spec.radial_end)
    feathered = cleaned * mask[:, :, None]

    # Suppress dim diffuse ambient haze while keeping luminous ribbons, 4-pt stars, and diamond fireflies
    # razor-crisp and matching map_spirit_sparkle_cluster's airy 75%+ empty-void profile (preserves hue).
    max_ch = feathered.max(axis=2) / 255.0
    haze_frac = float((max_ch >= 0.12).mean())
    if haze_frac > 0.16:
        # Smooth adaptive haze floor + gentle power curve that melts muddy outer cloud fog without clipping filaments
        haze_cut = float(np.clip((haze_frac - 0.14) * 0.42, 0.04, 0.15))
        haze_gamma = float(np.clip(1.0 + (haze_frac - 0.14) * 1.45, 1.12, 1.52))
        norm = np.clip((max_ch - haze_cut) / max(1e-5, 1.0 - haze_cut), 0.0, 1.0)
        remapped = np.power(norm, haze_gamma)
        gain = np.where(max_ch > 1e-5, remapped / np.maximum(max_ch, 1e-5), 0.0)
        feathered = np.clip(feathered * gain[:, :, None], 0.0, 255.0)

    # Normalize highlight peak cleanly to 255 so dr == 255
    peak = float(feathered.max())
    if peak > 1.0:
        feathered = np.clip(feathered * (255.0 / peak), 0.0, 255.0)

    # Hard zero outermost 6px border
    feathered[:6, :, :] = 0.0
    feathered[-6:, :, :] = 0.0
    feathered[:, :6, :] = 0.0
    feathered[:, -6:, :] = 0.0

    out_u8 = np.clip(np.rint(feathered), 0, 255).astype(np.uint8)
    luma = 0.299 * out_u8[:, :, 0] + 0.587 * out_u8[:, :, 1] + 0.114 * out_u8[:, :, 2]
    coverage_pct = round(float((luma >= 12.0).mean() * 100.0), 1)
    metrics = {
        "corner_floor": [round(float(x), 1) for x in floor],
        "pre_bdr": _measure_border_max(out_u8),
        "pre_dr": _measure_dynamic_range(out_u8),
        "mean_luma": round(float(luma.mean()), 2),
        "coverage_pct": coverage_pct,
    }
    return Image.fromarray(out_u8, mode="RGB"), metrics


def encode_clean_webp(img: Image.Image, quality: int = WEBP_QUALITY) -> tuple[bytes, int, int]:
    best_bytes: bytes | None = None
    best_bdr = 999
    best_dr = 0
    for meth in (6, 4, 2, 0):
        buf = io.BytesIO()
        img.save(buf, format="WEBP", quality=quality, method=meth)
        data = buf.getvalue()
        dec = np.asarray(Image.open(io.BytesIO(data)).convert("RGB"), dtype=np.uint8)
        bdr = _measure_border_max(dec)
        dr = _measure_dynamic_range(dec)
        if bdr < best_bdr or (bdr == best_bdr and dr > best_dr):
            best_bdr = bdr
            best_dr = dr
            best_bytes = data
        if bdr == 0 and dr == 255:
            return data, bdr, dr
    assert best_bytes is not None
    return best_bytes, best_bdr, best_dr


def _load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    cands = (
        ["C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf"]
        if bold
        else ["C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"]
    )
    for p in cands:
        if Path(p).exists():
            try:
                return ImageFont.truetype(p, size)
            except OSError:
                pass
    return ImageFont.load_default()


def build_contact_sheet(metrics_by_stem: dict[str, dict[str, Any]]) -> None:
    """Build 3x4 labeled contact sheet of all 12 Option-B elemental clusters."""
    cols, rows = 4, 3
    cell = 420
    pad = 18
    hdr_h = 74
    label_h = 44
    total_w = pad + cols * (cell + pad)
    total_h = hdr_h + pad + rows * (cell + label_h + pad)
    canvas = Image.new("RGB", (total_w, total_h), (18, 16, 15))
    dr = ImageDraw.Draw(canvas)

    f_title = _load_font(24, bold=True)
    f_sub = _load_font(14, bold=False)
    f_lbl = _load_font(15, bold=True)
    f_meta = _load_font(12, bold=False)

    dr.rectangle([0, 0, total_w, hdr_h], fill=(26, 21, 17))
    dr.line([(0, hdr_h - 1), (total_w, hdr_h - 1)], fill=(180, 146, 82), width=2)
    dr.text(
        (pad, 12),
        "OPTION-B ELEMENTAL SPIRIT-VEIN CLUSTERS — 12 PAINTED SPRITES (512x512 RGB WebP q=90, quality=low)",
        font=f_title,
        fill=(246, 228, 184),
    )
    dr.text(
        (pad, 44),
        "Model: gpt-image-2.6-sunburst | Pure #000000 void | Circular radial feathering | Airy S-curving ribbons + 4-pt stars + diamond fireflies",
        font=f_sub,
        fill=(192, 182, 166),
    )

    for idx, spec in enumerate(CLUSTERS_12):
        r = idx // cols
        c = idx % cols
        x0 = pad + c * (cell + pad)
        y0 = hdr_h + pad + r * (cell + label_h + pad)
        dr.rectangle([x0 - 1, y0 - 1, x0 + cell + 1, y0 + label_h + cell + 1], fill=(28, 24, 20), outline=(90, 78, 60), width=1)
        dr.text((x0 + 8, y0 + 5), spec.label, font=f_lbl, fill=(242, 226, 186))
        m = metrics_by_stem.get(spec.stem, {})
        meta_txt = (
            f"{spec.stem} | bdr={m.get('bdr', '?')} dr={m.get('dr', '?')} "
            f"cov={m.get('coverage_pct', '?')}% luma={m.get('mean_luma', '?')} {m.get('size_kb', '?')}KB"
        )
        dr.text((x0 + 8, y0 + 25), meta_txt, font=f_meta, fill=(176, 170, 158))
        if spec.out_path.exists():
            with Image.open(spec.out_path) as im:
                thumb = im.convert("RGB").resize((cell, cell), Image.Resampling.LANCZOS)
            canvas.paste(thumb, (x0, y0 + label_h))

    SHEET_PATH.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(SHEET_PATH, format="PNG")
    print(f"[sheet] Saved contact sheet: {SHEET_PATH} ({canvas.size[0]}x{canvas.size[1]})", flush=True)


def process_one(spec: ClusterSpec, api_key: str | None, rebuild_only: bool, force_regen: bool) -> dict[str, Any]:
    t0 = time.perf_counter()
    if rebuild_only or (not force_regen and spec.raw_path.exists()):
        if not spec.raw_path.exists():
            raise FileNotFoundError(f"Missing cached raw PNG for {spec.stem}: {spec.raw_path}")
        raw_img = Image.open(spec.raw_path).convert("RGB")
        status = "rebuilt"
    else:
        assert api_key is not None
        raw_bytes = call_openai_with_backoff(api_key=api_key, prompt=build_prompt(spec), stem=spec.stem)
        raw_img = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
        spec.raw_path.parent.mkdir(parents=True, exist_ok=True)
        raw_img.save(spec.raw_path, format="PNG")
        status = "generated"

    final_img, pp = postprocess_cluster(raw_img, spec)
    webp_bytes, bdr, dr = encode_clean_webp(final_img, quality=WEBP_QUALITY)
    spec.out_path.parent.mkdir(parents=True, exist_ok=True)
    spec.out_path.write_bytes(webp_bytes)

    elapsed = round(time.perf_counter() - t0, 1)
    size_kb = round(spec.out_path.stat().st_size / 1024.0, 2)
    rec = {
        "stem": spec.stem,
        "element": spec.element,
        "status": status,
        "elapsed_s": elapsed,
        "size_kb": size_kb,
        "bdr": bdr,
        "dr": dr,
        **pp,
    }
    print(
        f"[{spec.stem}] {status} {elapsed}s {size_kb}KB bdr={bdr} dr={dr} cov={pp['coverage_pct']}% luma={pp['mean_luma']}",
        flush=True,
    )
    return rec


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate 12 Option-B elemental spirit-vein cluster sprites (quality=low)")
    parser.add_argument("--plan", action="store_true", help="Print generation plan without making API calls")
    parser.add_argument("--workers", type=int, default=6, help="Parallel worker threads (default: 6)")
    parser.add_argument("--only", type=str, default="", help="Comma-separated stems to force-regenerate")
    parser.add_argument("--rebuild-only", action="store_true", help="Re-postprocess cached raw PNGs without API calls")
    args = parser.parse_args()

    if args.only:
        stems = [s.strip() for s in args.only.split(",") if s.strip()]
        unknown = [s for s in stems if s not in SPECS_BY_STEM]
        if unknown:
            print(f"Unknown --only stems: {unknown}", file=sys.stderr)
            return 2
        targets = [SPECS_BY_STEM[s] for s in stems]
        force_regen = not args.rebuild_only
    else:
        targets = list(CLUSTERS_12)
        force_regen = False

    if args.plan:
        print(f"Plan: {len(targets)} sprites | model={OPENAI_MODEL} size={OPENAI_SIZE} quality={OPENAI_QUALITY}")
        for s in targets:
            cached = "cached" if s.raw_path.exists() else "new"
            print(f"  - {s.stem:22s} [{s.element:5s}] ({cached}) -> {s.out_path.relative_to(REPO_ROOT)}")
        return 0

    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    need_api = any(force_regen or not s.raw_path.exists() for s in targets) and not args.rebuild_only
    api_key = load_openai_api_key() if need_api else None

    existing_metrics: dict[str, dict[str, Any]] = {}
    if METRICS_PATH.exists():
        try:
            existing_metrics = json.loads(METRICS_PATH.read_text(encoding="utf-8"))
        except Exception:
            existing_metrics = {}

    errors: list[str] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, min(args.workers, 6))) as pool:
        futs = {pool.submit(process_one, s, api_key, args.rebuild_only, force_regen): s.stem for s in targets}
        for fut in concurrent.futures.as_completed(futs):
            stem = futs[fut]
            try:
                rec = fut.result()
                existing_metrics[stem] = rec
            except Exception as exc:
                errors.append(f"{stem}: {exc}")
                print(f"[{stem}] ERROR: {exc}", file=sys.stderr, flush=True)

    METRICS_PATH.parent.mkdir(parents=True, exist_ok=True)
    METRICS_PATH.write_text(json.dumps(existing_metrics, indent=2), encoding="utf-8")
    build_contact_sheet(existing_metrics)

    if errors:
        print(f"Completed with {len(errors)} errors: {errors}", file=sys.stderr)
        return 1

    bad = [
        k for k, v in existing_metrics.items()
        if int(v.get("bdr", 99)) != 0 or int(v.get("dr", 0)) < MIN_DYNAMIC_RANGE
    ]
    if bad:
        print(f"WARNING: sprites outside metric target (bdr==0, dr>={MIN_DYNAMIC_RANGE}): {bad}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
