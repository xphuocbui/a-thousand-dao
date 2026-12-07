#!/usr/bin/env python3
"""Phase 4B+ — Creator Pack (192 kbps) Special Skills SFX Expansion & LUFS OGG Normalizer.

Generates, normalizes (`-16 LUFS` / `-1.5 dBTP`, `libvorbis -q:a 5`, `44.1 kHz`, silence trim
+ `10 ms` micro-fades), installs, and verifies 298 bespoke Creator-grade (`mp3_44100_192`)
combat SFX clips across 4 categories:

  1. 126 Tier-2 Grand / Profound Arts (`assets/audio/sfx/combat/t2/<art_id>.ogg`, 1.20–1.50s)
  2.  88 Unique Live Ward clips (`assets/audio/sfx/combat/ward_unique/<slug>_{raise,shatter}.ogg`,
      44 wards × 2, 0.90–1.30s)
  3.  26 Spirit Beasts & Insect Swarms (`assets/audio/sfx/combat/companions/<id>.ogg`, 0.85–1.20s)
  4.  58 Upgraded Tier-3 Apex Ultimates + Heavenly Tribulation
      (`assets/audio/sfx/combat/hero/<id>.ogg`, 1.80–2.30s, Creator 192 kbps multi-phase masters)

Safety & Credit Guardrails:
  - Always requests `output_format=mp3_44100_192` + explicit `duration_seconds`.
  - Enforces HARD_CREDIT_CAP <= 25,000 credits (checked before live spend).
  - Caches every raw `.mp3` under gitignored `build/vfx-sfx-staging/sfx_creator_plus/raw/`
    before normalizing so retries/resumes never double-bill.
  - Queries `GET /v1/user/subscription` before & after live spend.
  - Reads `ELEVENLABS_API_KEY` from `os.environ` with Windows `HKCU\\Environment` fallback
    and NEVER prints or logs the key value.
  - Uses `ThreadPoolExecutor(max_workers=4)` with exponential backoff on HTTP 429 / 5xx.

Usage (from repo root):
  python -I tools/asset-pipeline/sfx/gen_special_sfx_creator.py --plan
  python -I tools/asset-pipeline/sfx/gen_special_sfx_creator.py --confirm-spend --workers 4 --install --update-recipes
  python -I tools/asset-pipeline/sfx/gen_special_sfx_creator.py --verify-only
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import datetime as dt
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
SFX_RECIPES_JSON = REPO_ROOT / "assets" / "data" / "sfx_recipes.json"
COMBAT_LIBRARY_JSON = REPO_ROOT / "assets" / "data" / "combat_library.json"
LINH_THU_JSON = REPO_ROOT / "assets" / "data" / "creatures_linh_thu.json"
LINH_TRUNG_JSON = REPO_ROOT / "assets" / "data" / "creatures_linh_trung.json"
INSTALL_AUDIO_PY = REPO_ROOT / "tools" / "audio" / "install_audio.py"
DEFAULT_STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "sfx_creator_plus"
ASSETS_SFX_DIR = REPO_ROOT / "assets" / "audio" / "sfx"

ELEVENLABS_SFX_ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation"
ELEVENLABS_SUBSCRIPTION_ENDPOINT = "https://api.elevenlabs.io/v1/user/subscription"
ELEVENLABS_MODEL_ID = "eleven_text_to_sound_v2"
ELEVENLABS_OUTPUT_FORMAT = "mp3_44100_192"

# ElevenLabs Sound Effects v2 conservative billing cap & observed Creator rate.
CONSERVATIVE_CREDITS_PER_SEC = 40.0
OBSERVED_CREATOR_CREDITS_PER_SEC = 11.0
HARD_CREDIT_CAP = 25000


@dataclass(frozen=True)
class CreatorSfxSpec:
    """Single Creator-pack (192 kbps) ElevenLabs SFX specification."""

    stem: str  # relative to assets/audio/sfx/, e.g. combat/t2/anvil-blow
    category: str  # t2_art | ward_unique_raise | ward_unique_shatter | companion | hero_t3_upgrade
    duration_sec: float
    prompt_influence: float
    prompt: str


# Deterministic ASCII slug map for the 4 base wards whose IDs contain spaces/diacritics.
WARD_ID_TO_SLUG_OVERRIDES: dict[str, str] = {
    "Black Tortoise Shell (Huyền Quy Giáp)": "black-tortoise-shell",
    "Golden Bell (Kim Chung Tráo)": "golden-bell",
    "Golden Light Shield (Kim Quang Thuẫn)": "golden-light-shield",
    "Qi-Scattering Robe (Tán Khí Bào)": "qi-scattering-robe",
}


def ward_id_to_slug(ward_id: str) -> str:
    """Convert any live ward ID into a clean deterministic lowercase ASCII slug."""
    if ward_id in WARD_ID_TO_SLUG_OVERRIDES:
        return WARD_ID_TO_SLUG_OVERRIDES[ward_id]
    slug = re.sub(r"[^a-z0-9]+", "-", ward_id.strip().lower()).strip("-")
    if not slug:
        raise ValueError(f"Empty slug for ward_id={ward_id!r}")
    return slug


# =============================================================================
# 1. All 126 Tier-2 Grand / Profound Arts (`combat/t2/<art_id>.ogg`, 1.20–1.50s)
# =============================================================================
T2_EXACT_SPECS: dict[str, tuple[float, str]] = {
    "a-branch-in-spring": (
        1.30,
        "Verdant spring branch bursting swiftly into toxic spirit vines: crisp snapping bamboo twig, blooming rustling petals with subtle venomous hiss, and clear jade wind-chime resonance, xianxia martial technique SFX, clean studio mix, no music",
    ),
    "a-thousand-sleeves": (
        1.35,
        "Billowing flurry of silk martial robes whipping through wind like hidden swords: layered crisp silk sleeve snaps, whistling wind-blade flutter, and sharp fleeting steel glint, wuxia movement technique SFX, clean studio mix, no music",
    ),
    "a-thousand-washings": (
        1.40,
        "Relentless river current surging in layered cleansing waves: sweeping torrential cold water rush, rhythmic crashing foam ripples, and crystalline watery shimmer tail, xianxia water art SFX, clean studio mix, no music",
    ),
    "a-thousand-years": (
        1.45,
        "Ancient grudge curse echoing across a millennium: eerie hollow jade pendant chime, drifting spectral lantern sigh drawing vital essence, and somber deep resonant bell hum, dark xianxia curse SFX, clean mix, no music",
    ),
    "anvil-blow": (
        1.40,
        "Colossal celestial blacksmith hammer slamming an iron anvil with thunderous force: heavy rising metallic momentum, deafening ringing steel-on-anvil strike, and crackling thunder-spark shockwave, xianxia metal art SFX, no music",
    ),
    "ash-rebirth": (
        1.35,
        "Phoenix embers flaring back to life from cool ashes: soft whispering cinder crackle igniting into a warm rising spirit-fire seal burst and radiant golden chime rebirth shimmer, xianxia fire art SFX, clean mix, no music",
    ),
    "assay-the-ore": (
        1.20,
        "Master refiner striking spirit ore to test its purity: swift razor-sharp metallic tap, bright singing tempered steel harmonic ring, and crisp sparkling mineral resonance, xianxia metal art SFX, tight dry studio mix, no music",
    ),
    "black-frost-seal": (
        1.45,
        "Forbidden dark-ice curse seal stamping into flesh: ominous freezing wind inhale, shattering obsidian-black crystal frost lance locking into a heavy cold seal thump, and eerie icy chime decay, dark xianxia ice SFX, no music",
    ),
    "blade-sword-rain": (
        1.45,
        "Dozens of flying spirit swords descending like metallic rain: shimmering steel chorus draw, rapid cascading hail of crisp ringing sword-qi slices, and tight resonant steel finish, wuxia sword rain SFX, clean mix, no music",
    ),
    "blight-canker": (
        1.35,
        "Withering wood-poison curse creeping through roots: twisting dry thorny vine crackle, corrosive emerald miasma hiss, and hollow decaying wooden groan with eerie low hum, dark xianxia wood art SFX, clean mix, no music",
    ),
    "blood-fed-pyre": (
        1.45,
        "Sacrificial crimson flame pyre erupting violently: visceral pulsing qi draw feeding a roaring dark-fire explosion, crackling scorching embers, and deep concussive heat wave, xianxia fire art SFX, no music, no gore",
    ),
    "bloodroot-pact": (
        1.40,
        "Crimson thorny spirit roots bursting from soil in a dark pact: dense pulsing heartbeat thump, snapping tangled wood tendrils surging upward with venomous hiss, and resonant earthen snap, xianxia wood art SFX, no music",
    ),
    "body-flesh-seal-slam": (
        1.35,
        "Heavy internal-force body-cultivation palm stamping a living seal: forceful air-compressing inhale, titanic concussive palm-seal slam with bone-deep sub-bass shockwave, and taut martial air ripple, wuxia body art SFX, no music",
    ),
    "body-pledge-drop": (
        1.40,
        "Unbroken iron-body cultivator dropping like a weighted anchor: dense rushing descent, earth-cracking kinetic body-slam impact with dark crimson qi burst, and heavy settled bedrock tremor, wuxia body art SFX, no music",
    ),
    "brimming-cup": (
        1.30,
        "Serene spirit-water vessel filling to the brim into a liquid ward: clear resonant pouring water chime, rising glassy fluid dome hum, and shimmering concentric droplet ring, xianxia water art SFX, clean studio mix, no music",
    ),
    "bronze-answers": (
        1.40,
        "Flying spirit blades answering an ancient bronze bell's call: crisp ringing bronze chime sparking a rapid echoing flurry of sympathetic metallic sword-qi rings across rain-damp air, xianxia metal art SFX, clean mix, no music",
    ),
    "brush-the-sleeve": (
        1.25,
        "Effortless master robe-sleeve sweep deflecting attacks with a cyclone: brisk silk sleeve flick whipping into a clean swirling mountain breeze ward and crisp bamboo wind-chime lift, wuxia wind art SFX, clean mix, no music",
    ),
    "call-the-grain-rain": (
        1.40,
        "Ritual spring rain summoned to cleanse and heal: gentle verdant bamboo flute breath, refreshing sudden patter of warm spirit rain blooming lush leaves, and soothing jade chime glow, xianxia wood heal SFX, no music",
    ),
    "clear-heart-mirror": (
        1.35,
        "Crystalline ice-heart mirror manifesting to calm the soul: pure high frost-glass chime harmonic, shimmering frozen mirror refraction ring, and tranquil cold spirit-wind clarity tail, xianxia ice ward SFX, clean mix, no music",
    ),
    "clouds-rise": (
        1.30,
        "Mountain mists rising effortlessly into a drifting cloud stance: airy spiraling summit breeze swelling outward with soft silk billow and serene hollow jade harmonic float, wuxia stance SFX, clean studio mix, no music",
    ),
    "cold-light-on-iron-mail": (
        1.35,
        "Freezing glint of winter sword-light flashing across iron armor: crisp frosty steel draw, piercing crystalline ice-blade slash ringing off cold iron plate, and sparkling frost shard scatter, xianxia ice sword SFX, no music",
    ),
    "crescent-corona-arc": (
        1.40,
        "Curved solar-eclipse blade of white-gold light and dark umbra slicing through space: shimmering prismatic charge, razor piercing light-and-shadow arc tear, and humming cosmic eclipse shimmer, xianxia chaos art SFX, no music",
    ),
    "crescent-of-red-sand": (
        1.35,
        "Fiery desert blood-sabre sweeping a blazing crimson crescent: gritty whirling red-sand flame rush, fierce curved heavy sabre cleave trailing crackling sparks, and hot sizzling steel ring, wuxia fire sabre SFX, no music",
    ),
    "crucible-guard": (
        1.40,
        "Heavy earthen refining furnace locking into an iron-stone defensive stance: deep rumbling clay-and-iron crucible thud, clanking bronze furnace rings sealing shut, and steady warm metallic hum, xianxia earth-metal SFX, no music",
    ),
    "dawn-flight": (
        1.35,
        "Painted spirit talismans taking wing at sunrise in a formation array: brisk flutter of paper charms igniting in sequence, crisp wooden array chimes locking geometrically, and airy rising morning breeze, xianxia wood array SFX, no music",
    ),
    "deep-lake-stance": (
        1.35,
        "Immense tranquil lake pressure settling into a deep martial stance: resonant submerged water swell, smooth heavy liquid seal settling with calm deep droplet echoes and pure glassy hum, xianxia water stance SFX, no music",
    ),
    "dusk-curtain": (
        1.35,
        "Evening mist curtain unfurling from a healing water talisman: soft paper charm ignition dissolving into a soothing cool river-mist cascade and gentle serene water-bell chime, xianxia water heal SFX, clean studio mix, no music",
    ),
    "earth-mooring-drop": (
        1.45,
        "Heavy iron-stone spirit anchor plummeting into solid earth: whistling downward drop, crushing seismic boulder slam pinning the ground, and slow grinding tectonic mooring lock, xianxia earth art SFX, clean punchy mix, no music",
    ),
    "echo-of-the-dodge": (
        1.25,
        "Swift wind-step leaving a resonant whistling phantom echo behind: crisp snapping breeze dart, agile airy whoosh rebounding with a brief hollow flute-like wind echo, wuxia wind movement SFX, clean dry mix, no music",
    ),
    "echo-wall": (
        1.40,
        "Resonant mountain ravine barrier conjured from a guqin chord: rich plucked silk zither chord expanding into a shimmering acoustic shockwave wall with warm canyon harmonic echo, xianxia musical ward SFX, no music",
    ),
    "empty-green-wets-the-robe": (
        1.40,
        "Lush mountain forest dew drifting across the field to restore vitality: gentle rustling emerald canopy mist, cool sparkling morning dewdrop chimes, and warm restorative verdant qi breeze, xianxia wood field SFX, no music",
    ),
    "five-colour-plumage": (
        1.40,
        "Radiant five-virtue phoenix tail feathers fanning out in luminous spirit fire: sweeping silky flame wingbeat, bright multicolored prismatic ember cascade, and noble melodic fiery shimmer, xianxia fire art SFX, no music",
    ),
    "fixed-pole": (
        1.40,
        "Unshakable northern-pole mountain monolith driving straight down: weighty gathering stone gravity, monumental granite pillar crashing into bedrock with deep iron-stone ring and solid earth thud, xianxia earth art SFX, no music",
    ),
    "flurry-stance": (
        1.30,
        "Rapid afterimage sabre stance flickering with mirrored steel blades: crisp twin steel unsheathe taps, shimmering prismatic blade-reflection swirl, and poised taut metallic hum, wuxia sabre stance SFX, clean mix, no music",
    ),
    "flying-sword": (
        1.35,
        "Summoned spirit flying-sword launching forward like a silver streak: pure singing jian blade activation hum, high-velocity whistling steel flight slice, and crisp resonant sword-qi impact ring, xianxia flying sword SFX, no music",
    ),
    "force-chaos-resonant-shockwave": (
        1.30,
        "Hollow-tide distorted kinetic shockwave pulsing violently: tight eerie vacuum inhale, explosive reverberating void-force pressure blast with warped metallic ring and brief cosmic shimmer, xianxia chaos art SFX, no music",
    ),
    "force-chaos-settle-the-account": (
        1.45,
        "Ruin Ledger dark fate-seal foreclosing an enemy's debt: brisk ghostly ledger snap, ominous heavy obsidian-chaos stamp shattering wards with eerie warped bell resonance and dark crackle, xianxia chaos curse SFX, no music",
    ),
    "full-pool": (
        1.35,
        "Moonlit spirit spring brimming over with restorative water qi: gentle cascading mountain brook swell, luminous clear water-bowl chime pulse, and soothing cool ripple shimmer, xianxia water heal SFX, clean mix, no music",
    ),
    "gale-sprite": (
        1.30,
        "Summoning a playful miniature wind-spirit companion from a charm: crisp talisman snap sparking a lively chirping whistle of swirling mountain gusts and bright tinkling bamboo chimes, xianxia wind summon SFX, no music",
    ),
    "gather-more": (
        1.40,
        "Sinister spirit-wood array drawing dense toxic qi inward before clamping down: swirling rustling foliage vortex, heavy snapping thorny formation lock, and resonant venomous jade hum, xianxia wood art SFX, no music",
    ),
    "gathering-wave": (
        1.35,
        "Curving crescent river wave drawing power and sweeping forward: deep rushing liquid undertow pulling back then surging into a crisp pressurized foaming water arc slash, xianxia water wave SFX, clean mix, no music",
    ),
    "geese-startled-by-the-cold": (
        1.40,
        "Autumn mountain formation locking tightly like startled wild geese wheeling in cold air: brisk wing-flutter breeze, heavy earthen stone-array sigils snapping into protective alignment, and solemn autumn wind chime, xianxia earth array SFX, no music",
    ),
    "glacier-bastion": (
        1.45,
        "Massive glacial ice formation wall rising from frozen ground: deep cracking permafrost rumble, interlocking translucent ice battlements crystallizing sharply into place with bright frost-chime resonance, xianxia ice ward SFX, no music",
    ),
    "gold-buys-the-blow": (
        1.35,
        "Weighted cascade of golden spirit coins forging a stone-solid guard: rich metallic jingle of heavy gold coins swirling swiftly into a dense ringing golden-stone deflection thud, xianxia earth-coin ward SFX, no music",
    ),
    "grain-rain": (
        1.40,
        "Nurturing seasonal downpour spreading across the battlefield: soft cool wind opening into a lush rhythmic rain shower over spirit lotus leaves with clear soothing water-chime overtones, xianxia water heal field SFX, no music",
    ),
    "green-fire-eats-dead-wood": (
        1.35,
        "Eerie emerald alchemical wood-fire steadily consuming dry timber: crisp snapping dry twigs catching an eerie crackling green-flame hiss with slow simmering toxic ember sizzle, xianxia wood-poison art SFX, no music",
    ),
    "hammer-price": (
        1.40,
        "Decisive master smith and auction hammer sealing a heavy metallic verdict: crisp ringing brass gavel-hammer drop turning into a massive resonant forged-steel impact chime and sharp metallic ring, xianxia metal art SFX, no music",
    ),
    "heart-in-the-jade-vessel": (
        1.35,
        "Serene ice-heart sealed inside a pure carved jade vessel: delicate freezing crystal mist settling inside a ringing white-jade bowl with tranquil resonant chime and glassy frost ward hum, xianxia ice stance SFX, no music",
    ),
    "heat-haze": (
        1.35,
        "Shimmering desert heat-mirage seal warping the air: dry rising thermal whoosh, crackling invisible fire-array sigil shimmer distorting air with low pulsing furnace hum, xianxia fire seal SFX, clean mix, no music",
    ),
    "hold-it-down": (
        1.35,
        "Suppressive Taoist jade talisman pinning dark resentment: brisk paper charm flick igniting into a heavy downward stone-jade suppression stamp with taut resonant seal lock and somber hum, xianxia curse seal SFX, no music",
    ),
    "hollow-husk-stance": (
        1.30,
        "Emptying the body into a resonant hollow martial shell: deep inward air-draw hush settling into a dense hollow bamboo-and-stone vibration and calm poised internal qi compression, wuxia force stance SFX, no music",
    ),
    "hollowing-strike": (
        1.35,
        "Devastating internal-force fist blow that caves in defenses from within: tight whipping punch air-cut landing with a deep hollow concussive thump and eerie resonating vacuum echo, wuxia heavy fist SFX, no music",
    ),
    "ice-toll-stamp": (
        1.40,
        "Heavy winter judgment stamp branding freezing debt onto the foe: sharp icy talisman snap followed by a dense frost-carved iron seal slamming down with crackling flash-freeze crunch and cold bell ring, xianxia ice seal SFX, no music",
    ),
    "ink-sediment": (
        1.35,
        "Dark calligraphy ink settling calmly through still mirror-water into a defensive stance: soft fluid ink-brush plunge, smooth rippling water mirror hum, and poised crystalline reflection chime, xianxia water stance SFX, no music",
    ),
    "it-rings-for-you": (
        1.45,
        "Ancient spirit-wood temple bell tolling specifically for the target: deep resonant hollow hardwood and bronze bell strike radiating a lingering verdant protective shockwave and haunting serene overtone, xianxia wood bell SFX, no music",
    ),
    "lay-the-seal": (
        1.35,
        "Swift freezing Taoist seal pressed cleanly onto the air: crisp glacial frost-crystal lock, sharp shattering icicle seal impression, and chilly echoing glass shimmer, xianxia ice seal SFX, clean mix, no music",
    ),
    "lingzhi-spores": (
        1.35,
        "Luminous mountain spirit-mushroom releasing swirling golden healing spores: soft velvety puff bursting into twinkling organic chimes, gentle rustling forest mist, and warm rejuvenating wood qi hum, xianxia wood heal SFX, no music",
    ),
    "lotus-seal-ground": (
        1.40,
        "Frost-lotus formation blooming geometrically across frozen ground: cascading crisp crystalline frost petals snapping open in radial sequence with shimmering frozen glass chimes and biting chill breeze, xianxia ice array SFX, no music",
    ),
    "marrow-siphon-palm": (
        1.35,
        "Sinister internal-force palm strike draining vital qi like a whirlpool: heavy wet-air suction palm slam followed by a tense spiraling inward siphon whoosh and low vibrating force pulse, wuxia drain palm SFX, no music",
    ),
    "metal-earthbind-drop": (
        1.45,
        "Massive weighted iron spirit-anchor dropping to pin the foe: whistling heavy forged iron descent smashing solidly into stone with resounding metallic clang, rattling iron chains, and earth-shaking thud, xianxia metal art SFX, no music",
    ),
    "metal-hundred-edge-flight": (
        1.35,
        "Swarm of tiny razor flying needles and miniature blades weaving rapidly in triple arcs: blinding trio of whistling steel flurries flashing past with bright shimmering metallic sparks, xianxia metal flurry SFX, no music",
    ),
    "moss-in-the-returning-light": (
        1.35,
        "Warm late-afternoon sunbeam illuminating damp forest moss to mend wounds: gentle shimmering golden air swell, blooming soft botanical chime pulse, and tranquil restorative wood resonance, xianxia wood heal SFX, no music",
    ),
    "nirvana-of-the-red-wall": (
        1.45,
        "Blazing crimson phoenix rebirth sweeping off ancient red cliffs: roaring surging furnace wind, sweeping radiant flame-wing burst with crackling fiery embers and triumphant deep bronze shimmer, xianxia fire art SFX, no music",
    ),
    "no-crossing-the-line": (
        1.40,
        "Heavy stone boundary-stele formation snapping an impassable earthen line into place: rapid subterranean granite shift, sharp geometric stone-array lock thump, and authoritative low earthen seal hum, xianxia earth seal SFX, no music",
    ),
    "one-breath-down-the-file": (
        1.30,
        "Disciplined military formation exhaling a single unifying purifying breath: sharp collective martial exhale sweeping cleanly across iron-and-jade array sigils with crisp cleansing chime clarity, wuxia formation cleanse SFX, no music",
    ),
    "one-colour": (
        1.40,
        "Vast autumn horizon and earth merging into one unified heavy formation strike: sweeping expansive mountain wind converging into a solid resonant stone-slate impact and lingering solemn earth hum, xianxia earth art SFX, no music",
    ),
    "open-the-sky": (
        1.45,
        "Sky-splitting heavenly thunderbolt pillar tearing clouds wide open: piercing electric pressure surge, blinding vertical lightning pillar crack striking downward, and resonant booming thunder clap, xianxia thunder art SFX, no music",
    ),
    "pawn-the-pearl": (
        1.35,
        "Luminous spirit-pearl locking into a shimmering golden treasure ward: crisp glassy pearl clink activating a radiant metallic array hum with bright protective bronze-and-jade harmonics, xianxia metal ward SFX, no music",
    ),
    "pay-in-blood": (
        1.35,
        "Fierce crimson blood-sabre arc burning with sacrificial spirit flame: visceral pulse surge feeding a razor-sharp blazing crescent slash with sizzling crimson ember trail, wuxia fire-blood sabre SFX, no music, no gore",
    ),
    "penumbra-eclipse-stride": (
        1.35,
        "Twin solar-light and lunar-shadow footwork stepping across an eclipse ward: eerie gravity-hush step split between bright crystalline shimmer and shadowy void whoosh locking into an astral barrier, xianxia chaos art SFX, no music",
    ),
    "perch-on-the-wutong": (
        1.35,
        "Sacred phoenix wutong tree branches weaving a living protective canopy: graceful rustling spirit boughs unfurling swiftly with warm hollow wood chimes and calm verdant barrier hum, xianxia wood ward SFX, no music",
    ),
    "phantom-sword": (
        1.30,
        "Illusory afterimage sword casting three staggered echoing blade cuts: crisp ghost-steel unsheathe splitting into three rapid shimmering whistling slashes with airy resonant blade echo, wuxia sword flurry SFX, no music",
    ),
    "phoenix-sings-high-ridge": (
        1.45,
        "Noble phoenix song ringing from a blazing mountain ridge: soaring crystalline harmonic guqin-and-flute resonance bursting into radiant shimmering fire ripples and warm majestic golden echo, xianxia fire song SFX, no music",
    ),
    "pill-smoke-ward": (
        1.35,
        "Fragrant emerald alchemy cauldron smoke swirling into a cleansing protective veil: soft bubbling cauldron hiss unfurling into a billowy herbal mist barrier with pure crystalline jade chime, xianxia wood cleanse SFX, no music",
    ),
    "plant-the-stele": (
        1.45,
        "Carved stone boundary stele plunging upright into the battlefield: rushing heavy monolith drop slamming cleanly into bedrock with deep stone thud, flying gravel scatter, and ringing granite lock, xianxia earth formation SFX, no music",
    ),
    "plum-falls-between-notes": (
        1.30,
        "Swift sword-wind flashing precisely between two delicate bamboo flute notes: airy high bamboo-flute trill interrupted by a razor-fast whistling wind-blade cut and drifting petal rustle, wuxia wind-flute sword SFX, no music",
    ),
    "rain-before-the-peal": (
        1.45,
        "Sudden metallic sword-rain clatter heralding a rolling bronze thunder peal: sharp pattering hail of icy steel droplets surging straight into a booming bronze bell shockwave and crackling storm static, xianxia metal-thunder SFX, no music",
    ),
    "rain-through-the-needles": (
        1.40,
        "Cool mountain rain sifting soothingly through dense pine needles: crisp rhythmic water droplets cascading through rustling pine boughs with serene healing water-chime resonance, xianxia water heal field SFX, no music",
    ),
    "read-the-water": (
        1.35,
        "Reading ripples on a still stone-rimmed star lake to foresee blows: single clear droplet striking a glossy dark mirror-pool creating calm crystalline refraction chimes and steady grounded stone hum, xianxia earth-mirror ward SFX, no music",
    ),
    "reckless-gale": (
        1.40,
        "Desperate blood-fueled cyclone charge tearing forward at breakneck speed: fierce howling crimson gale blast with pressurized wind-shear roar, heavy kinetic impact thump, and wild whistling tail, wuxia wind art SFX, no music",
    ),
    "red-sun-descends": (
        1.45,
        "Blazing crimson sunset orb sinking heavily onto the foe: ominous scorching solar pressure swell, heavy radiant bronze-fire seal descending with intense crackling flare and deep resonant sun-gong hum, xianxia fire seal SFX, no music",
    ),
    "relay-the-grid": (
        1.35,
        "Interlocking calligraphic stone formation array shifting and re-locking: brisk rhythmic clicking of carved jade-and-stone tiles snapping cleanly into a new geometric grid with resonant earth array chime, xianxia earth array SFX, no music",
    ),
    "rime-lotus": (
        1.40,
        "Crystalline hoarfrost lotus blooming suddenly and sealing the target in rime: crisp rapid ice-needle crystallization spiraling outward into a sharp frozen blossom burst and delicate sparkling frost ring, xianxia ice seal SFX, no music",
    ),
    "second-brewing": (
        1.35,
        "Refining an elixir a second time inside a warm violet-smoke alchemy furnace: rich simmering cauldron hum condensing into a bright sparkling pill-pop shimmer and warm healing wood-chime glow, xianxia alchemy heal SFX, no music",
    ),
    "sit-against-the-door": (
        1.35,
        "Unmovable frozen threshold stance barring all passage: biting wintry draft slamming a massive frost-bound temple door shut with crisp glacial lock crunch and calm cold iron-ice resonance, xianxia ice ward stance SFX, no music",
    ),
    "sky-of-a-moment-ago": (
        1.45,
        "Reversing water reflection back a heartbeat to undo injury: surreal backward-swirling crystalline water ripple inhale blooming into a pure clear mirror-lake chime and gentle revitalizing mist wash, xianxia water time-heal SFX, no music",
    ),
    "smoke-over-the-burner": (
        1.35,
        "Curling violet alchemical incense smoke drifting off a hot bronze burner: soft glowing coal sizzle, billowing aromatic fire-mist sweep, and warm lingering bronze censer harmonic hum, xianxia fire over-time SFX, no music",
    ),
    "solstice-shadow-seal": (
        1.45,
        "Extreme solstice eclipse seal locking light and shadow in opposition: shimmering twin-tone solar chime colliding with a deep dark-gravity wave thump and eerie hushed cosmic seal resonance, xianxia chaos seal SFX, no music",
    ),
    "soul-ledger-chime": (
        1.45,
        "Forbidden Yellow-Springs bronze spirit bell tolling a name into the ledger of souls: eerie hollow copper temple bell chime, sharp talisman stamp, and haunting cold spectral overtone shiver, dark xianxia soul-bell SFX, no music",
    ),
    "steam-from-the-jacket": (
        1.35,
        "Pressurized alchemical steam venting cleanly from a water-cooled bronze furnace jacket: crisp hissing white steam release softening into warm soothing mist droplets and clear jade chime relief, xianxia water-steam heal SFX, no music",
    ),
    "store-the-culm": (
        1.30,
        "Ancient sixty-year spirit bamboo coiling vitality inside its joints: taut flexing green bamboo creak locking into a buoyant vibrant wooden chime pulse and poised verdant qi hum, xianxia wood buff stance SFX, no music",
    ),
    "struck-it-answers": (
        1.40,
        "Unstruck spirit bronze bell answering an incoming blow with a counter-shockwave: crisp metallic deflection tap immediately blooming into a deep commanding golden bell shockwave ring, xianxia metal bell ward SFX, no music",
    ),
    "swelling-tide-palm": (
        1.40,
        "Heavy internal-force martial palm channeling a surging high tide: roaring gathering river pressure slamming forward with a concussive pressurized water-palm crash and cascading spray, wuxia water palm SFX, no music",
    ),
    "ten-thousand-ravines": (
        1.45,
        "Mighty zither shockwave roaring through ten thousand mountain ravines: explosive taut guqin chord snap unleashing a thunderous cascading sonic air-cleave that echoes across deep cliffs, wuxia sonic force SFX, no music",
    ),
    "the-bell-that-rings-itself": (
        1.45,
        "Autonomous ancient Daoist bell resonating without being struck: mysterious rising metallic hum building spontaneously into a pure sweeping concentric golden-bronze harmonic wave, xianxia metal song SFX, no music",
    ),
    "the-chain-carries-it-down": (
        1.45,
        "Heavy iron temple chain conducting sky lightning straight down through rain: sharp whipping metallic chain rattle instantly crackling with high-voltage thunderbolts slamming down with electric thunderclap, xianxia thunder chain SFX, no music",
    ),
    "the-fifth-month-tune": (
        1.40,
        "Melancholic fifth-month plum-blossom flute melody piercing the soul: haunting breathy bamboo flute harmonic phrase riding a swirling cold mountain wind ripple with ethereal spirit chime tail, xianxia wind-soul song SFX, no music",
    ),
    "the-flowering": (
        1.40,
        "Sixty-year spirit bamboo bursting suddenly into radiant healing blossoms: rapid crisp wooden unfurling wave opening into a luminous cascade of blooming petal chimes and warm life-qi swell, xianxia wood heal SFX, no music",
    ),
    "the-goose-rises-from-the-reeds": (
        1.30,
        "Agile footwork springing gracefully out of rustling riverside reeds: brisk snapping reed rustle, swift lifting wild-goose wingbeat whoosh, and airy crystalline starlight step shimmer, wuxia wood movement SFX, no music",
    ),
    "the-haze-gathers": (
        1.35,
        "Verdant healing valley mist thickening quietly around the cultivator: soft rolling forest breeze condensing into soothing shimmering spirit-mist chimes and gentle warm botanical hum, xianxia wood heal SFX, no music",
    ),
    "the-makers-fold": (
        1.45,
        "Master swordsmith folding glowing meteoric steel in a single devastating strike: blinding furnace hiss and colossal star-iron folding hammer cleave ringing with pure intense celestial steel resonance, xianxia metal heavy SFX, no music",
    ),
    "the-moon-in-the-water": (
        1.35,
        "Illusory lunar reflection shimmering across tranquil water to ward off harm: pure silver droplet ripple expanding into a glassy luminous crescent water-seal hum and calm ethereal chime, xianxia water ward SFX, no music",
    ),
    "the-pot-is-finished": (
        1.40,
        "Water-over-fire alchemy harmony reaching perfect completion: balanced hissing steam and warm crackling cauldron fire resolving into a triumphant radiant bronze seal chime and surging qi buff glow, xianxia fire-water buff SFX, no music",
    ),
    "the-rear-guard-faces-back": (
        1.35,
        "Steadfast rearguard formation pivoting crisply with mirrored shields: rhythmic firm iron-shod pivot step locking protective shields into a sharp reflective metallic chime stance, wuxia formation ward SFX, no music",
    ),
    "the-road-in-a-dream": (
        1.35,
        "Surreal dreamlike misty spear-thrust gliding cleanly through rain: soft shimmering water-chime haze parting suddenly for a fluid supersonic aquatic spear pierce and haunting liquid echo, xianxia water dream spear SFX, no music",
    ),
    "the-second-cup": (
        1.35,
        "Enchanting second cup of spirit wine casting an intoxicating wood charm: delicate porcelain cup clink and pouring liquid swirl blooming into a hypnotic warm jade chime and subtle rustling curse hum, xianxia wood charm SFX, no music",
    ),
    "the-seventh-star-falls": (
        1.45,
        "Army-breaking seventh dipper star descending on a heavy iron spear tip: whistling meteoric metallic plunge, devastating piercing steel spear strike crashing with starlight iron ring and shockwave, xianxia metal spear SFX, no music",
    ),
    "the-star-goes-out": (
        1.40,
        "Extinguishing a constellation seal to snuff out enemy momentum: shimmering celestial starlight metal chime abruptly snuffed by a sharp dark-iron seal snap and hollow cold metallic decay, xianxia metal curse SFX, no music",
    ),
    "the-stars-bow": (
        1.40,
        "Myriad starry stone array markers aligning obediently around an earthen center: cascading geometric jade-and-stone chimes circling into a deeply grounded majestic formation stance hum, xianxia earth array stance SFX, no music",
    ),
    "the-treasure-answers": (
        1.30,
        "Warm-nurtured natal spirit artifact awakening in resonant harmony: pure singing golden-metal artifact chime snapping swiftly into a crisp empowered sword-qi slash and bright loyal steel ring, xianxia metal artifact SFX, no music",
    ),
    "the-water-has-ended": (
        1.35,
        "Tranquil moment where the mountain stream ends and clouds begin, cleansing all affliction: gentle flowing water fading into pure crisp mountain stillness, a single clear jade array chime, and light airy relief, wuxia cleanse SFX, no music",
    ),
    "the-white-wolf-falls": (
        1.40,
        "Fierce mythic forest white-wolf plunging down in a heavy predatory strike: wild howling mountain wind rush, agile ferocious beast pounce crunch, and snapping timber impact thud, xianxia beast-style wood art SFX, no music",
    ),
    "thorn-rain": (
        1.35,
        "Rapid venomous storm of razor spirit-thorns whistling through the air: brisk snapping vine launch unleashing a dense pattering volley of sharp wooden darts with toxic emerald sizzle, xianxia wood-poison volley SFX, no music",
    ),
    "thornling-grove": (
        1.40,
        "Summoning a bristling grove of thorny spirit saplings from a wood talisman: brisk paper charm flare followed by rapid creaking roots bursting upward into snapping thorny brambles and eerie forest rustle, xianxia wood summon SFX, no music",
    ),
    "thunder-quench": (
        1.45,
        "Quenching white-hot forged thunder-steel in storm lightning: blinding sizzling plasma quench hiss exploding into jagged forked electric arcs and a heavy resounding thunder-anvil crack, xianxia thunder heavy SFX, no music",
    ),
    "trailing-gale": (
        1.35,
        "Lingering slowing cyclone barrier binding footsteps in turbulent air: swirling whistling wind-seal locking tight around the target with tense heavy gust drag and hollow air-chime curse, xianxia wind curse seal SFX, no music",
    ),
    "triple-draw": (
        1.40,
        "Explosive three-beat iaijutsu sabre draw ending in a giant descending cleave: three lightning-fast escalating steel unsheathe slashes culminating in one massive heavy iron-cleaving shockwave, wuxia sabre burst SFX, no music",
    ),
    "vault-coin-toss": (
        1.25,
        "Precision flick of a weighted ancient bronze vault coin tearing through air: crisp high metallic coin spin ring, whistling kinetic projectile zip, and sharp ringing brass impact crack, wuxia metal coin SFX, clean dry mix, no music",
    ),
    "walking-ward": (
        1.40,
        "Mobile stone-tile formation shifting smoothly with every footstep: firm grounded stone step sparking a steady orbiting ring of interlocking earthen shield tiles and solid mineral ward hum, xianxia earth ward SFX, no music",
    ),
    "wall-of-red-rock": (
        1.45,
        "Towering glowing red-cliff fire formation rising in an unbroken defensive stance: deep rumbling heated granite rise, snapping fiery array sigils locking firmly, and steady crackling crimson wall aura, xianxia fire stance SFX, no music",
    ),
    "watchmans-gong": (
        1.45,
        "Cold midnight bronze watchman's gong echoing through freezing snow: crisp frosty sword-chime strike on cold brass sending a piercing chilly shockwave toll shimmering with icicle frost across winter air, xianxia ice gong SFX, no music",
    ),
    "water-anchor-falls-on-the-tide": (
        1.45,
        "Colossal iron ship-anchor plunging through crashing waves to drag down foes: heavy iron splash crash into deep churning tide, rattling submerged chains, and booming hydro-seismic impact, xianxia water heavy SFX, no music",
    ),
    "white-heat": (
        1.40,
        "Blinding white-hot star-forge blast sweeping outward: roaring pressurized bellows air surge igniting an incandescent radiant flame wave with intense metallic spark hiss and scorching crackle, xianxia fire forge SFX, no music",
    ),
    "wind-stitch-the-hour": (
        1.30,
        "Razor wind-needle stitching moments of time shut with a swift curse: ultra-fast whistling silk-and-wind thread zip, three crisp needle-snaps sewing air taut, and eerie hollow breeze chime, xianxia wind curse SFX, no music",
    ),
    "wood-fell-the-rotting": (
        1.45,
        "Heavy venomous wood-axe strike felling an ancient rotted spirit trunk: weighty swinging cleave smashing deep into hollow cursed timber with splintering wood crunch, eerie spore hiss, and resonant fall thud, xianxia wood heavy SFX, no music",
    ),
    "wood-seal-of-turning-seasons": (
        1.45,
        "Solemn Daoist wood seal turning the wheel of the four seasons: swirling rustling autumn-to-spring wind sweep locking into a heavy carved sacred-wood array stamp with deep tranquil jade resonance, xianxia wood seal SFX, no music",
    ),
}


# =============================================================================
# 2. All 44 Unique Live Wards (`combat/ward_unique/<slug>_{raise,shatter}.ogg`)
#    Each entry maps exact live `ward_id` -> (raise_sec, raise_prompt, shatter_sec, shatter_prompt)
# =============================================================================
WARD_EXACT_SPECS: dict[str, tuple[float, str, float, str]] = {
    "Black Tortoise Shell (Huyền Quy Giáp)": (
        1.05,
        "Mythic Black Tortoise heavy armored spirit carapace manifesting: deep ancient stone-and-bone plates locking firmly together with compressed martial qi thrum and steady protective bass hum, xianxia ward raise SFX, no music",
        1.20,
        "Mythic Black Tortoise spirit carapace cracking under immense force and shattering violently into tumbling dark-iron shell plates and dispersing internal qi shockwave, xianxia shield break SFX, no music",
    ),
    "Golden Bell (Kim Chung Tráo)": (
        1.05,
        "Legendary Golden Bell martial qi barrier manifesting: resonant ceremonial golden-bronze temple bell toll ringing cleanly into a shimmering unbroken spherical dome hum, xianxia ward raise SFX, clean studio mix, no music",
        1.25,
        "Legendary Golden Bell energy dome fracturing with strained metallic ring then shattering explosively into cascading golden bronze fragments and dispersing sparks, xianxia shield break SFX, no music",
    ),
    "Golden Light Shield (Kim Quang Thuẫn)": (
        1.00,
        "Radiant Golden Light metal spirit shield flashing into form: crisp gleaming steel-light unsheathe locking into a bright crystalline gold-metal faceted barrier with warm harmonic chime, xianxia ward raise SFX, no music",
        1.15,
        "Radiant Golden Light shield cracking in bright prismatic arcs and shattering explosively into ringing metallic shards and dazzling golden sparks, xianxia shield break SFX, no music",
    ),
    "Qi-Scattering Robe (Tán Khí Bào)": (
        1.00,
        "Daoist Qi-Scattering silk robe unfurling a translucent mist veil: graceful snapping silk billow blooming into a soft shimmering air-current curtain that gently disperses pressure, xianxia ward raise SFX, no music",
        1.15,
        "Daoist Qi-Scattering silk veil tearing cleanly under overwhelming impact and scattering outward in a sharp snapping wind burst and fluttering silk hiss, xianxia shield break SFX, no music",
    ),
    "blade-edge-hiding-veil": (
        1.00,
        "Edge-Hiding metallic silk veil manifesting with concealed sword-qi: smooth gliding silk sheath whisper concealing razor-sharp singing steel micro-chimes in a sleek silver barrier, xianxia ward raise SFX, no music",
        1.15,
        "Edge-Hiding metallic veil ripping apart in a flurry of exposed ringing razor steel flashes and shattering silver qi sparks, xianxia shield break SFX, no music",
    ),
    "blade-tortoise-edge-shell": (
        1.05,
        "Tortoise-Edge bladed metal carapace locking into place: interlocking razor-rimmed steel turtle plates sliding shut with crisp metallic clank and sharp sword-qi shell hum, xianxia ward raise SFX, no music",
        1.20,
        "Tortoise-Edge bladed steel shell cracking along welded seams and bursting apart into clattering razor metal scales and ringing sword shards, xianxia shield break SFX, no music",
    ),
    "body-iron-gate-ward": (
        1.05,
        "Heavy Iron-Gate fortress armor ward slamming upright: monumental wrought-iron temple gate bars clanging firmly shut with solid forged-steel resonance and resolute martial thrum, xianxia ward raise SFX, no music",
        1.25,
        "Heavy Iron-Gate fortress ward buckling with groaning forged steel and bursting open in a loud metallic crash of splintered iron bars and ringing echoes, xianxia shield break SFX, no music",
    ),
    "body-mountain-gate-ward": (
        1.10,
        "Monumental Mountain-Gate stone shield rising from bedrock: deep subterranean granite rumble as massive carved temple threshold pillars lock together with heavy earthen thud, xianxia ward raise SFX, no music",
        1.25,
        "Monumental Mountain-Gate stone shield splitting vertically with loud granite fracture crack and collapsing explosively into tumbling rock boulders and dust rumble, xianxia shield break SFX, no music",
    ),
    "body-mountain-hide-shell": (
        1.05,
        "Mountain-Hide earthen stone carapace hardening over the body: dense grinding mineral crust and rocky ridge plates snapping firmly into rugged geological armor with warm tectonic hum, xianxia ward raise SFX, no music",
        1.20,
        "Mountain-Hide rugged stone carapace cracking sharply and exploding outward into flying slate fragments, crumbling gravel, and heavy earthen shock, xianxia shield break SFX, no music",
    ),
    "body-vajra-shell": (
        1.10,
        "Indestructible Buddhist Vajra diamond-metal body shell igniting: pure deep temple brass resonance locking with brilliant crystalline diamond-hard metallic chime and golden hum, xianxia ward raise SFX, no music",
        1.25,
        "Vajra diamond-metal body shell fracturing with a dramatic piercing crystal-and-brass ring before shattering into dazzling golden-diamond shards and resonant shockwave, xianxia shield break SFX, no music",
    ),
    "boulder-shell": (
        1.05,
        "Circling giant boulder ring-mail shell snapping into defensive orbit: heavy rumbling granite stones colliding firmly into a tight interlocking rock barrier with dense mineral thud, xianxia ward raise SFX, no music",
        1.20,
        "Circling boulder stone shell fracturing sharply and blasting outward into crashing smashed rocks, flying pebbles, and deep bass rubble scatter, xianxia shield break SFX, no music",
    ),
    "bulwark-light": (
        0.95,
        "Steadfast Bulwark Light martial shield flaring alive: firm kinetic qi pulse expanding cleanly into a crisp solid glowing force barrier with warm clear chime lock, xianxia ward raise SFX, no music",
        1.15,
        "Bulwark Light kinetic force shield spider-webbing with taut energy snaps and shattering cleanly in a sharp pressurized concussion burst, xianxia shield break SFX, no music",
    ),
    "cinder-veil": (
        1.00,
        "Glowing Cinder Veil swirling up from heated steel mail: crisp dry ember crackle rising swiftly into a shimmering curtain of drifting orange sparks and warm furnace air hum, xianxia ward raise SFX, no music",
        1.15,
        "Glowing Cinder Veil rupturing outward in a sudden fiery ember pop, scattering hissing hot sparks and sharp scorching wind gusts, xianxia shield break SFX, no music",
    ),
    "cloud-veil": (
        0.95,
        "Billowing Cloud Veil robe weaving swirling mountain mist: airy sweeping summit breeze unfurling soft layered wind-curtains with gentle buoyant bamboo whistle, xianxia ward raise SFX, no music",
        1.10,
        "Billowing Cloud Veil wind barrier bursting cleanly into a sudden dispersed mountain gust, snapping air whip, and fading breezy scatter, xianxia shield break SFX, no music",
    ),
    "cloud-walkers-veil": (
        1.00,
        "Cloud-Walker's swift wind-riding mantle snapping into a sleek aerodynamic barrier: high-altitude whistling silk rush locking into a humming vortex wind-shield with crisp chime, xianxia ward raise SFX, no music",
        1.15,
        "Cloud-Walker's vortex wind-shield collapsing with a sharp whipping sonic pop and scattering high-mountain gale gusts, xianxia shield break SFX, no music",
    ),
    "cloudflash-shell": (
        1.05,
        "Stormcloud lightning-forged armored carapace snapping shut: crackling storm static surge locking electric-blue thunder plates into a tight buzzing plasma shell, xianxia ward raise SFX, no music",
        1.20,
        "Cloudflash electric thunder carapace overloading with frantic snapping arcs and exploding into sharp crackling lightning shards and tight thunder pop, xianxia shield break SFX, no music",
    ),
    "force-chaos-hollow-bell-ward": (
        1.10,
        "Eerie Muffled Chaos Hollow Bell manifesting: deep warped bronze bell resonance sounding as if inside a vacuum, locking into a humming dark-eclipse gravity dome, xianxia chaos ward raise SFX, no music",
        1.25,
        "Muffled Chaos Hollow Bell cracking with surreal pitch-warped metallic shimmer and imploding-shattering into dark cosmic fragments and hollow bell overtones, xianxia shield break SFX, no music",
    ),
    "force-chaos-hollow-veil": (
        1.05,
        "Void Hollow Veil robe unfurling an eerie distortion curtain: hushed vacuum gravity inhale stretching a shimmering dark-and-light eclipse veil with subtle cosmic static, xianxia chaos ward raise SFX, no music",
        1.20,
        "Void Hollow Veil tearing open with a sharp reality-ripping warp snap and dispersing dark chaotic phase crackles, xianxia shield break SFX, no music",
    ),
    "force-chaos-null-plate-ward": (
        1.05,
        "Null Plate obsidian-chaos barrier locking geometrically: heavy dull void-metal plates snapping into an eerie sound-dampening astral shell with low eclipse gravity hum, xianxia chaos ward raise SFX, no music",
        1.20,
        "Null Plate chaos armor fracturing with surreal crystalline void-snaps and bursting into dark dispersing eclipse shards and warped bass thump, xianxia shield break SFX, no music",
    ),
    "gate-screen": (
        1.00,
        "Unmoving carved granite Gate Screen planting solidly before the cultivator: resonant sliding stone slab settling upright into bedrock with calm heavy mineral seal thud, xianxia earth ward raise SFX, no music",
        1.20,
        "Carved granite Gate Screen splitting cleanly down the middle with sharp stone crack and shattering into crashing heavy slate slabs and rubble dust, xianxia shield break SFX, no music",
    ),
    "hundred-patch-ward": (
        0.95,
        "Monastic Hundred-Patch martial robe binding together in layered protection: rapid crisp stitched-cloth flutter locking with humble resonant wooden prayer-bead click and firm qi hum, xianxia ward raise SFX, no music",
        1.10,
        "Hundred-Patch martial ward snapping loose along its qi seams with sharp tearing fabric whip, scattering wooden bead clicks, and dispersing kinetic air burst, xianxia shield break SFX, no music",
    ),
    "ice-glacier-shell": (
        1.05,
        "Massive Glacial Ice Plate carapace freezing instantly into armor: loud cracking permafrost freeze locking thick translucent blue-white ice sheets with crisp frosty chime, xianxia ice ward raise SFX, no music",
        1.25,
        "Massive Glacial Ice Plate carapace spider-webbing with tense brittle fractures then exploding violently into cascading razor crystal ice shards and wintry blast, xianxia shield break SFX, no music",
    ),
    "ice-tide-frost-ward": (
        1.05,
        "Hoarfrost Tide crystalline veil sweeping upward like frozen surf: rushing cold spray flash-freezing in midair into a sparkling shimmering frost-lace curtain, xianxia ice ward raise SFX, no music",
        1.20,
        "Hoarfrost Tide frozen curtain shattering explosively into thousands of tinkling delicate frost crystals, icy mist spray, and sharp wintry wind crack, xianxia shield break SFX, no music",
    ),
    "long-road-ward": (
        0.95,
        "Travel-worn Long-Road martial cloak snapping taut with resilient qi: brisk leather-and-linen cloak flourish locking into a steady compact protective wind-and-qi barrier, xianxia ward raise SFX, no music",
        1.10,
        "Long-Road resilient martial cloak ward breaking cleanly with a taut air-snap pop and brisk dispersing dusty wind rush, xianxia shield break SFX, no music",
    ),
    "metal-bronze-peal": (
        1.10,
        "Ancient cast Bronze Peal temple bell sounding its defensive dome: bright crisp hammering strike on weathered bronze blooming into a rich vibrating metallic dome ring, xianxia metal ward raise SFX, no music",
        1.25,
        "Ancient cast Bronze Peal dome ringing sharply under stress then shattering into clanging fractured bronze chunks and bright decaying metallic chime sparks, xianxia shield break SFX, no music",
    ),
    "metal-ironwall-drain": (
        1.05,
        "Heavy Ironwall energy-siphoning metal plate barrier locking upright: clanking thick blackened iron rampart plates sealing tight with low magnetic steel-qi hum, xianxia metal ward raise SFX, no music",
        1.20,
        "Heavy Ironwall metal plate barrier shearing apart with harsh metallic wrench, clanging snapped steel slabs, and discharging sparks, xianxia shield break SFX, no music",
    ),
    "metal-tortoise-scale-shell": (
        1.05,
        "Overlapping metallic Tortoise-Scale spirit armor rippling shut: crisp cascading clink of dozens of gilded iron scales locking tightly into a rounded protective dome, xianxia metal ward raise SFX, no music",
        1.20,
        "Metallic Tortoise-Scale armor shattering apart in a loud cascading hail of ringing detached iron scales and sharp metallic shockwave, xianxia shield break SFX, no music",
    ),
    "phoenix-shell": (
        1.10,
        "Blazing Phoenix-Plume armored fire carapace flaring around the cultivator: sweeping fiery wing-shield rush locking incandescent golden-red flame feathers into a radiant shell, xianxia fire ward raise SFX, no music",
        1.25,
        "Blazing Phoenix-Plume fire carapace bursting violently into a fiery feather-ember explosion, roaring flame pop, and fading warm harmonic phoenix shimmer, xianxia shield break SFX, no music",
    ),
    "settling-dust-shirt": (
        0.95,
        "Earth-spun Settling Dust silk robe cloaking the fighter in soft mineral haze: gentle sifting fine-sand rustle settling smoothly into a calm muffled earthen-veil barrier, xianxia earth ward raise SFX, no music",
        1.15,
        "Settling Dust earthen-veil barrier bursting outward in a sharp puff of gritty exploding dust cloud, snapping cloth, and tumbling fine mineral scatter, xianxia shield break SFX, no music",
    ),
    "smouldering-veil": (
        1.00,
        "Dark Smouldering ash-and-coal flame veil curling steadily upward: low glowing charcoal crackle and muffled hot ember hiss weaving a dense smoky fire curtain, xianxia fire ward raise SFX, no music",
        1.15,
        "Dark Smouldering flame veil bursting apart with a sharp coal-hearth crack, flaring orange sparks, and rushing smoky ash blast, xianxia shield break SFX, no music",
    ),
    "soul-song-seal-clear-mind-ward": (
        1.05,
        "Clear-Mind astral chant veil shimmering silently into place: serene pure high jade-bell harmonic overtone clearing haze into a translucent silver spirit-mind barrier, xianxia soul ward raise SFX, no music",
        1.20,
        "Clear-Mind astral veil fracturing with a sudden hollow glass-and-bell chime snap and scattering shimmering ethereal spirit mist, xianxia shield break SFX, no music",
    ),
    "soul-song-seal-hushed-vigil-ward": (
        1.05,
        "Hushed Vigil night-watch spirit cuirass sealing in eerie calm: soft midnight temple wind hush locking into a solemn low-vibrating spectral jade barrier, xianxia soul ward raise SFX, no music",
        1.20,
        "Hushed Vigil spectral barrier cracking loudly out of silence into a hollow shuddering spirit-bell shatter and cold ghostly wind disperse, xianxia shield break SFX, no music",
    ),
    "soul-song-seal-mourning-veil": (
        1.05,
        "Pale Mourning Veil spectral shroud drifting smoothly around the fighter: haunting hollow spirit-flute sigh weaving fluttering white funeral-silk mist into a cold astral ward, xianxia soul ward raise SFX, no music",
        1.20,
        "Pale Mourning Veil spectral shroud ripping violently with a sharp ghostly fabric tear, eerie hollow chime splinter, and cold dispersing wisp, xianxia shield break SFX, no music",
    ),
    "soul-song-seal-muffled-bell-ward": (
        1.10,
        "Muffled Temple Bell dark soul dome tolling quietly: deep muted antique bronze temple bell resonance wrapped in shadowy spectral mist forming an eerie protective dome, xianxia soul ward raise SFX, no music",
        1.25,
        "Muffled Temple Bell spectral dome cracking with haunted vibrating bronze fracture and shattering into echoing ghostly metallic shards, xianxia shield break SFX, no music",
    ),
    "stormveil-drain": (
        1.00,
        "Crackling Stormveil lightning silk curtain unfolding: sharp snapping static sparks dancing swiftly across billowing charged silk into a humming electric veil, xianxia thunder ward raise SFX, no music",
        1.15,
        "Crackling Stormveil electric silk barrier shorting out in a crisp snapping plasma burst, sizzling scattered arcs, and brisk thunderous pop, xianxia shield break SFX, no music",
    ),
    "thunderclap-toll": (
        1.10,
        "Thunderclap storm-forged bronze bell ringing up a crackling lightning dome: authoritative ringing bell strike instantly wrapped in humming high-voltage storm arcs, xianxia thunder ward raise SFX, no music",
        1.25,
        "Thunderclap lightning bell dome overloading and exploding in a blinding thunderclap crack, shattering ringing metal sparks, and rolling electric discharge, xianxia shield break SFX, no music",
    ),
    "water-layered-cloud": (
        1.00,
        "Layered Cloud brimming water-mist shield unfurling in concentric rings: fluid cascading ripples building layered translucent aquatic vapor curtains with clear water-chime hum, xianxia water ward raise SFX, no music",
        1.15,
        "Layered Cloud water-mist shield popping cleanly into a crashing bursting spray of cascading water droplets and dispersing cool mist hiss, xianxia shield break SFX, no music",
    ),
    "water-rolling-tide-ward": (
        1.05,
        "Rolling Tide water-bell ward surging upward in circling waves: deep swirling river current lifting into a smooth resonant fluid dome with bright watery bell overtone, xianxia water ward raise SFX, no music",
        1.20,
        "Rolling Tide fluid dome bursting open in a loud crashing ocean splash, tumbling pressurized water spray, and echoing droplet scatter, xianxia shield break SFX, no music",
    ),
    "water-undertow-ward": (
        1.05,
        "Dark Undertow deep-water mail spinning an inward current barrier: dense submerged whirlpool pull sealing around the cultivator with heavy fluid pressure hum, xianxia water ward raise SFX, no music",
        1.20,
        "Dark Undertow deep-water barrier collapsing violently in an explosive pressurized hydro-burst, swirling foaming splash, and bubbling recede, xianxia shield break SFX, no music",
    ),
    "windbreak-screen": (
        1.00,
        "Compressed air Windbreak Screen snapping upright like an invisible wall: tight rushing mountain wind slamming together into a firm aerodynamic shield with sharp bamboo whistle lock, xianxia wind ward raise SFX, no music",
        1.15,
        "Compressed Windbreak Screen fracturing with a crisp sonic wind-crack and blasting outward in turbulent swirling cyclone gusts, xianxia shield break SFX, no music",
    ),
    "wood-grave-silk-veil": (
        1.00,
        "Eerie Grave-Silk botanical shroud weaving dry moss and spirit-silk threads: soft rustling antique silk and creeping pale vines interlocking with faint hollow wooden chime, xianxia wood ward raise SFX, no music",
        1.15,
        "Eerie Grave-Silk shroud tearing apart with crisp snapping dry twigs, ripping silken moss veil, and dispersing spooky woodland whisper, xianxia shield break SFX, no music",
    ),
    "wood-heartwood-ward": (
        1.05,
        "Ancient Heartwood living bulwark growing rapidly around the fighter: deep creaking sacred timber rising smoothly with lush leafy rustle and warm resonant wooden chime hum, xianxia wood ward raise SFX, no music",
        1.20,
        "Ancient Heartwood living barrier splintering loudly with heavy cracking timber snap, exploding wood chips, and rustling scattering leaves, xianxia shield break SFX, no music",
    ),
    "wood-ironbark-shell": (
        1.05,
        "Hardened Ironbark spirit-wood cuirass locking rigid bark plates together: dense petrified oak-and-iron bark slabs clamping shut with solid resonant wood-on-stone knock, xianxia wood ward raise SFX, no music",
        1.20,
        "Hardened Ironbark petrified cuirass cracking violently and shattering into flying heavy bark splinters, sharp snapping root shards, and dense wooden crunch, xianxia shield break SFX, no music",
    ),
    "wood-moss-ledger-ward": (
        1.00,
        "Moss-Ledger scholarly spirit-wood robe unfurling protective talisman pages: brisk rustling parchment leaves and damp emerald moss weaving together with calm wooden-jade chime hum, xianxia wood ward raise SFX, no music",
        1.15,
        "Moss-Ledger parchment-and-wood barrier bursting apart in a sharp fluttering shower of torn glowing paper strips, snapping twigs, and soft leafy scatter, xianxia shield break SFX, no music",
    ),
}


# =============================================================================
# 3. All 26 Spirit Beasts & Insect Swarms (`combat/companions/<id>.ogg`, 0.85–1.20s)
#    - 8 Spirit Beast families (creatures_linh_thu.json)
#    - 8 Insect Swarm species (creatures_linh_trung.json)
#    - 8 Iconic sub-species / mythic summons
#    - 2 Generic fallbacks (beast_generic, swarm_generic)
# =============================================================================
COMPANION_EXACT_SPECS: dict[str, tuple[float, str]] = {
    # --- 8 Spirit Beast Families (`creatures_linh_thu.json`) ---
    "crane_raptor": (
        1.05,
        "Noble mythic Spirit Crane and sky raptor diving into combat: piercing majestic crane cry, swift sweeping feathered wingbeat wind-gust, and sharp talon wind-slash strike, xianxia companion SFX, clean studio mix, no music",
    ),
    "spirit_bird": (
        1.00,
        "Luminous mythic Spirit Bird darting in an elemental arc: melodic crystalline avian trill, brisk fluttering shimmering wings, and radiant spirit-feather energy strike, xianxia companion SFX, clean mix, no music",
    ),
    "wolf_hound": (
        1.00,
        "Fierce Spirit Wolf lunging in a razor metallic strike: taut predatory wolf snarl-bark, fast bounding air rush, and sharp tearing steel-fang slash impact, xianxia companion SFX, clean punchy mix, no music",
    ),
    "spirit_steed": (
        1.05,
        "Swift celestial Spirit Steed charging across wind: proud resonant mythic horse whinny, brief thunderous galloping hoof-strikes on air, and kinetic wind-charge impact, xianxia companion SFX, clean mix, no music",
    ),
    "sable_marten": (
        0.90,
        "Agile Frost Sable spirit beast darting in a blinding flash: sharp chittering predatory squeak-hiss, ultra-fast icy zip whoosh, and crisp frosty claw swipe chime, xianxia companion SFX, tight dry mix, no music",
    ),
    "lynx_tiger": (
        1.10,
        "Ferocious White-Metal Spirit Tiger pouncing into battle: powerful resonant feline tiger roar, explosive heavy leaping rush, and devastating metallic claw rend impact, xianxia companion SFX, clean punchy mix, no music",
    ),
    "cattle_turtle": (
        1.15,
        "Massive Earth Spirit Ox and Black Tortoise stomping forward: deep low bellowing earthy grunt, heavy stone-shaking armored charge slam, and dense granite-shell impact thud, xianxia companion SFX, clean mix, no music",
    ),
    "seal_aquatic": (
        1.00,
        "Sleek Aquatic Spirit Beast surging through liquid qi: resonant watery melodic bark-chirp, whipping pressurized water-wave lunge, and crisp splashing icy hydro-impact, xianxia companion SFX, clean mix, no music",
    ),
    # --- 8 Insect Swarm Species (`creatures_linh_trung.json`) ---
    "thiet_khai": (
        1.05,
        "Swarm of Iron-Shell Spirit Beetles slamming in unison: heavy rattling metallic carapace wing-buzz surging forward into a dense clinking steel-chitin crunch and qi-draining scrape, xianxia insect swarm SFX, no music",
    ),
    "han_tam": (
        1.00,
        "Colony of Frost-Silk Spirit Worms launching freezing threads: eerie rapid crystalline icy rustle, whipping subzero silk-web hiss, and delicate sparkling frost-crystal bite chimes, xianxia insect swarm SFX, no music",
    ),
    "huyet_sat": (
        0.95,
        "Cloud of Crimson-Leech Spirit Gnats darting hungrily: frantic high-pitched whining mosquito-swarm hum rushing swiftly into a sharp draining sting-snap and eerie vital siphon hiss, xianxia insect swarm SFX, no music",
    ),
    "xich_diem": (
        1.00,
        "Fluttering cloud of Ember-Wing Spirit Moths scattering burning scales: soft rapid papery wing-flutter igniting into sparkling fiery ember crackles and hot scorching dust flare, xianxia insect swarm SFX, no music",
    ),
    "loi_cham": (
        1.00,
        "Swarm of Thunder-Needle Spirit Hornets diving at lightning speed: aggressive sharp electric-charged hornet buzz snapping into rapid high-voltage needle stings and crackling plasma zaps, xianxia insect swarm SFX, no music",
    ),
    "thon_linh": (
        1.05,
        "Choir of Spirit-Siphon Cicadas pulsing a disruptive qi wave: hypnotic metallic vibrating cicada chorus converging into a sharp spiritual siphon chirp and echoing qi-disruption shimmer, xianxia insect swarm SFX, no music",
    ),
    "bich_doc": (
        1.05,
        "Swarm of Venom-Jade Scarabs scurrying and bursting toxic mist: crisp clicking armored scarab shell swarm rushing forward into a corrosive sizzling emerald poison cloud hiss, xianxia insect swarm SFX, no music",
    ),
    "u_anh": (
        1.00,
        "Silent spectral swarm of Shadow-Veil Moths sweeping in darkness: ghostly velvet wing-flutter whispers dissolving into an eerie hollow shadow-drift ripple and faint astral chill chime, xianxia insect swarm SFX, no music",
    ),
    # --- 8 Iconic Sub-Species & Mythic Summon Variants ---
    "eagle_raptor": (
        1.00,
        "Fierce Golden-Winged Spirit Eagle stooping from the clouds: sharp piercing raptor screech, whistling high-speed dive wind-shear, and crisp armored talon strike impact, xianxia companion SFX, no music",
    ),
    "phoenix_luan": (
        1.15,
        "Celestial Luan-Phoenix spirit bird sweeping radiant light: transcendent soaring musical bird-bell cry, luminous sweeping flame-and-light wing rush, and warm sparkling golden flare, xianxia companion SFX, no music",
    ),
    "frost_wolf": (
        1.05,
        "Winter Spirit Frost-Wolf striking with freezing breath: chilling resonant mountain wolf howl-snarl, rushing icy snow-gale lunge, and crackling frost-fang bite shatter, xianxia companion SFX, no music",
    ),
    "jade_tiger": (
        1.10,
        "Verdant Jade Spirit Tiger roaring through bamboo wind: fierce deep resonant tiger growl-roar, agile snapping wood-wind pounce, and sharp emerald claw-slash impact, xianxia companion SFX, no music",
    ),
    "iron_tortoise": (
        1.15,
        "Ancient Iron-Carapace Spirit Tortoise ramming with defensive power: deep rumbling earthen shell vibration, weighty armored shield-bash thud, and resonant bronze-stone guard echo, xianxia companion SFX, no music",
    ),
    "water_dragon_seal": (
        1.10,
        "Mythic Flood-Dragon aquatic spirit coiling through surging tides: deep echoing watery serpent-dragon hiss-roar, sweeping torrential tidal whip, and booming aquatic splash impact, xianxia companion SFX, no music",
    ),
    "stone_warden": (
        1.15,
        "Animated Mountain Stone Warden sentinel swinging a granite fist: grinding interlocking stone joints, heavy rumbling boulder punch slam, and resonant cavern rock echo, xianxia summon strike SFX, no music",
    ),
    "stormcloud_spirit": (
        1.05,
        "Lively crackling Stormcloud Familiar unleashing miniature lightning: buoyant whistling thundercloud swoop snapping crisp playful electric arcs and tight crackling thunder pop, xianxia summon strike SFX, no music",
    ),
    # --- 2 Generic Fallbacks ---
    "beast_generic": (
        0.95,
        "Agile mythic spirit beast lunging to strike: fierce brief predatory creature growl, swift bounding air-rush whoosh, and crisp claw-and-qi impact hit, xianxia companion SFX, clean studio mix, no music",
    ),
    "swarm_generic": (
        0.95,
        "Mystical spirit insect swarm rushing forward in unison: dense fluttering magical insect wing-buzz sweeping rapidly into a crisp stinging chitinous flurry hit, xianxia companion SFX, clean studio mix, no music",
    ),
}


# =============================================================================
# 4. All 58 Upgraded Tier-3 Apex Ultimates + Heavenly Tribulation
#    (`combat/hero/<id>.ogg`, 1.80–2.30s, Creator 192 kbps multi-phase masters)
# =============================================================================
HERO_T3_CREATOR_SPECS: dict[str, tuple[float, str]] = {
    "combat/hero/tribulation_strike": (
        2.30,
        "Apocalyptic Heavenly Tribulation thunderbolt descending from splitting storm clouds: ominous rising electric sky-pressure and ancient bronze temple gong swell, blinding colossal lightning pillar impact shattering the heavens, and deep rolling mountain thunder decay, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/aftershock-slam": (
        2.05,
        "Colossal earth-shattering martial slam ultimate: deep tectonic qi gather and heavy temple bronze swell, thunderous mountain-splitting granite impact crunch, and cascading rolling seismic aftershock tremor waves fading across cliffs, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/ambush-talisman": (
        1.85,
        "Hidden Daoist spirit talismans springing simultaneously in an apex ambush: hushed spiritual qi inhale followed by three rapid crisp paper seals igniting into a blinding explosive array snare burst and shimmering carved jade lock resonance tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/ash-feather-gale": (
        2.05,
        "Sweeping ashen phoenix flame gale ultimate: deep fiery wind gather and warm bronze shimmer building into a howling crimson flame-vortex eruption packed with crackling embers and a distant noble phoenix harmonic tail, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/blade-thousand-cut-return": (
        2.25,
        "Legendary sea of ten thousand flying spirit-swords ultimate: rising shimmering chorus of ringing jian blades drawing into formation, exploding into a rapid blinding cascade of razor sword-qi cleaves, and resolving in one pure crystalline resonant master-blade ring, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/body-splitting-the-mountain": (
        2.15,
        "Titanic mountain-splitting great-axe body ultimate: heavy pressurized martial qi inhale and deep bronze gong swell, monumental iron-and-bedrock cleaving impact tearing a mountain ridge apart, and echoing tumbling boulder collapse tail, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/branding-seal": (
        1.95,
        "Forbidden spectral soul-branding seal ultimate: eerie rising spirit-lantern hum and hollow bell swell slamming into a scorching deep jade-and-iron soul stamp impact with haunting lingering spectral overtone shimmer, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/broken-sleeve-stroke": (
        1.90,
        "Decisive hidden-sleeve master sword stroke ultimate: poised quiet silk sleeve gather snapping suddenly into a blinding supersonic razor steel cleave cutting straight through wards, followed by a pure lingering cold sword-qi harmonic ring, cinematic wuxia ultimate SFX, no music",
    ),
    "combat/hero/corona-lance-of-totality": (
        2.25,
        "Mythic eclipsed-sun solar corona lance ultimate: eerie cosmic gravity-hush inhale and deep temple bronze swell unleashing a blinding celestial solar-eclipse beam pierce, monumental resonant bell shockwave, and shimmering astral flame harmonic tail, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/crane-edge-draw": (
        1.85,
        "Swift lone-crane iaijutsu master sword draw ultimate: piercing singing steel unsheathe charge erupting into lightning-fast twin razor blade arcs with sweeping crane wing-gust and bright lingering crystalline steel ring, cinematic wuxia ultimate SFX, no music",
    ),
    "combat/hero/earth-mountain-presses-sky": (
        2.20,
        "Monumental celestial mountain seal descending from the heavens: crushing atmospheric gravity swell and deep ceremonial bronze gong bloom, colossal granite mountain seal slamming down with earth-shattering bass impact, and cavernous tectonic echo tail, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/eclipse-heaven-light-slash": (
        2.10,
        "Dual-edged solar-light and lunar-shadow celestial blade ultimate: dazzling prismatic sword-qi charge harmonizing with dark eclipse gravity, sweeping cosmic crescent cleave merging bright crystal chimes and void eruption, and shimmering astral tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/eclipse-mirror-reflection": (
        2.05,
        "Ancient Sun-Moon bronze eclipse mirror firing a focused celestial ray: luminous harmonic mirror alignment and bronze shimmer culminating in a piercing refracted light-and-shadow beam eruption and sparkling crystalline astral decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/exposing-thread": (
        1.85,
        "Sinister chaos fate-thread snapping taut to unravel all wards: eerie hollow silk-string tension draw snapping violently into a sharp reality-ripping curse detonation and dark shimmering unraveling astral hum, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/force-chaos-foreclose": (
        2.10,
        "Ruin Ledger forbidden chaos judgment seal foreclosing fate: ominous dark gravity vacuum swell and muted temple gong leading into a massive obsidian-bronze verdict stamp shattering defenses with chaotic distortion eruption and lingering dark chime tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/frozen-hour-seal": (
        2.00,
        "Time-freezing Daoist winter seal ultimate: crisp decelerating crystalline clockwork chimes slowing to a hush, exploding into a heavy frost-carved jade seal impact thump and surreal suspended icy air harmonic decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/frozen-marrow-pact": (
        2.05,
        "Forbidden crimson-and-glacier blood pact ultimate: deep visceral qi pulse inhale locking into a piercing subzero glacial lance eruption shattering crystal ice plates with hollow freezing resonance tail, cinematic xianxia ultimate SFX, no music, no gore",
    ),
    "combat/hero/general-last-coin-flick": (
        1.80,
        "Deadly final master spirit-coin flick ultimate: poised high ringing brass coin spin draw snapping into a supersonic thunderous metallic bullet tear through air, piercing pinpoint kinetic shockwave crack, and clear lingering brass ring, cinematic wuxia ultimate SFX, no music",
    ),
    "combat/hero/ice-moon-stills-tide": (
        2.10,
        "Lunar frost master sword stroke freezing a raging ocean tide: serene cold silver blade draw swelling with tidal roar, sweeping crystalline ice-wave cleave flash-freezing water solid, and pure sparkling frost-glass harmonic tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/last-light-on-the-field": (
        2.05,
        "Descending sunset cloud-pillar earthen ultimate: solemn sweeping twilight mountain wind and warm gong swell crashing down in a massive glowing stone-and-cloud shockwave impact and serene lingering golden bronze decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/metal-golden-coin-rain": (
        2.05,
        "Torrential storm of ten thousand golden spirit-coins raining from heaven: shimmering ascending metallic vault surge erupting into a cascading supersonic hail of ringing gilded coins hammering down with dazzling brass chime tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/millstone-palm": (
        1.95,
        "Colossal grinding stone-millstone martial palm ultimate: swirling dense rocky qi vortex compression slamming into a crushing twin-beat granite palm impact with grinding stone crunch and heavy bass tremor tail, cinematic wuxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-eighth-movement": (
        2.10,
        "Ancient imperial Nine Shao eighth movement ultimate: soaring ceremonial jade-flute and deep temple bronze-bell harmonic swell erupting into blazing radiant spirit fire and sweeping golden soul shockwave tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-fifth-movement": (
        2.05,
        "Nine Shao fifth movement summoning mythic beasts: booming ceremonial war-drum and ringing bronze chime swell exploding into a roaring spirit-fire beast rush and deep time-slowing harmonic pulse tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-first-movement": (
        1.95,
        "Nine Shao first movement awakening sacred pipes: pure crisp bamboo panpipe breath rise sparking a radiant curling wave of ceremonial spirit fire, resonant golden bell impact, and warm crystalline overtone tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-next-movement": (
        1.95,
        "Flowing Nine Shao fiery court-resonance ultimate: crisp ceremonial chime and sweeping martial guqin harmonic rise igniting a rolling crimson ember burst and shimmering serene soul-bell echo tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-ninth-movement": (
        2.30,
        "Forbidden pinnacle Nine Shao ninth movement, advent of the immortal phoenix: monumental golden temple gong and radiant harmonic resonance freezing air, colossal celestial solar-fire eruption, and transcendent echoing immortal phoenix cry fading in shimmering embers, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/no-one-is-seen": (
        1.85,
        "Empty-mountain apex stealth vanishing ultimate: subtle rustle of mountain pines dissolving into a hushed misty wind swell, pure fleeting hollow jade chime shimmer, and ghostly swift phantom-step vanish echo, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/north-star-writ": (
        2.05,
        "Heavenly Pole Star imperial metal decree ultimate: crisp celestial brass scroll unfurling into a soaring starlight steel charge, colossal silver judgment seal slamming down with commanding iron bell shockwave and glittering astral decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/penumbra-mirror-ward": (
        2.00,
        "Sun-Moon penumbra eclipse mirror domain activation: sweeping shadowed astral silk rush harmonizing with radiant crystalline mirror alignment, locking in with warm prismatic flare chime and deep serene cosmic hum tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/quarry-offering": (
        2.10,
        "Sacrificial deep-vein earth quarry eruption ultimate: tense subterranean pulse draw and bronze swell erupting into massive jagged quarry monoliths shattering upward with thunderous stone crunch and rolling seismic echo tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/rain-on-the-withered-lotus": (
        1.90,
        "Tranquil foresight autumn rain-listening ultimate: crisp scattered raindrops tapping dried lotus leaves blooming into a pure crystal water-bell clarity resonance and effortless silken evasion breeze tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/returning-light": (
        1.95,
        "Empty-mountain golden sunset restoration ultimate: warm luminous forest sunbeam swell blossoming into cascading sacred wood-chime harmonics, vibrant blooming petals, and soothing verdant qi wave tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/shattering-mantle": (
        2.05,
        "Frost armor mantle forming and detonating into a blizzard ultimate: tense rapid crystalline glacial plates snapping together then erupting violently outward in a dazzling blizzard ice-shard explosion and ringing frost chime tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/sleet-volley": (
        1.95,
        "Apex rapid-fire sleet lance volley ultimate: sharp biting polar wind draw unleashing a blistering rapid five-beat volley of whistling crystal icicle darts shattering cleanly like frozen glass with icy echo tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/soul-song-seal-ledger-stamp": (
        2.10,
        "Nine Seal Ledger supreme soul judgment stamp ultimate: ominous haunting spectral chord and hollow bronze bell swell crashing down into a colossal obsidian-jade ledger seal impact with deep concussive thud and eerie toll decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/soul-song-seal-thousand-string-dirge": (
        2.15,
        "Hollow Bell Canon thousand-string spectral dirge ultimate: sweeping dramatic cascade of dozens of ghostly guqin silk strings converging into a piercing hollow bronze bell shockwave eruption and haunting ethereal astral tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/stilled-instant": (
        1.95,
        "Glacial time-stop instant seal ultimate: sudden dramatic freezing crystal snap locking ambient air into breathless stillness, piercing cold frost-bell impact chime, and crystalline suspended icy shimmer tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/stone-warden-call": (
        2.05,
        "Summoning an ancient mountain stone guardian ultimate: deep subterranean earthquake rumble and solemn bronze horn-like stone resonance as colossal interlocking granite blocks surge upward and slam into an armored cairn sentinel, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/storm-bank": (
        2.05,
        "Unleashing chained storm-bank thunderbolts ultimate: rapid rising high-voltage static pressure charge erupting into three blistering escalating lightning arc detonations and tight reverberating thunder punch tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/stormcloud-familiar": (
        1.95,
        "Summoning a radiant crackling thundercloud spirit ultimate: swirling dark storm wind swell culminating in lively snapping electric plasma arcs dancing around a buoyant stormcloud with bright sparkling thunder chime tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/ten-thousand-pines-answer": (
        2.05,
        "Ten thousand ancient mountain pines answering in surging green wind ultimate: sweeping majestic forest wave roaring through vast pine boughs, blooming vibrant emerald wooden chime pulse, and revitalizing mountain gale harmonic tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-lake-shows-the-moon": (
        2.00,
        "Still Water Mirror supreme stance ultimate: serene crystalline water droplet falling into a vast moonlit lake expanding into a luminous concentric mirror-water shockwave and pure tranquil silver bell harmonic decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-night-is-long": (
        2.10,
        "Summoning an endless midnight rain domain ultimate: sweeping atmospheric twilight breeze unfurling a lush rhythmic midnight rain curtain across the battlefield with solemn jade-water chimes and calm echoing downpour tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-pivot-does-not-turn": (
        2.00,
        "Immovable Heavenly Pivot supreme anchor stance ultimate: deep resonant iron-and-granite gravity lock sinking solidly into bedrock, radiating a calm commanding ceremonial bronze temple gong bloom and unwavering earth hum, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-sunset-clouds-fly-with-the-lone-duck": (
        2.05,
        "Raising a radiant golden sunset cloud domain ultimate: expansive majestic mountain breeze billowing across glowing autumn sky with warm shimmering earth-qi chimes, soaring distant wild-goose wing rush, and serene bronze overtone tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-wave-comes-back": (
        2.00,
        "Returning tidal wave counter-strike ultimate: deep drawing ocean undertow inhale reversing explosively into a towering cresting river-wave crash with dazzling foaming spray and pure sparkling jade chime decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/through-the-mountain": (
        2.10,
        "Armor-piercing mountain-boring spirit sword ultimate: intense concentrated singing steel qi charge erupting into a blinding supersonic lance punching straight through solid granite and iron wards with ringing metallic shockwave tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/thunder-ninth-verdict": (
        2.20,
        "Heavenly Tribulation Ninth Verdict supreme lightning seal ultimate: sky-splitting electric charge and solemn bronze gong swell crashing down in a colossal thunder-seal detonation with blinding lightning crack and rolling mountain storm echo, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/thunderclap-bind": (
        1.95,
        "Snaring thunderclap lightning shackles ultimate: rapid static rise snapping into a blinding crisp thunderclap lock that binds sizzling electric chains taut around the foe with crackling plasma arc decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/tribulation-seal": (
        2.10,
        "Heavenly tribulation branding seal ultimate: sizzling purple storm-qi gathering into a heavy descending thunder-jade imperial stamp, erupting with crackling lightning warning arcs and deep solemn storm rumble tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/twin-orb-convergence": (
        2.20,
        "Converging solar-light and lunar-shadow twin celestial orbs ultimate: dual spiraling harmonic light-and-dark charges colliding violently into two massive hybrid cosmic shockwaves of dazzling prism chimes and deep dark-matter boom tail, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/umbral-eclipse-shroud": (
        2.00,
        "Lunar umbra darkness shrouding the entire battlefield ultimate: sweeping cold eclipse shadow curtain rushing overhead with deep surreal gravity warp, hushed astral shimmer, and eerie fading dark bronze chime tail, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/voices-on-the-empty-mountain": (
        1.95,
        "Empty-mountain resonant earth echo ultimate: crisp stone-and-wind martial strike rebounding twice across a misty canyon valley with crystalline layered granite echo waves and serene hollow chime decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/walking-on-still-water": (
        1.80,
        "Effortless water-skimming supreme footwork ultimate: graceful swift silk-step gliding effortlessly over glassy lake water with crisp rhythmic silver liquid ripples, cool breeze chime, and serene watery shimmer tail, cinematic wuxia ultimate SFX, no music",
    ),
    "combat/hero/water-abyss-seal-descends": (
        2.15,
        "Deep ocean abyss seal descending from above ultimate: crushing subterranean sea-current pressure swell and muffled deep gong leading into a massive submerged hydro-seal crashing down with booming abyssal wave impact and swirling undertow tail, cinematic xianxia ultimate SFX, studio master, no music",
    ),
    "combat/hero/weigh-the-heart": (
        2.05,
        "Heavenly Pivot iron scale judgment ultimate: solemn clear ringing bronze balance-scale chime tipping decisively into a colossal razor-metal verdict cleave with heavy commanding forged-iron shockwave and resonant bell decay, cinematic xianxia ultimate SFX, no music",
    ),
    "combat/hero/wind-heron-takes-wing": (
        1.90,
        "Swift Gale Courier wind-heron ascension ultimate: brisk rising heron wingbeat burst soaring into a razor-sharp spiraling mountain cyclone cleave with crisp whistling bamboo-wind harmonic tail, cinematic wuxia ultimate SFX, no music",
    ),
}


# =============================================================================
# Helpers: API Key, Subscription, Manifest, ElevenLabs Call, LUFS Normalization
# =============================================================================
def resolve_elevenlabs_api_key() -> str:
    """Resolve `ELEVENLABS_API_KEY` from `os.environ` or Windows registry (`HKCU\\Environment`).

    Never prints or logs the key value.
    """
    env_val = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if env_val:
        return env_val
    try:
        import winreg  # type: ignore[import-not-found]

        hives = (
            (winreg.HKEY_CURRENT_USER, r"Environment"),
            (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
        )
        for hive, subkey in hives:
            try:
                with winreg.OpenKey(hive, subkey) as kh:
                    val, _ = winreg.QueryValueEx(kh, "ELEVENLABS_API_KEY")
                    if isinstance(val, str) and val.strip():
                        return val.strip()
            except OSError:
                continue
    except ImportError:
        pass
    raise RuntimeError(
        "ELEVENLABS_API_KEY was not found in environment variables or Windows HKCU\\Environment."
    )


def query_subscription(api_key: str) -> dict[str, Any]:
    """Query `GET /v1/user/subscription` for exact credit accounting."""
    req = urllib.request.Request(
        ELEVENLABS_SUBSCRIPTION_ENDPOINT,
        headers={"xi-api-key": api_key, "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    count = int(data.get("character_count") or 0)
    limit = int(data.get("character_limit") or 0)
    return {
        "tier": str(data.get("tier") or "unknown"),
        "status": str(data.get("status") or "unknown"),
        "character_count": count,
        "character_limit": limit,
        "remaining": max(0, limit - count),
    }


def _load_install_audio_module() -> Any:
    """Import `tools/audio/install_audio.py` dynamically to reuse its LUFS ffmpeg pipeline."""
    spec = importlib.util.spec_from_file_location("install_audio_mod", str(INSTALL_AUDIO_PY))
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load {INSTALL_AUDIO_PY}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def build_all_specs() -> list[CreatorSfxSpec]:
    """Build and cross-verify the complete 298-clip Phase 4B+ Creator SFX manifest."""
    recipes = json.loads(SFX_RECIPES_JSON.read_text(encoding="utf-8"))
    linh_thu = json.loads(LINH_THU_JSON.read_text(encoding="utf-8"))
    linh_trung = json.loads(LINH_TRUNG_JSON.read_text(encoding="utf-8"))

    # --- 1. Validate 126 Tier-2 Arts ---
    live_t2 = sorted(aid for aid, r in (recipes.get("arts") or {}).items() if int(r.get("tier", 0)) == 2)
    missing_t2 = sorted(set(live_t2) - set(T2_EXACT_SPECS.keys()))
    extra_t2 = sorted(set(T2_EXACT_SPECS.keys()) - set(live_t2))
    if missing_t2 or extra_t2:
        raise ValueError(f"Tier-2 mismatch: missing={missing_t2}, extra={extra_t2}")

    # --- 2. Validate 44 Live Wards & unique ASCII slugs ---
    live_wards = sorted((recipes.get("wards") or {}).keys())
    missing_wards = sorted(set(live_wards) - set(WARD_EXACT_SPECS.keys()))
    extra_wards = sorted(set(WARD_EXACT_SPECS.keys()) - set(live_wards))
    if missing_wards or extra_wards:
        raise ValueError(f"Ward mismatch: missing={missing_wards}, extra={extra_wards}")
    slug_check: dict[str, str] = {}
    for wid in live_wards:
        sl = ward_id_to_slug(wid)
        if sl in slug_check:
            raise ValueError(f"Ward slug collision: {sl!r} for {slug_check[sl]!r} and {wid!r}")
        slug_check[sl] = wid

    # --- 3. Validate Companions cover 100% of beast families + insect species + generics ---
    beast_families = set((linh_thu.get("beast_families") or {}).keys())
    insect_species = set((linh_trung.get("species") or {}).keys())
    required_companions = beast_families | insect_species | {"beast_generic", "swarm_generic"}
    missing_comp = sorted(required_companions - set(COMPANION_EXACT_SPECS.keys()))
    if missing_comp:
        raise ValueError(f"Missing required companion specs: {missing_comp}")

    # --- 4. Validate 58 Tier-3 Hero Ultimates + Tribulation ---
    live_heroes: set[str] = set()
    for rec in (recipes.get("arts") or {}).values():
        if int(rec.get("tier", 0)) >= 3:
            hc = str(rec.get("hero_clip", "") or "").strip()
            if hc:
                live_heroes.add(hc)
    for rec in (recipes.get("special") or {}).values():
        hc = str(rec.get("hero_clip", "") or "").strip()
        if hc:
            live_heroes.add(hc)
    missing_heroes = sorted(live_heroes - set(HERO_T3_CREATOR_SPECS.keys()))
    extra_heroes = sorted(set(HERO_T3_CREATOR_SPECS.keys()) - live_heroes)
    if missing_heroes or extra_heroes:
        raise ValueError(f"Hero T3 mismatch: missing={missing_heroes}, extra={extra_heroes}")

    specs: list[CreatorSfxSpec] = []

    for aid in live_t2:
        dur, prompt = T2_EXACT_SPECS[aid]
        specs.append(
            CreatorSfxSpec(
                stem=f"combat/t2/{aid}",
                category="t2_art",
                duration_sec=dur,
                prompt_influence=0.48,
                prompt=prompt,
            )
        )

    for wid in live_wards:
        sl = ward_id_to_slug(wid)
        r_dur, r_prompt, s_dur, s_prompt = WARD_EXACT_SPECS[wid]
        specs.append(
            CreatorSfxSpec(
                stem=f"combat/ward_unique/{sl}_raise",
                category="ward_unique_raise",
                duration_sec=r_dur,
                prompt_influence=0.48,
                prompt=r_prompt,
            )
        )
        specs.append(
            CreatorSfxSpec(
                stem=f"combat/ward_unique/{sl}_shatter",
                category="ward_unique_shatter",
                duration_sec=s_dur,
                prompt_influence=0.48,
                prompt=s_prompt,
            )
        )

    for cid in sorted(COMPANION_EXACT_SPECS.keys()):
        dur, prompt = COMPANION_EXACT_SPECS[cid]
        specs.append(
            CreatorSfxSpec(
                stem=f"combat/companions/{cid}",
                category="companion",
                duration_sec=dur,
                prompt_influence=0.48,
                prompt=prompt,
            )
        )

    for hstem in sorted(live_heroes):
        dur, prompt = HERO_T3_CREATOR_SPECS[hstem]
        specs.append(
            CreatorSfxSpec(
                stem=hstem,
                category="hero_t3_upgrade",
                duration_sec=dur,
                prompt_influence=0.48,
                prompt=prompt,
            )
        )

    # Assert strict uniqueness of stems
    seen: set[str] = set()
    for sp in specs:
        if sp.stem in seen:
            raise ValueError(f"Duplicate stem in Creator manifest: {sp.stem}")
        seen.add(sp.stem)
    return specs


def call_elevenlabs_sfx(spec: CreatorSfxSpec, api_key: str) -> bytes:
    """Call ElevenLabs Sound Effects v2 API (`mp3_44100_192`, explicit duration) with 429 backoff."""
    payload: dict[str, Any] = {
        "text": spec.prompt,
        "duration_seconds": round(float(spec.duration_sec), 2),
        "prompt_influence": round(float(spec.prompt_influence), 2),
        "model_id": ELEVENLABS_MODEL_ID,
    }
    url = f"{ELEVENLABS_SFX_ENDPOINT}?output_format={ELEVENLABS_OUTPUT_FORMAT}"
    last_err: str | None = None

    for attempt in range(6):
        req = urllib.request.Request(
            url,
            data=json.dumps(payload).encode("utf-8"),
            headers={
                "xi-api-key": api_key,
                "Content-Type": "application/json",
                "Accept": "audio/mpeg",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                return resp.read()
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")[:500]
            last_err = f"ElevenLabs HTTP {exc.code}: {err_body}"
            if exc.code in (429, 500, 502, 503, 504) and attempt < 5:
                retry_after = exc.headers.get("Retry-After") if exc.headers else None
                try:
                    wait_s = max(float(retry_after), 4.0 * (2**attempt)) if retry_after else 4.0 * (2**attempt)
                except ValueError:
                    wait_s = 4.0 * (2**attempt)
                time.sleep(min(60.0, wait_s))
                continue
            raise RuntimeError(last_err) from exc
        except Exception as exc:
            last_err = f"ElevenLabs error: {exc}"
            if attempt < 5:
                time.sleep(min(45.0, 4.0 * (2**attempt)))
                continue
            raise RuntimeError(last_err) from exc

    raise RuntimeError(last_err or "ElevenLabs unknown error")


def probe_ogg_health(ogg_path: Path, ffmpeg_exe: str, ffprobe_exe: str | None) -> dict[str, Any]:
    """Verify valid Ogg Vorbis 44.1 kHz stream, non-zero duration, and non-silent RMS loudness."""
    if not ogg_path.is_file() or ogg_path.stat().st_size == 0:
        return {"ok": False, "reason": "missing_or_empty"}

    codec = ""
    duration = 0.0
    sample_rate = 0
    if ffprobe_exe:
        cmd = [
            ffprobe_exe,
            "-v",
            "error",
            "-select_streams",
            "a:0",
            "-show_entries",
            "stream=codec_name,sample_rate:format=duration",
            "-of",
            "json",
            str(ogg_path),
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=20)
        if proc.returncode != 0:
            return {"ok": False, "reason": f"ffprobe_error: {proc.stderr.strip()[:160]}"}
        info = json.loads(proc.stdout)
        streams = info.get("streams") or []
        if not streams:
            return {"ok": False, "reason": "no_audio_stream"}
        codec = str(streams[0].get("codec_name") or "")
        sample_rate = int(streams[0].get("sample_rate") or 0)
        duration = float((info.get("format") or {}).get("duration") or 0.0)
        if codec != "vorbis":
            return {"ok": False, "reason": f"unexpected_codec:{codec}"}
        if sample_rate != 44100:
            return {"ok": False, "reason": f"unexpected_sample_rate:{sample_rate}"}
        if duration < 0.05:
            return {"ok": False, "reason": f"too_short:{duration:.3f}s", "duration_sec": duration}

    vcmd = [
        ffmpeg_exe,
        "-hide_banner",
        "-i",
        str(ogg_path),
        "-af",
        "volumedetect",
        "-f",
        "null",
        os.devnull,
    ]
    vproc = subprocess.run(vcmd, capture_output=True, text=True, check=False, timeout=20)
    mean_match = re.search(r"mean_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", vproc.stderr)
    max_match = re.search(r"max_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", vproc.stderr)
    mean_db = float(mean_match.group(1)) if mean_match else -99.0
    max_db = float(max_match.group(1)) if max_match else -99.0

    ok = duration >= 0.05 and mean_db > -55.0 and max_db > -35.0
    reason = "ok" if ok else f"silent_or_quiet(mean={mean_db:.1f}dB,max={max_db:.1f}dB,dur={duration:.3f}s)"
    return {
        "ok": ok,
        "reason": reason,
        "codec": codec,
        "sample_rate": sample_rate,
        "duration_sec": round(duration, 3),
        "mean_volume_db": round(mean_db, 2),
        "max_volume_db": round(max_db, 2),
        "bytes": ogg_path.stat().st_size,
    }


def normalize_spec_to_ogg(
    install_mod: Any,
    spec: CreatorSfxSpec,
    raw_src: Path,
    dst_ogg: Path,
    *,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    overwrite: bool = True,
) -> dict[str, Any]:
    """Normalize raw 192 kbps MP3 to `-16 LUFS` / `-1.5 dBTP` `.ogg` (`libvorbis -q:a 5`, `44.1 kHz`)."""
    lufs = float(install_mod.DEFAULT_LUFS["sfx"])
    fade_ms = float(install_mod.DEFAULT_SFX_FADE_MS)

    def _run_norm(use_trim: bool) -> None:
        job = install_mod.InstallJob(
            kind="sfx",
            target=dst_ogg.stem,
            src=raw_src,
            dst=dst_ogg,
        )
        cmd = install_mod.build_ffmpeg_command(
            ffmpeg_exe=ffmpeg_exe,
            job=job,
            lufs=lufs,
            true_peak=install_mod.DEFAULT_TRUE_PEAK_DBTP,
            lra=install_mod.DEFAULT_LRA,
            vorbis_quality=install_mod.DEFAULT_VORBIS_QUALITY,
            loop_fade_sec=0.0,
            trim_silence=use_trim,
            fade_ms=fade_ms,
            overwrite=overwrite,
            ffprobe_exe=ffprobe_exe,
        )
        if "-c:a" in cmd and "-ar" not in cmd:
            ca_idx = cmd.index("-c:a")
            cmd[ca_idx:ca_idx] = ["-ar", "44100"]
        dst_ogg.parent.mkdir(parents=True, exist_ok=True)
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if proc.returncode != 0 or not dst_ogg.is_file() or dst_ogg.stat().st_size == 0:
            raise RuntimeError(f"ffmpeg normalization failed for {raw_src}: {proc.stderr.strip()}")

    _run_norm(True)
    health = probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe)
    # Safeguard: if aggressive silence trim failed health OR truncated >55% of a multi-phase clip
    # (e.g. a delicate droplet/chime attack before a main bloom), retry without silence trim.
    min_expected_dur = max(0.35, spec.duration_sec * 0.45)
    if not health["ok"] or float(health.get("duration_sec", 0.0)) < min_expected_dur:
        _run_norm(False)
        health = probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe)
    return health


def update_sfx_recipes_json() -> dict[str, Any]:
    """Update `assets/data/sfx_recipes.json` cleanly while preserving `schema_version: 1` & layers."""
    recipes = json.loads(SFX_RECIPES_JSON.read_text(encoding="utf-8"))
    if int(recipes.get("schema_version", 0)) != 1:
        raise ValueError(f"Expected sfx_recipes schema_version == 1, got {recipes.get('schema_version')!r}")

    t2_wired = 0
    for aid, rec in (recipes.get("arts") or {}).items():
        if int(rec.get("tier", 0)) == 2:
            rec["hero_clip"] = f"combat/t2/{aid}"
            t2_wired += 1

    wards_wired = 0
    for wid, wdef in (recipes.get("wards") or {}).items():
        sl = ward_id_to_slug(wid)
        wdef["raise_stem"] = f"combat/ward_unique/{sl}_raise"
        wdef["shatter_stem"] = f"combat/ward_unique/{sl}_shatter"
        # Preserve absorb_stem intact!
        if not str(wdef.get("absorb_stem", "")).strip():
            raise ValueError(f"Ward {wid!r} missing absorb_stem")
        wards_wired += 1

    companions_block: dict[str, dict[str, Any]] = {}
    for cid in sorted(COMPANION_EXACT_SPECS.keys()):
        companions_block[cid] = {
            "stem": f"combat/companions/{cid}",
            "pitch_scale": 1.0,
            "gain_db": -1.5,
        }
    recipes["companions"] = companions_block

    # Verify zero intra-group duplicate layer signatures (mirrors vfx_sfx_recipe_test.gd)
    sigs_by_group: dict[str, dict[str, str]] = {}
    dups: list[str] = []
    for aid, rec in (recipes.get("arts") or {}).items():
        grp = str(rec.get("group", ""))
        stems = [str(l.get("stem", "")) for l in rec.get("layers", [])]
        pitches = [float(l.get("pitch_scale", 1.0)) for l in rec.get("layers", [])]
        delays = [int(l.get("delay_ms", 0)) for l in rec.get("layers", [])]
        sig = json.dumps([stems, pitches, delays])
        gmap = sigs_by_group.setdefault(grp, {})
        if sig in gmap:
            dups.append(f"{aid} duplicates {gmap[sig]} in group {grp!r}")
        else:
            gmap[sig] = aid
    if dups:
        raise ValueError(f"Intra-group SFX duplicate detected: {dups[:5]}")

    SFX_RECIPES_JSON.write_text(
        json.dumps(recipes, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    return {
        "schema_version": recipes["schema_version"],
        "t2_hero_clips_wired": t2_wired,
        "wards_unique_wired": wards_wired,
        "companions_wired": len(companions_block),
    }


def verify_all_installed_and_recipes(
    specs: list[CreatorSfxSpec],
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    workers: int = 4,
) -> dict[str, Any]:
    """Verify 100% of installed Creator `.ogg` files via ffprobe/volumedetect AND 100% of sfx_recipes.json stems."""
    # 1. Verify all 298 installed Creator clips
    cat_stats: dict[str, dict[str, Any]] = {}
    failed_clips: list[dict[str, Any]] = []

    def _check_one(spec: CreatorSfxSpec) -> tuple[CreatorSfxSpec, dict[str, Any]]:
        ogg_path = ASSETS_SFX_DIR / f"{spec.stem}.ogg"
        return spec, probe_ogg_health(ogg_path, ffmpeg_exe, ffprobe_exe)

    with ThreadPoolExecutor(max_workers=max(1, min(workers, 8))) as pool:
        for spec, health in pool.map(_check_one, specs):
            st = cat_stats.setdefault(spec.category, {"count": 0, "ok": 0, "bytes": 0, "total_sec": 0.0})
            st["count"] += 1
            if health.get("ok"):
                st["ok"] += 1
                st["bytes"] += int(health.get("bytes", 0))
                st["total_sec"] += float(health.get("duration_sec", 0.0))
            else:
                failed_clips.append({"stem": spec.stem, "category": spec.category, "health": health})

    for st in cat_stats.values():
        st["mb"] = round(st["bytes"] / (1024.0 * 1024.0), 3)
        st["total_sec"] = round(st["total_sec"], 2)

    # 2. Verify 100% of every stem path in assets/data/sfx_recipes.json exists on disk
    recipes = json.loads(SFX_RECIPES_JSON.read_text(encoding="utf-8"))
    referenced: set[str] = set()
    for rec in (recipes.get("arts") or {}).values():
        hc = str(rec.get("hero_clip", "") or "").strip()
        if hc:
            referenced.add(hc)
        for lyr in rec.get("layers") or []:
            st = str(lyr.get("stem", "") or "").strip()
            if st:
                referenced.add(st)
    for wdef in (recipes.get("wards") or {}).values():
        for k in ("raise_stem", "absorb_stem", "shatter_stem"):
            st = str(wdef.get(k, "") or "").strip()
            if st:
                referenced.add(st)
    for rec in (recipes.get("special") or {}).values():
        hc = str(rec.get("hero_clip", "") or "").strip()
        if hc:
            referenced.add(hc)
        for lyr in rec.get("layers") or []:
            st = str(lyr.get("stem", "") or "").strip()
            if st:
                referenced.add(st)
    for cdef in (recipes.get("companions") or {}).values():
        st = str(cdef.get("stem", "") or "").strip()
        if st:
            referenced.add(st)

    missing_on_disk: list[str] = []
    for stem in sorted(referenced):
        p = ASSETS_SFX_DIR / f"{stem}.ogg"
        if not p.is_file() or p.stat().st_size == 0:
            missing_on_disk.append(stem)

    return {
        "creator_specs_total": len(specs),
        "creator_specs_ok": len(specs) - len(failed_clips),
        "failed_clips": failed_clips,
        "by_category": cat_stats,
        "recipes_unique_stems_total": len(referenced),
        "recipes_missing_on_disk": missing_on_disk,
        "all_ok": len(failed_clips) == 0 and len(missing_on_disk) == 0,
    }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    ap = argparse.ArgumentParser(
        description="Phase 4B+ Creator Pack (192 kbps) Special Skills SFX Expansion.",
    )
    ap.add_argument(
        "--plan",
        action="store_true",
        help="Dry-run plan: validate all 298 specs and print duration/credit estimates (0 API calls).",
    )
    ap.add_argument(
        "--confirm-spend",
        action="store_true",
        help="Required to invoke live ElevenLabs Sound Effects v2 API calls.",
    )
    ap.add_argument(
        "--out",
        default=str(DEFAULT_STAGING_DIR.relative_to(REPO_ROOT).as_posix()),
        help="Staging directory (default: build/vfx-sfx-staging/sfx_creator_plus).",
    )
    ap.add_argument(
        "--install",
        action="store_true",
        help="Install verified normalized OGG files into assets/audio/sfx/combat/.",
    )
    ap.add_argument(
        "--update-recipes",
        action="store_true",
        help="Wire T2 hero_clips, unique ward raise/shatter stems, and companions into assets/data/sfx_recipes.json.",
    )
    ap.add_argument(
        "--verify-only",
        action="store_true",
        help="Skip API calls; run full ffprobe/volumedetect + sfx_recipes.json 100%% verification.",
    )
    ap.add_argument(
        "--category",
        default="",
        help="Optional comma-separated category filter (t2_art,ward_unique_raise,ward_unique_shatter,companion,hero_t3_upgrade).",
    )
    ap.add_argument(
        "--workers",
        type=int,
        default=4,
        help="Concurrent worker threads (1..4, default: 4).",
    )
    ap.add_argument(
        "--force",
        action="store_true",
        help="Regenerate raw MP3 even if cached under staging raw/.",
    )
    ap.add_argument(
        "--ffmpeg",
        default=None,
        help="Optional explicit path to ffmpeg executable.",
    )
    return ap.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    all_specs = build_all_specs()
    specs = list(all_specs)

    if args.category.strip():
        wanted_cats = {c.strip() for c in args.category.split(",") if c.strip()}
        specs = [s for s in specs if s.category in wanted_cats]
        if not specs:
            print(f"Error: no specs matched --category={args.category!r}", file=sys.stderr)
            return 1

    out_dir = Path(args.out)
    if not out_dir.is_absolute():
        out_dir = (REPO_ROOT / out_dir).resolve()
    raw_dir = out_dir / "raw"
    norm_dir = out_dir / "normalized"

    install_mod = _load_install_audio_module()
    ffmpeg_exe = install_mod.resolve_ffmpeg(args.ffmpeg)
    ffprobe_exe = install_mod.resolve_ffprobe(ffmpeg_exe)

    if args.verify_only:
        if not ffmpeg_exe:
            print(install_mod.missing_ffmpeg_message(), file=sys.stderr)
            return 1
        if args.update_recipes:
            rec_rep = update_sfx_recipes_json()
            print("[Recipes Updated]", json.dumps(rec_rep))
        vrep = verify_all_installed_and_recipes(all_specs, ffmpeg_exe, ffprobe_exe, workers=args.workers)
        print(json.dumps(vrep, indent=2))
        return 0 if vrep["all_ok"] else 1

    cat_order = [
        ("t2_art", "Tier-2 Special Arts"),
        ("ward_unique_raise", "Unique Ward Raise"),
        ("ward_unique_shatter", "Unique Ward Shatter"),
        ("companion", "Beasts & Insect Swarms"),
        ("hero_t3_upgrade", "Tier-3 Hero 192k Upgrade"),
    ]
    total_sec = sum(s.duration_sec for s in specs)
    uncached = [s for s in specs if args.force or not (raw_dir / f"{s.stem}.mp3").is_file()]
    uncached_sec = sum(s.duration_sec for s in uncached)
    est_worst_credits = uncached_sec * CONSERVATIVE_CREDITS_PER_SEC
    est_creator_credits = uncached_sec * OBSERVED_CREATOR_CREDITS_PER_SEC

    if args.plan or not args.confirm_spend:
        print("=== Phase 4B+ Creator Pack (192 kbps) SFX Plan (Dry Run — 0 API Calls) ===")
        print(f"Model:             {ELEVENLABS_MODEL_ID} ({ELEVENLABS_OUTPUT_FORMAT})")
        print(f"Selected clips:    {len(specs)} total ({len(specs) - len(uncached)} cached, {len(uncached)} to generate)")
        print(f"Total duration:    {total_sec:.2f}s (uncached: {uncached_sec:.2f}s)")
        print(
            f"Est. credits:      ~{est_creator_credits:,.0f} expected (@{OBSERVED_CREATOR_CREDITS_PER_SEC:.0f} cr/s) | "
            f"~{est_worst_credits:,.0f} worst-case (@{CONSERVATIVE_CREDITS_PER_SEC:.0f} cr/s)"
        )
        print(f"Hard credit cap:   <= {HARD_CREDIT_CAP:,} credits")
        print(f"ffmpeg:            {ffmpeg_exe if ffmpeg_exe else 'NOT FOUND'}")
        print(f"ffprobe:           {ffprobe_exe if ffprobe_exe else 'NOT FOUND'}")
        print(f"Staging dir:       {out_dir}")
        print()
        print(f"  {'Category':<26}  {'Count':>5}  {'Duration':>9}  {'Exp. Cr':>9}  {'Max Cr':>9}")
        print(f"  {'-' * 26}  {'-' * 5}  {'-' * 9}  {'-' * 9}  {'-' * 9}")
        for ck, label in cat_order:
            grp = [s for s in specs if s.category == ck]
            if not grp:
                continue
            gsec = sum(s.duration_sec for s in grp)
            print(
                f"  {label:<26}  {len(grp):5d}  {gsec:8.2f}s  "
                f"{gsec * OBSERVED_CREATOR_CREDITS_PER_SEC:9.0f}  {gsec * CONSERVATIVE_CREDITS_PER_SEC:9.0f}"
            )
        print(f"  {'-' * 26}  {'-' * 5}  {'-' * 9}  {'-' * 9}  {'-' * 9}")
        print(
            f"  {'TOTAL':<26}  {len(specs):5d}  {total_sec:8.2f}s  "
            f"{total_sec * OBSERVED_CREATOR_CREDITS_PER_SEC:9.0f}  {total_sec * CONSERVATIVE_CREDITS_PER_SEC:9.0f}"
        )
        if est_worst_credits > HARD_CREDIT_CAP:
            print(f"\nERROR: Worst-case credits ({est_worst_credits:.0f}) exceed HARD_CREDIT_CAP ({HARD_CREDIT_CAP})!", file=sys.stderr)
            return 2
        if not args.plan:
            print("\nNo API calls made. Pass `--confirm-spend` to execute live generation.")
        return 0

    if not ffmpeg_exe:
        print(install_mod.missing_ffmpeg_message(), file=sys.stderr)
        return 1

    if est_worst_credits > HARD_CREDIT_CAP:
        print(
            f"Error: worst-case uncached spend ({est_worst_credits:.0f} credits) exceeds HARD_CREDIT_CAP ({HARD_CREDIT_CAP}).",
            file=sys.stderr,
        )
        return 1

    api_key = resolve_elevenlabs_api_key()
    sub_before = query_subscription(api_key)
    print(
        f"[Subscription BEFORE] tier={sub_before['tier']} used={sub_before['character_count']:,} / "
        f"{sub_before['character_limit']:,} (remaining={sub_before['remaining']:,})",
        flush=True,
    )
    if est_worst_credits > sub_before["remaining"]:
        print(
            f"Error: worst-case uncached spend ({est_worst_credits:.0f}) exceeds remaining credits ({sub_before['remaining']}).",
            file=sys.stderr,
        )
        return 1

    raw_dir.mkdir(parents=True, exist_ok=True)
    norm_dir.mkdir(parents=True, exist_ok=True)

    lock = threading.Lock()
    progress = {"done": 0, "generated": 0, "cached": 0, "retried": 0, "failed": 0}

    def _process_one(spec: CreatorSfxSpec) -> dict[str, Any]:
        raw_mp3 = raw_dir / f"{spec.stem}.mp3"
        staged_ogg = norm_dir / f"{spec.stem}.ogg"
        raw_mp3.parent.mkdir(parents=True, exist_ok=True)

        did_generate = False
        retried = False
        health: dict[str, Any] = {"ok": False}

        for attempt in range(2):
            need_api = args.force or not raw_mp3.is_file() or raw_mp3.stat().st_size == 0 or attempt > 0
            if need_api:
                audio_bytes = call_elevenlabs_sfx(spec, api_key)
                if len(audio_bytes) < 512:
                    raise RuntimeError(f"Tiny ElevenLabs payload ({len(audio_bytes)} bytes) for {spec.stem}")
                raw_mp3.write_bytes(audio_bytes)
                did_generate = True
                if attempt > 0:
                    retried = True

            health = normalize_spec_to_ogg(
                install_mod,
                spec,
                raw_mp3,
                staged_ogg,
                ffmpeg_exe=ffmpeg_exe,
                ffprobe_exe=ffprobe_exe,
                overwrite=True,
            )
            if health["ok"]:
                break

        with lock:
            progress["done"] += 1
            if did_generate:
                progress["generated"] += 1
            else:
                progress["cached"] += 1
            if retried:
                progress["retried"] += 1
            if not health["ok"]:
                progress["failed"] += 1
            tag = "GEN" if did_generate else "CACHE"
            if retried:
                tag += "+RETRY"
            if not health["ok"]:
                tag = f"FAIL({health.get('reason')})"
            print(
                f"[{progress['done']:03d}/{len(specs):03d}] {tag:<10} {spec.stem:<54} "
                f"dur={health.get('duration_sec', 0):.2f}s mean={health.get('mean_volume_db', -99):.1f}dB",
                flush=True,
            )

        return {
            "stem": spec.stem,
            "category": spec.category,
            "requested_sec": spec.duration_sec,
            "prompt": spec.prompt,
            "generated_this_run": did_generate,
            "retried": retried,
            "raw_mp3": str(raw_mp3.relative_to(REPO_ROOT).as_posix()),
            "staged_ogg": str(staged_ogg.relative_to(REPO_ROOT).as_posix()),
            "health": health,
        }

    workers = max(1, min(int(args.workers), 4))
    results_by_stem: dict[str, dict[str, Any]] = {}
    errors: list[tuple[str, str]] = []

    with ThreadPoolExecutor(max_workers=workers) as pool:
        futs = {pool.submit(_process_one, sp): sp for sp in specs}
        for fut in as_completed(futs):
            sp = futs[fut]
            try:
                results_by_stem[sp.stem] = fut.result()
            except Exception as exc:
                errors.append((sp.stem, str(exc)))
                with lock:
                    progress["done"] += 1
                    progress["failed"] += 1
                    print(f"[{progress['done']:03d}/{len(specs):03d}] ERROR      {sp.stem}: {exc}", flush=True)

    sub_after = query_subscription(api_key)
    credits_delta = sub_after["character_count"] - sub_before["character_count"]
    gen_sec = sum(
        s.duration_sec for s in specs if results_by_stem.get(s.stem, {}).get("generated_this_run")
    )
    actual_cr_per_sec = (credits_delta / gen_sec) if gen_sec > 0 else 0.0
    print(
        f"\n[Subscription AFTER]  tier={sub_after['tier']} used={sub_after['character_count']:,} / "
        f"{sub_after['character_limit']:,} (remaining={sub_after['remaining']:,}) | "
        f"delta={credits_delta:,} credits ({actual_cr_per_sec:.2f} cr/s over {gen_sec:.2f}s generated)",
        flush=True,
    )

    ordered_entries = [results_by_stem[s.stem] for s in specs if s.stem in results_by_stem]
    unhealthy = [e["stem"] for e in ordered_entries if not e["health"].get("ok")]

    installed_count = 0
    if args.install and not errors and not unhealthy:
        for sp in specs:
            staged_ogg = norm_dir / f"{sp.stem}.ogg"
            dest_ogg = ASSETS_SFX_DIR / f"{sp.stem}.ogg"
            dest_ogg.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(staged_ogg, dest_ogg)
            installed_count += 1
        print(f"[Install] Installed {installed_count} Creator-master OGG files into assets/audio/sfx/combat/", flush=True)

    recipes_report: dict[str, Any] | None = None
    if args.update_recipes and not errors and not unhealthy:
        recipes_report = update_sfx_recipes_json()
        print(f"[Recipes Updated] {json.dumps(recipes_report)}", flush=True)

    verify_report: dict[str, Any] | None = None
    if args.install and not errors and not unhealthy and not args.category.strip():
        verify_report = verify_all_installed_and_recipes(all_specs, ffmpeg_exe, ffprobe_exe, workers=workers)
        print(
            f"[Verify] creator_ok={verify_report['creator_specs_ok']}/{verify_report['creator_specs_total']} | "
            f"recipes_stems={verify_report['recipes_unique_stems_total']} missing={len(verify_report['recipes_missing_on_disk'])}",
            flush=True,
        )

    manifest = {
        "generated_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "model_id": ELEVENLABS_MODEL_ID,
        "output_format": ELEVENLABS_OUTPUT_FORMAT,
        "subscription_before": sub_before,
        "subscription_after": sub_after,
        "credits_spent_this_run": credits_delta,
        "generated_sec_this_run": round(gen_sec, 2),
        "actual_credits_per_sec": round(actual_cr_per_sec, 2),
        "summary": progress,
        "installed_count": installed_count,
        "recipes_report": recipes_report,
        "verify_report": verify_report,
        "errors": [{"stem": st, "error": err} for st, err in errors],
        "unhealthy": unhealthy,
        "stems": ordered_entries,
    }
    manifest_path = out_dir / "sfx_creator_plus_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Manifest written: {manifest_path}", flush=True)

    if errors or unhealthy or (verify_report is not None and not verify_report["all_ok"]):
        print(f"FAILED: {len(errors)} error(s), {len(unhealthy)} unhealthy clip(s).", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
