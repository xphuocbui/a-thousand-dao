#!/usr/bin/env python3
"""Combat & Non-Combat SFX Generator (ElevenLabs Sound Effects v2) + LUFS OGG Normalizer.

Generates and normalizes the complete Phase 4B audio manifest:
  - 58 atomic combat stems (`assets/audio/sfx/combat/{cast,elem,impact,resonance}/*.ogg`)
  - 72 ward stems (`assets/audio/sfx/combat/ward/{raise,absorb,shatter}_*.ogg`)
  - 58 Tier-3 hero ultimate clips + Heavenly Tribulation (`assets/audio/sfx/combat/hero/*.ogg`)
  - 33 `story-004` non-combat cues from `assets/data/audio_config.json`:
      - 23 gameplay SFX (`assets/audio/sfx/<cue>/<cue>.ogg`)
      - 9 UI cues (`assets/audio/ui/<cue>/<cue>.ogg`)
      - 1 looping ambience (`assets/audio/ambience/map_default/map_default.ogg`)

Starter-plan compatible:
  - Always requests `output_format=mp3_44100_128` (44.1 kHz / 128 kbps).
  - Always passes explicit `duration_seconds` (`0.5`–`10.0`, 40 credits/sec).
  - Caches every raw `.mp3` under gitignored `build/vfx-sfx-staging/sfx/raw/` before
    normalizing so retries/resumes never double-bill.
  - Queries `GET /v1/user/subscription` before & after live spend and enforces a hard
    total credit cap (`22,000` credits).

Reads `ELEVENLABS_API_KEY` from `os.environ` with Windows `HKCU\\Environment` fallback
(never logs or prints key values). Requires `--confirm-spend` for any live API call.

Usage (from repo root):
  python -I tools/asset-pipeline/sfx/gen_combat_sfx.py --all --plan
  python -I tools/asset-pipeline/sfx/gen_combat_sfx.py --pilot --confirm-spend
  python -I tools/asset-pipeline/sfx/gen_combat_sfx.py --all --confirm-spend --workers 3 --install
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
AUDIO_CONFIG_JSON = REPO_ROOT / "assets" / "data" / "audio_config.json"
COMBAT_LIBRARY_JSON = REPO_ROOT / "assets" / "data" / "combat_library.json"
INSTALL_AUDIO_PY = REPO_ROOT / "tools" / "audio" / "install_audio.py"
DEFAULT_STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "sfx"
ASSETS_SFX_DIR = REPO_ROOT / "assets" / "audio" / "sfx"

ELEVENLABS_SFX_ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation"
ELEVENLABS_SUBSCRIPTION_ENDPOINT = "https://api.elevenlabs.io/v1/user/subscription"
ELEVENLABS_MODEL_ID = "eleven_text_to_sound_v2"
ELEVENLABS_OUTPUT_FORMAT = "mp3_44100_128"

# ElevenLabs Sound Effects v2 explicit-duration billing: 40 credits/sec.
EST_CREDITS_PER_SEC = 40.0
EST_USD_PER_1K_CREDITS = 0.24
HARD_CREDIT_CAP = 22000
PLAN_RECOMMENDED_CREDIT_CAP = 18000


@dataclass(frozen=True)
class SfxStemSpec:
    """Single ElevenLabs SFX generation specification."""

    # Unique key:
    #   - combat stems: relative to `assets/audio/sfx/`, e.g. `combat/cast/qi_channel`
    #   - non-combat SFX: `noncombat/sfx/<cue_id>`
    #   - UI cues: `noncombat/ui/<cue_id>`
    #   - Ambience: `noncombat/ambience/<pool_id>`
    stem: str
    category: str  # atomic_cast|atomic_elem|atomic_impact|atomic_resonance|ward_raise|ward_absorb|ward_shatter|hero_t3|story_sfx|story_ui|story_ambience
    kind: str  # "sfx" | "ui" | "ambience"
    duration_sec: float
    prompt_influence: float
    prompt: str
    loop: bool = False
    cue_id: str = ""  # Non-empty for story_sfx / story_ui / story_ambience


# =============================================================================
# 1. Exact 12 Phase-3 Pilot Stems (7 atomic + 3 Tier-3 hero + 2 ward shatters)
# =============================================================================
PILOT_STEM_IDS: tuple[str, ...] = (
    "combat/cast/qi_channel",
    "combat/cast/blade_draw",
    "combat/elem/fire_flare",
    "combat/elem/lightning_crackle",
    "combat/impact/slash_cut",
    "combat/impact/ice_shatter",
    "combat/resonance/bronze_gong",
    "combat/hero/tribulation_strike",
    "combat/hero/corona-lance-of-totality",
    "combat/hero/blade-thousand-cut-return",
    "combat/ward/shatter_bell_metal",
    "combat/ward/shatter_shell_ice",
)


# =============================================================================
# 2. All 58 Atomic Combat Stems (14 cast + 19 elem + 16 impact + 9 resonance)
# =============================================================================
ATOMIC_STEM_SPECS: tuple[SfxStemSpec, ...] = (
    # --- 14 Cast Stems ---
    SfxStemSpec(
        stem="combat/cast/array_hum",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.70,
        prompt_influence=0.45,
        prompt=(
            "Mystical Chinese formation array activating with resonant crystalline hum and geometric jade sigil lock-in, "
            "focused xianxia spell cast layer SFX, clean studio sound, no music, no voice"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/beast_cry",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Fierce mythic spirit beast roar and predatory wind rush summoning martial energy, "
            "crisp fantasy combat cast SFX, punchy dry mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/bell_charge",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.70,
        prompt_influence=0.45,
        prompt=(
            "Ancient bronze temple bell harmonic swell rising rapidly with golden qi vibration, "
            "focused xianxia martial technique charge SFX, clean studio mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/blade_draw",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.55,
        prompt_influence=0.50,
        prompt=(
            "Sharp resonant Chinese jian sword unsheathing ring, crisp cold steel shimmer with swift air slice, "
            "clean fantasy combat foley SFX, dry tight tail, no music, no voice"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/chain_rattle",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.65,
        prompt_influence=0.50,
        prompt=(
            "Heavy tempered iron spirit chains snapping taut with sharp metallic clink and taut whip motion, "
            "crisp martial arts weapon cast SFX, dry studio mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/guqin_pluck",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.65,
        prompt_influence=0.50,
        prompt=(
            "Single crisp martial guqin silk string pluck infused with sharp spiritual shockwave shimmer, "
            "xianxia sound-technique cast SFX, clean dry recording, no background music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/heavy_swing",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.60,
        prompt_influence=0.50,
        prompt=(
            "Heavy halberd or greatblade wind-up whoosh slicing dense air with deep low-end momentum, "
            "punchy martial arts combat cast SFX, clean foley, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/palm_gather",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.60,
        prompt_influence=0.45,
        prompt=(
            "Focused martial arts palm strike qi compression inhale and dense air pressure snap, "
            "crisp wuxia internal energy gather SFX, clean studio mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/qi_channel",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.65,
        prompt_influence=0.45,
        prompt=(
            "Short crisp martial arts qi energy gathering whoosh, subtle crystalline wind chime harmonic rise, "
            "focused spiritual power draw for a Chinese xianxia RPG combat cast, clean studio SFX, no music, no voice"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/soul_whisper",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.70,
        prompt_influence=0.45,
        prompt=(
            "Eerie ethereal spiritual wind sigh and hollow spectral bell breath drawing phantom qi, "
            "dark xianxia soul technique cast SFX, atmospheric clean mix, no intelligible speech, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/spear_thrust",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.55,
        prompt_influence=0.50,
        prompt=(
            "High-velocity spear thrust whipping sharply through air with metallic polearm ring and snap, "
            "crisp martial arts combat cast foley SFX, dry tight mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/swarm_buzz",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.70,
        prompt_influence=0.45,
        prompt=(
            "Rapid flutter of mystical spirit insects and tiny whistling projectiles darting forward in unison, "
            "crisp fantasy xianxia cast SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/sword_whip",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.60,
        prompt_influence=0.50,
        prompt=(
            "Flexible spirit-sword whipping rapidly through air with razor steel singing hiss and flick, "
            "wuxia blade technique cast SFX, clean studio foley, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/talisman_snap",
        category="atomic_cast",
        kind="sfx",
        duration_sec=0.55,
        prompt_influence=0.50,
        prompt=(
            "Crisp paper talisman flick igniting with a sharp spark pop and brief spiritual seal chime, "
            "Chinese Taoist talisman combat cast SFX, clean studio foley, no music"
        ),
    ),
    # --- 19 Elemental Layer Stems ---
    SfxStemSpec(
        stem="combat/elem/chaos_warp",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Surreal gravity distortion warp with shimmering eclipse phase-shift sweep and dark cosmic crackle, "
            "xianxia chaos elemental combat layer SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/earth_crack",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Sharp bedrock fracturing and granite plates splitting apart with crisp flying stone debris, "
            "earth elemental martial technique layer SFX, clean punchy mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/earth_rumble",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.85,
        prompt_influence=0.45,
        prompt=(
            "Deep seismic subterranean tectonic rumble and shifting heavy boulders surging upward, "
            "earth elemental combat layer SFX, tight low-end mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/fire_flare",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Fierce surging flame burst whoosh with crisp crackling embers and hot air ignition, "
            "focused xianxia fire technique elemental layer SFX, clean punchy mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/fire_whoosh",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Sweeping arc of roaring spirit fire whipping rapidly across the air with bright ember hiss, "
            "fantasy combat fire elemental whoosh SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/ice_chime",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Delicate sharp crystalline frost needles forming in midair with cold sparkling glass chime shimmer, "
            "xianxia ice elemental combat layer SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/ice_freeze",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Rapid flash-freezing glacial creep cracking ice crystals outward with biting wintry air rush, "
            "fantasy combat ice elemental SFX, crisp clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/lightning_arc",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Piercing focused electric thunderbolt lance arcing across air with bright plasma whip snap, "
            "xianxia thunder technique layer SFX, clean punchy mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/lightning_crackle",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "High-voltage electric lightning arc snapping and crackling through humid storm air, "
            "sharp static sizzle with bright plasma discharge, clean game combat SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/metal_ring",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Pure resonant tempered steel sword-qi singing harmonic ring with razor metallic air vibration, "
            "Chinese metal elemental technique layer SFX, clean studio sound, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/metal_shing",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.65,
        prompt_influence=0.50,
        prompt=(
            "Bright rapid glint of flying spirit blades flashing past with crisp shimmering steel edge scrape, "
            "xianxia metal elemental combat SFX, clean tight mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/phys_whoosh",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.65,
        prompt_influence=0.50,
        prompt=(
            "Powerful kinetic martial arts shockwave whoosh tearing through air with tight force compression, "
            "clean wuxia physical technique layer SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/soul_wail",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.85,
        prompt_influence=0.45,
        prompt=(
            "Haunting resonant spirit-flute and spectral wind shiver sweeping through ether with hollow astral ring, "
            "xianxia soul elemental combat layer SFX, clean mix, no music, no words"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/water_surge",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Pressurized torrential river wave surging forward with foaming spray and deep fluid momentum, "
            "xianxia water elemental combat layer SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/water_whip",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.70,
        prompt_influence=0.45,
        prompt=(
            "Whip-like ribbon of razor water lashing swiftly through air with crisp fluid snap and droplets, "
            "fantasy combat water elemental SFX, clean studio mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/wind_gust",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Spiraling mountain gale gust sweeping swiftly with hollow bamboo wind whistle and air rush, "
            "xianxia wind elemental layer SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/wind_shear",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.70,
        prompt_influence=0.45,
        prompt=(
            "Razor-thin compressed wind blade slicing rapidly through air with sharp whistling sonic edge, "
            "wuxia wind technique elemental SFX, clean tight mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/wood_bloom",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Rapid magical blooming of spirit vines and verdant petals unfurling with warm wooden chime shimmer, "
            "xianxia wood elemental combat layer SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/wood_rustle",
        category="atomic_elem",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Whip-fast rustling burst of pine needles and flexible spirit bamboo snapping through wind, "
            "xianxia wood elemental layer SFX, crisp studio foley, no music"
        ),
    ),
    # --- 16 Impact Stems ---
    SfxStemSpec(
        stem="combat/impact/bell_toll",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.90,
        prompt_influence=0.45,
        prompt=(
            "Heavy concussive bronze temple bell strike impact sending a punchy golden shockwave thump and metallic ring, "
            "xianxia combat impact SFX, clean studio mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/blood_burst",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.65,
        prompt_influence=0.45,
        prompt=(
            "Dark crimson qi rupture impact with heavy visceral pulse thump and pressurized crimson vapor burst, "
            "stylized fantasy RPG combat impact SFX, no realistic gore, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/chain_clank",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.65,
        prompt_influence=0.50,
        prompt=(
            "Heavy steel spirit chain slamming and binding onto armor with resonant metallic clank and lock snap, "
            "crisp martial arts combat impact SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/fire_burst",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Punchy concentrated spirit-fire detonation impact with crisp ignition bang, sub-bass thump, and ember scatter, "
            "fantasy RPG combat impact SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/guqin_chord",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Explosive martial guqin harmonic chord strike releasing a sharp sonic qi shockwave impact, "
            "xianxia musical combat hit SFX, crisp clean mix, no background music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/heavy_cleave",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.70,
        prompt_influence=0.50,
        prompt=(
            "Mighty heavy-weapon cleaving blow landing with deep metallic clang, weighty kinetic crunch, and bass impact, "
            "wuxia combat impact SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/ice_shatter",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Crystalline frost lance impact shattering into sparkling sharp ice shards with cold resonant glass chime, "
            "clean punchy fantasy combat SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/lightning_crack",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Sharp thunderclap lightning bolt strike impact with blinding electric snap and immediate deep thunder punch, "
            "xianxia thunder combat impact SFX, clean studio mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/palm_thud",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.55,
        prompt_influence=0.50,
        prompt=(
            "Heavy internal-force martial arts palm strike landing with deep concussive chest thud and crisp air shockwave, "
            "wuxia combat impact SFX, tight dry punch, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/pierce_stab",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.55,
        prompt_influence=0.50,
        prompt=(
            "Focused spear or spirit-needle piercing impact punch with sharp metallic sting and tight kinetic pop, "
            "martial arts combat hit SFX, clean dry mix, no music, no gore"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/prism_chime",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Radiant prismatic light-beam impact exploding into bright crystalline starlight chimes and warm energy pulse, "
            "celestial xianxia combat impact SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/seal_thump",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.65,
        prompt_influence=0.45,
        prompt=(
            "Heavy carved jade imperial seal stamping down with deep resonant stone thump and luminous qi lock chime, "
            "xianxia seal combat impact SFX, clean studio mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/slash_cut",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.60,
        prompt_influence=0.50,
        prompt=(
            "Razor-sharp sword-qi air cleave and crisp kinetic impact slice, tight metallic edge flash "
            "with punchy sub-bass thump, Chinese martial arts combat hit SFX, no music, no gore"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/soul_rend",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Ethereal spiritual tearing impact ripping through astral aura with hollow resonant shock and dark bell shiver, "
            "xianxia soul combat impact SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/stone_crush",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.75,
        prompt_influence=0.45,
        prompt=(
            "Massive boulder slamming down with heavy earth-shaking crunch, exploding rock fragments, and sub-bass punch, "
            "earth elemental combat impact SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/water_splash",
        category="atomic_impact",
        kind="sfx",
        duration_sec=0.70,
        prompt_influence=0.45,
        prompt=(
            "High-pressure spirit water blast bursting on impact with heavy liquid slap and crisp cascading spray, "
            "water elemental combat hit SFX, clean studio mix, no music"
        ),
    ),
    # --- 9 Resonance Tail Stems ---
    SfxStemSpec(
        stem="combat/resonance/bronze_gong",
        category="atomic_resonance",
        kind="sfx",
        duration_sec=1.50,
        prompt_influence=0.45,
        prompt=(
            "Deep ceremonial ancient Chinese bronze temple gong strike with warm dark metallic shimmer and controlled decay, "
            "epic cultivation technique resonance accent SFX, clean studio recording"
        ),
    ),
    SfxStemSpec(
        stem="combat/resonance/earth_tremor",
        category="atomic_resonance",
        kind="sfx",
        duration_sec=1.35,
        prompt_influence=0.45,
        prompt=(
            "Rolling seismic aftershock tremor decaying slowly through mountain bedrock with settling gravel dust, "
            "earth technique resonance tail SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/resonance/frost_echo",
        category="atomic_resonance",
        kind="sfx",
        duration_sec=1.30,
        prompt_influence=0.45,
        prompt=(
            "Lingering crystalline frost chime echo shimmering through freezing mountain air with delicate icicle sparkle, "
            "ice technique resonance tail SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/resonance/jade_chime",
        category="atomic_resonance",
        kind="sfx",
        duration_sec=1.30,
        prompt_influence=0.45,
        prompt=(
            "Pure ancient carved jade pendant bell chime ringing softly with serene spiritual overtone decay, "
            "xianxia cultivation resonance tail SFX, clean studio recording, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/resonance/phoenix_cry",
        category="atomic_resonance",
        kind="sfx",
        duration_sec=1.45,
        prompt_influence=0.45,
        prompt=(
            "Noble distant mythic fire-phoenix harmonic call echoing across warm glowing embers and wind, "
            "xianxia fire technique resonance accent SFX, majestic clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/resonance/sword_hum",
        category="atomic_resonance",
        kind="sfx",
        duration_sec=1.30,
        prompt_influence=0.45,
        prompt=(
            "Lingering sympathetic vibration of a masterwork Chinese spirit sword humming brightly after a strike, "
            "wuxia blade resonance tail SFX, clean studio sound, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/resonance/thunder_roll",
        category="atomic_resonance",
        kind="sfx",
        duration_sec=1.45,
        prompt_influence=0.45,
        prompt=(
            "Distant rolling mountain thunder echoing across storm peaks with low crackling atmospheric decay, "
            "thunder technique resonance tail SFX, clean studio mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/resonance/void_drone",
        category="atomic_resonance",
        kind="sfx",
        duration_sec=1.40,
        prompt_influence=0.45,
        prompt=(
            "Deep eerie hollow cosmic eclipse hum and subtle astral resonance fading slowly into silence, "
            "chaos and soul technique resonance tail SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/resonance/wind_howl",
        category="atomic_resonance",
        kind="sfx",
        duration_sec=1.35,
        prompt_influence=0.45,
        prompt=(
            "Sweeping high-mountain gale echo tapering off through misty cliffs with airy harmonic tail, "
            "wind technique resonance tail SFX, clean studio mix, no music"
        ),
    ),
)


# =============================================================================
# 3. Ward Stem Builder (72 stems: 24 raise + 24 absorb + 24 shatter)
# =============================================================================
_WARD_FORM_DESC: dict[str, tuple[str, str, str]] = {
    "bell": (
        "ceremonial golden-bronze spirit bell dome barrier",
        "resonant temple bell shield",
        "protective bronze bell energy dome",
    ),
    "shell": (
        "interlocking crystalline armored carapace ward shell",
        "rigid hardened spirit-plate barrier",
        "armored elemental carapace shield",
    ),
    "veil": (
        "ethereal flowing silk-mist qi veil curtain",
        "shimmering translucent spirit-veil barrier",
        "layered spiritual mist curtain ward",
    ),
}

_WARD_ELEM_FLAVOR: dict[str, str] = {
    "chaos": "dark eclipse gravity distortion, twin-light shimmer, and cosmic phase crackle",
    "earth": "dense granite stone resonance, heavy tectonic thrum, and mineral grit",
    "fire": "warm surging spirit flame aura, crisp glowing embers, and radiant heat hum",
    "ice": "crystalline glacial frost lattice, sparkling glass chimes, and biting cold air",
    "metal": "tempered golden steel harmonics, razor sword-qi ring, and bright metallic shimmer",
    "phys": "compressed martial arts internal qi pressure, taut air force, and solid kinetic tone",
    "soul": "hollow astral bell overtones, eerie spectral resonance, and ethereal spirit mist",
    "thunder": "crackling high-voltage storm static, electric arc hum, and tight plasma snap",
    "water": "flowing pressurized spirit tide, clear droplet ripples, and smooth aquatic resonance",
    "wind": "swirling compressed gale vortex, whistling bamboo air stream, and crisp breeze rush",
    "wood": "living jade bamboo weave, verdant blooming spirit vines, and warm wooden chime",
}

_WARD_PILOT_OVERRIDES: dict[str, tuple[float, str]] = {
    "combat/ward/shatter_bell_metal": (
        1.10,
        "Protective golden bronze bell energy shield cracking and shattering explosively into ringing metallic fragments "
        "and dispersing shimmering qi sparks, crisp game combat SFX, no music",
    ),
    "combat/ward/shatter_shell_ice": (
        1.10,
        "Protective crystalline frost lotus ward barrier fracturing with tense glass crackle then shattering into "
        "cascading icy crystal shards and cold wind burst, crisp fantasy combat SFX, no music",
    ),
}


def build_ward_specs_from_recipes(recipes: dict[str, Any]) -> list[SfxStemSpec]:
    """Generate tailored specs for every unique ward stem in `assets/data/sfx_recipes.json`."""
    ward_stems: set[str] = set()
    for wdef in (recipes.get("wards") or {}).values():
        for key in ("raise_stem", "absorb_stem", "shatter_stem"):
            st = str(wdef.get(key, "") or "").strip()
            if st:
                ward_stems.add(st)

    specs: list[SfxStemSpec] = []
    for stem in sorted(ward_stems):
        name = stem.rsplit("/", 1)[-1]  # e.g. raise_bell_metal
        parts = name.split("_", 2)
        if len(parts) != 3:
            raise ValueError(f"Unexpected ward stem format: {stem}")
        action, form, elem = parts
        form_raise, form_absorb, form_shatter = _WARD_FORM_DESC[form]
        elem_desc = _WARD_ELEM_FLAVOR[elem]

        if stem in _WARD_PILOT_OVERRIDES:
            dur, prompt = _WARD_PILOT_OVERRIDES[stem]
            cat = f"ward_{action}"
        elif action == "raise":
            dur = 0.75
            cat = "ward_raise"
            prompt = (
                f"Manifesting a {form_raise} locking firmly into place with {elem_desc}, "
                f"rising protective energy hum for a Chinese xianxia RPG combat ward raise SFX, clean studio mix, no music"
            )
        elif action == "absorb":
            dur = 0.55
            cat = "ward_absorb"
            prompt = (
                f"Incoming strike cleanly deflected and absorbed by a {form_absorb} with tight elastic energy ripple "
                f"and {elem_desc}, crisp reactive xianxia ward block SFX, punchy dry mix, no music"
            )
        elif action == "shatter":
            dur = 0.95
            cat = "ward_shatter"
            prompt = (
                f"A {form_shatter} fracturing sharply and shattering explosively into dispersing fragments with {elem_desc}, "
                f"dramatic xianxia combat shield break SFX, crisp punchy mix, no music"
            )
        else:
            raise ValueError(f"Unknown ward action {action!r} in {stem}")

        specs.append(
            SfxStemSpec(
                stem=stem,
                category=cat,
                kind="sfx",
                duration_sec=dur,
                prompt_influence=0.45,
                prompt=prompt,
            )
        )
    return specs


# =============================================================================
# 4. All 58 Tier-3 Hero Ultimate Clips + Heavenly Tribulation
# =============================================================================
HERO_EXACT_SPECS: dict[str, tuple[float, str]] = {
    "combat/hero/tribulation_strike": (
        2.20,
        "Apocalyptic heavenly tribulation thunderbolt descending from storm clouds: rising ominous electric pressure, "
        "blinding colossal lightning crack impact, and deep rolling mountain thunder rumble, epic xianxia ultimate SFX, no music",
    ),
    "combat/hero/aftershock-slam": (
        1.75,
        "Colossal earth-shattering martial slam: heavy stone qi build-up, thunderous mountain-splitting impact crunch, "
        "and deep cascading seismic aftershock tremor waves, epic xianxia ultimate SFX, no music",
    ),
    "combat/hero/ambush-talisman": (
        1.65,
        "Hidden Taoist paper talismans springing simultaneously in an ambush: crisp snap of three seals igniting, "
        "sharp spiritual snare burst, and resonant jade lock chime, xianxia ultimate SFX, no music",
    ),
    "combat/hero/ash-feather-gale": (
        1.75,
        "Sweeping ashen phoenix flame gale ultimate: howling fiery wind vortex carrying crackling glowing embers, "
        "blazing scorch surge, and distant noble phoenix harmonic shimmer, xianxia ultimate SFX, no music",
    ),
    "combat/hero/blade-thousand-cut-return": (
        2.00,
        "Legendary sea of flying spirit-swords ultimate attack: shimmering chorus of dozens of ringing steel blades "
        "converging into a rapid cascading flurry of razor sword-qi slashes ending in one crisp resonant blade ring, no music",
    ),
    "combat/hero/body-splitting-the-mountain": (
        1.85,
        "Titanic mountain-splitting great-axe blow: weighty rising kinetic inhale, colossal iron-and-rock cleaving impact "
        "splitting a cliffside apart, and heavy echoing boulder collapse, epic xianxia ultimate SFX, no music",
    ),
    "combat/hero/branding-seal": (
        1.70,
        "Heavy spectral branding seal stamping directly into the soul: eerie spirit hum, scorching deep jade-seal impact thump, "
        "and haunting resonant soul bell ring, xianxia ultimate SFX, no music",
    ),
    "combat/hero/broken-sleeve-stroke": (
        1.65,
        "Decisive hidden-sleeve master sword stroke: crisp silk sleeve snap, blinding razor steel flash cutting cleanly "
        "through armor wards, and pure lingering cold sword-qi hum, wuxia ultimate SFX, no music",
    ),
    "combat/hero/corona-lance-of-totality": (
        2.00,
        "Mythic eclipsed-sun solar corona lance ultimate attack: eerie gravity-hush inhale followed by a blazing "
        "celestial beam pierce, resonant bronze-bell shockwave, and swirling cosmic flame tail, xianxia RPG hero SFX, no music",
    ),
    "combat/hero/crane-edge-draw": (
        1.60,
        "Swift lone-crane iaijutsu sword draw ultimate: piercing metallic unsheathe flash, lightning-fast twin razor slashes "
        "with airy wing rush, and bright steel ring, wuxia ultimate SFX, no music",
    ),
    "combat/hero/earth-mountain-presses-sky": (
        1.90,
        "Monumental celestial mountain seal descending from above: crushing atmospheric pressure swell, massive granite seal "
        "slamming down with earth-shaking impact, and deep cavernous bedrock tremor, xianxia ultimate SFX, no music",
    ),
    "combat/hero/eclipse-heaven-light-slash": (
        1.85,
        "Dual-edged solar light and lunar shadow flying blade ultimate: dazzling prismatic sword charge, sweeping cosmic "
        "crescent cleave combining crystalline chime and dark void warp, xianxia ultimate SFX, no music",
    ),
    "combat/hero/eclipse-mirror-reflection": (
        1.80,
        "Sun-moon ancient bronze eclipse mirror focusing a celestial beam: luminous harmonic mirror alignment, piercing "
        "light-and-shadow refracted ray burst, and crystalline astral shimmer, xianxia ultimate SFX, no music",
    ),
    "combat/hero/exposing-thread": (
        1.55,
        "Sinister chaos fate-thread snapping tight to strip away defenses: taut ghostly string pluck, sharp reality-ripping "
        "curse snap, and shimmering dark unraveling hum, xianxia ultimate SFX, no music",
    ),
    "combat/hero/force-chaos-foreclose": (
        1.80,
        "Ruin Ledger forbidden chaos seal foreclosing fate: ominous dark gravity swell, heavy imperial judgment seal slam "
        "shattering defenses with chaotic distortion crackle and dark bronze toll, xianxia ultimate SFX, no music",
    ),
    "combat/hero/frozen-hour-seal": (
        1.75,
        "Time-freezing Taoist seal strike: crisp decelerating clockwork chime slowing to a stop, heavy crystal-jade seal "
        "impact thump, and eerie suspended air hush resonance, xianxia ultimate SFX, no music",
    ),
    "combat/hero/frozen-marrow-pact": (
        1.75,
        "Forbidden blood-and-frost pact strike: visceral dark pulse inhale, piercing glacial spear freeze penetrating deep "
        "with crackling subzero ice shatter and hollow chill echo, xianxia ultimate SFX, no music",
    ),
    "combat/hero/general-last-coin-flick": (
        1.50,
        "Deadly final spirit-coin flick ultimate: crisp brass coin spin ring, supersonic metallic bullet snap tearing through "
        "air, and razor-sharp pinpoint kinetic impact crack, wuxia ultimate SFX, no music",
    ),
    "combat/hero/ice-moon-stills-tide": (
        1.80,
        "Lunar frost sword stroke freezing an entire tide: serene cold silver blade draw, sweeping crystalline ice-wave slash "
        "flash-freezing water with pure sparkling glass chime decay, xianxia ultimate SFX, no music",
    ),
    "combat/hero/last-light-on-the-field": (
        1.80,
        "Descending sunset cloud-pillar earth strike: warm solemn atmospheric rush, massive glowing earthen cloud crashing "
        "down with heavy thunderous impact and warm bronze gong shimmer, xianxia ultimate SFX, no music",
    ),
    "combat/hero/metal-golden-coin-rain": (
        1.75,
        "Torrential storm of golden spirit-coins raining down: cascading shower of hundreds of ringing metallic coins "
        "whistling swiftly and hammering rapidly like gilded hail, xianxia ultimate SFX, no music",
    ),
    "combat/hero/millstone-palm": (
        1.65,
        "Heavy grinding stone-millstone martial palm strike: swirling rocky qi vortex, crushing double-impact granite palm "
        "slam with grinding stone grit and dense bass punch, xianxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-eighth-movement": (
        1.80,
        "Ancient imperial Nine Shao eighth movement: soaring resonant jade-flute and ceremonial bronze-bell harmonic burst "
        "blazing with rising spirit fire and radiant soul shockwave, xianxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-fifth-movement": (
        1.75,
        "Nine Shao fifth movement summoning mythic beasts: booming ceremonial war-drum and bronze chime resonance paired "
        "with roaring spirit-fire rush and time-slowing harmonic pulse, xianxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-first-movement": (
        1.65,
        "Nine Shao first movement awakening ancient pipes: crisp bamboo panpipe breath ignition sparking a bright curling "
        "wave of ceremonial spirit fire and warm harmonic ring, xianxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-next-movement": (
        1.65,
        "Flowing Nine Shao fiery court-music strike: sharp ceremonial chime and resonant guqin harmonic sweep igniting "
        "a crisp rolling ember wave and clear soul echo, xianxia ultimate SFX, no music",
    ),
    "combat/hero/nine-shao-ninth-movement": (
        2.00,
        "Forbidden pinnacle Nine Shao ninth movement, advent of the immortal phoenix: blinding golden bell and harmonic "
        "resonance stopping time, explosive celestial fire eruption, and majestic echoing phoenix cry, xianxia ultimate SFX, no music",
    ),
    "combat/hero/no-one-is-seen": (
        1.55,
        "Empty-mountain stealth vanishing art: soft rustle of pine leaves vanishing into misty mountain wind, subtle hollow "
        "jade chime shimmer, and ghostly swift phantom step fade, xianxia ultimate SFX, no music",
    ),
    "combat/hero/north-star-writ": (
        1.75,
        "Heavenly Pole Star imperial decree strike: sharp celestial brass scroll unfurling, blazing silver starlight metal "
        "seal slamming down with ringing iron judgment bell decay, xianxia ultimate SFX, no music",
    ),
    "combat/hero/penumbra-mirror-ward": (
        1.75,
        "Sun-moon penumbra mirror stance activation: eerie shadowed veil sweeping around like silk, radiant crystalline "
        "eclipse mirror locking in with warm light-flare chime and low astral hum, xianxia ultimate SFX, no music",
    ),
    "combat/hero/quarry-offering": (
        1.80,
        "Sacrificial deep-vein earth offering ultimate: tense resonant pulse draw, massive jagged quarry monolith erupting "
        "upward with shattering stone crunch and deep earthen rumble, xianxia ultimate SFX, no music",
    ),
    "combat/hero/rain-on-the-withered-lotus": (
        1.65,
        "Tranquil foresight rain-listening art: crisp scattered raindrops tapping dried lotus leaves, serene water-droplet "
        "bell clarity chime, and swift silken evasion breeze, xianxia ultimate SFX, no music",
    ),
    "combat/hero/returning-light": (
        1.65,
        "Empty-mountain wood restoration art: warm golden forest sunbeam swell, blooming spirit blossoms with gentle wooden "
        "wind chime shimmer and soothing verdant qi wave, xianxia ultimate SFX, no music",
    ),
    "combat/hero/shattering-mantle": (
        1.75,
        "Frost armor mantle forming and bursting into razor ice: crisp crystalline glacial plates snapping together then "
        "exploding outward in a sparkling blizzard shard blast, xianxia ultimate SFX, no music",
    ),
    "combat/hero/sleet-volley": (
        1.65,
        "Rapid-fire volley of razor ice needles: piercing wintry wind draw followed by five crisp whistling icicle darts "
        "launching in rapid sequence and shattering like crystal glass, xianxia ultimate SFX, no music",
    ),
    "combat/hero/soul-song-seal-ledger-stamp": (
        1.80,
        "Nine Seal Ledger heavy soul judgment stamp: ominous ghostly chord swell, massive bronze-and-jade ledger seal "
        "slamming down with deep concussive thud and lingering spectral bell toll, xianxia ultimate SFX, no music",
    ),
    "combat/hero/soul-song-seal-thousand-string-dirge": (
        1.85,
        "Hollow Bell Canon thousand-string spectral dirge: cascading harmonic sweep of dozens of ghostly guqin silk strings "
        "converging into a piercing hollow bell shockwave and eerie astral echo, xianxia ultimate SFX, no music",
    ),
    "combat/hero/stilled-instant": (
        1.70,
        "Glacial time-stop seal strike: sharp crystalline freeze crack locking ambient air dead silent, crisp frost-bell "
        "chime impact, and cold shimmering suspended echo, xianxia ultimate SFX, no music",
    ),
    "combat/hero/stone-warden-call": (
        1.75,
        "Summoning an ancient mountain stone guardian: deep subterranean rumble, massive interlocking granite blocks rising "
        "and grinding into an armored cairn sentinel with resonant stone thud, xianxia ultimate SFX, no music",
    ),
    "combat/hero/storm-bank": (
        1.75,
        "Gathering and unleashing chained storm-bank thunderbolts: rapid triple static charge crackle followed by three "
        "blistering back-to-back lightning arc snaps and tight thunder punch, xianxia ultimate SFX, no music",
    ),
    "combat/hero/stormcloud-familiar": (
        1.70,
        "Summoning a crackling miniature thundercloud spirit: swirling dark storm wind swell, lively electric arcs zipping "
        "around a buoyant cloud with crisp snapping plasma sparks, xianxia ultimate SFX, no music",
    ),
    "combat/hero/ten-thousand-pines-answer": (
        1.75,
        "Ten thousand mountain pines answering in surging green wind: deep rolling forest wave swoosh through dense pine "
        "boughs, crisp verdant wooden chime pulse, and sweeping healing breeze, xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-lake-shows-the-moon": (
        1.70,
        "Still Water Mirror stance activation: serene single water droplet falling into a glassy lake creating a pure "
        "concentric crystalline mirror ripple and calm silver chime resonance, xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-night-is-long": (
        1.80,
        "Summoning an endless midnight rain formation field: sweeping cool downpour curtain unfolding across the arena "
        "with gentle steady rain patter and distant soothing water chime, xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-pivot-does-not-turn": (
        1.70,
        "Immovable Heavenly Pivot stance anchoring to earth: deep resonant iron-and-stone gravity lock settling solidly "
        "into bedrock with calm ceremonial bronze gong hum, xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-sunset-clouds-fly-with-the-lone-duck": (
        1.75,
        "Raising a luminous golden sunset cloud field: expansive serene mountain breeze billowing outward with warm glowing "
        "earth-qi shimmer and faint distant wild-goose wing rush, xianxia ultimate SFX, no music",
    ),
    "combat/hero/the-wave-comes-back": (
        1.70,
        "Returning tidal wave counter art: drawing ocean undertow inhale reversing sharply into a cresting foaming river "
        "wave crash with clear sparkling jade chime decay, xianxia ultimate SFX, no music",
    ),
    "combat/hero/through-the-mountain": (
        1.80,
        "Armor-piercing mountain-boring spirit sword thrust: intense concentrated steel hum, supersonic piercing lance "
        "punching straight through solid rock and shield with ringing iron shockwave, xianxia ultimate SFX, no music",
    ),
    "combat/hero/thunder-ninth-verdict": (
        1.90,
        "Heavenly Tribulation Ninth Verdict ultimate seal: ominous sky-splitting electric charge, colossal lightning-seal "
        "hammering down with shattering thunderclap and rolling mountain storm echo, xianxia ultimate SFX, no music",
    ),
    "combat/hero/thunderclap-bind": (
        1.70,
        "Snaring thunderclap lightning bind: blinding crisp thunder snap locking sizzling electric shackles taut around "
        "the target with tense crackling arc decay, xianxia ultimate SFX, no music",
    ),
    "combat/hero/tribulation-seal": (
        1.80,
        "Heavenly tribulation branding seal: sizzling purple storm-qi gathering into a heavy descending thunder-jade stamp "
        "followed by crackling warning arcs and deep rumble, xianxia ultimate SFX, no music",
    ),
    "combat/hero/twin-orb-convergence": (
        1.90,
        "Converging solar light and lunar shadow twin orbs: dual spiraling harmonic energies colliding into two massive "
        "hybrid celestial shockwaves of bright prism chime and dark cosmic boom, xianxia ultimate SFX, no music",
    ),
    "combat/hero/umbral-eclipse-shroud": (
        1.75,
        "Lunar umbra darkness shrouding the battlefield: sweeping cold eclipse shadow curtain rushing overhead with low "
        "gravity warp, hushed astral shimmer, and subtle dark chime, xianxia ultimate SFX, no music",
    ),
    "combat/hero/voices-on-the-empty-mountain": (
        1.65,
        "Empty-mountain resonant earth echo strike: crisp stone-and-wind martial strike rebounding twice across a misty "
        "mountain valley with crystalline canyon echo decay, xianxia ultimate SFX, no music",
    ),
    "combat/hero/walking-on-still-water": (
        1.50,
        "Effortless water-skimming martial footwork: light swift silk-step gliding across glassy water surface with crisp "
        "twin liquid ripples and refreshing cold breeze chime, xianxia ultimate SFX, no music",
    ),
    "combat/hero/water-abyss-seal-descends": (
        1.85,
        "Deep ocean abyss seal descending from above: crushing underwater current pressure swell, heavy submerged torrent "
        "seal crashing down with deep booming hydro-impact and swirling undertow, xianxia ultimate SFX, no music",
    ),
    "combat/hero/weigh-the-heart": (
        1.75,
        "Heavenly Pivot iron scale judgment strike: solemn ringing bronze balance chime tipping decisively into a massive "
        "razor-metal verdict cleave with heavy resonant iron echo, xianxia ultimate SFX, no music",
    ),
    "combat/hero/wind-heron-takes-wing": (
        1.60,
        "Swift Gale Courier wind-heron ascension sweep: crisp rapid wingbeat burst lifting into a razor-sharp spiraling "
        "mountain gale slash with airy whistling tail, xianxia ultimate SFX, no music",
    ),
}


def build_hero_specs_from_recipes(recipes: dict[str, Any]) -> list[SfxStemSpec]:
    """Build all 58 hero clip specs (57 Tier-3 arts + tribulation_strike)."""
    hero_stems: set[str] = set()
    for rec in (recipes.get("arts") or {}).values():
        hc = str(rec.get("hero_clip", "") or "").strip()
        if hc:
            hero_stems.add(hc)
    for rec in (recipes.get("special") or {}).values():
        hc = str(rec.get("hero_clip", "") or "").strip()
        if hc:
            hero_stems.add(hc)

    missing = sorted(hero_stems - set(HERO_EXACT_SPECS.keys()))
    if missing:
        raise ValueError(f"Missing hero prompt definitions for: {missing}")

    specs: list[SfxStemSpec] = []
    for stem in sorted(hero_stems):
        dur, prompt = HERO_EXACT_SPECS[stem]
        specs.append(
            SfxStemSpec(
                stem=stem,
                category="hero_t3",
                kind="sfx",
                duration_sec=dur,
                prompt_influence=0.45,
                prompt=prompt,
            )
        )
    return specs


# =============================================================================
# 5. All 33 Story-004 Non-Combat Cues (23 Gameplay SFX + 9 UI + 1 Ambience)
# =============================================================================
NONCOMBAT_SPECS: tuple[SfxStemSpec, ...] = (
    # --- 23 Gameplay SFX Cues (assets/audio/sfx/<cue>/<cue>.ogg) ---
    SfxStemSpec(
        stem="noncombat/sfx/turn_settle",
        category="story_sfx",
        kind="sfx",
        cue_id="turn_settle",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Crisp wooden calligraphy scroll unfurling paired with a gentle single carved jade wind chime tap, "
            "calm seasonal turn resolution SFX for a Chinese xianxia strategy RPG, clean studio sound, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/breakthrough_success",
        category="story_sfx",
        kind="sfx",
        cue_id="breakthrough_success",
        duration_sec=1.80,
        prompt_influence=0.45,
        prompt=(
            "Triumphant cultivation realm breakthrough: surging pure spiritual qi ascent bursting open a crystalline "
            "lotus seal with radiant golden temple bell resonance and shimmering wind chimes, xianxia RPG SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/breakthrough_fail",
        category="story_sfx",
        kind="sfx",
        cue_id="breakthrough_fail",
        duration_sec=1.35,
        prompt_influence=0.45,
        prompt=(
            "Failed cultivation breakthrough qi backlash: tense rising energy fracturing suddenly with a dull cracked "
            "jade snap, dispersing heavy sighing wind, and low muted bronze thud, xianxia RPG SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/tribulation_start",
        category="story_sfx",
        kind="sfx",
        cue_id="tribulation_start",
        duration_sec=1.80,
        prompt_influence=0.45,
        prompt=(
            "Ominous Heavenly Tribulation onset: gathering dark storm clouds rolling across mountain peaks, crackling "
            "celestial lightning pressure, and one deep foreboding ancient bronze temple bell toll, xianxia SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/tribulation_wave",
        category="story_sfx",
        kind="sfx",
        cue_id="tribulation_wave",
        duration_sec=1.40,
        prompt_influence=0.45,
        prompt=(
            "Heavenly Tribulation lightning wave impact: sharp crashing sky thunderbolt striking a protective qi barrier "
            "with sizzling electric surge and tight rolling thunder decay, xianxia RPG SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/tribulation_pass",
        category="story_sfx",
        kind="sfx",
        cue_id="tribulation_pass",
        duration_sec=1.80,
        prompt_influence=0.45,
        prompt=(
            "Surviving Heavenly Tribulation: storm winds parting into serene sunlit mountain air with pure uplifting "
            "celestial jade chimes, warm golden bell glow, and spiritual ascension shimmer, xianxia RPG SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/tribulation_fail",
        category="story_sfx",
        kind="sfx",
        cue_id="tribulation_fail",
        duration_sec=1.60,
        prompt_influence=0.45,
        prompt=(
            "Defeat under Heavenly Tribulation: shattering protective spirit barrier overwhelmed by a heavy dark "
            "thunderclap collapse and hollow fading wind rumble, xianxia RPG SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/combat_start",
        category="story_sfx",
        kind="sfx",
        cue_id="combat_start",
        duration_sec=1.10,
        prompt_influence=0.50,
        prompt=(
            "Chinese martial arts duel begin cue: sharp ceremonial war drum strike paired with crisp jian sword draw "
            "steel ring, decisive wuxia combat start SFX, clean studio mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/combat_hit",
        category="story_sfx",
        kind="sfx",
        cue_id="combat_hit",
        duration_sec=0.60,
        prompt_influence=0.50,
        prompt=(
            "Crisp general martial arts combat hit: punchy kinetic strike thud with brief qi spark flash, "
            "clean tight wuxia RPG impact SFX, dry studio mix, no gore, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/combat_crit",
        category="story_sfx",
        kind="sfx",
        cue_id="combat_crit",
        duration_sec=0.85,
        prompt_influence=0.50,
        prompt=(
            "Explosive martial arts critical hit: razor-sharp steel flash and concussive qi shockwave burst with "
            "bright metallic bell ring accent, punchy wuxia RPG crit SFX, clean mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/combat_win",
        category="story_sfx",
        kind="sfx",
        cue_id="combat_win",
        duration_sec=1.50,
        prompt_influence=0.45,
        prompt=(
            "Martial victory stinger SFX: clean sword sheathing click followed by a noble resonant bronze gong bloom "
            "and uplifting crisp jade chime flourish, Chinese xianxia RPG win SFX, no full music track"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/combat_loss",
        category="story_sfx",
        kind="sfx",
        cue_id="combat_loss",
        duration_sec=1.40,
        prompt_influence=0.45,
        prompt=(
            "Solemn martial defeat SFX: deep muted low temple drum and hollow descending bronze bell resonance fading "
            "into cold mountain wind, Chinese xianxia RPG loss SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/craft_forge",
        category="story_sfx",
        kind="sfx",
        cue_id="craft_forge",
        duration_sec=1.15,
        prompt_influence=0.50,
        prompt=(
            "Spirit artifact forging: crisp ringing hammer strike on glowing celestial steel anvil followed by brief "
            "hissing quench steam and bright metallic chime, xianxia crafting SFX, clean foley, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/craft_pill",
        category="story_sfx",
        kind="sfx",
        cue_id="craft_pill",
        duration_sec=1.15,
        prompt_influence=0.45,
        prompt=(
            "Taoist alchemy elixir pill completion: warm bubbling bronze cauldron condensing into a pure crystalline "
            "pop, aromatic steam puff, and delicate sparkling jade chime, xianxia alchemy SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/craft_talisman",
        category="story_sfx",
        kind="sfx",
        cue_id="craft_talisman",
        duration_sec=1.00,
        prompt_influence=0.45,
        prompt=(
            "Drawing and sealing a Taoist talisman: brisk ink brush stroke across rice paper culminating in a bright "
            "golden spiritual spark seal and crisp paper snap, xianxia crafting SFX, clean foley, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/auction_bid",
        category="story_sfx",
        kind="sfx",
        cue_id="auction_bid",
        duration_sec=0.65,
        prompt_influence=0.50,
        prompt=(
            "Crisp hardwood auction gavel tap on a polished wooden block paired with a brief clink of spirit-stone coins, "
            "refined Chinese auction house bid SFX, clean studio foley, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/auction_won",
        category="story_sfx",
        kind="sfx",
        cue_id="auction_won",
        duration_sec=1.25,
        prompt_influence=0.45,
        prompt=(
            "Auction lot won: decisive double hardwood gavel strike followed by a gleaming small brass bell ring "
            "and shimmering pouch of jade spirit stones, xianxia RPG SFX, clean studio sound, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/beast_tame",
        category="story_sfx",
        kind="sfx",
        cue_id="beast_tame",
        duration_sec=1.35,
        prompt_influence=0.45,
        prompt=(
            "Spirit beast bonding and taming: gentle warm magical spirit chime swirl harmonizing with an affectionate "
            "mythic creature purr-chirp and luminous soul-pact shimmer, xianxia RPG SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/achievement_unlock",
        category="story_sfx",
        kind="sfx",
        cue_id="achievement_unlock",
        duration_sec=1.35,
        prompt_influence=0.45,
        prompt=(
            "Prestigious achievement unlocked chime: ascending trio of crystalline imperial jade bells blooming into "
            "a warm sparkling golden shimmer, refined Chinese xianxia RPG reward SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/event_open",
        category="story_sfx",
        kind="sfx",
        cue_id="event_open",
        duration_sec=0.90,
        prompt_influence=0.45,
        prompt=(
            "Narrative event scroll opening: smooth brisk parchment scroll unrolling with a subtle warm wooden clack "
            "and soft atmospheric chime accent, xianxia strategy RPG SFX, clean foley, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/sfx_gp_pledge",
        category="story_sfx",
        kind="sfx",
        cue_id="sfx_gp_pledge",
        duration_sec=1.30,
        prompt_influence=0.45,
        prompt=(
            "Solemn Daoist Grand Path oath pledge: resonant ancient bronze temple bell strike locking in with a firm "
            "carved jade seal thump and luminous rising spiritual resonance, xianxia RPG SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/sfx_gp_stage_complete",
        category="story_sfx",
        kind="sfx",
        cue_id="sfx_gp_stage_complete",
        duration_sec=1.60,
        prompt_influence=0.45,
        prompt=(
            "Grand Path milestone stage completed: harmonious ceremonial chime cascade rising into a majestic warm "
            "temple gong bloom and sparkling celestial qi shimmer, xianxia RPG SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/sfx/sfx_gp_setback",
        category="story_sfx",
        kind="sfx",
        cue_id="sfx_gp_setback",
        duration_sec=1.15,
        prompt_influence=0.45,
        prompt=(
            "Daoist Grand Path setback omen: brittle jade pendant crack followed by a low somber muffled temple bell "
            "and brief cold mountain gust, xianxia RPG SFX, clean studio mix, no music"
        ),
    ),
    # --- 9 UI Cues (assets/audio/ui/<cue>/<cue>.ogg) ---
    SfxStemSpec(
        stem="noncombat/ui/button_click",
        category="story_ui",
        kind="ui",
        cue_id="button_click",
        duration_sec=0.50,
        prompt_influence=0.55,
        prompt=(
            "Single ultra-clean crisp lacquered bamboo and jade tile UI button click tap, subtle refined tactile wood "
            "click for a Chinese ink-wash RPG interface, very short dry studio sound, no reverb, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/ui/window_open",
        category="story_ui",
        kind="ui",
        cue_id="window_open",
        duration_sec=0.55,
        prompt_influence=0.50,
        prompt=(
            "Soft crisp silk scroll and light cedar wood panel sliding open smoothly for a Chinese RPG UI window, "
            "clean tactile paper-and-wood foley, brief dry studio sound, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/ui/window_close",
        category="story_ui",
        kind="ui",
        cue_id="window_close",
        duration_sec=0.50,
        prompt_influence=0.50,
        prompt=(
            "Soft crisp lacquered wood scroll box closing shut cleanly with a gentle muted paper fold settle, "
            "Chinese RPG UI window close SFX, short dry studio foley, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/ui/tab_switch",
        category="story_ui",
        kind="ui",
        cue_id="tab_switch",
        duration_sec=0.50,
        prompt_influence=0.55,
        prompt=(
            "Light crisp rice-paper page turn and delicate bamboo slip flick for switching UI tabs in a Chinese RPG, "
            "very short clean dry tactile sound, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/ui/toast_notify",
        category="story_ui",
        kind="ui",
        cue_id="toast_notify",
        duration_sec=0.65,
        prompt_influence=0.50,
        prompt=(
            "Gentle clear single small jade chime ping notification, pleasant unobtrusive UI toast alert sound "
            "for a serene Chinese xianxia RPG, clean studio recording, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/ui/alert_warn",
        category="story_ui",
        kind="ui",
        cue_id="alert_warn",
        duration_sec=0.70,
        prompt_influence=0.50,
        prompt=(
            "Sharp focused double wooden clapper and tense small brass bell warning ping, clear non-harsh UI caution "
            "alert for a Chinese strategy RPG, clean studio sound, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/ui/refusal",
        category="story_ui",
        kind="ui",
        cue_id="refusal",
        duration_sec=0.50,
        prompt_influence=0.55,
        prompt=(
            "Short low muted wooden block double-knock indicating an invalid or refused UI action, "
            "clean subtle tactile negative feedback SFX for a Chinese RPG, dry studio sound, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/ui/save_ok",
        category="story_ui",
        kind="ui",
        cue_id="save_ok",
        duration_sec=0.70,
        prompt_influence=0.50,
        prompt=(
            "Satisfying soft jade ink-seal stamp tap followed by a warm reassuring small chime glow, "
            "clean game save confirmation UI SFX for a Chinese xianxia RPG, no music"
        ),
    ),
    SfxStemSpec(
        stem="noncombat/ui/slider_tick",
        category="story_ui",
        kind="ui",
        cue_id="slider_tick",
        duration_sec=0.50,
        prompt_influence=0.55,
        prompt=(
            "Single tiny ultra-crisp delicate bamboo abacus bead tick click for a settings UI slider notch, "
            "minimal subtle dry tactile sound, no reverb, no music"
        ),
    ),
    # --- 1 Looping Ambience (assets/audio/ambience/map_default/map_default.ogg) ---
    SfxStemSpec(
        stem="noncombat/ambience/map_default",
        category="story_ambience",
        kind="ambience",
        cue_id="map_default",
        duration_sec=9.00,
        prompt_influence=0.40,
        loop=True,
        prompt=(
            "Serene high Chinese misty mountain peak gentle breeze softly rustling through distant bamboo groves "
            "with very faint tranquil wooden wind-chime atmosphere, peaceful meditative xianxia world map ambient bed, "
            "steady even volume, seamless continuous loop, no music, no voices, no birdsong bursts"
        ),
    ),
)


# =============================================================================
# Core Helpers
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


def build_all_specs() -> list[SfxStemSpec]:
    """Build the complete 221-item Phase 4B SFX & Ambience manifest."""
    recipes = json.loads(SFX_RECIPES_JSON.read_text(encoding="utf-8"))
    ward_specs = build_ward_specs_from_recipes(recipes)
    hero_specs = build_hero_specs_from_recipes(recipes)
    all_specs = list(ATOMIC_STEM_SPECS) + ward_specs + hero_specs + list(NONCOMBAT_SPECS)

    # Check uniqueness
    seen: set[str] = set()
    for s in all_specs:
        if s.stem in seen:
            raise ValueError(f"Duplicate stem in manifest: {s.stem}")
        seen.add(s.stem)
    return all_specs


def verify_manifest_coverage(specs: list[SfxStemSpec], check_full: bool) -> dict[str, Any]:
    """Verify combat stems against `sfx_recipes.json` and non-combat cues against `audio_config.json`."""
    recipes = json.loads(SFX_RECIPES_JSON.read_text(encoding="utf-8"))
    audio_cfg = json.loads(AUDIO_CONFIG_JSON.read_text(encoding="utf-8"))

    referenced_combat: set[str] = set()
    for rec in (recipes.get("arts") or {}).values():
        hc = str(rec.get("hero_clip", "") or "").strip()
        if hc:
            referenced_combat.add(hc)
        for lyr in rec.get("layers") or []:
            st = str(lyr.get("stem", "") or "").strip()
            if st:
                referenced_combat.add(st)
    for wdef in (recipes.get("wards") or {}).values():
        for key in ("raise_stem", "absorb_stem", "shatter_stem"):
            st = str(wdef.get(key, "") or "").strip()
            if st:
                referenced_combat.add(st)
    for rec in (recipes.get("special") or {}).values():
        hc = str(rec.get("hero_clip", "") or "").strip()
        if hc:
            referenced_combat.add(hc)
        for lyr in rec.get("layers") or []:
            st = str(lyr.get("stem", "") or "").strip()
            if st:
                referenced_combat.add(st)

    spec_combat = {s.stem for s in specs if not s.stem.startswith("noncombat/")}
    unknown_combat = sorted(spec_combat - referenced_combat)
    missing_combat = sorted(referenced_combat - spec_combat) if check_full else []

    expected_sfx = set((audio_cfg.get("sfx") or {}).get("cues", {}).keys())
    expected_ui = set((audio_cfg.get("ui") or {}).get("cues", {}).keys())
    expected_amb = set((audio_cfg.get("ambience") or {}).get("pools", {}).keys())

    spec_sfx = {s.cue_id for s in specs if s.category == "story_sfx"}
    spec_ui = {s.cue_id for s in specs if s.category == "story_ui"}
    spec_amb = {s.cue_id for s in specs if s.category == "story_ambience"}

    missing_noncombat: list[str] = []
    if check_full:
        missing_noncombat.extend(f"sfx/{c}" for c in sorted(expected_sfx - spec_sfx))
        missing_noncombat.extend(f"ui/{c}" for c in sorted(expected_ui - spec_ui))
        missing_noncombat.extend(f"ambience/{c}" for c in sorted(expected_amb - spec_amb))

    return {
        "referenced_combat_total": len(referenced_combat),
        "unknown_combat": unknown_combat,
        "missing_combat": missing_combat,
        "missing_noncombat": missing_noncombat,
    }


def call_elevenlabs_sfx(spec: SfxStemSpec, api_key: str) -> bytes:
    """Call ElevenLabs Sound Effects v2 API (`mp3_44100_128`, explicit duration) and return MP3 bytes."""
    payload: dict[str, Any] = {
        "text": spec.prompt,
        "duration_seconds": round(float(spec.duration_sec), 2),
        "prompt_influence": round(float(spec.prompt_influence), 2),
        "model_id": ELEVENLABS_MODEL_ID,
    }
    if spec.loop:
        payload["loop"] = True

    url = f"{ELEVENLABS_SFX_ENDPOINT}?output_format={ELEVENLABS_OUTPUT_FORMAT}"
    last_err: str | None = None

    for attempt in range(5):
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
            # If loop flag rejected with 400/422, drop loop and retry once immediately
            if exc.code in (400, 422) and payload.get("loop"):
                payload.pop("loop", None)
                continue
            if exc.code in (429, 500, 502, 503, 504) and attempt < 4:
                backoff = min(60, 5 * (2**attempt))
                time.sleep(backoff)
                continue
            raise RuntimeError(last_err) from exc
        except Exception as exc:
            last_err = f"ElevenLabs error: {exc}"
            if attempt < 4:
                backoff = min(45, 4 * (2**attempt))
                time.sleep(backoff)
                continue
            raise RuntimeError(last_err) from exc

    raise RuntimeError(last_err or "ElevenLabs unknown error")


def probe_ogg_health(ogg_path: Path, ffmpeg_exe: str, ffprobe_exe: str | None) -> dict[str, Any]:
    """Verify valid Ogg Vorbis stream, non-zero duration, and non-silent RMS loudness."""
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
        if duration < 0.05:
            return {"ok": False, "reason": f"too_short:{duration:.3f}s", "duration_sec": duration}

    # Volumedetect check for silence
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
    spec: SfxStemSpec,
    raw_src: Path,
    dst_ogg: Path,
    *,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    overwrite: bool = True,
) -> dict[str, Any]:
    """Normalize raw MP3 to `-16 LUFS` (SFX/UI) or `-20 LUFS` (ambience) `.ogg` (`libvorbis -q:a 5`)."""
    lufs = float(install_mod.DEFAULT_LUFS[spec.kind])
    loop_fade = float(install_mod.DEFAULT_LOOP_FADE_SEC) if spec.kind == "ambience" else 0.0
    trim_silence = spec.kind != "ambience"
    fade_ms = float(install_mod.DEFAULT_SFX_FADE_MS) if spec.kind in ("sfx", "ui") else 0.0

    def _run_norm(use_trim: bool) -> None:
        job = install_mod.InstallJob(
            kind=spec.kind,
            target=spec.cue_id or dst_ogg.stem,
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
            loop_fade_sec=loop_fade,
            trim_silence=use_trim,
            fade_ms=fade_ms,
            overwrite=overwrite,
            ffprobe_exe=ffprobe_exe,
        )
        # Keep native 44.1 kHz sample rate (loudnorm internally upsamples to 192 kHz unless -ar is specified).
        if "-c:a" in cmd and "-ar" not in cmd:
            ca_idx = cmd.index("-c:a")
            cmd[ca_idx:ca_idx] = ["-ar", "44100"]
        dst_ogg.parent.mkdir(parents=True, exist_ok=True)
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if proc.returncode != 0 or not dst_ogg.is_file() or dst_ogg.stat().st_size == 0:
            raise RuntimeError(f"ffmpeg normalization failed for {raw_src}: {proc.stderr.strip()}")

    _run_norm(trim_silence)
    health = probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe)
    # Safeguard: if aggressive silence trim clipped a very brief UI tick, retry without silence trim
    if not health["ok"] and trim_silence:
        _run_norm(False)
        health = probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe)
    return health


def install_all_outputs(
    specs: list[SfxStemSpec],
    raw_dir: Path,
    norm_dir: Path,
    out_dir: Path,
    ffmpeg_exe: str,
) -> dict[str, Any]:
    """Install combat `.ogg` stems to `assets/audio/sfx/` and non-combat cues via `install_audio.py`."""
    combat_installed = 0
    noncombat_stage = out_dir / "noncombat_install_stage"
    if noncombat_stage.exists():
        shutil.rmtree(noncombat_stage)

    noncombat_count = 0
    for spec in specs:
        staged_ogg = norm_dir / f"{spec.stem}.ogg"
        raw_mp3 = raw_dir / f"{spec.stem}.mp3"
        if not staged_ogg.is_file():
            raise FileNotFoundError(f"Missing normalized staged OGG for {spec.stem}: {staged_ogg}")

        if not spec.stem.startswith("noncombat/"):
            dest_ogg = ASSETS_SFX_DIR / f"{spec.stem}.ogg"
            dest_ogg.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(staged_ogg, dest_ogg)
            combat_installed += 1
        else:
            # Stage raw MP3 in structured mirror (`sfx/<cue>/<cue>.mp3`, `ui/<cue>/<cue>.mp3`, `ambience/<pool>/<pool>.mp3`)
            # so `tools/audio/install_audio.py install` normalizes & installs them natively!
            # Wait: for UI cues where silenceremove may over-trim, pass already-verified staged OGG with --copy-only?
            # Even better: install_audio.py supports `--copy-only` on already-normalized `.ogg` OR transcoding raw `.mp3`.
            # Since `normalize_spec_to_ogg` ALREADY used `install_audio.py`'s exact `build_ffmpeg_command` (-16/-20 LUFS,
            # libvorbis -q:a 5, loop crossfade) AND verified every `.ogg` via ffprobe + volumedetect,
            # using `install_audio.py install --copy-only --overwrite` installs the exact verified `.ogg` files cleanly
            # into `assets/audio/{sfx,ui,ambience}/` with zero double-encoding!
            rel_bucket = {"story_sfx": "sfx", "story_ui": "ui", "story_ambience": "ambience"}[spec.category]
            stage_dst = noncombat_stage / rel_bucket / spec.cue_id / f"{spec.cue_id}.ogg"
            stage_dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(staged_ogg, stage_dst)
            noncombat_count += 1

    install_stdout = ""
    if noncombat_count > 0:
        cmd = [
            sys.executable,
            "-I",
            str(INSTALL_AUDIO_PY),
            "install",
            "--src",
            str(noncombat_stage),
            "--copy-only",
            "--overwrite",
            "--ffmpeg",
            ffmpeg_exe,
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if proc.returncode != 0:
            raise RuntimeError(f"install_audio.py failed:\n{proc.stdout}\n{proc.stderr}")
        install_stdout = proc.stdout.strip()

    return {
        "combat_installed": combat_installed,
        "noncombat_installed": noncombat_count,
        "install_audio_output": install_stdout,
    }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    ap = argparse.ArgumentParser(
        description="ElevenLabs Sound Effects v2 Phase 4B SFX generator, LUFS normalizer, and installer.",
    )
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument(
        "--pilot",
        action="store_true",
        help="Select the 12 Phase-3/4B pilot stems (7 atomic + 3 Tier-3 hero + 2 ward shatters).",
    )
    mode.add_argument(
        "--all",
        action="store_true",
        help="Select all 221 stems (58 atomic + 72 ward + 58 Tier-3 hero/tribulation + 33 story-004 non-combat).",
    )
    ap.add_argument(
        "--plan",
        action="store_true",
        help="Dry-run plan: verify coverage and print duration/credit breakdown (0 API calls).",
    )
    ap.add_argument(
        "--confirm-spend",
        action="store_true",
        help="Required to invoke live ElevenLabs Sound Effects v2 API calls.",
    )
    ap.add_argument(
        "--out",
        default=str(DEFAULT_STAGING_DIR.relative_to(REPO_ROOT).as_posix()),
        help="Staging directory for raw MP3 and normalized OGG outputs (default: build/vfx-sfx-staging/sfx).",
    )
    ap.add_argument(
        "--install",
        action="store_true",
        help="Install verified normalized OGG files into assets/audio/{sfx,ui,ambience}/.",
    )
    ap.add_argument(
        "--only",
        default="",
        help="Comma-separated subset of stem keys.",
    )
    ap.add_argument(
        "--workers",
        type=int,
        default=3,
        help="Concurrent worker threads for generation/normalization (default: 3).",
    )
    ap.add_argument(
        "--force",
        action="store_true",
        help="Regenerate raw MP3 files even if already cached on disk.",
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
    by_stem = {s.stem: s for s in all_specs}

    use_all = bool(args.all)
    if use_all:
        specs = list(all_specs)
    else:
        specs = [by_stem[sid] for sid in PILOT_STEM_IDS]

    if args.only.strip():
        wanted = [s.strip() for s in args.only.split(",") if s.strip()]
        unknown = [w for w in wanted if w not in by_stem]
        if unknown:
            print(f"Error: unknown stem(s) in --only: {unknown}", file=sys.stderr)
            return 1
        specs = [by_stem[w] for w in wanted]

    cov = verify_manifest_coverage(specs, check_full=(use_all and not args.only.strip()))
    if cov["unknown_combat"] or cov["missing_combat"] or cov["missing_noncombat"]:
        print(f"Error: manifest coverage mismatch: {json.dumps(cov, indent=2)}", file=sys.stderr)
        return 1

    out_dir = Path(args.out)
    if not out_dir.is_absolute():
        out_dir = (REPO_ROOT / out_dir).resolve()
    raw_dir = out_dir / "raw"
    norm_dir = out_dir / "normalized"

    install_mod = _load_install_audio_module()
    ffmpeg_exe = install_mod.resolve_ffmpeg(args.ffmpeg)
    ffprobe_exe = install_mod.resolve_ffprobe(ffmpeg_exe)

    # Category breakdown
    cat_order = [
        ("atomic_cast", "Atomic Cast"),
        ("atomic_elem", "Atomic Elem"),
        ("atomic_impact", "Atomic Impact"),
        ("atomic_resonance", "Atomic Resonance"),
        ("ward_raise", "Ward Raise"),
        ("ward_absorb", "Ward Absorb"),
        ("ward_shatter", "Ward Shatter"),
        ("hero_t3", "Tier-3 Hero + Tribulation"),
        ("story_sfx", "Story-004 Gameplay SFX"),
        ("story_ui", "Story-004 UI Cues"),
        ("story_ambience", "Story-004 Ambience"),
    ]
    total_sec = sum(s.duration_sec for s in specs)
    uncached_specs = [s for s in specs if args.force or not (raw_dir / f"{s.stem}.mp3").is_file()]
    uncached_sec = sum(s.duration_sec for s in uncached_specs)
    est_total_credits = total_sec * EST_CREDITS_PER_SEC
    est_uncached_credits = uncached_sec * EST_CREDITS_PER_SEC

    if args.plan or not args.confirm_spend:
        mode_label = "FULL 221-STEM PRODUCTION" if use_all else "12-STEM PILOT"
        print(f"=== ElevenLabs SFX Plan [{mode_label}] (Dry Run — 0 API Calls) ===")
        print(f"Model:            {ELEVENLABS_MODEL_ID} ({ELEVENLABS_OUTPUT_FORMAT})")
        print(f"Recipe coverage:  PASS ({cov['referenced_combat_total']} combat stems in sfx_recipes.json)")
        print(f"Selected clips:   {len(specs)} total ({len(specs) - len(uncached_specs)} cached, {len(uncached_specs)} to generate)")
        print(f"Total duration:   {total_sec:.2f}s (uncached: {uncached_sec:.2f}s)")
        print(f"Est. credits:     ~{est_total_credits:.0f} total / ~{est_uncached_credits:.0f} uncached (at {EST_CREDITS_PER_SEC:.0f} cr/s)")
        print(f"Credit guard:     plan target <= {PLAN_RECOMMENDED_CREDIT_CAP:,}, hard cap <= {HARD_CREDIT_CAP:,}")
        print(f"ffmpeg:           {ffmpeg_exe if ffmpeg_exe else 'NOT FOUND'}")
        print(f"ffprobe:          {ffprobe_exe if ffprobe_exe else 'NOT FOUND'}")
        print(f"Staging dir:      {out_dir}")
        print()
        print(f"  {'Category':<27}  {'Count':>5}  {'Duration':>9}  {'Est. Credits':>12}")
        print(f"  {'-' * 27}  {'-' * 5}  {'-' * 9}  {'-' * 12}")
        for cat_key, label in cat_order:
            group = [s for s in specs if s.category == cat_key]
            if not group:
                continue
            g_sec = sum(s.duration_sec for s in group)
            g_cr = g_sec * EST_CREDITS_PER_SEC
            print(f"  {label:<27}  {len(group):5d}  {g_sec:8.2f}s  {g_cr:12.0f}")
        print(f"  {'-' * 27}  {'-' * 5}  {'-' * 9}  {'-' * 12}")
        print(f"  {'TOTAL':<27}  {len(specs):5d}  {total_sec:8.2f}s  {est_total_credits:12.0f}")
        if est_total_credits > PLAN_RECOMMENDED_CREDIT_CAP:
            print(f"\nWARNING: Estimated total credits ({est_total_credits:.0f}) exceed {PLAN_RECOMMENDED_CREDIT_CAP}!")
            return 2
        if not args.plan:
            print("\nNo API calls made. Pass `--confirm-spend` to run live generation.")
        return 0

    if not ffmpeg_exe:
        print(install_mod.missing_ffmpeg_message(), file=sys.stderr)
        return 1

    if est_uncached_credits > HARD_CREDIT_CAP:
        print(
            f"Error: estimated uncached spend ({est_uncached_credits:.0f} credits) exceeds HARD_CREDIT_CAP ({HARD_CREDIT_CAP}).",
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
    if est_uncached_credits > sub_before["remaining"]:
        print(
            f"Error: estimated uncached spend ({est_uncached_credits:.0f}) exceeds remaining credits ({sub_before['remaining']}).",
            file=sys.stderr,
        )
        return 1

    raw_dir.mkdir(parents=True, exist_ok=True)
    norm_dir.mkdir(parents=True, exist_ok=True)

    lock = threading.Lock()
    progress = {"done": 0, "generated": 0, "cached": 0, "retried": 0, "failed": 0}

    def _process_one(spec: SfxStemSpec) -> dict[str, Any]:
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
                    raise RuntimeError(f"ElevenLabs returned tiny payload ({len(audio_bytes)} bytes) for {spec.stem}")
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
            status_tag = "GEN" if did_generate else "CACHE"
            if retried:
                status_tag += "+RETRY"
            if not health["ok"]:
                status_tag = f"FAIL({health.get('reason')})"
            print(
                f"[{progress['done']:03d}/{len(specs):03d}] {status_tag:<10} {spec.stem:<48} "
                f"dur={health.get('duration_sec', 0):.2f}s mean={health.get('mean_volume_db', -99):.1f}dB",
                flush=True,
            )

        return {
            "stem": spec.stem,
            "category": spec.category,
            "kind": spec.kind,
            "cue_id": spec.cue_id,
            "requested_sec": spec.duration_sec,
            "loop": spec.loop,
            "prompt": spec.prompt,
            "generated_this_run": did_generate,
            "retried": retried,
            "raw_mp3": str(raw_mp3.relative_to(REPO_ROOT).as_posix()),
            "staged_ogg": str(staged_ogg.relative_to(REPO_ROOT).as_posix()),
            "lufs_target": float(install_mod.DEFAULT_LUFS[spec.kind]),
            "health": health,
        }

    workers = max(1, min(int(args.workers), 3))
    results_by_stem: dict[str, dict[str, Any]] = {}
    errors: list[tuple[str, str]] = []

    with ThreadPoolExecutor(max_workers=workers) as pool:
        futs = {pool.submit(_process_one, spec): spec for spec in specs}
        for fut in as_completed(futs):
            spec = futs[fut]
            try:
                results_by_stem[spec.stem] = fut.result()
            except Exception as exc:
                errors.append((spec.stem, str(exc)))
                with lock:
                    progress["done"] += 1
                    progress["failed"] += 1
                    print(f"[{progress['done']:03d}/{len(specs):03d}] ERROR      {spec.stem}: {exc}", flush=True)

    sub_after = query_subscription(api_key)
    credits_delta = sub_after["character_count"] - sub_before["character_count"]
    gen_sec = sum(
        s.duration_sec
        for s in specs
        if results_by_stem.get(s.stem, {}).get("generated_this_run")
    )
    actual_cr_per_sec = (credits_delta / gen_sec) if gen_sec > 0 else 0.0
    print(
        f"\n[Subscription AFTER]  tier={sub_after['tier']} used={sub_after['character_count']:,} / "
        f"{sub_after['character_limit']:,} (remaining={sub_after['remaining']:,}) | "
        f"delta={credits_delta:,} credits ({actual_cr_per_sec:.1f} cr/s over {gen_sec:.2f}s generated)",
        flush=True,
    )

    ordered_entries = [results_by_stem[s.stem] for s in specs if s.stem in results_by_stem]
    unhealthy = [e["stem"] for e in ordered_entries if not e["health"].get("ok")]

    install_report: dict[str, Any] | None = None
    if args.install and not errors and not unhealthy:
        install_report = install_all_outputs(specs, raw_dir, norm_dir, out_dir, ffmpeg_exe)
        print(
            f"[Install] combat_installed={install_report['combat_installed']} "
            f"noncombat_installed={install_report['noncombat_installed']}",
            flush=True,
        )
        if install_report.get("install_audio_output"):
            print(install_report["install_audio_output"], flush=True)

    manifest = {
        "generated_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "mode": "all" if use_all else "pilot",
        "model_id": ELEVENLABS_MODEL_ID,
        "output_format": ELEVENLABS_OUTPUT_FORMAT,
        "subscription_before": sub_before,
        "subscription_after": sub_after,
        "credits_spent_this_run": credits_delta,
        "generated_sec_this_run": round(gen_sec, 2),
        "actual_credits_per_sec": round(actual_cr_per_sec, 2),
        "summary": progress,
        "errors": [{"stem": st, "error": err} for st, err in errors],
        "unhealthy": unhealthy,
        "install_report": install_report,
        "stems": ordered_entries,
    }
    manifest_name = "sfx_full_manifest.json" if use_all else "sfx_pilot_manifest.json"
    manifest_path = out_dir / manifest_name
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Manifest written: {manifest_path}", flush=True)

    if errors or unhealthy:
        print(f"FAILED: {len(errors)} error(s), {len(unhealthy)} unhealthy clip(s).", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
