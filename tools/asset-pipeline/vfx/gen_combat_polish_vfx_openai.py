#!/usr/bin/env python3
"""Generate 22 additive-ready Xianxia Combat Polish VFX assets via OpenAI Image API ONLY.

Three high-impact combat collections (ZERO Google / Gemini API calls):
  - Collection A — 8 Painted School & Element Ward Barriers (`assets/vfx/wards/`):
      OpenAI `1024x1536` -> processed `512x682` RGB WebP (`quality=94`), vertical curved
      Daoist spirit-barrier curving CONVEXLY TO THE RIGHT (`)` arc), pure `#000000` void,
      `max(0, px - 8)` black-floor pedestal cleanup + smooth 6% edge feather (`max_border_rgb == 0`).
  - Collection B — 8 Signature Combat Projectiles (`assets/vfx/projectiles/`):
      OpenAI `1024x1024` -> processed `512x256` horizontal right-flying RGB WebP (`quality=92`),
      head/tip pointing strictly RIGHT, luminous trail fading LEFT, pure `#000000` void,
      `max(0, px - 8)` black-floor pedestal cleanup + smooth 8% edge feather (`max_border_rgb == 0`).
  - Collection C — 6 Cinematic 4x4 Impact / Clash / KO / Ward-Shatter Flipbooks (`assets/vfx/flipbooks/`):
      OpenAI `1024x1024` -> processed `1024x1024` strict 4x4 uniform grid RGB WebP (`quality=90`),
      16 sequential `256x256` frames on pure `#000000` void, `max(0, px - 8)` black-floor cleanup
      + per-cell 6% edge feather (`max_border_rgb == 0` AND `max_cell_border_rgb == 0`).

Raw PNGs are cached under `build/vfx-sfx-staging/combat_polish_raw/`.
Contact sheets are written under `build/vfx-sfx-staging/`:
  - `polish_wards_sheet.png`       (all 8 new wards)
  - `polish_projectiles_sheet.png` (all 8 new projectiles)
  - `polish_flipbooks_sheet.png`   (sampled frames 4, 8, 12 + full 4x4 overview of all 6 flipbooks)

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_combat_polish_vfx_openai.py --plan
  python -I tools/asset-pipeline/vfx/gen_combat_polish_vfx_openai.py --workers 4
  python -I tools/asset-pipeline/vfx/gen_combat_polish_vfx_openai.py --only ward_brass_bell_dome
  python -I tools/asset-pipeline/vfx/gen_combat_polish_vfx_openai.py --rebuild-only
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
WARDS_DIR = REPO_ROOT / "assets" / "vfx" / "wards"
PROJECTILES_DIR = REPO_ROOT / "assets" / "vfx" / "projectiles"
FLIPBOOKS_DIR = REPO_ROOT / "assets" / "vfx" / "flipbooks"

STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging"
RAW_DIR = STAGING_DIR / "combat_polish_raw"

SHEET_WARDS_PATH = STAGING_DIR / "polish_wards_sheet.png"
SHEET_PROJECTILES_PATH = STAGING_DIR / "polish_projectiles_sheet.png"
SHEET_FLIPBOOKS_PATH = STAGING_DIR / "polish_flipbooks_sheet.png"

OPENAI_GENERATIONS_URL = "https://api.openai.com/v1/images/generations"
OPENAI_PRIMARY_MODEL = "gpt-image-2.6-sunburst"
OPENAI_FALLBACK_MODEL = "gpt-image-2"
OPENAI_DEFAULT_QUALITY = "medium"
OPENAI_PORTRAIT_SIZE = "1024x1536"
OPENAI_SQUARE_SIZE = "1024x1024"
OPENAI_MIN_REQUEST_INTERVAL_SEC = 1.2

# Post-processing target specs
WARD_WIDTH = 512
WARD_HEIGHT = 682
WARD_WEBP_QUALITY = 94
WARD_FEATHER_FRAC = 0.06
WARD_ZERO_MARGIN_PX = 10.0
WARD_TARGET_ARC_CX_FRAC = 0.64

PROJ_WIDTH = 512
PROJ_HEIGHT = 256
PROJ_WEBP_QUALITY = 92
PROJ_FEATHER_FRAC = 0.08
PROJ_ZERO_MARGIN_PX = 8.0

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
class PolishVfxSpec:
    """Specification for one Combat Polish VFX texture."""

    stem: str
    collection: str  # "ward" | "projectile" | "flipbook"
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
        if self.collection == "projectile":
            return PROJECTILES_DIR / f"{self.stem}.webp"
        return FLIPBOOKS_DIR / f"{self.stem}.webp"

    @property
    def raw_path(self) -> Path:
        return RAW_DIR / f"{self.stem}.png"


# ---------------------------------------------------------------------------
# Style Headers
# ---------------------------------------------------------------------------

WARD_STYLE_HEADER = (
    "Single 2D game VFX sprite texture for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Chinese Xianxia painterly Daoist spirit-energy art style. "
    "CRITICAL SUBJECT & CURVATURE ORIENTATION: A single majestic vertical curved translucent "
    "Xianxia Daoist Energy Barrier Shield shaped as a graceful tall vertical crescent arc "
    "curving CONVEXLY TO THE RIGHT (like a large closing parenthesis ')'), bowing outward "
    "toward the right side of the frame so it protects an unseen cultivator standing on the "
    "left from incoming attacks arriving from the right. "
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
    "painted in high-contrast monochrome incandescent pure-white, luminous ivory, silver, and "
    "pale champagne-gold spirit-light (with only a very subtle signature highlight hue) so a "
    "game shader can dynamically tint and stack multiple barriers cleanly. "
    "CRITICAL BACKGROUND & STRICT NEGATIVES: Floating completely isolated on 100% uniform "
    "solid pure pitch-black (#000000) void. STRICTLY NO human character, NO cultivator, NO "
    "silhouette, NO solid opaque metal/stone/wood blocks, NO dark outlines, NO grey or colored "
    "background haze, NO rectangular border or frame, NO cropped tips, NO text, NO letters, "
    "NO Chinese/Vietnamese/hanzi characters, NO numbers, NO watermarks."
)

PROJECTILE_STYLE_HEADER = (
    "Single 2D game VFX sprite texture for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Chinese Xianxia painterly Daoist spirit-energy art style. "
    "CRITICAL ORIENTATION: The entire projectile MUST fly and point STRICTLY HORIZONTALLY "
    "TO THE RIGHT (toward 3 o'clock / right edge of image), with its sharp incandescent focal "
    "head or leading edge positioned on the RIGHT and its translucent luminous brushstroke "
    "qi-wake streaming horizontally to the LEFT (toward 9 o'clock), fading smoothly to pure "
    "pitch blackness. Compose it inside an elongated horizontal 2:1 band centered across the "
    "middle of the square frame with GENEROUS completely empty solid pure pitch-black (#000000) "
    "margin on ALL FOUR SIDES (top, bottom, left, right). "
    "CRITICAL MATERIAL & LIGHTING: Purely translucent, glowing, self-illuminated spirit-energy "
    "manifestation with an incandescent pure-white hot leading core fading into rich luminous "
    "signature elemental/school spirit-light hues, crisp Song-Ming calligraphic ink-wash energy "
    "filaments, and delicate drifting sparks. "
    "CRITICAL BACKGROUND & STRICT NEGATIVES: Floating completely isolated on 100% uniform "
    "solid pure pitch-black (#000000) void. STRICTLY NO solid opaque flat-lit metallic/rock "
    "cutout fills, NO dark outlines, NO background scenery, NO haze touching image borders, "
    "NO frame, NO grid, NO text, NO letters, NO Chinese/Vietnamese/hanzi characters, NO numbers, "
    "NO watermarks."
)

FLIPBOOK_STYLE_HEADER = (
    "2D game VFX flipbook animation sprite sheet for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Chinese Xianxia painterly Daoist combat VFX art style. "
    "EXACT 4x4 SPRITE SHEET LAYOUT: 4 columns wide by 4 rows tall = 16 equal uniform square "
    "cells filling the entire 1:1 square canvas edge-to-edge with ZERO outer border and ZERO "
    "divider gutters. "
    "BACKGROUND PURITY: 100% uniform solid pure pitch-black (#000000) void across the entire "
    "canvas in EVERY single cell. CRITICAL ANTI-HAZE RULE: STRICTLY ZERO ambient colored glow, "
    "ZERO fog, ZERO hazy gradient, and ZERO tinted backdrop filling the corners or outer edges "
    "of ANY cell — every cell MUST look like an isolated luminous combat burst floating in one "
    "continuous seamless #000000 void with NEVER a visible square tile, lit box, or rectangular "
    "cell boundary! "
    "ABSOLUTE NO-CHROME RULES: STRICTLY ZERO white/gray/colored grid lines, ZERO divider bars, "
    "ZERO cell boxes, ZERO square panels, ZERO rounded tiles, ZERO frames, ZERO checkerboard, "
    "ZERO numbers, ZERO labels, ZERO captions, ZERO arrows, ZERO Chinese/Vietnamese/English "
    "text or letters, ZERO watermarks, ZERO human faces or characters. "
    "CAMERA & CELL MARGIN: Fixed locked centered camera across all 16 cells. Keep every "
    "animation frame compact and centered inside the inner 64% of its invisible equal 1/4 x 1/4 "
    "square cell with a WIDE completely empty pure #000000 pitch-black margin on all four sides "
    "and all four corners of every cell so NO glow, ring, flame, shard, tendril, or spark ever "
    "bleeds across a cell edge. "
    "SEQUENTIAL PROGRESSION: Read strictly left-to-right, top-to-bottom (Row 1 = Frames 1-4 "
    "onset/ignition; Row 2 = Frames 5-8 rapid expansion & impact surge; Row 3 = Frames 9-12 "
    "radiant peak detonation & dynamic fallout; Row 4 = Frames 13-16 dissipating sparks/mist "
    "fading completely clean to 99% pure #000000 pitch-black by Frame 16). "
    "Purely luminous, self-illuminated spirit-energy brushwork with crisp incandescent cores."
)


# ---------------------------------------------------------------------------
# All 22 Combat Polish VFX Specifications
# ---------------------------------------------------------------------------

ASSETS_22: tuple[PolishVfxSpec, ...] = (
    # =======================================================================
    # Collection A — 8 Painted School & Element Ward Barriers (512x682 q=94)
    # =======================================================================
    PolishVfxSpec(
        stem="ward_brass_bell_dome",
        collection="ward",
        label="A1. Golden Temple Bell (Kim Chung Trao)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Golden Temple Bell Daoist Energy Barrier (Kim Chung Trao) curving CONVEXLY TO THE "
            "RIGHT (')' arc): a noble curved translucent temple-bell energy dome profile bowing "
            "strongly outward to the right with a blazing incandescent pure-white and pale-gold "
            "outer leading rim along the right edge, tapering gracefully at top and bottom; "
            "delicate glowing curved acoustic bell-rib arcs and subtle auspicious carved "
            "lotus-petal rim filigree trace along the right convex curve, shedding shimmering "
            "champagne-gold resonant harmonic ripples and soft spirit-mist fading leftward into "
            "pure black. Purely luminous translucent bell-energy — NO solid opaque bronze/metal."
        ),
    ),
    PolishVfxSpec(
        stem="ward_sword_array_ring",
        collection="ward",
        label="A2. Orbiting Sword Array (Kiem Tran)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Orbiting Spirit-Sword Array Ward (Kiem Tran) curving CONVEXLY TO THE RIGHT (')' arc): "
            "a graceful tall crescent guard formed by 6 slender luminous ethereal Daoist "
            "spirit-sword silhouettes (jian) aligned fan-wise along a vertical arc bowing outward "
            "to the right, their razor-bright pure-white/silver-ivory energy blades linked by "
            "flowing Song-Ming calligraphic sword-qi silk ribbons that trace a bright continuous "
            "convex right leading edge and taper into sleek pointed sword-light tips at top and "
            "bottom, with wispy silver-cyan sword-mist and fine glints drifting leftward."
        ),
    ),
    PolishVfxSpec(
        stem="ward_frost_glacier_wall",
        collection="ward",
        label="A3. Glacier Ice Wall (Bang Bich)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Glacier Ice-Crystal Barrier Ward (Bang Bich) curving CONVEXLY TO THE RIGHT (')' arc): "
            "a crisp faceted translucent crystal-ice energy shield bowing outward to the right "
            "with razor-sharp incandescent pure-white and icy-silver frost-prism ridges forming "
            "the bright right convex leading edge and tapering into slender crystal spire tips at "
            "top and bottom; delicate luminous crystalline snow-lotus frost veins and faceted "
            "glacial shards glow inside the translucent barrier body, dissolving smoothly leftward "
            "into cold silver-white frost vapor and tiny diamond ice motes."
        ),
    ),
    PolishVfxSpec(
        stem="ward_jade_lotus_veil",
        collection="ward",
        label="A4. Lotus & Cloud Veil (Bach Lien / Van Trao)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Lotus & Auspicious Cloud Veil Ward (Bach Lien / Van Trao) curving CONVEXLY TO THE "
            "RIGHT (')' arc): a serene, layered translucent energy shield woven from overlapping "
            "luminous Daoist lotus-petal arcs and delicate Song-Ming auspicious ruyi cloud curls "
            "(van van) bowing gracefully outward to the right; its bright incandescent white-ivory "
            "outer petal-crest leading arc traces the right edge cleanly and tapers into wispy "
            "calligraphic cloud-tips at top and bottom, with subtle pale celadon-jade highlight "
            "shimmer and flowing wind/water qi silk wisps fading softly leftward."
        ),
    ),
    PolishVfxSpec(
        stem="ward_obsidian_void_mirror",
        collection="ward",
        label="A5. Tortoise & Bagua Mirror (Huyen Quy / Am Kinh)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Tortoise-Shell & Sacred Mirror Ward (Huyen Quy / Am Kinh) curving CONVEXLY TO THE "
            "RIGHT (')' arc): a mysterious curved translucent energy barrier made of interlocking "
            "hexagonal tortoiseshell and faceted sacred geometric mirror-plates bowing outward to "
            "the right, edged with razor-bright incandescent pure-white and moonlight-silver energy "
            "seams along the right convex leading rim and tapering cleanly at top and bottom; "
            "subtle cool pale-silver/indigo eclipse glints shimmer across the translucent facets "
            "while faint smoky lunar-eclipse wisps dissolve leftward. Purely luminous glass/energy "
            "lattice — NO solid opaque black/grey slabs, NO characters or text."
        ),
    ),
    PolishVfxSpec(
        stem="ward_flame_phoenix_aegis",
        collection="ward",
        label="A6. Phoenix Flame Aegis (Hoa Phuong / Liet Diem)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Phoenix Flame Aegis Ward (Hoa Phuong / Liet Diem) curving CONVEXLY TO THE RIGHT "
            "(')' arc): a sweeping vertical curved energy barrier composed of incandescent "
            "stylized Song-Ming phoenix-plume fire arcs and radiant alchemical furnace-flame "
            "ribbons bowing boldly outward to the right; a blazing pure-white/ivory hot leading "
            "flame ridge arcs down the right convex edge and sweeps cleanly into graceful tapered "
            "phoenix-feather flame tips at top and bottom, with subtle warm pale-amber/gold flame "
            "highlights and glowing cinder wisps trailing leftward into pure black."
        ),
    ),
    PolishVfxSpec(
        stem="ward_earth_mountain_stele",
        collection="ward",
        label="A7. Mountain Stele Bulwark (Huyen Nhac / Son Binh)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Mountain Stele Energy Bulwark Ward (Huyen Nhac / Son Binh) curving CONVEXLY TO THE "
            "RIGHT (')' arc): a stalwart towering curved translucent energy bastion sculpted like "
            "luminous Song-Ming ink-wash mountain-ridge strata and ancient geometric carved "
            "stone-tablet relief bands (purely abstract mountain ridges and geometric key-fret "
            "lines, STRICTLY NO readable text/hanzi) bowing firmly outward to the right; an "
            "incandescent pure-white and warm champagne-ivory leading rim blazes along the right "
            "convex spine and tapers cleanly at top and bottom, with subtle pale ochre-gold glow "
            "and drifting luminous mineral-mist wisps fading leftward. Pure translucent spirit-light "
            "— NO opaque heavy stone blocks."
        ),
    ),
    PolishVfxSpec(
        stem="ward_talisman_vajra_seal",
        collection="ward",
        label="A8. Vajra Talisman Halo (Kim Cuong Phu / Phu Trao)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Vajra Talisman Halo Ward (Kim Cuong Phu / Phu Trao) curving CONVEXLY TO THE RIGHT "
            "(')' arc): a radiant vertical outer curved ward woven from interlocking concentric "
            "luminous Daoist talisman-strip energy ribbons and crisp abstract sacred geometric "
            "vajra seal-rings (STRICTLY abstract geometric chevrons, arcs, and knot lines ONLY — "
            "ZERO readable characters, ZERO hanzi, ZERO letters) bowing sharply outward to the "
            "right; an incandescent pure-white and bright pale-gold leading crescent edge gleams "
            "cleanly along the right convex rim with delicate tapered tips at top and bottom, airy "
            "and transparent so it shines cleanly as an outer stacked barrier over another ward."
        ),
    ),
    # =======================================================================
    # Collection B — 8 Signature Combat Projectiles (512x256 q=92, -> RIGHT)
    # =======================================================================
    PolishVfxSpec(
        stem="proj_thunder_hammer",
        collection="projectile",
        label="B1. Thunder Hammer (Loi Chuy)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Crackling spirit-forged celestial thunder-maul energy bolt flying STRICTLY "
            "HORIZONTALLY TO THE RIGHT: a fierce, compact translucent energy-hammer warhead "
            "forged of blinding pure-white and white-gold lightning plasma surging rightward on "
            "the right side (blunt glowing anvil-face leading right), trailing jagged branching "
            "white-gold and pale-electric lightning arcs, crackling plasma whips, and forge-sparks "
            "horizontally to the left."
        ),
    ),
    PolishVfxSpec(
        stem="proj_sword_rain_volley",
        collection="projectile",
        label="B2. Sword Rain Volley (Kiem Vu)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Sleek tight horizontal arrowhead wedge formation of 5 glowing translucent Daoist "
            "spirit-swords (jian) streaking STRICTLY HORIZONTALLY TO THE RIGHT: one leading "
            "incandescent pure-white spirit-sword tip ahead on the right flanked symmetrically by "
            "four staggered trailing luminous spirit-swords all pointing dead right, leaving crisp "
            "flowing silver-cyan calligraphic ink-light contrails and fine sword-qi sparks "
            "streaming horizontally to the left."
        ),
    ),
    PolishVfxSpec(
        stem="proj_jade_bell_wave",
        collection="projectile",
        label="B3. Jade Bell Wave (Ngoc Chung Ba)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Expanding curved golden-jade sonic resonance crescent shockwave flying STRICTLY "
            "HORIZONTALLY TO THE RIGHT: a bold incandescent white-gold and luminous jade-green "
            "leading sonic crescent bowing forward toward the right edge, followed closely by "
            "nested echoing concentric golden-jade harmonic acoustic ripples, delicate shimmering "
            "bell-tone light filaments, and soft jade mist fading horizontally to the left."
        ),
    ),
    PolishVfxSpec(
        stem="proj_lotus_petal_barrage",
        collection="projectile",
        label="B4. Lotus Petal Barrage (Lien Hoa Vu)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Graceful darting horizontal stream of luminous incandescent lotus petals and swirling "
            "spirit-leaves streaking STRICTLY HORIZONTALLY TO THE RIGHT: a tight aerodynamic "
            "spear-like flurry of glowing pearlescent white-pink and pale-jade lotus petals "
            "leading sharply to the right, followed by spiraling translucent petal ribbons, "
            "calligraphic pollen light-threads, and shimmering spirit-dew motes trailing left."
        ),
    ),
    PolishVfxSpec(
        stem="proj_ghost_lantern_orb",
        collection="projectile",
        label="B5. Ghost Lantern Orb (Quy Dang Chau)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Eerie ethereal Daoist spirit-lantern flame wisp flying STRICTLY HORIZONTALLY TO THE "
            "RIGHT on pure solid pitch-black (#000000) background: a haunting luminous pale-violet "
            "and cold jade-cyan will-o'-the-wisp energy orb glowing brightly on the right side "
            "(shaped like a sleek horizontal teardrop spirit-flame with an incandescent white-jade "
            "core and glowing violet rim), trailing long curling ethereal amethyst-and-jade energy "
            "ribbons, wispy spectral flame licks, and cold sparkling spirit-motes horizontally to "
            "the left into pure pitch-black void. STRICTLY isolated on pure #000000 black."
        ),
    ),
    PolishVfxSpec(
        stem="proj_void_rift_crescent",
        collection="projectile",
        label="B6. Void Rift Crescent (Hu Khong Nhan)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Razor-sharp spatial-fracture crescent wave slicing STRICTLY HORIZONTALLY TO THE "
            "RIGHT: a thin menacing curved dimensional blade-arc with a blinding silver-white "
            "razor leading edge bowing rightward around a narrow deep dark-violet spatial tear "
            "core, crackling with silvery-violet dimensional lightning splinters, fractured prism "
            "glints, and distorting void-qi ribbons streaming horizontally to the left."
        ),
    ),
    PolishVfxSpec(
        stem="proj_golden_talisman_fan",
        collection="projectile",
        label="B7. Golden Talisman Fan (Kim Phu Phien)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Three blazing flying Daoist cinnabar-gold spirit-talisman strips in a sleek tight "
            "horizontal staggered fan streaking STRICTLY HORIZONTALLY TO THE RIGHT: three slender "
            "glowing rectangular-tipped energy charm strips (decorated ONLY with purely abstract "
            "glowing geometric Daoist seal zigzags and dot-lines — STRICTLY ZERO readable "
            "characters, ZERO hanzi, ZERO letters) flying right with incandescent white-gold "
            "leading points and fluttering vermilion-gold ember trails streaming horizontally left."
        ),
    ),
    PolishVfxSpec(
        stem="proj_blood_dragon_fang",
        collection="projectile",
        label="B8. Blood Dragon Fang (Huyet Long Nha)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Fierce crimson-ivory spirit-energy dragon-fang slash surging STRICTLY HORIZONTALLY "
            "TO THE RIGHT: a ferocious curved fang-like crimson-and-white energy spearhead/jaw-arc "
            "lunging powerfully rightward with an incandescent bone-ivory razor leading tip on the "
            "right, enveloped in blazing scarlet-crimson qi fire and a sinuous Song-Ming sanguine "
            "ink-mist brushstroke trail with flying crimson sparks streaming horizontally left."
        ),
    ),
    # =======================================================================
    # Collection C — 6 Cinematic 4x4 Impact / Clash / KO / Shatter Flipbooks
    # =======================================================================
    PolishVfxSpec(
        stem="imp_clash_shockwave",
        collection="flipbook",
        label="C1. Grand Clash Shockwave (Giao Phong)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Mid-stage Xianxia Grand Clash collision: twin opposing luminous spirit-energy arcs "
            "(left and right) slam together at dead center, erupting into a radiant gold-white "
            "calligraphic shockwave ring and blazing radial spark spray before dissipating cleanly."
        ),
        row1_frames=(
            "Frame 1: two small opposing bright energy crescents (warm gold-white left, silver-white right) rushing inward toward center on pure #000000; "
            "Frame 2: the twin opposing arcs collide dead-center in a tight blinding pure-white compression spark; "
            "Frame 3: intense vertical collision flare with razor-sharp gold-white contact spikes shooting up and down from the meeting point; "
            "Frame 4: high-pressure gold-white clash core swelling rapidly as a crisp circular shock-ring begins to tear outward."
        ),
        row2_frames=(
            "Frame 5: explosive ignition of a radiant gold-and-white calligraphic ink-brush shockwave ring expanding symmetrically from center; "
            "Frame 6: blazing concentric gold-white shockwave crest surging outward with fierce radial streaks and bright flying sparks; "
            "Frame 7: wide incandescent clash ring flaring with sweeping Song-Ming brush-whip energy arcs and dense sparkling golden needles; "
            "Frame 8: PEAK CLIMAX — blinding gold-white Grand Clash shockwave halo at peak brilliance with dynamic calligraphic clash arcs and full radial spark spray."
        ),
        row3_frames=(
            "Frame 9: radiant expanded gold-white shockwave ring breaking into sweeping golden ink-brush crescents and showering bright sparks; "
            "Frame 10: thinning concentric golden light ripples fracturing into airy gilded arcs and streaming outward spark trails; "
            "Frame 11: scattered bright pale-gold calligraphic energy shards and curling luminous mist wisps drifting outward; "
            "Frame 12: dispersing delicate golden-ivory spark ring and soft fading radial light threads."
        ),
        row4_frames=(
            "Frame 13: dimming sparse golden-white sparks and faint pale-gold ink-mist wisps on #000000; "
            "Frame 14: tiny drifting warm gold embers softly fading on #000000; "
            "Frame 15: a few barely visible dying pale-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading gold specks."
        ),
        palette_notes=(
            "Blinding pure-white clash core, rich incandescent antique-gold and champagne-ivory "
            "calligraphic shockwave rings, crisp radial sparks on pure #000000."
        ),
    ),
    PolishVfxSpec(
        stem="imp_ko_heaven_shatter",
        collection="flipbook",
        label="C2. KO Heaven Shatter (Pha Thien Ket Lieu)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "KO Finishing Blow climax: a blinding vertical celestial Dao-seal flash slices center, "
            "expanding into shattering ink-wash storm rings, exploding luminous meridian shards, "
            "and a sweeping final ember fadeout."
        ),
        row1_frames=(
            "Frame 1: pinpoint blinding white-gold celestial spark compressing dead-center on pure #000000; "
            "Frame 2: razor-thin blinding vertical white-gold Dao-flash beam slicing straight through center with tiny abstract geometric seal halo; "
            "Frame 3: intense vertical heaven-cleaving light pillar blazing brightly as glowing concentric geometric Dao-ring cracks ignite around center; "
            "Frame 4: critical white-gold flash rupturing outward with jagged luminous meridian fracture lines radiating in all directions."
        ),
        row2_frames=(
            "Frame 5: colossal blinding vertical flash detonating into swirling luminous ink-wash storm rings and razor-sharp white-gold rays; "
            "Frame 6: violent shattering expansion blasting luminous faceted meridian shards and bright calligraphic storm-wave rings outward; "
            "Frame 7: monumental heaven-shatter blast wave with layered incandescent gold-silver storm rings and soaring crystalline meridian splinters; "
            "Frame 8: PEAK CLIMAX — cataclysmic white-gold and jade-silver Dao-shatter explosion bursting with shattering ink-wash storm rings, exploding meridian shards, and radiant starburst rays."
        ),
        row3_frames=(
            "Frame 9: sweeping outer storm-ring arcs and spinning luminous golden-silver meridian shards scattering widely; "
            "Frame 10: dramatic swirling ink-wash light ribbons and glittering fractured shards dissolving into sweeping ember trails; "
            "Frame 11: wide thinning halo of glowing pale-gold shards, airy silver storm wisps, and drifting embers; "
            "Frame 12: graceful sweeping spiral of fading golden-ivory embers and delicate silver dust."
        ),
        row4_frames=(
            "Frame 13: scattered dimming warm-gold and silver embers drifting across pure #000000; "
            "Frame 14: sparse tiny pale-gold ember specks fading softly on #000000; "
            "Frame 15: a few barely visible dying white-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying ember specks."
        ),
        palette_notes=(
            "Blinding pure-white vertical flash, sovereign antique-gold and cold jade-silver "
            "shattering meridian shards, dramatic Song-Ming ink-wash light storm brushwork on pure "
            "#000000. Purely abstract geometric Dao-ring ONLY — ZERO readable text or hanzi."
        ),
    ),
    PolishVfxSpec(
        stem="imp_ward_shatter_shards",
        collection="flipbook",
        label="C3. Ward Barrier Shatter (Pha Ho Trao)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Ward Barrier Shatter on 100% PURE SOLID PITCH-BLACK (#000000) void: a crisp glowing "
            "curved translucent jade-white crystal spirit-shield cracks with razor-bright white "
            "fracture lines, bursts outward into sharp tumbling faceted jade-crystal shards and "
            "tiny glittering sparks, clearing completely to #000000 by frame 16. STRICTLY ZERO "
            "grey/green background fog, ZERO ambient glow filling cell corners, ZERO square tiles."
        ),
        row1_frames=(
            "Frame 1: compact crisp glowing curved jade-white energy barrier arc floating centered in 100% pure #000000 black void; "
            "Frame 2: blinding pure-white impact star strikes the center of the crisp curved barrier arc, etching sharp glowing white crack lines; "
            "Frame 3: spiderweb of blinding white-jade lightning cracks splits across the compact curved energy barrier on pure #000000 black; "
            "Frame 4: curved jade-white barrier glows intensely along sharp polygonal crystal fracture seams right at the moment of rupture, surrounded by empty #000000 black."
        ),
        row2_frames=(
            "Frame 5: violent rupture blowing the curved barrier apart into crisp glowing faceted jade-crystal shards and a sharp thin white-cyan impact ring on pure #000000; "
            "Frame 6: sharp tumbling luminous translucent jade-and-ivory crystal shards flying radially outward with tiny crisp cyan sparks on pure #000000; "
            "Frame 7: PEAK CLIMAX — dazzling radial burst of razor-sharp tumbling faceted jade-crystal shards, blazing white-cyan fracture streaks, and sparkling crystal glints inside the inner 62% of the cell on pure #000000; "
            "Frame 8: expanding open ring of spinning luminous jade crystal splinters and thin delicate cyan energy filaments on pure #000000."
        ),
        row3_frames=(
            "Frame 9: tumbling jade-crystal shards separating and shrinking into smaller glittering turquoise-white splinters on pure #000000; "
            "Frame 10: dispersing small crisp crystal slivers and sparse delicate glowing turquoise sparks on pure #000000; "
            "Frame 11: sparse fading ring of tiny shimmering pale-jade crystal specks on pure #000000; "
            "Frame 12: tiny scattered glittering jade-white dust pinpoints fading gently on pure #000000."
        ),
        row4_frames=(
            "Frame 13: dimming sparse tiny pale-jade crystal glints on pure #000000; "
            "Frame 14: a handful of tiny pale celadon-white sparkles on pure #000000; "
            "Frame 15: two or three barely visible faint jade-white pinpoints on pure #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) — completely cleared."
        ),
        palette_notes=(
            "Ultra-high-contrast crisp incandescent pure-white fracture lines, sharp faceted luminous "
            "jade-emerald crystal shards, pinpoint cyan-white sparks on 100% PURE SOLID PITCH-BLACK "
            "(#000000). STRICTLY ZERO ambient green/grey fog, ZERO smoky haze filling cell corners, "
            "ZERO lit square backgrounds."
        ),
    ),
    PolishVfxSpec(
        stem="imp_talisman_detonate",
        collection="flipbook",
        label="C4. Talisman Detonation (Phu Bao No)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Daoist Talisman / Phu Bao Detonation: a glowing abstract geometric Daoist seal expands "
            "rapidly, ignites in a blazing cinnabar-gold radial star-burst with drifting glowing "
            "ash sparks, and fades cleanly."
        ),
        row1_frames=(
            "Frame 1: small crisp glowing cinnabar-gold abstract geometric Daoist octagonal seal-ring (pure geometric knots/chevrons ONLY, ZERO text) floating at center on #000000; "
            "Frame 2: glowing abstract geometric Daoist seal expanding rapidly with bright vermilion-gold energy spokes igniting outward; "
            "Frame 3: expanded incandescent cinnabar-and-gold geometric seal blazing white-hot at its center as fiery golden flame tongues curl off its rim; "
            "Frame 4: overcharged geometric seal rupturing into blinding white-gold flash rays and spiraling cinnabar ignition sparks."
        ),
        row2_frames=(
            "Frame 5: explosive ignition of a blazing cinnabar-vermilion and molten-gold radial star-burst erupting symmetrically from the shattered seal; "
            "Frame 6: fierce multi-pointed incandescent white-gold and crimson-orange radial star-burst rays tearing outward with fiery brush arcs; "
            "Frame 7: PEAK CLIMAX — magnificent blazing cinnabar-gold radial star-burst detonation surrounded by a fiery ring and dense clouds of glowing burning ash sparks; "
            "Frame 8: roaring expanded vermilion-gold fire starburst shedding curling calligraphic flame-ribbons and glittering burnt-gold ash flakes."
        ),
        row3_frames=(
            "Frame 9: radial star-burst rays fracturing into sweeping fiery orange-gold flame wisps and swirling showers of glowing glowing ash sparks; "
            "Frame 10: dispersing blazing cinnabar fire-curls and drifting luminous vermilion-gold burnt-paper ash embers; "
            "Frame 11: airy ring of glowing orange-gold ash flakes and faint warm flame trails drifting outward; "
            "Frame 12: delicate floating cloud of dimming cinnabar-red and golden ash embers."
        ),
        row4_frames=(
            "Frame 13: scattered dimming warm-amber and vermilion ash sparks drifting gently on #000000; "
            "Frame 14: sparse tiny glowing ember specks fading softly on #000000; "
            "Frame 15: a few barely visible dying red-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two microscopic fading embers."
        ),
        palette_notes=(
            "Blinding white-gold detonation core, rich Daoist cinnabar-vermilion and molten "
            "antique-gold radial star-burst flames, glowing burnt-gold ash sparks on pure #000000. "
            "STRICTLY abstract geometric seal patterns ONLY — ZERO Chinese/Vietnamese characters or text."
        ),
    ),
    PolishVfxSpec(
        stem="imp_body_martial_burst",
        collection="flipbook",
        label="C5. Body / Martial Impact (Quyen Kinh Ba)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Body / Martial Impact Burst: a tight compressed golden-amber shock-fist sphere "
            "detonates outward into heavy concentric air-pressure shock-rings and fiery "
            "ink-brush impact streaks."
        ),
        row1_frames=(
            "Frame 1: tight fiercely compressed glowing golden-amber qi sphere pulsing dead-center on pure #000000; "
            "Frame 2: dense golden-amber martial force core contracting tighter with razor-sharp inward air-pressure arcs; "
            "Frame 3: blinding white-amber compression flash cracking outward with thick dynamic fiery-gold impact spikes; "
            "Frame 4: violent kinetic detonation punching an intense glowing golden-amber pressure dome outward from center."
        ),
        row2_frames=(
            "Frame 5: heavy thick concentric golden-amber air-pressure shock-rings erupting rapidly with bold fiery ink-brush impact streaks; "
            "Frame 6: powerful layered kinetic shock-rings expanding with ferocious white-gold martial force arcs and blazing bronze-orange sparks; "
            "Frame 7: PEAK CLIMAX — thunderous Body-Martial shock-burst of heavy concentric golden-amber air-pressure shock-rings, slashing fiery ink-brush impact streaks, and incandescent sparks; "
            "Frame 8: massive rolling golden-amber kinetic pressure wave breaking into sweeping martial brushstroke crescents and flying fiery grit sparks."
        ),
        row3_frames=(
            "Frame 9: expanding thick amber-gold shock-rings thinning into swirling fiery-ochre ink-brush arcs and bright spark showers; "
            "Frame 10: dispersing warm golden kinetic wind-ribbons and bold trailing fiery brush strokes; "
            "Frame 11: fading outer air-pressure wisps and drifting bronze-gold impact embers; "
            "Frame 12: delicate dispersing pale-amber wind-mist arcs and dimming golden sparks."
        ),
        row4_frames=(
            "Frame 13: scattered dimming golden-amber sparks and faint warm dust wisps on #000000; "
            "Frame 14: sparse tiny ochre-gold kinetic embers drifting outward on #000000; "
            "Frame 15: a few barely visible faint warm-amber pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying golden pinpoints."
        ),
        palette_notes=(
            "Incandescent white-gold kinetic core, heavy burnished golden-amber and fiery "
            "bronze-ochre concentric air-pressure shock-rings, bold Song-Ming martial ink-brush "
            "impact streaks on pure #000000."
        ),
    ),
    PolishVfxSpec(
        stem="imp_poison_blight_bloom",
        collection="flipbook",
        label="C6. Poison / Blight Bloom (Doc Chuong No)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Poison / Blight / Wood Canker Bloom on 100% PURE SOLID PITCH-BLACK (#000000) void: "
            "a tight coiled emerald-jade venom spark bursts into sharp calligraphic spiraling "
            "toxic ink-whip tendrils, crisp glowing chartreuse spore sparks, and thin curling "
            "emerald rings, fading cleanly to #000000. STRICTLY ZERO green background haze, ZERO "
            "ambient green fog filling corners, ZERO lit square tiles."
        ),
        row1_frames=(
            "Frame 1: tiny tightly coiled incandescent lime-emerald energy knot centered in 100% pure #000000 black void; "
            "Frame 2: small twisting spiral of crisp glowing emerald-jade calligraphic venom filaments tightening at center on pure #000000; "
            "Frame 3: volatile emerald-and-chartreuse venom core bristling with tiny sharp glowing thorn-sparks and coiling whip-tendrils on pure #000000; "
            "Frame 4: venomous core flashes bright chartreuse-white as crisp emerald calligraphic ink-tendrils lash radially outward on pure #000000."
        ),
        row2_frames=(
            "Frame 5: sharp calligraphic bloom of swirling luminous emerald-jade ink-whip tendrils and a thin bright lime spiral ring inside the inner 58% of the cell on pure #000000; "
            "Frame 6: dynamic radial pinwheel of razor-crisp curling jade-emerald toxic brush tendrils, glowing venomous thorn-arcs, and bright pinpoint chartreuse spore sparks on pure #000000; "
            "Frame 7: PEAK CLIMAX — vivid radiant emerald-jade poison blight starburst of crisp swirling toxic calligraphic ink tendrils, sharp luminous chartreuse spore motes, and a thin broken jade ring floating cleanly in pure #000000 void; "
            "Frame 8: opening spiral of luminous emerald whip-ribbons, bright scattered lime spore sparks, and crisp curling calligraphic blight arcs on pure #000000."
        ),
        row3_frames=(
            "Frame 9: swirling emerald calligraphic tendrils breaking into thin separated jade-green brush arcs and glittering chartreuse spore sparks on pure #000000; "
            "Frame 10: dispersing delicate emerald-chartreuse crescent ribbons and tiny floating glowing spore pinpoints on pure #000000; "
            "Frame 11: sparse fading emerald filament curls and twinkling lime-jade spore dots on pure #000000; "
            "Frame 12: sparse dimming chartreuse-emerald spore sparks drifting cleanly on pure #000000."
        ),
        row4_frames=(
            "Frame 13: dimming scattered tiny chartreuse-jade spore pinpoints on pure #000000; "
            "Frame 14: a handful of tiny pale-emerald spark dots on pure #000000; "
            "Frame 15: two or three barely visible faint emerald pinpoints on pure #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) — completely cleared."
        ),
        palette_notes=(
            "Ultra-high-contrast incandescent pale chartreuse-white core, razor-crisp luminous "
            "emerald-jade calligraphic ink-whip tendrils, pinpoint bioluminescent lime spore sparks "
            "floating on 100% PURE SOLID PITCH-BLACK (#000000). STRICTLY ZERO ambient green fog, "
            "ZERO green background tint, ZERO cloudy haze reaching cell edges or corners."
        ),
    ),
)


# ---------------------------------------------------------------------------
# OpenAI Auth, RPM Pacing, Retry/Backoff (Stdlib urllib ONLY — ZERO Gemini)
# ---------------------------------------------------------------------------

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
            + random.uniform(0.15, 0.50)
        )
    if wait_sec > 0.0:
        time.sleep(wait_sec)


def build_prompt(spec: PolishVfxSpec) -> str:
    """Assemble the complete OpenAI generation prompt for one Combat Polish VFX asset."""
    if spec.collection == "ward":
        return f"{WARD_STYLE_HEADER}\n\nWARD MOTIF:\n{spec.motif_prompt}"
    if spec.collection == "projectile":
        return f"{PROJECTILE_STYLE_HEADER}\n\nPROJECTILE MOTIF:\n{spec.motif_prompt}"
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
    spec: PolishVfxSpec,
    api_key: str,
    model_name: str,
    quality: str,
    max_api_attempts: int = 8,
) -> tuple[bytes, str, str]:
    """Call OpenAI images/generations with size/model fallback and transient backoff."""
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
                    f"[{spec.stem}] Size '{active_size}' rejected; "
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
# Deterministic Post-Processing & Seam Verification
# ---------------------------------------------------------------------------

def _rgb_to_luma(arr: np.ndarray) -> np.ndarray:
    return 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]


def _clean_black_pedestal(arr: np.ndarray, floor: float = PEDESTAL_FLOOR) -> np.ndarray:
    """Apply `max(0, px - floor)` black-floor pedestal cleanup and rescale cleanly to [0, 255]."""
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


def _build_edge_feather_mask(
    height: int,
    width: int,
    frac: float,
    zero_margin: float,
) -> np.ndarray:
    """Build smooth 2D edge feather mask with hard-zero outermost margin -> guaranteed 0 borders."""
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
    """Return the maximum RGB channel value across all 4 single-pixel outer borders."""
    return int(
        max(
            arr_u8[0, :, :].max(),
            arr_u8[-1, :, :].max(),
            arr_u8[:, 0, :].max(),
            arr_u8[:, -1, :].max(),
        )
    )


def _measure_flipbook_cell_border_rgb(arr_u8: np.ndarray) -> int:
    """Return the maximum RGB value across the 1px outer perimeter of all 16 256x256 cells."""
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


def postprocess_projectile(
    raw_img: Image.Image,
    flip_horizontal: bool = False,
) -> tuple[Image.Image, dict[str, Any]]:
    """Frame luminous projectile continuously into 512x256 RGB on pure #000000 (-> RIGHT)."""
    src = raw_img.convert("RGB")
    if flip_horizontal:
        src = src.transpose(Image.Transpose.FLIP_LEFT_RIGHT)

    raw_arr = np.asarray(src, dtype=np.float32)
    cleaned_arr = _clean_black_pedestal(raw_arr, PEDESTAL_FLOOR)
    luma = _rgb_to_luma(cleaned_arr)
    x0, y0, x1, y1 = _find_luminous_bbox(luma, LUMA_CROP_THRESHOLD)
    cw = max(1, x1 - x0)
    ch = max(1, y1 - y0)

    max_tw = int(round(PROJ_WIDTH * 0.74))
    max_th = int(round(PROJ_HEIGHT * 0.76))
    scale = min(max_tw / cw, max_th / ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))

    tip_right_x = int(round(PROJ_WIDTH * 0.85))
    paste_x = max(int(round(PROJ_WIDTH * 0.09)), tip_right_x - nw)
    if paste_x + nw > int(round(PROJ_WIDTH * 0.89)):
        paste_x = int(round(PROJ_WIDTH * 0.89)) - nw
    paste_y = (PROJ_HEIGHT - nh) // 2

    sx0 = int(round(x0 - paste_x / scale))
    sy0 = int(round(y0 - paste_y / scale))
    sx1 = int(round(x0 + (PROJ_WIDTH - paste_x) / scale))
    sy1 = int(round(y0 + (PROJ_HEIGHT - paste_y) / scale))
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

    canvas = win_canvas.resize((PROJ_WIDTH, PROJ_HEIGHT), Image.Resampling.LANCZOS)
    out_arr = np.asarray(canvas, dtype=np.float32)
    mask = _build_edge_feather_mask(
        PROJ_HEIGHT,
        PROJ_WIDTH,
        frac=PROJ_FEATHER_FRAC,
        zero_margin=PROJ_ZERO_MARGIN_PX,
    )
    out_arr = out_arr * mask[:, :, None]
    out_u8 = np.clip(np.rint(out_arr), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")

    metrics = {
        "src_size": [src.width, src.height],
        "crop_bbox": [x0, y0, x1, y1],
        "left_pct": round(100.0 * paste_x / PROJ_WIDTH, 1),
        "right_pct": round(100.0 * (paste_x + nw) / PROJ_WIDTH, 1),
        "max_outer_border_rgb": _measure_outer_border_rgb(out_u8),
        "max_cell_border_rgb": _measure_outer_border_rgb(out_u8),
        "mean_luma": round(float(_rgb_to_luma(out_arr).mean()), 2),
        "flipped_h": flip_horizontal,
    }
    return final_img, metrics


def _clean_cell_adaptive_pedestal(
    cell: np.ndarray,
    base_floor: float = PEDESTAL_FLOOR,
) -> np.ndarray:
    """Remove per-cell ambient tint/pedestal measured from the 4 outer corners of a flipbook cell.

    For already-black cells (corners near 0), this reduces identically to `max(0, px - base_floor)`
    rescaled to [0, 255]. For cells with an elevated ambient haze floor (e.g. greenish/greyish
    square cell backdrop), it subtracts the per-channel 95th-percentile corner floor plus a small
    safety margin so every cell sits cleanly in pure `#000000` void with zero visible square box.
    """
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
    # Also sample outer 12px border strip p90 to catch soft vignette haze along edges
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
    # Only engage adaptive lift above base_floor when corners are genuinely hazy (> 6.0)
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


def _save_webp_zero_border(
    final_img: Image.Image,
    out_path: Path,
    quality: int,
    is_flipbook: bool,
) -> None:
    """Save RGB WebP preferring method=6, falling back if VP8 loop-filter bleeds onto border."""
    best_bytes: bytes | None = None
    best_worst = 999
    for meth in (6, 4, 2, 0):
        buf = io.BytesIO()
        final_img.save(buf, format="WEBP", quality=quality, method=meth)
        data = buf.getvalue()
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


def measure_saved_webp(path: Path, collection: str) -> dict[str, Any]:
    """Read back a saved WebP and measure dimensions, byte size, borders, and luminance."""
    img = Image.open(path).convert("RGB")
    arr_u8 = np.asarray(img, dtype=np.uint8)
    arr_f32 = arr_u8.astype(np.float32)
    outer_b = _measure_outer_border_rgb(arr_u8)
    cell_b = _measure_flipbook_cell_border_rgb(arr_u8) if collection == "flipbook" else outer_b
    st: dict[str, Any] = {
        "width": img.width,
        "height": img.height,
        "bytes": path.stat().st_size,
        "size_kb": round(path.stat().st_size / 1024.0, 2),
        "max_border_rgb": outer_b,
        "max_cell_border_rgb": cell_b,
        "mean_luma": round(float(_rgb_to_luma(arr_f32).mean()), 2),
    }
    if collection == "ward":
        st["arc_cx_pct"] = _measure_arc_x_center_pct(arr_f32)
    return st


def process_one(
    spec: PolishVfxSpec,
    api_key: str,
    model_name: str,
    quality: str,
    rebuild_only: bool,
    force_regen: bool,
    flip_horizontal: bool,
) -> dict[str, Any]:
    """Generate (or reuse cached raw PNG), post-process, and save one WebP asset."""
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
        raw_img = Image.open(spec.raw_path).convert("RGB")
        size_used = f"{raw_img.width}x{raw_img.height}"
        status = "rebuilt" if rebuild_only else "cached_raw"
    else:
        raw_bytes, model_used, size_used = generate_openai_image_with_backoff(
            spec=spec,
            api_key=api_key,
            model_name=model_name,
            quality=quality,
        )
        raw_img = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
        raw_img.save(spec.raw_path, format="PNG")
        status = "generated"

    if spec.collection == "ward":
        final_img, pp_metrics = postprocess_ward(raw_img, flip_horizontal=flip_horizontal)
        webp_q = WARD_WEBP_QUALITY
        is_flip = False
    elif spec.collection == "projectile":
        final_img, pp_metrics = postprocess_projectile(raw_img, flip_horizontal=flip_horizontal)
        webp_q = PROJ_WEBP_QUALITY
        is_flip = False
    else:
        final_img, pp_metrics = postprocess_flipbook_4x4(raw_img)
        webp_q = FLIPBOOK_WEBP_QUALITY
        is_flip = True

    _save_webp_zero_border(final_img, spec.output_path, quality=webp_q, is_flipbook=is_flip)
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


def build_wards_contact_sheet(
    specs: tuple[PolishVfxSpec, ...] = ASSETS_22,
    out_path: Path = SHEET_WARDS_PATH,
) -> Path:
    """Build `polish_wards_sheet.png`: 4x2 grid of all 8 painted ward barriers."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    ward_specs = [s for s in specs if s.collection == "ward"]
    font_title, font_label, font_sub = _load_fonts()

    cols, rows = 4, 2
    tile_w, tile_h = 320, 426  # exact 512:682 aspect
    label_h = 38
    gap_x, gap_y = 20, 22
    pad = 24
    title_h = 48

    canvas_w = pad * 2 + cols * tile_w + (cols - 1) * gap_x
    canvas_h = title_h + pad + rows * (label_h + tile_h) + (rows - 1) * gap_y + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (6, 7, 10))
    draw = ImageDraw.Draw(sheet)
    draw.text(
        (pad, 14),
        "Collection A — 8 Painted School & Element Ward Barriers (512x682 RGB WebP q=94, Convex ')' Right)",
        fill=(248, 244, 232),
        font=font_title,
    )

    for idx, spec in enumerate(ward_specs):
        r, c = divmod(idx, cols)
        x = pad + c * (tile_w + gap_x)
        y_label = title_h + pad + r * (label_h + tile_h + gap_y)
        y_tile = y_label + label_h

        draw.text((x, y_label), f"{idx + 1}. {spec.stem}", fill=(255, 255, 255), font=font_label)
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path, "ward")
            meta = (
                f"{st['width']}x{st['height']} {st['size_kb']:.1f}KB | "
                f"b={st['max_border_rgb']} | arcX={st.get('arc_cx_pct', '?')}% | "
                f"luma={st['mean_luma']:.1f}"
            )
            draw.text((x, y_label + 19), meta, fill=(172, 192, 214), font=font_sub)
            scaled = img.resize((tile_w, tile_h), Image.Resampling.LANCZOS)
            sheet.paste(scaled, (x, y_tile))
            draw.rectangle(
                [x - 1, y_tile - 1, x + tile_w, y_tile + tile_h],
                outline=(68, 74, 88),
                width=1,
            )
            # Subtle bottom ticks marking 55%..72% target right-convex band
            for frac in (0.55, 0.72):
                tx = x + int(round(tile_w * frac))
                draw.line(
                    [(tx, y_tile + tile_h + 2), (tx, y_tile + tile_h + 7)],
                    fill=(130, 145, 168),
                    width=1,
                )
        else:
            draw.rectangle(
                [x, y_tile, x + tile_w - 1, y_tile + tile_h - 1],
                fill=(40, 12, 12),
                outline=(180, 60, 60),
            )
            draw.text((x + 16, y_tile + tile_h // 2), "MISSING", fill=(255, 120, 120), font=font_label)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def build_projectiles_contact_sheet(
    specs: tuple[PolishVfxSpec, ...] = ASSETS_22,
    out_path: Path = SHEET_PROJECTILES_PATH,
) -> Path:
    """Build `polish_projectiles_sheet.png`: 4x2 grid of all 8 signature combat projectiles."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    proj_specs = [s for s in specs if s.collection == "projectile"]
    font_title, font_label, font_sub = _load_fonts()

    cols, rows = 4, 2
    tile_w, tile_h = 384, 192  # exact 2:1 aspect
    label_h = 38
    gap_x, gap_y = 18, 22
    pad = 24
    title_h = 48

    canvas_w = pad * 2 + cols * tile_w + (cols - 1) * gap_x
    canvas_h = title_h + pad + rows * (label_h + tile_h) + (rows - 1) * gap_y + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (6, 7, 10))
    draw = ImageDraw.Draw(sheet)
    draw.text(
        (pad, 14),
        "Collection B — 8 Signature Combat Projectiles (512x256 RGB WebP q=92, Flying Strictly -> RIGHT)",
        fill=(248, 244, 232),
        font=font_title,
    )

    for idx, spec in enumerate(proj_specs):
        r, c = divmod(idx, cols)
        x = pad + c * (tile_w + gap_x)
        y_label = title_h + pad + r * (label_h + tile_h + gap_y)
        y_tile = y_label + label_h

        draw.text((x, y_label), f"{idx + 1}. {spec.stem}", fill=(255, 255, 255), font=font_label)
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path, "projectile")
            meta = (
                f"{st['width']}x{st['height']} {st['size_kb']:.1f}KB | "
                f"b={st['max_border_rgb']} | luma={st['mean_luma']:.1f}"
            )
            draw.text((x, y_label + 19), meta, fill=(172, 192, 214), font=font_sub)
            scaled = img.resize((tile_w, tile_h), Image.Resampling.LANCZOS)
            sheet.paste(scaled, (x, y_tile))
            draw.rectangle(
                [x - 1, y_tile - 1, x + tile_w, y_tile + tile_h],
                outline=(68, 74, 88),
                width=1,
            )
        else:
            draw.rectangle(
                [x, y_tile, x + tile_w - 1, y_tile + tile_h - 1],
                fill=(40, 12, 12),
                outline=(180, 60, 60),
            )
            draw.text((x + 16, y_tile + tile_h // 2), "MISSING", fill=(255, 120, 120), font=font_label)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def _extract_cell_image(sheet_img: Image.Image, frame_1based: int) -> Image.Image:
    idx = frame_1based - 1
    r, c = divmod(idx, GRID_COLS)
    cw = sheet_img.width // GRID_COLS
    ch = sheet_img.height // GRID_ROWS
    return sheet_img.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))


def build_flipbooks_contact_sheet(
    specs: tuple[PolishVfxSpec, ...] = ASSETS_22,
    out_path: Path = SHEET_FLIPBOOKS_PATH,
) -> Path:
    """Build `polish_flipbooks_sheet.png`: frames 4, 8, 12 + full 4x4 grid of all 6 flipbooks."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    flip_specs = [s for s in specs if s.collection == "flipbook"]
    font_title, font_label, font_sub = _load_fonts()

    # 2 columns x 3 rows; each card displays [F4 | F8 | F12 | Full 4x4] at 192x192 each
    cols, rows = 2, 3
    panel_sz = 192
    card_w = panel_sz * 4 + 8  # small 8px gap before Full 4x4 overview
    card_h = panel_sz
    label_h = 38
    gap_x, gap_y = 26, 22
    pad = 24
    title_h = 48

    canvas_w = pad * 2 + cols * card_w + (cols - 1) * gap_x
    canvas_h = title_h + pad + rows * (label_h + card_h) + (rows - 1) * gap_y + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (6, 7, 10))
    draw = ImageDraw.Draw(sheet)
    draw.text(
        (pad, 14),
        "Collection C — 6 Cinematic 4x4 Flipbooks (1024x1024 RGB WebP q=90 | Sampled F4, F8, F12 + Full 4x4)",
        fill=(248, 244, 232),
        font=font_title,
    )

    for idx, spec in enumerate(flip_specs):
        r, c = divmod(idx, cols)
        x = pad + c * (card_w + gap_x)
        y_label = title_h + pad + r * (label_h + card_h + gap_y)
        y_strip = y_label + label_h

        draw.text((x, y_label), f"{idx + 1}. {spec.stem}", fill=(255, 255, 255), font=font_label)
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path, "flipbook")
            meta = (
                f"{st['width']}x{st['height']} {st['size_kb']:.1f}KB | "
                f"outB={st['max_border_rgb']} cellB={st['max_cell_border_rgb']} | "
                f"luma={st['mean_luma']:.1f}"
            )
            draw.text((x, y_label + 19), meta, fill=(172, 192, 214), font=font_sub)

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
    p1 = build_wards_contact_sheet(ASSETS_22, SHEET_WARDS_PATH)
    p2 = build_projectiles_contact_sheet(ASSETS_22, SHEET_PROJECTILES_PATH)
    p3 = build_flipbooks_contact_sheet(ASSETS_22, SHEET_FLIPBOOKS_PATH)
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
    print(f"Combat Polish VFX Plan — {len(ASSETS_22)} assets | model={OPENAI_PRIMARY_MODEL} | quality={OPENAI_DEFAULT_QUALITY}")
    print(f"Raw cache dir : {RAW_DIR}")
    print(f"Contact sheets: {SHEET_WARDS_PATH}, {SHEET_PROJECTILES_PATH}, {SHEET_FLIPBOOKS_PATH}\n")
    for idx, spec in enumerate(ASSETS_22, start=1):
        out_dims = (
            f"{WARD_WIDTH}x{WARD_HEIGHT} q={WARD_WEBP_QUALITY}"
            if spec.collection == "ward"
            else (
                f"{PROJ_WIDTH}x{PROJ_HEIGHT} q={PROJ_WEBP_QUALITY}"
                if spec.collection == "projectile"
                else f"{FLIPBOOK_SIZE}x{FLIPBOOK_SIZE} q={FLIPBOOK_WEBP_QUALITY}"
            )
        )
        raw_flag = "RAW_CACHED" if spec.raw_path.exists() else "NEEDS_GEN "
        out_flag = "WEBP_OK" if spec.output_path.exists() else "MISSING"
        rel_out = spec.output_path.relative_to(REPO_ROOT).as_posix()
        print(
            f"  {idx:02d}. [{spec.collection:10s}] {spec.stem:28s} | api={spec.api_size:9s} -> "
            f"{out_dims:14s} | {raw_flag} | {out_flag:7s} | {rel_out}"
        )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate 22 additive-ready Xianxia Combat Polish VFX assets via OpenAI ONLY."
    )
    parser.add_argument(
        "--plan",
        action="store_true",
        help="Print the 22-asset generation plan and cache status without making API calls.",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=4,
        help="Concurrent OpenAI generation workers (default: 4).",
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
        help="Optional stem(s) to flip horizontally during ward/projectile post-processing.",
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

    known_stems = {s.stem for s in ASSETS_22}
    only_stems = _parse_id_list(args.only)
    flip_stems = _parse_id_list(args.flip_h)

    unknown = sorted((only_stems | flip_stems) - known_stems)
    if unknown:
        print(f"Unknown asset stem(s): {', '.join(unknown)}", file=sys.stderr)
        return 2

    target_specs = [s for s in ASSETS_22 if not only_stems or s.stem in only_stems]
    # When --only is passed (without --rebuild-only), force fresh regeneration of those stems
    # so single-asset rerolls overwrite cached raw PNGs cleanly.
    force_regen = bool(only_stems) and not bool(args.rebuild_only)

    needs_api = (not args.rebuild_only) and any(
        force_regen or (not s.raw_path.exists()) for s in target_specs
    )
    api_key = read_openai_api_key() if needs_api else ""

    print(
        f"Combat Polish VFX Generator (OpenAI ONLY): {len(target_specs)}/{len(ASSETS_22)} asset(s) | "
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
                extra = f"arcX={res['arc_cx_pct']}%" if "arc_cx_pct" in res else ""
                print(
                    f"[{res['status'].upper():10s}] {spec.stem:28s} | "
                    f"model={res['model_used']} ({res['size_used']}) | "
                    f"{res['width']:4d}x{res['height']:<4d} | {res['bytes']:7d} B ({res['size_kb']:6.2f} KB) | "
                    f"outB={res['max_border_rgb']} cellB={res['max_cell_border_rgb']} | "
                    f"luma={res['mean_luma']:5.2f} {extra} | {res['elapsed_sec']}s",
                    flush=True,
                )
            except Exception as exc:
                errors.append((spec.stem, str(exc)))
                print(f"[ERROR     ] {spec.stem:28s} | {exc}", file=sys.stderr, flush=True)

    p1, p2, p3 = build_all_contact_sheets()
    print(f"\nContact sheets written:", flush=True)
    print(f"  Wards      : {p1}", flush=True)
    print(f"  Projectiles: {p2}", flush=True)
    print(f"  Flipbooks  : {p3}", flush=True)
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
