#!/usr/bin/env python3
"""Build deterministic starter VFX & SFX recipe tables for 100% of live combat arts and wards.

Reads:
  - assets/data/combat_library.json
  - assets/data/items_cong_phap.json
  - assets/data/items_named.json

Writes:
  - assets/data/vfx_recipes.json (schema_version: 1)
  - assets/data/sfx_recipes.json (schema_version: 1)

Enforces:
  - 100% coverage of all live art IDs and ward IDs in combat_library.json
  - Every referenced res:// mask path exists under assets/vfx/masks/base/*.webp
  - Strict 4-Tier Spectacle Ladder choreography bounds (Tier 0..3)
  - Zero duplicate VFX or SFX recipes within any scripture group (including ungrouped arts)
"""

from __future__ import annotations

import hashlib
import json
import re
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any, Dict, List, Sequence, Tuple

REPO_ROOT = Path(__file__).resolve().parents[3]
DATA_DIR = REPO_ROOT / "assets" / "data"
MASK_DIR = REPO_ROOT / "assets" / "vfx" / "masks" / "base"
MASK_RES_PREFIX = "res://assets/vfx/masks/base/"

ARCHETYPES: List[str] = [
    "single_slash",
    "cross_x_cleave",
    "crescent_wave",
    "triple_flurry",
    "spear_pierce",
    "sword_rain_barrage",
    "giant_descending_blade",
    "palm_imprint_slam",
    "chain_bind_pull",
    "lightning_pillar",
    "chain_lightning_fork",
    "phoenix_sweep",
    "tidal_surge",
    "ice_lance_shatter",
    "vine_snare_bloom",
    "meteor_stone_drop",
    "gale_vortex",
    "eclipse_shadow_tear",
    "starlight_constellation_drop",
    "bagua_array_lock",
    "calligraphy_talisman_stamp",
    "guqin_acoustic_ripples",
    "bell_shockwave_toll",
    "soul_lantern_drain",
    "blood_lotus_burst",
    "spirit_beast_swoop",
    "insect_swarm_cloud",
    "mirror_reflect_prism",
]

VALID_BEAT_KINDS = {
    "cast_sigil",
    "travel",
    "strike",
    "impact",
    "afterglow",
    "domain_wash",
    "cutin",
    "qi_spark",
}

VALID_SHADERS = {
    "uv_sweep",
    "ink_dissolve",
    "domain_wash",
    "portrait_juice",
}

# Maps normalized combat element -> panoramic 512x256 Tier-3 domain mask filename
DOMAIN_MASK_BY_ELEMENT: Dict[str, str] = {
    "fire": "domain_fire.webp",
    "water": "domain_water.webp",
    "wood": "domain_wood.webp",
    "metal": "domain_metal.webp",
    "earth": "domain_earth.webp",
    "wind": "domain_wind.webp",
    "thunder": "domain_lightning.webp",
    "ice": "domain_ice.webp",
    "chaos": "domain_chaos.webp",
    "soul": "domain_soul.webp",
    "phys": "domain_phys.webp",
    "tribulation": "domain_tribulation.webp",
}

# Palette v2 element hues (aligned with RosewoodTheme.ELEMENT_HUES)
ELEMENT_COLOR_HEX: Dict[str, str] = {
    "fire": "#FF7A1A",
    "water": "#3B7BE8",
    "wood": "#22B07A",
    "metal": "#E8EEF5",
    "earth": "#B47A40",
    "wind": "#B5F5E0",
    "thunder": "#B060FF",
    "ice": "#C8F8FF",
    "chaos": "#C02CA8",
    "soul": "#A98BFF",
    "phys": "#E6D2A8",
}

# Archetypes whose primary motion reads as a projectile/traveling wave vs stationary stamp/slash
TRAVEL_ARCHETYPES = {
    "crescent_wave",
    "spear_pierce",
    "sword_rain_barrage",
    "chain_bind_pull",
    "chain_lightning_fork",
    "phoenix_sweep",
    "tidal_surge",
    "ice_lance_shatter",
    "meteor_stone_drop",
    "spirit_beast_swoop",
    "insect_swarm_cloud",
    "guqin_acoustic_ripples",
}

# Archetypes that dissolve/bloom rather than UV-sweep
INK_BLOOM_ARCHETYPES = {
    "palm_imprint_slam",
    "vine_snare_bloom",
    "bagua_array_lock",
    "calligraphy_talisman_stamp",
    "bell_shockwave_toll",
    "soul_lantern_drain",
    "blood_lotus_burst",
    "mirror_reflect_prism",
    "starlight_constellation_drop",
}

# Element -> thematic secondary archetypes for intra-group semantic differentiation
ELEMENT_FALLBACK_ARCHETYPES: Dict[str, List[str]] = {
    "fire": ["phoenix_sweep", "crescent_wave", "meteor_stone_drop", "blood_lotus_burst", "single_slash"],
    "water": ["tidal_surge", "crescent_wave", "mirror_reflect_prism", "guqin_acoustic_ripples", "chain_bind_pull"],
    "wood": ["vine_snare_bloom", "blood_lotus_burst", "insect_swarm_cloud", "spear_pierce", "calligraphy_talisman_stamp"],
    "metal": ["single_slash", "triple_flurry", "sword_rain_barrage", "giant_descending_blade", "spear_pierce", "cross_x_cleave"],
    "earth": ["meteor_stone_drop", "palm_imprint_slam", "bell_shockwave_toll", "bagua_array_lock", "giant_descending_blade"],
    "wind": ["gale_vortex", "crescent_wave", "triple_flurry", "spirit_beast_swoop", "single_slash"],
    "thunder": ["lightning_pillar", "chain_lightning_fork", "spear_pierce", "starlight_constellation_drop", "cross_x_cleave"],
    "ice": ["ice_lance_shatter", "mirror_reflect_prism", "sword_rain_barrage", "crescent_wave", "starlight_constellation_drop"],
    "chaos": ["eclipse_shadow_tear", "mirror_reflect_prism", "bagua_array_lock", "soul_lantern_drain", "gale_vortex"],
    "soul": ["soul_lantern_drain", "guqin_acoustic_ripples", "bell_shockwave_toll", "calligraphy_talisman_stamp", "eclipse_shadow_tear"],
    "phys": ["single_slash", "palm_imprint_slam", "cross_x_cleave", "spear_pierce", "triple_flurry", "crescent_wave"],
}

# SFX stem catalogues
ARCHETYPE_CAST_STEM: Dict[str, str] = {
    "single_slash": "combat/cast/blade_draw",
    "cross_x_cleave": "combat/cast/heavy_swing",
    "crescent_wave": "combat/cast/sword_whip",
    "triple_flurry": "combat/cast/blade_draw",
    "spear_pierce": "combat/cast/spear_thrust",
    "sword_rain_barrage": "combat/cast/sword_whip",
    "giant_descending_blade": "combat/cast/heavy_swing",
    "palm_imprint_slam": "combat/cast/palm_gather",
    "chain_bind_pull": "combat/cast/chain_rattle",
    "lightning_pillar": "combat/cast/qi_channel",
    "chain_lightning_fork": "combat/cast/qi_channel",
    "phoenix_sweep": "combat/cast/beast_cry",
    "tidal_surge": "combat/cast/qi_channel",
    "ice_lance_shatter": "combat/cast/qi_channel",
    "vine_snare_bloom": "combat/cast/qi_channel",
    "meteor_stone_drop": "combat/cast/heavy_swing",
    "gale_vortex": "combat/cast/sword_whip",
    "eclipse_shadow_tear": "combat/cast/soul_whisper",
    "starlight_constellation_drop": "combat/cast/array_hum",
    "bagua_array_lock": "combat/cast/array_hum",
    "calligraphy_talisman_stamp": "combat/cast/talisman_snap",
    "guqin_acoustic_ripples": "combat/cast/guqin_pluck",
    "bell_shockwave_toll": "combat/cast/bell_charge",
    "soul_lantern_drain": "combat/cast/soul_whisper",
    "blood_lotus_burst": "combat/cast/palm_gather",
    "spirit_beast_swoop": "combat/cast/beast_cry",
    "insect_swarm_cloud": "combat/cast/swarm_buzz",
    "mirror_reflect_prism": "combat/cast/array_hum",
}

ARCHETYPE_IMPACT_STEM: Dict[str, str] = {
    "single_slash": "combat/impact/slash_cut",
    "cross_x_cleave": "combat/impact/heavy_cleave",
    "crescent_wave": "combat/impact/slash_cut",
    "triple_flurry": "combat/impact/slash_cut",
    "spear_pierce": "combat/impact/pierce_stab",
    "sword_rain_barrage": "combat/impact/pierce_stab",
    "giant_descending_blade": "combat/impact/heavy_cleave",
    "palm_imprint_slam": "combat/impact/palm_thud",
    "chain_bind_pull": "combat/impact/chain_clank",
    "lightning_pillar": "combat/impact/lightning_crack",
    "chain_lightning_fork": "combat/impact/lightning_crack",
    "phoenix_sweep": "combat/impact/fire_burst",
    "tidal_surge": "combat/impact/water_splash",
    "ice_lance_shatter": "combat/impact/ice_shatter",
    "vine_snare_bloom": "combat/impact/seal_thump",
    "meteor_stone_drop": "combat/impact/stone_crush",
    "gale_vortex": "combat/impact/slash_cut",
    "eclipse_shadow_tear": "combat/impact/soul_rend",
    "starlight_constellation_drop": "combat/impact/prism_chime",
    "bagua_array_lock": "combat/impact/seal_thump",
    "calligraphy_talisman_stamp": "combat/impact/seal_thump",
    "guqin_acoustic_ripples": "combat/impact/guqin_chord",
    "bell_shockwave_toll": "combat/impact/bell_toll",
    "soul_lantern_drain": "combat/impact/soul_rend",
    "blood_lotus_burst": "combat/impact/blood_burst",
    "spirit_beast_swoop": "combat/impact/heavy_cleave",
    "insect_swarm_cloud": "combat/impact/blood_burst",
    "mirror_reflect_prism": "combat/impact/prism_chime",
}

ELEMENT_STEMS: Dict[str, Tuple[str, str]] = {
    "fire": ("combat/elem/fire_whoosh", "combat/elem/fire_flare"),
    "water": ("combat/elem/water_surge", "combat/elem/water_whip"),
    "wood": ("combat/elem/wood_rustle", "combat/elem/wood_bloom"),
    "metal": ("combat/elem/metal_ring", "combat/elem/metal_shing"),
    "earth": ("combat/elem/earth_rumble", "combat/elem/earth_crack"),
    "wind": ("combat/elem/wind_gust", "combat/elem/wind_shear"),
    "thunder": ("combat/elem/lightning_crackle", "combat/elem/lightning_arc"),
    "ice": ("combat/elem/ice_chime", "combat/elem/ice_freeze"),
    "chaos": ("combat/elem/chaos_warp", "combat/elem/soul_wail"),
    "soul": ("combat/elem/soul_wail", "combat/elem/chaos_warp"),
    "phys": ("combat/elem/phys_whoosh", "combat/elem/metal_ring"),
}

ELEMENT_RESONANCE_STEM: Dict[str, str] = {
    "fire": "combat/resonance/phoenix_cry",
    "water": "combat/resonance/jade_chime",
    "wood": "combat/resonance/jade_chime",
    "metal": "combat/resonance/sword_hum",
    "earth": "combat/resonance/earth_tremor",
    "wind": "combat/resonance/wind_howl",
    "thunder": "combat/resonance/thunder_roll",
    "ice": "combat/resonance/frost_echo",
    "chaos": "combat/resonance/void_drone",
    "soul": "combat/resonance/soul_bell",
    "phys": "combat/resonance/bronze_gong",
}

ALT_CAST_STEMS = [
    "combat/cast/blade_draw",
    "combat/cast/sword_whip",
    "combat/cast/heavy_swing",
    "combat/cast/palm_gather",
    "combat/cast/qi_channel",
    "combat/cast/seal_stamp",
    "combat/cast/talisman_snap",
    "combat/cast/array_hum",
    "combat/cast/spear_thrust",
]

ALT_IMPACT_STEMS = [
    "combat/impact/slash_cut",
    "combat/impact/heavy_cleave",
    "combat/impact/pierce_stab",
    "combat/impact/palm_thud",
    "combat/impact/seal_thump",
    "combat/impact/stone_crush",
    "combat/impact/prism_chime",
    "combat/impact/bell_toll",
]


def _hash_u32(key: str) -> int:
    return int.from_bytes(hashlib.sha256(key.encode("utf-8")).digest()[:4], "big")


def _mask_res(name: str) -> str:
    return f"{MASK_RES_PREFIX}{name}"


def _grade_to_tier(grade: int) -> int:
    if grade >= 4:
        return 3
    if grade == 3:
        return 2
    if grade >= 1:
        return 1
    return 0


def _normalize_element(art: Dict[str, Any]) -> str:
    raw = str(art.get("element", "")).strip().lower()
    if raw == "dark":
        return "chaos"
    if raw in DOMAIN_MASK_BY_ELEMENT and raw != "tribulation":
        return raw

    tags = {str(t).lower() for t in art.get("tags", [])}
    text = f"{art.get('id', '')} {art.get('name', '')} {art.get('group', '')}".lower()

    if "soul" in tags or float(art.get("soul_pct", 0) or 0) > 0 or float(art.get("soul_part", 0) or 0) > 0:
        return "soul"
    if any(k in tags for k in ("chaos", "dark", "am", "eclipse", "void")) or "eclipse" in text or "chaos" in text:
        return "chaos"
    if "lightning" in tags or "thunder" in tags or "loi" in tags:
        return "thunder"
    if "ice" in tags or "cold" in tags or "frost" in tags:
        return "ice"
    if "fire" in tags or "flame" in tags:
        return "fire"
    if "water" in tags:
        return "water"
    if "wood" in tags or "poison" in tags:
        return "wood"
    if "metal" in tags:
        return "metal"
    if "earth" in tags:
        return "earth"
    if "wind" in tags:
        return "wind"
    if any(w in text for w in ("soul", "ghost", "spirit", "wraith", "mourning", "lantern", "dirge")):
        return "soul"
    return "phys"


def _score_archetypes(art: Dict[str, Any], element: str, tier: int) -> List[str]:
    """Return all 28 archetypes ranked semantically for this art."""
    aid = str(art.get("id", "")).lower()
    name = str(art.get("name", "")).lower()
    rule = str(art.get("rule", "")).lower()
    group = str(art.get("group", "")).lower()
    tags = {str(t).lower() for t in art.get("tags", [])}
    effects = [str(e).lower() for e in art.get("effects", [])]
    text = f"{aid} {name} {group}"
    full_text = f"{text} {rule} {' '.join(effects)}"
    cd = float(art.get("cooldown", 3.0) or 3.0)
    c_art = float(art.get("c_art", 1.5) or 1.5)
    hp_cost = float(art.get("hp_cost", 0.0) or 0.0)
    steps = art.get("steps") or []
    split = art.get("split")

    scores: Dict[str, float] = {a: 0.0 for a in ARCHETYPES}

    def boost(arch: str, pts: float) -> None:
        scores[arch] += pts

    def has_word(haystack: str, words: Sequence[str]) -> bool:
        for w in words:
            if re.search(rf"(?<![a-z]){re.escape(w)}", haystack):
                return True
        return False

    # 1. Explicit musical / acoustic motifs
    if "song" in tags or has_word(text, ("guqin", "zither", "lute", "chord", "flute", "song", "verse", "dirge", "lullaby", "shao", "tune", "string", "pluck", "pipa")):
        boost("guqin_acoustic_ripples", 12.0)
    if "bell" in tags or has_word(text, ("bell", "gong", "toll", "peal", "drum", "chime", "knell")):
        boost("bell_shockwave_toll", 13.0)

    # 2. Talisman / calligraphy / seal / formation / mirror
    if "talisman" in tags or has_word(text, ("talisman", "ink", "writ", "brush", "ledger", "scroll", "script", "verdict", "edict", "tally", "charter")):
        boost("calligraphy_talisman_stamp", 12.0)
    if "seal" in tags:
        boost("calligraphy_talisman_stamp", 5.5)
        boost("bagua_array_lock", 4.5)
    if "formation" in tags or has_word(text, ("bagua", "array", "formation", "armillary", "compass", "trigram", "cage", "chess", "board", "sanctum", "gate")):
        boost("bagua_array_lock", 12.0)
    if has_word(text, ("mirror", "reflect", "prism", "glass", "refract", "afterimage", "phantom", "illusion", "echo")):
        boost("mirror_reflect_prism", 11.0)

    # 3. Companions, beasts, insects, soul, blood
    if has_word(text, ("beast", "tiger", "wolf", "crane", "hawk", "dragon", "bear", "ape", "leopard", "claw", "fang", "talon", "swoop", "pounce", "roar", "serpent", "cobra")):
        boost("spirit_beast_swoop", 11.5)
    if has_word(text, ("insect", "swarm", "locust", "wasp", "moth", "cicada", "centipede", "beetle", "spider", "ant", "gu-", "silkworm", "hive")):
        boost("insect_swarm_cloud", 13.0)
    if "soul" in tags or element == "soul" or has_word(text, ("soul", "lantern", "ghost", "wraith", "spirit", "mourning", "effigy", "wick", "drain", "haunt", "shroud")):
        boost("soul_lantern_drain", 10.5)
    if hp_cost > 0 or has_word(text, ("blood", "lotus", "crimson", "scarlet", "red-bean", "bleed", "artery", "vein", "blossom", "petal")):
        boost("blood_lotus_burst", 10.5)

    # 4. Celestial & shadow/eclipse
    if has_word(text, ("star", "constellation", "dipper", "celestial", "comet", "astral", "astron", "zenith", "firmament", "sky")):
        boost("starlight_constellation_drop", 11.5)
    if "eclipse" in tags or element == "chaos" or has_word(text, ("eclipse", "shadow", "umbral", "penumbra", "void", "dark", "chaos", "rift", "abyss", "night", "hollow")):
        boost("eclipse_shadow_tear", 11.0)

    # 5. Chains / binding / vines
    if has_word(text, ("chain", "bind", "hook", "tether", "whip", "shackle", "rope", "snare", "noose", "lasso", "pull", "thread", "silk", "web")):
        boost("chain_bind_pull", 11.0)
    if "poison" in tags or element == "wood" or has_word(text, ("vine", "thorn", "branch", "root", "banyan", "bark", "wood", "bamboo", "orchid", "willow", "moss", "sprout", "bloom", "pine")):
        boost("vine_snare_bloom", 8.5)

    # 6. Elemental signature archetypes
    if element == "thunder" or "lightning" in tags or has_word(text, ("thunder", "lightning", "bolt", "storm", "arc", "spark")):
        if cd >= 4.5 or "heavy" in tags or tier >= 2:
            boost("lightning_pillar", 11.5)
            boost("chain_lightning_fork", 8.0)
        else:
            boost("chain_lightning_fork", 11.5)
            boost("lightning_pillar", 8.0)
    if element == "fire" or "fire" in tags or has_word(text, ("phoenix", "flame", "fire", "cinder", "ember", "inferno", "blaze", "scorch", "burn", "ash", "hearth", "sun", "furnace")):
        boost("phoenix_sweep", 10.5)
    if element == "water" or "water" in tags or has_word(text, ("tide", "wave", "surge", "flood", "river", "sea", "rain", "mist", "dew", "spring", "well", "foam", "wake", "undertow", "waterfall")):
        boost("tidal_surge", 10.0)
    if element == "ice" or "cold" in tags or has_word(text, ("ice", "frost", "glacier", "snow", "winter", "freeze", "hail", "chill", "hoarfrost", "icicle")):
        boost("ice_lance_shatter", 11.5)
    if element == "earth" or "earth" in tags or has_word(text, ("meteor", "boulder", "mountain", "stone", "rock", "bedrock", "crag", "quake", "earth", "anvil", "anchor", "cliff", "peak", "ironwall")):
        boost("meteor_stone_drop", 10.0)
    if element == "wind" or "wind" in tags or has_word(text, ("gale", "wind", "cyclone", "vortex", "tempest", "breeze", "gust", "whirl", "cloud", "zephyr", "typhoon")):
        boost("gale_vortex", 11.0)

    # 7. Martial weapon & strike styles
    if "palm" in tags or "body" in tags or has_word(text, ("palm", "fist", "punch", "slam", "stance", "elbow", "shoulder", "bone", "hand", "finger", "grip", "stomp", "kick")):
        boost("palm_imprint_slam", 10.5)
    if has_word(text, ("spear", "lance", "pierce", "thrust", "needle", "pin", "dart", "arrow", "shot", "skewer", "sting", "awl", "chisel", "spike", "bolt")):
        boost("spear_pierce", 10.5)
    if "sword" in tags or has_word(text, ("sword", "saber", "sabre", "blade", "edge", "cut", "slash", "cleave", "slice", "chop")):
        if len(steps) >= 3 or has_word(full_text, ("rain", "thousand", "hundred", "myriad", "barrage", "volley", "swarm of", "four cuts", "five cuts")):
            boost("sword_rain_barrage", 12.5)
        if tier >= 2 or "heavy" in tags or cd >= 6.0 or c_art >= 3.2 or has_word(text, ("giant", "great", "heaven", "descending", "mountain", "splitting", "judgment")):
            boost("giant_descending_blade", 10.0)
        if split or has_word(text, ("cross", "twin", "double", "cleave", "shear", "split", "sever", "bisect")):
            boost("cross_x_cleave", 10.5)
        if "quick" in tags or len(steps) == 2 or has_word(text, ("triple", "flurry", "rapid", "quick", "chain-sword", "three", "draw", "flick")):
            boost("triple_flurry", 9.8)
        if has_word(text, ("crescent", "arc", "sweep", "broad", "fan", "saber", "sabre", "moon", "sleeve")):
            boost("crescent_wave", 9.8)
        boost("single_slash", 8.2)

    # Secondary structural cues from tags/effects
    if "heal" in tags or float(art.get("c_heal", 0) or 0) > 0 or "cleanse" in tags:
        boost("blood_lotus_burst", 3.5)
        boost("vine_snare_bloom", 3.0)
        boost("guqin_acoustic_ripples", 2.5)
    if "ward" in tags or "stance" in tags or art.get("guards"):
        boost("bagua_array_lock", 3.5)
        boost("mirror_reflect_prism", 3.0)
        boost("bell_shockwave_toll", 2.5)
    if "curse" in tags or art.get("debuff"):
        boost("soul_lantern_drain", 2.5)
        boost("calligraphy_talisman_stamp", 2.0)

    # Element preference gentle tie-breaker
    for rank, arch in enumerate(ELEMENT_FALLBACK_ARCHETYPES.get(element, ["single_slash"])):
        boost(arch, 2.5 - rank * 0.35)

    # Deterministic micro tie-breaker from art ID so ranking is total & stable
    ranked = sorted(
        ARCHETYPES,
        key=lambda a: (-scores[a], _hash_u32(f"{aid}:{a}")),
    )
    return ranked


def _build_vfx_beats(
    tier: int,
    archetype: str,
    element: str,
    domain_mask: str,
    duration_ms: int,
    base_scale: float,
    rotation_deg: float,
    secondary_mask: str,
) -> List[Dict[str, Any]]:
    primary_mask = _mask_res(f"{archetype}.webp")
    primary_shader = "ink_dissolve" if archetype in INK_BLOOM_ARCHETYPES else "uv_sweep"
    primary_kind = "travel" if (tier == 1 and archetype in TRAVEL_ARCHETYPES) else "strike"

    if tier == 0:
        # Tier 0 (250-350 ms): 2 beats (strike + crisp impact)
        d0 = max(140, int(duration_ms * 0.62))
        d1 = max(120, duration_ms - int(duration_ms * 0.38))
        delay1 = max(80, duration_ms - d1)
        return [
            {
                "delay_ms": 0,
                "duration_ms": d0,
                "kind": "strike",
                "shader": primary_shader,
                "mask": primary_mask,
                "scale": round(base_scale, 2),
                "rotation_deg": round(rotation_deg, 1),
                "intensity": 0.95,
            },
            {
                "delay_ms": delay1,
                "duration_ms": d1,
                "kind": "impact",
                "shader": "ink_dissolve",
                "mask": secondary_mask,
                "scale": round(base_scale * 0.82, 2),
                "rotation_deg": round(-rotation_deg * 0.5, 1),
                "intensity": 0.85,
            },
        ]

    if tier == 1:
        # Tier 1 (350-500 ms): 3 beats (cast_sigil + strike/travel + impact)
        d_sig = 150
        d_atk = max(180, int(duration_ms * 0.52))
        d_imp = max(130, int(duration_ms * 0.34))
        delay_atk = 70
        delay_imp = max(160, duration_ms - d_imp)
        return [
            {
                "delay_ms": 0,
                "duration_ms": d_sig,
                "kind": "cast_sigil",
                "shader": "ink_dissolve",
                "mask": _mask_res("cast_sigil_01.webp"),
                "scale": round(base_scale * 0.85, 2),
                "rotation_deg": round(rotation_deg * 0.4, 1),
                "intensity": 0.85,
            },
            {
                "delay_ms": delay_atk,
                "duration_ms": d_atk,
                "kind": primary_kind,
                "shader": primary_shader,
                "mask": primary_mask,
                "scale": round(base_scale, 2),
                "rotation_deg": round(rotation_deg, 1),
                "intensity": 1.05,
            },
            {
                "delay_ms": delay_imp,
                "duration_ms": d_imp,
                "kind": "impact",
                "shader": "ink_dissolve",
                "mask": secondary_mask,
                "scale": round(base_scale * 0.92, 2),
                "rotation_deg": round(-rotation_deg * 0.6, 1),
                "intensity": 0.95,
            },
        ]

    if tier == 2:
        # Tier 2 (500-750 ms): 4 beats (qi_spark + cast_sigil + strike + afterglow)
        d_spark = 150
        d_sig = 200
        d_atk = max(240, int(duration_ms * 0.46))
        d_after = max(200, int(duration_ms * 0.38))
        delay_sig = 60
        delay_atk = 150
        delay_after = max(260, duration_ms - d_after)
        return [
            {
                "delay_ms": 0,
                "duration_ms": d_spark,
                "kind": "qi_spark",
                "shader": "portrait_juice",
                "mask": _mask_res("impact_burst_01.webp"),
                "scale": round(base_scale * 0.75, 2),
                "rotation_deg": round(rotation_deg * 0.25, 1),
                "intensity": 0.9,
            },
            {
                "delay_ms": delay_sig,
                "duration_ms": d_sig,
                "kind": "cast_sigil",
                "shader": "ink_dissolve",
                "mask": _mask_res("cast_sigil_01.webp"),
                "scale": round(base_scale * 1.0, 2),
                "rotation_deg": round(-rotation_deg * 0.5, 1),
                "intensity": 1.0,
            },
            {
                "delay_ms": delay_atk,
                "duration_ms": d_atk,
                "kind": "strike",
                "shader": primary_shader,
                "mask": primary_mask,
                "scale": round(base_scale * 1.12, 2),
                "rotation_deg": round(rotation_deg, 1),
                "intensity": 1.18,
            },
            {
                "delay_ms": delay_after,
                "duration_ms": d_after,
                "kind": "afterglow",
                "shader": "ink_dissolve",
                "mask": secondary_mask,
                "scale": round(base_scale * 1.05, 2),
                "rotation_deg": round(-rotation_deg * 0.75, 1),
                "intensity": 0.82,
            },
        ]

    # Tier 3 (750-1100 ms): 5 beats (domain_wash + cutin + cast_sigil + strike + impact)
    d_dom = duration_ms
    d_cut = min(360, int(duration_ms * 0.36))
    d_sig = 240
    d_atk = max(320, int(duration_ms * 0.42))
    d_imp = max(220, int(duration_ms * 0.28))
    delay_cut = 40
    delay_sig = 140
    delay_atk = 280
    delay_imp = max(460, duration_ms - d_imp)
    return [
        {
            "delay_ms": 0,
            "duration_ms": d_dom,
            "kind": "domain_wash",
            "shader": "domain_wash",
            "mask": domain_mask,
            "scale": 1.0,
            "rotation_deg": 0.0,
            "intensity": 1.25,
        },
        {
            "delay_ms": delay_cut,
            "duration_ms": d_cut,
            "kind": "cutin",
            "shader": "portrait_juice",
            "mask": _mask_res("cast_sigil_01.webp"),
            "scale": round(base_scale * 1.15, 2),
            "rotation_deg": round(rotation_deg * 0.2, 1),
            "intensity": 1.15,
        },
        {
            "delay_ms": delay_sig,
            "duration_ms": d_sig,
            "kind": "cast_sigil",
            "shader": "ink_dissolve",
            "mask": _mask_res("bagua_array_lock.webp" if element in ("chaos", "soul", "earth", "metal") else "cast_sigil_01.webp"),
            "scale": round(base_scale * 1.1, 2),
            "rotation_deg": round(-rotation_deg * 0.6, 1),
            "intensity": 1.12,
        },
        {
            "delay_ms": delay_atk,
            "duration_ms": d_atk,
            "kind": "strike",
            "shader": primary_shader,
            "mask": primary_mask,
            "scale": round(base_scale * 1.26, 2),
            "rotation_deg": round(rotation_deg, 1),
            "intensity": 1.35,
        },
        {
            "delay_ms": delay_imp,
            "duration_ms": d_imp,
            "kind": "impact",
            "shader": "ink_dissolve",
            "mask": secondary_mask,
            "scale": round(base_scale * 1.22, 2),
            "rotation_deg": round(-rotation_deg * 0.85, 1),
            "intensity": 1.3,
        },
    ]


def _vfx_sig(recipe: Dict[str, Any]) -> Tuple[Any, ...]:
    beat_masks = tuple(b["mask"] for b in recipe["beats"])
    beat_rots = tuple(b["rotation_deg"] for b in recipe["beats"])
    return (
        recipe["archetype"],
        recipe["accent_hue_shift"],
        recipe["scale"],
        beat_masks,
        beat_rots,
    )


def _sfx_sig(recipe: Dict[str, Any]) -> Tuple[Any, ...]:
    stems = tuple(layer["stem"] for layer in recipe["layers"])
    pitches = tuple(layer["pitch_scale"] for layer in recipe["layers"])
    delays = tuple(layer["delay_ms"] for layer in recipe["layers"])
    return (stems, pitches, delays)


def _build_sfx_layers(
    aid: str,
    tier: int,
    element: str,
    archetype: str,
    cd: float,
    h_val: int,
    attempt: int,
) -> List[Dict[str, Any]]:
    cast_stem = ARCHETYPE_CAST_STEM[archetype]
    impact_stem = ARCHETYPE_IMPACT_STEM[archetype]
    elem_pair = ELEMENT_STEMS.get(element, ELEMENT_STEMS["phys"])
    elem_stem = elem_pair[(h_val + attempt) % 2]
    res_stem = ELEMENT_RESONANCE_STEM.get(element, "combat/resonance/bronze_gong")

    if attempt > 0:
        if attempt % 2 == 1:
            cast_stem = ALT_CAST_STEMS[(h_val + attempt) % len(ALT_CAST_STEMS)]
        else:
            impact_stem = ALT_IMPACT_STEMS[(h_val + attempt) % len(ALT_IMPACT_STEMS)]

    # Heavier / slower cooldown arts pitch slightly lower; quick arts pitch slightly brighter
    cd_bias = max(-0.08, min(0.08, (3.5 - cd) * 0.018))
    h_jitter = (((h_val % 19) - 9) * 0.012) + (attempt * 0.017)
    base_pitch = round(max(0.80, min(1.26, 1.0 + cd_bias + h_jitter)), 3)
    impact_pitch = round(max(0.78, min(1.26, base_pitch - 0.03 + ((h_val >> 5) % 7 - 3) * 0.012)), 3)
    elem_pitch = round(max(0.80, min(1.25, base_pitch + 0.02 + ((h_val >> 9) % 5 - 2) * 0.01)), 3)

    d_impact = 85 + ((h_val >> 12) % 6) * 12 + attempt * 8
    d_elem = 35 + ((h_val >> 16) % 5) * 10 + (attempt % 3) * 6

    if tier == 0:
        return [
            {
                "role": "cast",
                "stem": cast_stem,
                "delay_ms": 0,
                "pitch_scale": base_pitch,
                "gain_db": -3.5,
                "lowpass_hz": 12500,
            },
            {
                "role": "impact",
                "stem": impact_stem,
                "delay_ms": d_impact,
                "pitch_scale": impact_pitch,
                "gain_db": -1.5,
                "lowpass_hz": 14000,
            },
        ]

    if tier == 1:
        return [
            {
                "role": "cast",
                "stem": cast_stem,
                "delay_ms": 0,
                "pitch_scale": base_pitch,
                "gain_db": -3.0,
                "lowpass_hz": 13500,
            },
            {
                "role": "elem",
                "stem": elem_stem,
                "delay_ms": d_elem,
                "pitch_scale": elem_pitch,
                "gain_db": -2.5,
                "lowpass_hz": 15000,
            },
            {
                "role": "impact",
                "stem": impact_stem,
                "delay_ms": d_impact + 35,
                "pitch_scale": impact_pitch,
                "gain_db": -1.0,
                "lowpass_hz": 15500,
            },
        ]

    if tier == 2:
        return [
            {
                "role": "cast",
                "stem": cast_stem,
                "delay_ms": 0,
                "pitch_scale": base_pitch,
                "gain_db": -2.5,
                "lowpass_hz": 14500,
            },
            {
                "role": "elem",
                "stem": elem_stem,
                "delay_ms": d_elem + 20,
                "pitch_scale": elem_pitch,
                "gain_db": -2.0,
                "lowpass_hz": 16000,
            },
            {
                "role": "impact",
                "stem": impact_stem,
                "delay_ms": d_impact + 75,
                "pitch_scale": impact_pitch,
                "gain_db": -0.5,
                "lowpass_hz": 16500,
            },
            {
                "role": "resonance",
                "stem": res_stem,
                "delay_ms": d_impact + 115,
                "pitch_scale": round(max(0.78, base_pitch - 0.06), 3),
                "gain_db": -3.5,
                "lowpass_hz": 11500,
            },
        ]

    # Tier 3: bespoke hero layer + fallback cast/elem/impact layers
    return [
        {
            "role": "hero",
            "stem": f"combat/hero/{aid}",
            "delay_ms": 0,
            "pitch_scale": 1.0,
            "gain_db": 0.0,
            "lowpass_hz": 18000,
        },
        {
            "role": "cast",
            "stem": cast_stem,
            "delay_ms": 0,
            "pitch_scale": round(max(0.78, base_pitch - 0.04), 3),
            "gain_db": -4.0,
            "lowpass_hz": 14000,
        },
        {
            "role": "elem",
            "stem": elem_stem,
            "delay_ms": d_elem + 60,
            "pitch_scale": elem_pitch,
            "gain_db": -3.0,
            "lowpass_hz": 16500,
        },
        {
            "role": "impact",
            "stem": impact_stem,
            "delay_ms": d_impact + 165,
            "pitch_scale": round(max(0.78, impact_pitch - 0.05), 3),
            "gain_db": -1.5,
            "lowpass_hz": 17500,
        },
    ]


def _classify_ward(ward_id: str, ward_obj: Dict[str, Any], item_meta: Dict[str, Any] | None) -> Tuple[Dict[str, Any], Dict[str, Any]]:
    wid_l = ward_id.lower()
    wname = str(ward_obj.get("name", ward_id)).lower()
    fields = ward_obj.get("fields") or {}
    payload = fields.get("payload") or {}
    text = f"{wid_l} {wname}"
    h = _hash_u32(f"ward:{ward_id}")

    # Determine element from named item metadata, payload, or ward name/id
    elem = ""
    if item_meta:
        raw_e = str(item_meta.get("element", "")).strip().lower()
        elem_map = {
            "hoa": "fire", "fire": "fire",
            "thuy": "water", "water": "water",
            "moc": "wood", "wood": "wood",
            "kim": "metal", "metal": "metal",
            "tho": "earth", "earth": "earth",
            "phong": "wind", "wind": "wind",
            "loi": "thunder", "thunder": "thunder", "lightning": "thunder",
            "bang": "ice", "ice": "ice",
            "hon_don": "chaos", "chaos": "chaos", "am": "chaos", "dark": "chaos",
            "soul": "soul",
        }
        elem = elem_map.get(raw_e, "")

    if not elem:
        if "fire" in payload or any(k in text for k in ("cinder", "phoenix", "smoulder", "fire", "flame")):
            elem = "fire"
        elif any(k in text for k in ("ice", "frost", "glacier", "hoarfrost", "snow")):
            elem = "ice"
        elif any(k in text for k in ("thunder", "storm", "cloudflash", "lightning")):
            elem = "thunder"
        elif any(k in text for k in ("water", "tide", "undertow", "brimming", "layered-cloud")):
            elem = "water"
        elif any(k in text for k in ("wood", "heartwood", "ironbark", "moss", "grave-silk")):
            elem = "wood"
        elif any(k in text for k in ("wind", "cloud-veil", "cloud-walker", "windbreak")):
            elem = "wind"
        elif any(k in text for k in ("soul", "mourning", "clear-mind", "hushed-vigil", "muffled-bell")):
            elem = "soul"
        elif any(k in text for k in ("chaos", "hollow", "null")):
            elem = "chaos"
        elif any(k in text for k in ("boulder", "mountain", "dust", "gate-screen", "earth")):
            elem = "earth"
        elif any(k in text for k in ("metal", "bronze", "ironwall", "golden bell", "golden light", "blade", "iron-gate", "vajra")):
            elem = "metal"
        else:
            elem = "phys"

    # Choose mandala mask and audio family semantically
    if any(k in text for k in ("bell", "toll", "peal", "chuong")):
        mask = _mask_res("ward_mandala_02.webp")
        shatter = "bell_shockwave_toll"
        family = "bell"
        rot_speed = 18.0 + (h % 9) * 1.5
    elif any(k in text for k in ("shell", "shield", "giap", "thuan", "bulwark", "ironwall", "vajra", "plate", "screen", "gate")):
        mask = _mask_res("ward_mandala_03.webp")
        shatter = "ice_lance_shatter" if elem == "ice" else ("meteor_stone_drop" if elem == "earth" else "mirror_reflect_prism")
        family = "shell"
        rot_speed = -(14.0 + (h % 8) * 1.5)
    else:
        mask = _mask_res("ward_mandala_01.webp")
        shatter = {
            "fire": "phoenix_sweep",
            "water": "tidal_surge",
            "wood": "vine_snare_bloom",
            "wind": "gale_vortex",
            "thunder": "chain_lightning_fork",
            "ice": "ice_lance_shatter",
            "soul": "soul_lantern_drain",
            "chaos": "eclipse_shadow_tear",
        }.get(elem, "bagua_array_lock")
        family = "veil"
        rot_speed = 20.0 + (h % 11) * 1.4

    vfx_ward = {
        "element": elem,
        "mask": mask,
        "rotation_deg_per_sec": round(rot_speed, 1),
        "color_hex": ELEMENT_COLOR_HEX.get(elem, "#7AB8D8"),
        "shatter_archetype": shatter,
        "accent_hue_shift": round(((h % 17) - 8) * 2.0, 1),
    }

    sfx_ward = {
        "element": elem,
        "raise_stem": f"combat/ward/raise_{family}_{elem}",
        "absorb_stem": f"combat/ward/absorb_{family}_{elem}",
        "shatter_stem": f"combat/ward/shatter_{family}_{elem}",
        "pitch_scale": round(0.92 + ((h >> 8) % 15) * 0.012, 3),
        "gain_db": -1.5 if family == "bell" else -2.0,
    }
    return vfx_ward, sfx_ward


def _build_special_recipes() -> Tuple[Dict[str, Any], Dict[str, Any]]:
    domain_mask = _mask_res("domain_tribulation.webp")
    vfx_trib = {
        "tier": 3,
        "group": "heavenly-tribulation",
        "element": "thunder",
        "archetype": "lightning_pillar",
        "duration_ms": 1050,
        "accent_hue_shift": 0.0,
        "scale": 1.35,
        "ribbon": True,
        "domain_mask": domain_mask,
        "hit_stop_ms": 48,
        "shake_px": 5.0,
        "beats": [
            {
                "delay_ms": 0,
                "duration_ms": 1050,
                "kind": "domain_wash",
                "shader": "domain_wash",
                "mask": domain_mask,
                "scale": 1.0,
                "rotation_deg": 0.0,
                "intensity": 1.4,
            },
            {
                "delay_ms": 40,
                "duration_ms": 340,
                "kind": "cutin",
                "shader": "portrait_juice",
                "mask": _mask_res("cast_sigil_01.webp"),
                "scale": 1.25,
                "rotation_deg": 0.0,
                "intensity": 1.25,
            },
            {
                "delay_ms": 160,
                "duration_ms": 240,
                "kind": "cast_sigil",
                "shader": "ink_dissolve",
                "mask": _mask_res("bagua_array_lock.webp"),
                "scale": 1.2,
                "rotation_deg": 15.0,
                "intensity": 1.2,
            },
            {
                "delay_ms": 300,
                "duration_ms": 440,
                "kind": "strike",
                "shader": "uv_sweep",
                "mask": _mask_res("lightning_pillar.webp"),
                "scale": 1.35,
                "rotation_deg": 0.0,
                "intensity": 1.45,
            },
            {
                "delay_ms": 740,
                "duration_ms": 310,
                "kind": "impact",
                "shader": "ink_dissolve",
                "mask": _mask_res("chain_lightning_fork.webp"),
                "scale": 1.3,
                "rotation_deg": -8.0,
                "intensity": 1.4,
            },
        ],
    }

    sfx_trib = {
        "tier": 3,
        "group": "heavenly-tribulation",
        "element": "thunder",
        "hero_clip": "combat/hero/tribulation_strike",
        "music_duck_db": -4.0,
        "music_duck_ms": 1100,
        "layers": [
            {
                "role": "hero",
                "stem": "combat/hero/tribulation_strike",
                "delay_ms": 0,
                "pitch_scale": 1.0,
                "gain_db": 0.5,
                "lowpass_hz": 18000,
            },
            {
                "role": "cast",
                "stem": "combat/cast/qi_channel",
                "delay_ms": 0,
                "pitch_scale": 0.85,
                "gain_db": -3.5,
                "lowpass_hz": 14000,
            },
            {
                "role": "elem",
                "stem": "combat/elem/lightning_crackle",
                "delay_ms": 110,
                "pitch_scale": 0.94,
                "gain_db": -2.0,
                "lowpass_hz": 17000,
            },
            {
                "role": "impact",
                "stem": "combat/impact/lightning_crack",
                "delay_ms": 300,
                "pitch_scale": 0.88,
                "gain_db": 0.0,
                "lowpass_hz": 18000,
            },
        ],
    }

    return {"tribulation_strike": vfx_trib}, {"tribulation_strike": sfx_trib}


def _validate(
    cl: Dict[str, Any],
    vfx_doc: Dict[str, Any],
    sfx_doc: Dict[str, Any],
    live_ward_ids: Sequence[str],
) -> None:
    assert vfx_doc["schema_version"] == 1
    assert sfx_doc["schema_version"] == 1
    assert vfx_doc["archetypes"] == ARCHETYPES
    assert len(ARCHETYPES) == 28

    live_art_ids = set(cl["arts"].keys())
    assert set(vfx_doc["arts"].keys()) == live_art_ids, "VFX art coverage mismatch!"
    assert set(sfx_doc["arts"].keys()) == live_art_ids, "SFX art coverage mismatch!"
    assert set(vfx_doc["wards"].keys()) == set(live_ward_ids), "VFX ward coverage mismatch!"
    assert set(sfx_doc["wards"].keys()) == set(live_ward_ids), "SFX ward coverage mismatch!"

    def check_mask_exists(res_path: str) -> None:
        assert res_path.startswith(MASK_RES_PREFIX), f"Invalid mask prefix: {res_path}"
        rel = res_path[len("res://"):]
        disk_path = REPO_ROOT / rel
        assert disk_path.exists() and disk_path.stat().st_size > 0, f"Missing mask file on disk: {disk_path}"

    tier_dur_bounds = {
        0: (250, 350),
        1: (350, 500),
        2: (500, 750),
        3: (750, 1100),
    }
    tier_beat_bounds = {
        0: (1, 2),
        1: (2, 3),
        2: (3, 4),
        3: (4, 5),
    }
    tier_layer_counts = {0: 2, 1: 3, 2: 4, 3: 4}

    vfx_group_sigs: Dict[str, set] = defaultdict(set)
    sfx_group_sigs: Dict[str, set] = defaultdict(set)

    for aid in sorted(live_art_ids):
        vr = vfx_doc["arts"][aid]
        sr = sfx_doc["arts"][aid]
        tier = vr["tier"]
        assert tier == sr["tier"] and tier in (0, 1, 2, 3)
        assert vr["archetype"] in ARCHETYPES

        lo, hi = tier_dur_bounds[tier]
        assert lo <= vr["duration_ms"] <= hi, f"{aid}: duration {vr['duration_ms']} out of [{lo},{hi}]"
        assert vr["ribbon"] == (tier >= 2)
        if tier < 3:
            assert vr["domain_mask"] == ""
            assert vr["hit_stop_ms"] == 0
            assert vr["shake_px"] == 0.0
            assert sr["hero_clip"] == ""
            assert sr["music_duck_db"] == 0.0
            assert sr["music_duck_ms"] == 0
        else:
            assert vr["domain_mask"] != ""
            check_mask_exists(vr["domain_mask"])
            assert 35 <= vr["hit_stop_ms"] <= 50
            assert 3.0 <= vr["shake_px"] <= 5.0
            assert sr["hero_clip"] == f"combat/hero/{aid}"
            assert sr["music_duck_db"] == -4.0
            assert sr["music_duck_ms"] == 950

        b_lo, b_hi = tier_beat_bounds[tier]
        assert b_lo <= len(vr["beats"]) <= b_hi
        for beat in vr["beats"]:
            assert beat["delay_ms"] >= 0
            assert beat["duration_ms"] >= 120, f"{aid}: beat duration < 120ms"
            assert beat["kind"] in VALID_BEAT_KINDS
            assert beat["shader"] in VALID_SHADERS
            check_mask_exists(beat["mask"])

        assert len(sr["layers"]) == tier_layer_counts[tier]
        roles = [l["role"] for l in sr["layers"]]
        if tier == 0:
            assert roles == ["cast", "impact"]
        elif tier == 1:
            assert roles == ["cast", "elem", "impact"]
        elif tier == 2:
            assert roles == ["cast", "elem", "impact", "resonance"]
        else:
            assert roles == ["hero", "cast", "elem", "impact"]

        grp = vr["group"]
        vs = _vfx_sig(vr)
        assert vs not in vfx_group_sigs[grp], f"Duplicate VFX signature in group '{grp}' for {aid}"
        vfx_group_sigs[grp].add(vs)

        ss = _sfx_sig(sr)
        assert ss not in sfx_group_sigs[grp], f"Duplicate SFX signature in group '{grp}' for {aid}"
        sfx_group_sigs[grp].add(ss)

    for wid in sorted(live_ward_ids):
        vw = vfx_doc["wards"][wid]
        sw = sfx_doc["wards"][wid]
        check_mask_exists(vw["mask"])
        assert vw["shatter_archetype"] in ARCHETYPES
        assert re.fullmatch(r"#[0-9A-Fa-f]{6}", vw["color_hex"])
        assert sw["raise_stem"] and sw["absorb_stem"] and sw["shatter_stem"]

    for skey, srec in vfx_doc["special"].items():
        check_mask_exists(srec["domain_mask"])
        for beat in srec["beats"]:
            check_mask_exists(beat["mask"])


def main() -> int:
    cl = json.loads((DATA_DIR / "combat_library.json").read_text(encoding="utf-8"))
    cp = json.loads((DATA_DIR / "items_cong_phap.json").read_text(encoding="utf-8"))
    nm = json.loads((DATA_DIR / "items_named.json").read_text(encoding="utf-8"))

    tmpl_by_id: Dict[str, Dict[str, Any]] = {t["id"]: t for t in cp.get("templates", [])}
    ability_to_tmpls: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    for t in cp.get("templates", []):
        for ab in t.get("abilities", []):
            ability_to_tmpls[ab["ability_id"]].append(t)

    art_to_nm: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    ward_to_nm: Dict[str, Dict[str, Any]] = {}
    for it in nm.get("named", []):
        for field in ("arts", "reserve_arts"):
            for a in it.get(field, []):
                aid = a if isinstance(a, str) else a.get("id", "")
                if aid:
                    art_to_nm[aid].append(it)
        for w in it.get("wards", []):
            wid = w if isinstance(w, str) else w.get("id", "")
            if wid and wid not in ward_to_nm:
                ward_to_nm[wid] = it

    vfx_arts: Dict[str, Any] = {}
    sfx_arts: Dict[str, Any] = {}

    vfx_seen_by_group: Dict[str, set] = defaultdict(set)
    sfx_seen_by_group: Dict[str, set] = defaultdict(set)
    group_used_archetypes: Dict[str, Counter] = defaultdict(Counter)

    tier_counts: Counter = Counter()
    archetype_counts: Counter = Counter()

    for aid in sorted(cl["arts"].keys()):
        art = cl["arts"][aid]
        group = str(art.get("group", "") or "")
        src = str(art.get("source", "") or "")
        cd = float(art.get("cooldown", 3.0) or 3.0)
        c_art = float(art.get("c_art", 1.5) or 1.5)

        # Tier resolution matching Plan §3
        t_tmpl = int(tmpl_by_id[group]["tier"]) if (group and group in tmpl_by_id) else None
        t_item = _grade_to_tier(max(int(it.get("grade", 1)) for it in art_to_nm[aid])) if aid in art_to_nm else None
        if t_tmpl is not None and t_item is not None:
            tier = max(t_tmpl, t_item)
        elif t_tmpl is not None:
            tier = t_tmpl
        elif t_item is not None:
            tier = t_item
        elif src in ("common_arts", "part_common"):
            tier = 0
        elif src == "part_authored":
            tmpls = ability_to_tmpls.get(aid, [])
            if tmpls and all(int(t.get("tier", 0)) == 3 for t in tmpls):
                tier = 3
            else:
                tier = 1
        elif src == "family":
            tmpls = ability_to_tmpls.get(aid, [])
            tier = min(int(t.get("tier", 0)) for t in tmpls) if tmpls else 0
        else:
            tier = 0

        element = _normalize_element(art)
        ranked_arches = _score_archetypes(art, element, tier)
        h_val = _hash_u32(f"recipe:{aid}")

        # Pick best semantic archetype; gently diversify siblings within the same scripture group
        top_arch = ranked_arches[0]
        if group and group_used_archetypes[group][top_arch] >= 1:
            # Prefer a high-affinity runner-up in the same group so sibling arts feel distinct
            for cand in ranked_arches[:6]:
                if group_used_archetypes[group][cand] == 0:
                    top_arch = cand
                    break

        # Duration calibrated within tier bounds using cooldown & c_art weight
        weight_norm = max(0.0, min(1.0, (cd - 1.5) / 7.5 * 0.65 + (c_art - 0.8) / 4.2 * 0.35))
        if tier == 0:
            duration_ms = int(round(255 + weight_norm * 90))
            duration_ms = max(250, min(350, duration_ms))
            domain_mask = ""
            hit_stop_ms = 0
            shake_px = 0.0
        elif tier == 1:
            duration_ms = int(round(360 + weight_norm * 135))
            duration_ms = max(350, min(500, duration_ms))
            domain_mask = ""
            hit_stop_ms = 0
            shake_px = 0.0
        elif tier == 2:
            duration_ms = int(round(520 + weight_norm * 220))
            duration_ms = max(500, min(750, duration_ms))
            domain_mask = ""
            hit_stop_ms = 0
            shake_px = 0.0
        else:
            duration_ms = int(round(780 + weight_norm * 300))
            duration_ms = max(750, min(1100, duration_ms))
            domain_mask = _mask_res(DOMAIN_MASK_BY_ELEMENT[element])
            hit_stop_ms = int(round(36 + weight_norm * 14))
            hit_stop_ms = max(35, min(50, hit_stop_ms))
            shake_px = round(3.2 + weight_norm * 1.8, 1)
            shake_px = max(3.0, min(5.0, shake_px))

        # Construct VFX recipe with guaranteed intra-group uniqueness
        secondary_pool = [
            _mask_res("impact_burst_01.webp"),
            _mask_res(f"{ranked_arches[1]}.webp"),
            _mask_res(f"{ranked_arches[2]}.webp"),
            _mask_res("cast_sigil_01.webp"),
        ]

        chosen_vfx = None
        for attempt in range(64):
            arch = top_arch if attempt < 8 else ranked_arches[attempt % len(ranked_arches)]
            hue_shift = round((((h_val + attempt * 7) % 25) - 12) * 2.0, 1)
            base_scale = round(0.90 + (((h_val >> 4) + attempt * 5) % 9) * 0.05 + tier * 0.03, 2)
            rot_deg = round(((((h_val >> 9) + attempt * 11) % 19) - 9) * 4.0, 1)
            sec_mask = secondary_pool[(h_val + attempt) % len(secondary_pool)]
            beats = _build_vfx_beats(
                tier=tier,
                archetype=arch,
                element=element,
                domain_mask=domain_mask,
                duration_ms=duration_ms,
                base_scale=base_scale,
                rotation_deg=rot_deg,
                secondary_mask=sec_mask,
            )
            candidate = {
                "tier": tier,
                "group": group,
                "element": element,
                "archetype": arch,
                "duration_ms": duration_ms,
                "accent_hue_shift": hue_shift,
                "scale": base_scale,
                "ribbon": tier >= 2,
                "domain_mask": domain_mask,
                "hit_stop_ms": hit_stop_ms,
                "shake_px": shake_px,
                "beats": beats,
            }
            sig = _vfx_sig(candidate)
            if sig not in vfx_seen_by_group[group]:
                vfx_seen_by_group[group].add(sig)
                group_used_archetypes[group][arch] += 1
                chosen_vfx = candidate
                break

        assert chosen_vfx is not None, f"Failed to resolve unique VFX recipe for {aid}"
        vfx_arts[aid] = chosen_vfx
        tier_counts[tier] += 1
        archetype_counts[chosen_vfx["archetype"]] += 1

        # Construct SFX recipe with guaranteed intra-group uniqueness
        chosen_sfx = None
        for attempt in range(64):
            layers = _build_sfx_layers(
                aid=aid,
                tier=tier,
                element=element,
                archetype=chosen_vfx["archetype"],
                cd=cd,
                h_val=h_val,
                attempt=attempt,
            )
            candidate_sfx = {
                "tier": tier,
                "group": group,
                "element": element,
                "hero_clip": f"combat/hero/{aid}" if tier == 3 else "",
                "music_duck_db": -4.0 if tier == 3 else 0.0,
                "music_duck_ms": 950 if tier == 3 else 0,
                "layers": layers,
            }
            ssig = _sfx_sig(candidate_sfx)
            if ssig not in sfx_seen_by_group[group]:
                sfx_seen_by_group[group].add(ssig)
                chosen_sfx = candidate_sfx
                break

        assert chosen_sfx is not None, f"Failed to resolve unique SFX recipe for {aid}"
        sfx_arts[aid] = chosen_sfx

    # Collect 100% of live wards from combat_library.json (bases.*.common_ward + items.*.wards)
    live_wards: Dict[str, Dict[str, Any]] = {}
    for _, b in cl.get("bases", {}).items():
        cw = b.get("common_ward")
        if isinstance(cw, dict) and cw.get("id"):
            live_wards[str(cw["id"])] = cw
    for _, it in cl.get("items", {}).items():
        for w in it.get("wards", []):
            if isinstance(w, dict) and w.get("id"):
                live_wards[str(w["id"])] = w

    vfx_wards: Dict[str, Any] = {}
    sfx_wards: Dict[str, Any] = {}
    for wid in sorted(live_wards.keys()):
        vw, sw = _classify_ward(wid, live_wards[wid], ward_to_nm.get(wid))
        vfx_wards[wid] = vw
        sfx_wards[wid] = sw

    vfx_special, sfx_special = _build_special_recipes()

    vfx_doc = {
        "schema_version": 1,
        "archetypes": ARCHETYPES,
        "arts": vfx_arts,
        "wards": vfx_wards,
        "special": vfx_special,
    }
    sfx_doc = {
        "schema_version": 1,
        "arts": sfx_arts,
        "wards": sfx_wards,
        "special": sfx_special,
    }

    _validate(cl, vfx_doc, sfx_doc, sorted(live_wards.keys()))

    vfx_path = DATA_DIR / "vfx_recipes.json"
    sfx_path = DATA_DIR / "sfx_recipes.json"
    vfx_path.write_text(json.dumps(vfx_doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    sfx_path.write_text(json.dumps(sfx_doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(
        f"Built recipes: arts={len(vfx_arts)}, wards={len(vfx_wards)}, special={len(vfx_special)} "
        f"| tiers={dict(sorted(tier_counts.items()))} "
        f"| archetypes_used={len(archetype_counts)}/{len(ARCHETYPES)}"
    )
    print(f"  -> {vfx_path} ({vfx_path.stat().st_size / 1024:.1f} KB)")
    print(f"  -> {sfx_path} ({sfx_path.stat().st_size / 1024:.1f} KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
