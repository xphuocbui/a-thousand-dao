"""Stage 3: Automated Pre-Spend Prompt Linter for the Place Painting Pipeline.

Validates authored place prompt JSON files ({"places": [...]}) against:
  - Schema & dossier ID/region/kind parity (build/place-art-pipeline/dossiers.json)
  - Word count bounds (180-340 words in `subject`)
  - Banned terms (UI/text/diorama/modernisms)
  - Geographic truth (coast/port parity, climate/temperature vs flora/snow)
  - Scale & kind accuracy (village modest count, town scale, ruin zero active smoke)

Usage (repo root):
  python -I tools/asset-pipeline/places/check_place_prompts.py tools/asset-pipeline/places/pilot_20_prompts.json
"""
import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
DEFAULT_DOSSIERS = os.path.join(ROOT, "build", "place-art-pipeline", "dossiers.json")
DEFAULT_SHEETS = os.path.join(HERE, "regional_style_sheets.json")

REQUIRED_FIELDS = ("id", "name", "region", "kind", "size", "where", "subject")

BANNED_PATTERNS = [
    (r"\btext\b", "banned word 'text'"),
    (r"\blabels?\b", "banned word 'label(s)'"),
    (r"\bwatermarks?\b", "banned word 'watermark'"),
    (r"\bsignatures?\b", "banned word 'signature'"),
    (r"\bminiatures?\b", "banned word 'miniature'"),
    (r"\bdioramas?\b", "banned word 'diorama'"),
    (r"\bisometric\s+game\b", "banned phrase 'isometric game'"),
    (r"\bhud\b", "banned word 'HUD'"),
    (r"\bui\b", "banned word 'UI'"),
    (r"\bmodern\b", "banned word 'modern'"),
    (r"\bconcrete\b", "banned word 'concrete'"),
    (r"\belectric(?:ity|al)?\b", "banned word 'electricity'"),
    (r"\bflags?\s+with\s+symbols?\b", "banned phrase 'flag with symbol'"),
    (r"\bbanners?\s+with\s+writing\b", "banned phrase 'banner with writing'"),
]

# Notice: 'signature element' is a valid structural heading in l1/l2/l3 prompts!
# Avoid false positives on 'Signature element:' by only banning artist 'signature' outside 'signature element/feature/landmark'.
SIGNATURE_ALLOW = re.compile(r"\bsignature\s+(?:element|feature|landmark|sight|detail|form)\b", re.I)

INLAND_FORBIDDEN_SEA = [
    r"\bocean\b",
    r"\bseaport\b",
    r"\bsea\s+cliffs?\b",
    r"\bseashore\b",
    r"\bseawall\b",
    r"\bsea-wall\b",
    r"\bbreaking\s+surf\b",
    r"\bsea\s+surf\b",
    r"\bsea-drizzle\b",
    r"\bdeep-sea\b",
    r"\bsaltwater\s+bay\b",
    r"\bopen\s+sea\b",
]

COAST_REQUIRED_CUES = re.compile(
    r"\b(shore|shoreline|coast|coastal|harbour|harbor|beach|bay|sea|waterfront|quay|quays|surf|cove|inlet|strait|cape|headland|seawall|tide|waterline|jetty|jetties|pier|piers)\b",
    re.I,
)

COLD_FORBIDDEN_TROPICAL = [
    r"\btropical\b",
    r"\bpalm\s+trees?\b",
    r"\bpalms\b",
    r"\bcoconut\b",
    r"\bbanana\s+groves?\b",
    r"\bmangroves?\b",
    r"\blush\s+summer\s+jungle\b",
    r"\bjungle\b",
    r"\bmonsoon\s+rainforest\b",
]

WARM_FORBIDDEN_SNOW = [
    r"\bsnowdrifts?\b",
    r"\bsnow-covered\b",
    r"\bsnowy\b",
    r"\bsnowfields?\b",
    r"\bglaciers?\b",
    r"\bblizzard\b",
    r"\bfrozen\s+lake\b",
    r"\bice\s+floes?\b",
    r"\bshore\s+ice\b",
    r"\bpermafrost\b",
    r"\bhoarfrost\b",
]

VILLAGE_SCALE_OK = re.compile(
    r"\b((?:1[0-9]|[2-4][0-9]|50|ten|twelve|fifteen|sixteen|eighteen|twenty(?:-[a-z]+)?|twenty\s+five|thirty(?:-[a-z]+)?|forty(?:-[a-z]+)?|fifty|dozen|two\s+dozen|three\s+dozen|handful\s+of)\s+(?:[a-z-]+\s+){0,4}(?:houses?|cottages?|cabins?|homesteads?|huts?|dwellings?|roofs?|buildings?|stilt\s+houses?))\b",
    re.I,
)

VILLAGE_FORBIDDEN = [
    r"\btens\s+of\s+thousands\b",
    r"\bthousands\s+of\s+(?:roofs|houses|buildings)\b",
    r"\bgreat\s+fortress\s+wall\b",
    r"\bmassive\s+city\s+wall\b",
    r"\bmetropolis\b",
]

TOWN_SCALE_OK = re.compile(
    r"\b(hundreds|several\s+hundred|few\s+hundred|four\s+hundred|five\s+hundred|six\s+hundred|seven\s+hundred|eight\s+hundred|nine\s+hundred|thousand|1,\d{3}|[3-9]00)\b",
    re.I,
)

TOWN_FORBIDDEN = [
    r"\btens\s+of\s+thousands\b",
    r"\btiny\s+hamlet\b",
]

RUIN_SMOKE_FORBIDDEN = [
    r"\bchimney\s+smoke\b",
    r"\bsmoke\s+rises\b",
    r"\bsmoke\s+curls\b",
    r"\bsmoke\s+drifts\b",
    r"\bsmoking\s+chimneys?\b",
    r"\bhearth\s+smoke\b",
    r"\bcooking\s+smoke\b",
    r"\bkitchen\s+smoke\b",
    r"\bplumes?\s+of\s+smoke\b",
    r"\bthin\s+woodsmoke\b",
]


def word_count(text):
    return len(re.findall(r"\S+", text.strip()))


def validate_entry(entry, dossier, sheets):
    errors = []
    warnings = []
    pid = entry.get("id")
    prefix = f"[id={pid} {entry.get('name', '?')}]"

    # 1. Required fields
    for f in REQUIRED_FIELDS:
        val = entry.get(f)
        if val is None or (isinstance(val, str) and not val.strip()):
            errors.append(f"{prefix} missing or empty required field '{f}'")

    if errors:
        return errors, warnings

    # 2. Dossier parity
    if dossier is None:
        errors.append(f"{prefix} id={pid} not found in unpainted dossiers.json")
        return errors, warnings

    if int(entry["region"]) != int(dossier["region"]):
        errors.append(f"{prefix} region={entry['region']} != dossier region={dossier['region']}")
    if entry["kind"] != dossier["kind"]:
        errors.append(f"{prefix} kind={entry['kind']} != dossier kind={dossier['kind']}")
    if str(entry["region"]) not in sheets:
        errors.append(f"{prefix} region={entry['region']} missing from regional_style_sheets.json")

    subj = entry["subject"]
    size_txt = entry["size"]
    wc = word_count(subj)
    if wc < 180 or wc > 340:
        errors.append(f"{prefix} subject word count {wc} outside 180-340 range")

    # 3. Banned words (in subject + size)
    combined = f"{size_txt}\n{subj}"
    scrubbed_sig = SIGNATURE_ALLOW.sub("defining feature", combined)
    for pat, msg in BANNED_PATTERNS:
        target = scrubbed_sig if "signature" in pat else combined
        if re.search(pat, target, re.I):
            errors.append(f"{prefix} {msg}")

    # 4. Geographic truth: coast/port
    is_coast = bool(dossier.get("coast")) or bool(dossier.get("port"))
    has_sea_neighbor = any(
        d.get("sea_share", 0) >= 0.25 for d in (dossier.get("compass", {}).get("directions") or {}).values()
    )
    if not is_coast:
        for pat in INLAND_FORBIDDEN_SEA:
            # Allow distant sea glimpse only if sea is actually visible in 8-compass directions and not claiming a seaport/seawall/beach
            if has_sea_neighbor and pat in (r"\bocean\b", r"\bopen\s+sea\b"):
                continue
            if re.search(pat, subj, re.I):
                errors.append(f"{prefix} inland place (coast=False, port=False) matches sea pattern {pat}")
    else:
        if not COAST_REQUIRED_CUES.search(subj):
            errors.append(f"{prefix} coastal/port place (coast={dossier.get('coast')}, port={dossier.get('port')}) lacks shoreline/harbor/coast cues")

    # 5. Climate truth
    biome = (dossier.get("biome") or "").lower()
    temp_c = float(dossier.get("temp_c", 12.0))
    if temp_c < 2.0 or any(b in biome for b in ("glacier", "tundra", "snow")):
        for pat in COLD_FORBIDDEN_TROPICAL:
            if re.search(pat, subj, re.I):
                errors.append(f"{prefix} cold/alpine place (biome={biome}, T={temp_c}C) matches tropical pattern {pat}")
    if temp_c >= 16.0:
        for pat in WARM_FORBIDDEN_SNOW:
            if re.search(pat, subj, re.I):
                errors.append(f"{prefix} warm place (biome={biome}, T={temp_c}C) matches snow/ice pattern {pat}")

    # 6. Scale & kind checks
    kind = dossier["kind"]
    if kind == "village":
        if not VILLAGE_SCALE_OK.search(subj) and not VILLAGE_SCALE_OK.search(size_txt):
            errors.append(f"{prefix} village prompt must explicitly state modest house count (10-50 houses/cottages/cabins/homesteads)")
        for pat in VILLAGE_FORBIDDEN:
            if re.search(pat, combined, re.I):
                errors.append(f"{prefix} village matches oversized pattern {pat}")
    elif kind == "town":
        if not TOWN_SCALE_OK.search(subj) and not TOWN_SCALE_OK.search(size_txt):
            errors.append(f"{prefix} town prompt must mention town scale (hundreds to ~1,000+ roofs)")
        for pat in TOWN_FORBIDDEN:
            if re.search(pat, combined, re.I):
                errors.append(f"{prefix} town matches forbidden scale pattern {pat}")
    elif kind == "ruin":
        # Check for active chimney/hearth smoke; ignore explicit "no smoke"
        scrubbed_ruin = re.sub(r"\bno\s+(?:chimney\s+|hearth\s+|cooking\s+)?smoke\b", "", subj, flags=re.I)
        for pat in RUIN_SMOKE_FORBIDDEN:
            if re.search(pat, scrubbed_ruin, re.I):
                errors.append(f"{prefix} ruin must have NO active chimney/hearth smoke (matched {pat})")

    return errors, warnings


def main():
    ap = argparse.ArgumentParser(description="Validate authored place prompts against dossiers and guardrails.")
    ap.add_argument("prompts_json", help="Path to prompts JSON file ({'places': [...]})")
    ap.add_argument("--dossiers", default=DEFAULT_DOSSIERS, help="Path to dossiers.json")
    ap.add_argument("--sheets", default=DEFAULT_SHEETS, help="Path to regional_style_sheets.json")
    args = ap.parse_args()

    with open(args.prompts_json, encoding="utf-8") as fh:
        payload = json.load(fh)
    places = payload.get("places")
    if not isinstance(places, list) or not places:
        sys.exit(f"ERROR: {args.prompts_json} must contain a non-empty 'places' list")

    with open(args.dossiers, encoding="utf-8") as fh:
        d_raw = json.load(fh)
    dossiers = {int(p["id"]): p for p in d_raw["places"]}

    with open(args.sheets, encoding="utf-8") as fh:
        sheets = json.load(fh)["regions"]

    seen_ids = set()
    all_errors = []
    all_warnings = []
    passed = 0

    for entry in places:
        pid = entry.get("id")
        if pid in seen_ids:
            all_errors.append(f"[id={pid}] duplicate place id in prompt batch")
            continue
        seen_ids.add(pid)
        errs, warns = validate_entry(entry, dossiers.get(int(pid)) if pid is not None else None, sheets)
        all_errors.extend(errs)
        all_warnings.extend(warns)
        if not errs:
            passed += 1

    for w in all_warnings:
        print("WARN:", w)
    for e in all_errors:
        print("ERROR:", e)

    print(
        f"\nPrompt check summary: {passed}/{len(places)} PASS | {len(all_errors)} errors | {len(all_warnings)} warnings"
    )
    if all_errors:
        sys.exit(1)


if __name__ == "__main__":
    main()
