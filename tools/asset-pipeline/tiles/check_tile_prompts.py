"""Pre-Spend Prompt Linter for the Generic Tile Landscape Art Pipeline.

Validates tools/asset-pipeline/tiles/tile_art_catalog.json against:
  - Coverage of all 19 continent biomes, unique card IDs, valid family references
  - Valid tag vocabularies (climate, elevation, geography, dev_tier, features, good_hint)
  - Family visual cohesion: sibling families (>=2 cards) share identical family_anchor
    and have distinct, non-empty variant_composition strings
  - Zero banned landmark/building/human/fantasy/UI terms inside family_anchor and
    variant_composition
  - Aerial golden-hour style alignment (zero stale overcast/eye-level/desaturated/muted
    phrasing; every family_anchor specifies steep aerial view and golden-hour light)
  - Climate truth (no snow/ice/frost in warm-only cards; no palm/jungle/tropical in
    cold-only cards)
  - Geography & dev-tier truth (no sea/surf/ocean in inland cards; wild-only cards
    must not mention roads, footpaths, tracks, terraces, fields, fences, farms, or roofs)

Usage (repo root):
  python -I tools/asset-pipeline/tiles/check_tile_prompts.py
  python -I tools/asset-pipeline/tiles/check_tile_prompts.py --catalog path/to/catalog.json
"""
import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_CATALOG = os.path.join(HERE, "tile_art_catalog.json")

REQUIRED_BIOMES = (
    "temperate_forest",
    "bamboo_forest",
    "jungle",
    "grassland",
    "steppe",
    "desert",
    "salt_flats",
    "badlands",
    "swamp",
    "mangrove",
    "highland",
    "high_mountain",
    "karst",
    "volcano",
    "tundra",
    "glacier",
    "miasma",
    "lake",
    "sea",
)

VALID_CLIMATES = {"cold", "mild", "warm"}
VALID_ELEVATIONS = {"low", "mid", "high"}
VALID_GEOGRAPHIES = {"inland", "river", "coastal", "road", "pass", "hills", "flats"}
VALID_DEV_TIERS = {"wild", "rural", "settled"}
VALID_FEATURES = {"lava", "hot_spring", "ice_field", "ore_vein", "karst_core", "river"}
VALID_GOOD_HINTS = {"", "herb", "ore", "beast"}

ID_PATTERN = re.compile(r"^[a-z0-9_]+$")

# Zero banned landmark/building/human/fantasy/UI terms inside family_anchor & variant_composition
BANNED_PATTERNS = [
    (r"\btemples?\b", "banned landmark term 'temple'"),
    (r"\bpagodas?\b", "banned landmark term 'pagoda'"),
    (r"\bsects?\b", "banned landmark term 'sect'"),
    (r"\bpalaces?\b", "banned landmark term 'palace'"),
    (r"\bpavilions?\b", "banned landmark term 'pavilion'"),
    (r"\bfortress(?:es)?\b", "banned landmark term 'fortress'"),
    (r"\bvillages?\b", "banned settlement term 'village'"),
    (r"\btowns?\b", "banned settlement term 'town'"),
    (r"\bcit(?:y|ies)\b", "banned settlement term 'city'"),
    (r"\bhouses?\b", "banned building term 'house'"),
    (r"\bcottages?\b", "banned building term 'cottage'"),
    (r"\bhuts?\b", "banned building term 'hut'"),
    (r"\bcave\s+entrances?\b", "banned feature term 'cave entrance'"),
    (r"\btunnels?\b", "banned feature term 'tunnel'"),
    (r"\bdug-?outs?\b", "banned feature term 'dugout'"),
    (r"\bruins?\b", "banned landmark term 'ruin'"),
    (r"\bshrines?\b", "banned landmark term 'shrine'"),
    (r"\bstatues?\b", "banned landmark term 'statue'"),
    (r"\bcaravans?\b", "banned human/vehicle term 'caravan'"),
    (r"\bboats?\b", "banned vehicle term 'boat'"),
    (r"\bships?\b", "banned vehicle term 'ship'"),
    (r"\bpersons?\b", "banned human term 'person'"),
    (r"\bpeople\b", "banned human term 'people'"),
    (r"\bglowing\b", "banned fantasy term 'glowing'"),
    (r"\bportals?\b", "banned fantasy term 'portal'"),
    (r"\btext\b", "banned UI term 'text'"),
    (r"\bwatermarks?\b", "banned UI term 'watermark'"),
    (r"\bdioramas?\b", "banned style term 'diorama'"),
    (r"\bminiatures?\b", "banned style term 'miniature'"),
    (r"\bmodern\b", "banned anachronism term 'modern'"),
    (r"\bconcrete\b", "banned anachronism term 'concrete'"),
]

# Style-alignment guard: forbid stale eye-level/overcast/desaturated phrasing
STALE_STYLE_PATTERNS = [
    (r"\bovercast\b", "stale style term 'overcast'"),
    (r"\beye-?level\b", "stale style term 'eye-level'"),
    (r"\bdesaturated\b", "stale style term 'desaturated'"),
    (r"\bmuted\b", "stale style term 'muted'"),
    (r"\bflat\s+(?:grey|gray|silver-grey|pale-grey)\s+(?:sky|cloud)", "stale style term 'flat grey sky'"),
    (r"\bhorizon\s+in\s+the\s+upper\s+third\b", "stale style term 'horizon in the upper third'"),
    (r"\bsurveyor'?s\s+(?:vantage|angle)\b", "stale style term 'surveyor's vantage/angle'"),
    (r"\blow[- ]contrast\b", "stale style term 'low-contrast'"),
    (r"\bwashed-?out\b", "stale style term 'washed-out'"),
]

WARM_ONLY_FORBIDDEN = [
    (r"\bsnow\w*\b", "snow term in warm-only card"),
    (r"\bice\b", "'ice' in warm-only card"),
    (r"\bicy\b", "'icy' in warm-only card"),
    (r"\bfrost\w*\b", "frost term in warm-only card"),
    (r"\bglacier\w*\b", "glacier term in warm-only card"),
    (r"\bfrozen\b", "'frozen' in warm-only card"),
    (r"\bblizzard\w*\b", "blizzard term in warm-only card"),
    (r"\bpermafrost\b", "'permafrost' in warm-only card"),
    (r"\bhoarfrost\b", "'hoarfrost' in warm-only card"),
]

COLD_ONLY_FORBIDDEN = [
    (r"\bpalms?\b", "palm term in cold-only card"),
    (r"\bjungles?\b", "jungle term in cold-only card"),
    (r"\btropical\b", "'tropical' in cold-only card"),
    (r"\bmangroves?\b", "mangrove term in cold-only card"),
    (r"\bcoconuts?\b", "coconut term in cold-only card"),
    (r"\bbananas?\b", "banana term in cold-only card"),
    (r"\brainforests?\b", "rainforest term in cold-only card"),
]

INLAND_FORBIDDEN_SEA = [
    (r"\bseas?\b", "'sea' in inland card"),
    (r"\bsurf\b", "'surf' in inland card"),
    (r"\boceans?\b", "'ocean' in inland card"),
    (r"\bseashore\b", "'seashore' in inland card"),
    (r"\bsaltwater\b", "'saltwater' in inland card"),
    (r"\bcoastlines?\b", "'coastline' in inland card"),
    (r"\bcoastal\b", "'coastal' in inland card"),
]

WILD_ONLY_FORBIDDEN = [
    (r"\broads?\b", "'road' in wild-only card"),
    (r"\bfootpaths?\b", "'footpath' in wild-only card"),
    (r"\bpaths?\b", "'path' in wild-only card"),
    (r"\bpathways?\b", "'pathway' in wild-only card"),
    (r"\btracks?\b", "'track' in wild-only card"),
    (r"\btrails?\b", "'trail' in wild-only card"),
    (r"\bterraces?\b", "'terrace' in wild-only card"),
    (r"\bterraced\b", "'terraced' in wild-only card"),
    (r"\bfields?\b", "'field' in wild-only card"),
    (r"\bfences?\b", "'fence' in wild-only card"),
    (r"\bfarms?\b", "'farm' in wild-only card"),
    (r"\bfarmland\b", "'farmland' in wild-only card"),
    (r"\broofs?\b", "'roof' in wild-only card"),
    (r"\bwalls?\b", "'wall' in wild-only card"),
    (r"\bpastures?\b", "'pasture' in wild-only card"),
    (r"\bplowed\b", "'plowed' in wild-only card"),
    (r"\bploughed\b", "'ploughed' in wild-only card"),
    (r"\bbridges?\b", "'bridge' in wild-only card"),
]


def _word_count(text: str) -> int:
    return len(re.findall(r"\S+", (text or "").strip()))


def _norm_text(text: str) -> str:
    return re.sub(r"\s+", " ", (text or "").strip()).lower()


def validate_catalog(catalog: dict):
    """Validate full tile art catalog dict. Returns (errors, warnings, stats)."""
    errors = []
    warnings = []

    families = catalog.get("families")
    tiles = catalog.get("tiles")
    if not isinstance(families, dict) or not families:
        return ["Catalog missing non-empty 'families' dict."], warnings, {}
    if not isinstance(tiles, list) or not tiles:
        return ["Catalog missing non-empty 'tiles' list."], warnings, {}

    # 1. Validate family definitions
    for fid, fam in families.items():
        if not ID_PATTERN.match(str(fid)):
            errors.append(f"[family={fid}] invalid family id format")
        if not isinstance(fam, dict):
            errors.append(f"[family={fid}] family value must be an object")
            continue
        fbiome = fam.get("biome")
        if fbiome not in REQUIRED_BIOMES:
            errors.append(f"[family={fid}] unknown biome '{fbiome}'")
        label = fam.get("label", "")
        if not isinstance(label, str) or not label.strip():
            errors.append(f"[family={fid}] missing or empty 'label'")
        anchor = fam.get("family_anchor", "")
        if not isinstance(anchor, str) or not anchor.strip():
            errors.append(f"[family={fid}] missing or empty 'family_anchor'")
        else:
            awc = _word_count(anchor)
            if awc < 35 or awc > 160:
                warnings.append(f"[family={fid}] family_anchor word count {awc} outside recommended 35-160")
            for pat, msg in BANNED_PATTERNS:
                if re.search(pat, anchor, re.I):
                    errors.append(f"[family={fid}] family_anchor contains {msg}")
            for pat, msg in STALE_STYLE_PATTERNS:
                if re.search(pat, anchor, re.I):
                    errors.append(f"[family={fid}] family_anchor contains {msg}")
            if not re.search(r"\b(?:aerial|bird's-eye|overhead)\b", anchor, re.I):
                errors.append(f"[family={fid}] family_anchor missing steep aerial camera phrasing")
            if not re.search(r"\bgolden-hour\b", anchor, re.I):
                errors.append(f"[family={fid}] family_anchor missing golden-hour lighting phrasing")

    # 2. Validate cards
    seen_ids = set()
    biome_counts = {b: 0 for b in REQUIRED_BIOMES}
    family_members = {}
    pilot_ids = []

    for idx, card in enumerate(tiles):
        if not isinstance(card, dict):
            errors.append(f"[tile#{idx}] entry must be an object")
            continue
        cid = card.get("id", "")
        prefix = f"[id={cid or f'#{idx}'}]"

        if not isinstance(cid, str) or not cid or not ID_PATTERN.match(cid):
            errors.append(f"{prefix} missing or invalid card id")
            continue
        if cid in seen_ids:
            errors.append(f"{prefix} duplicate card id")
            continue
        seen_ids.add(cid)

        fid = card.get("family", "")
        if fid not in families:
            errors.append(f"{prefix} unknown family reference '{fid}'")
            continue
        fam = families[fid]
        family_members.setdefault(fid, []).append(card)

        biome = card.get("biome", "")
        if biome not in REQUIRED_BIOMES:
            errors.append(f"{prefix} invalid biome '{biome}'")
        else:
            biome_counts[biome] += 1
            if fam.get("biome") != biome:
                errors.append(f"{prefix} card biome '{biome}' != family biome '{fam.get('biome')}'")

        # Tag vocabularies
        climate = card.get("climate")
        if not isinstance(climate, list) or not climate or not set(climate).issubset(VALID_CLIMATES):
            errors.append(f"{prefix} invalid climate tags: {climate!r}")

        elevation = card.get("elevation")
        if not isinstance(elevation, list) or not elevation or not set(elevation).issubset(VALID_ELEVATIONS):
            errors.append(f"{prefix} invalid elevation tags: {elevation!r}")

        geography = card.get("geography")
        if not isinstance(geography, list) or not geography or not set(geography).issubset(VALID_GEOGRAPHIES):
            errors.append(f"{prefix} invalid geography tags: {geography!r}")

        dev_tier = card.get("dev_tier")
        if not isinstance(dev_tier, list) or not dev_tier or not set(dev_tier).issubset(VALID_DEV_TIERS):
            errors.append(f"{prefix} invalid dev_tier tags: {dev_tier!r}")

        features = card.get("features")
        if not isinstance(features, list) or not set(features).issubset(VALID_FEATURES):
            errors.append(f"{prefix} invalid features tags: {features!r}")

        good_hint = card.get("good_hint", "")
        if not isinstance(good_hint, str) or good_hint not in VALID_GOOD_HINTS:
            errors.append(f"{prefix} invalid good_hint: {good_hint!r}")

        if not isinstance(card.get("pilot"), bool):
            errors.append(f"{prefix} 'pilot' must be a boolean")
        elif card["pilot"]:
            pilot_ids.append(cid)

        # Ensure no card overrides family_anchor silently
        if "family_anchor" in card and card["family_anchor"] != fam.get("family_anchor"):
            errors.append(f"{prefix} card overrides family_anchor differently from family '{fid}'")

        vcomp = card.get("variant_composition", "")
        if not isinstance(vcomp, str) or not vcomp.strip():
            errors.append(f"{prefix} missing or empty 'variant_composition'")
            continue
        vwc = _word_count(vcomp)
        if vwc < 15 or vwc > 95:
            warnings.append(f"{prefix} variant_composition word count {vwc} outside recommended 15-95")

        # Combined prose check (family_anchor + variant_composition)
        anchor = fam.get("family_anchor", "")
        combined = f"{anchor}\n{vcomp}"

        # Banned terms & stale style checks in variant_composition (anchor checked once above)
        for pat, msg in BANNED_PATTERNS:
            if re.search(pat, vcomp, re.I):
                errors.append(f"{prefix} variant_composition contains {msg}")
        for pat, msg in STALE_STYLE_PATTERNS:
            if re.search(pat, vcomp, re.I):
                errors.append(f"{prefix} variant_composition contains {msg}")

        # Climate truth
        if isinstance(climate, list):
            cset = set(climate)
            if cset == {"warm"}:
                for pat, msg in WARM_ONLY_FORBIDDEN:
                    if re.search(pat, combined, re.I):
                        errors.append(f"{prefix} {msg} (matched {pat})")
            if cset == {"cold"}:
                for pat, msg in COLD_ONLY_FORBIDDEN:
                    if re.search(pat, combined, re.I):
                        errors.append(f"{prefix} {msg} (matched {pat})")

        # Geography truth
        if isinstance(geography, list):
            gset = set(geography)
            if "inland" in gset and "coastal" not in gset:
                for pat, msg in INLAND_FORBIDDEN_SEA:
                    if re.search(pat, combined, re.I):
                        errors.append(f"{prefix} {msg} (matched {pat})")

        # Wild-only truth
        if isinstance(dev_tier, list) and set(dev_tier) == {"wild"}:
            for pat, msg in WILD_ONLY_FORBIDDEN:
                if re.search(pat, combined, re.I):
                    errors.append(f"{prefix} {msg} (matched {pat})")

    # 3. Biome coverage check
    missing_biomes = [b for b in REQUIRED_BIOMES if biome_counts[b] == 0]
    if missing_biomes:
        errors.append(f"Missing required biomes with 0 cards: {missing_biomes}")

    # 4. Family cohesion & unused family checks
    unused_families = sorted(set(families.keys()) - set(family_members.keys()))
    if unused_families:
        errors.append(f"Unused families in catalog: {unused_families}")

    sibling_families = 0
    for fid, members in sorted(family_members.items()):
        if len(members) >= 2:
            sibling_families += 1
            # Verify identical anchor and distinct variant_composition across siblings
            anchors = {families[fid]["family_anchor"] for _ in members}
            if len(anchors) != 1:
                errors.append(f"[family={fid}] siblings do not share identical family_anchor")
            seen_variants = {}
            for m in members:
                nv = _norm_text(m.get("variant_composition", ""))
                if nv in seen_variants:
                    errors.append(
                        f"[family={fid}] sibling '{m['id']}' duplicates variant_composition of '{seen_variants[nv]}'"
                    )
                else:
                    seen_variants[nv] = m["id"]

    stats = {
        "total_cards": len(tiles),
        "total_families": len(families),
        "sibling_families": sibling_families,
        "biomes_covered": sum(1 for v in biome_counts.values() if v > 0),
        "biome_counts": biome_counts,
        "pilot_count": len(pilot_ids),
        "pilot_ids": pilot_ids,
    }
    return errors, warnings, stats


def main():
    ap = argparse.ArgumentParser(description="Pre-spend prompt linter for tile_art_catalog.json.")
    ap.add_argument(
        "--catalog",
        default=DEFAULT_CATALOG,
        help="Path to tile_art_catalog.json (default: tools/asset-pipeline/tiles/tile_art_catalog.json)",
    )
    args = ap.parse_args()

    with open(args.catalog, encoding="utf-8") as fh:
        catalog = json.load(fh)

    errors, warnings, stats = validate_catalog(catalog)

    for w in warnings:
        print("WARN:", w)
    for e in errors:
        print("ERROR:", e)

    print(
        f"\nTile prompt lint summary: "
        f"{stats.get('total_cards', 0)} cards | {stats.get('total_families', 0)} families "
        f"({stats.get('sibling_families', 0)} multi-card sibling families) | "
        f"{stats.get('biomes_covered', 0)}/19 biomes | {stats.get('pilot_count', 0)} pilot cards | "
        f"{len(errors)} errors | {len(warnings)} warnings"
    )
    if errors:
        sys.exit(1)


if __name__ == "__main__":
    main()
