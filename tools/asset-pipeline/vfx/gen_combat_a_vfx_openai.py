#!/usr/bin/env python3
"""Generate 17 additive-ready Xianxia Combat A VFX assets via OpenAI Image API ONLY.

Three Combat A collections (ZERO Google / Gemini API calls):
  - Collection D — 8 Persistent Portrait Status & Debuff Auras (`assets/vfx/status_auras/`):
      OpenAI `1024x1536` -> processed `512x682` RGB WebP (`quality=93`), vertical 3:4 portrait
      perimeter aura overlay for additive blending (`BLEND_MODE_ADD`) OVER a character portrait.
      The central 55% oval (face & chest) is kept empty pure `#000000`, all luminous energy
      stays framed along the outer perimeter with generous outer black margin (`max_border_rgb == 0`).
  - Collection E — 8 Spirit Beast & Spirit Insect Companion Strike VFX (`assets/vfx/companions/`):
      OpenAI `1024x1024` -> processed `512x256` horizontal right-surging RGB WebP (`quality=92`),
      head/claws/swarm surging STRICTLY TO THE RIGHT (`->`), glowing trail fading cleanly leftward
      into pure `#000000`, adaptive black-floor pedestal cleanup + smooth edge feather (`max_border_rgb == 0`).
  - Collection F — 1 Floating Phù Bảo / Talisman Channel Seal (`assets/vfx/props/prop_phubao_channel_seal.webp`):
      OpenAI `1024x1536` -> processed `256x384` vertical RGB WebP (`quality=93`), upright luminous
      cinnabar-gold Daoist spirit-talisman silhouette with abstract geometric filigree (ZERO text),
      adaptive black-floor pedestal cleanup + smooth edge feather (`max_border_rgb == 0`).

Raw PNGs are cached under `build/vfx-sfx-staging/combat_a_raw/`.
Contact sheets are written under `build/vfx-sfx-staging/`:
  - `combat_a_auras_sheet.png`      (all 8 persistent portrait status auras)
  - `combat_a_companions_sheet.png` (all 8 companion strikes + the Phù Bảo channel seal)

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_combat_a_vfx_openai.py --plan
  python -I tools/asset-pipeline/vfx/gen_combat_a_vfx_openai.py --workers 4
  python -I tools/asset-pipeline/vfx/gen_combat_a_vfx_openai.py --only aura_burn
  python -I tools/asset-pipeline/vfx/gen_combat_a_vfx_openai.py --rebuild-only
  python -I tools/asset-pipeline/vfx/gen_combat_a_vfx_openai.py --rebuild-only --flip-h comp_tiger_fang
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
AURAS_DIR = REPO_ROOT / "assets" / "vfx" / "status_auras"
COMPANIONS_DIR = REPO_ROOT / "assets" / "vfx" / "companions"
PROPS_DIR = REPO_ROOT / "assets" / "vfx" / "props"

STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging"
RAW_DIR = STAGING_DIR / "combat_a_raw"

SHEET_AURAS_PATH = STAGING_DIR / "combat_a_auras_sheet.png"
SHEET_COMPANIONS_PATH = STAGING_DIR / "combat_a_companions_sheet.png"

OPENAI_GENERATIONS_URL = "https://api.openai.com/v1/images/generations"
OPENAI_PRIMARY_MODEL = "gpt-image-2.6-sunburst"
OPENAI_FALLBACK_MODEL = "gpt-image-2"
OPENAI_DEFAULT_QUALITY = "medium"
OPENAI_PORTRAIT_SIZE = "1024x1536"
OPENAI_SQUARE_SIZE = "1024x1024"
OPENAI_MIN_REQUEST_INTERVAL_SEC = 1.2

# Post-processing target specs
AURA_WIDTH = 512
AURA_HEIGHT = 682
AURA_WEBP_QUALITY = 93
AURA_FEATHER_FRAC = 0.06
AURA_ZERO_MARGIN_PX = 10.0
# Central 55% oval measurement semi-axes (fraction of full width / height)
AURA_CENTER_OVAL_DIAM_FRAC = 0.55

COMP_WIDTH = 512
COMP_HEIGHT = 256
COMP_WEBP_QUALITY = 92
COMP_FEATHER_FRAC = 0.08
COMP_ZERO_MARGIN_PX = 8.0

PROP_WIDTH = 256
PROP_HEIGHT = 384
PROP_WEBP_QUALITY = 93
PROP_FEATHER_FRAC = 0.08
PROP_ZERO_MARGIN_PX = 8.0

PEDESTAL_FLOOR = 8.0
LUMA_CROP_THRESHOLD = 16.0

_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0


@dataclass(frozen=True)
class CombatAVfxSpec:
    """Specification for one Combat A VFX texture."""

    stem: str
    collection: str  # "aura" | "companion" | "prop"
    label: str
    api_size: str
    motif_prompt: str

    @property
    def output_path(self) -> Path:
        if self.collection == "aura":
            return AURAS_DIR / f"{self.stem}.webp"
        if self.collection == "companion":
            return COMPANIONS_DIR / f"{self.stem}.webp"
        return PROPS_DIR / f"{self.stem}.webp"

    @property
    def raw_path(self) -> Path:
        return RAW_DIR / f"{self.stem}.png"


# ---------------------------------------------------------------------------
# Style Headers
# ---------------------------------------------------------------------------

AURA_STYLE_HEADER = (
    "Single 2D game VFX portrait-overlay sprite texture for additive shader blending "
    "(BLEND_MODE_ADD), Song-Ming Chinese Xianxia painterly Daoist spirit-energy art style. "
    "CRITICAL HOLLOW-CENTER COMPOSITION RULE: This is a vertical 3:4 portrait PERIMETER AURA "
    "overlay that will be layered directly OVER a character portrait in-game. The ENTIRE "
    "central 55% to 60% vertical oval (where the cultivator's face and chest sit) MUST BE "
    "100% COMPLETELY EMPTY, UNTOUCHED, SOLID PURE PITCH-BLACK (#000000) VOID with ZERO glow, "
    "ZERO haze, ZERO smoke, ZERO particles, and ZERO wisps crossing or clouding the center! "
    "ALL luminous visual elements (flames, wisps, crystals, spores, chains, silk ribbons, or "
    "leaves) MUST stay gracefully arranged ONLY along the OUTER perimeter ring / side edges / "
    "upper arch / bottom corners framing that large empty pitch-black central oval. "
    "CRITICAL OUTER MARGINS & ANTI-FOG RULE: Keep the ENTIRE perimeter wreath AND every bit "
    "of its glow compact inside the inner 80% width and 84% height of the canvas, leaving AT "
    "LEAST 10% completely empty uniform solid pure pitch-black (#000000) margin around ALL "
    "FOUR OUTER EDGES (left, right, top, bottom) so NO flame, crystal, ribbon, or diffuse "
    "outer bloom haze ever touches or clips against any canvas edge! STRICTLY ZERO wide "
    "cloudy outer airbrush glow or colored fog bleeding toward the left/right borders! "
    "CRITICAL LIGHTING & PURITY: Purely translucent, razor-crisp, self-illuminated Song-Ming "
    "calligraphic spirit-energy floating seamlessly in pure #000000 void. "
    "STRICT NEGATIVES: STRICTLY NO human figure, NO character, NO face, NO silhouette, NO "
    "bust/mannequin, NO solid opaque rectangular picture frame, NO hard straight UI box "
    "borders, NO grey or colored background haze, NO fog filling the center or outer margins, "
    "NO text, NO letters, NO Chinese/Vietnamese/hanzi characters, NO calligraphy words, NO "
    "numbers, NO watermarks."
)

COMPANION_STYLE_HEADER = (
    "Single 2D game VFX sprite texture for additive shader blending (BLEND_MODE_ADD), "
    "Song-Ming Chinese Xianxia painterly Daoist spirit-phantom art style. "
    "CRITICAL ORIENTATION: The entire luminous spirit-beast / spirit-insect companion strike "
    "MUST surge and lunge STRICTLY HORIZONTALLY TO THE RIGHT (toward 3 o'clock / right edge "
    "of the image), with its fierce incandescent leading head, talons, fangs, wings, or swarm "
    "tip facing strictly RIGHT and its translucent calligraphic spirit-qi wake fading "
    "smoothly horizontally to the LEFT (toward 9 o'clock) into pure pitch-blackness (#000000). "
    "CRITICAL FRAMING & ANTI-HALO-FOG RULE: Keep the ENTIRE luminous strike AND every bit of "
    "its glow COMPACT inside the central 68% horizontal width and central 42% vertical height "
    "of the square canvas, leaving AT LEAST 16% completely empty uniform solid pure "
    "pitch-black (#000000) void ahead of the leading head/beak/snout on the RIGHT, at least "
    "16% pure #000000 on the LEFT, and wide pure #000000 top and bottom margins! STRICTLY "
    "ZERO wide milky spotlight halo, ZERO cloudy diffuse airbrush fog behind or around the "
    "head, ZERO colored haze reaching the right border! "
    "CRITICAL MATERIAL & LIGHTING: Purely translucent, razor-crisp, glowing, self-illuminated "
    "Xianxia spirit-phantom energy with incandescent pure-white hot leading highlights fading "
    "into vivid signature elemental spirit-light hues, sharp Song-Ming calligraphic brushwork, "
    "and fine pinpoint sparks floating cleanly on 100% pure #000000 void. "
    "STRICT NEGATIVES: Floating completely isolated on 100% uniform solid pure pitch-black "
    "(#000000) void. STRICTLY NO opaque flat-lit cartoon cutout, NO solid dark outlines, NO "
    "background scenery or floor, NO milky/cloudy glow box touching borders, NO frame, NO "
    "grid, NO text, NO letters, NO Chinese/Vietnamese/hanzi characters, NO numbers, NO "
    "watermarks."
)

PROP_STYLE_HEADER = (
    "Single 2D game VFX floating prop sprite texture for additive shader blending "
    "(BLEND_MODE_ADD), Song-Ming Chinese Xianxia painterly Daoist spirit-energy art style. "
    "CRITICAL COMPOSITION & MARGINS: A single upright vertical floating Daoist spirit-energy "
    "talisman strip centered cleanly inside the portrait canvas with GENEROUS completely empty "
    "uniform solid pure pitch-black (#000000) margin on ALL FOUR SIDES (top, bottom, left, "
    "right) so no flame, wisp, spark, or glow ever touches the canvas edge. "
    "CRITICAL MATERIAL & LIGHTING: Purely translucent, self-illuminated incandescent spirit "
    "light floating on 100% uniform solid pure pitch-black (#000000) void with razor-crisp "
    "glowing details and delicate drifting qi wisps. "
    "STRICT NEGATIVES: STRICTLY ZERO readable Chinese, Vietnamese, Japanese, or English text, "
    "ZERO hanzi characters, ZERO calligraphy words, ZERO letters, ZERO numbers, ZERO human "
    "figures, ZERO opaque flat-lit paper cutout on grey background, ZERO background haze, "
    "ZERO rectangular canvas border, ZERO watermarks."
)


# ---------------------------------------------------------------------------
# All 17 Combat A VFX Specifications
# ---------------------------------------------------------------------------

ASSETS_17: tuple[CombatAVfxSpec, ...] = (
    # =======================================================================
    # Collection D — 8 Persistent Portrait Status & Debuff Auras (512x682 q=93)
    # =======================================================================
    CombatAVfxSpec(
        stem="aura_burn",
        collection="aura",
        label="D1. Burn Status Aura (Thieu Dot)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Hollow vertical portrait perimeter Burning Flame Aura surrounding a HUGE completely "
            "empty pure pitch-black (#000000) central oval (55-60% of the frame): licking "
            "incandescent crimson-vermilion and molten-amber flames with bright white-gold hot "
            "tips and drifting glowing fire embers rising gracefully ONLY along the bottom rim "
            "and outer left and right perimeter curves, tapering delicately near the top outer "
            "arch. The entire middle oval stays 100% pure pitch-black (#000000) with zero smoke "
            "or orange haze in the center, and generous pure black margin surrounds all 4 outer "
            "edges."
        ),
    ),
    CombatAVfxSpec(
        stem="aura_bleed",
        collection="aura",
        label="D2. Bleed Status Aura (Chay Mau)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Hollow vertical portrait perimeter Bleeding Crimson-Ink Aura surrounding a HUGE "
            "completely empty pure pitch-black (#000000) central oval (55-60% of the frame): "
            "sharp dark-crimson and glowing ruby-scarlet Song-Ming calligraphic blood-ink slash "
            "wisps, slender sweeping sanguine arcs, and delicate drifting glowing scarlet "
            "droplets curling gracefully ONLY around the outer left, outer right, and bottom "
            "perimeter edges. The entire central oval stays 100% pure pitch-black (#000000) with "
            "zero red fog or mist in the center, and generous pure black margin surrounds all 4 "
            "outer edges."
        ),
    ),
    CombatAVfxSpec(
        stem="aura_frost",
        collection="aura",
        label="D3. Frost Status Aura (Han Bang)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Hollow vertical portrait perimeter Glacier Frost Aura surrounding a HUGE completely "
            "empty pure pitch-black (#000000) central oval (55-60% of the frame): crisp "
            "translucent luminous glacier-ice crystal spikes, incandescent white-cyan faceted "
            "frost shards, and shimmering pale-cyan snow-lotus rime filigree creeping gently "
            "inward ONLY from the four outer corners and outer perimeter band, with tiny "
            "glittering diamond frost motes. The entire central oval stays 100% pure pitch-black "
            "(#000000) with zero blue haze in the center, and generous pure black margin stays "
            "clean around all 4 outer edges."
        ),
    ),
    CombatAVfxSpec(
        stem="aura_poison",
        collection="aura",
        label="D4. Poison Status Aura (Trung Doc)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Hollow vertical portrait perimeter Venomous Poison Aura surrounding a HUGE completely "
            "empty pure pitch-black (#000000) central oval (55-60% of the frame): crisp coiling "
            "emerald-jade Song-Ming calligraphic venomous ink-mist tendrils, slender curling "
            "toxic jade wisps, and tiny sharp bioluminescent lime-jade spore motes drifting "
            "gracefully ONLY along the outer left, right, bottom, and upper-corner perimeter "
            "ring. The entire central oval stays 100% pure pitch-black (#000000) with ZERO green "
            "haze or foggy cloud in the center, and generous pure black margin surrounds all 4 "
            "outer edges."
        ),
    ),
    CombatAVfxSpec(
        stem="aura_shadow_curse",
        collection="aura",
        label="D5. Shadow Curse / Heart Demon Aura (Tam Ma)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Hollow vertical portrait perimeter Shadow Erosion & Heart Demon Aura surrounding a "
            "HUGE completely empty pure pitch-black (#000000) central oval (55-60% of the frame): "
            "eerie luminous dark-violet, amethyst, and cold-indigo eclipse smoke wisps shaped "
            "like curling Song-Ming spectral ink tendrils, accented with faint glowing pale-lilac "
            "and moonlight-indigo phantom sparks swirling softly ONLY along the outer perimeter "
            "edges and corners. The entire central oval stays 100% pure pitch-black (#000000) "
            "with zero purple haze in the center, and generous pure black margin surrounds all 4 "
            "outer edges."
        ),
    ),
    CombatAVfxSpec(
        stem="aura_sealed_bound",
        collection="aura",
        label="D6. Sealed / Bound Status Aura (Phong An)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Hollow vertical portrait perimeter Sealed & Bound Daoist Restraint Aura surrounding "
            "a HUGE completely empty pure pitch-black (#000000) central oval (55-60% of the "
            "frame): luminous golden-cinnabar ethereal Daoist spirit-energy chain links and crisp "
            "thin abstract geometric circular seal-arcs (purely abstract geometric chevrons, "
            "diamonds, and thin orbital lines ONLY — STRICTLY ZERO readable characters, ZERO "
            "hanzi, ZERO Chinese/Vietnamese letters, ZERO text) curving tightly around the outer "
            "left, right, top, and bottom perimeter band with tiny incandescent gold sparks. The "
            "entire central oval stays 100% pure pitch-black (#000000) completely uncrossed by "
            "any chain or seal, with generous pure black margin around all 4 outer edges."
        ),
    ),
    CombatAVfxSpec(
        stem="aura_empowered",
        collection="aura",
        label="D7. Empowered / Buff Aura (Cuong Hoa)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Hollow vertical portrait perimeter Empowered Dao-Qi Ascension Aura surrounding a HUGE "
            "completely empty pure pitch-black (#000000) central oval (55-60% of the frame): "
            "radiant champagne-gold and incandescent ivory-white soaring Song-Ming celestial "
            "Dao-qi silk ribbons flowing gracefully upward along the outer left and right sides "
            "and arching softly near the upper crown, accompanied by delicate rising luminous "
            "golden star-motes and fine upward energy threads. The entire central oval stays 100% "
            "pure pitch-black (#000000) with zero golden haze in the center, and generous pure "
            "black margin surrounds all 4 outer edges."
        ),
    ),
    CombatAVfxSpec(
        stem="aura_regen_vitality",
        collection="aura",
        label="D8. Regen / Vitality Aura (Hoi Phuc)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "Hollow vertical portrait perimeter Vitality & Regeneration Aura surrounding a HUGE "
            "completely empty pure pitch-black (#000000) central oval (55-60% of the frame): "
            "graceful translucent jade-green and warm gold luminous spirit-leaves, gentle rising "
            "celadon-emerald Daoist vitality qi wisps, and soft glowing golden-jade spirit-dew "
            "motes floating serenely upward ONLY along the outer left, outer right, and bottom "
            "edges. The entire central oval stays 100% pure pitch-black (#000000) with zero "
            "mist in the center, and generous pure black margin surrounds all 4 outer edges."
        ),
    ),
    # =======================================================================
    # Collection E — 8 Spirit Beast & Insect Companion Strikes (512x256 q=92)
    # =======================================================================
    CombatAVfxSpec(
        stem="comp_dragon_claw",
        collection="companion",
        label="E1. Spirit Dragon Claw (Thanh Long Trao)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Luminous azure-cyan and celestial antique-gold Xianxia spirit dragon talon-slash "
            "tearing STRICTLY HORIZONTALLY TO THE RIGHT: a fierce translucent spectral dragon "
            "foreclaw with razor-bright incandescent pure-white and azure-gold energy talons "
            "raking powerfully rightward on the right side, trailing four sweeping calligraphic "
            "claw-arc energy ribbons, swirling glowing celestial cloud-scales, and sparkling "
            "gold-cyan spirit-mist fading cleanly horizontally to the left."
        ),
    ),
    CombatAVfxSpec(
        stem="comp_phoenix_dive",
        collection="companion",
        label="E2. Spirit Phoenix Dive (Chu Tuoc Xung)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Radiant crimson-vermilion and molten-gold Xianxia spirit phoenix diving fireball "
            "sweep streaking STRICTLY HORIZONTALLY TO THE RIGHT: a sleek luminous ethereal "
            "phoenix silhouette with blazing incandescent white-gold beak/crest and swept-back "
            "flaming wings lunging fiercely rightward on the right side, trailing long sinuous "
            "Song-Ming phoenix tail-plume fire ribbons, curling solar flames, and glittering "
            "golden-crimson embers fading cleanly horizontally to the left."
        ),
    ),
    CombatAVfxSpec(
        stem="comp_tiger_fang",
        collection="companion",
        label="E3. Spirit Tiger Fang Slash (Bach Ho Liet)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Fierce incandescent white-gold and platinum-silver Xianxia White Tiger spirit "
            "triple-claw pounce slash surging STRICTLY HORIZONTALLY TO THE RIGHT: a ferocious "
            "ethereal spectral tiger head-and-paw energy surge lunging rightward on the right "
            "side with three razor-sharp glowing white-gold fang-and-claw arcs slicing forward, "
            "surrounded by roaring metallic-wind calligraphic energy ribbons and sharp silver-gold "
            "sparks fading cleanly horizontally to the left."
        ),
    ),
    CombatAVfxSpec(
        stem="comp_wolf_frost_lunge",
        collection="companion",
        label="E4. Frost Wolf Lunge (Bang Lang Nha)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Razor ice-silver and pale-cyan spectral Xianxia frost-wolf fang lunge streaking "
            "STRICTLY HORIZONTALLY TO THE RIGHT: a sleek fierce translucent frost-wolf spirit "
            "head with blazing pure-white ice-crystal fangs snapping powerfully rightward on the "
            "right side, trailed by sharp swirling crystalline snow-gale energy ribbons, faceted "
            "frost shards, and shimmering ice-blue vapor fading cleanly horizontally to the left."
        ),
    ),
    CombatAVfxSpec(
        stem="comp_tortoise_stomp",
        collection="companion",
        label="E5. Xuanwu Tortoise Surge (Huyen Vu Chan)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Heavy deep-indigo, teal-silver, and luminous antique-bronze Xianxia Xuanwu spirit "
            "tortoise shockwave surge ramming STRICTLY HORIZONTALLY TO THE RIGHT: a mighty "
            "glowing translucent spectral tortoise-shell dome and armored energy crest charging "
            "rightward on the right side with blinding white-bronze impact rims, trailed by "
            "concentric glowing hexagonal shell-energy shockwave rings, heavy water-earth qi "
            "ribbons, and sparkling bronze-indigo ripples fading cleanly horizontally to the left."
        ),
    ),
    CombatAVfxSpec(
        stem="comp_insect_swarm",
        collection="companion",
        label="E6. Spirit Insect Swarm (Linh Trung Quan)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Dense aerodynamic darting arrowhead wedge of luminous emerald-jade and glowing "
            "amber-gold Xianxia spirit-insects swarming STRICTLY HORIZONTALLY TO THE RIGHT: "
            "dozens of crisp glowing jewel-like ethereal spirit-beetles and cicada-wasps with "
            "incandescent white-gold leading tips and shimmering gossamer energy wings surging "
            "tightly rightward on the right side, trailing slender glowing emerald wing-trails, "
            "tiny bioluminescent lime-gold sparks, and curling jade venom-mist ribbons fading "
            "cleanly horizontally to the left."
        ),
    ),
    CombatAVfxSpec(
        stem="comp_crane_gale",
        collection="companion",
        label="E7. Spirit Crane Gale (Tien Hac Phong)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Graceful celadon-jade, turquoise, and luminescent ivory-white Xianxia immortal "
            "spirit crane wing-sweep streaking STRICTLY HORIZONTALLY TO THE RIGHT: an elegant "
            "sweeping translucent spectral crane wing-arc and razor-sharp incandescent ivory "
            "feather-blades slicing swiftly rightward on the right side, trailed by flowing "
            "Song-Ming turquoise wind-gale silk ribbons, drifting glowing jade feathers, and "
            "delicate white-jade wind motes fading cleanly horizontally to the left."
        ),
    ),
    CombatAVfxSpec(
        stem="comp_spirit_fox_wisp",
        collection="companion",
        label="E8. Spirit Fox Wisp (Linh Ho Hoa)",
        api_size=OPENAI_SQUARE_SIZE,
        motif_prompt=(
            "Ethereal pale-violet, amethyst, and cold celadon-jade Xianxia multi-tail spirit fox "
            "phantom streak gliding STRICTLY HORIZONTALLY TO THE RIGHT: a sleek luminous spectral "
            "fox phantom head and graceful lunging form glowing bright white-violet on the right "
            "side, trailing five long sinuous intertwining fox-tail ghost-fire ribbons of glowing "
            "pale-violet and jade-cyan will-o'-the-wisp flames and sparkling spirit motes fading "
            "cleanly horizontally to the left."
        ),
    ),
    # =======================================================================
    # Collection F — 1 Floating Phù Bảo / Talisman Channel Seal (256x384 q=93)
    # =======================================================================
    CombatAVfxSpec(
        stem="prop_phubao_channel_seal",
        collection="prop",
        label="F1. Floating Phu Bao Channel Seal (Phu Bao)",
        api_size=OPENAI_PORTRAIT_SIZE,
        motif_prompt=(
            "A single luminous vertical Daoist spirit-talisman strip (Phu Bao) floating upright "
            "dead-center in pure #000000 pitch-black void: a slender tall glowing incandescent "
            "cinnabar-vermilion and molten-gold translucent parchment-energy silhouette with a "
            "bright pure-white and golden-amber inner border, traced internally with intricate "
            "PURELY ABSTRACT GEOMETRIC Daoist cloud-curl spirals, symmetrical constellation "
            "star-dots, diamond lotus filigree, and fine geometric lightning-knot lines (STRICTLY "
            "ZERO readable Chinese, Vietnamese, or English text, ZERO hanzi characters, ZERO "
            "calligraphy strokes resembling words, ZERO letters, ZERO numbers). Edged softly "
            "with blazing golden-cinnabar qi wisps, delicate ascending aura filaments, and tiny "
            "rising incandescent sparks dissolving cleanly into generous pure pitch-black "
            "(#000000) margins on all four sides."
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


def build_prompt(spec: CombatAVfxSpec) -> str:
    """Assemble the complete OpenAI generation prompt for one Combat A VFX asset."""
    if spec.collection == "aura":
        return f"{AURA_STYLE_HEADER}\n\nPORTRAIT STATUS AURA MOTIF:\n{spec.motif_prompt}"
    if spec.collection == "companion":
        return f"{COMPANION_STYLE_HEADER}\n\nCOMPANION STRIKE MOTIF:\n{spec.motif_prompt}"
    return f"{PROP_STYLE_HEADER}\n\nFLOATING TALISMAN PROP MOTIF:\n{spec.motif_prompt}"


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
    spec: CombatAVfxSpec,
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


def _clean_adaptive_pedestal(
    arr: np.ndarray,
    base_floor: float = PEDESTAL_FLOOR,
    max_floor: float = 96.0,
) -> tuple[np.ndarray, list[float]]:
    """Remove ambient tint/pedestal measured from outer corners & outermost border strip.

    For already-pure-black backgrounds (corners & border near 0), reduces identically to
    `max(0, px - base_floor)` rescaled to [0, 255]. For hazy/greyish backdrops, subtracts
    the per-channel ambient pedestal cleanly so the sprite sits in pure `#000000` void.
    """
    h, w, _ = arr.shape
    cs = max(16, min(32, min(h, w) // 24))
    bs = max(8, min(16, min(h, w) // 48))
    corners = np.concatenate(
        [
            arr[:cs, :cs].reshape(-1, 3),
            arr[:cs, -cs:].reshape(-1, 3),
            arr[-cs:, :cs].reshape(-1, 3),
            arr[-cs:, -cs:].reshape(-1, 3),
        ],
        axis=0,
    )
    border_strip = np.concatenate(
        [
            arr[:bs, :].reshape(-1, 3),
            arr[-bs:, :].reshape(-1, 3),
            arr[:, :bs].reshape(-1, 3),
            arr[:, -bs:].reshape(-1, 3),
        ],
        axis=0,
    )
    corner_p90 = np.percentile(corners, 90, axis=0)
    border_p85 = np.percentile(border_strip, 85, axis=0)
    ambient = np.maximum(corner_p90, border_p85)
    adaptive = np.where(ambient > 6.0, ambient + 8.0, base_floor)
    floor_rgb = np.clip(np.maximum(base_floor, adaptive), base_floor, max_floor).astype(np.float32)
    scale = 255.0 / np.maximum(1.0, 255.0 - floor_rgb)
    cleaned = np.clip((arr - floor_rgb[None, None, :]) * scale[None, None, :], 0.0, 255.0)
    return cleaned, [round(float(v), 1) for v in floor_rgb]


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


def _center_oval_radial_field(height: int, width: int, diam_frac: float = AURA_CENTER_OVAL_DIAM_FRAC) -> np.ndarray:
    """Normalized elliptical radius r where r <= 1.0 is the central `diam_frac` portrait oval."""
    ys = np.arange(height, dtype=np.float32)[:, None]
    xs = np.arange(width, dtype=np.float32)[None, :]
    cx = (width - 1) * 0.5
    cy = (height - 1) * 0.5
    rx = max(1.0, width * (diam_frac * 0.5))
    ry = max(1.0, height * (diam_frac * 0.5))
    return np.sqrt(((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2)


def _measure_center_oval_luma(arr_f32: np.ndarray) -> dict[str, float]:
    """Measure luminance statistics inside the central 55% portrait oval (r <= 1.0)."""
    h, w, _ = arr_f32.shape
    luma = _rgb_to_luma(arr_f32)
    r = _center_oval_radial_field(h, w, AURA_CENTER_OVAL_DIAM_FRAC)
    vals = luma[r <= 1.0]
    if vals.size == 0:
        return {"mean": 0.0, "p95": 0.0, "max": 0.0}
    return {
        "mean": round(float(vals.mean()), 2),
        "p95": round(float(np.percentile(vals, 95)), 2),
        "max": round(float(vals.max()), 1),
    }


def _build_gentle_center_safety_mask(height: int, width: int) -> np.ndarray:
    """Build a gentle elliptical safety fade ONLY deep inside the central face oval.

    Fades smoothly from 0.0 at r <= 0.58 to 1.0 at r >= 0.96 (relative to the 55% central oval),
    so stray faint center smoke/bloom clears softly without visibly clipping perimeter motifs.
    """
    r = _center_oval_radial_field(height, width, AURA_CENTER_OVAL_DIAM_FRAC)
    t = np.clip((r - 0.58) / (0.96 - 0.58), 0.0, 1.0)
    return (t * t * (3.0 - 2.0 * t)).astype(np.float32)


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


def _crop_and_fit_canvas(
    cleaned_arr: np.ndarray,
    target_w: int,
    target_h: int,
    max_tw_frac: float,
    max_th_frac: float,
    align_right: bool = False,
    allow_aspect_stretch: float = 1.0,
) -> tuple[Image.Image, dict[str, Any]]:
    """Crop around luminous content and continuously frame onto (target_w, target_h) black canvas."""
    luma = _rgb_to_luma(cleaned_arr)
    x0, y0, x1, y1 = _find_luminous_bbox(luma, LUMA_CROP_THRESHOLD)
    cw = max(1, x1 - x0)
    ch = max(1, y1 - y0)

    max_tw = target_w * max_tw_frac
    max_th = target_h * max_th_frac
    scale_x = max_tw / cw
    scale_y = max_th / ch
    base_scale = min(scale_x, scale_y)

    if allow_aspect_stretch > 1.0:
        sx = min(scale_x, base_scale * allow_aspect_stretch)
        sy = min(scale_y, base_scale * allow_aspect_stretch)
    else:
        sx = base_scale
        sy = base_scale

    nw = max(1, int(round(cw * sx)))
    nh = max(1, int(round(ch * sy)))

    if align_right:
        tip_right_x = int(round(target_w * 0.86))
        paste_x = max(int(round(target_w * 0.08)), tip_right_x - nw)
        if paste_x + nw > int(round(target_w * 0.90)):
            paste_x = int(round(target_w * 0.90)) - nw
    else:
        paste_x = (target_w - nw) // 2
    paste_y = (target_h - nh) // 2

    src_x0 = int(round(x0 - paste_x / sx))
    src_y0 = int(round(y0 - paste_y / sy))
    src_x1 = int(round(x0 + (target_w - paste_x) / sx))
    src_y1 = int(round(y0 + (target_h - paste_y) / sy))
    win_w = max(1, src_x1 - src_x0)
    win_h = max(1, src_y1 - src_y0)

    cleaned_img = Image.fromarray(np.rint(cleaned_arr).astype(np.uint8), mode="RGB")
    win_arr = np.zeros((win_h, win_w, 3), dtype=np.float32)
    src_left = max(0, src_x0)
    src_top = max(0, src_y0)
    src_right = min(cleaned_img.width, src_x1)
    src_bottom = min(cleaned_img.height, src_y1)
    if src_right > src_left and src_bottom > src_top:
        region_arr = cleaned_arr[src_top:src_bottom, src_left:src_right, :]
        dst_x0 = src_left - src_x0
        dst_y0 = src_top - src_y0
        dst_x1 = dst_x0 + (src_right - src_left)
        dst_y1 = dst_y0 + (src_bottom - src_top)
        win_arr[dst_y0:dst_y1, dst_x0:dst_x1, :] = region_arr

        # Smoothly decay any non-zero diffuse edge bloom outward into the padded black margin
        # so the raw image boundary NEVER creates an interior hard vertical/horizontal seam.
        rw = dst_x1 - dst_x0
        rh = dst_y1 - dst_y0
        if dst_x1 < win_w:
            pad_r = win_w - dst_x1
            edge = region_arr[:, -1, :]
            if float(edge.max()) > 1.0:
                decay_len = max(4.0, min(pad_r * 0.72, max(24.0, rw * 0.14)))
                d = np.arange(1, pad_r + 1, dtype=np.float32)
                t = np.clip(d / decay_len, 0.0, 1.0)
                w_decay = (0.5 * (1.0 + np.cos(np.pi * t))) ** 1.6
                win_arr[dst_y0:dst_y1, dst_x1:, :] = edge[:, None, :] * w_decay[None, :, None]
        if dst_x0 > 0:
            pad_l = dst_x0
            edge = region_arr[:, 0, :]
            if float(edge.max()) > 1.0:
                decay_len = max(4.0, min(pad_l * 0.72, max(24.0, rw * 0.14)))
                d = np.arange(pad_l, 0, -1, dtype=np.float32)
                t = np.clip(d / decay_len, 0.0, 1.0)
                w_decay = (0.5 * (1.0 + np.cos(np.pi * t))) ** 1.6
                win_arr[dst_y0:dst_y1, :dst_x0, :] = edge[:, None, :] * w_decay[None, :, None]
        if dst_y1 < win_h:
            pad_b = win_h - dst_y1
            edge = win_arr[dst_y1 - 1, :, :]
            if float(edge.max()) > 1.0:
                decay_len = max(4.0, min(pad_b * 0.72, max(24.0, rh * 0.14)))
                d = np.arange(1, pad_b + 1, dtype=np.float32)
                t = np.clip(d / decay_len, 0.0, 1.0)
                w_decay = (0.5 * (1.0 + np.cos(np.pi * t))) ** 1.6
                win_arr[dst_y1:, :, :] = edge[None, :, :] * w_decay[:, None, None]
        if dst_y0 > 0:
            pad_t = dst_y0
            edge = win_arr[dst_y0, :, :]
            if float(edge.max()) > 1.0:
                decay_len = max(4.0, min(pad_t * 0.72, max(24.0, rh * 0.14)))
                d = np.arange(pad_t, 0, -1, dtype=np.float32)
                t = np.clip(d / decay_len, 0.0, 1.0)
                w_decay = (0.5 * (1.0 + np.cos(np.pi * t))) ** 1.6
                win_arr[:dst_y0, :, :] = edge[None, :, :] * w_decay[:, None, None]

    win_canvas = Image.fromarray(np.clip(np.rint(win_arr), 0, 255).astype(np.uint8), mode="RGB")
    canvas = win_canvas.resize((target_w, target_h), Image.Resampling.LANCZOS)
    return canvas, {
        "crop_bbox": [x0, y0, x1, y1],
        "paste_box": [paste_x, paste_y, paste_x + nw, paste_y + nh],
    }


def postprocess_aura(
    raw_img: Image.Image,
    flip_horizontal: bool = False,
) -> tuple[Image.Image, dict[str, Any]]:
    """Frame vertical portrait perimeter aura into 512x682 RGB on pure #000000."""
    src = raw_img.convert("RGB")
    if flip_horizontal:
        src = src.transpose(Image.Transpose.FLIP_LEFT_RIGHT)

    raw_arr = np.asarray(src, dtype=np.float32)
    cleaned_arr, floor_rgb = _clean_adaptive_pedestal(raw_arr, PEDESTAL_FLOOR, max_floor=72.0)

    # Allow subtle <=1.12x aspect fit so 2:3 perimeter auras hug 3:4 portrait edges naturally.
    canvas, fit_info = _crop_and_fit_canvas(
        cleaned_arr,
        target_w=AURA_WIDTH,
        target_h=AURA_HEIGHT,
        max_tw_frac=0.86,
        max_th_frac=0.88,
        align_right=False,
        allow_aspect_stretch=1.12,
    )
    out_arr = np.asarray(canvas, dtype=np.float32)
    raw_center_stats = _measure_center_oval_luma(out_arr)

    # Apply smooth outer edge feather for guaranteed 0-pixel borders.
    edge_mask = _build_edge_feather_mask(
        AURA_HEIGHT,
        AURA_WIDTH,
        frac=AURA_FEATHER_FRAC,
        zero_margin=AURA_ZERO_MARGIN_PX,
    )
    out_arr = out_arr * edge_mask[:, :, None]

    # Apply gentle center-oval safety fade ONLY if minor residual haze (< 14 mean luma) exists;
    # if raw_center_stats["mean"] is already ~0 this is a near-noop, while heavy center intrusions
    # remain flagged in raw_center_stats so visual review + reroll catches them cleanly.
    center_safety_applied = False
    if raw_center_stats["mean"] > 0.15 and raw_center_stats["mean"] < 14.0:
        center_mask = _build_gentle_center_safety_mask(AURA_HEIGHT, AURA_WIDTH)
        out_arr = out_arr * center_mask[:, :, None]
        center_safety_applied = True

    out_u8 = np.clip(np.rint(out_arr), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")
    final_center_stats = _measure_center_oval_luma(out_u8.astype(np.float32))

    metrics = {
        "src_size": [src.width, src.height],
        "floor_rgb": floor_rgb,
        **fit_info,
        "raw_center_oval_luma": raw_center_stats,
        "center_oval_luma": final_center_stats,
        "center_safety_applied": center_safety_applied,
        "max_outer_border_rgb": _measure_outer_border_rgb(out_u8),
        "mean_luma": round(float(_rgb_to_luma(out_u8.astype(np.float32)).mean()), 2),
        "flipped_h": flip_horizontal,
    }
    return final_img, metrics


def postprocess_companion(
    raw_img: Image.Image,
    flip_horizontal: bool = False,
) -> tuple[Image.Image, dict[str, Any]]:
    """Frame horizontal right-surging companion strike into 512x256 RGB on pure #000000."""
    src = raw_img.convert("RGB")
    if flip_horizontal:
        src = src.transpose(Image.Transpose.FLIP_LEFT_RIGHT)

    raw_arr = np.asarray(src, dtype=np.float32)
    cleaned_arr, floor_rgb = _clean_adaptive_pedestal(raw_arr, PEDESTAL_FLOOR, max_floor=88.0)

    canvas, fit_info = _crop_and_fit_canvas(
        cleaned_arr,
        target_w=COMP_WIDTH,
        target_h=COMP_HEIGHT,
        max_tw_frac=0.76,
        max_th_frac=0.78,
        align_right=True,
        allow_aspect_stretch=1.0,
    )
    out_arr = np.asarray(canvas, dtype=np.float32)
    mask = _build_edge_feather_mask(
        COMP_HEIGHT,
        COMP_WIDTH,
        frac=COMP_FEATHER_FRAC,
        zero_margin=COMP_ZERO_MARGIN_PX,
    )
    out_arr = out_arr * mask[:, :, None]
    out_u8 = np.clip(np.rint(out_arr), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")

    metrics = {
        "src_size": [src.width, src.height],
        "floor_rgb": floor_rgb,
        **fit_info,
        "max_outer_border_rgb": _measure_outer_border_rgb(out_u8),
        "mean_luma": round(float(_rgb_to_luma(out_u8.astype(np.float32)).mean()), 2),
        "flipped_h": flip_horizontal,
    }
    return final_img, metrics


def postprocess_prop(
    raw_img: Image.Image,
    flip_horizontal: bool = False,
) -> tuple[Image.Image, dict[str, Any]]:
    """Frame vertical floating Phù Bảo talisman seal into 256x384 RGB on pure #000000."""
    src = raw_img.convert("RGB")
    if flip_horizontal:
        src = src.transpose(Image.Transpose.FLIP_LEFT_RIGHT)

    raw_arr = np.asarray(src, dtype=np.float32)
    cleaned_arr, floor_rgb = _clean_adaptive_pedestal(raw_arr, PEDESTAL_FLOOR, max_floor=80.0)

    canvas, fit_info = _crop_and_fit_canvas(
        cleaned_arr,
        target_w=PROP_WIDTH,
        target_h=PROP_HEIGHT,
        max_tw_frac=0.76,
        max_th_frac=0.82,
        align_right=False,
        allow_aspect_stretch=1.0,
    )
    out_arr = np.asarray(canvas, dtype=np.float32)
    mask = _build_edge_feather_mask(
        PROP_HEIGHT,
        PROP_WIDTH,
        frac=PROP_FEATHER_FRAC,
        zero_margin=PROP_ZERO_MARGIN_PX,
    )
    out_arr = out_arr * mask[:, :, None]
    out_u8 = np.clip(np.rint(out_arr), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")

    metrics = {
        "src_size": [src.width, src.height],
        "floor_rgb": floor_rgb,
        **fit_info,
        "max_outer_border_rgb": _measure_outer_border_rgb(out_u8),
        "mean_luma": round(float(_rgb_to_luma(out_u8.astype(np.float32)).mean()), 2),
        "flipped_h": flip_horizontal,
    }
    return final_img, metrics


def _save_webp_zero_border(
    final_img: Image.Image,
    out_path: Path,
    quality: int,
) -> None:
    """Save RGB WebP preferring method=6, falling back if VP8 loop-filter bleeds onto border."""
    best_bytes: bytes | None = None
    best_worst = 999
    for meth in (6, 4, 2, 0):
        buf = io.BytesIO()
        final_img.save(buf, format="WEBP", quality=quality, method=meth)
        data = buf.getvalue()
        dec = np.asarray(Image.open(io.BytesIO(data)).convert("RGB"), dtype=np.uint8)
        worst = _measure_outer_border_rgb(dec)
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
    st: dict[str, Any] = {
        "width": img.width,
        "height": img.height,
        "bytes": path.stat().st_size,
        "size_kb": round(path.stat().st_size / 1024.0, 2),
        "max_border_rgb": outer_b,
        "mean_luma": round(float(_rgb_to_luma(arr_f32).mean()), 2),
    }
    if collection == "aura":
        ctr = _measure_center_oval_luma(arr_f32)
        st["center_oval_mean_luma"] = ctr["mean"]
        st["center_oval_p95_luma"] = ctr["p95"]
        st["center_oval_max_luma"] = ctr["max"]
    return st


def process_one(
    spec: CombatAVfxSpec,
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

    if spec.collection == "aura":
        final_img, pp_metrics = postprocess_aura(raw_img, flip_horizontal=flip_horizontal)
        webp_q = AURA_WEBP_QUALITY
    elif spec.collection == "companion":
        final_img, pp_metrics = postprocess_companion(raw_img, flip_horizontal=flip_horizontal)
        webp_q = COMP_WEBP_QUALITY
    else:
        final_img, pp_metrics = postprocess_prop(raw_img, flip_horizontal=flip_horizontal)
        webp_q = PROP_WEBP_QUALITY

    _save_webp_zero_border(final_img, spec.output_path, quality=webp_q)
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


def build_auras_contact_sheet(
    specs: tuple[CombatAVfxSpec, ...] = ASSETS_17,
    out_path: Path = SHEET_AURAS_PATH,
) -> Path:
    """Build `combat_a_auras_sheet.png`: 4x2 grid of all 8 persistent portrait status auras."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    aura_specs = [s for s in specs if s.collection == "aura"]
    font_title, font_label, font_sub = _load_fonts()

    cols, rows = 4, 2
    tile_w, tile_h = 320, 426  # exact 512:682 aspect
    label_h = 38
    gap_x, gap_y = 20, 24
    pad = 24
    title_h = 48

    canvas_w = pad * 2 + cols * tile_w + (cols - 1) * gap_x
    canvas_h = title_h + pad + rows * (label_h + tile_h) + (rows - 1) * gap_y + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (6, 7, 10))
    draw = ImageDraw.Draw(sheet)
    draw.text(
        (pad, 14),
        "Collection D — 8 Persistent Portrait Status Auras (512x682 RGB WebP q=93 | Empty 55% Center Oval)",
        fill=(248, 244, 232),
        font=font_title,
    )

    for idx, spec in enumerate(aura_specs):
        r, c = divmod(idx, cols)
        x = pad + c * (tile_w + gap_x)
        y_label = title_h + pad + r * (label_h + tile_h + gap_y)
        y_tile = y_label + label_h

        draw.text((x, y_label), f"{idx + 1}. {spec.stem}", fill=(255, 255, 255), font=font_label)
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path, "aura")
            ctr_m = st.get("center_oval_mean_luma", 0.0)
            ctr_p95 = st.get("center_oval_p95_luma", 0.0)
            meta = (
                f"{st['width']}x{st['height']} {st['size_kb']:.1f}KB | "
                f"b={st['max_border_rgb']} | ctr={ctr_m:.2f} (p95={ctr_p95:.1f}) | "
                f"luma={st['mean_luma']:.1f}"
            )
            meta_color = (172, 214, 188) if ctr_m <= 2.5 else (255, 168, 120)
            draw.text((x, y_label + 19), meta, fill=meta_color, font=font_sub)
            scaled = img.resize((tile_w, tile_h), Image.Resampling.LANCZOS)
            sheet.paste(scaled, (x, y_tile))
            draw.rectangle(
                [x - 1, y_tile - 1, x + tile_w, y_tile + tile_h],
                outline=(68, 74, 88),
                width=1,
            )
            # Subtle outside edge ticks marking central 55% horizontal/vertical span
            for frac in (0.225, 0.775):
                tx = x + int(round(tile_w * frac))
                draw.line(
                    [(tx, y_tile + tile_h + 2), (tx, y_tile + tile_h + 7)],
                    fill=(118, 138, 164),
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


def build_companions_contact_sheet(
    specs: tuple[CombatAVfxSpec, ...] = ASSETS_17,
    out_path: Path = SHEET_COMPANIONS_PATH,
) -> Path:
    """Build `combat_a_companions_sheet.png`: 8 companion strikes (4x2) + 1 Phù Bảo channel seal."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    comp_specs = [s for s in specs if s.collection == "companion"]
    prop_specs = [s for s in specs if s.collection == "prop"]
    font_title, font_label, font_sub = _load_fonts()

    cols, rows = 4, 2
    tile_w, tile_h = 360, 180  # exact 2:1 aspect (512x256)
    label_h = 38
    gap_x, gap_y = 18, 24
    pad = 24
    title_h = 48

    # Dedicated right-hand vertical panel for Collection F (256x384 -> exact 2:3 at 272x408)
    prop_gap_x = 28
    prop_w, prop_h = 272, 408

    grid_w = cols * tile_w + (cols - 1) * gap_x
    grid_h = rows * (label_h + tile_h) + (rows - 1) * gap_y
    content_h = max(grid_h, label_h + prop_h)

    canvas_w = pad * 2 + grid_w + prop_gap_x + prop_w
    canvas_h = title_h + pad + content_h + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (6, 7, 10))
    draw = ImageDraw.Draw(sheet)
    draw.text(
        (pad, 14),
        "Collection E — 8 Companion Strikes (512x256 q=92, -> RIGHT)  +  Collection F — Phu Bao Channel Seal (256x384 q=93)",
        fill=(248, 244, 232),
        font=font_title,
    )

    for idx, spec in enumerate(comp_specs):
        r, c = divmod(idx, cols)
        x = pad + c * (tile_w + gap_x)
        y_label = title_h + pad + r * (label_h + tile_h + gap_y)
        y_tile = y_label + label_h

        draw.text((x, y_label), f"{idx + 1}. {spec.stem}", fill=(255, 255, 255), font=font_label)
        if spec.output_path.exists():
            img = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path, "companion")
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

    # Vertical divider before Collection F panel
    div_x = pad + grid_w + prop_gap_x // 2
    draw.line(
        [(div_x, title_h + pad), (div_x, title_h + pad + content_h)],
        fill=(48, 54, 68),
        width=1,
    )

    if prop_specs:
        pspec = prop_specs[0]
        px = pad + grid_w + prop_gap_x
        py_label = title_h + pad
        py_tile = py_label + label_h
        draw.text((px, py_label), f"F1. {pspec.stem}", fill=(255, 232, 176), font=font_label)
        if pspec.output_path.exists():
            pimg = Image.open(pspec.output_path).convert("RGB")
            pst = measure_saved_webp(pspec.output_path, "prop")
            pmeta = (
                f"{pst['width']}x{pst['height']} {pst['size_kb']:.1f}KB | "
                f"b={pst['max_border_rgb']} | luma={pst['mean_luma']:.1f}"
            )
            draw.text((px, py_label + 19), pmeta, fill=(214, 196, 152), font=font_sub)
            pscaled = pimg.resize((prop_w, prop_h), Image.Resampling.LANCZOS)
            sheet.paste(pscaled, (px, py_tile))
            draw.rectangle(
                [px - 1, py_tile - 1, px + prop_w, py_tile + prop_h],
                outline=(140, 118, 76),
                width=1,
            )
        else:
            draw.rectangle(
                [px, py_tile, px + prop_w - 1, py_tile + prop_h - 1],
                fill=(40, 12, 12),
                outline=(180, 60, 60),
            )
            draw.text((px + 16, py_tile + prop_h // 2), "MISSING", fill=(255, 120, 120), font=font_label)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def build_all_contact_sheets() -> tuple[Path, Path]:
    p1 = build_auras_contact_sheet(ASSETS_17, SHEET_AURAS_PATH)
    p2 = build_companions_contact_sheet(ASSETS_17, SHEET_COMPANIONS_PATH)
    return p1, p2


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
    print(f"Combat A VFX Plan — {len(ASSETS_17)} assets | model={OPENAI_PRIMARY_MODEL} | quality={OPENAI_DEFAULT_QUALITY}")
    print(f"Raw cache dir : {RAW_DIR}")
    print(f"Contact sheets: {SHEET_AURAS_PATH}, {SHEET_COMPANIONS_PATH}\n")
    for idx, spec in enumerate(ASSETS_17, start=1):
        out_dims = (
            f"{AURA_WIDTH}x{AURA_HEIGHT} q={AURA_WEBP_QUALITY}"
            if spec.collection == "aura"
            else (
                f"{COMP_WIDTH}x{COMP_HEIGHT} q={COMP_WEBP_QUALITY}"
                if spec.collection == "companion"
                else f"{PROP_WIDTH}x{PROP_HEIGHT} q={PROP_WEBP_QUALITY}"
            )
        )
        raw_flag = "RAW_CACHED" if spec.raw_path.exists() else "NEEDS_GEN "
        out_flag = "WEBP_OK" if spec.output_path.exists() else "MISSING"
        rel_out = spec.output_path.relative_to(REPO_ROOT).as_posix()
        print(
            f"  {idx:02d}. [{spec.collection:9s}] {spec.stem:26s} | api={spec.api_size:9s} -> "
            f"{out_dims:14s} | {raw_flag} | {out_flag:7s} | {rel_out}"
        )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate 17 additive-ready Xianxia Combat A VFX assets via OpenAI ONLY."
    )
    parser.add_argument(
        "--plan",
        action="store_true",
        help="Print the 17-asset generation plan and cache status without making API calls.",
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
        help="Skip OpenAI API calls; reprocess cached raw PNGs into final WebPs and rebuild both contact sheets.",
    )
    parser.add_argument(
        "--flip-h",
        nargs="+",
        default=None,
        help="Optional stem(s) to flip horizontally during post-processing.",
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

    known_stems = {s.stem for s in ASSETS_17}
    only_stems = _parse_id_list(args.only)
    flip_stems = _parse_id_list(args.flip_h)

    unknown = sorted((only_stems | flip_stems) - known_stems)
    if unknown:
        print(f"Unknown asset stem(s): {', '.join(unknown)}", file=sys.stderr)
        return 2

    target_specs = [s for s in ASSETS_17 if not only_stems or s.stem in only_stems]
    force_regen = bool(only_stems) and not bool(args.rebuild_only)

    needs_api = (not args.rebuild_only) and any(
        force_regen or (not s.raw_path.exists()) for s in target_specs
    )
    api_key = read_openai_api_key() if needs_api else ""

    print(
        f"Combat A VFX Generator (OpenAI ONLY): {len(target_specs)}/{len(ASSETS_17)} asset(s) | "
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
                extra = ""
                if spec.collection == "aura":
                    raw_ctr = res["pp_metrics"]["raw_center_oval_luma"]["mean"]
                    fin_ctr = res["center_oval_mean_luma"]
                    fin_p95 = res["center_oval_p95_luma"]
                    extra = f" | ctr={fin_ctr:.2f} (raw={raw_ctr:.2f}, p95={fin_p95:.1f})"
                print(
                    f"[{res['status'].upper():10s}] {spec.stem:26s} | "
                    f"model={res['model_used']} ({res['size_used']}) | "
                    f"{res['width']:3d}x{res['height']:<3d} | {res['bytes']:7d} B ({res['size_kb']:6.2f} KB) | "
                    f"border={res['max_border_rgb']} | luma={res['mean_luma']:5.2f}{extra} | {res['elapsed_sec']}s",
                    flush=True,
                )
            except Exception as exc:
                errors.append((spec.stem, str(exc)))
                print(f"[ERROR     ] {spec.stem:26s} | {exc}", file=sys.stderr, flush=True)

    p1, p2 = build_all_contact_sheets()
    print("\nContact sheets written:", flush=True)
    print(f"  Auras      : {p1}", flush=True)
    print(f"  Companions : {p2}", flush=True)
    print(
        f"Summary: {len(results)}/{len(target_specs)} succeeded | {len(errors)} failed",
        flush=True,
    )

    border_failures = [r["stem"] for r in results if r["max_border_rgb"] != 0]
    if border_failures:
        print(
            f"WARNING: non-zero border detected in: {', '.join(border_failures)}",
            file=sys.stderr,
        )
        return 1
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
