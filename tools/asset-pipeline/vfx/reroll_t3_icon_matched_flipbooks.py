#!/usr/bin/env python3
"""Re-roll 14 Tier-3 Ultimate 4x4 VFX Flipbooks using Multimodal Art Icon Reference.

Passes each art's painted icon PNG (`assets/icons/arts/...`) directly as an
`inlineData` multimodal image reference alongside a tailored icon-matched prompt
to `models/gemini-3-pro-image`, producing 1024x1024 RGB WebP 4x4 sprite sheets
on pure pitch-black (#000000) under `assets/vfx/flipbooks/t3_<art_id>.webp`.

Features:
  - Reads `icon_path`, `icon_primary_hex`, `icon_highlight_hex` from
    `assets/data/vfx_recipes.json` and `name`/`rule` from
    `assets/data/combat_library.json` (read-only).
  - Backs up previous 14 `.webp` files to `build/vfx-sfx-staging/t3_14_before/`
    before overwriting (preserves existing backups on reruns).
  - Reuses `postprocess_flipbook` and `read_gemini_api_key` from
    `gen_test_flipbooks.py`.
  - Runs the strict 5-gate automated QC with up to 2 auto-retries per sheet.
  - RPM pacing + exponential backoff on 429/500/502/503/504 (`--workers 2`).
  - Builds a 3-column comparison contact sheet (`Icon | Before | After`) at
    `build/vfx-sfx-staging/t3_14_icon_matched_compare.png`.

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/reroll_t3_icon_matched_flipbooks.py --workers 2
  python -I tools/asset-pipeline/vfx/reroll_t3_icon_matched_flipbooks.py --only ambush-talisman weigh-the-heart
  python -I tools/asset-pipeline/vfx/reroll_t3_icon_matched_flipbooks.py --compare-only
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import io
import json
import os
import random
import shutil
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid
from dataclasses import dataclass, replace
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_test_flipbooks import (  # noqa: E402
    CELL_SIZE,
    GRID_COLS,
    GRID_ROWS,
    OUT_DIR,
    PRIMARY_MODEL,
    REPO_ROOT,
    SHEET_SIZE,
    WEBP_QUALITY,
    _extract_image_bytes,
    postprocess_flipbook,
    read_gemini_api_key,
)

VFX_RECIPES_PATH = REPO_ROOT / "assets" / "data" / "vfx_recipes.json"
COMBAT_LIBRARY_PATH = REPO_ROOT / "assets" / "data" / "combat_library.json"
STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging"
BEFORE_BACKUP_DIR = STAGING_DIR / "t3_14_before"
REJECTED_DIR = STAGING_DIR / "t3_14_rejected"
COMPARE_SHEET_PATH = STAGING_DIR / "t3_14_icon_matched_compare.png"

# Strict 5-Gate Automated Flipbook QC Thresholds
QC_MAX_SEAM_LUMA = 28.0
QC_MAX_F16_MEAN = 10.0
QC_MAX_F16_P99 = 65.0
QC_MIN_CLIMAX_OVER_F1 = 1.8
QC_MIN_CLIMAX_OVER_F16 = 2.0
QC_MIN_CLIMAX_ABS = 5.0
QC_MIN_INTERFRAME_DIFF = 2.5
QC_MAX_BORDER_RING_LUMA = 18.0
QC_MAX_SINGLE_CELL_RING_LUMA = 42.0
QC_BORDER_RING_PX = 6

# Thread-safe RPM pacer
_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0
MIN_REQUEST_INTERVAL_SEC = 6.5
OPENAI_MIN_REQUEST_INTERVAL_SEC = 1.5
OPENAI_PRIMARY_MODEL = "gpt-image-2.6-sunburst"
OPENAI_FALLBACK_MODEL = "gpt-image-2"
OPENAI_EDITS_URL = "https://api.openai.com/v1/images/edits"

MULTIMODAL_CORE_DIRECTIVE = (
    "Use the attached painted xianxia art icon ONLY as the visual motif, object silhouette, "
    "and color-palette reference for this 4x4 animated VFX flipbook sprite sheet. "
    "Do NOT copy the square card frame or rectangular background — isolate and animate the "
    "iconic magical object/phenomenon from the icon against 100% pure solid pitch-black (#000000) "
    "across 16 sequential frames (4 rows x 4 columns), from tiny ignition (Frame 1) -> "
    "faithful epic peak climax matching the icon's exact signature silhouette (Frames 7-10) -> "
    "clean dissipation back to near-total pitch-black (Frame 16). "
    "ZERO grid lines, ZERO text, ZERO numbers, ZERO human figures/faces unless purely silhouette mist, "
    "generous pure-black margin inside every single cell."
)

MANDATORY_LAYOUT_RULES = (
    "EXACT 4x4 SPRITE SHEET LAYOUT: 4 columns wide by 4 rows tall = 16 equal square cells filling "
    "the 1:1 square canvas edge-to-edge with ZERO outer border and ZERO divider gutters. "
    "BACKGROUND PURITY: IGNORE and COMPLETELY STRIP the square card edge, vignette, and painted "
    "background fill from the reference icon. Every single cell MUST float freely inside one "
    "continuous, seamless 100% pure solid pitch-black (#000000) void — ZERO white/gray/colored grid "
    "lines, ZERO divider bars, ZERO square card boxes, ZERO tile panels, ZERO checkerboards, ZERO "
    "Chinese/Vietnamese/English characters, ZERO numbers, ZERO watermarks. "
    "CELL MARGIN & CAMERA: Fixed locked centered camera across all 16 cells. Keep every stage compact "
    "and centered inside the inner 68% of its invisible square cell with a wide pure pitch-black "
    "(#000000) border margin on all four sides so NO glow, beam, lightning, ring, or shard ever "
    "touches an adjacent cell. Read left-to-right, top-to-bottom (Row 1 = F1-F4, Row 2 = F5-F8, "
    "Row 3 = F9-F12, Row 4 = F13-F16). Frame 1 MUST be a tiny faint ignition spark (<5% cell area); "
    "Frames 7-10 MUST deliver the boldest, highest-contrast icon-faithful climax; Frame 16 MUST be "
    "99% pure solid pitch-black (#000000) with at most 1-2 tiny dying dust pinpoints."
)


@dataclass(frozen=True)
class IconMatchedSpec:
    """Tailored multimodal icon-matched flipbook specification for one Tier-3 art."""

    art_id: str
    directive: str
    row1: str
    row2: str
    row3: str
    row4: str
    palette_notes: str
    extra_rules: str = ""

    @property
    def sheet_id(self) -> str:
        return f"t3_{self.art_id}"


SPECS_14: tuple[IconMatchedSpec, ...] = (
    IconMatchedSpec(
        art_id="ambush-talisman",
        directive=(
            "Fanned glowing violet-white Daoist paper talisman slips fanning open in a dramatic arc "
            "and bursting into purple-white spirit seals (matching the attached icon's fanned violet "
            "talismans, purely abstract calligraphic squiggles only — ZERO readable text or letters!)."
        ),
        row1=(
            "Frame 1: tiny dim violet-white spirit spark dead-center on pure pitch-black; "
            "Frame 2: single slender glowing lavender-violet Daoist paper talisman slip materializing upright at center; "
            "Frame 3: three luminous violet-white paper talisman slips beginning to fan outward symmetrically from the base; "
            "Frame 4: five glowing violet-white Daoist paper talisman slips fanning open in a graceful curved arc with swirling purple spirit wisps."
        ),
        row2=(
            "Frame 5: fanned arc of glowing violet-white talisman slips flaring brighter with abstract luminous brush squiggles (no text) and crackling purple edges; "
            "Frame 6: fanned talisman slips snapping wide open in a dramatic semi-circular fan as concentric lavender spirit seal rings ignite behind them; "
            "Frame 7: PEAK CLIMAX — iconic fanned arc of radiant violet-white Daoist talisman slips blazing brightly inside a pulsing purple-white spirit seal aura; "
            "Frame 8: PEAK CLIMAX — dramatic burst of the fanned glowing violet-white talisman slips unleashing brilliant concentric purple-white Daoist spirit seal rings and luminous sparks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — radiant fanned violet talisman slips and expanding purple-white spirit seal shockwave pulsing at maximum brilliance; "
            "Frame 10: glowing talisman slips igniting into purple-white spirit flames along their edges and detaching outward; "
            "Frame 11: burning violet talisman slips fragmenting into glowing lavender paper-ember strips and fading seal arcs; "
            "Frame 12: swirling ribbons of dimming purple-white spirit ash and delicate lavender sparkles dispersing."
        ),
        row4=(
            "Frame 13: scattered fading violet-lavender spirit sparks and tiny glowing ash flecks on pitch-black; "
            "Frame 14: sparse tiny pale-purple light motes drifting gently on pitch-black; "
            "Frame 15: a few barely visible faint lavender pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying violet pinpoints."
        ),
        palette_notes=(
            "Song-Ming painterly xianxia talisman VFX matching the icon palette: luminous spirit-violet, "
            "radiant pearlescent lavender-white glowing paper edges, electric amethyst spirit-seal flares. "
            "Draw ONLY abstract decorative brush squiggles on the paper slips — STRICTLY ZERO readable characters or text."
        ),
    ),
    IconMatchedSpec(
        art_id="blade-thousand-cut-return",
        directive=(
            "Colossal radiant silver-white heavenly greatsword plunging vertically in the center "
            "surrounded by a storm of crisscrossing razor-silver slash arcs, then shattering into "
            "luminous steel sparks (matching the attached icon's towering silver heavenly sword)."
        ),
        row1=(
            "Frame 1: tiny dim cold silver-white blade glint near upper center on pure pitch-black; "
            "Frame 2: piercing vertical beam of radiant silver-white light forging the tip of a heavenly greatsword at upper center; "
            "Frame 3: colossal luminous silver-white heavenly greatsword materializing vertically and plunging swiftly downward through center; "
            "Frame 4: full radiant metallic silver-white greatsword slamming vertically dead-center with a bright steel impact ring at its point."
        ),
        row2=(
            "Frame 5: towering vertical silver-white heavenly greatsword gleaming brightly as three sharp diagonal silver slash arcs whip around its blade; "
            "Frame 6: accelerating storm of crisscrossing razor-silver sword-qi slash crescents orbiting the blazing vertical greatsword; "
            "Frame 7: PEAK CLIMAX — colossal radiant silver-white heavenly greatsword locked vertically dead-center enveloped by a fierce storm of crisscrossing razor-silver slash arcs; "
            "Frame 8: PEAK CLIMAX — blinding metallic silver-white burst around the upright heavenly greatsword with dense razor-sharp crisscrossing sword slashes and bright steel flares."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — incandescent white-silver greatsword silhouette flashing brilliantly at core as dozens of crisp silver slash arcs slice radially; "
            "Frame 10: heavenly greatsword cracking along blazing white-silver fracture veins as the slash storm crests outward; "
            "Frame 11: colossal silver sword shattering cleanly into flying luminous steel shards and fading crescent blade trails; "
            "Frame 12: swirling shower of glittering silver-steel sparks and thinning pale-gray sword-qi wisps."
        ),
        row4=(
            "Frame 13: scattered dimming silver-white metallic sparks and tiny blade glints on pitch-black; "
            "Frame 14: sparse tiny pale-silver steel dust specks drifting outward on pitch-black; "
            "Frame 15: a few barely visible faint silver-white pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying silver pinpoints."
        ),
        palette_notes=(
            "Song-Ming painterly xianxia Metal-sword VFX matching the icon palette: gleaming celestial silver-white, "
            "cool forged steel-gray metallic facets, blinding pearlescent blade-edge highlights against pitch-black."
        ),
    ),
    IconMatchedSpec(
        art_id="earth-mountain-presses-sky",
        directive=(
            "Massive inverted molten-ochre & gold mountain peak meteor plunging down from above and "
            "slamming into a roaring concentric fiery-earth crater shockwave (monumental crushing "
            "inverted mountain silhouette matching the attached icon — NOT a small cute mound!)."
        ),
        row1=(
            "Frame 1: tiny dim molten-ochre ember spark near upper center on pure pitch-black; "
            "Frame 2: jagged downward-pointing tip of a huge dark-basalt mountain peak rim-lit in fiery ochre breaking into upper center; "
            "Frame 3: massive inverted craggy mountain peak meteor plunging downward, streaked with roaring molten-gold atmospheric fire; "
            "Frame 4: monumental inverted ochre-and-gold mountain mass plummeting heavily toward lower center with blazing magma seams."
        ),
        row2=(
            "Frame 5: colossal inverted molten-ochre mountain peak striking lower center in a blinding golden-amber impact flash; "
            "Frame 6: monumental crushing mountain peak driving down into a roaring concentric fiery-ochre earth crater ring; "
            "Frame 7: PEAK CLIMAX — massive inverted molten-ochre and burnished-gold mountain peak meteor locked in thunderous impact atop blazing concentric fiery-earth shockwave rings and erupting boulders; "
            "Frame 8: PEAK CLIMAX — cataclysmic seismic explosion beneath the towering inverted mountain peak with intense golden magma fissures, flying craggy rock chunks, and roaring amber shockwaves."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — blazing honey-gold and molten-ochre seismic shockwave rings expanding forcefully around the glowing fractured mountain silhouette; "
            "Frame 10: monumental mountain peak breaking apart into tumbling fiery-edged basalt slabs and billowing golden-ochre dust rings; "
            "Frame 11: glowing ochre stone fragments crumbling smoothly into swirling warm amber dust clouds and bright earth embers; "
            "Frame 12: softening rings of luminous ochre mineral dust and drifting molten-gold sparks."
        ),
        row4=(
            "Frame 13: scattered dimming warm-ochre rock embers and faint amber dust wisps on pitch-black; "
            "Frame 14: sparse tiny golden-ochre grit specks fading gently on pitch-black; "
            "Frame 15: a few barely visible faint amber dust pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying amber pinpoints."
        ),
        palette_notes=(
            "Monumental Song-Ming painterly xianxia Earth-cataclysm VFX matching the icon palette: deep charred "
            "basalt rock sharply rim-lit in blazing molten-ochre, burnished bronze-gold, and incandescent amber "
            "crater fire. Keep the silhouette jagged, imposing, and monumental — NEVER a cute rounded hill."
        ),
    ),
    IconMatchedSpec(
        art_id="eclipse-heaven-light-slash",
        directive=(
            "Blazing diagonal violet-white & gold eclipse sword-slash cleaving clean across a dark "
            "solar-eclipse ring in a violent cross-flare burst, dissolving into violet-silver sparks "
            "(matching the attached icon's diagonal luminous blade cleaving an eclipse halo)."
        ),
        row1=(
            "Frame 1: tiny dim violet-gold spark dead-center on pure pitch-black; "
            "Frame 2: crisp glowing violet-and-gold solar-eclipse corona ring encircling a dark pitch-black central disk; "
            "Frame 3: dark solar-eclipse ring blazing brighter with violet-silver coronal wisps as a sharp diagonal light glint charges at upper-right; "
            "Frame 4: blazing diagonal violet-white and pale-gold heavenly blade streak slicing swiftly down across the upper half of the eclipse ring."
        ),
        row2=(
            "Frame 5: luminous diagonal eclipse sword-slash cleaving completely through the dark solar-eclipse ring with a searing white-gold impact cut; "
            "Frame 6: cleaved eclipse ring splitting apart along the diagonal slash line as violent violet-white and gold cross-flares erupt; "
            "Frame 7: PEAK CLIMAX — iconic blazing diagonal violet-white & pale-gold heavenly sword-slash bisecting the glowing dark solar-eclipse ring in a blinding cross-flare starburst; "
            "Frame 8: PEAK CLIMAX — explosive dual-tone violet-silver and golden corona burst radiating sharply from the diagonal eclipse cleave with flying astral sparks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — intense violet-white diagonal light-slash and fractured eclipse halo flaring brightly with swirling amethyst-gold sparks; "
            "Frame 10: diagonal blade-flare narrowing as the split eclipse corona arcs separate and curve outward into glowing ribbons; "
            "Frame 11: fractured eclipse ring and slash light dissolving into swirling violet-silver stardust and pale-gold wisps; "
            "Frame 12: softening violet-lavender light arcs and glittering silver-violet sparks dispersing."
        ),
        row4=(
            "Frame 13: scattered dimming violet-silver sparks and faint lavender corona wisps on pitch-black; "
            "Frame 14: sparse tiny pale-violet and silver specks fading gently on pitch-black; "
            "Frame 15: a few barely visible faint lavender-silver pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying violet-silver pinpoints."
        ),
        palette_notes=(
            "High-contrast Song-Ming painterly xianxia eclipse-blade VFX matching the icon palette: deep royal "
            "eclipse-violet, blinding violet-white slash core, luminous silver-lavender sparks, and sharp "
            "celestial pale-gold coronal edge highlights against pitch-black."
        ),
    ),
    IconMatchedSpec(
        art_id="frozen-marrow-pact",
        directive=(
            "Luminous frost-encrusted ice-blue scroll / pact cylinder sealed with a glowing crimson "
            "wax seal snapping open and erupting into jagged glacial shards and a pulsing crimson-ice "
            "aura (matching the attached icon's frosted ice-blue pact scroll with red seal)."
        ),
        row1=(
            "Frame 1: tiny dim glacial-cyan frost spark dead-center on pure pitch-black; "
            "Frame 2: slender luminous frost-encrusted ice-blue pact scroll cylinder crystallizing vertically at center; "
            "Frame 3: frosted translucent ice-blue scroll glowing clearly, bound around its waist by a bright glowing crimson wax seal medallion; "
            "Frame 4: jagged icy frost crystals sprouting along the scroll ends as the glowing crimson wax seal flares with intense red energy."
        ),
        row2=(
            "Frame 5: glowing crimson wax seal cracking sharply in half with blazing scarlet-white fracture lines as the frozen scroll vibrates; "
            "Frame 6: frost-encrusted ice-blue pact scroll snapping violently open, releasing a blinding burst of cyan frost light and crimson blood-pact mist; "
            "Frame 7: PEAK CLIMAX — snapped-open luminous ice-blue frost pact scroll erupting outward into razor-sharp jagged glacial crystal shards surrounded by a dramatic pulsing crimson-and-ice aura ring; "
            "Frame 8: PEAK CLIMAX — explosive glacial-crimson pact burst with flying diamond ice-blue shards, shattered glowing crimson seal embers, and swirling frost-blood energy rings."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — vibrant icy-cyan crystal starburst and pulsing crimson-scarlet pact halo shining brightly inside generous black margin; "
            "Frame 10: unrolled frost scroll silhouette sublimating into sweeping jagged ice splinters and crimson-tinged frost ribbons; "
            "Frame 11: dispersing glittering glacier-cyan ice shards and fading scarlet-pink mist wisps; "
            "Frame 12: softening icy-aqua crystal dust and delicate dimming crimson ember specks."
        ),
        row4=(
            "Frame 13: scattered fading pale-cyan frost flecks and tiny glowing ruby sparks on pitch-black; "
            "Frame 14: sparse tiny glacial-white ice specks drifting slowly on pitch-black; "
            "Frame 15: a few barely visible faint ice-blue pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying icy-cyan pinpoints."
        ),
        palette_notes=(
            "Song-Ming painterly xianxia frost-pact VFX matching the icon palette: luminous glacial ice-blue, "
            "crystalline frost-aqua highlights, dramatically contrasted with a vivid glowing crimson-cinnabar "
            "wax seal and pulsing crimson-ice aura. ZERO readable text on the scroll."
        ),
    ),
    IconMatchedSpec(
        art_id="last-light-on-the-field",
        directive=(
            "Blazing golden sunset lightning-bolts and radiant heavenly sunbeams crashing down "
            "vertically into an exploding golden shockwave ring on the field (epic monumental golden "
            "lightstorm matching the attached icon — ZERO cute puffy clouds!)."
        ),
        row1=(
            "Frame 1: tiny dim warm sunset-gold glint near upper center on pure pitch-black; "
            "Frame 2: slender piercing shafts of radiant golden sunset sunbeams stabbing vertically downward from upper center; "
            "Frame 3: jagged blinding white-gold heavenly lightning bolts tearing straight down inside a widening shaft of sunset-gold rays; "
            "Frame 4: multiple blazing golden lightning bolts and radiant amber sunbeams slamming into lower center with a fierce flash."
        ),
        row2=(
            "Frame 5: thunderous golden impact igniting an expanding horizontal-perspective golden shockwave ring at lower center while sunbeams roar downward; "
            "Frame 6: blazing sunset-gold lightning forks branching sharply outward around the crashing golden lightstorm column; "
            "Frame 7: PEAK CLIMAX — epic monumental lightstorm of blazing golden sunset lightning-bolts and piercing heavenly sunbeams crashing vertically into an exploding golden-amber shockwave ring; "
            "Frame 8: PEAK CLIMAX — blinding white-gold heavenly radiance erupting across the exploding golden ground shockwave ring with fierce forked golden lightning and ascending solar sparks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — majestic golden sunset lightning storm and radiant concentric field shockwave pulsing at full golden brilliance; "
            "Frame 10: vertical golden sunbeams thinning into luminous curtains as the lightning forks splinter into bright gold static arcs; "
            "Frame 11: exploding shockwave ring breaking into sweeping warm amber-gold light ribbons and rising embers; "
            "Frame 12: softening golden sunset light-rays and scattered drifting amber-gold sparks."
        ),
        row4=(
            "Frame 13: scattered dimming warm-gold sparks and faint sunset-amber light wisps on pitch-black; "
            "Frame 14: sparse tiny glowing honey-gold dust specks drifting upward on pitch-black; "
            "Frame 15: a few barely visible faint pale-gold pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying golden pinpoints."
        ),
        palette_notes=(
            "Epic Song-Ming painterly xianxia heavenly-lightstorm VFX matching the icon palette: blazing sunset "
            "amber-gold, incandescent white-gold lightning cores, rich burnished golden sunbeams. Keep it fierce "
            "and monumental — STRICTLY ZERO cute cartoon clouds or fluffy puffs."
        ),
    ),
    IconMatchedSpec(
        art_id="nine-shao-first-movement",
        directive=(
            "Flaming antique-gold & vermilion Daoist bamboo panpipes (`Tiêu` / classical stepped "
            "paixiao bamboo flute bundle) igniting at the base and unleashing swirling fiery musical "
            "flame-streams upward (Song-Ming painterly fire-pipes matching the attached icon — ZERO "
            "modern equalizer bars!)."
        ),
        row1=(
            "Frame 1: tiny dim warm cinnabar-gold spark near lower center on pure pitch-black; "
            "Frame 2: curved lower binding cord of antique-gold Daoist bamboo panpipes igniting warmly at lower center; "
            "Frame 3: graceful graduated row of classical bamboo panpipes (`Tiêu`) glowing in antique-gold and vermilion emerging cleanly upright; "
            "Frame 4: full classical stepped bamboo panpipes blazing warmly along their base as small curling golden-orange flame tongues awaken at the pipe tops."
        ),
        row2=(
            "Frame 5: fiery musical streams of molten-gold and vermilion flame surging gracefully upward from the glowing antique-gold bamboo panpipes; "
            "Frame 6: swirling calligraphic flame-ribbons rising in twin S-curved musical plumes above the radiant painted fire-pipes; "
            "Frame 7: PEAK CLIMAX — iconic flaming antique-gold & vermilion Daoist bamboo panpipes blazing magnificently at center, unleashing soaring swirling fiery musical flame-streams and sparks upward; "
            "Frame 8: PEAK CLIMAX — triumphant orchestral eruption of curling cinnabar-orange and incandescent white-gold musical flame ribbons streaming skyward from the luminous bamboo panpipes."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — radiant antique-gold bamboo panpipes enveloped in dancing spiral fire-streams and showering golden musical sparks; "
            "Frame 10: panpipes silhouette softening into pure golden flame as the swirling fiery musical ribbons rise and unfurl; "
            "Frame 11: graceful ascending calligraphic wisps of vermilion-gold fire and bright drifting sparks dispersing; "
            "Frame 12: thinning curled amber-orange flame trails and delicate warm golden ember motes."
        ),
        row4=(
            "Frame 13: scattered dimming cinnabar-gold embers and faint fiery wisps drifting upward on pitch-black; "
            "Frame 14: sparse tiny warm golden sparks fading gently on pitch-black; "
            "Frame 15: a few barely visible faint amber-gold pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying golden pinpoints."
        ),
        palette_notes=(
            "Song-Ming painterly xianxia fire-music VFX matching the icon palette: antique gilded bamboo gold, "
            "blazing cinnabar-vermilion flame ribbons, incandescent honey-gold highlights. Render authentic organic "
            "classical Chinese bamboo panpipes tied with ornamental cord — STRICTLY ZERO modern audio equalizer "
            "bars, ZERO glowing digital rectangles."
        ),
    ),
    IconMatchedSpec(
        art_id="nine-shao-next-movement",
        directive=(
            "Sweeping S-curve ribbons of blazing cinnabar-orange and molten-gold fire dancing fluidly "
            "in an ascending calligraphic flame-wave spiral (matching the attached icon's flowing "
            "painterly fire-wave ribbons — STRICTLY ZERO mathematical infinity `∞` symbol or closed figure-8!)."
        ),
        row1=(
            "Frame 1: tiny dim molten-gold ember spark near lower center on pure pitch-black; "
            "Frame 2: single slender fluid S-curve brushstroke of blazing cinnabar-orange fire unfurling upward from lower center; "
            "Frame 3: graceful sweeping S-curve flame ribbon curling dynamically upward with a trailing molten-gold spark wake; "
            "Frame 4: twin open S-curved ribbons of blazing cinnabar-orange and warm gold fire weaving upward in an ascending open wave."
        ),
        row2=(
            "Frame 5: fluid calligraphic flame-wave ribbons accelerating upward in an energetic open spiral arc throwing bright embers; "
            "Frame 6: sweeping asymmetrical ribbons of incandescent cinnabar-vermilion and molten-gold fire swelling into a vivid ascending flame dance; "
            "Frame 7: PEAK CLIMAX — majestic sweeping S-curve ribbons of blazing cinnabar-orange and molten-gold fire dancing fluidly in a sweeping ascending calligraphic flame-wave spiral with bright spark trails; "
            "Frame 8: PEAK CLIMAX — radiant peak crescendo of layered flowing fiery silk-like brush ribbons surging upward in open S-waves with incandescent white-gold cores and swirling embers."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — vibrant dancing cinnabar-orange and liquid-gold calligraphic fire ribbons cresting gracefully inside generous pitch-black margin; "
            "Frame 10: sweeping S-curve flame waves stretching upward and separating into delicate curled fiery ribbons; "
            "Frame 11: thinning cinnabar-gold calligraphic wisps uncurling cleanly into drifting glowing sparks; "
            "Frame 12: graceful fading orange-gold flame tendrils and warm ember dust floating upward."
        ),
        row4=(
            "Frame 13: scattered dimming cinnabar-orange embers and tiny golden sparks on pitch-black; "
            "Frame 14: sparse tiny warm molten-gold dust specks drifting upward on pitch-black; "
            "Frame 15: a few barely visible faint orange-gold pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying warm-gold pinpoints."
        ),
        palette_notes=(
            "Expressive Song-Ming Chinese calligraphic fire-dance VFX matching the icon palette: vibrant "
            "cinnabar-orange, incandescent molten-gold cores, silky flowing brush-painted flame waves. "
            "CRITICAL: Keep every curve an open flowing S-wave or ascending spiral — STRICTLY ZERO closed "
            "figure-8 loops and ZERO mathematical infinity (∞) symbols."
        ),
    ),
    IconMatchedSpec(
        art_id="penumbra-mirror-ward",
        directive=(
            "Split half-golden-sunlight / half-violet-shadow hexagonal Daoist eclipse mirror barrier "
            "materializing crisply with radiating dual-tone light/shadow flares and dissolving cleanly "
            "(matching the attached icon's split gold-and-violet hexagonal eclipse mirror)."
        ),
        row1=(
            "Frame 1: tiny dim dual-tone gold-and-violet spark dead-center on pure pitch-black; "
            "Frame 2: crisp glowing vertical split line igniting at center — golden sunlight on the left, luminous royal-violet on the right; "
            "Frame 3: sleek hexagonal Daoist mirror frame expanding symmetrically around the split core, left half radiant gold, right half deep luminous violet; "
            "Frame 4: full crisp hexagonal eclipse mirror barrier locking into shape with shimmering golden-sunlight and violet-shadow facets."
        ),
        row2=(
            "Frame 5: split half-golden / half-violet hexagonal mirror barrier brightening intensely as concentric dual-tone light-and-shadow ward arcs orbit its rim; "
            "Frame 6: radiant golden sun-flares bursting from the left facets while vivid amethyst-violet crescent shadow-flares surge from the right facets; "
            "Frame 7: PEAK CLIMAX — iconic split half-golden-sunlight / half-violet-shadow hexagonal Daoist eclipse mirror barrier gleaming crisply with balanced radiating dual-tone light/shadow flares; "
            "Frame 8: PEAK CLIMAX — blinding dual-tone eclipse barrier pulse with crisp gilded sunburst rays on the golden half and electric royal-violet shadow arcs on the violet half."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — resonant hexagonal dual-tone mirror ward shimmering at full protective brilliance with orbiting gold and violet sparks; "
            "Frame 10: hexagonal mirror facets delicately fracturing along bright silver-white geometric lines; "
            "Frame 11: split golden-sunlight and violet-shadow crystal panes dissolving into swirling dual-tone light shards; "
            "Frame 12: graceful fading ribbons of warm gold and royal-violet light motes drifting outward."
        ),
        row4=(
            "Frame 13: scattered dimming golden and violet sparkles floating softly on pitch-black; "
            "Frame 14: sparse tiny pale-gold and lavender dust specks fading on pitch-black; "
            "Frame 15: a few barely visible faint gold-violet pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying gold-violet pinpoints."
        ),
        palette_notes=(
            "Crisp Song-Ming painterly xianxia dual-tone ward VFX matching the icon palette: radiant warm "
            "golden sunlight (#F2C676) cleanly split against luminous royal eclipse-violet (#6A2294 / #BF7BD7), "
            "sharp geometric hexagonal mirror bevels glowing cleanly against pitch-black."
        ),
    ),
    IconMatchedSpec(
        art_id="stilled-instant",
        directive=(
            "Luminous crystalline ice-blue & silver celestial hourglass forming in glowing frost rings, "
            "halting with a sharp freezing shockwave pulse, and shattering into icy dust (matching the "
            "attached icon's ornate crystalline ice-blue celestial hourglass)."
        ),
        row1=(
            "Frame 1: tiny crisp pale ice-blue crystal spark dead-center on pure pitch-black; "
            "Frame 2: delicate concentric glowing frost-blue ring and vertical silver-ice axis line igniting at center; "
            "Frame 3: graceful twin glass-like crystalline bulbs of an ice-blue & silver celestial hourglass crystallizing inside glowing frost rings; "
            "Frame 4: full ornate luminous crystalline ice-blue & silver celestial hourglass gleaming upright with shimmering silver frost-sand flowing through its waist."
        ),
        row2=(
            "Frame 5: trickling silver-cyan frost-sand abruptly freezing solid mid-stream as sharp crystalline ice spikes lock around the hourglass frame; "
            "Frame 6: frozen celestial hourglass flaring with blinding icy-white temporal tension as tight frost-crystal shock rings gather around its waist; "
            "Frame 7: PEAK CLIMAX — iconic luminous crystalline ice-blue & silver celestial hourglass halted in razor-sharp frozen stillness, erupting with a crisp radial freezing shockwave ring and diamond frost glints; "
            "Frame 8: PEAK CLIMAX — dazzling frozen-time starburst radiating from the crystalline ice-blue celestial hourglass with blinding silver-cyan refraction rings and suspended frost crystals."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — pristine glowing ice-blue hourglass vibrating along blinding white-aqua fracture veins right at the instant of shatter; "
            "Frame 10: crystalline celestial hourglass cleanly shattering outward into hundreds of glittering silver-cyan crystal shards and icy sand; "
            "Frame 11: swirling radial burst of translucent ice-blue glass splinters and cold shimmering frost mist; "
            "Frame 12: softening frosty vapor curls and scattered sparkling pale-silver ice dust."
        ),
        row4=(
            "Frame 13: scattered dimming ice-cyan crystal flecks and faint cold mist wisps on pitch-black; "
            "Frame 14: sparse tiny pale-silver frost dust specks drifting slowly on pitch-black; "
            "Frame 15: a few barely visible faint ice-blue pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying icy-silver pinpoints."
        ),
        palette_notes=(
            "Crisp Song-Ming painterly xianxia frost-time VFX matching the icon palette: luminous glacier "
            "ice-blue (#64C3E4), pale diamond-cyan highlights (#A8E4EE), gleaming metallic celestial silver "
            "hourglass filigree. ZERO numerals, ZERO letters, ZERO text."
        ),
    ),
    IconMatchedSpec(
        art_id="stone-warden-call",
        directive=(
            "Colossal glowing antique-gold & basalt stone-warden golem torso/fists rising out of "
            "cracked molten-earth fissures in a fierce golden shockwave, then crumbling into glowing "
            "amber dust (matching the attached icon's rugged elemental stone-warden golem silhouette)."
        ),
        row1=(
            "Frame 1: tiny dim molten-amber earth spark at lower center on pure pitch-black; "
            "Frame 2: jagged glowing golden-amber tectonic fissure cracks splitting open across lower center; "
            "Frame 3: heavy dark-basalt stone shoulders and glowing antique-gold veined rock fists heaving upward out of the molten fissures; "
            "Frame 4: rugged monumental stone-warden golem torso and massive carved stone fists rising boldly upright, blazing with molten-gold seams."
        ),
        row2=(
            "Frame 5: colossal glowing antique-gold & basalt stone-warden golem torso locking into towering guardian posture with raised heavy fists and swirling ochre earth rings; "
            "Frame 6: ancient stone-warden golem flaring fiercely along its glowing amber chest-cracks and fists as concentric golden shockwaves surge beneath it; "
            "Frame 7: PEAK CLIMAX — iconic colossal glowing antique-gold & basalt stone-warden golem torso and massive clenched stone fists surging out of blazing cracked molten-earth fissures in a fierce golden shockwave; "
            "Frame 8: PEAK CLIMAX — tremendous gilded-ochre earth shockwave eruption bursting radially around the blazing basalt stone-warden golem silhouette with flying molten rock chunks and golden sparks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — fierce antique-gold seismic aura pulsing brightly across the towering stone-warden golem torso and expanding golden tremor rings; "
            "Frame 10: stone-warden golem torso and fists fracturing along bright amber seams into suspended glowing basalt blocks; "
            "Frame 11: glowing carved rock chunks crumbling smoothly into swirling antique-gold earth dust and bright amber embers; "
            "Frame 12: softening terracotta-ochre dust ribbons and scattered warm golden mineral sparks."
        ),
        row4=(
            "Frame 13: scattered dimming antique-gold stone embers and faint ochre dust wisps on pitch-black; "
            "Frame 14: sparse tiny warm amber-ochre grit specks drifting gently on pitch-black; "
            "Frame 15: a few barely visible faint golden-ochre pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying amber pinpoints."
        ),
        palette_notes=(
            "Monumental Song-Ming painterly xianxia earth-golem VFX matching the icon palette: rugged dark "
            "basalt stone sharply rim-lit in glowing antique-gold (#E9BB7E) and molten terracotta-amber (#BD7A34). "
            "Pure elemental carved-stone golem silhouette with glowing abstract fissure eyes/core — NO human skin."
        ),
    ),
    IconMatchedSpec(
        art_id="stormcloud-familiar",
        directive=(
            "Menacing crackling violet thundercloud spirit familiar with two piercing glowing "
            "white-violet eyes swelling and discharging jagged lightning bolts outward, then fading "
            "into violet thunder-mist (matching the attached icon's fierce eyed violet stormcloud spirit)."
        ),
        row1=(
            "Frame 1: tiny flickering electric-violet static spark dead-center on pure pitch-black; "
            "Frame 2: tight swirling dark-amethyst cloud wisp coalescing at center with a faint electric-lilac rim; "
            "Frame 3: rolling Song-Ming stylized violet thundercloud spirit swelling sharply as two piercing glowing white-violet eyes ignite fiercely inside it; "
            "Frame 4: menacing crackling violet thundercloud spirit familiar flaring brightly, its two glowing white-violet eyes glaring intensely amid snapping static arcs."
        ),
        row2=(
            "Frame 5: fierce violet thundercloud familiar swelling wider with billowing electric-purple storm curls and jagged nascent lightning tendrils; "
            "Frame 6: crackling plasma arcs racing across the furious eyed thundercloud spirit as its white-violet eyes flare blindingly bright; "
            "Frame 7: PEAK CLIMAX — iconic menacing crackling violet thundercloud spirit familiar with two piercing glowing white-violet eyes glaring fiercely while discharging jagged white-violet lightning bolts radially outward; "
            "Frame 8: PEAK CLIMAX — explosive electric tempest around the roaring eyed violet thundercloud spirit with wild branching violet-white lightning forks and surging storm-mist coils."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — intense violet-and-lilac electric web pulsing brightly around the glowing white-violet spirit eyes and swirling thundercloud silhouette; "
            "Frame 10: jagged lightning forks snapping off into drifting electric filaments as the fierce spirit eyes begin dimming; "
            "Frame 11: thundercloud spirit unwinding softly into airy curling violet thunder-mist ribbons and flickering static sparks; "
            "Frame 12: softening translucent amethyst-lilac mist swirls and scattered tiny purple static sparks."
        ),
        row4=(
            "Frame 13: scattered dimming lilac-violet static sparks and faint thunder-mist wisps on pitch-black; "
            "Frame 14: sparse tiny pale-violet electric specks drifting outward on pitch-black; "
            "Frame 15: a few barely visible faint lilac pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying pale-violet pinpoints."
        ),
        palette_notes=(
            "Fierce Song-Ming painterly xianxia thunder-spirit VFX matching the icon palette: menacing deep "
            "storm-violet clouds rim-lit in electric amethyst (#AC63E4) and blinding white-lilac (#D8A3EE), "
            "with two unmistakable piercing glowing white-violet eyes at its core."
        ),
    ),
    IconMatchedSpec(
        art_id="thunder-ninth-verdict",
        directive=(
            "Massive descending violet-gold imperial thunder-seal / heavy Daoist judgment bell "
            "crashing down onto expanding concentric lightning shockwave rings (matching the attached "
            "icon's imposing violet-gold thunder judgment bell/seal, abstract ornament ONLY — ZERO text!)."
        ),
        row1=(
            "Frame 1: tiny flickering violet-gold thunder spark near upper center on pure pitch-black; "
            "Frame 2: gleaming antique-gold crown and rim of a massive heavy Daoist judgment bell / thunder-seal emerging at upper center amid crackling violet arcs; "
            "Frame 3: colossal ornate violet-and-gold imperial judgment bell descending heavily through center trailed by vertical white-violet lightning streams; "
            "Frame 4: heavy violet-gold judgment bell plummeting downward with blazing gilded cloud-scroll ornament (zero text) as a bright lightning flash erupts beneath its rim."
        ),
        row2=(
            "Frame 5: massive violet-gold imperial judgment bell slamming down onto lower center, igniting a blinding white-violet and gold thunderclap flash; "
            "Frame 6: ringing heavy Daoist judgment bell sending fierce expanding concentric violet-and-gold lightning shockwave rings outward from its base; "
            "Frame 7: PEAK CLIMAX — iconic massive descending violet-gold imperial thunder-seal / heavy Daoist judgment bell crashing down onto blazing expanding concentric lightning shockwave rings and forked thunderbolts; "
            "Frame 8: PEAK CLIMAX — thunderous heavenly verdict eruption with the monumental glowing violet-gold judgment bell resonating amid wild violet-white lightning forks and gilded shock rings."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — resonant royal-violet and antique-gold electric shockwave rings booming outward around the blazing judgment bell silhouette; "
            "Frame 10: judgment bell silhouette turning ethereal and translucent as concentric crackling violet lightning rings expand and fragment; "
            "Frame 11: dissolving golden bell filigree and disconnected jagged violet lightning arcs dispersing cleanly; "
            "Frame 12: softening purple-gold acoustic thunder ripples and fading static spark dust."
        ),
        row4=(
            "Frame 13: scattered dimming violet-purple static sparks and tiny antique-gold flecks on pitch-black; "
            "Frame 14: sparse tiny pale-lavender and gold electric specks fading on pitch-black; "
            "Frame 15: a few barely visible faint violet-gold pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying violet-gold pinpoints."
        ),
        palette_notes=(
            "Monumental Song-Ming painterly xianxia heavenly-tribulation VFX matching the icon palette: royal "
            "tribulation violet (#A752C7), electric lilac-white lightning (#D799E2), and burnished imperial "
            "antique-gold trim. Use ONLY abstract cloud-scroll ornament on the bell/seal — STRICTLY ZERO text or characters."
        ),
    ),
    IconMatchedSpec(
        art_id="weigh-the-heart",
        directive=(
            "Radiant silver-white celestial Balance Scales of Justice materializing cleanly in "
            "blinding metallic light, tipping in solemn verdict with a surging silver judgment burst, "
            "then dissolving into silver sparks (matching the attached icon's iconic silver balance scales)."
        ),
        row1=(
            "Frame 1: tiny crisp pale silver-white metallic glint dead-center on pure pitch-black; "
            "Frame 2: slender upright gleaming silver-white balance pillar and top fulcrum igniting cleanly at center; "
            "Frame 3: horizontal metallic crossbar and twin suspended silver chains with balance pans materializing symmetrically; "
            "Frame 4: full radiant silver-white celestial Balance Scales of Justice shining crisply at level balance with cool steel-silver aura rings."
        ),
        row2=(
            "Frame 5: luminous celestial Balance Scales glowing intensely as one gleaming scale pan begins tipping solemnly downward under radiant judgment light; "
            "Frame 6: Balance Scales tipping decisively in solemn verdict as a brilliant blinding silver-white light flare gathers at the fulcrum and lower pan; "
            "Frame 7: PEAK CLIMAX — iconic radiant silver-white celestial Balance Scales of Justice tipped in solemn verdict, erupting with a surging metallic silver judgment starburst and crisp concentric steel-silver rings; "
            "Frame 8: PEAK CLIMAX — blinding pearlescent silver-white verdict burst radiating outward from the tipped celestial Balance Scales with sharp metallic light rays and shimmering steel sparks."
        ),
        row3=(
            "Frame 9: PEAK CLIMAX — solemn glowing silver-white Balance Scales silhouette shining brightly inside a radiant expanding judgment halo and floating silver sparks; "
            "Frame 10: celestial scales turning translucent and fragmenting cleanly into rising streams of glittering silver-white sparks; "
            "Frame 11: dissolving metallic crossbar and scale pan contours scattering into swirling silver-steel spark ribbons; "
            "Frame 12: softening pale silver-blue mist wisps and fine glittering metallic dust dispersing."
        ),
        row4=(
            "Frame 13: scattered dimming silver-white sparks and tiny steel-blue glints on pitch-black; "
            "Frame 14: sparse tiny pale-silver light motes fading gently on pitch-black; "
            "Frame 15: a few barely visible faint silver-white pinpoints on pitch-black; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying silver pinpoints."
        ),
        palette_notes=(
            "Noble Song-Ming painterly xianxia Metal-judgment VFX matching the icon palette: radiant celestial "
            "silver-white (#C3CED7), polished cool steel-slate (#758496), blinding pearlescent white metallic "
            "highlights popping sharply against pitch-black. ZERO text or numbers."
        ),
    ),
)


@dataclass
class ArtMetadata:
    """Read-only art metadata loaded from vfx_recipes.json and combat_library.json."""

    art_id: str
    name: str
    rule: str
    icon_path: Path
    primary_hex: str
    highlight_hex: str


@dataclass
class QCResult:
    """Structured result of the 5 strict automated flipbook QC gates."""

    passed: bool
    reasons: list[str]
    metrics: dict[str, Any]


def load_art_metadata(art_ids: list[str]) -> dict[str, ArtMetadata]:
    """Load icon_path, primary/highlight hex, name, and rule from repo JSON data."""
    recipes_doc = json.loads(VFX_RECIPES_PATH.read_text(encoding="utf-8"))
    combat_doc = json.loads(COMBAT_LIBRARY_PATH.read_text(encoding="utf-8"))

    recipes_arts = recipes_doc.get("arts", {})
    combat_arts_raw = combat_doc.get("arts", {})
    if isinstance(combat_arts_raw, list):
        combat_arts = {a["id"]: a for a in combat_arts_raw if isinstance(a, dict) and "id" in a}
    else:
        combat_arts = combat_arts_raw

    out: dict[str, ArtMetadata] = {}
    for aid in art_ids:
        rec = recipes_arts.get(aid)
        if not isinstance(rec, dict):
            raise KeyError(f"Art '{aid}' not found in {VFX_RECIPES_PATH}")
        lib = combat_arts.get(aid, {})
        icon_res = str(rec.get("icon_path") or lib.get("icon_path") or "")
        if not icon_res:
            raise ValueError(f"Art '{aid}' is missing icon_path")
        icon_rel = icon_res.removeprefix("res://")
        icon_abs = REPO_ROOT / icon_rel
        if not icon_abs.exists():
            raise FileNotFoundError(f"Icon PNG missing for '{aid}': {icon_abs}")
        out[aid] = ArtMetadata(
            art_id=aid,
            name=str(lib.get("name") or aid),
            rule=str(lib.get("rule") or "").strip(),
            icon_path=icon_abs,
            primary_hex=str(rec.get("icon_primary_hex") or "#FFFFFF"),
            highlight_hex=str(rec.get("icon_highlight_hex") or "#FFFFFF"),
        )
    return out


def backup_existing_flipbooks(specs: list[IconMatchedSpec]) -> list[str]:
    """Back up previous flipbooks to build/vfx-sfx-staging/t3_14_before/ if not already backed up."""
    BEFORE_BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    backed_up: list[str] = []
    for spec in specs:
        src = OUT_DIR / f"{spec.sheet_id}.webp"
        dst = BEFORE_BACKUP_DIR / f"{spec.sheet_id}.webp"
        if src.exists() and not dst.exists():
            shutil.copy2(src, dst)
            backed_up.append(spec.sheet_id)
    return backed_up


def build_multimodal_prompt(spec: IconMatchedSpec, meta: ArtMetadata) -> str:
    """Build the full multimodal prompt pairing the icon reference with frame-by-frame directives."""
    extra = f" {spec.extra_rules}" if spec.extra_rules else ""
    rule_snippet = meta.rule[:220] if meta.rule else ""
    return (
        f"{MULTIMODAL_CORE_DIRECTIVE} "
        f"{MANDATORY_LAYOUT_RULES} "
        f"ART IDENTITY: {meta.name} (palette primary {meta.primary_hex}, highlight {meta.highlight_hex}). "
        f"COMBAT FANTASY: {rule_snippet} "
        f"ICON-MATCHED DIRECTIVE: {spec.directive} "
        f"ROW 1 (top row, left to right): {spec.row1} "
        f"ROW 2 (second row, left to right): {spec.row2} "
        f"ROW 3 (third row, left to right): {spec.row3} "
        f"ROW 4 (bottom row, left to right): {spec.row4} "
        f"ART STYLE & PALETTE: {spec.palette_notes}{extra}"
    )


def _rgb_to_luma(arr_rgb: np.ndarray) -> np.ndarray:
    return 0.299 * arr_rgb[..., 0] + 0.587 * arr_rgb[..., 1] + 0.114 * arr_rgb[..., 2]


def _extract_frames(luma_1024: np.ndarray) -> list[np.ndarray]:
    return [
        luma_1024[r * CELL_SIZE : (r + 1) * CELL_SIZE, c * CELL_SIZE : (c + 1) * CELL_SIZE]
        for r in range(GRID_ROWS)
        for c in range(GRID_COLS)
    ]


def evaluate_flipbook_qc(
    raw_resized_1024: Image.Image | None,
    processed_1024: Image.Image,
) -> QCResult:
    """Evaluate all 5 strict automated flipbook QC gates."""
    reasons: list[str] = []
    metrics: dict[str, Any] = {}

    if processed_1024.size != (SHEET_SIZE, SHEET_SIZE):
        reasons.append(f"size_mismatch:{processed_1024.size}")

    proc_arr = np.asarray(processed_1024.convert("RGB"), dtype=np.float32)
    proc_luma = _rgb_to_luma(proc_arr)
    proc_frames = _extract_frames(proc_luma)

    if raw_resized_1024 is not None:
        raw_arr = np.asarray(raw_resized_1024.convert("RGB"), dtype=np.float32)
        raw_luma = _rgb_to_luma(raw_arr)

        # Gate 1: No visible grid lines (raw seam rows/cols at 255..257, 511..513, 767..769)
        seam_bands = [
            ("row_255_257", raw_luma[255:258, :]),
            ("row_511_513", raw_luma[511:514, :]),
            ("row_767_769", raw_luma[767:770, :]),
            ("col_255_257", raw_luma[:, 255:258]),
            ("col_511_513", raw_luma[:, 511:514]),
            ("col_767_769", raw_luma[:, 767:770]),
        ]
        seam_means = {name: round(float(band.mean()), 2) for name, band in seam_bands}
        max_seam_luma = max(seam_means.values())
        metrics["raw_seam_max_luma"] = max_seam_luma
        metrics["raw_seam_bands"] = seam_means
        if max_seam_luma > QC_MAX_SEAM_LUMA:
            reasons.append(f"grid_lines_seam_luma={max_seam_luma:.2f}>{QC_MAX_SEAM_LUMA}")

        # Gate 5: Generous cell margin (raw outer 6px border ring of every cell)
        raw_frames = _extract_frames(raw_luma)
        ring_mask = np.zeros((CELL_SIZE, CELL_SIZE), dtype=bool)
        ring_mask[:QC_BORDER_RING_PX, :] = True
        ring_mask[-QC_BORDER_RING_PX:, :] = True
        ring_mask[:, :QC_BORDER_RING_PX] = True
        ring_mask[:, -QC_BORDER_RING_PX:] = True

        cell_ring_means = [round(float(f[ring_mask].mean()), 2) for f in raw_frames]
        overall_ring_mean = round(float(np.mean(cell_ring_means)), 2)
        max_cell_ring_mean = max(cell_ring_means)
        metrics["raw_border_ring_mean"] = overall_ring_mean
        metrics["raw_border_ring_max_cell"] = max_cell_ring_mean
        if overall_ring_mean >= QC_MAX_BORDER_RING_LUMA:
            reasons.append(
                f"cell_margin_border_ring_mean={overall_ring_mean:.2f}>={QC_MAX_BORDER_RING_LUMA}"
            )
        elif max_cell_ring_mean >= QC_MAX_SINGLE_CELL_RING_LUMA:
            reasons.append(
                f"cell_margin_single_cell_ring={max_cell_ring_mean:.2f}>={QC_MAX_SINGLE_CELL_RING_LUMA}"
            )

    # Gate 2: Pure dark fade-out on Frame 16
    f16 = proc_frames[15]
    f16_mean = float(f16.mean())
    f16_p99 = float(np.percentile(f16, 99))
    metrics["f16_mean"] = round(f16_mean, 2)
    metrics["f16_p99"] = round(f16_p99, 2)
    if f16_mean >= QC_MAX_F16_MEAN:
        reasons.append(f"f16_mean={f16_mean:.2f}>={QC_MAX_F16_MEAN}")
    if f16_p99 >= QC_MAX_F16_P99:
        reasons.append(f"f16_p99={f16_p99:.2f}>={QC_MAX_F16_P99}")

    # Gate 3: True climax curve (frames 5..12 peak vs F1 and F16)
    frame_means = [float(f.mean()) for f in proc_frames]
    f1_mean = frame_means[0]
    peak_mid = max(frame_means[4:12])
    peak_frame_num = 5 + int(np.argmax(frame_means[4:12]))
    ratio_f1 = peak_mid / max(f1_mean, 1e-4)
    ratio_f16 = peak_mid / max(f16_mean, 1e-4)
    metrics["f1_mean"] = round(f1_mean, 2)
    metrics["peak_mid_mean"] = round(peak_mid, 2)
    metrics["peak_frame_num"] = peak_frame_num
    metrics["peak_over_f1"] = round(ratio_f1, 2)
    metrics["peak_over_f16"] = round(ratio_f16, 2)
    metrics["frame_means"] = [round(m, 2) for m in frame_means]

    if peak_mid < QC_MIN_CLIMAX_ABS:
        reasons.append(f"climax_too_dim={peak_mid:.2f}<{QC_MIN_CLIMAX_ABS}")
    if peak_mid < QC_MIN_CLIMAX_OVER_F1 * f1_mean:
        reasons.append(f"climax_over_f1={ratio_f1:.2f}x<{QC_MIN_CLIMAX_OVER_F1}x")
    if peak_mid < QC_MIN_CLIMAX_OVER_F16 * f16_mean:
        reasons.append(f"climax_over_f16={ratio_f16:.2f}x<{QC_MIN_CLIMAX_OVER_F16}x")

    # Gate 4: Real animation motion (mean consecutive inter-frame diff across frames 1..15)
    inter_diffs = [float(np.mean(np.abs(proc_frames[i + 1] - proc_frames[i]))) for i in range(15)]
    mean_inter_diff = float(np.mean(inter_diffs))
    metrics["mean_interframe_diff"] = round(mean_inter_diff, 2)
    if mean_inter_diff < QC_MIN_INTERFRAME_DIFF:
        reasons.append(f"low_motion_diff={mean_inter_diff:.2f}<{QC_MIN_INTERFRAME_DIFF}")

    return QCResult(passed=(len(reasons) == 0), reasons=reasons, metrics=metrics)


def _retry_guidance_from_reasons(reasons: list[str]) -> str:
    hints: list[str] = []
    joined = " ".join(reasons)
    if "grid_lines" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Your previous draft showed visible grid lines or card-box edges. "
            "Completely strip the reference icon's square card frame and background! Draw ZERO divider lines, "
            "ZERO cell outlines, and 100% uniform pure solid #000000 pitch-black everywhere between the 16 floating effects."
        )
    if "cell_margin" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Draw every frame noticeably smaller and tighter inside the inner 62% "
            "of its cell so there is a wide, completely empty pure #000000 pitch-black margin around all four "
            "sides of EVERY cell (especially climax frames 7-10). Do NOT copy the icon's rectangular background fill."
        )
    if "f16_" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Frame 16 (bottom-right cell) MUST be 99% pure solid pitch-black (#000000) "
            "with almost everything completely vanished except 1-2 tiny faint dust pinpoints."
        )
    if "climax_" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Make Frame 1 a tiny dim ignition spark (<4% of cell area), make "
            "Frames 7-10 a vivid, bold, high-contrast Song-Ming painterly climax matching the icon silhouette, "
            "and make Frame 16 nearly completely pure pitch-black (#000000)."
        )
    if "low_motion" in joined:
        hints.append(
            "CRITICAL RETRY CORRECTION: Do NOT repeat static copies of the reference icon. Show dramatic "
            "sequential animation from tiny ignition spark -> expanding buildup -> peak icon climax -> complete fade-out."
        )
    return " ".join(hints)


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


def _wait_for_request_slot(extra_cooldown: float = 0.0, min_interval: float = MIN_REQUEST_INTERVAL_SEC) -> None:
    """Thread-safe RPM pacer across worker threads."""
    global _NEXT_REQUEST_TS
    with _PACE_LOCK:
        now = time.monotonic()
        if extra_cooldown > 0.0:
            _NEXT_REQUEST_TS = max(_NEXT_REQUEST_TS, now + extra_cooldown)
            return
        wait_sec = max(0.0, _NEXT_REQUEST_TS - now)
        _NEXT_REQUEST_TS = max(now, _NEXT_REQUEST_TS) + min_interval + random.uniform(0.2, 0.8)
    if wait_sec > 0.0:
        time.sleep(wait_sec)


def _call_multimodal_once(
    client: Any,
    model_name: str,
    icon_png_bytes: bytes,
    prompt: str,
) -> bytes:
    """Invoke Gemini generateContent with multimodal inlineData icon PNG + text prompt."""
    from google.genai import types  # type: ignore[import-not-found]

    contents = [
        types.Content(
            role="user",
            parts=[
                types.Part.from_bytes(data=icon_png_bytes, mime_type="image/png"),
                types.Part.from_text(text=prompt),
            ],
        )
    ]
    cfg = types.GenerateContentConfig(
        response_modalities=["IMAGE"],
        image_config=types.ImageConfig(aspect_ratio="1:1"),
    )
    resp = client.models.generate_content(
        model=model_name,
        contents=contents,
        config=cfg,
    )
    return _extract_image_bytes(resp)


def _build_multipart_form_data(
    fields: dict[str, str],
    file_field: str,
    filename: str,
    mime_type: str,
    file_bytes: bytes,
) -> tuple[bytes, str]:
    """Encode multipart/form-data payload using stdlib only."""
    boundary = f"----AntigravityBoundary{uuid.uuid4().hex}"
    parts: list[bytes] = []
    for name, value in fields.items():
        parts.append(
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="{name}"\r\n\r\n'
            f"{value}\r\n".encode("utf-8")
        )
    parts.append(
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="{file_field}"; filename="{filename}"\r\n'
        f"Content-Type: {mime_type}\r\n\r\n".encode("utf-8")
        + file_bytes
        + b"\r\n"
    )
    parts.append(f"--{boundary}--\r\n".encode("utf-8"))
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def _call_openai_image_edit_once(
    api_key: str,
    model_name: str,
    icon_png_bytes: bytes,
    prompt: str,
    quality: str,
) -> bytes:
    """Invoke OpenAI POST /v1/images/edits with multimodal icon PNG + text prompt."""
    body, content_type = _build_multipart_form_data(
        fields={
            "model": model_name,
            "prompt": prompt,
            "size": "1024x1024",
            "quality": quality,
        },
        file_field="image",
        filename="icon.png",
        mime_type="image/png",
        file_bytes=icon_png_bytes,
    )
    req = urllib.request.Request(
        OPENAI_EDITS_URL,
        data=body,
        method="POST",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": content_type,
            "Accept": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=180) as resp:
        resp_doc = json.loads(resp.read().decode("utf-8"))
    data_list = resp_doc.get("data") or []
    if not data_list:
        raise RuntimeError(f"OpenAI images/edits returned empty data for {model_name}")
    first = data_list[0]
    b64_val = first.get("b64_json")
    if isinstance(b64_val, str) and b64_val:
        return base64.b64decode(b64_val)
    url_val = first.get("url")
    if isinstance(url_val, str) and url_val:
        with urllib.request.urlopen(url_val, timeout=120) as dl:
            return dl.read()
    raise RuntimeError(f"OpenAI images/edits response missing b64_json and url for {model_name}")


def _generate_openai_multimodal_with_backoff(
    spec: IconMatchedSpec,
    meta: ArtMetadata,
    api_key: str,
    model_name: str,
    quality: str,
    max_api_attempts: int = 8,
) -> tuple[bytes, str]:
    """Call OpenAI images/edits with 400/404 model fallback and transient backoff."""
    icon_png_bytes = meta.icon_path.read_bytes()
    prompt = build_multimodal_prompt(spec, meta)
    active_model = model_name
    fallback_used = False
    last_err = ""

    for attempt in range(max_api_attempts):
        _wait_for_request_slot(min_interval=OPENAI_MIN_REQUEST_INTERVAL_SEC)
        try:
            raw_bytes = _call_openai_image_edit_once(
                api_key=api_key,
                model_name=active_model,
                icon_png_bytes=icon_png_bytes,
                prompt=prompt,
                quality=quality,
            )
            return raw_bytes, active_model
        except urllib.error.HTTPError as exc:
            status_code = exc.code
            err_body = exc.read().decode("utf-8", errors="replace")[:320]
            last_err = f"{active_model} HTTP {status_code}: {err_body}"
            if status_code in (400, 404) and not fallback_used and active_model != OPENAI_FALLBACK_MODEL:
                print(
                    f"[{spec.sheet_id}] Model '{active_model}' returned HTTP {status_code}; "
                    f"falling back to '{OPENAI_FALLBACK_MODEL}'...",
                    flush=True,
                )
                active_model = OPENAI_FALLBACK_MODEL
                fallback_used = True
                continue
            if status_code in (429, 500, 502, 503, 504) and attempt < max_api_attempts - 1:
                base = 10.0 if status_code == 429 else 4.0
                delay = min(120.0, (base * (2**attempt)) + random.uniform(1.0, 3.0))
                if status_code == 429:
                    _wait_for_request_slot(
                        extra_cooldown=min(30.0, delay * 0.5),
                        min_interval=OPENAI_MIN_REQUEST_INTERVAL_SEC,
                    )
                print(
                    f"[{spec.sheet_id}] OpenAI transient HTTP {status_code} (attempt {attempt + 1}/{max_api_attempts}); "
                    f"backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break
        except Exception as exc:
            last_err = f"{active_model}: {str(exc)[:260]}"
            if attempt < max_api_attempts - 1:
                delay = min(60.0, (4.0 * (2**attempt)) + random.uniform(0.5, 2.5))
                print(
                    f"[{spec.sheet_id}] OpenAI transient error (attempt {attempt + 1}/{max_api_attempts}); "
                    f"backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break

    raise RuntimeError(f"OpenAI multimodal flipbook generation failed for {spec.sheet_id}: {last_err}")


def _generate_multimodal_with_backoff(
    spec: IconMatchedSpec,
    meta: ArtMetadata,
    api_key: str,
    model_name: str,
    max_api_attempts: int = 8,
) -> bytes:
    """Call Gemini multimodal image generation with RPM pacing and exponential backoff."""
    from google import genai  # type: ignore[import-not-found]
    from google.genai import errors as genai_errors  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    icon_png_bytes = meta.icon_path.read_bytes()
    prompt = build_multimodal_prompt(spec, meta)
    last_err = ""

    for attempt in range(max_api_attempts):
        _wait_for_request_slot()
        try:
            return _call_multimodal_once(client, model_name, icon_png_bytes, prompt)
        except genai_errors.APIError as exc:
            status_code = getattr(exc, "code", None)
            last_err = f"{model_name} HTTP {status_code}: {str(exc)[:260]}"
            if status_code in (429, 500, 502, 503, 504) and attempt < max_api_attempts - 1:
                base = 12.0 if status_code == 429 else 5.0
                delay = min(120.0, (base * (2**attempt)) + random.uniform(1.0, 4.0))
                if status_code == 429:
                    _wait_for_request_slot(extra_cooldown=min(30.0, delay * 0.5))
                print(
                    f"[{spec.sheet_id}] Transient HTTP {status_code} (attempt {attempt + 1}/{max_api_attempts}); "
                    f"backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break
        except Exception as exc:
            last_err = f"{model_name}: {str(exc)[:260]}"
            if attempt < max_api_attempts - 1:
                delay = min(60.0, (4.0 * (2**attempt)) + random.uniform(0.5, 2.5))
                print(
                    f"[{spec.sheet_id}] Transient error (attempt {attempt + 1}/{max_api_attempts}); "
                    f"backing off {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break

    raise RuntimeError(f"Multimodal flipbook generation failed for {spec.sheet_id}: {last_err}")


def reroll_one(
    spec: IconMatchedSpec,
    meta: ArtMetadata,
    api_key: str,
    model_name: str,
    max_qc_retries: int = 2,
    no_qc: bool = False,
    provider: str = "gemini",
    quality: str = "low",
) -> dict[str, Any]:
    """Generate, postprocess, QC-gate (unless no_qc), and overwrite t3_<art_id>.webp."""
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = OUT_DIR / f"{spec.sheet_id}.webp"

    t0 = time.perf_counter()
    active_spec = spec
    last_qc: QCResult | None = None
    best_candidate: tuple[int, Image.Image, QCResult] | None = None
    attempt_history: list[dict[str, Any]] = []
    effective_retries = 0 if no_qc else max_qc_retries
    actual_model_used = model_name

    for retry_idx in range(effective_retries + 1):
        if provider == "openai":
            raw_bytes, actual_model_used = _generate_openai_multimodal_with_backoff(
                active_spec,
                meta=meta,
                api_key=api_key,
                model_name=model_name,
                quality=quality,
            )
        else:
            raw_bytes = _generate_multimodal_with_backoff(
                active_spec,
                meta=meta,
                api_key=api_key,
                model_name=model_name,
            )
            actual_model_used = model_name
        raw_src = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
        raw_resized = raw_src.resize((SHEET_SIZE, SHEET_SIZE), Image.Resampling.LANCZOS)
        final_img, pp_metrics = postprocess_flipbook(raw_bytes)

        qc = evaluate_flipbook_qc(raw_resized_1024=raw_resized, processed_1024=final_img)
        last_qc = qc
        attempt_history.append(
            {
                "attempt": retry_idx + 1,
                "passed": qc.passed,
                "reasons": qc.reasons,
                "seam_max": qc.metrics.get("raw_seam_max_luma"),
                "ring_mean": qc.metrics.get("raw_border_ring_mean"),
                "ring_max": qc.metrics.get("raw_border_ring_max_cell"),
                "f1_mean": qc.metrics.get("f1_mean"),
                "peak_mid": qc.metrics.get("peak_mid_mean"),
                "peak_frame": qc.metrics.get("peak_frame_num"),
                "f16_mean": qc.metrics.get("f16_mean"),
                "f16_p99": qc.metrics.get("f16_p99"),
                "peak_over_f1": qc.metrics.get("peak_over_f1"),
                "peak_over_f16": qc.metrics.get("peak_over_f16"),
                "inter_diff": qc.metrics.get("mean_interframe_diff"),
            }
        )

        if best_candidate is None or len(qc.reasons) < best_candidate[0]:
            best_candidate = (len(qc.reasons), final_img, qc)

        if no_qc or qc.passed:
            final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)
            elapsed = round(time.perf_counter() - t0, 1)
            size_kb = round(out_path.stat().st_size / 1024.0, 2)
            return {
                "sheet_id": spec.sheet_id,
                "art_id": spec.art_id,
                "status": "no_qc" if no_qc else "passed",
                "output": str(out_path),
                "model_used": actual_model_used,
                "retries": retry_idx,
                "elapsed_sec": elapsed,
                "size_kb": size_kb,
                "qc_passed": qc.passed,
                "qc_reasons": qc.reasons,
                "qc_metrics": qc.metrics,
                "postprocess_metrics": pp_metrics,
                "attempt_history": attempt_history,
            }

        REJECTED_DIR.mkdir(parents=True, exist_ok=True)
        rejected_path = REJECTED_DIR / f"{spec.sheet_id}_attempt{retry_idx + 1}.webp"
        final_img.save(rejected_path, format="WEBP", quality=WEBP_QUALITY, method=6)
        print(
            f"[{spec.sheet_id}] Saved rejected attempt {retry_idx + 1} to {rejected_path}",
            flush=True,
        )

        if retry_idx < effective_retries:
            print(
                f"[{spec.sheet_id}] QC FAIL on attempt {retry_idx + 1}/{effective_retries + 1}: "
                f"{'; '.join(qc.reasons)} -> retrying with corrective guidance...",
                flush=True,
            )
            guidance = _retry_guidance_from_reasons(qc.reasons)
            active_spec = replace(spec, extra_rules=f"{spec.extra_rules} {guidance}".strip())
            time.sleep(2.0)

    elapsed = round(time.perf_counter() - t0, 1)
    return {
        "sheet_id": spec.sheet_id,
        "art_id": spec.art_id,
        "status": "qc_failed",
        "output": str(out_path),
        "model_used": actual_model_used,
        "retries": effective_retries,
        "elapsed_sec": elapsed,
        "size_kb": 0.0,
        "qc_passed": False,
        "qc_reasons": last_qc.reasons if last_qc else ["unknown_failure"],
        "qc_metrics": last_qc.metrics if last_qc else {},
        "attempt_history": attempt_history,
    }


def _extract_peak_frame(webp_path: Path) -> tuple[Image.Image, int]:
    """Return the highest-luminance peak frame among frames 7..10 (1-indexed) and its frame number."""
    img = Image.open(webp_path).convert("RGB")
    arr = np.asarray(img, dtype=np.float32)
    luma = _rgb_to_luma(arr)
    best_num = 8
    best_mean = -1.0
    for fnum in (7, 8, 9, 10):
        idx = fnum - 1
        r, c = divmod(idx, GRID_COLS)
        cell_luma = luma[r * CELL_SIZE : (r + 1) * CELL_SIZE, c * CELL_SIZE : (c + 1) * CELL_SIZE]
        m = float(cell_luma.mean())
        if m > best_mean:
            best_mean = m
            best_num = fnum
    idx = best_num - 1
    r, c = divmod(idx, GRID_COLS)
    crop = img.crop((c * CELL_SIZE, r * CELL_SIZE, (c + 1) * CELL_SIZE, (r + 1) * CELL_SIZE))
    return crop, best_num


def build_compare_contact_sheet(
    specs: list[IconMatchedSpec],
    meta_map: dict[str, ArtMetadata],
    out_path: Path = COMPARE_SHEET_PATH,
) -> Path:
    """Render a crisp 3-column comparison sheet (Icon | Before | After) in two 7-row panels."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    tile = 216
    cell_gap = 8
    panel_gap = 28
    pad = 16
    row_label_h = 26
    col_hdr_h = 28
    title_h = 44

    rows_per_panel = (len(specs) + 1) // 2
    panel_w = 3 * tile + 2 * cell_gap
    canvas_w = pad * 2 + 2 * panel_w + panel_gap
    canvas_h = title_h + col_hdr_h + pad + rows_per_panel * (tile + row_label_h + 10) + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (16, 18, 24))
    draw = ImageDraw.Draw(sheet)

    try:
        font_title = ImageFont.truetype("arial.ttf", 22)
        font_hdr = ImageFont.truetype("arial.ttf", 15)
        font_label = ImageFont.truetype("arial.ttf", 13)
    except OSError:
        font_title = ImageFont.load_default()
        font_hdr = ImageFont.load_default()
        font_label = ImageFont.load_default()

    draw.text(
        (pad, 11),
        "Tier-3 Ultimate Flipbooks — 14 Icon-Matched Multimodal Rerolls (Icon | Before Peak | After Peak)",
        fill=(240, 236, 224),
        font=font_title,
    )

    col_titles = ("Icon Reference", "Before (Peak)", "After (Icon-Matched)")
    for panel_idx in range(2):
        px = pad + panel_idx * (panel_w + panel_gap)
        for ci, title in enumerate(col_titles):
            cx = px + ci * (tile + cell_gap)
            draw.text((cx + 4, title_h + 4), title, fill=(185, 200, 222), font=font_hdr)

    for idx, spec in enumerate(specs):
        panel_idx = idx // rows_per_panel
        row_idx = idx % rows_per_panel
        px = pad + panel_idx * (panel_w + panel_gap)
        py = title_h + col_hdr_h + pad + row_idx * (tile + row_label_h + 10)

        meta = meta_map[spec.art_id]
        icon_img = Image.open(meta.icon_path).convert("RGB").resize((tile, tile), Image.Resampling.LANCZOS)

        before_path = BEFORE_BACKUP_DIR / f"{spec.sheet_id}.webp"
        after_path = OUT_DIR / f"{spec.sheet_id}.webp"

        if before_path.exists():
            before_crop, before_fnum = _extract_peak_frame(before_path)
            before_tile = before_crop.resize((tile, tile), Image.Resampling.LANCZOS)
            before_tag = f"F{before_fnum}"
        else:
            before_tile = Image.new("RGB", (tile, tile), (48, 22, 22))
            before_tag = "MISSING"

        if after_path.exists():
            after_crop, after_fnum = _extract_peak_frame(after_path)
            after_tile = after_crop.resize((tile, tile), Image.Resampling.LANCZOS)
            after_tag = f"F{after_fnum}"
            after_border = (78, 190, 128)
        else:
            after_tile = Image.new("RGB", (tile, tile), (55, 18, 18))
            after_tag = "MISSING"
            after_border = (210, 65, 65)

        tiles = [
            (icon_img, (120, 130, 152)),
            (before_tile, (150, 118, 86)),
            (after_tile, after_border),
        ]
        for ci, (timg, border_col) in enumerate(tiles):
            cx = px + ci * (tile + cell_gap)
            sheet.paste(timg, (cx, py))
            draw.rectangle([cx - 1, py - 1, cx + tile, py + tile], outline=border_col, width=1)

        label_text = f"{idx + 1:02d}. {spec.art_id}   [Before {before_tag} -> After {after_tag}]"
        draw.text((px + 2, py + tile + 5), label_text, fill=(228, 232, 240), font=font_label)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Re-roll 14 Tier-3 Ultimate 4x4 flipbooks using multimodal art icon references."
    )
    parser.add_argument(
        "--only",
        nargs="+",
        default=None,
        help="Optional subset of art_ids (with or without 't3_' prefix) to re-roll.",
    )
    parser.add_argument(
        "--provider",
        choices=("gemini", "openai"),
        default="gemini",
        help="Image generation API provider (default: gemini).",
    )
    parser.add_argument(
        "--quality",
        choices=("low", "medium", "high"),
        default="low",
        help="OpenAI image quality setting (default: low).",
    )
    parser.add_argument(
        "--model",
        default=None,
        help=f"Image model (default: {PRIMARY_MODEL} for gemini, {OPENAI_PRIMARY_MODEL} for openai).",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=2,
        help="Parallel generation workers (default: 2).",
    )
    parser.add_argument(
        "--max-qc-retries",
        type=int,
        default=2,
        help="Maximum automatic QC retries per failed sheet (default: 2).",
    )
    parser.add_argument(
        "--no-qc",
        action="store_true",
        help="Disable QC blocking and retries: save every generated sheet directly and still print advisory QC metrics.",
    )
    parser.add_argument(
        "--compare-only",
        action="store_true",
        help="Skip API calls and rebuild the Icon | Before | After comparison sheet.",
    )
    args = parser.parse_args()

    all_specs = list(SPECS_14)
    meta_map = load_art_metadata([s.art_id for s in all_specs])

    specs = all_specs
    if args.only:
        wanted = {item.removeprefix("t3_") for item in args.only}
        known = {s.art_id for s in all_specs}
        unknown = sorted(wanted - known)
        if unknown:
            print(f"Unknown art_id(s): {', '.join(unknown)}", file=sys.stderr)
            return 2
        specs = [s for s in all_specs if s.art_id in wanted]

    backed_up = backup_existing_flipbooks(all_specs)
    if backed_up:
        print(f"Backed up {len(backed_up)} previous flipbook(s) to {BEFORE_BACKUP_DIR}", flush=True)

    if args.compare_only:
        compare_path = build_compare_contact_sheet(all_specs, meta_map)
        print(f"Comparison sheet written: {compare_path}", flush=True)
        return 0

    resolved_model = args.model or (OPENAI_PRIMARY_MODEL if args.provider == "openai" else PRIMARY_MODEL)
    api_key = read_openai_api_key() if args.provider == "openai" else read_gemini_api_key()
    print(
        f"Multimodal Icon-Matched Reroll: {len(specs)}/14 sheet(s) | provider={args.provider} | "
        f"model={resolved_model} | quality={args.quality} | workers={args.workers} | "
        f"max_qc_retries={0 if args.no_qc else args.max_qc_retries} | no_qc={args.no_qc}",
        flush=True,
    )

    results: list[dict[str, Any]] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        future_map = {
            pool.submit(
                reroll_one,
                spec,
                meta_map[spec.art_id],
                api_key,
                resolved_model,
                args.max_qc_retries,
                args.no_qc,
                args.provider,
                args.quality,
            ): spec
            for spec in specs
        }
        for fut in concurrent.futures.as_completed(future_map):
            spec = future_map[fut]
            try:
                res = fut.result()
            except Exception as exc:
                res = {
                    "sheet_id": spec.sheet_id,
                    "art_id": spec.art_id,
                    "status": "error",
                    "output": str(OUT_DIR / f"{spec.sheet_id}.webp"),
                    "model_used": resolved_model,
                    "retries": 0 if args.no_qc else args.max_qc_retries,
                    "elapsed_sec": 0.0,
                    "size_kb": 0.0,
                    "qc_passed": False,
                    "qc_reasons": [str(exc)[:300]],
                    "qc_metrics": {},
                }
            results.append(res)
            qm = res.get("qc_metrics", {})
            if res["qc_passed"] or res["status"] == "no_qc":
                tag = "PASS" if res["qc_passed"] else "SAVE(NO-QC)"
                advisory = (
                    f" | advisory={'; '.join(res.get('qc_reasons', []))}"
                    if not res["qc_passed"] and res.get("qc_reasons")
                    else ""
                )
                print(
                    f"[{tag}] {res['sheet_id']}.webp | model={res.get('model_used', '-')} | "
                    f"retries={res['retries']} | {res['size_kb']} KB | {res['elapsed_sec']}s | "
                    f"seam={qm.get('raw_seam_max_luma', '-')} | "
                    f"ring={qm.get('raw_border_ring_mean', '-')}(max={qm.get('raw_border_ring_max_cell', '-')}) | "
                    f"f1={qm.get('f1_mean', '-')} peak={qm.get('peak_mid_mean', '-')}(F{qm.get('peak_frame_num', '?')}) "
                    f"f16={qm.get('f16_mean', '-')}(p99={qm.get('f16_p99', '-')}) | "
                    f"ratios={qm.get('peak_over_f1', '-')}x/{qm.get('peak_over_f16', '-')}x | "
                    f"diff={qm.get('mean_interframe_diff', '-')}{advisory}",
                    flush=True,
                )
            else:
                print(
                    f"[FAIL] {res['sheet_id']} ({res['status']}) | retries={res['retries']} | "
                    f"reasons={'; '.join(res.get('qc_reasons', []))}",
                    file=sys.stderr,
                    flush=True,
                )

    compare_path = build_compare_contact_sheet(all_specs, meta_map)
    print(f"\nComparison sheet written: {compare_path}", flush=True)

    results_sorted = sorted(results, key=lambda r: r["art_id"])
    saved_count = sum(1 for r in results_sorted if r["qc_passed"] or r["status"] == "no_qc")
    passed_count = sum(1 for r in results_sorted if r["qc_passed"])
    failed_count = len(results_sorted) - saved_count
    total_retries = sum(int(r.get("retries", 0)) for r in results_sorted)
    retried_sheets = sum(1 for r in results_sorted if int(r.get("retries", 0)) > 0)

    print(
        f"\nSummary: {saved_count}/{len(results_sorted)} SAVED ({passed_count} QC-PASS) | {failed_count} FAILED | "
        f"retried_sheets={retried_sheets} (total_retries={total_retries})",
        flush=True,
    )
    if failed_count > 0:
        failed_ids = [r["art_id"] for r in results_sorted if not (r["qc_passed"] or r["status"] == "no_qc")]
        print(f"Failed art_ids: {', '.join(failed_ids)}", file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
