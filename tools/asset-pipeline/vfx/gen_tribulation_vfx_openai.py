#!/usr/bin/env python3
"""Generate 18 Song-Ming Heavenly Tribulation (Thien Kiep) Boss VFX Assets via OpenAI ONLY.

Phase 1A of the Act XI Heavenly Tribulation VFX Pipeline:
  - 15 bespoke Boss Calamity 4x4 additive flipbooks (1024x1024 RGB WebP, quality=90)
    saved under `assets/vfx/flipbooks/trib_<boss_id>.webp` (16 sequential 256x256 frames
    on pure #000000 pitch-black, clean black-floor pedestal + per-cell 6% edge feathering).
  - 3 shared luminous Heavenly Tribulation props (512x512 RGB WebP, quality=92)
    saved under `assets/vfx/tribulation/*.webp` (pure #000000 pitch-black, clean
    black-floor pedestal + 6% outer edge feathering).
  - Two labeled visual verification contact sheets:
      * `build/vfx-sfx-staging/tribulation_vfx_contact.png`
        (keyframes 5, 9, 12 from each of the 15 boss flipbooks + full 3 shared props)
      * `build/vfx-sfx-staging/tribulation_flipbooks_full_contact.png`
        (thumbnail grid of all 15 full 4x4 flipbook sheets)

Uses OpenAI Image API (`POST https://api.openai.com/v1/images/generations`) via stdlib
`urllib.request` ONLY — ZERO Google AI Studio / Gemini API calls!
Defaults to model `gpt-image-2.6-sunburst` (fallback `gpt-image-2` on 400/404),
`quality="low"`, `size="1024x1024"`, `n=1`, `ThreadPoolExecutor(max_workers=4)`.

Fair / Non-Blocking QC Policy:
  Every generated raw image is preserved cleanly under
  `build/vfx-sfx-staging/tribulation_vfx_raw/` and post-processed deterministically
  without silently discarding art in memory.

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_tribulation_vfx_openai.py
  python -I tools/asset-pipeline/vfx/gen_tribulation_vfx_openai.py --skip-existing --workers 4
  python -I tools/asset-pipeline/vfx/gen_tribulation_vfx_openai.py --only trib_tk_na_canh_loi_chuy,trib_sky_vortex_halo
  python -I tools/asset-pipeline/vfx/gen_tribulation_vfx_openai.py --contact-only
  python -I tools/asset-pipeline/vfx/gen_tribulation_vfx_openai.py --reprocess-raw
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
BOSSES_JSON_PATH = REPO_ROOT / "assets" / "data" / "tribulation_bosses.json"
FLIPBOOKS_DIR = REPO_ROOT / "assets" / "vfx" / "flipbooks"
TRIB_PROPS_DIR = REPO_ROOT / "assets" / "vfx" / "tribulation"
STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging"
RAW_DIR = STAGING_DIR / "tribulation_vfx_raw"
CONTACT_KEYFRAMES_PATH = STAGING_DIR / "tribulation_vfx_contact.png"
CONTACT_FULL_SHEETS_PATH = STAGING_DIR / "tribulation_flipbooks_full_contact.png"

OPENAI_GENERATIONS_URL = "https://api.openai.com/v1/images/generations"
OPENAI_PRIMARY_MODEL = "gpt-image-2.6-sunburst"
OPENAI_FALLBACK_MODEL = "gpt-image-2"
OPENAI_IMAGE_SIZE = "1024x1024"
OPENAI_DEFAULT_QUALITY = "low"
OPENAI_MIN_REQUEST_INTERVAL_SEC = 1.2

GRID_COLS = 4
GRID_ROWS = 4
CELL_SIZE = 256
FLIPBOOK_SIZE = CELL_SIZE * GRID_COLS  # 1024x1024
PROP_SIZE = 512

WEBP_QUALITY_FLIPBOOK = 90
WEBP_QUALITY_PROP = 92

PEDESTAL_FLOOR = 8.0
EDGE_FEATHER_FRAC = 0.06
FLIPBOOK_CELL_ZERO_PX = 8.0
PROP_OUTER_ZERO_PX = 8.0

_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0


@dataclass(frozen=True)
class TribulationVfxSpec:
    """Specification for one Heavenly Tribulation VFX asset (4x4 flipbook or shared prop)."""

    asset_id: str
    kind: str  # "flipbook" or "prop"
    boss_id: str | None
    display_name: str
    short_label: str
    subject_prompt: str
    row1_frames: str = ""
    row2_frames: str = ""
    row3_frames: str = ""
    row4_frames: str = ""
    palette_notes: str = ""

    @property
    def output_path(self) -> Path:
        if self.kind == "prop":
            return TRIB_PROPS_DIR / f"{self.asset_id}.webp"
        return FLIPBOOKS_DIR / f"{self.asset_id}.webp"

    @property
    def raw_path(self) -> Path:
        return RAW_DIR / f"{self.asset_id}.png"


FLIPBOOK_HEADER = (
    "2D game VFX flipbook animation sprite sheet for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Chinese Xianxia painterly Daoist Heavenly Tribulation calamity art style. "
    "EXACT 4x4 SPRITE SHEET LAYOUT: 4 columns wide by 4 rows tall = 16 equal square cells "
    "filling the entire 1:1 square canvas edge-to-edge with ZERO outer border and ZERO divider gutters. "
    "BACKGROUND PURITY: 100% uniform solid pure pitch-black (#000000) void across the entire canvas "
    "in EVERY single cell. CRITICAL ANTI-HAZE RULE: STRICTLY ZERO ambient colored glow, ZERO fog, "
    "ZERO hazy gradient, and ZERO tinted backdrop filling the corners or outer edges of ANY cell — "
    "every cell MUST look like an isolated luminous burst floating in one continuous seamless #000000 "
    "void with NEVER a visible square tile, lit box, or rectangular cell boundary! "
    "ABSOLUTE NO-CHROME RULES: STRICTLY ZERO white/gray/colored grid lines, ZERO divider bars, "
    "ZERO cell boxes, ZERO square panels, ZERO rounded tiles, ZERO frames, ZERO checkerboard patterns, "
    "ZERO numbers, ZERO captions, ZERO arrows, ZERO Chinese/Vietnamese/English text or letters, "
    "ZERO watermarks, ZERO opaque flat-lit card backgrounds, ZERO human faces. "
    "CAMERA & CELL MARGIN: Fixed locked centered camera across all 16 cells. Keep every animation "
    "frame compact and centered inside the inner 64% of its invisible equal 1/4 x 1/4 square cell "
    "with a WIDE completely empty pure #000000 pitch-black margin on all four sides and all four "
    "corners of every cell so NO glow, haze, bolt, flame, ring, shard, or mist ever reaches a cell edge. "
    "SEQUENTIAL PROGRESSION: Read strictly left-to-right, top-to-bottom (Row 1 = Frames 1-4 "
    "gathering storm energy from tiny ignition; Row 2 = Frames 5-8 violent descending calamity "
    "onset & surge; Row 3 = Frames 9-12 radiant peak explosion & shattering impact; Row 4 = Frames "
    "13-16 dissipating sparks and wisps fading to 99% pure #000000 pitch-black in Frame 16). "
    "Purely luminous, self-illuminated spirit-energy brushwork with crisp incandescent cores."
)

PROP_HEADER = (
    "Single 2D game VFX sprite texture for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Chinese Xianxia painterly Daoist Heavenly Tribulation spirit-light art style. "
    "CRITICAL BACKGROUND: Floating completely isolated on 100% uniform solid pure pitch-black "
    "(#000000) void with generous completely empty #000000 margin around all four outer borders "
    "so ZERO glow, cloud, lightning, or spark touches any outer edge of the square canvas. "
    "CRITICAL MATERIAL & LIGHTING: Purely translucent, self-illuminated, glowing spirit-energy "
    "with incandescent pure-white hot core fading into luminous silver-ivory and subtle pale-gold "
    "brushstroke filaments (monochrome/ivory spirit-light so a shader tints cleanly to any boss "
    "calamity color). "
    "ABSOLUTE NO-CHROME RULES: STRICTLY ZERO opaque flat-lit fills, ZERO grey background panels, "
    "ZERO square frames, ZERO grid lines, ZERO readable Chinese/Vietnamese/English characters, "
    "ZERO numbers, ZERO watermarks."
)


ASSETS_18: tuple[TribulationVfxSpec, ...] = (
    # ------------------------------------------------------------------
    # 15 Bespoke Boss Calamity 4x4 Additive Flipbooks (assets/vfx/flipbooks/)
    # ------------------------------------------------------------------
    TribulationVfxSpec(
        asset_id="trib_tk_na_canh_loi_chuy",
        kind="flipbook",
        boss_id="tk_na_canh_loi_chuy",
        display_name="Canh Kim Lôi Chùy",
        short_label="01. Canh Kim Loi Chuy (Metal-Thunder Maul)",
        subject_prompt=(
            "White-gold killing metal-lightning condensing overhead into a colossal celestial "
            "Daoist thunder-maul crashing straight down in blinding metallic anvil sparks and "
            "shattering white-gold shockwaves."
        ),
        row1_frames=(
            "Frame 1: tiny sharp white-gold metallic lightning spark near upper center on pure #000000; "
            "Frame 2: crackling filaments of killing white-gold metal-qi gathering overhead in an electric forge-arc; "
            "Frame 3: dense incandescent white-gold thunder-energy condensing into the outline of a monumental celestial war-maul overhead; "
            "Frame 4: towering glowing white-gold celestial thunder-maul fully forged above center, bristling with sharp metal lightning forks."
        ),
        row2_frames=(
            "Frame 5: colossal white-gold thunder-maul plunging violently downward with trailing pale-gold electric speed streaks; "
            "Frame 6: celestial thunder-maul slamming down toward lower center as fierce jagged white-gold lightning bolts race ahead of its face; "
            "Frame 7: thunderous vertical impact flash as the massive white-gold thunder-maul strikes an invisible celestial anvil at lower center; "
            "Frame 8: blinding metallic anvil-strike detonation beneath the glowing thunder-maul with razor-sharp white-gold spark cones spraying outward."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding white-gold and platinum-silver metallic lightning explosion radiating from the crashing thunder-maul with dense anvil sparks and expanding concentric golden-steel shock-rings; "
            "Frame 10: PEAK CLIMAX — cataclysmic white-gold killing-metal shockwave bursting outward in jagged metallic lightning arcs and glittering forged spark shards; "
            "Frame 11: thunder-maul silhouette shattering into flying white-gold metallic shards, crackling electric veins, and bright forge-sparks; "
            "Frame 12: dispersing rings of glowing pale-gold anvil sparks and thinning white-silver lightning crackles."
        ),
        row4_frames=(
            "Frame 13: scattered dimming white-gold metallic sparks and faint silver-gold electric filaments on #000000; "
            "Frame 14: sparse tiny glittering pale-gold forge embers drifting gently on #000000; "
            "Frame 15: a few barely visible faint white-gold spark pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying white-gold pinpoints."
        ),
        palette_notes=(
            "Incandescent white-gold core, cold honed platinum-silver metal highlights, bright champagne-gold "
            "anvil sparks, crisp Song-Ming painterly brushwork on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_na_xich_phong_tuy",
        kind="flipbook",
        boss_id="tk_na_xich_phong_tuy",
        display_name="Xích Phong Đoán Cốt",
        short_label="02. Xich Phong Doan Cot (Red Iron-Sand Gale)",
        subject_prompt=(
            "Violent swirling vortex of crimson-rust iron-sand wind blades tearing inward and "
            "erupting in razor-sharp scouring red sparks and bloody-ochre gale crescents."
        ),
        row1_frames=(
            "Frame 1: tiny swirling crimson-rust wind spark at center on pure #000000; "
            "Frame 2: narrow spiral of scouring rust-red wind ribbons and tiny glowing iron-grit motes beginning to spin; "
            "Frame 3: accelerating circular gale of razor-thin crimson-vermilion wind crescents tightening inward; "
            "Frame 4: fierce swirling cyclone of rust-crimson iron-sand wind blades and burning orange-red grit sparks coiling densely."
        ),
        row2_frames=(
            "Frame 5: violent tearing vortex of layered crimson-rust sickle wind-blades slashing inward with sparks flying off every edge; "
            "Frame 6: howling blood-rust tempest compressing tighter as dozens of sharp incandescent scarlet-orange wind crescents orbit rapidly; "
            "Frame 7: razor-sharp crimson-gold iron-sand maelstrom reaching critical compression with blinding scarlet slash streaks; "
            "Frame 8: explosive outward flaying burst of crisscrossing crimson-rust wind blades and glowing scouring iron-grit sparks."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — violent roaring crimson-rust and incandescent scarlet-orange wind-blade vortex detonating radially in scouring razor crescents and fiery red iron-sand sparks; "
            "Frame 10: PEAK CLIMAX — furious swirling storm of tattered crimson gale blades, blazing vermilion wind-whips, and dense glowing iron-grit showers; "
            "Frame 11: crimson wind vortex tearing apart into sweeping rust-red brushstroke ribbons and flying glowing red sparks; "
            "Frame 12: dispersing thin scarlet-rust wind wisps and fading embers of iron-sand dust."
        ),
        row4_frames=(
            "Frame 13: scattered dimming crimson-rust grit sparks and faint swirling red wind threads on #000000; "
            "Frame 14: sparse tiny burnt-scarlet and copper dust specks drifting outward on #000000; "
            "Frame 15: a few barely visible faint crimson spark pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying rust-red pinpoints."
        ),
        palette_notes=(
            "Searing crimson-rust, glowing iron-oxide vermilion, incandescent fiery scarlet-white blade edges, "
            "dynamic calligraphic scouring wind brushwork on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_na_thanh_loi_kiet",
        kind="flipbook",
        boss_id="tk_na_thanh_loi_kiet",
        display_name="Thanh Lôi Tẩy Tủy",
        short_label="03. Thanh Loi Tay Tuy (Azure-Emerald Forked Lightning)",
        subject_prompt=(
            "Branching azure-emerald forked lightning clusters raining down in rapid crackling "
            "chains and radiant electric jade-cyan lotus ripples."
        ),
        row1_frames=(
            "Frame 1: tiny crackling azure-emerald static spark near upper center on pure #000000; "
            "Frame 2: twin thin jagged blue-green lightning leader forks snapping downward from upper center; "
            "Frame 3: brisk cluster of branching azure-emerald lightning chains stabbing downward across center; "
            "Frame 4: dense volley of crackling cyan-emerald forked lightning bolts cascading down toward lower center."
        ),
        row2_frames=(
            "Frame 5: rapid branching azure-jade lightning bolts striking lower center and igniting a crisp glowing electric lotus ripple; "
            "Frame 6: crisscrossing blue-green thunder-chains arcing horizontally and vertically while concentric electric emerald lotus petals unfold at center; "
            "Frame 7: fierce storm of radiant forked cyan-emerald lightning clusters converging into a dazzling blooming electric jade lotus ring; "
            "Frame 8: surging azure-emerald thunder cascade unleashing bright white-cyan chain arcs and layered electric lotus shock-ripples."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blazing cascade of branching azure-emerald forked lightning clusters exploding outward through a radiant luminous cyan-jade electric lotus ripple burst; "
            "Frame 10: PEAK CLIMAX — brilliant crackling web of blue-green chain lightning and expanding luminous emerald-cyan lotus shock-rings with flying electric sparks; "
            "Frame 11: forked azure-emerald bolts fracturing into dancing teal-jade static arcs as the electric lotus ripples open and thin; "
            "Frame 12: dispersing flickering cyan-emerald electric filaments and shimmering turquoise spark motes."
        ),
        row4_frames=(
            "Frame 13: scattered dimming azure-emerald static crackles and tiny teal sparks on #000000; "
            "Frame 14: sparse tiny pale jade-cyan electric dust specks drifting gently on #000000; "
            "Frame 15: a few barely visible faint emerald-cyan pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying cyan-jade pinpoints."
        ),
        palette_notes=(
            "Electric azure-emerald, luminous celadon-cyan lightning cores, bright white-teal plasma forks, "
            "Song-Ming painterly thunder-lotus brushwork on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_na_cuu_viem_hoa",
        kind="flipbook",
        boss_id="tk_na_cuu_viem_hoa",
        display_name="Cửu Viêm Hỏa Kiếp",
        short_label="04. Cuu Viem Hoa Kiep (Nine-Flame Heavenly Kiln)",
        subject_prompt=(
            "Nine descending curtains of molten crimson-gold heavenly kiln flames engulfing the "
            "center in blazing fiery lotus petals and scorching cinder whorls."
        ),
        row1_frames=(
            "Frame 1: tiny molten crimson-gold flame ember near upper center on pure #000000; "
            "Frame 2: three slender descending tongues of molten scarlet-gold flame dropping from upper center; "
            "Frame 3: nine distinct slender curtains of blazing crimson-gold heavenly fire cascading downward in a graceful ring; "
            "Frame 4: nine roaring curtains of molten vermilion and gold kiln-fire enclosing the center in a glowing fiery cage."
        ),
        row2_frames=(
            "Frame 5: descending crimson-gold flame curtains curling inward at the base into igniting fiery lotus petals; "
            "Frame 6: blazing heavenly kiln fire intensifying as layered incandescent scarlet-gold fire-lotus petals unfurl rapidly around center; "
            "Frame 7: nine cascading curtains of roaring crimson-gold flame merging into a towering blazing fiery lotus bloom; "
            "Frame 8: searing kiln-heat crescendo with incandescent white-gold fire core and sweeping cinnabar-crimson flame petals."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — nine radiant curtains of molten crimson-gold heavenly kiln flames erupting into a magnificent blazing fiery lotus explosion with soaring golden cinders; "
            "Frame 10: PEAK CLIMAX — intense blazing scarlet-gold fiery lotus petals expanding in a roaring concentric ember vortex with flying fiery sparks; "
            "Frame 11: blazing crimson-gold flame petals separating into swirling calligraphic fire-ribbons and bright molten embers; "
            "Frame 12: dispersing glowing vermilion fire-wisps and drifting clouds of warm golden kiln-sparks."
        ),
        row4_frames=(
            "Frame 13: scattered dimming crimson-orange cinder sparks and faint golden flame wisps on #000000; "
            "Frame 14: sparse tiny molten-gold and ember-red dust specks rising gently on #000000; "
            "Frame 15: a few barely visible faint warm-amber ember pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying golden-red embers."
        ),
        palette_notes=(
            "Molten crimson-vermilion, blazing cinnabar-orange, incandescent white-gold kiln core, "
            "Song-Ming painterly sacred fire-lotus brushwork on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_na_tam_ma_dao_anh",
        kind="flipbook",
        boss_id="tk_na_tam_ma_dao_anh",
        display_name="Tâm Ma Đạo Ảnh",
        short_label="05. Tam Ma Dao Anh (Heart-Demon Shadow-Lightning)",
        subject_prompt=(
            "Pale-violet lightning splitting into eerie spectral heart-demon shadow-silhouettes "
            "and fracturing phantom mirror-shards bursting in amethyst static."
        ),
        row1_frames=(
            "Frame 1: tiny eerie pale-violet spark dead-center on pure #000000; "
            "Frame 2: thin pale-lavender lightning bolt cracking straight down center like a fissure in glass; "
            "Frame 3: pale-violet lightning splitting into a fractured translucent phantom mirror pane with wispy dark-amethyst shadow-mist behind it; "
            "Frame 4: jagged pale-violet electric web outlining an eerie featureless spectral mist-silhouette (pure flowing smoke & violet aura, NO human face) inside cracked mirror panes."
        ),
        row2_frames=(
            "Frame 5: splitting pale-violet lightning duplicating into twin eerie translucent phantom shadow-wisp silhouettes rippling across angled spectral mirror shards; "
            "Frame 6: haunting heart-demon mist-forms surging outward with sharp amethyst lightning arcs and glowing silver-violet mirror cracks; "
            "Frame 7: fractured phantom mirror panes blazing along incandescent white-violet edges as eerie spectral shadow-tendrils coil violently; "
            "Frame 8: violent psychic detonation splitting the phantom mirror into razor-sharp violet-silver glass shards and crackling pale-lavender lightning."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blinding pale-violet lightning blast shattering phantom mirror-shards radially around erupting spectral amethyst shadow-wisps and piercing silver-lavender rays; "
            "Frame 10: PEAK CLIMAX — chaotic whirl of glittering fractured violet-white mirror shards, curling spectral indigo mist-silhouettes, and snapping pale-violet static arcs; "
            "Frame 11: phantom mirror splinters dissolving into streaming lavender-silver glass dust and fading amethyst shadow-smoke; "
            "Frame 12: dispersing wispy pale-violet spirit tendrils and faint sparkling silver-lilac shards."
        ),
        row4_frames=(
            "Frame 13: scattered dimming pale-violet glass glints and faint lavender mist wisps on #000000; "
            "Frame 14: sparse tiny silver-lilac psychic dust specks drifting on #000000; "
            "Frame 15: a few barely visible faint pale-violet pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying pale-lavender pinpoints."
        ),
        palette_notes=(
            "Eerie pale-violet, incandescent silver-lavender lightning, translucent spectral amethyst-indigo "
            "shadow wisps, sharp refractive phantom mirror-shards on pure #000000. Strictly abstract/misty "
            "silhouettes only — NO detailed human faces."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_na_am_phong_hon",
        kind="flipbook",
        boss_id="tk_na_am_phong_hon",
        display_name="Âm Phong Thực Hồn",
        short_label="06. Am Phong Thuc Hon (Yin-Wind Soul-Flame)",
        subject_prompt=(
            "Colorless-jade ghostly chill wind vortex spiraling into haunting cyan-white "
            "spirit-lantern wisps and curling soul-flame tendrils."
        ),
        row1_frames=(
            "Frame 1: tiny dim pale jade-white ghost-flame spark at center on pure #000000; "
            "Frame 2: thin curling wisp of colorless-jade chill wind spiraling smoothly inward; "
            "Frame 3: ghostly pale-celadon and icy-white wind currents coiling around three tiny igniting cyan-white spirit-lantern wisps; "
            "Frame 4: eerie swirling yin-wind vortex lifting five luminous ghostly cyan-white fox-fire spirit wisps in a tight spiral."
        ),
        row2_frames=(
            "Frame 5: haunting colorless-jade chill wind spiraling faster with icy translucent frost-wind ribbons and lengthening cyan-white soul-flame tails; "
            "Frame 6: ghostly spirit-lantern wisps flaring bright pale-turquoise as cold yin-wind spirals draw eerie curling soul-flame tendrils inward; "
            "Frame 7: intense chilling vortex of pale-jade mist, luminous cyan-white ghost-fire globes, and whipping spectral frost-wind arcs; "
            "Frame 8: ghostly soul-fire detonation bursting outward from the yin-wind vortex in eerie cyan-white spirit flames and frigid celadon rings."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — radiant haunting spiral of colorless-jade chill winds exploding with blazing cyan-white spirit-lantern wisps, long curling soul-flame tendrils, and icy spirit sparks; "
            "Frame 10: PEAK CLIMAX — ethereal ghostly vortex of swirling pale-aqua spirit flames, luminous celadon frost-gusts, and drifting spectral lantern orbs; "
            "Frame 11: ghostly cyan-white spirit-lantern wisps stretching into delicate trailing soul-flame ribbons as the chill vortex unwinds; "
            "Frame 12: dispersing translucent pale-jade chill wisps and softly fading icy-white spirit sparks."
        ),
        row4_frames=(
            "Frame 13: scattered dimming cyan-white ghost-flame motes and faint pale-jade mist threads on #000000; "
            "Frame 14: sparse tiny ghostly pale-aqua embers floating upward on #000000; "
            "Frame 15: a few barely visible faint jade-white pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying cyan-white pinpoints."
        ),
        palette_notes=(
            "Haunting colorless-jade, translucent ghostly pale-celadon mist, luminous cyan-white spirit-lantern "
            "ghost-fire cores, eerie Song-Ming ink-wash yin-wind brushwork on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_kim_loi_ton",
        kind="flipbook",
        boss_id="tk_kim_loi_ton",
        display_name="Tử Kim Lôi Tôn",
        short_label="07. Tu Kim Loi Ton (Imperial Purple-Gold Sovereign Thunder)",
        subject_prompt=(
            "Imperial purple-gold sovereign thunderbolt descending through a celestial Daoist "
            "crown-ring in majestic royal thunder shockwaves."
        ),
        row1_frames=(
            "Frame 1: tiny regal purple-gold thunder glint near upper center on pure #000000; "
            "Frame 2: ornate glowing golden-purple celestial Daoist crown-ring igniting horizontally near upper center; "
            "Frame 3: majestic circular purple-gold Daoist crown-halo flaring brightly with abstract cloud-notches as royal lightning gathers inside it; "
            "Frame 4: towering imperial purple-gold sovereign thunderbolt spear piercing straight down through the center of the celestial crown-ring."
        ),
        row2_frames=(
            "Frame 5: colossal royal purple-and-gold thunderbolt surging vertically downward through the spinning gilded crown-ring with regal forked lightning; "
            "Frame 6: sovereign purple-gold thunder pillar slamming into lower center while a radiant royal-purple and antique-gold shock-ring ignites; "
            "Frame 7: imperial thunderbolt blazing at monumental scale, linking the overhead golden crown-ring to an expanding majestic thunder shockwave below; "
            "Frame 8: thundering royal detonation radiating blinding white-gold and amethyst-violet lightning arcs outward from the sovereign strike."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — majestic imperial purple-gold sovereign thunderbolt roaring through the luminous celestial Daoist crown-ring into massive concentric royal purple-and-gold thunder shockwaves; "
            "Frame 10: PEAK CLIMAX — dazzling royal amethyst and burnished-gold lightning storm expanding in stately concentric thunder-rings and soaring golden sparks; "
            "Frame 11: sovereign thunder pillar splintering into regal purple-gold plasma ribbons as the celestial crown-ring dissolves into golden arcs; "
            "Frame 12: dispersing royal violet lightning filaments and shimmering antique-gold spark showers."
        ),
        row4_frames=(
            "Frame 13: scattered dimming royal-purple static arcs and warm antique-gold sparks on #000000; "
            "Frame 14: sparse tiny pale-gold and amethyst dust specks drifting gently on #000000; "
            "Frame 15: a few barely visible faint purple-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying golden-violet pinpoints."
        ),
        palette_notes=(
            "Majestic imperial purple-amethyst, rich burnished sovereign antique-gold, blinding white-gold "
            "lightning core, dignified Song-Ming celestial Daoist crown-ring ornament (ZERO text) on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_cuu_tieu_hinh",
        kind="flipbook",
        boss_id="tk_cuu_tieu_hinh",
        display_name="Cửu Tiêu Thiết Hình",
        short_label="08. Cuu Tieu Thiet Hinh (Ninth-Heaven Iron-Thunder Execution)",
        subject_prompt=(
            "Cold silver-violet Ninth-Heaven iron-thunder execution halberds and guillotine "
            "lightning arcs slamming downward in razor cross-slashes."
        ),
        row1_frames=(
            "Frame 1: tiny cold steel-silver lightning glint near upper center on pure #000000; "
            "Frame 2: razor-sharp cold silver-violet lightning flash parting like a thin sky-slit at upper center; "
            "Frame 3: twin menacing luminous iron-thunder execution halberd-blades condensing diagonally from cold silver-violet lightning; "
            "Frame 4: towering jagged silver-violet iron-thunder halberds and sweeping guillotine lightning crescents poised to drop."
        ),
        row2_frames=(
            "Frame 5: twin iron-thunder execution halberds plunging steeply downward in violent opposing diagonal paths trailing cold violet sparks; "
            "Frame 6: razor-sharp guillotine lightning crescent slamming straight down across center with blinding steel-white blade edge; "
            "Frame 7: twin silver-violet execution halberds and guillotine lightning arcs intersecting at center in a lethal glowing X cross-slash; "
            "Frame 8: searing steel-violet execution shockwave bursting radially from the razor cross-slash with flying iron-thunder shards."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — colossal blinding cold silver-violet cross-slash of Ninth-Heaven iron-thunder halberds and razor guillotine lightning arcs detonating with steel-white sparks; "
            "Frame 10: PEAK CLIMAX — furious lattice of crisscrossing razor silver-violet execution slashes, snapping cold electric arcs, and metallic sparks; "
            "Frame 11: iron-thunder halberd energy fracturing into flying razor silver-steel splinters and fading violet lightning whips; "
            "Frame 12: dispersing cold silver-lilac slash wisps and glittering metallic electric sparks."
        ),
        row4_frames=(
            "Frame 13: scattered dimming steel-silver sparks and thin cold violet static threads on #000000; "
            "Frame 14: sparse tiny pale silver-blue metallic dust specks drifting on #000000; "
            "Frame 15: a few barely visible faint silver-violet pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying cold-silver pinpoints."
        ),
        palette_notes=(
            "Cold honed steel-silver, sharp icy-violet lightning arcs, blinding platinum-white guillotine "
            "blade edges, severe Song-Ming martial execution brushwork on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_huyen_nhac_loi",
        kind="flipbook",
        boss_id="tk_huyen_nhac_loi",
        display_name="Huyền Nhạc Trấn Kiếp",
        short_label="09. Huyen Nhac Tran Kiep (Obsidian-Gold Mountain-Thunder Seal)",
        subject_prompt=(
            "Heavy obsidian-gold mountain-weight earth-thunder seal slamming from above with "
            "glowing seismic fault-cracks and concentric golden shock-rings."
        ),
        row1_frames=(
            "Frame 1: tiny heavy amber-gold earth-thunder spark near upper center on pure #000000; "
            "Frame 2: dark basalt-obsidian mountain-seal outline rim-lit in blazing amber-gold condensing high above center; "
            "Frame 3: massive geometric mountain-weight obsidian-and-gold Daoist seal block (purely abstract mountain-peak silhouette & glowing gold veins, ZERO text) descending heavily with earth-lightning; "
            "Frame 4: monumental obsidian-gold mountain-thunder seal plummeting down with roaring golden atmospheric pressure rings."
        ),
        row2_frames=(
            "Frame 5: colossal mountain-weight earth-thunder seal slamming heavily onto lower center in a blinding golden seismic flash; "
            "Frame 6: jagged glowing molten-gold seismic fault-cracks splitting outward across the impact plane beneath the crushing obsidian-gold seal; "
            "Frame 7: towering heavy mountain-thunder seal locking down with crackling golden-ochre earth lightning and surging tectonic shock-rings; "
            "Frame 8: cataclysmic seismic detonation radiating thick burnished-gold shock-rings, glowing fault-lines, and flying obsidian-gold rock shards."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — heavy obsidian-gold mountain-weight earth-thunder seal blazing amid dramatic jagged golden seismic fault-cracks, roaring concentric golden shock-rings, and erupting earth-thunder arcs; "
            "Frame 10: PEAK CLIMAX — thunderous expanding golden-amber tectonic shockwaves and molten-veined basalt shards radiating powerfully outward; "
            "Frame 11: crushing mountain-seal breaking apart into glowing ochre-gold dust rings, floating basalt embers, and fading earth-lightning; "
            "Frame 12: dispersing warm amber-gold seismic shock-arcs and swirling luminous golden mineral dust."
        ),
        row4_frames=(
            "Frame 13: scattered dimming antique-gold rock embers and faint amber dust wisps on #000000; "
            "Frame 14: sparse tiny warm ochre-gold grit specks settling gently on #000000; "
            "Frame 15: a few barely visible faint golden-amber pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying golden pinpoints."
        ),
        palette_notes=(
            "Heavy obsidian-charcoal mountain silhouette sharply rim-lit in blazing molten antique-gold, "
            "warm ochre-amber seismic cracks, incandescent white-gold earth-thunder arcs on pure #000000. ZERO text."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_thien_hoa_kiem",
        kind="flipbook",
        boss_id="tk_thien_hoa_kiem",
        display_name="Thiên Hỏa Lô Kiếp",
        short_label="10. Thien Hoa Lo Kiep (Scarlet Heavenly Alchemical Kiln)",
        subject_prompt=(
            "Scarlet fire-lightning enclosing in a blazing heavenly alchemical kiln vortex with "
            "glowing Dao-furnace seal rings erupting outward."
        ),
        row1_frames=(
            "Frame 1: tiny crackling scarlet fire-lightning spark at center on pure #000000; "
            "Frame 2: glowing circular scarlet-gold Dao-furnace ring igniting horizontally with crackling fire-sparks; "
            "Frame 3: twin stacked glowing crimson-gold alchemical kiln seal rings (purely abstract geometric notches, ZERO text) rising around a swirling fire-lightning column; "
            "Frame 4: blazing scarlet fire-lightning vortex enclosing the center like a towering translucent heavenly alchemy furnace."
        ),
        row2_frames=(
            "Frame 5: scarlet-vermilion fire-lightning arcs spiraling furiously around three concentric glowing Dao-furnace seal rings; "
            "Frame 6: heavenly kiln vortex tightening and heating to blinding scarlet-white incandescence with snapping plasma flame bolts; "
            "Frame 7: over-pressurized alchemical kiln blazing intensely as glowing golden-scarlet furnace seal rings expand and fracture with fire-lightning; "
            "Frame 8: violent kiln eruption blasting glowing scarlet-gold furnace seal rings and jagged fire-lightning bolts radially outward."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — blazing scarlet fire-lightning heavenly alchemical kiln exploding outward with radiant concentric Dao-furnace seal rings, roaring vermilion vortex flames, and white-gold lightning forks; "
            "Frame 10: PEAK CLIMAX — searing radial fire-thunder shockwave bursting through shattered glowing crimson-gold furnace rings with dense flying sparks; "
            "Frame 11: scarlet kiln vortex unraveling into curling incandescent flame-lightning ribbons and glowing broken ring arcs; "
            "Frame 12: dispersing bright crimson-orange fire-static arcs and drifting golden furnace embers."
        ),
        row4_frames=(
            "Frame 13: scattered dimming scarlet embers and faint orange-gold lightning crackles on #000000; "
            "Frame 14: sparse tiny glowing vermilion-gold dust specks drifting gently on #000000; "
            "Frame 15: a few barely visible faint scarlet-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying scarlet pinpoints."
        ),
        palette_notes=(
            "Intense scarlet-crimson fire-lightning, blazing vermilion alchemical flames, incandescent "
            "white-gold furnace-ring highlights, abstract geometric Dao-furnace rings ONLY (ZERO text) on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_huyen_bang_loi",
        kind="flipbook",
        boss_id="tk_huyen_bang_loi",
        display_name="Huyền Âm Băng Lôi",
        short_label="11. Huyen Am Bang Loi (Deep-Blue Yin Glacial Lightning)",
        subject_prompt=(
            "Deep-blue yin lightning freezing mid-strike into jagged crystalline glacier spears "
            "and shattering in glittering sapphire frost stars."
        ),
        row1_frames=(
            "Frame 1: tiny cold sapphire-blue spark near upper center on pure #000000; "
            "Frame 2: sharp deep-blue yin lightning bolt snapping downward from upper center with icy pale-cyan halo; "
            "Frame 3: jagged cobalt-sapphire lightning strike branching sharply while freezing mid-air into angular translucent ice facets; "
            "Frame 4: descending deep-blue thunderbolt crystallizing solid mid-strike into a cluster of razor-sharp glacier-sapphire ice spears."
        ),
        row2_frames=(
            "Frame 5: towering jagged crystalline glacier-blue ice spears plunging downward wrapped in crackling sapphire-cyan yin lightning; "
            "Frame 6: crystalline ice-thunder spears slamming into center with a freezing white-blue shock-ring and sprouting sharp frost-crystal spikes; "
            "Frame 7: monumental deep-sapphire crystalline glacier spear cluster locked at center radiating blinding icy-cyan frost-star fractures; "
            "Frame 8: brittle catastrophic shatter flash turning the frozen yin-lightning spears into white-hot crystalline fracture veins."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — jagged deep-blue crystalline glacier spears violently shattering outward into a dazzling burst of glittering sapphire frost stars, diamond ice shards, and snapping cobalt yin-lightning; "
            "Frame 10: PEAK CLIMAX — explosive radial storm of razor-faceted sapphire-cyan ice crystals, sparkling frost stars, and cold electric arcs; "
            "Frame 11: glittering blue-white frost shards and frozen lightning splinters scattering into swirling icy vapor; "
            "Frame 12: dispersing shimmering sapphire crystal dust and pale glacial-cyan frost glints."
        ),
        row4_frames=(
            "Frame 13: scattered dimming sapphire frost stars and tiny icy-cyan crystal flecks on #000000; "
            "Frame 14: sparse tiny pale glacier-blue sparkles drifting gently on #000000; "
            "Frame 15: a few barely visible faint ice-blue pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying sapphire pinpoints."
        ),
        palette_notes=(
            "Deep royal sapphire-blue yin lightning, razor-sharp crystalline glacier-cyan ice facets, "
            "incandescent diamond-white frost-star glints, crisp Song-Ming painterly ice-thunder brushwork on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_ngu_hanh_loi",
        kind="flipbook",
        boss_id="tk_ngu_hanh_loi",
        display_name="Ngũ Hành Hợp Lôi",
        short_label="12. Ngu Hanh Hop Loi (Five-Elements Braided Lightning)",
        subject_prompt=(
            "Five braided lightning strands (Gold, Emerald, Sapphire, Crimson, Amber) spiraling "
            "down into a radiant prismatic Five-Elements Dao explosion."
        ),
        row1_frames=(
            "Frame 1: tiny luminous white-prismatic spark near upper center on pure #000000; "
            "Frame 2: five slender glowing electric threads in Gold, Emerald, Sapphire, Crimson, and Amber igniting around upper center; "
            "Frame 3: five vivid lightning strands (Metal-Gold, Wood-Emerald, Water-Sapphire, Fire-Crimson, Earth-Amber) beginning to braid into a descending helical vortex; "
            "Frame 4: tightly braided five-color lightning helix spiraling dramatically downward toward center."
        ),
        row2_frames=(
            "Frame 5: five-element braided lightning column accelerating downward with crackling multicolored forks flying from the helix; "
            "Frame 6: braided Gold, Emerald, Sapphire, Crimson, and Amber thunderbolt striking center and igniting a pentagonal prismatic energy ring; "
            "Frame 7: radiant five-element vortex converging at dazzling incandescent white-prismatic core surrounded by five swirling elemental lightning arcs; "
            "Frame 8: explosive Five-Elements Dao convergence flashing brilliantly outward in five symmetrical elemental lightning waves."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — radiant prismatic Five-Elements Dao explosion erupting from the braided Gold, Emerald, Sapphire, Crimson, and Amber lightning vortex with dazzling multicolored shock-rings and sparks; "
            "Frame 10: PEAK CLIMAX — magnificent five-hued elemental lightning starburst swirling outward in harmonized Gold, Emerald, Sapphire, Crimson, and Amber arcs; "
            "Frame 11: five braided lightning strands unweaving into graceful luminous multicolored ribbons and sparkling elemental motes; "
            "Frame 12: dispersing soft prismatic trails of fading Gold, Emerald, Sapphire, Crimson, and Amber sparks."
        ),
        row4_frames=(
            "Frame 13: scattered dimming five-color elemental sparks drifting gracefully on #000000; "
            "Frame 14: sparse tiny multicolored stardust specks fading softly on #000000; "
            "Frame 15: a few barely visible faint prismatic spark pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying white-gold pinpoints."
        ),
        palette_notes=(
            "Harmonious Song-Ming Five-Elements palette: radiant Metal-Gold, Jade-Emerald, Water-Sapphire, "
            "Fire-Crimson, and Earth-Amber braided around a blinding white-hot Dao lightning core on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_tam_ma_loi_anh",
        kind="flipbook",
        boss_id="tk_tam_ma_loi_anh",
        display_name="Tâm Ma Kính Ảnh",
        short_label="13. Tam Ma Kinh Anh (Celestial Lightning Mirror)",
        subject_prompt=(
            "Radiant silver-indigo celestial mirror of lightning flashing open and shattering "
            "into dazzling soul-piercing reflection beams."
        ),
        row1_frames=(
            "Frame 1: tiny sharp silver-indigo glint dead-center on pure #000000; "
            "Frame 2: crisp vertical silver-white reflection line expanding into an ornate circular celestial Daoist mirror rim glowing in silver and deep indigo; "
            "Frame 3: radiant circular silver-indigo lightning mirror flashing wide open at center with crackling electric silver surface ripples; "
            "Frame 4: luminous celestial bronze-silver mirror surface pulsing with hypnotic indigo-white lightning rings and sharp radial glints."
        ),
        row2_frames=(
            "Frame 5: blinding silver-indigo reflection flash igniting across the celestial mirror face as hairline lightning cracks spiderweb from its center; "
            "Frame 6: cracked celestial lightning mirror firing piercing needle-thin silver-white reflection beams outward through its glowing fractures; "
            "Frame 7: radiant mirror orb trembling at maximum silver-indigo voltage, blazing with intense indigo-white light beams shooting radially; "
            "Frame 8: shattering flash as the celestial mirror of lightning splits apart into suspended glowing reflective shards and piercing soul-beams."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — radiant silver-indigo celestial lightning mirror exploding outward into dazzling soul-piercing reflection beams, sharp glittering silver mirror-shards, and electric indigo starbursts; "
            "Frame 10: PEAK CLIMAX — blinding lattice of razor-sharp silver-white light beams, flying reflective mirror fragments, and crackling indigo lightning rings; "
            "Frame 11: shattered celestial mirror shards spinning outward and dissolving into sparkling silver-indigo light streaks; "
            "Frame 12: dispersing gossamer silver reflection rays and fading indigo-lavender electric dust."
        ),
        row4_frames=(
            "Frame 13: scattered dimming silver mirror glints and faint indigo spark flecks on #000000; "
            "Frame 14: sparse tiny pale silver-blue sparkles drifting on #000000; "
            "Frame 15: a few barely visible faint silver-indigo pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying silver pinpoints."
        ),
        palette_notes=(
            "Luminous celestial mirror-silver, deep astral indigo-blue, blinding pure-white reflection beams, "
            "crisp Song-Ming painterly glass-and-lightning brushwork on pure #000000. ZERO faces inside the mirror, ZERO text."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_u_minh_than_kiep",
        kind="flipbook",
        boss_id="tk_u_minh_than_kiep",
        display_name="U Minh Đoạn Hồn Lôi",
        short_label="14. U Minh Doan Hon Loi (Nether-Void Soul-Severing Thunder)",
        subject_prompt=(
            "Soundless ash-silver and pale-cyan nether-void thunderbolt tearing open ghostly "
            "underworld fissures and severing luminous soul-wisps."
        ),
        row1_frames=(
            "Frame 1: tiny eerie ash-silver spark near upper center on pure #000000; "
            "Frame 2: silent razor-thin vertical rift of pale-cyan and ash-silver light tearing open downward; "
            "Frame 3: soundless jagged ash-silver and ghostly pale-cyan nether-void thunderbolt plunging vertically down center; "
            "Frame 4: stark eerie underworld lightning bolt slicing cleanly through center, ripping open glowing pale-cyan void fissures."
        ),
        row2_frames=(
            "Frame 5: jagged glowing underworld void-fissures branching sharply across center while eerie pale-cyan ghost-fire seeps out; "
            "Frame 6: ash-silver nether-void thunderbolt flaring coldly as ghostly cyan-silver soul-wisps are torn loose and severed by sharp arc-cuts; "
            "Frame 7: stark monochrome ash-silver lightning web and gaping pale-cyan nether-rifts ripping wide open in eerie silent radiance; "
            "Frame 8: ghostly soul-severing rupture unleashing piercing pale-cyan void-lightning arcs and shredded luminous ash-white soul-wisps."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — soundless ash-silver and pale-cyan nether-void thunderbolt exploding through jagged ghostly underworld fissures, scattering severed luminous cyan-white soul-wisps and cold ash sparks; "
            "Frame 10: PEAK CLIMAX — stark haunting starburst of ash-silver void lightning, fracturing pale-cyan nether rifts, and drifting ghostly soul-flame shreds; "
            "Frame 11: underworld void-fissures closing into thin pale-cyan lightning seams as severed ash-silver soul-wisps drift apart; "
            "Frame 12: dispersing eerie silver-ash mist wisps and dimming ghostly pale-cyan embers."
        ),
        row4_frames=(
            "Frame 13: scattered dimming ash-silver sparks and faint ghostly pale-cyan wisps on #000000; "
            "Frame 14: sparse tiny cold ash-white and pale-aqua specks fading softly on #000000; "
            "Frame 15: a few barely visible faint pale-silver pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying ash-cyan pinpoints."
        ),
        palette_notes=(
            "Stark soundless underworld palette: luminous ash-silver, ghostly pale-cyan void fissures, "
            "incandescent cold white-silver cores, eerie Song-Ming ink-wash nether-lightning brushwork on pure #000000."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_tk_nghiep_hoa_loi_kiep",
        kind="flipbook",
        boss_id="tk_nghiep_hoa_loi_kiep",
        display_name="Nghiệp Quả Thiên Lôi",
        short_label="15. Nghiep Qua Thien Loi (Karmic Retribution Thunder)",
        subject_prompt=(
            "Crimson-black karmic retribution thunderbolt crashing down through burning "
            "celestial ledger seals and snapping broken golden chains."
        ),
        row1_frames=(
            "Frame 1: tiny ominous crimson-gold ember spark near upper center on pure #000000; "
            "Frame 2: glowing antique-gold circular celestial ledger seal-ring (purely abstract ornamental ring, ZERO text) and taut golden karmic chain segments igniting at center; "
            "Frame 3: dark obsidian-crimson retribution thunderbolt gathering overhead above burning golden ledger seals and crossed luminous gold chains; "
            "Frame 4: ferocious crimson-rimmed black-core karmic thunderbolt plunging straight down toward the burning celestial seal rings."
        ),
        row2_frames=(
            "Frame 5: towering crimson-black karmic lightning bolt slamming straight through the burning golden ledger seal rings with searing scarlet flares; "
            "Frame 6: blazing crimson-scarlet retribution thunder igniting the golden chains red-hot until they strain and crack with fiery sparks; "
            "Frame 7: violent karmic judgment strike shattering the burning golden ledger seal rings and snapping the glowing gold chains in two; "
            "Frame 8: furious scarlet-gold retribution shockwave erupting outward with whipping broken golden chain links and jagged crimson lightning."
        ),
        row3_frames=(
            "Frame 9: PEAK CLIMAX — devastating crimson-black karmic retribution thunderbolt roaring downward through exploding burning celestial golden ledger seals, flying snapped golden chains, and blinding crimson-gold shockwaves; "
            "Frame 10: PEAK CLIMAX — apocalyptic karmic judgment burst of jagged blood-crimson lightning arcs, glowing shattered golden seal fragments, and whipping broken chain links; "
            "Frame 11: crimson retribution lightning and broken golden chain fragments flying outward and dissolving into burning scarlet-gold sparks; "
            "Frame 12: dispersing glowing crimson thunder-wisps and drifting antique-gold ember links."
        ),
        row4_frames=(
            "Frame 13: scattered dimming crimson-scarlet sparks and tiny golden embers on #000000; "
            "Frame 14: sparse tiny glowing blood-red and pale-gold dust specks drifting on #000000; "
            "Frame 15: a few barely visible faint crimson-gold pinpoints on #000000; "
            "Frame 16: 99% pure solid pitch-black (#000000) with two tiny dying crimson pinpoints."
        ),
        palette_notes=(
            "Dramatic karmic judgment palette: blazing blood-crimson and fiery scarlet plasma rimming "
            "dark obsidian-black lightning cores, contrasted with glowing burnished-gold broken chains "
            "and abstract ornamental celestial ledger seals (STRICTLY ZERO readable text/characters) on pure #000000."
        ),
    ),
    # ------------------------------------------------------------------
    # 3 Shared Luminous Heavenly Tribulation Props (assets/vfx/tribulation/)
    # ------------------------------------------------------------------
    TribulationVfxSpec(
        asset_id="trib_sky_vortex_halo",
        kind="prop",
        boss_id=None,
        display_name="Sky Vortex Halo",
        short_label="P1. Sky Vortex Halo (512x512 Overhead Storm-Eye)",
        subject_prompt=(
            "Strictly flat orthogonal top-down centered circular Heavenly Tribulation storm-eye "
            "Dao-vortex occupying the inner 78% of the square frame with generous empty pure #000000 "
            "margin around all four outer edges. Swirling incandescent silver-white and pale-champagne-gold "
            "Song-Ming painterly stylized storm clouds spiraling gracefully clockwise around a dramatic "
            "hollow pitch-black circular eye dead-center. Interwoven with delicate luminous concentric "
            "sacred celestial ring accents, gossamer cloud-scroll wisps (ruyi curls), and fine drifting "
            "spirit-light sparks. Pure monochrome silver-white / pale-ivory spirit-light so a shader "
            "tints cleanly to any boss's calamity color. ZERO readable characters, ZERO text, ZERO "
            "hard outer box edges."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_phase2_seal_burst",
        kind="prop",
        boss_id=None,
        display_name="Phase 2 Seal Burst",
        short_label="P2. Phase 2 Seal Burst (512x512 Awakening Crest)",
        subject_prompt=(
            "Strictly flat orthogonal centered circular radiant heaven-splitting Daoist awakening "
            "seal-crest occupying the inner 80% of the square frame with generous empty pure #000000 "
            "margin on all four outer edges (for Phase 1 -> Phase 2 boss transformation). Features "
            "dramatic concentric fracturing/broken celestial sky-seal rings (purely abstract geometric "
            "notches and Daoist cloud-scroll ornament — STRICTLY ZERO readable characters or text), "
            "razor-sharp radiating calligraphic brush-light needles and starburst rays, and swirling "
            "luminous celestial cloud tendrils bursting symmetrically outward from a blinding white-hot "
            "center. Rendered in incandescent pure-white and ivory-gold spirit-light on pure #000000 "
            "so shaders can tint it cleanly."
        ),
    ),
    TribulationVfxSpec(
        asset_id="trib_heaven_bolt_pillar",
        kind="prop",
        boss_id=None,
        display_name="Heaven Bolt Pillar",
        short_label="P3. Heaven Bolt Pillar (512x512 Sky-to-Earth Column)",
        subject_prompt=(
            "Single towering vertical sky-to-earth Heavenly Tribulation lightning column aligned "
            "strictly along the vertical centerline (x = 50%), spanning from near the top (y = 9%) "
            "down to near the bottom (y = 91%) with softly tapered luminous incandescent tips at both "
            "top and bottom, leaving wide completely empty pure #000000 pitch-black margin on the left "
            "and right sides (outer 22% left/right completely solid black) and clean black margin at top "
            "and bottom edges. A jagged, roaring incandescent pure-white and silver-ivory thunderbolt "
            "core running straight vertically down the center, wrapped in crackling luminous electric "
            "filaments, sharp side lightning forks, and delicate wispy luminous cloud-sparks. Monochrome "
            "incandescent white-silver spirit-light so a shader tints cleanly to any boss color. "
            "ZERO ground plane, ZERO horizon, ZERO framing clouds touching the image borders, ZERO text."
        ),
    ),
)


def load_boss_catalog() -> dict[str, dict[str, Any]]:
    """Read assets/data/tribulation_bosses.json (read-only) to verify boss metadata."""
    if not BOSSES_JSON_PATH.exists():
        return {}
    doc = json.loads(BOSSES_JSON_PATH.read_text(encoding="utf-8"))
    out: dict[str, dict[str, Any]] = {}
    for entry in doc.get("bosses", []):
        bid = entry.get("id")
        if isinstance(bid, str) and bid:
            out[bid] = entry
    return out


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


def build_prompt(spec: TribulationVfxSpec, boss_catalog: dict[str, dict[str, Any]]) -> str:
    """Assemble the complete OpenAI generation prompt for one tribulation VFX asset."""
    if spec.kind == "prop":
        return f"{PROP_HEADER}\n\nSUBJECT MOTIF ({spec.display_name}):\n{spec.subject_prompt}"

    lore_snippet = ""
    if spec.boss_id and spec.boss_id in boss_catalog:
        boss_rec = boss_catalog[spec.boss_id]
        lore = str(boss_rec.get("lore", "")).strip()
        purity = (boss_rec.get("build") or {}).get("purity") or {}
        elements_txt = ", ".join(str(k) for k in purity.keys())
        if lore:
            lore_snippet = (
                f"\nLORE CONTEXT ({spec.display_name}, elements: {elements_txt}): {lore}"
            )

    return (
        f"{FLIPBOOK_HEADER}\n\n"
        f"EFFECT SUBJECT ({spec.display_name}): {spec.subject_prompt}"
        f"{lore_snippet}\n\n"
        f"ROW 1 (top row, left to right, Frames 1-4): {spec.row1_frames}\n"
        f"ROW 2 (second row, left to right, Frames 5-8): {spec.row2_frames}\n"
        f"ROW 3 (third row, left to right, Frames 9-12): {spec.row3_frames}\n"
        f"ROW 4 (bottom row, left to right, Frames 13-16): {spec.row4_frames}\n\n"
        f"PALETTE & STYLE: {spec.palette_notes}"
    )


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
    spec: TribulationVfxSpec,
    boss_catalog: dict[str, dict[str, Any]],
    api_key: str,
    model_name: str,
    quality: str,
    max_api_attempts: int = 8,
) -> tuple[bytes, str]:
    """Call OpenAI images/generations with model-rejection fallback and transient backoff."""
    prompt = build_prompt(spec, boss_catalog)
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
    """Subtract dark noise pedestal `max(0, px - floor)` and rescale cleanly to [0, 255]."""
    scale = 255.0 / (255.0 - floor)
    return np.clip((arr - floor) * scale, 0.0, 255.0)


def _build_edge_feather_mask(
    height: int,
    width: int,
    frac: float = EDGE_FEATHER_FRAC,
    zero_margin: float = 4.0,
) -> np.ndarray:
    """Build smooth 2D edge feather mask with hard-zero outermost margin for guaranteed 0 borders."""
    fx = max(zero_margin + 1.0, width * frac)
    fy = max(zero_margin + 1.0, height * frac)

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
            cell = arr_u8[y0:y1, x0:x1, :]
            val = _measure_outer_border_rgb(cell)
            if val > worst:
                worst = val
    return worst


def postprocess_flipbook_4x4(raw_img: Image.Image) -> tuple[Image.Image, dict[str, Any]]:
    """Deterministically clean a 4x4 flipbook into 1024x1024 RGB on pure #000000.

    - Resizes raw 1:1 image to 1024x1024 via LANCZOS.
    - Applies black-floor pedestal `max(0, px - 8)` rescaled cleanly.
    - Applies per-cell 6% edge feathering (with 4px hard-zero perimeter per cell) so every
      outer and inter-cell border hits pure #000000 with zero quad seams under BLEND_MODE_ADD.
    """
    src = raw_img.convert("RGB")
    resized = src.resize((FLIPBOOK_SIZE, FLIPBOOK_SIZE), Image.Resampling.LANCZOS)
    arr = np.asarray(resized, dtype=np.float32)
    cleaned = _clean_black_pedestal(arr, PEDESTAL_FLOOR)

    cell_mask = _build_edge_feather_mask(
        CELL_SIZE,
        CELL_SIZE,
        frac=EDGE_FEATHER_FRAC,
        zero_margin=FLIPBOOK_CELL_ZERO_PX,
    )
    out = np.zeros_like(cleaned, dtype=np.float32)
    frame_means: list[float] = []

    for r in range(GRID_ROWS):
        y0 = r * CELL_SIZE
        y1 = y0 + CELL_SIZE
        for c in range(GRID_COLS):
            x0 = c * CELL_SIZE
            x1 = x0 + CELL_SIZE
            cell = cleaned[y0:y1, x0:x1, :] * cell_mask[:, :, None]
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


def postprocess_shared_prop(raw_img: Image.Image) -> tuple[Image.Image, dict[str, Any]]:
    """Deterministically clean a shared tribulation prop into 512x512 RGB on pure #000000.

    - Resizes raw 1:1 image to 512x512 via LANCZOS.
    - Applies black-floor pedestal `max(0, px - 8)` rescaled cleanly.
    - Applies smooth 6% outer edge feathering (with 6px hard-zero perimeter) -> guaranteed 0 border.
    """
    src = raw_img.convert("RGB")
    resized = src.resize((PROP_SIZE, PROP_SIZE), Image.Resampling.LANCZOS)
    arr = np.asarray(resized, dtype=np.float32)
    cleaned = _clean_black_pedestal(arr, PEDESTAL_FLOOR)
    mask = _build_edge_feather_mask(
        PROP_SIZE,
        PROP_SIZE,
        frac=EDGE_FEATHER_FRAC,
        zero_margin=PROP_OUTER_ZERO_PX,
    )
    feathered = cleaned * mask[:, :, None]
    out_u8 = np.clip(np.rint(feathered), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")
    metrics = {
        "src_size": [src.width, src.height],
        "max_outer_border_rgb": _measure_outer_border_rgb(out_u8),
        "max_cell_border_rgb": _measure_outer_border_rgb(out_u8),
        "mean_luma": round(float(_rgb_to_luma(feathered).mean()), 2),
    }
    return final_img, metrics


def measure_saved_webp(path: Path, is_flipbook: bool) -> dict[str, Any]:
    """Read back a saved WebP file and measure actual dimensions and border RGB stats."""
    img = Image.open(path).convert("RGB")
    arr = np.asarray(img, dtype=np.uint8)
    outer_b = _measure_outer_border_rgb(arr)
    cell_b = _measure_flipbook_cell_border_rgb(arr) if is_flipbook else outer_b
    return {
        "width": img.width,
        "height": img.height,
        "size_kb": round(path.stat().st_size / 1024.0, 2),
        "max_outer_border_rgb": outer_b,
        "max_cell_border_rgb": cell_b,
        "mean_luma": round(float(_rgb_to_luma(arr.astype(np.float32)).mean()), 2),
    }


def process_one(
    spec: TribulationVfxSpec,
    boss_catalog: dict[str, dict[str, Any]],
    api_key: str,
    model_name: str,
    quality: str,
    skip_existing: bool = False,
    from_raw_only: bool = False,
) -> dict[str, Any]:
    """Generate (or reuse raw), postprocess deterministically, and save one WebP asset."""
    spec.output_path.parent.mkdir(parents=True, exist_ok=True)
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    is_flipbook = spec.kind == "flipbook"

    if skip_existing and spec.output_path.exists() and not from_raw_only:
        saved_stats = measure_saved_webp(spec.output_path, is_flipbook=is_flipbook)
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
            boss_catalog=boss_catalog,
            api_key=api_key,
            model_name=model_name,
            quality=quality,
        )
        raw_img = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
        # Fair / Non-Blocking policy: preserve every raw generated PNG cleanly.
        raw_img.save(spec.raw_path, format="PNG")

    if is_flipbook:
        final_img, pp_metrics = postprocess_flipbook_4x4(raw_img)
        webp_q = WEBP_QUALITY_FLIPBOOK
    else:
        final_img, pp_metrics = postprocess_shared_prop(raw_img)
        webp_q = WEBP_QUALITY_PROP

    # Prefer method=6 for best compression; if VP8's lossy loop-filter introduces a +/-1
    # rounding speck on the 1px outer border, fall back across methods to guarantee outB=0.
    best_bytes: bytes | None = None
    best_outer = 999
    for meth in (6, 4, 2, 0):
        buf = io.BytesIO()
        final_img.save(buf, format="WEBP", quality=webp_q, method=meth)
        data = buf.getvalue()
        dec = np.asarray(Image.open(io.BytesIO(data)).convert("RGB"), dtype=np.uint8)
        ob = _measure_outer_border_rgb(dec)
        if ob < best_outer:
            best_outer = ob
            best_bytes = data
        if ob == 0:
            break
    assert best_bytes is not None
    spec.output_path.write_bytes(best_bytes)
    saved_stats = measure_saved_webp(spec.output_path, is_flipbook=is_flipbook)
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


def build_keyframe_and_props_contact_sheet(
    specs: tuple[TribulationVfxSpec, ...] = ASSETS_18,
    out_path: Path = CONTACT_KEYFRAMES_PATH,
) -> Path:
    """Build `tribulation_vfx_contact.png`: frames 5, 9, 12 of all 15 bosses + 3 full props."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    flip_specs = [s for s in specs if s.kind == "flipbook"]
    prop_specs = [s for s in specs if s.kind == "prop"]

    font_title, font_label, font_sub = _load_fonts()

    # Layout: 3 columns x 5 rows of boss keyframe strips (each strip = 3 tiles of 144x144 -> 432x144)
    # Plus bottom row of 3 large prop tiles (each 256x256 centered inside a 432-wide column).
    cols = 3
    boss_rows = 5
    kf_size = 144
    strip_w = kf_size * 3  # 432
    strip_h = kf_size      # 144
    label_h = 34
    gap_x = 20
    gap_y = 18
    pad = 24
    title_h = 48
    prop_section_header_h = 34
    prop_tile_size = 256

    canvas_w = pad * 2 + cols * strip_w + (cols - 1) * gap_x
    boss_block_h = boss_rows * (label_h + strip_h) + (boss_rows - 1) * gap_y
    prop_block_h = prop_section_header_h + label_h + prop_tile_size
    canvas_h = title_h + pad + boss_block_h + 26 + prop_block_h + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (0, 0, 0))
    draw = ImageDraw.Draw(sheet)

    draw.text(
        (pad, 14),
        "Act XI Heavenly Tribulation VFX — 15 Boss Flipbook Keyframes (F5 | F9 | F12) + 3 Shared Props (OpenAI)",
        fill=(255, 255, 255),
        font=font_title,
    )

    for idx, spec in enumerate(flip_specs):
        r, c = divmod(idx, cols)
        x = pad + c * (strip_w + gap_x)
        y_label = title_h + pad + r * (label_h + strip_h + gap_y)
        y_strip = y_label + label_h

        draw.text((x, y_label), f"{idx + 1:02d}. {spec.asset_id}", fill=(255, 255, 255), font=font_label)
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path, is_flipbook=True)
            meta = (
                f"{st['width']}x{st['height']} {st['size_kb']:.0f}KB "
                f"outB={st['max_outer_border_rgb']} cellB={st['max_cell_border_rgb']}"
            )
            draw.text((x, y_label + 17), meta, fill=(170, 190, 212), font=font_sub)

            for k_idx, fnum in enumerate((5, 9, 12)):
                cell = _extract_cell_image(img, fnum).resize((kf_size, kf_size), Image.Resampling.LANCZOS)
                kx = x + k_idx * kf_size
                sheet.paste(cell, (kx, y_strip))
                draw.rectangle([kx, y_strip, kx + kf_size - 1, y_strip + kf_size - 1], outline=(48, 52, 60), width=1)
                draw.text((kx + 4, y_strip + 3), f"F{fnum}", fill=(160, 175, 195), font=font_sub)
        else:
            draw.rectangle([x, y_strip, x + strip_w - 1, y_strip + strip_h - 1], fill=(38, 12, 12), outline=(180, 60, 60))
            draw.text((x + 12, y_strip + strip_h // 2 - 8), "MISSING", fill=(255, 120, 120), font=font_label)

    # Bottom section: 3 Shared Luminous Props
    prop_y0 = title_h + pad + boss_block_h + 26
    draw.line([(pad, prop_y0 - 12), (canvas_w - pad, prop_y0 - 12)], fill=(65, 70, 82), width=1)
    draw.text(
        (pad, prop_y0),
        "Shared Luminous Heavenly Tribulation Props (512x512 RGB WebP q=92, 6% outer edge feather)",
        fill=(245, 232, 196),
        font=font_label,
    )

    for idx, spec in enumerate(prop_specs):
        x_col = pad + idx * (strip_w + gap_x)
        y_label = prop_y0 + prop_section_header_h
        y_tile = y_label + label_h
        x_tile = x_col + (strip_w - prop_tile_size) // 2

        draw.text((x_col, y_label), f"P{idx + 1}. {spec.asset_id}.webp", fill=(255, 255, 255), font=font_label)
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path, is_flipbook=False)
            meta = f"{st['width']}x{st['height']} {st['size_kb']:.1f}KB borderRGB={st['max_outer_border_rgb']} luma={st['mean_luma']:.1f}"
            draw.text((x_col, y_label + 17), meta, fill=(170, 190, 212), font=font_sub)
            scaled = img.resize((prop_tile_size, prop_tile_size), Image.Resampling.LANCZOS)
            sheet.paste(scaled, (x_tile, y_tile))
            draw.rectangle(
                [x_tile - 1, y_tile - 1, x_tile + prop_tile_size, y_tile + prop_tile_size],
                outline=(62, 68, 80),
                width=1,
            )
        else:
            draw.rectangle(
                [x_tile, y_tile, x_tile + prop_tile_size - 1, y_tile + prop_tile_size - 1],
                fill=(38, 12, 12),
                outline=(180, 60, 60),
            )
            draw.text((x_tile + 12, y_tile + prop_tile_size // 2 - 8), "MISSING", fill=(255, 120, 120), font=font_label)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def build_full_flipbooks_contact_sheet(
    specs: tuple[TribulationVfxSpec, ...] = ASSETS_18,
    out_path: Path = CONTACT_FULL_SHEETS_PATH,
) -> Path:
    """Build `tribulation_flipbooks_full_contact.png`: 5x3 thumbnail grid of all 15 full 4x4 sheets."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    flip_specs = [s for s in specs if s.kind == "flipbook"]
    font_title, font_label, font_sub = _load_fonts()

    cols = 5
    rows = 3
    tile_size = 320
    label_h = 34
    gap_x = 18
    gap_y = 18
    pad = 24
    title_h = 46

    canvas_w = pad * 2 + cols * tile_size + (cols - 1) * gap_x
    canvas_h = title_h + pad + rows * (label_h + tile_size) + (rows - 1) * gap_y + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (0, 0, 0))
    draw = ImageDraw.Draw(sheet)

    draw.text(
        (pad, 14),
        "Act XI Heavenly Tribulation — All 15 Full 4x4 Flipbook Sheets (1024x1024 RGB WebP, Zero Gridlines / Zero Text Check)",
        fill=(255, 255, 255),
        font=font_title,
    )

    for idx, spec in enumerate(flip_specs):
        r, c = divmod(idx, cols)
        x = pad + c * (tile_size + gap_x)
        y_label = title_h + pad + r * (label_h + tile_size + gap_y)
        y_tile = y_label + label_h

        draw.text((x, y_label), f"{idx + 1:02d}. {spec.asset_id}", fill=(255, 255, 255), font=font_label)
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path, is_flipbook=True)
            meta = f"{st['width']}x{st['height']} {st['size_kb']:.0f}KB outB={st['max_outer_border_rgb']} cellB={st['max_cell_border_rgb']}"
            draw.text((x, y_label + 17), meta, fill=(170, 190, 212), font=font_sub)
            thumb = img.resize((tile_size, tile_size), Image.Resampling.LANCZOS)
            sheet.paste(thumb, (x, y_tile))
            draw.rectangle([x - 1, y_tile - 1, x + tile_size, y_tile + tile_size], outline=(58, 64, 76), width=1)
        else:
            draw.rectangle([x, y_tile, x + tile_size - 1, y_tile + tile_size - 1], fill=(38, 12, 12), outline=(180, 60, 60))
            draw.text((x + 12, y_tile + tile_size // 2 - 8), "MISSING", fill=(255, 120, 120), font=font_label)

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
        description="Generate 18 Heavenly Tribulation VFX assets (15 boss flipbooks + 3 shared props) via OpenAI ONLY."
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
        help="Skip API calls and rebuild both contact sheets + border audit.",
    )
    parser.add_argument(
        "--reprocess-raw",
        action="store_true",
        help="Re-run deterministic post-processing from cached raw PNGs without API calls.",
    )
    args = parser.parse_args()

    boss_catalog = load_boss_catalog()
    known_ids = {s.asset_id for s in ASSETS_18}

    if args.contact_only:
        p1 = build_keyframe_and_props_contact_sheet(ASSETS_18, CONTACT_KEYFRAMES_PATH)
        p2 = build_full_flipbooks_contact_sheet(ASSETS_18, CONTACT_FULL_SHEETS_PATH)
        print(f"Contact sheet 1 written: {p1}", flush=True)
        print(f"Contact sheet 2 written: {p2}", flush=True)
        for spec in ASSETS_18:
            if spec.output_path.exists():
                st = measure_saved_webp(spec.output_path, is_flipbook=(spec.kind == "flipbook"))
                print(
                    f"  [OK] {spec.asset_id:28s} | {st['width']:4d}x{st['height']:<4d} | "
                    f"{st['size_kb']:6.2f} KB | outB={st['max_outer_border_rgb']:3d} | "
                    f"cellB={st['max_cell_border_rgb']:3d} | luma={st['mean_luma']:5.2f}",
                    flush=True,
                )
            else:
                print(f"  [MISSING] {spec.asset_id}", flush=True)
        return 0

    only_ids = _parse_id_list(args.only)
    unknown = sorted(only_ids - known_ids)
    if unknown:
        print(f"Unknown asset ID(s): {', '.join(unknown)}", file=sys.stderr)
        return 2

    target_specs = [s for s in ASSETS_18 if not only_ids or s.asset_id in only_ids]
    from_raw_only = bool(args.reprocess_raw)

    api_key = "" if from_raw_only else read_openai_api_key()
    print(
        f"Heavenly Tribulation VFX Generator (OpenAI ONLY): {len(target_specs)}/{len(ASSETS_18)} asset(s) | "
        f"model={args.model} | quality={args.quality} | workers={args.workers} | "
        f"skip_existing={args.skip_existing} | from_raw={from_raw_only} | bosses_loaded={len(boss_catalog)}",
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
                boss_catalog,
                api_key,
                args.model,
                args.quality,
                args.skip_existing,
                from_raw_only,
            ): spec
            for spec in target_specs
        }
        for fut in concurrent.futures.as_completed(future_map):
            spec = future_map[fut]
            try:
                res = fut.result()
                results.append(res)
                print(
                    f"[{res['status'].upper():11s}] {spec.asset_id:28s} | "
                    f"model={res['model_used']} | {res['width']:4d}x{res['height']:<4d} | "
                    f"{res['size_kb']:6.2f} KB | outB={res['max_outer_border_rgb']:3d} | "
                    f"cellB={res['max_cell_border_rgb']:3d} | luma={res['mean_luma']:5.2f} | "
                    f"{res['elapsed_sec']}s",
                    flush=True,
                )
            except Exception as exc:
                errors.append((spec.asset_id, str(exc)))
                print(f"[ERROR      ] {spec.asset_id:28s} | {exc}", file=sys.stderr, flush=True)

    p1 = build_keyframe_and_props_contact_sheet(ASSETS_18, CONTACT_KEYFRAMES_PATH)
    p2 = build_full_flipbooks_contact_sheet(ASSETS_18, CONTACT_FULL_SHEETS_PATH)
    print(f"\nContact sheet 1 written: {p1}", flush=True)
    print(f"Contact sheet 2 written: {p2}", flush=True)
    print(
        f"Summary: {len(results)}/{len(target_specs)} succeeded | {len(errors)} failed",
        flush=True,
    )
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
