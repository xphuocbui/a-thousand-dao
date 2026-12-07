#!/usr/bin/env python3
"""Generate 19 luminous additive-ready Song-Ming Xianxia VFX textures via OpenAI Image API.

Phase A1 of the Living Xianxia Duel Upgrade:
  - 18 directional spirit-energy projectiles (512x256 RGB WebP, pointing strictly RIGHT ->)
    saved under `assets/vfx/projectiles/<id>.webp`.
  - 1 seamless tileable Daoist hexagonal cloud-scroll ward shell texture (512x512 RGB WebP)
    saved at `assets/vfx/wards/ward_hex_cloud_shell.webp`.
  - 1 labeled 5x4 visual verification contact sheet at
    `build/vfx-sfx-staging/living_duel_19_assets_contact.png`.

Uses OpenAI Image API (`POST https://api.openai.com/v1/images/generations`) with stdlib
`urllib.request` ONLY (zero Google / Gemini API calls). Defaults to model
`gpt-image-2.6-sunburst` (fallback `gpt-image-2` only if the endpoint rejects the model
name), `quality="low"`, `size="1024x1024"`, `n=1`.

Fair / Non-Blocking QC Policy:
  Every generated image is preserved cleanly in `build/vfx-sfx-staging/living_duel_raw/`
  and post-processed deterministically without silently discarding art on strict thresholds.

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_living_duel_projectiles_openai.py
  python -I tools/asset-pipeline/vfx/gen_living_duel_projectiles_openai.py --skip-existing --workers 4
  python -I tools/asset-pipeline/vfx/gen_living_duel_projectiles_openai.py --only proj_spirit_sword,proj_fire_phoenix
  python -I tools/asset-pipeline/vfx/gen_living_duel_projectiles_openai.py --flip-h proj_water_dragon
  python -I tools/asset-pipeline/vfx/gen_living_duel_projectiles_openai.py --contact-only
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
PROJECTILES_DIR = REPO_ROOT / "assets" / "vfx" / "projectiles"
WARDS_DIR = REPO_ROOT / "assets" / "vfx" / "wards"
STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging"
RAW_DIR = STAGING_DIR / "living_duel_raw"
CONTACT_SHEET_PATH = STAGING_DIR / "living_duel_19_assets_contact.png"

OPENAI_GENERATIONS_URL = "https://api.openai.com/v1/images/generations"
OPENAI_PRIMARY_MODEL = "gpt-image-2.6-sunburst"
OPENAI_FALLBACK_MODEL = "gpt-image-2"
OPENAI_IMAGE_SIZE = "1024x1024"
OPENAI_DEFAULT_QUALITY = "low"
OPENAI_MIN_REQUEST_INTERVAL_SEC = 1.2

PROJ_WIDTH = 512
PROJ_HEIGHT = 256
WARD_SIZE = 512
WEBP_QUALITY = 92
PEDESTAL_FLOOR = 8.0
LUMA_CROP_THRESHOLD = 16.0
BORDER_FEATHER_FRAC = 0.08

_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0


@dataclass(frozen=True)
class VfxAssetSpec:
    """Specification for one Living Duel VFX texture."""

    asset_id: str
    kind: str  # "projectile" or "ward"
    label: str
    motif_prompt: str

    @property
    def output_path(self) -> Path:
        if self.kind == "ward":
            return WARDS_DIR / f"{self.asset_id}.webp"
        return PROJECTILES_DIR / f"{self.asset_id}.webp"

    @property
    def raw_path(self) -> Path:
        return RAW_DIR / f"{self.asset_id}.png"


PROJECTILE_STYLE_HEADER = (
    "Single 2D game VFX sprite texture for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Xianxia painterly Daoist spirit-energy art style. "
    "CRITICAL ORIENTATION: The entire projectile MUST fly and point STRICTLY HORIZONTALLY "
    "TO THE RIGHT (toward 3 o'clock / right edge of image), with its sharp focal head/tip "
    "positioned on the RIGHT and its translucent luminous brushstroke qi-wake streaming "
    "horizontally to the LEFT (toward 9 o'clock). Compose it inside an elongated horizontal "
    "2:1 band centered across the middle of the square frame with generous empty solid black "
    "margin on all four sides (top, bottom, left, right). "
    "CRITICAL MATERIAL & LIGHTING: Purely translucent, glowing, self-illuminated spirit-energy "
    "manifestation — incandescent pure-white hot core fading into luminous silver-ivory and "
    "soft pale champagne-gold ink-wash energy filaments, glowing calligraphic brush strokes, "
    "and delicate drifting sparks. High-contrast monochrome/ivory spirit-light so a shader can "
    "dynamically tint it to any element. "
    "CRITICAL BACKGROUND: Floating completely isolated on 100% uniform solid pure pitch-black "
    "(#000000) void. STRICTLY NO opaque flat-lit metallic or solid grey/brown cutout fills, "
    "NO dark outlines, NO background scenery, NO smoke clouds touching the image borders, "
    "NO frame, NO grid, NO text, NO Chinese/Vietnamese characters, NO numbers, NO watermarks."
)

WARD_STYLE_HEADER = (
    "Flat orthogonal top-down seamless tileable 2D VFX texture for additive shader blending "
    "(BLEND_MODE_ADD), Song-Ming Xianxia Daoist spirit-ward art style. "
    "Fills the entire 1:1 square canvas evenly edge-to-edge with seamless periodic tiling on "
    "all four borders (left wraps smoothly to right, top wraps smoothly to bottom), ZERO "
    "perspective distortion, ZERO radial vignette darkening, ZERO outer border frame. "
    "Painted strictly in luminous incandescent pure-white and pale silver-gold fine glowing "
    "energy lines on 100% uniform solid pure pitch-black (#000000) background. "
    "STRICTLY NO opaque fills, NO readable letters or Chinese/Vietnamese characters, NO text, "
    "NO watermarks, NO 3D sphere shading."
)

ASSETS_19: tuple[VfxAssetSpec, ...] = (
    VfxAssetSpec(
        asset_id="proj_spirit_sword",
        kind="projectile",
        label="01. Spirit Sword (Phi Kiem)",
        motif_prompt=(
            "Flying immortal Daoist spirit-sword (jian): a slender, razor-sharp incandescent "
            "Daoist straight sword formed purely of condensed luminous white-gold sword-qi, "
            "pointing strictly horizontally right with its needle-sharp tip on the right, "
            "delicate glowing diamond crossguard near the left-middle, and a long streaming "
            "silver-white sword-light brushstroke wake and fine qi sparks trailing horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_heavy_cleaver",
        kind="projectile",
        label="02. Heavy Cleaver (Dao Khi)",
        motif_prompt=(
            "Wide sweeping martial saber/cleaver qi-slash wave: a fierce, bold curved crescent "
            "cleaver energy arc surging strictly horizontally right, its leading blazing curved "
            "blade-edge bright white on the right with ragged fiery ink-brushstroke teeth, "
            "slashing energy striations, and swirling luminous qi sparks trailing horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_spear_lance",
        kind="projectile",
        label="03. Spear Lance (Thuong Mang)",
        motif_prompt=(
            "Piercing dragon-spear qi-lance: a razor-sharp spiraling helical spirit-lance "
            "spearhead thrusting strictly horizontally right, its incandescent conical piercing "
            "point on the right with twin corkscrew luminous wind-qi ribbons coiling tightly "
            "backward along the shaft and tapering into silver-ivory energy streaks to the left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_lightning_fork",
        kind="projectile",
        label="04. Lightning Fork (Loi Dien)",
        motif_prompt=(
            "Jagged heavenly tribulation lightning bolt: a crackling, high-voltage branching "
            "thunderbolt spearhead surging strictly horizontally right, bright incandescent "
            "forked lightning tip leading on the right with sharp zigzag electric arcs, "
            "luminous corona filaments, and crackling static trail streaming horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_fire_phoenix",
        kind="projectile",
        label="05. Fire Phoenix (Hoa Phuong)",
        motif_prompt=(
            "Diving luminous spirit-phoenix qi-manifestation: a graceful mythic Eastern phoenix "
            "bird silhouette in streamlined horizontal dive pointing strictly right, formed purely "
            "of sweeping incandescent flame-brush wings, crested head facing right, and long "
            "curling spirit-fire tail feather ribbons streaming horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_water_dragon",
        kind="projectile",
        label="06. Water Dragon (Thuy Long)",
        motif_prompt=(
            "Surging serpentine Eastern water-dragon qi-current: a sleek, sinuous Chinese "
            "dragon head facing strictly right with flowing whiskers and foaming luminous "
            "wave-crest serpentine body made purely of translucent glowing water-mist and "
            "calligraphic spray ribbons rushing horizontally right with trailing ripples left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_ice_lance",
        kind="projectile",
        label="07. Ice Lance (Bang Thuong)",
        motif_prompt=(
            "Crystalline frost-glacier icicle spear: a razor-sharp faceted translucent crystal "
            "ice-lance pointing strictly horizontally right, glowing white-silver refractive "
            "crystal bevels at the leading tip on the right, flanked by shimmering diamond "
            "frost-star shards and a wispy cold luminous vapor trail fading horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_earth_meteor",
        kind="projectile",
        label="08. Earth Meteor (Thach Van)",
        motif_prompt=(
            "Blazing mountain-crushing spirit-meteor: a jagged glowing energy-cracked spirit "
            "boulder comet streaking strictly horizontally right, wrapped in a bright white-gold "
            "incandescent atmospheric shock-cone bowing around the front right side, with luminous "
            "energy-veined rock silhouette and glowing gravel sparks streaming horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_wind_crescent",
        kind="projectile",
        label="09. Wind Crescent (Phong Nhan)",
        motif_prompt=(
            "Razor-thin howling gale sickle-wave: layered translucent twin crescent wind-blades "
            "slicing strictly horizontally right, their razor-bright curved leading edge on the "
            "right slicing forward while airy swirling Song-Ming ink-wash vortex curls and "
            "gossamer gust ribbons trail gracefully horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_soul_wisp_skull",
        kind="projectile",
        label="10. Soul Wisp (Quy Hoa)",
        motif_prompt=(
            "Eerie spectral Daoist ghost-flame spirit: a haunting translucent phantom-wisp "
            "ethereal spirit-skull / fox-fire lantern manifestation gliding swiftly strictly "
            "horizontally right, glowing hollow spirit eyes facing right inside an incandescent "
            "spectral flame aura with curling ghostly soul-smoke tendrils trailing horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_blood_sickle",
        kind="projectile",
        label="11. Blood Sickle (Huyet Liem)",
        motif_prompt=(
            "Wicked sweeping demonic crescent-scythe slash: a hooked, ferocious curving "
            "dark-martial energy scythe-arc lunging strictly horizontally right, jagged curved "
            "crescent talon-edge blazing white-ivory on the right with razor splintered qi "
            "droplets, slashing brush whips, and tattered energy trails streaming horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_talisman_dart",
        kind="projectile",
        label="12. Talisman Dart (Phi Phu)",
        motif_prompt=(
            "Flying glowing Daoist spirit-talisman charm: an elongated sleek horizontal flying "
            "spirit-talisman ribbon darting strictly horizontally right, bearing purely abstract "
            "glowing calligraphic Daoist seal squiggles (STRICTLY zero readable characters), "
            "its pointed blazing leading tip on the right trailing fluttering luminous ribbon "
            "edges and bright ember sparks horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_needle_stream",
        kind="projectile",
        label="13. Needle Stream (Linh Cham)",
        motif_prompt=(
            "Tightly clustered volley of five luminous spirit-needles: a sleek staggered "
            "arrowhead formation of five razor-thin incandescent glowing embroidery spirit-needles "
            "streaking strictly horizontally right in parallel, bright needle points leading on "
            "the right with five gossamer fine silk-qi contrails and tiny glints trailing left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_guqin_wave",
        kind="projectile",
        label="14. Guqin Wave (Cam Am)",
        motif_prompt=(
            "Concentric sonic zither-chord shock-arcs: three nested graceful crescent acoustic "
            "resonance waves surging strictly horizontally right, bright curved leading sonic "
            "wavefront on the right followed by two echoing luminous crescents interwoven with "
            "delicate plucked-string light threads and musical ripple filaments trailing left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_star_comet",
        kind="projectile",
        label="15. Star Comet (Tinh Van)",
        motif_prompt=(
            "Radiant celestial star-meteor: a brilliant blazing eight-pointed astronomical "
            "star core racing strictly horizontally right near the right side, encircled by "
            "delicate tilted luminous astrolabe rings and trailing a sweeping incandescent "
            "stardust comet tail and fine sparkling constellation motes horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_vine_spear",
        kind="projectile",
        label="16. Vine Spear (Moc Dang)",
        motif_prompt=(
            "Coiling luminous spirit-vine thorn-lance: a spiraling thorny willow-vine energy "
            "spearhead lunging strictly horizontally right, braided incandescent vine-tip "
            "piercing forward on the right with delicate unfurling glowing spirit-leaves, "
            "curling luminous thorn tendrils, and drifting spirit-pollen motes trailing left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_eclipse_orb",
        kind="projectile",
        label="17. Eclipse Orb (Nhat Thuc Chau)",
        motif_prompt=(
            "Yin-Yang celestial eclipse energy sphere: a glowing solar-eclipse corona orb "
            "flying strictly horizontally right near the right side, bright incandescent ring "
            "framing a dark-centered eclipse core with swirling luminous yin-yang taiji energy "
            "ribbons peeling gracefully backward and streaming horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="proj_golden_palm",
        kind="projectile",
        label="18. Golden Palm (Chuong Kinh)",
        motif_prompt=(
            "Surging open martial palm-qi imprint: a radiant monumental open Daoist palm-strike "
            "energy impression thrusting strictly horizontally forward to the right (palm face "
            "pushing rightward in dynamic three-quarter side profile with glowing fingers braced "
            "forward on the right), accompanied by nested forward shock-rings and a billowing "
            "luminous qi-mist pressure wake streaming horizontally left."
        ),
    ),
    VfxAssetSpec(
        asset_id="ward_hex_cloud_shell",
        kind="ward",
        label="19. Ward Hex Cloud Shell (Tileable 512)",
        motif_prompt=(
            "Seamless tileable Song-Ming sacred Daoist hexagonal energy lattice interwoven "
            "with delicate auspicious Chinese cloud-scroll filigree (ruyi cloud curls) and "
            "faint abstract geometric Daoist seal knot accents at hexagon vertices. Crisp "
            "luminous white and soft pale silver-gold fine glowing energy linework distributed "
            "uniformly across the entire square on 100% pure solid pitch-black (#000000), "
            "flat orthographic pattern with seamless edge-to-edge repetition."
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
            + random.uniform(0.15, 0.55)
        )
    if wait_sec > 0.0:
        time.sleep(wait_sec)


def build_prompt(spec: VfxAssetSpec) -> str:
    """Assemble the complete OpenAI generation prompt for one asset."""
    header = WARD_STYLE_HEADER if spec.kind == "ward" else PROJECTILE_STYLE_HEADER
    return f"{header}\n\nSUBJECT MOTIF:\n{spec.motif_prompt}"


def _call_openai_generations_once(
    api_key: str,
    model_name: str,
    prompt: str,
    quality: str,
    size: str = OPENAI_IMAGE_SIZE,
) -> bytes:
    """Invoke OpenAI POST /v1/images/generations using stdlib urllib.request."""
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
    raise RuntimeError(f"OpenAI images/generations response missing b64_json and url for {model_name}")


def generate_openai_image_with_backoff(
    spec: VfxAssetSpec,
    api_key: str,
    model_name: str,
    quality: str,
    max_api_attempts: int = 8,
) -> tuple[bytes, str]:
    """Call OpenAI images/generations with model-rejection fallback and transient backoff."""
    prompt = build_prompt(spec)
    active_model = model_name
    fallback_used = False
    last_err = ""

    for attempt in range(max_api_attempts):
        _wait_for_request_slot()
        try:
            raw_bytes = _call_openai_generations_once(
                api_key=api_key,
                model_name=active_model,
                prompt=prompt,
                quality=quality,
            )
            return raw_bytes, active_model
        except urllib.error.HTTPError as exc:
            status_code = exc.code
            err_body = exc.read().decode("utf-8", errors="replace")[:320]
            last_err = f"{active_model} HTTP {status_code}: {err_body}"
            if (
                status_code in (400, 404)
                and not fallback_used
                and active_model != OPENAI_FALLBACK_MODEL
            ):
                print(
                    f"[{spec.asset_id}] Model '{active_model}' returned HTTP {status_code}; "
                    f"falling back to '{OPENAI_FALLBACK_MODEL}'...",
                    flush=True,
                )
                active_model = OPENAI_FALLBACK_MODEL
                fallback_used = True
                continue
            if status_code in (429, 500, 502, 503, 504) and attempt < max_api_attempts - 1:
                base = 8.0 if status_code == 429 else 4.0
                delay = min(90.0, (base * (2**attempt)) + random.uniform(0.8, 2.5))
                if status_code == 429:
                    _wait_for_request_slot(extra_cooldown=min(25.0, delay * 0.5))
                print(
                    f"[{spec.asset_id}] OpenAI transient HTTP {status_code} "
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
                    f"[{spec.asset_id}] OpenAI transient error "
                    f"(attempt {attempt + 1}/{max_api_attempts}); backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break

    raise RuntimeError(f"OpenAI image generation failed for {spec.asset_id}: {last_err}")


def _rgb_to_luma(arr: np.ndarray) -> np.ndarray:
    return 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]


def _clean_black_pedestal(arr: np.ndarray, floor: float = PEDESTAL_FLOOR) -> np.ndarray:
    """Subtract dark noise pedestal and rescale cleanly to [0, 255]."""
    scale = 255.0 / (255.0 - floor)
    return np.clip((arr - floor) * scale, 0.0, 255.0)


def _find_luminous_bbox(luma: np.ndarray, threshold: float = LUMA_CROP_THRESHOLD) -> tuple[int, int, int, int]:
    """Find (x0, y0, x1, y1) bounding box of luminous content (luma > threshold).

    Uses a mild 2-pixel row/column support filter first to ignore isolated stray corner dust,
    falling back to any pixel above threshold, and finally to the full image.
    """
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

    # Add small 2% breathing pad around the tight luminous crop so soft halo edges stay intact.
    pad_x = max(4, int(round((x1 - x0) * 0.02)))
    pad_y = max(4, int(round((y1 - y0) * 0.02)))
    return (
        max(0, x0 - pad_x),
        max(0, y0 - pad_y),
        min(w, x1 + pad_x),
        min(h, y1 + pad_y),
    )


def _apply_border_feather(arr: np.ndarray, frac: float = BORDER_FEATHER_FRAC) -> np.ndarray:
    """Apply a smooth 8% edge feather vignette around all 4 borders so borders are pure #000000.

    Keeps the outermost 2px strictly at 0.0 so even lossy WebP (q=92) preserves max_border=0.
    """
    h, w, _ = arr.shape
    fx = max(1.0, w * frac)
    fy = max(1.0, h * frac)
    zero_margin = 6.0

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


def postprocess_projectile(raw_img: Image.Image, flip_horizontal: bool = False) -> tuple[Image.Image, dict[str, Any]]:
    """Frame luminous projectile content continuously into 512x256 RGB on pure #000000.

    - Uses luminous content (`luma > 16`) bounding box to compute uniform scale and
      placement so the tip sits around x=84%..86% and trailing wake fades toward x=10%..18%,
      preserving natural aspect ratio without squashing.
    - Samples the full continuous source window into 512x256 (padded with #000000 outside
      raw bounds) so soft outer bloom never suffers an internal rectangular crop seam.
    - Applies dark pedestal cleaning `max(0, pixel - 8)` scaled cleanly.
    - Applies smooth 8% edge feather vignette around all 4 borders.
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

    # Target interior box keeping generous margins on all 4 sides:
    # Tip anchored cleanly around x=85% (435px), wake trailing toward x=11%..15%.
    max_tw = int(round(PROJ_WIDTH * 0.74))   # 379 px -> x=11%..85% when aspect >= ~1.95
    max_th = int(round(PROJ_HEIGHT * 0.76))  # 195 px -> y=12%..88%
    scale = min(max_tw / cw, max_th / ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))

    tip_right_x = int(round(PROJ_WIDTH * 0.85))
    paste_x = max(int(round(PROJ_WIDTH * 0.09)), tip_right_x - nw)
    if paste_x + nw > int(round(PROJ_WIDTH * 0.89)):
        paste_x = int(round(PROJ_WIDTH * 0.89)) - nw
    paste_y = (PROJ_HEIGHT - nh) // 2

    # Compute continuous source window corresponding to the full 512x256 output canvas
    # so the soft bloom halo around the projectile is NEVER hard-clipped by the bbox!
    sx0 = int(round(x0 - paste_x / scale))
    sy0 = int(round(y0 - paste_y / scale))
    sx1 = int(round(x0 + (PROJ_WIDTH - paste_x) / scale))
    sy1 = int(round(y0 + (PROJ_HEIGHT - paste_y) / scale))
    win_w = max(1, sx1 - sx0)
    win_h = max(1, sy1 - sy0)

    cleaned_img = Image.fromarray(np.rint(cleaned_arr).astype(np.uint8), mode="RGB")
    win_canvas = Image.new("RGB", (win_w, win_h), (0, 0, 0))
    # Paste overlapping region of cleaned_img into win_canvas
    src_left = max(0, sx0)
    src_top = max(0, sy0)
    src_right = min(cleaned_img.width, sx1)
    src_bottom = min(cleaned_img.height, sy1)
    if src_right > src_left and src_bottom > src_top:
        region = cleaned_img.crop((src_left, src_top, src_right, src_bottom))
        win_canvas.paste(region, (src_left - sx0, src_top - sy0))

    canvas = win_canvas.resize((PROJ_WIDTH, PROJ_HEIGHT), Image.Resampling.LANCZOS)

    out_arr = np.asarray(canvas, dtype=np.float32)
    out_arr = _apply_border_feather(out_arr, BORDER_FEATHER_FRAC)
    out_u8 = np.clip(np.rint(out_arr), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")

    metrics = {
        "src_size": [src.width, src.height],
        "crop_bbox": [x0, y0, x1, y1],
        "placed_rect": [paste_x, paste_y, paste_x + nw, paste_y + nh],
        "left_pct": round(100.0 * paste_x / PROJ_WIDTH, 1),
        "right_pct": round(100.0 * (paste_x + nw) / PROJ_WIDTH, 1),
        "max_border_rgb": _measure_max_border_value(out_u8),
        "mean_luma": round(float(_rgb_to_luma(out_arr).mean()), 2),
    }
    return final_img, metrics


def postprocess_ward(raw_img: Image.Image) -> tuple[Image.Image, dict[str, Any]]:
    """Resize tileable ward shell texture to 512x512 RGB WebP on pure #000000 (no edge vignette)."""
    src = raw_img.convert("RGB")
    resized = src.resize((WARD_SIZE, WARD_SIZE), Image.Resampling.LANCZOS)
    arr = np.asarray(resized, dtype=np.float32)
    cleaned = _clean_black_pedestal(arr, PEDESTAL_FLOOR)
    out_u8 = np.clip(np.rint(cleaned), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")
    metrics = {
        "src_size": [src.width, src.height],
        "max_border_rgb": _measure_max_border_value(out_u8),
        "mean_luma": round(float(_rgb_to_luma(cleaned).mean()), 2),
    }
    return final_img, metrics


def _measure_max_border_value(arr_u8: np.ndarray) -> int:
    """Return the maximum RGB channel value across all 4 single-pixel outer borders."""
    top = int(arr_u8[0, :, :].max())
    bottom = int(arr_u8[-1, :, :].max())
    left = int(arr_u8[:, 0, :].max())
    right = int(arr_u8[:, -1, :].max())
    return max(top, bottom, left, right)


def measure_saved_webp(path: Path) -> dict[str, Any]:
    """Read back a saved WebP file and measure its actual dimensions and border pixel values."""
    img = Image.open(path).convert("RGB")
    arr = np.asarray(img, dtype=np.uint8)
    return {
        "width": img.width,
        "height": img.height,
        "size_kb": round(path.stat().st_size / 1024.0, 2),
        "max_border_rgb": _measure_max_border_value(arr),
        "mean_luma": round(float(_rgb_to_luma(arr.astype(np.float32)).mean()), 2),
    }


def process_one(
    spec: VfxAssetSpec,
    api_key: str,
    model_name: str,
    quality: str,
    skip_existing: bool = False,
    from_raw_only: bool = False,
    flip_horizontal: bool = False,
) -> dict[str, Any]:
    """Generate (or reuse raw), postprocess, and save one asset to its final WebP path."""
    spec.output_path.parent.mkdir(parents=True, exist_ok=True)
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    if skip_existing and spec.output_path.exists() and not from_raw_only:
        saved_stats = measure_saved_webp(spec.output_path)
        return {
            "asset_id": spec.asset_id,
            "kind": spec.kind,
            "status": "skipped",
            "output": str(spec.output_path),
            "model_used": "-",
            "elapsed_sec": 0.0,
            **saved_stats,
        }

    t0 = time.perf_counter()
    model_used = "raw_cache"

    if from_raw_only:
        if not spec.raw_path.exists():
            raise FileNotFoundError(f"Raw cached image not found: {spec.raw_path}")
        raw_img = Image.open(spec.raw_path).convert("RGB")
    else:
        raw_bytes, model_used = generate_openai_image_with_backoff(
            spec=spec,
            api_key=api_key,
            model_name=model_name,
            quality=quality,
        )
        raw_img = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
        # Fair / Non-Blocking policy: preserve every raw generated image cleanly.
        raw_img.save(spec.raw_path, format="PNG")

    if spec.kind == "ward":
        final_img, pp_metrics = postprocess_ward(raw_img)
    else:
        final_img, pp_metrics = postprocess_projectile(raw_img, flip_horizontal=flip_horizontal)

    final_img.save(spec.output_path, format="WEBP", quality=WEBP_QUALITY, method=6)
    saved_stats = measure_saved_webp(spec.output_path)
    elapsed = round(time.perf_counter() - t0, 1)

    return {
        "asset_id": spec.asset_id,
        "kind": spec.kind,
        "status": "reprocessed" if from_raw_only else "generated",
        "output": str(spec.output_path),
        "model_used": model_used,
        "elapsed_sec": elapsed,
        "pp_metrics": pp_metrics,
        **saved_stats,
    }


def build_contact_sheet(
    specs: tuple[VfxAssetSpec, ...] = ASSETS_19,
    out_path: Path = CONTACT_SHEET_PATH,
) -> Path:
    """Build a crisp 5-column x 4-row labeled contact sheet on pure #000000."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    cols = 5
    rows = 4
    tile_w = 384
    tile_h = 192
    label_h = 28
    gap_x = 16
    gap_y = 18
    pad = 24
    title_h = 46

    canvas_w = pad * 2 + cols * tile_w + (cols - 1) * gap_x
    canvas_h = title_h + pad + rows * (label_h + tile_h) + (rows - 1) * gap_y + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (0, 0, 0))
    draw = ImageDraw.Draw(sheet)

    try:
        font_title = ImageFont.truetype("arial.ttf", 22)
        font_label = ImageFont.truetype("arial.ttf", 14)
        font_sub = ImageFont.truetype("arial.ttf", 12)
    except OSError:
        font_title = ImageFont.load_default()
        font_label = ImageFont.load_default()
        font_sub = ImageFont.load_default()

    draw.text(
        (pad, 14),
        "Living Xianxia Duel Phase A1 — 18 Directional Projectiles (512x256, -> RIGHT) + 1 Tileable Ward Shell (512x512)",
        fill=(255, 255, 255),
        font=font_title,
    )

    for idx, spec in enumerate(specs):
        r, c = divmod(idx, cols)
        x = pad + c * (tile_w + gap_x)
        y_label = title_h + pad + r * (label_h + tile_h + gap_y)
        y_tile = y_label + label_h

        # Crisp white label above each tile
        label_str = f"{idx + 1:02d}. {spec.asset_id}"
        draw.text((x, y_label + 4), label_str, fill=(255, 255, 255), font=font_label)

        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            stats = measure_saved_webp(spec.output_path)
            if spec.kind == "ward":
                # Render 512x512 ward tile centered at 192x192 inside the 384x192 slot,
                # plus a 2x2 miniature tiling check on the right half so seam continuity is visible.
                main_sq = img.resize((tile_h, tile_h), Image.Resampling.LANCZOS)
                sheet.paste(main_sq, (x, y_tile))
                half_sq = img.resize((tile_h // 2, tile_h // 2), Image.Resampling.LANCZOS)
                tile_x0 = x + tile_h
                for tr in range(2):
                    for tc in range(2):
                        sheet.paste(half_sq, (tile_x0 + tc * (tile_h // 2), y_tile + tr * (tile_h // 2)))
                draw.line([(tile_x0, y_tile), (tile_x0, y_tile + tile_h - 1)], fill=(70, 70, 70), width=1)
            else:
                scaled = img.resize((tile_w, tile_h), Image.Resampling.LANCZOS)
                sheet.paste(scaled, (x, y_tile))

            # Subtle dark-grey tile boundary frame so black background boundaries are easy to inspect
            draw.rectangle([x - 1, y_tile - 1, x + tile_w, y_tile + tile_h], outline=(52, 56, 64), width=1)
            meta_txt = f"{stats['width']}x{stats['height']} b={stats['max_border_rgb']}"
            draw.text((x + tile_w - 118, y_label + 6), meta_txt, fill=(180, 192, 210), font=font_sub)
        else:
            draw.rectangle([x, y_tile, x + tile_w - 1, y_tile + tile_h - 1], fill=(36, 12, 12), outline=(180, 60, 60))
            draw.text((x + 12, y_tile + tile_h // 2 - 8), "MISSING", fill=(255, 120, 120), font=font_label)

    # Slot 20: concise legend card
    r, c = divmod(len(specs), cols)
    x = pad + c * (tile_w + gap_x)
    y_label = title_h + pad + r * (label_h + tile_h + gap_y)
    y_tile = y_label + label_h
    draw.text((x, y_label + 4), "LEGEND / VERIFICATION", fill=(200, 210, 224), font=font_label)
    draw.rectangle([x - 1, y_tile - 1, x + tile_w, y_tile + tile_h], outline=(52, 56, 64), width=1)
    legend_lines = [
        "1-18: Directional Projectiles",
        "  512x256 RGB WebP (q=92)",
        "  Direction: STRICTLY RIGHT (->)",
        "  Pedestal: max(0, px-8), 8% feather",
        "19: Ward Shell (left: 1x1, right: 2x2)",
        "  512x512 RGB WebP (q=92), tileable",
        "b=N: max outer border RGB value",
    ]
    for li, line in enumerate(legend_lines):
        draw.text((x + 12, y_tile + 14 + li * 23), line, fill=(195, 204, 218), font=font_sub)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def _parse_id_list(values: list[str] | None) -> set[str]:
    if not values:
        return set()
    out: set[str] = set()
    for v in values:
        for part in v.split(","):
            cleaned = part.strip()
            if cleaned:
                out.add(cleaned)
    return out


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate 19 Living Xianxia Duel VFX textures via OpenAI Image API."
    )
    parser.add_argument(
        "--skip-existing",
        action="store_true",
        help="Skip assets whose output .webp already exists.",
    )
    parser.add_argument(
        "--only",
        nargs="+",
        default=None,
        help="Subset of asset IDs (comma- and/or space-separated) to generate.",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=4,
        help="Concurrent OpenAI generation workers (default: 4).",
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
        "--contact-only",
        action="store_true",
        help="Skip API calls and rebuild the 5x4 contact sheet + border audit.",
    )
    parser.add_argument(
        "--reprocess-raw",
        action="store_true",
        help="Re-run deterministic post-processing from cached raw PNGs without API calls.",
    )
    parser.add_argument(
        "--flip-h",
        nargs="+",
        default=None,
        help="Flip specified projectile IDs horizontally from cached raw PNGs (no API call).",
    )
    args = parser.parse_args()

    known_ids = {s.asset_id for s in ASSETS_19}

    if args.contact_only:
        sheet_path = build_contact_sheet(ASSETS_19, CONTACT_SHEET_PATH)
        print(f"Contact sheet written: {sheet_path}", flush=True)
        for spec in ASSETS_19:
            if spec.output_path.exists():
                st = measure_saved_webp(spec.output_path)
                print(
                    f"  [OK] {spec.asset_id:22s} | {st['width']}x{st['height']} | "
                    f"{st['size_kb']:6.2f} KB | max_border={st['max_border_rgb']:3d} | "
                    f"mean_luma={st['mean_luma']:5.2f}",
                    flush=True,
                )
            else:
                print(f"  [MISSING] {spec.asset_id}", flush=True)
        return 0

    flip_ids = _parse_id_list(args.flip_h)
    only_ids = _parse_id_list(args.only)

    unknown = sorted((only_ids | flip_ids) - known_ids)
    if unknown:
        print(f"Unknown asset ID(s): {', '.join(unknown)}", file=sys.stderr)
        return 2

    if flip_ids and not only_ids:
        target_specs = [s for s in ASSETS_19 if s.asset_id in flip_ids]
        from_raw_only = True
    else:
        target_specs = [s for s in ASSETS_19 if not only_ids or s.asset_id in only_ids]
        from_raw_only = bool(args.reprocess_raw)

    api_key = "" if from_raw_only else read_openai_api_key()
    print(
        f"Living Duel VFX Generator (OpenAI ONLY): {len(target_specs)}/{len(ASSETS_19)} asset(s) | "
        f"model={args.model} | quality={args.quality} | workers={args.workers} | "
        f"skip_existing={args.skip_existing} | from_raw={from_raw_only}",
        flush=True,
    )

    results: list[dict[str, Any]] = []
    errors: list[tuple[str, str]] = []
    max_workers = max(1, args.workers)

    with concurrent.futures.ThreadPoolExecutor(max_workers=max_workers) as pool:
        future_map = {
            pool.submit(
                process_one,
                spec,
                api_key,
                args.model,
                args.quality,
                args.skip_existing,
                from_raw_only or (spec.asset_id in flip_ids),
                spec.asset_id in flip_ids,
            ): spec
            for spec in target_specs
        }
        for fut in concurrent.futures.as_completed(future_map):
            spec = future_map[fut]
            try:
                res = fut.result()
                results.append(res)
                pp = res.get("pp_metrics") or {}
                span_info = (
                    f" | x={pp.get('left_pct')}%..{pp.get('right_pct')}%"
                    if "left_pct" in pp
                    else ""
                )
                print(
                    f"[{res['status'].upper():11s}] {spec.asset_id:22s} | "
                    f"model={res['model_used']} | {res['width']}x{res['height']} | "
                    f"{res['size_kb']:6.2f} KB | max_border={res['max_border_rgb']:3d} | "
                    f"luma={res['mean_luma']:5.2f}{span_info} | {res['elapsed_sec']}s",
                    flush=True,
                )
            except Exception as exc:
                errors.append((spec.asset_id, str(exc)))
                print(f"[ERROR      ] {spec.asset_id:22s} | {exc}", file=sys.stderr, flush=True)

    sheet_path = build_contact_sheet(ASSETS_19, CONTACT_SHEET_PATH)
    print(f"\nContact sheet written: {sheet_path}", flush=True)
    print(
        f"Summary: {len(results)}/{len(target_specs)} succeeded | {len(errors)} failed",
        flush=True,
    )
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
