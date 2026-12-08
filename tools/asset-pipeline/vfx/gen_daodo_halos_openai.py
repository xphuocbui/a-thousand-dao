#!/usr/bin/env python3
"""Generate the 50 Node-First PoE-style Hand-Painted Dao Do Halos via OpenAI ONLY.

Brings `assets/vfx/dao_do/` from 10 base halos to 60 total halos:
  - 11..22 (12): Mastery Cluster-Interior Auras
  - 23..36 (14): Allocated Notable Coronas (including 5 dual-element border swirls)
  - 37..59 (23): Keystone & Root-Start Iconic Signature Halos
  - 60     (1):  Dedicated Allocation Awakening Pulse

STANDING POLICY (ENFORCED):
  - STRICTLY OpenAI `POST https://api.openai.com/v1/images/generations`
  - STRICTLY `model="gpt-image-2.6-sunburst"`, `size="1024x1024"`, `quality="low"` ONLY.
  - NEVER `"medium"` or `"high"`, NEVER `/v1/images/edits`, NEVER Gemini.
  - Reads `OPENAI_API_KEY` from Windows `HKCU\\Environment` (fallback `os.environ`);
    NEVER prints or logs the key.
  - NEVER overwrites the 10 pre-installed base halos.

Output:
  - Raw cached PNGs: `build/vfx-sfx-staging/daodo_halos_60/raw/<id>.png`
  - Final WebPs:     `assets/vfx/dao_do/<id>.webp` (512x512 RGB WebP q=90,
                     pure #000000 black, bdr==0, dr>=230)
  - Contact sheets (5x5 each):
      * `build/vfx-sfx-staging/daodo_halos_60/daodo_halos_new_1.png` (11..35)
      * `build/vfx-sfx-staging/daodo_halos_60/daodo_halos_new_2.png` (36..60)

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/gen_daodo_halos_openai.py --plan
  python -I tools/asset-pipeline/vfx/gen_daodo_halos_openai.py --workers 6
  python -I tools/asset-pipeline/vfx/gen_daodo_halos_openai.py --only daodo_halo_11_m_metal_blade
  python -I tools/asset-pipeline/vfx/gen_daodo_halos_openai.py --rebuild-only
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import io
import json
import math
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
OUTPUT_DIR = REPO_ROOT / "assets" / "vfx" / "dao_do"
STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "daodo_halos_60"
RAW_DIR = STAGING_DIR / "raw"
CONTACT_SHEET_1 = STAGING_DIR / "daodo_halos_new_1.png"
CONTACT_SHEET_2 = STAGING_DIR / "daodo_halos_new_2.png"

OPENAI_GENERATIONS_URL = "https://api.openai.com/v1/images/generations"
OPENAI_MODEL = "gpt-image-2.6-sunburst"
OPENAI_SIZE = "1024x1024"
OPENAI_QUALITY = "low"  # MANDATORY: strictly "low" ONLY
OPENAI_MIN_REQUEST_INTERVAL_SEC = 0.85

FINAL_SIZE = 512
WEBP_QUALITY = 90
MIN_DYNAMIC_RANGE = 230

# The 10 pre-installed base halos that MUST NEVER be overwritten.
PROTECTED_BASE_HALOS: frozenset[str] = frozenset(
    {
        "daodo_halo_starburst_gold",
        "daodo_halo_jade_mist",
        "daodo_halo_furnace_ember",
        "daodo_halo_frost_crystal",
        "daodo_halo_thunder_violet",
        "daodo_halo_yinyang_swirl",
        "daodo_halo_crimson_blood",
        "daodo_halo_water_lotus",
        "daodo_halo_earth_seal",
        "daodo_halo_keystone_celestial",
    }
)

_PACE_LOCK = threading.Lock()
_NEXT_REQUEST_TS = 0.0


@dataclass(frozen=True)
class HaloSpec:
    """Specification for one Dao Do additive halo sprite."""

    index: int
    halo_id: str
    role: str  # "mastery" | "notable" | "keystone" | "pulse"
    title: str
    subject_prompt: str
    palette_prompt: str

    @property
    def output_path(self) -> Path:
        return OUTPUT_DIR / f"{self.halo_id}.webp"

    @property
    def raw_path(self) -> Path:
        return RAW_DIR / f"{self.halo_id}.png"


SHARED_PREAMBLE = (
    "Single 2D game VFX glowing halo sprite texture for additive shader blending (BLEND_MODE_ADD) "
    "in a Path-of-Exile-inspired Song-Ming Chinese Xianxia passive skill tree (Dao Do). "
    "BACKGROUND PURITY: 100% uniform solid pure pitch-black (#000000) void across the entire canvas "
    "and all four corners with generous completely empty #000000 outer margin so ZERO glow, fog, "
    "mist, ray, petal, or spark ever touches or clips against any edge of the square canvas. "
    "LIGHTING & RENDERING: Purely self-illuminated translucent glowing spirit-energy brushwork, "
    "luminous painter's filaments, crisp incandescent core accents, rich elemental color depth, "
    "high contrast against pure #000000 black, circular radial composition centered cleanly at (50%, 50%). "
    "STRICT PROHIBITIONS: ZERO text, ZERO Chinese characters, ZERO hanzi, ZERO calligraphy writing, "
    "ZERO runes or glyphs that resemble letters or script, ZERO numbers, ZERO square frames, "
    "ZERO rectangular borders, ZERO UI boxes, ZERO grey or tinted backdrop, ZERO flat opaque "
    "card backgrounds, ZERO watermarks, ZERO human faces."
)

ROLE_GUIDANCE: dict[str, str] = {
    "mastery": (
        "ROLE — MASTERY CLUSTER-INTERIOR AURA: Broad, luminous, painterly circular mist pool, "
        "ethereal energy vortex, or sacred aura wash filling the inner 74-78% of the canvas diameter "
        "with soft feathering into pure #000000 black. Designed to sit softly behind a cluster wheel's "
        "center sigil, with atmospheric swirling energy layers, delicate luminous wisps, and subtle "
        "starlight motes—no harsh solid opaque disc in the middle."
    ),
    "notable": (
        "ROLE — ALLOCATED NOTABLE CORONA: Crisp, punchy, high-contrast circular node aura sized to "
        "sit right behind a circular notable skill icon. Keep a clean pure-black hollow circular center "
        "(about 36-42% of canvas diameter) framed by a vivid glowing inner energy ring, with sharp "
        "spiky bursts, crystalline flares, or dynamic swirling tendrils radiating outward to 76-82% "
        "of canvas diameter with unmistakable silhouette diversity."
    ),
    "keystone": (
        "ROLE — KEYSTONE & ROOT-START ICONIC SIGNATURE HALO: Grand, unmistakable, richly hand-painted "
        "circular focal sacred halo for the largest landmark nodes in the skill tree. Features a clean "
        "circular central socket framing (dark hollow or softly luminous inner ring, ~34-40% diameter) "
        "surrounded by dramatic, ornate, high-craft elemental geometry, radiant petals, plumes, blades, "
        "or sacred rings extending cleanly to 80-84% of canvas diameter—never touching the canvas edge."
    ),
    "pulse": (
        "ROLE — ALLOCATION AWAKENING PULSE: Ultra-crisp, electric, radiant radial starburst shockwave "
        "ring expanding symmetrically from a clean dark hollow center (~38% diameter) to ~82% diameter. "
        "Razor-sharp luminous sunburst needle rays, an incandescent circular shockwave ripple ring, "
        "and crisp sparkling stardust motes designed for a brief exhilarating node-unlock flash."
    ),
}


HALO_SPECS: tuple[HaloSpec, ...] = (
    # =========================================================================
    # 11..22 — Mastery Cluster-Interior Auras (12)
    # =========================================================================
    HaloSpec(
        11,
        "daodo_halo_11_m_metal_blade",
        "mastery",
        "Flying Sword-Fan Metallic Ring",
        (
            "A circular halo of shimmering spectral flying-sword energy blades orbiting clockwise "
            "around a luminous metallic spirit ring, leaving sleek curved silver-gold blade trails "
            "and delicate forged star sparks floating in circular motion."
        ),
        "Crisp polished silver-white, pale champagne gold, cool steel-blue energy sheen, incandescent white blade edges on #000000.",
    ),
    HaloSpec(
        12,
        "daodo_halo_12_m_crit_precision",
        "mastery",
        "Razor Golden-White Crosshair Starburst",
        (
            "A focused 8-point celestial precision starburst halo with razor-thin golden-white "
            "crosshair glare rays (4 primary cardinal needle beams, 4 shorter diagonal needles), "
            "fine concentric hairline targeting rings, and tiny pinpoint lens-flare sparks."
        ),
        "Incandescent pure white-gold core beams, warm sovereign gold glare, fine ivory needle highlights on #000000.",
    ),
    HaloSpec(
        13,
        "daodo_halo_13_m_art_tempo",
        "mastery",
        "Swirling Ink-Brush Wind-Tempo Ring",
        (
            "Dynamic flowing wind-current ribbons painted like sweeping Daoist spirit-brush strokes "
            "spiraling gracefully in a swift circular vortex, interlaced with aerodynamic celadon "
            "speed-lines and drifting jade-white wind wisps. Strictly abstract wind strokes, ZERO writing."
        ),
        "Luminous celadon-mint, pearl-white brush crests, soft turquoise wind ribbons, bright aquamarine accents on #000000.",
    ),
    HaloSpec(
        14,
        "daodo_halo_14_m_ailment_curse",
        "mastery",
        "Toxic Violet-Emerald Miasma Pool",
        (
            "An atmospheric swirling circular pool of ethereal poisonous miasma vapor, curling "
            "serpentine tendrils of venomous mist, and glowing hex-spores spiraling gently inward "
            "like a classic ARPG poison cluster aura."
        ),
        "Luminous toxic emerald-green braided with dark amethyst-violet mist, bright acid-jade highlight wisps on #000000.",
    ),
    HaloSpec(
        15,
        "daodo_halo_15_m_vitality_regen",
        "mastery",
        "Warm Life-Spring Lotus Mist Pool",
        (
            "A serene, nurturing circular mist pool formed of soft translucent lotus-petal light washes, "
            "warm spring-water ripples, and gently rising golden-dew vitality motes breathing life "
            "outward in a harmonious ring."
        ),
        "Soft healing emerald-jade blended with warm blossom-rose pink and radiant golden-dew sparkles on #000000.",
    ),
    HaloSpec(
        16,
        "daodo_halo_16_m_linh_luc_flow",
        "mastery",
        "Luminous Cyan-Silver Meridian Current Vortex",
        (
            "Graceful silk-like streams of spiritual qi flowing smoothly in a luminous circular "
            "meridian vortex, with braided pearlescent rivers of light, delicate orbital current filaments, "
            "and shimmering spiritual droplets."
        ),
        "Luminous pearl-cyan, radiant cerulean-blue, liquid silver-white crests, soft ice-azure mist on #000000.",
    ),
    HaloSpec(
        17,
        "daodo_halo_17_m_guard_ward",
        "mastery",
        "Golden Brass Bell / Hex Shield Mandala",
        (
            "A protective sacred circular barrier aura built from a delicate glowing hexagonal "
            "ward lattice nested inside a resonant imperial-brass golden bell shockwave ring with "
            "subtle ornamental geometric lotus-arch scallops."
        ),
        "Warm imperial brass-gold, radiant amber-bronze barrier lines, bright sunlit-ivory highlights on #000000.",
    ),
    HaloSpec(
        18,
        "daodo_halo_18_m_evasion_shadow",
        "mastery",
        "Wraith-Indigo Crescent Mist Veil",
        (
            "A ghostly, elusive circular veil of nocturnal shadow-mist shaped into sweeping interlocking "
            "crescent wind-arcs, silver-moonlit phantom trails, and cool starlit dust motes."
        ),
        "Deep luminous midnight-indigo, ethereal slate-cobalt, crisp moonlight silver-blue crescent rims on #000000.",
    ),
    HaloSpec(
        19,
        "daodo_halo_19_m_soul_mind",
        "mastery",
        "Astral Guqin-Wave & Ghost-Lantern Halo",
        (
            "A hypnotic mystical circular aura of concentric luminous sonic ripple waves radiating "
            "like plucked astral guqin strings, encircled by soft floating spirit-lantern orbs "
            "and ethereal soul-fire wisps."
        ),
        "Luminous astral teal-indigo, ethereal lavender-violet harmonics, glowing pale cyan-white spirit orbs on #000000.",
    ),
    HaloSpec(
        20,
        "daodo_halo_20_m_companion",
        "mastery",
        "Spirit-Beast Azure-Gold Totem Ring",
        (
            "A primal circular spirit-beast aura composed of sweeping stylized feather-plumes, "
            "curved glowing claw-arc wind slashes, and coiled spiritual-beast tail-mist orbiting "
            "in a fierce harmonious ring."
        ),
        "Vibrant azure-jade teal, regal sunlit gold plume tips, luminous seafoam-emerald energy wisps on #000000.",
    ),
    HaloSpec(
        21,
        "daodo_halo_21_m_formation_alchemy",
        "mastery",
        "Cinnabar Pill-Cauldron & Bagua Glow",
        (
            "A sacred circular Daoist formation aura with a clean symmetrical octagonal glowing "
            "geometric array ring, rising swirling alchemy incense wisps, and warm floating elixir embers. "
            "Strictly pure geometric octagon lines only—ZERO trigram text, ZERO hanzi, ZERO symbols."
        ),
        "Warm cinnabar-vermilion, glowing furnace amber-gold, radiant saffron incense vapor highlights on #000000.",
    ),
    HaloSpec(
        22,
        "daodo_halo_22_m_cult_talents",
        "mastery",
        "Starlit Innate Constellation Prism",
        (
            "A celestial circular aura of shimmering starlight rays linked by delicate gossamer "
            "constellation threads, twinkling faceted prism stars, and ethereal pale cosmic stardust."
        ),
        "Shimmering pale champagne-gold, crystalline starlight-blue, luminous opalescent white star cores on #000000.",
    ),
    # =========================================================================
    # 23..36 — Allocated Notable Coronas (14)
    # =========================================================================
    HaloSpec(
        23,
        "daodo_halo_23_n_chartreuse_vital",
        "notable",
        "Chartreuse-Lime Vital Starburst",
        (
            "A vivid, sharp spiky circular starburst corona with jagged outward-shooting vibrant "
            "chartreuse-green energy rays, a bright hollow inner ring, and crisp flying lime-yellow "
            "vitality sparks—classic Path of Exile chartreuse notable sunburst silhouette."
        ),
        "Electric chartreuse-lime green, bright yellow-green luminous core ring, crisp pale lemon-white ray tips on #000000.",
    ),
    HaloSpec(
        24,
        "daodo_halo_24_n_solar_flame",
        "notable",
        "Solar-Flame Jagged Corona",
        (
            "An intense circular corona of jagged solar flare tongues and sharp flame spikes "
            "erupting radially from a blazing hollow inner ring, surrounded by hot drifting ember sparks."
        ),
        "Molten solar-orange, fiery crimson-scarlet outer licks, incandescent white-gold inner ring on #000000.",
    ),
    HaloSpec(
        25,
        "daodo_halo_25_n_silver_blade",
        "notable",
        "Silver-Steel Blade Glint Star",
        (
            "A razor-sharp 8-point metallic blade-glint starburst corona formed of sleek tapered "
            "silver-steel sword-tip spikes radiating symmetrically from a gleaming hollow ring, "
            "with crisp steel glint flares."
        ),
        "Gleaming chrome-silver, icy steel-white specular highlights, subtle pale blue-silver metallic edge on #000000.",
    ),
    HaloSpec(
        26,
        "daodo_halo_26_n_glacier_spike",
        "notable",
        "Glacier-Spike Starburst",
        (
            "A crisp, biting circular corona of jagged crystalline icicle spikes and sharp frost "
            "prism shards jutting radially outward from a frozen glowing hollow ring, dusted with "
            "sparkling snow crystals."
        ),
        "Crystalline glacier ice-blue, arctic cyan facets, razor-bright frost-white highlights on #000000.",
    ),
    HaloSpec(
        27,
        "daodo_halo_27_n_ochre_geode",
        "notable",
        "Ochre Crystal Geode Flare",
        (
            "A rugged, angular circular corona of glowing faceted quartz-and-amber mineral crystal "
            "prisms jutting outward from a warm bronze-lit hollow ring with shimmering golden ore dust."
        ),
        "Warm earth amber-ochre, burnished antique bronze, glowing topaz-gold crystal facets on #000000.",
    ),
    HaloSpec(
        28,
        "daodo_halo_28_n_azure_lightning",
        "notable",
        "Azure Lightning Web Flare",
        (
            "A crackling circular corona of forked electric lightning arcs and jagged plasma filaments "
            "branching radially outward from an electrified hollow ring, snapping with bright spark nodes."
        ),
        "High-voltage electric sky-blue, bright cyan-azure plasma arcs, blinding pure white lightning cores on #000000.",
    ),
    HaloSpec(
        29,
        "daodo_halo_29_n_talisman_sparks",
        "notable",
        "Cinnabar-Gold Talisman Sparks",
        (
            "A vibrant circular corona of radiant vermilion flame-wisps, angular geometric Daoist "
            "seal-sparks, and molten-gold energy brush flicks bursting radially from a glowing hollow ring. "
            "Pure abstract geometric light flicks only—ZERO text, ZERO hanzi."
        ),
        "Rich cinnabar-vermilion red, bright molten-gold sparks, glowing orange-ivory core accents on #000000.",
    ),
    HaloSpec(
        30,
        "daodo_halo_30_n_dawn_ascension",
        "notable",
        "Dawn-Gold Ascension Glint",
        (
            "An uplifting circular sunrise corona with fine slender ascending light rays, soft "
            "warm radiant halo plumes, and delicate golden star glints framing a luminous hollow ring."
        ),
        "Luminous champagne-gold, warm dawn apricot-amber glow, pure radiant ivory-white star points on #000000.",
    ),
    HaloSpec(
        31,
        "daodo_halo_31_n_soul_amethyst",
        "notable",
        "Amethyst-Silver Spirit Flare",
        (
            "A mystical circular corona of curling violet spirit-flames and slender silver-white "
            "astral flare needles radiating around a glowing amethyst hollow ring with spectral motes."
        ),
        "Rich mystic amethyst-violet, ethereal lavender flame tips, luminous silver-white star glints on #000000.",
    ),
    HaloSpec(
        32,
        "daodo_halo_32_b_moc_hoa",
        "notable",
        "Border Wood-Fire Dual Swirl",
        (
            "A dynamic dual-element circular corona where vibrant swirling emerald-jade wood-spirit "
            "tendrils on one arc intertwine seamlessly with blazing crimson-orange fire tongues on "
            "the opposing arc, spiraling together around a glowing hollow ring."
        ),
        "Vivid emerald-jade green harmoniously swirling with fiery crimson-orange and bright golden-spark accents on #000000.",
    ),
    HaloSpec(
        33,
        "daodo_halo_33_b_hoa_tho",
        "notable",
        "Border Fire-Earth Dual Swirl",
        (
            "A powerful dual-element circular corona where molten lava-scarlet flame ribbons intertwine "
            "with faceted glowing earth-ochre mineral flares spiraling around a bright hollow inner ring."
        ),
        "Glowing magma-scarlet and fiery vermilion intertwined with warm molten gold-ochre and topaz amber on #000000.",
    ),
    HaloSpec(
        34,
        "daodo_halo_34_b_tho_kim",
        "notable",
        "Border Earth-Metal Dual Swirl",
        (
            "A sharp dual-element circular corona where warm earth-amber crystalline energy currents "
            "intertwine with sleek polished silver-white metallic blade arcs spiraling around a hollow ring."
        ),
        "Warm golden earth-amber and bronze-ochre intertwined with gleaming polished silver-white steel light on #000000.",
    ),
    HaloSpec(
        35,
        "daodo_halo_35_b_kim_thuy",
        "notable",
        "Border Metal-Water Dual Swirl",
        (
            "A crisp dual-element circular corona where razor-bright silver-steel metallic arcs "
            "intertwine with fluid glowing sapphire-cyan water wave currents spiraling around a hollow ring."
        ),
        "Gleaming silver-steel white intertwined with luminous sapphire-blue and radiant cyan water glow on #000000.",
    ),
    HaloSpec(
        36,
        "daodo_halo_36_b_thuy_moc",
        "notable",
        "Border Water-Wood Dual Swirl",
        (
            "A lush dual-element circular corona where deep flowing turquoise-water wave ribbons "
            "intertwine with vibrant sprouting emerald-jade spirit-vine light spiraling around a hollow ring."
        ),
        "Deep luminous turquoise-aqua intertwined with vibrant emerald-jade green and pearlescent mist highlights on #000000.",
    ),
    # =========================================================================
    # 37..59 — Keystone & Root-Start Iconic Signature Halos (23)
    # =========================================================================
    HaloSpec(
        37,
        "daodo_halo_37_k_fire_lotus",
        "keystone",
        "Fire Lotus Signature Halo",
        (
            "A grand blooming sacred fire-lotus mandala halo: two concentric rings of pointed "
            "translucent flame lotus petals radiating 360 degrees outward from a blazing dark-hollow "
            "circular core, each petal woven from painterly crimson-scarlet fire and golden-orange veins, "
            "surrounded by drifting fire-sparks."
        ),
        "Radiant scarlet-crimson petals, incandescent golden-orange inner veins, blazing white-gold petal tips on #000000.",
    ),
    HaloSpec(
        38,
        "daodo_halo_38_k_nirvana_phoenix",
        "keystone",
        "Nirvana Phoenix Rebirth Halo",
        (
            "A majestic circular rebirth corona formed of sweeping layered immortal phoenix tail-plumes "
            "and curved glowing flame-wings embracing a luminous circular core, radiating golden rebirth "
            "rays and floating fiery feathers."
        ),
        "Imperial phoenix-gold, luminous vermilion-crimson plumage, radiant sunlit-amber and white-hot feather crests on #000000.",
    ),
    HaloSpec(
        39,
        "daodo_halo_39_k_burning_crucible",
        "keystone",
        "Burning Crucible Overheat Halo",
        (
            "An intense explosive furnace-crucible circular burst: a searing white-hot inner forge ring "
            "fracturing outward into turbulent crimson furnace flames, radiant heat-vent beams, and a "
            "dense halo of flying molten cinder sparks."
        ),
        "Blinding white-hot core ring, searing molten orange, deep furnace crimson outer flames, bright amber cinders on #000000.",
    ),
    HaloSpec(
        40,
        "daodo_halo_40_k_alchemist_heart",
        "keystone",
        "Alchemist's Heart Elixir Halo",
        (
            "A mystical circular immortal-elixir halo: a luminous jade-and-gold celestial pill-aura ring "
            "wrapped in swirling alchemical flame-mist, delicate sacred geometric arcs, and rising "
            "emerald-gold essence pearls."
        ),
        "Luminous imperial emerald-jade, warm liquid elixir-gold, soft amber alchemical fire mist and pearl-white highlights on #000000.",
    ),
    HaloSpec(
        41,
        "daodo_halo_41_k_ten_thousand_swords",
        "keystone",
        "Ten Thousand Swords Return Halo",
        (
            "A breathtaking 360-degree celestial sword-array halo: twelve radiant translucent flying "
            "sword-qi silhouettes pointing symmetrically outward like a sunburst fan from a gleaming "
            "golden-silver sacred ring, trailed by shimmering sword-light filaments."
        ),
        "Gleaming celestial silver-white blades, imperial golden-white sword hilts and ring, radiant starlight glints on #000000.",
    ),
    HaloSpec(
        42,
        "daodo_halo_42_k_called_blade",
        "keystone",
        "Called Blow / Keen Edge Halo",
        (
            "A fierce circular martial slash-starburst halo featuring dramatic crossed crimson-and-silver "
            "crescent sword-slash arcs cutting across a sharp luminous steel-blade star corona with "
            "explosive cutting sparks."
        ),
        "Razor chrome-silver steel blades slashed with vivid arterial crimson-red light and incandescent white impact points on #000000.",
    ),
    HaloSpec(
        43,
        "daodo_halo_43_k_hundred_refinements",
        "keystone",
        "Hundred Refinements / Autumn Harvest Halo",
        (
            "A noble circular forge-and-autumn metallic corona combining hammered golden-bronze sacred "
            "rings, radiating anvil forge-sparks, and stylized luminous golden-metallic autumn leaves "
            "orbiting cleanly around a dark hollow center."
        ),
        "Hammered antique bronze-gold, radiant burnished copper-amber, bright forge-spark white-gold highlights on #000000.",
    ),
    HaloSpec(
        44,
        "daodo_halo_44_k_unyielding_breath",
        "keystone",
        "Unyielding Breath Martial Heart Halo",
        (
            "A fierce pulsing martial heart-aura circular halo: thick concentric shockwave rings of "
            "burning ruby-crimson vital qi armored with glowing iron-gold geometric ridges and fiery "
            "indomitable ember rays."
        ),
        "Deep blazing ruby-crimson, molten iron-gold armor ridges, bright vermilion-white pulse core on #000000.",
    ),
    HaloSpec(
        45,
        "daodo_halo_45_k_immovable_mountain",
        "keystone",
        "Immovable Mountain Octagonal Seal Halo",
        (
            "A monumental circular earth-sovereign mandala halo: a crisp symmetrical octagonal jade-and-gold "
            "sacred seal ring ringed by eight angular stylized luminous mountain-peak facets radiating "
            "steadfast golden earthlight. Strictly abstract geometry, ZERO text."
        ),
        "Monumental imperial gold-ochre, luminous celadon-jade stone facets, warm sunlit-amber highlights on #000000.",
    ),
    HaloSpec(
        46,
        "daodo_halo_46_k_earthen_armour",
        "keystone",
        "Earthen Armour Tortoise-Shield Mandala",
        (
            "A regal circular defensive mandala halo built from interlocking luminous hexagonal "
            "tortoise-shell armor plates radiating in a symmetric sacred wreath around a fortified "
            "golden-bronze hollow ring with subtle jade glow veins."
        ),
        "Regal burnished bronze-gold, glowing mineral emerald-jade veins, crisp warm ivory-gold bevel highlights on #000000.",
    ),
    HaloSpec(
        47,
        "daodo_halo_47_k_earth_vein_tap",
        "keystone",
        "Earth Vein Tap Dragon-Vein Halo",
        (
            "A grand subterranean ley-line circular halo: sinuous glowing golden-amber dragon-vein "
            "energy fissures branching organically outward from a radiant tectonic core ring, pulsing "
            "with rich golden earth-qi currents."
        ),
        "Glowing molten golden-amber, deep warm topaz-ochre ley lines, incandescent yellow-white fissure cores on #000000.",
    ),
    HaloSpec(
        48,
        "daodo_halo_48_k_open_sky",
        "keystone",
        "Open Sky / No Ward Horizon Sunburst",
        (
            "An expansive, unfettered circular celestial-sky halo: sweeping luminous azure sunbeams "
            "radiating freely outward through painterly glowing cloud-white Daoist auspicious cloud curls "
            "framing a wide open circular horizon ring."
        ),
        "Pure luminous sky-azure blue, radiant cloud-white silk wisps, delicate pale sunlit-gold beam accents on #000000.",
    ),
    HaloSpec(
        49,
        "daodo_halo_49_k_boundless_sea",
        "keystone",
        "Boundless Sea Abyssal Wave Halo",
        (
            "A vast, majestic circular ocean-vortex halo: curling painterly Song-dynasty cresting "
            "sapphire sea waves spiraling powerfully around a luminous deep-water hollow ring, "
            "trailing glowing cyan seafoam spray and pearl mist."
        ),
        "Deep ocean-sapphire blue, luminous aqua-cyan wave crests, shimmering seafoam pearl-white highlights on #000000.",
    ),
    HaloSpec(
        50,
        "daodo_halo_50_k_twin_tides",
        "keystone",
        "Twin Tides Crescent Wave Halo",
        (
            "An elegant circular twin-wave halo formed by two graceful symmetrical silver-and-teal "
            "crescent tidal waves curving head-to-tail around a clean hollow center like a living "
            "water-current cycle, accented with sparkling droplets."
        ),
        "Luminous silver-white foam crests, translucent sea-teal and aquamarine water curves, bright cyan mist on #000000.",
    ),
    HaloSpec(
        51,
        "daodo_halo_51_k_frost_seal",
        "keystone",
        "Frost Seal Hexagonal Mandala",
        (
            "A razor-crisp circular glacial mandala halo: an intricate symmetrical six-pointed "
            "hexagonal snowflake frost-lock lattice of sharp crystalline ice prisms surrounded by "
            "drifting sub-zero frozen mist and diamond frost sparkles."
        ),
        "Crisp crystalline glacier-blue, translucent diamond ice-cyan, dazzling pure frost-white facets on #000000.",
    ),
    HaloSpec(
        52,
        "daodo_halo_52_k_thousand_talismans",
        "keystone",
        "Thousand Talismans Orbiting Ribbon Halo",
        (
            "A dramatic circular Daoist array halo of glowing blank translucent cinnabar-and-gold "
            "energy ribbons and clean rectangular light-slips orbiting gracefully in a vortex ring "
            "with geometric starburst seal-lines. CRITICAL: every ribbon and slip is 100% BLANK "
            "pure glowing energy—STRICTLY ZERO text, ZERO hanzi, ZERO calligraphy, ZERO symbols!"
        ),
        "Glowing cinnabar-vermilion energy ribbons, luminous imperial gold trim, warm amber spark trails on #000000.",
    ),
    HaloSpec(
        53,
        "daodo_halo_53_k_ageless_pine",
        "keystone",
        "Ageless Pine / Spirit Garden Wreath Halo",
        (
            "A serene, ancient circular spirit-botanical wreath halo woven from luminous painterly "
            "emerald pine-needle boughs, gracefully curving spirit-vines, and tiny glowing jade-gold "
            "immortal buds encircling a dark hollow center."
        ),
        "Lush luminous evergreen-emerald, radiant spring-jade pine needles, delicate golden-dew life motes on #000000.",
    ),
    HaloSpec(
        54,
        "daodo_halo_54_k_strangling_vines",
        "keystone",
        "Strangling Vines Thorny Briar Spiral",
        (
            "A fierce organic circular briar halo: coiling tangled dark-jade thorny vines and sharp "
            "glowing viridian bramble tendrils spiraling outward with taut predatory energy around "
            "a luminous dark-green hollow ring."
        ),
        "Deep shadowy jade-green, vivid glowing viridian thorn edges, electric chartreuse-emerald highlight filaments on #000000.",
    ),
    HaloSpec(
        55,
        "daodo_halo_55_k_ten_thousand_poisons",
        "keystone",
        "Ten Thousand Poisons Venom Burst",
        (
            "A virulent, unmistakable circular alchemy-venom halo: bursting wisps of acid-chartreuse "
            "toxin plumes and swirling toxic magenta-violet vapors erupting around a hollow ring, "
            "dotted with glowing venomous bubble droplets."
        ),
        "Vivid acid-chartreuse green clashing dramatically with electric toxic magenta-violet and bright neon-lime highlights on #000000.",
    ),
    HaloSpec(
        56,
        "daodo_halo_56_k_sun_and_rain",
        "keystone",
        "Sun and Rain Harmonious Split Halo",
        (
            "A poetic circular dual-hemisphere halo: the upper-left half radiates warm golden solar "
            "sunbeams and sunlit clouds, seamlessly blending at the join into the lower-right half "
            "of cool turquoise rain-mist, shimmering water ripples, and falling silver raindrop streaks."
        ),
        "Warm radiant solar-gold and amber on one half blending harmoniously into luminous turquoise-aqua and silver rain-cyan on the opposite half on #000000.",
    ),
    HaloSpec(
        57,
        "daodo_halo_57_k_heavens_eye_yang",
        "keystone",
        "Heaven's Eye / Utmost Yang Celestial Astrolabe",
        (
            "A majestic imperial celestial-yang halo: ornate concentric golden astrolabe rings, "
            "radiant solar eye-ring arcs, and grand 12-point sovereign sunbeams blazing symmetrically "
            "around a luminous hollow circular center. Strictly geometric celestial rings, ZERO text or numbers."
        ),
        "Imperial sovereign gold, blazing sunlit champagne-amber, incandescent pure white-gold solar rays on #000000.",
    ),
    HaloSpec(
        58,
        "daodo_halo_58_k_hidden_moon_yin",
        "keystone",
        "Hidden Moon / Utmost Yin Crescent Eclipse",
        (
            "A haunting, serene lunar-eclipse circular halo: a razor-crisp incandescent silver-white "
            "crescent eclipse arc hugging a dark circular void center, framed by sweeping deep "
            "indigo-violet umbral cloud wisps and distant pale moon-stars."
        ),
        "Luminous silver-white lunar crescent rim, deep twilight indigo-violet umbral mist, cool pale ice-lavender starlight on #000000.",
    ),
    HaloSpec(
        59,
        "daodo_halo_59_k_primordial_chaos",
        "keystone",
        "Primordial Chaos Prismatic Taiji Lotus",
        (
            "A transcendent circular cosmic-chaos signature halo: an opalescent prismatic crystal "
            "lotus interlaced with a subtle fluid swirling Taiji light-current, radiating iridescent "
            "multi-elemental rays and stardust around a crystalline hollow center. ZERO text or characters."
        ),
        "Opalescent pearl-white core refracting luminous jade, celestial gold, amethyst-violet, and sapphire-cyan prismatic light on #000000.",
    ),
    # =========================================================================
    # 60 — Dedicated Allocation Awakening Pulse (1)
    # =========================================================================
    HaloSpec(
        60,
        "daodo_halo_60_awakening_pulse",
        "pulse",
        "Radiant Awakening Starburst Shockwave Ring",
        (
            "An exhilarating circular node-awakening flash: a crisp thin incandescent white-gold "
            "circular shockwave ring expanding radially outward with sharp symmetrical starburst "
            "glare spikes, delicate light-refraction arcs, and sparkling golden stardust flecks "
            "around a completely clean dark hollow center."
        ),
        "Blinding pure white-gold incandescent core ring, radiant champagne-gold sunburst spikes, fine warm starlight flecks on #000000.",
    ),
)

assert len(HALO_SPECS) == 50, f"Expected 50 specs, got {len(HALO_SPECS)}"
assert not ({s.halo_id for s in HALO_SPECS} & PROTECTED_BASE_HALOS), "Collision with protected base halos!"


def read_openai_api_key() -> str:
    """Read OPENAI_API_KEY from Windows HKCU\\Environment (fallback os.environ). Never prints it."""
    if sys.platform == "win32":
        try:
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as rk:
                val, _ = winreg.QueryValueEx(rk, "OPENAI_API_KEY")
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
            + random.uniform(0.10, 0.35)
        )
    if wait_sec > 0.0:
        time.sleep(wait_sec)


def build_prompt(spec: HaloSpec) -> str:
    """Assemble the complete OpenAI generation prompt for one Dao Do halo."""
    role_block = ROLE_GUIDANCE[spec.role]
    return (
        f"{SHARED_PREAMBLE}\n\n"
        f"{role_block}\n\n"
        f"HALO SUBJECT ({spec.title}): {spec.subject_prompt}\n\n"
        f"COLOR PALETTE: {spec.palette_prompt}"
    )


def _call_openai_once(api_key: str, prompt: str) -> bytes:
    """Invoke OpenAI POST /v1/images/generations strictly with gpt-image-2.6-sunburst & quality='low'."""
    # Hard safety invariant against policy violation:
    assert OPENAI_MODEL == "gpt-image-2.6-sunburst"
    assert OPENAI_QUALITY == "low"
    assert OPENAI_SIZE == "1024x1024"

    payload = json.dumps(
        {
            "model": OPENAI_MODEL,
            "prompt": prompt,
            "size": OPENAI_SIZE,
            "quality": OPENAI_QUALITY,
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
        raise RuntimeError(f"OpenAI images/generations returned empty data for {OPENAI_MODEL}")
    first = data_list[0]
    b64_val = first.get("b64_json")
    if isinstance(b64_val, str) and b64_val:
        return base64.b64decode(b64_val)
    url_val = first.get("url")
    if isinstance(url_val, str) and url_val:
        with urllib.request.urlopen(url_val, timeout=120) as dl:
            return dl.read()
    raise RuntimeError("OpenAI response missing b64_json and url")


def generate_with_backoff(spec: HaloSpec, api_key: str, max_attempts: int = 8) -> bytes:
    """Call OpenAI images/generations with exponential backoff on transient errors."""
    prompt = build_prompt(spec)
    last_err = ""
    for attempt in range(max_attempts):
        _wait_for_request_slot()
        try:
            return _call_openai_once(api_key=api_key, prompt=prompt)
        except urllib.error.HTTPError as exc:
            status_code = exc.code
            err_body = exc.read().decode("utf-8", errors="replace")[:320]
            last_err = f"HTTP {status_code}: {err_body}"
            if status_code in (429, 500, 502, 503, 504) and attempt < max_attempts - 1:
                base = 7.0 if status_code == 429 else 3.5
                delay = min(90.0, (base * (2**attempt)) + random.uniform(0.6, 2.2))
                if status_code == 429:
                    _wait_for_request_slot(extra_cooldown=min(20.0, delay * 0.45))
                print(
                    f"[{spec.halo_id}] HTTP {status_code} (attempt {attempt + 1}/{max_attempts}); "
                    f"backoff {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break
        except Exception as exc:
            last_err = str(exc)[:260]
            if attempt < max_attempts - 1:
                delay = min(60.0, (3.5 * (2**attempt)) + random.uniform(0.5, 1.8))
                print(
                    f"[{spec.halo_id}] Transient error (attempt {attempt + 1}/{max_attempts}); "
                    f"backoff {delay:.1f}s...",
                    flush=True,
                )
                time.sleep(delay)
                continue
            break
    raise RuntimeError(f"OpenAI generation failed for {spec.halo_id}: {last_err}")


def _build_radial_cosine_mask(size: int, r_inner: float = 0.78, r_outer: float = 0.98) -> np.ndarray:
    """Build smooth circular radial cosine falloff mask: 1.0 for r<=r_inner, 0.0 for r>=r_outer."""
    coords = (np.arange(size, dtype=np.float32) + 0.5) / (size * 0.5) - 1.0
    yy, xx = np.meshgrid(coords, coords, indexing="ij")
    rr = np.sqrt(xx * xx + yy * yy)
    t = np.clip((rr - r_inner) / max(1e-6, r_outer - r_inner), 0.0, 1.0)
    mask = 0.5 * (1.0 + np.cos(math.pi * t))
    mask[rr >= r_outer] = 0.0
    mask[rr <= r_inner] = 1.0
    return mask.astype(np.float32)


_RADIAL_MASK_512 = _build_radial_cosine_mask(FINAL_SIZE, r_inner=0.78, r_outer=0.98)


def _measure_border_max(arr_u8: np.ndarray) -> int:
    return int(
        max(
            arr_u8[0, :, :].max(),
            arr_u8[-1, :, :].max(),
            arr_u8[:, 0, :].max(),
            arr_u8[:, -1, :].max(),
        )
    )


def _measure_dynamic_range(arr_u8: np.ndarray) -> int:
    return int(arr_u8.max()) - int(arr_u8.min())


def postprocess_halo(raw_img: Image.Image) -> tuple[Image.Image, dict[str, Any]]:
    """Deterministically clean raw 1024x1024 PNG into 512x512 RGB additive halo.

    Steps:
      1. LANCZOS downscale to 512x512 RGB.
      2. Adaptive corner-floor pedestal subtraction (95th percentile across 4x 24x24
         outer corners, clamped to [8.0, 36.0] per channel) so any dark haze becomes
         true #000000 black without crushing luminous wisps.
      3. Smooth circular radial cosine edge feathering (r=0.78..0.98 -> hard 0 outside 0.98)
         guaranteeing bdr == 0 and seamless circular fadeout.
      4. Highlight stretch if peak channel < 252 so dr >= 230 (typically 255).
    """
    src = raw_img.convert("RGB")
    resized = src.resize((FINAL_SIZE, FINAL_SIZE), Image.Resampling.LANCZOS)
    arr = np.asarray(resized, dtype=np.float32)

    # 1. Adaptive corner-floor pedestal per RGB channel
    c = 24
    corners = np.concatenate(
        [
            arr[:c, :c, :].reshape(-1, 3),
            arr[:c, -c:, :].reshape(-1, 3),
            arr[-c:, :c, :].reshape(-1, 3),
            arr[-c:, -c:, :].reshape(-1, 3),
        ],
        axis=0,
    )
    corner_p95 = np.percentile(corners, 95, axis=0)
    floor = np.clip(np.maximum(corner_p95 + 3.0, 8.0), 8.0, 36.0)
    scale = 255.0 / (255.0 - floor)
    cleaned = np.clip((arr - floor[None, None, :]) * scale[None, None, :], 0.0, 255.0)

    # 2. Smooth circular radial cosine feathering (r = 0.78 .. 0.98)
    feathered = cleaned * _RADIAL_MASK_512[:, :, None]

    # 3. Highlight stretch so peak reaches 255 (guaranteeing dr >= 230)
    peak = float(feathered.max())
    if peak > 1.0 and peak < 252.0:
        feathered = np.clip(feathered * (255.0 / peak), 0.0, 255.0)

    # Guarantee outermost 4px perimeter is strictly 0 before encoding
    feathered[:4, :, :] = 0.0
    feathered[-4:, :, :] = 0.0
    feathered[:, :4, :] = 0.0
    feathered[:, -4:, :] = 0.0

    out_u8 = np.clip(np.rint(feathered), 0, 255).astype(np.uint8)
    final_img = Image.fromarray(out_u8, mode="RGB")
    metrics = {
        "corner_floor": [round(float(x), 1) for x in floor],
        "pre_encode_bdr": _measure_border_max(out_u8),
        "pre_encode_dr": _measure_dynamic_range(out_u8),
        "mean_luma": round(float((0.299 * out_u8[:, :, 0] + 0.587 * out_u8[:, :, 1] + 0.114 * out_u8[:, :, 2]).mean()), 2),
    }
    return final_img, metrics


def encode_clean_webp(img: Image.Image, quality: int = WEBP_QUALITY) -> tuple[bytes, int, int]:
    """Encode RGB WebP q=90 and verify decoded bdr==0 and dr>=230."""
    best_bytes: bytes | None = None
    best_bdr = 999
    best_dr = 0
    for meth in (6, 4, 2, 0):
        buf = io.BytesIO()
        img.save(buf, format="WEBP", quality=quality, method=meth)
        data = buf.getvalue()
        dec = np.asarray(Image.open(io.BytesIO(data)).convert("RGB"), dtype=np.uint8)
        bdr = _measure_border_max(dec)
        dr = _measure_dynamic_range(dec)
        if bdr < best_bdr or (bdr == best_bdr and dr > best_dr):
            best_bdr = bdr
            best_dr = dr
            best_bytes = data
        if bdr == 0 and dr >= MIN_DYNAMIC_RANGE:
            return data, bdr, dr
    assert best_bytes is not None
    return best_bytes, best_bdr, best_dr


def measure_saved_webp(path: Path) -> dict[str, Any]:
    img = Image.open(path).convert("RGB")
    arr = np.asarray(img, dtype=np.uint8)
    return {
        "width": img.width,
        "height": img.height,
        "size_kb": round(path.stat().st_size / 1024.0, 2),
        "bdr": _measure_border_max(arr),
        "dr": _measure_dynamic_range(arr),
        "mean": round(float(arr.mean()), 1),
    }


def process_one(
    spec: HaloSpec,
    api_key: str,
    rebuild_only: bool = False,
    skip_existing: bool = False,
) -> dict[str, Any]:
    """Generate (or load raw), postprocess, and save one Dao Do halo WebP."""
    if spec.halo_id in PROTECTED_BASE_HALOS:
        raise RuntimeError(f"Refusing to overwrite protected base halo: {spec.halo_id}")

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    if skip_existing and spec.output_path.exists() and not rebuild_only:
        st = measure_saved_webp(spec.output_path)
        return {
            "halo_id": spec.halo_id,
            "status": "skipped",
            "elapsed_sec": 0.0,
            **st,
        }

    t0 = time.perf_counter()
    if rebuild_only:
        if not spec.raw_path.exists():
            raise FileNotFoundError(f"Raw cached PNG missing: {spec.raw_path}")
        raw_img = Image.open(spec.raw_path).convert("RGB")
    else:
        raw_bytes = generate_with_backoff(spec, api_key=api_key)
        raw_img = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
        raw_img.save(spec.raw_path, format="PNG")

    final_img, _pp = postprocess_halo(raw_img)
    webp_bytes, bdr, dr = encode_clean_webp(final_img, quality=WEBP_QUALITY)
    spec.output_path.write_bytes(webp_bytes)
    st = measure_saved_webp(spec.output_path)
    elapsed = round(time.perf_counter() - t0, 1)

    return {
        "halo_id": spec.halo_id,
        "status": "rebuilt" if rebuild_only else "generated",
        "elapsed_sec": elapsed,
        **st,
    }


def _load_fonts() -> tuple[Any, Any, Any]:
    try:
        return (
            ImageFont.truetype("arial.ttf", 22),
            ImageFont.truetype("arial.ttf", 13),
            ImageFont.truetype("arial.ttf", 11),
        )
    except OSError:
        d = ImageFont.load_default()
        return d, d, d


def build_contact_sheet_5x5(
    specs: tuple[HaloSpec, ...],
    out_path: Path,
    title: str,
) -> Path:
    """Build a 5x5 labeled contact sheet PNG for 25 halos."""
    assert len(specs) == 25, f"Expected 25 specs for 5x5 sheet, got {len(specs)}"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    font_title, font_label, font_sub = _load_fonts()

    cols = 5
    rows = 5
    tile_size = 280
    label_h = 34
    gap_x = 14
    gap_y = 14
    pad = 20
    title_h = 42

    canvas_w = pad * 2 + cols * tile_size + (cols - 1) * gap_x
    canvas_h = title_h + pad + rows * (label_h + tile_size) + (rows - 1) * gap_y + pad

    sheet = Image.new("RGB", (canvas_w, canvas_h), (8, 9, 12))
    draw = ImageDraw.Draw(sheet)
    draw.text((pad, 12), title, fill=(245, 236, 210), font=font_title)

    role_colors = {
        "mastery": (145, 220, 210),
        "notable": (245, 210, 120),
        "keystone": (255, 165, 120),
        "pulse": (255, 255, 220),
    }

    for idx, spec in enumerate(specs):
        r, c = divmod(idx, cols)
        x = pad + c * (tile_size + gap_x)
        y_label = title_h + pad + r * (label_h + tile_size + gap_y)
        y_tile = y_label + label_h

        short_id = spec.halo_id.replace("daodo_halo_", "")
        draw.text(
            (x, y_label),
            f"{spec.index:02d}. {short_id}",
            fill=role_colors.get(spec.role, (255, 255, 255)),
            font=font_label,
        )

        if spec.output_path.exists():
            im = Image.open(spec.output_path).convert("RGB")
            st = measure_saved_webp(spec.output_path)
            meta = f"{st['size_kb']:.1f}KB bdr={st['bdr']} dr={st['dr']} [{spec.role}]"
            meta_col = (160, 195, 175) if (st["bdr"] == 0 and st["dr"] >= MIN_DYNAMIC_RANGE) else (255, 110, 110)
            draw.text((x, y_label + 16), meta, fill=meta_col, font=font_sub)

            thumb = im.resize((tile_size, tile_size), Image.Resampling.LANCZOS)
            sheet.paste(thumb, (x, y_tile))
            draw.rectangle([x - 1, y_tile - 1, x + tile_size, y_tile + tile_size], outline=(46, 52, 64), width=1)
        else:
            draw.rectangle(
                [x, y_tile, x + tile_size - 1, y_tile + tile_size - 1],
                fill=(38, 12, 12),
                outline=(180, 60, 60),
            )
            draw.text((x + 12, y_tile + tile_size // 2 - 8), "MISSING", fill=(255, 120, 120), font=font_label)

    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def build_all_contact_sheets() -> tuple[Path, Path]:
    p1 = build_contact_sheet_5x5(
        HALO_SPECS[:25],
        CONTACT_SHEET_1,
        "Dao Do Halos — New Batch 1 (11..35: Mastery Auras 11-22 + Notable/Border Coronas 23-35) [gpt-image-2.6-sunburst low]",
    )
    p2 = build_contact_sheet_5x5(
        HALO_SPECS[25:],
        CONTACT_SHEET_2,
        "Dao Do Halos — New Batch 2 (36..60: Border 36 + Keystones/Starts 37-59 + Pulse 60) [gpt-image-2.6-sunburst low]",
    )
    return p1, p2


def _parse_id_list(values: list[str] | None) -> set[str]:
    if not values:
        return set()
    out: set[str] = set()
    for v in values:
        for part in v.split(","):
            s = part.strip()
            if s:
                out.add(s)
    return out


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate 50 PoE-style Dao Do Hand-Painted Halos via OpenAI gpt-image-2.6-sunburst (quality=low ONLY)."
    )
    parser.add_argument("--plan", action="store_true", help="Print generation plan and exit without API calls.")
    parser.add_argument("--workers", type=int, default=6, help="Concurrent OpenAI worker threads (default: 6).")
    parser.add_argument(
        "--only",
        nargs="+",
        default=None,
        help="Subset of halo IDs (comma- and/or space-separated) to generate or rebuild.",
    )
    parser.add_argument(
        "--rebuild-only",
        action="store_true",
        help="Re-run post-processing from cached raw PNGs and rebuild contact sheets without API calls.",
    )
    parser.add_argument(
        "--skip-existing",
        action="store_true",
        help="Skip halos whose output .webp already exists.",
    )
    args = parser.parse_args()

    known_ids = {s.halo_id for s in HALO_SPECS}
    only_ids = _parse_id_list(args.only)
    unknown = sorted(only_ids - known_ids)
    if unknown:
        print(f"Unknown halo ID(s): {', '.join(unknown)}", file=sys.stderr)
        return 2

    target_specs = [s for s in HALO_SPECS if not only_ids or s.halo_id in only_ids]

    if args.plan:
        print(
            f"Dao Do Halos Plan: {len(target_specs)}/50 halos | model={OPENAI_MODEL} | "
            f"size={OPENAI_SIZE} | quality={OPENAI_QUALITY} | output={OUTPUT_DIR}"
        )
        for s in target_specs:
            exists = "EXISTS" if s.output_path.exists() else "NEW"
            raw_ex = "RAW" if s.raw_path.exists() else "---"
            print(f"  {s.index:02d}. [{s.role:8s}] {s.halo_id:40s} ({exists:6s} {raw_ex}) — {s.title}")
        return 0

    api_key = "" if args.rebuild_only else read_openai_api_key()
    print(
        f"Dao Do Halos Generator (OpenAI ONLY): {len(target_specs)}/50 halo(s) | "
        f"model={OPENAI_MODEL} | size={OPENAI_SIZE} | quality={OPENAI_QUALITY} | "
        f"workers={args.workers} | rebuild_only={args.rebuild_only} | skip_existing={args.skip_existing}",
        flush=True,
    )

    results: list[dict[str, Any]] = []
    errors: list[tuple[str, str]] = []
    max_workers = max(1, min(10, args.workers))

    with concurrent.futures.ThreadPoolExecutor(max_workers=max_workers) as pool:
        fmap = {
            pool.submit(
                process_one,
                spec,
                api_key,
                args.rebuild_only,
                args.skip_existing,
            ): spec
            for spec in target_specs
        }
        for fut in concurrent.futures.as_completed(fmap):
            spec = fmap[fut]
            try:
                res = fut.result()
                results.append(res)
                print(
                    f"[{res['status'].upper():9s}] {spec.index:02d} {spec.halo_id:38s} | "
                    f"{res['width']}x{res['height']} | {res['size_kb']:5.1f}KB | "
                    f"bdr={res['bdr']} dr={res['dr']:3d} mean={res['mean']:4.1f} | {res['elapsed_sec']}s",
                    flush=True,
                )
            except Exception as exc:
                errors.append((spec.halo_id, str(exc)))
                print(f"[ERROR    ] {spec.index:02d} {spec.halo_id:38s} | {exc}", file=sys.stderr, flush=True)

    p1, p2 = build_all_contact_sheets()
    print(f"\nContact sheet 1: {p1}", flush=True)
    print(f"Contact sheet 2: {p2}", flush=True)
    print(f"Summary: {len(results)}/{len(target_specs)} succeeded | {len(errors)} failed", flush=True)
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
