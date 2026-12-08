#!/usr/bin/env python3
"""Regenerate 18 High-Priority Audited VFX assets (Regen Wave A) via OpenAI ONLY.

Uses strictly text-only `POST /v1/images/generations` with `gpt-image-2.6-sunburst`
(`quality="medium"` default, NEVER `/v1/images/edits`, ZERO Gemini API calls):
  - 1 Curved Ward Barrier (`assets/vfx/wards/ward_hex_cloud_shell.webp`):
      OpenAI `1024x1536` -> `512x682` RGB WebP (`q=94`), convex `)` right-curving arc,
      `arcX ~ 64%`, pure `#000000` void, `max_border_rgb == 0`.
  - 1 Micro-Prop Cutout (`assets/vfx/props/crimson_thorn.webp`):
      OpenAI `1024x1024` on flat chroma-key green `#00FF00` -> border-seeded green-key
      + despill + premultiplied LANCZOS fit -> `256x256` RGBA WebP (`q=92`),
      `max_border_rgb == 0`, `max_border_alpha == 0`, high contrast (`dr > 210`).
  - 1 Panoramic Domain Mask (`assets/vfx/masks/domains/frozen-marrow-pact.webp`):
      OpenAI `1536x1024` -> center-cropped `1376x512` grayscale RGB WebP (`q=90`),
      pure `#000000` background (`bdr == 0`, `p50 <= 12`, `dr >= 220`).
  - 15 4x4 Impact / Heal / Tier-3 Flipbooks (`assets/vfx/flipbooks/*.webp`):
      OpenAI `1024x1024` -> `1024x1024` 4x4 RGB WebP (`q=90`), adaptive corner-floor
      pedestal subtraction + 16px VP8 macroblock zero-margin (`FLIPBOOK_CELL_ZERO_PX = 16.0`,
      `FLIPBOOK_FEATHER_FRAC = 0.12`), guaranteeing `outB == 0` and `cellB == 0`.

Raw PNGs are cached under `build/vfx-sfx-staging/vfx_regen_a/raw/`.
Contact sheets are written under `build/vfx-sfx-staging/vfx_regen_a/`:
  - `wave_a_singles_sheet.png`
  - `wave_a_flipbooks_1.png`
  - `wave_a_flipbooks_2.png`

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/regen_audited_vfx_wave_a.py --plan
  python -I tools/asset-pipeline/vfx/regen_audited_vfx_wave_a.py --workers 2
  python -I tools/asset-pipeline/vfx/regen_audited_vfx_wave_a.py --only imp_ink_dragon
  python -I tools/asset-pipeline/vfx/regen_audited_vfx_wave_a.py --rebuild-only
"""

from __future__ import annotations

import argparse
import base64
import collections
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
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[3]
WARDS_DIR = REPO_ROOT / "assets" / "vfx" / "wards"
PROPS_DIR = REPO_ROOT / "assets" / "vfx" / "props"
DOMAINS_DIR = REPO_ROOT / "assets" / "vfx" / "masks" / "domains"
FLIPBOOKS_DIR = REPO_ROOT / "assets" / "vfx" / "flipbooks"

STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "vfx_regen_a"
RAW_DIR = STAGING_DIR / "raw"

SHEET_SINGLES_PATH = STAGING_DIR / "wave_a_singles_sheet.png"
SHEET_FLIPBOOKS_1_PATH = STAGING_DIR / "wave_a_flipbooks_1.png"
SHEET_FLIPBOOKS_2_PATH = STAGING_DIR / "wave_a_flipbooks_2.png"
METRICS_JSON_PATH = STAGING_DIR / "wave_a_metrics.json"

OPENAI_GENERATIONS_URL = "https://api.openai.com/v1/images/generations"
OPENAI_PRIMARY_MODEL = "gpt-image-2.6-sunburst"
OPENAI_FALLBACK_MODEL = "gpt-image-2"
OPENAI_DEFAULT_QUALITY = "medium"
OPENAI_PORTRAIT_SIZE = "1024x1536"
OPENAI_LANDSCAPE_SIZE = "1536x1024"
OPENAI_SQUARE_SIZE = "1024x1024"
OPENAI_MIN_REQUEST_INTERVAL_SEC = 1.4

# Post-processing target specs
WARD_WIDTH = 512
WARD_HEIGHT = 682
WARD_WEBP_QUALITY = 94
WARD_FEATHER_FRAC = 0.06
WARD_ZERO_MARGIN_PX = 10.0
WARD_TARGET_ARC_CX_FRAC = 0.64

PROP_SIZE = 256
PROP_WEBP_QUALITY = 92
PROP_PADDING_FRAC = 0.075

DOMAIN_WIDTH = 1376
DOMAIN_HEIGHT = 512
DOMAIN_WEBP_QUALITY = 90
DOMAIN_FEATHER_FRAC = 0.05
DOMAIN_ZERO_MARGIN_PX = 12.0

GRID_COLS = 4
GRID_ROWS = 4
CELL_SIZE = 256
FLIPBOOK_SIZE = CELL_SIZE * GRID_COLS  # 1024x1024
FLIPBOOK_WEBP_QUALITY = 90
FLIPBOOK_FEATHER_FRAC = 0.12
FLIPBOOK_CELL_ZERO_PX = 16.0

PEDESTAL_FLOOR = 8.0
LUMA_CROP_THRESHOLD = 16.0

_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0


@dataclass(frozen=True)
class WaveAVfxSpec:
    """Specification for one Wave A regenerated VFX asset."""

    stem: str
    collection: str  # "ward" | "prop" | "domain" | "flipbook"
    label: str
    api_size: str
    motif_prompt: str
    row1_frames: str = ""
    row2_frames: str = ""
    row3_frames: str = ""
    row4_frames: str = ""
    palette_notes: str = ""

    @property
    def output_path(self) -> Path:
        if self.collection == "ward":
            return WARDS_DIR / f"{self.stem}.webp"
        if self.collection == "prop":
            return PROPS_DIR / f"{self.stem}.webp"
        if self.collection == "domain":
            return DOMAINS_DIR / f"{self.stem}.webp"
        return FLIPBOOKS_DIR / f"{self.stem}.webp"

    @property
    def raw_path(self) -> Path:
        return RAW_DIR / f"{self.stem}.png"


# ---------------------------------------------------------------------------
# Style Headers (Text-Only /v1/images/generations — Strict Void & Containment)
# ---------------------------------------------------------------------------

WARD_STYLE_HEADER = (
    "Single 2D game VFX sprite texture for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Chinese Xianxia painterly Daoist spirit-energy art style. "
    "CRITICAL SUBJECT & CURVATURE ORIENTATION: A single majestic vertical curved translucent "
    "Xianxia Daoist Energy Barrier Shield shaped as a graceful tall vertical crescent arc "
    "curving CONVEXLY TO THE RIGHT (like a large closing parenthesis ')'), bowing outward "
    "toward the right side of the frame so it protects an unseen cultivator standing on the "
    "left from incoming attacks arriving from the right. NOT a flat square tile or repeating "
    "wallpaper! "
    "Its razor-crisp, brightest incandescent pure-white/ivory hot leading arc runs vertically "
    "along the RIGHT convex outer edge and tapers cleanly into elegant pointed Song-Ming "
    "calligraphic tips at both the top and bottom. Translucent spiritual energy, motifs, and "
    "ethereal qi wisps trail softly inward to the LEFT and dissolve cleanly into pure pitch "
    "blackness. "
    "CRITICAL FRAMING & MARGINS: Compose the vertical curved barrier centered vertically in the "
    "portrait frame with its glowing convex arc spine slightly right of center; leave GENEROUS "
    "completely empty uniform solid pure black (#000000) margin on ALL FOUR SIDES (top, bottom, "
    "left, right) so neither the top tip, bottom tip, nor any mist wisps ever touch or get "
    "cropped by the image edges. "
    "CRITICAL PALETTE & MATERIAL: Purely translucent, self-illuminated Daoist spirit-energy "
    "painted in high-contrast incandescent pure-white, luminous ivory, silver, and warm pale "
    "champagne-gold spirit-light so a game shader can dynamically tint and stack barriers cleanly. "
    "CRITICAL BACKGROUND & STRICT NEGATIVES: Floating completely isolated on 100% uniform "
    "solid pure pitch-black (#000000) void. STRICTLY NO repeating pattern filling the canvas, "
    "NO flat tile, NO human character, NO cultivator, NO silhouette, NO solid opaque metal/stone "
    "blocks, NO dark outlines, NO grey or colored background haze, NO rectangular border or frame, "
    "NO cropped tips, NO text, NO letters, NO Chinese/Vietnamese/hanzi characters, NO numbers, "
    "NO watermarks."
)

PROP_GREEN_STYLE_HEADER = (
    "Single isolated 2D game VFX micro-prop icon painted in bold high-contrast Song-Ming Chinese "
    "Xianxia painterly style. "
    "BACKGROUND REQUIREMENT: Flat, completely uniform, solid bright chroma-key green (#00FF00) "
    "studio background filling the entire 1:1 square canvas edge-to-edge, with a generous empty "
    "16% solid #00FF00 green margin around all four sides so nothing touches the canvas edges. "
    "COLOR SEPARATION RULE: STRICTLY ZERO green, olive, teal, or emerald pixels anywhere on the "
    "painted object itself — use ONLY rich crimson, ruby, scarlet, deep obsidian-burgundy, warm "
    "vermilion, ember-orange, and bright incandescent gold/ivory highlights so the chroma-key "
    "extraction is 100% lossless! "
    "VISIBILITY & CONTRAST: Bold, chunky, sculptural, immediately readable silhouette designed "
    "to pop vividly at 28-48px particle size over a dark combat arena, with luminous bright "
    "incandescent rim highlights and strong value contrast. "
    "STRICT NEGATIVES: ONLY this single isolated painted object in the center — ZERO green leaves, "
    "ZERO green stems, ZERO drop shadow, ZERO cast shadow, ZERO colored aura or haze bleeding "
    "onto the #00FF00 green background, ZERO gradient backdrop, ZERO frame, ZERO border, ZERO "
    "text, ZERO letters, ZERO numbers, ZERO watermark, ZERO tiny detached dots or dust."
)

DOMAIN_STYLE_HEADER = (
    "Ultra-wide panoramic 2.7:1 monochrome white-on-black VFX shader luminance mask for a Chinese "
    "Xianxia RPG ultimate domain arena backdrop (used as additive luminance mask). "
    "CRITICAL FRAMING: Compose the entire panoramic subject inside a wide horizontal 2.7:1 band "
    "spanning across the middle 54% height of the 1536x1024 landscape canvas, leaving pure solid "
    "pitch-black (#000000) void above, below, and a clean 10% pure #000000 margin along the left "
    "and right edges so NOTHING hard-clips when center-cropped to 1376x512. "
    "CRITICAL CONTRAST & NEGATIVE SPACE: At least 55% of the active panoramic band MUST be deep, "
    "pure pitch-black (#000000) negative space so the arena NEVER turns milky grey! Paint ONLY "
    "razor-crisp, high-contrast luminous pure-white (#FFFFFF) and bright silver-white Chinese ink "
    "brushwork, sharp crystalline edges, and delicate fine ink-mist filaments emerging cleanly "
    "from pitch-black (#000000) void. "
    "STRICT NEGATIVES: STRICTLY pure monochrome grayscale luminance ONLY (white, silver, crisp "
    "mid-grey on #000000 pitch-black) — ZERO milky grey washout, ZERO flat grey fog blanket, "
    "ZERO color or blue/red tint, ZERO frame, ZERO vignette box, ZERO text, ZERO letters, ZERO "
    "Chinese/Vietnamese/hanzi characters, ZERO numbers, ZERO watermark."
)

FLIPBOOK_STYLE_HEADER = (
    "2D game VFX flipbook animation sprite sheet for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Chinese Xianxia painterly Daoist combat VFX art style. "
    "EXACT 4x4 SPRITE SHEET LAYOUT: 4 columns wide by 4 rows tall = 16 equal uniform square "
    "cells filling the entire 1:1 square canvas edge-to-edge with ZERO outer border and ZERO "
    "divider gutters. "
    "BACKGROUND PURITY: 100% uniform solid pure pitch-black (#000000) void across the entire "
    "canvas in EVERY single cell. CRITICAL ANTI-HAZE & ANTI-CARD RULE: STRICTLY ZERO ambient "
    "colored glow, ZERO fog blanket, ZERO hazy gradient, ZERO tinted backdrop, and ZERO rounded-"
    "square glowing card/icon panels filling ANY cell — every cell MUST look like an isolated "
    "luminous combat burst floating freely in one continuous seamless #000000 void with NEVER a "
    "visible square tile, lit box, icon card, or rectangular cell boundary! "
    "ABSOLUTE NO-CHROME RULES: STRICTLY ZERO white/gray/colored grid lines, ZERO divider bars, "
    "ZERO cell boxes, ZERO square panels, ZERO rounded tiles, ZERO frames, ZERO checkerboard, "
    "ZERO numbers, ZERO labels, ZERO captions, ZERO arrows, ZERO Chinese/Vietnamese/English "
    "text or letters, ZERO watermarks, ZERO human faces or characters. "
    "CAMERA & STRICT INNER-60% CELL CONTAINMENT: Fixed locked centered camera across all 16 cells. "
    "Keep EVERY animation frame compact and centered strictly inside the INNER 60% of its invisible "
    "equal 1/4 x 1/4 square cell, surrounded by a WIDE completely empty pure #000000 pitch-black "
    "margin (at least 20% empty black padding on TOP, BOTTOM, LEFT, RIGHT, and ALL FOUR CORNERS "
    "of every cell) so NO ray, beam, rain streak, lightning bolt, ring, cloud, shard, or spark "
    "ever touches or gets guillotined by a cell edge! "
    "COHERENT SEQUENTIAL 4-ACT PROGRESSION: Read strictly left-to-right, top-to-bottom with smooth "
    "continuous motion and ONE unified visual motif and palette across all 16 frames (ZERO random "
    "subject/color jumps, ZERO static repeated sticker frames!): "
    "Row 1 (Frames 1-4) = subtle pinpoint onset/ignition (Frame 1 is small & dim on 97% black) "
    "gathering energy smoothly; "
    "Row 2 (Frames 5-8) = rapid kinetic expansion surging to Frame 8 peak climax; "
    "Row 3 (Frames 9-12) = dynamic peak fallout, shattering/expanding outward into arcs & sparks; "
    "Row 4 (Frames 13-16) = gentle dissipation fading cleanly to 99% pure #000000 black by Frame 16. "
    "Purely luminous, self-illuminated spirit-energy brushwork with crisp incandescent cores."
)


# ---------------------------------------------------------------------------
# All 18 High-Priority Audited Wave A VFX Specifications
# ---------------------------------------------------------------------------

ASSETS_18: tuple[WaveAVfxSpec, ...] = (
    # =======================================================================
    # 1. Curved Ward Barrier (`512x682` RGB WebP q=94)
    # =======================================================================
    WaveAVfxSpec(
        stem="ward_hex_cloud_shell",
        collection="ward",
        label="1. Hex Cloud Shell Ward (Van Giap Ho Trao)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Hexagonal Cloud-Lattice Daoist Spirit-Barrier Ward (Van Giap Ho Trao) curving "
            "CONVEXLY TO THE RIGHT (')' arc): a majestic tall curved translucent energy shield "
            "bowing strongly outward to the right, woven from luminous interlocking hexagonal "
            "tortoise-shell qi-lattice cells seamlessly intertwined with graceful Song-Ming "
            "auspicious curling ruyi clouds (xiangyun) and delicate filigree swirls. "
            "A razor-bright incandescent pure-white and warm ivory-gold leading outer crescent "
            "arc traces the right convex edge cleanly and tapers into slender pointed calligraphic "
            "cloud-tips at both top and bottom, while the translucent luminous hexagonal cloud-"
            "lattice and soft champagne-gold qi wisps fade smoothly leftward into pure pitch-black "
            "(#000000) void. NOT a repeating wallpaper tile — a single curved crescent shield "
            "floating cleanly with generous #000000 margins on all four sides."
        ),
    ),
    # =======================================================================
    # 2. Micro-Prop RGBA Cutout (`256x256` RGBA WebP q=92)
    # =======================================================================
    WaveAVfxSpec(
        stem="crimson_thorn",
        collection="prop",
        label="2. Crimson Spirit-Thorn Briar Prop",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "One single bold, sculptural, high-contrast Song-Ming painterly Xianxia crimson-rose "
            "spirit-thorn briar sprig arranged diagonally in a crisp dynamic S-curve: a sturdy "
            "twisted dark obsidian-burgundy thorny briar branch armed with 4 large fierce curved "
            "ruby-crimson crystal-sharp spines/barbs and a blazing luminous crimson-scarlet thorny "
            "rose-bud crest at its upper tip, rim-lit with brilliant incandescent vermilion-gold "
            "and bright white-gold ember highlights running along every sharp thorn spine and "
            "ridge so the entire sprig gleams with fierce luminous crimson energy and reads "
            "instantly at small particle sizes. STRICTLY ZERO green leaves, ZERO green stems, "
            "ZERO green tint anywhere on the sprig — ONLY deep obsidian-burgundy, rich ruby-crimson, "
            "vivid scarlet-vermilion, and blazing pale-gold highlights against flat solid #00FF00."
        ),
    ),
    # =======================================================================
    # 3. Panoramic Domain Mask (`1376x512` grayscale RGB WebP q=90)
    # =======================================================================
    WaveAVfxSpec(
        stem="frozen-marrow-pact",
        collection="domain",
        label="3. Domain Mask: Frozen Marrow Pact",
        api_size=OPENAI_LANDSCAPE_SIZE,
        motif_prompt=(
            "A dramatic panoramic crystalline ice-marrow glacier chasm and ancient fractured frost-"
            "pact sigil domain aura floating in deep pitch-black (#000000) void: sweeping jagged "
            "pure-white glacial ice-spire ridges and razor-sharp faceted frost-crystal stalactites "
            "framing the left and right flanks of an abyssal pitch-black chasm, converging toward "
            "a crisp luminous hollow octagonal geometric frost-seal mandala ring and swirling "
            "sumi-ink blizzard currents spanning the wide center (purely abstract geometric frost-"
            "crystal knotwork and ice-crack spokes ONLY — ZERO readable text or hanzi). "
            "Ultra-crisp incandescent pure-white crystalline rims, sharp white frost needles, and "
            "sparkling snow-splatter arcs over expansive deep pitch-black (#000000) void negative "
            "space — ZERO grey haze blanket, ZERO milky washout."
        ),
    ),
    # =======================================================================
    # 4-10. High-Visibility Heal & Impact Flipbooks (7 assets, 1024x1024 4x4)
    # =======================================================================
    WaveAVfxSpec(
        stem="heal_jade_rain",
        collection="flipbook",
        label="4. Heal: Jade Spirit Rain (Ngoc Lo Vu)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Healing Jade Spirit-Rain & Blooming Lotus Dew Cascade: compact gentle glowing emerald-"
            "jade dewdrop rain streaks falling strictly inside the inner 60% of each cell (starting "
            "WELL BELOW the top margin — NEVER touching the top or bottom cell edge!) into a "
            "centered luminous sprouting jade-lotus ripple pool that blooms with warm golden-jade "
            "vitality motes and dissolves cleanly to #000000."
        ),
        row1_frames=(
            "Frame 1: tiny pinpoint pale-jade dew spark and three short delicate falling jade droplets strictly centered inside inner 45% on #000000; "
            "Frame 2: compact cluster of short tapered luminous jade raindrop streaks descending gently toward a small glowing emerald ripple ring at lower-center; "
            "Frame 3: graceful short cascading emerald-jade spirit-rain drops landing on an expanding translucent jade water-ripple halo as a small luminous lotus bud emerges; "
            "Frame 4: vibrant compact jade spirit-rain shower nourishing a glowing translucent celadon-jade lotus blossom unfolding in the center of the cell."
        ),
        row2_frames=(
            "Frame 5: blossoming radiant jade-emerald lotus encircled by sparkling falling dewdrop streaks (all tapered smoothly well inside inner 60% margin) and rising golden vitality sparks; "
            "Frame 6: lush glowing jade spirit-rain cascading over a fully open incandescent white-jade healing lotus with soft concentric emerald dew-ripples; "
            "Frame 7: shimmering peak jade-dew rainfall illuminating translucent emerald lotus petals and swirling pale-gold healing qi ribbons strictly within inner 62%; "
            "Frame 8: PEAK CLIMAX — serene radiant jade-and-gold lotus dew cascade at full luminous bloom with sparkling emerald rain beads, ascending gold vitality motes, and concentric jade healing ripples on pure #000000."
        ),
        row3_frames=(
            "Frame 9: jade rain tapering into delicate floating emerald dew-pearls as bright golden-jade vitality petals lift gracefully upward; "
            "Frame 10: dissolving luminous jade lotus ripples sending spiraling pale-emerald healing wisps and shimmering gold dew sparks upward; "
            "Frame 11: airy gentle shower of floating celadon-jade droplets and glowing golden vitality motes dispersing cleanly; "
            "Frame 12: soft fading emerald-gold healing sparkles and whisper-thin jade mist wisps strictly centered."
        ),
        row4_frames=(
            "Frame 13: dimming sparse jade-white and pale-gold dewdrop sparkles drifting gently on #000000; "
            "Frame 14: tiny delicate celadon-gold vitality motes softly fading on #000000; "
            "Frame 15: two or three faint dying pale-jade pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading jade specks."
        ),
        palette_notes=(
            "Luminous emerald-jade, soft celadon-white lotus glow, incandescent pure-white dew cores, "
            "and warm pale champagne-gold vitality sparks on 100% pure #000000. STRICTLY NO vertical "
            "columns or rain lines reaching the top or bottom cell border."
        ),
    ),
    WaveAVfxSpec(
        stem="heal_starlight_dew",
        collection="flipbook",
        label="5. Heal: Starlight Dew (Tinh Quang Lo)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Healing Starlight Dew & Celestial Crescent Bloom: a compact luminous silver-gold "
            "crescent star-halo coalesces inside the inner 60% of the cell, shedding descending "
            "starlight dewdrop motes that bloom into a delicate celestial constellation healing "
            "ring before dissolving into stardust (ZERO ceiling-touching rays or beams!)."
        ),
        row1_frames=(
            "Frame 1: single tiny twinkling white-gold star pinpoint floating at center on pure #000000; "
            "Frame 2: delicate miniature luminous silver-gold crescent arc forming around the star with three tiny descending starlight dew beads; "
            "Frame 3: graceful compact silver-gold celestial crescent shedding glistening star-spark droplets into a small shimmering circular dew halo below it; "
            "Frame 4: expanding orbital constellation ring of crisp silver-gold starlight dew beads spiraling gently around a glowing ivory crescent."
        ),
        row2_frames=(
            "Frame 5: luminous starlight dew motes cascading in curved orbital arcs into a blooming silver-and-champagne celestial flower halo strictly inside inner 58%; "
            "Frame 6: radiant silvery-gold crescent and blooming starlight petals shedding shimmering celestial dew ripples and tiny diamond four-point stars; "
            "Frame 7: luminous celestial healing halo swirling with pearlescent silver-indigo starlight ribbons, pale-gold dew beads, and delicate constellation threads; "
            "Frame 8: PEAK CLIMAX — breathtaking compact silver-gold starlight dew bloom with incandescent white-gold crescent core, blooming celestial light petals, and orbiting star-motes on pure #000000."
        ),
        row3_frames=(
            "Frame 9: starlight petals gracefully unfurling into spiraling silver-gold stardust ribbons and rising pearlescent dew pearls; "
            "Frame 10: delicate concentric silver-gold constellation ripples dissolving into airy shimmering star-motes; "
            "Frame 11: gentle drifting halo of tiny four-point silver-gold stars and faint pale-champagne wisps; "
            "Frame 12: sparse glittering silver-gold stardust specks lifting softly within center."
        ),
        row4_frames=(
            "Frame 13: dimming sparse warm-gold and silver starlight pinpoints on #000000; "
            "Frame 14: tiny fading pearlescent stardust specks on #000000; "
            "Frame 15: two or three barely visible dying silver-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading star specks."
        ),
        palette_notes=(
            "Pearlescent silver-white, incandescent champagne-gold star cores, subtle cool celestial "
            "pale-indigo rim accents on 100% pure #000000. STRICTLY compact circular/orbital shape — "
            "ZERO vertical sunbeams or rays touching the top edge of any cell."
        ),
    ),
    WaveAVfxSpec(
        stem="imp_ink_dragon",
        collection="flipbook",
        label="6. Impact: Sumi-e Ink Calligraphy Dragon (Mac Long)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Song-Ming Sumi-e Ink-Wash & Pale-Jade/Indigo/Silver Calligraphy Spirit Dragon Coiling "
            "Strike: a dynamic swirling luminous ink-brush vortex unleashes a fierce coiling eastern "
            "calligraphic spirit-dragon painted in glowing silver-white, pale celadon-jade, and misty "
            "cool-indigo sumi-e dry-brush energy (STRICTLY ZERO orange, ZERO red, ZERO fire!)."
        ),
        row1_frames=(
            "Frame 1: small crisp calligraphic silver-white & cool-indigo ink-brush drop swirling dead-center on pure #000000; "
            "Frame 2: rapid curving sumi-e ink-light brush stroke whipping into a tight spiral vortex with pale celadon-jade ink splatters; "
            "Frame 3: swirling luminous silver-jade and slate-indigo ink vortex coiling tightly as a glowing calligraphic dragon head silhouette begins to emerge; "
            "Frame 4: fierce luminous pale-jade and silver-white ink-brush dragon head & whiskered crest lunging forward out of the coiling indigo sumi-e swirl."
        ),
        row2_frames=(
            "Frame 5: sinuous calligraphic sumi-e spirit dragon coiling dynamically around center in sweeping luminous silver-white dry-brush strokes and pale-jade scale glints; "
            "Frame 6: fierce coiled ink-wash dragon striking in a blazing crescent sweep with trailing indigo-slate ink ribbons, celadon qi mist, and flying silver ink droplets; "
            "Frame 7: full majestic Song-Ming calligraphy dragon loop surging at high energy with razor-bright silver-white dorsal spine highlights, jade-tinted whiskers, and dynamic ink-splatter arcs; "
            "Frame 8: PEAK CLIMAX — breathtaking coiling sumi-e ink-dragon strike erupting into a crisp luminous pale-jade, silver-white, and misty indigo calligraphic shock-ring with flying ink beads strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: coiling ink-dragon body unwinding into sweeping calligraphic silver-jade brush crescents and spraying cool indigo-white ink splatters; "
            "Frame 10: dramatic thinning sumi-e dragon tail whip dissolving into curling pale-celadon and silver ink-wash ribbons; "
            "Frame 11: graceful drifting calligraphy ink-mist curls, faint indigo wisps, and sparkling silver-jade ink droplets; "
            "Frame 12: airy scattered pale-jade and silver sumi-e brush wisps fading gently."
        ),
        row4_frames=(
            "Frame 13: dimming sparse silver-white and pale-jade ink-mist specks on #000000; "
            "Frame 14: faint drifting celadon-silver calligraphy wisps fading softly on #000000; "
            "Frame 15: two or three barely visible silver-jade pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic silver ink specks."
        ),
        palette_notes=(
            "STRICT COOL INK-WASH PALETTE ONLY: incandescent moonlit silver-white core, luminous "
            "pale celadon-jade highlights, cool misty slate-indigo & smoky blue-grey sumi-e brushwork "
            "on pure #000000. ABSOLUTELY ZERO orange, ZERO amber, ZERO red, ZERO yellow fire or flames!"
        ),
    ),
    WaveAVfxSpec(
        stem="imp_guqin_mandala",
        collection="flipbook",
        label="7. Impact: Guqin Acoustic Mandala (Co Cam Am Ba)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Luminous Golden-Jade Guqin Acoustic Ripple Mandala & Plucked Soundwave Rings: plucked "
            "vibrating silk-string light chords snap at center and radiate crisp concentric golden-"
            "jade pentatonic soundwave ripples and harmonic qi sparks, staying strictly compact "
            "inside the inner 60% of every cell with ZERO 4-sided clipping."
        ),
        row1_frames=(
            "Frame 1: thin glowing white-gold horizontal plucked guqin silk-string spark trembling dead-center on pure #000000; "
            "Frame 2: three fine luminous golden-jade acoustic string filaments vibrating sharply in sine waves at center; "
            "Frame 3: taut plucked white-gold chords snapping with a crisp pinpoint sonic flash and an emerging small circular jade-gold acoustic ring; "
            "Frame 4: bright harmonic golden-jade core pulsing outward into twin nested vibrating pentatonic ripple rings intersected by fine luminous string arcs."
        ),
        row2_frames=(
            "Frame 5: crisp ornate golden-jade guqin acoustic mandala blooming cleanly with symmetrical harmonic soundwave rings and fluttering jade qi notes strictly inside inner 56%; "
            "Frame 6: resonant layered golden-and-jade concentric sonic ripples expanding with shimmering vibrating string-wave spokes and crisp gold sparks; "
            "Frame 7: radiant geometric acoustic mandala crest pulsing with incandescent white-gold harmonic rings, sweeping celadon soundwave arcs, and luminous musical sparkles; "
            "Frame 8: PEAK CLIMAX — dazzling compact golden-jade guqin acoustic shockwave mandala at peak resonance with crisp concentric harmonic rings and radiating golden sound-motes inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: outer golden-jade soundwave rings breaking cleanly into graceful vibrating harmonic arcs and sparkling celadon-gold notes; "
            "Frame 10: thinning nested pale-gold acoustic ripples oscillating outward as luminous jade string-threads dissolve; "
            "Frame 11: delicate fading golden-jade sonic wave crescents and drifting shimmering harmonic sparks; "
            "Frame 12: sparse vibrating pale-gold and jade acoustic dust motes lingering softly."
        ),
        row4_frames=(
            "Frame 13: dimming sparse golden-white and pale-jade soundwave sparks on #000000; "
            "Frame 14: tiny fading champagne-gold harmonic pinpoints on #000000; "
            "Frame 15: two or three barely visible pale-gold specks on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading gold specks."
        ),
        palette_notes=(
            "Incandescent white-gold plucked string core, luminous antique-gold and translucent "
            "emerald-jade concentric acoustic ripple rings, delicate shimmering sparks on pure "
            "#000000. Purely abstract geometric soundwaves & lotus filigree — ZERO readable text or hanzi."
        ),
    ),
    WaveAVfxSpec(
        stem="imp_glacial_shatter",
        collection="flipbook",
        label="8. Impact: Glacial Ice Lotus Shatter (Bang Lien Toai)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Explosive 4-Act Crystalline Frost-Ice Lotus Freezing & Violently Shattering: tiny "
            "frost-star nucleation (F1-F3) crystallizes into a razor-faceted glowing cyan-white "
            "frost-lotus impact flash (F4-F6), then violently shatters into dozens of tumbling "
            "sharp faceted ice shards & diamond frost dust (F7-F11) fading cleanly by F16. "
            "DRAMATIC MOTION EVERY FRAME — NEVER a static snowflake clipart!"
        ),
        row1_frames=(
            "Frame 1: tiny blazing icy-white frost-star nucleation pinpoint at center on pure #000000; "
            "Frame 2: razor-sharp crystalline pale-cyan frost needles shooting outward from the bright core in a small 6-ray star; "
            "Frame 3: rapid freezing crystallization growing a crisp faceted ice-blue and pure-white frost lotus bud at center; "
            "Frame 4: luminous crystalline cyan-white frost lotus freezing solid with brilliant incandescent spiderweb fracture cracks etching across its ice petals."
        ),
        row2_frames=(
            "Frame 5: blinding pure-white glacial impact flash splitting the crystalline ice lotus along sharp glowing cyan fracture seams; "
            "Frame 6: violent ice detonation blowing the frost lotus apart into flying sharp faceted diamond-cyan ice shards and a crisp thin shock-ring; "
            "Frame 7: explosive radial burst of dozens of razor-sharp tumbling crystalline cyan-white ice splinters, jagged frost slivers, and sparkling diamond dust strictly inside inner 62%; "
            "Frame 8: PEAK CLIMAX — dramatic full glacial shatter spray of tumbling translucent ice-blue crystal shards, blazing white-cyan fracture streaks, and glittering frost mist on pure #000000."
        ),
        row3_frames=(
            "Frame 9: tumbling faceted ice-cyan shards separating outward and fracturing into smaller glittering crystal splinters; "
            "Frame 10: dispersing crisp pale-cyan ice slivers trailing delicate frosty white vapor curls and bright diamond glints; "
            "Frame 11: thinning circular cloud of tiny shimmering ice-crystal flecks and wispy silver-blue frost vapor; "
            "Frame 12: delicate fading diamond frost dust and sparse icy-white pinpoints."
        ),
        row4_frames=(
            "Frame 13: dimming sparse icy-cyan and silver-white frost glints on #000000; "
            "Frame 14: tiny fading pale-blue ice sparkles on #000000; "
            "Frame 15: two or three barely visible icy-white pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading ice specks."
        ),
        palette_notes=(
            "Blinding pure-white fracture flashes, razor-crisp glacial cyan, translucent diamond "
            "ice-blue faceted shards, and sparkling silver-white frost dust on pure #000000."
        ),
    ),
    WaveAVfxSpec(
        stem="imp_thunder_cloud",
        collection="flipbook",
        label="9. Impact: Heavenly Thunder Cloud Vortex (Loi Van No)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Dark-Violet Storm-Cloud Vortex Flashing with Jagged Silver-Blue Heavenly Lightning "
            "Arcs: a compact swirling storm-qi vortex gathers violet-indigo thunder wisps, erupts "
            "with razor-sharp branching silver-blue and electric white-violet lightning bolts "
            "contained cleanly inside a compact circular storm-ring (inner 62% — ZERO edge chop "
            "and ZERO blown-out featureless white blob!)."
        ),
        row1_frames=(
            "Frame 1: pinpoint electric silver-blue plasma spark crackling dead-center on pure #000000; "
            "Frame 2: small swirling dark-violet storm-mist curl igniting with two crisp tiny jagged silver-blue static arcs; "
            "Frame 3: compact spiraling indigo-violet thunder-vortex tightening with crackling electric cyan-silver lightning filaments lacing inside it; "
            "Frame 4: surging coiled violet storm-cloud ring flashing sharply as razor-crisp branching silver-blue lightning forks snap outward from center."
        ),
        row2_frames=(
            "Frame 5: explosive heavenly thunder discharge — compact swirling dark-violet cloud vortex lit from within by fierce jagged silver-blue and white-violet lightning arcs inside inner 58%; "
            "Frame 6: dynamic circular storm-vortex erupting with crisp forked electric silver-blue heavenly lightning bolts, purple plasma arcs, and sharp electric sparks; "
            "Frame 7: crackling concentric violet-and-silver thunder shockwave ring laced with high-contrast jagged branching lightning forks (crisp dark gaps between arcs, NOT a white blob!); "
            "Frame 8: PEAK CLIMAX — ferocious dark-violet storm-vortex & jagged silver-blue heavenly lightning starburst at peak brilliance strictly contained inside inner 62% on pure #000000."
        ),
        row3_frames=(
            "Frame 9: jagged silver-blue lightning bolts snapping into broken crackling electric arcs as swirling violet storm-wisps unwind; "
            "Frame 10: dispersing indigo-violet thunder-cloud curls flickered by thin residual cyan-white electric whips and flying sparks; "
            "Frame 11: thinning curling violet storm-mist tendrils and snapping pale-blue static sparks; "
            "Frame 12: sparse fading lavender-blue electric pinpoints and faint violet cloud wisps."
        ),
        row4_frames=(
            "Frame 13: dimming sparse electric silver-blue and pale-violet static sparks on #000000; "
            "Frame 14: tiny fading pale-indigo spark specks on #000000; "
            "Frame 15: two or three faint dying electric-blue pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading static specks."
        ),
        palette_notes=(
            "Razor-crisp incandescent silver-blue & pure-white lightning cores, electric royal-violet "
            "and deep storm-indigo swirling cloud-vortex wisps, crisp high-contrast sparks on pure "
            "#000000. Keep lightning bolts strictly curled inside the inner 62% void."
        ),
    ),
    WaveAVfxSpec(
        stem="imp_void_eclipse",
        collection="flipbook",
        label="10. Impact: Void Eclipse Implosion-Burst (Hu Khong Nhat Thuc)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Dark-Indigo Spatial Eclipse Ring Collapsing Inward & Bursting with Violet-Silver "
            "Void Rift Energy: a pitch-black singularity sphere ringed by a thin silver-violet "
            "corona pulls inward sharply (F1-F4), implodes and tears open in a dramatic violet-"
            "silver spatial rift burst with curving gravitational ribbons (F5-F10), and collapses "
            "to #000000 (F11-F16). DYNAMIC IMPLOSION-TO-BURST MOTION — NEVER a static ring!"
        ),
        row1_frames=(
            "Frame 1: faint pinpoint deep-indigo spatial distortion spark with two tiny curving silver-violet gravitational wisps on #000000; "
            "Frame 2: small dark pitch-black eclipse orb outlined by a razor-thin glowing amethyst-silver corona pulling subtle indigo ribbons inward; "
            "Frame 3: tightening dark-indigo spatial eclipse ring pinching fiercely inward with crisp violet-white gravitational distortion arcs spiraling toward the black center; "
            "Frame 4: critical singularity compression — dense pitch-black void core ringed by an intensely blazing silver-violet corona rim cracking with spatial rifts."
        ),
        row2_frames=(
            "Frame 5: violent eclipse rupture — blazing silver-white and electric-violet spatial rift fractures tearing outward from the dark eclipsed center inside inner 58%; "
            "Frame 6: dramatic void-eclipse detonation — dark-indigo eclipse halo exploding with sweeping curved amethyst-and-silver dimensional rift ribbons and jagged void shards; "
            "Frame 7: fierce swirling spatial-eclipse vortex expanding with blinding silver-lavender corona crescents, deep-indigo void trails, and glittering dimensional splinters; "
            "Frame 8: PEAK CLIMAX — cataclysmic dark-indigo & violet-silver void-eclipse burst with curving gravitational rift ribbons, sharp silver-white spatial fractures, and eclipsed shadow-ring core strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: void-eclipse corona breaking into sweeping counter-spiraling amethyst-silver crescent arcs and scattering dimensional shards; "
            "Frame 10: twisting deep-indigo void ribbons collapsing and fraying into glittering pale-violet and silver rift sparks; "
            "Frame 11: thinning spiral of delicate lavender-silver spatial wisps and dimming indigo embers; "
            "Frame 12: sparse floating silver-violet void motes spiraling softly into darkness."
        ),
        row4_frames=(
            "Frame 13: dimming sparse pale-violet and silver spatial specks on #000000; "
            "Frame 14: tiny fading indigo-silver pinpoints on #000000; "
            "Frame 15: two or three barely visible dying lavender pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading silver specks."
        ),
        palette_notes=(
            "Pitch-black eclipsed singularity center, blinding silver-white spatial fracture arcs, "
            "rich luminous amethyst-violet and deep cosmic indigo gravitational ribbons on pure #000000."
        ),
    ),
    # =======================================================================
    # 11-18. Broken --no-qc OpenAI T3 Flipbooks (8 assets, 1024x1024 4x4)
    # Text-only medium — ZERO icon card input, ZERO rounded-square frames!
    # =======================================================================
    WaveAVfxSpec(
        stem="t3_stone-warden-call",
        collection="flipbook",
        label="11. T3: Stone Warden Call (Thach Ve Trieu Hoan)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Colossal Earth-Gold Stone-Guardian Monolith & Tectonic Seal Slam Rising and "
            "Shattering: an ancient translucent amber-gold tectonic earth-seal erupts from center, "
            "summoning a glowing carved stone-warden monolith pillar silhouette that slams downward "
            "in a seismic golden shockwave and shatters into levitating glowing granite rune-shards "
            "and amber dust plumes floating freely on pure #000000 (ZERO square card or icon box!)."
        ),
        row1_frames=(
            "Frame 1: small glowing amber-gold geometric earth-crack spark centered on pure #000000; "
            "Frame 2: crisp glowing terracotta-and-gold octagonal tectonic seal-ring igniting horizontally in perspective with tiny rising golden earth sparks; "
            "Frame 3: luminous translucent earth-gold stone-warden monolith crest rising forcefully from the cracked amber earth-sigil ring with glowing bronze-jade vein cracks; "
            "Frame 4: towering compact glowing golden-granite guardian stele silhouette blazing with antique-gold tectonic energy veins right before impact slam."
        ),
        row2_frames=(
            "Frame 5: thunderous tectonic seal slam — glowing stone-warden monolith crashing onto the amber earth-ring, detonating a razor-bright white-gold horizontal shockwave inside inner 58%; "
            "Frame 6: seismic eruption blasting heavy glowing amber-gold granite chunks, radiant tectonic fracture rings, and fiery ochre dust plumes radially outward; "
            "Frame 7: colossal earth-gold impact crest with luminous shattered monolith shards, concentric golden seismic rings, and soaring terracotta-gold mineral sparks; "
            "Frame 8: PEAK CLIMAX — monumental earth-gold stone-warden tectonic shatter at peak brilliance with levitating glowing carved granite splinters, blazing amber shock-arcs, and golden dust spray strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: shattered glowing stone-warden shards tumbling outward as heavy golden seismic shock-rings break into sweeping amber-ochre brush arcs; "
            "Frame 10: dispersing luminous terracotta-gold rock splinters, curling golden earth-mist wisps, and bright kinetic embers; "
            "Frame 11: airy ring of shrinking glowing bronze-gold mineral fragments and warm floating dust sparks; "
            "Frame 12: sparse fading antique-gold earth embers and delicate warm ochre wisps."
        ),
        row4_frames=(
            "Frame 13: dimming sparse warm-amber and antique-gold sparks drifting on #000000; "
            "Frame 14: tiny fading golden-ochre mineral specks on #000000; "
            "Frame 15: two or three barely visible warm-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading amber specks."
        ),
        palette_notes=(
            "Incandescent white-gold tectonic flash, rich burnished earth-gold, warm amber-ochre, "
            "terracotta mineral glow, and subtle pale-jade accent veins on pure #000000. Purely "
            "abstract geometric stone carvings — ZERO readable text/hanzi, ZERO square card frame!"
        ),
    ),
    WaveAVfxSpec(
        stem="t3_earth-mountain-presses-sky",
        collection="flipbook",
        label="12. T3: Earth Mountain Presses Sky (Thai Son Ap Dinh)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Monumental Ethereal Amber-Ochre Mountain-Peak Silhouette Descending in a Crushing "
            "Gravity Shockwave: a luminous spectral Song-Ming ink-wash mountain peak manifests "
            "high inside the cell interior, plummets downward in a crushing golden gravity stamp, "
            "and bursts into shattering granite-gold shockwave rings and rising amber dust plumes "
            "floating cleanly in pure #000000 (ZERO square card, ZERO lava box!)."
        ),
        row1_frames=(
            "Frame 1: small shimmering pale-gold gravity-pressure halo pulsing at upper-center on pure #000000; "
            "Frame 2: ethereal translucent golden-ochre Song-Ming mountain-peak silhouette sketching itself in luminous ink-light strokes inside upper-interior; "
            "Frame 3: monumental glowing amber-gold spectral mountain crest intensifying and pressing downward with crisp concentric gravity-compression rings beneath it; "
            "Frame 4: blazing golden-ochre phantom mountain peak plummeting sharply downward, trailing incandescent amber pressure streaks toward a glowing impact seal below."
        ),
        row2_frames=(
            "Frame 5: crushing mountain-stamp impact — luminous amber mountain silhouette slamming dead-center into a blinding white-gold horizontal gravity shockwave ring inside inner 58%; "
            "Frame 6: colossal tectonic gravity burst erupting outward in heavy layered golden-ochre shock-rings, fractured glowing stone shards, and roaring amber-gold dust arcs; "
            "Frame 7: shattering spectral mountain peak breaking apart into sweeping luminous ochre-gold ink-wash ridges, spinning granite splinters, and radiant seismic rings; "
            "Frame 8: PEAK CLIMAX — earth-shaking golden-ochre gravity shockwave detonation with blazing white-gold impact horizon, flying luminous granite shards, and swirling golden dust plumes strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: heavy golden gravity rings expanding and splitting into sweeping amber calligraphic wind-arcs and tumbling glowing rock fragments; "
            "Frame 10: rising ethereal golden-ochre dust plumes and shrinking glowing bronze-amber stone splinters; "
            "Frame 11: thinning veil of warm luminous amber mineral mist and drifting golden sparks; "
            "Frame 12: sparse floating antique-gold grit embers fading softly."
        ),
        row4_frames=(
            "Frame 13: dimming sparse golden-ochre and warm-amber sparks on #000000; "
            "Frame 14: tiny fading pale-amber dust specks on #000000; "
            "Frame 15: two or three barely visible dying gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading amber specks."
        ),
        palette_notes=(
            "Blinding white-gold impact core, luminous Song-Ming amber-ochre & burnished bronze-gold "
            "spectral mountain brushwork, glowing granite shards on pure #000000. STRICTLY floating "
            "mountain VFX in open void — ZERO rounded-square card or frame!"
        ),
    ),
    WaveAVfxSpec(
        stem="t3_weigh-the-heart",
        collection="flipbook",
        label="13. T3: Weigh the Heart (Xung Tam Phan Quyet)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Sacred Celestial Golden Scales & Radiant Judgment-Beam Mandala Weighing the Soul: "
            "luminous silver-white and pale-gold celestial Daoist balance scales materialize in "
            "pure pitch-black void, tip decisively with a blinding judgment-beam mandala burst "
            "and concentric golden judgment rings, then dissolve cleanly into celestial sparks "
            "(ZERO frosted grey square card or panel!)."
        ),
        row1_frames=(
            "Frame 1: tiny blazing silver-gold celestial star spark dead-center on pure #000000; "
            "Frame 2: crisp vertical white-gold judgment-axis beam lighting up at center (compact, well inside margins) as a delicate horizontal balance crossbar begins to extend; "
            "Frame 3: graceful luminous golden-and-silver celestial Daoist balance scales manifesting cleanly with twin glowing suspended light pans floating in pure black void; "
            "Frame 4: radiant golden judgment scales glowing brightly as an intricate concentric celestial mandala halo ignites behind the balance fulcrum and the beam begins to tip."
        ),
        row2_frames=(
            "Frame 5: decisive tipping of the golden scales — blinding pure-white and champagne-gold judgment flash erupting from the tilted balance fulcrum inside inner 58%; "
            "Frame 6: sacred celestial judgment-beam mandala blazing outward in sharp symmetrical golden light-spokes, crisp geometric judgment rings, and radiant silver-gold rays; "
            "Frame 7: soaring incandescent white-gold judgment shockwave ring expanding cleanly around the dissolving golden scales with crisp flying celestial sparks and fine rune-like geometric glints; "
            "Frame 8: PEAK CLIMAX — sublime sacred celestial golden scales & radiant judgment-beam mandala detonation at peak brilliance with crisp concentric gold-silver light rings and starburst sparks strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: sacred golden mandala rings separating into sweeping luminous champagne-gold crescent arcs and glittering silver-white judgment motes; "
            "Frame 10: dissolving celestial scale filaments unfurling into graceful golden-silver light ribbons and drifting sparkles; "
            "Frame 11: airy fading halo of delicate pale-gold celestial sparks and whisper-thin silver rays; "
            "Frame 12: sparse shimmering ivory-gold motes floating softly within center."
        ),
        row4_frames=(
            "Frame 13: dimming sparse champagne-gold and silver-white sparkles on #000000; "
            "Frame 14: tiny fading pale-gold starlight specks on #000000; "
            "Frame 15: two or three barely visible ivory-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading gold specks."
        ),
        palette_notes=(
            "Pure incandescent white-gold fulcrum flash, sacred sovereign champagne-gold and moonlit "
            "silver-white celestial scales & geometric judgment mandala on pure #000000. Purely "
            "abstract sacred geometry ONLY — ZERO readable text/hanzi, ZERO grey card box!"
        ),
    ),
    WaveAVfxSpec(
        stem="t3_last-light-on-the-field",
        collection="flipbook",
        label="14. T3: Last Light on the Field (Tan Duong Kiem Quang)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Blinding Champagne-Gold Sunset Sword-Light Horizon Slash Erupting in Radiant Solar "
            "Arcs: a condensed glowing twilight sun-spark ignites at center, unleashes a razor-"
            "sharp sweeping champagne-gold & warm sunset-amber sword-light horizon slash erupting "
            "into graceful curved solar arcs and floating sunset embers strictly inside the inner "
            "60% of every cell (ZERO solid gold square block, ZERO top-edge beam chop!)."
        ),
        row1_frames=(
            "Frame 1: tiny blazing warm champagne-gold twilight sun-spark pinpoint at center on pure #000000; "
            "Frame 2: small radiant golden-amber sunset halo pulsing sharply as a razor-thin incandescent white-gold sword-light gleam streaks horizontally across center; "
            "Frame 3: blinding champagne-gold sword-light slash whipping across the inner horizon in a crisp tapered crescent arc with bright solar ignition sparks; "
            "Frame 4: wide sweeping twilight gold-and-amber sword-light horizon cleave flaring intensely with a glowing miniature eclipsed solar corona behind it."
        ),
        row2_frames=(
            "Frame 5: explosive solar-sword eruption — blinding white-gold horizon slash bursting into twin sweeping champagne-gold solar crescent arcs strictly inside inner 58%; "
            "Frame 6: magnificent radiant sunset sword-light climax with sharp curved golden-amber solar flares, dynamic calligraphic light-slashes, and dense showers of gleaming sunset embers; "
            "Frame 7: sweeping concentric champagne-gold and warm-vermilion twilight shockwave arcs expanding cleanly around a crisp incandescent horizontal sword-gleam; "
            "Frame 8: PEAK CLIMAX — breathtaking blinding champagne-gold sunset sword-light horizon slash at peak radiance with graceful curved solar arcs, glowing amber rays, and sparkling sunset motes strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: radiant solar sword-arcs breaking cleanly into sweeping tapered champagne-gold light ribbons and showering warm amber sunset embers; "
            "Frame 10: thinning glowing golden-amber horizon gleam dissolving into curling twilight gold brushstrokes and bright drifting sparks; "
            "Frame 11: graceful airy trail of warm sunset-gold embers and fading champagne-ivory light threads; "
            "Frame 12: sparse shimmering warm-gold sunset dust motes drifting peacefully."
        ),
        row4_frames=(
            "Frame 13: dimming sparse champagne-gold and warm-amber sunset embers on #000000; "
            "Frame 14: tiny fading pale-gold twilight specks on #000000; "
            "Frame 15: two or three barely visible dying warm-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading gold specks."
        ),
        palette_notes=(
            "Blinding pure-white & champagne-gold sword-light core, rich radiant sunset-amber and "
            "antique-gold solar arcs, warm copper-gold embers on 100% pure #000000. STRICTLY compact "
            "tapered slash arcs inside inner 60% — ZERO solid gold square block, ZERO edge clipping!"
        ),
    ),
    WaveAVfxSpec(
        stem="t3_nine-shao-first-movement",
        collection="flipbook",
        label="15. T3: Nine Shao First Movement (Cuu Thieu De Nhat Chuong)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Imperial Golden-Jade Ceremonial Music Rings & Flying Phoenix-Chord Soundwaves "
            "Blooming Cleanly: starts from a tiny golden harmonic pinpoint (F1 nearly dark!), "
            "blooms into regal concentric golden-jade ceremonial court-music rings and soaring "
            "calligraphic phoenix-plume soundwave ribbons before dissolving into sparkling golden-"
            "jade musical motes (ZERO fiery square box!)."
        ),
        row1_frames=(
            "Frame 1: tiny pinpoint luminous white-gold ceremonial chime spark dead-center on pure #000000 (98% empty black); "
            "Frame 2: small crisp glowing golden-jade harmonic soundwave ring rippling cleanly outward from the spark with two tiny curving golden chord filaments; "
            "Frame 3: graceful luminous golden-jade ceremonial music rings expanding symmetrically as slender glowing phoenix-plume soundwave arcs begin to unfurl; "
            "Frame 4: regal imperial golden-and-jade acoustic halo blooming cleanly with sweeping calligraphic phoenix-chord soundwave ribbons curling harmoniously around center."
        ),
        row2_frames=(
            "Frame 5: soaring imperial music bloom — concentric luminous antique-gold and emerald-jade ceremonial soundwave rings radiating with graceful curved phoenix-feather light chords inside inner 58%; "
            "Frame 6: magnificent golden-jade ceremonial resonance with interlocking harmonic wave rings, sweeping luminous phoenix-wing acoustic arcs, and glittering golden-jade note sparks; "
            "Frame 7: radiant imperial Nine Shao sonic crescendo — layered translucent jade-and-gold ceremonial sound rings spinning with bright calligraphic phoenix-chord trails and shimmering sparks; "
            "Frame 8: PEAK CLIMAX — resplendent imperial golden-jade ceremonial music rings & flying phoenix-chord soundwaves at peak luminous bloom strictly inside inner 62% on pure #000000."
        ),
        row3_frames=(
            "Frame 9: outer golden-jade ceremonial rings dissolving cleanly into graceful flying phoenix-chord light ribbons and sparkling golden-jade musical motes; "
            "Frame 10: flowing luminous celadon-jade and champagne-gold harmonic trails spiraling outward gracefully; "
            "Frame 11: airy fading wreath of delicate golden-jade chime sparkles and whisper-thin acoustic curves; "
            "Frame 12: sparse shimmering pale-gold and jade musical dust motes lifting softly."
        ),
        row4_frames=(
            "Frame 13: dimming sparse antique-gold and pale-jade sparkles on #000000; "
            "Frame 14: tiny fading champagne-gold harmonic specks on #000000; "
            "Frame 15: two or three barely visible pale-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading gold specks."
        ),
        palette_notes=(
            "Regal incandescent white-gold core, imperial antique-gold and luminous translucent "
            "emerald-jade ceremonial soundwave rings and phoenix-chord brushstrokes on pure #000000. "
            "STRICTLY NO orange-red square box, ZERO readable text/hanzi!"
        ),
    ),
    WaveAVfxSpec(
        stem="t3_stilled-instant",
        collection="flipbook",
        label="16. T3: Stilled Instant (Ngung Thoi Khac)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Razor-Crisp Silver-Cyan Time-Freeze Concentric Clock-Seal Ripples Halting Mid-Air "
            "Then Snapping Free: a pinpoint crystalline silver-cyan temporal spark expands into "
            "razor-sharp concentric geometric clockwork/astrolabe time-seal rings that freeze "
            "crisp and taut at mid-air (F5-F8), then snap sharply free into shattering silver-cyan "
            "temporal glass-shards and time-sand motes (F9-F16) strictly inside inner 60%."
        ),
        row1_frames=(
            "Frame 1: pinpoint blinding pure-white & ice-cyan temporal spark dead-center on pure #000000; "
            "Frame 2: small razor-crisp silver-cyan circular clock-seal ring snapping open with fine geometric tick-spokes (strictly abstract geometric ticks ONLY, ZERO numerals/text); "
            "Frame 3: twin concentric luminous silver-white and pale-cyan time-freeze astrolabe rings expanding smoothly with delicate frozen temporal ripple filaments; "
            "Frame 4: crisp interlocking geometric silver-cyan clock-seal ripples & crystalline temporal needles locking smoothly into crisp alignment inside inner 55%."
        ),
        row2_frames=(
            "Frame 5: TIME-FREEZE LOCK — razor-sharp glowing silver-white and electric ice-cyan concentric clock-seal rings halting crisply with fine geometric meridian ticks and suspended frost-silver motes inside inner 58%; "
            "Frame 6: heightened temporal stasis tension — blinding white-cyan time-seal rings glowing incandescent along razor-thin geometric fracture lines with sparkling suspended silver time-sand; "
            "Frame 7: critical temporal snap — hairline blinding white-cyan cracks racing across the frozen concentric clock-seal rings as time begins to break free; "
            "Frame 8: PEAK CLIMAX — razor-crisp silver-cyan time-freeze clock-seal snapping violently free in a dazzling pure-white & cyan temporal fracture starburst with flying crystalline ring-arcs strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: shattered silver-cyan clock-seal rings bursting outward into crisp rotating geometric crystal-arc shards and glittering silver time-sand; "
            "Frame 10: dispersing razor-thin icy-cyan temporal splinters and streaming pale-silver time-dust trails; "
            "Frame 11: thinning circular ring of delicate shimmering silver-cyan glass flecks and subtle light motes; "
            "Frame 12: sparse glittering silver-white and pale-cyan time-sand pinpoints fading softly."
        ),
        row4_frames=(
            "Frame 13: dimming sparse silver-white and ice-cyan temporal sparks on #000000; "
            "Frame 14: tiny fading pale-cyan time-sand specks on #000000; "
            "Frame 15: two or three barely visible silver-white pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading silver specks."
        ),
        palette_notes=(
            "Razor-crisp incandescent pure-white, luminous glacial silver-cyan, and cool moonlit "
            "steel-blue geometric clock-seal filigree on pure #000000. Purely abstract geometric "
            "ticks/rings ONLY — ZERO Roman or Arabic numerals, ZERO letters, ZERO 4-sided edge clip!"
        ),
    ),
    WaveAVfxSpec(
        stem="t3_frozen-marrow-pact",
        collection="flipbook",
        label="17. T3: Frozen Marrow Pact (Bang Tuy Giao Uoc)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Coherent Pure Ice-Blue/White Bone-Chilling Frost-Sigil Surge Crystallizing & "
            "Exploding in Frost Needles: ONE unified continuous glacial frost-pact progression — "
            "a geometric hexagonal ice-blue frost-sigil crystallizes smoothly from center (F1-F5), "
            "surges with razor-sharp glacial frost needles and bone-chilling white-cyan ice spikes "
            "(F6-F10), and dissipates cleanly in glittering ice-crystal vapor (F11-F16). "
            "STRICTLY COHERENT PURE ICE-BLUE & PURE-WHITE PALETTE — ZERO red, ZERO orange, ZERO scroll!"
        ),
        row1_frames=(
            "Frame 1: tiny pinpoint incandescent icy-white frost spark centered on pure #000000; "
            "Frame 2: delicate miniature glowing ice-blue hexagonal frost-pact sigil ring crystallizing cleanly at center (pure abstract geometric frost-knot ONLY, ZERO text); "
            "Frame 3: expanding luminous pale-cyan and pure-white geometric frost-sigil seal growing crisp crystalline ice-needle spikes around its perimeter; "
            "Frame 4: intense bone-chilling glacial-blue & pure-white frost-sigil blazing brightly as jagged translucent ice-marrow crystal spines lock tightly across the sigil."
        ),
        row2_frames=(
            "Frame 5: surging crystalline frost-pact ring overcharging with blinding pure-white core flash and razor-sharp radial ice-blue frost needles bristling outward inside inner 58%; "
            "Frame 6: violent glacial rupture — the crystalline ice-blue frost-sigil detonating outward into dense radial bursts of needle-sharp white-cyan ice spikes and faceted frost shards; "
            "Frame 7: ferocious bone-chilling frost-needle explosion blasting dozens of razor-sharp translucent ice-blue spears, crystalline snow-lotus splinters, and freezing white vapor arcs outward; "
            "Frame 8: PEAK CLIMAX — monumental pure ice-blue and blinding crystalline-white frost-marrow sigil explosion radiating razor-sharp frost needles, shattering crystal shards, and glittering icy shock-rings strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: flying razor-sharp ice-blue frost needles and shattered crystalline sigil segments scattering outward with swirling pale-cyan freezing mist; "
            "Frame 10: dispersing crisp glacial-white ice splinters, delicate curling silver-blue frost vapor, and bright diamond ice glints; "
            "Frame 11: thinning airy halo of tiny glittering icy-cyan frost crystals and whisper-thin freezing mist; "
            "Frame 12: sparse shimmering pale ice-blue snow-crystal pinpoints drifting softly."
        ),
        row4_frames=(
            "Frame 13: dimming sparse icy-white and pale-cyan frost glints on #000000; "
            "Frame 14: tiny fading glacial-blue ice specks on #000000; "
            "Frame 15: two or three barely visible icy-white pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading frost specks."
        ),
        palette_notes=(
            "STRICT COHERENT GLACIAL PALETTE ACROSS ALL 16 FRAMES: blinding crystalline pure-white, "
            "bone-chilling pale glacier-cyan, deep frost-sapphire accents, and diamond ice-blue "
            "needles on pure #000000. ABSOLUTELY ZERO red, ZERO crimson, ZERO orange, ZERO scroll "
            "icons, ZERO color/subject jumps between frames!"
        ),
    ),
    WaveAVfxSpec(
        stem="t3_nine-shao-next-movement",
        collection="flipbook",
        label="18. T3: Nine Shao Next Movement (Cuu Thieu Chuong Ke)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Crescendoing Harmonic Bronze-Bell & Flowing Silk-Chord Concentric Sonic Tempest: "
            "a luminous ceremonial antique bronze-gold harmonic bell-wave rings out from center, "
            "spiraling into flowing golden-amber & cinnabar-gold silk-chord sonic ribbons and "
            "concentric tempest shockwave rings kept strictly compact inside the inner 60% of "
            "every cell (ZERO top/bottom guillotine chop!)."
        ),
        row1_frames=(
            "Frame 1: tiny glowing warm antique-gold harmonic bell-chime spark dead-center on pure #000000; "
            "Frame 2: small crisp luminous bronze-gold concentric bell-resonance ring vibrating cleanly with a slender curving golden silk-chord ribbon; "
            "Frame 3: accelerating glowing bronze-gold harmonic bell-rings joined by twin flowing golden-amber silk-chord soundwave ribbons spiraling gracefully inside inner 50%; "
            "Frame 4: crescendoing radiant golden-bronze acoustic vortex with crisp layered bell-wave ripples and sweeping luminous silk-chord calligraphy arcs."
        ),
        row2_frames=(
            "Frame 5: soaring harmonic tempest — concentric glowing antique bronze-gold bell shockwave rings surging with swirling luminous gold-and-amber silk-chord ribbons inside inner 58%; "
            "Frame 6: dynamic whirling sonic tempest of interlocking radiant golden bell-waves, sweeping silk-ribbon energy crescents, and sparkling bronze-gold harmonic notes; "
            "Frame 7: blazing crescendoing Nine Shao acoustic storm — crisp multi-layered white-gold and burnished-bronze sonic rings whipping flowing silk-chord trails and dense golden sparks; "
            "Frame 8: PEAK CLIMAX — magnificent crescendoing harmonic bronze-bell & flowing silk-chord concentric sonic tempest at peak brilliance with crisp swirling golden-amber wave arcs strictly inside inner 62% on pure #000000."
        ),
        row3_frames=(
            "Frame 9: swirling golden silk-chord ribbons unwinding outward as concentric bronze-gold bell-waves break into sweeping calligraphic sonic crescents; "
            "Frame 10: flowing luminous champagne-gold and warm bronze acoustic silk-trails dissolving into showers of shimmering harmonic embers; "
            "Frame 11: airy spiraling halo of delicate warm-gold silk-wisps and twinkling bronze-gold chime sparks; "
            "Frame 12: sparse shimmering pale-gold and antique-bronze sound-motes drifting smoothly."
        ),
        row4_frames=(
            "Frame 13: dimming sparse warm bronze-gold and champagne-ivory sparks on #000000; "
            "Frame 14: tiny fading antique-gold harmonic specks on #000000; "
            "Frame 15: two or three barely visible dying warm-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading gold specks."
        ),
        palette_notes=(
            "Incandescent white-gold acoustic core, rich antique bronze-gold ceremonial bell-waves, "
            "flowing warm amber-gold and subtle cinnabar-gold silk-chord ribbons on pure #000000. "
            "STRICTLY centered circular spiral inside inner 60% — ZERO top/bottom ribbon guillotining!"
        ),
    ),
)


# ---------------------------------------------------------------------------
# OpenAI Auth, RPM Pacing, Retry/Backoff (Text-Only /v1/images/generations)
# ---------------------------------------------------------------------------


def read_openai_api_key() -> str:
    """Read OPENAI_API_KEY from Windows HKCU\\Environment via winreg (fallback to process env)."""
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
            + random.uniform(0.15, 0.50)
        )
    if wait_sec > 0.0:
        time.sleep(wait_sec)


def build_prompt(spec: WaveAVfxSpec) -> str:
    """Assemble the complete text-only OpenAI generation prompt for one Wave A asset."""
    if spec.collection == "ward":
        return f"{WARD_STYLE_HEADER}\n\nWARD MOTIF:\n{spec.motif_prompt}"
    if spec.collection == "prop":
        return f"{PROP_GREEN_STYLE_HEADER}\n\nPROP SUBJECT:\n{spec.motif_prompt}"
    if spec.collection == "domain":
        return f"{DOMAIN_STYLE_HEADER}\n\nDOMAIN MOTIF:\n{spec.motif_prompt}"
    return (
        f"{FLIPBOOK_STYLE_HEADER}\n\n"
        f"EFFECT SUBJECT: {spec.motif_prompt}\n\n"
        f"FRAME-BY-FRAME 4x4 PROGRESSION (left-to-right, top-to-bottom):\n"
        f"Row 1 (Frames 1-4): {spec.row1_frames}\n"
        f"Row 2 (Frames 5-8): {spec.row2_frames}\n"
        f"Row 3 (Frames 9-12): {spec.row3_frames}\n"
        f"Row 4 (Frames 13-16): {spec.row4_frames}\n\n"
        f"PALETTE & BRUSHWORK: {spec.palette_notes}"
    )


def _call_openai_generations_once(
    api_key: str,
    model_name: str,
    prompt: str,
    quality: str,
    size: str,
) -> bytes:
    """Invoke OpenAI text-only POST /v1/images/generations using stdlib urllib.request."""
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
    spec: WaveAVfxSpec,
    api_key: str,
    model_name: str,
    quality: str,
    max_api_attempts: int = 8,
) -> tuple[bytes, str, str]:
    """Call OpenAI text-only images/generations with transient backoff and safe fallbacks."""
    prompt = build_prompt(spec)
    active_model = model_name
    active_size = spec.api_size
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
                    f"[{spec.stem}] Size '{active_size}' rejected; falling back to '{OPENAI_SQUARE_SIZE}'...",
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
                    f"[{spec.stem}] Model '{active_model}' returned HTTP {status_code}; "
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
                    f"[{spec.stem}] OpenAI transient HTTP {status_code} "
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
                    f"[{spec.stem}] OpenAI transient error "
                    f"(attempt {attempt + 1}/{max_api_attempts}); backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break

    raise RuntimeError(f"OpenAI image generation failed for {spec.stem}: {last_err}")


# ---------------------------------------------------------------------------
# Deterministic Post-Processing & Deep QC Verification
# ---------------------------------------------------------------------------


def _rgb_to_luma(arr: np.ndarray) -> np.ndarray:
    return 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]


def _clean_black_pedestal(arr: np.ndarray, floor: float = PEDESTAL_FLOOR) -> np.ndarray:
    scale = 255.0 / max(1.0, 255.0 - floor)
    return np.clip((arr - floor) * scale, 0.0, 255.0)


def _find_luminous_bbox(
    luma: np.ndarray,
    threshold: float = LUMA_CROP_THRESHOLD,
) -> tuple[int, int, int, int]:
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


def _build_edge_feather_mask(
    height: int,
    width: int,
    frac: float,
    zero_margin: float,
) -> np.ndarray:
    fx = max(zero_margin + 2.0, width * frac)
    fy = max(zero_margin + 2.0, height * frac)

    xs = np.arange(width, dtype=np.float32)
    ys = np.arange(height, dtype=np.float32)
    dx = np.minimum(xs, (width - 1) - xs)
    dy = np.minimum(ys, (height - 1) - ys)

    tx = np.clip((dx - zero_margin) / max(1.0, fx - zero_margin), 0.0, 1.0)
    ty = np.clip((dy - zero_margin) / max(1.0, fy - zero_margin), 0.0, 1.0)
    sx = tx * tx * (3.0 - 2.0 * tx)
    sy = ty * ty * (3.0 - 2.0 * ty)
    sx[dx < zero_margin] = 0.0
    sy[dy < zero_margin] = 0.0
    return (sy[:, None] * sx[None, :]).astype(np.float32)


def _measure_outer_border_rgb(arr_u8: np.ndarray) -> int:
    return int(
        max(
            arr_u8[0, :, :3].max(),
            arr_u8[-1, :, :3].max(),
            arr_u8[:, 0, :3].max(),
            arr_u8[:, -1, :3].max(),
        )
    )


def _measure_outer_border_alpha(arr_u8: np.ndarray) -> int:
    if arr_u8.ndim < 3 or arr_u8.shape[2] < 4:
        return 255
    return int(
        max(
            arr_u8[0, :, 3].max(),
            arr_u8[-1, :, 3].max(),
            arr_u8[:, 0, 3].max(),
            arr_u8[:, -1, 3].max(),
        )
    )


def _measure_flipbook_cell_border_rgb(arr_u8: np.ndarray) -> int:
    h, w, _ = arr_u8.shape
    ch = h // GRID_ROWS
    cw = w // GRID_COLS
    worst = 0
    for r in range(GRID_ROWS):
        y0, y1 = r * ch, (r + 1) * ch
        for c in range(GRID_COLS):
            x0, x1 = c * cw, (c + 1) * cw
            val = _measure_outer_border_rgb(arr_u8[y0:y1, x0:x1, :])
            if val > worst:
                worst = val
    return worst


def _measure_arc_x_center_pct(arr_f32: np.ndarray) -> float:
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


# --- Ward Post-Processor (512x682 RGB q=94) ---


def postprocess_ward(
    raw_img: Image.Image,
    flip_horizontal: bool = False,
) -> tuple[Image.Image, dict[str, Any]]:
    """Frame luminous ward barrier into 512x682 RGB on pure #000000 preserving aspect ratio."""
    src = raw_img.convert("RGB")
    if flip_horizontal:
        src = src.transpose(Image.Transpose.FLIP_LEFT_RIGHT)

    raw_arr = np.asarray(src, dtype=np.float32)
    cleaned_arr = _clean_black_pedestal(raw_arr, PEDESTAL_FLOOR)
    luma = _rgb_to_luma(cleaned_arr)
    x0, y0, x1, y1 = _find_luminous_bbox(luma, LUMA_CROP_THRESHOLD)
    cw = max(1, x1 - x0)
    ch = max(1, y1 - y0)

    max_l = float(luma.max())
    core_thresh = max(48.0, max_l * 0.45)
    core_w = np.where(luma >= core_thresh, luma, 0.0)
    core_sum = float(core_w.sum())
    if core_sum > 0.0:
        xs_src = np.arange(src.width, dtype=np.float32)[None, :]
        src_arc_cx = float((core_w * xs_src).sum() / core_sum)
    else:
        src_arc_cx = 0.5 * (x0 + x1)

    max_tw = int(round(WARD_WIDTH * 0.78))
    max_th = int(round(WARD_HEIGHT * 0.82))
    scale = min(max_tw / cw, max_th / ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))

    target_arc_x = WARD_WIDTH * WARD_TARGET_ARC_CX_FRAC
    paste_x = int(round(target_arc_x - (src_arc_cx - x0) * scale))
    min_left = int(round(WARD_WIDTH * 0.08))
    max_right = int(round(WARD_WIDTH * 0.91))
    if paste_x + nw > max_right:
        paste_x = max_right - nw
    if paste_x < min_left:
        paste_x = min_left
    paste_y = (WARD_HEIGHT - nh) // 2

    sx0 = int(round(x0 - paste_x / scale))
    sy0 = int(round(y0 - paste_y / scale))
    sx1 = int(round(x0 + (WARD_WIDTH - paste_x) / scale))
    sy1 = int(round(y0 + (WARD_HEIGHT - paste_y) / scale))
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

    canvas = win_canvas.resize((WARD_WIDTH, WARD_HEIGHT), Image.Resampling.LANCZOS)
    out_arr = np.asarray(canvas, dtype=np.float32)
    mask = _build_edge_feather_mask(
        WARD_HEIGHT,
        WARD_WIDTH,
        frac=WARD_FEATHER_FRAC,
        zero_margin=WARD_ZERO_MARGIN_PX,
    )
    out_arr = out_arr * mask[:, :, None]
    out_u8 = np.clip(np.rint(out_arr), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")

    metrics = {
        "src_size": [src.width, src.height],
        "crop_bbox": [x0, y0, x1, y1],
        "arc_cx_pct": _measure_arc_x_center_pct(out_arr),
        "max_outer_border_rgb": _measure_outer_border_rgb(out_u8),
        "max_cell_border_rgb": _measure_outer_border_rgb(out_u8),
        "mean_luma": round(float(_rgb_to_luma(out_arr).mean()), 2),
        "flipped_h": flip_horizontal,
    }
    return final_img, metrics


# --- Micro-Prop RGBA Post-Processor (Chroma-Key Green -> 256x256 RGBA q=92) ---


def _flood_fill_background(candidate: np.ndarray) -> np.ndarray:
    """4-connected BFS flood fill starting strictly from all 4 image edges."""
    h, w = candidate.shape
    visited = np.zeros((h, w), dtype=bool)
    q: collections.deque[tuple[int, int]] = collections.deque()

    for x in range(w):
        if candidate[0, x] and not visited[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if candidate[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if candidate[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if candidate[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        if cy > 0 and candidate[cy - 1, cx] and not visited[cy - 1, cx]:
            visited[cy - 1, cx] = True
            q.append((cy - 1, cx))
        if cy + 1 < h and candidate[cy + 1, cx] and not visited[cy + 1, cx]:
            visited[cy + 1, cx] = True
            q.append((cy + 1, cx))
        if cx > 0 and candidate[cy, cx - 1] and not visited[cy, cx - 1]:
            visited[cy, cx - 1] = True
            q.append((cy, cx - 1))
        if cx + 1 < w and candidate[cy, cx + 1] and not visited[cy, cx + 1]:
            visited[cy, cx + 1] = True
            q.append((cy, cx + 1))

    return visited


def _dilate_bool(mask: np.ndarray, radius: int) -> np.ndarray:
    if radius <= 0:
        return mask
    img = Image.fromarray((mask.astype(np.uint8) * 255), mode="L")
    dil = img.filter(ImageFilter.MaxFilter(2 * radius + 1))
    return np.asarray(dil, dtype=np.uint8) > 0


def postprocess_prop_rgba(raw_img: Image.Image) -> tuple[Image.Image, dict[str, Any]]:
    """Key flat chroma-key green (#00FF00) + despill + premultiplied LANCZOS fit into 256x256 RGBA."""
    arr = np.asarray(raw_img.convert("RGBA"), dtype=np.float32)
    h, w, _ = arr.shape
    orig_alpha = arr[..., 3]
    corners_orig = [
        int(orig_alpha[0, 0]),
        int(orig_alpha[0, -1]),
        int(orig_alpha[-1, 0]),
        int(orig_alpha[-1, -1]),
    ]

    if max(corners_orig) < 16:
        rgba_img = raw_img.convert("RGBA")
        bg_rgb_list = None
    else:
        rgb = arr[..., :3]
        r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]

        patches = np.concatenate(
            [
                rgb[:20, :20].reshape(-1, 3),
                rgb[:20, -20:].reshape(-1, 3),
                rgb[-20:, :20].reshape(-1, 3),
                rgb[-20:, -20:].reshape(-1, 3),
            ],
            axis=0,
        )
        bg_rgb = np.median(patches, axis=0)
        bg_rgb_list = [round(float(x), 1) for x in bg_rgb]

        dist_bg = np.sqrt(
            (r - bg_rgb[0]) ** 2 + (g - bg_rgb[1]) ** 2 + (b - bg_rgb[2]) ** 2
        )
        green_excess = g - np.maximum(r, b)

        # Border-seeded flood fill + trapped interior green holes between thorns
        bg_candidate = (dist_bg < 88.0) | ((green_excess > 42.0) & (g > 110.0))
        bg_mask = _flood_fill_background(bg_candidate)
        interior_green = (dist_bg < 76.0) & (green_excess > 48.0) & (g > 115.0)
        bg_mask = bg_mask | interior_green

        fringe_tight = _dilate_bool(bg_mask, radius=2) & (~bg_mask)
        fringe_outer = _dilate_bool(bg_mask, radius=4) & (~bg_mask)

        alpha = np.where(bg_mask, 0.0, 1.0).astype(np.float32)
        fringe_green_score = np.clip((green_excess - 8.0) / 72.0, 0.0, 1.0)
        fringe_dist_alpha = np.clip((dist_bg - 36.0) / 96.0, 0.0, 1.0)
        fringe_alpha = np.minimum(fringe_dist_alpha, 1.0 - fringe_green_score * 0.94)
        alpha = np.where(fringe_tight, np.minimum(alpha, fringe_alpha), alpha)
        alpha = np.where(alpha < 0.10, 0.0, alpha)

        # Aggressive edge-band green despill -> guarantees 0.0 green spill on crimson thorn
        clean_rgb = rgb.copy()
        despill_zone = fringe_outer | (alpha < 0.96) | (green_excess > 12.0)
        g_cap = np.maximum(r, b)
        clean_rgb[..., 1] = np.where(despill_zone, np.minimum(g, g_cap * 0.94), g)

        # Propagate clean solid interior RGB 4px outward into semi-transparent fringe
        solid = (alpha >= 0.92) & (~fringe_tight)
        cur_rgb = clean_rgb.copy()
        known = solid.copy()
        for _ in range(5):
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
            known[fill_mask] = True

        rgba_u8 = np.zeros((h, w, 4), dtype=np.uint8)
        rgba_u8[..., :3] = np.clip(np.rint(cur_rgb), 0, 255).astype(np.uint8)
        rgba_u8[..., 3] = np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8)
        rgba_img = Image.fromarray(rgba_u8, mode="RGBA")

    # Trim and premultiplied-alpha resize into 256x256 RGBA with generous transparent padding
    rgba_arr = np.asarray(rgba_img, dtype=np.uint8)
    ys, xs = np.where(rgba_arr[..., 3] > 20)
    if ys.size == 0 or xs.size == 0:
        raise RuntimeError("Prop chroma-key produced a completely empty transparent image.")

    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    cropped = rgba_img.crop((x0, y0, x1, y1))

    cw, ch = cropped.size
    inner_max = max(32, int(round(PROP_SIZE * (1.0 - 2.0 * PROP_PADDING_FRAC))))
    scale = inner_max / float(max(cw, ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))

    c_arr = np.asarray(cropped, dtype=np.float32)
    a_f = c_arr[..., 3:4] / 255.0
    premult = np.concatenate([c_arr[..., :3] * a_f, c_arr[..., 3:4]], axis=-1)
    pm_img = Image.fromarray(np.clip(np.rint(premult), 0, 255).astype(np.uint8), mode="RGBA")
    pm_resized = pm_img.resize((nw, nh), Image.Resampling.LANCZOS)

    r_arr = np.asarray(pm_resized, dtype=np.float32)
    ra = r_arr[..., 3:4] / 255.0
    unpremult_rgb = np.where(ra > 1e-3, r_arr[..., :3] / np.maximum(ra, 1e-3), 0.0)
    # Subtle highlight lift so glowing ember-red spines & gold rims pop cleanly (dr > 215)
    luma_up = _rgb_to_luma(unpremult_rgb)
    hi_gain = 1.0 + 0.14 * np.clip((luma_up - 85.0) / 140.0, 0.0, 1.0)
    unpremult_rgb = np.clip(unpremult_rgb * hi_gain[..., None], 0.0, 255.0)
    rgb_u8 = np.clip(np.rint(unpremult_rgb), 0, 255).astype(np.uint8)
    sharp_rgb = np.asarray(
        Image.fromarray(rgb_u8, mode="RGB").filter(
            ImageFilter.UnsharpMask(radius=0.8, percent=55, threshold=2)
        ),
        dtype=np.uint8,
    ).copy()
    a_u8 = np.clip(np.rint(r_arr[..., 3]), 0, 255).astype(np.uint8)
    a_u8 = np.where(a_u8 < 10, 0, a_u8).astype(np.uint8)
    # Zero RGB on fully transparent pixels so border/empty pixels stay clean (0,0,0,0)
    sharp_rgb[a_u8 == 0] = 0

    final_prop = Image.fromarray(np.dstack([sharp_rgb, a_u8]), mode="RGBA")
    canvas = Image.new("RGBA", (PROP_SIZE, PROP_SIZE), (0, 0, 0, 0))
    ox = (PROP_SIZE - nw) // 2
    oy = (PROP_SIZE - nh) // 2
    canvas.paste(final_prop, (ox, oy))

    out_u8 = np.asarray(canvas, dtype=np.uint8)
    metrics = {
        "src_size": [w, h],
        "bg_rgb": bg_rgb_list,
        "crop_bbox": [x0, y0, x1, y1],
        "max_outer_border_rgb": _measure_outer_border_rgb(out_u8),
        "max_border_alpha": _measure_outer_border_alpha(out_u8),
    }
    return canvas, metrics


# --- Panoramic Domain Mask Post-Processor (1376x512 grayscale RGB q=90) ---


def _center_crop_to_aspect(im: Image.Image, target_w: int, target_h: int) -> Image.Image:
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


def postprocess_domain_mask(raw_img: Image.Image) -> tuple[Image.Image, dict[str, Any]]:
    """Convert raw landscape mask to crisp 1376x512 grayscale RGB on pure #000000."""
    src = raw_img.convert("RGB")
    cropped_rgb = _center_crop_to_aspect(src, DOMAIN_WIDTH, DOMAIN_HEIGHT)
    gray = cropped_rgb.convert("L").resize((DOMAIN_WIDTH, DOMAIN_HEIGHT), Image.Resampling.LANCZOS)
    arr = np.asarray(gray, dtype=np.float32)

    # Adaptive black floor: remove any grey fog pedestal while preserving crisp white details
    corner_strip = np.concatenate(
        [
            arr[:24, :].ravel(),
            arr[-24:, :].ravel(),
            arr[:, :32].ravel(),
            arr[:, -32:].ravel(),
        ]
    )
    border_p90 = float(np.percentile(corner_strip, 90))
    p35 = float(np.percentile(arr, 35))
    floor = max(14.0, border_p90 + 6.0, p35 if p35 > 12.0 else 14.0)
    floor = min(floor, 110.0)

    clean = np.maximum(0.0, arr - floor)
    p995 = float(np.percentile(clean, 99.5))
    scale_ref = max(p995, 110.0)
    clean = np.clip((clean / scale_ref) * 255.0, 0.0, 255.0)

    # Ensure median luma stays deeply dark (p50 <= 12) for crisp additive arena wash
    cur_p50 = float(np.percentile(clean, 50))
    if cur_p50 > 10.0:
        gamma = 1.35 if cur_p50 < 28.0 else 1.75
        clean = np.clip(((clean / 255.0) ** gamma) * 255.0, 0.0, 255.0)
        # Re-normalize peak cleanly after gamma
        p995_b = float(np.percentile(clean, 99.5))
        if p995_b > 80.0:
            clean = np.clip((clean / p995_b) * 255.0, 0.0, 255.0)

    sharp_l = Image.fromarray(np.clip(np.rint(clean), 0, 255).astype(np.uint8), mode="L").filter(
        ImageFilter.UnsharpMask(radius=1.0, percent=75, threshold=2)
    )
    clean = np.asarray(sharp_l, dtype=np.float32)

    mask = _build_edge_feather_mask(
        DOMAIN_HEIGHT,
        DOMAIN_WIDTH,
        frac=DOMAIN_FEATHER_FRAC,
        zero_margin=DOMAIN_ZERO_MARGIN_PX,
    )
    clean = clean * mask
    clean = np.where(clean < 4.0, 0.0, clean)
    clean_u8 = np.clip(np.rint(clean), 0, 255).astype(np.uint8)
    rgb_u8 = np.stack([clean_u8, clean_u8, clean_u8], axis=-1)
    final_img = Image.fromarray(rgb_u8, mode="RGB")

    p50_out = round(float(np.percentile(clean_u8, 50)), 2)
    p99_out = round(float(np.percentile(clean_u8, 99)), 2)
    metrics = {
        "src_size": [src.width, src.height],
        "floor_applied": round(floor, 2),
        "p50_luma": p50_out,
        "p99_luma": p99_out,
        "dynamic_range": round(p99_out - p50_out, 2),
        "max_outer_border_rgb": _measure_outer_border_rgb(rgb_u8),
        "mean_luma": round(float(clean_u8.mean()), 2),
    }
    return final_img, metrics


# --- 4x4 Flipbook Post-Processor (1024x1024 RGB q=90, 16px VP8 zero-margin) ---


def _clean_cell_adaptive_pedestal(
    cell: np.ndarray,
    base_floor: float = PEDESTAL_FLOOR,
) -> np.ndarray:
    cs = 24
    corners = np.concatenate(
        [
            cell[:cs, :cs].reshape(-1, 3),
            cell[:cs, -cs:].reshape(-1, 3),
            cell[-cs:, :cs].reshape(-1, 3),
            cell[-cs:, -cs:].reshape(-1, 3),
        ],
        axis=0,
    )
    border_strip = np.concatenate(
        [
            cell[:12, :].reshape(-1, 3),
            cell[-12:, :].reshape(-1, 3),
            cell[:, :12].reshape(-1, 3),
            cell[:, -12:].reshape(-1, 3),
        ],
        axis=0,
    )
    corner_p95 = np.percentile(corners, 95, axis=0)
    border_p90 = np.percentile(border_strip, 90, axis=0)
    ambient = np.maximum(corner_p95, border_p90)
    adaptive = np.where(ambient > 6.0, ambient + 10.0, base_floor)
    floor_rgb = np.clip(np.maximum(base_floor, adaptive), base_floor, 140.0).astype(np.float32)
    scale = 255.0 / np.maximum(1.0, 255.0 - floor_rgb)
    return np.clip((cell - floor_rgb[None, None, :]) * scale[None, None, :], 0.0, 255.0)


def postprocess_flipbook_4x4(raw_img: Image.Image) -> tuple[Image.Image, dict[str, Any]]:
    """Deterministically clean a 4x4 flipbook into 1024x1024 RGB on pure #000000."""
    src = raw_img.convert("RGB")
    resized = src.resize((FLIPBOOK_SIZE, FLIPBOOK_SIZE), Image.Resampling.LANCZOS)
    arr = np.asarray(resized, dtype=np.float32)

    cell_mask = _build_edge_feather_mask(
        CELL_SIZE,
        CELL_SIZE,
        frac=FLIPBOOK_FEATHER_FRAC,
        zero_margin=FLIPBOOK_CELL_ZERO_PX,
    )
    out = np.zeros_like(arr, dtype=np.float32)
    frame_means: list[float] = []

    for r in range(GRID_ROWS):
        y0 = r * CELL_SIZE
        y1 = y0 + CELL_SIZE
        for c in range(GRID_COLS):
            x0 = c * CELL_SIZE
            x1 = x0 + CELL_SIZE
            raw_cell = arr[y0:y1, x0:x1, :]
            cleaned_cell = _clean_cell_adaptive_pedestal(raw_cell, PEDESTAL_FLOOR)
            cell = cleaned_cell * cell_mask[:, :, None]
            out[y0:y1, x0:x1, :] = cell
            frame_means.append(round(float(_rgb_to_luma(cell).mean()), 2))

    out_u8 = np.clip(np.rint(out), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")
    metrics = {
        "src_size": [src.width, src.height],
        "max_outer_border_rgb": _measure_outer_border_rgb(out_u8),
        "max_cell_border_rgb": _measure_flipbook_cell_border_rgb(out_u8),
        "frame_means": frame_means,
        "mean_luma": round(float(_rgb_to_luma(out).mean()), 2),
    }
    return final_img, metrics


# --- WebP Saving & Saved-File Deep Metrics ---


def _save_webp_zero_border(
    final_img: Image.Image,
    out_path: Path,
    quality: int,
    collection: str,
) -> None:
    """Save WebP guaranteeing zero border bleed (including 16px macroblock cell borders)."""
    is_rgba = collection == "prop"
    is_flipbook = collection == "flipbook"
    best_bytes: bytes | None = None
    best_worst = 999

    for meth in (6, 4, 2, 0):
        buf = io.BytesIO()
        final_img.save(buf, format="WEBP", quality=quality, method=meth)
        data = buf.getvalue()
        if is_rgba:
            dec = np.asarray(Image.open(io.BytesIO(data)).convert("RGBA"), dtype=np.uint8)
            worst = max(_measure_outer_border_rgb(dec), _measure_outer_border_alpha(dec))
        else:
            dec = np.asarray(Image.open(io.BytesIO(data)).convert("RGB"), dtype=np.uint8)
            worst = (
                _measure_flipbook_cell_border_rgb(dec)
                if is_flipbook
                else _measure_outer_border_rgb(dec)
            )
        if worst < best_worst:
            best_worst = worst
            best_bytes = data
        if worst == 0:
            break

    if best_worst > 0:
        buf = io.BytesIO()
        final_img.save(buf, format="WEBP", lossless=True, quality=100, method=6)
        best_bytes = buf.getvalue()

    assert best_bytes is not None
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(best_bytes)


def _compute_flipbook_deep_qc(arr_f32: np.ndarray) -> dict[str, Any]:
    """Compute inner-ring box-clip metrics & temporal progression matching audit_metrics."""
    cells: list[np.ndarray] = []
    for r in range(GRID_ROWS):
        for c in range(GRID_COLS):
            sub = arr_f32[r * CELL_SIZE : (r + 1) * CELL_SIZE, c * CELL_SIZE : (c + 1) * CELL_SIZE]
            cells.append(_rgb_to_luma(sub))

    # Inner ring 16..26px just inside the 16px zero-margin (catches box-clipping / guillotine cuts)
    ring_mask = np.zeros((CELL_SIZE, CELL_SIZE), dtype=bool)
    ring_mask[16:26, 16:-16] = True
    ring_mask[-26:-16, 16:-16] = True
    ring_mask[16:-16, 16:26] = True
    ring_mask[16:-16, -26:-16] = True

    peak_ring_mean = 0.0
    edge_hit_max = 0.0
    f_means = [float(c.mean()) for c in cells]

    for lum in cells:
        r_mean = float(lum[ring_mask].mean())
        if r_mean > peak_ring_mean:
            peak_ring_mean = r_mean
        side_means = (
            float(lum[16:26, 26:-26].mean()),
            float(lum[-26:-16, 26:-26].mean()),
            float(lum[26:-26, 16:26].mean()),
            float(lum[26:-26, -26:-16].mean()),
        )
        s_max = max(side_means)
        if s_max > edge_hit_max:
            edge_hit_max = s_max

    def _corr(a: np.ndarray, b: np.ndarray) -> float:
        af = a.ravel() - a.mean()
        bf = b.ravel() - b.mean()
        denom = float(np.linalg.norm(af) * np.linalg.norm(bf))
        if denom < 1e-6:
            return 0.0
        return round(float(np.dot(af, bf) / denom), 3)

    peak_idx = int(np.argmax(f_means)) + 1
    return {
        "peak_ring_mean": round(peak_ring_mean, 1),
        "edge_hit_max": round(edge_hit_max, 1),
        "corr_4_8": _corr(cells[3], cells[7]),
        "corr_8_12": _corr(cells[7], cells[11]),
        "f1_mean": round(f_means[0], 2),
        "f4_mean": round(f_means[3], 2),
        "f8_mean": round(f_means[7], 2),
        "f12_mean": round(f_means[11], 2),
        "f16_mean": round(f_means[15], 2),
        "peak_frame": peak_idx,
        "peak_mean": round(max(f_means), 2),
    }


def measure_saved_webp(path: Path, collection: str) -> dict[str, Any]:
    """Read back a saved WebP and compute full audit QC metrics."""
    raw_im = Image.open(path)
    mode_str = raw_im.mode
    if collection == "prop":
        img_rgba = raw_im.convert("RGBA")
        arr_u8 = np.asarray(img_rgba, dtype=np.uint8)
        arr_f32 = arr_u8.astype(np.float32)
        alpha = arr_u8[..., 3]
        luma = _rgb_to_luma(arr_f32[..., :3]) * (alpha.astype(np.float32) / 255.0)
        p50 = float(np.percentile(luma, 50))
        p99 = float(np.percentile(luma, 99))
        # Green spill on translucent edge pixels
        edge_px = (alpha > 8) & (alpha < 245)
        if np.any(edge_px):
            r = arr_f32[..., 0][edge_px]
            g = arr_f32[..., 1][edge_px]
            b = arr_f32[..., 2][edge_px]
            g_spill = float(np.mean(np.maximum(0.0, g - np.maximum(r, b)) > 15.0))
        else:
            g_spill = 0.0
        return {
            "width": img_rgba.width,
            "height": img_rgba.height,
            "mode": mode_str,
            "bytes": path.stat().st_size,
            "size_kb": round(path.stat().st_size / 1024.0, 2),
            "max_border_rgb": _measure_outer_border_rgb(arr_u8),
            "max_cell_border_rgb": _measure_outer_border_rgb(arr_u8),
            "max_border_alpha": _measure_outer_border_alpha(arr_u8),
            "mean_luma": round(float(luma.mean()), 2),
            "p50_luma": round(p50, 2),
            "p99_luma": round(p99, 2),
            "dynamic_range": round(p99 - p50, 2),
            "active_coverage": round(float((alpha > 20).mean()), 4),
            "green_spill_edge": round(g_spill, 4),
        }

    img_rgb = raw_im.convert("RGB")
    arr_u8 = np.asarray(img_rgb, dtype=np.uint8)
    arr_f32 = arr_u8.astype(np.float32)
    luma = _rgb_to_luma(arr_f32)
    p50 = float(np.percentile(luma, 50))
    p99 = float(np.percentile(luma, 99))
    outer_b = _measure_outer_border_rgb(arr_u8)
    cell_b = _measure_flipbook_cell_border_rgb(arr_u8) if collection == "flipbook" else outer_b

    st: dict[str, Any] = {
        "width": img_rgb.width,
        "height": img_rgb.height,
        "mode": mode_str,
        "bytes": path.stat().st_size,
        "size_kb": round(path.stat().st_size / 1024.0, 2),
        "max_border_rgb": outer_b,
        "max_cell_border_rgb": cell_b,
        "mean_luma": round(float(luma.mean()), 2),
        "p50_luma": round(p50, 2),
        "p99_luma": round(p99, 2),
        "dynamic_range": round(p99 - p50, 2),
    }
    if collection == "ward":
        st["arc_cx_pct"] = _measure_arc_x_center_pct(arr_f32)
    elif collection == "flipbook":
        st.update(_compute_flipbook_deep_qc(arr_f32))
    return st


def process_one(
    spec: WaveAVfxSpec,
    api_key: str,
    model_name: str,
    quality: str,
    rebuild_only: bool,
    force_regen: bool,
    flip_horizontal: bool,
) -> dict[str, Any]:
    """Generate (or reuse cached raw PNG), post-process, and overwrite the target WebP."""
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    spec.output_path.parent.mkdir(parents=True, exist_ok=True)

    t0 = time.perf_counter()
    model_used = "raw_cache"
    size_used = "-"
    status = "reprocessed"

    use_cache = rebuild_only or (spec.raw_path.exists() and not force_regen)
    if use_cache:
        if not spec.raw_path.exists():
            raise FileNotFoundError(f"Cached raw PNG not found: {spec.raw_path}")
        raw_img = Image.open(spec.raw_path)
        raw_img.load()
        size_used = f"{raw_img.width}x{raw_img.height}"
        status = "rebuilt" if rebuild_only else "cached_raw"
    else:
        raw_bytes, model_used, size_used = generate_openai_image_with_backoff(
            spec=spec,
            api_key=api_key,
            model_name=model_name,
            quality=quality,
        )
        raw_img = Image.open(io.BytesIO(raw_bytes))
        raw_img.load()
        raw_img.save(spec.raw_path, format="PNG")
        status = "generated"

    if spec.collection == "ward":
        final_img, pp_metrics = postprocess_ward(raw_img, flip_horizontal=flip_horizontal)
        webp_q = WARD_WEBP_QUALITY
    elif spec.collection == "prop":
        final_img, pp_metrics = postprocess_prop_rgba(raw_img)
        webp_q = PROP_WEBP_QUALITY
    elif spec.collection == "domain":
        final_img, pp_metrics = postprocess_domain_mask(raw_img)
        webp_q = DOMAIN_WEBP_QUALITY
    else:
        final_img, pp_metrics = postprocess_flipbook_4x4(raw_img)
        webp_q = FLIPBOOK_WEBP_QUALITY

    _save_webp_zero_border(final_img, spec.output_path, quality=webp_q, collection=spec.collection)
    saved_stats = measure_saved_webp(spec.output_path, spec.collection)
    elapsed = round(time.perf_counter() - t0, 1)

    return {
        "stem": spec.stem,
        "collection": spec.collection,
        "status": status,
        "output": str(spec.output_path),
        "model_used": model_used,
        "size_used": size_used,
        "elapsed_sec": elapsed,
        "pp_metrics": pp_metrics,
        **saved_stats,
    }


# ---------------------------------------------------------------------------
# Contact Sheet Builders
# ---------------------------------------------------------------------------


def _load_fonts() -> tuple[Any, Any, Any]:
    try:
        return (
            ImageFont.truetype("arial.ttf", 22),
            ImageFont.truetype("arial.ttf", 14),
            ImageFont.truetype("arial.ttf", 12),
        )
    except OSError:
        default = ImageFont.load_default()
        return default, default, default


def _make_checkerboard(w: int, h: int, cell: int = 16) -> Image.Image:
    ys = (np.arange(h) // cell)[:, None]
    xs = (np.arange(w) // cell)[None, :]
    dark = ((xs + ys) % 2) == 0
    bg = np.where(dark[..., None], np.array([46, 50, 60], dtype=np.uint8), np.array([72, 78, 92], dtype=np.uint8))
    return Image.fromarray(bg, mode="RGB")


def build_singles_contact_sheet(
    specs: tuple[WaveAVfxSpec, ...] = ASSETS_18,
    out_path: Path = SHEET_SINGLES_PATH,
) -> Path:
    """Build `wave_a_singles_sheet.png`: ward_hex_cloud_shell, crimson_thorn, frozen-marrow-pact mask."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    font_title, font_label, font_sub = _load_fonts()
    spec_map = {s.stem: s for s in specs}

    ward_spec = spec_map["ward_hex_cloud_shell"]
    prop_spec = spec_map["crimson_thorn"]
    dom_spec = spec_map["frozen-marrow-pact"]

    canvas_w = 1380
    canvas_h = 980
    sheet = Image.new("RGB", (canvas_w, canvas_h), (8, 10, 14))
    draw = ImageDraw.Draw(sheet)

    draw.text(
        (24, 14),
        "Regen Wave A — Singles Contact Sheet (Ward 512x682, RGBA Prop 256x256, Domain Mask 1376x512)",
        fill=(248, 244, 232),
        font=font_title,
    )

    # Top-left: Ward (360 x 480)
    wx, wy_lbl = 24, 56
    wt_w, wt_h = 360, 480
    wy = wy_lbl + 40
    draw.text((wx, wy_lbl), f"1. wards/{ward_spec.stem}.webp", fill=(255, 255, 255), font=font_label)
    if ward_spec.output_path.exists():
        st = measure_saved_webp(ward_spec.output_path, "ward")
        draw.text(
            (wx, wy_lbl + 20),
            f"{st['width']}x{st['height']} {st['size_kb']:.1f}KB | bdr={st['max_border_rgb']} | arcX={st.get('arc_cx_pct')}% | dr={st['dynamic_range']:.1f}",
            fill=(172, 198, 224),
            font=font_sub,
        )
        im = Image.open(ward_spec.output_path).convert("RGB").resize((wt_w, wt_h), Image.Resampling.LANCZOS)
        sheet.paste(im, (wx, wy))
        draw.rectangle([wx - 1, wy - 1, wx + wt_w, wy + wt_h], outline=(76, 86, 104), width=1)
        for frac in (0.55, 0.72):
            tx = wx + int(round(wt_w * frac))
            draw.line([(tx, wy + wt_h + 2), (tx, wy + wt_h + 8)], fill=(150, 175, 200), width=1)

    # Top-right: Crimson Thorn Prop (256x256 shown on dark arena + checkerboard + 48px preview)
    px, py_lbl = 430, 56
    py = py_lbl + 40
    draw.text((px, py_lbl), f"2. props/{prop_spec.stem}.webp (RGBA Cutout)", fill=(255, 255, 255), font=font_label)
    if prop_spec.output_path.exists():
        st = measure_saved_webp(prop_spec.output_path, "prop")
        draw.text(
            (px, py_lbl + 20),
            f"{st['width']}x{st['height']} {st['mode']} {st['size_kb']:.1f}KB | bdr={st['max_border_rgb']} bdrA={st['max_border_alpha']} | dr={st['dynamic_range']:.1f} cov={st['active_coverage']*100:.1f}% gSpill={st['green_spill_edge']:.3f}",
            fill=(172, 198, 224),
            font=font_sub,
        )
        prop_im = Image.open(prop_spec.output_path).convert("RGBA")
        # Panel A: on dark stage #0D1017 (320x320)
        dark_bg = Image.new("RGBA", (320, 320), (13, 16, 23, 255))
        dark_bg.alpha_composite(prop_im.resize((320, 320), Image.Resampling.LANCZOS))
        sheet.paste(dark_bg.convert("RGB"), (px, py))
        draw.rectangle([px - 1, py - 1, px + 320, py + 320], outline=(76, 86, 104), width=1)
        draw.text((px + 6, py + 6), "On Dark Arena #0D1017", fill=(195, 210, 230), font=font_sub)

        # Panel B: on checkerboard (320x320)
        chk_x = px + 344
        chk_bg = _make_checkerboard(320, 320, 16).convert("RGBA")
        chk_bg.alpha_composite(prop_im.resize((320, 320), Image.Resampling.LANCZOS))
        sheet.paste(chk_bg.convert("RGB"), (chk_x, py))
        draw.rectangle([chk_x - 1, py - 1, chk_x + 320, py + 320], outline=(76, 86, 104), width=1)
        draw.text((chk_x + 6, py + 6), "Alpha Checkerboard", fill=(255, 255, 255), font=font_sub)

        # Small particle-scale previews (48px, 32px)
        prev_y = py + 340
        draw.text((px, prev_y), "Particle-scale readability preview (64px / 48px / 32px on dark):", fill=(185, 200, 220), font=font_sub)
        cur_x = px
        for sz in (64, 48, 32):
            box = Image.new("RGBA", (sz + 16, sz + 16), (13, 16, 23, 255))
            box.alpha_composite(prop_im.resize((sz, sz), Image.Resampling.LANCZOS), (8, 8))
            sheet.paste(box.convert("RGB"), (cur_x, prev_y + 22))
            draw.rectangle([cur_x, prev_y + 22, cur_x + sz + 16, prev_y + 22 + sz + 16], outline=(76, 86, 104), width=1)
            cur_x += sz + 32

    # Bottom row: Domain Mask (1320 x 491 exact 1376:512 ratio -> scale to 1020 x 380)
    dx, dy_lbl = 24, 598
    dt_w, dt_h = 1020, 380
    # Wait keep within canvas_h=980 -> adjust cleanly
    dy_lbl = 590
    dy = dy_lbl + 38
    dt_h = 330
    dt_w = int(round(dt_h * (DOMAIN_WIDTH / DOMAIN_HEIGHT)))  # 887
    draw.text((dx, dy_lbl), f"3. masks/domains/{dom_spec.stem}.webp (Panoramic Luminance Mask)", fill=(255, 255, 255), font=font_label)
    if dom_spec.output_path.exists():
        st = measure_saved_webp(dom_spec.output_path, "domain")
        draw.text(
            (dx, dy_lbl + 20),
            f"{st['width']}x{st['height']} {st['size_kb']:.1f}KB | bdr={st['max_border_rgb']} | p50={st['p50_luma']:.1f} | p99={st['p99_luma']:.1f} | dr={st['dynamic_range']:.1f} | mean={st['mean_luma']:.1f}",
            fill=(172, 198, 224),
            font=font_sub,
        )
        dom_im = Image.open(dom_spec.output_path).convert("RGB").resize((dt_w, dt_h), Image.Resampling.LANCZOS)
        sheet.paste(dom_im, (dx, dy))
        draw.rectangle([dx - 1, dy - 1, dx + dt_w, dy + dt_h], outline=(90, 102, 122), width=1)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def _extract_cell_image(sheet_img: Image.Image, frame_1based: int) -> Image.Image:
    idx = frame_1based - 1
    r, c = divmod(idx, GRID_COLS)
    cw = sheet_img.width // GRID_COLS
    ch = sheet_img.height // GRID_ROWS
    return sheet_img.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))


def build_flipbooks_sheet(
    flip_specs: list[WaveAVfxSpec],
    title: str,
    out_path: Path,
) -> Path:
    """Build a 2-column flipbook contact sheet showing [F4 | F8 | F12 | Full 4x4] per asset."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    font_title, font_label, font_sub = _load_fonts()

    cols = 2
    rows = (len(flip_specs) + cols - 1) // cols
    panel_sz = 192
    card_w = panel_sz * 4 + 8
    card_h = panel_sz
    label_h = 40
    gap_x, gap_y = 26, 22
    pad = 24
    title_h = 48

    canvas_w = pad * 2 + cols * card_w + (cols - 1) * gap_x
    canvas_h = title_h + pad + rows * (label_h + card_h) + (rows - 1) * gap_y + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (6, 7, 10))
    draw = ImageDraw.Draw(sheet)
    draw.text((pad, 14), title, fill=(248, 244, 232), font=font_title)

    for idx, spec in enumerate(flip_specs):
        r, c = divmod(idx, cols)
        x = pad + c * (card_w + gap_x)
        y_label = title_h + pad + r * (label_h + card_h + gap_y)
        y_strip = y_label + label_h

        draw.text((x, y_label), f"{spec.label} ({spec.stem})", fill=(255, 255, 255), font=font_label)
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path, "flipbook")
            meta = (
                f"{st['size_kb']:.1f}KB | outB={st['max_border_rgb']} cellB={st['max_cell_border_rgb']} | "
                f"ring={st['peak_ring_mean']:.1f} edge={st['edge_hit_max']:.1f} c48={st['corr_4_8']:.2f} | "
                f"f1={st['f1_mean']:.1f} pk=F{st['peak_frame']}({st['peak_mean']:.0f}) f16={st['f16_mean']:.1f} dr={st['dynamic_range']:.0f}"
            )
            warn = (
                st["max_border_rgb"] != 0
                or st["max_cell_border_rgb"] != 0
                or st["peak_ring_mean"] > 28.0
                or st["edge_hit_max"] > 40.0
                or st["corr_4_8"] > 0.85
                or st["f1_mean"] > 6.0
                or st["f16_mean"] > 2.5
            )
            meta_color = (255, 160, 120) if warn else (172, 198, 224)
            draw.text((x, y_label + 20), meta, fill=meta_color, font=font_sub)

            for k_idx, fnum in enumerate((4, 8, 12)):
                cell = _extract_cell_image(img, fnum).resize((panel_sz, panel_sz), Image.Resampling.LANCZOS)
                kx = x + k_idx * panel_sz
                sheet.paste(cell, (kx, y_strip))
                draw.rectangle(
                    [kx, y_strip, kx + panel_sz - 1, y_strip + panel_sz - 1],
                    outline=(54, 60, 72),
                    width=1,
                )
                draw.text((kx + 5, y_strip + 4), f"F{fnum}", fill=(185, 200, 222), font=font_sub)

            full_x = x + 3 * panel_sz + 8
            full_thumb = img.resize((panel_sz, panel_sz), Image.Resampling.LANCZOS)
            sheet.paste(full_thumb, (full_x, y_strip))
            draw.rectangle(
                [full_x, y_strip, full_x + panel_sz - 1, y_strip + panel_sz - 1],
                outline=(120, 108, 72),
                width=1,
            )
            draw.text((full_x + 5, y_strip + 4), "4x4 ALL", fill=(235, 212, 148), font=font_sub)
        else:
            draw.rectangle(
                [x, y_strip, x + card_w - 1, y_strip + card_h - 1],
                fill=(40, 12, 12),
                outline=(180, 60, 60),
            )
            draw.text((x + 16, y_strip + card_h // 2), "MISSING", fill=(255, 120, 120), font=font_label)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def build_all_contact_sheets() -> tuple[Path, Path, Path]:
    flip_specs = [s for s in ASSETS_18 if s.collection == "flipbook"]
    p1 = build_singles_contact_sheet(ASSETS_18, SHEET_SINGLES_PATH)
    p2 = build_flipbooks_sheet(
        flip_specs[:8],
        "Regen Wave A — Flipbooks Sheet 1/2 (8 Assets | Sampled F4, F8, F12 + Full 4x4)",
        SHEET_FLIPBOOKS_1_PATH,
    )
    p3 = build_flipbooks_sheet(
        flip_specs[8:],
        "Regen Wave A — Flipbooks Sheet 2/2 (7 Assets | Sampled F4, F8, F12 + Full 4x4)",
        SHEET_FLIPBOOKS_2_PATH,
    )
    return p1, p2, p3


# ---------------------------------------------------------------------------
# CLI Entrypoint
# ---------------------------------------------------------------------------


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


def _print_plan() -> None:
    print(f"Regen Wave A VFX Plan — {len(ASSETS_18)} assets | model={OPENAI_PRIMARY_MODEL} | quality={OPENAI_DEFAULT_QUALITY}")
    print(f"Raw cache dir : {RAW_DIR}")
    print(f"Contact sheets: {SHEET_SINGLES_PATH}, {SHEET_FLIPBOOKS_1_PATH}, {SHEET_FLIPBOOKS_2_PATH}\n")
    for idx, spec in enumerate(ASSETS_18, start=1):
        out_dims = {
            "ward": f"{WARD_WIDTH}x{WARD_HEIGHT} RGB q={WARD_WEBP_QUALITY}",
            "prop": f"{PROP_SIZE}x{PROP_SIZE} RGBA q={PROP_WEBP_QUALITY}",
            "domain": f"{DOMAIN_WIDTH}x{DOMAIN_HEIGHT} RGB q={DOMAIN_WEBP_QUALITY}",
            "flipbook": f"{FLIPBOOK_SIZE}x{FLIPBOOK_SIZE} RGB q={FLIPBOOK_WEBP_QUALITY}",
        }[spec.collection]
        raw_flag = "RAW_CACHED" if spec.raw_path.exists() else "NEEDS_GEN "
        out_flag = "WEBP_OK" if spec.output_path.exists() else "MISSING"
        rel_out = spec.output_path.relative_to(REPO_ROOT).as_posix()
        print(
            f"  {idx:02d}. [{spec.collection:8s}] {spec.stem:30s} | api={spec.api_size:9s} -> "
            f"{out_dims:20s} | {raw_flag} | {out_flag:7s} | {rel_out}"
        )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Regenerate 18 High-Priority Audited VFX assets (Wave A) via OpenAI text-only API."
    )
    parser.add_argument(
        "--plan",
        action="store_true",
        help="Print the 18-asset regeneration plan and cache status without making API calls.",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=2,
        help="Concurrent OpenAI generation workers (default: 2).",
    )
    parser.add_argument(
        "--only",
        nargs="+",
        default=None,
        help="Subset of asset stem(s) (comma- or space-separated). Forces fresh regeneration unless --rebuild-only is set.",
    )
    parser.add_argument(
        "--rebuild-only",
        action="store_true",
        help="Skip OpenAI API calls; reprocess cached raw PNGs into final WebPs and rebuild all 3 contact sheets.",
    )
    parser.add_argument(
        "--flip-h",
        nargs="+",
        default=None,
        help="Optional stem(s) to flip horizontally during ward post-processing.",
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
    args = parser.parse_args()

    if args.plan:
        _print_plan()
        return 0

    known_stems = {s.stem for s in ASSETS_18}
    only_stems = _parse_id_list(args.only)
    flip_stems = _parse_id_list(args.flip_h)

    unknown = sorted((only_stems | flip_stems) - known_stems)
    if unknown:
        print(f"Unknown asset stem(s): {', '.join(unknown)}", file=sys.stderr)
        return 2

    target_specs = [s for s in ASSETS_18 if not only_stems or s.stem in only_stems]
    force_regen = bool(only_stems) and not bool(args.rebuild_only)

    needs_api = (not args.rebuild_only) and any(
        force_regen or (not s.raw_path.exists()) for s in target_specs
    )
    api_key = read_openai_api_key() if needs_api else ""

    print(
        f"Regen Wave A VFX Generator (OpenAI ONLY): {len(target_specs)}/{len(ASSETS_18)} asset(s) | "
        f"model={args.model} | quality={args.quality} | workers={args.workers} | "
        f"rebuild_only={args.rebuild_only} | force_regen={force_regen}",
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
                bool(args.rebuild_only),
                force_regen,
                spec.stem in flip_stems,
            ): spec
            for spec in target_specs
        }
        for fut in concurrent.futures.as_completed(future_map):
            spec = future_map[fut]
            try:
                res = fut.result()
                results.append(res)
                if spec.collection == "ward":
                    extra = f"arcX={res['arc_cx_pct']}% dr={res['dynamic_range']:.1f}"
                elif spec.collection == "prop":
                    extra = f"bdrA={res['max_border_alpha']} dr={res['dynamic_range']:.1f} cov={res['active_coverage']*100:.1f}% gSpill={res['green_spill_edge']:.3f}"
                elif spec.collection == "domain":
                    extra = f"p50={res['p50_luma']:.1f} dr={res['dynamic_range']:.1f}"
                else:
                    extra = (
                        f"ring={res['peak_ring_mean']:.1f} edge={res['edge_hit_max']:.1f} "
                        f"c48={res['corr_4_8']:.2f} f1={res['f1_mean']:.1f} f16={res['f16_mean']:.1f} dr={res['dynamic_range']:.0f}"
                    )
                print(
                    f"[{res['status'].upper():10s}] {spec.stem:30s} | "
                    f"model={res['model_used']} ({res['size_used']}) | "
                    f"{res['width']:4d}x{res['height']:<4d} | {res['bytes']:7d} B ({res['size_kb']:6.2f} KB) | "
                    f"outB={res['max_border_rgb']} cellB={res['max_cell_border_rgb']} | "
                    f"{extra} | {res['elapsed_sec']}s",
                    flush=True,
                )
            except Exception as exc:
                errors.append((spec.stem, str(exc)))
                print(f"[ERROR     ] {spec.stem:30s} | {exc}", file=sys.stderr, flush=True)

    p1, p2, p3 = build_all_contact_sheets()

    # Save full metrics snapshot for all 18 targets on disk
    all_metrics: dict[str, Any] = {}
    for spec in ASSETS_18:
        if spec.output_path.exists():
            all_metrics[spec.stem] = {
                "collection": spec.collection,
                "rel_path": spec.output_path.relative_to(REPO_ROOT).as_posix(),
                **measure_saved_webp(spec.output_path, spec.collection),
            }
    STAGING_DIR.mkdir(parents=True, exist_ok=True)
    METRICS_JSON_PATH.write_text(json.dumps(all_metrics, indent=2), encoding="utf-8")

    print("\nContact sheets written:", flush=True)
    print(f"  Singles    : {p1}", flush=True)
    print(f"  Flipbooks 1: {p2}", flush=True)
    print(f"  Flipbooks 2: {p3}", flush=True)
    print(f"  Metrics    : {METRICS_JSON_PATH}", flush=True)
    print(
        f"Summary: {len(results)}/{len(target_specs)} succeeded | {len(errors)} failed",
        flush=True,
    )

    border_failures = [
        r["stem"]
        for r in results
        if r["max_border_rgb"] != 0 or r["max_cell_border_rgb"] != 0
    ]
    if border_failures:
        print(
            f"WARNING: non-zero border detected in: {', '.join(border_failures)}",
            file=sys.stderr,
        )
        return 1
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
