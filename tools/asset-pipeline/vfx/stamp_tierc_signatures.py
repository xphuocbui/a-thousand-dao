#!/usr/bin/env python3
"""Deterministic, idempotent Tier-C signature & Talisman/Phu Bao stamper.

Reads:
  - assets/data/vfx_recipes.json
  - assets/data/sfx_recipes.json
  - assets/data/combat_library.json
  - assets/data/crafting_talismans.json

Verifies on disk:
  - 26 micro-props in assets/vfx/props/*.webp
  - 14 Xianxia rigs in assets/vfx/xianxia/*.webp
  - 8 heal flipbooks in assets/vfx/flipbooks/heal_*.webp
  - 12 Tier-2 signature impact flipbooks in assets/vfx/flipbooks/imp_*.webp
  - 57 Tier-3 bespoke ultimate flipbooks in assets/vfx/flipbooks/t3_<art_id>.webp
  - 13 talisman icons in assets/icons/items/talisman_*.png
  - All SFX audio stems referenced in talismans and special sections under assets/audio/sfx/*.ogg

Writes (in-place, preserving all existing top-level and per-art keys):
  - assets/data/vfx_recipes.json
  - assets/data/sfx_recipes.json

Usage:
  python -I tools/asset-pipeline/vfx/stamp_tierc_signatures.py
  python -I tools/asset-pipeline/vfx/stamp_tierc_signatures.py --check
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any, Dict, List, Sequence, Tuple

REPO_ROOT = Path(__file__).resolve().parents[3]
DATA_DIR = REPO_ROOT / "assets" / "data"
PROPS_DIR = REPO_ROOT / "assets" / "vfx" / "props"
RIGS_DIR = REPO_ROOT / "assets" / "vfx" / "xianxia"
FLIPBOOKS_DIR = REPO_ROOT / "assets" / "vfx" / "flipbooks"
PROJECTILES_DIR = REPO_ROOT / "assets" / "vfx" / "projectiles"
AUDIO_SFX_DIR = REPO_ROOT / "assets" / "audio" / "sfx"
ITEM_ICONS_DIR = REPO_ROOT / "assets" / "icons" / "items"

VFX_RECIPES_PATH = DATA_DIR / "vfx_recipes.json"
SFX_RECIPES_PATH = DATA_DIR / "sfx_recipes.json"
COMBAT_LIBRARY_PATH = DATA_DIR / "combat_library.json"
CRAFTING_TALISMANS_PATH = DATA_DIR / "crafting_talismans.json"

# ---------------------------------------------------------------------------
# 1. Canonical Tier-C Asset Inventories
# ---------------------------------------------------------------------------

EXPECTED_PROPS: Tuple[str, ...] = (
    # 11 existing
    "bamboo_leaf",
    "gold_coin",
    "ice_shard",
    "lotus_petal",
    "phoenix_feather",
    "rune_mote",
    "soft_mist_puff",
    "soul_wisp",
    "star_spark",
    "talisman_slip",
    "water_splash",
    # 15 new Tier-C
    "acupuncture_needle",
    "ink_brush_stroke",
    "crescent_moon",
    "bronze_cauldron",
    "guqin_ripple",
    "crimson_thorn",
    "lightning_talisman",
    "blood_lotus",
    "jade_gourd",
    "mirror_shard",
    "ember_spark",
    "stone_seal",
    "crane_feather",
    "cloud_ribbon",
    "star_astrolabe",
)

EXPECTED_XIANXIA_RIGS: Tuple[str, ...] = (
    # 4 existing
    "sword_intent_blade",
    "iron_chain_link",
    "curse_seal_lock",
    "golden_temple_bell",
    # 10 new Tier-C
    "bronze_furnace_crest",
    "jade_vine_crest",
    "spirit_lantern_rig",
    "talisman_fan_rig",
    "frost_crown_rig",
    "crane_gale_ribbon",
    "phoenix_plume_crest",
    "stone_stele_pillar",
    "thunder_drum_coil",
    "guqin_chord_arc",
)

EXPECTED_HEAL_FLIPBOOKS: Tuple[str, ...] = (
    "heal_lotus_bloom",
    "heal_spirit_spring",
    "heal_golden_furnace",
    "heal_soul_lantern",
    "heal_needle_meridian",
    "heal_jade_rain",
    "heal_crimson_rebirth",
    "heal_starlight_dew",
)

EXPECTED_T2_IMPACT_FLIPBOOKS: Tuple[str, ...] = (
    "imp_ink_dragon",
    "imp_sword_lotus",
    "imp_cinnabar_seal",
    "imp_thunder_cloud",
    "imp_glacial_shatter",
    "imp_earth_rupture",
    "imp_tidal_crest",
    "imp_phoenix_nova",
    "imp_guqin_mandala",
    "imp_blood_moon",
    "imp_starlight_collapse",
    "imp_void_eclipse",
)

EXPECTED_PROJECTILE_SPRITES: Tuple[str, ...] = (
    "proj_spirit_sword",
    "proj_heavy_cleaver",
    "proj_spear_lance",
    "proj_lightning_fork",
    "proj_fire_phoenix",
    "proj_water_dragon",
    "proj_ice_lance",
    "proj_earth_meteor",
    "proj_wind_crescent",
    "proj_soul_wisp_skull",
    "proj_blood_sickle",
    "proj_talisman_dart",
    "proj_needle_stream",
    "proj_guqin_wave",
    "proj_star_comet",
    "proj_vine_spear",
    "proj_eclipse_orb",
    "proj_golden_palm",
)

EXPECTED_PROJECTILE_SPRITE_PATHS: frozenset[str] = frozenset(
    f"res://assets/vfx/projectiles/{stem}.webp" for stem in EXPECTED_PROJECTILE_SPRITES
)

# ---------------------------------------------------------------------------
# 2. Canonical 6-Axis Vocabularies
# ---------------------------------------------------------------------------

PATH_STYLES: Tuple[str, ...] = (
    "high_arc",
    "low_sweep",
    "s_curve",
    "twin_pincer",
    "orbital_spiral",
    "sky_rain",
    "ground_up",
    "ceiling_ricochet",
    "floor_skitter",
    "behind_encircle",
    "qi_beam",
    "radial_wave",
)

VOLLEY_PATTERNS: Tuple[str, ...] = (
    "single_heavy",
    "twin_parallel",
    "triple_burst",
    "fan_barrage",
    "staggered_echo",
    "converging_ring",
    "sustained_beam",
)

HEAD_STYLES: Tuple[str, ...] = (
    "crescent_slash",
    "lance_bolt",
    "heavy_orb",
    "whip_ribbon",
    "needle_dart",
    "seismic_spike",
    "sonic_ring",
    "swarm_wisp",
)

IMPACT_STYLES: Tuple[str, ...] = (
    "radial_bloom",
    "x_cleave",
    "earth_fissure",
    "ink_ring_ripple",
    "shatter_burst",
    "vortex_implosion",
    "seal_stamp",
)

BUFF_STANCE_RIGS: Tuple[str, ...] = (
    "sword_fan",
    "furnace_crest",
    "jade_vine",
    "spirit_lantern",
    "talisman_fan",
    "frost_crown",
    "crane_gale",
    "phoenix_plume",
    "stone_stele",
    "thunder_drum",
    "guqin_chord",
)

CLEANSE_RIGS: Tuple[str, ...] = (
    "temple_bell",
    "needle_draw",
    "spring_rain",
    "effigy_burn",
    "jade_vine",
)

CURSE_RIGS: Tuple[str, ...] = (
    "iron_chains",
    "hex_seal",
    "curse_lantern",
    "crimson_thorn_bind",
)

MANDALA_SYMMETRIES: Tuple[int, ...] = (3, 4, 5, 6, 7, 8, 9, 10, 12)
MANDALA_INNER_MOTIFS: Tuple[int, ...] = (0, 1, 2, 3, 4, 5, 6, 7)
MANDALA_OUTER_STYLES: Tuple[int, ...] = (0, 1, 2, 3, 4, 5)
MANDALA_RING_COUNTS: Tuple[int, ...] = (2, 3, 4)
TRUE_SPELL_MANDALA_TAGS = frozenset(
    {"formation", "seal", "talisman", "bell", "song", "curse", "shao"}
)
RAW_PHYS_MANDALA_TAGS = frozenset(
    {"physical", "body", "palm", "fist", "slam", "axe"}
)
GRAND_T3_MANDALA_TAGS = frozenset(
    {"formation", "seal", "talisman", "tribulation"}
)

# Harmonic geometric progressions so multi-stage telescoping rings use contrasting patterns per stage.
MANDALA_SYM_CONTRAST: Dict[int, Tuple[int, ...]] = {
    3: (6, 9, 12, 4, 8),
    4: (8, 12, 6, 5, 9),
    5: (10, 8, 6, 4, 12),
    6: (12, 4, 8, 9, 5),
    7: (12, 6, 8, 4, 9),
    8: (6, 12, 4, 10, 9),
    9: (6, 12, 4, 8, 5),
    10: (5, 8, 6, 12, 4),
    12: (8, 6, 4, 9, 10),
}
MANDALA_MOTIF_CONTRAST: Dict[int, Tuple[int, ...]] = {
    0: (7, 1, 4, 2, 5, 6),
    1: (0, 6, 5, 2, 4, 7),
    2: (0, 5, 4, 7, 1, 6),
    3: (1, 0, 6, 2, 4, 7),
    4: (0, 5, 7, 2, 6, 1),
    5: (2, 4, 0, 1, 7, 6),
    6: (1, 0, 2, 3, 4, 5),
    7: (0, 4, 2, 5, 1, 6),
}
MANDALA_OUTER_CONTRAST: Dict[int, Tuple[int, ...]] = {
    0: (1, 3, 4, 2, 5),
    1: (3, 0, 2, 4, 5),
    2: (1, 5, 0, 3, 4),
    3: (4, 1, 0, 5, 2),
    4: (1, 3, 0, 2, 5),
    5: (2, 1, 3, 0, 4),
}

# Element-aware Xianxia mineral-pigment contrasting triads: (color_mode, primary_hex, accent_hex, core_hex)
STAGE0_ACCENT_CANDIDATES: Dict[str, Tuple[Tuple[str, str], ...]] = {
    "fire": (("antique_gold", "#E0B454"), ("mineral_jade", "#4FD6A0")),
    "water": (("antique_gold", "#DFB65C"), ("celestial_silver", "#DCE8F8")),
    "wood": (("antique_gold", "#E2B858"), ("cinnabar_seal", "#E05238")),
    "metal": (("antique_gold", "#E4BA5A"), ("cinnabar_seal", "#E05238")),
    "earth": (("mineral_jade", "#4FD6A0"), ("cinnabar_seal", "#E05238")),
    "wind": (("antique_gold", "#DFBC64"), ("celestial_silver", "#DCE8F8")),
    "thunder": (("imperial_gold", "#ECC25A"), ("frost_cyan", "#6ADCF5")),
    "ice": (("antique_gold", "#DFBA62"), ("spectral_violet", "#A46CF0")),
    "chaos": (("imperial_gold", "#EAC058"), ("mineral_jade", "#4FD6B0")),
    "soul": (("mineral_jade", "#54D8A8"), ("antique_gold", "#E0B65A")),
    "phys": (("cinnabar_seal", "#E05238"), ("mineral_jade", "#4FD6A0")),
}

STAGE1_CONTRAST_PALETTES: Dict[str, Tuple[Tuple[str, str, str, str], ...]] = {
    "fire": (
        ("mineral_jade", "#4FD6A0", "#E8BE5A", "#FFF7DC"),
        ("celestial_silver", "#DCE8F8", "#E85438", "#FFF9E8"),
        ("imperial_gold", "#E8BE52", "#4FD6A0", "#FFF8DF"),
    ),
    "water": (
        ("antique_gold", "#E4B854", "#6CE0F5", "#F0FBFF"),
        ("cinnabar_seal", "#E0563C", "#DCE8F8", "#FFF5E4"),
        ("jade_teal", "#4AD8A8", "#E6BE5C", "#EAFFF8"),
    ),
    "wood": (
        ("cinnabar_seal", "#E2583E", "#E6BE58", "#FFF4DC"),
        ("imperial_gold", "#E6BC56", "#4ED89E", "#F8FFE8"),
        ("celestial_silver", "#DCE8F8", "#50D6A0", "#F2FFF9"),
    ),
    "metal": (
        ("cinnabar_seal", "#E05238", "#E8BE5A", "#FFF4DC"),
        ("imperial_gold", "#E8BC52", "#78C8F5", "#FFF8E4"),
        ("glacial_azure", "#6EC4F5", "#E4B856", "#EEF9FF"),
    ),
    "earth": (
        ("mineral_jade", "#4FD6A0", "#E8BE5A", "#F2FFF4"),
        ("cinnabar_seal", "#E2543A", "#E6BE58", "#FFF3DC"),
        ("celestial_silver", "#DCE8F8", "#E4B254", "#FFF9EA"),
    ),
    "wind": (
        ("imperial_gold", "#E6BC58", "#52D8B2", "#F6FFFA"),
        ("spectral_violet", "#A46CF0", "#DCE8F8", "#F4EEFF"),
        ("cinnabar_seal", "#E05A40", "#76E2C4", "#FFF6E8"),
    ),
    "thunder": (
        ("imperial_gold", "#F0C454", "#A46CF0", "#FAF0FF"),
        ("frost_cyan", "#68DCF5", "#E8BE54", "#EEFAFF"),
        ("cinnabar_seal", "#E6543C", "#C292FF", "#FFF2EE"),
    ),
    "ice": (
        ("antique_gold", "#E4BA5A", "#72E4FA", "#F2FCFF"),
        ("spectral_violet", "#A874F4", "#86E8FA", "#F4F0FF"),
        ("cinnabar_seal", "#E05842", "#9AE8FA", "#FFF5EE"),
    ),
    "chaos": (
        ("imperial_gold", "#ECC25A", "#D656B8", "#FFF2FA"),
        ("mineral_jade", "#4FD6B0", "#D656B8", "#EEFFF8"),
        ("celestial_silver", "#DCE8F8", "#E6563E", "#FFF5FA"),
    ),
    "soul": (
        ("mineral_jade", "#52D8A6", "#A46CF0", "#F4EEFF"),
        ("antique_gold", "#E4B858", "#A46CF0", "#FAF2FF"),
        ("cinnabar_seal", "#E0543E", "#DCE8F8", "#FFF2F0"),
    ),
    "phys": (
        ("cinnabar_seal", "#E0543A", "#E4BA58", "#FFF4DC"),
        ("mineral_jade", "#4FD6A0", "#E4BA58", "#F2FFF6"),
        ("celestial_silver", "#DCE8F8", "#E0543A", "#FFF9EA"),
    ),
}

STAGE2_APERTURE_PALETTES: Dict[str, Tuple[Tuple[str, str, str, str], ...]] = {
    "fire": (("incandescent_gold", "#FFF2C6", "#E64E35", "#FFFDF4"), ("solar_ivory", "#FFF6DC", "#4FD6A0", "#FFFDF6")),
    "water": (("glacial_ivory", "#E4F8FF", "#E4B854", "#F8FEFF"), ("lunar_silver", "#ECF4FF", "#A46CF0", "#FAFDFF")),
    "wood": (("emerald_ivory", "#EEFFE8", "#E2563C", "#FAFFF6"), ("incandescent_gold", "#FFF2C8", "#48D89A", "#FFFDF4")),
    "metal": (("blade_ivory", "#F6FAFF", "#E05238", "#FFFFFF"), ("incandescent_gold", "#FFF2C4", "#70C4F5", "#FFFDF4")),
    "earth": (("imperial_ivory", "#FFF3CC", "#4FD6A0", "#FFFDF4"), ("amber_ivory", "#FFF0C0", "#E05238", "#FFFDF4")),
    "wind": (("celestial_ivory", "#EEFFF9", "#E6BC58", "#FAFFFD"), ("gale_silver", "#ECF6FF", "#A46CF0", "#FAFDFF")),
    "thunder": (("lightning_ivory", "#F8EEFF", "#F0C454", "#FDF8FF"), ("tribulation_gold", "#FFF4CC", "#A46CF0", "#FFFDF4")),
    "ice": (("frost_aperture", "#E8FBFF", "#A874F4", "#F8FEFF"), ("crystal_ivory", "#F0FAFF", "#E4BA5A", "#FFFFFF")),
    "chaos": (("eclipse_ivory", "#FFF2FA", "#ECC25A", "#FFFDF8"), ("void_gold", "#FFF4CC", "#4FD6B0", "#FFFDF4")),
    "soul": (("astral_ivory", "#F4EEFF", "#52D8A6", "#FCF8FF"), ("incandescent_gold", "#FFF3CC", "#A46CF0", "#FFFDF4")),
    "phys": (("sovereign_ivory", "#FFF5D4", "#E05238", "#FFFDF4"), ("jade_ivory", "#F0FFF6", "#E4B854", "#FAFFFC")),
}

# Mapping from support_rig logical ID -> underlying xianxia rig texture stem (for coverage checks)
SUPPORT_RIG_TO_XIANXIA_FILE: Dict[str, str] = {
    "sword_fan": "sword_intent_blade",
    "furnace_crest": "bronze_furnace_crest",
    "jade_vine": "jade_vine_crest",
    "spirit_lantern": "spirit_lantern_rig",
    "talisman_fan": "talisman_fan_rig",
    "frost_crown": "frost_crown_rig",
    "crane_gale": "crane_gale_ribbon",
    "phoenix_plume": "phoenix_plume_crest",
    "stone_stele": "stone_stele_pillar",
    "thunder_drum": "thunder_drum_coil",
    "guqin_chord": "guqin_chord_arc",
    "temple_bell": "golden_temple_bell",
    "iron_chains": "iron_chain_link",
    "hex_seal": "curse_seal_lock",
    "curse_lantern": "spirit_lantern_rig",
    "crimson_thorn_bind": "jade_vine_crest",
    "needle_draw": "sword_intent_blade",
    "spring_rain": "frost_crown_rig",
    "effigy_burn": "talisman_fan_rig",
}

ARCHETYPE_DEFAULT_PATH: Dict[str, str] = {
    "single_slash": "low_sweep",
    "cross_x_cleave": "twin_pincer",
    "crescent_wave": "s_curve",
    "triple_flurry": "high_arc",
    "spear_pierce": "qi_beam",
    "sword_rain_barrage": "sky_rain",
    "giant_descending_blade": "sky_rain",
    "palm_imprint_slam": "high_arc",
    "chain_bind_pull": "s_curve",
    "lightning_pillar": "qi_beam",
    "chain_lightning_fork": "ceiling_ricochet",
    "phoenix_sweep": "high_arc",
    "tidal_surge": "low_sweep",
    "ice_lance_shatter": "qi_beam",
    "vine_snare_bloom": "ground_up",
    "meteor_stone_drop": "sky_rain",
    "gale_vortex": "orbital_spiral",
    "eclipse_shadow_tear": "behind_encircle",
    "starlight_constellation_drop": "sky_rain",
    "bagua_array_lock": "radial_wave",
    "calligraphy_talisman_stamp": "ceiling_ricochet",
    "guqin_acoustic_ripples": "radial_wave",
    "bell_shockwave_toll": "radial_wave",
    "soul_lantern_drain": "behind_encircle",
    "blood_lotus_burst": "ground_up",
    "spirit_beast_swoop": "high_arc",
    "insect_swarm_cloud": "floor_skitter",
    "mirror_reflect_prism": "qi_beam",
}

ARCHETYPE_DEFAULT_HEAD: Dict[str, str] = {
    "single_slash": "crescent_slash",
    "cross_x_cleave": "crescent_slash",
    "crescent_wave": "crescent_slash",
    "triple_flurry": "crescent_slash",
    "spear_pierce": "lance_bolt",
    "sword_rain_barrage": "needle_dart",
    "giant_descending_blade": "crescent_slash",
    "palm_imprint_slam": "heavy_orb",
    "chain_bind_pull": "whip_ribbon",
    "lightning_pillar": "lance_bolt",
    "chain_lightning_fork": "lance_bolt",
    "phoenix_sweep": "whip_ribbon",
    "tidal_surge": "whip_ribbon",
    "ice_lance_shatter": "lance_bolt",
    "vine_snare_bloom": "whip_ribbon",
    "meteor_stone_drop": "seismic_spike",
    "gale_vortex": "whip_ribbon",
    "eclipse_shadow_tear": "crescent_slash",
    "starlight_constellation_drop": "swarm_wisp",
    "bagua_array_lock": "heavy_orb",
    "calligraphy_talisman_stamp": "heavy_orb",
    "guqin_acoustic_ripples": "sonic_ring",
    "bell_shockwave_toll": "sonic_ring",
    "soul_lantern_drain": "swarm_wisp",
    "blood_lotus_burst": "swarm_wisp",
    "spirit_beast_swoop": "crescent_slash",
    "insect_swarm_cloud": "swarm_wisp",
    "mirror_reflect_prism": "lance_bolt",
}

ARCHETYPE_DEFAULT_IMPACT: Dict[str, str] = {
    "single_slash": "x_cleave",
    "cross_x_cleave": "x_cleave",
    "crescent_wave": "ink_ring_ripple",
    "triple_flurry": "x_cleave",
    "spear_pierce": "shatter_burst",
    "sword_rain_barrage": "shatter_burst",
    "giant_descending_blade": "x_cleave",
    "palm_imprint_slam": "earth_fissure",
    "chain_bind_pull": "vortex_implosion",
    "lightning_pillar": "shatter_burst",
    "chain_lightning_fork": "shatter_burst",
    "phoenix_sweep": "radial_bloom",
    "tidal_surge": "ink_ring_ripple",
    "ice_lance_shatter": "shatter_burst",
    "vine_snare_bloom": "radial_bloom",
    "meteor_stone_drop": "earth_fissure",
    "gale_vortex": "vortex_implosion",
    "eclipse_shadow_tear": "vortex_implosion",
    "starlight_constellation_drop": "radial_bloom",
    "bagua_array_lock": "seal_stamp",
    "calligraphy_talisman_stamp": "seal_stamp",
    "guqin_acoustic_ripples": "ink_ring_ripple",
    "bell_shockwave_toll": "ink_ring_ripple",
    "soul_lantern_drain": "vortex_implosion",
    "blood_lotus_burst": "radial_bloom",
    "spirit_beast_swoop": "x_cleave",
    "insect_swarm_cloud": "vortex_implosion",
    "mirror_reflect_prism": "shatter_burst",
}

ELEMENT_FALLBACK_PROP: Dict[str, str] = {
    "fire": "ember_spark",
    "water": "water_splash",
    "wood": "bamboo_leaf",
    "metal": "rune_mote",
    "earth": "stone_seal",
    "wind": "cloud_ribbon",
    "thunder": "lightning_talisman",
    "ice": "ice_shard",
    "chaos": "star_astrolabe",
    "soul": "soul_wisp",
    "phys": "soft_mist_puff",
}

ELEMENT_PALETTE: Dict[str, Tuple[str, str, str]] = {
    "fire": ("#FF7A1A", "#FFD08A", "#4A1D0B"),
    "water": ("#3B7BE8", "#9AC4FF", "#14264A"),
    "wood": ("#22B07A", "#86E5BE", "#103828"),
    "metal": ("#D4DCE6", "#FFFFFF", "#323A46"),
    "earth": ("#B47A40", "#E8C391", "#3D2614"),
    "wind": ("#7AD9B8", "#D0FFF0", "#1A3D32"),
    "thunder": ("#A45BFF", "#DFC2FF", "#2D154D"),
    "ice": ("#7CE3F5", "#E0FBFF", "#163B47"),
    "chaos": ("#C02CA8", "#F59EE8", "#3D1038"),
    "soul": ("#9B7BFF", "#DCD0FF", "#281D4D"),
    "phys": ("#D8B982", "#FFF0CC", "#3E2F1A"),
}

HV_TO_ENG_ELEMENT: Dict[str, str] = {
    "hoa": "fire",
    "thuy": "water",
    "moc": "wood",
    "kim": "metal",
    "tho": "earth",
    "phong": "wind",
    "loi": "thunder",
    "bang": "ice",
    "hon_don": "chaos",
    "am": "soul",
    "quang": "chaos",
}


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def stable_int(seed: str) -> int:
    return int.from_bytes(hashlib.sha256(seed.encode("utf-8")).digest()[:8], "big")


def has_any(text: str, words: Sequence[str]) -> bool:
    return any(w in text for w in words)


def has_word(text: str, words: Sequence[str]) -> bool:
    for w in words:
        if re.search(rf"(?<![a-z]){re.escape(w)}(?![a-z])", text):
            return True
    return False


def build_art_context(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> Tuple[str, str, set[str]]:
    """Return (id_name_group, full_text, tag_set) normalized to lowercase."""
    name = str(cl.get("name", ""))
    group = str(cl.get("group", vr.get("group", "")))
    rule = str(cl.get("rule", ""))
    tags = [str(t).lower() for t in (cl.get("tags") or [])]
    tag_set = set(tags)
    id_name_group = f"{art_id} {name} {group} {' '.join(tags)}".lower()
    full_text = f"{id_name_group} {rule}".lower()
    return id_name_group, full_text, tag_set


# ---------------------------------------------------------------------------
# Asset Inventory Verification
# ---------------------------------------------------------------------------


def verify_tierc_assets(vfx_arts: Dict[str, Dict[str, Any]]) -> Dict[str, Any]:
    missing: List[str] = []

    props_ok = 0
    for pid in EXPECTED_PROPS:
        p = PROPS_DIR / f"{pid}.webp"
        if p.is_file() and p.stat().st_size > 0:
            props_ok += 1
        else:
            missing.append(str(p.relative_to(REPO_ROOT)))

    rigs_ok = 0
    for rid in EXPECTED_XIANXIA_RIGS:
        p = RIGS_DIR / f"{rid}.webp"
        if p.is_file() and p.stat().st_size > 0:
            rigs_ok += 1
        else:
            missing.append(str(p.relative_to(REPO_ROOT)))

    heals_ok = 0
    for hid in EXPECTED_HEAL_FLIPBOOKS:
        p = FLIPBOOKS_DIR / f"{hid}.webp"
        if p.is_file() and p.stat().st_size > 0:
            heals_ok += 1
        else:
            missing.append(str(p.relative_to(REPO_ROOT)))

    t2_ok = 0
    for imp_id in EXPECTED_T2_IMPACT_FLIPBOOKS:
        p = FLIPBOOKS_DIR / f"{imp_id}.webp"
        if p.is_file() and p.stat().st_size > 0:
            t2_ok += 1
        else:
            missing.append(str(p.relative_to(REPO_ROOT)))

    t3_ids = sorted(aid for aid, rec in vfx_arts.items() if int(rec.get("tier", 0)) == 3)
    t3_ok = 0
    for aid in t3_ids:
        p = FLIPBOOKS_DIR / f"t3_{aid}.webp"
        if p.is_file() and p.stat().st_size > 0:
            t3_ok += 1
        else:
            missing.append(str(p.relative_to(REPO_ROOT)))

    proj_ok = 0
    for pid in EXPECTED_PROJECTILE_SPRITES:
        p = PROJECTILES_DIR / f"{pid}.webp"
        if p.is_file() and p.stat().st_size > 0:
            proj_ok += 1
        else:
            missing.append(str(p.relative_to(REPO_ROOT)))

    return {
        "props": (props_ok, len(EXPECTED_PROPS)),
        "rigs": (rigs_ok, len(EXPECTED_XIANXIA_RIGS)),
        "heals": (heals_ok, len(EXPECTED_HEAL_FLIPBOOKS)),
        "t2_impacts": (t2_ok, len(EXPECTED_T2_IMPACT_FLIPBOOKS)),
        "t3_ultimates": (t3_ok, len(t3_ids)),
        "projectiles": (proj_ok, len(EXPECTED_PROJECTILE_SPRITES)),
        "missing": missing,
    }


def verify_audio_stems(stems: Sequence[str]) -> List[str]:
    missing: List[str] = []
    for stem in sorted(set(stems)):
        p = AUDIO_SFX_DIR / f"{stem}.ogg"
        if not (p.is_file() and p.stat().st_size > 0):
            missing.append(stem)
    return missing


# ---------------------------------------------------------------------------
# Semantic Axis Pickers
# ---------------------------------------------------------------------------


def pick_prop_id(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> str:
    head_txt, full_txt, tags = build_art_context(art_id, vr, cl)
    elem = str(vr.get("element", "phys"))
    arch = str(vr.get("archetype", ""))

    # Highest-specificity semantic props first (checking art id/name/group/tags before rule body)
    if "needle" in tags or has_word(head_txt, ("needle", "acupuncture", "meridian", "pin", "stitch")):
        return "acupuncture_needle"
    if "coin" in tags or has_word(head_txt, ("coin", "copper", "gold", "tithe", "assay", "ore", "debt", "tally")):
        return "gold_coin"
    if has_word(head_txt, ("ink", "brush", "blotting", "ledger", "writ", "paper", "calligraphy", "scroll", "draft", "script")):
        return "ink_brush_stroke"
    if has_word(head_txt, ("moon", "lunar", "crescent", "penumbra", "eclipse", "midnight")):
        return "crescent_moon"
    if has_word(head_txt, ("cauldron", "furnace", "kiln", "brazier", "hearth", "crucible", "kettle", "broth", "simmer", "brewing", "bellows", "censer", "forge", "anvil")):
        return "bronze_cauldron"
    if "song" in tags or "shao" in tags or "bell" in tags or arch in ("guqin_acoustic_ripples", "bell_shockwave_toll") or has_word(
        head_txt, ("guqin", "zither", "song", "chord", "string", "verse", "shao", "dirge", "chorus", "voice", "voices", "bell", "peal", "toll", "pipe", "echo")
    ):
        return "guqin_ripple"
    if (
        (elem == "thunder" or "lightning" in tags or "thunder" in tags)
        and (
            "talisman" in tags
            or "seal" in tags
            or has_word(head_txt, ("talisman", "seal", "verdict", "bind", "tribulation", "bolt", "thunder", "lightning", "storm"))
        )
    ):
        if has_word(head_txt, ("cloud", "bank", "familiar", "gale")) and "talisman" not in tags:
            return "star_spark"
        return "lightning_talisman"
    if "blood" in tags or "bleed" in tags or arch == "blood_lotus_burst" or has_word(
        head_txt, ("blood", "bloodroot", "crimson", "sanguine", "marrow", "bleed", "flesh", "pyre")
    ):
        return "blood_lotus"
    if "poison" in tags or "thorn" in tags or "root" in tags or has_word(
        head_txt, ("thorn", "bramble", "bark", "ironbark", "canker", "blight", "poison", "venom", "rot", "rotting", "root", "vine")
    ):
        return "crimson_thorn"
    if has_word(head_txt, ("gourd", "cup", "cask", "wine", "draught", "poultice", "herb", "sap", "granary", "pill", "vessel", "well")):
        return "jade_gourd"
    if "mirror" in tags or arch == "mirror_reflect_prism" or has_word(
        head_txt, ("mirror", "prism", "reflect", "reflection", "glaze", "corona", "refract", "afterimage", "glass", "crystal")
    ):
        return "mirror_shard"
    if "crane" in tags or "bird" in tags or has_word(
        head_txt, ("crane", "heron", "wing", "duck", "bird", "roosting", "swoop", "falcon", "hawk", "eagle")
    ):
        return "crane_feather"
    if "phoenix" in head_txt or arch == "phoenix_sweep" or has_word(
        head_txt, ("phoenix", "plumage", "burning-feather", "vermilion", "rebirth", "sunset", "dawn-clouds")
    ):
        return "phoenix_feather"
    if "talisman" in tags or arch == "calligraphy_talisman_stamp" or has_word(
        head_txt, ("talisman", "ambush", "effigy", "pact", "forbidden", "charm", "sigil")
    ):
        return "talisman_slip"
    if has_word(head_txt, ("astrolabe", "constellation", "north-star", "dipper", "pivot", "celestial", "hour", "clock", "bagua")) or (
        "formation" in tags and elem in ("chaos", "metal", "thunder", "earth", "soul")
    ):
        return "star_astrolabe"
    if has_word(head_txt, ("star", "light", "gleam", "glint", "radiance", "spark", "flash", "sun", "daylight")) or "light" in tags or "quang" in tags:
        return "star_spark"
    if has_word(head_txt, ("lotus", "petal", "bloom", "blossom", "flower", "apricot", "peach", "spring")) and elem in ("wood", "water", "fire", "phys"):
        return "lotus_petal"
    if has_word(head_txt, ("cloud", "sleeve", "ribbon", "curtain", "veil", "shroud", "mantle", "cloak", "silk", "banner", "gale", "wind", "breeze")):
        return "cloud_ribbon"
    if has_word(head_txt, ("mist", "fog", "haze", "smoke", "steam", "breath", "fume", "dust", "still", "calm")) or "mist" in tags:
        return "soft_mist_puff"
    if has_word(head_txt, ("stone", "stele", "verdict", "mountain", "quarry", "bedrock", "millstone", "cairn", "boulder", "cliff", "anchor", "pledge", "stamp", "wall", "tablet")):
        return "stone_seal"
    if has_word(head_txt, ("ember", "ash", "cinder", "flame", "fire", "burn", "scorch", "heat", "flare", "sulphur", "smoulder", "rekindle")):
        return "ember_spark"
    if has_word(head_txt, ("ice", "frost", "sleet", "snow", "winter", "glacier", "glacial", "cold", "chill", "frozen", "hail")) or elem == "ice":
        return "ice_shard"
    if has_word(head_txt, ("bamboo", "leaf", "pine", "pines", "banyan", "canopy", "grove", "mulberry", "seedling", "branch", "moss", "duckweed", "forest")):
        return "bamboo_leaf"
    if has_word(head_txt, ("water", "wave", "tide", "tidal", "rain", "brook", "river", "lake", "pool", "cistern", "ferry", "dew", "wash", "rinse", "undertow", "abyss")) or elem == "water":
        return "water_splash"
    if has_word(head_txt, ("soul", "lantern", "lamp", "ghost", "spirit", "wisp", "dream", "mourn", "grave", "night", "shadow", "dark", "umbral", "void")) or elem == "soul":
        return "soul_wisp"

    # Secondary check on full rule text for rich hints
    if has_word(full_txt, ("needle", "meridian")):
        return "acupuncture_needle"
    if has_word(full_txt, ("ink", "brush", "calligraphy")):
        return "ink_brush_stroke"
    if has_word(full_txt, ("furnace", "cauldron", "kiln")):
        return "bronze_cauldron"
    if has_word(full_txt, ("poison", "thorn", "venom")):
        return "crimson_thorn"
    if has_word(full_txt, ("mirror", "reflect", "prism")):
        return "mirror_shard"
    if has_word(full_txt, ("blood", "bleed")):
        return "blood_lotus"
    if has_word(full_txt, ("stele", "stone", "seal")):
        return "stone_seal"
    if has_word(full_txt, ("lotus", "petal", "flower")):
        return "lotus_petal"
    if has_word(full_txt, ("talisman", "charm")):
        return "talisman_slip"
    if has_word(full_txt, ("star", "constellation", "dipper")):
        return "star_astrolabe"

    # Element-faithful deterministic fallback
    if elem == "metal":
        if "sword" in tags or "blade" in head_txt:
            return "star_spark" if (stable_int(art_id + ":mprop") % 2 == 0) else "rune_mote"
        return "rune_mote"
    if elem == "phys":
        if "palm" in tags or "fist" in tags or "body" in tags:
            return "stone_seal" if (stable_int(art_id + ":pprop") % 2 == 0) else "soft_mist_puff"
        if "sword" in tags or "spear" in tags:
            return "rune_mote"
        return "soft_mist_puff"
    return ELEMENT_FALLBACK_PROP.get(elem, "rune_mote")


def pick_path_style(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> str:
    head_txt, full_txt, tags = build_art_context(art_id, vr, cl)
    arch = str(vr.get("archetype", ""))
    role = str(vr.get("cast_role", "attack"))

    if arch in ("spear_pierce", "lightning_pillar", "mirror_reflect_prism") or "pierce" in tags or has_word(
        head_txt, ("lance", "spear", "pierce", "beam", "ray", "pillar", "corona", "prism", "harpoon")
    ):
        return "qi_beam"
    if arch in ("meteor_stone_drop", "sword_rain_barrage", "giant_descending_blade", "starlight_constellation_drop") or has_word(
        head_txt, ("rain", "sleet", "meteor", "drop", "descend", "descending", "heaven", "constellation", "fall", "falling", "sky", "hail")
    ):
        return "sky_rain"
    if arch in ("vine_snare_bloom", "blood_lotus_burst") or has_word(
        head_txt, ("earth", "fissure", "quake", "root", "vine", "banyan", "pine", "seedling", "bedrock", "quarry", "stele", "mountain", "sprout", "ground", "well")
    ):
        return "ground_up"
    if arch in ("eclipse_shadow_tear", "soul_lantern_drain") or has_word(
        head_txt, ("ambush", "shadow", "eclipse", "sleeve", "unseen", "no-one", "night", "dark", "umbral", "veil", "curtain", "behind", "back", "cloak", "shroud", "penumbra")
    ):
        return "behind_encircle"
    if arch in ("guqin_acoustic_ripples", "bell_shockwave_toll", "bagua_array_lock") or "song" in tags or "bell" in tags or role in ("self_heal", "self_cleanse"):
        if role in ("self_heal", "self_cleanse") and has_word(head_txt, ("rain", "dew", "sky", "star")):
            return "sky_rain"
        if role in ("self_heal", "self_cleanse") and has_word(head_txt, ("spring", "well", "root", "seedling", "bedrock", "furnace", "hearth")):
            return "ground_up"
        return "radial_wave"
    if arch == "gale_vortex" or "movement" in tags or has_word(
        head_txt, ("gale", "vortex", "whirl", "spiral", "coil", "whip", "orbit", "crane", "heron", "wing", "cloud", "wind", "swirl", "ribbon", "stride")
    ):
        return "orbital_spiral"
    if arch == "cross_x_cleave" or "split" in tags or has_word(head_txt, ("twin", "pair", "double", "cross", "pincer", "fork", "two", "split", "halves")):
        return "twin_pincer"
    if arch in ("chain_lightning_fork", "calligraphy_talisman_stamp") or "coin" in tags or has_word(
        head_txt, ("coin", "flick", "ricochet", "rebound", "mirror", "echo", "return", "returning", "hook", "bounce")
    ):
        return "ceiling_ricochet"
    if arch == "insect_swarm_cloud" or "needle" in tags or has_word(
        head_txt, ("insect", "swarm", "needle", "skitter", "crawl", "creep", "serpent", "gravel", "sand", "ash", "dust", "canker", "blight")
    ):
        return "floor_skitter"
    if arch in ("chain_bind_pull", "crescent_wave") or has_word(
        head_txt, ("chain", "tether", "thread", "wave", "tide", "river", "brook", "stream", "mist", "serpent", "drift", "flow", "undertow")
    ):
        return "s_curve"
    if arch in ("single_slash", "tidal_surge") or has_word(head_txt, ("sweep", "low", "slash", "sabre", "saber", "cut", "cleave", "brush", "wash", "rinse")):
        return "low_sweep"
    if arch in ("palm_imprint_slam", "phoenix_sweep", "spirit_beast_swoop", "triple_flurry") or "heavy" in tags or has_word(
        head_txt, ("slam", "palm", "fist", "axe", "hammer", "anvil", "arc", "phoenix", "swoop", "throw", "lob", "millstone")
    ):
        return "high_arc"

    return ARCHETYPE_DEFAULT_PATH.get(arch, "high_arc")


def pick_volley_and_count(
    art_id: str, vr: Dict[str, Any], cl: Dict[str, Any], path_style: str
) -> Tuple[str, int]:
    head_txt, full_txt, tags = build_art_context(art_id, vr, cl)
    tier = int(vr.get("tier", 0))
    arch = str(vr.get("archetype", ""))
    role = str(vr.get("cast_role", "attack"))
    h = stable_int(art_id + ":volley")

    # Detect multi-hit / multi-step rules
    has_multi_rule = (
        bool(cl.get("steps"))
        or bool(cl.get("split"))
        or has_word(full_txt, ("twice", "two hits", "three", "triple", "barrage", "volley", "each pulse", "afterimage", "echo", "rain", "swarm", "thousand", "hundred"))
    )

    if path_style == "qi_beam" or arch in ("spear_pierce", "lightning_pillar", "mirror_reflect_prism"):
        count = 2 if (has_word(head_txt, ("twin", "double", "fork", "split")) or tier == 3 and "quick" in tags) else 1
        return "sustained_beam", count

    if arch in ("sword_rain_barrage", "insect_swarm_cloud", "starlight_constellation_drop") or has_word(
        head_txt, ("thousand", "hundred", "barrage", "volley", "rain", "sleet", "swarm", "fan", "coin", "constellation", "ten-thousand")
    ):
        base = 4 + (1 if tier >= 1 else 0) + (1 if tier >= 2 else 0) + (1 if tier == 3 else 0)
        if "quick" in tags and base < 7:
            base += 1
        return "fan_barrage", max(4, min(7, base))

    if arch == "triple_flurry" or has_word(head_txt, ("triple", "three", "third", "flurry")):
        return "triple_burst", 3

    if path_style == "twin_pincer" or arch == "cross_x_cleave" or has_word(head_txt, ("twin", "pair", "double", "second", "two", "split", "cross")):
        return "twin_parallel", 4 if (tier == 3 and has_multi_rule) else 2

    if (
        arch in ("chain_lightning_fork", "guqin_acoustic_ripples", "bell_shockwave_toll")
        or "echo" in tags
        or "song" in tags
        or "shao" in tags
        or bool(cl.get("steps"))
        or has_word(head_txt, ("echo", "return", "returning", "afterimage", "movement", "verse", "peal", "toll", "chain", "step", "stride"))
    ):
        cnt = 2 + (1 if tier >= 1 else 0) + (1 if tier >= 2 else 0) + (1 if tier == 3 and (h % 2 == 0) else 0)
        return "staggered_echo", max(2, min(5, cnt))

    if role in ("self_buff", "self_stance", "self_heal", "self_cleanse", "debuff_curse") or arch in (
        "bagua_array_lock",
        "gale_vortex",
        "blood_lotus_burst",
        "soul_lantern_drain",
        "vine_snare_bloom",
    ):
        if role in ("self_buff", "self_stance", "self_cleanse") and "heavy" in tags:
            return "single_heavy", 1
        cnt = 3 + (1 if tier >= 1 else 0) + (1 if tier >= 2 else 0) + (1 if tier == 3 else 0)
        return "converging_ring", max(3, min(6, cnt))

    if "quick" in tags or "needle" in tags or has_word(head_txt, ("quick", "flick", "dart", "flash", "needle")):
        if tier >= 2 or has_multi_rule:
            return "fan_barrage", 4 + (1 if tier == 3 else 0)
        return "triple_burst", 3

    if "heavy" in tags or "slow" in tags or arch in ("giant_descending_blade", "meteor_stone_drop", "palm_imprint_slam"):
        return "single_heavy", 2 if (tier == 3 and has_multi_rule) else 1

    # Default balanced split
    if has_multi_rule:
        return ("triple_burst", 3) if (h % 2 == 0) else ("staggered_echo", 2 + min(2, tier))
    return "single_heavy", 1


def coherent_count_for_volley(volley: str, tier: int, tags: set[str], h: int) -> int:
    if volley == "single_heavy":
        return 1
    if volley == "twin_parallel":
        return 2
    if volley == "triple_burst":
        return 3
    if volley == "sustained_beam":
        return 1 if (tier < 3 or (h % 3 != 0)) else 2
    if volley == "fan_barrage":
        return max(4, min(7, 4 + tier + (1 if "quick" in tags and tier < 3 else 0)))
    if volley == "staggered_echo":
        return max(2, min(5, 2 + tier))
    if volley == "converging_ring":
        return max(3, min(6, 3 + tier))
    return 1


def pick_head_style(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> str:
    head_txt, _, tags = build_art_context(art_id, vr, cl)
    arch = str(vr.get("archetype", ""))
    elem = str(vr.get("element", "phys"))

    if "needle" in tags or "coin" in tags or "bow" in tags or has_word(
        head_txt, ("needle", "pin", "dart", "arrow", "bow", "coin", "sleet", "thorn", "feather", "quill")
    ):
        return "needle_dart"
    if "song" in tags or "bell" in tags or "shao" in tags or arch in ("guqin_acoustic_ripples", "bell_shockwave_toll") or has_word(
        head_txt, ("guqin", "zither", "song", "bell", "peal", "toll", "voice", "voices", "chorus", "dirge", "pipe", "echo", "verse", "chord")
    ):
        return "sonic_ring"
    if elem == "earth" or arch == "meteor_stone_drop" or has_word(
        head_txt, ("earth", "stone", "stele", "mountain", "quarry", "bedrock", "millstone", "cairn", "boulder", "fissure", "quake", "strata", "rock")
    ):
        return "seismic_spike"
    if arch in ("chain_bind_pull", "gale_vortex", "vine_snare_bloom") or has_word(
        head_txt, ("whip", "ribbon", "sleeve", "chain", "vine", "tether", "thread", "silk", "gale", "cloud", "curtain", "veil", "stream", "brook", "mist")
    ):
        return "whip_ribbon"
    if arch in ("insect_swarm_cloud", "soul_lantern_drain", "blood_lotus_burst", "starlight_constellation_drop") or has_word(
        head_txt, ("swarm", "insect", "soul", "wisp", "lantern", "lamp", "ember", "ash", "spark", "star", "petal", "lotus", "leaf", "poison", "blood", "mote", "seed")
    ):
        return "swarm_wisp"
    if "spear" in tags or "pierce" in tags or arch in ("spear_pierce", "lightning_pillar", "chain_lightning_fork", "ice_lance_shatter", "mirror_reflect_prism") or has_word(
        head_txt, ("spear", "lance", "pierce", "bolt", "lightning", "thunder", "harpoon", "corona", "ray", "beam", "icicle", "prism", "mirror")
    ):
        return "lance_bolt"
    if "sword" in tags or "saber" in tags or "sabre" in tags or "axe" in tags or arch in ("single_slash", "cross_x_cleave", "crescent_wave", "triple_flurry", "giant_descending_blade", "eclipse_shadow_tear") or has_word(
        head_txt, ("sword", "blade", "sabre", "saber", "crescent", "slash", "cleave", "cut", "axe", "chop", "edge", "moon", "stroke")
    ):
        return "crescent_slash"
    if "palm" in tags or "fist" in tags or arch in ("palm_imprint_slam", "bagua_array_lock", "calligraphy_talisman_stamp") or has_word(
        head_txt, ("palm", "fist", "orb", "furnace", "cauldron", "sun", "seal", "stamp", "verdict", "ledger", "talisman", "bell", "tide", "wave", "hammer", "anvil")
    ):
        return "heavy_orb"

    return ARCHETYPE_DEFAULT_HEAD.get(arch, "heavy_orb")


def pick_impact_style(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> str:
    head_txt, _, tags = build_art_context(art_id, vr, cl)
    arch = str(vr.get("archetype", ""))
    role = str(vr.get("cast_role", "attack"))
    elem = str(vr.get("element", "phys"))

    if arch in ("cross_x_cleave", "single_slash", "giant_descending_blade", "triple_flurry") or "sword" in tags or "saber" in tags or "sabre" in tags or "axe" in tags:
        return "x_cleave"
    if arch in ("meteor_stone_drop", "palm_imprint_slam") or elem == "earth" or has_word(
        head_txt, ("mountain", "quake", "stone", "slam", "millstone", "anvil", "crush", "bedrock", "quarry")
    ):
        return "earth_fissure"
    if arch in ("calligraphy_talisman_stamp", "bagua_array_lock") or role == "debuff_curse" or "seal" in tags or "talisman" in tags or has_word(
        head_txt, ("seal", "verdict", "ledger", "stamp", "talisman", "writ", "stele", "foreclose")
    ):
        return "seal_stamp"
    if arch in ("ice_lance_shatter", "mirror_reflect_prism", "lightning_pillar", "chain_lightning_fork", "spear_pierce") or elem in ("ice", "thunder") or has_word(
        head_txt, ("shatter", "frost", "crystal", "mirror", "prism", "lightning", "thunder", "pierce", "break", "split")
    ):
        return "shatter_burst"
    if arch in ("gale_vortex", "eclipse_shadow_tear", "soul_lantern_drain", "chain_bind_pull") or elem in ("chaos", "soul") or has_word(
        head_txt, ("vortex", "drain", "eclipse", "void", "undertow", "abyss", "pull", "snare", "bind", "shadow")
    ):
        return "vortex_implosion"
    if arch in ("guqin_acoustic_ripples", "bell_shockwave_toll", "tidal_surge", "crescent_wave") or role in ("self_cleanse", "self_stance") or elem == "water" or "song" in tags or "bell" in tags:
        return "ink_ring_ripple"
    if arch in ("blood_lotus_burst", "phoenix_sweep", "vine_snare_bloom", "starlight_constellation_drop") or role in ("self_heal", "self_buff") or elem in ("fire", "wood"):
        return "radial_bloom"

    return ARCHETYPE_DEFAULT_IMPACT.get(arch, "radial_bloom")


def pick_heal_flipbook_stem(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> str:
    head_txt, full_txt, tags = build_art_context(art_id, vr, cl)
    elem = str(vr.get("element", "phys"))

    # Explicit signature anchors + rich semantic groups covering all 8 heal flipbooks
    if art_id == "apricot-second-spring" or "needle" in tags or has_word(
        head_txt, ("needle", "acupuncture", "meridian", "apricot", "re-temper", "sheathe-and-breathe")
    ):
        return "heal_needle_meridian"

    if art_id in ("bank-the-furnace", "hearth-ember-breath", "hearth-mending", "simmered-broth", "skimming-the-broth", "second-brewing", "hold-the-fume", "warm-hands") or has_word(
        head_txt, ("furnace", "hearth", "broth", "brewing", "simmer", "kettle", "bellows", "fume", "warm-hands", "bedrock", "mending-breath", "second-wind", "echo-wall")
    ):
        return "heal_golden_furnace"

    if art_id in ("banyan-shade", "call-the-grain-rain") or has_word(
        head_txt, ("banyan", "rain", "pine", "pines", "moss", "seedling", "granary", "sap", "mulberry", "season", "warm-shed", "haze", "paper-beam", "under-the-wing", "close-over-the-stone")
    ):
        return "heal_jade_rain"

    if art_id in ("returning-light", "sky-of-a-moment-ago", "the-moon-in-the-water", "dawn-clouds-take-the-colour", "marrow-to-dew") or has_word(
        head_txt, ("returning-light", "star", "moon", "dew", "sky", "dawn", "light", "constellation")
    ):
        return "heal_starlight_dew"

    if art_id in ("cold-night-lamp", "second-night", "coming-home-at-dusk", "the-ninth-verse", "ferry-breath", "clock-breath") or elem == "soul" or has_word(
        head_txt, ("lamp", "lantern", "night", "dusk", "soul", "ferry", "verse", "clock")
    ):
        return "heal_soul_lantern"

    if art_id in ("stand-in-the-ash", "into-the-vent", "penumbra-eclipse-stride") or elem in ("fire", "chaos") or "blood" in tags or has_word(
        head_txt, ("ash", "blood", "crimson", "rebirth", "burning-feather", "vent", "pyre", "phoenix", "eclipse")
    ):
        return "heal_crimson_rebirth"

    if art_id in ("well-mouth-spring", "brook-rinse", "cistern-draw", "brimming-cup", "open-the-cask", "full-pool", "gathering-wave", "drawing-breath", "ebb-and-flow", "the-wave-comes-back", "wash-the-hat-strings", "bend-not-break") or has_word(
        head_txt, ("spring", "well", "brook", "cistern", "cup", "cask", "pool", "wave", "tide", "wash", "rinse", "ebb", "water")
    ):
        if art_id == "still-pool-mending":
            return "heal_lotus_bloom"
        return "heal_spirit_spring"

    if art_id in ("hundred-herb-draught", "second-spring", "still-pool-mending") or has_word(
        full_txt, ("lotus", "herb", "draught", "bloom", "flower", "petal", "verdant")
    ):
        return "heal_lotus_bloom"

    # Element fallback
    if elem == "water":
        return "heal_spirit_spring"
    if elem == "wood":
        return "heal_lotus_bloom"
    if elem == "earth":
        return "heal_golden_furnace"
    return "heal_lotus_bloom"


def pick_support_rig(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any], heal_stem: str) -> str:
    role = str(vr.get("cast_role", "attack"))
    if role == "attack":
        return ""
    if role == "self_heal":
        return heal_stem

    head_txt, full_txt, tags = build_art_context(art_id, vr, cl)
    elem = str(vr.get("element", "phys"))
    arch = str(vr.get("archetype", ""))

    if role in ("self_buff", "self_stance"):
        if "song" in tags or "bell" in tags or "shao" in tags or arch in ("guqin_acoustic_ripples", "bell_shockwave_toll") or has_word(
            head_txt, ("guqin", "zither", "song", "bell", "chord", "verse", "shao", "echo", "voice", "peal", "toll", "chorus")
        ):
            return "guqin_chord"
        if elem == "thunder" or "lightning" in tags or "thunder" in tags or has_word(
            head_txt, ("thunder", "lightning", "storm", "bolt", "drum", "tempest", "tribulation")
        ):
            return "thunder_drum"
        if arch == "phoenix_sweep" or has_word(
            head_txt, ("phoenix", "plumage", "vermilion", "burning-feather", "sunset", "dawn", "rebirth", "flare", "crimson", "blood")
        ):
            return "phoenix_plume"
        if has_word(head_txt, ("furnace", "kiln", "cauldron", "hearth", "forge", "anvil", "crucible", "temper", "bellows", "ember", "ash", "pyre", "heat", "fire", "flame", "sulphur", "censer")) or elem == "fire":
            return "furnace_crest"
        if elem == "ice" or has_word(head_txt, ("ice", "frost", "cold", "snow", "winter", "glacier", "sleet", "frozen", "chill", "crown")) or (
            elem == "water" and has_word(head_txt, ("mirror", "still", "lake", "pool", "clear-heart", "moon", "ice"))
        ):
            return "frost_crown"
        if elem == "wind" or "movement" in tags or has_word(
            head_txt, ("wind", "gale", "crane", "heron", "cloud", "wing", "feather", "flight", "step", "stride", "evade", "dash", "mist", "breeze", "clouds")
        ):
            return "crane_gale"
        if "talisman" in tags or "formation" in tags or arch in ("calligraphy_talisman_stamp", "bagua_array_lock") and (
            "talisman" in tags or has_word(head_txt, ("talisman", "fan", "paper", "ink", "writ", "ledger", "curtain", "sleeve", "dawn-flight", "array", "bagua", "seal"))
        ):
            return "talisman_fan"
        if "sword" in tags or "saber" in tags or "sabre" in tags or "spear" in tags or elem == "metal" or has_word(
            head_txt, ("sword", "blade", "sabre", "edge", "sheathe", "steel", "spear", "weapon", "sharp", "whet")
        ):
            return "sword_fan"
        if elem == "soul" or elem == "chaos" or "eclipse" in tags or "light" in tags or has_word(
            head_txt, ("soul", "lantern", "lamp", "night", "moon", "eclipse", "shadow", "mirror", "dream", "light", "star", "umbral", "void", "penumbra")
        ):
            return "spirit_lantern"
        if elem == "wood" or has_word(
            head_txt, ("wood", "vine", "bamboo", "pine", "leaf", "moss", "seed", "banyan", "root", "canopy", "herb", "grove", "spring", "bloom", "lotus", "green")
        ):
            return "jade_vine"
        if elem == "earth" or "body" in tags or "bulwark" in tags or "mantle" in tags or has_word(
            head_txt, ("earth", "stone", "stele", "mountain", "bedrock", "iron-hide", "body", "flesh", "bone", "bulwark", "anchor", "cairn", "millstone", "pledge", "wall", "shield", "guard", "palm", "fist", "stance")
        ):
            return "stone_stele"
        # Clean fallbacks by element
        if elem == "water":
            return "frost_crown"
        return "stone_stele" if "ward" in tags else "talisman_fan"

    if role == "self_cleanse":
        if "bell" in tags or "song" in tags or elem == "metal" or has_word(
            head_txt, ("bell", "song", "peal", "toll", "guqin", "voice", "chord", "bronze", "clear", "calm", "chime", "ring")
        ):
            return "temple_bell"
        if "needle" in tags or has_word(
            head_txt, ("needle", "acupuncture", "meridian", "blood", "marrow", "draw", "extract", "bleed")
        ) or (elem == "phys" and has_word(full_txt, ("needle", "poison", "bleed", "body"))):
            return "needle_draw"
        if elem in ("water", "ice", "wind") or has_word(
            head_txt, ("rain", "wash", "rinse", "dew", "brook", "spring", "tide", "lake", "pool", "water", "mist", "stream")
        ):
            return "spring_rain"
        if elem in ("fire", "soul", "chaos", "thunder") or "talisman" in tags or "curse" in tags or has_word(
            head_txt, ("fire", "ash", "ember", "burn", "talisman", "effigy", "smoke", "censer", "flame", "scorch", "purge")
        ):
            return "effigy_burn"
        if elem in ("wood", "earth") or has_word(head_txt, ("wood", "herb", "poultice", "leaf", "vine", "bark", "root", "lotus", "bamboo", "pine")):
            return "jade_vine"
        return "temple_bell"

    if role == "debuff_curse":
        if (
            "chain" in tags
            or arch == "chain_bind_pull"
            or elem in ("earth", "metal")
            or has_word(head_txt, ("chain", "bind", "lock", "tether", "anchor", "shackle", "stele", "weight", "held-rest", "crossing-the-line", "handle-points", "handle-turns", "alarm-line"))
            or has_word(full_txt, ("bound for", "binds the foe", "stagnation", "shackle"))
        ):
            if has_word(head_txt, ("ledger", "verdict", "seal")) and elem != "earth":
                return "hex_seal"
            return "iron_chains"
        if (
            "seal" in tags
            or "talisman" in tags
            or arch in ("calligraphy_talisman_stamp", "bagua_array_lock")
            or elem == "ice"
            or has_word(head_txt, ("seal", "ledger", "verdict", "writ", "talisman", "stamp", "tax", "debt", "tithe", "foreclose", "array", "bagua", "frozen", "hour", "stilled", "rain-does-not-take"))
        ):
            if "poison" in tags or has_word(head_txt, ("ink-rain",)):
                return "crimson_thorn_bind"
            return "hex_seal"
        if elem in ("wood", "fire") or "poison" in tags or "blood" in tags or has_word(
            head_txt, ("poison", "thorn", "blood", "crimson", "canker", "blight", "rot", "root", "vine", "burn", "ash", "swarm", "insect", "white-heat", "dusk-haze")
        ):
            return "crimson_thorn_bind"
        if elem in ("soul", "chaos", "water", "wind", "phys") or "song" in tags or arch in ("soul_lantern_drain", "guqin_acoustic_ripples") or has_word(
            head_txt, ("soul", "lantern", "lamp", "song", "dirge", "night", "shadow", "eclipse", "dream", "sleep", "charm", "silence", "voice", "whisper", "thousand-years")
        ):
            return "curse_lantern"
        return "hex_seal"

    return ""


def pick_t2_impact_flipbook_stem(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> str:
    head_txt, _, tags = build_art_context(art_id, vr, cl)
    elem = str(vr.get("element", "phys"))
    arch = str(vr.get("archetype", ""))

    if "song" in tags or "bell" in tags or "shao" in tags or arch in ("guqin_acoustic_ripples", "bell_shockwave_toll") or has_word(
        head_txt, ("guqin", "zither", "song", "bell", "peal", "echo", "voice", "chord", "verse", "shao", "bronze-answers")
    ):
        return "imp_guqin_mandala"
    if elem == "thunder" or "lightning" in tags or "thunder" in tags or arch in ("lightning_pillar", "chain_lightning_fork"):
        return "imp_thunder_cloud"
    if elem == "ice" or arch == "ice_lance_shatter" or has_word(head_txt, ("ice", "frost", "cold", "sleet", "snow", "glacier", "frozen")):
        return "imp_glacial_shatter"
    if elem == "water" or arch == "tidal_surge" or has_word(head_txt, ("water", "wave", "tide", "wash", "lake", "river", "rain", "stream", "pool")):
        return "imp_tidal_crest"
    if "eclipse" in tags or elem == "chaos" or arch in ("eclipse_shadow_tear", "soul_lantern_drain") or has_word(
        head_txt, ("eclipse", "void", "shadow", "dark", "umbral", "a-thousand-years", "forbidden", "night")
    ):
        if "light" in tags or "quang" in tags or has_word(head_txt, ("corona", "star", "light", "prism", "mirror")):
            return "imp_starlight_collapse"
        return "imp_void_eclipse"
    if "light" in tags or "quang" in tags or arch in ("starlight_constellation_drop", "mirror_reflect_prism") or elem == "soul" or has_word(
        head_txt, ("star", "light", "corona", "mirror", "prism", "constellation", "celestial", "lantern", "soul", "north-star")
    ):
        return "imp_starlight_collapse"
    if arch == "blood_lotus_burst" or "blood" in tags or "bleed" in tags or "poison" in tags or has_word(
        head_txt, ("blood", "bloodroot", "crimson", "blight", "canker", "poison", "thorn", "bleed", "pyre", "rot")
    ):
        return "imp_blood_moon"
    if arch == "phoenix_sweep" or has_word(
        head_txt, ("phoenix", "plumage", "ash-rebirth", "rebirth", "flare", "nova", "sun", "vermilion")
    ):
        return "imp_phoenix_nova"
    if "talisman" in tags or arch in ("calligraphy_talisman_stamp", "bagua_array_lock") or has_word(
        head_txt, ("talisman", "seal", "ledger", "verdict", "stamp", "writ", "bagua", "curtain", "dawn-flight")
    ):
        return "imp_cinnabar_seal"
    if "sword" in tags or "saber" in tags or "sabre" in tags or arch in ("sword_rain_barrage", "single_slash", "cross_x_cleave", "giant_descending_blade", "spear_pierce", "triple_flurry"):
        if elem == "fire":
            return "imp_ink_dragon"
        return "imp_sword_lotus"
    if elem == "earth" or arch in ("meteor_stone_drop", "palm_imprint_slam") or "body" in tags or has_word(
        head_txt, ("earth", "stone", "mountain", "anvil", "body", "flesh", "palm", "fist", "meteor", "mooring", "crucible", "heavy")
    ):
        return "imp_earth_rupture"
    if elem == "fire":
        return "imp_phoenix_nova" if (stable_int(art_id + ":t2f") % 2 == 0) else "imp_ink_dragon"
    if elem == "wind" or arch in ("gale_vortex", "spirit_beast_swoop"):
        return "imp_ink_dragon"
    if elem == "wood":
        # Split wood T2 naturally between blood_moon (thorn/vine/aggressive) and cinnabar_seal / ink_dragon
        if arch == "vine_snare_bloom" and str(vr.get("cast_role", "")) == "attack":
            return "imp_blood_moon"
        return "imp_ink_dragon"
    if elem == "metal":
        return "imp_sword_lotus"
    return "imp_ink_dragon"


def _proj_res_path(stem: str) -> str:
    return f"res://assets/vfx/projectiles/{stem}.webp"


PB_ELEMENT_TO_PROJECTILE: Dict[str, str] = {
    "fire": "proj_fire_phoenix",
    "water": "proj_water_dragon",
    "wood": "proj_vine_spear",
    "metal": "proj_spirit_sword",
    "earth": "proj_earth_meteor",
    "wind": "proj_wind_crescent",
    "thunder": "proj_lightning_fork",
    "ice": "proj_ice_lance",
    "chaos": "proj_eclipse_orb",
    "soul": "proj_soul_wisp_skull",
    "phys": "proj_talisman_dart",
}


def pick_projectile_sprite(
    art_id: str,
    art_meta: Dict[str, Any],
    recipe: Dict[str, Any],
    sig: Dict[str, Any],
) -> str:
    """Resolve a semantic luminous directional projectile sprite from the 18 canonical textures."""
    kind = str(recipe.get("kind", ""))
    elem = str(recipe.get("element", art_meta.get("element", "phys"))).lower()
    arch = str(recipe.get("archetype", ""))
    prop_id = str(sig.get("prop_id", ""))
    head_style = str(sig.get("head_style", ""))
    support_rig = str(sig.get("support_rig", ""))

    # Build lowercase searchable metadata from art_id, display name, and tags (exclude manual/group name to avoid false positives)
    name = str(art_meta.get("name", recipe.get("name_en", recipe.get("name", ""))))
    tags = {str(t).lower() for t in (art_meta.get("tags") or [])}
    id_name_txt = f"{art_id} {name}".lower()
    art_txt = f"{id_name_txt} {' '.join(sorted(tags))}".lower()
    full_txt = f"{art_txt} {str(art_meta.get('rule', ''))}".lower()

    # Dedicated Phu Bao routing by element (phys/generic falls back to talisman dart)
    if kind == "phu_bao":
        return _proj_res_path(PB_ELEMENT_TO_PROJECTILE.get(elem, "proj_talisman_dart"))

    # Crafted talisman routing: prefer element/weapon match when explicit, else talisman dart
    if kind == "talisman":
        if "sword" in tags or support_rig == "sword_fan" or head_style == "crescent_slash" or has_word(
            art_txt, ("sword", "blade", "canh-kim", "canh_kim")
        ):
            return _proj_res_path("proj_spirit_sword")
        if elem == "thunder" or has_word(art_txt, ("lightning", "thunder")):
            return _proj_res_path("proj_lightning_fork")
        if elem == "fire":
            return _proj_res_path("proj_fire_phoenix")
        if elem == "ice":
            return _proj_res_path("proj_ice_lance")
        if elem == "wind":
            return _proj_res_path("proj_wind_crescent")
        if elem == "wood":
            return _proj_res_path("proj_vine_spear")
        if elem == "earth" and prop_id == "stone_seal":
            return _proj_res_path("proj_earth_meteor")
        if elem == "water" and arch == "tidal_surge":
            return _proj_res_path("proj_water_dragon")
        if arch == "mirror_reflect_prism":
            return _proj_res_path("proj_eclipse_orb")
        return _proj_res_path("proj_talisman_dart")

    # 1. Needles / darts / hidden weapons / acupuncture
    if (
        "needle" in tags
        or "bow" in tags
        or has_word(art_txt, ("needle", "acupuncture", "pin", "dart", "arrow", "quill"))
    ):
        return _proj_res_path("proj_needle_stream")

    # 2. Acoustic / guqin / zither / bell / song / shao / chime / drum
    if (
        "song" in tags
        or "bell" in tags
        or "shao" in tags
        or arch in ("guqin_acoustic_ripples", "bell_shockwave_toll")
        or has_word(
            art_txt,
            ("guqin", "zither", "flute", "bell", "song", "chime", "drum", "shao", "dirge", "chorus", "verse", "chord", "peal", "toll", "voice", "voices", "pipe"),
        )
    ):
        return _proj_res_path("proj_guqin_wave")

    # 3. Blood / crimson harvest / bleed / sickle / scythe
    if (
        "blood" in tags
        or "bleed" in tags
        or arch == "blood_lotus_burst"
        or has_word(art_txt, ("blood", "bloodroot", "bleed", "sanguine", "crimson", "sickle", "scythe", "reap", "marrow"))
    ):
        return _proj_res_path("proj_blood_sickle")

    # 4. Heavy cleaver / saber / dao / axe / halberd / chop
    if (
        "saber" in tags
        or "sabre" in tags
        or "axe" in tags
        or "chop" in tags
        or has_word(art_txt, ("saber", "sabre", "dao", "cleaver", "axe", "halberd", "chop", "broad-saber"))
    ):
        return _proj_res_path("proj_heavy_cleaver")

    # 5. Ice / frost / snow / glacier (use id_name_txt so status tag 'cold' on water arts stays water)
    if (
        elem == "ice"
        or arch == "ice_lance_shatter"
        or has_word(id_name_txt, ("ice", "frost", "snow", "glacier", "glacial", "winter", "freeze", "frozen", "hail", "sleet"))
    ):
        return _proj_res_path("proj_ice_lance")

    # 6. Lightning / thunder / storm / tribulation
    if (
        elem == "thunder"
        or "lightning" in tags
        or "thunder" in tags
        or "tribulation" in tags
        or arch in ("lightning_pillar", "chain_lightning_fork")
        or has_word(art_txt, ("lightning", "thunder", "storm", "tribulation", "bolt", "arc", "shock", "forking"))
    ):
        return _proj_res_path("proj_lightning_fork")

    # 7. Star / astral / constellation / dipper / comet / celestial
    if (
        arch == "starlight_constellation_drop"
        or has_word(art_txt, ("star", "astral", "constellation", "dipper", "comet", "galaxy", "celestial", "astrolabe", "north-star", "cosmos"))
    ):
        return _proj_res_path("proj_star_comet")

    # 8. Spear / lance / pike / harpoon / pierce (wood -> vine_spear, else spear_lance)
    if (
        "spear" in tags
        or "harpoon" in tags
        or "lance" in tags
        or "pierce" in tags
        or arch == "spear_pierce"
        or has_word(art_txt, ("spear", "lance", "pike", "harpoon", "thrust", "pierce", "skewer", "haft"))
    ):
        if elem == "wood" and has_word(art_txt, ("vine", "thorn", "root", "heartwood", "wood")):
            return _proj_res_path("proj_vine_spear")
        return _proj_res_path("proj_spear_lance")

    # 9. Spirit sword / jian / blade / flying-sword
    if (
        "sword" in tags
        or support_rig == "sword_fan"
        or has_word(art_txt, ("sword", "jian", "blade", "flying-sword", "sword-intent", "sheathe", "hilt"))
    ):
        return _proj_res_path("proj_spirit_sword")

    # 10. Eclipse / yin-yang / taiji / moon / mirror / void / chaos / orb / pearl
    if (
        "eclipse" in tags
        or "mirror" in tags
        or "pearl" in tags
        or elem == "chaos"
        or arch in ("eclipse_shadow_tear", "mirror_reflect_prism")
        or has_word(art_txt, ("yin-yang", "taiji", "eclipse", "moon", "lunar", "corona", "void", "mirror", "prism", "chaos", "orb", "pearl", "penumbra", "solstice", "stilled", "hour"))
    ):
        return _proj_res_path("proj_eclipse_orb")

    # 11. Talisman / charm / seal / paper-fu / calligraphy / coin
    if (
        "talisman" in tags
        or "coin" in tags
        or arch == "calligraphy_talisman_stamp"
        or has_word(art_txt, ("talisman", "charm", "paper-fu", "writ", "ledger", "calligraphy", "ink", "brush", "seal", "verdict", "stamp", "coin", "tithe", "debt", "pact"))
    ):
        return _proj_res_path("proj_talisman_dart")

    # 12. Direct declared elemental identity (prevents wood 'spring'/'mist' from drifting to water)
    if elem == "soul":
        return _proj_res_path("proj_soul_wisp_skull")
    if elem == "fire":
        return _proj_res_path("proj_fire_phoenix")
    if elem == "water":
        return _proj_res_path("proj_water_dragon")
    if elem == "wood":
        return _proj_res_path("proj_vine_spear")
    if elem == "wind":
        return _proj_res_path("proj_wind_crescent")
    if elem == "earth":
        return _proj_res_path("proj_earth_meteor")

    # 13. Soul / ghost / phantom / lantern / curse / hex / skull / wisp (for phys/metal)
    if (
        "soul" in tags
        or "curse" in tags
        or arch == "soul_lantern_drain"
        or has_word(art_txt, ("soul", "ghost", "phantom", "nether", "curse", "hex", "skull", "wisp", "lantern", "lamp", "grave", "mourn", "death", "night", "umbral", "dark", "shadow"))
    ):
        return _proj_res_path("proj_soul_wisp_skull")

    # 14. Fire / flame / phoenix / ember / furnace / scorch
    if (
        "fire" in tags
        or arch == "phoenix_sweep"
        or has_word(art_txt, ("fire", "flame", "phoenix", "vermilion", "ember", "blaze", "furnace", "cauldron", "kiln", "hearth", "scorch", "ash", "cinder", "pyre", "heat", "flare", "burn", "coal"))
    ):
        return _proj_res_path("proj_fire_phoenix")

    # 15. Water / tide / wave / river / rain / stream / mist
    if (
        "water" in tags
        or arch == "tidal_surge"
        or has_word(id_name_txt, ("water", "tide", "tidal", "wave", "river", "sea", "rain", "flood", "stream", "brook", "lake", "pool", "well", "cistern", "dew", "mist", "fog"))
    ):
        return _proj_res_path("proj_water_dragon")

    # 16. Wood / vine / bamboo / lotus / flower / root / leaf / herbal / thorn / poison
    if (
        "wood" in tags
        or "poison" in tags
        or arch in ("vine_snare_bloom", "insect_swarm_cloud")
        or has_word(art_txt, ("wood", "vine", "bamboo", "lotus", "flower", "petal", "blossom", "tree", "root", "leaf", "herb", "herbal", "thorn", "bramble", "banyan", "pine", "moss", "grove", "canopy", "seed", "poison", "venom"))
    ):
        return _proj_res_path("proj_vine_spear")

    # 16. Wind / gale / tempest / cyclone / breeze / crane / feather / ribbon
    if (
        elem == "wind"
        or "wind" in tags
        or arch in ("gale_vortex", "spirit_beast_swoop")
        or has_word(art_txt, ("wind", "gale", "tempest", "cyclone", "breeze", "feather", "crane", "heron", "wing", "cloud", "ribbon", "whirl"))
    ):
        return _proj_res_path("proj_wind_crescent")

    # 18. Earth / rock / stone / mountain / meteor / boulder / quake / sand / stele
    if (
        "earth" in tags
        or arch == "meteor_stone_drop"
        or has_word(art_txt, ("earth", "rock", "stone", "mountain", "meteor", "boulder", "quake", "sand", "stele", "millstone", "cairn", "bedrock", "quarry", "anvil", "hammer"))
    ):
        return _proj_res_path("proj_earth_meteor")

    # 18. Golden palm / fist / strike / martial / buddha / knuckle / kick / body
    if (
        "palm" in tags
        or "fist" in tags
        or "body" in tags
        or "physical" in tags
        or arch == "palm_imprint_slam"
        or has_word(art_txt, ("palm", "fist", "strike", "martial", "buddha", "knuckle", "kick", "hand", "body", "slam", "stance", "bulwark"))
        or has_word(full_txt, ("palm", "fist", "strike"))
    ):
        return _proj_res_path("proj_golden_palm")

    # Final coherent fallbacks by prop_id / head_style / element
    if prop_id == "acupuncture_needle" or head_style == "needle_dart":
        return _proj_res_path("proj_needle_stream")
    if prop_id == "guqin_ripple" or head_style == "sonic_ring":
        return _proj_res_path("proj_guqin_wave")
    if prop_id == "star_astrolabe":
        return _proj_res_path("proj_star_comet")
    if prop_id in ("crescent_moon", "mirror_shard"):
        return _proj_res_path("proj_eclipse_orb")
    if prop_id in ("talisman_slip", "ink_brush_stroke", "gold_coin"):
        return _proj_res_path("proj_talisman_dart")
    if head_style == "crescent_slash":
        return _proj_res_path("proj_spirit_sword" if elem == "metal" else "proj_wind_crescent")
    if head_style == "lance_bolt":
        return _proj_res_path("proj_spear_lance")
    if head_style == "seismic_spike":
        return _proj_res_path("proj_earth_meteor")
    if head_style == "swarm_wisp":
        return _proj_res_path("proj_soul_wisp_skull")
    if elem == "metal":
        return _proj_res_path("proj_spirit_sword")
    if elem == "phys":
        return _proj_res_path("proj_golden_palm")
    return _proj_res_path("proj_talisman_dart")


def build_initial_signature(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> Dict[str, Any]:
    tier = int(vr.get("tier", 0))
    role = str(vr.get("cast_role", "attack"))

    path_style = pick_path_style(art_id, vr, cl)
    volley_pattern, projectile_count = pick_volley_and_count(art_id, vr, cl, path_style)
    head_style = pick_head_style(art_id, vr, cl)
    prop_id = pick_prop_id(art_id, vr, cl)
    impact_style = pick_impact_style(art_id, vr, cl)

    heal_stem = pick_heal_flipbook_stem(art_id, vr, cl) if role == "self_heal" else ""
    heal_flipbook = f"res://assets/vfx/flipbooks/{heal_stem}.webp" if heal_stem else ""
    support_rig = pick_support_rig(art_id, vr, cl, heal_stem)

    if tier == 3:
        impact_flipbook = f"res://assets/vfx/flipbooks/t3_{art_id}.webp"
    elif tier == 2:
        if role == "self_heal":
            impact_flipbook = heal_flipbook
        else:
            imp_stem = pick_t2_impact_flipbook_stem(art_id, vr, cl)
            impact_flipbook = f"res://assets/vfx/flipbooks/{imp_stem}.webp"
    else:
        impact_flipbook = ""

    return {
        "path_style": path_style,
        "volley_pattern": volley_pattern,
        "projectile_count": int(projectile_count),
        "head_style": head_style,
        "prop_id": prop_id,
        "impact_style": impact_style,
        "support_rig": support_rig,
        "impact_flipbook": impact_flipbook,
        "heal_flipbook": heal_flipbook,
    }


# ---------------------------------------------------------------------------
# 2b. Semantic Per-Art Sacred-Geometry Mandala Builder & School Collision Breaker
# ---------------------------------------------------------------------------


def pick_mandala_symmetry(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> int:
    head_txt, _, tags = build_art_context(art_id, vr, cl)
    elem = str(vr.get("element", "phys")).lower()
    arch = str(vr.get("archetype", ""))

    if has_word(head_txt, ("north-star", "dipper", "constellation", "astrolabe", "seven", "seventh", "star", "starlight", "celestial")) or arch == "starlight_constellation_drop":
        return 7
    if has_word(head_txt, ("hour", "stilled", "time", "ledger", "clock", "twelve", "year", "years", "season", "cycle", "epoch", "calendar")):
        return 12
    if has_word(head_txt, ("nine", "ninth", "phoenix", "verdict", "heaven", "heavenly", "tribulation", "imperial", "dragon")) or arch == "phoenix_sweep":
        return 9
    if has_word(head_txt, ("thousand", "ten-thousand", "ten", "hundred", "myriad", "barrage", "swarm", "volley")) or arch in ("sword_rain_barrage", "insect_swarm_cloud"):
        return 10
    if has_word(head_txt, ("ice", "frost", "snow", "glacier", "glacial", "lotus", "mirror", "prism", "crystal", "six", "flower", "bloom", "petal", "bamboo", "jade", "wood")) or elem in ("ice", "wood") or arch in ("ice_lance_shatter", "mirror_reflect_prism", "vine_snare_bloom"):
        return 6
    if has_word(head_txt, ("earth", "mountain", "stele", "millstone", "stone", "bedrock", "quarry", "wall", "anvil", "pillar", "four", "square", "fortress", "cairn", "anchor")) or elem == "earth" or arch in ("meteor_stone_drop", "palm_imprint_slam"):
        return 4
    if has_word(head_txt, ("soul", "chaos", "eclipse", "void", "shadow", "night", "dark", "umbral", "penumbra", "moon", "lunar", "three", "triple", "ghost", "lantern", "lamp", "blood")) or elem in ("soul", "chaos") or arch in ("eclipse_shadow_tear", "soul_lantern_drain", "blood_lotus_burst"):
        return 3
    if has_word(head_txt, ("fire", "five", "metal", "furnace", "cauldron", "flame", "ember", "ash", "forge", "alchemy", "gold", "coin", "brazier", "kiln", "scorch")) or elem in ("fire", "metal"):
        return 5
    if has_word(head_txt, ("bagua", "eight", "sword", "blade", "wind", "gale", "water", "tide", "wave", "thunder", "lightning", "song", "bell", "guqin")) or elem in ("wind", "water", "thunder"):
        return 8
    return 8


def pick_mandala_inner_motif(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> int:
    head_txt, _, tags = build_art_context(art_id, vr, cl)
    elem = str(vr.get("element", "phys")).lower()
    arch = str(vr.get("archetype", ""))
    role = str(vr.get("cast_role", "attack"))

    # 3: Concentric Guqin/Bell Acoustic Sound-Rings + glowing harmonic chord nodes
    if "song" in tags or "bell" in tags or "shao" in tags or arch in ("guqin_acoustic_ripples", "bell_shockwave_toll") or has_word(
        head_txt, ("guqin", "zither", "song", "bell", "chord", "verse", "peal", "toll", "echo", "voice", "voices", "chorus", "dirge", "drum", "shao", "pipe")
    ):
        return 3
    # 2: Sun-and-Moon Eclipse Crescent Halo
    if "eclipse" in tags or "light" in tags or elem in ("soul", "chaos") or arch in ("eclipse_shadow_tear", "soul_lantern_drain") or has_word(
        head_txt, ("moon", "lunar", "crescent", "eclipse", "sun", "corona", "penumbra", "shadow", "night", "dawn", "dusk", "lantern", "lamp", "soul", "void", "dark")
    ):
        return 2
    # 5: Crystalline Diamond / Frost-Hex Lattice Web
    if elem == "ice" or "mirror" in tags or arch in ("ice_lance_shatter", "mirror_reflect_prism") or has_word(
        head_txt, ("ice", "frost", "snow", "glacier", "glacial", "sleet", "hail", "mirror", "prism", "crystal", "glass", "refract", "winter", "cold", "frozen")
    ):
        return 5
    # 1: Blooming N-Petal Sacred Lotus Mandala
    if role == "self_heal" or elem == "wood" or arch in ("blood_lotus_burst", "vine_snare_bloom") or has_word(
        head_txt, ("lotus", "petal", "bloom", "blossom", "flower", "herb", "spring", "bamboo", "vine", "apricot", "peach", "grove", "canopy", "moss", "seedling", "rebirth")
    ):
        return 1
    # 4: Sharp Razor Sword-Cross / Bladed Radiant Crest
    if "sword" in tags or "saber" in tags or "sabre" in tags or "spear" in tags or "needle" in tags or "axe" in tags or arch in (
        "single_slash", "cross_x_cleave", "crescent_wave", "triple_flurry", "spear_pierce", "sword_rain_barrage", "giant_descending_blade"
    ) or has_word(head_txt, ("sword", "blade", "sabre", "saber", "spear", "lance", "axe", "needle", "cleave", "slash", "pierce", "edge", "cut", "sharp")):
        return 4
    # 7: Square Imperial Seal / Labyrinth Key-Frame Geometry
    if "seal" in tags or elem == "earth" or arch in ("calligraphy_talisman_stamp", "palm_imprint_slam", "meteor_stone_drop") or has_word(
        head_txt, ("seal", "stele", "ledger", "verdict", "writ", "stamp", "earth", "mountain", "stone", "millstone", "bedrock", "furnace", "cauldron", "coin", "ink", "brush", "wall", "anvil", "fortress", "palm", "fist", "body")
    ):
        return 7
    # 6: Swirling Spiral Taiji / Vortex Current arms
    if elem in ("wind", "water") or "movement" in tags or arch in ("gale_vortex", "tidal_surge", "chain_bind_pull") or has_word(
        head_txt, ("wind", "gale", "vortex", "spiral", "whirl", "water", "tide", "tidal", "wave", "river", "brook", "stream", "cloud", "mist", "ribbon", "sleeve", "coil", "chain", "stride", "crane")
    ):
        return 6
    # 0: Overlapping counter-rotated N-gon Daoist Star (bagua/formation/talisman/thunder/fire/star)
    return 0


def pick_mandala_outer_band(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> int:
    head_txt, _, tags = build_art_context(art_id, vr, cl)
    elem = str(vr.get("element", "phys")).lower()
    arch = str(vr.get("archetype", ""))
    role = str(vr.get("cast_role", "attack"))

    # 1: Orbiting Constellation Star-Beads & celestial arcs
    if elem in ("soul", "chaos") or "light" in tags or arch in ("starlight_constellation_drop", "eclipse_shadow_tear", "soul_lantern_drain", "mirror_reflect_prism", "guqin_acoustic_ripples") or has_word(
        head_txt, ("star", "constellation", "astrolabe", "dipper", "moon", "eclipse", "celestial", "lantern", "lamp", "mirror", "prism", "corona", "guqin", "song")
    ):
        return 1
    # 5: Flowing Flame-Lick / Water-Wave Outer Rim
    if elem in ("fire", "water") or arch in ("phoenix_sweep", "tidal_surge") or has_word(
        head_txt, ("fire", "flame", "ember", "phoenix", "ash", "scorch", "burn", "water", "tide", "wave", "river", "rain", "surge", "brook", "stream", "spring")
    ):
        return 5
    # 3: Razor Sword-Tip / Sawtooth Radiant Spikes
    if elem in ("ice", "metal") or "sword" in tags or "spear" in tags or "needle" in tags or "blood" in tags or "poison" in tags or arch in (
        "single_slash", "cross_x_cleave", "spear_pierce", "sword_rain_barrage", "giant_descending_blade", "ice_lance_shatter", "blood_lotus_burst"
    ) or has_word(head_txt, ("sword", "blade", "spear", "lance", "ice", "frost", "thorn", "needle", "spike", "crimson", "blood", "cleave", "pierce")):
        return 3
    # 4: Double-Engraved Runic Key-Fret / Seal Notches
    if elem == "earth" or "seal" in tags or "coin" in tags or "chain" in tags or arch in ("calligraphy_talisman_stamp", "meteor_stone_drop", "palm_imprint_slam", "chain_bind_pull", "bell_shockwave_toll") or has_word(
        head_txt, ("seal", "stele", "ledger", "verdict", "earth", "stone", "mountain", "coin", "furnace", "cauldron", "ink", "brush", "wall", "chain", "bell", "palm", "body")
    ):
        return 4
    # 2: Scalloped Cloud / Lotus-Petal Filigree Crest
    if elem in ("wood", "wind") or role in ("self_heal", "self_cleanse") or arch in ("gale_vortex", "vine_snare_bloom", "spirit_beast_swoop") or has_word(
        head_txt, ("lotus", "petal", "cloud", "wind", "gale", "crane", "feather", "ribbon", "sleeve", "mist", "herb", "bamboo", "flower", "bloom", "leaf", "wood")
    ):
        return 2
    # 0: Classical 3-Bar Bagua Trigram Dashes
    return 0


def pick_mandala_ring_count(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any], tier: int, pb_tier: int = 0) -> int:
    head_txt, _, tags = build_art_context(art_id, vr, cl)
    arch = str(vr.get("archetype", ""))
    role = str(vr.get("cast_role", "attack"))
    is_array_like = (
        bool(tags & {"formation", "seal", "talisman", "stance", "bell", "song"})
        or arch in ("bagua_array_lock", "calligraphy_talisman_stamp", "starlight_constellation_drop", "guqin_acoustic_ripples", "bell_shockwave_toll")
        or has_word(head_txt, ("array", "formation", "bagua", "seal", "talisman", "constellation", "astrolabe", "hour", "ledger", "verdict", "imperial", "tribulation"))
    )
    eff_tier = max(tier, pb_tier)
    if eff_tier >= 4:
        return 4
    if eff_tier == 3:
        if is_array_like or role in ("self_stance", "self_buff", "debuff_curse") or (stable_int(art_id + ":rc3") % 2 == 0):
            return 4
        return 3
    if eff_tier == 2:
        if is_array_like:
            return 4 if (stable_int(art_id + ":rc2") % 3 == 0) else 3
        return 3
    if eff_tier == 1:
        return 3 if is_array_like else 2
    return 2


def pick_mandala_spin_speed(art_id: str, vr: Dict[str, Any], cl: Dict[str, Any]) -> float:
    head_txt, _, tags = build_art_context(art_id, vr, cl)
    elem = str(vr.get("element", "phys")).lower()
    role = str(vr.get("cast_role", "attack"))
    h_frac = (stable_int(art_id + ":mspin") % 1000) / 999.0

    # Dignified 0.50..0.75 for Earth / Stele / Stance / Heavy / Slow / Seal
    if (
        elem == "earth"
        or role == "self_stance"
        or "heavy" in tags
        or "slow" in tags
        or has_word(head_txt, ("stele", "mountain", "stone", "millstone", "bedrock", "stance", "wall", "anchor", "still", "stilled", "calm", "sleep"))
    ):
        val = 0.50 + 0.25 * h_frac
    # Crisp 1.20..1.80 for Thunder / Wind / Sword / Quick / Needle / Fire
    elif (
        elem in ("thunder", "wind")
        or "quick" in tags
        or "sword" in tags
        or "needle" in tags
        or "movement" in tags
        or has_word(head_txt, ("thunder", "lightning", "storm", "wind", "gale", "vortex", "sword", "blade", "quick", "flash", "dart", "flick", "whirl", "flurry"))
    ):
        val = 1.20 + 0.60 * h_frac
    elif elem == "fire":
        val = 1.05 + 0.45 * h_frac
    else:
        val = 0.80 + 0.38 * h_frac
    return round(max(0.45, min(1.85, val)), 2)


def _hex_to_rgb(hex_str: str) -> Tuple[int, int, int]:
    s = hex_str.strip().lstrip("#")
    if len(s) != 6:
        return (216, 176, 98)
    try:
        return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))
    except ValueError:
        return (216, 176, 98)


def _rgb_to_hex(rgb: Tuple[int, int, int]) -> str:
    r, g, b = (max(0, min(255, int(round(c)))) for c in rgb)
    return f"#{r:02X}{g:02X}{b:02X}"


def _rgb_dist(hex_a: str, hex_b: str) -> float:
    ra, ga, ba = _hex_to_rgb(hex_a)
    rb, gb, bb = _hex_to_rgb(hex_b)
    return ((ra - rb) ** 2 + (ga - gb) ** 2 + (ba - bb) ** 2) ** 0.5


def _brighten_for_additive(hex_str: str, fallback: str = "#D8B062") -> str:
    """Lift dark icon primary hues so additive casting arrays remain luminous while keeping hue."""
    s = hex_str.strip()
    if len(s) != 7 or not s.startswith("#"):
        return fallback
    r, g, b = _hex_to_rgb(s)
    hi = max(r, g, b)
    if hi < 18:
        return fallback
    if hi < 192:
        scale = 204.0 / float(hi)
        r = min(245, int(round(r * scale)))
        g = min(245, int(round(g * scale)))
        b = min(245, int(round(b * scale)))
    return _rgb_to_hex((r, g, b))


T3_STAGE3_IDS = frozenset(
    {
        "tribulation-seal",
        "thunder-ninth-verdict",
        "frozen-hour-seal",
        "twin-orb-convergence",
        "north-star-writ",
        "water-abyss-seal-descends",
    }
)
T3_STAGE2_IDS = frozenset(
    {
        "corona-lance-of-totality",
        "through-the-mountain",
        "eclipse-mirror-reflection",
        "penumbra-mirror-ward",
        "stilled-instant",
        "soul-song-seal-ledger-stamp",
        "force-chaos-foreclose",
        "the-pivot-does-not-turn",
        "umbral-eclipse-shroud",
        "earth-mountain-presses-sky",
        "the-night-is-long",
    }
)
T3_STAGE0_IDS = frozenset(
    {
        "aftershock-slam",
        "body-splitting-the-mountain",
        "millstone-palm",
        "crane-edge-draw",
        "broken-sleeve-stroke",
        "ash-feather-gale",
        "wind-heron-takes-wing",
        "general-last-coin-flick",
        "the-wave-comes-back",
        "sleet-volley",
        "quarry-offering",
        "stone-warden-call",
        "blade-thousand-cut-return",
        "nine-shao-fifth-movement",
    }
)
NON_COMBAT_TALISMAN_IDS = frozenset({"than_hanh", "an_than", "suc_dia", "pha_canh"})


def pick_mandala_stages(
    art_id: str,
    vr: Dict[str, Any],
    cl: Dict[str, Any],
    path_style: str = "",
    pb_tier: int = 0,
) -> int:
    tier = int(vr.get("tier", 0))
    kind = str(vr.get("kind", ""))
    # Phu Bao & Talismans: only phu_bao_t4 gets 2 stages; utility talismans get 0
    if kind == "phu_bao":
        return 2 if (art_id == "phu_bao_t4" or pb_tier >= 4) else 1
    if kind == "talisman":
        return 0 if art_id in NON_COMBAT_TALISMAN_IDS else 1

    if tier <= 0:
        return 0

    tags = {str(t).lower() for t in (cl.get("tags") or [])}
    arch = str(vr.get("archetype", ""))
    role = str(vr.get("cast_role", "attack"))
    elem = str(vr.get("element", "phys")).lower()

    if tier == 1:
        # ~25-35 arts: ONLY dedicated formation/array/talisman/bagua_array_lock/mirror_reflect_prism spells
        if bool(tags & {"formation", "array", "talisman"}) or arch == "mirror_reflect_prism":
            return 1
        if arch == "bagua_array_lock" and not bool(tags & {"physical", "staff", "stance", "movement"}):
            return 1
        return 0

    if tier == 2:
        # Rare (10-14): flagship Tier-2 formations/arrays with beam/constellation/mirror/bagua/lightning_pillar
        if bool(tags & {"formation", "array"}) and (
            path_style == "qi_beam"
            or arch
            in {
                "bagua_array_lock",
                "mirror_reflect_prism",
                "starlight_constellation_drop",
                "lightning_pillar",
            }
        ):
            return 2
        spell_lock = {
            "formation",
            "array",
            "seal",
            "talisman",
            "song",
            "bell",
            "shao",
            "curse",
            "stance",
            "eclipse",
            "mirror",
        }
        is_raw_martial = (
            (bool(tags & (RAW_PHYS_MANDALA_TAGS | {"beast"})) and not bool(tags & {"formation", "array", "talisman"}))
            or ("quick" in tags and not bool(tags & {"seal", "talisman", "song", "bell", "shao"}))
            or (elem == "phys" and role == "attack" and not bool(tags & {"seal", "talisman", "song", "bell", "shao", "curse", "stance"}))
            or (bool(tags & {"sword", "poison"}) and role == "attack" and not bool(tags & spell_lock))
            or (
                arch
                in {
                    "single_slash",
                    "cross_x_cleave",
                    "triple_flurry",
                    "palm_imprint_slam",
                    "spirit_beast_swoop",
                    "giant_descending_blade",
                    "sword_rain_barrage",
                    "tidal_surge",
                    "gale_vortex",
                    "crescent_wave",
                    "meteor_stone_drop",
                    "spear_pierce",
                }
                and not bool(tags & spell_lock)
            )
        )
        return 0 if is_raw_martial else 1

    # Tier 3: ultra-rare 6 ultimates (3), rare 11 focused beams/mirrors/grand seals (2), 26 sovereign (1), 14 raw martial (0)
    if art_id in T3_STAGE3_IDS:
        return 3
    if art_id in T3_STAGE2_IDS:
        return 2
    if art_id in T3_STAGE0_IDS:
        return 0
    return 1


def build_initial_mandala(
    art_id: str, vr: Dict[str, Any], cl: Dict[str, Any], path_style: str = "", pb_tier: int = 0
) -> Dict[str, Any]:
    tier = int(vr.get("tier", 0))
    return {
        "symmetry_n": pick_mandala_symmetry(art_id, vr, cl),
        "inner_motif": pick_mandala_inner_motif(art_id, vr, cl),
        "outer_band_style": pick_mandala_outer_band(art_id, vr, cl),
        "ring_count": pick_mandala_ring_count(art_id, vr, cl, tier, pb_tier),
        "spin_speed": pick_mandala_spin_speed(art_id, vr, cl),
        "stages": pick_mandala_stages(art_id, vr, cl, path_style=path_style, pb_tier=pb_tier),
    }


def _pick_distinct(
    candidates: Sequence[int], used: Sequence[int], fallback_pool: Sequence[int], salt_key: str
) -> int:
    filtered = [c for c in candidates if c not in used]
    if filtered:
        return filtered[stable_int(salt_key) % len(filtered)]
    rem = [c for c in fallback_pool if c not in used]
    return rem[stable_int(salt_key + ":fb") % len(rem)] if rem else fallback_pool[0]


def enrich_mandala_palettes_and_variants(
    art_id: str, vr: Dict[str, Any], mandala: Dict[str, Any]
) -> None:
    """Stamp complexity, sub_circles, contrasting 3-tone base palette, and per-stage contrasting stage_variants."""
    tier = int(vr.get("tier", 0))
    elem = str(vr.get("element", "phys")).lower()
    stages = int(mandala.get("stages", 0))
    h = stable_int(art_id + ":mvar")

    # Stage 0 / base colors: art's luminous icon_primary_hex + contrasting Xianxia mineral accent + warm ivory core
    raw_pri = str(vr.get("icon_primary_hex", "")).strip()
    if not raw_pri:
        raw_pri = ELEMENT_PALETTE.get(elem, ("#D8B062", "#FFF2CC", "#3E2F1A"))[0]
    s0_pri = _brighten_for_additive(raw_pri, ELEMENT_PALETTE.get(elem, ("#D8B062", "#FFF2CC", "#3E2F1A"))[0])

    s0_acc_pool = STAGE0_ACCENT_CANDIDATES.get(elem, STAGE0_ACCENT_CANDIDATES["phys"])
    s0_mode, s0_acc = s0_acc_pool[h % len(s0_acc_pool)]
    if _rgb_dist(s0_pri, s0_acc) < 72.0:
        for alt_mode, alt_acc in s0_acc_pool:
            if _rgb_dist(s0_pri, alt_acc) >= 72.0:
                s0_mode, s0_acc = alt_mode, alt_acc
                break
        else:
            s0_mode, s0_acc = ("cinnabar_seal", "#E05238") if _rgb_dist(s0_pri, "#E05238") >= 72.0 else ("mineral_jade", "#4FD6A0")
    s0_core = "#FFF4D4" if elem not in ("ice", "water") else "#ECF9FF"

    base_complexity = round(0.92 if tier >= 3 else (0.86 if tier == 2 else 0.78), 2)
    base_sub_circles = round(
        (0.88 if (h % 3 != 0) else 0.72) if tier >= 3 else ((0.78 if (h % 2 == 0) else 0.62) if tier == 2 else 0.56),
        2,
    )

    mandala["complexity"] = base_complexity
    mandala["sub_circles"] = base_sub_circles
    mandala["primary_hex"] = s0_pri
    mandala["accent_hex"] = s0_acc
    mandala["core_hex"] = s0_core

    if stages < 2:
        mandala.pop("stage_variants", None)
        return

    sym0 = int(mandala["symmetry_n"])
    mot0 = int(mandala["inner_motif"])
    out0 = int(mandala["outer_band_style"])
    rng0 = int(mandala["ring_count"])

    variants: List[Dict[str, Any]] = [
        {
            "symmetry_n": sym0,
            "inner_motif": mot0,
            "outer_band_style": out0,
            "ring_count": rng0,
            "sub_circles": base_sub_circles,
            "complexity": base_complexity,
            "color_mode": f"sovereign_{s0_mode}",
            "primary_hex": s0_pri,
            "accent_hex": s0_acc,
            "core_hex": s0_core,
        }
    ]

    # Stage 1: strictly different symmetry, inner_motif, outer_band_style, AND genuinely contrasting color palette
    sym1 = _pick_distinct(MANDALA_SYM_CONTRAST.get(sym0, MANDALA_SYMMETRIES), (sym0,), MANDALA_SYMMETRIES, f"{art_id}:s1:sym")
    mot1 = _pick_distinct(MANDALA_MOTIF_CONTRAST.get(mot0, MANDALA_INNER_MOTIFS), (mot0,), MANDALA_INNER_MOTIFS, f"{art_id}:s1:mot")
    out1 = _pick_distinct(MANDALA_OUTER_CONTRAST.get(out0, MANDALA_OUTER_STYLES), (out0,), MANDALA_OUTER_STYLES, f"{art_id}:s1:out")
    rng1 = 3 if rng0 == 4 else (2 if rng0 == 3 and (h % 2 == 0) else (4 if rng0 == 3 else 3))

    s1_pool = STAGE1_CONTRAST_PALETTES.get(elem, STAGE1_CONTRAST_PALETTES["phys"])
    s1_start = (h >> 3) % len(s1_pool)
    s1_pick = s1_pool[s1_start]
    best_dist = _rgb_dist(s0_pri, s1_pick[1])
    if best_dist < 78.0:
        for offset in range(len(s1_pool)):
            cand = s1_pool[(s1_start + offset) % len(s1_pool)]
            d = _rgb_dist(s0_pri, cand[1])
            if d > best_dist:
                best_dist = d
                s1_pick = cand
            if d >= 78.0:
                break
        if best_dist < 78.0:
            # Guaranteed contrasting fallback if art's icon_primary_hex closely matches all element stage-1 primaries
            for fb in (
                ("mineral_jade", "#4FD6A0", "#E6BE58", "#F2FFF6"),
                ("cinnabar_seal", "#E05238", "#DCE8F8", "#FFF4E4"),
                ("spectral_violet", "#A46CF0", "#E8BE5A", "#F6EEFF"),
            ):
                if _rgb_dist(s0_pri, fb[1]) >= 85.0:
                    s1_pick = fb
                    break

    variants.append(
        {
            "symmetry_n": sym1,
            "inner_motif": mot1,
            "outer_band_style": out1,
            "ring_count": rng1,
            "sub_circles": round(0.62 if (h % 2 == 0) else 0.74, 2),
            "complexity": round(0.84 if tier >= 3 else 0.80, 2),
            "color_mode": s1_pick[0],
            "primary_hex": s1_pick[1],
            "accent_hex": s1_pick[2],
            "core_hex": s1_pick[3],
        }
    )

    if stages >= 3:
        # Stage 2: blazing incandescent focusing aperture — distinct pattern & color from BOTH Stage 0 and Stage 1
        sym2 = _pick_distinct(
            MANDALA_SYM_CONTRAST.get(sym1, MANDALA_SYMMETRIES),
            (sym0, sym1),
            MANDALA_SYMMETRIES,
            f"{art_id}:s2:sym",
        )
        mot2 = _pick_distinct(
            MANDALA_MOTIF_CONTRAST.get(mot1, MANDALA_INNER_MOTIFS),
            (mot0, mot1),
            MANDALA_INNER_MOTIFS,
            f"{art_id}:s2:mot",
        )
        out2 = _pick_distinct(
            MANDALA_OUTER_CONTRAST.get(out1, MANDALA_OUTER_STYLES),
            (out0, out1),
            MANDALA_OUTER_STYLES,
            f"{art_id}:s2:out",
        )
        rng2 = 2 if rng1 >= 3 else 3

        s2_pool = STAGE2_APERTURE_PALETTES.get(elem, STAGE2_APERTURE_PALETTES["phys"])
        s2_start = (h >> 5) % len(s2_pool)
        s2_pick = s2_pool[s2_start]
        if _rgb_dist(s1_pick[1], s2_pick[1]) < 65.0 or _rgb_dist(s0_pri, s2_pick[1]) < 65.0:
            alt2 = s2_pool[(s2_start + 1) % len(s2_pool)]
            if min(_rgb_dist(s1_pick[1], alt2[1]), _rgb_dist(s0_pri, alt2[1])) > min(
                _rgb_dist(s1_pick[1], s2_pick[1]), _rgb_dist(s0_pri, s2_pick[1])
            ):
                s2_pick = alt2

        variants.append(
            {
                "symmetry_n": sym2,
                "inner_motif": mot2,
                "outer_band_style": out2,
                "ring_count": rng2,
                "sub_circles": round(0.38 if (h % 2 == 0) else 0.48, 2),
                "complexity": 0.78,
                "color_mode": s2_pick[0],
                "primary_hex": s2_pick[1],
                "accent_hex": s2_pick[2],
                "core_hex": s2_pick[3],
            }
        )

    mandala["stage_variants"] = variants


def mandala_geom_tuple(m: Dict[str, Any]) -> Tuple[int, int, int, int]:
    return (
        int(m["symmetry_n"]),
        int(m["inner_motif"]),
        int(m["outer_band_style"]),
        int(m["ring_count"]),
    )


def candidate_mandala_combos(art_id: str, m: Dict[str, Any]) -> List[Tuple[int, int, int, int]]:
    """Deterministic minimum-Hamming-distance perturbation candidates for (sym, inner, outer, rings)."""
    s0, i0, o0, r0 = mandala_geom_tuple(m)

    def ordered(vals: Tuple[int, ...], first: int, salt: int) -> List[int]:
        rest = [v for v in vals if v != first]
        rest.sort(key=lambda v: stable_int(f"{art_id}:md:{salt}:{v}"))
        return [first] + rest

    syms = ordered(MANDALA_SYMMETRIES, s0, 13)
    inners = ordered(MANDALA_INNER_MOTIFS, i0, 29)
    outers = ordered(MANDALA_OUTER_STYLES, o0, 43)
    rings = ordered(MANDALA_RING_COUNTS, r0, 59)

    combos: List[Tuple[int, int, int, int]] = []
    # Distance 1: prefer outer band & ring_count first, then inner motif, then symmetry
    for o in outers[1:]:
        combos.append((s0, i0, o, r0))
    for r in rings[1:]:
        combos.append((s0, i0, o0, r))
    for i in inners[1:]:
        combos.append((s0, i, o0, r0))
    for s in syms[1:]:
        combos.append((s, i0, o0, r0))
    # Distance 2
    for o in outers[1:]:
        for r in rings[1:]:
            combos.append((s0, i0, o, r))
    for i in inners[1:]:
        for o in outers[1:]:
            combos.append((s0, i, o, r0))
    for s in syms[1:]:
        for o in outers[1:]:
            combos.append((s, i0, o, r0))
    for s in syms[1:]:
        for i in inners[1:]:
            combos.append((s, i, o0, r0))
    for s in syms[1:]:
        for r in rings[1:]:
            combos.append((s, i0, o0, r))
    for i in inners[1:]:
        for r in rings[1:]:
            combos.append((s0, i, o0, r))
    # Distance 3 fallback
    for s in syms[1:]:
        for i in inners[1:]:
            for o in outers[1:]:
                combos.append((s, i, o, r0))
    for s in syms[1:]:
        for i in inners[1:]:
            for o in outers[1:]:
                for r in rings[1:]:
                    combos.append((s, i, o, r))
    return combos


def break_mandala_collisions(
    records: Dict[str, Dict[str, Any]],
    mandalas: Dict[str, Dict[str, Any]],
) -> Dict[str, Any]:
    """Ensure ZERO two arts in the same school (group) share (symmetry_n, inner_motif, outer_band_style, ring_count)."""
    sorted_ids = sorted(records.keys())
    before_dups = 0
    before_named_dups = 0
    by_grp_before: Dict[str, set] = defaultdict(set)
    for aid in sorted_ids:
        grp = str(records[aid].get("group", ""))
        gt = mandala_geom_tuple(mandalas[aid])
        if gt in by_grp_before[grp]:
            before_dups += 1
            if grp != "":
                before_named_dups += 1
        by_grp_before[grp].add(gt)

    # Higher tier keeps pristine semantic mandala first
    priority_ids = sorted(
        sorted_ids, key=lambda aid: (-int(records[aid].get("tier", 0)), aid)
    )
    used_in_grp: Dict[str, set] = defaultdict(set)
    adjusted = 0
    for aid in priority_ids:
        grp = str(records[aid].get("group", ""))
        m = mandalas[aid]
        gt = mandala_geom_tuple(m)
        if gt not in used_in_grp[grp]:
            used_in_grp[grp].add(gt)
            continue
        for s, i, o, r in candidate_mandala_combos(aid, m):
            cand = (s, i, o, r)
            if cand not in used_in_grp[grp]:
                m["symmetry_n"] = s
                m["inner_motif"] = i
                m["outer_band_style"] = o
                m["ring_count"] = r
                used_in_grp[grp].add(cand)
                adjusted += 1
                break

    after_dups = 0
    after_named_dups = 0
    by_grp_after: Dict[str, set] = defaultdict(set)
    unique_global = set()
    for aid in sorted_ids:
        grp = str(records[aid].get("group", ""))
        gt = mandala_geom_tuple(mandalas[aid])
        if gt in by_grp_after[grp]:
            after_dups += 1
            if grp != "":
                after_named_dups += 1
        by_grp_after[grp].add(gt)
        unique_global.add(gt)

    return {
        "total": len(sorted_ids),
        "before_dups_all": before_dups,
        "before_dups_named": before_named_dups,
        "after_dups_all": after_dups,
        "after_dups_named": after_named_dups,
        "adjusted": adjusted,
        "unique_global": len(unique_global),
    }


# ---------------------------------------------------------------------------
# 3. Deterministic Collision Breaker
# ---------------------------------------------------------------------------


def school_tuple(role: str, sig: Dict[str, Any]) -> Tuple[str, str, str, str, str, str, str]:
    return (
        role,
        sig["path_style"],
        sig["volley_pattern"],
        sig["head_style"],
        sig["prop_id"],
        sig["impact_style"],
        sig["support_rig"],
    )


def visual_5tuple(sig: Dict[str, Any]) -> Tuple[str, str, str, str, str]:
    return (
        sig["path_style"],
        sig["volley_pattern"],
        sig["head_style"],
        sig["prop_id"],
        sig["impact_style"],
    )


def candidate_secondary_combos(
    art_id: str, sig: Dict[str, Any], tier: int, tags: set[str]
) -> List[Tuple[str, str, str]]:
    """Generate deterministic, thematically ordered (path_style, volley_pattern, impact_style) candidates.

    Keeps prop_id, head_style, support_rig, impact_flipbook, and heal_flipbook 100% untouched!
    """
    h = stable_int(art_id + ":diversify")

    # Rotate path/volley/impact pools starting from the semantic pick so nearby variants try first
    p0 = sig["path_style"]
    v0 = sig["volley_pattern"]
    i0 = sig["impact_style"]

    # Deterministic permutation of remaining values
    def ordered_pool(all_vals: Tuple[str, ...], first: str, salt: int) -> List[str]:
        rest = [v for v in all_vals if v != first]
        rest.sort(key=lambda v: stable_int(f"{art_id}:{salt}:{v}"))
        return [first] + rest

    paths = ordered_pool(PATH_STYLES, p0, 11)
    volleys = ordered_pool(VOLLEY_PATTERNS, v0, 23)
    impacts = ordered_pool(IMPACT_STYLES, i0, 37)

    # Order combos by minimum Hamming distance from (p0, v0, i0):
    # First vary 1 axis (path, then volley, then impact), then 2 axes, then all 3
    combos: List[Tuple[str, str, str]] = []
    # Distance 1: vary path only, then impact only, then volley only
    for p in paths[1:]:
        combos.append((p, v0, i0))
    for imp in impacts[1:]:
        combos.append((p0, v0, imp))
    for v in volleys[1:]:
        combos.append((p0, v, i0))
    # Distance 2: vary path + impact, path + volley, volley + impact
    for p in paths[1:]:
        for imp in impacts[1:]:
            combos.append((p, v0, imp))
    for p in paths[1:]:
        for v in volleys[1:]:
            combos.append((p, v, i0))
    for v in volleys[1:]:
        for imp in impacts[1:]:
            combos.append((p0, v, imp))
    # Distance 3: full space fallback
    for p in paths[1:]:
        for v in volleys[1:]:
            for imp in impacts[1:]:
                combos.append((p, v, imp))

    # Light deterministic offset inside distance-1 block if desired is already handled by ordered_pool
    _ = (h, tier, tags)
    return combos


def break_collisions(
    vfx_arts: Dict[str, Dict[str, Any]],
    cl_arts: Dict[str, Dict[str, Any]],
    signatures: Dict[str, Dict[str, Any]],
) -> Dict[str, Any]:
    """Resolve all same-school collisions (MUST BE 0) and diversify crowded buckets to >=90% unique."""
    sorted_ids = sorted(vfx_arts.keys())

    # Capture BEFORE stats
    before_school_dups = 0
    before_named_school_dups = 0
    by_grp_before: Dict[str, set] = defaultdict(set)
    for aid in sorted_ids:
        grp = str(vfx_arts[aid].get("group", ""))
        st = school_tuple(str(vfx_arts[aid].get("cast_role", "attack")), signatures[aid])
        if st in by_grp_before[grp]:
            before_school_dups += 1
            if grp != "":
                before_named_school_dups += 1
        by_grp_before[grp].add(st)

    before_bucket_counts: Counter = Counter()
    before_global_7 = set()
    before_global_5 = set()
    for aid in sorted_ids:
        role = str(vfx_arts[aid].get("cast_role", "attack"))
        elem = str(vfx_arts[aid].get("element", "phys"))
        v5 = visual_5tuple(signatures[aid])
        before_bucket_counts[(role, elem, v5)] += 1
        before_global_7.add(school_tuple(role, signatures[aid]))
        before_global_5.add(v5)
    max_bucket_before = max(before_bucket_counts.values()) if before_bucket_counts else 0

    # Pass A: Zero same-school collisions across ALL 236 groups (235 named schools + "" ungrouped)
    # Process higher-tier arts first so Tier 3 / Tier 2 keep their pristine initial semantic picks.
    tier_priority_ids = sorted(
        sorted_ids, key=lambda aid: (-int(vfx_arts[aid].get("tier", 0)), aid)
    )
    used_in_group: Dict[str, set] = defaultdict(set)
    pass_a_adjusted = 0

    for aid in tier_priority_ids:
        vr = vfx_arts[aid]
        cl = cl_arts[aid]
        grp = str(vr.get("group", ""))
        role = str(vr.get("cast_role", "attack"))
        tier = int(vr.get("tier", 0))
        tags = {str(t).lower() for t in (cl.get("tags") or [])}
        sig = signatures[aid]
        st = school_tuple(role, sig)

        if st not in used_in_group[grp]:
            used_in_group[grp].add(st)
            continue

        # Collision in this group -> walk deterministic secondary-axis candidates
        h = stable_int(aid + ":passA")
        for p, v, imp in candidate_secondary_combos(aid, sig, tier, tags):
            cand_sig = dict(sig)
            cand_sig["path_style"] = p
            cand_sig["volley_pattern"] = v
            cand_sig["impact_style"] = imp
            cand_sig["projectile_count"] = coherent_count_for_volley(v, tier, tags, h)
            cand_st = school_tuple(role, cand_sig)
            if cand_st not in used_in_group[grp]:
                signatures[aid] = cand_sig
                used_in_group[grp].add(cand_st)
                pass_a_adjusted += 1
                break

    # Pass B: Diversify any (cast_role, element) bucket with >1 identical 5-tuple AND lift global uniqueness >= 95%
    # Re-index group occupancy and bucket occupancy, keeping Tier 3 / Tier 2 untouched whenever possible
    used_in_group = defaultdict(set)
    bucket_5_count: Counter = Counter()
    global_7_used: set = set()
    for aid in tier_priority_ids:
        vr = vfx_arts[aid]
        grp = str(vr.get("group", ""))
        role = str(vr.get("cast_role", "attack"))
        elem = str(vr.get("element", "phys"))
        sig = signatures[aid]
        used_in_group[grp].add(school_tuple(role, sig))
        bucket_5_count[(role, elem, visual_5tuple(sig))] += 1
        global_7_used.add(school_tuple(role, sig))

    # Now walk arts that collide in (role, elem, 5-tuple) or global 7-tuple (lowest tier first keeps T3/T2 intact)
    seen_bucket_5: Counter = Counter()
    seen_global_7: set = set()
    pass_b_adjusted = 0

    for aid in tier_priority_ids:
        vr = vfx_arts[aid]
        cl = cl_arts[aid]
        grp = str(vr.get("group", ""))
        role = str(vr.get("cast_role", "attack"))
        elem = str(vr.get("element", "phys"))
        tier = int(vr.get("tier", 0))
        tags = {str(t).lower() for t in (cl.get("tags") or [])}
        sig = signatures[aid]
        st = school_tuple(role, sig)
        v5 = visual_5tuple(sig)

        # Already unique both globally and in (role, elem) bucket -> keep as-is!
        if seen_bucket_5[(role, elem, v5)] == 0 and st not in seen_global_7:
            seen_bucket_5[(role, elem, v5)] += 1
            seen_global_7.add(st)
            continue

        # Diversify secondary axes while preserving zero same-school collisions
        h = stable_int(aid + ":passB")
        old_st = st
        found = False
        for p, v, imp in candidate_secondary_combos(aid, sig, tier, tags):
            cand_sig = dict(sig)
            cand_sig["path_style"] = p
            cand_sig["volley_pattern"] = v
            cand_sig["impact_style"] = imp
            cand_sig["projectile_count"] = coherent_count_for_volley(v, tier, tags, h)
            cand_st = school_tuple(role, cand_sig)
            cand_v5 = visual_5tuple(cand_sig)
            if cand_st in used_in_group[grp]:
                continue
            if seen_bucket_5[(role, elem, cand_v5)] == 0 and cand_st not in seen_global_7:
                used_in_group[grp].discard(old_st)
                used_in_group[grp].add(cand_st)
                signatures[aid] = cand_sig
                seen_bucket_5[(role, elem, cand_v5)] += 1
                seen_global_7.add(cand_st)
                pass_b_adjusted += 1
                found = True
                break
        if not found:
            seen_bucket_5[(role, elem, v5)] += 1
            seen_global_7.add(st)

    # Capture AFTER stats
    after_school_dups = 0
    after_named_school_dups = 0
    by_grp_after: Dict[str, set] = defaultdict(set)
    after_bucket_counts: Counter = Counter()
    after_global_7 = set()
    after_global_5 = set()

    for aid in sorted_ids:
        vr = vfx_arts[aid]
        grp = str(vr.get("group", ""))
        role = str(vr.get("cast_role", "attack"))
        elem = str(vr.get("element", "phys"))
        sig = signatures[aid]
        st = school_tuple(role, sig)
        v5 = visual_5tuple(sig)
        if st in by_grp_after[grp]:
            after_school_dups += 1
            if grp != "":
                after_named_school_dups += 1
        by_grp_after[grp].add(st)
        after_bucket_counts[(role, elem, v5)] += 1
        after_global_7.add(st)
        after_global_5.add(v5)

    return {
        "total_arts": len(sorted_ids),
        "before_school_dups_all": before_school_dups,
        "before_school_dups_named": before_named_school_dups,
        "after_school_dups_all": after_school_dups,
        "after_school_dups_named": after_named_school_dups,
        "before_unique_7": len(before_global_7),
        "after_unique_7": len(after_global_7),
        "before_unique_5": len(before_global_5),
        "after_unique_5": len(after_global_5),
        "max_bucket_before": max_bucket_before,
        "max_bucket_after": max(after_bucket_counts.values()) if after_bucket_counts else 0,
        "pass_a_adjusted": pass_a_adjusted,
        "pass_b_adjusted": pass_b_adjusted,
    }


# ---------------------------------------------------------------------------
# 4. Crafted Talismans (12) + Phu Bao (generic + 11 elements + 3 tiers) + Special Events
# ---------------------------------------------------------------------------


def build_talisman_and_phubao_recipes(
    crafting_talismans: Dict[str, Any],
) -> Tuple[Dict[str, Dict[str, Any]], Dict[str, Dict[str, Any]]]:
    """Build deterministic VFX and SFX recipe tables for all 12 crafted talismans + Phu Bao."""
    vfx_tals: Dict[str, Dict[str, Any]] = {}
    sfx_tals: Dict[str, Dict[str, Any]] = {}

    # Hand-crafted semantic profiles for each of the 12 crafted talisman templates
    talisman_profiles: Dict[str, Dict[str, Any]] = {
        "hoa_cau": {
            "element": "fire",
            "cast_role": "attack",
            "archetype": "phoenix_sweep",
            "tier": 1,
            "duration_ms": 480,
            "scale": 1.08,
            "ribbon": False,
            "hit_stop_ms": 18,
            "shake_px": 2.2,
            "sig": {
                "path_style": "high_arc",
                "volley_pattern": "single_heavy",
                "projectile_count": 1,
                "head_style": "heavy_orb",
                "prop_id": "ember_spark",
                "impact_style": "radial_bloom",
                "support_rig": "",
                "impact_flipbook": "res://assets/vfx/flipbooks/imp_phoenix_nova.webp",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/fire_flare",
            "sfx_impact": "combat/impact/fire_burst",
            "sfx_res": "combat/resonance/phoenix_cry",
        },
        "kim_cuong": {
            "element": "metal",
            "cast_role": "self_buff",
            "archetype": "bell_shockwave_toll",
            "tier": 1,
            "duration_ms": 500,
            "scale": 1.12,
            "ribbon": False,
            "hit_stop_ms": 0,
            "shake_px": 1.4,
            "sig": {
                "path_style": "radial_wave",
                "volley_pattern": "converging_ring",
                "projectile_count": 4,
                "head_style": "sonic_ring",
                "prop_id": "talisman_slip",
                "impact_style": "seal_stamp",
                "support_rig": "stone_stele",
                "impact_flipbook": "res://assets/vfx/flipbooks/imp_cinnabar_seal.webp",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/ward/raise_bell_metal",
            "sfx_impact": "combat/impact/bell_toll",
            "sfx_res": "combat/resonance/bronze_gong",
        },
        "thanh_tam": {
            "element": "water",
            "cast_role": "self_cleanse",
            "archetype": "tidal_surge",
            "tier": 1,
            "duration_ms": 480,
            "scale": 1.05,
            "ribbon": False,
            "hit_stop_ms": 0,
            "shake_px": 0.0,
            "sig": {
                "path_style": "radial_wave",
                "volley_pattern": "converging_ring",
                "projectile_count": 4,
                "head_style": "sonic_ring",
                "prop_id": "water_splash",
                "impact_style": "ink_ring_ripple",
                "support_rig": "spring_rain",
                "impact_flipbook": "res://assets/vfx/flipbooks/imp_tidal_crest.webp",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/water_surge",
            "sfx_impact": "combat/impact/water_splash",
            "sfx_res": "combat/resonance/jade_chime",
        },
        "liet_hoa_phu": {
            "element": "fire",
            "cast_role": "self_buff",
            "archetype": "calligraphy_talisman_stamp",
            "tier": 1,
            "duration_ms": 440,
            "scale": 1.04,
            "ribbon": False,
            "hit_stop_ms": 0,
            "shake_px": 1.0,
            "sig": {
                "path_style": "ground_up",
                "volley_pattern": "converging_ring",
                "projectile_count": 3,
                "head_style": "swarm_wisp",
                "prop_id": "ember_spark",
                "impact_style": "seal_stamp",
                "support_rig": "furnace_crest",
                "impact_flipbook": "",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/fire_whoosh",
            "sfx_impact": "combat/impact/seal_thump",
            "sfx_res": "combat/resonance/bronze_gong",
        },
        "canh_kim_phu": {
            "element": "metal",
            "cast_role": "self_buff",
            "archetype": "calligraphy_talisman_stamp",
            "tier": 1,
            "duration_ms": 440,
            "scale": 1.04,
            "ribbon": False,
            "hit_stop_ms": 0,
            "shake_px": 1.0,
            "sig": {
                "path_style": "orbital_spiral",
                "volley_pattern": "converging_ring",
                "projectile_count": 4,
                "head_style": "crescent_slash",
                "prop_id": "gold_coin",
                "impact_style": "seal_stamp",
                "support_rig": "sword_fan",
                "impact_flipbook": "",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/metal_shing",
            "sfx_impact": "combat/impact/seal_thump",
            "sfx_res": "combat/resonance/sword_hum",
        },
        "doc_sat_phu": {
            "element": "wood",
            "cast_role": "self_buff",
            "archetype": "vine_snare_bloom",
            "tier": 1,
            "duration_ms": 440,
            "scale": 1.04,
            "ribbon": False,
            "hit_stop_ms": 0,
            "shake_px": 0.8,
            "sig": {
                "path_style": "floor_skitter",
                "volley_pattern": "converging_ring",
                "projectile_count": 4,
                "head_style": "needle_dart",
                "prop_id": "crimson_thorn",
                "impact_style": "seal_stamp",
                "support_rig": "jade_vine",
                "impact_flipbook": "",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/wood_bloom",
            "sfx_impact": "combat/impact/seal_thump",
            "sfx_res": "combat/resonance/jade_chime",
        },
        "thiet_cot_phu": {
            "element": "earth",
            "cast_role": "self_buff",
            "archetype": "bagua_array_lock",
            "tier": 1,
            "duration_ms": 460,
            "scale": 1.06,
            "ribbon": False,
            "hit_stop_ms": 0,
            "shake_px": 1.2,
            "sig": {
                "path_style": "ground_up",
                "volley_pattern": "single_heavy",
                "projectile_count": 1,
                "head_style": "seismic_spike",
                "prop_id": "stone_seal",
                "impact_style": "earth_fissure",
                "support_rig": "stone_stele",
                "impact_flipbook": "",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/earth_rumble",
            "sfx_impact": "combat/impact/stone_crush",
            "sfx_res": "combat/resonance/earth_tremor",
        },
        "huyen_thuan_phu": {
            "element": "water",
            "cast_role": "self_buff",
            "archetype": "mirror_reflect_prism",
            "tier": 1,
            "duration_ms": 460,
            "scale": 1.06,
            "ribbon": False,
            "hit_stop_ms": 0,
            "shake_px": 0.6,
            "sig": {
                "path_style": "radial_wave",
                "volley_pattern": "converging_ring",
                "projectile_count": 4,
                "head_style": "heavy_orb",
                "prop_id": "mirror_shard",
                "impact_style": "ink_ring_ripple",
                "support_rig": "frost_crown",
                "impact_flipbook": "",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/water_surge",
            "sfx_impact": "combat/impact/prism_chime",
            "sfx_res": "combat/resonance/jade_chime",
        },
        "than_hanh": {
            "element": "wind",
            "cast_role": "self_buff",
            "archetype": "gale_vortex",
            "tier": 1,
            "duration_ms": 420,
            "scale": 1.06,
            "ribbon": False,
            "hit_stop_ms": 0,
            "shake_px": 0.6,
            "sig": {
                "path_style": "orbital_spiral",
                "volley_pattern": "staggered_echo",
                "projectile_count": 3,
                "head_style": "whip_ribbon",
                "prop_id": "cloud_ribbon",
                "impact_style": "vortex_implosion",
                "support_rig": "crane_gale",
                "impact_flipbook": "",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/wind_gust",
            "sfx_impact": "combat/impact/seal_thump",
            "sfx_res": "combat/resonance/wind_howl",
        },
        "an_than": {
            "element": "water",
            "cast_role": "self_stance",
            "archetype": "eclipse_shadow_tear",
            "tier": 1,
            "duration_ms": 440,
            "scale": 1.0,
            "ribbon": False,
            "hit_stop_ms": 0,
            "shake_px": 0.0,
            "sig": {
                "path_style": "behind_encircle",
                "volley_pattern": "converging_ring",
                "projectile_count": 3,
                "head_style": "whip_ribbon",
                "prop_id": "soft_mist_puff",
                "impact_style": "ink_ring_ripple",
                "support_rig": "spirit_lantern",
                "impact_flipbook": "",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/water_whip",
            "sfx_impact": "combat/impact/seal_thump",
            "sfx_res": "combat/resonance/void_drone",
        },
        "suc_dia": {
            "element": "earth",
            "cast_role": "self_buff",
            "archetype": "bagua_array_lock",
            "tier": 2,
            "duration_ms": 540,
            "scale": 1.12,
            "ribbon": True,
            "hit_stop_ms": 0,
            "shake_px": 1.8,
            "sig": {
                "path_style": "ground_up",
                "volley_pattern": "converging_ring",
                "projectile_count": 5,
                "head_style": "seismic_spike",
                "prop_id": "star_astrolabe",
                "impact_style": "earth_fissure",
                "support_rig": "talisman_fan",
                "impact_flipbook": "res://assets/vfx/flipbooks/imp_earth_rupture.webp",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/earth_crack",
            "sfx_impact": "combat/impact/stone_crush",
            "sfx_res": "combat/resonance/earth_tremor",
        },
        "pha_canh": {
            "element": "chaos",
            "cast_role": "self_buff",
            "archetype": "starlight_constellation_drop",
            "tier": 2,
            "duration_ms": 620,
            "scale": 1.18,
            "ribbon": True,
            "hit_stop_ms": 20,
            "shake_px": 2.4,
            "sig": {
                "path_style": "sky_rain",
                "volley_pattern": "converging_ring",
                "projectile_count": 5,
                "head_style": "swarm_wisp",
                "prop_id": "talisman_slip",
                "impact_style": "seal_stamp",
                "support_rig": "talisman_fan",
                "impact_flipbook": "res://assets/vfx/flipbooks/imp_cinnabar_seal.webp",
                "heal_flipbook": "",
            },
            "sfx_elem": "combat/elem/chaos_warp",
            "sfx_impact": "combat/impact/prism_chime",
            "sfx_res": "combat/resonance/bronze_gong",
        },
    }

    for entry in crafting_talismans.get("talismans", []):
        tid = str(entry["id"])
        prof = talisman_profiles[tid]
        elem = prof["element"]
        pri, hi, sh = ELEMENT_PALETTE[elem]
        icon_path = f"res://assets/icons/items/talisman_{tid}.png"
        if not (ITEM_ICONS_DIR / f"talisman_{tid}.png").is_file():
            raise FileNotFoundError(f"Missing talisman icon: {icon_path}")

        dur = prof["duration_ms"]
        beats = [
            {
                "delay_ms": 0,
                "duration_ms": 150,
                "kind": "cast_sigil",
                "stroke_style": "ring_pulse",
                "scale": 0.92,
                "rotation_deg": 0.0,
                "intensity": 1.0,
            },
            {
                "delay_ms": 110,
                "duration_ms": max(180, dur - 220),
                "kind": "strike",
                "stroke_style": "ink_slash" if prof["cast_role"] == "attack" else "tether",
                "scale": prof["scale"],
                "rotation_deg": -8.0,
                "intensity": 1.18,
            },
            {
                "delay_ms": max(200, dur - 180),
                "duration_ms": 180,
                "kind": "impact",
                "stroke_style": "ring_pulse",
                "scale": round(prof["scale"] * 1.04, 2),
                "rotation_deg": 6.0,
                "intensity": 1.1,
            },
        ]

        vfx_tals[tid] = {
            "kind": "talisman",
            "template_id": tid,
            "id_pattern": f"tal:{tid}:t<tier>",
            "category": str(entry.get("category", "")),
            "name": str(entry.get("name", tid)),
            "name_en": str(entry.get("name_en", tid)),
            "tier": prof["tier"],
            "group": "crafted-talisman",
            "element": elem,
            "archetype": prof["archetype"],
            "duration_ms": dur,
            "accent_hue_shift": 0.0,
            "scale": prof["scale"],
            "ribbon": prof["ribbon"],
            "domain_mask": "",
            "hit_stop_ms": prof["hit_stop_ms"],
            "shake_px": prof["shake_px"],
            "beats": beats,
            "icon_path": icon_path,
            "icon_primary_hex": pri,
            "icon_highlight_hex": hi,
            "icon_shadow_hex": sh,
            "cast_role": prof["cast_role"],
            "signature": prof["sig"],
        }

        sfx_tals[tid] = {
            "kind": "talisman",
            "template_id": tid,
            "id_pattern": f"tal:{tid}:t<tier>",
            "tier": prof["tier"],
            "group": "crafted-talisman",
            "element": elem,
            "hero_clip": "",
            "music_duck_db": 0.0,
            "music_duck_ms": 0,
            "layers": [
                {
                    "role": "cast",
                    "stem": "combat/cast/talisman_snap",
                    "delay_ms": 0,
                    "pitch_scale": 1.0,
                    "gain_db": -2.0,
                    "lowpass_hz": 16000,
                },
                {
                    "role": "elem",
                    "stem": prof["sfx_elem"],
                    "delay_ms": 60,
                    "pitch_scale": 1.0,
                    "gain_db": -1.8,
                    "lowpass_hz": 16500,
                },
                {
                    "role": "impact",
                    "stem": prof["sfx_impact"],
                    "delay_ms": 170,
                    "pitch_scale": 1.0,
                    "gain_db": -0.5,
                    "lowpass_hz": 17500,
                },
                {
                    "role": "resonance",
                    "stem": prof["sfx_res"],
                    "delay_ms": 230,
                    "pitch_scale": 0.98,
                    "gain_db": -3.5,
                    "lowpass_hz": 13000,
                },
            ],
        }

    # Phù Bảo recipes: generic + 11 elemental variants + 3 tier fallbacks (T2/T3/T4)
    pb_icon = "res://assets/icons/items/talisman_phu_bao.png"
    if not (ITEM_ICONS_DIR / "talisman_phu_bao.png").is_file():
        raise FileNotFoundError(f"Missing Phu Bao icon: {pb_icon}")

    pb_element_specs: Dict[str, Dict[str, Any]] = {
        "fire": {
            "arch": "phoenix_sweep",
            "path": "high_arc",
            "volley": "fan_barrage",
            "count": 5,
            "head": "heavy_orb",
            "prop": "phoenix_feather",
            "impact": "radial_bloom",
            "flipbook": "imp_phoenix_nova",
            "elem_stem": "combat/elem/fire_flare",
            "imp_stem": "combat/impact/fire_burst",
            "res_stem": "combat/resonance/phoenix_cry",
        },
        "water": {
            "arch": "tidal_surge",
            "path": "s_curve",
            "volley": "staggered_echo",
            "count": 4,
            "head": "whip_ribbon",
            "prop": "water_splash",
            "impact": "ink_ring_ripple",
            "flipbook": "imp_tidal_crest",
            "elem_stem": "combat/elem/water_surge",
            "imp_stem": "combat/impact/water_splash",
            "res_stem": "combat/resonance/jade_chime",
        },
        "wood": {
            "arch": "vine_snare_bloom",
            "path": "ground_up",
            "volley": "converging_ring",
            "count": 5,
            "head": "whip_ribbon",
            "prop": "crimson_thorn",
            "impact": "radial_bloom",
            "flipbook": "imp_blood_moon",
            "elem_stem": "combat/elem/wood_bloom",
            "imp_stem": "combat/impact/seal_thump",
            "res_stem": "combat/resonance/jade_chime",
        },
        "metal": {
            "arch": "giant_descending_blade",
            "path": "sky_rain",
            "volley": "fan_barrage",
            "count": 6,
            "head": "crescent_slash",
            "prop": "gold_coin",
            "impact": "x_cleave",
            "flipbook": "imp_sword_lotus",
            "elem_stem": "combat/elem/metal_shing",
            "imp_stem": "combat/impact/heavy_cleave",
            "res_stem": "combat/resonance/sword_hum",
        },
        "earth": {
            "arch": "meteor_stone_drop",
            "path": "sky_rain",
            "volley": "single_heavy",
            "count": 1,
            "head": "seismic_spike",
            "prop": "stone_seal",
            "impact": "earth_fissure",
            "flipbook": "imp_earth_rupture",
            "elem_stem": "combat/elem/earth_crack",
            "imp_stem": "combat/impact/stone_crush",
            "res_stem": "combat/resonance/earth_tremor",
        },
        "wind": {
            "arch": "gale_vortex",
            "path": "orbital_spiral",
            "volley": "fan_barrage",
            "count": 5,
            "head": "whip_ribbon",
            "prop": "crane_feather",
            "impact": "vortex_implosion",
            "flipbook": "imp_ink_dragon",
            "elem_stem": "combat/elem/wind_shear",
            "imp_stem": "combat/impact/slash_cut",
            "res_stem": "combat/resonance/wind_howl",
        },
        "thunder": {
            "arch": "lightning_pillar",
            "path": "qi_beam",
            "volley": "sustained_beam",
            "count": 2,
            "head": "lance_bolt",
            "prop": "lightning_talisman",
            "impact": "shatter_burst",
            "flipbook": "imp_thunder_cloud",
            "elem_stem": "combat/elem/lightning_crackle",
            "imp_stem": "combat/impact/lightning_crack",
            "res_stem": "combat/resonance/thunder_roll",
        },
        "ice": {
            "arch": "ice_lance_shatter",
            "path": "qi_beam",
            "volley": "triple_burst",
            "count": 3,
            "head": "lance_bolt",
            "prop": "ice_shard",
            "impact": "shatter_burst",
            "flipbook": "imp_glacial_shatter",
            "elem_stem": "combat/elem/ice_freeze",
            "imp_stem": "combat/impact/ice_shatter",
            "res_stem": "combat/resonance/frost_echo",
        },
        "chaos": {
            "arch": "eclipse_shadow_tear",
            "path": "behind_encircle",
            "volley": "converging_ring",
            "count": 5,
            "head": "heavy_orb",
            "prop": "star_astrolabe",
            "impact": "vortex_implosion",
            "flipbook": "imp_void_eclipse",
            "elem_stem": "combat/elem/chaos_warp",
            "imp_stem": "combat/impact/prism_chime",
            "res_stem": "combat/resonance/void_drone",
        },
        "soul": {
            "arch": "soul_lantern_drain",
            "path": "behind_encircle",
            "volley": "staggered_echo",
            "count": 4,
            "head": "swarm_wisp",
            "prop": "soul_wisp",
            "impact": "vortex_implosion",
            "flipbook": "imp_starlight_collapse",
            "elem_stem": "combat/elem/soul_wail",
            "imp_stem": "combat/impact/soul_rend",
            "res_stem": "combat/resonance/void_drone",
        },
        "phys": {
            "arch": "calligraphy_talisman_stamp",
            "path": "ceiling_ricochet",
            "volley": "single_heavy",
            "count": 1,
            "head": "heavy_orb",
            "prop": "talisman_slip",
            "impact": "seal_stamp",
            "flipbook": "imp_cinnabar_seal",
            "elem_stem": "combat/elem/phys_whoosh",
            "imp_stem": "combat/impact/palm_thud",
            "res_stem": "combat/resonance/bronze_gong",
        },
    }

    def make_pb_entry(
        key: str, elem: str, tier: int, spec: Dict[str, Any], duration_ms: int, scale: float, hit_stop: int, shake: float
    ) -> Tuple[Dict[str, Any], Dict[str, Any]]:
        pri, hi, sh = ELEMENT_PALETTE[elem]
        v_rec = {
            "kind": "phu_bao",
            "id_pattern": "hit_kind=='phu_bao' (art=<item_id>, fallback sealed_art_id -> phu_bao_<element> -> phu_bao_t<tier> -> phu_bao)",
            "tier": tier,
            "group": "phu-bao",
            "element": elem,
            "archetype": spec["arch"],
            "duration_ms": duration_ms,
            "accent_hue_shift": 0.0,
            "scale": scale,
            "ribbon": True,
            "domain_mask": "",
            "hit_stop_ms": hit_stop,
            "shake_px": shake,
            "beats": [
                {
                    "delay_ms": 0,
                    "duration_ms": 180,
                    "kind": "cast_sigil",
                    "stroke_style": "ring_pulse",
                    "scale": round(scale * 0.95, 2),
                    "rotation_deg": 0.0,
                    "intensity": 1.15,
                },
                {
                    "delay_ms": 140,
                    "duration_ms": max(240, duration_ms - 360),
                    "kind": "strike",
                    "stroke_style": "ink_slash",
                    "scale": scale,
                    "rotation_deg": -10.0,
                    "intensity": 1.35,
                },
                {
                    "delay_ms": max(340, duration_ms - 260),
                    "duration_ms": 260,
                    "kind": "impact",
                    "stroke_style": "ring_pulse",
                    "scale": round(scale * 1.12, 2),
                    "rotation_deg": 8.0,
                    "intensity": 1.38,
                },
            ],
            "icon_path": pb_icon,
            "icon_primary_hex": pri,
            "icon_highlight_hex": hi,
            "icon_shadow_hex": sh,
            "cast_role": "attack",
            "signature": {
                "path_style": spec["path"],
                "volley_pattern": spec["volley"],
                "projectile_count": spec["count"],
                "head_style": spec["head"],
                "prop_id": spec["prop"],
                "impact_style": spec["impact"],
                "support_rig": "",
                "impact_flipbook": f"res://assets/vfx/flipbooks/{spec['flipbook']}.webp",
                "heal_flipbook": "",
            },
        }
        s_rec = {
            "kind": "phu_bao",
            "tier": tier,
            "group": "phu-bao",
            "element": elem,
            "hero_clip": "",
            "music_duck_db": -2.5 if tier >= 3 else 0.0,
            "music_duck_ms": 820 if tier >= 3 else 0,
            "layers": [
                {
                    "role": "cast",
                    "stem": "combat/cast/talisman_snap",
                    "delay_ms": 0,
                    "pitch_scale": 0.94,
                    "gain_db": -1.2,
                    "lowpass_hz": 16500,
                },
                {
                    "role": "elem",
                    "stem": spec["elem_stem"],
                    "delay_ms": 80,
                    "pitch_scale": 0.96,
                    "gain_db": -1.0,
                    "lowpass_hz": 17500,
                },
                {
                    "role": "impact",
                    "stem": spec["imp_stem"],
                    "delay_ms": 240,
                    "pitch_scale": 0.92,
                    "gain_db": 0.0,
                    "lowpass_hz": 18000,
                },
                {
                    "role": "resonance",
                    "stem": spec["res_stem"],
                    "delay_ms": 300,
                    "pitch_scale": 0.90,
                    "gain_db": -2.5,
                    "lowpass_hz": 14000,
                },
            ],
        }
        return v_rec, s_rec

    # Default generic Phù Bảo entry
    v_pb, s_pb = make_pb_entry("phu_bao", "phys", 2, pb_element_specs["phys"], 760, 1.24, 34, 3.6)
    vfx_tals["phu_bao"] = v_pb
    sfx_tals["phu_bao"] = s_pb

    # 11 elemental Phù Bảo variants
    for elem in sorted(pb_element_specs.keys()):
        v_e, s_e = make_pb_entry(f"phu_bao_{elem}", elem, 2, pb_element_specs[elem], 760, 1.24, 34, 3.6)
        vfx_tals[f"phu_bao_{elem}"] = v_e
        sfx_tals[f"phu_bao_{elem}"] = s_e

    # 3 tier-escalated Phù Bảo fallbacks (T2/T3/T4)
    tier_specs = (
        (2, 740, 1.22, 32, 3.4, "phys"),
        (3, 880, 1.30, 42, 4.2, "chaos"),
        (4, 980, 1.38, 48, 4.8, "thunder"),
    )
    for pb_t, dur, sc, hs, sh_px, el in tier_specs:
        v_t, s_t = make_pb_entry(f"phu_bao_t{pb_t}", el, min(3, pb_t), pb_element_specs[el], dur, sc, hs, sh_px)
        v_t["phu_bao_tier"] = pb_t
        s_t["phu_bao_tier"] = pb_t
        vfx_tals[f"phu_bao_t{pb_t}"] = v_t
        sfx_tals[f"phu_bao_t{pb_t}"] = s_t

    return vfx_tals, sfx_tals


def build_special_pb_entries() -> Tuple[Dict[str, Dict[str, Any]], Dict[str, Dict[str, Any]]]:
    """Build pb_start and pb_interrupt entries for vfx_recipes.special and sfx_recipes.special."""
    pb_icon = "res://assets/icons/items/talisman_phu_bao.png"

    vfx_special_add: Dict[str, Dict[str, Any]] = {
        "pb_start": {
            "tier": 2,
            "group": "phu-bao",
            "element": "chaos",
            "archetype": "calligraphy_talisman_stamp",
            "duration_ms": 680,
            "accent_hue_shift": 0.0,
            "scale": 1.18,
            "ribbon": True,
            "domain_mask": "",
            "hit_stop_ms": 0,
            "shake_px": 1.4,
            "icon_path": pb_icon,
            "icon_primary_hex": "#D8A84B",
            "icon_highlight_hex": "#FFF0B8",
            "icon_shadow_hex": "#4A2B12",
            "cast_role": "self_buff",
            "beats": [
                {
                    "delay_ms": 0,
                    "duration_ms": 220,
                    "kind": "cast_sigil",
                    "stroke_style": "ring_pulse",
                    "scale": 1.05,
                    "rotation_deg": 0.0,
                    "intensity": 1.15,
                },
                {
                    "delay_ms": 140,
                    "duration_ms": 300,
                    "kind": "qi_spark",
                    "stroke_style": "qi_thread",
                    "scale": 1.18,
                    "rotation_deg": 12.0,
                    "intensity": 1.25,
                },
                {
                    "delay_ms": 400,
                    "duration_ms": 280,
                    "kind": "afterglow",
                    "stroke_style": "mote_burst",
                    "scale": 1.12,
                    "rotation_deg": -8.0,
                    "intensity": 1.05,
                },
            ],
            "signature": {
                "path_style": "radial_wave",
                "volley_pattern": "converging_ring",
                "projectile_count": 5,
                "head_style": "heavy_orb",
                "prop_id": "talisman_slip",
                "impact_style": "seal_stamp",
                "support_rig": "talisman_fan",
                "impact_flipbook": "res://assets/vfx/flipbooks/imp_cinnabar_seal.webp",
                "heal_flipbook": "",
            },
        },
        "pb_interrupt": {
            "tier": 2,
            "group": "phu-bao",
            "element": "metal",
            "archetype": "mirror_reflect_prism",
            "duration_ms": 420,
            "accent_hue_shift": -12.0,
            "scale": 1.06,
            "ribbon": False,
            "domain_mask": "",
            "hit_stop_ms": 24,
            "shake_px": 2.6,
            "icon_path": pb_icon,
            "icon_primary_hex": "#C84C3C",
            "icon_highlight_hex": "#FFAD99",
            "icon_shadow_hex": "#3A1512",
            "cast_role": "debuff_curse",
            "beats": [
                {
                    "delay_ms": 0,
                    "duration_ms": 220,
                    "kind": "strike",
                    "stroke_style": "ink_slash",
                    "scale": 1.06,
                    "rotation_deg": -24.0,
                    "intensity": 1.2,
                },
                {
                    "delay_ms": 160,
                    "duration_ms": 260,
                    "kind": "impact",
                    "stroke_style": "ring_pulse",
                    "scale": 1.1,
                    "rotation_deg": 18.0,
                    "intensity": 1.15,
                },
            ],
            "signature": {
                "path_style": "radial_wave",
                "volley_pattern": "single_heavy",
                "projectile_count": 1,
                "head_style": "sonic_ring",
                "prop_id": "mirror_shard",
                "impact_style": "shatter_burst",
                "support_rig": "hex_seal",
                "impact_flipbook": "res://assets/vfx/flipbooks/imp_cinnabar_seal.webp",
                "heal_flipbook": "",
            },
        },
    }

    sfx_special_add: Dict[str, Dict[str, Any]] = {
        "pb_start": {
            "tier": 2,
            "group": "phu-bao",
            "element": "chaos",
            "hero_clip": "",
            "music_duck_db": 0.0,
            "music_duck_ms": 0,
            "layers": [
                {
                    "role": "cast",
                    "stem": "combat/cast/talisman_snap",
                    "delay_ms": 0,
                    "pitch_scale": 0.92,
                    "gain_db": -1.5,
                    "lowpass_hz": 16000,
                },
                {
                    "role": "elem",
                    "stem": "combat/cast/qi_channel",
                    "delay_ms": 80,
                    "pitch_scale": 0.96,
                    "gain_db": -1.8,
                    "lowpass_hz": 15000,
                },
                {
                    "role": "resonance",
                    "stem": "combat/resonance/bronze_gong",
                    "delay_ms": 220,
                    "pitch_scale": 0.94,
                    "gain_db": -3.0,
                    "lowpass_hz": 13500,
                },
            ],
        },
        "pb_interrupt": {
            "tier": 2,
            "group": "phu-bao",
            "element": "metal",
            "hero_clip": "",
            "music_duck_db": 0.0,
            "music_duck_ms": 0,
            "layers": [
                {
                    "role": "cast",
                    "stem": "combat/ward/absorb_bell_metal",
                    "delay_ms": 0,
                    "pitch_scale": 1.08,
                    "gain_db": -1.5,
                    "lowpass_hz": 16000,
                },
                {
                    "role": "impact",
                    "stem": "combat/ward/shatter_shell_metal",
                    "delay_ms": 60,
                    "pitch_scale": 0.95,
                    "gain_db": -0.5,
                    "lowpass_hz": 17500,
                },
            ],
        },
    }

    return vfx_special_add, sfx_special_add


# ---------------------------------------------------------------------------
# Main Driver
# ---------------------------------------------------------------------------


def main() -> int:
    parser = argparse.ArgumentParser(description="Stamp Tier-C VFX signatures and Talisman/Phu Bao recipes.")
    parser.add_argument("--check", action="store_true", help="Dry-run verification without writing JSON files.")
    args = parser.parse_args()

    vfx_doc = json.loads(VFX_RECIPES_PATH.read_text(encoding="utf-8"))
    sfx_doc = json.loads(SFX_RECIPES_PATH.read_text(encoding="utf-8"))
    cl_doc = json.loads(COMBAT_LIBRARY_PATH.read_text(encoding="utf-8"))
    tal_doc = json.loads(CRAFTING_TALISMANS_PATH.read_text(encoding="utf-8"))

    vfx_arts: Dict[str, Dict[str, Any]] = vfx_doc["arts"]
    cl_arts: Dict[str, Dict[str, Any]] = cl_doc["arts"]

    # 1. Verify Tier-C assets on disk
    asset_report = verify_tierc_assets(vfx_arts)
    print("=== 1. Tier-C Asset Existence Check ===")
    print(f"  Props            : {asset_report['props'][0]}/{asset_report['props'][1]}")
    print(f"  Xianxia Rigs     : {asset_report['rigs'][0]}/{asset_report['rigs'][1]}")
    print(f"  Heal Flipbooks   : {asset_report['heals'][0]}/{asset_report['heals'][1]}")
    print(f"  Tier-2 Flipbooks : {asset_report['t2_impacts'][0]}/{asset_report['t2_impacts'][1]}")
    print(f"  Tier-3 Flipbooks : {asset_report['t3_ultimates'][0]}/{asset_report['t3_ultimates'][1]}")
    print(f"  Projectiles      : {asset_report['projectiles'][0]}/{asset_report['projectiles'][1]}")
    print(f"  Missing          : {len(asset_report['missing'])}")
    if asset_report["missing"]:
        for m in asset_report["missing"]:
            print(f"    MISSING: {m}")
        return 1

    # 2. Build initial semantic signatures for all 634 arts
    signatures: Dict[str, Dict[str, Any]] = {}
    for aid in sorted(vfx_arts.keys()):
        signatures[aid] = build_initial_signature(aid, vfx_arts[aid], cl_arts[aid])

    # 3. Run deterministic collision breaker
    stats = break_collisions(vfx_arts, cl_arts, signatures)

    # 3b. Build per-art semantic sacred-geometry mandalas & break same-school collisions
    art_mandalas: Dict[str, Dict[str, Any]] = {}
    for aid in sorted(vfx_arts.keys()):
        art_mandalas[aid] = build_initial_mandala(
            aid, vfx_arts[aid], cl_arts[aid], path_style=signatures[aid]["path_style"]
        )
    mandala_stats = break_mandala_collisions(vfx_arts, art_mandalas)

    # Enrich base palettes, complexity, sub_circles, and contrasting per-stage variants AFTER collision breaking
    for aid in sorted(vfx_arts.keys()):
        enrich_mandala_palettes_and_variants(aid, vfx_arts[aid], art_mandalas[aid])
        signatures[aid]["mandala"] = art_mandalas[aid]
        signatures[aid]["projectile_sprite"] = pick_projectile_sprite(
            aid, cl_arts[aid], vfx_arts[aid], signatures[aid]
        )
        vfx_arts[aid]["signature"] = signatures[aid]

    # Also stamp signature onto existing special recipes (tribulation_strike, basic_attack)
    if "tribulation_strike" in vfx_doc.get("special", {}):
        trib_mandala: Dict[str, Any] = {
            "symmetry_n": 9,
            "inner_motif": 0,
            "outer_band_style": 0,
            "ring_count": 4,
            "spin_speed": 1.65,
            "stages": 3,
        }
        enrich_mandala_palettes_and_variants("tribulation_strike", vfx_doc["special"]["tribulation_strike"], trib_mandala)
        trib_sig = {
            "path_style": "qi_beam",
            "volley_pattern": "sustained_beam",
            "projectile_count": 2,
            "head_style": "lance_bolt",
            "prop_id": "lightning_talisman",
            "impact_style": "shatter_burst",
            "support_rig": "",
            "impact_flipbook": "res://assets/vfx/flipbooks/imp_thunder_cloud.webp",
            "heal_flipbook": "",
            "mandala": trib_mandala,
        }
        trib_sig["projectile_sprite"] = pick_projectile_sprite(
            "tribulation_strike", {}, vfx_doc["special"]["tribulation_strike"], trib_sig
        )
        vfx_doc["special"]["tribulation_strike"]["signature"] = trib_sig
    if "basic_attack" in vfx_doc.get("special", {}):
        basic_mandala: Dict[str, Any] = {
            "symmetry_n": 8,
            "inner_motif": 4,
            "outer_band_style": 3,
            "ring_count": 2,
            "spin_speed": 1.0,
            "stages": 0,
        }
        enrich_mandala_palettes_and_variants("basic_attack", vfx_doc["special"]["basic_attack"], basic_mandala)
        basic_sig = {
            "path_style": "low_sweep",
            "volley_pattern": "single_heavy",
            "projectile_count": 1,
            "head_style": "crescent_slash",
            "prop_id": "soft_mist_puff",
            "impact_style": "x_cleave",
            "support_rig": "",
            "impact_flipbook": "",
            "heal_flipbook": "",
            "mandala": basic_mandala,
        }
        basic_sig["projectile_sprite"] = _proj_res_path("proj_spirit_sword")
        vfx_doc["special"]["basic_attack"]["signature"] = basic_sig

    # 4. Build Talismans + Phu Bao + pb_start / pb_interrupt
    vfx_tals, sfx_tals = build_talisman_and_phubao_recipes(tal_doc)
    vfx_special_pb, sfx_special_pb = build_special_pb_entries()

    # Stamp unique per-talisman / Phu Bao mandalas (0 collisions within crafted-talisman / phu-bao groups)
    tal_mandalas: Dict[str, Dict[str, Any]] = {}
    for tid in sorted(vfx_tals.keys()):
        trec = vfx_tals[tid]
        pseudo_cl = {
            "name": str(trec.get("name_en", trec.get("name", tid))),
            "group": str(trec.get("group", "")),
            "tags": ["talisman"] if trec.get("kind") == "talisman" else ["talisman", "formation"],
            "rule": "",
        }
        tal_mandalas[tid] = build_initial_mandala(
            tid,
            trec,
            pseudo_cl,
            path_style=str(trec.get("signature", {}).get("path_style", "")),
            pb_tier=int(trec.get("phu_bao_tier", 0)),
        )
    tal_mandala_stats = break_mandala_collisions(vfx_tals, tal_mandalas)
    for tid in sorted(vfx_tals.keys()):
        enrich_mandala_palettes_and_variants(tid, vfx_tals[tid], tal_mandalas[tid])
        vfx_tals[tid]["signature"]["mandala"] = tal_mandalas[tid]
        pseudo_meta = {
            "name": str(vfx_tals[tid].get("name_en", vfx_tals[tid].get("name", tid))),
            "group": str(vfx_tals[tid].get("group", "")),
            "tags": ["talisman"] if vfx_tals[tid].get("kind") == "talisman" else ["talisman", "formation"],
        }
        vfx_tals[tid]["signature"]["projectile_sprite"] = pick_projectile_sprite(
            tid, pseudo_meta, vfx_tals[tid], vfx_tals[tid]["signature"]
        )

    # Stamp mandalas on pb_start / pb_interrupt special entries
    pb_start_m: Dict[str, Any] = {
        "symmetry_n": 8,
        "inner_motif": 0,
        "outer_band_style": 0,
        "ring_count": 3,
        "spin_speed": 1.15,
        "stages": 2,
    }
    enrich_mandala_palettes_and_variants("pb_start", vfx_special_pb["pb_start"], pb_start_m)
    vfx_special_pb["pb_start"]["signature"]["mandala"] = pb_start_m
    vfx_special_pb["pb_start"]["signature"]["projectile_sprite"] = pick_projectile_sprite(
        "pb_start", {}, vfx_special_pb["pb_start"], vfx_special_pb["pb_start"]["signature"]
    )

    pb_int_m: Dict[str, Any] = {
        "symmetry_n": 6,
        "inner_motif": 5,
        "outer_band_style": 3,
        "ring_count": 3,
        "spin_speed": 1.45,
        "stages": 2,
    }
    enrich_mandala_palettes_and_variants("pb_interrupt", vfx_special_pb["pb_interrupt"], pb_int_m)
    vfx_special_pb["pb_interrupt"]["signature"]["mandala"] = pb_int_m
    vfx_special_pb["pb_interrupt"]["signature"]["projectile_sprite"] = pick_projectile_sprite(
        "pb_interrupt", {}, vfx_special_pb["pb_interrupt"], vfx_special_pb["pb_interrupt"]["signature"]
    )

    # Verify every new SFX stem exists on disk
    new_stems: List[str] = []
    for rec in list(sfx_tals.values()) + list(sfx_special_pb.values()):
        hc = str(rec.get("hero_clip", "")).strip()
        if hc:
            new_stems.append(hc)
        for layer in rec.get("layers", []):
            new_stems.append(str(layer["stem"]))
    missing_stems = verify_audio_stems(new_stems)
    if missing_stems:
        print(f"ERROR: Missing audio stems: {missing_stems}", file=sys.stderr)
        return 1

    vfx_doc["talismans"] = vfx_tals
    sfx_doc["talismans"] = sfx_tals
    vfx_doc.setdefault("special", {}).update(vfx_special_pb)
    sfx_doc.setdefault("special", {}).update(sfx_special_pb)

    # 5. Audit distributions & hard invariants
    prop_dist = Counter(sig["prop_id"] for sig in signatures.values())
    rig_dist = Counter(sig["support_rig"] for sig in signatures.values() if sig["support_rig"])
    xianxia_file_dist = Counter(
        SUPPORT_RIG_TO_XIANXIA_FILE[sig["support_rig"]]
        for sig in signatures.values()
        if sig["support_rig"] in SUPPORT_RIG_TO_XIANXIA_FILE
    )
    heal_dist = Counter(
        Path(sig["heal_flipbook"]).stem for sig in signatures.values() if sig["heal_flipbook"]
    )
    t2_imp_dist = Counter(
        Path(sig["impact_flipbook"]).stem
        for aid, sig in signatures.items()
        if int(vfx_arts[aid].get("tier", 0)) == 2
        and sig["impact_flipbook"]
        and Path(sig["impact_flipbook"]).stem.startswith("imp_")
    )
    t3_imp_count = sum(
        1
        for aid, sig in signatures.items()
        if int(vfx_arts[aid].get("tier", 0)) == 3
        and sig["impact_flipbook"] == f"res://assets/vfx/flipbooks/t3_{aid}.webp"
    )
    path_dist = Counter(sig["path_style"] for sig in signatures.values())
    volley_dist = Counter(sig["volley_pattern"] for sig in signatures.values())
    head_dist = Counter(sig["head_style"] for sig in signatures.values())
    impact_dist = Counter(sig["impact_style"] for sig in signatures.values())

    print("\n=== 2. Uniqueness & Collision Report (634 Arts) ===")
    print(f"  Distinct 7-tuple signatures (before -> after) : {stats['before_unique_7']}/634 -> {stats['after_unique_7']}/634 ({100.0 * stats['after_unique_7'] / stats['total_arts']:.1f}%)")
    print(f"  Distinct 5-tuple signatures (before -> after) : {stats['before_unique_5']}/634 -> {stats['after_unique_5']}/634 ({100.0 * stats['after_unique_5'] / stats['total_arts']:.1f}%)")
    print(f"  Same-school collisions (named 235 schools)    : {stats['before_school_dups_named']} -> {stats['after_school_dups_named']}")
    print(f"  Same-school collisions (all 236 incl. '')     : {stats['before_school_dups_all']} -> {stats['after_school_dups_all']}")
    print(f"  Max shared (role, elem, 5-tuple) bucket       : {stats['max_bucket_before']} -> {stats['max_bucket_after']}")
    print(f"  Pass A / Pass B adjustments                   : {stats['pass_a_adjusted']} / {stats['pass_b_adjusted']}")

    print(f"\n=== 3. Coverage Across All Tier-C Asset Pools ===")
    print(f"  Props used ({len(prop_dist)}/{len(EXPECTED_PROPS)}):")
    for pid in EXPECTED_PROPS:
        print(f"    {pid:24s}: {prop_dist.get(pid, 0)}")

    print(f"  Xianxia Rig files used via support_rig ({len(xianxia_file_dist)}/{len(EXPECTED_XIANXIA_RIGS)}):")
    for rid in EXPECTED_XIANXIA_RIGS:
        print(f"    {rid:24s}: {xianxia_file_dist.get(rid, 0)}")

    print(f"  Support rigs by logical ID ({len(rig_dist)}):")
    for rk, rv in sorted(rig_dist.items()):
        print(f"    {rk:24s}: {rv}")

    print(f"  Heal flipbooks used ({len(heal_dist)}/{len(EXPECTED_HEAL_FLIPBOOKS)}):")
    for hid in EXPECTED_HEAL_FLIPBOOKS:
        print(f"    {hid:24s}: {heal_dist.get(hid, 0)}")

    print(f"  Tier-2 impact flipbooks used ({len(t2_imp_dist)}/{len(EXPECTED_T2_IMPACT_FLIPBOOKS)}):")
    for iid in EXPECTED_T2_IMPACT_FLIPBOOKS:
        print(f"    {iid:24s}: {t2_imp_dist.get(iid, 0)}")

    print(f"  Tier-3 bespoke ultimates wired : {t3_imp_count}/57")

    proj_dist = Counter(Path(sig["projectile_sprite"]).stem for sig in signatures.values())
    print(f"  Projectile sprites used ({len(proj_dist)}/{len(EXPECTED_PROJECTILE_SPRITES)}):")
    for pid in EXPECTED_PROJECTILE_SPRITES:
        print(f"    {pid:24s}: {proj_dist.get(pid, 0)}")

    print("\n=== 4. Axis Distributions ===")
    print(f"  path_style ({len(path_dist)}/12)     : {dict(path_dist.most_common())}")
    print(f"  volley_pattern ({len(volley_dist)}/7): {dict(volley_dist.most_common())}")
    print(f"  head_style ({len(head_dist)}/8)      : {dict(head_dist.most_common())}")
    print(f"  impact_style ({len(impact_dist)}/7)  : {dict(impact_dist.most_common())}")

    print("\n=== 5. Talismans, Phu Bao & Special Entries ===")
    crafted_count = sum(1 for v in vfx_tals.values() if v.get("kind") == "talisman")
    pb_count = sum(1 for v in vfx_tals.values() if v.get("kind") == "phu_bao")
    print(f"  vfx_recipes.talismans : {len(vfx_tals)} ({crafted_count} crafted talismans + {pb_count} Phu Bao entries)")
    print(f"  sfx_recipes.talismans : {len(sfx_tals)} (all {len(set(new_stems))} unique audio stems verified on disk)")
    print(f"  vfx_recipes.special   : {sorted(vfx_doc['special'].keys())}")
    print(f"  sfx_recipes.special   : {sorted(sfx_doc['special'].keys())}")

    m_sym_dist = Counter(m["symmetry_n"] for m in art_mandalas.values())
    m_inner_dist = Counter(m["inner_motif"] for m in art_mandalas.values())
    m_outer_dist = Counter(m["outer_band_style"] for m in art_mandalas.values())
    m_ring_dist = Counter(m["ring_count"] for m in art_mandalas.values())
    m_stage_dist = Counter(m["stages"] for m in art_mandalas.values())
    tier_stage_dist: Dict[int, Counter] = defaultdict(Counter)
    for aid, m in art_mandalas.items():
        tier_stage_dist[int(vfx_arts[aid].get("tier", 0))][m["stages"]] += 1
    print("\n=== 6. Per-Art Sacred-Geometry Mandala Report ===")
    print(f"  Same-school mandala collisions (named 235) : {mandala_stats['before_dups_named']} -> {mandala_stats['after_dups_named']}")
    print(f"  Same-school mandala collisions (all 236)   : {mandala_stats['before_dups_all']} -> {mandala_stats['after_dups_all']}")
    print(f"  Talisman/Phu Bao mandala collisions (27)   : {tal_mandala_stats['before_dups_all']} -> {tal_mandala_stats['after_dups_all']}")
    print(f"  Distinct global mandala geometries (arts)  : {mandala_stats['unique_global']}/634")
    print(f"  symmetry_n ({len(m_sym_dist)}/9)            : {dict(sorted(m_sym_dist.items()))}")
    print(f"  inner_motif ({len(m_inner_dist)}/8)           : {dict(sorted(m_inner_dist.items()))}")
    print(f"  outer_band_style ({len(m_outer_dist)}/6)      : {dict(sorted(m_outer_dist.items()))}")
    print(f"  ring_count ({len(m_ring_dist)}/3)            : {dict(sorted(m_ring_dist.items()))}")
    print(f"  stages overall ({len(m_stage_dist)}/4)       : {dict(sorted(m_stage_dist.items()))}")
    for t_idx in (0, 1, 2, 3):
        print(f"    Tier {t_idx} stages                           : {dict(sorted(tier_stage_dist[t_idx].items()))}")

    # Hard assertions before writing
    assert stats["after_school_dups_all"] == 0, f"Expected 0 same-school collisions, got {stats['after_school_dups_all']}"
    assert mandala_stats["after_dups_all"] == 0, f"Expected 0 same-school mandala collisions, got {mandala_stats['after_dups_all']}"
    assert tal_mandala_stats["after_dups_all"] == 0, f"Expected 0 talisman mandala collisions, got {tal_mandala_stats['after_dups_all']}"
    assert len(m_sym_dist) == len(MANDALA_SYMMETRIES), f"Unused symmetry_n values: {set(MANDALA_SYMMETRIES) - set(m_sym_dist)}"
    assert len(m_inner_dist) == len(MANDALA_INNER_MOTIFS), f"Unused inner_motif values: {set(MANDALA_INNER_MOTIFS) - set(m_inner_dist)}"
    assert len(m_outer_dist) == len(MANDALA_OUTER_STYLES), f"Unused outer_band_style values: {set(MANDALA_OUTER_STYLES) - set(m_outer_dist)}"

    def _assert_valid_mandala(label: str, m: Dict[str, Any]) -> None:
        assert m["symmetry_n"] in MANDALA_SYMMETRIES, f"{label}: bad symmetry_n {m}"
        assert 0 <= m["inner_motif"] <= 7, f"{label}: bad inner_motif {m}"
        assert 0 <= m["outer_band_style"] <= 5, f"{label}: bad outer_band_style {m}"
        assert 2 <= m["ring_count"] <= 4, f"{label}: bad ring_count {m}"
        assert 0.45 <= m["spin_speed"] <= 1.85, f"{label}: bad spin_speed {m}"
        assert 0 <= m["stages"] <= 3, f"{label}: bad stages {m}"
        assert 0.0 <= float(m["complexity"]) <= 1.0, f"{label}: bad complexity"
        assert 0.0 <= float(m["sub_circles"]) <= 1.0, f"{label}: bad sub_circles"
        if m["stages"] >= 2:
            sv = m.get("stage_variants", [])
            assert len(sv) == m["stages"], f"{label}: stage_variants len {len(sv)} != {m['stages']}"
            assert sv[0]["symmetry_n"] != sv[1]["symmetry_n"], f"{label}: S0/S1 same symmetry_n"
            assert sv[0]["inner_motif"] != sv[1]["inner_motif"], f"{label}: S0/S1 same inner_motif"
            assert sv[0]["outer_band_style"] != sv[1]["outer_band_style"], f"{label}: S0/S1 same outer_band_style"
            assert sv[0]["primary_hex"] != sv[1]["primary_hex"], f"{label}: S0/S1 same primary_hex"
            if m["stages"] == 3:
                assert sv[2]["symmetry_n"] not in (sv[0]["symmetry_n"], sv[1]["symmetry_n"]), f"{label}: S2 dup symmetry_n"
                assert sv[2]["inner_motif"] not in (sv[0]["inner_motif"], sv[1]["inner_motif"]), f"{label}: S2 dup inner_motif"
                assert sv[2]["outer_band_style"] not in (sv[0]["outer_band_style"], sv[1]["outer_band_style"]), f"{label}: S2 dup outer_band_style"
                assert sv[2]["primary_hex"] not in (sv[0]["primary_hex"], sv[1]["primary_hex"]), f"{label}: S2 dup primary_hex"

    for aid, m in art_mandalas.items():
        _assert_valid_mandala(aid, m)
    for tid, m in tal_mandalas.items():
        _assert_valid_mandala(f"tal:{tid}", m)
    assert stats["after_unique_7"] / stats["total_arts"] >= 0.90, "Global signature uniqueness below 90%"
    assert len(prop_dist) == len(EXPECTED_PROPS), f"Unused props: {set(EXPECTED_PROPS) - set(prop_dist)}"
    assert len(xianxia_file_dist) == len(EXPECTED_XIANXIA_RIGS), f"Unused rigs: {set(EXPECTED_XIANXIA_RIGS) - set(xianxia_file_dist)}"
    assert len(heal_dist) == len(EXPECTED_HEAL_FLIPBOOKS), f"Unused heals: {set(EXPECTED_HEAL_FLIPBOOKS) - set(heal_dist)}"
    assert len(t2_imp_dist) == len(EXPECTED_T2_IMPACT_FLIPBOOKS), f"Unused T2 flipbooks: {set(EXPECTED_T2_IMPACT_FLIPBOOKS) - set(t2_imp_dist)}"
    assert t3_imp_count == 57, f"Expected 57 Tier-3 bespoke flipbooks, got {t3_imp_count}"
    assert len(proj_dist) == len(EXPECTED_PROJECTILE_SPRITES), f"Unused projectile sprites: {set(EXPECTED_PROJECTILE_SPRITES) - set(proj_dist)}"
    for aid, sig in signatures.items():
        assert sig.get("projectile_sprite") in EXPECTED_PROJECTILE_SPRITE_PATHS, f"{aid}: invalid projectile_sprite {sig.get('projectile_sprite')}"
    for tid, trec in vfx_tals.items():
        ps = trec.get("signature", {}).get("projectile_sprite")
        assert ps in EXPECTED_PROJECTILE_SPRITE_PATHS, f"tal:{tid}: invalid projectile_sprite {ps}"
    for sk, srec in vfx_doc.get("special", {}).items():
        if "signature" in srec:
            ps = srec["signature"].get("projectile_sprite")
            assert ps in EXPECTED_PROJECTILE_SPRITE_PATHS, f"special:{sk}: invalid projectile_sprite {ps}"
    assert len(vfx_arts) == 634 and len(sfx_doc["arts"]) == 634, "arts count must remain exactly 634"

    if not args.check:
        VFX_RECIPES_PATH.write_text(json.dumps(vfx_doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        SFX_RECIPES_PATH.write_text(json.dumps(sfx_doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"\nWrote {VFX_RECIPES_PATH.relative_to(REPO_ROOT)} and {SFX_RECIPES_PATH.relative_to(REPO_ROOT)}.")
    else:
        print("\n--check mode: no files written.")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
