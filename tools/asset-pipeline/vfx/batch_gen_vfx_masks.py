#!/usr/bin/env python3
"""Phase 4A — Full C2 HD Combat VFX Mask Batch Generator (`gemini-nano-banana-2.1` via Gemini Batch API).

Builds the deterministic C2 Full Per-Art HD Manifest from `assets/data/combat_library.json`
and `assets/data/vfx_recipes.json`:
  - 634 Art Strike/Sigil Masks:
      * Tier 0 (164) + Tier 1 (287) = 451 -> 256x256 WebP q=88 (`assets/vfx/masks/arts/<id>.webp`)
      * Tier 2 (126) + Tier 3 (57)  = 183 -> 512x512 WebP q=88 (`assets/vfx/masks/arts/<id>.webp`)
  - 57 Tier-3 Panoramic Domain Masks -> 1376x512 WebP q=88 (`assets/vfx/masks/domains/<id>.webp`)
      * Reuses approved Phase 3A `16_domain_tribulation_storm.webp` for `tribulation_strike.webp`
  - 44 Hollow Ward Mandala Masks     -> 512x512 WebP q=88 (`assets/vfx/masks/wards/<slug>.webp`)
  Total Batch API items: 735 (+ 1 reused tribulation domain = 736 installed masks).

Budget & Safety Guardrails:
  - Strictly uses `gemini-nano-banana-2.1` via Gemini Batch API (50% off: $0.0168/image).
  - Never falls back to 2x Live API.
  - Hard spend cap: $16.00 (repaint pass hard-capped at <= 10% of batch = 73 items).
  - Caches every raw image on disk at `build/vfx-sfx-staging/c2-batch/raw/<category>/<slug>.png`
    and persists active batch job IDs in `batch_state.json` so resumes NEVER double-bill.
  - Never prints or logs `GEMINI_API_KEY`.

Subcommands:
  plan      Build manifest & print exact counts / cost estimates (0 API calls).
  probe     Submit a 2-item Batch API smoke test on `gemini-nano-banana-2.1` and verify image bytes.
  run       Submit chunked Gemini Batch API jobs for uncached items (`--confirm-spend` required).
  qc        Post-process raw PNGs -> HD WebPs, validate metrics, write `qc_report.json` + contact sheets.
  repaint   Retry ONLY QC failures via Batch API (`--confirm-spend`, hard cap <= 10% of batch).
  install   Install QC-approved WebPs into `assets/vfx/masks/{arts,domains,wards}/` and update
            `assets/data/vfx_recipes.json` with full integrity validation.
"""

from __future__ import annotations

import argparse
import base64
import datetime as dt
import hashlib
import io
import json
import math
import os
import re
import shutil
import sys
import time
import unicodedata
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[3]
DATA_DIR = REPO_ROOT / "assets" / "data"
DEFAULT_STAGE_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "c2-batch"
TRIBULATION_SOURCE_WEBP = (
    REPO_ROOT / "build" / "vfx-sfx-staging" / "ab-test" / "gemini" / "post" / "16_domain_tribulation_storm.webp"
)
MASKS_INSTALL_ROOT = REPO_ROOT / "assets" / "vfx" / "masks"

MODEL_ID = "gemini-nano-banana-2.1"
BATCH_COST_PER_IMAGE_USD = 0.0168
HARD_CAP_USD = 16.00
REPAINT_MAX_FRACTION = 0.10

# HD Post-processing constants (aligned with Phase 3A gen_vfx_masks.py)
WEBP_QUALITY = 88
BLACK_FLOOR_CRUSH = 14.0
EDGE_FEATHER_FRAC = 0.04
UNSHARP_RADIUS = 1.0
UNSHARP_PERCENT = 75
UNSHARP_THRESHOLD = 2

ART_LOW_TIER_SIZE: tuple[int, int] = (256, 256)
ART_HIGH_TIER_SIZE: tuple[int, int] = (512, 512)
WARD_TARGET_SIZE: tuple[int, int] = (512, 512)
DOMAIN_TARGET_SIZE: tuple[int, int] = (1376, 512)

TERMINAL_BATCH_STATES = {
    "JOB_STATE_SUCCEEDED",
    "JOB_STATE_FAILED",
    "JOB_STATE_CANCELLED",
    "JOB_STATE_EXPIRED",
    "JOB_STATE_PARTIALLY_SUCCEEDED",
}

# ---------------------------------------------------------------------------
# Semantic visual motif dictionaries (zero text/numbers — pure visual imagery)
# ---------------------------------------------------------------------------

ARCHETYPE_VISUALS: dict[str, str] = {
    "single_slash": "a razor-sharp sweeping diagonal xianxia blade-qi ink slash arc with incandescent inner cutting edge, calligraphic dry-brush tail, and flying white ink droplets",
    "cross_x_cleave": "twin intersecting diagonal xianxia cross-cleave sword-qi arcs slicing in a bold dramatic X pattern with explosive intersection sparks and trailing dry-brush ink streaks",
    "crescent_wave": "a wide surging crescent-moon qi wave blade sweeping gracefully forward with layered scalloped calligraphic ink ripples and luminous trailing mist",
    "triple_flurry": "three overlapping rapid staggered sword-qi slash arcs dancing in swift rhythmic succession with sharp kinetic ink-streak needles",
    "spear_pierce": "a concentrated needle-sharp piercing spear-qi lance thrust shooting straight across with spiraling vortex wind-rings and shattering point sparks",
    "sword_rain_barrage": "a cascading diagonal flurry of slender Chinese jian spirit-swords plunging downward with luminous white motion-streak brushwork tails",
    "giant_descending_blade": "a monumental colossal ethereal sky-cleaving greatsword silhouette descending vertically with towering incandescent calligraphy aura and shockwave ripples",
    "palm_imprint_slam": "a monumental glowing open Daoist martial palm strike handprint radiating concentric impact shockwave rings and dynamic ink-force ripples",
    "chain_bind_pull": "coiling luminous spirit-chains and taut snaring ink-ribbon tethers whipping inward with jagged energy links and binding tension arcs",
    "lightning_pillar": "a jagged descending heavenly thunderbolt pillar striking vertically down the center with fierce branching crackling electrical arcs and shock sparks",
    "chain_lightning_fork": "branching forked heavenly lightning arcs zig-zagging violently across space with jagged electric filaments and incandescent spark nodes",
    "phoenix_sweep": "a majestic soaring fire-phoenix wing-sweep painted in flaring luminous sumi-ink flame plumes, trailing ember-feather ribbons, and radiant fire arcs",
    "tidal_surge": "a surging crashing xianxia ink-wave crest curling forward in layered calligraphic water-scrolls, foaming white spray arcs, and swirling currents",
    "ice_lance_shatter": "explosive crystalline frost-lotus burst and razor-sharp faceted ice-lance shards radiating outward with delicate frosted ink-mist wisps",
    "vine_snare_bloom": "twining thorny spirit-vines, pointed calligraphy leaves, and blooming spiritual blossoms uncurling in an energetic spiralling ink burst",
    "meteor_stone_drop": "a heavy plummeting celestial meteorite boulder trail wreathed in fractured tectonic stone shards, descending impact streaks, and dust shock-rings",
    "gale_vortex": "a howling spiraling wind-gale cyclone vortex woven from razor-thin curved hurricane ink ribbons, slicing air-blades, and whirling mist trails",
    "eclipse_shadow_tear": "a dramatic crescent-eclipsed rift tearing open through dark space with curling chaotic shadow-ink tendrils and jagged luminous boundary flames",
    "starlight_constellation_drop": "radiant falling celestial star-spears and interconnected geometric constellation points descending with glowing astral dust trails",
    "bagua_array_lock": "an ornate symmetrical Daoist geometric formation array of interlocking abstract octagonal lines, concentric compass rings, and radiant constellation nodes — strictly pure abstract geometric lines, ZERO readable characters",
    "calligraphy_talisman_stamp": "an ornate mystical Daoist sigil burst of purely abstract swirling ribbon-knotwork, symmetrical geometric brush-flourishes, and radiating energy sparks — strictly abstract geometric strokes only, ZERO text, ZERO Chinese characters, ZERO letters",
    "guqin_acoustic_ripples": "concentric vibrating guqin soundwave rings intersected by graceful taut resonant string-wave arcs and airy bamboo-ink vibration ripples",
    "bell_shockwave_toll": "an ethereal ancient Chinese temple-bell silhouette radiating massive concentric acoustic shockwave rings and shimmering sonic ripple arcs",
    "soul_lantern_drain": "a haunting luminous spirit-lantern wisp radiating spiraling ghostly ink-ribbons, ethereal smoke curls, and drifting soul-spark trails",
    "blood_lotus_burst": "a fiercely blooming sharp-petaled mystical lotus explosion with layered pointed calligraphy petals and radiant luminous energy veins bursting outward",
    "spirit_beast_swoop": "a fierce mythical spirit-beast qi silhouette swooping forward in dramatic flowing white sumi-ink brushwork with trailing claw/wing energy ribbons",
    "insect_swarm_cloud": "a swirling cloud-vortex of tiny luminous mystical spirit-moths and winged ink-sparks spiraling rapidly inward with fluttering motion trails",
    "mirror_reflect_prism": "faceted crystalline mirror-prism planes refracting razor-sharp geometric light beams and symmetrical diamond-shard reflections outward",
}

ELEMENT_VISUALS: dict[str, str] = {
    "fire": "blazing incandescent flame tongues, curling ember plumes, and surging solar-flare brushwork",
    "water": "flowing ink-wash wave crests, cascading mist curls, and fluid swirling water ribbons",
    "wood": "living spiraling vine-tendrils, sharp bamboo-leaf brushwork, and blooming spiritual petal wisps",
    "metal": "razor-honed metallic blade-gleam streaks, crystalline sharp geometric edges, and crisp sparks",
    "earth": "monumental fractured crag-stone shards, heavy tectonic shockwave rings, and rising seismic dust plumes",
    "wind": "swift curling gale-ribbons, razor-thin air-current arcs, and weightless drifting ink-mist swirls",
    "thunder": "jagged high-voltage branching lightning forks, crackling electric plasma arcs, and blazing storm sparks",
    "ice": "sharp faceted glacier-crystal needles, hexagonal frost-bloom filigree, and shimmering snow-mist gusts",
    "chaos": "warping abyssal vortex swirls, jagged rift-tears, and turbulent untamed primordial ink-tendrils",
    "soul": "ethereal gossamer spirit-wisps, drifting lantern-fire trails, and resonant spectral ripples",
    "phys": "raw kinetic martial-qi shockwaves, explosive dry-brush impact arcs, and forceful calligraphic air-bursts",
}

TIER_INTENSITY_NOTES: dict[int, str] = {
    0: "Clean, focused, agile foundation martial-art strike with crisp readable silhouette and minimal clutter",
    1: "Refined, dynamic sect martial-art flourish with layered calligraphic energy trails and sharp focal contrast",
    2: "Elaborate, high-intensity masterwork art burst with rich secondary ink splatters, sweeping energy ribbons, and dramatic luminous core",
    3: "Monumental, awe-inspiring apex xianxia ultimate manifestation with overwhelming grandeur, intricate layered energy geometry, and blinding incandescent focal core",
}

DOMAIN_ARCHETYPE_FLAVOR: dict[str, str] = {
    "single_slash": "a colossal horizon-cleaving sword-qi fissure splitting a tumultuous xianxia ink-cloud sky in half",
    "cross_x_cleave": "giant crossing heavens-rending X-shaped sword-qi rifts blazing across swirling ink storm clouds",
    "crescent_wave": "sweeping monumental crescent-moon qi waves surging across a vast cloud-sea horizon",
    "triple_flurry": "multiple cascading horizon-wide blade-wind arcs slicing dynamically across dark stormy clouds",
    "spear_pierce": "a piercing beam of converging celestial spear-qi lances puncturing layered cloud vortices across the sky",
    "sword_rain_barrage": "a vast swirling sky-sea of hundreds of luminous flying Chinese spirit-swords streaming in sweeping curved formations",
    "giant_descending_blade": "a titanic ethereal heavenly greatsword descending from parted ink-storm clouds with radiating shock-halos",
    "palm_imprint_slam": "monumental heavens-suppressing concentric palm shockwave rings rippling out across dramatic layered mountain-cloud silhouettes",
    "chain_bind_pull": "vast interlocking celestial spirit-chains stretching dramatically across an abyssal cloud expanse",
    "lightning_pillar": "a churning heavenly thundercloud vortex overhead unleashing descending jagged lightning pillars across the horizon",
    "chain_lightning_fork": "a vast raging storm-canopy laced with dramatic horizontal and branching webs of blazing lightning arcs",
    "phoenix_sweep": "colossal sweeping incandescent phoenix wings and blazing ash-feather ink streams unfurling across the entire sky",
    "tidal_surge": "towering panoramic xianxia ocean-wave walls and swirling mist-dragons cresting across the horizon",
    "ice_lance_shatter": "a shattered panoramic crystal ice-mirror sky canopy fractured into gleaming geometric shards and drifting frost-mist gusts",
    "vine_snare_bloom": "a sweeping panoramic canopy of ancient twisting spirit-boughs, thorny vines, and blooming ethereal lotus-blossoms",
    "meteor_stone_drop": "a dramatic sky-fall of blazing celestial meteor fragments and fractured mountain-crag silhouettes tearing through swirling ink dust",
    "gale_vortex": "a sweeping panoramic hurricane-eye vortex of curling wind-ribbons and tearing cloud-streams across the expanse",
    "eclipse_shadow_tear": "a dramatic eclipsed dark sun disk ringed by a blazing luminous corona and sweeping swirling shadow-ink clouds",
    "starlight_constellation_drop": "a panoramic astral night-sky vault with blazing constellation webs, shooting star-lances, and luminous nebula ink clouds",
    "bagua_array_lock": "a grand panoramic celestial Daoist geometric formation horizon with layered abstract compass arcs and swirling cloud rings — ZERO text or characters",
    "calligraphy_talisman_stamp": "a panoramic swirling cloudscape woven with grand abstract luminous ribbon-filigree and sparkling energy currents — ZERO text or characters",
    "guqin_acoustic_ripples": "sweeping panoramic vibrating acoustic wave-lines and resonant ink-mist ripples flowing like invisible music across a misty sky",
    "bell_shockwave_toll": "colossal concentric temple-bell shockwaves expanding outward across layered swirling ink-clouds",
    "soul_lantern_drain": "a haunting panoramic river of drifting ethereal spirit-lanterns and swirling spectral mist-ribbons across dark skies",
    "blood_lotus_burst": "a grand panoramic blooming expanse of radiant sharp-petaled lotus-fire waves unfurling across swirling ink clouds",
    "spirit_beast_swoop": "a sweeping panoramic silhouette of a colossal mythical spirit-beast soaring through parted luminous ink-storm clouds",
    "insect_swarm_cloud": "a vast sweeping panoramic ribbon-stream of shimmering spirit-moths and luminescent mist swirling across the sky",
    "mirror_reflect_prism": "a panoramic hall of fractured floating crystal mirror-planes refracting dazzling geometric light shafts across dark space",
}

WARD_FAMILY_VISUALS: dict[str, str] = {
    "bell": "an ornate hollow circular resonant temple-bell crown ward ring with symmetrical acoustic chime-wave arcs, geometric bronze-filigree lattice notches, and shimmering outer soundwave halo",
    "shell": "an ornate hollow octagonal armored carapace ward ring forged from interlocking faceted geometric shield-plates, hexagonal lattice plates, and a razor-crisp outer protective energy rim",
    "veil": "an ornate hollow circular flowing silk-cloud ward ring woven from graceful curling Chinese cloud-scroll filigree, delicate luminous veil-ribbons, and subtle Daoist geometric ring ticks",
}

# Keywords to distill concrete visual imagery from an art's `rule` prose without leaking numbers/mechanics
VISUAL_MOTIF_PATTERNS: tuple[tuple[str, str], ...] = (
    (r"\b(phoenix|vermilion bird|ash[- ]?feather)\b", "soaring phoenix fire-feathers and blazing wing plumes"),
    (r"\b(dragon|wyrm|serpent|cobra|viper|snake)\b", "coiling mythical dragon-serpent energy silhouette"),
    (r"\b(tiger|wolf|bear|leopard|ape|beast|claw|fang|talon)\b", "fierce spirit-beast claw slash and prowling qi aura"),
    (r"\b(crane|hawk|eagle|crow|raven|bird|wing|feather|plume)\b", "sweeping spirit-bird wings and scattered luminous feathers"),
    (r"\b(tortoise|turtle|carapace|shell)\b", "interlocking hexagonal spirit-tortoise carapace plates"),
    (r"\b(lotus|blossom|petal|flower|orchid|plum|peony)\b", "sharp-petaled blooming xianxia lotus flower bursts"),
    (r"\b(red bean|bean|seed|sprout|branch|willow|pine|bamboo|banyan|vine|thorn|root|leaf|leaves)\b", "uncurling spiritual branches, pointed calligraphy leaves, and thorny vine tendrils"),
    (r"\b(mirror|glass|prism|crystal|refract|reflection)\b", "shattering crystalline mirror facets and refracted light rays"),
    (r"\b(bell|gong|chime|toll|peal|drum)\b", "resonant temple-bell concentric acoustic shockwave rings"),
    (r"\b(guqin|zither|lute|pipa|flute|string|chord|song|dirge|verse)\b", "vibrating plucked string-waves and flowing musical ripple arcs"),
    (r"\b(lantern|candle|wick|lamp|flame|ember|cinder|hearth|furnace)\b", "glowing spirit-lantern flame wisps and swirling ember trails"),
    (r"\b(chain|shackle|tether|hook|whip|rope|thread|silk|ribbon|sleeve|veil|shroud)\b", "whipping spirit-chains and billowing gossamer ink ribbons"),
    (r"\b(anchor|mountain|boulder|peak|cliff|crag|stone|rock|anvil|quake|tremor|fissure)\b", "heavy plummeting crag-stone shards and shattering earth-quake ripples"),
    (r"\b(tide|wave|river|sea|ocean|flood|waterfall|rain|mist|fog|dew|cloud|vapor)\b", "cresting calligraphy water-waves and curling spirit-mist swirls"),
    (r"\b(ice|frost|glacier|snow|hail|icicle|hoarfrost)\b", "razor-sharp faceted icicle lances and hexagonal frost crystals"),
    (r"\b(thunder|lightning|bolt|storm|tempest|spark)\b", "crackling jagged heavenly thunderbolts and branching storm arcs"),
    (r"\b(sun|solar|eclipse|moon|lunar|star|constellation|comet|astral|sky|heaven)\b", "radiant celestial eclipse halo, falling starlight spears, and astral arcs"),
    (r"\b(sword|sabre|saber|blade|jian|dagger|knife|edge|cleave|slash)\b", "gleaming Chinese jian spirit-blade arcs and sharp cutting qi-streaks"),
    (r"\b(spear|lance|halberd|arrow|needle|pin|dart|awl|spike)\b", "piercing spirit-spear thrust needles and directional shock cones"),
    (r"\b(palm|fist|punch|finger|hand|kick|stomp|elbow)\b", "forceful martial palm-qi imprint and radiating impact rings"),
    (r"\b(shadow|void|abyss|rift|hollow|night|dark|umbral|ghost|wraith|spirit|soul)\b", "curling abyssal shadow-ink tendrils and ethereal spectral wisps"),
    (r"\b(moth|locust|wasp|cicada|spider|web|insect|swarm|silkworm)\b", "swirling cloud of luminous spirit-moths and silken energy filaments"),
    (r"\b(blood|crimson|scarlet|vein)\b", "fierce jagged crimson-style splash-ink bursts and thorn-vein ripples"),
    (r"\b(bagua|trigram|compass|armillary|array|formation|gate|cage|chess)\b", "symmetrical abstract Daoist octagonal geometric array rings — NO readable characters"),
)


def utc_now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat()


def slugify_id(raw_id: str) -> str:
    """Deterministically convert an art/ward ID into a clean ASCII lowercase filename stem."""
    s = raw_id.strip()
    if re.fullmatch(r"[a-z0-9][a-z0-9_-]*", s):
        return s
    s = s.replace("đ", "d").replace("Đ", "d")
    s = unicodedata.normalize("NFKD", s).encode("ascii", "ignore").decode("ascii")
    s = re.sub(r"[^a-zA-Z0-9]+", "-", s).strip("-").lower()
    if not s:
        s = "mask-" + hashlib.sha256(raw_id.encode("utf-8")).hexdigest()[:10]
    return s


def resolve_gemini_api_key() -> str:
    """Resolve GEMINI_API_KEY from os.environ or Windows HKCU/HKLM registry. Never prints the key."""
    for env_name in ("GEMINI_API_KEY", "GOOGLE_API_KEY"):
        val = os.environ.get(env_name, "").strip()
        if val:
            return val
    if sys.platform == "win32":
        try:
            import winreg

            hives = (
                (winreg.HKEY_CURRENT_USER, r"Environment"),
                (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
            )
            for hive, subkey in hives:
                try:
                    with winreg.OpenKey(hive, subkey) as kh:
                        for reg_name in ("GEMINI_API_KEY", "GOOGLE_API_KEY"):
                            try:
                                reg_val, _ = winreg.QueryValueEx(kh, reg_name)
                                if isinstance(reg_val, str) and reg_val.strip():
                                    return reg_val.strip()
                            except OSError:
                                continue
                except OSError:
                    continue
        except ImportError:
            pass
    raise RuntimeError("GEMINI_API_KEY not found in environment or Windows registry.")


def _import_genai() -> tuple[Any, Any]:
    from google import genai  # type: ignore[import-not-found]
    from google.genai import types  # type: ignore[import-not-found]

    return genai, types


def make_genai_client() -> tuple[Any, Any]:
    api_key = resolve_gemini_api_key()
    genai, types = _import_genai()
    return genai.Client(api_key=api_key), types


def _split_en_hv_name(raw_name: str) -> tuple[str, str]:
    """Split 'A Branch in Spring (Xuân Phát Chi)' -> ('A Branch in Spring', 'Xuân Phát Chi')."""
    m = re.match(r"^(.*?)\s*\(([^()]+)\)\s*$", raw_name.strip())
    if m:
        return m.group(1).strip(), m.group(2).strip()
    return raw_name.strip(), ""


def _extract_visual_motifs(text: str, max_motifs: int = 3) -> list[str]:
    low = text.lower()
    found: list[str] = []
    for pat, desc in VISUAL_MOTIF_PATTERNS:
        if re.search(pat, low):
            if desc not in found:
                found.append(desc)
            if len(found) >= max_motifs:
                break
    return found


def _clean_group_theme(group: str) -> str:
    if not group:
        return ""
    return group.replace("-", " ").replace("_", " ").strip().title()


def build_art_prompt(
    *,
    art_id: str,
    name: str,
    element: str,
    archetype: str,
    tier: int,
    group: str,
    tags: list[str],
    rule: str,
) -> str:
    """Build a rich, strictly visual monochrome shader mask prompt for one combat art."""
    en_name, _hv_name = _split_en_hv_name(name or art_id)
    group_theme = _clean_group_theme(group)
    arch_vis = ARCHETYPE_VISUALS.get(archetype, ARCHETYPE_VISUALS["single_slash"])
    elem_vis = ELEMENT_VISUALS.get(element, ELEMENT_VISUALS["phys"])
    tier_note = TIER_INTENSITY_NOTES.get(tier, TIER_INTENSITY_NOTES[1])

    # Extract concrete imagery from title, group, tags, and rule prose (stripped of numbers/mechanics)
    motif_source = f"{en_name} {group_theme} {' '.join(tags)} {rule}"
    motifs = _extract_visual_motifs(motif_source, max_motifs=3)
    motif_clause = (
        f"Signature visual accents drawn from the technique's imagery ({en_name}"
        + (f" of the {group_theme} school" if group_theme else "")
        + f"): {'; '.join(motifs)}. "
        if motifs
        else f"Thematic martial inspiration: {en_name}"
        + (f" ({group_theme} lineage)" if group_theme else "")
        + " rendered purely as abstract symbolic energy shapes (never as written words). "
    )

    return (
        "Monochrome white-on-black VFX shader luminance mask for a Chinese xianxia martial-arts RPG. "
        "Pure solid #000000 jet-black background edge-to-edge with a generous clean empty pure-black outer margin "
        "(at least 14% solid pure #000000 black around all four edges so nothing touches or clips any edge). "
        f"Centered dynamic composition: {arch_vis}. "
        f"Elemental texture: {elem_vis}. "
        f"{motif_clause}"
        f"Spectacle scale: {tier_note}. "
        "Crisp high-contrast luminous pure white and glowing silver Chinese sumi-ink brushwork, "
        "with an incandescent white inner focal core and delicate tapered ink wisps fading cleanly into pure #000000 black. "
        "STRICTLY pure monochrome grayscale luminance only (white, silver, gray on #000000 black) — "
        "ZERO color, ZERO hue, ZERO sepia, ZERO square border frame, ZERO vignette box, ZERO gray background haze, "
        "ZERO text, ZERO letters, ZERO words, ZERO Chinese characters, ZERO hanzi, ZERO numbers, ZERO watermark."
    )


def build_domain_prompt(
    *,
    art_id: str,
    name: str,
    element: str,
    archetype: str,
    group: str,
    tags: list[str],
    rule: str,
) -> str:
    """Build a rich panoramic 16:9->2.69:1 Tier-3 Domain backdrop mask prompt."""
    en_name, _hv_name = _split_en_hv_name(name or art_id)
    group_theme = _clean_group_theme(group)
    dom_flavor = DOMAIN_ARCHETYPE_FLAVOR.get(archetype, DOMAIN_ARCHETYPE_FLAVOR["eclipse_shadow_tear"])
    elem_vis = ELEMENT_VISUALS.get(element, ELEMENT_VISUALS["phys"])
    motifs = _extract_visual_motifs(f"{en_name} {group_theme} {' '.join(tags)} {rule}", max_motifs=3)
    motif_clause = (
        f"Distinctive panoramic motifs inspired by {en_name}"
        + (f" ({group_theme})" if group_theme else "")
        + f": {'; '.join(motifs)}. "
        if motifs
        else f"Distinctive panoramic xianxia realm atmosphere inspired purely visually by {en_name}"
        + (f" ({group_theme})" if group_theme else "")
        + ". "
    )

    return (
        "Wide panoramic ultra-horizontal monochrome white-on-black VFX shader luminance mask for a Chinese xianxia RPG Tier-3 ultimate domain backdrop. "
        "Pure solid #000000 jet-black background edge-to-edge with clean pure-black border margins "
        "(at least 12% empty solid #000000 black rim along top, bottom, left, and right edges fading cleanly to pure black so nothing hard-clips; "
        "keep the primary dramatic visual spectacle concentrated across the central horizontal panoramic band). "
        f"Panoramic scene: {dom_flavor}. "
        f"Elemental atmosphere: {elem_vis}. "
        f"{motif_clause}"
        "Crisp high-contrast luminous pure white and silver Chinese sumi-ink brushwork, sweeping atmospheric energy clouds, and fine ink splatter wisps "
        "with deep pure #000000 black negative space. "
        "STRICTLY pure monochrome grayscale luminance only (white, silver, gray on #000000 black) — "
        "ZERO color, ZERO hue, ZERO frame, ZERO border box, ZERO text, ZERO letters, "
        "ZERO Chinese characters, ZERO hanzi, ZERO numbers, ZERO watermark."
    )


def build_ward_prompt(
    *,
    ward_id: str,
    name: str,
    element: str,
    shatter_archetype: str,
    family: str,
) -> str:
    """Build a strict hollow-center circular/octagonal Ward Mandala mask prompt."""
    en_name, _hv_name = _split_en_hv_name(name or ward_id)
    fam_vis = WARD_FAMILY_VISUALS.get(family, WARD_FAMILY_VISUALS["veil"])
    elem_vis = ELEMENT_VISUALS.get(element, ELEMENT_VISUALS["phys"])
    motifs = _extract_visual_motifs(f"{en_name} {ward_id} {shatter_archetype}", max_motifs=2)
    motif_clause = f"Ring ornamentation accents ({en_name}): {'; '.join(motifs)}. " if motifs else f"Ring ornamentation inspired purely visually by {en_name}. "

    return (
        "Monochrome white-on-black VFX shader luminance mask for a Chinese xianxia RPG protective ward ring. "
        "Pure solid #000000 jet-black background edge-to-edge with a generous clean empty pure-black outer margin "
        "(at least 14% solid pure #000000 black around all four edges so nothing touches or clips the edges). "
        "CRITICAL COMPOSITION: a centered perfectly symmetrical THIN HOLLOW circular/octagonal wreath ring confined strictly "
        "between 58% and 84% radius from center. "
        "MANDATORY HOLLOW CENTER: the entire central interior disk (inner 56% diameter) MUST be 100% completely empty solid #000000 jet black "
        "with ZERO lines, ZERO glow, ZERO mist, ZERO core orb, and ZERO symbols inside the hollow black hole so a character portrait shows through unobstructed. "
        f"Ring form: {fam_vis}. "
        f"Elemental detail along the outer ring band only: {elem_vis}. "
        f"{motif_clause}"
        "Crisp high-contrast luminous white and glowing silver Chinese ink brushwork and fine symmetrical geometric filigree fading cleanly into pure #000000 black. "
        "STRICTLY pure monochrome grayscale luminance only (white, silver, gray on #000000 black) — "
        "ZERO color, ZERO tint, ZERO square border frame, ZERO outer box, ZERO text, ZERO letters, "
        "ZERO Chinese characters, ZERO hanzi, ZERO numbers, ZERO watermark."
    )


def build_repaint_prompt(base_prompt: str, flags: list[str], kind: str) -> str:
    """Tighten a prompt specifically to fix the observed QC failure flags."""
    additions: list[str] = []
    flag_str = " ".join(flags)
    if "WARD_CENTER_FILLED" in flag_str or kind == "ward":
        additions.append(
            "CORRECTION: Keep the entire central 60% circular interior 100% pure solid pitch-black #000000 void with absolutely NO haze, NO strokes, NO glow inside the ring — draw ONLY a thin crisp ornamental outer ring!"
        )
    if "EDGE_CLIP" in flag_str or "OUTER_BORDER_NONZERO" in flag_str:
        additions.append(
            "CORRECTION: Zoom out slightly and leave a wide 18% solid pure #000000 black margin on ALL FOUR sides so zero bright strokes approach the canvas edges!"
        )
    if "TOO_SPARSE" in flag_str or "LOW_CONTRAST" in flag_str:
        additions.append(
            "CORRECTION: Make the luminous pure-white (#FFFFFF) brushwork noticeably bolder, brighter, and higher contrast against the pure #000000 jet-black background!"
        )
    if "TOO_DENSE" in flag_str:
        additions.append(
            "CORRECTION: Reduce dense fill and preserve generous pure #000000 black negative space between crisp white ink strokes!"
        )
    if "RAW_COLOR_LEAK" in flag_str:
        additions.append(
            "CORRECTION: Output STRICTLY pure neutral white/gray/black monochrome luminance with ZERO color tint or saturation!"
        )
    if not additions:
        additions.append(
            "CORRECTION: Produce ultra-crisp pure white Chinese ink brushwork on a clean solid #000000 jet-black background with generous 15% black margins and ZERO text or letters."
        )
    return base_prompt + " " + " ".join(additions)


# ---------------------------------------------------------------------------
# Manifest Construction (Deterministic from combat_library.json + vfx_recipes.json)
# ---------------------------------------------------------------------------


def _collect_live_wards(combat_lib: dict[str, Any]) -> dict[str, dict[str, Any]]:
    wards: dict[str, dict[str, Any]] = {}
    for _, base_obj in (combat_lib.get("bases") or {}).items():
        if isinstance(base_obj, dict):
            cw = base_obj.get("common_ward")
            if isinstance(cw, dict) and cw.get("id"):
                wards[str(cw["id"])] = cw
    for _, item_obj in (combat_lib.get("items") or {}).items():
        if isinstance(item_obj, dict):
            for w in item_obj.get("wards") or []:
                if isinstance(w, dict) and w.get("id"):
                    wards[str(w["id"])] = w
    return wards


def _infer_ward_family(ward_id: str, ward_name: str) -> str:
    text = f"{ward_id} {ward_name}".lower()
    if any(k in text for k in ("bell", "toll", "peal", "chuong", "chung")):
        return "bell"
    if any(k in text for k in ("shell", "shield", "giap", "thuan", "bulwark", "ironwall", "vajra", "plate", "screen", "gate")):
        return "shell"
    return "veil"


def build_manifest(stage_dir: Path) -> dict[str, Any]:
    """Deterministically build the 735-item C2 manifest (+ 1 reused tribulation domain)."""
    combat_lib = json.loads((DATA_DIR / "combat_library.json").read_text(encoding="utf-8"))
    vfx_doc = json.loads((DATA_DIR / "vfx_recipes.json").read_text(encoding="utf-8"))

    live_arts: dict[str, dict[str, Any]] = combat_lib.get("arts") or {}
    vfx_arts: dict[str, dict[str, Any]] = vfx_doc.get("arts") or {}
    vfx_wards: dict[str, dict[str, Any]] = vfx_doc.get("wards") or {}
    live_wards = _collect_live_wards(combat_lib)

    assert len(live_arts) == 634, f"Expected 634 live arts, got {len(live_arts)}"
    assert len(vfx_arts) == 634, f"Expected 634 vfx art recipes, got {len(vfx_arts)}"
    assert len(live_wards) == 44, f"Expected 44 live wards, got {len(live_wards)}"
    assert len(vfx_wards) == 44, f"Expected 44 vfx ward recipes, got {len(vfx_wards)}"

    items: list[dict[str, Any]] = []
    seen_slugs: dict[str, set[str]] = defaultdict(set)

    # 1. 634 Art Strike/Sigil Masks + 57 Tier-3 Domain Masks
    tier_counts: Counter[int] = Counter()
    for aid in sorted(vfx_arts.keys()):
        vr = vfx_arts[aid]
        art_meta = live_arts.get(aid) or {}
        tier = int(vr.get("tier", 0))
        tier_counts[tier] += 1
        element = str(vr.get("element", "phys"))
        archetype = str(vr.get("archetype", "single_slash"))
        group = str(vr.get("group") or art_meta.get("group") or "")
        name = str(art_meta.get("name") or aid)
        tags = [str(t) for t in (art_meta.get("tags") or [])]
        rule = str(art_meta.get("rule") or "")

        slug = slugify_id(aid)
        assert slug not in seen_slugs["arts"], f"Art slug collision: {aid} -> {slug}"
        seen_slugs["arts"].add(slug)

        tw, th = ART_HIGH_TIER_SIZE if tier >= 2 else ART_LOW_TIER_SIZE
        art_key = f"arts/{slug}"
        items.append(
            {
                "key": art_key,
                "category": "arts",
                "kind": "regular",
                "source_id": aid,
                "slug": slug,
                "name": name,
                "tier": tier,
                "element": element,
                "archetype": archetype,
                "group": group,
                "aspect_ratio": "1:1",
                "target_size": [tw, th],
                "install_rel": f"assets/vfx/masks/arts/{slug}.webp",
                "res_path": f"res://assets/vfx/masks/arts/{slug}.webp",
                "prompt": build_art_prompt(
                    art_id=aid,
                    name=name,
                    element=element,
                    archetype=archetype,
                    tier=tier,
                    group=group,
                    tags=tags,
                    rule=rule,
                ),
            }
        )

        if tier == 3:
            assert slug not in seen_slugs["domains"], f"Domain slug collision: {aid} -> {slug}"
            seen_slugs["domains"].add(slug)
            dom_key = f"domains/{slug}"
            items.append(
                {
                    "key": dom_key,
                    "category": "domains",
                    "kind": "domain",
                    "source_id": aid,
                    "slug": slug,
                    "name": name,
                    "tier": 3,
                    "element": element,
                    "archetype": archetype,
                    "group": group,
                    "aspect_ratio": "16:9",
                    "target_size": list(DOMAIN_TARGET_SIZE),
                    "install_rel": f"assets/vfx/masks/domains/{slug}.webp",
                    "res_path": f"res://assets/vfx/masks/domains/{slug}.webp",
                    "prompt": build_domain_prompt(
                        art_id=aid,
                        name=name,
                        element=element,
                        archetype=archetype,
                        group=group,
                        tags=tags,
                        rule=rule,
                    ),
                }
            )

    # 2. 44 Hollow Ward Mandala Masks
    for wid in sorted(vfx_wards.keys()):
        vw = vfx_wards[wid]
        w_meta = live_wards.get(wid) or {}
        name = str(w_meta.get("name") or wid)
        element = str(vw.get("element", "phys"))
        shatter = str(vw.get("shatter_archetype", "bagua_array_lock"))
        family = _infer_ward_family(wid, name)

        slug = slugify_id(wid)
        assert slug not in seen_slugs["wards"], f"Ward slug collision: {wid} -> {slug}"
        seen_slugs["wards"].add(slug)

        ward_key = f"wards/{slug}"
        items.append(
            {
                "key": ward_key,
                "category": "wards",
                "kind": "ward",
                "source_id": wid,
                "slug": slug,
                "name": name,
                "tier": None,
                "element": element,
                "archetype": shatter,
                "family": family,
                "group": "",
                "aspect_ratio": "1:1",
                "target_size": list(WARD_TARGET_SIZE),
                "install_rel": f"assets/vfx/masks/wards/{slug}.webp",
                "res_path": f"res://assets/vfx/masks/wards/{slug}.webp",
                "prompt": build_ward_prompt(
                    ward_id=wid,
                    name=name,
                    element=element,
                    shatter_archetype=shatter,
                    family=family,
                ),
            }
        )

    # Deterministic ordering: domains first, then wards, then arts (so hero assets finish early)
    cat_order = {"domains": 0, "wards": 1, "arts": 2}
    items.sort(key=lambda it: (cat_order[it["category"]], it["slug"]))

    counts = {
        "total_generated_items": len(items),
        "arts_total": sum(1 for it in items if it["category"] == "arts"),
        "arts_t0_256": tier_counts[0],
        "arts_t1_256": tier_counts[1],
        "arts_t2_512": tier_counts[2],
        "arts_t3_512": tier_counts[3],
        "domains_t3_1376x512": sum(1 for it in items if it["category"] == "domains"),
        "wards_512": sum(1 for it in items if it["category"] == "wards"),
        "reused_tribulation_domain": 1,
        "total_installed_masks": len(items) + 1,
    }
    assert counts["total_generated_items"] == 735, f"Expected 735 generated items, got {counts}"

    manifest = {
        "schema_version": 1,
        "created_utc": utc_now_iso(),
        "model": MODEL_ID,
        "batch_cost_per_image_usd": BATCH_COST_PER_IMAGE_USD,
        "hard_cap_usd": HARD_CAP_USD,
        "counts": counts,
        "reused_assets": {
            "tribulation_strike": {
                "source_rel": TRIBULATION_SOURCE_WEBP.relative_to(REPO_ROOT).as_posix(),
                "install_rel": "assets/vfx/masks/domains/tribulation_strike.webp",
                "res_path": "res://assets/vfx/masks/domains/tribulation_strike.webp",
                "target_size": list(DOMAIN_TARGET_SIZE),
            }
        },
        "items": items,
    }

    stage_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = stage_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return manifest


def load_or_build_manifest(stage_dir: Path, rebuild: bool = False) -> dict[str, Any]:
    manifest_path = stage_dir / "manifest.json"
    if rebuild or not manifest_path.is_file():
        return build_manifest(stage_dir)
    return json.loads(manifest_path.read_text(encoding="utf-8"))


# ---------------------------------------------------------------------------
# Disk Paths, Cache & Batch State Helpers
# ---------------------------------------------------------------------------


def raw_path_for(stage_dir: Path, item: dict[str, Any]) -> Path:
    return stage_dir / "raw" / item["category"] / f"{item['slug']}.png"


def post_path_for(stage_dir: Path, item: dict[str, Any]) -> Path:
    return stage_dir / "post" / item["category"] / f"{item['slug']}.webp"


def is_valid_cached_image(path: Path) -> bool:
    if not path.is_file() or path.stat().st_size < 1024:
        return False
    try:
        with Image.open(path) as im:
            im.verify()
        return True
    except Exception:
        return False


def load_batch_state(stage_dir: Path) -> dict[str, Any]:
    state_path = stage_dir / "batch_state.json"
    if state_path.is_file():
        return json.loads(state_path.read_text(encoding="utf-8"))
    return {
        "schema_version": 1,
        "model": MODEL_ID,
        "total_images_submitted": 0,
        "total_est_spend_usd": 0.0,
        "jobs": [],
    }


def save_batch_state(stage_dir: Path, state: dict[str, Any]) -> None:
    state_path = stage_dir / "batch_state.json"
    state["updated_utc"] = utc_now_iso()
    state["total_est_spend_usd"] = round(
        int(state.get("total_images_submitted", 0)) * BATCH_COST_PER_IMAGE_USD, 4
    )
    state_path.parent.mkdir(parents=True, exist_ok=True)
    state_path.write_text(json.dumps(state, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


# ---------------------------------------------------------------------------
# Gemini Batch API JSONL Construction, Submission, Polling & Extraction
# ---------------------------------------------------------------------------


def _build_jsonl_request_line(key: str, prompt: str, aspect_ratio: str) -> str:
    payload = {
        "key": key,
        "request": {
            "contents": [
                {
                    "role": "user",
                    "parts": [{"text": prompt}],
                }
            ],
            "generationConfig": {
                "responseModalities": ["IMAGE"],
                "imageConfig": {
                    "aspectRatio": aspect_ratio,
                },
            },
        },
    }
    return json.dumps(payload, ensure_ascii=False)


def _extract_image_from_response_dict(resp_obj: dict[str, Any]) -> tuple[bytes, str] | None:
    """Extract raw image bytes & mime type from a parsed JSON response dict."""
    cands = resp_obj.get("candidates") or []
    for cand in cands:
        if not isinstance(cand, dict):
            continue
        content = cand.get("content") or {}
        parts = content.get("parts") or []
        for part in parts:
            if not isinstance(part, dict):
                continue
            inline = part.get("inlineData") or part.get("inline_data")
            if not isinstance(inline, dict):
                continue
            b64_data = inline.get("data")
            if isinstance(b64_data, str) and b64_data.strip():
                mime = str(inline.get("mimeType") or inline.get("mime_type") or "image/png")
                return base64.b64decode(b64_data), mime
    return None


def _save_raw_png_bytes(img_bytes: bytes, dest_png: Path) -> tuple[int, int]:
    """Decode raw provider image bytes (PNG/JPEG/WebP) and write canonical PNG to dest_png."""
    dest_png.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(io.BytesIO(img_bytes)) as im:
        rgb = im.convert("RGB")
        size = rgb.size
        tmp = dest_png.with_suffix(".tmp.png")
        rgb.save(tmp, format="PNG", compress_level=4)
    tmp.replace(dest_png)
    return size


def submit_jsonl_batch_job(
    client: Any,
    types: Any,
    jsonl_path: Path,
    display_name: str,
) -> dict[str, Any]:
    """Upload JSONL via Files API and submit Gemini Batch API job on MODEL_ID."""
    uploaded = client.files.upload(
        file=str(jsonl_path),
        config=types.UploadFileConfig(display_name=display_name, mime_type="jsonl"),
    )
    uploaded_name = getattr(uploaded, "name", None)
    if not uploaded_name:
        raise RuntimeError(f"Files API upload returned no file name for {jsonl_path}")

    job = client.batches.create(
        model=MODEL_ID,
        src=uploaded_name,
        config=types.CreateBatchJobConfig(display_name=display_name),
    )
    return {
        "job_name": str(getattr(job, "name", "")),
        "display_name": str(getattr(job, "display_name", display_name)),
        "model": MODEL_ID,
        "state": str(getattr(job, "state", "")),
        "uploaded_file": str(uploaded_name),
        "jsonl_path": jsonl_path.relative_to(REPO_ROOT).as_posix(),
        "created_utc": utc_now_iso(),
    }


def _normalize_state_name(raw_state: Any) -> str:
    s = str(raw_state or "")
    if "." in s:
        s = s.split(".")[-1]
    return s.strip()


def poll_batch_jobs(
    client: Any,
    job_names: list[str],
    *,
    poll_interval_sec: int = 20,
    max_wait_sec: int = 7200,
) -> dict[str, Any]:
    """Poll one or more Gemini Batch API jobs until all reach a terminal state."""
    t0 = time.monotonic()
    latest: dict[str, Any] = {}
    pending = list(job_names)

    while pending:
        still_pending: list[str] = []
        status_parts: list[str] = []
        for jn in pending:
            job = client.batches.get(name=jn)
            st = _normalize_state_name(getattr(job, "state", ""))
            latest[jn] = job
            stats = getattr(job, "completion_stats", None)
            stat_s = ""
            if stats is not None:
                succ = getattr(stats, "successful_count", None)
                fail = getattr(stats, "failed_count", None)
                if succ is not None or fail is not None:
                    stat_s = f"(ok={succ},fail={fail})"
            short_id = jn.split("/")[-1][:14]
            status_parts.append(f"{short_id}:{st}{stat_s}")
            if st not in TERMINAL_BATCH_STATES:
                still_pending.append(jn)

        elapsed = int(time.monotonic() - t0)
        print(f"[poll +{elapsed:4d}s] " + " | ".join(status_parts), flush=True)
        pending = still_pending
        if not pending:
            break
        if time.monotonic() - t0 > max_wait_sec:
            raise TimeoutError(f"Batch polling exceeded {max_wait_sec}s with pending jobs: {pending}")
        time.sleep(poll_interval_sec)

    return latest


def collect_batch_job_images(
    client: Any,
    job: Any,
    item_by_key: dict[str, dict[str, Any]],
    stage_dir: Path,
    resp_jsonl_path: Path,
    *,
    overwrite_existing: bool = False,
    archive_prev_dir: Path | None = None,
) -> dict[str, Any]:
    """Stream-download a completed Batch API job's output JSONL and extract raw PNGs to cache."""
    st = _normalize_state_name(getattr(job, "state", ""))
    dest = getattr(job, "dest", None)
    dest_file = getattr(dest, "file_name", None) if dest is not None else None
    inlined = getattr(dest, "inlined_responses", None) if dest is not None else None

    extracted = 0
    skipped_cached = 0
    errors: list[dict[str, Any]] = []
    sizes_by_key: dict[str, list[int]] = {}

    def _handle_record(rec_key: str, resp_dict: dict[str, Any] | None, err_obj: Any) -> None:
        nonlocal extracted, skipped_cached
        if err_obj:
            errors.append({"key": rec_key, "error": str(err_obj)[:400]})
            return
        item = item_by_key.get(rec_key)
        if item is None:
            errors.append({"key": rec_key, "error": "Unknown manifest key in batch response"})
            return
        if not isinstance(resp_dict, dict):
            errors.append({"key": rec_key, "error": "Missing response dict"})
            return
        img_pair = _extract_image_from_response_dict(resp_dict)
        if img_pair is None:
            # Capture any text feedback/block reason for debugging
            cands = resp_dict.get("candidates") or []
            finish = cands[0].get("finishReason") if cands and isinstance(cands[0], dict) else None
            pf = resp_dict.get("promptFeedback")
            errors.append(
                {
                    "key": rec_key,
                    "error": f"No inlineData image in response (finishReason={finish}, promptFeedback={pf})",
                }
            )
            return
        img_bytes, _mime = img_pair
        dest_png = raw_path_for(stage_dir, item)
        if not overwrite_existing and is_valid_cached_image(dest_png):
            skipped_cached += 1
            return
        if overwrite_existing and dest_png.is_file() and archive_prev_dir is not None:
            arch_dst = archive_prev_dir / item["category"] / f"{item['slug']}.png"
            arch_dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(dest_png, arch_dst)
        w, h = _save_raw_png_bytes(img_bytes, dest_png)
        sizes_by_key[rec_key] = [w, h]
        extracted += 1

    if dest_file:
        resp_jsonl_path.parent.mkdir(parents=True, exist_ok=True)
        print(f"  [download] streaming {dest_file} -> {resp_jsonl_path.name} ...", flush=True)
        client.files.download(file=dest_file, destination=str(resp_jsonl_path))
        with resp_jsonl_path.open("r", encoding="utf-8") as fh:
            for lineno, raw_line in enumerate(fh, 1):
                line = raw_line.strip()
                if not line:
                    continue
                try:
                    obj = json.loads(line)
                except Exception as exc:
                    errors.append({"key": f"line-{lineno}", "error": f"Malformed JSONL: {exc}"})
                    continue
                rec_key = str(obj.get("key") or f"line-{lineno}")
                _handle_record(rec_key, obj.get("response"), obj.get("error"))
    elif inlined:
        for idx, ir in enumerate(inlined):
            meta = getattr(ir, "metadata", None) or {}
            rec_key = str(meta.get("key") or f"inlined-{idx}")
            err = getattr(ir, "error", None)
            resp_obj = getattr(ir, "response", None)
            resp_dict = resp_obj.model_dump(by_alias=True) if hasattr(resp_obj, "model_dump") else None
            _handle_record(rec_key, resp_dict, err)
    else:
        job_err = getattr(job, "error", None)
        errors.append({"key": "__job__", "error": f"No dest_file or inlined_responses (state={st}, error={job_err})"})

    return {
        "state": st,
        "dest_file": str(dest_file) if dest_file else None,
        "extracted": extracted,
        "skipped_cached": skipped_cached,
        "error_count": len(errors),
        "errors": errors[:30],
        "sizes_by_key": sizes_by_key,
    }


# ---------------------------------------------------------------------------
# HD Post-Processing & Automated QC Validator (aligned with gen_vfx_masks.py)
# ---------------------------------------------------------------------------


def _center_crop_to_aspect(im: Image.Image, target_w: int, target_h: int) -> Image.Image:
    w, h = im.size
    target_ratio = target_w / float(target_h)
    cur_ratio = w / float(h)
    if abs(cur_ratio - target_ratio) < 1e-4:
        return im
    if cur_ratio > target_ratio:
        new_w = max(1, int(round(h * target_ratio)))
        left = (w - new_w) // 2
        return im.crop((left, 0, left + new_w, h))
    new_h = max(1, int(round(w / target_ratio)))
    top = (h - new_h) // 2
    return im.crop((0, top, w, top + new_h))


def _smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / max(edge1 - edge0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _edge_feather_mask(h: int, w: int, feather_frac: float = EDGE_FEATHER_FRAC) -> np.ndarray:
    ys = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    xs = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :]
    dx = np.minimum(xs, 1.0 - xs)
    dy = np.minimum(ys, 1.0 - ys)
    fx = _smoothstep(0.008, feather_frac, dx)
    fy = _smoothstep(0.008, feather_frac, dy)
    return fx * fy


def _ward_inner_aperture_mask(h: int, w: int) -> np.ndarray:
    """Soft inner aperture feather for genuinely hollow ward rings to clean subtle portrait haze."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    rr = np.sqrt(((xx / float(w)) - 0.5) ** 2 + ((yy / float(h)) - 0.5) ** 2)
    return _smoothstep(0.16, 0.235, rr)


def postprocess_and_qc_item(
    item: dict[str, Any],
    stage_dir: Path,
    *,
    force_reprocess: bool = False,
) -> dict[str, Any]:
    """Post-process one cached raw PNG -> HD WebP and compute full automated QC metrics."""
    raw_path = raw_path_for(stage_dir, item)
    out_webp = post_path_for(stage_dir, item)
    kind = str(item["kind"])
    tw, th = int(item["target_size"][0]), int(item["target_size"][1])

    if not raw_path.is_file():
        return {
            "key": item["key"],
            "category": item["category"],
            "kind": kind,
            "slug": item["slug"],
            "qc_pass": False,
            "qc_flags": ["MISSING_RAW"],
        }

    raw_rgb = Image.open(raw_path).convert("RGB")
    raw_orig_size = list(raw_rgb.size)

    # Measure raw color saturation leak before grayscale conversion
    hsv = np.asarray(raw_rgb.convert("HSV"), dtype=np.float32)
    sat_norm = hsv[..., 1] / 255.0
    val_norm = hsv[..., 2] / 255.0
    lit_pixels = val_norm > 0.12
    raw_color_leak = float(sat_norm[lit_pixels].mean()) if np.any(lit_pixels) else 0.0

    cropped_rgb = _center_crop_to_aspect(raw_rgb, tw, th)
    cropped_l = cropped_rgb.convert("L")
    resized_l = cropped_l if cropped_l.size == (tw, th) else cropped_l.resize((tw, th), Image.LANCZOS)
    raw_arr = np.asarray(resized_l, dtype=np.float32)

    # Pre-feather border & clipping measurements (outer 4% rim)
    bx = max(2, int(round(tw * EDGE_FEATHER_FRAC)))
    by = max(2, int(round(th * EDGE_FEATHER_FRAC)))
    border_mask = np.zeros((th, tw), dtype=bool)
    border_mask[:by, :] = True
    border_mask[-by:, :] = True
    border_mask[:, :bx] = True
    border_mask[:, -bx:] = True

    raw_border_vals = raw_arr[border_mask]
    raw_border_max = int(np.max(raw_border_vals))
    raw_border_mean = float(np.mean(raw_border_vals))
    edge_clip_ratio = float(np.mean(raw_border_vals > 24.0))

    # Pre-aperture ward hollowness check (so truly filled/broken wards still fail QC!)
    raw_center_hollowness: float | None = None
    if kind == "ward":
        yy, xx = np.mgrid[0:th, 0:tw]
        rr = np.sqrt(((xx / float(tw)) - 0.5) ** 2 + ((yy / float(th)) - 0.5) ** 2)
        center_disk = rr <= 0.24
        raw_center_hollowness = float(np.mean(raw_arr[center_disk] < 24.0))

    # Rebuild WebP if missing, stale vs raw, or force_reprocess
    need_save = (
        force_reprocess
        or not out_webp.is_file()
        or out_webp.stat().st_mtime < raw_path.stat().st_mtime
    )
    if need_save:
        clean = np.where(raw_arr < BLACK_FLOOR_CRUSH, 0.0, raw_arr - BLACK_FLOOR_CRUSH)
        p995 = float(np.percentile(clean, 99.5))
        scale_ref = max(p995, 110.0)
        clean = np.clip((clean / scale_ref) * 255.0, 0.0, 255.0)
        sharpened_img = Image.fromarray(
            np.clip(np.rint(clean), 0, 255).astype(np.uint8), mode="L"
        ).filter(
            ImageFilter.UnsharpMask(
                radius=UNSHARP_RADIUS,
                percent=UNSHARP_PERCENT,
                threshold=UNSHARP_THRESHOLD,
            )
        )
        clean = np.asarray(sharpened_img, dtype=np.float32)
        clean *= _edge_feather_mask(th, tw, EDGE_FEATHER_FRAC)
        # Only gently feather stray mist from genuinely hollow ward rings (>= 55% raw hollow)
        if kind == "ward" and raw_center_hollowness is not None and raw_center_hollowness >= 0.55:
            clean *= _ward_inner_aperture_mask(th, tw)
        clean = np.where(clean < 4.0, 0.0, clean)
        clean_u8 = np.clip(np.rint(clean), 0, 255).astype(np.uint8)

        out_webp.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray(clean_u8, mode="L").save(
            out_webp, format="WEBP", quality=WEBP_QUALITY, method=6
        )

    # Validate final saved WebP on disk
    saved_l = Image.open(out_webp).convert("L")
    assert saved_l.size == (tw, th), f"Saved WebP size mismatch for {item['key']}: {saved_l.size} != {(tw, th)}"
    saved_arr = np.asarray(saved_l, dtype=np.float32)
    webp_bytes = out_webp.stat().st_size

    outer_rim = np.zeros((th, tw), dtype=bool)
    outer_rim[:2, :] = True
    outer_rim[-2:, :] = True
    outer_rim[:, :2] = True
    outer_rim[:, -2:] = True
    post_outer_border_max = int(np.max(saved_arr[outer_rim]))
    post_border4_max = int(np.max(saved_arr[border_mask]))

    p05 = float(np.percentile(saved_arr, 5.0))
    p99 = float(np.percentile(saved_arr, 99.0))
    dynamic_contrast = p99 - p05
    active_coverage = float(np.mean(saved_arr > 24.0))

    center_hollowness: float | None = None
    center_mean_luma: float | None = None
    if kind == "ward":
        yy, xx = np.mgrid[0:th, 0:tw]
        rr = np.sqrt(((xx / float(tw)) - 0.5) ** 2 + ((yy / float(th)) - 0.5) ** 2)
        center_disk = rr <= 0.24
        center_vals = saved_arr[center_disk]
        center_hollowness = float(np.mean(center_vals < 18.0))
        center_mean_luma = float(np.mean(center_vals))

    flags: list[str] = []
    if post_outer_border_max > 2:
        flags.append(f"OUTER_BORDER_NONZERO({post_outer_border_max})")
    if edge_clip_ratio > 0.16 if kind == "domain" else edge_clip_ratio > 0.12:
        flags.append(f"EDGE_CLIP({edge_clip_ratio * 100:.1f}%)")
    if dynamic_contrast < 160.0:
        flags.append(f"LOW_CONTRAST({dynamic_contrast:.0f})")
    if active_coverage < 0.025:
        flags.append(f"TOO_SPARSE({active_coverage * 100:.1f}%)")
    if active_coverage > 0.80:
        flags.append(f"TOO_DENSE({active_coverage * 100:.1f}%)")
    if kind == "ward":
        if raw_center_hollowness is not None and raw_center_hollowness < 0.55:
            flags.append(f"WARD_CENTER_FILLED(raw={raw_center_hollowness * 100:.0f}%)")
        elif center_hollowness is not None and center_hollowness < 0.85:
            flags.append(f"WARD_CENTER_FILLED({center_hollowness * 100:.0f}% hollow)")
    if raw_color_leak > 0.22:
        flags.append(f"RAW_COLOR_LEAK({raw_color_leak:.2f})")

    qc_pass = not any(
        f.startswith(("OUTER_BORDER_NONZERO", "LOW_CONTRAST", "TOO_SPARSE", "TOO_DENSE", "WARD_CENTER_FILLED"))
        for f in flags
    )

    return {
        "key": item["key"],
        "category": item["category"],
        "kind": kind,
        "slug": item["slug"],
        "tier": item.get("tier"),
        "element": item.get("element"),
        "archetype": item.get("archetype"),
        "raw_orig_size": raw_orig_size,
        "target_size": [tw, th],
        "webp_path": out_webp.relative_to(REPO_ROOT).as_posix(),
        "webp_size_kb": round(webp_bytes / 1024.0, 2),
        "raw_border4_max_luma": raw_border_max,
        "raw_border4_mean_luma": round(raw_border_mean, 2),
        "edge_clip_ratio": round(edge_clip_ratio, 4),
        "post_outer_border_max_luma": post_outer_border_max,
        "post_border4_max_luma": post_border4_max,
        "p05_luma": round(p05, 1),
        "p99_luma": round(p99, 1),
        "dynamic_contrast": round(dynamic_contrast, 1),
        "active_coverage": round(active_coverage, 4),
        "raw_color_leak": round(raw_color_leak, 3),
        "raw_center_hollowness": round(raw_center_hollowness, 4) if raw_center_hollowness is not None else None,
        "center_hollowness": round(center_hollowness, 4) if center_hollowness is not None else None,
        "center_mean_luma": round(center_mean_luma, 2) if center_mean_luma is not None else None,
        "qc_pass": qc_pass,
        "qc_flags": flags,
    }


# ---------------------------------------------------------------------------
# Contact Sheet Renderers (`sheet_domains_57.png`, `sheet_wards_44.png`, `sheet_arts_sample.png`)
# ---------------------------------------------------------------------------


def _load_font(size: int) -> Any:
    for name in ("arial.ttf", "DejaVuSans.ttf", "segoeui.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except Exception:
            pass
    try:
        return ImageFont.load_default(size=size)
    except Exception:
        return ImageFont.load_default()


def _render_grid_sheet(
    *,
    title: str,
    subtitle: str,
    tiles: list[dict[str, Any]],
    cols: int,
    thumb_w: int,
    thumb_h: int,
    out_path: Path,
) -> Path:
    font_title = _load_font(22)
    font_sub = _load_font(13)
    font_lbl = _load_font(11)
    font_sm = _load_font(10)

    pad = 20
    hdr_h = 62
    gap_x = 12
    gap_y = 14
    lbl_h = 34
    cell_w = thumb_w + 8
    cell_h = thumb_h + lbl_h + 8
    rows = max(1, math.ceil(len(tiles) / float(cols)))

    sheet_w = pad * 2 + cols * cell_w + (cols - 1) * gap_x
    sheet_h = pad * 2 + hdr_h + rows * cell_h + (rows - 1) * gap_y

    sheet = Image.new("RGB", (sheet_w, sheet_h), (18, 20, 26))
    draw = ImageDraw.Draw(sheet)

    draw.text((pad, pad), title, fill=(238, 218, 172), font=font_title)
    draw.text((pad, pad + 30), subtitle, fill=(182, 190, 208), font=font_sub)

    y_start = pad + hdr_h
    for idx, tile in enumerate(tiles):
        r = idx // cols
        c = idx % cols
        x = pad + c * (cell_w + gap_x)
        y = y_start + r * (cell_h + gap_y)

        qc_pass = bool(tile.get("qc_pass", True))
        frame_col = (74, 86, 108) if qc_pass else (235, 96, 86)
        draw.rectangle((x, y, x + cell_w - 1, y + cell_h - 1), fill=(26, 29, 38), outline=frame_col, width=1)

        img_x = x + 4
        img_y = y + 4
        draw.rectangle((img_x - 1, img_y - 1, img_x + thumb_w, img_y + thumb_h), fill=(0, 0, 0), outline=(56, 62, 78), width=1)

        img_path = Path(tile["path"])
        if img_path.is_file():
            with Image.open(img_path) as im:
                rgb = im.convert("RGB").resize((thumb_w, thumb_h), Image.LANCZOS)
                sheet.paste(rgb, (img_x, img_y))
        else:
            draw.text((img_x + 10, img_y + thumb_h // 2 - 6), "MISSING", fill=(235, 92, 92), font=font_lbl)

        l1 = str(tile.get("label1", ""))[:34]
        l2 = str(tile.get("label2", ""))[:40]
        l2_col = (126, 224, 148) if qc_pass else (248, 140, 100)
        draw.text((x + 5, img_y + thumb_h + 3), l1, fill=(232, 234, 242), font=font_lbl)
        draw.text((x + 5, img_y + thumb_h + 18), l2, fill=l2_col, font=font_sm)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, format="PNG", optimize=True)
    return out_path


def build_all_contact_sheets(
    stage_dir: Path,
    manifest: dict[str, Any],
    qc_map: dict[str, dict[str, Any]],
) -> dict[str, str]:
    """Generate `sheet_domains_57.png`, `sheet_wards_44.png`, `sheet_arts_sample.png` (+ failures sheet if any)."""
    sheets_dir = stage_dir / "sheets"
    items = manifest["items"]

    # 1. All 57 Tier-3 Panoramic Domains (+ approved tribulation_strike = 58 tiles)
    dom_items = [it for it in items if it["category"] == "domains"]
    dom_tiles: list[dict[str, Any]] = []
    for it in dom_items:
        q = qc_map.get(it["key"], {})
        status = "PASS" if q.get("qc_pass") else "FAIL"
        dom_tiles.append(
            {
                "path": post_path_for(stage_dir, it),
                "qc_pass": q.get("qc_pass", False),
                "label1": f"{it['slug']} ({it['element']})",
                "label2": f"{status} | {q.get('webp_size_kb', 0):.0f}KB | C:{q.get('dynamic_contrast', 0):.0f}",
            }
        )
    if TRIBULATION_SOURCE_WEBP.is_file():
        dom_tiles.append(
            {
                "path": TRIBULATION_SOURCE_WEBP,
                "qc_pass": True,
                "label1": "tribulation_strike (reused 3A)",
                "label2": f"PASS | {TRIBULATION_SOURCE_WEBP.stat().st_size / 1024:.0f}KB | Phase 3A",
            }
        )
    dom_pass = sum(1 for t in dom_tiles if t["qc_pass"])
    dom_sheet = _render_grid_sheet(
        title=f"Phase 4A C2 Panoramic Tier-3 Domains ({len(dom_items)} Generated + 1 Tribulation Reused)",
        subtitle=f"Model: {MODEL_ID} Batch API | 1376x512 HD WebP q={WEBP_QUALITY} | QC Pass: {dom_pass}/{len(dom_tiles)}",
        tiles=dom_tiles,
        cols=4,
        thumb_w=344,
        thumb_h=128,
        out_path=sheets_dir / "sheet_domains_57.png",
    )

    # 2. All 44 Hollow Ward Mandalas
    ward_items = [it for it in items if it["category"] == "wards"]
    ward_tiles: list[dict[str, Any]] = []
    for it in ward_items:
        q = qc_map.get(it["key"], {})
        status = "PASS" if q.get("qc_pass") else "FAIL"
        hol = q.get("center_hollowness")
        rhol = q.get("raw_center_hollowness")
        hol_s = f"H:{hol * 100:.0f}%(r{rhol * 100:.0f}%)" if hol is not None and rhol is not None else ""
        ward_tiles.append(
            {
                "path": post_path_for(stage_dir, it),
                "qc_pass": q.get("qc_pass", False),
                "label1": f"{it['slug'][:24]} ({it['element']})",
                "label2": f"{status} | {q.get('webp_size_kb', 0):.0f}KB | {hol_s}",
            }
        )
    ward_pass = sum(1 for t in ward_tiles if t["qc_pass"])
    ward_sheet = _render_grid_sheet(
        title=f"Phase 4A C2 Hollow Ward Mandalas (All {len(ward_items)} Live Wards)",
        subtitle=f"Model: {MODEL_ID} Batch API | 512x512 HD WebP q={WEBP_QUALITY} | QC Pass: {ward_pass}/{len(ward_tiles)}",
        tiles=ward_tiles,
        cols=6,
        thumb_w=180,
        thumb_h=180,
        out_path=sheets_dir / "sheet_wards_44.png",
    )

    # 3. Stratified Sample of 64 Arts covering ALL 28 archetypes, ALL 11 elements, and ALL 4 tiers
    art_items = [it for it in items if it["category"] == "arts"]
    picked: list[dict[str, Any]] = []
    picked_keys: set[str] = set()

    def _add(it: dict[str, Any]) -> None:
        if it["key"] not in picked_keys:
            picked_keys.add(it["key"])
            picked.append(it)

    # First ensure every archetype is represented (28 tiles), preferring higher tiers
    by_arch: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for it in art_items:
        by_arch[it["archetype"]].append(it)
    for arch in sorted(by_arch.keys()):
        cands = sorted(by_arch[arch], key=lambda x: (-int(x.get("tier") or 0), x["slug"]))
        _add(cands[0])

    # Next ensure every (tier, element) slice gets balanced coverage up to 64 tiles
    for tier in (3, 2, 1, 0):
        tier_pool = [it for it in art_items if int(it.get("tier") or 0) == tier and it["key"] not in picked_keys]
        by_elem: dict[str, list[dict[str, Any]]] = defaultdict(list)
        for it in tier_pool:
            by_elem[it["element"]].append(it)
        for elem in sorted(by_elem.keys()):
            if len(picked) >= 64:
                break
            _add(by_elem[elem][0])
        if len(picked) >= 64:
            break

    # Fill any remaining slots up to 64 evenly
    if len(picked) < 64:
        step = max(1, len(art_items) // max(1, 64 - len(picked)))
        for it in art_items[::step]:
            if len(picked) >= 64:
                break
            _add(it)

    art_tiles: list[dict[str, Any]] = []
    for it in picked[:64]:
        q = qc_map.get(it["key"], {})
        status = "PASS" if q.get("qc_pass") else "FAIL"
        art_tiles.append(
            {
                "path": post_path_for(stage_dir, it),
                "qc_pass": q.get("qc_pass", False),
                "label1": f"T{it['tier']} {it['slug'][:22]}",
                "label2": f"{status} | {it['element']} | {it['archetype'][:14]} | {q.get('webp_size_kb', 0):.0f}K",
            }
        )
    art_all_pass = sum(1 for it in art_items if qc_map.get(it["key"], {}).get("qc_pass"))
    art_sheet = _render_grid_sheet(
        title=f"Phase 4A C2 Art Masks Sample (64 of {len(art_items)} — All 28 Archetypes, 11 Elements, 4 Tiers)",
        subtitle=f"Model: {MODEL_ID} Batch API | T0/1=256px, T2/3=512px WebP q={WEBP_QUALITY} | All-Arts QC Pass: {art_all_pass}/{len(art_items)}",
        tiles=art_tiles,
        cols=8,
        thumb_w=168,
        thumb_h=168,
        out_path=sheets_dir / "sheet_arts_sample.png",
    )

    out_paths = {
        "sheet_domains_57": dom_sheet.relative_to(REPO_ROOT).as_posix(),
        "sheet_wards_44": ward_sheet.relative_to(REPO_ROOT).as_posix(),
        "sheet_arts_sample": art_sheet.relative_to(REPO_ROOT).as_posix(),
    }

    # 4. Bonus QC failures sheet if any failed
    failed_items = [it for it in items if not qc_map.get(it["key"], {}).get("qc_pass")]
    if failed_items:
        fail_tiles = []
        for it in failed_items[:64]:
            q = qc_map.get(it["key"], {})
            flags = ",".join(q.get("qc_flags", []))
            fail_tiles.append(
                {
                    "path": post_path_for(stage_dir, it),
                    "qc_pass": False,
                    "label1": f"{it['category']}/{it['slug'][:20]}",
                    "label2": flags[:38],
                }
            )
        fail_sheet = _render_grid_sheet(
            title=f"Phase 4A C2 QC Failures ({len(failed_items)} total)",
            subtitle="Inspect flagged masks before/after repaint pass",
            tiles=fail_tiles,
            cols=6,
            thumb_w=180,
            thumb_h=180,
            out_path=sheets_dir / "sheet_qc_failures.png",
        )
        out_paths["sheet_qc_failures"] = fail_sheet.relative_to(REPO_ROOT).as_posix()

    return out_paths


# ---------------------------------------------------------------------------
# Subcommand Implementations
# ---------------------------------------------------------------------------


def cmd_plan(args: argparse.Namespace) -> int:
    stage_dir = Path(args.stage_dir).resolve()
    manifest = load_or_build_manifest(stage_dir, rebuild=True)
    items = manifest["items"]
    c = manifest["counts"]

    cached = sum(1 for it in items if is_valid_cached_image(raw_path_for(stage_dir, it)))
    uncached = len(items) - cached
    cost_full = len(items) * BATCH_COST_PER_IMAGE_USD
    cost_uncached = uncached * BATCH_COST_PER_IMAGE_USD
    max_repaint = int(math.floor(len(items) * REPAINT_MAX_FRACTION))
    cost_repaint_buf = max_repaint * BATCH_COST_PER_IMAGE_USD
    cost_worst = cost_full + cost_repaint_buf
    state = load_batch_state(stage_dir)

    print("=== Phase 4A C2 HD Combat VFX Mask Batch — PLAN (0 API calls) ===")
    print(f"Model             : {MODEL_ID} (Gemini Batch API — 50% off @ ${BATCH_COST_PER_IMAGE_USD:.4f}/img)")
    print(f"Stage dir         : {stage_dir.relative_to(REPO_ROOT).as_posix()}")
    print(f"Manifest items    : {c['total_generated_items']} generated + {c['reused_tribulation_domain']} reused = {c['total_installed_masks']} installed")
    print(f"  Arts (634)      : T0={c['arts_t0_256']} (256px), T1={c['arts_t1_256']} (256px), T2={c['arts_t2_512']} (512px), T3={c['arts_t3_512']} (512px)")
    print(f"  Domains (57+1)  : {c['domains_t3_1376x512']} generated (1376x512, 16:9 crop) + tribulation_strike reused={TRIBULATION_SOURCE_WEBP.is_file()}")
    print(f"  Wards (44)      : {c['wards_512']} hollow mandalas (512x512, 1:1)")
    print(f"Raw cache status  : {cached} cached / {uncached} uncached")
    print(f"Cost estimate     : full 735 = ${cost_full:.4f} | uncached ({uncached}) = ${cost_uncached:.4f}")
    print(f"Repaint budget    : <= 10% ({max_repaint} imgs) = ${cost_repaint_buf:.4f} | worst-case total = ${cost_worst:.4f} (hard cap ${HARD_CAP_USD:.2f})")
    print(f"Tracked spend     : {state.get('total_images_submitted', 0)} imgs (${state.get('total_est_spend_usd', 0.0):.4f})")
    assert cost_worst <= HARD_CAP_USD, f"Budget check failed: ${cost_worst:.2f} > ${HARD_CAP_USD:.2f}"
    return 0


def cmd_probe(args: argparse.Namespace) -> int:
    """Submit a tiny 2-item Batch API smoke test (1 square + 1 panoramic 16:9) on gemini-nano-banana-2.1."""
    stage_dir = Path(args.stage_dir).resolve()
    manifest = load_or_build_manifest(stage_dir, rebuild=False)
    items = manifest["items"]

    # Pick 1 square ward/art + 1 panoramic 16:9 domain from manifest so probe outputs populate the real cache too!
    probe_domain = next(it for it in items if it["category"] == "domains")
    probe_ward = next(it for it in items if it["category"] == "wards")
    probe_items = [probe_domain, probe_ward]
    item_by_key = {it["key"]: it for it in probe_items}

    probe_dir = stage_dir / "probe"
    probe_dir.mkdir(parents=True, exist_ok=True)
    jsonl_path = probe_dir / "probe_requests.jsonl"
    lines = [
        _build_jsonl_request_line(it["key"], it["prompt"], it["aspect_ratio"])
        for it in probe_items
    ]
    jsonl_path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")

    print(f"=== Phase 4A Batch API Probe ({len(probe_items)} items on {MODEL_ID}, est. ${len(probe_items) * BATCH_COST_PER_IMAGE_USD:.4f}) ===", flush=True)
    for it in probe_items:
        print(f"  - {it['key']} ({it['aspect_ratio']} -> {it['target_size'][0]}x{it['target_size'][1]})", flush=True)

    client, types = make_genai_client()
    t0 = time.monotonic()
    disp = f"ttd-vfx-probe-{dt.datetime.now(dt.timezone.utc).strftime('%Y%m%d-%H%M%S')}"
    try:
        job_meta = submit_jsonl_batch_job(client, types, jsonl_path, disp)
    except Exception as exc:
        err_report = {
            "ok": False,
            "stage": "submit",
            "model": MODEL_ID,
            "error": str(exc),
            "timestamp_utc": utc_now_iso(),
        }
        (probe_dir / "probe_result.json").write_text(json.dumps(err_report, indent=2), encoding="utf-8")
        print(f"[PROBE FAILED at submit] {exc}", file=sys.stderr)
        return 2

    state = load_batch_state(stage_dir)
    state["total_images_submitted"] = int(state.get("total_images_submitted", 0)) + len(probe_items)
    state["jobs"].append({**job_meta, "kind": "probe", "item_keys": [it["key"] for it in probe_items]})
    save_batch_state(stage_dir, state)

    print(f"Submitted probe job: {job_meta['job_name']} (state={job_meta['state']})", flush=True)
    jobs = poll_batch_jobs(client, [job_meta["job_name"]], poll_interval_sec=args.poll_interval, max_wait_sec=1800)
    job = jobs[job_meta["job_name"]]
    final_state = _normalize_state_name(getattr(job, "state", ""))
    elapsed = round(time.monotonic() - t0, 1)

    if final_state != "JOB_STATE_SUCCEEDED":
        err_report = {
            "ok": False,
            "stage": "poll",
            "model": MODEL_ID,
            "job_name": job_meta["job_name"],
            "state": final_state,
            "error": str(getattr(job, "error", "")),
            "elapsed_sec": elapsed,
            "timestamp_utc": utc_now_iso(),
        }
        (probe_dir / "probe_result.json").write_text(json.dumps(err_report, indent=2), encoding="utf-8")
        print(f"[PROBE FAILED at poll] state={final_state} error={getattr(job, 'error', '')}", file=sys.stderr)
        return 2

    resp_jsonl = probe_dir / "probe_responses.jsonl"
    coll = collect_batch_job_images(
        client, job, item_by_key, stage_dir, resp_jsonl, overwrite_existing=True
    )
    qc_results = {}
    for it in probe_items:
        qc_results[it["key"]] = postprocess_and_qc_item(it, stage_dir, force_reprocess=True)

    # Update job state record
    for jr in state["jobs"]:
        if jr.get("job_name") == job_meta["job_name"]:
            jr["state"] = final_state
            jr["collected_utc"] = utc_now_iso()
            jr["extracted"] = coll["extracted"]
            jr["error_count"] = coll["error_count"]
    save_batch_state(stage_dir, state)

    # Verify both images extracted cleanly and aspect ratios match (domain w>h, ward square)
    dom_sz = coll["sizes_by_key"].get(probe_domain["key"])
    ward_sz = coll["sizes_by_key"].get(probe_ward["key"])
    ok = (
        coll["extracted"] == 2
        and coll["error_count"] == 0
        and dom_sz is not None
        and dom_sz[0] > dom_sz[1]
        and ward_sz is not None
        and abs(ward_sz[0] - ward_sz[1]) <= 32
    )

    result = {
        "ok": ok,
        "model": MODEL_ID,
        "job_name": job_meta["job_name"],
        "state": final_state,
        "elapsed_sec": elapsed,
        "collection": coll,
        "qc": qc_results,
        "timestamp_utc": utc_now_iso(),
    }
    (probe_dir / "probe_result.json").write_text(json.dumps(result, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Probe finished in {elapsed}s | ok={ok} | sizes={coll['sizes_by_key']}", flush=True)
    for k, q in qc_results.items():
        print(f"  QC {k}: pass={q.get('qc_pass')} contrast={q.get('dynamic_contrast')} kb={q.get('webp_size_kb')} flags={q.get('qc_flags')}", flush=True)
    return 0 if ok else 2


def cmd_run(args: argparse.Namespace) -> int:
    """Submit chunked Gemini Batch API jobs for uncached manifest items, polling and collecting cleanly."""
    if not args.confirm_spend:
        print("Refusing to spend without --confirm-spend. Run `plan` first or pass `--confirm-spend`.", file=sys.stderr)
        return 2

    stage_dir = Path(args.stage_dir).resolve()
    manifest = load_or_build_manifest(stage_dir, rebuild=False)
    items = manifest["items"]
    item_by_key = {it["key"]: it for it in items}
    state = load_batch_state(stage_dir)
    client, types = make_genai_client()

    chunks_dir = stage_dir / "chunks"
    chunks_dir.mkdir(parents=True, exist_ok=True)

    # 1. First resume/collect ANY already-submitted uncollected jobs so we NEVER double-bill!
    in_flight_keys: set[str] = set()
    active_jobs = [
        jr
        for jr in state.get("jobs", [])
        if jr.get("kind") in ("main", "probe") and not jr.get("collected_utc")
    ]
    if active_jobs:
        print(f"Resuming {len(active_jobs)} previously submitted uncollected job(s)...", flush=True)
        jnames = [jr["job_name"] for jr in active_jobs]
        polled = poll_batch_jobs(client, jnames, poll_interval_sec=args.poll_interval)
        for jr in active_jobs:
            jn = jr["job_name"]
            job = polled[jn]
            st = _normalize_state_name(getattr(job, "state", ""))
            jr["state"] = st
            if st in ("JOB_STATE_SUCCEEDED", "JOB_STATE_PARTIALLY_SUCCEEDED"):
                resp_path = chunks_dir / f"{jr.get('chunk_id', jn.split('/')[-1])}_responses.jsonl"
                coll = collect_batch_job_images(client, job, item_by_key, stage_dir, resp_path)
                jr["collected_utc"] = utc_now_iso()
                jr["extracted"] = coll["extracted"]
                jr["error_count"] = coll["error_count"]
                jr["errors_sample"] = coll["errors"][:10]
                print(
                    f"  Collected {jn}: extracted={coll['extracted']} skipped={coll['skipped_cached']} errors={coll['error_count']}",
                    flush=True,
                )
            else:
                jr["collected_utc"] = utc_now_iso()
                jr["error"] = str(getattr(job, "error", ""))[:400]
                print(f"  Job {jn} ended in state={st}: {jr['error']}", flush=True)
        save_batch_state(stage_dir, state)

    # 2. Identify uncached items remaining
    uncached = [
        it
        for it in items
        if it["key"] not in in_flight_keys and not is_valid_cached_image(raw_path_for(stage_dir, it))
    ]
    if not uncached:
        print("All 735 manifest items are already cached on disk! Running post-processing...", flush=True)
        for it in items:
            postprocess_and_qc_item(it, stage_dir, force_reprocess=False)
        return 0

    # Enforce hard spend cap BEFORE submitting anything
    already_submitted = int(state.get("total_images_submitted", 0))
    projected_total_imgs = already_submitted + len(uncached)
    projected_spend = projected_total_imgs * BATCH_COST_PER_IMAGE_USD
    if projected_spend > HARD_CAP_USD:
        print(
            f"BUDGET GUARDRAIL BLOCK: submitting {len(uncached)} images would bring total submitted to "
            f"{projected_total_imgs} (${projected_spend:.4f} > hard cap ${HARD_CAP_USD:.2f}). Aborting!",
            file=sys.stderr,
        )
        return 2

    chunk_size = max(10, int(args.chunk_size))
    chunks: list[list[dict[str, Any]]] = [
        uncached[i : i + chunk_size] for i in range(0, len(uncached), chunk_size)
    ]

    print(
        f"=== Submitting {len(uncached)} uncached masks in {len(chunks)} Batch API chunks (chunk_size={chunk_size}, "
        f"model={MODEL_ID}, est. this run=${len(uncached) * BATCH_COST_PER_IMAGE_USD:.4f}, cumulative=${projected_spend:.4f}) ===",
        flush=True,
    )

    t0 = time.monotonic()
    submitted_records: list[dict[str, Any]] = []
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d-%H%M%S")

    for c_idx, chunk in enumerate(chunks, 1):
        chunk_id = f"chunk_{c_idx:02d}_{stamp}"
        jsonl_path = chunks_dir / f"{chunk_id}_requests.jsonl"
        lines = [
            _build_jsonl_request_line(it["key"], it["prompt"], it["aspect_ratio"])
            for it in chunk
        ]
        jsonl_path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")

        disp = f"ttd-vfx-c2-{chunk_id}"
        job_meta = submit_jsonl_batch_job(client, types, jsonl_path, disp)
        rec = {
            **job_meta,
            "kind": "main",
            "chunk_id": chunk_id,
            "request_count": len(chunk),
            "item_keys": [it["key"] for it in chunk],
        }
        state["total_images_submitted"] = int(state.get("total_images_submitted", 0)) + len(chunk)
        state["jobs"].append(rec)
        save_batch_state(stage_dir, state)
        submitted_records.append(rec)
        print(f"  [submit {c_idx}/{len(chunks)}] {rec['job_name']} ({len(chunk)} items, state={rec['state']})", flush=True)

    # Poll all submitted chunks concurrently; extract each chunk as soon as it finishes!
    pending_recs = list(submitted_records)
    total_extracted = 0
    total_errors = 0

    while pending_recs:
        still_pending: list[dict[str, Any]] = []
        status_parts: list[str] = []
        for rec in pending_recs:
            jn = rec["job_name"]
            job = client.batches.get(name=jn)
            st = _normalize_state_name(getattr(job, "state", ""))
            rec["state"] = st
            stats = getattr(job, "completion_stats", None)
            stat_s = ""
            if stats is not None:
                succ = getattr(stats, "successful_count", None)
                fail = getattr(stats, "failed_count", None)
                if succ is not None or fail is not None:
                    stat_s = f"({succ}/{rec['request_count']})"
            status_parts.append(f"{rec['chunk_id'][:8]}:{st.replace('JOB_STATE_', '')}{stat_s}")

            if st in TERMINAL_BATCH_STATES:
                if st in ("JOB_STATE_SUCCEEDED", "JOB_STATE_PARTIALLY_SUCCEEDED"):
                    resp_path = chunks_dir / f"{rec['chunk_id']}_responses.jsonl"
                    coll = collect_batch_job_images(client, job, item_by_key, stage_dir, resp_path)
                    rec["collected_utc"] = utc_now_iso()
                    rec["extracted"] = coll["extracted"]
                    rec["error_count"] = coll["error_count"]
                    rec["errors_sample"] = coll["errors"][:10]
                    total_extracted += coll["extracted"]
                    total_errors += coll["error_count"]
                    print(
                        f"  [done] {rec['chunk_id']} ({jn}): extracted={coll['extracted']}, errors={coll['error_count']}",
                        flush=True,
                    )
                    # Clean up massive response JSONL once all items in this chunk are extracted cleanly
                    if coll["error_count"] == 0 and resp_path.is_file():
                        resp_path.unlink(missing_ok=True)
                else:
                    rec["collected_utc"] = utc_now_iso()
                    rec["error"] = str(getattr(job, "error", ""))[:400]
                    total_errors += rec["request_count"]
                    print(f"  [failed] {rec['chunk_id']} ({jn}): state={st} err={rec['error']}", flush=True)
                save_batch_state(stage_dir, state)
            else:
                still_pending.append(rec)

        elapsed = int(time.monotonic() - t0)
        print(f"[batch +{elapsed:4d}s] " + " | ".join(status_parts), flush=True)
        pending_recs = still_pending
        if pending_recs:
            time.sleep(args.poll_interval)

    elapsed_total = round(time.monotonic() - t0, 1)
    cached_now = sum(1 for it in items if is_valid_cached_image(raw_path_for(stage_dir, it)))
    print(
        f"=== Batch run finished in {elapsed_total}s | extracted={total_extracted} | errors={total_errors} | "
        f"cached={cached_now}/{len(items)} | est. cumulative spend=${state['total_est_spend_usd']:.4f} ===",
        flush=True,
    )

    # Post-process all cached items immediately
    print("Post-processing cached raw PNGs -> HD WebPs...", flush=True)
    for it in items:
        if is_valid_cached_image(raw_path_for(stage_dir, it)):
            postprocess_and_qc_item(it, stage_dir, force_reprocess=False)

    return 0 if cached_now == len(items) else 1


def cmd_qc(args: argparse.Namespace) -> int:
    """Post-process, run automated QC across all 735 items, write qc_report.json + contact sheets."""
    stage_dir = Path(args.stage_dir).resolve()
    manifest = load_or_build_manifest(stage_dir, rebuild=False)
    items = manifest["items"]
    state = load_batch_state(stage_dir)

    qc_map: dict[str, dict[str, Any]] = {}
    for idx, it in enumerate(items, 1):
        qc_map[it["key"]] = postprocess_and_qc_item(
            it, stage_dir, force_reprocess=bool(args.reprocess)
        )
        if idx % 150 == 0 or idx == len(items):
            print(f"  [qc {idx}/{len(items)}]", flush=True)

    passed = [q for q in qc_map.values() if q.get("qc_pass")]
    failed = [q for q in qc_map.values() if not q.get("qc_pass")]
    flag_counts: Counter[str] = Counter()
    for q in qc_map.values():
        for fl in q.get("qc_flags") or []:
            flag_counts[fl.split("(")[0]] += 1

    by_cat: dict[str, dict[str, Any]] = {}
    for cat in ("arts", "domains", "wards"):
        c_list = [q for q in qc_map.values() if q.get("category") == cat]
        c_pass = [q for q in c_list if q.get("qc_pass")]
        c_kb = sum(float(q.get("webp_size_kb", 0.0)) for q in c_list)
        c_con = [float(q["dynamic_contrast"]) for q in c_list if "dynamic_contrast" in q]
        c_hol = [float(q["center_hollowness"]) for q in c_list if q.get("center_hollowness") is not None]
        by_cat[cat] = {
            "total": len(c_list),
            "passed": len(c_pass),
            "failed": len(c_list) - len(c_pass),
            "pass_rate": round(len(c_pass) / max(1, len(c_list)), 4),
            "total_mb": round(c_kb / 1024.0, 2),
            "avg_kb": round(c_kb / max(1, len(c_list)), 2),
            "avg_contrast": round(sum(c_con) / max(1, len(c_con)), 1),
            "avg_ward_hollowness": round(sum(c_hol) / len(c_hol), 4) if c_hol else None,
        }

    total_webp_mb = round(sum(float(q.get("webp_size_kb", 0.0)) for q in qc_map.values()) / 1024.0, 2)
    if TRIBULATION_SOURCE_WEBP.is_file():
        total_webp_mb = round(total_webp_mb + TRIBULATION_SOURCE_WEBP.stat().st_size / (1024.0 * 1024.0), 2)

    sheets = build_all_contact_sheets(stage_dir, manifest, qc_map)

    report = {
        "schema_version": 1,
        "generated_utc": utc_now_iso(),
        "model": MODEL_ID,
        "total_items": len(items),
        "passed": len(passed),
        "failed": len(failed),
        "pass_rate": round(len(passed) / max(1, len(items)), 4),
        "total_webp_mb_incl_tribulation": total_webp_mb,
        "tracked_images_submitted": state.get("total_images_submitted", 0),
        "tracked_est_spend_usd": state.get("total_est_spend_usd", 0.0),
        "flag_counts": dict(flag_counts.most_common()),
        "by_category": by_cat,
        "failed_keys": [q["key"] for q in failed],
        "sheets": sheets,
        "items": qc_map,
    }
    report_path = stage_dir / "qc_report.json"
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print("=== Phase 4A C2 QC Summary ===")
    print(f"Pass rate  : {len(passed)}/{len(items)} ({report['pass_rate'] * 100:.2f}%) | Failed: {len(failed)}")
    for cat, stats in by_cat.items():
        extra = f" | avg_hollow={stats['avg_ward_hollowness'] * 100:.1f}%" if stats["avg_ward_hollowness"] is not None else ""
        print(
            f"  {cat:8s} : {stats['passed']}/{stats['total']} ({stats['pass_rate'] * 100:.1f}%) | "
            f"{stats['total_mb']:.2f} MB (avg {stats['avg_kb']:.1f} KB) | contrast={stats['avg_contrast']:.1f}{extra}"
        )
    print(f"Total WebP : {total_webp_mb:.2f} MB (including tribulation_strike.webp)")
    print(f"Flag counts: {dict(flag_counts.most_common())}")
    for name, rel in sheets.items():
        print(f"Sheet      : {name} -> {rel}")
    return 0


def cmd_repaint(args: argparse.Namespace) -> int:
    """Repaint ONLY QC failures (or explicit --keys) via Gemini Batch API, hard-capped at <= 10%."""
    if not args.confirm_spend:
        print("Refusing to spend without --confirm-spend.", file=sys.stderr)
        return 2

    stage_dir = Path(args.stage_dir).resolve()
    manifest = load_or_build_manifest(stage_dir, rebuild=False)
    item_by_key = {it["key"]: it for it in manifest["items"]}
    report_path = stage_dir / "qc_report.json"
    if not report_path.is_file():
        print("Missing qc_report.json — run `qc` first.", file=sys.stderr)
        return 2
    report = json.loads(report_path.read_text(encoding="utf-8"))
    qc_items = report.get("items") or {}

    if args.keys:
        target_keys = [k.strip() for k in args.keys.split(",") if k.strip()]
    else:
        target_keys = list(report.get("failed_keys") or [])

    if not target_keys:
        print("0 QC failures to repaint! Skipping API call.", flush=True)
        return 0

    max_allowed = int(math.floor(len(manifest["items"]) * REPAINT_MAX_FRACTION))
    if len(target_keys) > max_allowed:
        print(
            f"REPAINT CAP BLOCK: {len(target_keys)} failures exceeds 10% cap ({max_allowed} max). "
            "Investigate prompt/QC thresholds before repainting!",
            file=sys.stderr,
        )
        return 2

    state = load_batch_state(stage_dir)
    projected_total = int(state.get("total_images_submitted", 0)) + len(target_keys)
    projected_spend = projected_total * BATCH_COST_PER_IMAGE_USD
    if projected_spend > HARD_CAP_USD:
        print(
            f"BUDGET CAP BLOCK: repainting {len(target_keys)} items would reach ${projected_spend:.4f} > ${HARD_CAP_USD:.2f}.",
            file=sys.stderr,
        )
        return 2

    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d-%H%M%S")
    repaint_dir = stage_dir / "repaints"
    repaint_dir.mkdir(parents=True, exist_ok=True)
    jsonl_path = repaint_dir / f"repaint_{stamp}_requests.jsonl"

    lines: list[str] = []
    for key in target_keys:
        it = item_by_key[key]
        flags = (qc_items.get(key) or {}).get("qc_flags") or []
        prompt = build_repaint_prompt(it["prompt"], flags, it["kind"])
        lines.append(_build_jsonl_request_line(key, prompt, it["aspect_ratio"]))
    jsonl_path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")

    print(
        f"=== Submitting {len(target_keys)} QC failure repaint(s) via Batch API "
        f"(est. ${len(target_keys) * BATCH_COST_PER_IMAGE_USD:.4f}, cumulative=${projected_spend:.4f}) ===",
        flush=True,
    )
    client, types = make_genai_client()
    job_meta = submit_jsonl_batch_job(client, types, jsonl_path, f"ttd-vfx-repaint-{stamp}")
    rec = {
        **job_meta,
        "kind": "repaint",
        "request_count": len(target_keys),
        "item_keys": target_keys,
    }
    state["total_images_submitted"] = projected_total
    state["jobs"].append(rec)
    save_batch_state(stage_dir, state)

    jobs = poll_batch_jobs(client, [rec["job_name"]], poll_interval_sec=args.poll_interval)
    job = jobs[rec["job_name"]]
    st = _normalize_state_name(getattr(job, "state", ""))
    rec["state"] = st

    if st in ("JOB_STATE_SUCCEEDED", "JOB_STATE_PARTIALLY_SUCCEEDED"):
        resp_path = repaint_dir / f"repaint_{stamp}_responses.jsonl"
        coll = collect_batch_job_images(
            client,
            job,
            item_by_key,
            stage_dir,
            resp_path,
            overwrite_existing=True,
            archive_prev_dir=stage_dir / "raw_prev",
        )
        rec["collected_utc"] = utc_now_iso()
        rec["extracted"] = coll["extracted"]
        rec["error_count"] = coll["error_count"]
        save_batch_state(stage_dir, state)
        if coll["error_count"] == 0 and resp_path.is_file():
            resp_path.unlink(missing_ok=True)
        print(f"Repaint collected: extracted={coll['extracted']}, errors={coll['error_count']}", flush=True)
    else:
        rec["collected_utc"] = utc_now_iso()
        rec["error"] = str(getattr(job, "error", ""))[:400]
        save_batch_state(stage_dir, state)
        print(f"Repaint job failed: state={st} err={rec['error']}", file=sys.stderr)
        return 2

    # Re-run QC + sheets automatically
    qc_args = argparse.Namespace(stage_dir=str(stage_dir), reprocess=True)
    return cmd_qc(qc_args)


def _vfx_sig(recipe: dict[str, Any]) -> tuple[Any, ...]:
    beat_masks = tuple(b["mask"] for b in recipe["beats"])
    beat_rots = tuple(b["rotation_deg"] for b in recipe["beats"])
    return (
        recipe["archetype"],
        recipe["accent_hue_shift"],
        recipe["scale"],
        beat_masks,
        beat_rots,
    )


def cmd_install(args: argparse.Namespace) -> int:
    """Install all approved WebPs into assets/vfx/masks/{arts,domains,wards}/ and update vfx_recipes.json."""
    stage_dir = Path(args.stage_dir).resolve()
    manifest = load_or_build_manifest(stage_dir, rebuild=False)
    items = manifest["items"]

    # Verify every single staged WebP + reused tribulation WebP exists
    missing: list[str] = []
    for it in items:
        p = post_path_for(stage_dir, it)
        if not p.is_file() or p.stat().st_size == 0:
            missing.append(it["key"])
    if not TRIBULATION_SOURCE_WEBP.is_file():
        missing.append("reused:tribulation_strike")
    if missing:
        print(f"Cannot install: {len(missing)} missing WebP(s): {missing[:10]}", file=sys.stderr)
        return 2

    # 1. Copy all 735 generated WebPs + 1 reused tribulation WebP into assets/vfx/masks/{arts,domains,wards}/
    for sub in ("arts", "domains", "wards"):
        (MASKS_INSTALL_ROOT / sub).mkdir(parents=True, exist_ok=True)

    art_res_by_id: dict[str, str] = {}
    domain_res_by_id: dict[str, str] = {}
    ward_res_by_id: dict[str, str] = {}

    total_bytes = 0
    for it in items:
        src = post_path_for(stage_dir, it)
        dst = REPO_ROOT / it["install_rel"]
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        total_bytes += dst.stat().st_size
        if it["category"] == "arts":
            art_res_by_id[it["source_id"]] = it["res_path"]
        elif it["category"] == "domains":
            domain_res_by_id[it["source_id"]] = it["res_path"]
        elif it["category"] == "wards":
            ward_res_by_id[it["source_id"]] = it["res_path"]

    trib_dst = REPO_ROOT / "assets" / "vfx" / "masks" / "domains" / "tribulation_strike.webp"
    shutil.copy2(TRIBULATION_SOURCE_WEBP, trib_dst)
    total_bytes += trib_dst.stat().st_size
    trib_res = "res://assets/vfx/masks/domains/tribulation_strike.webp"

    # 2. Update assets/data/vfx_recipes.json preserving schema_version: 1 and all invariants
    vfx_path = DATA_DIR / "vfx_recipes.json"
    vfx_doc = json.loads(vfx_path.read_text(encoding="utf-8"))
    assert int(vfx_doc.get("schema_version", 0)) == 1
    assert len(vfx_doc.get("arts", {})) == 634
    assert len(vfx_doc.get("wards", {})) == 44

    arts_updated = 0
    domains_updated = 0
    for aid, recipe in vfx_doc["arts"].items():
        art_mask = art_res_by_id[aid]
        primary_set = False
        for beat in recipe.get("beats", []):
            kind = beat.get("kind")
            if kind in ("strike", "travel"):
                beat["mask"] = art_mask
                primary_set = True
        assert primary_set, f"Art {aid} had no strike/travel beat!"
        arts_updated += 1

        if int(recipe.get("tier", 0)) == 3:
            dom_mask = domain_res_by_id[aid]
            recipe["domain_mask"] = dom_mask
            dom_beat_set = False
            for beat in recipe.get("beats", []):
                if beat.get("kind") == "domain_wash":
                    beat["mask"] = dom_mask
                    dom_beat_set = True
            assert dom_beat_set, f"Tier-3 art {aid} had no domain_wash beat!"
            domains_updated += 1

    wards_updated = 0
    for wid, wrec in vfx_doc["wards"].items():
        wrec["mask"] = ward_res_by_id[wid]
        wards_updated += 1

    trib_rec = vfx_doc["special"]["tribulation_strike"]
    trib_rec["domain_mask"] = trib_res
    for beat in trib_rec.get("beats", []):
        if beat.get("kind") == "domain_wash":
            beat["mask"] = trib_res

    # 3. Validate every path on disk & zero intra-group duplicate VFX signatures
    def _assert_res_exists(res_path: str, owner: str) -> None:
        assert res_path.startswith("res://"), f"Bad res path for {owner}: {res_path}"
        disk = REPO_ROOT / res_path[len("res://") :]
        assert disk.is_file() and disk.stat().st_size > 0, f"Missing disk file for {owner}: {disk}"

    group_sigs: dict[str, dict[tuple[Any, ...], str]] = defaultdict(dict)
    for aid, recipe in vfx_doc["arts"].items():
        if recipe.get("domain_mask"):
            _assert_res_exists(recipe["domain_mask"], f"{aid}.domain_mask")
        for bi, beat in enumerate(recipe["beats"]):
            assert int(beat["duration_ms"]) >= 120, f"{aid}.beats[{bi}] < 120ms"
            _assert_res_exists(beat["mask"], f"{aid}.beats[{bi}]")
        grp = str(recipe.get("group", ""))
        sig = _vfx_sig(recipe)
        assert sig not in group_sigs[grp], f"Duplicate VFX sig in group {grp!r}: {aid} vs {group_sigs[grp][sig]}"
        group_sigs[grp][sig] = aid

    for wid, wrec in vfx_doc["wards"].items():
        _assert_res_exists(wrec["mask"], f"ward.{wid}")

    for skey, srec in vfx_doc["special"].items():
        if srec.get("domain_mask"):
            _assert_res_exists(srec["domain_mask"], f"special.{skey}.domain_mask")
        for bi, beat in enumerate(srec["beats"]):
            _assert_res_exists(beat["mask"], f"special.{skey}.beats[{bi}]")

    vfx_path.write_text(json.dumps(vfx_doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")

    # Compute total size across all of assets/vfx/masks/ (arts + domains + wards + base)
    all_masks_bytes = sum(
        p.stat().st_size for p in MASKS_INSTALL_ROOT.rglob("*.webp") if p.is_file()
    )
    all_masks_count = sum(1 for p in MASKS_INSTALL_ROOT.rglob("*.webp") if p.is_file())

    print("=== Phase 4A C2 Install Complete ===")
    print(f"Installed C2 masks : {arts_updated} arts + {domains_updated} T3 domains + 1 tribulation + {wards_updated} wards = {arts_updated + domains_updated + 1 + wards_updated}")
    print(f"C2 disk size       : {total_bytes / (1024 * 1024):.2f} MB")
    print(f"All assets/vfx/masks/*.webp : {all_masks_count} files, {all_masks_bytes / (1024 * 1024):.2f} MB")
    print(f"Updated            : {vfx_path.relative_to(REPO_ROOT).as_posix()} (schema_version=1, 0 intra-group dupes, 100% paths verified)")
    return 0


def build_arg_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="Phase 4A C2 HD Combat VFX Mask Batch Generator")
    p.add_argument(
        "--stage-dir",
        default=str(DEFAULT_STAGE_DIR),
        help="Gitignored staging directory (default: build/vfx-sfx-staging/c2-batch)",
    )
    sub = p.add_subparsers(dest="cmd", required=True)

    sub.add_parser("plan", help="Build manifest & print exact counts and cost estimates (0 API calls)")

    p_probe = sub.add_parser("probe", help="Run 2-item Batch API smoke test on gemini-nano-banana-2.1")
    p_probe.add_argument("--poll-interval", type=int, default=12)

    p_run = sub.add_parser("run", help="Submit chunked Gemini Batch API jobs for uncached items")
    p_run.add_argument("--confirm-spend", action="store_true", help="Required flag to authorize API spend")
    p_run.add_argument("--chunk-size", type=int, default=150, help="Requests per Batch API JSONL chunk (default: 150)")
    p_run.add_argument("--poll-interval", type=int, default=20, help="Polling interval in seconds (default: 20)")

    p_qc = sub.add_parser("qc", help="Post-process raw PNGs, compute QC metrics, and render contact sheets")
    p_qc.add_argument("--reprocess", action="store_true", help="Force re-encoding all WebPs from cached raw PNGs")

    p_rep = sub.add_parser("repaint", help="Retry ONLY QC failures via Batch API (hard cap <= 10%%)")
    p_rep.add_argument("--confirm-spend", action="store_true", help="Required flag to authorize API spend")
    p_rep.add_argument("--keys", default="", help="Optional comma-separated manifest keys to repaint instead of qc_report failures")
    p_rep.add_argument("--poll-interval", type=int, default=15)

    sub.add_parser("install", help="Copy approved WebPs into assets/vfx/masks/ and update assets/data/vfx_recipes.json")
    return p


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")

    parser = build_arg_parser()
    args = parser.parse_args()

    dispatch = {
        "plan": cmd_plan,
        "probe": cmd_probe,
        "run": cmd_run,
        "qc": cmd_qc,
        "repaint": cmd_repaint,
        "install": cmd_install,
    }
    return dispatch[args.cmd](args)


if __name__ == "__main__":
    raise SystemExit(main())
