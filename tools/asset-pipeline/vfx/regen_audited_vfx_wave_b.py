#!/usr/bin/env python3
"""Regenerate 20 High-Priority Audited T3 Flipbooks (Regen Wave B) via OpenAI ONLY.

Uses OpenAI `gpt-image-2.6-sunburst` (`quality="medium"`, text-only
`POST /v1/images/generations` at `1024x1024`, NEVER `/v1/images/edits` with square icon
cards, ZERO Google/Gemini API calls).

Post-processing matches `gen_combat_polish_vfx_openai.py`:
  - Per-cell adaptive corner-floor pedestal subtraction (`PEDESTAL_FLOOR = 8.0`)
  - 16px VP8 macroblock zero-margin + 12% smooth edge feather
    (`FLIPBOOK_CELL_ZERO_PX = 16.0`, `FLIPBOOK_FEATHER_FRAC = 0.12`)
  - Zero-border verified RGB WebP (`q=90`) guaranteeing `outB == 0` and `cellB == 0`

Raw PNGs are cached under:
  `build/vfx-sfx-staging/vfx_regen_b/raw/<stem>.png`
Contact sheets are written under:
  `build/vfx-sfx-staging/vfx_regen_b/wave_b_flipbooks_1.png` (items 1-10)
  `build/vfx-sfx-staging/vfx_regen_b/wave_b_flipbooks_2.png` (items 11-20)

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/regen_audited_vfx_wave_b.py --plan
  python -I tools/asset-pipeline/vfx/regen_audited_vfx_wave_b.py --workers 2
  python -I tools/asset-pipeline/vfx/regen_audited_vfx_wave_b.py --only t3_ambush-talisman
  python -I tools/asset-pipeline/vfx/regen_audited_vfx_wave_b.py --rebuild-only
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
FLIPBOOKS_DIR = REPO_ROOT / "assets" / "vfx" / "flipbooks"

STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "vfx_regen_b"
RAW_DIR = STAGING_DIR / "raw"
METRICS_PATH = STAGING_DIR / "metrics.json"
SHEET_1_PATH = STAGING_DIR / "wave_b_flipbooks_1.png"
SHEET_2_PATH = STAGING_DIR / "wave_b_flipbooks_2.png"

OPENAI_GENERATIONS_URL = "https://api.openai.com/v1/images/generations"
OPENAI_PRIMARY_MODEL = "gpt-image-2.6-sunburst"
OPENAI_FALLBACK_MODEL = "gpt-image-2"
OPENAI_DEFAULT_QUALITY = "medium"
OPENAI_SQUARE_SIZE = "1024x1024"
OPENAI_MIN_REQUEST_INTERVAL_SEC = 1.4

# Post-processing target specs (exact match to gen_combat_polish_vfx_openai.py)
GRID_COLS = 4
GRID_ROWS = 4
CELL_SIZE = 256
FLIPBOOK_SIZE = CELL_SIZE * GRID_COLS  # 1024x1024
FLIPBOOK_WEBP_QUALITY = 90
FLIPBOOK_FEATHER_FRAC = 0.12
FLIPBOOK_CELL_ZERO_PX = 16.0
PEDESTAL_FLOOR = 8.0

_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0


@dataclass(frozen=True)
class WaveBFlipbookSpec:
    """Specification for one Wave B T3 4x4 flipbook VFX texture."""

    index: int
    stem: str
    art_id: str
    element: str
    label: str
    motif_prompt: str
    row1_frames: str
    row2_frames: str
    row3_frames: str
    row4_frames: str
    palette_notes: str

    @property
    def output_path(self) -> Path:
        return FLIPBOOKS_DIR / f"{self.stem}.webp"

    @property
    def raw_path(self) -> Path:
        return RAW_DIR / f"{self.stem}.png"


# ---------------------------------------------------------------------------
# Strict Flipbook Style Header (Zero Box-Clip, Zero Gridlines, Zero Text)
# ---------------------------------------------------------------------------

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
    "continuous seamless #000000 void with NEVER a visible square tile, lit box, icon card, "
    "or rectangular cell boundary! "
    "ABSOLUTE NO-CHROME RULES: STRICTLY ZERO white/gray/colored grid lines, ZERO divider bars, "
    "ZERO cell boxes, ZERO square cards or rounded icon panels, ZERO frames, ZERO checkerboard, "
    "ZERO numbers, ZERO labels, ZERO captions, ZERO arrows, ZERO Chinese/Vietnamese/English "
    "text, hanzi, or letters, ZERO watermarks, ZERO human faces or full human characters. "
    "CAMERA & STRICT INNER-62% CELL CONTAINMENT: Fixed locked centered camera across all 16 cells. "
    "Keep EVERY animation frame compact and centered strictly inside the inner 62% of its "
    "invisible equal 1/4 x 1/4 square cell with a WIDE completely empty pure #000000 pitch-black "
    "margin on ALL FOUR SIDES and ALL FOUR CORNERS of every cell so NO glow, ring, beam, rain "
    "streak, wingtip, lightning bolt, shard, tendril, or spark EVER touches or clips a cell edge. "
    "COHESIVE 16-FRAME ANIMATION ARC (NO MOTIF TELEPORTING): Maintain ONE continuous evolving "
    "visual subject from Frame 1 to Frame 16 — NEVER swap to a different unrelated object "
    "mid-sequence and NEVER repeat identical static clipart frames! Read strictly left-to-right, "
    "top-to-bottom: Row 1 (Frames 1-4) small gather/ignition from dark void; Row 2 (Frames 5-8) "
    "dynamic surge building smoothly to Frame 8 PEAK SPECTACLE; Row 3 (Frames 9-12) energetic "
    "outward expansion, shattering/recoil & graceful fallout; Row 4 (Frames 13-16) smooth "
    "dissipation fading completely clean to 99-100% pure #000000 pitch-black by Frame 16. "
    "HIGH-CONTRAST LUMINOUS BRUSHWORK: Vivid self-illuminated incandescent pure-white/bright "
    "cores with rich elemental color saturation and crisp painterly Song-Ming brushstrokes."
)


# ---------------------------------------------------------------------------
# Exact 20 Target Flipbooks (Regen Wave B)
# ---------------------------------------------------------------------------

WAVE_B_SPECS: tuple[WaveBFlipbookSpec, ...] = (
    # 1. t3_ambush-talisman
    WaveBFlipbookSpec(
        index=1,
        stem="t3_ambush-talisman",
        art_id="ambush-talisman",
        element="phys",
        label="01. Ambush Talisman (Cinnabar-Gold Seal Trap)",
        motif_prompt=(
            "Hidden cinnabar-gold Daoist talisman trap igniting into an explosive radial seal "
            "ambush burst on pure #000000 void: slender luminous cinnabar-gold talisman slips "
            "and purely abstract geometric Daoist seal rings (geometric chevrons, knots, and "
            "broken hex-lines ONLY — STRICTLY ZERO readable characters, hanzi, or text) snap "
            "open from hiding and detonate into a fierce vermilion-gold starburst and glowing "
            "paper-ash embers."
        ),
        row1_frames=(
            "Frame 1: tiny dormant glowing cinnabar-red ambush pinpoint spark concealed in pure #000000; "
            "Frame 2: small compact abstract geometric cinnabar-gold Daoist trap sigil snapping into view at center; "
            "Frame 3: five slender luminous cinnabar-gold talisman strips fanning swiftly outward in a tight compact ring around the geometric seal (strictly inside inner 55%); "
            "Frame 4: all five glowing talisman strips and the geometric seal blazing incandescent white-gold as fiery trigger threads lock tight."
        ),
        row2_frames=(
            "Frame 5: sudden ambush ignition blasting the talisman ring open with jagged vermilion-gold flash spikes; "
            "Frame 6: fierce expanding cinnabar-red and molten-gold radial seal ambush ring shooting razor-sharp geometric energy rays outward; "
            "Frame 7: roaring concentric cinnabar-gold shockwave with swirling burning talisman-ash streaks and blazing amber flares; "
            "Frame 8: PEAK SPECTACLE — blinding white-gold and vermilion-cinnabar explosive radial seal ambush detonation with crisp geometric starburst spikes and dense golden ash sparks strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: explosive cinnabar-gold starburst fracturing into sweeping fiery calligraphic ribbons and flying luminous ash flakes; "
            "Frame 10: dispersing curved vermilion flame wisps and glowing golden-cinnabar talisman cinder fragments; "
            "Frame 11: thinning airy halo of glowing burnt-gold paper-ash sparks and fading crimson threads; "
            "Frame 12: delicate floating ring of dimming cinnabar-amber ash embers on pure #000000."
        ),
        row4_frames=(
            "Frame 13: scattered dimming warm gold and cinnabar ash sparks drifting cleanly on #000000; "
            "Frame 14: sparse tiny glowing ember specks fading softly on #000000; "
            "Frame 15: two or three faint dying gold-red pinpoints on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Blinding white-gold ignition core, rich Daoist cinnabar-vermilion and molten antique-gold "
            "abstract geometric seal lines and ash sparks on pure #000000. STRICTLY ZERO text, ZERO "
            "hanzi, ZERO square cards."
        ),
    ),
    # 2. t3_eclipse-heaven-light-slash
    WaveBFlipbookSpec(
        index=2,
        stem="t3_eclipse-heaven-light-slash",
        art_id="eclipse-heaven-light-slash",
        element="chaos",
        label="02. Eclipse Heaven-Light Slash (Solar-Gold & Obsidian)",
        motif_prompt=(
            "Twin-tone blinding solar-gold and obsidian-eclipse colossal crescent sword slash "
            "splitting the dark on pure #000000 void: a dark-violet obsidian solar eclipse corona "
            "is violently cleaved diagonally by a blazing incandescent solar-gold crescent sword "
            "arc, splitting into twin radiant gold-and-violet crescent halves and golden starlight sparks."
        ),
        row1_frames=(
            "Frame 1: faint narrow violet-gold eclipse arc glimmering quietly at center in pure #000000; "
            "Frame 2: compact obsidian-indigo eclipse ring igniting a razor-thin incandescent solar-gold corona rim; "
            "Frame 3: intense golden-white sword-light flash compressing at the upper-right rim of the dark eclipse ring; "
            "Frame 4: blistering solar-gold blade gleam beginning to slice diagonally across the dark obsidian-violet eclipse halo."
        ),
        row2_frames=(
            "Frame 5: colossal twin-tone blinding solar-gold and deep amethyst-violet crescent sword slash tearing halfway across center; "
            "Frame 6: sweeping giant diagonal solar-gold crescent cut cleaving cleanly through the obsidian eclipse corona with blazing light-rays; "
            "Frame 7: cleaved eclipse halves parting sharply as twin blazing gold-and-violet shockwave crescents surge outward; "
            "Frame 8: PEAK SPECTACLE — monumental twin-tone blinding solar-gold and obsidian-violet colossal crescent sword slash splitting the dark with radiant starlight flare and golden sparks inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: wide sweeping solar-gold slash arc unwinding into luminous gold and deep-violet ink-brush crescents; "
            "Frame 10: twin separating gold-and-amethyst eclipse arcs thinning into sharp calligraphic sword-light ribbons; "
            "Frame 11: dispersing glittering solar-gold sparks and wisps of cold violet eclipse mist; "
            "Frame 12: delicate fading diagonal ribbon of pale champagne-gold and lavender stardust."
        ),
        row4_frames=(
            "Frame 13: sparse dimming pale-gold and violet starlight specks drifting on pure #000000; "
            "Frame 14: tiny fading golden spark pinpoints on #000000; "
            "Frame 15: two or three barely visible dying solar-gold specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Blinding incandescent pure-white and solar-gold crescent blade edge contrasted sharply "
            "against rich deep obsidian-amethyst and dark violet eclipse corona on pure #000000."
        ),
    ),
    # 3. t3_penumbra-mirror-ward
    WaveBFlipbookSpec(
        index=3,
        stem="t3_penumbra-mirror-ward",
        art_id="penumbra-mirror-ward",
        element="chaos",
        label="03. Penumbra Mirror Ward (Silver-Violet Half-Shadow Mirror)",
        motif_prompt=(
            "Luminous silver-violet half-shadow Daoist mirror ring manifesting, reflecting a "
            "radiant counter-beam, and dissolving on pure #000000 void: a sleek split-luminance "
            "circular silver-white and amethyst-shadow energy mirror ring (NEVER a static flat card "
            "box!) spins into focus, catches an impact glint, fires a crisp radiant silver-violet "
            "counter-reflection shockwave, and dissolves into shimmering mirror motes."
        ),
        row1_frames=(
            "Frame 1: tiny twin opposing silver-white and violet-shadow sparks orbiting center on pure #000000; "
            "Frame 2: delicate circular luminous silver-and-amethyst half-shadow mirror rim tracing itself cleanly around center; "
            "Frame 3: faceted translucent half-bright silver / half-shadow violet circular Daoist mirror ring coalescing with crisp prismatic seams; "
            "Frame 4: complete glowing silver-violet penumbra mirror ring rotating briskly as an incandescent flash strikes its center."
        ),
        row2_frames=(
            "Frame 5: mirror surface blazing silver-white as split light-and-shadow refraction arcs ignite around the ring; "
            "Frame 6: radiant silver-violet counter-beam lens flare erupting sharply across the rotating mirror ring with crisp prismatic rays; "
            "Frame 7: twin counter-spiraling silver-white and deep-amethyst reflection shock-rings expanding smoothly from the blazing mirror; "
            "Frame 8: PEAK SPECTACLE — blinding luminous silver-violet half-shadow mirror ring reflecting a razor-crisp radiant counter-beam starburst and twin counter-refraction halos inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: luminous mirror ring fracturing cleanly into tumbling silver-white and violet glass-light shards and dispersing reflection rings; "
            "Frame 10: spinning translucent silver-amethyst mirror splinters and delicate curved light-and-shadow wisps drifting outward; "
            "Frame 11: thinning airy halo of tiny sparkling silver prisms and fading lavender energy threads; "
            "Frame 12: gentle scattering of dimming silver-violet mirror dust motes on pure #000000."
        ),
        row4_frames=(
            "Frame 13: sparse twinkling pale-silver and soft-violet motes drifting on #000000; "
            "Frame 14: tiny fading silver pinpoints on #000000; "
            "Frame 15: two or three barely visible faint silver specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Razor-crisp incandescent moonlight-silver and pure-white counter-beam reflections paired "
            "with luminous amethyst-violet half-shadow rings on pure #000000. STRICTLY circular "
            "energy ring — NO flat hexagon card sticker."
        ),
    ),
    # 4. t3_thunder-ninth-verdict
    WaveBFlipbookSpec(
        index=4,
        stem="t3_thunder-ninth-verdict",
        art_id="thunder-ninth-verdict",
        element="thunder",
        label="04. Thunder Ninth Verdict (Purple-White Lightning Pillar)",
        motif_prompt=(
            "Colossal ninth-heaven purple-white jagged lightning pillar descending with concentric "
            "shockwave rings on pure #000000 void: a compact vertical thunder-verdict bolt drops "
            "from an upper-interior storm spark (STRICTLY contained inside the inner 62% of each "
            "cell — NEVER touching top or bottom edges!) and strikes a radiant violet-white "
            "concentric shockwave ring with crackling branching arcs."
        ),
        row1_frames=(
            "Frame 1: tiny crackling violet-white upper-interior thunder spark hovering cleanly below the top margin on pure #000000; "
            "Frame 2: small intense amethyst-white lightning node gathering jagged hairline plasma tendrils inside the upper-center of the cell; "
            "Frame 3: sharp jagged purple-white leader bolt plunging downward toward dead center without touching top or bottom borders; "
            "Frame 4: blistering white-violet lightning shaft slamming dead-center, igniting a tight incandescent impact ring."
        ),
        row2_frames=(
            "Frame 5: towering compact ninth-heaven purple-white jagged lightning pillar blazing vertically inside inner 60% as first concentric thunder shock-ring erupts; "
            "Frame 6: colossal incandescent white-core & royal-violet lightning pillar roaring with double concentric shockwave rings and branching plasma forks; "
            "Frame 7: ferocious purple-white heavenly thunder column surging at full voltage with triple concentric electric rings and flying golden-violet sparks; "
            "Frame 8: PEAK SPECTACLE — blinding ninth-heaven purple-white jagged lightning pillar detonating with concentric violet shockwave rings and crackling forked bolts strictly inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: central lightning pillar snapping into jagged crackling violet-white arcs as outer concentric thunder rings expand and break; "
            "Frame 10: whipping broken electric-purple lightning filaments and bright white-violet spark showers scattering outward; "
            "Frame 11: thinning ring of snapping amethyst-white plasma twigs and glowing static motes; "
            "Frame 12: sparse fading purple-white electric sparks and faint ion-mist wisps on #000000."
        ),
        row4_frames=(
            "Frame 13: dimming sparse lavender-white lightning sparks drifting cleanly on #000000; "
            "Frame 14: tiny fading electric-violet spark dots on #000000; "
            "Frame 15: two or three barely visible faint white-violet pinpoints on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Blinding pure-white lightning core, intense electric royal-purple and bright orchid-violet "
            "jagged bolts and concentric shockwave rings with crisp pale-gold verdict glints on pure "
            "#000000. ZERO top/bottom edge clipping."
        ),
    ),
    # 5. t3_stormcloud-familiar
    WaveBFlipbookSpec(
        index=5,
        stem="t3_stormcloud-familiar",
        art_id="stormcloud-familiar",
        element="thunder",
        label="05. Stormcloud Familiar (Indigo Cloud Spirit & Cyan Bolts)",
        motif_prompt=(
            "Swirling storm-indigo thunder-cloud spirit phantom surging with crackling cyan "
            "lightning bolts on pure #000000 void: a high-contrast ethereal Song-Ming auspicious "
            "cloud-spirit phantom coils into form with bright glowing cyan-white eyes and erupts "
            "with razor-crisp electric cyan forked lightning bolts in a compact circular storm burst."
        ),
        row1_frames=(
            "Frame 1: tiny luminous electric-cyan spark with two faint swirling indigo cloud-wisps centered in pure #000000; "
            "Frame 2: compact spiraling storm-indigo auspicious cloud curls coalescing into a ghostly coiled spirit silhouette; "
            "Frame 3: swirling storm-indigo thunder-cloud spirit phantom taking fierce form with two bright incandescent cyan eyes and crackling inner arcs; "
            "Frame 4: supercharged indigo cloud-spirit swelling dramatically as jagged cyan-white lightning crawls across its swirling body."
        ),
        row2_frames=(
            "Frame 5: thunder-cloud spirit phantom surging open, unleashing razor-crisp crackling cyan lightning bolts in a tight swirling vortex; "
            "Frame 6: fierce roaring storm-indigo spirit phantom wreathed in blazing white-cyan forked lightning arcs and glowing storm rings; "
            "Frame 7: high-contrast luminous electric-indigo vortex spinning rapidly with snapping cyan-white thunderbolts strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — radiant storm-indigo thunder-cloud spirit phantom surging at full fury with brilliant branching cyan-white lightning bolts and sparkling storm halo inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: cloud-spirit phantom unwinding into sweeping glowing indigo cloud-ribbons and snapping cyan electric forks; "
            "Frame 10: dispersing curling Song-Ming storm-cloud wisps threaded with thinning bright cyan lightning sparks; "
            "Frame 11: airy dissipating ring of luminous blue-indigo cloud tendrils and crisp pinpoint cyan static sparks; "
            "Frame 12: delicate fading indigo-cyan mist curls and sparse twinkling storm motes."
        ),
        row4_frames=(
            "Frame 13: dimming sparse electric-cyan sparks and faint indigo wisps on pure #000000; "
            "Frame 14: tiny fading pale-cyan spark pinpoints on #000000; "
            "Frame 15: two or three barely visible dying cyan specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Ultra-high-contrast blinding pure-white/electric-cyan forked lightning bolts blazing "
            "against rich luminous storm-indigo and sapphire swirling cloud-spirit brushwork on pure "
            "#000000. ZERO dim muddy grey clouds, ZERO bottom-edge clipping."
        ),
    ),
    # 6. t3_shattering-mantle
    WaveBFlipbookSpec(
        index=6,
        stem="t3_shattering-mantle",
        art_id="shattering-mantle",
        element="ice",
        label="06. Shattering Mantle (Golden-Silver Aura Shard Burst)",
        motif_prompt=(
            "Radiant golden-silver defensive aura mantle fracturing outward in a blinding "
            "shockwave shard burst on pure #000000 void: a crisp luminous faceted silver-gold "
            "crystalline Daoist aura shell forms cleanly at center, spiders with blinding pure-white "
            "fracture lines, and violently explodes into sharp flying golden-silver crystal plates "
            "and a dazzling shockwave ring."
        ),
        row1_frames=(
            "Frame 1: small crisp glowing silver-gold crystalline aura ring condensing at center in pure #000000; "
            "Frame 2: compact faceted translucent golden-silver defensive mantle shell glowing cleanly inside inner 48%; "
            "Frame 3: blinding pure-white impact star etching sharp glowing spiderweb fracture cracks across the radiant golden-silver mantle; "
            "Frame 4: over-pressured golden-silver aura mantle blazing intensely along jagged white-hot crystal fracture seams right before rupture."
        ),
        row2_frames=(
            "Frame 5: violent rupture blowing the golden-silver aura mantle outward into sharp faceted tumbling shards and a crisp white-gold shock-ring; "
            "Frame 6: blazing radial explosion of gleaming silver-white and champagne-gold crystalline armor shards flying outward with sharp motion streaks; "
            "Frame 7: dazzling shockwave ring surging outward amid dozens of tumbling luminous golden-silver faceted shards strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — blinding radiant golden-silver shockwave shard burst with sharp crystalline mantle plates, incandescent flash rays, and sparkling diamond dust inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: flying faceted golden-silver shards separating and spinning into smaller glittering crystal splinters; "
            "Frame 10: thinning golden-silver shockwave halo with scattered crisp shimmering shards and delicate radial light threads; "
            "Frame 11: airy dispersing ring of tiny gleaming silver-gold crystal slivers and bright dust glints; "
            "Frame 12: delicate fading constellation of tiny golden-silver sparkle motes on pure #000000."
        ),
        row4_frames=(
            "Frame 13: sparse dimming champagne-gold and silver crystal glints drifting on #000000; "
            "Frame 14: tiny fading white-gold sparkles on #000000; "
            "Frame 15: two or three barely visible faint silver-gold pinpoints on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Blinding incandescent pure-white fracture flash, gleaming radiant champagne-gold and "
            "icy crystal-silver faceted mantle shards, crisp diamond-white sparkles on pure #000000. "
            "ZERO edge-to-edge box clipping."
        ),
    ),
    # 7. t3_wind-heron-takes-wing
    WaveBFlipbookSpec(
        index=7,
        stem="t3_wind-heron-takes-wing",
        art_id="wind-heron-takes-wing",
        element="wind",
        label="07. Wind Heron Takes Wing (Jade-White Wings & Gale Arcs)",
        motif_prompt=(
            "Graceful luminous jade-white spirit-heron wings unfurling in sweeping emerald-cyan "
            "gale arcs on pure #000000 void: elegant Song-Ming painterly celadon-white spirit-heron "
            "wing silhouettes unfold cleanly inside a compact vortex, whipping up razor-crisp "
            "emerald-cyan calligraphic wind crescents and shedding glowing white-jade spirit feathers."
        ),
        row1_frames=(
            "Frame 1: tiny swirling jade-white wind-wisp pinpoint gathering at center in pure #000000; "
            "Frame 2: compact folded luminous jade-white spirit-heron wing silhouette materializing with sleek emerald wind-threads; "
            "Frame 3: graceful glowing jade-white heron wings lifting and spreading smoothly outward inside inner 52%; "
            "Frame 4: wide luminous white-jade wings poised mid-beat as taut emerald-cyan gale ribbons coil around the wingtips."
        ),
        row2_frames=(
            "Frame 5: powerful downward wing-stroke whipping twin sweeping emerald-cyan calligraphic gale crescents outward; "
            "Frame 6: radiant spirit-heron wings unfurled in full soaring sweep, launching razor-sharp emerald-jade wind arcs and glowing feathers; "
            "Frame 7: swirling high-velocity emerald-cyan gale vortex spiraling around incandescent jade-white wing-light trails strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — breathtaking unfurled luminous jade-white spirit-heron wing-light burst with sweeping emerald-cyan gale arcs and fluttering glowing feathers inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: sweeping emerald-cyan gale arcs detaching into graceful curved wind-ribbons and drifting luminous jade-white feathers; "
            "Frame 10: airy spiraling celadon wind-whips and crisp spinning white-jade spirit feathers scattering outward; "
            "Frame 11: thinning circular wake of soft glowing emerald breeze-threads and tiny feather glints; "
            "Frame 12: delicate drifting jade-white feathers and fading cyan wind-sparks on pure #000000."
        ),
        row4_frames=(
            "Frame 13: sparse dimming jade-white feather glints and faint emerald wind specks on #000000; "
            "Frame 14: tiny fading pale-celadon sparkles on #000000; "
            "Frame 15: two or three barely visible faint jade-white pinpoints on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Incandescent pure-white and luminous pale-jade spirit-heron wing feathers, vivid crisp "
            "emerald-cyan and celadon calligraphic gale arcs on pure #000000. ZERO clipped wingtips "
            "or teal cloud corners."
        ),
    ),
    # 8. t3_water-abyss-seal-descends
    WaveBFlipbookSpec(
        index=8,
        stem="t3_water-abyss-seal-descends",
        art_id="water-abyss-seal-descends",
        element="water",
        label="08. Water Abyss Seal Descends (Azure Vortex & Foam Ring)",
        motif_prompt=(
            "Deep-azure oceanic vortex and descending abyssal water-seal ring crashing in luminous "
            "foam ripples on pure #000000 void: a compact swirling deep-sapphire whirlpool draws "
            "inward as an ornate abstract geometric aquatic Daoist seal ring (STRICTLY geometric "
            "wave-rings and interlocking chevrons ONLY — ZERO text or hanzi) descends and crashes "
            "into glowing cyan-white seafoam ripples and water droplets."
        ),
        row1_frames=(
            "Frame 1: tiny luminous aqua-azure water droplet ripple sparking dead center in pure #000000; "
            "Frame 2: small swirling deep-azure oceanic vortex curling inward around a faint glowing cyan abstract seal ring; "
            "Frame 3: descending glowing azure-and-white geometric abyssal water-seal ring spinning sharply over the tightening whirlpool; "
            "Frame 4: luminous aquatic seal ring dropping onto the deep-sapphire vortex core, building blazing white-cyan tidal pressure."
        ),
        row2_frames=(
            "Frame 5: seal ring crashing into the whirlpool, erupting into a crisp luminous white-aqua foam ring and surging azure wave-crests; "
            "Frame 6: swirling deep-azure oceanic vortex roaring outward with layered glowing seafoam ripples and curling Song-Ming wave brushwork; "
            "Frame 7: monumental compact abyssal water-seal tidal surge spinning with luminous cyan-white foam crests and flying water pearls strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — radiant deep-azure oceanic vortex and glowing abyssal water-seal ring crashing in dazzling luminous white-cyan foam ripples and sparkling water-spray arcs inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: crashing luminous foam rings breaking into curving sapphire-cyan wave arcs and showering glittering water droplets; "
            "Frame 10: dispersing concentric aqua-blue water ripples and delicate trailing white seafoam wisps; "
            "Frame 11: thinning airy swirl of shimmering azure water pearls and fading cyan current threads; "
            "Frame 12: delicate floating ring of dimming aqua-white mist droplets on pure #000000."
        ),
        row4_frames=(
            "Frame 13: sparse dimming azure-white water glints drifting cleanly on #000000; "
            "Frame 14: tiny fading pale-cyan droplet specks on #000000; "
            "Frame 15: two or three barely visible faint aqua pinpoints on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Incandescent pure-white seafoam crests and droplet highlights, rich deep-azure and "
            "luminous abyssal sapphire-cyan whirlpool rings on pure #000000. STRICTLY geometric seal "
            "patterns ONLY — ZERO text, ZERO edge-clipped vortex rings."
        ),
    ),
    # 9. t3_voices-on-the-empty-mountain
    WaveBFlipbookSpec(
        index=9,
        stem="t3_voices-on-the-empty-mountain",
        art_id="voices-on-the-empty-mountain",
        element="earth",
        label="09. Voices on the Empty Mountain (Jade Soundwaves & Bell Echo)",
        motif_prompt=(
            "Ethereal pale-jade mountain-echo soundwave rings and misty bell harmonics rippling "
            "through dark void on pure #000000: crisp luminous pale-jade and bright celadon-white "
            "concentric acoustic resonance rings radiate from a delicate stylized glowing mountain-peak "
            "and temple-bell harmonic pulse with subtle pale-gold overtone glints (ZERO smeared "
            "horizontal fog bars!)."
        ),
        row1_frames=(
            "Frame 1: tiny serene glowing pale-jade bell-tone spark humming at center in pure #000000; "
            "Frame 2: delicate incandescent celadon-white acoustic ring pulsing smoothly around a tiny ethereal mountain-ridge silhouette; "
            "Frame 3: twin crisp glowing pale-jade soundwave rings expanding concentrically with subtle shimmering harmonic nodes; "
            "Frame 4: luminous empty-mountain bell chime resonating brightly at center as crisp jade-white acoustic waves multiply outward."
        ),
        row2_frames=(
            "Frame 5: vibrant concentric pale-jade and white-celadon soundwave rings rippling outward with graceful calligraphic mist-peak echoes; "
            "Frame 6: layered luminous temple-bell harmonic wave-rings oscillating in crystalline rhythm with bright pale-gold overtone sparkles; "
            "Frame 7: radiant concentric mountain-echo resonance halo pulsing crisply through the dark void strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — breathtaking ethereal pale-jade mountain-echo soundwave rings and luminous misty bell harmonics ringing at peak clarity with sparkling resonance motes inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: outer concentric pale-jade soundwave rings softening into graceful broken calligraphic echo-arcs; "
            "Frame 10: dispersing delicate celadon-white harmonic ripples and airy drifting mountain-mist curls; "
            "Frame 11: thinning tranquil halo of glowing pale-jade acoustic arcs and tiny bell-chime glints; "
            "Frame 12: faint serene pale-celadon echo wisps and sparse shimmering motes on pure #000000."
        ),
        row4_frames=(
            "Frame 13: dimming sparse pale-jade and white-gold resonance sparks on #000000; "
            "Frame 14: tiny fading celadon pinpoints on #000000; "
            "Frame 15: two or three barely visible faint pale-jade specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "High-contrast crisp incandescent white-celadon acoustic ring crests, ethereal luminous "
            "pale-jade soundwaves, delicate champagne-gold bell harmonic glints on pure #000000. "
            "STRICTLY circular centered ripples — ZERO smeared left/right fog bars."
        ),
    ),
    # 10. t3_the-night-is-long
    WaveBFlipbookSpec(
        index=10,
        stem="t3_the-night-is-long",
        art_id="the-night-is-long",
        element="water",
        label="10. The Night Is Long (Midnight Mist & Silver Crescents)",
        motif_prompt=(
            "Brooding midnight-indigo and pale-moonlight shadow mist billowing outward with "
            "ghostly silver crescent slashes on pure #000000 void: high-contrast luminous "
            "moonlight-silver crescent blade arcs slice crisply through swirling circular "
            "midnight-indigo shadow-mist curls and sparkling lunar motes (STRICTLY compact circular "
            "composition — ZERO low-contrast grey fog boxes or rectangular rain curtains!)."
        ),
        row1_frames=(
            "Frame 1: tiny cold pale-moonlight silver glint emerging inside a small wisp of midnight-indigo mist on pure #000000; "
            "Frame 2: slender glowing silver-white crescent moon-arc tracing cleanly as compact indigo shadow-mist begins to swirl; "
            "Frame 3: swirling circular midnight-indigo shadow mist coiling tightly while sharp silver-white moonlight arcs ignite along its rim; "
            "Frame 4: luminous silver crescent gleam flashing intensely inside the billowing indigo night-mist whorl."
        ),
        row2_frames=(
            "Frame 5: brooding midnight-indigo shadow mist billowing swiftly outward as two ghostly razor-sharp silver-white crescent slashes slice across center; "
            "Frame 6: dynamic criss-crossing pale-moonlight silver crescent sword-arcs cutting brightly through luminous indigo-sapphire shadow-mist curls; "
            "Frame 7: fierce high-contrast circular flurry of glowing silver-white crescent slashes, swirling midnight-blue mist ribbons, and bright moonlit sparks strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — dramatic midnight-indigo shadow mist billowing outward with blinding ghostly silver-white crescent slashes and crisp lunar sparkles inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: ghostly silver crescent slashes tapering into sweeping pale-moonlight calligraphic ribbons amidst parting indigo mist curls; "
            "Frame 10: dispersing translucent midnight-indigo shadow wisps and thinning luminous silver-white arc trails; "
            "Frame 11: airy fading circular halo of cool moonlight-silver sparks and delicate sapphire mist threads; "
            "Frame 12: quiet drifting pale-silver lunar motes and faint indigo shadow wisps on pure #000000."
        ),
        row4_frames=(
            "Frame 13: sparse dimming moonlight-silver specks drifting cleanly on #000000; "
            "Frame 14: tiny fading pale-silver pinpoints on #000000; "
            "Frame 15: two or three barely visible faint silver specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Ultra-high-contrast blinding pure-white and moonlight-silver crescent slashes cutting "
            "through rich luminous midnight-indigo and deep sapphire-blue shadow mist on pure #000000. "
            "ZERO muddy low-contrast fog box, ZERO rectangular edges."
        ),
    ),
    # 11. t3_umbral-eclipse-shroud
    WaveBFlipbookSpec(
        index=11,
        stem="t3_umbral-eclipse-shroud",
        art_id="umbral-eclipse-shroud",
        element="chaos",
        label="11. Umbral Eclipse Shroud (Black-Violet Corona & Ribbons)",
        motif_prompt=(
            "Swirling black-violet umbral eclipse corona expanding into smoky dark-energy ribbons "
            "and cold purple sparks on pure #000000 void: ultra-high-contrast incandescent "
            "lavender-white eclipse corona rim surrounding a pitch-dark void center, violently "
            "unfurling razor-crisp smoky amethyst-violet calligraphic ribbons and bright cold "
            "purple-white sparks."
        ),
        row1_frames=(
            "Frame 1: tiny pinpoint cold lavender-white eclipse spark glinting in pure #000000; "
            "Frame 2: small tight black-core eclipse ring outlined by a razor-bright white-violet corona halo at center; "
            "Frame 3: swirling obsidian-violet umbral corona intensifying as crisp smoky amethyst tendrils begin to spiral outward; "
            "Frame 4: blazing lavender-white eclipse ring pulsing sharply with coiling violet shadow-flame tongues strictly inside inner 52%."
        ),
        row2_frames=(
            "Frame 5: black-violet umbral eclipse corona expanding rapidly, whipping sharp smoky violet-amethyst calligraphic ribbons outward; "
            "Frame 6: swirling high-contrast dark-violet vortex unfurling layered luminous orchid-purple energy ribbons and bright cold sparks; "
            "Frame 7: fierce radiant umbral eclipse shroud billowing in crisp spiraled violet-and-silver ribbons with intense purple-white lightning glints strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — dramatic blazing lavender-white and black-violet umbral eclipse corona fully expanded into razor-crisp smoky dark-energy ribbons and showers of bright cold purple sparks inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: eclipse corona ring breaking into long curling amethyst-violet ink-wash ribbons and sparkling lavender embers; "
            "Frame 10: dispersing smoky dark-violet energy tendrils and crisp glittering cold purple-white sparks; "
            "Frame 11: thinning airy swirl of luminous orchid-violet mist threads and tiny bright purple sparks; "
            "Frame 12: delicate fading ring of cold lavender-purple sparks and wispy violet curls on #000000."
        ),
        row4_frames=(
            "Frame 13: sparse dimming cold-purple and pale-lavender sparks drifting on #000000; "
            "Frame 14: tiny fading violet-white pinpoints on #000000; "
            "Frame 15: two or three barely visible faint lavender specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Ultra-high-contrast blinding lavender-white corona highlights and crisp electric-amethyst "
            "edges over deep black-violet smoky calligraphic energy ribbons on pure #000000. "
            "ZERO flat muddy purple mush."
        ),
    ),
    # 12. t3_soul-song-seal-thousand-string-dirge
    WaveBFlipbookSpec(
        index=12,
        stem="t3_soul-song-seal-thousand-string-dirge",
        art_id="soul-song-seal-thousand-string-dirge",
        element="soul",
        label="12. Soul-Song Seal: Thousand-String Dirge (Spirit-Zither Web)",
        motif_prompt=(
            "Web of luminous silver-violet spirit-zither strings vibrating, snapping into radiant "
            "soul-chime shockwaves on pure #000000 void: ONE continuous circular acoustic mandala "
            "progression — taut glowing silver-violet guqin/zither strings weave radially across a "
            "compact ring, vibrate violently, snap in a dazzling amethyst-white soul-chime shockwave "
            "burst, and dissolve into delicate spectral musical wisps."
        ),
        row1_frames=(
            "Frame 1: single razor-thin glowing silver-violet spirit-zither string sparking horizontally across center inside pure #000000; "
            "Frame 2: crisp radial web of glowing silver-violet zither strings weaving cleanly into a compact circular harmonic ring (inner 48%); "
            "Frame 3: intricate luminous silver-violet spirit-zither string web tightening and thrumming with bright white-lavender standing waves; "
            "Frame 4: over-tensioned glowing zither strings vibrating violently in bright sinusoidal oscillations, glowing incandescent white at center."
        ),
        row2_frames=(
            "Frame 5: taut spirit-zither strings snapping simultaneously at center in a blinding silver-violet harmonic flash; "
            "Frame 6: severed luminous zither strings whipping outward as radiant concentric amethyst-silver soul-chime shockwave rings erupt; "
            "Frame 7: dazzling spectral soul-chime shockwave mandala surging with curling snapped silver strings and bright violet resonance notes strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — radiant silver-violet thousand-string dirge climax bursting with crisp luminous soul-chime shockwave rings, whipping glowing zither threads, and bright amethyst sparks inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: expanding silver-violet soul-chime shockwave rings loosening into graceful curling spectral string-ribbons; "
            "Frame 10: dispersing airy amethyst-white harmonic ripples and delicate floating musical spirit-wisps; "
            "Frame 11: thinning ethereal halo of shimmering silver-lavender chime motes and faint string filaments; "
            "Frame 12: delicate fading constellation of pale-silver and soft-violet soul sparks on #000000."
        ),
        row4_frames=(
            "Frame 13: dimming sparse silver-violet spectral sparks drifting cleanly on #000000; "
            "Frame 14: tiny fading pale-lavender pinpoints on #000000; "
            "Frame 15: two or three barely visible faint silver specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Ultra-high-contrast incandescent silver-white plucked string cores, vivid luminous "
            "amethyst-violet soul-chime shockwave rings, crisp spectral sparks on pure #000000. "
            "STRICTLY coherent circular progression — ZERO abrupt motif jumps."
        ),
    ),
    # 13. t3_rain-on-the-withered-lotus
    WaveBFlipbookSpec(
        index=13,
        stem="t3_rain-on-the-withered-lotus",
        art_id="rain-on-the-withered-lotus",
        element="water",
        label="13. Rain on the Withered Lotus (Silver-Jade Rain & Petals)",
        motif_prompt=(
            "Poignant silvery-jade autumn rain streaks striking a glowing fading spirit-lotus bloom "
            "and scattering petals on pure #000000 void: a high-contrast luminous pearlescent "
            "silver-jade lotus flower gleams cleanly at center while crisp tapered diagonal autumn "
            "rain needles strike it (STRICTLY contained inside inner 62% — NEVER touching top/side "
            "edges!), raising bright concentric water-ripple rings and scattering glowing pale-gold "
            "and jade petals."
        ),
        row1_frames=(
            "Frame 1: small delicate glowing silvery-jade spirit-lotus bud opening softly at center in pure #000000; "
            "Frame 2: luminous pearlescent jade-white lotus bloom gleaming crisply at center as first tiny silver raindrops appear just above it inside inner 50%; "
            "Frame 3: sharp bright tapered silvery-jade diagonal autumn rain streaks descending cleanly onto the glowing lotus bloom; "
            "Frame 4: crisp silver raindrops striking the glowing lotus petals, sparking bright incandescent water-splash pearls and a tight ripple ring."
        ),
        row2_frames=(
            "Frame 5: flurry of bright diagonal silvery-jade autumn rain needles striking the radiant lotus, launching crisp concentric silver water-ripples; "
            "Frame 6: glowing spirit-lotus bloom trembling and loosening its incandescent silvery-jade and pale withered-gold petals into swirling rain-ripples; "
            "Frame 7: poetic high-contrast rain-impact burst with gleaming silver rain streaks, bright splash pearls, concentric water rings, and whirling glowing lotus petals strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — luminous silvery-jade autumn rain flurry striking the radiant spirit-lotus in a sparkling water-ripple bloom with dozens of crisp scattering jade-white and pale-gold petals inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: rain streaks subsiding as luminous detached silver-jade and withered-gold lotus petals drift gracefully outward on expanding water-ripples; "
            "Frame 10: dispersing graceful glowing lotus petals, thinning concentric silver ripple-arcs, and twinkling raindrop pearls; "
            "Frame 11: airy drifting ring of fading pearlescent lotus petals and fine silver-jade mist motes; "
            "Frame 12: poignant scattered fading petals and dimming silver dew pinpoints on pure #000000."
        ),
        row4_frames=(
            "Frame 13: sparse dimming silvery-jade dew glints and tiny fading petal sparks on #000000; "
            "Frame 14: tiny fading pale-silver water pinpoints on #000000; "
            "Frame 15: two or three barely visible faint jade-silver specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "High-contrast incandescent pearlescent silver-white raindrop highlights and ripple crests, "
            "luminous jade-celadon lotus petals with delicate pale withered-gold rims on pure #000000. "
            "ZERO dim grey watery haze, ZERO edge-touching rain."
        ),
    ),
    # 14. t3_no-one-is-seen
    WaveBFlipbookSpec(
        index=14,
        stem="t3_no-one-is-seen",
        art_id="no-one-is-seen",
        element="wood",
        label="14. No One Is Seen (Ghostly Ink-Mist Vanish & Phantom Blade)",
        motif_prompt=(
            "Sleek ghostly silver-white ink-mist vanish and razor phantom-blade flash evaporating "
            "into nothingness on pure #000000 void: dynamic Song-Ming calligraphic silver-white "
            "and pale celadon ink-mist ribbons whip sharply inward, trigger a blinding razor-crisp "
            "phantom-blade crescent flash, and evaporate cleanly into drifting silver wisps and "
            "nothingness (NEVER a static blurry donut!)."
        ),
        row1_frames=(
            "Frame 1: faint sleek ribbon of luminous silver-white ink-mist curling swiftly at center in pure #000000; "
            "Frame 2: agile swirling ghostly silver-white calligraphic mist veil coiling tightly with tiny drifting pale-celadon leaf glints; "
            "Frame 3: razor-sleek silver-white phantom-step mist compressing rapidly into a blinding pinpoint vanish core; "
            "Frame 4: sudden tense white-silver stillness as a thin incandescent phantom-blade glint ignites diagonally across the condensed mist."
        ),
        row2_frames=(
            "Frame 5: blinding razor-sharp silver-white phantom-blade flash slicing cleanly through the ink-mist in a sleek luminous crescent arc; "
            "Frame 6: fierce sweeping ghostly silver-white crescent blade cut trailing crisp calligraphic ink-wash mist ribbons and tiny celadon sparks; "
            "Frame 7: dazzling double phantom-blade afterimage flash snapping outward as the illusory silver ink-mist bursts into airy wind-sheared strands strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — sleek razor-bright silver-white phantom-blade flash and ghostly calligraphic ink-mist vanish erupting in crisp luminous crescent trails and shimmering sparks inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: phantom-blade crescent dissolving instantly into windswept silky silver-white ink-mist trails; "
            "Frame 10: ethereal dispersing calligraphic silver-celadon mist wisps evaporating rapidly outward; "
            "Frame 11: sparse delicate trailing silver ink-filaments and a few tiny crisp vanishing glints; "
            "Frame 12: whisper-thin fading pale-silver mist curls nearly vanished on pure #000000."
        ),
        row4_frames=(
            "Frame 13: a handful of dimming ghostly silver pinpoints on pure #000000; "
            "Frame 14: sparse tiny pale-silver sparks evaporating on #000000; "
            "Frame 15: two barely visible faint silver specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) — vanished into nothingness."
        ),
        palette_notes=(
            "Ultra-crisp incandescent pure-white phantom blade edge, sleek luminous moonlight-silver "
            "and subtle pale celadon-jade Song-Ming calligraphic ink-mist strokes on pure #000000. "
            "ZERO blurry static donut."
        ),
    ),
    # 15. t3_storm-bank
    WaveBFlipbookSpec(
        index=15,
        stem="t3_storm-bank",
        art_id="storm-bank",
        element="thunder",
        label="15. Storm Bank (Electric Sapphire-Gold Storm & Braided Arcs)",
        motif_prompt=(
            "Gathering bank of electric sapphire-gold storm clouds building charge and unleashing "
            "braided lightning arcs on pure #000000 void: cinematic Song-Ming coiled sapphire-blue "
            "storm-cloud whorls spiral tightly at center, supercharge with molten gold-white plasma, "
            "and unleash crackling braided sapphire-and-gold lightning arcs strictly inside a compact "
            "circular storm-ring (ZERO bottom-edge lightning cuts!)."
        ),
        row1_frames=(
            "Frame 1: tiny sparkling sapphire-gold static core flickering dead center in pure #000000; "
            "Frame 2: compact gathering bank of luminous deep-sapphire swirling storm-cloud curls spiraling tightly around center; "
            "Frame 3: dense coiled electric sapphire-blue storm bank glowing from within as golden-white charge veins crackle across the clouds; "
            "Frame 4: overcharged sapphire-and-gold storm vortex flashing incandescent white-gold at its eye, brimming with tight crackling arcs."
        ),
        row2_frames=(
            "Frame 5: storm bank rupturing outward, firing twin braided electric sapphire-blue and golden-white lightning arcs around the swirling cloud ring; "
            "Frame 6: fierce multi-stranded braided sapphire-and-gold lightning bolts spiraling energetically through glowing blue storm-cloud curls; "
            "Frame 7: roaring circular tempest vortex ablaze with criss-crossing braided cobalt-cyan and radiant antique-gold lightning arcs strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — magnificent electric sapphire-gold storm-cloud bank detonating with dazzling braided gold-and-sapphire lightning arcs and crackling storm sparks inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: braided lightning arcs snapping apart into curling blue-white and golden-amber electric ribbons amid parting sapphire clouds; "
            "Frame 10: dispersing glowing sapphire storm-mist swirls and bright scattered golden-blue discharge sparks; "
            "Frame 11: thinning airy ring of fading electric-blue cloud wisps and crisp twinkling gold static sparks; "
            "Frame 12: sparse dimming sapphire and pale-gold storm sparks drifting on pure #000000."
        ),
        row4_frames=(
            "Frame 13: dimming scattered gold-white and sapphire static pinpoints on #000000; "
            "Frame 14: tiny fading pale-blue and gold spark dots on #000000; "
            "Frame 15: two or three barely visible dying golden-blue specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Blinding white-gold plasma cores, rich electric sapphire-blue swirling storm-cloud "
            "brushwork, vivid braided antique-gold and electric-cyan lightning arcs on pure #000000. "
            "ZERO bottom-edge cuts, ZERO flat cartoon clouds."
        ),
    ),
    # 16. t3_aftershock-slam
    WaveBFlipbookSpec(
        index=16,
        stem="t3_aftershock-slam",
        art_id="aftershock-slam",
        element="earth",
        label="16. Aftershock Slam (Amber-Bronze Seismic Shockwave Rings)",
        motif_prompt=(
            "Heavy amber-bronze seismic impact crater radiating three successive expanding tectonic "
            "shockwave rings on pure #000000 void: cinematic Song-Ming martial earth-qi kinetic "
            "slam (STRICTLY NO flat clipart hand icon or stop-sign emoji!) — a blazing downward "
            "amber-gold qi slam strikes center, fractures a glowing bronze tectonic crater, and "
            "radiates three distinct successive heavy expanding seismic shockwave rings."
        ),
        row1_frames=(
            "Frame 1: tight fiercely compressed glowing amber-gold kinetic earth-qi core diving dead-center on pure #000000; "
            "Frame 2: blinding white-amber downward slam flash striking center with short sharp radial fracture spikes; "
            "Frame 3: heavy glowing amber-bronze seismic impact crater cracking open at center as the FIRST thick golden-bronze tectonic shockwave ring bursts outward; "
            "Frame 4: first seismic shock-ring rolling outward while the fractured amber crater core rebounds and ignites a bright SECOND tectonic pulse."
        ),
        row2_frames=(
            "Frame 5: SECOND heavy amber-bronze tectonic shockwave ring surging strongly behind the first with flying glowing bronze rock-shards; "
            "Frame 6: blazing concentric double seismic shockwave rings hammering outward with fierce fiery-ochre ink-brush dust arcs as a THIRD shockwave ignites at the crater; "
            "Frame 7: monumental triple-ring tectonic quake radiating three distinct concentric amber-gold and burnished-bronze shockwave rings strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — thunderous amber-bronze seismic impact crater radiating three crisp successive expanding tectonic shockwave rings, incandescent fracture lines, and flying golden grit sparks inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: three heavy amber-bronze tectonic shockwave rings thinning into sweeping fiery-ochre earth-qi arcs and showering glowing stone embers; "
            "Frame 10: dispersing broken bronze seismic rings, tumbling glowing mineral splinters, and warm golden dust-brush trails; "
            "Frame 11: fading outer amber pressure wisps and scattered glowing bronze impact embers; "
            "Frame 12: delicate floating ring of dimming warm-ochre and gold dust sparks on pure #000000."
        ),
        row4_frames=(
            "Frame 13: sparse dimming amber-bronze sparks drifting cleanly on #000000; "
            "Frame 14: tiny fading golden-ochre grit embers on #000000; "
            "Frame 15: two or three barely visible faint warm-amber pinpoints on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Blinding white-amber impact core, heavy burnished amber-bronze and molten antique-gold "
            "tectonic shockwave rings, dynamic Song-Ming martial earth-qi brushwork on pure #000000. "
            "STRICTLY NO flat hand emoji or clipart badge."
        ),
    ),
    # 17. t3_millstone-palm
    WaveBFlipbookSpec(
        index=17,
        stem="t3_millstone-palm",
        art_id="millstone-palm",
        element="earth",
        label="17. Millstone Palm (Rotating Golden-Earth Qi Wheel)",
        motif_prompt=(
            "Crushing rotating golden-earth qi palm-wheel grinding inward then detonating in heavy "
            "radial force waves on pure #000000 void: a monumental luminous carved bronze-gold "
            "celestial millstone Dao-wheel (abstract geometric stone-groove spokes and radial "
            "grinding ridges ONLY — STRICTLY NO flat clipart hand emoji and ZERO text!) grinds "
            "inward with fiery golden friction sparks and detonates outward in heavy radial force waves."
        ),
        row1_frames=(
            "Frame 1: small spinning glowing golden-earth spark ring igniting dead center in pure #000000; "
            "Frame 2: ornate luminous golden-ochre celestial millstone qi-wheel forming with carved abstract radial grinding grooves; "
            "Frame 3: heavy rotating golden-earth qi wheel spinning powerfully and grinding inward with bright flying friction sparks; "
            "Frame 4: crushing golden-amber millstone qi-wheel compressing violently inward with incandescent white-gold kinetic torque rings."
        ),
        row2_frames=(
            "Frame 5: grinding pressure peaking as the rotating golden-earth qi wheel cracks white-hot and begins to detonate radially; "
            "Frame 6: colossal crushing force detonation blasting heavy golden-ochre concentric radial pressure waves and spinning wheel-spokes outward; "
            "Frame 7: ferocious kinetic golden-earth shockwave bursting with bold fiery Song-Ming martial force arcs and heavy grinding sparks strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — overwhelming crushing golden-earth qi millstone detonation unleashing heavy layered radial force waves, blazing incandescent core, and showers of burnished gold sparks inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: heavy rotating radial force waves unwinding into sweeping golden-bronze kinetic brush crescents and bright spark trails; "
            "Frame 10: dispersing spinning ochre-gold force ribbons and tumbling luminous earthen-gold grit fragments; "
            "Frame 11: thinning circular wake of warm antique-gold kinetic wisps and glowing friction embers; "
            "Frame 12: gentle scattering of dimming golden-ochre dust sparks on pure #000000."
        ),
        row4_frames=(
            "Frame 13: sparse dimming golden-earth sparks drifting cleanly on #000000; "
            "Frame 14: tiny fading warm-gold pinpoints on #000000; "
            "Frame 15: two or three barely visible faint ochre-gold specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Blinding white-gold compression core, heavy luminous antique-gold, burnished ochre, "
            "and molten bronze radial grinding arcs on pure #000000. STRICTLY NO flat hand icon, "
            "ZERO text."
        ),
    ),
    # 18. t3_force-chaos-foreclose
    WaveBFlipbookSpec(
        index=18,
        stem="t3_force-chaos-foreclose",
        art_id="force-chaos-foreclose",
        element="chaos",
        label="18. Force-Chaos Foreclose (Prismatic Violet-Gold Singularity)",
        motif_prompt=(
            "Swirling prismatic violet-gold primordial chaos singularity imploding and tearing open "
            "force shock-rings on pure #000000 void: dynamic swirling iridescent amethyst-violet "
            "and molten-gold spatial threads collapse into a crushing chaos singularity core, "
            "implode in a blinding flash, and tear open jagged prismatic violet-gold force "
            "shock-rings and rift shards (ZERO static square Greek-key stickers!)."
        ),
        row1_frames=(
            "Frame 1: tiny unstable prismatic violet-and-gold chaos spark flickering at center in pure #000000; "
            "Frame 2: swirling chaotic amethyst-violet and luminous gold spatial energy threads spiraling briskly inward; "
            "Frame 3: intense primordial chaos vortex pinching tighter with intersecting diagonal violet-gold seal-beams locking around a dark singularity point; "
            "Frame 4: violent gravitational implosion collapsing the violet-gold chaos vortex into a blinding compressed white-violet singularity sphere."
        ),
        row2_frames=(
            "Frame 5: singularity core detonating outward, tearing jagged prismatic violet-and-gold spatial rift fractures across center; "
            "Frame 6: explosive primordial chaos burst ripping open jagged concentric amethyst, iridescent magenta-violet, and molten-gold force shock-rings; "
            "Frame 7: turbulent high-contrast chaos rift storm radiating jagged prismatic violet-gold shockwave rings and sparkling dimensional shards strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — cataclysmic prismatic violet-gold primordial chaos singularity burst tearing open razor-jagged force shock-rings, blinding star-rifts, and glittering astral shards inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: jagged prismatic violet-gold shock-rings shattering into spinning crystalline rift shards and swirling amethyst-gold energy trails; "
            "Frame 10: dispersing turbulent violet-and-champagne calligraphic chaos ribbons and bright astral spark showers; "
            "Frame 11: thinning chaotic halo of glittering gold-violet shard motes and delicate fading rift threads; "
            "Frame 12: sparse drifting prismatic lavender and pale-gold sparks on pure #000000."
        ),
        row4_frames=(
            "Frame 13: dimming scattered violet-white and pale-gold sparks on #000000; "
            "Frame 14: tiny fading amethyst-gold pinpoints on #000000; "
            "Frame 15: two or three barely visible faint violet-gold specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Blinding incandescent white-violet singularity flash, vivid prismatic amethyst-violet, "
            "molten imperial-gold, and crisp cyan-lavender rift glints on pure #000000. STRICTLY "
            "dynamic circular chaos rift — ZERO static square sticker."
        ),
    ),
    # 19. t3_the-pivot-does-not-turn
    WaveBFlipbookSpec(
        index=19,
        stem="t3_the-pivot-does-not-turn",
        art_id="the-pivot-does-not-turn",
        element="earth",
        label="19. The Pivot Does Not Turn (Golden-Azure Astrolabe Lock)",
        motif_prompt=(
            "Monumental glowing golden-azure heavenly-pivot astrolabe formation locking firmly in "
            "place with steady star-ring pulses on pure #000000 void: ornate Song-Ming glowing "
            "antique-gold and celestial sapphire-azure armillary/astrolabe meridian rings (purely "
            "abstract geometric arcs, star-ticks, and interlocking axes — ZERO text or hanzi!) "
            "rotate decisively into immovable alignment around a blazing pivot star and emit sharp "
            "golden-azure star-ring shock pulses."
        ),
        row1_frames=(
            "Frame 1: pinpoint blazing incandescent white-gold pole-star igniting dead center in pure #000000; "
            "Frame 2: delicate interlocking luminous golden-gold and celestial-azure armillary meridian arcs unfurling around the central pivot star; "
            "Frame 3: ornate Song-Ming golden-azure heavenly astrolabe rings rotating smoothly into concentric geometric alignment (strictly inside inner 52%); "
            "Frame 4: all interlocking golden-azure astrolabe rings snapping decisively into locked alignment with four sharp cardinal star-flares."
        ),
        row2_frames=(
            "Frame 5: locked heavenly-pivot astrolabe blazing incandescent white-gold at its immovable axis as a crisp first golden-azure star-ring shock pulse radiates outward; "
            "Frame 6: monumental steady glowing golden-azure armillary formation pulsing strongly with sharp geometric starlight spokes and azure celestial harmonics; "
            "Frame 7: radiant locked astrolabe emitting a second crisp golden-and-sapphire star-ring resonance halo strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — majestic glowing golden-azure heavenly-pivot astrolabe formation locked at supreme brilliance with steady concentric star-ring pulses, crisp celestial meridians, and sparkling stardust inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: luminous golden-azure astrolabe rings releasing an outward cascade of shimmering star-ring ripples and fine celestial stardust; "
            "Frame 10: ornate golden meridian arcs gracefully unweaving into slender glowing gold-and-azure starlight threads; "
            "Frame 11: thinning tranquil celestial ring of sparkling antique-gold and sapphire-blue stardust motes; "
            "Frame 12: delicate fading constellation of pale-gold and azure star pinpoints on pure #000000."
        ),
        row4_frames=(
            "Frame 13: sparse dimming golden-white and sapphire stardust specks on #000000; "
            "Frame 14: tiny fading pale-gold star pinpoints on #000000; "
            "Frame 15: two or three barely visible faint gold-azure specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Blinding pure-white pivot star core, ornate luminous imperial antique-gold armillary "
            "rings contrasted with vivid celestial sapphire-azure star-ring pulses on pure #000000. "
            "STRICTLY abstract geometric astrolabe — ZERO text, ZERO generic flat yellow target."
        ),
    ),
    # 20. t3_broken-sleeve-stroke
    WaveBFlipbookSpec(
        index=20,
        stem="t3_broken-sleeve-stroke",
        art_id="broken-sleeve-stroke",
        element="metal",
        label="20. Broken Sleeve Stroke (Silver-Cyan Sleeve & Hidden Blade)",
        motif_prompt=(
            "Sweeping calligraphic silver-cyan ink-wash sleeve and hidden-blade crescent cut "
            "dissolving into drifting ink mist on pure #000000 void: high-contrast Song-Ming "
            "calligraphic luminous silver-white and pale steel-cyan silk-sleeve whip-arc snaps "
            "open to reveal a razor-blinding hidden-blade metallic crescent slash cutting diagonally "
            "across center, then unravels gracefully into drifting silver-cyan ink-mist ribbons."
        ),
        row1_frames=(
            "Frame 1: sleek luminous silver-cyan silk-brush flick emerging at lower-left interior on pure #000000; "
            "Frame 2: graceful curving Song-Ming calligraphic silver-white and steel-cyan silk-sleeve ink-wash ribbon whipping across center; "
            "Frame 3: taut billowing silver-cyan sleeve-ribbon snapping sharply taut as a blinding metallic white-cyan hidden-blade glint flashes inside its fold; "
            "Frame 4: razor-bright hidden steel-cyan blade gleam surging rapidly out of the sweeping luminous silk-sleeve arc."
        ),
        row2_frames=(
            "Frame 5: explosive sweeping silver-white hidden-blade crescent slash slicing cleanly diagonally across center alongside flowing cyan silk-ink trails; "
            "Frame 6: fierce razor-crisp metallic silver-cyan sword-light crescent cut widening with snapping silk-ribbon qi whips and bright steel sparks; "
            "Frame 7: dazzling calligraphic blade-and-sleeve flourish tearing a radiant silver-white crescent arc across the dark with fluttering luminous ink-wash ribbons strictly inside inner 62%; "
            "Frame 8: PEAK SPECTACLE — breathtaking high-contrast sweeping calligraphic silver-cyan ink-wash sleeve and blinding hidden-blade crescent cut showering crisp steel-cyan metallic sparks inside inner 62%."
        ),
        row3_frames=(
            "Frame 9: razor silver-white blade crescent softening into wide graceful drifting silver-cyan ink-wash mist ribbons; "
            "Frame 10: dispersing silky calligraphic steel-cyan brushstroke trails and glittering fine metallic spark motes; "
            "Frame 11: airy fading curl of translucent silver-white ink mist and sparse pale-cyan glints; "
            "Frame 12: delicate whisper-thin drifting silver-cyan ink-mist wisps on pure #000000."
        ),
        row4_frames=(
            "Frame 13: dimming sparse silver-white and pale-cyan metallic glints on #000000; "
            "Frame 14: tiny fading cool-silver spark pinpoints on #000000; "
            "Frame 15: two or three barely visible faint silver specks on #000000; "
            "Frame 16: 100% pure solid pitch-black (#000000) completely dissipated."
        ),
        palette_notes=(
            "Ultra-high-contrast blinding pure-white hidden-blade razor edge, luminous metallic "
            "silver and pale steel-cyan Song-Ming calligraphic silk-sleeve ink-wash brushwork on "
            "pure #000000. ZERO dim unreadable grey scraps."
        ),
    ),
)

assert len(WAVE_B_SPECS) == 20, f"Expected 20 Wave B specs, got {len(WAVE_B_SPECS)}"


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
            + random.uniform(0.15, 0.55)
        )
    if wait_sec > 0.0:
        time.sleep(wait_sec)


def build_prompt(spec: WaveBFlipbookSpec) -> str:
    """Assemble the complete text-only OpenAI generation prompt for one Wave B flipbook."""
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
    size: str = OPENAI_SQUARE_SIZE,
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
    spec: WaveBFlipbookSpec,
    api_key: str,
    model_name: str,
    quality: str,
    max_api_attempts: int = 8,
) -> tuple[bytes, str, str]:
    """Call OpenAI text-only images/generations with transient backoff and model fallback."""
    prompt = build_prompt(spec)
    active_model = model_name
    active_size = OPENAI_SQUARE_SIZE
    model_fallback_used = False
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
# Deterministic Post-Processing, Seam Verification & Deep Audit Metrics
# ---------------------------------------------------------------------------

def _rgb_to_luma(arr: np.ndarray) -> np.ndarray:
    return 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]


def _build_edge_feather_mask(
    height: int,
    width: int,
    frac: float,
    zero_margin: float,
) -> np.ndarray:
    """Build smooth 2D edge feather mask with 16px hard-zero margin -> guaranteed 0 borders."""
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


def _clean_cell_adaptive_pedestal(
    cell: np.ndarray,
    base_floor: float = PEDESTAL_FLOOR,
) -> np.ndarray:
    """Remove per-cell ambient tint/pedestal measured from the 4 outer corners of a cell."""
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


def _save_webp_zero_border(final_img: Image.Image, out_path: Path, quality: int = FLIPBOOK_WEBP_QUALITY) -> None:
    """Save RGB WebP preferring method=6, falling back if VP8 loop-filter bleeds onto border."""
    best_bytes: bytes | None = None
    best_worst = 999
    for meth in (6, 4, 2, 0):
        buf = io.BytesIO()
        final_img.save(buf, format="WEBP", quality=quality, method=meth)
        data = buf.getvalue()
        dec = np.asarray(Image.open(io.BytesIO(data)).convert("RGB"), dtype=np.uint8)
        worst = _measure_flipbook_cell_border_rgb(dec)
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


def _pearson_corr(a: np.ndarray, b: np.ndarray) -> float:
    fa = a.ravel().astype(np.float64)
    fb = b.ravel().astype(np.float64)
    sa = fa.std()
    sb = fb.std()
    if sa < 1e-6 or sb < 1e-6:
        return 0.0
    return float(np.corrcoef(fa, fb)[0, 1])


def measure_saved_webp(path: Path) -> dict[str, Any]:
    """Read back a saved 4x4 WebP and compute border, contrast, inner-ring, and motion QC metrics."""
    img = Image.open(path).convert("RGB")
    arr_u8 = np.asarray(img, dtype=np.uint8)
    arr_f32 = arr_u8.astype(np.float32)
    luma_all = _rgb_to_luma(arr_f32)

    outer_b = _measure_outer_border_rgb(arr_u8)
    cell_b = _measure_flipbook_cell_border_rgb(arr_u8)

    cells: list[np.ndarray] = []
    frame_means: list[float] = []
    for r in range(GRID_ROWS):
        for c in range(GRID_COLS):
            cell_l = luma_all[r * CELL_SIZE : (r + 1) * CELL_SIZE, c * CELL_SIZE : (c + 1) * CELL_SIZE]
            cells.append(cell_l)
            frame_means.append(round(float(cell_l.mean()), 2))

    # Inner ring (24..34px just inside the 12% = ~30px feather zone) across peak frames F5..F10
    ring_mask = np.zeros((CELL_SIZE, CELL_SIZE), dtype=bool)
    r0, r1 = 24, 34
    ring_mask[r0:r1, r0 : CELL_SIZE - r0] = True
    ring_mask[CELL_SIZE - r1 : CELL_SIZE - r0, r0 : CELL_SIZE - r0] = True
    ring_mask[r0 : CELL_SIZE - r0, r0:r1] = True
    ring_mask[r0 : CELL_SIZE - r0, CELL_SIZE - r1 : CELL_SIZE - r0] = True

    peak_ring_means: list[float] = []
    edge_hits: list[float] = []
    for idx in range(4, 10):  # F5..F10
        cl = cells[idx]
        peak_ring_means.append(float(cl[ring_mask].mean()))
        strips = [
            cl[r0:r1, r0 : CELL_SIZE - r0].mean(),
            cl[CELL_SIZE - r1 : CELL_SIZE - r0, r0 : CELL_SIZE - r0].mean(),
            cl[r0 : CELL_SIZE - r0, r0:r1].mean(),
            cl[r0 : CELL_SIZE - r0, CELL_SIZE - r1 : CELL_SIZE - r0].mean(),
        ]
        edge_hits.append(float(max(strips)))

    peak_ring_mean = round(max(peak_ring_means), 2)
    edge_hit_max = round(max(edge_hits), 2)
    corr_4_8 = round(_pearson_corr(cells[3], cells[7]), 3)
    dr = round(float(luma_all.max() - np.percentile(luma_all, 5)), 1)

    flags: list[str] = []
    if outer_b != 0 or cell_b != 0:
        flags.append("BORDER")
    if peak_ring_mean > 28.0:
        flags.append(f"RING({peak_ring_mean})")
    if edge_hit_max > 40.0:
        flags.append(f"EDGE({edge_hit_max})")
    if corr_4_8 > 0.85:
        flags.append(f"STATIC({corr_4_8})")
    if dr < 195.0:
        flags.append(f"LOW_DR({dr})")
    if frame_means[15] > 3.0:
        flags.append(f"F16({frame_means[15]})")

    return {
        "width": img.width,
        "height": img.height,
        "bytes": path.stat().st_size,
        "size_kb": round(path.stat().st_size / 1024.0, 2),
        "max_border_rgb": outer_b,
        "max_cell_border_rgb": cell_b,
        "mean_luma": round(float(luma_all.mean()), 2),
        "dr": dr,
        "peak_ring_mean": peak_ring_mean,
        "edge_hit_max": edge_hit_max,
        "corr_4_8": corr_4_8,
        "f1_mean": frame_means[0],
        "f8_mean": frame_means[7],
        "f16_mean": frame_means[15],
        "frame_means": frame_means,
        "qc_flags": flags,
    }


def process_one(
    spec: WaveBFlipbookSpec,
    api_key: str,
    model_name: str,
    quality: str,
    rebuild_only: bool,
    force_regen: bool,
) -> dict[str, Any]:
    """Generate (or reuse cached raw PNG), post-process, and save one Wave B WebP flipbook."""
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

    final_img, _pp_metrics = postprocess_flipbook_4x4(raw_img)
    _save_webp_zero_border(final_img, spec.output_path, quality=FLIPBOOK_WEBP_QUALITY)
    saved_stats = measure_saved_webp(spec.output_path)
    elapsed = round(time.perf_counter() - t0, 1)

    return {
        "index": spec.index,
        "stem": spec.stem,
        "art_id": spec.art_id,
        "element": spec.element,
        "status": status,
        "output": str(spec.output_path),
        "model_used": model_used,
        "size_used": size_used,
        "elapsed_sec": elapsed,
        **saved_stats,
    }


# ---------------------------------------------------------------------------
# Contact Sheet Builders (2 sheets x 10 flipbooks each)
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


def _extract_cell_image(sheet_img: Image.Image, frame_1based: int) -> Image.Image:
    idx = frame_1based - 1
    r, c = divmod(idx, GRID_COLS)
    cw = sheet_img.width // GRID_COLS
    ch = sheet_img.height // GRID_ROWS
    return sheet_img.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))


def build_wave_b_contact_sheet(
    specs: tuple[WaveBFlipbookSpec, ...],
    out_path: Path,
    title: str,
) -> Path:
    """Build a 2-col x 5-row contact sheet displaying [F4 | F8 | F12 | Full 4x4] for 10 flipbooks."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    font_title, font_label, font_sub = _load_fonts()

    cols = 2
    rows = (len(specs) + cols - 1) // cols
    panel_sz = 192
    card_w = panel_sz * 4 + 8
    card_h = panel_sz
    label_h = 38
    gap_x, gap_y = 26, 20
    pad = 24
    title_h = 48

    canvas_w = pad * 2 + cols * card_w + (cols - 1) * gap_x
    canvas_h = title_h + pad + rows * (label_h + card_h) + (rows - 1) * gap_y + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (6, 7, 10))
    draw = ImageDraw.Draw(sheet)
    draw.text((pad, 14), title, fill=(248, 244, 232), font=font_title)

    for idx, spec in enumerate(specs):
        r, c = divmod(idx, cols)
        x = pad + c * (card_w + gap_x)
        y_label = title_h + pad + r * (label_h + card_h + gap_y)
        y_strip = y_label + label_h

        draw.text(
            (x, y_label),
            f"{spec.index:02d}. {spec.stem} [{spec.element}]",
            fill=(255, 255, 255),
            font=font_label,
        )
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path)
            flag_str = f" !{','.join(st['qc_flags'])}" if st["qc_flags"] else " OK"
            meta = (
                f"{st['size_kb']:.1f}KB | outB={st['max_border_rgb']} cellB={st['max_cell_border_rgb']} | "
                f"dr={st['dr']:.0f} ring={st['peak_ring_mean']:.1f} edge={st['edge_hit_max']:.1f} "
                f"c48={st['corr_4_8']:.2f} F1/8/16={st['f1_mean']:.1f}/{st['f8_mean']:.1f}/{st['f16_mean']:.1f}{flag_str}"
            )
            meta_color = (255, 165, 110) if st["qc_flags"] else (168, 212, 185)
            draw.text((x, y_label + 19), meta, fill=meta_color, font=font_sub)

            for k_idx, fnum in enumerate((4, 8, 12)):
                cell = _extract_cell_image(img, fnum).resize(
                    (panel_sz, panel_sz), Image.Resampling.LANCZOS
                )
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


def build_all_contact_sheets() -> tuple[Path, Path]:
    p1 = build_wave_b_contact_sheet(
        WAVE_B_SPECS[:10],
        SHEET_1_PATH,
        "Regen Wave B (1-10) — High-Priority T3 Flipbooks (1024x1024 RGB WebP q=90 | F4, F8, F12 + Full 4x4)",
    )
    p2 = build_wave_b_contact_sheet(
        WAVE_B_SPECS[10:],
        SHEET_2_PATH,
        "Regen Wave B (11-20) — High-Priority T3 Flipbooks (1024x1024 RGB WebP q=90 | F4, F8, F12 + Full 4x4)",
    )
    return p1, p2


def write_metrics_snapshot() -> dict[str, Any]:
    """Measure all 20 Wave B flipbooks currently on disk and write metrics.json."""
    STAGING_DIR.mkdir(parents=True, exist_ok=True)
    snapshot: dict[str, Any] = {}
    for spec in WAVE_B_SPECS:
        if spec.output_path.exists():
            snapshot[spec.stem] = {
                "index": spec.index,
                "art_id": spec.art_id,
                "element": spec.element,
                "output": spec.output_path.relative_to(REPO_ROOT).as_posix(),
                **measure_saved_webp(spec.output_path),
            }
    METRICS_PATH.write_text(json.dumps(snapshot, indent=2), encoding="utf-8")
    return snapshot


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
                if cleaned.endswith(".webp"):
                    cleaned = cleaned[:-5]
                out.add(cleaned)
    return out


def _print_plan() -> None:
    print(
        f"Regen Wave B VFX Plan — {len(WAVE_B_SPECS)} T3 Flipbooks | "
        f"model={OPENAI_PRIMARY_MODEL} | quality={OPENAI_DEFAULT_QUALITY}"
    )
    print(f"Raw cache dir : {RAW_DIR}")
    print(f"Contact sheets: {SHEET_1_PATH}, {SHEET_2_PATH}\n")
    for spec in WAVE_B_SPECS:
        raw_flag = "RAW_CACHED" if spec.raw_path.exists() else "NEEDS_GEN "
        out_flag = "WEBP_OK" if spec.output_path.exists() else "MISSING"
        rel_out = spec.output_path.relative_to(REPO_ROOT).as_posix()
        print(
            f"  {spec.index:02d}. [{spec.element:7s}] {spec.stem:42s} | "
            f"{raw_flag} | {out_flag:7s} | {rel_out}"
        )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Regenerate 20 High-Priority Audited T3 Flipbooks (Regen Wave B) via OpenAI ONLY."
    )
    parser.add_argument(
        "--plan",
        action="store_true",
        help="Print the 20-flipbook Wave B plan and cache status without making API calls.",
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
        help="Subset of flipbook stem(s) (comma- or space-separated). Forces fresh regeneration unless --rebuild-only is set.",
    )
    parser.add_argument(
        "--rebuild-only",
        action="store_true",
        help="Skip OpenAI API calls; reprocess cached raw PNGs into final WebPs and rebuild both contact sheets.",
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

    known_stems = {s.stem for s in WAVE_B_SPECS}
    only_stems = _parse_id_list(args.only)

    unknown = sorted(only_stems - known_stems)
    if unknown:
        print(f"Unknown Wave B stem(s): {', '.join(unknown)}", file=sys.stderr)
        return 2

    target_specs = [s for s in WAVE_B_SPECS if not only_stems or s.stem in only_stems]
    force_regen = bool(only_stems) and not bool(args.rebuild_only)

    needs_api = (not args.rebuild_only) and any(
        force_regen or (not s.raw_path.exists()) for s in target_specs
    )
    api_key = read_openai_api_key() if needs_api else ""

    print(
        f"Regen Wave B Flipbook Generator (OpenAI ONLY): {len(target_specs)}/{len(WAVE_B_SPECS)} asset(s) | "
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
            ): spec
            for spec in target_specs
        }
        for fut in concurrent.futures.as_completed(future_map):
            spec = future_map[fut]
            try:
                res = fut.result()
                results.append(res)
                flags_str = f" FLAGS={','.join(res['qc_flags'])}" if res["qc_flags"] else " QC=OK"
                print(
                    f"[{res['status'].upper():10s}] {spec.index:02d}. {spec.stem:40s} | "
                    f"{res['model_used']} | {res['size_kb']:6.2f} KB | "
                    f"outB={res['max_border_rgb']} cellB={res['max_cell_border_rgb']} | "
                    f"dr={res['dr']:5.1f} ring={res['peak_ring_mean']:4.1f} edge={res['edge_hit_max']:4.1f} "
                    f"c48={res['corr_4_8']:.2f} F1/8/16={res['f1_mean']:.1f}/{res['f8_mean']:.1f}/{res['f16_mean']:.1f} | "
                    f"{res['elapsed_sec']}s{flags_str}",
                    flush=True,
                )
            except Exception as exc:
                errors.append((spec.stem, str(exc)))
                print(f"[ERROR     ] {spec.index:02d}. {spec.stem:40s} | {exc}", file=sys.stderr, flush=True)

    p1, p2 = build_all_contact_sheets()
    write_metrics_snapshot()
    print("\nContact sheets written:", flush=True)
    print(f"  Sheet 1 (01-10): {p1}", flush=True)
    print(f"  Sheet 2 (11-20): {p2}", flush=True)
    print(f"  Metrics JSON   : {METRICS_PATH}", flush=True)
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
