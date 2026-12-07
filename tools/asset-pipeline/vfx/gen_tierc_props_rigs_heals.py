#!/usr/bin/env python3
"""Tier C Song-Ming Xianxia VFX Asset Generator (15 Micro-Props + 10 Rigs + 4 Heal Flipbooks).

Generates 29 new painted Song-Ming Xianxia VFX assets using the proven chroma-key despill
and 4x4 flipbook pipelines (`gen_vfx_props.py`, `gen_xianxia_rigs.py`, `gen_test_flipbooks.py`):

  1. 15 Ethereal Micro-Props  -> `assets/vfx/props/<id>.webp`     (256x256 RGBA WebP)
  2. 10 Portrait-Frame Rigs   -> `assets/vfx/xianxia/<id>.webp`   (512x512 / 256x512 / 512x256 RGBA WebP)
  3.  4 4x4 Heal Flipbooks    -> `assets/vfx/flipbooks/<id>.webp` (1024x1024 RGB WebP on pure #000000)

Features:
  - Idempotent: skips any existing output file that already passes QC unless `--force` is given.
  - Exponential backoff with jitter on HTTP 429 / 503 / transient API errors.
  - Automated QC with up to 2 auto-retries per asset (configurable via `--max-retries`).
  - Parallel execution via ThreadPoolExecutor (`--workers 3` by default).
  - Compact visual contact sheet saved to `build/vfx-sfx-staging/tierc_lane1_contact.png`.

Usage (from worktree root):
  python -I tools/asset-pipeline/vfx/gen_tierc_props_rigs_heals.py --workers 3
  python -I tools/asset-pipeline/vfx/gen_tierc_props_rigs_heals.py --category props --only crescent_moon
  python -I tools/asset-pipeline/vfx/gen_tierc_props_rigs_heals.py --contact-only
"""

from __future__ import annotations

import argparse
import concurrent.futures
import io
import json
import random
import sys
import time
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

# Ensure sibling VFX pipeline modules are importable under `python -I`.
SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from gen_test_flipbooks import (  # noqa: E402
    CELL_SIZE,
    FALLBACK_MODEL as FLIPBOOK_FALLBACK_MODEL,
    GRID_COLS,
    GRID_ROWS,
    PRIMARY_MODEL as FLIPBOOK_PRIMARY_MODEL,
    SHEET_SIZE,
    FlipbookSpec,
    process_one as process_flipbook_one,
)
from gen_vfx_props import (  # noqa: E402
    TARGET_SIZE as PROP_TARGET_SIZE,
    WEBP_QUALITY,
    PropSpec,
    _extract_image_bytes,
    build_prop_prompt,
    chroma_key_and_despill as prop_chroma_key_and_despill,
    qc_prop,
    read_gemini_api_key,
    resolve_gemini_model,
    trim_and_center,
)
from gen_xianxia_rigs import (  # noqa: E402
    RigSpec,
    build_rig_prompt,
    chroma_key_and_despill as rig_chroma_key_and_despill,
    qc_rig,
    trim_and_fit,
)

REPO_ROOT = SCRIPT_DIR.parents[2]
PROPS_OUT_DIR = REPO_ROOT / "assets" / "vfx" / "props"
RIGS_OUT_DIR = REPO_ROOT / "assets" / "vfx" / "xianxia"
HEALS_OUT_DIR = REPO_ROOT / "assets" / "vfx" / "flipbooks"
STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging"
RAW_PROPS_DIR = STAGING_DIR / "tierc-raw" / "props"
RAW_RIGS_DIR = STAGING_DIR / "tierc-raw" / "rigs"
CONTACT_SHEET_PATH = STAGING_DIR / "tierc_lane1_contact.png"
REPORT_JSON_PATH = STAGING_DIR / "tierc_lane1_qc_report.json"

TRANSIENT_HTTP_CODES = {429, 500, 502, 503, 504}
TRANSIENT_TOKENS = (
    "429",
    "503",
    "502",
    "504",
    "resource_exhausted",
    "unavailable",
    "rate limit",
    "overloaded",
    "temporarily",
    "deadline",
    "timeout",
)


# ---------------------------------------------------------------------------
# 1. 15 New Ethereal Micro-Props (256x256 RGBA WebP)
# ---------------------------------------------------------------------------
PROP_STYLE_SUFFIX = (
    "Soft, glowing, ethereal Song-Ming gongbi watercolor-and-ink painterly game VFX micro-prop "
    "matching a translucent porcelain lotus petal or silky phoenix feather — luminous ink-and-gold "
    "atmospheric craft, ZERO stiff plastic clipart, ZERO heavy opaque cartoon chunks, ZERO harsh black outline."
)

TIERC_PROP_SPECS: tuple[PropSpec, ...] = (
    PropSpec(
        prop_id="acupuncture_needle",
        padding_frac=0.08,
        min_coverage=0.02,
        allow_interior_holes=True,
        description=(
            "One single slender luminous silver-jade Daoist clinic spirit acupuncture needle pointing strictly straight UPWARD "
            "(fine glistening needle point at top center, slim translucent silver-celadon shaft, delicate spiraled antique-gold "
            "wrapped handle head at the bottom) intertwined gently near its lower shaft with a whisper-thin curving luminous "
            "pale-jade qi silk thread, " + PROP_STYLE_SUFFIX
        ),
        extra_rules="Strictly vertical upward orientation (tip at 12 o'clock, gold handle at 6 o'clock); ZERO pink or magenta tint.",
    ),
    PropSpec(
        prop_id="ink_brush_stroke",
        padding_frac=0.09,
        min_coverage=0.04,
        allow_interior_holes=False,
        description=(
            "One single graceful sweeping curved sumi-ink and antique-gold calligraphic brush-flick stroke arching smoothly "
            "across the center, rich translucent charcoal-ink wash edged with luminous warm antique-gold mineral pigment sheen "
            "and silky dry-brush feathered tapering tips (strictly ONE single abstract ornamental brush flourish — "
            "ZERO readable Chinese characters, ZERO English letters, ZERO numbers), " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="crescent_moon",
        padding_frac=0.09,
        min_coverage=0.04,
        allow_interior_holes=True,
        description=(
            "One single delicate luminous pale-silver, pearl-ivory, and soft celadon-jade crescent moon sliver tilted "
            "gracefully at a slight angle, with a silky translucent pearlescent celadon-white ethereal mist tail curling "
            "softly off its lower horn (ZERO purple, ZERO pink, ZERO magenta tint anywhere), " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="bronze_cauldron",
        padding_frac=0.09,
        min_coverage=0.06,
        allow_interior_holes=True,
        description=(
            "One single small stylized glowing antique-bronze Daoist spirit alchemy tripod censer/cauldron motif viewed "
            "straight-on, delicate translucent ink-and-gold painterly craft with warm gilded rim sheen, refined twin ear handles, "
            "and a graceful luminous honey-gold & pale-ivory qi mist wisp curling gently upward from its mouth "
            "(light atmospheric luminous motif, NOT clunky or heavy), " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="guqin_ripple",
        padding_frac=0.09,
        min_coverage=0.04,
        allow_interior_holes=True,
        description=(
            "One single compact cluster of three delicate luminous concentric pale-celadon-jade and warm antique-gold "
            "curved acoustic guqin sound-wave crescent arcs radiating smoothly outward to the right from a subtle golden-jade "
            "focal glint, silky translucent feathered tips with clean flat #FF00FF magenta visible cleanly between the three arcs, "
            + PROP_STYLE_SUFFIX
        ),
        extra_rules="Keep the three concentric arcs tightly grouped as one cohesive ripple motif with clean #FF00FF space between arcs.",
    ),
    PropSpec(
        prop_id="crimson_thorn",
        padding_frac=0.09,
        min_coverage=0.04,
        allow_interior_holes=True,
        description=(
            "One single sinuous graceful S-curved dark emerald-jade thorny spirit vine sprig with fine delicate thorns "
            "and one small glowing warm cinnabar-vermilion and coral-scarlet luminous rose-lotus bud tipped with pale gold "
            "(strictly deep jade green, warm cinnabar-scarlet, and pale gold — ZERO hot-pink, ZERO fuchsia, ZERO magenta anywhere), "
            + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="lightning_talisman",
        padding_frac=0.08,
        min_coverage=0.04,
        allow_interior_holes=True,
        description=(
            "One single narrow vertical glowing pale-gold and electric cobalt-indigo thunder-seal talisman spark strip "
            "standing upright, translucent parchment-gold spirit strip etched with tiny crackling pale-gold and icy sapphire-violet "
            "electric calligraphic arcs and delicate abstract geometric zigzags (strictly abstract ornamental thunder-lines — "
            "ZERO readable Chinese characters, ZERO letters, ZERO numbers; strictly cobalt-indigo/blue-violet and gold, "
            "ZERO hot-pink or magenta anywhere), " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="blood_lotus",
        padding_frac=0.09,
        min_coverage=0.06,
        allow_interior_holes=False,
        description=(
            "One single luminous deep-crimson, ruby-cinnabar, and pale antique-gold ethereal dark lotus petal-bloom "
            "viewed from a graceful 3/4 angle, silky translucent layered ruby-red and vermilion-crimson petals veined with "
            "glowing pale champagne-gold inner vitality light (ethereal Ma Dao crimson vitality aesthetic — strictly ruby-crimson, "
            "vermilion, and pale gold, ZERO hot-pink, ZERO fuchsia, ZERO magenta anywhere), " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="jade_gourd",
        padding_frac=0.09,
        min_coverage=0.06,
        allow_interior_holes=True,
        description=(
            "One single delicate translucent celadon-jade and pearlescent pale-emerald Daoist medicine/spirit double-bulb "
            "hulu gourd silhouette tilted gently, softly lit from within with warm ivory-jade glow, tiny antique-gold silk cord "
            "at its waist, and a graceful luminous warm-gold mist wisp curling upward from its uncorked neck, " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="mirror_shard",
        padding_frac=0.09,
        min_coverage=0.04,
        allow_interior_holes=False,
        description=(
            "One single luminous faceted silver-pearl and glacial ice-blue antique spirit-mirror prism sliver, sleek tapered "
            "crystalline diamond-shard silhouette with pearlescent mirror facets reflecting a soft gleaming pale antique-gold "
            "light streak along one beveled edge (ZERO pink or magenta tint), " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="ember_spark",
        padding_frac=0.09,
        min_coverage=0.04,
        allow_interior_holes=True,
        description=(
            "One single soft glowing molten-cinnabar and honey-gold curved flame-ember wisp curling gracefully upward "
            "in a delicate teardrop S-curve, incandescent pale-ivory and honey-gold heart tapering into silky translucent "
            "vermilion-amber brush wisps (ZERO hot-pink or magenta tint), " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="stone_seal",
        padding_frac=0.10,
        min_coverage=0.08,
        allow_interior_holes=False,
        description=(
            "One single weathered dark-ochre and warm antique-bronze-slate Daoist carved stone stamp glyph fragment "
            "at a subtle graceful angle, softly fractured organic seal-stone silhouette traced with glowing antique-gold "
            "mineral veins and abstract carved cloud-scroll geometric linework (strictly abstract carved geometric flourishes — "
            "ZERO readable Chinese characters, ZERO letters, ZERO numbers), " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="crane_feather",
        padding_frac=0.09,
        min_coverage=0.04,
        allow_interior_holes=False,
        description=(
            "One single slender luminous ivory-white and pale-celadon immortal crane wing feather curving gracefully, "
            "silky translucent pearlescent white barbs along a fine ivory quill tapering gently into a refined smoky "
            "sumi-ink and pale silver wind-swept tip, " + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="cloud_ribbon",
        padding_frac=0.09,
        min_coverage=0.05,
        allow_interior_holes=True,
        description=(
            "One single silky translucent pearl-ivory and pale antique-gold auspicious Chinese Xianxia ruyi cloud-silk "
            "ribbon curl, graceful flowing luminous silk scroll spiraling smoothly into a classic auspicious cloud crest "
            "with gossamer gilded edges and clean #FF00FF magenta visible cleanly around and inside any open curl, "
            + PROP_STYLE_SUFFIX
        ),
    ),
    PropSpec(
        prop_id="star_astrolabe",
        padding_frac=0.09,
        min_coverage=0.04,
        allow_interior_holes=True,
        description=(
            "One single delicate luminous pale-gold and deep midnight-indigo celestial star-compass spark motif, "
            "slender gilded antique-gold filigree astrolabe rings intersecting a radiant four-point pearlescent gold starlight "
            "spark with deep sapphire-indigo and blue-violet celestial accents (strictly pale gold and midnight-indigo/blue-violet, "
            "ZERO hot-pink, ZERO fuchsia, ZERO magenta; clean open #FF00FF space inside filigree rings), " + PROP_STYLE_SUFFIX
        ),
    ),
)


# ---------------------------------------------------------------------------
# 2. 10 New Painted Xianxia Portrait-Frame Support Rigs (RGBA WebP)
# ---------------------------------------------------------------------------
TIERC_RIG_SPECS: tuple[RigSpec, ...] = (
    RigSpec(
        rig_id="bronze_furnace_crest",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.06,
        padding_y_frac=0.06,
        min_coverage=0.14,
        max_coverage=0.72,
        allow_interior_holes=True,
        description=(
            "One single ornate glowing antique-bronze and burnished antique-gold Chinese Daoist alchemy furnace / kiln "
            "crest emblem viewed straight-on from the front. Sculpted Song-Ming tripod bronze pill-furnace body richly "
            "engraved with raised cloud-scroll and taotie relief patterns (strictly abstract ornamental relief — ZERO readable "
            "Chinese characters, ZERO letters, ZERO numbers), glowing molten honey-amber fire vents at its heart, framed "
            "above its crown by a graceful symmetrical rising golden-cinnabar ember halo arc (crisp painterly edges against "
            "#FF00FF, ZERO hazy glow bleeding onto the magenta background)"
        ),
    ),
    RigSpec(
        rig_id="jade_vine_crest",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.05,
        padding_y_frac=0.06,
        min_coverage=0.08,
        max_coverage=0.68,
        allow_interior_holes=True,
        description=(
            "One single graceful symmetrical sweeping arched crest formed of twin translucent emerald-jade, celadon, and "
            "burnished antique-gold immortal spirit vine boughs curving smoothly into an ornate open wreath-arch emblem "
            "(shaped like a regal portrait-frame crest with an open hollow interior showing clean flat #FF00FF magenta), "
            "adorned with luminous jade spirit leaves, delicate golden curling tendrils, and softly glowing pearlescent "
            "ivory-gold blossom buds. Strictly emerald, celadon-jade, ivory, and warm gold — ZERO pink or magenta"
        ),
    ),
    RigSpec(
        rig_id="spirit_lantern_rig",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.08,
        padding_y_frac=0.06,
        min_coverage=0.12,
        max_coverage=0.70,
        allow_interior_holes=True,
        description=(
            "One single ornate hanging antique-brass and pale moonlit-periwinkle Chinese Daoist soul-guiding palace lantern "
            "hanging strictly straight upright front-view (ZERO tilt). Features a sculpted brass cloud suspension loop at "
            "the top center with clean #FF00FF opening, octagonal burnished antique-brass lattice frame with upturned eaves, "
            "translucent pale lavender-silver and moonlit blue-violet silk panels glowing softly from within with a warm "
            "pearlescent spirit flame, and a neat hanging brass-and-silk tassel at the bottom. "
            "STRICT COLOR RULE: antique-brass, moonlit silver-periwinkle, soft blue-violet — ZERO hot-pink, ZERO fuchsia, "
            "ZERO magenta tint anywhere on the lantern or silk panels"
        ),
        extra_rules="Strictly straight upright centered palace lantern; clean silhouette with ZERO outer glow halo on #FF00FF.",
    ),
    RigSpec(
        rig_id="talisman_fan_rig",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.06,
        padding_y_frac=0.06,
        min_coverage=0.12,
        max_coverage=0.70,
        allow_interior_holes=True,
        description=(
            "Three fanned-out aged warm-parchment and glowing cinnabar-gold Daoist paper talisman slips arranged cleanly "
            "in a crisp symmetrical fan radiating upward from a shared lower center pivot (left slip tilted -24 degrees, "
            "center slip strictly upright, right slip tilted +24 degrees, with clean open #FF00FF magenta gaps between the "
            "upper ends of the three paper slips). Each aged deckled parchment slip is painted with intricate luminous "
            "cinnabar-vermilion and antique-gold abstract Daoist seal flourishes, cloud-scroll knots, and geometric linework "
            "(STRICTLY abstract ornamental brushwork — ZERO readable Chinese characters, ZERO English letters, ZERO numbers)"
        ),
    ),
    RigSpec(
        rig_id="frost_crown_rig",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.05,
        padding_y_frac=0.08,
        min_coverage=0.08,
        max_coverage=0.68,
        allow_interior_holes=True,
        description=(
            "One single graceful symmetrical curved celadon-ice and burnished moonlit-silver crystalline frost-lotus "
            "tiara/crest arc viewed straight-on. Layered translucent glacial celadon-cyan ice crystal lotus petals, sharp "
            "faceted diamond frost spires rising gracefully at the center peak, and delicate moonlit-silver winter filigree "
            "sweeping cleanly to tapered side tips like a portrait crown crest. Strictly icy celadon, glacier white, and "
            "silver — ZERO pink, ZERO purple, ZERO magenta; clean open #FF00FF background above, below, and in filigree cutouts"
        ),
    ),
    RigSpec(
        rig_id="crane_gale_ribbon",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.05,
        padding_y_frac=0.06,
        min_coverage=0.08,
        max_coverage=0.68,
        allow_interior_holes=True,
        description=(
            "One single sweeping dynamic S-curved luminous ivory-silver and translucent pale celadon-jade immortal silk "
            "celestial ribbon intertwined gracefully with two slender luminous ivory-white and sumi-ink immortal crane "
            "wing feathers, flowing in an airy calligraphic wind-gust swirl like a portrait frame wind-crest. "
            "Silky Song-Ming watercolor-and-oil brushwork with gilded pale-silver ribbon borders and clean open #FF00FF "
            "magenta space inside ribbon loops, ZERO hazy outer mist bleeding onto the magenta"
        ),
    ),
    RigSpec(
        rig_id="phoenix_plume_crest",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.05,
        padding_y_frac=0.06,
        min_coverage=0.12,
        max_coverage=0.70,
        allow_interior_holes=True,
        description=(
            "One single radiant curved cinnabar-vermilion, scarlet-orange, and burnished molten-gold imperial phoenix "
            "tail plume fan crest curving symmetrically upward like a regal flame-feather arc. Lush layered Song-Ming "
            "painterly phoenix feathers with glowing antique-gold ocellus eye-motifs, silky gilded feather barbs, and crisp "
            "luminous golden-amber ember-lit tips (strictly cinnabar-vermilion, scarlet, amber, and molten gold — "
            "ZERO hot-pink, ZERO fuchsia, ZERO magenta anywhere; NO detached floating dots)"
        ),
    ),
    RigSpec(
        rig_id="stone_stele_pillar",
        target_size=(256, 512),
        aspect_ratio="9:16",
        padding_x_frac=0.08,
        padding_y_frac=0.04,
        min_coverage=0.16,
        max_coverage=0.76,
        allow_interior_holes=False,
        description=(
            "One single sleek vertical dark-basalt and weathered obsidian-slate Chinese mountain-monolith spirit stele "
            "pillar standing strictly straight upright front-view (tall 1:2 vertical proportion, ZERO tilt). "
            "Features a carved antique stone cloud-scroll cap at the top, chiseled weathered basalt bevels, and deeply "
            "engraved luminous antique-gold abstract geometric mountain-seal linework and golden mineral veins running "
            "vertically down its face (STRICTLY abstract geometric knotwork and mountain-ridge carvings — "
            "ZERO readable Chinese characters, ZERO English letters, ZERO numbers), grounded flat stone base"
        ),
        extra_rules="Strictly vertical tall 1:2 monolith stele centered upright; ZERO readable glyphs or characters.",
    ),
    RigSpec(
        rig_id="thunder_drum_coil",
        target_size=(512, 512),
        aspect_ratio="1:1",
        padding_x_frac=0.05,
        padding_y_frac=0.05,
        min_coverage=0.12,
        max_coverage=0.68,
        allow_interior_holes=True,
        description=(
            "One single ornate circular celestial Daoist Thunder-Drum Ring emblem viewed strictly flat straight-on "
            "orthographic (a PERFECT circular ring with a large clean open hollow center filled strictly with uniform "
            "flat #FF00FF magenta). Composed of an antique-brass gilded circular cloud-scroll ring linking six small "
            "sculpted traditional antique-bronze thunder-drums evenly around the hoop, intertwined with crisp crackling "
            "electric sapphire-indigo, pale blue-violet, and bright antique-gold lightning-cloud scrolls (strictly abstract "
            "ornamental motifs — ZERO readable Chinese characters, ZERO letters, ZERO numbers; strictly antique-brass, "
            "pale gold, and sapphire-indigo/blue-violet — ZERO hot-pink, ZERO fuchsia, ZERO magenta)"
        ),
        extra_rules="Flat orthographic circular thunder-drum ring with clean hollow #FF00FF interior.",
    ),
    RigSpec(
        rig_id="guqin_chord_arc",
        target_size=(512, 256),
        aspect_ratio="16:9",
        padding_x_frac=0.04,
        padding_y_frac=0.08,
        min_coverage=0.10,
        max_coverage=0.72,
        allow_interior_holes=True,
        description=(
            "One single ornate horizontal gently curving classical Chinese guqin zither soundboard crest stretching "
            "cleanly left-to-right (2:1 wide horizontal composition, symmetrical graceful subtle arch). Rich antique "
            "dark-chestnut and sumi-black lacquer wood inlaid with gleaming antique-gold cloud-scroll filigree and tiny "
            "celadon mother-of-pearl hui studs, spanned horizontally by seven crisp shimmering luminous golden-jade "
            "resonant strings wrapped with silky translucent pale celadon-jade and gold acoustic sound-wave ribbons "
            "curving cleanly along the crest (strictly abstract ornament — ZERO readable characters, ZERO numbers; "
            "clean silhouette against #FF00FF with ZERO hazy bloom)"
        ),
        extra_rules="Wide horizontal 2:1 curving guqin soundboard and resonant string crest centered cleanly.",
    ),
)


# ---------------------------------------------------------------------------
# 3. 4 New 4x4 Bottom-of-Portrait Heal Flipbooks (1024x1024 RGB WebP on #000000)
# ---------------------------------------------------------------------------
TIERC_HEAL_SPECS: tuple[FlipbookSpec, ...] = (
    FlipbookSpec(
        sheet_id="heal_needle_meridian",
        title="Silver-Jade Acupuncture Meridian Qi Renewal",
        art_description=(
            "Luminous silver-jade meridian qi-lines and fine antique-gold acupuncture-needle light points "
            "blossoming gracefully upward from bottom-center on a pure pitch-black void like unblocked healing "
            "meridians, flaring at peak into a radiant lattice of flowing emerald-silver qi channels and twinkling "
            "golden needle star-points, then dissolving smoothly into soft rising emerald-gold motes on pitch-black."
        ),
        row1_frames=(
            "Frame 1: tiny faint glowing silver-jade pinpoint spark near lower center on pure solid black; "
            "Frame 2: single slender vertical golden-silver acupuncture light-needle glimmer igniting at lower center with two tiny glowing meridian acupoint dots; "
            "Frame 3: three fine luminous silver-jade meridian qi-lines branching smoothly upward from bottom center, linked by bright golden acupoint star-nodes; "
            "Frame 4: graceful symmetrical meridian network of translucent silver-jade qi filaments rising higher with five crisp glowing golden needle light-points."
        ),
        row2_frames=(
            "Frame 5: luminous emerald-jade and silver meridian qi-lines unfurling upward in graceful lotus-like channels as fine golden light-needles pulse warmly at each node; "
            "Frame 6: fuller radiant network of flowing silver-jade meridian energy ribbons rising from bottom center with shimmering antique-gold acupuncture star-glints; "
            "Frame 7: nearly full luminous healing meridian blossom — intertwining emerald-silver qi streams radiating warm golden acupoint sparkles upward; "
            "Frame 8: PEAK CLIMAX — lush radiant Song-Ming silver-jade meridian qi-lines blossoming upward from bottom center with brilliant golden acupuncture light-points and soft emerald-gold mist."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — full glowing silver-jade meridian channels pulsing serenely at peak brilliance with shimmering golden acupoint starlight and rising jade motes; "
            "Frame 10: radiant meridian qi-lines cresting softly as the upper silver-jade filaments begin loosening into rising golden star-points and emerald light motes; "
            "Frame 11: glowing meridian channels softening and dissolving upward into delicate spiraling silver-jade wisps and drifting warm gold motes; "
            "Frame 12: central acupoint glow dispersing upward into floating luminous emerald-jade sparkles and fine antique-gold dust."
        ),
        row4_frames=(
            "Frame 13: scattered glowing emerald-jade and warm antique-gold healing motes drifting gently upward on pure solid black; "
            "Frame 14: fewer dimmer floating pale-jade sparkles and tiny golden pinpoints dispersing on pure solid black; "
            "Frame 15: sparse faint emerald-gold light motes nearly gone on pure solid black; "
            "Frame 16: almost completely pure solid pitch-black with only two tiny fading pale-gold dust pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia VFX style matching a luminous sacred jade healing aesthetic: "
            "translucent luminous silver-jade, pale celadon-emerald meridian filaments, gleaming antique-gold "
            "acupuncture light-points, and silky pearl-ivory highlights. High contrast against pure pitch-black (#000000)."
        ),
        extra_rules=(
            "Every single one of the 16 cells MUST have a 100% pure solid pitch-black (#000000) background — "
            "ZERO grid lines, ZERO gray panels, ZERO boxes, ZERO text, ZERO Chinese characters, ZERO numbers. "
            "Keep generous pitch-black margin around the VFX inside every cell so no qi-line or spark touches any cell edge."
        ),
    ),
    FlipbookSpec(
        sheet_id="heal_jade_rain",
        title="Serene Celadon-Jade Spring Rain & Living Sprouts",
        art_description=(
            "Serene descending-and-rising celadon-jade spring rain sheen and glowing translucent mist droplets "
            "pooling gently at bottom-center on a pure pitch-black void into a soft luminous blossom of living "
            "emerald-jade sprouts, dew-lit leaves, and rising dewlight sparkles, then fading smoothly to pure black."
        ),
        row1_frames=(
            "Frame 1: faint soft silver-celadon rain-dew shimmer and two tiny falling jade light-droplets near lower center on pure solid black; "
            "Frame 2: delicate diagonal streaks of glowing celadon-jade spring rain descending gently into a small luminous dew ripple at bottom center; "
            "Frame 3: serene luminous celadon spring rain droplets landing softly as tiny glowing emerald-jade living sprouts begin unfurling from the bottom dew pool; "
            "Frame 4: gentle descending jade rain sheen meeting rising translucent celadon mist and budding emerald-gold spring leaves at bottom center."
        ),
        row2_frames=(
            "Frame 5: graceful glowing celadon-jade rain threads shimmering over a widening bottom blossom of fresh luminous jade sprouts and pearl-white dew drops; "
            "Frame 6: lush serene spring-rain mist swirling gently upward around unfurling glowing emerald-jade leaves and sparkling golden-celadon dewlight; "
            "Frame 7: nearly full radiant spring renewal — fine shimmering jade rain sheen bathing a glowing bottom wreath of living celadon sprouts and rising dewlight orbs; "
            "Frame 8: PEAK CLIMAX — radiant serene celadon-jade spring rain sheen and luminous mist pooling into a lush glowing bottom blossom of living jade sprouts and abundant rising dewlight sparkles."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — full glowing spring-rain renewal pulsing serenely with translucent celadon mist curls, luminous jade leaf-sprouts, and rising pearlescent dewlight; "
            "Frame 10: spring rain softening as the luminous bottom jade sprouts lift into gentle swirling celadon mist wisps and floating pearlescent dew orbs; "
            "Frame 11: glowing leaves and mist loosening upward into drifting emerald-celadon dewlight droplets and soft watery jade vapor; "
            "Frame 12: spring blossom dissolving upward into scattered glowing celadon-white dew sparkles and fading translucent mist wisps."
        ),
        row4_frames=(
            "Frame 13: scattered glowing celadon-jade dewlight droplets and faint rising mist wisps fading on pure solid black; "
            "Frame 14: fewer dimmer floating pale-celadon dew sparkles and tiny emerald motes dispersing on pure solid black; "
            "Frame 15: sparse faint silver-jade dewlight pinpoints nearly vanished on pure solid black; "
            "Frame 16: almost completely pure solid pitch-black with only two tiny fading pale-celadon dew pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia VFX style matching a luminous sacred jade lotus aesthetic: "
            "soft translucent celadon-jade, luminous spring-emerald sprouts, pearlescent silver-white rain sheen, "
            "and delicate warm-ivory dewlight highlights. High contrast against pure pitch-black (#000000)."
        ),
        extra_rules=(
            "Every single one of the 16 cells MUST have a 100% pure solid pitch-black (#000000) background — "
            "ZERO grid lines, ZERO gray panels, ZERO boxes, ZERO text, ZERO Chinese characters, ZERO numbers. "
            "Keep generous pitch-black margin inside every cell so no rain streak, mist curl, or droplet touches any cell edge."
        ),
    ),
    FlipbookSpec(
        sheet_id="heal_crimson_rebirth",
        title="Warm Apricot-Crimson & Gold Phoenix Vitality Rebirth",
        art_description=(
            "Warm luminous apricot-crimson and antique-gold phoenix-vitality flame-petals unfurling gently upward "
            "from bottom-center on a pure pitch-black void (serene restorative blood/qi rebirth warmth like glowing "
            "silk petals and hearth embers, NOT violent destructive fire), then dissolving gracefully into floating "
            "golden-rose sparks on pitch-black."
        ),
        row1_frames=(
            "Frame 1: tiny faint glowing warm apricot-gold vitality ember spark near lower center on pure solid black; "
            "Frame 2: small serene warm crimson-gold vitality bud glowing softly near bottom center with delicate silky honey-apricot aura; "
            "Frame 3: three delicate luminous apricot-crimson and antique-gold phoenix flame-petals beginning to unfurl gently upward from bottom center; "
            "Frame 4: graceful layered translucent rose-crimson and warm gold vitality flame-petals opening smoothly upward with soft golden sparks."
        ),
        row2_frames=(
            "Frame 5: luminous silky apricot-crimson and antique-gold phoenix-vitality flame-petals unfurling wider in a serene restorative cradle with rising golden-rose motes; "
            "Frame 6: lush warm vermilion-apricot and honey-gold silky flame-petals curving gracefully upward like gentle rebirth plumes with luminous ivory-gold core glow; "
            "Frame 7: nearly full radiant restorative rebirth bloom — silky translucent apricot-crimson flame-petals pulsing with warm antique-gold vitality light and floating sparks; "
            "Frame 8: PEAK CLIMAX — lush radiant warm apricot-crimson and antique-gold phoenix-vitality flame-petals unfurled fully upward from bottom center with luminous golden-rose rebirth sparks."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — full serene crimson-apricot and honey-gold rebirth bloom glowing warmly at peak luminescence with silky curling vitality ribbons and abundant golden-rose sparks; "
            "Frame 10: restorative flame-petals cresting gently as the outer apricot-crimson petals loosen and float upward into glowing golden-rose sparks; "
            "Frame 11: glowing rebirth petals dissolving smoothly upward into delicate curling warm-gold wisps and drifting coral-gold ember sparks; "
            "Frame 12: vitality bloom dispersing upward into floating luminous golden-rose sparks and soft fading apricot-gold wisps."
        ),
        row4_frames=(
            "Frame 13: scattered glowing golden-rose and warm antique-gold sparks drifting gently upward on pure solid black; "
            "Frame 14: fewer dimmer floating warm apricot-gold sparkles and tiny crimson-gold specks dispersing on pure solid black; "
            "Frame 15: sparse faint warm golden-rose spark pinpoints nearly vanished on pure solid black; "
            "Frame 16: almost completely pure solid pitch-black with only two tiny fading warm-gold spark pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia VFX style matching a luminous sacred healing lotus aesthetic: "
            "warm restorative apricot-crimson, luminous coral-vermilion silk sheen, radiant antique honey-gold, and "
            "pearlescent warm-ivory inner highlights (serene restorative phoenix-vitality rebirth, NEVER violent harsh fire). "
            "High contrast against pure pitch-black (#000000)."
        ),
        extra_rules=(
            "Every single one of the 16 cells MUST have a 100% pure solid pitch-black (#000000) background — "
            "ZERO grid lines, ZERO gray panels, ZERO boxes, ZERO text, ZERO Chinese characters, ZERO numbers. "
            "Keep generous pitch-black margin inside every cell so no flame-petal or spark touches any cell edge."
        ),
    ),
    FlipbookSpec(
        sheet_id="heal_starlight_dew",
        title="Celestial Pale-Gold & Moonlit-Indigo Starlight Dew",
        art_description=(
            "Radiant pale-gold and moonlit-indigo celestial starlight dewbeams gathering softly at bottom-center "
            "on a pure pitch-black void into a shimmering constellation halo of healing four-point sparkles and "
            "luminous star-dew ribbons, then fading cleanly into pure black."
        ),
        row1_frames=(
            "Frame 1: tiny faint glowing pale-gold starlight dew pinpoint near lower center on pure solid black; "
            "Frame 2: three delicate luminous pale-gold and moonlit-indigo starlight dewbeams converging softly downward toward a tiny star glint at bottom center; "
            "Frame 3: shimmering celestial pale-gold and sapphire-indigo starlight beams pooling at bottom center into a small glowing crescent star-halo; "
            "Frame 4: luminous moonlit-indigo mist ribbons and fine pale-gold constellation threads weaving upward from bottom center with bright four-point healing stars."
        ),
        row2_frames=(
            "Frame 5: graceful glowing pale-gold and moonlit-indigo starlight dewbeams gathering into a shimmering semicircular constellation halo with twinkling diamond stars; "
            "Frame 6: fuller celestial starlight sanctuary rising gently from bottom center — translucent indigo-silver starlight veils laced with bright golden constellation arcs and dew sparkles; "
            "Frame 7: nearly full radiant celestial dew halo glowing serenely with shimmering pale-gold four-point stars, moonlit-indigo starlight ribbons, and rising stardust; "
            "Frame 8: PEAK CLIMAX — radiant pale-gold and moonlit-indigo celestial starlight dewbeams gathered into a lush shimmering constellation halo of healing sparkles and luminous silver-gold stars."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — full ethereal pale-gold and moonlit-indigo constellation halo pulsing serenely at peak brilliance with twinkling four-point healing sparkles and gossamer starlight beams; "
            "Frame 10: celestial starlight halo cresting softly as the moonlit-indigo starlight ribbons and constellation arcs begin lifting into swirling pale-gold stardust; "
            "Frame 11: glowing constellation halo dissolving upward into delicate spiraling pale-gold starlight wisps, faint indigo mist, and drifting four-point healing sparkles; "
            "Frame 12: starlight dew dispersing upward into scattered glowing pale-gold sparkles and faint moonlit-silver stardust."
        ),
        row4_frames=(
            "Frame 13: scattered glowing pale-gold and moonlit-silver four-point starlight sparkles drifting upward on pure solid black; "
            "Frame 14: fewer dimmer floating pale-gold stardust motes and tiny indigo-silver glints dispersing on pure solid black; "
            "Frame 15: sparse faint pale-gold starlight pinpoints nearly vanished on pure solid black; "
            "Frame 16: almost completely pure solid pitch-black with only two tiny fading pale-gold star pinpoints."
        ),
        palette_and_style=(
            "Song-Ming Chinese painterly xianxia VFX style matching a luminous celestial healing aesthetic: "
            "radiant champagne pale-gold starlight, translucent moonlit-indigo and sapphire-silver cosmic mist, "
            "crisp pearlescent four-point healing stars, and delicate gilded constellation threads. "
            "High contrast against pure pitch-black (#000000)."
        ),
        extra_rules=(
            "Every single one of the 16 cells MUST have a 100% pure solid pitch-black (#000000) background — "
            "ZERO grid lines, ZERO gray panels, ZERO boxes, ZERO text, ZERO Chinese characters, ZERO numbers. "
            "Keep generous pitch-black margin inside every cell so no starbeam or sparkle touches any cell edge."
        ),
    ),
)


# ---------------------------------------------------------------------------
# Exponential Backoff + Gemini Calls
# ---------------------------------------------------------------------------
def _is_transient_error(exc: Exception) -> bool:
    code = getattr(exc, "code", None)
    if code in TRANSIENT_HTTP_CODES:
        return True
    low = str(exc).lower()
    return any(tok in low for tok in TRANSIENT_TOKENS)


def _backoff_sleep(attempt: int, base_sec: float = 4.0, max_sec: float = 60.0) -> float:
    delay = min(max_sec, base_sec * (2**attempt)) + random.uniform(0.5, 2.5)
    time.sleep(delay)
    return delay


def generate_gemini_image_with_backoff(
    prompt: str,
    model_id: str,
    api_key: str,
    aspect_ratio: str = "1:1",
    label: str = "asset",
    max_api_attempts: int = 5,
) -> bytes:
    """Call Gemini image model with exponential backoff on 429/503 and transient errors."""
    from google import genai  # type: ignore[import-not-found]
    from google.genai import types  # type: ignore[import-not-found]

    client = genai.Client(api_key=api_key)
    use_image_config = True
    last_err = ""

    for attempt in range(max_api_attempts):
        try:
            cfg_kwargs: dict[str, Any] = {"response_modalities": ["IMAGE"]}
            if use_image_config:
                cfg_kwargs["image_config"] = types.ImageConfig(aspect_ratio=aspect_ratio)
            resp = client.models.generate_content(
                model=model_id,
                contents=prompt,
                config=types.GenerateContentConfig(**cfg_kwargs),
            )
            return _extract_image_bytes(resp)
        except Exception as exc:
            err_s = str(exc)
            last_err = err_s[:350]
            if use_image_config and ("image_config" in err_s.lower() or "aspect_ratio" in err_s.lower()):
                use_image_config = False
                continue
            if attempt < max_api_attempts - 1:
                if _is_transient_error(exc):
                    delay = _backoff_sleep(attempt, base_sec=4.0, max_sec=60.0)
                    print(
                        f"  [BACKOFF] {label} transient error (attempt {attempt + 1}/{max_api_attempts}), "
                        f"sleeping {delay:.1f}s...",
                        flush=True,
                    )
                else:
                    delay = _backoff_sleep(attempt, base_sec=2.5, max_sec=20.0)
                    print(
                        f"  [RETRY-API] {label} error (attempt {attempt + 1}/{max_api_attempts}), "
                        f"sleeping {delay:.1f}s...",
                        flush=True,
                    )
                continue
            raise RuntimeError(f"Gemini generation failed for {label}: {last_err}") from exc

    raise RuntimeError(f"Gemini generation failed for {label}: {last_err}")


# ---------------------------------------------------------------------------
# Automated Flipbook QC
# ---------------------------------------------------------------------------
def qc_flipbook(webp_path: Path, max_border_luma_before: float | None = None) -> dict[str, Any]:
    """Validate a 4x4 1024x1024 RGB WebP heal flipbook for grid-line absence, dark F16, and F6-11 peak."""
    img = Image.open(webp_path).convert("RGB")
    w, h = img.size
    arr = np.asarray(img, dtype=np.float32)
    luma = 0.299 * arr[..., 0] + 0.587 * arr[..., 1] + 0.114 * arr[..., 2]

    frame_means: list[float] = []
    corner_means: list[float] = []
    seam_band_means: list[float] = []

    if (w, h) == (SHEET_SIZE, SHEET_SIZE):
        for r in range(GRID_ROWS):
            y0, y1 = r * CELL_SIZE, (r + 1) * CELL_SIZE
            for c in range(GRID_COLS):
                x0, x1 = c * CELL_SIZE, (c + 1) * CELL_SIZE
                cell = luma[y0:y1, x0:x1]
                frame_means.append(round(float(cell.mean()), 2))
                corners = np.concatenate(
                    [
                        cell[6:22, 6:22].ravel(),
                        cell[6:22, -22:-6].ravel(),
                        cell[-22:-6, 6:22].ravel(),
                        cell[-22:-6, -22:-6].ravel(),
                    ]
                )
                corner_means.append(float(corners.mean()))
                band = np.concatenate(
                    [
                        cell[4:8, :].ravel(),
                        cell[248:252, :].ravel(),
                        cell[:, 4:8].ravel(),
                        cell[:, 248:252].ravel(),
                    ]
                )
                seam_band_means.append(float(band.mean()))
    else:
        frame_means = [0.0] * 16
        corner_means = [255.0] * 16
        seam_band_means = [255.0] * 16

    peak_idx_0 = int(np.argmax(frame_means))
    peak_frame = peak_idx_0 + 1
    peak_luma = float(frame_means[peak_idx_0])
    f1_luma = float(frame_means[0])
    f15_luma = float(frame_means[14])
    f16_luma = float(frame_means[15])
    mid_min_luma = float(min(frame_means[3:10]))  # Frames 4..10
    max_corner = round(float(max(corner_means)), 2)
    mean_corner = round(float(np.mean(corner_means)), 2)
    max_band = round(float(max(seam_band_means)), 2)
    peak_ratio = round(peak_luma / max(f16_luma, 0.5), 2)
    size_kb = round(webp_path.stat().st_size / 1024.0, 2)

    flags: list[str] = []
    if (w, h) != (SHEET_SIZE, SHEET_SIZE):
        flags.append(f"BAD_SIZE({w}x{h})")
    if max_corner > 4.0 or mean_corner > 1.5:
        flags.append(f"NON_BLACK_BG(max_c={max_corner},mean_c={mean_corner})")
    if max_band > 4.0:
        flags.append(f"GRID_OR_BORDER_BLEED(max_band={max_band})")
    if f16_luma >= 10.0:
        flags.append(f"F16_TOO_BRIGHT({f16_luma:.2f}>=10)")
    if not (6 <= peak_frame <= 11):
        flags.append(f"PEAK_OUT_OF_RANGE(F{peak_frame})")
    if peak_luma < 14.0:
        flags.append(f"PEAK_TOO_DIM({peak_luma:.1f})")
    if peak_ratio < 4.0:
        flags.append(f"LOW_PEAK_RATIO({peak_ratio:.1f}x)")
    if mid_min_luma < 3.0:
        flags.append(f"DEAD_MID_FRAME(min_F4_10={mid_min_luma:.1f})")
    if f1_luma >= peak_luma * 0.65:
        flags.append(f"NO_BUILDUP(F1={f1_luma:.1f},peak={peak_luma:.1f})")
    if f15_luma >= peak_luma * 0.60:
        flags.append(f"NO_FADEOUT(F15={f15_luma:.1f},peak={peak_luma:.1f})")

    out: dict[str, Any] = {
        "path": str(webp_path.relative_to(REPO_ROOT).as_posix()),
        "size": [w, h],
        "size_kb": size_kb,
        "peak_frame": peak_frame,
        "peak_luma": round(peak_luma, 2),
        "f1_luma": round(f1_luma, 2),
        "f16_luma": round(f16_luma, 2),
        "peak_ratio": peak_ratio,
        "max_corner_luma": max_corner,
        "max_band_luma": max_band,
        "frame_means": frame_means,
        "flags": flags,
        "pass": len(flags) == 0,
    }
    if max_border_luma_before is not None:
        out["max_border_luma_before"] = round(float(max_border_luma_before), 1)
    return out


# ---------------------------------------------------------------------------
# Per-Asset Execution Pipelines (Idempotent + Auto-Retry)
# ---------------------------------------------------------------------------
def run_one_prop(
    spec: PropSpec,
    model_id: str,
    api_key: str,
    force: bool = False,
    reprocess_only: bool = False,
    max_retries: int = 2,
) -> dict[str, Any]:
    """Generate/process and QC one 256x256 RGBA WebP micro-prop."""
    out_path = PROPS_OUT_DIR / f"{spec.prop_id}.webp"
    raw_path = RAW_PROPS_DIR / f"{spec.prop_id}_raw.png"

    if not force and not reprocess_only and out_path.exists():
        existing_qc = qc_prop(out_path, min_coverage=spec.min_coverage)
        if existing_qc["pass"]:
            return {
                "category": "prop",
                "id": spec.prop_id,
                "status": "SKIPPED_PASS",
                "retries": 0,
                "qc": existing_qc,
            }

    if reprocess_only:
        if not raw_path.exists():
            raise FileNotFoundError(f"Missing raw PNG for reprocess: {raw_path}")
        raw_im = Image.open(raw_path)
        keyed = prop_chroma_key_and_despill(
            raw_im,
            allow_interior_holes=spec.allow_interior_holes,
            soft_translucent_despill=spec.soft_translucent_despill,
        )
        final_img = trim_and_center(keyed, target_size=PROP_TARGET_SIZE, padding_frac=spec.padding_frac)
        final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)
        qc = qc_prop(out_path, min_coverage=spec.min_coverage)
        return {
            "category": "prop",
            "id": spec.prop_id,
            "status": "REPROCESSED" if qc["pass"] else "FAILED_QC",
            "retries": 0,
            "qc": qc,
        }

    best_qc: dict[str, Any] = {}
    for retry in range(max_retries + 1):
        prompt = build_prop_prompt(spec)
        if retry > 0:
            prompt += (
                " IMPORTANT RETRY FIX: Keep the object well-centered with generous empty solid #FF00FF magenta "
                "margin on all four sides, crisp clean edges, and ZERO magenta or hot-pink tint on the subject."
            )
        img_bytes = generate_gemini_image_with_backoff(
            prompt=prompt,
            model_id=model_id,
            api_key=api_key,
            aspect_ratio="1:1",
            label=f"prop/{spec.prop_id}#r{retry}",
        )
        raw_im = Image.open(io.BytesIO(img_bytes))
        raw_im.save(raw_path, format="PNG")
        keyed = prop_chroma_key_and_despill(
            raw_im,
            allow_interior_holes=spec.allow_interior_holes,
            soft_translucent_despill=spec.soft_translucent_despill,
        )
        final_img = trim_and_center(keyed, target_size=PROP_TARGET_SIZE, padding_frac=spec.padding_frac)
        final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)
        qc = qc_prop(out_path, min_coverage=spec.min_coverage)
        best_qc = qc
        if qc["pass"]:
            return {
                "category": "prop",
                "id": spec.prop_id,
                "status": "GENERATED_PASS",
                "retries": retry,
                "qc": qc,
            }
        print(
            f"  [QC-RETRY] prop/{spec.prop_id} attempt {retry + 1}/{max_retries + 1} failed QC: {qc['flags']}",
            flush=True,
        )

    return {
        "category": "prop",
        "id": spec.prop_id,
        "status": "FAILED_QC",
        "retries": max_retries,
        "qc": best_qc,
    }


def run_one_rig(
    spec: RigSpec,
    model_id: str,
    api_key: str,
    force: bool = False,
    reprocess_only: bool = False,
    max_retries: int = 2,
) -> dict[str, Any]:
    """Generate/process and QC one painted Xianxia portrait-frame support rig."""
    out_path = RIGS_OUT_DIR / f"{spec.rig_id}.webp"
    raw_path = RAW_RIGS_DIR / f"{spec.rig_id}_raw.png"

    if not force and not reprocess_only and out_path.exists():
        existing_qc = qc_rig(out_path, spec)
        if existing_qc["pass"]:
            return {
                "category": "rig",
                "id": spec.rig_id,
                "status": "SKIPPED_PASS",
                "retries": 0,
                "qc": existing_qc,
            }

    if reprocess_only:
        if not raw_path.exists():
            raise FileNotFoundError(f"Missing raw PNG for reprocess: {raw_path}")
        raw_im = Image.open(raw_path)
        keyed = rig_chroma_key_and_despill(raw_im, allow_interior_holes=spec.allow_interior_holes)
        final_img = trim_and_fit(
            keyed,
            target_size=spec.target_size,
            padding_x_frac=spec.padding_x_frac,
            padding_y_frac=spec.padding_y_frac,
        )
        final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)
        qc = qc_rig(out_path, spec)
        return {
            "category": "rig",
            "id": spec.rig_id,
            "status": "REPROCESSED" if qc["pass"] else "FAILED_QC",
            "retries": 0,
            "qc": qc,
        }

    best_qc: dict[str, Any] = {}
    for retry in range(max_retries + 1):
        prompt = build_rig_prompt(spec)
        if retry > 0:
            prompt += (
                " IMPORTANT RETRY FIX: Keep generous solid flat #FF00FF magenta margin around all four sides, "
                "clean crisp silhouette edges, ZERO pink or magenta tint on the subject, ZERO readable characters."
            )
        img_bytes = generate_gemini_image_with_backoff(
            prompt=prompt,
            model_id=model_id,
            api_key=api_key,
            aspect_ratio=spec.aspect_ratio,
            label=f"rig/{spec.rig_id}#r{retry}",
        )
        raw_im = Image.open(io.BytesIO(img_bytes))
        raw_im.save(raw_path, format="PNG")
        keyed = rig_chroma_key_and_despill(raw_im, allow_interior_holes=spec.allow_interior_holes)
        final_img = trim_and_fit(
            keyed,
            target_size=spec.target_size,
            padding_x_frac=spec.padding_x_frac,
            padding_y_frac=spec.padding_y_frac,
        )
        final_img.save(out_path, format="WEBP", quality=WEBP_QUALITY, method=6)
        qc = qc_rig(out_path, spec)
        best_qc = qc
        if qc["pass"]:
            return {
                "category": "rig",
                "id": spec.rig_id,
                "status": "GENERATED_PASS",
                "retries": retry,
                "qc": qc,
            }
        print(
            f"  [QC-RETRY] rig/{spec.rig_id} attempt {retry + 1}/{max_retries + 1} failed QC: {qc['flags']}",
            flush=True,
        )

    return {
        "category": "rig",
        "id": spec.rig_id,
        "status": "FAILED_QC",
        "retries": max_retries,
        "qc": best_qc,
    }


def run_one_heal(
    spec: FlipbookSpec,
    api_key: str,
    primary_model: str,
    fallback_model: str,
    force: bool = False,
    max_retries: int = 2,
) -> dict[str, Any]:
    """Generate via `gen_test_flipbooks.process_one` and QC one 4x4 1024x1024 heal flipbook."""
    out_path = HEALS_OUT_DIR / f"{spec.sheet_id}.webp"

    if not force and out_path.exists():
        existing_qc = qc_flipbook(out_path)
        if existing_qc["pass"]:
            return {
                "category": "heal",
                "id": spec.sheet_id,
                "status": "SKIPPED_PASS",
                "retries": 0,
                "model_used": "existing",
                "qc": existing_qc,
            }

    best_qc: dict[str, Any] = {}
    last_model = primary_model

    for retry in range(max_retries + 1):
        # Wrap process_one with exponential backoff on transient 429/503 errors.
        res: dict[str, Any] | None = None
        for api_try in range(4):
            try:
                res = process_flipbook_one(
                    spec=spec,
                    api_key=api_key,
                    primary_model=primary_model,
                    fallback_model=fallback_model,
                )
                break
            except Exception as exc:
                if api_try < 3 and _is_transient_error(exc):
                    delay = _backoff_sleep(api_try, base_sec=5.0, max_sec=60.0)
                    print(
                        f"  [BACKOFF] heal/{spec.sheet_id} transient error (try {api_try + 1}/4), "
                        f"sleeping {delay:.1f}s...",
                        flush=True,
                    )
                    continue
                raise

        assert res is not None
        last_model = str(res.get("model_used", primary_model))
        qc = qc_flipbook(out_path, max_border_luma_before=res.get("max_border_luma_before"))
        best_qc = qc
        if qc["pass"]:
            return {
                "category": "heal",
                "id": spec.sheet_id,
                "status": "GENERATED_PASS",
                "retries": retry,
                "model_used": last_model,
                "qc": qc,
            }
        print(
            f"  [QC-RETRY] heal/{spec.sheet_id} attempt {retry + 1}/{max_retries + 1} failed QC: {qc['flags']}",
            flush=True,
        )

    return {
        "category": "heal",
        "id": spec.sheet_id,
        "status": "FAILED_QC",
        "retries": max_retries,
        "model_used": last_model,
        "qc": best_qc,
    }


# ---------------------------------------------------------------------------
# Visual Contact Sheet Builder
# ---------------------------------------------------------------------------
def _make_checkerboard(w: int, h: int, tile: int = 12) -> Image.Image:
    yy, xx = np.indices((h, w))
    chk = ((xx // tile) + (yy // tile)) % 2
    bg = np.where(chk[..., None] == 0, np.array([26, 30, 38], dtype=np.uint8), np.array([38, 44, 56], dtype=np.uint8))
    return Image.fromarray(bg, mode="RGB")


def _fit_rgba_on_checker(img_path: Path, box_w: int, box_h: int) -> Image.Image:
    bg = _make_checkerboard(box_w, box_h)
    if not img_path.exists():
        draw = ImageDraw.Draw(bg)
        draw.rectangle([2, 2, box_w - 3, box_h - 3], outline=(220, 60, 60), width=2)
        draw.text((8, box_h // 2 - 6), "MISSING", fill=(255, 90, 90))
        return bg
    im = Image.open(img_path).convert("RGBA")
    scale = min((box_w - 8) / float(im.width), (box_h - 8) / float(im.height))
    nw = max(1, int(round(im.width * scale)))
    nh = max(1, int(round(im.height * scale)))
    resized = im.resize((nw, nh), Image.Resampling.LANCZOS)
    ox = (box_w - nw) // 2
    oy = (box_h - nh) // 2
    bg_rgba = bg.convert("RGBA")
    bg_rgba.alpha_composite(resized, (ox, oy))
    return bg_rgba.convert("RGB")


def build_contact_sheet(results_by_key: dict[tuple[str, str], dict[str, Any]]) -> Path:
    """Render a compact visual contact sheet covering all 29 Tier C assets."""
    font = ImageFont.load_default()
    pad = 14
    header_h = 28

    # Section 1: 15 props in 5 cols x 3 rows
    p_cols, p_rows = 5, 3
    p_box, p_lbl = 160, 28
    p_cell_w, p_cell_h = p_box + 8, p_box + p_lbl + 8

    # Section 2: 10 rigs in 5 cols x 2 rows
    r_cols, r_rows = 5, 2
    r_box, r_lbl = 196, 28
    r_cell_w, r_cell_h = r_box + 8, r_box + r_lbl + 8

    # Section 3: 4 heal flipbooks in 4 cols x 1 row
    h_cols, h_rows = 4, 1
    h_box, h_lbl = 300, 32
    h_cell_w, h_cell_h = h_box + 8, h_box + h_lbl + 8

    total_w = max(
        p_cols * p_cell_w + (p_cols + 1) * pad,
        r_cols * r_cell_w + (r_cols + 1) * pad,
        h_cols * h_cell_w + (h_cols + 1) * pad,
    )
    sec1_y = pad
    sec2_y = sec1_y + header_h + p_rows * (p_cell_h + pad) + pad
    sec3_y = sec2_y + header_h + r_rows * (r_cell_h + pad) + pad
    total_h = sec3_y + header_h + h_rows * (h_cell_h + pad) + pad

    sheet = Image.new("RGB", (total_w, total_h), (14, 16, 22))
    draw = ImageDraw.Draw(sheet)

    # Section 1: Props
    draw.text((pad, sec1_y + 6), "1. 15 ETHEREAL MICRO-PROPS (256x256 RGBA WebP)", fill=(235, 212, 150), font=font)
    for idx, spec in enumerate(TIERC_PROP_SPECS):
        rr, cc = divmod(idx, p_cols)
        x = pad + cc * (p_cell_w + pad)
        y = sec1_y + header_h + rr * (p_cell_h + pad)
        path = PROPS_OUT_DIR / f"{spec.prop_id}.webp"
        tile = _fit_rgba_on_checker(path, p_box, p_box)
        sheet.paste(tile, (x + 4, y + 4))
        rec = results_by_key.get(("prop", spec.prop_id))
        qc = rec["qc"] if rec else (qc_prop(path, min_coverage=spec.min_coverage) if path.exists() else None)
        ok = bool(qc and qc["pass"])
        border_col = (70, 185, 115) if ok else (225, 75, 75)
        draw.rectangle([x + 3, y + 3, x + 4 + p_box, y + 4 + p_box], outline=border_col, width=1)
        draw.text((x + 4, y + p_box + 7), spec.prop_id, fill=(240, 242, 248), font=font)
        if qc:
            meta = f"{qc['size_kb']:.1f}KB cov={qc['coverage_pct']:.0f}% h={qc['magenta_halo_px']}"
            draw.text((x + 4, y + p_box + 19), meta, fill=(170, 210, 180) if ok else (255, 130, 130), font=font)

    # Section 2: Rigs
    draw.text(
        (pad, sec2_y + 6),
        "2. 10 XIANXIA PORTRAIT-FRAME SUPPORT RIGS (RGBA WebP)",
        fill=(235, 212, 150),
        font=font,
    )
    for idx, spec in enumerate(TIERC_RIG_SPECS):
        rr, cc = divmod(idx, r_cols)
        x = pad + cc * (r_cell_w + pad)
        y = sec2_y + header_h + rr * (r_cell_h + pad)
        path = RIGS_OUT_DIR / f"{spec.rig_id}.webp"
        tile = _fit_rgba_on_checker(path, r_box, r_box)
        sheet.paste(tile, (x + 4, y + 4))
        rec = results_by_key.get(("rig", spec.rig_id))
        qc = rec["qc"] if rec else (qc_rig(path, spec) if path.exists() else None)
        ok = bool(qc and qc["pass"])
        border_col = (70, 185, 115) if ok else (225, 75, 75)
        draw.rectangle([x + 3, y + 3, x + 4 + r_box, y + 4 + r_box], outline=border_col, width=1)
        draw.text((x + 4, y + r_box + 7), spec.rig_id, fill=(240, 242, 248), font=font)
        if qc:
            meta = f"{qc['size'][0]}x{qc['size'][1]} {qc['size_kb']:.0f}KB cov={qc['coverage_pct']:.0f}% h={qc['magenta_halo_px']}"
            draw.text((x + 4, y + r_box + 19), meta, fill=(170, 210, 180) if ok else (255, 130, 130), font=font)

    # Section 3: Heal Flipbooks
    draw.text(
        (pad, sec3_y + 6),
        "3. 4 BOTTOM-OF-PORTRAIT HEAL FLIPBOOKS (4x4 1024x1024 RGB WebP on #000000)",
        fill=(235, 212, 150),
        font=font,
    )
    for idx, spec in enumerate(TIERC_HEAL_SPECS):
        x = pad + idx * (h_cell_w + pad)
        y = sec3_y + header_h
        path = HEALS_OUT_DIR / f"{spec.sheet_id}.webp"
        if path.exists():
            im = Image.open(path).convert("RGB").resize((h_box, h_box), Image.Resampling.LANCZOS)
            sheet.paste(im, (x + 4, y + 4))
        else:
            draw.rectangle([x + 4, y + 4, x + 4 + h_box, y + 4 + h_box], fill=(0, 0, 0), outline=(220, 60, 60))
        rec = results_by_key.get(("heal", spec.sheet_id))
        qc = rec["qc"] if rec else (qc_flipbook(path) if path.exists() else None)
        ok = bool(qc and qc["pass"])
        border_col = (70, 185, 115) if ok else (225, 75, 75)
        draw.rectangle([x + 3, y + 3, x + 4 + h_box, y + 4 + h_box], outline=border_col, width=1)
        draw.text((x + 4, y + h_box + 7), spec.sheet_id, fill=(240, 242, 248), font=font)
        if qc:
            meta = (
                f"{qc['size_kb']:.0f}KB pk=F{qc['peak_frame']}({qc['peak_luma']:.1f}) "
                f"F16={qc['f16_luma']:.2f} r={qc['peak_ratio']:.1f}x"
            )
            draw.text((x + 4, y + h_box + 19), meta, fill=(170, 210, 180) if ok else (255, 130, 130), font=font)

    STAGING_DIR.mkdir(parents=True, exist_ok=True)
    sheet.save(CONTACT_SHEET_PATH, format="PNG", optimize=True)
    return CONTACT_SHEET_PATH


# ---------------------------------------------------------------------------
# CLI Entry Point
# ---------------------------------------------------------------------------
def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate 29 Tier C Song-Ming Xianxia VFX assets (15 props + 10 rigs + 4 heal flipbooks)."
    )
    parser.add_argument(
        "--category",
        choices=("all", "props", "rigs", "heals"),
        default="all",
        help="Asset category to generate (default: all).",
    )
    parser.add_argument(
        "--only",
        nargs="+",
        default=None,
        help="Optional subset of asset IDs to generate.",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=3,
        help="Parallel generation workers (default: 3).",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Regenerate assets even if they already exist and pass QC.",
    )
    parser.add_argument(
        "--reprocess-only",
        action="store_true",
        help="Re-key existing raw prop/rig PNGs without calling Gemini.",
    )
    parser.add_argument(
        "--contact-only",
        action="store_true",
        help="Only run QC + rebuild contact sheet for existing assets (no Gemini calls).",
    )
    parser.add_argument(
        "--max-retries",
        type=int,
        default=2,
        help="Maximum QC auto-retries per asset after initial attempt (default: 2).",
    )
    parser.add_argument(
        "--flipbook-model",
        default=FLIPBOOK_PRIMARY_MODEL,
        help=f"Primary Gemini model for 4x4 heal flipbooks (default: {FLIPBOOK_PRIMARY_MODEL}).",
    )
    parser.add_argument(
        "--flipbook-fallback-model",
        default=FLIPBOOK_FALLBACK_MODEL,
        help=f"Fallback Gemini model for 4x4 heal flipbooks (default: {FLIPBOOK_FALLBACK_MODEL}).",
    )
    args = parser.parse_args()

    PROPS_OUT_DIR.mkdir(parents=True, exist_ok=True)
    RIGS_OUT_DIR.mkdir(parents=True, exist_ok=True)
    HEALS_OUT_DIR.mkdir(parents=True, exist_ok=True)
    RAW_PROPS_DIR.mkdir(parents=True, exist_ok=True)
    RAW_RIGS_DIR.mkdir(parents=True, exist_ok=True)
    STAGING_DIR.mkdir(parents=True, exist_ok=True)

    wanted = set(args.only) if args.only else None
    prop_specs = list(TIERC_PROP_SPECS) if args.category in ("all", "props") else []
    rig_specs = list(TIERC_RIG_SPECS) if args.category in ("all", "rigs") else []
    heal_specs = list(TIERC_HEAL_SPECS) if args.category in ("all", "heals") else []

    if wanted is not None:
        all_known = (
            {s.prop_id for s in TIERC_PROP_SPECS}
            | {s.rig_id for s in TIERC_RIG_SPECS}
            | {s.sheet_id for s in TIERC_HEAL_SPECS}
        )
        unknown = sorted(wanted - all_known)
        if unknown:
            print(f"Unknown asset ID(s): {', '.join(unknown)}", file=sys.stderr)
            return 2
        prop_specs = [s for s in prop_specs if s.prop_id in wanted]
        rig_specs = [s for s in rig_specs if s.rig_id in wanted]
        heal_specs = [s for s in heal_specs if s.sheet_id in wanted]

    results_by_key: dict[tuple[str, str], dict[str, Any]] = {}
    errors: list[tuple[str, str]] = []

    if not args.contact_only:
        api_key = ""
        prop_rig_model = ""
        if not args.reprocess_only:
            api_key = read_gemini_api_key()
            prop_rig_model = resolve_gemini_model(api_key)
            print(
                f"Models: props/rigs={prop_rig_model} | heals={args.flipbook_model} "
                f"(fallback={args.flipbook_fallback_model}) | workers={args.workers}",
                flush=True,
            )

        jobs: list[tuple[str, str, Any]] = []
        for s in prop_specs:
            jobs.append(("prop", s.prop_id, s))
        for s in rig_specs:
            jobs.append(("rig", s.rig_id, s))
        if not args.reprocess_only:
            for s in heal_specs:
                jobs.append(("heal", s.sheet_id, s))

        print(f"Processing {len(jobs)} Tier C VFX asset(s)...", flush=True)
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
            fut_map: dict[concurrent.futures.Future[dict[str, Any]], tuple[str, str]] = {}
            for cat, aid, spec in jobs:
                if cat == "prop":
                    fut = pool.submit(
                        run_one_prop,
                        spec,
                        prop_rig_model,
                        api_key,
                        args.force,
                        args.reprocess_only,
                        args.max_retries,
                    )
                elif cat == "rig":
                    fut = pool.submit(
                        run_one_rig,
                        spec,
                        prop_rig_model,
                        api_key,
                        args.force,
                        args.reprocess_only,
                        args.max_retries,
                    )
                else:
                    fut = pool.submit(
                        run_one_heal,
                        spec,
                        api_key,
                        args.flipbook_model,
                        args.flipbook_fallback_model,
                        args.force,
                        args.max_retries,
                    )
                fut_map[fut] = (cat, aid)

            for fut in concurrent.futures.as_completed(fut_map):
                cat, aid = fut_map[fut]
                try:
                    rec = fut.result()
                    results_by_key[(cat, aid)] = rec
                    qc = rec["qc"]
                    tag = "PASS" if qc["pass"] else f"FAIL {qc['flags']}"
                    if cat in ("prop", "rig"):
                        print(
                            f"[{rec['status']:14s}] {cat:4s}/{aid:22s} | "
                            f"{qc['size'][0]}x{qc['size'][1]} | {qc['size_kb']:5.1f} KB | "
                            f"cov={qc['coverage_pct']:4.1f}% | corner_a={qc['corner_alpha_max']} | "
                            f"halo={qc['magenta_halo_px']} | retries={rec['retries']} | {tag}",
                            flush=True,
                        )
                    else:
                        print(
                            f"[{rec['status']:14s}] {cat:4s}/{aid:22s} | "
                            f"{qc['size'][0]}x{qc['size'][1]} | {qc['size_kb']:5.1f} KB | "
                            f"pk=F{qc['peak_frame']}({qc['peak_luma']:.1f}) | F1={qc['f1_luma']:.1f} | "
                            f"F16={qc['f16_luma']:.2f} | ratio={qc['peak_ratio']:.1f}x | "
                            f"corner={qc['max_corner_luma']:.2f} | retries={rec['retries']} | {tag}",
                            flush=True,
                        )
                except Exception as exc:
                    errors.append((f"{cat}/{aid}", str(exc)))
                    print(f"[ERROR         ] {cat:4s}/{aid:22s} | {exc}", file=sys.stderr, flush=True)

    # Full verification audit across ALL 29 Tier C deliverables
    print("\n================ TIER C FULL 29-ASSET QC SUMMARY ================", flush=True)
    summary_records: list[dict[str, Any]] = []
    passed_count = 0
    missing_count = 0
    failed_count = 0

    for spec in TIERC_PROP_SPECS:
        p = PROPS_OUT_DIR / f"{spec.prop_id}.webp"
        rec = results_by_key.get(("prop", spec.prop_id))
        if not p.exists():
            missing_count += 1
            print(f"  [MISSING] prop/{spec.prop_id:22s}")
            summary_records.append({"category": "prop", "id": spec.prop_id, "exists": False, "pass": False})
            continue
        qc = rec["qc"] if rec else qc_prop(p, min_coverage=spec.min_coverage)
        retries = rec["retries"] if rec else 0
        ok = bool(qc["pass"])
        passed_count += int(ok)
        failed_count += int(not ok)
        print(
            f"  [{'PASS' if ok else 'FAIL':4s}] prop/{spec.prop_id:22s} | {qc['size'][0]:3d}x{qc['size'][1]:3d} | "
            f"{qc['size_kb']:5.1f} KB | cov={qc['coverage_pct']:4.1f}% | halo={qc['magenta_halo_px']:2d} | "
            f"retries={retries} | flags={qc['flags']}"
        )
        summary_records.append({"category": "prop", "id": spec.prop_id, "exists": True, "retries": retries, **qc})

    for spec in TIERC_RIG_SPECS:
        p = RIGS_OUT_DIR / f"{spec.rig_id}.webp"
        rec = results_by_key.get(("rig", spec.rig_id))
        if not p.exists():
            missing_count += 1
            print(f"  [MISSING] rig/{spec.rig_id:23s}")
            summary_records.append({"category": "rig", "id": spec.rig_id, "exists": False, "pass": False})
            continue
        qc = rec["qc"] if rec else qc_rig(p, spec)
        retries = rec["retries"] if rec else 0
        ok = bool(qc["pass"])
        passed_count += int(ok)
        failed_count += int(not ok)
        print(
            f"  [{'PASS' if ok else 'FAIL':4s}] rig/{spec.rig_id:23s} | {qc['size'][0]:3d}x{qc['size'][1]:3d} | "
            f"{qc['size_kb']:5.1f} KB | cov={qc['coverage_pct']:4.1f}% | halo={qc['magenta_halo_px']:2d} | "
            f"retries={retries} | flags={qc['flags']}"
        )
        summary_records.append({"category": "rig", "id": spec.rig_id, "exists": True, "retries": retries, **qc})

    for spec in TIERC_HEAL_SPECS:
        p = HEALS_OUT_DIR / f"{spec.sheet_id}.webp"
        rec = results_by_key.get(("heal", spec.sheet_id))
        if not p.exists():
            missing_count += 1
            print(f"  [MISSING] heal/{spec.sheet_id:22s}")
            summary_records.append({"category": "heal", "id": spec.sheet_id, "exists": False, "pass": False})
            continue
        qc = rec["qc"] if rec else qc_flipbook(p)
        retries = rec["retries"] if rec else 0
        ok = bool(qc["pass"])
        passed_count += int(ok)
        failed_count += int(not ok)
        print(
            f"  [{'PASS' if ok else 'FAIL':4s}] heal/{spec.sheet_id:22s} | {qc['size'][0]:4d}x{qc['size'][1]:4d} | "
            f"{qc['size_kb']:5.1f} KB | pk=F{qc['peak_frame']:2d}({qc['peak_luma']:4.1f}) | "
            f"F16={qc['f16_luma']:4.2f} | ratio={qc['peak_ratio']:5.1f}x | retries={retries} | flags={qc['flags']}"
        )
        summary_records.append({"category": "heal", "id": spec.sheet_id, "exists": True, "retries": retries, **qc})

    contact_path = build_contact_sheet(results_by_key)
    REPORT_JSON_PATH.write_text(json.dumps(summary_records, indent=2), encoding="utf-8")

    print(
        f"\nTOTAL: {passed_count}/29 PASS | {failed_count} FAIL | {missing_count} MISSING | {len(errors)} ERRORS",
        flush=True,
    )
    print(f"Contact sheet: {contact_path}", flush=True)
    print(f"QC report:     {REPORT_JSON_PATH}", flush=True)

    return 0 if (passed_count == 29 and not errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())
