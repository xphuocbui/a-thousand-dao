#!/usr/bin/env python3
"""Generate 6 Contrasting 4x4 Xianxia VFX Test Flipbook Sprite Sheets via Gemini Image.

Generates 6 1024x1024 RGB WebP sprite sheets (4x4 grid = 16 sequential 256x256 frames)
under `assets/vfx/flipbooks/` for live audition in Godot via `vfx_flipbook <path> 4 4`
with `vfx_flipbook.gdshader`:

  1. test_lotus_bloom.webp       — Sacred Jade Lotus Heal Bloom
  2. test_ink_dragon_slash.webp  — Blazing Cinnabar-Gold Fire Slash Burst
  3. test_thunder_pillar.webp    — Heavenly Violet-Gold Thunder Tribulation
  4. test_iron_chains_seal.webp  — Cursed Spirit Chains & Crimson Hex Seal
  5. test_bagua_formation.webp   — Golden Bagua Daoist Formation Array
  6. test_frost_shatter.webp     — Crystalline Celadon Frost Shatter

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_test_flipbooks.py
  python -I tools/asset-pipeline/vfx/gen_test_flipbooks.py --only test_lotus_bloom test_frost_shatter
  python -I tools/asset-pipeline/vfx/gen_test_flipbooks.py --workers 3
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import io
import os
import sys
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[3]
OUT_DIR = REPO_ROOT / "assets" / "vfx" / "flipbooks"

PRIMARY_MODEL = "models/gemini-3-pro-image"
FALLBACK_MODEL = "models/gemini-nano-banana-2.1"

GRID_COLS = 4
GRID_ROWS = 4
CELL_SIZE = 256
SHEET_SIZE = CELL_SIZE * GRID_COLS  # 1024x1024
BORDER_ZERO_PX = 4
EDGE_FADE_FRAC = 0.08
BLACK_LUMA_CUTOFF = 12.0
BLACK_LUMA_RAMP_END = 20.0
WEBP_QUALITY = 92


@dataclass(frozen=True)
class FlipbookSpec:
    """Prompt and metadata specification for one 4x4 VFX flipbook sprite sheet."""

    sheet_id: str
    title: str
    art_description: str
    row1_frames: str
    row2_frames: str
    row3_frames: str
    row4_frames: str
    palette_and_style: str
    extra_rules: str = ""


FLIPBOOK_SPECS: tuple[FlipbookSpec, ...] = (
    FlipbookSpec(
        sheet_id="test_lotus_bloom",
        title="Sacred Jade Lotus Heal Bloom",
        art_description=(
            "A luminous emerald-jade and warm-gold sacred lotus flower blooming smoothly petal-by-petal "
            "from a tiny glowing bud into a radiant full lotus with rising golden dew sparks, then "
            "dissolving gracefully into floating emerald petals and warm gold motes."
        ),
        row1_frames=(
            "Frame 1: tiny faint glowing golden-jade seed spark in the center on black; "
            "Frame 2: small tightly closed luminous emerald lotus bud forming; "
            "Frame 3: outer celadon-jade petals beginning to part slightly with warm golden light inside; "
            "Frame 4: half-open layered jade lotus bud glowing brightly at its core."
        ),
        row2_frames=(
            "Frame 5: outer petals unfurling gracefully outward, soft golden dew motes rising; "
            "Frame 6: middle tier of translucent emerald and ivory-jade petals unfolding wider; "
            "Frame 7: nearly full sacred lotus blossom radiating warm gold pollen glow upward; "
            "Frame 8: PEAK CLIMAX — lush fully bloomed radiant emerald-jade lotus with glowing golden stamen heart and rising golden dew sparks."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — full luminous lotus pulsing brightly with shimmering golden aura and floating dew droplets; "
            "Frame 10: radiant lotus at peak brilliance as the outermost emerald petals begin loosening and lifting upward; "
            "Frame 11: glowing jade petals gently detaching and drifting outward and upward in a soft spiral; "
            "Frame 12: central lotus dissolving into luminous swirling emerald petals and golden light motes."
        ),
        row4_frames=(
            "Frame 13: scattered glowing emerald-jade petals and golden sparks floating upward and fading; "
            "Frame 14: fewer dimmer drifting jade petals and tiny warm gold sparkles dispersing; "
            "Frame 15: faint wispy gold and jade light motes nearly gone; "
            "Frame 16: almost pure pitch-black with only two tiny fading gold dust pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia VFX style: luminous translucent emerald-jade, celadon, "
            "warm pearlescent ivory highlights, and radiant antique-gold dew sparks. Rich painted brushwork, "
            "high contrast against pure black."
        ),
    ),
    FlipbookSpec(
        sheet_id="test_ink_dragon_slash",
        title="Blazing Cinnabar-Gold Fire Slash Burst",
        art_description=(
            "A luminous cinnabar-vermilion and molten-gold dragon-flame sword crescent whipping across the center "
            "on a pure pitch-black void, erupting into a swirling vortex of fiery calligraphy flame ribbons and "
            "golden sparks, then fading cleanly into drifting embers on pure pitch-black."
        ),
        row1_frames=(
            "Frame 1: tiny glowing molten-gold ignition spark on the lower-left of center on pure solid black; "
            "Frame 2: sleek curved fiery crescent sword-arc of incandescent gold and cinnabar flame sweeping upward; "
            "Frame 3: rapid sweeping cinnabar-orange dragon-flame crescent slashing diagonally across the center with bright ember trail; "
            "Frame 4: full blazing cinnabar-and-gold crescent flame slash cutting completely across the center with trailing sparks."
        ),
        row2_frames=(
            "Frame 5: fiery crescent slash curling at its tips into fierce sweeping flame ribbons and glowing sparks; "
            "Frame 6: slash energy coiling inward into a luminous rotating ring of cinnabar fire and molten-gold streaks; "
            "Frame 7: swirling dragon-flame vortex accelerating with incandescent orange-red fire ribbons and bright gold trails; "
            "Frame 8: PEAK CLIMAX — explosive swirling fiery vortex of blazing cinnabar-orange flames, white-gold core spirals, and flying sparks."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — roaring incandescent molten-gold and vermilion fire swirl expanding cleanly inside the cell with dense bright sparks; "
            "Frame 10: blazing flame vortex cresting and beginning to separate into curled glowing cinnabar flame tongues; "
            "Frame 11: fire ribbons thinning into fragmented burning orange-red wisps and bright drifting golden embers; "
            "Frame 12: glowing cinnabar ember arcs and delicate fading fiery wisps dispersing outward on pure black."
        ),
        row4_frames=(
            "Frame 13: broken dimming red-orange flame wisps and scattered glowing golden embers cooling on pure black; "
            "Frame 14: sparse fading cinnabar embers and tiny warm sparks drifting on pure black; "
            "Frame 15: only a few tiny dying orange-gold ember dots on pure black; "
            "Frame 16: almost completely pitch-black with two barely visible tiny dying ember pinpoints."
        ),
        palette_and_style=(
            "Luminous xianxia fire-combat VFX painted strictly on pure pitch-black (#000000) night void: "
            "blazing cinnabar-vermilion, incandescent scarlet-orange, molten white-gold core highlights, and dynamic "
            "brush-textured glowing fire ribbons. NEVER draw white paper, NEVER draw gray tiles, NEVER draw black ink on white."
        ),
        extra_rules=(
            "Every single one of the 16 cells MUST have a 100% pure solid pitch-black (#000000) background — "
            "ZERO white background, ZERO light-gray tiles, ZERO rounded boxes, ZERO transparency checkerboards."
        ),
    ),
    FlipbookSpec(
        sheet_id="test_thunder_pillar",
        title="Heavenly Violet-Gold Thunder Tribulation",
        art_description=(
            "A blazing violet-white and antique-gold heavenly lightning pillar crashing vertically straight down "
            "the center on a pure pitch-black void, branching into fierce crackling electric arcs and a glowing "
            "ground shockwave ring, then evaporating cleanly into fading electric sparks on pure pitch-black."
        ),
        row1_frames=(
            "Frame 1: tiny crackling violet-white and antique-gold electric spark gathering near top center on pure solid black; "
            "Frame 2: jagged thin luminous violet-gold lightning leader bolt shooting halfway down vertically on pure black; "
            "Frame 3: blazing heavenly lightning bolt slamming straight down the vertical center axis to the lower base; "
            "Frame 4: thick roaring white-hot violet-rimmed vertical thunder pillar striking bottom center with a bright ground flash."
        ),
        row2_frames=(
            "Frame 5: thunder pillar widening with jagged violet and antique-gold lightning forks branching outward; "
            "Frame 6: intense vertical lightning column bursting at its base into a bright expanding elliptical violet-gold shockwave ring; "
            "Frame 7: PEAK CLIMAX — massive radiant violet-white and gold heavenly thunder pillar crackling with wild branching arcs and glowing ground ring; "
            "Frame 8: PEAK CLIMAX — maximum electric discharge with blazing central bolt, jagged forked lightning tendrils, and bright golden-violet shockwave ring."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — fierce crackling violet-gold plasma pillar surging with secondary jagged lightning forks and rising sparks; "
            "Frame 10: central thunderbolt narrowing and splintering into writhing violet-gold electric arcs as the base ring expands and dims on pure black; "
            "Frame 11: main column dissolved into disconnected jagged violet-white lightning filaments and gold sparks floating on pure solid pitch-black; "
            "Frame 12: thinner flickering purple-violet and antique-gold electric zigzags dispersing cleanly on pure solid pitch-black."
        ),
        row4_frames=(
            "Frame 13: fragmented dimming violet lightning crackles and scattered glowing gold sparks floating on pure solid pitch-black; "
            "Frame 14: faint fading electric spark tendrils and tiny glowing static motes on pure solid pitch-black; "
            "Frame 15: sparse tiny violet-white and gold static spark pinpoints on pure solid pitch-black; "
            "Frame 16: almost completely pure solid pitch-black with two tiny dying violet-gold spark pinpoints."
        ),
        palette_and_style=(
            "High-impact xianxia tribulation lightning VFX on pure pitch-black (#000000) void: blinding white-hot "
            "electric core, luminous royal-violet plasma arcs, antique-gold heavenly thunder accents, crisp jagged "
            "lightning forks popping cleanly against pure black."
        ),
        extra_rules=(
            "CRITICAL: Rows 3 and 4 (frames 9 through 16) MUST remain on 100% pure solid pitch-black (#000000) — "
            "STRICTLY NO white or gray checkerboard transparency pattern, NO gray squares, NO light blocks anywhere."
        ),
    ),
    FlipbookSpec(
        sheet_id="test_iron_chains_seal",
        title="Cursed Spirit Chains & Crimson Hex Seal",
        art_description=(
            "Glowing crimson-rimmed dark spectral iron chains snapping inward into a locked crossed X across the center, "
            "binding tightly while a blazing circular cinnabar Daoist hex seal ring ignites and pulses continuously on top "
            "of the locked chains, then both chains and seal shatter outward into glowing red shards."
        ),
        row1_frames=(
            "Frame 1: four faint glowing crimson ember glints at the four inner diagonal corners of the cell on pure black; "
            "Frame 2: four crimson-rimmed dark iron chain ends lunging diagonally inward toward the center; "
            "Frame 3: heavy glowing-red-edged spectral iron chains snapping almost to the center intersection; "
            "Frame 4: the four iron chains slamming together into a taut locked diagonal X across the center with a bright crimson impact spark."
        ),
        row2_frames=(
            "Frame 5: the taut crossed X iron chains stay locked and clearly visible while a small circular glowing cinnabar seal ring ignites at the center hub; "
            "Frame 6: the crossed X iron chains REMAIN FULLY VISIBLE underneath as the ornate circular blazing cinnabar Daoist seal ring expands wider around the center; "
            "Frame 7: the crossed X iron chains REMAIN FULLY VISIBLE bound behind a radiant glowing circular cinnabar Daoist hex ring with abstract geometric notches; "
            "Frame 8: PEAK CLIMAX — both the taut crimson-rimmed crossed X iron chains AND the blazing circular cinnabar Daoist seal ring pulse intensely with scarlet fire."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — the crossed X iron chains REMAIN FULLY VISIBLE glowing incandescent crimson-orange while the circular cinnabar Daoist seal ring flares at peak brightness; "
            "Frame 10: the crossed X iron chains and circular cinnabar seal ring both stay visible while vibrating and cracking with bright white-crimson fracture lines; "
            "Frame 11: the circular seal ring and crossed iron chains violently shatter at the center into flying glowing red shards and broken chain links; "
            "Frame 12: shattered glowing cinnabar seal ring arcs and broken red-rimmed iron chain links blasting radially outward."
        ),
        row4_frames=(
            "Frame 13: dispersing red-hot chain fragments and fading crimson shard streaks flying outward on pure black; "
            "Frame 14: smaller dimming cinnabar fragments and glowing crimson ember dust drifting on pure black; "
            "Frame 15: faint dying crimson spark specks nearly vanished on pure black; "
            "Frame 16: almost pure solid pitch-black with two tiny fading red embers."
        ),
        palette_and_style=(
            "Dark xianxia curse-seal VFX on pure pitch-black (#000000): heavily rim-lit obsidian iron chains outlined "
            "in vivid glowing cinnabar-crimson and incandescent scarlet energy, combined with a classical circular "
            "Chinese Daoist geometric seal ring (concentric circular ring with abstract geometric bars/cloud notches — "
            "NO Star of David, STRICTLY NO readable Chinese characters or letters)."
        ),
        extra_rules=(
            "CONTINUITY RULE: Once the crossed diagonal X iron chains lock in Frame 4, keep the crossed X iron chains "
            "continuously visible in EVERY single frame from Frame 4 through Frame 10 (never let the chains vanish in "
            "Frames 6 or 9!) until they shatter in Frame 11."
        ),
    ),
    FlipbookSpec(
        sheet_id="test_bagua_formation",
        title="Golden Bagua Daoist Formation Array",
        art_description=(
            "A glowing antique-gold and ink Chinese Eight-Trigram Bagua circular formation igniting from a "
            "central spark, expanding and rotating cleanly as concentric glowing golden geometric seal rings, "
            "then fading softly into golden motes."
        ),
        row1_frames=(
            "Frame 1: tiny luminous warm antique-gold pinpoint spark in the exact center on black; "
            "Frame 2: small bright glowing golden starburst igniting a tiny inner circular ring; "
            "Frame 3: glowing antique-gold inner compass ring expanding smoothly with crisp geometric radial ticks; "
            "Frame 4: inner golden circle expanding further as an outer ring of eight abstract 3-bar trigram bar patterns begins materializing."
        ),
        row2_frames=(
            "Frame 5: full golden concentric Bagua formation array glowing clearly and starting a smooth clockwise rotation; "
            "Frame 6: expanding ornate luminous antique-gold concentric seal rings and geometric trigram bar ring rotated slightly further; "
            "Frame 7: radiant golden Bagua formation array brightening with delicate gilded cloud-scroll ring flourishes rotating smoothly; "
            "Frame 8: PEAK CLIMAX — full crisp blazing antique-gold concentric Bagua formation array with eight geometric trigram bar groups and luminous inner filigree."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — brilliant golden Bagua circular array pulsing at maximum warm gold radiance, rotated smoothly; "
            "Frame 10: concentric golden formation rings rotating further while shedding tiny shimmering golden dust motes; "
            "Frame 11: glowing gold Bagua rings softly expanding and turning translucent, breaking slightly at the edges; "
            "Frame 12: geometric golden rings fragmenting into arcs of luminous gold light and floating motes."
        ),
        row4_frames=(
            "Frame 13: fading broken golden ring arcs dissolving into swirling warm gold dust motes; "
            "Frame 14: soft cloud of dimming antique-gold light motes drifting outward; "
            "Frame 15: sparse faint golden sparkle dust nearly faded; "
            "Frame 16: almost pure pitch-black with a couple tiny faint gold dust motes."
        ),
        palette_and_style=(
            "Top-down strictly orthographic flat circular Daoist formation VFX: luminous antique-gold, "
            "warm pale-gold highlights, subtle amber aura, crisp geometric solid/broken trigram bars and "
            "cloud-scroll rings ONLY — STRICTLY ZERO readable Chinese characters, ZERO English letters, ZERO numbers."
        ),
        extra_rules=(
            "View the Bagua circular array strictly flat straight-on orthographic (perfect circle in every frame, "
            "centered identically in every cell). Use ONLY geometric horizontal solid/broken trigram bar motifs and "
            "abstract cloud-scroll ornament — NEVER draw Chinese calligraphy characters or letters."
        ),
    ),
    FlipbookSpec(
        sheet_id="test_frost_shatter",
        title="Crystalline Celadon Frost Shatter",
        art_description=(
            "Shimmering pale celadon-ice crystal spikes erupting radially from the center, flaring into a "
            "freezing crystalline frost-flower crest, then shattering explosively into glittering ice shards "
            "and frosty mist fading to black."
        ),
        row1_frames=(
            "Frame 1: tiny shimmering pale celadon-white ice glint at the center on black; "
            "Frame 2: small sharp crystalline star nucleus of icy celadon and cyan-white facets forming; "
            "Frame 3: sharp faceted celadon-ice crystal spikes sprouting radially outward in six directions; "
            "Frame 4: longer razor-sharp translucent ice crystal needles erupting radially with glittering frost facets."
        ),
        row2_frames=(
            "Frame 5: branching crystalline frost spikes growing into a sharp symmetrical snowflake-like ice star; "
            "Frame 6: dense radial cluster of luminous pale celadon and glacier-white crystal blades flaring wider; "
            "Frame 7: radiant crystalline frost-flower crest crystallizing with icy mist halo and bright specular glints; "
            "Frame 8: PEAK CLIMAX — brilliant fully formed jagged celadon-ice frost-flower star crest flaring with cold white-cyan luminance."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding icy white-celadon flash along crystalline fracture lines just before shattering; "
            "Frame 10: frost-flower crest violently fracturing and exploding outward into dozens of sharp glittering celadon ice shards; "
            "Frame 11: radial burst of tumbling luminous ice crystal splinters surrounded by a delicate swirling frost mist; "
            "Frame 12: dispersing glittering celadon-ice shards and pale icy mist cloud expanding gently."
        ),
        row4_frames=(
            "Frame 13: scattered dimming ice splinters and faint translucent celadon frost mist wisps; "
            "Frame 14: tiny glittering ice crystal specks and wispy cold vapor fading; "
            "Frame 15: sparse faint frosty glints almost gone; "
            "Frame 16: almost pure pitch-black with two tiny dying icy sparkles."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia ice-jade VFX: luminous pale celadon-ice, glacial cyan-white facets, "
            "crisp pearlescent specular highlights, and translucent cold frost mist glowing clearly against "
            "pure pitch-black."
        ),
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


def build_flipbook_prompt(spec: FlipbookSpec) -> str:
    """Build a strict, zero-chrome 4x4 VFX flipbook sprite-sheet generation prompt."""
    extra = f" {spec.extra_rules}" if spec.extra_rules else ""
    return (
        "Game VFX 2D flipbook animation sprite sheet arranged in an EXACT 4x4 grid "
        "(EXACTLY 4 columns wide by 4 rows tall = 16 equal square cells filling the entire 1:1 square canvas "
        "edge-to-edge with ZERO outer border and ZERO divider gutters). "
        "Background MUST be uniform pure solid pitch-black (#000000) across the entire 1:1 canvas in EVERY single cell. "
        "ABSOLUTE NO-CHROME RULES: STRICTLY NO white grid lines, NO gray grid lines, NO colored divider lines, "
        "NO boxes, NO rounded square tiles, NO white or gray background panels, NO transparency checkerboard blocks, "
        "NO cell borders, NO frame outlines, NO frame numbers, NO text, NO captions, NO arrows, "
        "NO Chinese characters, NO English letters, NO watermarks anywhere in the image. "
        "CAMERA & ALIGNMENT: Fixed locked centered camera across all 16 cells. Every frame is strictly centered "
        "inside its own imaginary equal 1/4 x 1/4 square cell, with generous pitch-black margin around the VFX "
        "inside every cell so NO glow, petal, flame, lightning, chain, ring, or shard ever touches or crosses "
        "into an adjacent cell. Smooth continuous frame-by-frame motion progression reading left-to-right, "
        "top-to-bottom (Row 1 = frames 1-4, Row 2 = frames 5-8, Row 3 = frames 9-12, Row 4 = frames 13-16). "
        f"EFFECT SUBJECT ({spec.title}): {spec.art_description} "
        f"ROW 1 (top row, left to right): {spec.row1_frames} "
        f"ROW 2 (second row, left to right): {spec.row2_frames} "
        f"ROW 3 (third row, left to right): {spec.row3_frames} "
        f"ROW 4 (bottom row, left to right): {spec.row4_frames} "
        f"ART STYLE & PALETTE: {spec.palette_and_style}{extra}"
    )


def _extract_image_bytes(response: Any) -> bytes:
    """Extract raw image bytes from a Gemini generate_content response."""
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


def _call_model_once(client: Any, model_name: str, prompt: str) -> bytes:
    """Invoke a single Gemini image generation call with 1:1 aspect ratio."""
    from google.genai import types  # type: ignore[import-not-found]

    cfg = types.GenerateContentConfig(
        response_modalities=["IMAGE"],
        image_config=types.ImageConfig(aspect_ratio="1:1"),
    )
    resp = client.models.generate_content(
        model=model_name,
        contents=prompt,
        config=cfg,
    )
    return _extract_image_bytes(resp)


def generate_raw_flipbook(
    spec: FlipbookSpec,
    api_key: str,
    primary_model: str = PRIMARY_MODEL,
    fallback_model: str = FALLBACK_MODEL,
) -> tuple[bytes, str]:
    """Generate one raw 1:1 4x4 flipbook sheet via primary model, falling back on HTTP errors."""
    from google import genai  # type: ignore[import-not-found]
    from google.genai import errors as genai_errors  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    prompt = build_flipbook_prompt(spec)

    models_to_try = [primary_model]
    if fallback_model and fallback_model != primary_model:
        models_to_try.append(fallback_model)

    last_err = ""
    for model_name in models_to_try:
        for attempt in range(3):
            try:
                raw_bytes = _call_model_once(client, model_name, prompt)
                return raw_bytes, model_name
            except genai_errors.APIError as exc:
                status_code = getattr(exc, "code", None)
                last_err = f"{model_name} HTTP {status_code}: {str(exc)[:300]}"
                # Retry transient 429/500/503 once before falling back; immediately fall back on 400/404/403
                if status_code in (429, 500, 502, 503, 504) and attempt < 2:
                    time.sleep(5 * (attempt + 1))
                    continue
                print(
                    f"[{spec.sheet_id}] HTTP error on {model_name} (code={status_code}); "
                    f"{'falling back to ' + fallback_model if model_name != fallback_model else 'exhausted'}",
                    flush=True,
                )
                break
            except Exception as exc:
                last_err = f"{model_name}: {str(exc)[:300]}"
                if attempt < 2:
                    time.sleep(4 * (attempt + 1))
                    continue
                break

    raise RuntimeError(f"Flipbook generation failed for {spec.sheet_id}: {last_err}")


def _build_cell_edge_mask(cell_size: int = CELL_SIZE) -> np.ndarray:
    """Build per-cell weight mask: hard-zero 4px border + smooth outer 8% edge/corner feather."""
    coords = np.arange(cell_size, dtype=np.float32)
    yy, xx = np.meshgrid(coords, coords, indexing="ij")

    edge_dist = np.minimum(
        np.minimum(yy, (cell_size - 1) - yy),
        np.minimum(xx, (cell_size - 1) - xx),
    )

    margin_px = max(float(BORDER_ZERO_PX + 2), cell_size * EDGE_FADE_FRAC)
    # 0.0 inside BORDER_ZERO_PX, smoothstep 0..1 across [BORDER_ZERO_PX, margin_px]
    t_edge = np.clip((edge_dist - float(BORDER_ZERO_PX)) / (margin_px - float(BORDER_ZERO_PX)), 0.0, 1.0)
    w_edge = t_edge * t_edge * (3.0 - 2.0 * t_edge)
    w_edge[edge_dist < float(BORDER_ZERO_PX)] = 0.0

    # Gentle radial corner feather in the extreme outer corners so circular crossfades never clip corners
    half = (cell_size - 1) * 0.5
    nx = (xx - half) / half
    ny = (yy - half) / half
    r_norm = np.sqrt(nx * nx + ny * ny)
    t_rad = np.clip((1.16 - r_norm) / (1.16 - 0.92), 0.0, 1.0)
    w_rad = t_rad * t_rad * (3.0 - 2.0 * t_rad)

    return (w_edge * w_rad).astype(np.float32)


def postprocess_flipbook(raw_bytes: bytes) -> tuple[Image.Image, dict[str, Any]]:
    """Resize to 1024x1024 and clean all 16 cells for seamless vfx_flipbook.gdshader playback."""
    src_img = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
    raw_w, raw_h = src_img.size
    resized = src_img.resize((SHEET_SIZE, SHEET_SIZE), Image.Resampling.LANCZOS)
    arr = np.asarray(resized, dtype=np.float32)

    cell_mask = _build_cell_edge_mask(CELL_SIZE)
    out = np.zeros_like(arr, dtype=np.float32)

    cell_coverages: list[float] = []
    max_border_luma_before = 0.0

    for r in range(GRID_ROWS):
        y0 = r * CELL_SIZE
        y1 = y0 + CELL_SIZE
        for c in range(GRID_COLS):
            x0 = c * CELL_SIZE
            x1 = x0 + CELL_SIZE
            cell = arr[y0:y1, x0:x1, :].copy()

            # Measure accidental border energy prior to zeroing (diagnostic only)
            cell_luma_raw = (
                0.299 * cell[..., 0] + 0.587 * cell[..., 1] + 0.114 * cell[..., 2]
            )
            border_max = float(
                max(
                    cell_luma_raw[:BORDER_ZERO_PX, :].max(),
                    cell_luma_raw[-BORDER_ZERO_PX:, :].max(),
                    cell_luma_raw[:, :BORDER_ZERO_PX].max(),
                    cell_luma_raw[:, -BORDER_ZERO_PX:].max(),
                )
            )
            if border_max > max_border_luma_before:
                max_border_luma_before = border_max

            # 1) Zero 4px cell-edge border & apply smooth outer 8% edge/radial feather
            cell *= cell_mask[..., None]

            # 2) Suppress near-black background noise (luma < 12 -> 0, soft ramp 12..20)
            luma = 0.299 * cell[..., 0] + 0.587 * cell[..., 1] + 0.114 * cell[..., 2]
            t_luma = np.clip(
                (luma - BLACK_LUMA_CUTOFF) / (BLACK_LUMA_RAMP_END - BLACK_LUMA_CUTOFF),
                0.0,
                1.0,
            )
            luma_gate = t_luma * t_luma * (3.0 - 2.0 * t_luma)
            luma_gate[luma < BLACK_LUMA_CUTOFF] = 0.0
            cell *= luma_gate[..., None]

            out[y0:y1, x0:x1, :] = cell

            final_luma = 0.299 * cell[..., 0] + 0.587 * cell[..., 1] + 0.114 * cell[..., 2]
            cov = float(np.mean(final_luma >= BLACK_LUMA_CUTOFF))
            cell_coverages.append(round(cov, 3))

    out_u8 = np.clip(np.rint(out), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")

    metrics = {
        "raw_size": [raw_w, raw_h],
        "final_size": [SHEET_SIZE, SHEET_SIZE],
        "max_border_luma_before": round(max_border_luma_before, 1),
        "cell_coverages": cell_coverages,
    }
    return final_img, metrics


def process_one(
    spec: FlipbookSpec,
    api_key: str,
    primary_model: str,
    fallback_model: str,
) -> dict[str, Any]:
    """Generate, post-process, and save one 4x4 WebP flipbook."""
    t0 = time.perf_counter()
    raw_bytes, model_used = generate_raw_flipbook(
        spec=spec,
        api_key=api_key,
        primary_model=primary_model,
        fallback_model=fallback_model,
    )
    final_img, metrics = postprocess_flipbook(raw_bytes)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = OUT_DIR / f"{spec.sheet_id}.webp"
    final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)
    elapsed = round(time.perf_counter() - t0, 1)
    size_kb = round(out_path.stat().st_size / 1024.0, 2)
    return {
        "sheet_id": spec.sheet_id,
        "output": str(out_path),
        "model_used": model_used,
        "elapsed_sec": elapsed,
        "size_kb": size_kb,
        **metrics,
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate 6 contrasting 4x4 Xianxia VFX test flipbooks via Gemini Image."
    )
    parser.add_argument(
        "--only",
        nargs="+",
        default=None,
        help="Optional subset of sheet_ids to generate (default: all 6).",
    )
    parser.add_argument(
        "--model",
        default=PRIMARY_MODEL,
        help=f"Primary Gemini image model (default: {PRIMARY_MODEL}).",
    )
    parser.add_argument(
        "--fallback-model",
        default=FALLBACK_MODEL,
        help=f"Fallback Gemini image model on HTTP error (default: {FALLBACK_MODEL}).",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=3,
        help="Parallel generation workers (default: 3).",
    )
    args = parser.parse_args()

    specs = list(FLIPBOOK_SPECS)
    if args.only:
        wanted = set(args.only)
        known = {s.sheet_id for s in FLIPBOOK_SPECS}
        unknown = sorted(wanted - known)
        if unknown:
            print(f"Unknown sheet_id(s): {', '.join(unknown)}. Valid: {', '.join(sorted(known))}", file=sys.stderr)
            return 2
        specs = [s for s in FLIPBOOK_SPECS if s.sheet_id in wanted]

    api_key = read_gemini_api_key()
    print(
        f"Generating {len(specs)} 4x4 flipbook(s) with primary={args.model}, fallback={args.fallback_model}, "
        f"workers={args.workers}...",
        flush=True,
    )

    results: list[dict[str, Any]] = []
    failures: list[tuple[str, str]] = []

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        future_map = {
            pool.submit(process_one, spec, api_key, args.model, args.fallback_model): spec
            for spec in specs
        }
        for fut in concurrent.futures.as_completed(future_map):
            spec = future_map[fut]
            try:
                res = fut.result()
                results.append(res)
                cov = res["cell_coverages"]
                print(
                    f"[OK] {res['sheet_id']}.webp | model={res['model_used']} | "
                    f"raw={res['raw_size'][0]}x{res['raw_size'][1]} -> 1024x1024 | "
                    f"{res['size_kb']} KB | {res['elapsed_sec']}s | "
                    f"border_max_before={res['max_border_luma_before']} | "
                    f"cov=[{min(cov):.2f}..{max(cov):.2f}]",
                    flush=True,
                )
            except Exception as exc:
                failures.append((spec.sheet_id, str(exc)))
                print(f"[FAIL] {spec.sheet_id}: {exc}", file=sys.stderr, flush=True)

    print("\nSummary:")
    for res in sorted(results, key=lambda r: r["sheet_id"]):
        rel = f"assets/vfx/flipbooks/{res['sheet_id']}.webp"
        print(f"  vfx_flipbook {rel} 4 4   ({res['size_kb']} KB, {res['model_used']})")

    if failures:
        print(f"\n{len(failures)} sheet(s) failed.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
