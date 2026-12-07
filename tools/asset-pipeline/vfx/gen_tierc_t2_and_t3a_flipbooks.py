#!/usr/bin/env python3
"""Generate 41 Tier-C 4x4 Animated VFX Flipbook Sprite Sheets via Gemini Image.

Part A (12): Tier-2 signature impact flipbooks (`assets/vfx/flipbooks/imp_<name>.webp`)
Part B (29): First 29 sorted Tier-3 ultimate bespoke flipbooks (`assets/vfx/flipbooks/t3_<art_id>.webp`)

Every generated 1024x1024 RGB WebP (4x4 grid = 16 sequential 256x256 frames on pure #000000)
must pass a strict 5-point automated QC gate (with up to 2 automatic retries per failed sheet):
  1. No visible grid lines: raw 1024x1024 seam rows/cols at 255..257, 511..513, 767..769
     have max seam-band mean luminance <= 28.0.
  2. Pure dark fade-out on frame 16: processed bottom-right cell mean luminance < 10.0
     and 99th percentile < 65.0.
  3. True climax curve: processed max mean luminance across frames 5..12 is >= 1.8x frame 1
     mean luminance, >= 2.0x frame 16 mean luminance, and >= 5.0 absolute.
  4. Real animation motion: mean consecutive inter-frame diff across frames 1..15 >= 2.5.
  5. Generous cell margin: raw outer 6px border ring of every cell has mean luminance < 18.0.

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_tierc_t2_and_t3a_flipbooks.py --workers 3
  python -I tools/asset-pipeline/vfx/gen_tierc_t2_and_t3a_flipbooks.py --only imp_ink_dragon t3_aftershock-slam
  python -I tools/asset-pipeline/vfx/gen_tierc_t2_and_t3a_flipbooks.py --force
"""

from __future__ import annotations

import argparse
import concurrent.futures
import io
import json
import random
import sys
import threading
import time
from dataclasses import replace
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

# Reuse the verified 4x4 Gemini generation + post-processing pipeline.
sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_test_flipbooks import (  # noqa: E402
    CELL_SIZE,
    FALLBACK_MODEL,
    GRID_COLS,
    GRID_ROWS,
    OUT_DIR,
    PRIMARY_MODEL,
    SHEET_SIZE,
    WEBP_QUALITY,
    FlipbookSpec,
    _call_model_once,
    build_flipbook_prompt,
    postprocess_flipbook,
    process_one,  # noqa: F401 - imported for pipeline reuse/compatibility
    read_gemini_api_key,
)

REPO_ROOT = Path(__file__).resolve().parents[3]
COMBAT_LIBRARY_PATH = REPO_ROOT / "assets" / "data" / "combat_library.json"
VFX_RECIPES_PATH = REPO_ROOT / "assets" / "data" / "vfx_recipes.json"
STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging"
CONTACT_SHEET_PATH = STAGING_DIR / "tierc_lane2_contact.png"
REPORT_JSON_PATH = STAGING_DIR / "tierc_lane2_report.json"

# Strict QC thresholds
QC_SEAM_MAX_LUMA = 28.0
QC_F16_MAX_MEAN = 10.0
QC_F16_MAX_P99 = 65.0
QC_CLIMAX_MIN_ABS = 5.0
QC_CLIMAX_MIN_VS_F1 = 1.8
QC_CLIMAX_MIN_VS_F16 = 2.0
QC_MOTION_MIN_DIFF = 2.5
QC_BORDER_RING_PX = 6
QC_BORDER_MAX_MEAN = 18.0

MANDATORY_NO_CHROME_RULES = (
    "MANDATORY STRICT RULES: 100% pure solid pitch-black (#000000) seamless void across the entire canvas "
    "in ALL 16 cells — all 16 poses float freely in open uninterrupted pitch-black space with ZERO text, "
    "ZERO numbers, ZERO Chinese characters, ZERO English letters, ZERO watermarks, ZERO divider lines. "
    "Keep every single pose compact and self-contained inside the central 62% of its cell with a wide "
    "generous empty pitch-black (#000000) margin around all four sides so NO glow, petal, spark, wave, "
    "or shard ever nears any cell edge. "
    "Smooth 16-frame progression: tiny dim ignition spark in Frame 1 -> explosive Song-Ming painterly climax "
    "in Frames 7-10 -> clean dissipation to near-total pitch-black (#000000) in Frame 16 (at most 1-2 tiny "
    "barely visible dust pinpoints in Frame 16)."
)

TIER3_SORTED_IDS: tuple[str, ...] = (
    "aftershock-slam",
    "ambush-talisman",
    "ash-feather-gale",
    "blade-thousand-cut-return",
    "body-splitting-the-mountain",
    "branding-seal",
    "broken-sleeve-stroke",
    "corona-lance-of-totality",
    "crane-edge-draw",
    "earth-mountain-presses-sky",
    "eclipse-heaven-light-slash",
    "eclipse-mirror-reflection",
    "exposing-thread",
    "force-chaos-foreclose",
    "frozen-hour-seal",
    "frozen-marrow-pact",
    "general-last-coin-flick",
    "ice-moon-stills-tide",
    "last-light-on-the-field",
    "metal-golden-coin-rain",
    "millstone-palm",
    "nine-shao-eighth-movement",
    "nine-shao-fifth-movement",
    "nine-shao-first-movement",
    "nine-shao-next-movement",
    "nine-shao-ninth-movement",
    "no-one-is-seen",
    "north-star-writ",
    "penumbra-mirror-ward",
)


def _make_spec(
    sheet_id: str,
    title: str,
    art_description: str,
    row1_frames: str,
    row2_frames: str,
    row3_frames: str,
    row4_frames: str,
    palette_and_style: str,
    extra_rules: str = "",
) -> FlipbookSpec:
    """Create a FlipbookSpec with mandatory zero-chrome and climax-curve rules appended."""
    combined_extra = f"{MANDATORY_NO_CHROME_RULES} {extra_rules}".strip()
    return FlipbookSpec(
        sheet_id=sheet_id,
        title=title,
        art_description=art_description,
        row1_frames=row1_frames,
        row2_frames=row2_frames,
        row3_frames=row3_frames,
        row4_frames=row4_frames,
        palette_and_style=palette_and_style,
        extra_rules=combined_extra,
    )


# ---------------------------------------------------------------------------
# Part A: 12 Tier-2 Signature Impact Flipbooks (`imp_<name>.webp`)
# ---------------------------------------------------------------------------
TIER2_IMPACT_SPECS: tuple[FlipbookSpec, ...] = (
    _make_spec(
        sheet_id="imp_ink_dragon",
        title="Coiling Spirit Dragon Flame Vortex Impact",
        art_description=(
            "Compact centered circular additive impact burst floating in open pure pitch-black (#000000): "
            "a tightly coiled cinnabar-gold and luminous ember-rimmed dragon head and swirling flame medallion "
            "bursting brightly at exact center and dissolving cleanly into warm drifting embers."
        ),
        row1_frames=(
            "Frame 1: tiny dim cinnabar-gold spark at exact center on pitch-black; "
            "Frame 2: small tight coiled spiral of blazing molten-gold flame igniting cleanly at center; "
            "Frame 3: compact circular vermilion-gold fiery ring swirling with emerging glowing dragon-crest wisps; "
            "Frame 4: compact fierce luminous cinnabar-gold spirit dragon head coiling tightly around the center vortex."
        ),
        row2_frames=(
            "Frame 5: tightly coiled circular spirit dragon head and blazing cinnabar-gold flame mane spinning cleanly inside center; "
            "Frame 6: dynamic circular calligraphic fire dragon coiling tightly with bright incandescent gold rim highlights and fiery sparks; "
            "Frame 7: radiant compact dragon-flame medallion roaring with blazing cinnabar whiskers, glowing gold-charcoal scales, and bright embers; "
            "Frame 8: PEAK CLIMAX — blazing Song-Ming painterly coiled spirit dragon head & compact circular cinnabar-gold flame vortex shining brightly inside generous pitch-black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — incandescent molten-gold and vermilion dragon-flame medallion pulsing brightly inside wide pitch-black margin; "
            "Frame 10: coiled flame dragon cresting and loosening into curving cinnabar fire ribbons and bright sparks; "
            "Frame 11: dragon silhouette dissolving smoothly into curved glowing orange-gold flame wisps and scattered hot embers; "
            "Frame 12: thinning fiery vermilion wisps and bright drifting golden ember arcs fading softly."
        ),
        row4_frames=(
            "Frame 13: broken dimming cinnabar-orange flame wisps and scattered cooling gold embers on pitch-black; "
            "Frame 14: sparse fading warm ember specks and faint glowing gold trails on pitch-black; "
            "Frame 15: only a few tiny dim dying ember dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny dying ember pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia additive combat impact VFX floating seamlessly in endless pure pitch-black (#000000): "
            "blazing cinnabar-vermilion, incandescent antique-gold highlights, luminous charcoal-amber rim-lit "
            "brush strokes. Compact circular silhouette with abundant empty black space around every pose."
        ),
    ),
    _make_spec(
        sheet_id="imp_sword_lotus",
        title="Radiant Sword-Qi Lotus Petal Bloom Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): radiant silver-gold and pale "
            "celadon sword-qi lotus petals slicing sharply outward in a symmetrical circular blade bloom, "
            "flaring brightly and shattering into glimmering sword-light slivers."
        ),
        row1_frames=(
            "Frame 1: tiny dim pale-silver sword glint pinpoint at exact center on pitch-black; "
            "Frame 2: small sharp four-point silver-gold blade star igniting at center; "
            "Frame 3: tight bud of eight razor-sharp translucent celadon-silver sword-qi lotus petals sprouting radially; "
            "Frame 4: layered silver-gold and celadon blade-petals slicing outward into an expanding sharp lotus blossom."
        ),
        row2_frames=(
            "Frame 5: luminous sword-qi lotus opening wide with razor-edged glowing pale-gold petal tips and crisp circular slash trails; "
            "Frame 6: double-tiered radial blade-lotus blooming rapidly with shimmering celadon sword arcs and silver glints; "
            "Frame 7: blazing full circular lotus of razor-sharp silver-white and celadon-gold sword petals radiating sharp slash lines; "
            "Frame 8: PEAK CLIMAX — magnificent radiant silver-gold and celadon sword-qi lotus bloom at peak luminescence with crisp radial blade-light petals."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding white-gold center flash pulsing across the razor-sharp celadon sword-lotus petals; "
            "Frame 10: luminous blade-petals detaching outward in a crisp spinning circular burst of silver-gold sword slivers; "
            "Frame 11: swirling ring of glowing celadon sword-petal shards and bright golden-silver blade glints dispersing; "
            "Frame 12: thinning scattered translucent celadon blade-light slivers and fine silver sparks fading outward."
        ),
        row4_frames=(
            "Frame 13: sparse dimming silver-celadon light slivers and delicate golden sparks floating on pitch-black; "
            "Frame 14: faint shrinking pale-silver sword-qi glints dispersing on pitch-black; "
            "Frame 15: tiny barely visible pale celadon dust pinpoints on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny pale-silver pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia sword-qi additive VFX on pure pitch-black (#000000): "
            "radiant silver-white blade edges, luminous pale celadon-jade petal sheen, warm antique-gold "
            "core glint, crisp sharp calligraphic brushwork."
        ),
    ),
    _make_spec(
        sheet_id="imp_cinnabar_seal",
        title="Imperial Cinnabar Daoist Seal Shockwave Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): an explosive circular "
            "cinnabar-vermilion and antique-gold Daoist imperial seal shockwave stamp with pure abstract "
            "geometric cloud-scroll knotwork (STRICTLY NO readable characters or letters), slamming open "
            "and shattering into glowing vermilion sparks."
        ),
        row1_frames=(
            "Frame 1: tiny dim cinnabar-gold pinpoint spark at exact center on pitch-black; "
            "Frame 2: small bright circular antique-gold seal nucleus igniting cleanly at center; "
            "Frame 3: concentric cinnabar-vermilion and gold geometric seal rings expanding sharply with abstract interlocking knot lines; "
            "Frame 4: ornate flat circular vermilion-gold imperial seal stamp flashing into clarity with crisp abstract geometric fretwork."
        ),
        row2_frames=(
            "Frame 5: glowing cinnabar seal stamp slamming outward with a crisp circular scarlet shockwave halo; "
            "Frame 6: blazing concentric antique-gold and vermilion Daoist knotwork seal flaring brighter with radiating spark ticks; "
            "Frame 7: intense vermilion-gold imperial seal shockwave expanding cleanly with ornate abstract cloud-scroll borders and fiery aura; "
            "Frame 8: PEAK CLIMAX — blazing high-contrast cinnabar-vermilion and incandescent antique-gold circular seal shockwave at full brilliance."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — radiant white-gold core flash searing across the circular cinnabar knotwork seal and shockwave ring; "
            "Frame 10: glowing cinnabar seal fracturing into luminous geometric gold-red ring arcs and bursting ember sparks; "
            "Frame 11: broken vermilion seal fragments and swirling antique-gold cloud-scroll slivers dispersing radially; "
            "Frame 12: fading scattered cinnabar-red spark arcs and delicate golden ember dust drifting cleanly."
        ),
        row4_frames=(
            "Frame 13: dim broken vermilion-gold light specks and faint glowing ash wisps on pitch-black; "
            "Frame 14: sparse tiny cooling cinnabar embers and faint gold dust on pitch-black; "
            "Frame 15: a few barely visible fading scarlet spark dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny red-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia additive seal VFX on pure pitch-black (#000000): "
            "vivid cinnabar-vermilion, incandescent antique-gold filigree, warm scarlet glow. "
            "Pure abstract geometric knotwork and cloud-scroll rings ONLY — STRICTLY ZERO readable characters."
        ),
    ),
    _make_spec(
        sheet_id="imp_thunder_cloud",
        title="Heavenly Lightning Fork Crown Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): a crackling violet-white "
            "and pale-gold heavenly lightning fork crown shattering explosively outward from impact center "
            "with jagged plasma forks and dissolving into fine static sparks."
        ),
        row1_frames=(
            "Frame 1: tiny dim violet-white static spark at exact center on pitch-black; "
            "Frame 2: small jagged incandescent white-gold electric core snapping alive at center; "
            "Frame 3: sharp branching violet-white and pale-gold lightning tendrils sprouting radially like an electric crown; "
            "Frame 4: intensifying radial burst of jagged royal-violet and gold lightning forks crackling outward."
        ),
        row2_frames=(
            "Frame 5: expanding crown of blinding white-hot violet-rimmed lightning bolts with crackling circular plasma shock ring; "
            "Frame 6: fierce multi-pronged heavenly lightning crown arcing brightly with golden-violet thunder sparks; "
            "Frame 7: explosive radial web of jagged violet-white lightning forks and glowing pale-gold thunder ring surging outward; "
            "Frame 8: PEAK CLIMAX — dazzling heavenly violet-white and pale-gold lightning fork crown shattering outward in full electric brilliance."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding white-violet plasma flash at core with wild branching golden-violet lightning arcs inside cell margin; "
            "Frame 10: central lightning crown breaking into disconnected jagged violet-gold electric filaments and bright sparks; "
            "Frame 11: thinning flickering royal-violet lightning zigzags and bright gold static sparks scattering radially; "
            "Frame 12: fading scattered electric violet crackles and fine golden static motes dissipating."
        ),
        row4_frames=(
            "Frame 13: dim broken lavender-violet static wisps and tiny glowing gold sparks on pitch-black; "
            "Frame 14: sparse fading pale-violet electric pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint static spark dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny pale-violet pinpoints."
        ),
        palette_and_style=(
            "High-contrast Song-Ming xianxia thunder additive VFX on pure pitch-black (#000000): "
            "blinding white-hot electric core, luminous royal-violet plasma forks, pale antique-gold "
            "heavenly thunder highlights, crisp jagged brushwork."
        ),
    ),
    _make_spec(
        sheet_id="imp_glacial_shatter",
        title="Crystalline Glacial Frost-Star Shatter Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): a crystalline ice-cyan "
            "and silver-pearl frost-star erupting sharply at center and shattering explosively into "
            "gleaming faceted diamond ice shards and cold shimmering mist."
        ),
        row1_frames=(
            "Frame 1: tiny dim ice-cyan pinpoint glint at exact center on pitch-black; "
            "Frame 2: small crisp hexagonal silver-pearl ice crystal nucleus snapping into existence; "
            "Frame 3: six sharp faceted glacial-cyan crystal spikes shooting radially outward from center; "
            "Frame 4: ornate crystalline frost-star expanding rapidly with razor-sharp diamond-ice facets and cold glint."
        ),
        row2_frames=(
            "Frame 5: luminous branching six-pointed ice-cyan and silver-pearl frost-star flaring with a crisp circular frost shock ring; "
            "Frame 6: blazing faceted crystalline snow-star bristling with translucent glacier needles and bright pearl highlights; "
            "Frame 7: radiant full crystalline frost-star glowing intensely along blinding white-cyan fracture veins; "
            "Frame 8: PEAK CLIMAX — dazzling ice-cyan and silver-pearl glacial frost-star shattering explosively outward into gleaming diamond shards."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — brilliant radial starburst of tumbling razor-sharp glowing ice shards, diamond glints, and bright cyan frost mist; "
            "Frame 10: exploding faceted silver-pearl ice splinters dispersing outward through a shimmering ice-cyan mist ring; "
            "Frame 11: smaller glittering translucent glacier shards and swirling pale-cyan cold vapor fading gently; "
            "Frame 12: scattered icy silver diamond specks and delicate fading frost mist wisps."
        ),
        row4_frames=(
            "Frame 13: dim drifting ice-cyan crystal flecks and faint pale-silver cold mist on pitch-black; "
            "Frame 14: sparse fading glacial-white sparkle pinpoints on pitch-black; "
            "Frame 15: a few barely visible tiny pale-cyan frost specks on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny icy pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia frost additive VFX on pure pitch-black (#000000): "
            "crystalline glacier ice-cyan, gleaming silver-pearl specular highlights, translucent pale-aqua "
            "frost mist, crisp faceted brushwork."
        ),
    ),
    _make_spec(
        sheet_id="imp_earth_rupture",
        title="Molten Tectonic Stone-Fissure Crater Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): a molten-amber and "
            "dark-ochre tectonic stone-fissure crater shockwave erupting radially from impact center "
            "with glowing seismic magma cracks, faceted rock shards, and luminous dust rings."
        ),
        row1_frames=(
            "Frame 1: tiny dim warm amber-ochre spark at exact center on pitch-black; "
            "Frame 2: small bright molten-amber impact core cracking open with tiny jagged radial fissures; "
            "Frame 3: jagged glowing ochre-gold tectonic fissure star branching outward around a bright crater core; "
            "Frame 4: expanding circular seismic shockwave ring with glowing amber fissure lines and lifting earthen stone splinters."
        ),
        row2_frames=(
            "Frame 5: erupting radial stone-fissure crater with blazing molten-amber cracks and glowing ochre dust ring surging outward; "
            "Frame 6: powerful seismic burst throwing rim-lit dark-ochre rock shards outward amid incandescent amber shockwave rings; "
            "Frame 7: massive radiant tectonic rupture star with blazing honey-amber magma fissures and swirling luminous golden-ochre dust; "
            "Frame 8: PEAK CLIMAX — explosive molten-amber and warm-ochre tectonic stone-fissure crater shockwave erupting with bright dust rings and flying rock embers."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding white-amber fissure core pulsing outward through expanding concentric golden-ochre seismic dust rings; "
            "Frame 10: seismic crater glow cresting as glowing ochre dust plumes billow gently and rock sparks scatter radially; "
            "Frame 11: cooling golden-amber fissure arcs breaking apart into swirling warm ochre dust wisps and drifting embers; "
            "Frame 12: fading translucent amber-ochre dust ring wisps and sparse glowing mineral sparks."
        ),
        row4_frames=(
            "Frame 13: dim warm ochre dust wisps and cooling amber grit specks drifting on pitch-black; "
            "Frame 14: sparse faint golden-brown ember dots dispersing on pitch-black; "
            "Frame 15: a few barely visible tiny dim ochre dust specks on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny amber pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia earth-impact additive VFX on pure pitch-black (#000000): "
            "incandescent molten-amber fissures, warm sunlit ochre-bronze dust rings, rim-lit dark-ochre "
            "stone facets, bold mineral brushwork."
        ),
    ),
    _make_spec(
        sheet_id="imp_tidal_crest",
        title="Abyssal Cerulean-Jade Tidal Crest Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): a crashing cerulean-jade "
            "and silver-foam abyssal wave-spiral swirling inward and bursting outward into radiant "
            "translucent water arcs and luminous mist droplets."
        ),
        row1_frames=(
            "Frame 1: tiny dim cerulean-silver water-droplet glint at exact center on pitch-black; "
            "Frame 2: small luminous turquoise-cerulean swirl curl igniting at center; "
            "Frame 3: twin graceful Song-Ming painted cerulean-jade wave crests spiraling tightly inward around center; "
            "Frame 4: accelerating luminous azure-jade whirlpool vortex foaming with bright silver-white sea-spray highlights."
        ),
        row2_frames=(
            "Frame 5: coiled abyssal wave-spiral compressing tightly then erupting outward into curling silver-foam water claws; "
            "Frame 6: crashing circular crest of translucent cerulean-jade water ribbons throwing bright pearlescent foam droplets radially; "
            "Frame 7: radiant expanding abyssal wave-burst with sweeping calligraphic azure-jade tide arcs and glistening silver spray; "
            "Frame 8: PEAK CLIMAX — majestic crashing cerulean-jade and silver-foam tidal crest bursting cleanly outward into glowing spray ribbons and pearl droplets."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — luminous silver-white foam flare ringing the swirling cerulean-jade tidal burst with abundant sparkling water droplets; "
            "Frame 10: crashing wave arcs breaking cleanly into curving azure-jade mist ribbons and flying silver droplets; "
            "Frame 11: swirling glowing water-mist curls and dispersing translucent cerulean-silver droplets softening gently; "
            "Frame 12: fading delicate sea-foam mist wisps and shimmering pale-aqua water droplets drifting."
        ),
        row4_frames=(
            "Frame 13: dim scattered silver-cerulean mist droplets and faint watery vapor wisps on pitch-black; "
            "Frame 14: sparse tiny fading pale-aqua dew glints on pitch-black; "
            "Frame 15: a few barely visible faint silver mist pinpoints on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny silver-blue pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia water-combat additive VFX on pure pitch-black (#000000): "
            "luminous cerulean-jade waves, gleaming silver-white sea-foam highlights, translucent sea-mist "
            "droplets, classical Chinese painted water-curl brushwork."
        ),
    ),
    _make_spec(
        sheet_id="imp_phoenix_nova",
        title="Radiant Phoenix Wing-Burst Nova Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): a radiant scarlet-orange "
            "and honey-gold phoenix wing-burst erupting symmetrically outward in a blazing nova and "
            "scattering luminous glowing phoenix feathers and golden sparks."
        ),
        row1_frames=(
            "Frame 1: tiny dim honey-gold spark at exact center on pitch-black; "
            "Frame 2: small bright scarlet-orange fiery orb igniting warmly at center; "
            "Frame 3: twin curved incandescent scarlet-gold flame plumes unfurling symmetrically left and right from center; "
            "Frame 4: luminous blazing phoenix wing silhouettes sweeping rapidly outward with fiery golden plumage arcs."
        ),
        row2_frames=(
            "Frame 5: grand symmetrical scarlet-orange and honey-gold flame wings flaring wide around an incandescent nova core; "
            "Frame 6: blazing phoenix wing-burst surging with layered glowing fire feathers and bright golden solar sparks; "
            "Frame 7: explosive radiant phoenix nova radiating glorious feathered scarlet-gold flame arcs and luminous ember plumes; "
            "Frame 8: PEAK CLIMAX — breathtaking incandescent scarlet-orange and honey-gold phoenix wing-burst nova at maximum splendor with glowing feathers."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding white-gold nova heart pulsing as dozens of luminous scarlet-gold phoenix feathers burst outward; "
            "Frame 10: blazing flame wings dissolving into sweeping radiant glowing phoenix feathers and swirling fire ribbons; "
            "Frame 11: graceful radial shower of glowing golden-scarlet feathers and bright drifting ember sparks; "
            "Frame 12: dispersing luminous glowing feather silhouettes and thinning warm honey-gold flame wisps."
        ),
        row4_frames=(
            "Frame 13: scattered dimming glowing orange-gold feather wisps and fading fire sparks on pitch-black; "
            "Frame 14: sparse tiny warm golden ember specks drifting on pitch-black; "
            "Frame 15: a few barely visible faint scarlet-gold ember dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny golden pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia phoenix-fire additive VFX on pure pitch-black (#000000): "
            "radiant scarlet-orange flame plumes, luminous honey-gold feather highlights, incandescent "
            "white-gold core, elegant painted plumage brushwork."
        ),
    ),
    _make_spec(
        sheet_id="imp_guqin_mandala",
        title="Jade-Gold Acoustic Guqin Resonance Mandala Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): shimmering jade-gold "
            "concentric acoustic resonance ripples and luminous plucked harmonic string-arcs pulsing "
            "symmetrically outward in a musical soundwave mandala and fading into golden harmonic motes."
        ),
        row1_frames=(
            "Frame 1: tiny dim warm jade-gold pinpoint spark at exact center on pitch-black; "
            "Frame 2: single slender luminous golden plucked guqin string line vibrating sharply across center; "
            "Frame 3: vibrating golden harmonic string-arcs generating a crisp glowing celadon-jade circular soundwave ripple; "
            "Frame 4: concentric jade-gold acoustic resonance rings expanding smoothly with shimmering curved harmonic wave-crests."
        ),
        row2_frames=(
            "Frame 5: multi-layered circular jade-gold soundwave mandala blooming outward with intersecting luminous plucked string arcs; "
            "Frame 6: radiant symmetrical acoustic mandala pulsing brightly with fine emerald-jade ripple filigree and golden resonance nodes; "
            "Frame 7: resonant luminous jade-gold harmonic rings vibrating intensely with delicate glowing wave-petals and golden stardust; "
            "Frame 8: PEAK CLIMAX — breathtaking shimmering jade-gold concentric acoustic resonance mandala and luminous harmonic string-arcs at full brilliance."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — radiant pale-gold harmonic pulse rippling cleanly outward across the glowing celadon-jade acoustic mandala; "
            "Frame 10: concentric acoustic rings turning delicate and translucent as luminous string-arcs shimmer and unbind into golden sparks; "
            "Frame 11: dissolving jade-gold soundwave ring segments floating outward with drifting harmonic gold motes; "
            "Frame 12: faint shimmering celadon-jade ripple wisps and delicate warm gold harmonic dust dispersing."
        ),
        row4_frames=(
            "Frame 13: dim broken jade-gold light wisps and tiny shimmering acoustic motes on pitch-black; "
            "Frame 14: sparse fading pale-gold harmonic dust specks on pitch-black; "
            "Frame 15: a few barely visible tiny jade-gold dust pinpoints on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny pale-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia acoustic-qi additive VFX on pure pitch-black (#000000): "
            "shimmering celadon-jade soundwave ripples, luminous antique-gold harmonic string lines, "
            "pearlescent ivory resonance highlights, refined geometric-calligraphic brushwork."
        ),
    ),
    _make_spec(
        sheet_id="imp_blood_moon",
        title="Crimson Blood-Moon Crescent Slash Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): a dramatic crimson-vermilion "
            "and pale-gold crescent blood-moon slash carving fiercely across center and erupting into "
            "incandescent dark-ruby mist sparks and crimson crescent slivers."
        ),
        row1_frames=(
            "Frame 1: tiny dim crimson-gold glint at lower-left of center on pitch-black; "
            "Frame 2: razor-thin glowing crimson-vermilion crescent sliver igniting along a tight lunar curve; "
            "Frame 3: fierce glowing blood-red crescent moon arc sweeping rapidly around center with a sharp pale-gold cutting edge; "
            "Frame 4: dramatic full crimson blood-moon crescent slash carving boldly across center with trailing ruby mist."
        ),
        row2_frames=(
            "Frame 5: blazing crimson-vermilion blood-moon crescent flaring wider with incandescent pale-gold rim glare and ruby sparks; "
            "Frame 6: twin intersecting crimson lunar slash arcs framing a glowing vermilion blood-moon halo at center; "
            "Frame 7: explosive blood-moon impact erupting outward with dramatic scarlet crescent ribbons and bright pale-gold sparks; "
            "Frame 8: PEAK CLIMAX — striking dramatic crimson-vermilion and pale-gold blood-moon crescent slash erupting at peak intensity with radiant ruby mist sparks."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — incandescent pale-gold lunar edge flare cutting through swirling crimson-ruby impact mist and bright sparks; "
            "Frame 10: blazing crimson crescent breaking apart into sweeping dark-ruby mist ribbons and glowing scarlet slivers; "
            "Frame 11: swirling glowing crimson-ruby vapor wisps and scattering pale-gold lunar sparks dispersing gently; "
            "Frame 12: fading translucent dark-ruby mist curls and sparse glowing crimson ember flecks."
        ),
        row4_frames=(
            "Frame 13: dim cooling crimson mist wisps and tiny ruby-gold spark specks on pitch-black; "
            "Frame 14: sparse fading scarlet dust specks drifting on pitch-black; "
            "Frame 15: a few barely visible faint dark-crimson spark dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny crimson pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia dark-lunar additive VFX on pure pitch-black (#000000): "
            "dramatic crimson-vermilion, luminous glowing ruby mist, crisp pale-gold crescent blade highlights, "
            "expressive high-contrast brushwork."
        ),
    ),
    _make_spec(
        sheet_id="imp_starlight_collapse",
        title="Celestial Indigo-Gold Starlight Collapse Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): a luminous indigo-violet "
            "and pale-gold celestial constellation ring converging sharply inward toward center, then "
            "bursting outward into shimmering four-point starlight dust and cosmic wisps."
        ),
        row1_frames=(
            "Frame 1: tiny dim pale-gold pinpoint star at exact center on pitch-black; "
            "Frame 2: delicate circular ring of six tiny glowing pale-gold constellation dots appearing symmetrically around center; "
            "Frame 3: fine luminous indigo-violet and gold star-lines connecting the constellation ring as it draws smoothly inward; "
            "Frame 4: shrinking radiant celestial constellation ring pulling indigo-violet starlight streams sharply toward the glowing center."
        ),
        row2_frames=(
            "Frame 5: collapsing constellation ring compressing into a super-dense blinding pale-gold and indigo-violet stellar core; "
            "Frame 6: tiny ultra-bright star-collapse flash pinching inward with tight concentric violet-gold gravity rings; "
            "Frame 7: explosive celestial supernova rebound bursting outward from the collapsed point into radial indigo-gold starlight rays; "
            "Frame 8: PEAK CLIMAX — dazzling luminous indigo-violet and pale-gold celestial starlight burst radiating crisp four-point stars and cosmic nebula ribbons."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — radiant expanding starlight shockwave ring filled with twinkling pale-gold four-point stars and glowing indigo-violet stardust; "
            "Frame 10: celestial burst expanding softly as bright constellation rings dissolve into swirling indigo-violet and gold stardust; "
            "Frame 11: shimmering cloud of delicate four-point pale-gold stars and wispy indigo-violet nebula curls dispersing; "
            "Frame 12: fading scattered pale-gold starlight sparkles and soft faint indigo dust wisps."
        ),
        row4_frames=(
            "Frame 13: dim twinkling pale-gold stardust flecks and faint indigo wisps on pitch-black; "
            "Frame 14: sparse shrinking golden-violet starlight pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint starlight dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny pale-gold star pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia celestial additive VFX on pure pitch-black (#000000): "
            "luminous indigo-violet astral mist, radiant pale-gold four-point stars, crisp fine constellation "
            "filigree lines, ethereal cosmic brushwork."
        ),
    ),
    _make_spec(
        sheet_id="imp_void_eclipse",
        title="Obsidian Solar-Corona Void Eclipse Impact",
        art_description=(
            "Additive impact burst centered on pure pitch-black (#000000): a high-contrast obsidian-gold "
            "and incandescent solar-corona eclipse ring tearing open around a pitch-black void core disk "
            "and collapsing into radiant golden-white corona flares."
        ),
        row1_frames=(
            "Frame 1: tiny dim antique-gold crescent glint at exact center on pitch-black; "
            "Frame 2: slender razor-sharp incandescent gold ring outlining a small pitch-black eclipse core disk; "
            "Frame 3: expanding dark obsidian void disk encircled by a blazing bright white-gold solar corona ring; "
            "Frame 4: dramatic solar eclipse ring tearing open wider with fiery golden-white coronal flame tongues licking radially outward."
        ),
        row2_frames=(
            "Frame 5: roaring obsidian-black void core rimmed by an intense blazing solar-corona gold halo and swirling luminous dust arcs; "
            "Frame 6: colossal high-contrast eclipse ring surging with sweeping white-gold coronal prominences and diamond-ring light flares; "
            "Frame 7: radiant solar-corona eclipse ring blazing at extreme contrast with brilliant golden-white corona flares arcing around the dark center; "
            "Frame 8: PEAK CLIMAX — breathtaking high-contrast obsidian-gold solar-corona eclipse ring with blinding white-gold diamond flares erupting symmetrically."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — intense solar-corona ring flashing brightly as glowing golden-white corona flares whip inward and outward; "
            "Frame 10: eclipse ring tearing apart and collapsing inward into blazing golden corona arcs and swirling incandescent dust; "
            "Frame 11: shattered glowing antique-gold corona flare wisps and bright pale-gold sparks spiraling softly; "
            "Frame 12: thinning golden-amber solar mist tendrils and dispersing luminous corona dust specks."
        ),
        row4_frames=(
            "Frame 13: dim cooling antique-gold flare wisps and sparse golden dust specks on pitch-black; "
            "Frame 14: sparse fading pale-gold corona pinpoints on pitch-black; "
            "Frame 15: a few barely visible tiny dim gold dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny gold pinpoints."
        ),
        palette_and_style=(
            "High-contrast Song-Ming painterly xianxia eclipse additive VFX on pure pitch-black (#000000): "
            "pitch-black void eclipse disk sharply rimmed by blinding white-gold and burnished obsidian-gold "
            "solar corona flares, razor-sharp celestial brushwork."
        ),
    ),
)


# ---------------------------------------------------------------------------
# Part B: First 29 Sorted Tier-3 Ultimate Bespoke Flipbooks (`t3_<art_id>.webp`)
# ---------------------------------------------------------------------------
TIER3_BESPOKE_SPECS: tuple[FlipbookSpec, ...] = (
    _make_spec(
        sheet_id="t3_aftershock-slam",
        title="Aftershock Slam (Earth Tremor Palm)",
        art_description=(
            "Compact centered Tier-3 earth palm emblem floating in pure pitch-black (#000000): a glowing "
            "ochre-bronze earthen palm imprint centered inside tight concentric sand-gold tremor shockwave "
            "rings with generous pitch-black margin around all sides, shattering cleanly into glowing dust."
        ),
        row1_frames=(
            "Frame 1: tiny dim warm ochre-gold spark at exact center on pitch-black; "
            "Frame 2: small glowing ochre-bronze open palm silhouette igniting cleanly at exact center; "
            "Frame 3: compact luminous earthen-bronze palm imprint ringed by a tight circular amber tremor halo; "
            "Frame 4: palm emblem glowing brighter as a second tight concentric ochre-gold tremor ring pulses neatly around it."
        ),
        row2_frames=(
            "Frame 5: twin tight concentric ochre-bronze tremor rings circling the glowing palm imprint well inside center; "
            "Frame 6: palm imprint pulsing intensely as a third bright sand-gold aftershock ring blooms compactly around center; "
            "Frame 7: crisp triple-ringed tectonic palm medallion blazing with warm sand-gold tremor waves and tiny earthen sparks; "
            "Frame 8: PEAK CLIMAX — radiant compact ochre-bronze palm imprint ringed by crisp triple sand-gold aftershock tremor rings floating inside wide empty pitch-black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — bright warm sand-gold tremor flare pulsing cleanly across the compact triple seismic rings and palm seal; "
            "Frame 10: glowing palm imprint fracturing inward into compact swirling ochre dust and fading ring arcs; "
            "Frame 11: broken glowing bronze-amber tremor arcs and warm sand-gold mineral dust dispersing softly; "
            "Frame 12: fading delicate ochre dust wisps and scattered warm golden earthen sparks."
        ),
        row4_frames=(
            "Frame 13: dim warm ochre dust wisps and tiny sand-gold mineral specks on pitch-black; "
            "Frame 14: sparse fading bronze-amber dust pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint ochre specks on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny sand-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia earth-martial VFX on pure pitch-black (#000000): "
            "warm ochre-bronze (#BF7B34), luminous sand-gold highlights (#E9BE81), incandescent ivory-amber core. "
            "Keep the entire concentric ring emblem compact within the central 60% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_ambush-talisman",
        title="Ambush Talisman (Tri-Seal Snare Burst)",
        art_description=(
            "Compact centered Tier-3 talisman snare medallion floating in pure pitch-black (#000000): "
            "three small glowing spirit-lavender and pale-lilac Daoist talisman ribbons (pure abstract "
            "geometric knotwork ONLY, ZERO text) locking into a tight central triangle that bursts cleanly."
        ),
        row1_frames=(
            "Frame 1: three tiny dim pale-lilac spark glints clustered closely at exact center on pitch-black; "
            "Frame 2: three small luminous spirit-lavender talisman strips appearing tightly around exact center; "
            "Frame 3: the three small glowing lilac-violet talisman strips (abstract geometric zigzags ONLY, zero text) locking into a compact triangle; "
            "Frame 4: compact glowing triangular spirit-snare medallion spinning tightly at center inside wide black margin."
        ),
        row2_frames=(
            "Frame 5: tight lilac-violet talisman triangle glowing brighter with crisp pale-lavender energy threads inside; "
            "Frame 6: blazing violet-silver hex energy swelling compactly inside the centered talisman triangle; "
            "Frame 7: crisp ambush detonation bursting from the centered talisman triangle into a compact lilac-white starburst; "
            "Frame 8: PEAK CLIMAX — dazzling compact spirit-lavender and lilac-white triangular ambush talisman burst floating inside wide empty pitch-black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — bright pale-lilac and violet-silver chaos pulse shimmering across the compact talisman burst; "
            "Frame 10: exploding lilac talisman fragments curling inward and breaking into glowing violet sparks; "
            "Frame 11: dispersing glowing lavender paper-light embers and delicate violet energy wisps; "
            "Frame 12: fading translucent lilac mist threads and sparse shimmering silver-violet dust."
        ),
        row4_frames=(
            "Frame 13: dim drifting spirit-lavender embers and faint lilac smoke curls on pitch-black; "
            "Frame 14: sparse fading pale-lilac spark specks on pitch-black; "
            "Frame 15: a few barely visible faint violet dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny pale-lilac pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia talisman-trap VFX floating in seamless pure pitch-black (#000000): "
            "luminous spirit-lavender (#AF94DC), pale lilac-white highlights (#DAC6E9), violet-silver sparks. "
            "Keep the entire triangular burst compact within the central 58% of every cell (ZERO text)."
        ),
    ),
    _make_spec(
        sheet_id="t3_ash-feather-gale",
        title="Ash-Feather Gale (Ashen Phoenix Fan Vortex)",
        art_description=(
            "Bespoke Tier-3 fire fan gale on pure pitch-black (#000000): a sweeping glowing folding-fan "
            "wind arc whipping into a roaring amber-orange and honey-gold whirlwind of incandescent "
            "ashen-phoenix feathers and fire ribbons that erupts outward and cools into drifting glowing cinders."
        ),
        row1_frames=(
            "Frame 1: tiny dim amber-gold cinder spark at lower-left of center on pitch-black; "
            "Frame 2: graceful curved fan-shaped arc of warm amber wind and glowing honey-gold sparks sweeping upward; "
            "Frame 3: sweeping fiery fan-gale crescent curling inward with burning ember-orange phoenix feathers caught in the wind; "
            "Frame 4: accelerating fiery whirlwind of blazing amber-orange wind ribbons and glowing phoenix plumes coiling around center."
        ),
        row2_frames=(
            "Frame 5: roaring spiral fire-gale widening rapidly with dozens of bright honey-gold and amber burning feathers; "
            "Frame 6: dense incandescent whirlwind of sweeping flame-wind arcs and glowing phoenix tail-feathers cresting upward; "
            "Frame 7: explosive fiery gale expanding cleanly with blazing amber-orange vortex streams and luminous golden feather showers; "
            "Frame 8: PEAK CLIMAX — breathtaking blazing amber-orange and honey-gold ash-feather phoenix gale swirling in full Song-Ming painterly fury."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — incandescent honey-gold vortex heart flaring as glowing flaming feathers burst radially outward in a fiery storm; "
            "Frame 10: fire-gale spiral uncoiling into wide graceful ribbons of cooling orange fire and drifting glowing feathers; "
            "Frame 11: abundant glowing cinder-amber feathers and swirling warm golden ash motes dispersing gently; "
            "Frame 12: fading scattered ember feathers and delicate translucent fiery smoke wisps."
        ),
        row4_frames=(
            "Frame 13: dim drifting glowing ash-cinders and faint orange-gold feather wisps on pitch-black; "
            "Frame 14: sparse tiny cooling amber cinder specks on pitch-black; "
            "Frame 15: a few barely visible faint ember dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny cinder pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia fire-gale VFX on pure pitch-black (#000000): "
            "blazing amber-orange (#E48B34), luminous honey-gold feather highlights (#F7C168), "
            "incandescent white-gold cinders, dynamic calligraphic wind-and-plumage brushwork."
        ),
    ),
    _make_spec(
        sheet_id="t3_blade-thousand-cut-return",
        title="Thousand-Cut Return (Converging Sword Afterimage Burst)",
        art_description=(
            "Bespoke Tier-3 metal sword ultimate on pure pitch-black (#000000): a rapid radial flurry "
            "of gleaming steel-silver and moon-white sword afterimage slash trails converging simultaneously "
            "back onto exact center into one blinding thousand-cut starburst return, scattering metallic glints."
        ),
        row1_frames=(
            "Frame 1: tiny dim steel-silver pinpoint glint at exact center on pitch-black; "
            "Frame 2: three razor-thin luminous silver-white sword slash trails flashing outward at crisp angles; "
            "Frame 3: six crisscrossing gleaming steel-silver sword afterimage arcs shimmering around center; "
            "Frame 4: dense circular ring of twelve glowing silver-white blade afterimage streaks hovering poised inward."
        ),
        row2_frames=(
            "Frame 5: all glowing steel-silver sword afterimages snapping inward simultaneously along sharp convergent radial trajectories; "
            "Frame 6: converging storm of blinding moon-white sword streaks intersecting tightly at exact center; "
            "Frame 7: hyper-dense multi-angle steel-silver slash lattice igniting a blazing white-silver metallic shock ring; "
            "Frame 8: PEAK CLIMAX — blinding thousand-cut return starburst of razor-sharp moon-white and polished steel-silver sword rays exploding cleanly from center."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — dazzling white-silver sword-qi cross-flash radiating sharp metallic slash streaks and gleaming steel sparks; "
            "Frame 10: intersecting silver sword trails snapping outward and shattering into dozens of bright metallic blade slivers; "
            "Frame 11: dispersing crisp steel-silver light slivers and delicate swirling metallic sword-qi sparks; "
            "Frame 12: fading scattered moon-white blade glints and fine silver steel dust."
        ),
        row4_frames=(
            "Frame 13: dim shrinking steel-silver light streaks and tiny metallic sparks on pitch-black; "
            "Frame 14: sparse fading moon-white glint pinpoints on pitch-black; "
            "Frame 15: a few barely visible tiny pale-silver specks on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny silver pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia sword-art VFX on pure pitch-black (#000000): "
            "polished steel-silver (#BEC2CA), blinding moon-white blade edges (#E4E4E2), crisp metallic "
            "specular glints, ultra-sharp calligraphic slash brushwork."
        ),
    ),
    _make_spec(
        sheet_id="t3_body-splitting-the-mountain",
        title="Splitting the Mountain (Compact Vertical Axe Cleave)",
        art_description=(
            "Compact centered Tier-3 mountain-cleaving emblem floating in pure pitch-black (#000000): a "
            "focused glowing crimson-iron and coral-white vertical battle-axe energy crescent cleaving "
            "cleanly down the exact middle of a compact twin-peak shockwave medallion inside wide black margin."
        ),
        row1_frames=(
            "Frame 1: tiny dim crimson-coral spark at exact center on pitch-black; "
            "Frame 2: small bright vertical coral-white axe-edge gleam igniting just above center; "
            "Frame 3: compact crimson-rimmed glowing battle-axe crescent sweeping downward through exact center; "
            "Frame 4: crisp vertical crimson-and-white energy cleave splitting a small glowing circular shockwave at center."
        ),
        row2_frames=(
            "Frame 5: focused vertical crimson-coral cleave line parting two small stylized glowing crimson-gold mountain-ridge halves left and right; "
            "Frame 6: intense vertical coral-white axe-blade light flaring brightly between the twin split rock-ridge arcs inside center; "
            "Frame 7: radiant compact crimson-white mountain-splitting emblem blazing with sharp horizontal shock sparks well inside cell bounds; "
            "Frame 8: PEAK CLIMAX — dramatic compact crimson-iron and incandescent coral-white vertical axe-cleave splitting twin glowing peak arcs floating inside wide pitch-black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding coral-white central cleave flare illuminating the compact split crimson shockwave and sparks; "
            "Frame 10: vertical cleave wave softening into curling crimson-coral flame wisps and drifting fiery shards; "
            "Frame 11: dispersing glowing crimson energy ribbons and warm coral-gold sparks separating cleanly; "
            "Frame 12: fading broken crimson-red slash wisps and sparse cooling rose-gold sparks."
        ),
        row4_frames=(
            "Frame 13: dim cooling crimson-coral wisps and scattered tiny embers on pitch-black; "
            "Frame 14: sparse fading dark-crimson ember specks on pitch-black; "
            "Frame 15: a few barely visible faint red-coral spark dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny crimson pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia heavy-martial VFX floating in seamless pure pitch-black (#000000): "
            "deep crimson-iron (#B62C2B), incandescent coral-white cutting edge (#E78179), white-gold core. "
            "Keep the entire vertical cleave and split arcs compact within the central 58% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_branding-seal",
        title="Branding Seal (Amethyst Soul-Brand Stamp)",
        art_description=(
            "Bespoke Tier-3 soul seal strike on pure pitch-black (#000000): a heavy glowing "
            "amethyst-violet and ethereal lavender octagonal soul-brand seal (pure abstract geometric "
            "knotwork ONLY, ZERO text/characters) plunging onto center to sear a blazing spiritual brand "
            "ring while ghostly violet soul-wisps rise upward."
        ),
        row1_frames=(
            "Frame 1: tiny dim pale-lavender soul spark at exact center on pitch-black; "
            "Frame 2: small glowing amethyst-violet octagonal seal outline condensing sharply at center; "
            "Frame 3: ornate octagonal glowing lavender-amethyst soul seal expanding with abstract geometric knotwork (zero text); "
            "Frame 4: blazing octagonal soul-brand seal slamming tightly with a sharp bright lavender impact ring."
        ),
        row2_frames=(
            "Frame 5: seared amethyst-violet octagonal brand pulsing fiercely as translucent lavender soul-flame wisps curl upward from its edges; "
            "Frame 6: intense violet-white spectral light pouring out from the branded octagonal ring with swirling ghostly tendrils; "
            "Frame 7: radiant glowing amethyst soul-brand blazing brightly inside a swirling ethereal lavender spirit-wisp halo; "
            "Frame 8: PEAK CLIMAX — breathtaking incandescent amethyst-violet and ethereal pale-lavender soul-branding seal flaring with rising ghostly soul wisps."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding lavender-white spectral pulse radiating across the octagonal brand while luminous violet spirit wisps spiral upward; "
            "Frame 10: glowing octagonal brand softening and unraveling upward into ribbons of translucent amethyst soul-fire; "
            "Frame 11: rising swirling pale-lavender soul-wisps and dissolving amethyst seal sparks drifting gently upward; "
            "Frame 12: fading ethereal violet-lavender spirit wisps and fine shimmering pale-lilac motes."
        ),
        row4_frames=(
            "Frame 13: dim floating lavender spirit wisps and tiny amethyst sparks on pitch-black; "
            "Frame 14: sparse fading pale-lavender soul motes on pitch-black; "
            "Frame 15: a few barely visible faint lilac dust pinpoints on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny lavender pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia soul-art VFX on pure pitch-black (#000000): "
            "spectral amethyst-violet (#B397E4), ethereal pale-lavender highlights (#DCC6ED), ghostly "
            "white-violet core. Pure abstract geometric seal knotwork ONLY — STRICTLY ZERO text or characters."
        ),
    ),
    _make_spec(
        sheet_id="t3_broken-sleeve-stroke",
        title="Broken-Sleeve Stroke (Torn Silk & Steel Crescent)",
        art_description=(
            "Compact centered Tier-3 decisive metal sword crescent floating in pure pitch-black (#000000): "
            "a razor-clean sweeping slate-steel and frosted silver-blue circular crescent sword stroke "
            "severing translucent glowing silk-sleeve ribbons neatly inside wide black margin."
        ),
        row1_frames=(
            "Frame 1: tiny dim frosted silver-blue blade glint at exact center on pitch-black; "
            "Frame 2: small curved luminous silver-slate sword-draw arc sweeping compactly at center; "
            "Frame 3: compact razor-sharp frosted silver-blue crescent sword arc slicing smoothly around center; "
            "Frame 4: crisp full circular crescent sword stroke flashing brightly with cool steel-blue mist."
        ),
        row2_frames=(
            "Frame 5: translucent glowing silk-ribbon wisps fluttering along the compact crescent blade and snapping cleanly apart; "
            "Frame 6: bright slate-steel and silver-white crescent shockwave flaring neatly with severed glowing silk trails; "
            "Frame 7: crisp sunder flash blooming along the compact silver-blue sword crescent well inside cell bounds; "
            "Frame 8: PEAK CLIMAX — razor-crisp compact slate-steel and frosted silver-blue crescent sword slash splitting luminous silk-sleeve ribbons floating inside wide pitch-black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding silver-white blade-edge flare pulsing across the compact severed steel-blue ribbons and sharp sparks; "
            "Frame 10: crescent blade arc softening into graceful curling silver-blue silk wisps and fine metallic sparks; "
            "Frame 11: drifting torn frosted-silver ribbon wisps and delicate steel-blue light slivers dispersing; "
            "Frame 12: fading translucent slate-silver mist trails and sparse fine silver-white sparks."
        ),
        row4_frames=(
            "Frame 13: dim drifting pale silver-blue wisps and tiny steel glints on pitch-black; "
            "Frame 14: sparse fading frosted-silver dust specks on pitch-black; "
            "Frame 15: a few barely visible faint cool-silver pinpoints on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny pale-silver pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia sword-silk VFX floating in seamless pure pitch-black (#000000): "
            "cool slate-steel (#778197), bright frosted silver-blue highlights (#C4CBD7), white-silver edge. "
            "Keep the entire crescent and silk wisps compact within the central 58% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_corona-lance-of-totality",
        title="Corona Lance of Totality (Twin Solar Eclipse Beams)",
        art_description=(
            "Bespoke Tier-3 solar corona piercing lance on pure pitch-black (#000000): a piercing "
            "blazing solar-gold and sun-ivory lance shooting diagonally-horizontally through a glowing "
            "eclipse ring at center, splitting into twin blinding totality beams and erupting into a "
            "radiant solar-corona starburst."
        ),
        row1_frames=(
            "Frame 1: tiny dim solar-gold pinpoint spark at left-of-center on pitch-black; "
            "Frame 2: slender glowing sun-ivory spear point igniting alongside a small golden-rimmed eclipse ring at center; "
            "Frame 3: razor-straight blazing solar-gold corona lance piercing cleanly into the glowing eclipse halo; "
            "Frame 4: bright piercing sun-gold spear beam punching straight through the eclipse ring with a fierce golden impact ring."
        ),
        row2_frames=(
            "Frame 5: solar corona lance flaring intensely at the eclipse ring and splitting cleanly into twin parallel blazing sun-ivory beams; "
            "Frame 6: twin incandescent solar-gold totality lances surging outward with concentric blazing golden sonic rings; "
            "Frame 7: explosive solar-corona starburst radiating from the eclipsed core around the blazing twin golden beams; "
            "Frame 8: PEAK CLIMAX — blinding solar-gold and sun-ivory twin totality corona lances bursting through a blazing eclipse halo in radiant glory."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — maximum white-gold solar flare pulsing across the twin piercing beams and golden corona ring; "
            "Frame 10: blazing twin sun-lance beams narrowing and dissolving into sweeping golden solar-flare ribbons and bright sparks; "
            "Frame 11: swirling glowing sun-ivory corona wisps and abundant sparkling golden light motes dispersing; "
            "Frame 12: fading translucent warm solar-gold flare trails and fine sun-ivory stardust."
        ),
        row4_frames=(
            "Frame 13: dim golden solar wisps and tiny bright sun-gold sparks on pitch-black; "
            "Frame 14: sparse fading pale-gold light specks on pitch-black; "
            "Frame 15: a few barely visible faint ivory-gold pinpoints on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny sun-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia solar-eclipse VFX on pure pitch-black (#000000): "
            "blazing solar-gold (#E4B138), blinding sun-ivory highlights (#F7E28E), crisp high-contrast "
            "dark eclipse-ring accent, radiant piercing celestial brushwork."
        ),
    ),
    _make_spec(
        sheet_id="t3_crane-edge-draw",
        title="Crane-Edge Draw (Triple Silver Crane-Wing Slash)",
        art_description=(
            "Bespoke Tier-3 quick crane-sword draw on pure pitch-black (#000000): three ultra-graceful "
            "intersecting slate-silver and pearlescent-white crane-wing blade draw-arcs sweeping cleanly "
            "through center like a white crane spreading razor wings, trailing luminous silvery crane feathers."
        ),
        row1_frames=(
            "Frame 1: tiny dim pearlescent-silver glint at exact center on pitch-black; "
            "Frame 2: single ultra-sleek luminous silver-white blade draw-arc slicing gracefully upward-right; "
            "Frame 3: second symmetrical pearlescent-silver crane-wing slash sweeping smoothly opposite the first; "
            "Frame 4: third razor-clean curved steel-silver blade arc intersecting center to form a poised crane-wing crest."
        ),
        row2_frames=(
            "Frame 5: triple intersecting silver-white blade arcs flaring into luminous stylized crane-wing slash plumes; "
            "Frame 6: graceful outspread pearlescent-white and cool crane-slate sword-wing arcs radiating crisp feather-blade trails; "
            "Frame 7: radiant crane-edge flourish gleaming brightly with razor-clean silver arcs and fluttering glowing crane feathers; "
            "Frame 8: PEAK CLIMAX — breathtaking triple silver-white and crane-slate sword-wing draw arcs blossoming with luminous pearlescent feathers."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — crisp blinding pearl-white slash flash illuminating the graceful triple crane-wing blade trails and drifting feathers; "
            "Frame 10: razor-clean sword arcs softening into fluttering glowing white-silver crane feathers and delicate steel mist; "
            "Frame 11: graceful shower of luminous pearlescent crane feathers and fine silver sword-qi sparks drifting gently; "
            "Frame 12: fading scattered silvery feather wisps and subtle slate-white light glints."
        ),
        row4_frames=(
            "Frame 13: dim drifting pale-silver feather wisps and tiny pearl glints on pitch-black; "
            "Frame 14: sparse fading white-silver light specks on pitch-black; "
            "Frame 15: a few barely visible faint silver-slate pinpoints on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny pearl-silver pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia crane-sword VFX on pure pitch-black (#000000): "
            "cool crane-slate (#798394), crisp pearlescent white-silver highlights (#C7CDD7), pure luminous "
            "white blade edge, refined calligraphic crane-plumage brushwork."
        ),
    ),
    _make_spec(
        sheet_id="t3_earth-mountain-presses-sky",
        title="Mountain Presses the Sky (Descending Amber Peak Crush)",
        art_description=(
            "Compact centered Tier-3 mountain seal emblem floating in pure pitch-black (#000000): a "
            "sculpted glowing ochre-copper and amber-gold Song-Ming mountain-peak silhouette descending "
            "cleanly onto a small circular golden tectonic ring at center, radiating a compact amber shockwave."
        ),
        row1_frames=(
            "Frame 1: tiny dim amber-copper spark at center on pitch-black; "
            "Frame 2: small glowing golden-copper outline of a stylized Song-Ming mountain peak forming just above center; "
            "Frame 3: compact luminous ochre-copper and amber-gold mountain-peak emblem hovering neatly over a small glowing base ring; "
            "Frame 4: glowing amber-gold mountain silhouette dropping cleanly downward onto the central tectonic ring."
        ),
        row2_frames=(
            "Frame 5: descending luminous ochre-copper peak pressing firmly onto the circular base ring with a crisp amber flash; "
            "Frame 6: compact golden-copper mountain seal pulsing brightly with tight concentric amber shockwaves and small glowing rock shards; "
            "Frame 7: radiant Song-Ming mountain-peak emblem glowing intensely inside a compact circular golden dust halo; "
            "Frame 8: PEAK CLIMAX — sculpted blazing ochre-copper and amber-gold mountain peak pressing into a crisp compact concentric shockwave floating inside wide pitch-black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — incandescent golden-white shockwave cresting tightly around the glowing amber mountain emblem with bright sparks; "
            "Frame 10: glowing mountain form dissolving smoothly upward into curling amber-copper mist and fading golden rings; "
            "Frame 11: dispersing warm ochre-gold mountain-mist curls and scattered mineral embers; "
            "Frame 12: fading translucent copper-amber dust curls and sparse golden earth motes."
        ),
        row4_frames=(
            "Frame 13: dim warm ochre-copper dust wisps and tiny amber specks on pitch-black; "
            "Frame 14: sparse fading amber-gold grit pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint copper dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny amber pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia shanshui mountain-seal VFX floating in seamless pure pitch-black (#000000): "
            "molten ochre-copper (#C4762D), radiant amber-gold highlights (#E9AA62). Keep the entire mountain "
            "and ring silhouette compact within the central 60% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_eclipse-heaven-light-slash",
        title="Eclipse Heaven-Light Slash (Twin Light-Dark Blade Arcs)",
        art_description=(
            "Compact centered Tier-3 dual-edged eclipse sword emblem floating in pure pitch-black (#000000): "
            "twin intertwining incandescent orchid-white and deep eclipse-violet crescent blade arcs curving "
            "tightly around a small glowing golden-rimmed eclipse ring at exact center."
        ),
        row1_frames=(
            "Frame 1: tiny dim orchid-violet glint at exact center on pitch-black; "
            "Frame 2: small dual-toned violet and pale-gold crescent sliver igniting tightly at center; "
            "Frame 3: compact sweeping eclipse-violet and white-gold crescent blade curving cleanly around a tiny dark core; "
            "Frame 4: crisp small glowing eclipse ring forming at exact center framed by a luminous curved violet-gold blade arc."
        ),
        row2_frames=(
            "Frame 5: crescent slash splitting neatly into twin opposing luminous orchid-white and deep eclipse-violet circular arcs; "
            "Frame 6: twin intertwining light-and-darkness eclipse sword crescents spinning compactly around the central eclipse halo; "
            "Frame 7: radiant compact celestial eclipse-blade emblem flaring with crisp pale-gold light edge and royal eclipse-violet ribbons; "
            "Frame 8: PEAK CLIMAX — breathtaking compact twin intertwining eclipse-violet and orchid-gold crescent blades framing a blazing central eclipse ring inside wide black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — dazzling white-gold and orchid-violet eclipse flash pulsing cleanly across the compact twin crescents; "
            "Frame 10: twin eclipse blade arcs loosening into graceful swirling violet-orchid mist ribbons and pale-gold sparks; "
            "Frame 11: dissolving luminous orchid-violet crescent wisps and drifting starlight sparks; "
            "Frame 12: fading translucent amethyst-violet wisps and sparse pearl-orchid dust."
        ),
        row4_frames=(
            "Frame 13: dim drifting eclipse-violet wisps and tiny orchid-gold sparks on pitch-black; "
            "Frame 14: sparse fading pale-orchid dust specks on pitch-black; "
            "Frame 15: a few barely visible faint violet spark dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny orchid pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia light-and-dark eclipse sword VFX floating in seamless pure pitch-black (#000000): "
            "deep eclipse-violet (#843B94), luminous orchid-white highlights (#D798D5), crisp pale-gold edge. "
            "Keep the entire circular twin-crescent motif compact within the central 60% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_eclipse-mirror-reflection",
        title="Eclipse Mirror Reflection (Sun-Moon Prismatic Flare)",
        art_description=(
            "Compact centered Tier-3 sun-moon mirror medallion floating in pure pitch-black (#000000): "
            "an ornate circular eclipse-magenta and rose-violet Sun-Moon bronze mirror igniting cleanly at "
            "center, focusing crescent light into a crisp compact eight-point prismatic star flare."
        ),
        row1_frames=(
            "Frame 1: tiny dim rose-violet pinpoint glint at exact center on pitch-black; "
            "Frame 2: small crisp circular eclipse-magenta bronze-mirror rim sketching cleanly at exact center; "
            "Frame 3: compact ornate circular Sun-Moon mirror medallion glowing with delicate geometric sun-and-moon crescents inside; "
            "Frame 4: convergent shimmering pearl-white and magenta light wisps pulling smoothly into the glowing mirror core."
        ),
        row2_frames=(
            "Frame 5: compact circular eclipse mirror brightening with sparkling rose-violet prismatic facets inside its rim; "
            "Frame 6: crisp focal star-flare igniting at the center of the ornate circular magenta mirror medallion; "
            "Frame 7: radiant compact prismatic rose-violet and pearl-white eight-point star flare blooming cleanly inside wide black margin; "
            "Frame 8: PEAK CLIMAX — dazzling compact circular Sun-Moon Eclipse Mirror glowing with crisp magenta-violet and pearl-white prismatic star rays well inside cell bounds."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — pearlescent-rose reflection shimmer pulsing cleanly across the ornate circular mirror medallion and compact star rays; "
            "Frame 10: prismatic mirror glare softening into delicate rose-violet crystalline sparkles and a fading circular rim; "
            "Frame 11: dissolving ornate magenta mirror rim and dispersing iridescent pink-violet light motes; "
            "Frame 12: fading translucent rose-magenta shimmer wisps and delicate pearl-pink dust."
        ),
        row4_frames=(
            "Frame 13: dim drifting rose-violet shimmer specks and faint magenta wisps on pitch-black; "
            "Frame 14: sparse fading pale-pink light pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint rose dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny rose-violet pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia mirror-prism VFX floating in seamless pure pitch-black (#000000): "
            "vibrant eclipse-magenta (#902394), radiant rose-violet highlights (#D77DC3), crisp pearl-white "
            "specular center. Keep the entire mirror medallion and star rays compact within the central 58% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_exposing-thread",
        title="Exposing Thread (Crimson-Rose Silk Rift Web)",
        art_description=(
            "Bespoke Tier-3 chaos curse strike on pure pitch-black (#000000): razor-thin luminous "
            "crimson-rose and blush-pink silk threads snapping taut in a sharp geometric web across "
            "center, cinching sharply inward to tear open a glowing pink-crimson void rift that unravels into sparks."
        ),
        row1_frames=(
            "Frame 1: tiny dim blush-pink spark pinpoint at exact center on pitch-black; "
            "Frame 2: two razor-thin glowing crimson-rose silk threads shooting crisply across center in an X; "
            "Frame 3: six luminous crimson-rose and blush-pink taut threads snapping rapidly into an intersecting geometric cat's-cradle web; "
            "Frame 4: fine glowing rose-silk threads vibrating sharply and cinching tighter around the exact center intersection."
        ),
        row2_frames=(
            "Frame 5: taut glowing crimson-rose threads pulling hard at center, cracking open a bright blush-white chaos rift core; "
            "Frame 6: blazing geometric crimson-rose silk web flaring intensely as a jagged luminous rose-pink tear rips open at center; "
            "Frame 7: explosive chaos-exposure flash bursting from the torn rose rift while razor-thin blush-pink threads whip outward; "
            "Frame 8: PEAK CLIMAX — striking vivid crimson-rose and incandescent blush-pink geometric silk-thread web tearing open a blazing luminous rift."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding blush-white exposure flash pulsing along the snapped crimson-rose silk threads and glowing chaos sparks; "
            "Frame 10: snapped glowing rose-crimson silk threads recoiling and curling gracefully outward into fine luminous ribbons; "
            "Frame 11: unraveling delicate crimson-pink thread wisps and abundant shimmering blush-rose sparks dispersing; "
            "Frame 12: fading fine rose-pink silk filaments and sparse glowing crimson-rose motes."
        ),
        row4_frames=(
            "Frame 13: dim drifting crimson-rose thread wisps and tiny pink sparks on pitch-black; "
            "Frame 14: sparse fading blush-pink dust pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint rose spark dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny pink pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia chaos-thread VFX on pure pitch-black (#000000): "
            "vivid crimson-rose (#CD417B), incandescent blush-pink highlights (#F496B8), razor-thin "
            "white-pink silk highlights, crisp delicate calligraphic linework."
        ),
    ),
    _make_spec(
        sheet_id="t3_force-chaos-foreclose",
        title="Foreclose (Ruin Ledger Crossed Seal Stamp)",
        art_description=(
            "Bespoke Tier-3 ruin-ledger chaos seal on pure pitch-black (#000000): twin crossed glowing "
            "imperial-magenta and orchid-pink Daoist foreclosure paper-seal strips (pure abstract geometric "
            "border knotwork ONLY, ZERO text/characters) slapping into a tight X-lock over a blazing square "
            "seal stamp that explodes into luminous fracture shards."
        ),
        row1_frames=(
            "Frame 1: tiny dim orchid-pink spark at exact center on pitch-black; "
            "Frame 2: single glowing magenta-purple rectangular seal strip slapping diagonally across center (abstract geometric pattern only, zero text); "
            "Frame 3: second glowing magenta-orchid seal strip slapping crisply in the opposite diagonal to form a locked glowing X; "
            "Frame 4: bright orchid-pink square imperial ledger seal frame igniting cleanly behind the crossed glowing X strips."
        ),
        row2_frames=(
            "Frame 5: locked crossed magenta foreclosure strips and glowing square seal pulsing fiercely with jagged pink-violet fracture aura; "
            "Frame 6: blazing imperial-magenta chaos seal swelling with incandescent orchid-white cracks along the crossed X; "
            "Frame 7: violent foreclosure burst cracking the glowing magenta seal wide open in sharp orchid-pink shockwave arcs; "
            "Frame 8: PEAK CLIMAX — blazing imperial-magenta and incandescent orchid-pink crossed foreclosure seal erupting explosively into luminous geometric shards."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding orchid-white burst flashing across the shattered crossed magenta strips and glowing chaos shock ring; "
            "Frame 10: shattered glowing magenta-purple seal fragments and torn orchid ribbon strips flying radially outward; "
            "Frame 11: dispersing luminous orchid-pink shard streaks and swirling imperial-magenta chaos sparks; "
            "Frame 12: fading scattered magenta-orchid fragments and fine glowing violet-pink ember dust."
        ),
        row4_frames=(
            "Frame 13: dim cooling magenta-pink shards and tiny glowing orchid specks on pitch-black; "
            "Frame 14: sparse fading orchid-pink dust pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint magenta dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny orchid pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia chaos-seal VFX on pure pitch-black (#000000): "
            "vivid imperial magenta-purple (#BE2A97), glowing orchid-pink highlights (#E972C5), "
            "incandescent white-pink fracture core. Abstract geometric borders ONLY — STRICTLY ZERO text or characters."
        ),
    ),
    _make_spec(
        sheet_id="t3_frozen-hour-seal",
        title="Frozen Hour Seal (Crystalline Sundial Time-Lock)",
        art_description=(
            "Bespoke Tier-3 time-stopping seal on pure pitch-black (#000000): a flat orthographic "
            "glowing frost-amethyst and icy-lavender celestial sundial-compass ring with 12 geometric "
            "radial hour ticks (STRICTLY NO numbers, NO letters, NO characters) rotating smoothly, "
            "snapping dead-frozen in a crystalline flash of lavender-white frost needles, then shattering cleanly."
        ),
        row1_frames=(
            "Frame 1: tiny dim icy-lavender pinpoint spark at exact center on pitch-black; "
            "Frame 2: crisp small circular frost-amethyst compass ring igniting flat at center with two fine radial needle hands; "
            "Frame 3: expanding orthographic celestial sundial ring with 12 pure geometric tick bars (zero numbers, zero text) rotating smoothly clockwise; "
            "Frame 4: full luminous frost-amethyst and icy-lavender geometric sundial ring rotating crisply with concentric arcane ticks."
        ),
        row2_frames=(
            "Frame 5: rotating luminous sundial ring suddenly snapping dead-stop with a sharp crystalline white-lavender chime ring; "
            "Frame 6: frozen geometric sundial ring locking solid as razor-sharp crystalline icy-lavender frost needles sprout radially from all 12 ticks; "
            "Frame 7: blazing time-stopped crystal-lavender sundial halo radiating cold amethyst frost rays and gleaming crystalline facets; "
            "Frame 8: PEAK CLIMAX — breathtaking orthographic frost-amethyst and icy-lavender frozen sundial seal locked in crystalline splendor with frost needles."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding icy-white crystal flash racing around the frozen lavender sundial ring just as fracture lines ignite; "
            "Frame 10: frozen sundial seal shattering cleanly outward into glittering lavender-amethyst ice-glass ring segments and crystal shards; "
            "Frame 11: dispersing tumbling icy-lavender crystal slivers and delicate frozen amethyst mist wisps; "
            "Frame 12: fading scattered pale-lavender frost glints and wispy time-dust motes."
        ),
        row4_frames=(
            "Frame 13: dim drifting icy-lavender crystal flecks and faint amethyst wisps on pitch-black; "
            "Frame 14: sparse fading pale-lavender sparkle pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint frost-lilac dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny icy-lavender pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia chronomancy-seal VFX on pure pitch-black (#000000): "
            "frost-amethyst (#BB9FE1), luminous icy-lavender highlights (#DFC9EA), pure white crystalline "
            "flash. Geometric radial tick marks ONLY — STRICTLY ZERO numerals, ZERO Roman numerals, ZERO text."
        ),
    ),
    _make_spec(
        sheet_id="t3_frozen-marrow-pact",
        title="Frozen Marrow Pact (Crimson-Core Glacial Lance Star)",
        art_description=(
            "Bespoke Tier-3 blood-and-ice pact strike on pure pitch-black (#000000): jagged glacial "
            "frost-cyan and crystalline ice-white lances erupting symmetrically from a tiny glowing "
            "crimson-rimmed pact core, crystallizing into an ornate frozen starburst before shattering into diamond shards."
        ),
        row1_frames=(
            "Frame 1: tiny dim crimson-tinted ice glint at exact center on pitch-black; "
            "Frame 2: small glowing ruby-rimmed frost-cyan pact ring igniting tightly at center; "
            "Frame 3: four razor-sharp translucent glacial-cyan ice lances thrusting symmetrically outward from the glowing pact core; "
            "Frame 4: eight jagged ice-white and frost-cyan crystal spears erupting radially with delicate frozen frost filigree."
        ),
        row2_frames=(
            "Frame 5: intense glacial-cyan ice-lance starburst locking into a lethal crystalline pact crest with subtle glowing crimson core veins; "
            "Frame 6: blazing faceted ice-white and cyan frost spears flaring outward with cold crystalline shockwave ring; "
            "Frame 7: radiant frozen-marrow crystal starburst glowing intensely with diamond specular facets and swirling cold cyan mist; "
            "Frame 8: PEAK CLIMAX — breathtaking glacial frost-cyan and crystalline ice-white pact starburst radiating razor ice lances from a glowing ruby-frost heart."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding ice-white fracture flash shattering across the glacial crystal lances and icy shock ring; "
            "Frame 10: exploding glacial-cyan crystal spears shattering outward into dozens of gleaming diamond ice shards and frosty mist; "
            "Frame 11: swirling radial shower of glittering pale-cyan ice splinters and translucent cold vapor wisps; "
            "Frame 12: fading scattered crystalline ice-white sparkles and soft glacial mist curls."
        ),
        row4_frames=(
            "Frame 13: dim drifting frost-cyan crystal specks and faint cold mist on pitch-black; "
            "Frame 14: sparse fading ice-white glint pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint pale-cyan specks on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny icy pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia ice-pact VFX on pure pitch-black (#000000): "
            "glacial frost-cyan (#7CD0E4), crystalline ice-white highlights (#BFEFF1), subtle glowing "
            "crimson-ruby pact core accent, razor-crisp faceted crystal brushwork."
        ),
    ),
    _make_spec(
        sheet_id="t3_general-last-coin-flick",
        title="Last Coin Flick (Supersonic Antique-Gold Coin Pierce)",
        art_description=(
            "Bespoke Tier-3 last-coin piercing strike on pure pitch-black (#000000): one gleaming "
            "antique-bronze and champagne-gold Chinese round square-hole coin spinning rapidly at center, "
            "launching into a blinding golden sonic-ring piercing shockwave with sharp radial speed-streaks."
        ),
        row1_frames=(
            "Frame 1: tiny dim champagne-gold glint pinpoint at exact center on pitch-black; "
            "Frame 2: single crisp gleaming antique-bronze round square-hole Chinese coin flashing brightly at center (smooth unadorned metallic rim, zero characters); "
            "Frame 3: gleaming golden coin spinning rapidly on its axis, throwing tight circular champagne-gold light trails; "
            "Frame 4: spinning gold coin snapping forward with a sharp blinding white-gold sonic compression ring."
        ),
        row2_frames=(
            "Frame 5: piercing champagne-gold coin-beam punching outward with twin concentric metallic sonic shockwave rings; "
            "Frame 6: blazing high-velocity golden coin flash radiating razor-sharp champagne-gold kinetic speed streaks; "
            "Frame 7: massive gleaming bronze-gold piercing impact starburst erupting around the spinning glowing square-hole coin silhouette; "
            "Frame 8: PEAK CLIMAX — dazzling antique-bronze and blinding champagne-gold coin-flick sonic shockwave bursting with crisp metallic rays and sparks."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — incandescent white-gold kinetic flare pulsing cleanly across concentric golden shock rings and flying brass sparks; "
            "Frame 10: piercing sonic rings expanding and breaking into crisp shimmering champagne-gold light arcs and metallic sparks; "
            "Frame 11: dispersing bright antique-gold glint streaks and delicate swirling golden spark dust; "
            "Frame 12: fading scattered champagne-gold metallic sparkles and subtle warm glint wisps."
        ),
        row4_frames=(
            "Frame 13: dim drifting bronze-gold sparks and faint metallic glints on pitch-black; "
            "Frame 14: sparse fading champagne-gold dust pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint warm-gold specks on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia martial-coin VFX on pure pitch-black (#000000): "
            "antique bronze-brass (#BCA587), gleaming champagne-gold highlights (#E7D3B7), blinding white-gold "
            "kinetic core. Keep the round square-hole coin rim clean and unadorned — ZERO Chinese characters."
        ),
    ),
    _make_spec(
        sheet_id="t3_ice-moon-stills-tide",
        title="Moon Stills the Tide (Lunar Ice-Wave Medallion)",
        art_description=(
            "Compact centered Tier-3 lunar frost circular medallion floating in pure pitch-black (#000000): "
            "a radiant frosted silver-cyan full moon cradled inside compact curling turquoise-cyan tidal "
            "waves that flash-freeze into glittering crystalline ice facets sliced by a sleek lunar arc."
        ),
        row1_frames=(
            "Frame 1: tiny dim frost-silver lunar pinpoint spark at exact center on pitch-black; "
            "Frame 2: small glowing pale silver-cyan moon orb forming neatly above a tiny curled turquoise water wisp; "
            "Frame 3: compact luminous silver-white full moon nestled inside a small circular curl of turquoise-cyan Song-Ming waves; "
            "Frame 4: bright cold moonlight rimming the compact circular turquoise wave curl with glittering pale-cyan frost."
        ),
        row2_frames=(
            "Frame 5: sleek silver-white lunar crescent sword-arc sweeping compactly across the circular turquoise wave medallion; "
            "Frame 6: curling turquoise waves flash-freezing into sharp faceted crystalline frost-silver ice petals cradling the full moon; "
            "Frame 7: serene blazing moonlit emblem — compact silver-cyan full moon framed by crisp frozen crystalline tide curls and cold sparkles; "
            "Frame 8: PEAK CLIMAX — breathtaking compact circular radiant silver-cyan full moon cradled by glittering flash-frozen turquoise-cyan tidal crests floating inside wide pitch-black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — crisp frost-silver moonlight flare shimmering across the compact frozen wave medallion and icy crystals; "
            "Frame 10: frozen tidal ice curls fracturing gracefully into glittering turquoise-silver diamond mist and shimmering moon-dust; "
            "Frame 11: full moon halo softening as swirling frost-cyan ice crystals and silver lunar mist drift calmly; "
            "Frame 12: fading translucent turquoise-silver vapor curls and scattered cold pearlescent sparkles."
        ),
        row4_frames=(
            "Frame 13: dim drifting frost-silver sparkles and faint cold turquoise wisps on pitch-black; "
            "Frame 14: sparse fading moon-silver dust pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint pale-cyan specks on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny frost-silver pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia lunar-ice VFX floating in seamless pure pitch-black (#000000): "
            "cold moonlit turquoise-cyan (#65C9D9), luminous frost-silver highlights (#AFE9EB), pure white moonlight. "
            "Keep the entire circular moon-and-wave medallion compact within the central 60% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_last-light-on-the-field",
        title="Last Light on the Field (Dusk-Gold Cloud Pillar Emblem)",
        art_description=(
            "Compact centered Tier-3 sunset-earth light emblem floating in pure pitch-black (#000000): "
            "a compact scroll of glowing twilight-gold Song-Ming clouds parting just above center to drop "
            "a slender descending shaft of golden sunset rays onto a tight warm amber-gold shockwave ring."
        ),
        row1_frames=(
            "Frame 1: tiny dim sunset-amber spark at exact center on pitch-black; "
            "Frame 2: small graceful curl of glowing sunset-amber and dusk-ivory clouds igniting slightly above center; "
            "Frame 3: compact parted twilight-gold clouds shining cleanly as slender shafts of warm golden light descend toward center; "
            "Frame 4: crisp focused golden dusk-beam striking slightly below center and igniting a neat glowing amber ring."
        ),
        row2_frames=(
            "Frame 5: compact descending pillar of sunset-amber light linking the glowing upper cloud-curl to the warm golden base ring; "
            "Frame 6: radiant golden dusk-cloud pillar glowing brightly with fine angled sunbeams and small rising warm embers; "
            "Frame 7: luminous compact twilight-gold sunbeam column pulsing cleanly inside tight concentric dusk-ivory rings; "
            "Frame 8: PEAK CLIMAX — breathtaking compact glowing sunset-amber painted cloud scroll beaming golden rays onto a crisp golden ring inside wide empty pitch-black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — warm dusk-ivory solar flare cresting smoothly across the compact golden light-pillar and swirling twilight clouds; "
            "Frame 10: descending sunset beam softening and parting into luminous warm amber cloud curls and floating golden motes; "
            "Frame 11: serene glowing sunset-gold mist curls and warm dusk-ivory dust motes drifting gently; "
            "Frame 12: fading translucent amber twilight cloud wisps and scattered warm golden sparkles."
        ),
        row4_frames=(
            "Frame 13: dim drifting sunset-amber dust motes and faint warm cloud wisps on pitch-black; "
            "Frame 14: sparse fading dusk-ivory light specks on pitch-black; "
            "Frame 15: a few barely visible faint amber-gold pinpoints on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny warm-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia twilight-earth VFX floating in seamless pure pitch-black (#000000): "
            "warm sunset-amber gold (#D38E30), radiant dusk-ivory highlights (#F2C676). Keep the entire "
            "cloud-and-pillar emblem compact within the central 58% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_metal-golden-coin-rain",
        title="Golden Coin Rain (Swirling Spirit-Coin Medallion Burst)",
        art_description=(
            "Compact centered Tier-3 metal coin burst floating in pure pitch-black (#000000): a tight "
            "cascading cluster of gleaming antique-gold and steel-silver Chinese round square-hole spirit "
            "coins (clean unadorned rims, ZERO characters) converging at center into a compact golden-silver starburst."
        ),
        row1_frames=(
            "Frame 1: tiny dim metallic silver-gold glint at exact center on pitch-black; "
            "Frame 2: three small gleaming antique-gold and silver round square-hole coins flashing tightly near center; "
            "Frame 3: tight diagonal cluster of seven shimmering golden and steel-silver coins converging swiftly onto center; "
            "Frame 4: compact gleaming cluster of spinning antique-gold and silver spirit coins ringing the center with crisp metallic glints."
        ),
        row2_frames=(
            "Frame 5: swirling compact ring of gleaming gold and cool-silver square-hole coins clashing brightly at center; "
            "Frame 6: radiant spinning coin-vortex building a crisp compact metallic silver-gold shockwave halo; "
            "Frame 7: dazzling compact coin-rain starburst radiating gleaming antique-gold coins and sharp silver light glints inside wide black margin; "
            "Frame 8: PEAK CLIMAX — breathtaking compact cluster of gleaming antique-gold and steel-silver spirit coins bursting in a crisp golden-silver starburst well inside cell bounds."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — bright silver-gold metallic sparkle flash pulsing across the compact spinning coin burst; "
            "Frame 10: coin burst softening as tumbling golden-silver spirit coins scatter gracefully and shrink; "
            "Frame 11: dispersing twinkling antique-gold glints and cool steel-silver metallic spark motes; "
            "Frame 12: fading scattered shimmering gold-and-silver sparkle flecks and delicate metallic dust."
        ),
        row4_frames=(
            "Frame 13: dim drifting metallic silver-gold sparkles on pitch-black; "
            "Frame 14: sparse fading pale-silver and gold glint pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint metallic dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny gold-silver pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia metal-artifact VFX floating in seamless pure pitch-black (#000000): "
            "cool silver-steel (#A2B2D3), bright moon-silver highlights (#C8D0E0), paired with gleaming antique-gold "
            "round square-hole spirit coins (ZERO characters). Keep the entire coin burst compact within the central 58% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_millstone-palm",
        title="Millstone Palm (Rotating Stone-Wheel Emblem)",
        art_description=(
            "Compact centered Tier-3 grinding earth palm medallion floating in pure pitch-black (#000000): "
            "a crisp circular glowing carved stone millstone wheel with radial grinding grooves (zero text) "
            "rotating tightly around a radiant ochre-gold palm imprint at exact center, throwing compact friction sparks."
        ),
        row1_frames=(
            "Frame 1: tiny dim warm stone-ochre spark at exact center on pitch-black; "
            "Frame 2: small glowing circular stone-ochre wheel rim igniting flat around a sunlit-sand core; "
            "Frame 3: compact flat circular glowing carved stone millstone wheel with crisp radial grinding grooves rotating smoothly; "
            "Frame 4: rotating compact ochre-sand millstone medallion brightening as a glowing open palm imprint ignites at its exact center."
        ),
        row2_frames=(
            "Frame 5: compact grinding stone millstone wheel spinning smoothly around the glowing ochre palm seal with fine tangential sparks; "
            "Frame 6: intense rotary earthen glow pulsing along the carved sunlit-sand stone grooves inside a tight circular halo; "
            "Frame 7: radiant compact millstone-palm medallion spinning brightly with crisp amber-white friction sparks inside wide black margin; "
            "Frame 8: PEAK CLIMAX — sculpted glowing stone-ochre and sunlit-sand rotating millstone wheel & radiant central palm imprint spinning brightly well inside cell bounds."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — sunlit-sand flash fracturing cleanly across the compact spinning stone millstone grooves with bright sparks; "
            "Frame 10: grinding millstone ring cracking neatly into compact glowing ochre stone wedges and swirling sand-gold dust; "
            "Frame 11: dispersing warm earthen stone flecks and swirling sunlit-ochre dust spirals fading smoothly; "
            "Frame 12: fading translucent stone-ochre dust curls and sparse cooling friction sparks."
        ),
        row4_frames=(
            "Frame 13: dim warm sand-ochre dust wisps and tiny mineral specks on pitch-black; "
            "Frame 14: sparse fading sunlit-sand grit pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint ochre dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny ochre pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia earth-palm VFX floating in seamless pure pitch-black (#000000): "
            "earthen stone-ochre (#B9773B), warm sunlit-stone sand highlights (#E3BA8D), bright amber-white sparks. "
            "Keep the entire circular millstone medallion compact within the central 58% of every cell (ZERO text)."
        ),
    ),
    _make_spec(
        sheet_id="t3_nine-shao-eighth-movement",
        title="Nine Shao Eighth Movement: The Phoenix Is Near",
        art_description=(
            "Bespoke Tier-3 Nine Shao musical fire-soul movement on pure pitch-black (#000000): "
            "luminous harmonic flame-tangerine and sunlit-gold acoustic wave-rings pulsing outward as "
            "two radiant silhouetted blazing phoenix wing-crests sweep closer around a glowing resonant "
            "core, heralding the imminent phoenix in shimmering gold-fire feathers."
        ),
        row1_frames=(
            "Frame 1: tiny dim sunlit-gold musical spark at exact center on pitch-black; "
            "Frame 2: single clean glowing flame-tangerine acoustic soundwave ring expanding softly around center; "
            "Frame 3: twin concentric sunlit-gold harmonic ripples pulsing outward as curved fiery wing-tip wisps appear at left and right; "
            "Frame 4: luminous approaching phoenix wing-crest silhouettes sweeping gracefully closer around glowing orange-gold acoustic rings."
        ),
        row2_frames=(
            "Frame 5: twin blazing flame-tangerine phoenix wing-arcs curving inward in majestic cadence over expanding golden harmonic soundwaves; "
            "Frame 6: radiant sunlit-gold acoustic mandala resonating intensely as luminous feathered fire-wings embrace the glowing core; "
            "Frame 7: triumphant resonant fire-song crescendo radiating concentric golden sound-rings and swirling flame-tangerine phoenix feathers; "
            "Frame 8: PEAK CLIMAX — glorious twin approaching flame-tangerine and sunlit-gold phoenix wing-crests framing a blazing harmonic soundwave halo."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — incandescent golden-white musical pulse shimmering outward across the fiery wing-crests and abundant glowing feathers; "
            "Frame 10: resonant soundwave rings softening as the approaching fiery wing-plumes dissolve into sweeping golden-orange ribbons; "
            "Frame 11: graceful shower of glowing sunlit-gold feathers and fading flame-tangerine harmonic arcs dispersing; "
            "Frame 12: fading translucent warm amber-gold musical wisps and delicate glowing ember dust."
        ),
        row4_frames=(
            "Frame 13: dim drifting sunlit-gold feathers and faint tangerine wisps on pitch-black; "
            "Frame 14: sparse fading warm golden musical motes on pitch-black; "
            "Frame 15: a few barely visible faint amber-gold pinpoints on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny sunlit-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia court-music fire VFX on pure pitch-black (#000000): "
            "glowing flame-tangerine (#E48034), warm sunlit-gold highlights (#F7B768), incandescent "
            "ivory-gold harmonic resonance, poetic musical plumage brushwork."
        ),
    ),
    _make_spec(
        sheet_id="t3_nine-shao-fifth-movement",
        title="Nine Shao Fifth Movement: The Hundred Beasts Dance",
        art_description=(
            "Compact centered Tier-3 Nine Shao spirit-beast dance medallion floating in pure pitch-black (#000000): "
            "a tight circular wreath of stylized luminous amber-vermilion and honey-gold spirit-beast flame "
            "ribbons (antlered stag & leaping tiger brushstrokes) swirling cleanly around a resonant golden sound-ring."
        ),
        row1_frames=(
            "Frame 1: tiny dim honey-gold spark at exact center on pitch-black; "
            "Frame 2: small pulsing circular amber-vermilion acoustic ripple igniting cleanly at exact center; "
            "Frame 3: three compact curving flame-gold energy ribbons leaping gracefully around the central sound-ring; "
            "Frame 4: compact calligraphic fire-gold spirit-beast wreath (antlered stag & tiger flame strokes) circling tightly."
        ),
        row2_frames=(
            "Frame 5: compact circular procession of luminous amber-vermilion spirit-beast flame ribbons bounding around concentric golden ripples; "
            "Frame 6: tight swirling wreath of leaping honey-gold mythical beast brushstrokes accelerating with radiant flame tails; "
            "Frame 7: vibrant compact fire-dance medallion pulsing with glowing acoustic rings and sweeping beast-spirit flame plumes; "
            "Frame 8: PEAK CLIMAX — magnificent compact circular wreath of amber-vermilion and honey-gold spirit-beast flame ribbons swirling around a glowing musical halo inside wide pitch-black margin."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — warm incandescent honey-gold harmonic flare illuminating the compact leaping flame-beast wreath with bright sparks; "
            "Frame 10: swirling beast-spirit flame ribbons loosening into graceful curving orange-gold calligraphic wisps; "
            "Frame 11: dissolving glowing amber-gold flame trails and lively dancing ember sparks dispersing gently; "
            "Frame 12: fading translucent golden-amber musical wave wisps and sparse warm embers."
        ),
        row4_frames=(
            "Frame 13: dim drifting amber-gold embers and faint flame-curl wisps on pitch-black; "
            "Frame 14: sparse fading honey-gold spark specks on pitch-black; "
            "Frame 15: a few barely visible faint amber dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny honey-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia ritual-dance fire VFX floating in seamless pure pitch-black (#000000): "
            "fiery amber-vermilion (#E48B34), luminous honey-gold highlights (#F7BC68). Keep the entire circular "
            "wreath compact within the central 58% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_nine-shao-first-movement",
        title="Nine Shao First Movement: The Pipes Wake",
        art_description=(
            "Bespoke Tier-3 Nine Shao opening panpipe phrase on pure pitch-black (#000000): graceful "
            "vertical golden bamboo-panpipe light-chimes awakening cleanly at center, breathing warm "
            "swirling sunlit ivory-gold and flame-amber soundwave ripples outward in expanding harmonic arcs."
        ),
        row1_frames=(
            "Frame 1: tiny dim warm ivory-gold spark at exact center on pitch-black; "
            "Frame 2: five slender graduated vertical glowing ivory-gold bamboo-panpipe light bars awakening cleanly at center; "
            "Frame 3: glowing golden panpipe chimes resonating brightly, breathing delicate curving warm amber sound-ribbons upward and outward; "
            "Frame 4: graceful concentric warm flame-amber and sunlit ivory-gold acoustic ripples blooming smoothly from the glowing vertical chimes."
        ),
        row2_frames=(
            "Frame 5: luminous awakening pipe-song radiating silky swirling amber-gold wind ribbons and bright concentric musical rings; "
            "Frame 6: radiant golden panpipe light-columns pulsing warmly inside a serene blooming mandala of amber-ivory soundwaves; "
            "Frame 7: resonant rising harmonic flame-wind arcs unfurling gracefully outward with sparkling ivory-gold musical motes; "
            "Frame 8: PEAK CLIMAX — luminous glowing golden bamboo-panpipe light-chimes radiating a gorgeous symmetrical bloom of flame-amber and ivory-gold soundwave ripples."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — warm radiant ivory-gold acoustic pulse expanding cleanly across the shimmering harmonic flame-wind ribbons; "
            "Frame 10: vertical light-chimes softening into rising curled golden-amber musical vapor ribbons and sparkling motes; "
            "Frame 11: graceful dispersing flame-amber soundwave arcs and floating warm sunlit-ivory dust motes; "
            "Frame 12: fading translucent warm amber-gold musical wisps and fine ivory-gold sparkles."
        ),
        row4_frames=(
            "Frame 13: dim drifting ivory-gold musical motes and faint amber wisps on pitch-black; "
            "Frame 14: sparse fading sunlit-gold dust pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint warm-ivory specks on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny ivory-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia court-music fire VFX on pure pitch-black (#000000): "
            "warm flame-amber (#E48834), bright sunlit ivory-gold highlights (#F7CC83), refined vertical "
            "chime light and silky acoustic-wave brushwork."
        ),
    ),
    _make_spec(
        sheet_id="t3_nine-shao-next-movement",
        title="Nine Shao: The Next Movement (Intertwining Cadence)",
        art_description=(
            "Bespoke Tier-3 Nine Shao continuing cadence on pure pitch-black (#000000): an intertwining "
            "figure-eight ribbon of luminous plucked vermilion-amber and peach-gold harmonic string-waves "
            "and concentric acoustic flame-rings building rhythmically before dissolving into warm musical motes."
        ),
        row1_frames=(
            "Frame 1: tiny dim peach-gold musical spark at exact center on pitch-black; "
            "Frame 2: single slender luminous peach-gold acoustic string arc curving gracefully into an S-wave at center; "
            "Frame 3: second symmetrical vermilion-amber harmonic ribbon weaving across the first into a glowing figure-eight lemniscate; "
            "Frame 4: luminous intertwining peach-gold and vermilion-amber soundwave ribbons pulsing rhythmically inside an expanding circular resonance ring."
        ),
        row2_frames=(
            "Frame 5: vibrant double-looped harmonic flame ribbons weaving faster with bright acoustic node flashes at center; "
            "Frame 6: cascading concentric vermilion-amber and peach-gold musical shock-rings blooming outward from the intertwining cadence; "
            "Frame 7: lush resonant harmonic ribbon-dance flaring brightly with silky fiery string-waves and abundant golden sparks; "
            "Frame 8: PEAK CLIMAX — radiant intertwining figure-eight vermilion-amber and peach-gold harmonic string-waves pulsing inside concentric blazing acoustic rings."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — glowing peach-white musical resonance flash rippling outward across the woven amber flame ribbons and sparks; "
            "Frame 10: interwoven harmonic ribbons gracefully unlooping into sweeping concentric peach-gold soundwave arcs; "
            "Frame 11: dispersing warm vermilion-amber wave wisps and drifting luminous peach-gold musical motes; "
            "Frame 12: fading delicate amber-peach acoustic threads and fine shimmering golden dust."
        ),
        row4_frames=(
            "Frame 13: dim drifting peach-gold musical motes and faint amber wisps on pitch-black; "
            "Frame 14: sparse fading warm amber dust pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint peach-gold specks on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny peach-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia musical-flame VFX on pure pitch-black (#000000): "
            "vermilion-amber (#E48334), warm peach-gold highlights (#F7BB7A), luminous silky acoustic "
            "ribbon and concentric wave brushwork."
        ),
    ),
    _make_spec(
        sheet_id="t3_nine-shao-ninth-movement",
        title="Nine Shao Ninth Movement: The Phoenix Comes",
        art_description=(
            "Compact centered legendary Tier-3 Nine Shao finale floating in pure pitch-black (#000000): "
            "a majestic imperial vermilion-flame and incandescent imperial-gold celestial phoenix spreading "
            "blazing wings cleanly inside a compact golden acoustic halo ring with generous black margin."
        ),
        row1_frames=(
            "Frame 1: tiny dim imperial-gold pinpoint spark at exact center on pitch-black; "
            "Frame 2: small radiant vermilion-gold circular music halo igniting cleanly at exact center; "
            "Frame 3: compact graceful glowing golden-vermilion phoenix silhouette rising inside the glowing circular acoustic ring; "
            "Frame 4: sacred imperial phoenix unfolding symmetrical blazing vermilion-and-gold wings cleanly inside the central halo."
        ),
        row2_frames=(
            "Frame 5: majestic compact blazing phoenix spreading graceful curved flame wings and trailing golden tail-plumes inside center; "
            "Frame 6: glorious imperial vermilion-flame phoenix glowing brightly framed by a compact golden Nine-Shao soundwave halo; "
            "Frame 7: radiant celestial phoenix with outspread blazing plumage shining inside wide empty pitch-black margin; "
            "Frame 8: PEAK CLIMAX — legendary majestic compact imperial vermilion-flame and imperial-gold phoenix spreading blazing wings over a crisp golden acoustic halo well inside cell bounds."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — sacred white-gold nova shimmer pulsing across the compact blazing phoenix silhouette and glowing feathers; "
            "Frame 10: sacred phoenix dissolving smoothly into curving ribbons of imperial-vermilion fire and floating golden feathers; "
            "Frame 11: graceful shower of glowing phoenix feathers, fading golden musical rings, and warm embers; "
            "Frame 12: dispersing sacred glowing golden-vermilion feathers and delicate shimmering fire-music wisps."
        ),
        row4_frames=(
            "Frame 13: dim drifting imperial-gold feathers and faint vermilion ember wisps on pitch-black; "
            "Frame 14: sparse fading warm golden sparks on pitch-black; "
            "Frame 15: a few barely visible faint imperial-amber dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny imperial-gold pinpoints."
        ),
        palette_and_style=(
            "Masterpiece Song-Ming painterly xianxia imperial-phoenix VFX floating in seamless pure pitch-black (#000000): "
            "imperial vermilion-flame (#E47E34), incandescent imperial-gold highlights (#F7B377), white-gold core. "
            "Keep the entire phoenix and circular halo compact within the central 58% of every cell."
        ),
    ),
    _make_spec(
        sheet_id="t3_no-one-is-seen",
        title="No One Is Seen (Jade Bamboo-Mist Vanishing Veil)",
        art_description=(
            "Bespoke Tier-3 wood stealth self-buff on pure pitch-black (#000000): a graceful swirling "
            "cloak of translucent emerald-jade mist ribbons and fluttering celadon-silver bamboo leaves "
            "spiraling smoothly inward around a hollow vanishing stillness, then scattering softly into "
            "drifting glowing bamboo leaves and jade mist wisps."
        ),
        row1_frames=(
            "Frame 1: tiny dim pale celadon-silver leaf glint at exact center on pitch-black; "
            "Frame 2: two slender translucent emerald-jade mist ribbons and three crisp celadon bamboo leaves spiraling gently upward; "
            "Frame 3: graceful circular veil of emerald-jade mist ribbons and fluttering celadon bamboo leaves swirling around a calm dark center; "
            "Frame 4: luminous emerald-jade silk-mist vortex thickening smoothly into a serene protective forest-veil ring."
        ),
        row2_frames=(
            "Frame 5: swirling emerald-jade and celadon-silver mist veil rising smoothly with dozens of crisp glowing painted bamboo leaves; "
            "Frame 6: ethereal luminous jade-mist cloak swirling tightly around the hollow vanishing silhouette with shimmering celadon sparkles; "
            "Frame 7: radiant serene bamboo-mist veil blooming cleanly with graceful emerald wind ribbons and bright celadon-silver leaf trails; "
            "Frame 8: PEAK CLIMAX — breathtaking serene emerald-jade mist vortex and swirling luminous celadon-silver bamboo leaves framing a tranquil vanishing void."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — soft pearlescent celadon-white stillness flash rippling across the swirling emerald bamboo-leaf veil; "
            "Frame 10: jade mist veil gently uncoiling and scattering outward into abundant floating glowing celadon bamboo leaves; "
            "Frame 11: serene drifting emerald-jade mist wisps and delicate glowing bamboo leaves floating peacefully outward; "
            "Frame 12: fading translucent pale-celadon leaf silhouettes and soft emerald vapor curls."
        ),
        row4_frames=(
            "Frame 13: dim drifting celadon-silver leaf flecks and faint emerald mist wisps on pitch-black; "
            "Frame 14: sparse fading pale-jade sparkle pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint celadon dust dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny celadon pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia bamboo-mist VFX on pure pitch-black (#000000): "
            "emerald-jade mist (#40BE9A), pale celadon-silver highlights (#9EE3CB), refined classical "
            "Chinese bamboo-leaf and translucent silk-mist brushwork."
        ),
    ),
    _make_spec(
        sheet_id="t3_north-star-writ",
        title="North Star Writ (Pole-Star Constellation Seal)",
        art_description=(
            "Bespoke Tier-3 celestial metal seal on pure pitch-black (#000000): a crisp glowing "
            "starlight-silver seven-star Big Dipper constellation linked by fine celestial steel-blue "
            "star-lines descending inside a sharp circular metallic writ ring (pure abstract geometric "
            "border ONLY, ZERO text/characters), flaring brightly before dissolving into star-sparks."
        ),
        row1_frames=(
            "Frame 1: tiny dim starlight-silver North Star pinpoint at exact center on pitch-black; "
            "Frame 2: seven crisp twinkling starlight-silver dots of the Big Dipper constellation igniting cleanly in formation; "
            "Frame 3: fine luminous celestial steel-blue constellation lines snapping sharply between all seven bright silver stars; "
            "Frame 4: crisp flat circular metallic silver-blue celestial writ ring (pure abstract geometric border, zero text) locking cleanly around the seven-star Big Dipper."
        ),
        row2_frames=(
            "Frame 5: glowing North Star constellation seal pulsing sharply with crisp radial steel-blue starlight rays; "
            "Frame 6: blazing metallic silver-blue celestial writ ring tightening cleanly with sharp four-point star glares on all seven stars; "
            "Frame 7: intense Pole-Star judgment flash radiating from the Big Dipper formation inside the luminous circular metallic seal ring; "
            "Frame 8: PEAK CLIMAX — breathtaking crisp starlight-silver seven-star Big Dipper constellation blazing inside a radiant celestial steel-blue geometric writ ring."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding starlight-white flash pulsing across the seven linked stars and sharp metallic circular writ border; "
            "Frame 10: circular celestial writ ring fracturing cleanly into gleaming steel-silver arcs as the seven stars shed bright starlight sparks; "
            "Frame 11: dissolving glowing steel-blue constellation lines and dispersing silver four-point starlight motes; "
            "Frame 12: fading scattered starlight-silver sparkles and delicate cool steel-blue astral wisps."
        ),
        row4_frames=(
            "Frame 13: dim twinkling starlight-silver specks and faint steel-blue wisps on pitch-black; "
            "Frame 14: sparse fading silver starlight pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint cool-silver dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny starlight pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia astral-metal VFX on pure pitch-black (#000000): "
            "celestial steel-blue (#79859A), bright starlight-silver highlights (#C4CBD7), crisp pure-white "
            "star cores. Abstract geometric border ONLY — STRICTLY ZERO Chinese characters, ZERO text, ZERO numbers."
        ),
    ),
    _make_spec(
        sheet_id="t3_penumbra-mirror-ward",
        title="Penumbra Mirror Ward (Octagonal Eclipse-Lotus Halo)",
        art_description=(
            "Bespoke Tier-3 penumbra-eclipse ward stance on pure pitch-black (#000000): a luminous flat "
            "octagonal eclipse-mirror lotus halo blooming cleanly outward with alternating deep "
            "penumbra-violet shadow petals and radiant amethyst-silver light facets rimmed in pale gold, "
            "forming a pristine protective geometric mirror ward ring before fading into lavender-gold motes."
        ),
        row1_frames=(
            "Frame 1: tiny dim amethyst-silver pinpoint spark at exact center on pitch-black; "
            "Frame 2: small crisp glowing octagonal amethyst-silver mirror frame igniting flat at exact center; "
            "Frame 3: alternating glowing penumbra-violet and luminous silver-lavender mirror-lotus petals unfolding symmetrically from the eight sides; "
            "Frame 4: expanding pristine octagonal eclipse-mirror lotus halo rimmed with delicate pale-gold geometric light lines."
        ),
        row2_frames=(
            "Frame 5: full protective octagonal penumbra-mirror ward glowing serenely with crisp reflective amethyst-silver facets and rotating outer shadow-light ring; "
            "Frame 6: radiant dual-toned eclipse-mirror lotus petals opening wide with shimmering violet-silver mirror glints and pale-gold ward filigree; "
            "Frame 7: luminous protective octagonal mirror-lotus halo resonating brightly with crisp geometric refraction rays and tranquil eclipse sheen; "
            "Frame 8: PEAK CLIMAX — breathtaking pristine flat octagonal penumbra-violet and amethyst-silver eclipse-mirror lotus ward halo blooming cleanly with pale-gold edges."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — serene pearlescent lavender-gold protective flare pulsing evenly across all eight luminous mirror-lotus facets; "
            "Frame 10: octagonal mirror-lotus halo gently rotating and turning translucent, releasing shimmering amethyst-silver and pale-gold motes; "
            "Frame 11: dissolving geometric penumbra-violet lotus petals and delicate glowing silver-lavender mirror wisps dispersing softly; "
            "Frame 12: fading translucent amethyst-lavender mist threads and sparse shimmering pale-gold ward motes."
        ),
        row4_frames=(
            "Frame 13: dim drifting lavender-silver motes and faint penumbra-violet wisps on pitch-black; "
            "Frame 14: sparse fading amethyst-gold dust pinpoints on pitch-black; "
            "Frame 15: a few barely visible faint violet-silver dots on pitch-black; "
            "Frame 16: near-total pure solid pitch-black (#000000) with two barely visible tiny lavender-gold pinpoints."
        ),
        palette_and_style=(
            "Song-Ming painterly xianxia protective eclipse-mirror VFX on pure pitch-black (#000000): "
            "deep penumbra-violet (#6A2294), luminous amethyst-silver highlights (#BF7BD7), delicate "
            "pale-gold lotus-rim filigree, pristine flat orthographic symmetrical brushwork."
        ),
    ),
)

ALL_SPECS: tuple[FlipbookSpec, ...] = TIER2_IMPACT_SPECS + TIER3_BESPOKE_SPECS


def _rgb_to_luma(arr: np.ndarray) -> np.ndarray:
    """Compute Rec.601 luminance from float32 RGB array (H, W, 3)."""
    return 0.299 * arr[..., 0] + 0.587 * arr[..., 1] + 0.114 * arr[..., 2]


def _build_border_ring_mask(cell_size: int = CELL_SIZE, ring_px: int = QC_BORDER_RING_PX) -> np.ndarray:
    """Boolean mask for the outer `ring_px` border ring of a cell."""
    coords = np.arange(cell_size)
    yy, xx = np.meshgrid(coords, coords, indexing="ij")
    return (yy < ring_px) | (yy >= cell_size - ring_px) | (xx < ring_px) | (xx >= cell_size - ring_px)


_BORDER_RING_MASK = _build_border_ring_mask(CELL_SIZE, QC_BORDER_RING_PX)


def evaluate_flipbook_qc(
    raw_rgb_1024: np.ndarray | None,
    proc_rgb_1024: np.ndarray,
) -> dict[str, Any]:
    """Evaluate the 5 strict automated flipbook QC checks.

    Args:
        raw_rgb_1024: Resized 1024x1024 RGB float32 array BEFORE hard border zeroing/edge feather,
                      or None when re-checking an existing post-processed file on disk.
        proc_rgb_1024: Post-processed 1024x1024 RGB float32 array.

    Returns:
        Dictionary containing `passed` (bool), `reasons` (list[str]), and numeric metrics.
    """
    reasons: list[str] = []
    proc_luma = _rgb_to_luma(proc_rgb_1024)

    # Slice 16 processed frames (row-major: 0..15)
    proc_frames = [
        proc_luma[r * CELL_SIZE : (r + 1) * CELL_SIZE, c * CELL_SIZE : (c + 1) * CELL_SIZE]
        for r in range(GRID_ROWS)
        for c in range(GRID_COLS)
    ]
    frame_means = [float(f.mean()) for f in proc_frames]
    f1_mean = frame_means[0]
    f16_mean = frame_means[15]
    f16_p99 = float(np.percentile(proc_frames[15], 99))
    climax_max = max(frame_means[4:12])  # frames 5..12 (1-indexed)

    # Check 1: No visible grid lines on raw 1024x1024 seams (rows/cols 255..257, 511..513, 767..769)
    seam_max_luma: float | None = None
    border_max_mean: float | None = None
    border_overall_mean: float | None = None

    if raw_rgb_1024 is not None:
        raw_luma = _rgb_to_luma(raw_rgb_1024)
        seam_bands = [
            raw_luma[255:258, :],
            raw_luma[511:514, :],
            raw_luma[767:770, :],
            raw_luma[:, 255:258],
            raw_luma[:, 511:514],
            raw_luma[:, 767:770],
        ]
        seam_max_luma = float(max(float(band.mean()) for band in seam_bands))
        if seam_max_luma > QC_SEAM_MAX_LUMA:
            reasons.append(f"grid_seam_luma={seam_max_luma:.1f}>{QC_SEAM_MAX_LUMA}")

        # Check 5: Generous cell margin (outer 6px border ring of each cell before hard zeroing)
        cell_border_means: list[float] = []
        for r in range(GRID_ROWS):
            y0 = r * CELL_SIZE
            for c in range(GRID_COLS):
                x0 = c * CELL_SIZE
                cell_luma = raw_luma[y0 : y0 + CELL_SIZE, x0 : x0 + CELL_SIZE]
                cell_border_means.append(float(cell_luma[_BORDER_RING_MASK].mean()))
        border_max_mean = float(max(cell_border_means))
        border_overall_mean = float(np.mean(cell_border_means))
        if border_max_mean >= QC_BORDER_MAX_MEAN:
            reasons.append(f"border_ring_max={border_max_mean:.1f}>={QC_BORDER_MAX_MEAN}")

    # Check 2: Pure dark fade-out on frame 16
    if f16_mean >= QC_F16_MAX_MEAN:
        reasons.append(f"f16_mean={f16_mean:.2f}>={QC_F16_MAX_MEAN}")
    if f16_p99 >= QC_F16_MAX_P99:
        reasons.append(f"f16_p99={f16_p99:.1f}>={QC_F16_MAX_P99}")

    # Check 3: True climax curve (frames 5..12 peak >= 1.8x f1 and >= 2.0x f16 and non-blank)
    if climax_max < QC_CLIMAX_MIN_ABS:
        reasons.append(f"climax_too_dark={climax_max:.2f}<{QC_CLIMAX_MIN_ABS}")
    if climax_max < QC_CLIMAX_MIN_VS_F1 * f1_mean:
        reasons.append(
            f"climax_vs_f1={climax_max:.2f}<{QC_CLIMAX_MIN_VS_F1}*{f1_mean:.2f}"
        )
    if climax_max < QC_CLIMAX_MIN_VS_F16 * f16_mean:
        reasons.append(
            f"climax_vs_f16={climax_max:.2f}<{QC_CLIMAX_MIN_VS_F16}*{f16_mean:.2f}"
        )

    # Check 4: Real animation motion (mean consecutive inter-frame diff across frames 1..15 >= 2.5)
    diffs = [
        float(np.mean(np.abs(proc_frames[i + 1] - proc_frames[i])))
        for i in range(15)
    ]
    mean_diff = float(np.mean(diffs))
    if mean_diff < QC_MOTION_MIN_DIFF:
        reasons.append(f"motion_diff={mean_diff:.2f}<{QC_MOTION_MIN_DIFF}")

    return {
        "passed": len(reasons) == 0,
        "reasons": reasons,
        "seam_max_luma": round(seam_max_luma, 2) if seam_max_luma is not None else None,
        "border_max_mean": round(border_max_mean, 2) if border_max_mean is not None else None,
        "border_overall_mean": (
            round(border_overall_mean, 2) if border_overall_mean is not None else None
        ),
        "f1_mean": round(f1_mean, 2),
        "climax_max": round(climax_max, 2),
        "f16_mean": round(f16_mean, 2),
        "f16_p99": round(f16_p99, 2),
        "mean_diff": round(mean_diff, 2),
    }


def _build_retry_correction(qc: dict[str, Any]) -> str:
    """Build positive-framed prompt reinforcement from QC failure reasons."""
    notes: list[str] = []
    joined = " ".join(qc.get("reasons", []))
    if "grid_seam" in joined:
        notes.append(
            "COMPOSITION NOTE: Paint all 16 isolated VFX motifs floating freely in ONE continuous "
            "uninterrupted pure solid pitch-black (#000000) night void, separated ONLY by wide empty "
            "pure pitch-black space (leave the space between every pose 100% pure solid black)."
        )
    if "border_ring" in joined:
        notes.append(
            "SCALE NOTE: Paint every single pose as a compact, miniature centered emblem occupying ONLY "
            "the inner 55% of its slot, surrounded on all four sides by wide empty pure pitch-black (#000000) void."
        )
    if "f16_" in joined:
        notes.append(
            "END-FRAME NOTE: Frame 16 (bottom-right) MUST be 99.5% pure solid pitch-black (#000000) "
            "with at most 1-2 tiny faint dying pinpoint sparks."
        )
    if "climax_" in joined:
        notes.append(
            "CURVE NOTE: Make Frame 1 a TINY dim pinpoint spark, make Frames 7-10 a BRIGHT luminous "
            "high-contrast climax burst, and make Frame 16 almost completely pitch-black."
        )
    if "motion_diff" in joined:
        notes.append(
            "MOTION NOTE: Every single frame from 1 to 16 MUST visibly evolve and animate smoothly."
        )
    return " ".join(notes)


_PACE_LOCK = threading.Lock()
_NEXT_ALLOWED_TS = 0.0


def _pace_api_call(min_interval_sec: float) -> None:
    """Space out API requests globally across worker threads to avoid spend-rate 429 spikes."""
    global _NEXT_ALLOWED_TS
    if min_interval_sec <= 0.0:
        return
    while True:
        with _PACE_LOCK:
            now = time.monotonic()
            if now >= _NEXT_ALLOWED_TS:
                _NEXT_ALLOWED_TS = now + min_interval_sec
                return
            wait = _NEXT_ALLOWED_TS - now
        time.sleep(min(wait, 2.0))


def _push_back_pace(cooldown_sec: float) -> None:
    """Push back the global pacing window when a 429 rate-limit response is received."""
    global _NEXT_ALLOWED_TS
    with _PACE_LOCK:
        target = time.monotonic() + cooldown_sec
        if target > _NEXT_ALLOWED_TS:
            _NEXT_ALLOWED_TS = target


def generate_raw_with_backoff(
    spec: FlipbookSpec,
    api_key: str,
    primary_model: str,
    fallback_model: str,
    max_transport_retries: int = 7,
    min_interval_sec: float = 5.0,
) -> tuple[bytes, str]:
    """Generate one raw flipbook image with patient exponential backoff on 429/503/5xx."""
    from google import genai  # type: ignore[import-not-found]
    from google.genai import errors as genai_errors  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    prompt = build_flipbook_prompt(spec)

    models_to_try = [primary_model]
    if fallback_model and fallback_model != primary_model:
        models_to_try.append(fallback_model)

    last_err = ""
    for model_name in models_to_try:
        hit_rate_limit_only = False
        for attempt in range(max_transport_retries):
            _pace_api_call(min_interval_sec)
            try:
                raw_bytes = _call_model_once(client, model_name, prompt)
                return raw_bytes, model_name
            except genai_errors.APIError as exc:
                status_code = getattr(exc, "code", None)
                last_err = f"{model_name} HTTP {status_code}: {str(exc)[:260]}"
                if status_code == 429:
                    hit_rate_limit_only = True
                    if attempt < max_transport_retries - 1:
                        delay = min(140.0, (12.0 * (1.7**attempt)) + random.uniform(1.0, 5.0))
                        _push_back_pace(min(30.0, delay * 0.5))
                        print(
                            f"[{spec.sheet_id}] {model_name} HTTP 429 "
                            f"(attempt {attempt + 1}/{max_transport_retries}); sleeping {delay:.1f}s...",
                            flush=True,
                        )
                        time.sleep(delay)
                        continue
                    # Do NOT fall back to secondary model on account-wide spend 429
                    break
                if status_code in (500, 502, 503, 504) and attempt < max_transport_retries - 1:
                    delay = min(64.0, (5.0 * (2**attempt)) + random.uniform(0.5, 2.5))
                    print(
                        f"[{spec.sheet_id}] {model_name} HTTP {status_code} "
                        f"(attempt {attempt + 1}/{max_transport_retries}); sleeping {delay:.1f}s...",
                        flush=True,
                    )
                    time.sleep(delay)
                    continue
                print(
                    f"[{spec.sheet_id}] API error on {model_name} (code={status_code}); "
                    f"{'trying fallback ' + fallback_model if model_name != fallback_model else 'exhausted'}",
                    flush=True,
                )
                break
            except Exception as exc:
                last_err = f"{model_name}: {str(exc)[:260]}"
                if attempt < max_transport_retries - 1:
                    delay = min(32.0, (3.0 * (2**attempt)) + random.uniform(0.5, 1.5))
                    print(
                        f"[{spec.sheet_id}] Transient error ({str(exc)[:100]}); sleeping {delay:.1f}s...",
                        flush=True,
                    )
                    time.sleep(delay)
                    continue
                break
        if hit_rate_limit_only:
            break

    raise RuntimeError(f"Flipbook generation failed for {spec.sheet_id}: {last_err}")


def check_existing_on_disk(out_path: Path) -> dict[str, Any] | None:
    """If an existing 1024x1024 WebP passes processed QC, return its QC report; else None."""
    if not out_path.is_file():
        return None
    try:
        img = Image.open(out_path).convert("RGB")
        if img.size != (SHEET_SIZE, SHEET_SIZE):
            return None
        arr = np.asarray(img, dtype=np.float32)
        qc = evaluate_flipbook_qc(raw_rgb_1024=None, proc_rgb_1024=arr)
        if qc["passed"]:
            return qc
    except Exception:
        return None
    return None


def generate_one_with_qc(
    spec: FlipbookSpec,
    api_key: str,
    primary_model: str,
    fallback_model: str,
    force: bool = False,
    max_qc_retries: int = 2,
    min_interval_sec: float = 5.0,
) -> dict[str, Any]:
    """Idempotently generate, strictly QC-gate, retry up to `max_qc_retries`, and save one flipbook."""
    out_path = OUT_DIR / f"{spec.sheet_id}.webp"
    if not force:
        existing_qc = check_existing_on_disk(out_path)
        if existing_qc is not None:
            size_kb = round(out_path.stat().st_size / 1024.0, 2)
            return {
                "sheet_id": spec.sheet_id,
                "status": "skipped_qc_ok",
                "passed_qc": True,
                "retries": 0,
                "model_used": "existing",
                "elapsed_sec": 0.0,
                "size_kb": size_kb,
                "output": str(out_path),
                "qc": existing_qc,
            }

    t0 = time.perf_counter()
    current_spec = spec
    last_qc: dict[str, Any] = {}
    last_model = primary_model

    for attempt_idx in range(max_qc_retries + 1):
        raw_bytes, model_used = generate_raw_with_backoff(
            spec=current_spec,
            api_key=api_key,
            primary_model=primary_model,
            fallback_model=fallback_model,
            min_interval_sec=min_interval_sec,
        )
        last_model = model_used

        raw_img = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
        raw_resized = raw_img.resize((SHEET_SIZE, SHEET_SIZE), Image.Resampling.LANCZOS)
        raw_arr = np.asarray(raw_resized, dtype=np.float32)

        final_img, proc_metrics = postprocess_flipbook(raw_bytes)
        proc_arr = np.asarray(final_img, dtype=np.float32)

        qc = evaluate_flipbook_qc(raw_rgb_1024=raw_arr, proc_rgb_1024=proc_arr)
        last_qc = qc

        if qc["passed"]:
            OUT_DIR.mkdir(parents=True, exist_ok=True)
            final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)
            elapsed = round(time.perf_counter() - t0, 1)
            size_kb = round(out_path.stat().st_size / 1024.0, 2)
            return {
                "sheet_id": spec.sheet_id,
                "status": "generated_ok",
                "passed_qc": True,
                "retries": attempt_idx,
                "model_used": model_used,
                "elapsed_sec": elapsed,
                "size_kb": size_kb,
                "output": str(out_path),
                "qc": qc,
                "raw_size": proc_metrics["raw_size"],
            }

        print(
            f"[QC-FAIL] {spec.sheet_id} attempt {attempt_idx + 1}/{max_qc_retries + 1}: "
            f"{', '.join(qc['reasons'])}",
            flush=True,
        )
        if attempt_idx < max_qc_retries:
            correction = _build_retry_correction(qc)
            current_spec = replace(
                spec,
                extra_rules=f"{spec.extra_rules} {correction}".strip(),
            )
            time.sleep(2.0)

    elapsed = round(time.perf_counter() - t0, 1)
    return {
        "sheet_id": spec.sheet_id,
        "status": "qc_failed",
        "passed_qc": False,
        "retries": max_qc_retries,
        "model_used": last_model,
        "elapsed_sec": elapsed,
        "size_kb": 0.0,
        "output": str(out_path),
        "qc": last_qc,
    }


def verify_metadata_sources() -> None:
    """Confirm all 29 Tier-3 art IDs exist in combat_library.json and vfx_recipes.json."""
    with COMBAT_LIBRARY_PATH.open(encoding="utf-8") as f:
        lib = json.load(f)
    with VFX_RECIPES_PATH.open(encoding="utf-8") as f:
        vfx = json.load(f)

    raw_arts = lib.get("arts", {})
    arts_by_id: dict[str, Any] = {}
    if isinstance(raw_arts, dict):
        arts_by_id = raw_arts
    elif isinstance(raw_arts, list):
        for item in raw_arts:
            if isinstance(item, dict) and "id" in item:
                arts_by_id[item["id"]] = item
    recipes_by_id: dict[str, Any] = vfx.get("arts", {})

    missing_lib = [aid for aid in TIER3_SORTED_IDS if aid not in arts_by_id]
    missing_vfx = [aid for aid in TIER3_SORTED_IDS if aid not in recipes_by_id]
    if missing_lib or missing_vfx:
        raise RuntimeError(
            f"Metadata mismatch: missing in combat_library={missing_lib}, missing in vfx_recipes={missing_vfx}"
        )

    spec_t3_ids = [s.sheet_id.removeprefix("t3_") for s in TIER3_BESPOKE_SPECS]
    if tuple(spec_t3_ids) != TIER3_SORTED_IDS:
        raise RuntimeError("TIER3_BESPOKE_SPECS order does not match TIER3_SORTED_IDS.")


def build_contact_sheet(specs: list[FlipbookSpec], results_by_id: dict[str, dict[str, Any]]) -> Path:
    """Build contact sheet sampling Frame 8 (row 1, col 3) of all 41 flipbooks."""
    cols = 7
    rows = (len(specs) + cols - 1) // cols
    thumb = CELL_SIZE  # 256x256
    label_h = 30
    pad = 8
    header_h = 44

    sheet_w = pad + cols * (thumb + pad)
    sheet_h = header_h + pad + rows * (thumb + label_h + pad)

    canvas = Image.new("RGB", (sheet_w, sheet_h), (14, 14, 18))
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.load_default()

    passed_count = sum(
        1 for s in specs if results_by_id.get(s.sheet_id, {}).get("passed_qc", False)
    )
    draw.text(
        (pad + 4, 14),
        f"Tier-C Lane 2 Contact Sheet — Frame 8 (Peak Climax) | {passed_count}/{len(specs)} QC PASS",
        fill=(235, 226, 200),
        font=font,
    )

    # Frame 8 (1-indexed) = row 1, col 3
    f8_box = (3 * CELL_SIZE, 1 * CELL_SIZE, 4 * CELL_SIZE, 2 * CELL_SIZE)

    for idx, spec in enumerate(specs):
        r = idx // cols
        c = idx % cols
        x0 = pad + c * (thumb + pad)
        y0 = header_h + pad + r * (thumb + label_h + pad)

        webp_path = OUT_DIR / f"{spec.sheet_id}.webp"
        res = results_by_id.get(spec.sheet_id, {})
        ok = bool(res.get("passed_qc", False))

        if webp_path.is_file():
            try:
                img = Image.open(webp_path).convert("RGB")
                frame8 = img.crop(f8_box)
                canvas.paste(frame8, (x0, y0))
            except Exception:
                draw.rectangle((x0, y0, x0 + thumb - 1, y0 + thumb - 1), fill=(48, 12, 12))
        else:
            draw.rectangle((x0, y0, x0 + thumb - 1, y0 + thumb - 1), fill=(48, 12, 12))

        border_col = (72, 196, 120) if ok else (224, 72, 72)
        draw.rectangle((x0, y0, x0 + thumb - 1, y0 + thumb - 1), outline=border_col, width=2)

        label = spec.sheet_id
        if len(label) > 32:
            label = label[:31] + "…"
        tag = "OK" if ok else "FAIL"
        retries = res.get("retries", 0)
        suffix = f" (r{retries})" if retries else ""
        draw.text((x0 + 4, y0 + thumb + 5), f"{label}", fill=(230, 230, 236), font=font)
        draw.text(
            (x0 + 4, y0 + thumb + 17),
            f"[{tag}{suffix}]",
            fill=(112, 224, 150) if ok else (240, 100, 100),
            font=font,
        )

    STAGING_DIR.mkdir(parents=True, exist_ok=True)
    canvas.save(CONTACT_SHEET_PATH, format="PNG")
    return CONTACT_SHEET_PATH


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate 41 Tier-C 4x4 VFX flipbooks (12 Tier-2 impacts + 29 Tier-3 bespoke)."
    )
    parser.add_argument(
        "--only",
        nargs="+",
        default=None,
        help="Optional subset of sheet_ids to generate/verify (default: all 41).",
    )
    parser.add_argument(
        "--model",
        default=PRIMARY_MODEL,
        help=f"Primary Gemini image model (default: {PRIMARY_MODEL}).",
    )
    parser.add_argument(
        "--fallback-model",
        default=FALLBACK_MODEL,
        help=f"Fallback Gemini image model on non-retryable/exhausted error (default: {FALLBACK_MODEL}).",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=3,
        help="Parallel generation workers (default: 3).",
    )
    parser.add_argument(
        "--max-qc-retries",
        type=int,
        default=2,
        help="Automatic QC retries per failed sheet (default: 2).",
    )
    parser.add_argument(
        "--min-interval",
        type=float,
        default=5.0,
        help="Minimum global pacing seconds between API calls (default: 5.0).",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Regenerate even if an existing WebP passes QC.",
    )
    parser.add_argument(
        "--contact-only",
        action="store_true",
        help="Skip API calls; evaluate existing files on disk and rebuild the contact sheet.",
    )
    args = parser.parse_args()

    verify_metadata_sources()

    specs = list(ALL_SPECS)
    if args.only:
        wanted = set(args.only)
        known = {s.sheet_id for s in ALL_SPECS}
        unknown = sorted(wanted - known)
        if unknown:
            print(
                f"Unknown sheet_id(s): {', '.join(unknown)}. Total valid: {len(known)}.",
                file=sys.stderr,
            )
            return 2
        specs = [s for s in ALL_SPECS if s.sheet_id in wanted]

    results_by_id: dict[str, dict[str, Any]] = {}

    if args.contact_only:
        for spec in ALL_SPECS:
            out_path = OUT_DIR / f"{spec.sheet_id}.webp"
            qc = check_existing_on_disk(out_path)
            if qc is not None:
                results_by_id[spec.sheet_id] = {
                    "sheet_id": spec.sheet_id,
                    "status": "existing_ok",
                    "passed_qc": True,
                    "retries": 0,
                    "qc": qc,
                }
            else:
                results_by_id[spec.sheet_id] = {
                    "sheet_id": spec.sheet_id,
                    "status": "missing_or_failed",
                    "passed_qc": False,
                    "retries": 0,
                    "qc": {"passed": False, "reasons": ["missing_or_failed"]},
                }
    else:
        api_key = read_gemini_api_key()
        print(
            f"Processing {len(specs)} 4x4 flipbook(s) | primary={args.model} | "
            f"workers={args.workers} | max_qc_retries={args.max_qc_retries} | force={args.force}",
            flush=True,
        )

        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
            future_map = {
                pool.submit(
                    generate_one_with_qc,
                    spec,
                    api_key,
                    args.model,
                    args.fallback_model,
                    args.force,
                    args.max_qc_retries,
                    args.min_interval,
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
                        "status": "error",
                        "passed_qc": False,
                        "retries": 0,
                        "error": str(exc),
                        "qc": {"passed": False, "reasons": [str(exc)[:160]]},
                    }
                results_by_id[spec.sheet_id] = res
                qc = res.get("qc", {})
                if res.get("passed_qc"):
                    print(
                        f"[PASS] {spec.sheet_id}.webp | {res['status']} | retries={res['retries']} | "
                        f"model={res.get('model_used')} | {res.get('size_kb', 0)} KB | {res.get('elapsed_sec', 0)}s | "
                        f"seam={qc.get('seam_max_luma')} border={qc.get('border_max_mean')} "
                        f"f1={qc.get('f1_mean')} peak={qc.get('climax_max')} "
                        f"f16={qc.get('f16_mean')}(p99={qc.get('f16_p99')}) diff={qc.get('mean_diff')}",
                        flush=True,
                    )
                else:
                    print(
                        f"[FAIL] {spec.sheet_id}.webp | {res['status']} | retries={res['retries']} | "
                        f"reasons={qc.get('reasons')}",
                        file=sys.stderr,
                        flush=True,
                    )

        # For full contact sheet when `--only` was used, include existing status for untouched specs
        for spec in ALL_SPECS:
            if spec.sheet_id not in results_by_id:
                out_path = OUT_DIR / f"{spec.sheet_id}.webp"
                qc = check_existing_on_disk(out_path)
                results_by_id[spec.sheet_id] = {
                    "sheet_id": spec.sheet_id,
                    "status": "existing_ok" if qc is not None else "not_run",
                    "passed_qc": qc is not None,
                    "retries": 0,
                    "qc": qc or {"passed": False, "reasons": ["not_run"]},
                }

    contact_path = build_contact_sheet(list(ALL_SPECS), results_by_id)

    t2_ids = [s.sheet_id for s in TIER2_IMPACT_SPECS]
    t3_ids = [s.sheet_id for s in TIER3_BESPOKE_SPECS]
    t2_pass = sum(1 for sid in t2_ids if results_by_id[sid]["passed_qc"])
    t3_pass = sum(1 for sid in t3_ids if results_by_id[sid]["passed_qc"])
    total_pass = t2_pass + t3_pass
    total_retries = sum(int(results_by_id[sid].get("retries", 0)) for sid in results_by_id)
    failed_ids = [s.sheet_id for s in ALL_SPECS if not results_by_id[s.sheet_id]["passed_qc"]]

    summary = {
        "total": len(ALL_SPECS),
        "passed": total_pass,
        "failed": len(failed_ids),
        "failed_ids": failed_ids,
        "tier2_passed": t2_pass,
        "tier2_total": len(t2_ids),
        "tier3_passed": t3_pass,
        "tier3_total": len(t3_ids),
        "total_qc_retries": total_retries,
        "contact_sheet": str(contact_path),
        "results": {s.sheet_id: results_by_id[s.sheet_id] for s in ALL_SPECS},
    }
    STAGING_DIR.mkdir(parents=True, exist_ok=True)
    REPORT_JSON_PATH.write_text(json.dumps(summary, indent=2), encoding="utf-8")

    print("\n=== Tier-C Lane 2 Flipbook Summary ===")
    print(f"Tier-2 Impacts (imp_*): {t2_pass}/{len(t2_ids)} passed QC")
    print(f"Tier-3 Bespoke (t3_*):  {t3_pass}/{len(t3_ids)} passed QC")
    print(f"Total:                  {total_pass}/{len(ALL_SPECS)} passed QC | QC retries: {total_retries}")
    print(f"Contact sheet:          {contact_path}")
    print(f"Report JSON:            {REPORT_JSON_PATH}")

    if failed_ids:
        print(f"FAILED ({len(failed_ids)}): {', '.join(failed_ids)}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
