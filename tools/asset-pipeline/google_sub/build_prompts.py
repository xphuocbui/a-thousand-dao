"""Build ready-to-paste Antigravity `image-generator` briefs from all manifests under
tools/asset-pipeline/google_sub/manifests/.

Zero external APIs. Supports two output modes:
  - `--mode sheets` (default): 2x2 / 3x3 sprite-sheet briefs under
    tools/asset-pipeline/google_sub/prompts/<category>/<batch_id>.md
  - `--mode 1x1`: individual full-resolution 1024x1024 single-asset briefs under
    tools/asset-pipeline/google_sub/prompts_1x1/<category>/<id>.md
    (only for items whose target file is NOT yet installed on disk!)

Categories emitted:
  - traits       (from traits_missing.json)
  - sects        (from sects_missing.json)
  - ui           (from ui_missing.json, sub_category == "ui")
  - effects      (from ui_missing.json, sub_category == "effects")
  - techniques   (from techniques_missing.json)
  - arts         (from arts_missing.json)
  - named_items  (from named_items_missing.json)

Usage (repo root):
  python -I tools/asset-pipeline/google_sub/build_prompts.py --mode 1x1
  python -I tools/asset-pipeline/google_sub/build_prompts.py --mode sheets
"""
from __future__ import annotations

import argparse
import collections
import json
import os
import re
import sys
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
MANIFEST_DIR = os.path.join(HERE, "manifests")
PROMPTS_DIR = os.path.join(HERE, "prompts")
PROMPTS_1X1_DIR = os.path.join(HERE, "prompts_1x1")
DATA_DIR = os.path.join(ROOT, "assets", "data")

POS_3X3 = [
    "Row 1 Left",
    "Row 1 Center",
    "Row 1 Right",
    "Row 2 Left",
    "Row 2 Center",
    "Row 2 Right",
    "Row 3 Left",
    "Row 3 Center",
    "Row 3 Right",
]

POS_2X2 = [
    "Top-Left",
    "Top-Right",
    "Bottom-Left",
    "Bottom-Right",
]

# Verified OpenAI-generated baseline references per category / group
TRAIT_REFS = [
    "assets/icons/traits/brave.png",
    "assets/icons/traits/greedy.png",
    "assets/icons/traits/alchemist.png",
    "assets/icons/traits/scarred.png",
]

UI_REFS = [
    "assets/icons/ui/win_abode.png",
    "assets/icons/ui/win_sect.png",
    "assets/icons/ui/win_places.png",
    "assets/icons/ui/tp_khi_van.png",
]

EFFECT_REFS_BY_HUE: dict[str, list[str]] = {
    "fire": [
        "assets/icons/status/counter_heat.png",
        "assets/icons/status/counter_ash.png",
        "assets/icons/status/stance_brazier.png",
    ],
    "water": [
        "assets/icons/status/counter_tide.png",
        "assets/icons/status/counter_backwash.png",
        "assets/icons/status/stance_deep_lake.png",
    ],
    "ice": [
        "assets/icons/status/counter_frost.png",
        "assets/icons/status/stance_deep_winter.png",
        "assets/icons/status/counter_tide.png",
    ],
    "earth": [
        "assets/icons/status/counter_strata.png",
        "assets/icons/status/counter_quake.png",
        "assets/icons/status/stance_mountain.png",
        "assets/icons/status/stance_mountain_root.png",
    ],
    "wood": [
        "assets/icons/status/counter_seed.png",
        "assets/icons/status/counter_spring.png",
        "assets/icons/status/stance_rooted.png",
    ],
    "metal": [
        "assets/icons/status/counter_temper.png",
        "assets/icons/status/counter_draw.png",
        "assets/icons/status/stance_iron_hide.png",
    ],
    "thunder": [
        "assets/icons/status/counter_charge.png",
        "assets/icons/status/stance_overload.png",
        "assets/icons/status/counter_peal.png",
    ],
    "wind": [
        "assets/icons/status/counter_feather.png",
        "assets/icons/status/counter_stride.png",
        "assets/icons/status/stance_swallow.png",
        "assets/icons/status/stance_flurry.png",
    ],
    "soul": [
        "assets/icons/status/counter_toll.png",
        "assets/icons/status/counter_breath.png",
        "assets/icons/status/counter_seal.png",
        "assets/icons/status/counter_echo.png",
    ],
    "chaos": [
        "assets/icons/status/counter_fray.png",
        "assets/icons/status/counter_debt.png",
        "assets/icons/status/stance_hollow_husk.png",
    ],
    "body": [
        "assets/icons/status/counter_ram.png",
        "assets/icons/status/counter_drink.png",
        "assets/icons/status/stance_iron_hide.png",
        "assets/icons/status/stance_march.png",
    ],
    "heal": [
        "assets/icons/status/counter_spring.png",
        "assets/icons/status/counter_breath.png",
        "assets/icons/status/stance_rooted.png",
    ],
    "light": [
        "assets/icons/status/counter_seal.png",
        "assets/icons/status/counter_charge.png",
        "assets/icons/status/stance_march.png",
    ],
    "none": [
        "assets/icons/status/counter_seal.png",
        "assets/icons/status/counter_measure.png",
        "assets/icons/status/stance_march.png",
        "assets/icons/status/counter_echo.png",
    ],
}

TECH_REFS_BY_GROUP: dict[tuple[str, str], list[str]] = {
    ("kim", "main"): [
        "assets/icons/techniques/tech_main_kim_high.png",
        "assets/icons/techniques/tech_main_kim_low.png",
        "assets/icons/techniques/tech_hundred_blades_canon.png",
        "assets/icons/techniques/tech_afterimage_sword_canon.png",
    ],
    ("kim", "secret"): [
        "assets/icons/techniques/tech_secret_kim_high.png",
        "assets/icons/techniques/tech_secret_kim_low.png",
        "assets/icons/techniques/tech_debt_ledger_blade.png",
        "assets/icons/techniques/tech_nine_temper_scripture.png",
    ],
    ("moc", "main"): [
        "assets/icons/techniques/tech_main_moc_high.png",
        "assets/icons/techniques/tech_main_moc_low.png",
        "assets/icons/techniques/tech_verdant_cycle_scripture.png",
        "assets/icons/techniques/tech_rotting_canopy_canon.png",
    ],
    ("moc", "secret"): [
        "assets/icons/techniques/tech_secret_moc_high.png",
        "assets/icons/techniques/tech_secret_moc_low.png",
        "assets/icons/techniques/tech_thorn_and_ink_verses.png",
    ],
    ("thuy", "main"): [
        "assets/icons/techniques/tech_main_thuy_high.png",
        "assets/icons/techniques/tech_main_thuy_low.png",
        "assets/icons/techniques/tech_still_moon_tide_scripture.png",
        "assets/icons/techniques/tech_hollow_tide_scripture.png",
    ],
    ("thuy", "secret"): [
        "assets/icons/techniques/tech_secret_thuy_high.png",
        "assets/icons/techniques/tech_secret_thuy_low.png",
        "assets/icons/techniques/tech_undertow_litany.png",
        "assets/icons/techniques/tech_returning_wake_verse.png",
    ],
    ("hoa", "main"): [
        "assets/icons/techniques/tech_main_hoa_high.png",
        "assets/icons/techniques/tech_main_hoa_low.png",
        "assets/icons/techniques/tech_red_sun_scripture.png",
        "assets/icons/techniques/tech_ashen_phoenix_canon.png",
    ],
    ("hoa", "secret"): [
        "assets/icons/techniques/tech_secret_hoa_high.png",
        "assets/icons/techniques/tech_secret_hoa_low.png",
        "assets/icons/techniques/tech_scorch_fist_primer.png",
    ],
    ("tho", "main"): [
        "assets/icons/techniques/tech_main_tho_high.png",
        "assets/icons/techniques/tech_main_tho_low.png",
        "assets/icons/techniques/tech_mountain_heart_canon.png",
        "assets/icons/techniques/tech_deep_vein_scripture.png",
    ],
    ("tho", "secret"): [
        "assets/icons/techniques/tech_secret_tho_high.png",
        "assets/icons/techniques/tech_secret_tho_low.png",
        "assets/icons/techniques/tech_nine_seal_ledger.png",
    ],
    ("body", "body"): [
        "assets/icons/techniques/tech_body_body_high.png",
        "assets/icons/techniques/tech_body_body_low.png",
        "assets/icons/techniques/tech_unbroken_flesh_canon.png",
        "assets/icons/techniques/tech_iron_hide_manual.png",
    ],
    ("none", "main"): [
        "assets/icons/techniques/tech_main_multi_high.png",
        "assets/icons/techniques/tech_main_multi_low.png",
        "assets/icons/techniques/tech_hollow_bell_canon.png",
        "assets/icons/techniques/tech_slow_hour_scripture.png",
        "assets/icons/techniques/tech_stilled_hour_sutra.png",
    ],
    ("none", "secret"): [
        "assets/icons/techniques/tech_secret_multi_high.png",
        "assets/icons/techniques/tech_secret_multi_low.png",
        "assets/icons/techniques/tech_hundred_echo_palm_scripture.png",
        "assets/icons/techniques/tech_hunters_reach_canon.png",
    ],
}

VARIANT_TECH_REFS_BY_EL: dict[str, list[str]] = {
    "bang": [
        "assets/icons/techniques/tech_winter_toll_canon.png",
        "assets/icons/techniques/tech_still_moon_tide_scripture.png",
    ],
    "loi": [
        "assets/icons/techniques/tech_thousand_bolt_scripture.png",
        "assets/icons/techniques/tech_heavenly_tribulation_scripture.png",
    ],
    "phong": [
        "assets/icons/techniques/tech_gale_courier_scripture.png",
        "assets/icons/techniques/tech_afterimage_sword_canon.png",
    ],
    "am": [
        "assets/icons/techniques/tech_ruin_ledger_scripture.png",
        "assets/icons/techniques/tech_undertow_litany.png",
    ],
    "hon_don": [
        "assets/icons/techniques/tech_tearing_force_rites.png",
        "assets/icons/techniques/tech_ruin_ledger_scripture.png",
    ],
}

# Formalized visual power scaling across the canonical 6-rank rarity ladder (items_rarity.json).
# UI renders the rarity border/frame separately, so art conveys rank purely via craft, grandeur & qi.
ITEM_RARITY_VISUALS: dict[int, dict[str, str]] = {
    1: {
        "vi": "Phàm",
        "en": "Mortal",
        "headline": "humble mortal-grade craft",
        "craft": "Plain utilitarian iron, rough wood, or coarse stone with an honest worn matte finish and simple unadorned silhouette; NO gold trim, NO filigree, NO gemstones.",
        "energy": "NO magical aura, NO glowing runes, NO floating particles — only quiet studio lighting from the upper left.",
        "scale": "Honest worn matte utilitarian craft with zero magical glow, gold filigree, or gemstones — quiet studio lighting only.",
    },
    2: {
        "vi": "Hạ",
        "en": "Low",
        "headline": "modest low-grade artifact",
        "craft": "Modest apprentice-tier craftsmanship in matte dark iron, plain aged bronze, or simple lacquer with a compact practical silhouette and at most a plain silk cord or a single simple engraved mark; NO gold filigree, NO ornate cresting, NO embedded gemstones.",
        "energy": "Restrained, subtle elemental sheen only — a faint thin localized tint or small quiet wisp along one edge, soft low-key studio lighting, NO blazing glow, NO particles, and NO swirling energy vortex so it clearly reads as weaker and humbler than Trung/Thượng/Cực items.",
        "scale": "Restrained low-tier craft with only a faint localized sheen along one edge — NO ornate filigree, NO blazing vortex, clearly humbler than Trung/Thượng/Cực.",
    },
    3: {
        "vi": "Trung",
        "en": "Middle",
        "headline": "refined middle-grade spirit artifact",
        "craft": "Well-forged sect-tier spirit craftsmanship in polished steel, burnished bronze, or smooth jade with clean silver or pale-jade trim, neat engraved cloud motifs, a tidy tassel, and balanced poised proportions; clearly superior to Hạ craft yet calmer and less lavish than Thượng or Cực relics.",
        "energy": "Clear, steady elemental glow tracing the focal surfaces with crisp specular edge highlights and a contained spirit aura.",
        "scale": "Balanced sect-tier spirit craft with clean silver/jade accents and a calm contained glow — richer than Hạ, less lavish than Thượng/Cực.",
    },
    4: {
        "vi": "Thượng",
        "en": "High",
        "headline": "masterwork high-grade spirit treasure",
        "craft": "Commanding masterwork elder-tier treasure wrought from precious spirit-jade, chased gold and burnished bronze filigree, carved mythic reliefs, layered guards or multi-ring trim, luminous spirit gems, and flowing ceremonial cords.",
        "energy": "Strong, vibrant surging elemental currents, glowing engraved spirit lines, stray spark motes, and dramatic high-contrast rim-lighting projecting unmistakable high-tier authority at 48 px.",
        "scale": "Masterwork elder-tier treasure with rich gold/jade detail, strong surging wispy energy, and dramatic rim-lighting projecting authority at 48 px.",
    },
    5: {
        "vi": "Cực",
        "en": "Peak",
        "headline": "supreme peak-grade ancient relic",
        "craft": "Awe-inspiring apex sovereign relic of ancient masterwork — intricate imperial gilded gold-and-celestial-jade filigree, a radiant spirit-crystal core, grand multi-layered dragon/lotus/cloud cresting, monumental ornate silhouette, and regal ceremonial inlays that clearly tower over lower grades.",
        "energy": "Overwhelming transcendent elemental radiance — intense surging energy plumes or vortex, blazing inner core luminescence, orbiting spirit motes, bright bloom, and dramatic backlit brilliance casting colored light onto the dark ground so its supremacy reads unmistakably at 48 px.",
        "scale": "Apex sovereign relic with monumental intricate craftsmanship, blazing inner core, overwhelming radiant vortex, and bright backlit bloom.",
    },
    6: {
        "vi": "Thánh",
        "en": "Sacred",
        "headline": "transcendent sacred-grade immortal relic",
        "craft": "Transcendent immortal-realm divine relic fashioned from ethereal celestial jade and sacred radiant gold with intricate heavenly halo geometry and peerless sovereign artistry.",
        "energy": "Blinding celestial sovereignty — radiant multi-ringed transcendent aura, blazing star-like core, and luminous divine mist.",
        "scale": "Transcendent immortal relic with peerless celestial artistry, radiant sovereign halo, and luminous divine mist.",
    },
}

TECH_RARITY_VISUALS: dict[int, dict[str, str]] = {
    2: {
        "vi": "Hạ",
        "en": "Low",
        "tier_name": "Hoàng giai",
        "craft": "Humble novice manual: simple cloth or plain wooden binding with minimal utilitarian stitching and modest unadorned cover — NO gilded gold filigree, NO ornate relief medallions.",
        "energy": "Subtle, restrained elemental qi — only a faint thin glowing wisp hugging the manual's edge against a deep dark vignette, clearly calmer and less powerful than higher-tier manuals.",
    },
    3: {
        "vi": "Trung",
        "en": "Middle",
        "tier_name": "Huyền giai",
        "craft": "Respectable sect-tier scripture: fine dark lacquer or neat silk binding with crisp silver or pale-jade corner clasps and a clean symbolic emblem.",
        "energy": "Clear, steady monochrome elemental qi curling gracefully around the manual with crisp focal highlights.",
    },
    4: {
        "vi": "Thượng",
        "en": "High",
        "tier_name": "Địa giai",
        "craft": "Masterwork elder-tier canon: carved spirit-jade or heavy bronze-lacquered plates, chased elemental relief filigree, and layered ceremonial cords.",
        "energy": "Strong, dynamic surging streams of elemental energy, glowing engraved cover runes (no readable script/text), floating motes, and intense rim-lighting.",
    },
    5: {
        "vi": "Cực",
        "en": "Peak",
        "tier_name": "Thiên giai",
        "craft": "Supreme apex imperial scripture: opulent gilded gold-and-celestial-jade binding, radiant spirit-crystal centerpiece, majestic mythic relief work, and grand regal presence.",
        "energy": "Overwhelming blazing elemental vortex and radiant halo bloom erupting around the manual so it unmistakably radiates peak celestial power even at 48 px.",
    },
}


def load_json(path: str) -> Any:
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def abs_win(rel: str) -> str:
    return os.path.normpath(os.path.join(ROOT, rel))


def target_exists(item: dict[str, Any]) -> bool:
    rel = str(item.get("target", ""))
    if not rel:
        return False
    return os.path.exists(os.path.join(ROOT, rel))


MAX_STYLE_REFS = 3  # Antigravity generate_image ImagePaths maxItems=3


def existing_abs(rels: list[str], limit: int = MAX_STYLE_REFS) -> list[str]:
    cap = min(limit, MAX_STYLE_REFS)
    out: list[str] = []
    seen: set[str] = set()
    for rel in rels:
        p = abs_win(rel)
        if p not in seen and os.path.exists(p):
            seen.add(p)
            out.append(p)
            if len(out) >= cap:
                break
    return out


def build_existing_arts_by_hue() -> dict[str, list[str]]:
    cl = load_json(os.path.join(DATA_DIR, "combat_library.json")).get("arts", {})
    arts_dir = os.path.join(ROOT, "assets", "icons", "arts")
    on_disk = {
        f for f in os.listdir(arts_dir)
        if f.endswith(".png") and not f.endswith("@256.png")
    } if os.path.isdir(arts_dir) else set()

    valid_hues = {
        "wood", "water", "metal", "fire", "earth", "ice",
        "thunder", "wind", "soul", "force", "chaos", "body", "heal", "phys",
    }
    by_hue: dict[str, list[str]] = collections.defaultdict(list)
    for aid, rec in sorted(cl.items()):
        fname = f"art_{aid.replace('-', '_').lower()}.png"
        if fname not in on_disk:
            continue
        el = str(rec.get("element", "")).lower()
        tags = [str(t).lower() for t in rec.get("tags", [])]
        hk = el
        if hk == "physical":
            hk = "phys"
        elif hk == "cold":
            hk = "ice"
        elif hk == "lightning":
            hk = "thunder"
        elif hk == "sword":
            hk = "metal"
        if hk not in valid_hues:
            hk = "phys"
            for cand in (
                "fire", "water", "wood", "metal", "earth", "ice", "cold",
                "thunder", "lightning", "wind", "soul", "chaos", "force",
                "heal", "body", "sword", "physical",
            ):
                if cand in tags:
                    hk = {
                        "cold": "ice",
                        "lightning": "thunder",
                        "physical": "phys",
                        "sword": "metal",
                    }.get(cand, cand)
                    break
        by_hue[hk].append(f"assets/icons/arts/{fname}")
    return by_hue


def build_existing_named_by_family() -> dict[str, list[str]]:
    nm = load_json(os.path.join(DATA_DIR, "items_named.json")).get("named", [])
    items_dir = os.path.join(ROOT, "assets", "icons", "items")
    on_disk = {f for f in os.listdir(items_dir) if f.endswith(".png")} if os.path.isdir(items_dir) else set()
    by_fam: dict[str, list[str]] = collections.defaultdict(list)
    for rec in nm:
        fname = f"named_{rec['id']}.png"
        if fname in on_disk:
            fam = str(rec.get("family", "general") or "general")
            by_fam[fam].append(f"assets/icons/items/{fname}")
    return by_fam


def trim_sentence(text: str, max_len: int = 220) -> str:
    s = re.sub(r"\s+", " ", text or "").strip()
    if len(s) <= max_len:
        return s
    cut = s[: max_len - 1].rsplit(" ", 1)[0]
    return cut.rstrip(" ,;:") + "…"


# ---------------------------------------------------------------------------
# Reference Pickers (Batch & Single 1x1)
# ---------------------------------------------------------------------------

def refs_for_effects(batch: dict[str, Any]) -> list[str]:
    counts = collections.Counter(str(it.get("hue_key", "none")) for it in batch["items"])
    cands: list[str] = []
    for hk, _ in counts.most_common():
        cands.extend(EFFECT_REFS_BY_HUE.get(hk, EFFECT_REFS_BY_HUE["none"]))
    cands.extend(EFFECT_REFS_BY_HUE["none"])
    return existing_abs(cands, limit=4)


def refs_for_single_effect(item: dict[str, Any]) -> list[str]:
    hk = str(item.get("hue_key", "none"))
    cands = list(EFFECT_REFS_BY_HUE.get(hk, EFFECT_REFS_BY_HUE["none"]))
    cands.extend(EFFECT_REFS_BY_HUE["none"])
    return existing_abs(cands, limit=3)


def refs_for_techniques(batch: dict[str, Any]) -> list[str]:
    eg = str(batch.get("element_group", "none"))
    kind = str(batch.get("tech_kind", "main"))
    cands: list[str] = []
    if eg == "variant":
        els = collections.Counter(str(it.get("primary_element", "")) for it in batch["items"])
        for el, _ in els.most_common():
            cands.extend(VARIANT_TECH_REFS_BY_EL.get(el, []))
        cands.append(f"assets/icons/techniques/tech_{kind}_multi_high.png")
        cands.append(f"assets/icons/techniques/tech_{kind}_multi_low.png")
    else:
        cands.extend(TECH_REFS_BY_GROUP.get((eg, kind), []))
    cands.extend([
        "assets/icons/techniques/tech_main_multi_high.png",
        "assets/icons/techniques/tech_hundred_blades_canon.png",
        "assets/icons/techniques/tech_red_sun_scripture.png",
    ])
    return existing_abs(cands, limit=4)


def refs_for_single_technique(item: dict[str, Any], element_group: str) -> list[str]:
    kind = str(item.get("tech_kind", "main"))
    pe = str(item.get("primary_element", ""))
    low_first = int(item.get("tier", 0)) <= 1
    cands: list[str] = []
    if element_group == "variant" or pe in VARIANT_TECH_REFS_BY_EL:
        cands.extend(VARIANT_TECH_REFS_BY_EL.get(pe, []))
        pair = (
            [f"assets/icons/techniques/tech_{kind}_multi_low.png", f"assets/icons/techniques/tech_{kind}_multi_high.png"]
            if low_first else
            [f"assets/icons/techniques/tech_{kind}_multi_high.png", f"assets/icons/techniques/tech_{kind}_multi_low.png"]
        )
        cands.extend(pair)
    else:
        gc = list(TECH_REFS_BY_GROUP.get((element_group, kind), []))
        if low_first:
            gc = sorted(gc, key=lambda p: 0 if "_low." in p else (1 if "_high." in p else 2))
        cands.extend(gc)
    cands.extend([
        "assets/icons/techniques/tech_main_multi_high.png",
        "assets/icons/techniques/tech_hundred_blades_canon.png",
        "assets/icons/techniques/tech_red_sun_scripture.png",
    ])
    return existing_abs(cands, limit=3)


def refs_for_arts(batch: dict[str, Any], existing_arts_by_hue: dict[str, list[str]]) -> list[str]:
    return refs_for_arts_hue(str(batch.get("hue_key", "phys")), existing_arts_by_hue, limit=4)


def refs_for_arts_hue(hk: str, existing_arts_by_hue: dict[str, list[str]], limit: int = 3) -> list[str]:
    cands = list(existing_arts_by_hue.get(hk, []))
    if len(cands) > limit:
        step = max(1, len(cands) // limit)
        cands = [cands[i] for i in range(0, len(cands), step)][:limit]
    fallback_order = {
        "chaos": ["soul", "force", "fire"],
        "force": ["soul", "metal", "phys"],
        "heal": ["wood", "water", "light"],
        "body": ["phys", "fire", "earth"],
    }.get(hk, ["metal", "fire", "water", "wood"])
    for fb in fallback_order:
        cands.extend(existing_arts_by_hue.get(fb, [])[:2])
    return existing_abs(cands, limit=limit)


def refs_for_named_items(batch: dict[str, Any], existing_named_by_fam: dict[str, list[str]]) -> list[str]:
    cands = ["assets/icons/items/named_blade-mirror-trace-sword.png"]
    bases = list(batch.get("bases_in_batch", []))
    for b in bases[:2]:
        if b:
            cands.append(f"assets/icons/items/artifact_{b}.png")
    fam = str(batch.get("family", "general"))
    for p in existing_named_by_fam.get(fam, [])[:2]:
        cands.append(p)
    for b in bases[2:]:
        if b:
            cands.append(f"assets/icons/items/artifact_{b}.png")
    cands.extend([
        "assets/icons/items/artifact_phi_kiem.png",
        "assets/icons/items/artifact_an.png",
    ])
    return existing_abs(cands, limit=4)


def refs_for_single_named_item(item: dict[str, Any], existing_named_by_fam: dict[str, list[str]]) -> list[str]:
    cands = ["assets/icons/items/named_blade-mirror-trace-sword.png"]
    base = str(item.get("base", "")).strip()
    if base:
        cands.append(f"assets/icons/items/artifact_{base}.png")
    fam = str(item.get("family", "general"))
    for p in existing_named_by_fam.get(fam, [])[:1]:
        cands.append(p)
    cands.extend([
        "assets/icons/items/artifact_phi_kiem.png",
        "assets/icons/items/artifact_an.png",
    ])
    return existing_abs(cands, limit=3)


def refs_for_sects(batch: dict[str, Any]) -> list[str]:
    cands = [str(batch["ref_collage"])]
    tier = str(batch.get("tier", ""))
    kinds = {str(it.get("kind", "")) for it in batch["items"]}
    if tier == "great_seat" or "great_seat" in kinds:
        cands.extend([
            "assets/map/symbols/great_seat.png",
            "assets/map/symbols/sect_hall.png",
        ])
    else:
        if "minor_seat" in kinds:
            cands.append("assets/map/symbols/minor_seat.png")
        if "sect_hall" in kinds:
            cands.append("assets/map/symbols/sect_hall.png")
        cands.append("assets/map/symbols/great_seat.png")
    return existing_abs(cands, limit=4)


def refs_for_single_sect(item: dict[str, Any]) -> list[str]:
    cands: list[str] = []
    painting = str(item.get("painting", "")).strip()
    if painting:
        cands.append(painting)
    kind = str(item.get("kind", "minor_seat"))
    if kind == "great_seat":
        cands.append("assets/map/symbols/great_seat.png")
    elif kind == "sect_hall":
        cands.append("assets/map/symbols/sect_hall.png")
    else:
        cands.append("assets/map/symbols/minor_seat.png")
    return existing_abs(cands, limit=2)


# ---------------------------------------------------------------------------
# Brief Renderers — Sprite Sheets (--mode sheets)
# ---------------------------------------------------------------------------

def _ref_block(refs: list[str]) -> str:
    return "\n".join(f"- `{p}`" for p in refs)


def render_traits_brief(batch: dict[str, Any]) -> str:
    bid = batch["batch_id"]
    group = batch["group"]
    rim = batch["rim_style"]
    refs = existing_abs(TRAIT_REFS, limit=3)
    items = batch["items"]

    cells_lines: list[str] = []
    for slot in range(9):
        pos = POS_3X3[slot]
        if slot < len(items):
            it = items[slot]
            cells_lines.append(
                f"- **{pos}** (`{it['id']}`): {it['field_color']} glazed medallion field, "
                f"{it['subject']}."
            )
        else:
            cells_lines.append(f"- **{pos}** (UNUSED): Leave completely empty solid pure black `#000000`.")

    return f"""# Image-Generator Brief · `{bid}` (traits · {group})

- **image_name**: `{bid}`
- **Layout**: Single **square 3x3 sprite sheet (1024x1024)** — 9 evenly spaced round medallions with clear pure black `#000000` gutters and outer margins.
- **Target install**: `tools/asset-pipeline/google_sub/sheets/traits/{bid}.png` -> `assets/icons/traits/<id>.png`
- **Zero corner retries**: Outer corner pixels outside the circular medallion rims are cropped and circularly masked automatically (handling both dark and white/light outer corners), so **NEVER spend retries fixing outer corner color**.

## Style Reference Images (max 3 for `ImagePaths`; match lighting, rim weight, painterly finish & scale)
{_ref_block(refs)}

## Shared Style & Constraints
- Match the reference trait medallions' exact flat straight-on round medallion framing, subtle convex glazed enamel field sheen, and hand-painted xianxia icon rendering readable at 40-48 px.
- Every populated medallion uses **{rim}** around the outer circle.
- Pure solid black `#000000` background everywhere outside the 9 circular rims; uniform medallion diameters and clean spacing between cells.
- **Strictly NO text, NO letters, NO numbers, NO watermarks, NO grid lines, NO boxes.**

## Cells (Row-Major 3x3)
{chr(10).join(cells_lines)}
"""


def render_ui_brief(batch: dict[str, Any]) -> str:
    bid = batch["batch_id"]
    refs = existing_abs(UI_REFS, limit=4)
    items = batch["items"]

    cells_lines: list[str] = []
    for slot in range(9):
        pos = POS_3X3[slot]
        if slot < len(items):
            it = items[slot]
            cells_lines.append(
                f"- **{pos}** (`{it['id']}` — {it['name']}): {it['subject']}; accent palette: {it['accent']}."
            )
        else:
            cells_lines.append(f"- **{pos}** (UNUSED): Leave completely empty solid pure black `#000000`.")

    return f"""# Image-Generator Brief · `{bid}` (ui medallions)

- **image_name**: `{bid}`
- **Layout**: Single **square 3x3 sprite sheet (1024x1024)** — 9 evenly spaced round brass-rimmed UI medallions with clear pure black `#000000` gutters and outer margins.
- **Target install**: `tools/asset-pipeline/google_sub/sheets/ui/{bid}.png` -> `assets/icons/ui/<id>.png`

## Style Reference Images (match rim fretwork, deep navy/lacquer glaze & lighting)
{_ref_block(refs)}

## Shared Style & Constraints
- Match the reference UI medallions: flat straight-on circular medallion, carved antique brass Greek-key / cloud-fret rim, deep dark indigo-lacquer recessed interior with subtle glossy highlight, warm golden painterly xianxia focal motif readable at 36-48 px.
- Pure solid black `#000000` background everywhere outside the 9 circular rims; uniform medallion diameters and clean gutters.
- **Strictly NO text, NO letters, NO numbers, NO watermarks, NO grid lines, NO outer boxes.**

## Cells (Row-Major 3x3)
{chr(10).join(cells_lines)}
"""


def render_sects_brief(batch: dict[str, Any]) -> str:
    bid = batch["batch_id"]
    refs = refs_for_sects(batch)
    items = batch["items"]

    cells_lines: list[str] = []
    for slot in range(4):
        pos = POS_2X2[slot]
        if slot < len(items):
            it = items[slot]
            pal = it.get("accent_palette", {})
            leans = ", ".join(it.get("leans", [])) or "neutral"
            lean_desc = ", ".join(f"{h['name']} ({h['hex']})" for h in pal.get("lean_hues", []))
            accent_str = f"{pal.get('alignment_tone', 'aged brass')} ({pal.get('primary_hex', '#9E824C')})"
            if lean_desc:
                accent_str += f" + subtle {lean_desc}"
            look_short = trim_sentence(it.get("look", ""), 200)
            cells_lines.append(
                f"- **{pos}** (`#{it['id']}` — {it['name']}, {it['kind']} of {it['sect_name']} [{it['alignment']}, leans: {leans}]): "
                f"Derive architectural silhouette directly from the **{pos}** quadrant of the collage. "
                f"Visual landmarks: {look_short} "
                f"Subtle 1-2 tone sect roof/banner/aura accent: {accent_str}."
            )
        else:
            cells_lines.append(f"- **{pos}** (UNUSED): Leave completely empty flat pure chroma green `#00FF00`.")

    return f"""# Image-Generator Brief · `{bid}` (sects · {batch.get('tier', 'sect')})

- **image_name**: `{bid}`
- **Layout**: Single **square 2x2 sprite sheet (1024x1024)** on flat **pure chroma green `#00FF00`** background with generous `#00FF00` gutters and outer margins between all 4 architectural emblems.
- **Target install**: `tools/asset-pipeline/google_sub/sheets/sects/{bid}.png` -> `assets/map/symbols/places/<id>.png`

## Reference Images (2x2 Painting Collage + Style G Map Symbols)
{_ref_block(refs)}

## Shared Style G Silhouette Rules
- Derive each emblem's bold architectural silhouette **directly from the matching quadrant** (`Top-Left`, `Top-Right`, `Bottom-Left`, `Bottom-Right`) of `{os.path.basename(batch['ref_collage'])}` in the **exact same order**.
- Match the Style G map symbols (`great_seat.png` / `minor_seat.png` / `sect_hall.png`):
  - **Warm off-white `#FAF0D8` primary architectural fill**
  - **Bold dark brown `#2E1A0B` crisp ink outline** (thick enough to read cleanly at 46-64 px)
  - **1 flat shadow shade** for depth — **NO soft painterly gradients, NO hazy glow, NO ground terrain slab**
  - **Subtle tasteful 1-2 tone sect accent colors** on roofs, ridge tiles, banners, or tiny aura accents reflecting each sect's alignment/elements.
- Crisp flat vector-like cartographic emblem centered in each quadrant with clean `#00FF00` chroma green all around it (no green tint inside the building body).
- **Strictly NO text, NO letters, NO numbers, NO watermarks, NO grid lines, NO quadrant labels, NO drop shadows on the green background.**

## Quadrants (Exact Collage Order 2x2)
{chr(10).join(cells_lines)}
"""


def render_effects_brief(batch: dict[str, Any]) -> str:
    bid = batch["batch_id"]
    refs = refs_for_effects(batch)
    items = batch["items"]

    cells_lines: list[str] = []
    for slot in range(9):
        pos = POS_3X3[slot]
        if slot < len(items):
            it = items[slot]
            cells_lines.append(
                f"- **{pos}** (`{it['key']}` — {it['name']}, hue: {it['hue_name']} `{it['hue_hex']}`): "
                f"{it['subject']}."
            )
        else:
            cells_lines.append(f"- **{pos}** (UNUSED): Leave completely empty solid pure black `#000000`.")

    return f"""# Image-Generator Brief · `{bid}` (combat effects)

- **image_name**: `{bid}`
- **Layout**: Single **square 3x3 sprite sheet (1024x1024)** — 9 square painted combat-effect tiles arranged cleanly with thin pure black `#000000` gutters and outer margins.
- **Target install**: `tools/asset-pipeline/google_sub/sheets/effects/{bid}.png` -> `assets/icons/status/<key>.png`

## Style Reference Images (match dark hue-tinted tile ground & crisp glowing emblem contrast)
{_ref_block(refs)}

## Shared Style & Constraints
- Match the reference status/counter/stance icons: full-bleed square tiles (no circular rim or ornate UI frame), deep dark hue-tinted vignette background, bold high-contrast glowing xianxia combat symbol centered and readable at 36-48 px.
- Separate the 9 square tiles cleanly with clear pure black `#000000` gutters and outer margins.
- **Strictly NO text, NO letters, NO numbers, NO watermarks, NO grid lines, NO decorative borders.**

## Cells (Row-Major 3x3)
{chr(10).join(cells_lines)}
"""


def render_techniques_brief(batch: dict[str, Any]) -> str:
    bid = batch["batch_id"]
    eg = batch.get("element_group", "none")
    kind = batch.get("tech_kind", "main")
    refs = refs_for_techniques(batch)
    items = batch["items"]

    cells_lines: list[str] = []
    for slot in range(9):
        pos = POS_3X3[slot]
        if slot < len(items):
            it = items[slot]
            tier = int(it.get("tier", 0))
            rar = int(it.get("rarity", max(1, min(6, tier + 2))))
            rv = TECH_RARITY_VISUALS.get(rar, TECH_RARITY_VISUALS[3])
            tname = str(it.get("tier_name", rv["tier_name"]))
            cells_lines.append(
                f"- **{pos}** (`{it['key']}`, {tname} · Rarity {rar}/6 {rv['vi']}, {it['hue_name']} `{it['hue_hex']}`): "
                f"{it['subject']}."
            )
        else:
            cells_lines.append(f"- **{pos}** (UNUSED): Leave completely empty solid pure black `#000000`.")

    return f"""# Image-Generator Brief · `{bid}` (techniques · {eg} / {kind})

- **image_name**: `{bid}`
- **Layout**: Single **square 3x3 sprite sheet (1024x1024)** — 9 square painted công pháp manual/scripture icons arranged cleanly with clear pure black `#000000` gutters and outer margins.
- **Target install**: `tools/asset-pipeline/google_sub/sheets/techniques/{bid}.png` -> `assets/icons/techniques/<key>.png`

## Style Reference Images (match book/scroll angle, monochrome element glow & lighting)
{_ref_block(refs)}

## Shared Style & Constraints
- Match the reference technique icons: square full-bleed painterly xianxia manual/scripture tiles on a rich dark element-tinted background darker toward corners, with a glowing focal book/scroll/emblem readable at 48 px.
- Strictly scale manual binding richness and qi aura intensity by each cell's **Rarity** rank (`Hoàng giai` R2 humble cloth/plain wood + faint wisp -> `Huyền giai` R3 neat lacquer/silver + steady glow -> `Địa giai` R4 carved jade/bronze filigree + surging qi -> `Thiên giai` R5 imperial gold/jade + blazing vortex).
- Make each of the 9 manuals visually distinct (vary binding ornament, cover motif, ribbon/seal silhouette, and elemental energy flow to reflect each title).
- Clean pure black `#000000` gutters and outer margins separating the 9 square cells.
- **Strictly NO text, NO calligraphy characters, NO letters, NO numbers, NO watermarks, NO grid lines, NO borders or frames.**

## Cells (Row-Major 3x3)
{chr(10).join(cells_lines)}
"""


def render_arts_brief(batch: dict[str, Any], existing_arts_by_hue: dict[str, list[str]]) -> str:
    bid = batch["batch_id"]
    hk = batch.get("hue_key", "phys")
    hname = batch.get("hue_name", "bone white")
    hhex = batch.get("hue_hex", "#BFB39A")
    items = batch["items"]

    cells_lines: list[str] = []
    for slot in range(9):
        pos = POS_3X3[slot]
        if slot < len(items):
            it = items[slot]
            subj = trim_sentence(str(it.get("subject", "")), 360)
            cells_lines.append(
                f"- **{pos}** (`{it['key']}` — {it['name']}): {subj}."
            )
        else:
            cells_lines.append(f"- **{pos}** (UNUSED): Leave completely empty solid pure black `#000000`.")

    return f"""# Image-Generator Brief · `{bid}` (arts · {hk} · {hname} `{hhex}`)

- **image_name**: `{bid}`
- **Layout**: Single **square 3x3 sprite sheet (1024x1024)** — 9 square painted combat-art action icons arranged cleanly with clear pure black `#000000` gutters and outer margins (pure text-to-image, 0 reference images).
- **Target install**: `tools/asset-pipeline/google_sub/sheets/arts/{bid}.png` -> `assets/icons/arts/<key>.png` & `@256.png`

## Shared Style & Constraints
- Loose semi-realistic digital oil painting with expressive impasto brushwork, soft atmospheric misty edges, heavy volumetric bloom bleeding over dark silhouettes, drifting glowing sparks, and directional motion blur.
- Nearly monochrome **{hname} (`{hhex}`)** colour field darker toward the corners of every cell, dark atmospheric silhouettes cut against intense glowing white-hot energy mid-moment, dynamic diagonal crop readable at 48 px.
- Give each of the 9 tiles a distinct unmistakable action silhouette matching its specific art description.
- Clean pure black `#000000` gutters and outer margins separating the 9 square cells.
- **Strictly loose painterly concept art ONLY — NO crisp dark ink outlines, NO anime lineart, NO cel shading, NO flat vector shapes, NO magic rune circles, NO floating sigils or calligraphy glyphs, NO text, NO letters, NO numbers, NO watermarks, NO grid lines, NO UI frames or borders.**

## Cells (Row-Major 3x3)
{chr(10).join(cells_lines)}
"""


def render_named_items_brief(batch: dict[str, Any], existing_named_by_fam: dict[str, list[str]]) -> str:
    bid = batch["batch_id"]
    fam = batch.get("family", "general")
    bases = ", ".join(batch.get("bases_in_batch", [])) or "artifact"
    items = batch["items"]

    cells_lines: list[str] = []
    for slot in range(9):
        pos = POS_3X3[slot]
        if slot < len(items):
            it = items[slot]
            grade = int(it.get("grade", 1))
            rar = int(it.get("rarity", max(1, min(6, grade + 1))))
            rv = ITEM_RARITY_VISUALS.get(rar, ITEM_RARITY_VISUALS[3])
            cells_lines.append(
                f"- **{pos}** (`{it['key']}`, base `{it['base']}`, grade {grade} · Rarity {rar}/6 {rv['vi']}): {it['subject']}."
            )
        else:
            cells_lines.append(f"- **{pos}** (UNUSED): Leave completely empty solid pure black `#000000`.")

    return f"""# Image-Generator Brief · `{bid}` (named_items · {fam} · bases: {bases})

- **image_name**: `{bid}`
- **Layout**: Single **square 3x3 sprite sheet (1024x1024)** — 9 square painted xianxia artifact inventory icons arranged cleanly with clear pure black `#000000` gutters and outer margins (pure text-to-image, 0 reference images).
- **Target install**: `tools/asset-pipeline/google_sub/sheets/named_items/{bid}.png` -> `assets/icons/items/<key>.png`

## Shared Style & Constraints
- Historical museum-artifact concept-art finish: refined semi-realistic digital oil painting with tactile surfaces (weathered steel, aged bronze, translucent carved jade, lacquered wood, woven silk), gentle warm studio key light from the upper left, deep soft shadow falloff, soft dark edges, and delicate wispy spiritual energy — single object centred filling ~80% of each cell in clean three-quarter view on a plain very dark warm-brown background with soft dark vignette, readable at 48 px.
- **Strict rarity visual hierarchy**: Scale craftsmanship, ornament richness, and elemental glow strictly by each cell's **Rarity** rank (`Hạ` R2 humble/restrained faint wisp -> `Trung` R3 clean sect craft & steady glow -> `Thượng` R4 masterwork gold/jade filigree & surging qi -> `Cực` R5 apex imperial cresting & blazing vortex). NEVER inflate lower rarities to match higher-grade relics or flatten Cực relics to look plain.
- Make each of the 9 named artifacts unmistakably distinct in silhouette, materials, inlays/engravings, and delicate wispy elemental aura matching its rarity and title.
- Clean pure black `#000000` gutters and outer margins separating the 9 square cells.
- **Strictly loose semi-realistic oil concept art ONLY — NO crisp dark ink outlines, NO anime cel shading, NO flat vector/mobile-RPG plastic finish, NO magic rune circles, NO floating calligraphy, NO text, NO letters, NO numbers, NO watermarks, NO grid lines, NO rarity borders or frames.**

## Cells (Row-Major 3x3)
{chr(10).join(cells_lines)}
"""


# ---------------------------------------------------------------------------
# Brief Renderers — Individual 1-by-1 Full-Res (--mode 1x1)
# ---------------------------------------------------------------------------

def render_1x1_trait_brief(item: dict[str, Any]) -> str:
    tid = str(item["id"])
    group = str(item.get("group", "trait"))
    rim = str(item.get("rim_style", "a carved antique bronze rim"))
    field_col = str(item.get("field_color", "a warm deep teal"))
    subject = str(item.get("subject", ""))
    refs = existing_abs(TRAIT_REFS, limit=3)

    return f"""# 1x1 Brief · `trait_{tid}` ({group})

- **image_name**: `trait_{tid}`
- **Canvas**: Single **1024x1024** square image on pure solid black `#000000` background.
- **Target install**: `{item['target']}`
- **Zero corner retries**: Outer corner pixels outside the circular medallion rim are cropped and circularly masked automatically (handling both dark and white/light outer corners), so **NEVER spend retries fixing outer corner color**.

## Style Reference Images (max 3 for `ImagePaths`)
{_ref_block(refs)}

## Prompt
- **ONE centered flat straight-on circular xianxia trait medallion** filling the square cleanly like brave.png (~95%) on a completely solid pure black `#000000` background.
- **Outer rim**: {rim}.
- **Glazed enamel field**: {field_col} convex enamel disc with subtle top-left glaze sheen matching the reference medallions.
- **Centered subject**: bold hand-painted focal motif depicting **{subject}**, crisp and readable at 40–48 px.
- **Strictly NO text, NO letters, NO numbers, NO watermarks, NO extra objects, NO square frame or box.**
"""


def render_1x1_sect_brief(item: dict[str, Any]) -> str:
    sid = str(item["id"])
    kind = str(item.get("kind", "minor_seat"))
    pal = item.get("accent_palette", {})
    leans = ", ".join(item.get("leans", [])) or "neutral"
    lean_desc = ", ".join(f"{h['name']} ({h['hex']})" for h in pal.get("lean_hues", []))
    accent_str = f"{pal.get('alignment_tone', 'aged brass')} ({pal.get('primary_hex', '#9E824C')})"
    if lean_desc:
        accent_str += f" + muted {lean_desc}"
    look_short = trim_sentence(item.get("look", ""), 220)
    refs = refs_for_single_sect(item)
    sym_ref_name = "sect_hall.png" if kind == "sect_hall" else ("great_seat.png" if kind == "great_seat" else "minor_seat.png")

    return f"""# 1x1 Brief · `sect_sil_place_{sid}` ({item['name']} · {kind})

- **image_name**: `sect_sil_place_{sid}`
- **Canvas**: Single **1024x1024** square image on flat **pure chroma green `#00FF00`** background.
- **Target install**: `{item['target']}`

## Reference Images (Place Painting + Style G Symbol `{sym_ref_name}`)
{_ref_block(refs)}

## Prompt
- **ONE centered Style G architectural map silhouette** filling ~80% of the canvas on completely flat pure chroma green `#00FF00` background.
- Derive the landmark silhouette directly from the attached place painting (`{item.get('painting', '')}`) for **{item['name']}** ({kind} of {item['sect_name']}, {item['alignment']}, leans: {leans}).
- **Architectural landmarks**: {look_short}
- **Style G rendering** (match `{sym_ref_name}`):
  - Warm off-white `#FAF0D8` primary architectural fill with **1 flat warm tan shadow shade**.
  - Thick, crisp closed dark-brown `#2E1A0B` ink outline sealing all outer edges and interior roofs (readable at 46–64 px).
  - Tasteful **muted** roof/banner accent tint reflecting the sect palette: {accent_str} (if green/jade, keep deeply muted pine/slate `#3A6E5C` — NEVER bright or neon green).
- **Strictly NO drop shadow, NO soft gradients, NO ground terrain slab, NO text, NO letters, NO numbers, NO watermarks.**
"""


def render_1x1_ui_brief(item: dict[str, Any]) -> str:
    uid = str(item["id"])
    refs = existing_abs(UI_REFS, limit=3)

    return f"""# 1x1 Brief · `{uid}` (ui medallion)

- **image_name**: `{uid}`
- **Canvas**: Single **1024x1024** square image on pure solid black `#000000` background.
- **Target install**: `{item['target']}`
- **Zero corner retries**: Outer corner pixels outside the circular medallion rim are cropped and circularly masked automatically (handling both dark and white/light outer corners), so **NEVER spend retries fixing outer corner color**.

## Style Reference Images (max 3 for `ImagePaths`)
{_ref_block(refs)}

## Prompt
- **ONE centered flat straight-on circular brass-rimmed UI medallion** filling the square cleanly like win_abode.png (~95%) on pure solid black `#000000` background.
- Carved antique brass Greek-key / cloud-fret outer rim, deep dark indigo-lacquer recessed interior with subtle glossy highlight.
- **Centered subject**: **{item['subject']}**; accent palette: {item['accent']}; bold and readable at 36–48 px.
- **Strictly NO text, NO letters, NO numbers, NO watermarks, NO outer boxes.**
"""


def render_1x1_effect_brief(item: dict[str, Any]) -> str:
    key = str(item["key"])
    refs = refs_for_single_effect(item)
    subj = trim_sentence(str(item.get("subject", "")), 240)

    return f"""# 1x1 Brief · `{key}` (combat effect · {item['name']})

- **image_name**: `{key}`
- **Canvas**: Single **1024x1024** full-bleed square icon tile.
- **Target install**: `{item['target']}`

## Style Reference Images
{_ref_block(refs)}

## Prompt
- **ONE full-bleed square painted xianxia combat-effect icon** matching the reference status/counter/stance tiles (no circular medallion rim, no UI frame).
- **Color palette**: deep dark vignette background tinted **{item['hue_name']} (`{item['hue_hex']}`)** with a high-contrast glowing central combat emblem.
- **Subject**: {subj}. Bold unmistakable silhouette readable at 32–48 px.
- **Strictly NO text, NO letters, NO numbers, NO watermarks, NO decorative borders or frames.**
"""


def render_1x1_technique_brief(item: dict[str, Any], element_group: str) -> str:
    key = str(item["key"])
    tier = int(item.get("tier", 0))
    rarity = int(item.get("rarity", max(1, min(6, tier + 2))))
    rv = TECH_RARITY_VISUALS.get(rarity, TECH_RARITY_VISUALS[3])
    tier_name = str(item.get("tier_name", rv["tier_name"]))
    refs = refs_for_single_technique(item, element_group)
    subj = trim_sentence(str(item.get("subject", "")), 360)

    return f"""# 1x1 Brief · `{key}` (technique · {element_group}/{item['tech_kind']} · {tier_name} · Rarity {rarity}/6 {rv['vi']})

- **image_name**: `{key}`
- **Canvas**: Single **1024x1024** full-bleed square icon tile.
- **Target install**: `{item['target']}`

## Style Reference Images
{_ref_block(refs)}

## Prompt
- **ONE full-bleed square painted xianxia công pháp manual/scripture icon** calibrated to **Rarity {rarity}/6 ({rv['vi']} · {rv['en']}, {tier_name})**, matching the reference technique framing.
- **Color field**: rich dark monochrome **{item['hue_name']} (`{item['hue_hex']}`)** background darker toward the corners. Calibrate manual binding richness and qi aura luminosity strictly to the **Rarity & Visual Power** tier below (do NOT inflate lower-tier manuals to look like apex Cực tomes, and do NOT make higher-tier manuals look plain).
- **Rarity & Visual Power ({rv['vi']} · {tier_name}, Rarity {rarity}/6)**: {rv['craft']} {rv['energy']}
- **Subject**: {subj} — make cover ornament, binding, and elemental energy flow unmistakable for **{item['name']}**, readable at 48 px.
- **Strictly NO text, NO calligraphy characters, NO letters, NO numbers, NO watermarks, NO borders or frames.**
"""


def render_1x1_art_brief(item: dict[str, Any], existing_arts_by_hue: dict[str, list[str]]) -> str:
    key = str(item["key"])
    hk = str(item.get("hue_key", "phys"))
    hname = str(item.get("hue_name", "bone white"))
    hhex = str(item.get("hue_hex", "#BFB39A"))
    subj = trim_sentence(str(item.get("subject", "")), 550).rstrip(".")
    framing = str(item.get("framing", "")).strip().rstrip(".")

    if framing:
        prompt_block = f"""## Prompt
- Square game ability icon, semi-realistic painted concept art, cinematic spell-effect still, Chinese xianxia cultivation theme. Loose digital oil painting with expressive impasto brushwork, soft atmospheric misty edges, heavy volumetric bloom bleeding over dark silhouettes, drifting glowing sparks, and energetic motion streaks.
- The whole square is filled with a rich **{hname} (`{hhex}`)** colour field darker toward the corners; nearly monochrome, one hue family from deep near-black shadow to blazing white-hot energy core. Solid forms are dark silhouettes cut against intense glowing energy, which is the brightest thing in the image.
- **Composition**: {framing}; vivid and luminous, high contrast, cropped tight so the effect fills the frame and runs off its edges, readable at 48 pixels.
- **Subject**: {subj}.
- **Strictly loose painterly spell-effect concept art ONLY — NO photorealistic 3D renders, NO studio-lit props, NO realistic skin-tone hands, NO miniature dioramas, NO crisp dark ink outlines, NO anime lineart, NO cel shading, NO flat vector shapes, NO magic rune circles, NO floating sigils or calligraphy glyphs, NO text, NO letters, NO numbers, NO border, NO frame, NO UI, NO watermark.**"""
    else:
        prompt_block = f"""## Prompt
- Square game ability icon, semi-realistic painted concept art, cinematic spell-effect still, Chinese xianxia cultivation theme. Loose digital oil painting with expressive impasto brushwork, soft atmospheric misty edges, heavy volumetric bloom bleeding over dark silhouettes, drifting glowing sparks, and directional motion blur.
- Rich **{hname} (`{hhex}`)** monochrome colour field darker toward the corners from deep near-black shadow to blazing white-hot energy core; tight dynamic diagonal crop filling the frame and running off its edges, high contrast, readable at 48 pixels.
- **Subject**: {subj}.
- **Strictly loose painterly concept art ONLY — NO crisp dark ink outlines, NO anime lineart, NO cel shading, NO flat vector shapes, NO magic rune circles, NO floating sigils or calligraphy glyphs, NO text, NO letters, NO numbers, NO border, NO frame, NO UI, NO watermark.**"""

    return f"""# 1x1 Brief · `{key}` (art · {hk} · {hname} `{hhex}`)

- **image_name**: `{key}`
- **Canvas**: Single **1024x1024** full-bleed square combat-art action icon (pure text-to-image, 0 image refs).
- **Target install**: `{item['target']}` & `{item['target_256']}`

{prompt_block}
"""


def render_1x1_named_item_brief(item: dict[str, Any], existing_named_by_fam: dict[str, list[str]]) -> str:
    key = str(item["key"])
    grade = int(item.get("grade", 1))
    rarity = int(item.get("rarity", max(1, min(6, grade + 1))))
    rv = ITEM_RARITY_VISUALS.get(rarity, ITEM_RARITY_VISUALS[3])
    grade_name = str(item.get("grade_name", f"Grade {grade}"))
    subj = trim_sentence(str(item.get("subject", "")), 550).rstrip(".")
    pose_and_angle = str(item.get("pose_and_angle", "")).strip().rstrip(".")
    lighting = str(item.get("lighting", "")).strip().rstrip("., ")

    if pose_and_angle and lighting:
        prompt_block = f"""## Prompt
- **ONE full-bleed square painted xianxia inventory artifact icon** ({rv['headline']}). Refined semi-realistic digital oil painting with tactile museum-artifact surfaces (weathered steel, aged bronze, carved jade, silk), {lighting}, soft dark edges, and natural painterly depth.
- **Pose & Framing**: single isolated object centred filling ~80% of canvas, {pose_and_angle}, on a plain very dark warm-brown background with soft dark vignette, readable at 48 px.
- **Rarity & Visual Power ({rv['vi']} · {rv['en']}, Rarity {rarity}/6 · {grade_name})**: {rv['scale']}
- **Visual Concept**: {subj}.
- **Strictly loose painterly oil concept art ONLY — NO crisp dark ink outlines, NO anime cel shading, NO flat vector/plastic finish, NO magic rune circles, NO floating calligraphy, NO text, NO letters, NO numbers, NO watermark, NO rarity borders or frames.**"""
    else:
        prompt_block = f"""## Prompt
- **ONE full-bleed square painted xianxia inventory artifact icon** ({rv['headline']}). Refined semi-realistic digital oil painting with tactile museum-artifact surfaces (weathered steel, aged bronze, carved jade, silk), gentle warm key light from upper left, soft dark edges, and wispy spiritual energy.
- Single isolated object centred filling ~80% of canvas in clean three-quarter view on a plain very dark warm-brown background with soft dark vignette, readable at 48 px.
- **Rarity & Visual Power ({rv['vi']} · {rv['en']}, Rarity {rarity}/6 · {grade_name})**: {rv['scale']}
- **Subject**: {subj}.
- **Strictly loose painterly oil concept art ONLY — NO crisp dark ink outlines, NO anime cel shading, NO flat vector/plastic finish, NO magic rune circles, NO floating calligraphy, NO text, NO letters, NO numbers, NO watermark, NO rarity borders or frames.**"""

    return f"""# 1x1 Brief · `{key}` (named_item · {item.get('family', 'general')} · base `{item.get('base', '')}` · grade {grade} {grade_name} · Rarity {rarity}/6 {rv['vi']})

- **image_name**: `{key}`
- **Canvas**: Single **1024x1024** full-bleed square inventory icon (pure text-to-image, 0 image refs).
- **Target install**: `{item['target']}`

{prompt_block}
"""


# ---------------------------------------------------------------------------
# Writers & Drivers
# ---------------------------------------------------------------------------

def write_brief(base_dir: str, category: str, stem: str, content: str) -> str:
    cat_dir = os.path.join(base_dir, category)
    os.makedirs(cat_dir, exist_ok=True)
    out_path = os.path.join(cat_dir, f"{stem}.md")
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(content)
    return out_path


def _clean_stale_md(cat_dir: str, kept_stems: set[str]) -> None:
    if not os.path.isdir(cat_dir):
        return
    for fname in os.listdir(cat_dir):
        if fname.endswith(".md") and fname[:-3] not in kept_stems:
            os.remove(os.path.join(cat_dir, fname))


def run_sheets_mode(existing_arts_by_hue: dict[str, list[str]], existing_named_by_fam: dict[str, list[str]]) -> int:
    counts: dict[str, int] = collections.Counter()

    traits_m = load_json(os.path.join(MANIFEST_DIR, "traits_missing.json"))
    for b in traits_m.get("batches", []):
        write_brief(PROMPTS_DIR, "traits", b["batch_id"], render_traits_brief(b))
        counts["traits"] += 1

    sects_m = load_json(os.path.join(MANIFEST_DIR, "sects_missing.json"))
    for b in sects_m.get("batches", []):
        write_brief(PROMPTS_DIR, "sects", b["batch_id"], render_sects_brief(b))
        counts["sects"] += 1

    ui_m = load_json(os.path.join(MANIFEST_DIR, "ui_missing.json"))
    for b in ui_m.get("batches", []):
        sub = b.get("sub_category", b.get("category", "ui"))
        if sub == "ui":
            write_brief(PROMPTS_DIR, "ui", b["batch_id"], render_ui_brief(b))
            counts["ui"] += 1
        else:
            write_brief(PROMPTS_DIR, "effects", b["batch_id"], render_effects_brief(b))
            counts["effects"] += 1

    tech_m = load_json(os.path.join(MANIFEST_DIR, "techniques_missing.json"))
    for b in tech_m.get("batches", []):
        write_brief(PROMPTS_DIR, "techniques", b["batch_id"], render_techniques_brief(b))
        counts["techniques"] += 1

    arts_m = load_json(os.path.join(MANIFEST_DIR, "arts_missing.json"))
    for b in arts_m.get("batches", []):
        write_brief(PROMPTS_DIR, "arts", b["batch_id"], render_arts_brief(b, existing_arts_by_hue))
        counts["arts"] += 1

    named_m = load_json(os.path.join(MANIFEST_DIR, "named_items_missing.json"))
    for b in named_m.get("batches", []):
        write_brief(PROMPTS_DIR, "named_items", b["batch_id"], render_named_items_brief(b, existing_named_by_fam))
        counts["named_items"] += 1

    total = sum(counts.values())
    print("=== Generated Sprite-Sheet Prompt Briefs (prompts/) ===")
    for cat in ("traits", "sects", "ui", "effects", "techniques", "arts", "named_items"):
        print(f"  {cat:12s}: {counts[cat]} .md files")
    print(f"  TOTAL       : {total} .md files")
    return 0


def run_1x1_mode(existing_arts_by_hue: dict[str, list[str]], existing_named_by_fam: dict[str, list[str]]) -> int:
    counts: dict[str, int] = collections.Counter()
    skipped: dict[str, int] = collections.Counter()
    kept: dict[str, set[str]] = collections.defaultdict(set)

    # 1. traits
    traits_m = load_json(os.path.join(MANIFEST_DIR, "traits_missing.json"))
    for b in traits_m.get("batches", []):
        for it in b.get("items", []):
            if target_exists(it):
                skipped["traits"] += 1
                continue
            stem = str(it["id"])
            write_brief(PROMPTS_1X1_DIR, "traits", stem, render_1x1_trait_brief(it))
            kept["traits"].add(stem)
            counts["traits"] += 1

    # 2. sects
    sects_m = load_json(os.path.join(MANIFEST_DIR, "sects_missing.json"))
    for b in sects_m.get("batches", []):
        for it in b.get("items", []):
            if target_exists(it):
                skipped["sects"] += 1
                continue
            stem = str(it["id"])
            write_brief(PROMPTS_1X1_DIR, "sects", stem, render_1x1_sect_brief(it))
            kept["sects"].add(stem)
            counts["sects"] += 1

    # 3. ui + effects
    ui_m = load_json(os.path.join(MANIFEST_DIR, "ui_missing.json"))
    for b in ui_m.get("batches", []):
        sub = b.get("sub_category", b.get("category", "ui"))
        for it in b.get("items", []):
            if target_exists(it):
                skipped[sub] += 1
                continue
            if sub == "ui":
                stem = str(it["id"])
                write_brief(PROMPTS_1X1_DIR, "ui", stem, render_1x1_ui_brief(it))
            else:
                key = str(it["key"])
                stem = key[len("effect_"):] if key.startswith("effect_") else key
                write_brief(PROMPTS_1X1_DIR, "effects", stem, render_1x1_effect_brief(it))
            kept[sub].add(stem)
            counts[sub] += 1

    # 4. techniques
    tech_m = load_json(os.path.join(MANIFEST_DIR, "techniques_missing.json"))
    for b in tech_m.get("batches", []):
        eg = str(b.get("element_group", "none"))
        for it in b.get("items", []):
            if target_exists(it):
                skipped["techniques"] += 1
                continue
            stem = str(it["id"])
            write_brief(PROMPTS_1X1_DIR, "techniques", stem, render_1x1_technique_brief(it, eg))
            kept["techniques"].add(stem)
            counts["techniques"] += 1

    # 5. arts
    arts_m = load_json(os.path.join(MANIFEST_DIR, "arts_missing.json"))
    for b in arts_m.get("batches", []):
        for it in b.get("items", []):
            if target_exists(it):
                skipped["arts"] += 1
                continue
            stem = str(it["id"])
            write_brief(PROMPTS_1X1_DIR, "arts", stem, render_1x1_art_brief(it, existing_arts_by_hue))
            kept["arts"].add(stem)
            counts["arts"] += 1

    # 6. named_items
    named_m = load_json(os.path.join(MANIFEST_DIR, "named_items_missing.json"))
    for b in named_m.get("batches", []):
        for it in b.get("items", []):
            if target_exists(it):
                skipped["named_items"] += 1
                continue
            stem = str(it["id"])
            write_brief(PROMPTS_1X1_DIR, "named_items", stem, render_1x1_named_item_brief(it, existing_named_by_fam))
            kept["named_items"].add(stem)
            counts["named_items"] += 1

    for cat in ("traits", "sects", "ui", "effects", "techniques", "arts", "named_items"):
        _clean_stale_md(os.path.join(PROMPTS_1X1_DIR, cat), kept[cat])

    total = sum(counts.values())
    total_skipped = sum(skipped.values())
    print("=== Generated 1x1 Full-Res Prompt Briefs (prompts_1x1/) ===")
    for cat in ("traits", "sects", "ui", "effects", "techniques", "arts", "named_items"):
        print(f"  {cat:12s}: {counts[cat]:4d} .md files  (skipped {skipped[cat]} already installed)")
    print(f"  TOTAL       : {total:4d} .md files  (skipped {total_skipped} already installed)")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Build image-generator prompt briefs from missing-asset manifests.")
    ap.add_argument(
        "--mode",
        choices=("sheets", "1x1"),
        default="sheets",
        help="'sheets' emits sprite-sheet briefs under prompts/; '1x1' emits individual full-res briefs under prompts_1x1/ for missing items only.",
    )
    ap.add_argument(
        "--batches",
        action="store_true",
        help="Also generate 8-10 item worker batches under tools/asset-pipeline/google_sub/batches/ from remaining prompts_1x1/.",
    )
    args = ap.parse_args()

    existing_arts_by_hue = build_existing_arts_by_hue()
    existing_named_by_fam = build_existing_named_by_family()

    if args.mode == "1x1":
        rc = run_1x1_mode(existing_arts_by_hue, existing_named_by_fam)
    else:
        rc = run_sheets_mode(existing_arts_by_hue, existing_named_by_fam)

    if args.batches and rc == 0:
        if HERE not in sys.path:
            sys.path.insert(0, HERE)
        import make_batches
        make_batches.generate_batches()

    return rc


if __name__ == "__main__":
    sys.exit(main())
