#!/usr/bin/env python3
"""Glossary SSOT, C1-C10 collision linter, and key-immutability CI gate (tools/l10n/lint_glossary.py).

Enforces design/gdd/localization.md Rules 3, 4, 13, Formula F6, and AC-L10N-05:
  1. schema_version >= 1 on l10n_config.json, glossary.json, ui_terms.json, combat_effects.json,
     and any Tier-2 overlays under assets/data/l10n/<locale>/*.json.
  2. glossary.json 5-tier schema + UTF-8 NFC + ui_terms.json [[key|shown]] / [[key]] cross-links.
  3. Exact key immutability of all 474 assets/data/combat_effects.json keys and all 168
     assets/data/ui_hud.json:fight_screen.effect_icons mappings.
  4. All 10 canonical terminology collision rules (C1-C10) with explicit exemptions from
     glossary.json:exemptions (Luyện khí phòng, Khởi Nguyên notable, Sealed Meridian, tu vi, [MISSING:).
  5. --fixture <path> mode for negative-test verification of every rule C1-C10 and key immutability.

Standard-library Python 3 only; compatible with `python -I`.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
import unicodedata
from dataclasses import dataclass, asdict
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import sync_glossary  # noqa: E402

REPO_ROOT = SCRIPT_DIR.parents[1]
DEFAULT_DATA_DIR = REPO_ROOT / "assets" / "data"
DEFAULT_PO_DIR = REPO_ROOT / "assets" / "l10n" / "ui"

# Exact baseline key immutability fingerprints (914 combat_effects.json keys: 474 original + 221 Alpha + 219 Wave 2 #39 The Way; 168 effect_icons keys).
BASELINE_COMBAT_EFFECTS_COUNT = 5939
BASELINE_COMBAT_EFFECTS_SHA256 = "28334d1d456a0ce0f3c548ac9cf4bdcb8933edb93d3c4c873cc053fd6ddbc333"
BASELINE_EFFECT_ICONS_COUNT = 168
BASELINE_EFFECT_ICONS_SHA256 = "8cd5114877ab684a9f2a471fc9496a2024726eaf36bc29e650ffc219e6efc3af"

# --- C1-C10 Compiled Patterns -------------------------------------------------------------------

# C1: Qi Refining (Luyện Khí) vs Artifact Refining (Luyện Bảo / Khí Đạo)
RE_C1 = re.compile(
    r"(?:luyện\s+khí\s+(?:success|level|craft|skill|mastery|forging|refining)|"
    r"(?:artifact|refining|forge)\s+(?:skill|mastery|success|level)?\s*[:\-]?\s*luyện\s+khí)",
    re.IGNORECASE,
)

# C2: Core Formation is Kết Đan, never Kim Đan
RE_C2 = re.compile(r"(?<!\w)kim\s+đan(?!\w)", re.IGNORECASE)

# C3: Đạo Đồ vs retired Kinh Mạch Đồ / Meridian Map / Kinh Mạch points
RE_C3 = re.compile(
    r"(?:kinh\s+mạch\s+đồ|meridian\s+map|kinh\s+mạch\s+points)",
    re.IGNORECASE,
)

# C4: Dao Source is Đạo Nguyên, never Khởi Nguyên (except exempt Vô Cực Đạo notable) or Đan Điền
RE_C4_KHOI_NGUYEN = re.compile(r"(?<!\w)khởi\s+nguyên(?!\w)", re.IGNORECASE)
RE_C4_DAN_DIEN = re.compile(r"(?<!\w)Đan\s+Điền(?!\w)")

# C5: Secret Domain (bí cảnh), never "secret realm"
RE_C5 = re.compile(r"(?<!\w)secret\s+realms?(?!\w)", re.IGNORECASE)

# C6: Technique Layer (tầng công pháp) vs Qi Refining Layer (tầng)
RE_C6_BARE_TANG = re.compile(r"(?<!\w)tầng(?!\s+công\s+pháp)(?!\w)", re.IGNORECASE)
RE_C6_BARE_LAYER = re.compile(r"(?<!technique\s)(?<!\w)layer(?!\w)", re.IGNORECASE)
RE_C6_TECH_HINTS = re.compile(r"(?:công\s+pháp|technique|cultivation\s+tech|manual|bí\s+tịch)", re.IGNORECASE)
VALID_C6_CONTEXTS = {"tech_layer", "realm_layer"}

# C7: Fortuitous Encounter (cơ duyên) vs Lucky Encounter (kỳ ngộ)
RE_C7_FORTUITOUS = re.compile(r"fortuitous\s+encounters?", re.IGNORECASE)
RE_C7_LUCKY = re.compile(r"lucky\s+encounters?", re.IGNORECASE)
RE_C7_CO_DUYEN = re.compile(r"(?<!\w)cơ\s+duyên(?!\w)", re.IGNORECASE)
RE_C7_KY_NGO = re.compile(r"(?<!\w)kỳ\s+ngộ(?!\w)", re.IGNORECASE)

# C8: True Disciple (chân truyền) rank vs Legacy Manual (chân truyền bí tịch) provenance
RE_C8_CHAN_TRUYEN = re.compile(r"(?:chân\s+truyền|chan_truyen)", re.IGNORECASE)
VALID_C8_CONTEXTS = {"sect_rank", "item_provenance"}

# C9: Unaccented ASCII huyet, unaccented Hán-Việt requiring diacritics, and raw talent IDs
# Note: valid Vietnamese "tu vi" has zero diacritics and is explicitly permitted.
RE_C9_WORDS = re.compile(
    r"(?<![A-Za-z0-9_])("
    r"huyet|linh\s+luc|khi\s+huyet|ngo\s+tinh|can\s+cot|dan\s+doc|"
    r"tam\s+ma|linh\s+thach|canh\s+gioi|tho\s+nguyen|"
    r"ngo_tinh|can_cot|than_hon|khi_van|dao_tam|mi_luc"
    r")(?![A-Za-z0-9_])",
    re.IGNORECASE,
)

# C10: Parentheses "English (Hán-Việt)" over square brackets "English [Hán-Việt]"
# Exempts [MISSING:...], [[wiki|links]], and BBCode [b]...[/b].
RE_C10 = re.compile(r"(?<!\[)\b([A-Za-z][A-Za-z\s'-]{1,32})\s+\[([^\]\[\n]{1,32})\](?!\])")
BBCODE_TAGS = {"b", "i", "u", "s", "code", "center", "left", "right", "fill", "indent", "url", "img", "font", "color", "bgcolor", "fgcolor", "outline_size", "outline_color", "table", "cell", "ul", "ol", "p", "hint"}


@dataclass
class Violation:
    rule: str
    location: str
    message: str
    snippet: str = ""

    def format_line(self) -> str:
        tail = f" :: {self.snippet!r}" if self.snippet else ""
        return f"[{self.rule}] {self.location}: {self.message}{tail}"


def _nfc(text: str) -> str:
    return unicodedata.normalize("NFC", text)


def _strip_exempt_phrases(text: str, exemptions: list[str]) -> str:
    cleaned = text
    for phrase in exemptions:
        if phrase:
            cleaned = re.sub(re.escape(phrase), " ", cleaned, flags=re.IGNORECASE)
    return cleaned


def check_text_rules(
    text: str,
    location: str,
    exemptions: dict[str, list[str]],
    *,
    key: str = "",
    msgctxt: str = "",
    context_tag: str = "",
    dual_context: bool = False,
    check_c6_c8: bool = True,
) -> list[Violation]:
    """Runs C1-C10 collision checks against one display string + optional key/msgctxt."""
    violations: list[Violation] = []
    nfc_text = _nfc(text)

    # C1
    c1_text = _strip_exempt_phrases(nfc_text, exemptions.get("C1", []))
    m1 = RE_C1.search(c1_text)
    if m1:
        violations.append(Violation("C1", location, "Luyện Khí used for Artifact Refining (use Luyện Bảo / Khí Đạo)", m1.group(0)))

    # C2
    m2 = RE_C2.search(nfc_text)
    if m2:
        violations.append(Violation("C2", location, "Forbidden alias 'Kim Đan' (canonical Realm 2 is 'Kết Đan' / 'Core Formation')", m2.group(0)))

    # C3
    c3_text = _strip_exempt_phrases(nfc_text, exemptions.get("C3", []))
    m3 = RE_C3.search(c3_text)
    if m3:
        violations.append(Violation("C3", location, "Retired Đạo Đồ alias (use 'Đạo Đồ')", m3.group(0)))

    # C4
    is_notable_exempt = (
        context_tag == "dao_do_notable"
        or "dao_do_map" in location
        or "vô cực đạo" in nfc_text.lower()
        or "notable" in context_tag.lower()
    )
    if not is_notable_exempt:
        m4 = RE_C4_KHOI_NGUYEN.search(nfc_text)
        if m4:
            violations.append(Violation("C4", location, "Non-exempt 'Khởi Nguyên' (Dao Source is 'Đạo Nguyên')", m4.group(0)))
    m4_dd = RE_C4_DAN_DIEN.search(nfc_text)
    if m4_dd:
        violations.append(Violation("C4", location, "Retired Dao Source alias 'Đan Điền' (use 'Đạo Nguyên')", m4_dd.group(0)))

    # C5
    m5 = RE_C5.search(nfc_text)
    if m5:
        violations.append(Violation("C5", location, "Forbidden 'secret realm' (use 'Secret Domain' / 'Bí Cảnh')", m5.group(0)))

    # C6: Ambiguous bare "tầng" / "layer" in dual-context or technique-scoped strings without msgctxt
    if check_c6_c8:
        key_low = key.lower()
        has_tech_hint = bool(RE_C6_TECH_HINTS.search(nfc_text))
        is_dual = (
            dual_context
            or has_tech_hint
            or any(tok in key_low for tok in ("tech_layer", "technique", "cong_phap", "realm_layer", "layer"))
        )
        if is_dual and msgctxt not in VALID_C6_CONTEXTS:
            if RE_C6_BARE_TANG.search(nfc_text) and (dual_context or has_tech_hint or "tech" in key_low or "cong_phap" in key_low):
                violations.append(
                    Violation(
                        "C6",
                        location,
                        "Ambiguous bare 'tầng' without 'tầng công pháp' or msgctxt ('tech_layer'|'realm_layer')",
                        nfc_text[:80],
                    )
                )
            elif RE_C6_BARE_LAYER.search(nfc_text) and (dual_context or has_tech_hint or "tech" in key_low or "cong_phap" in key_low):
                violations.append(
                    Violation(
                        "C6",
                        location,
                        "Ambiguous bare 'layer' without 'technique layer' or msgctxt ('tech_layer'|'realm_layer')",
                        nfc_text[:80],
                    )
                )

    # C7: Fortuitous Encounter (cơ duyên) vs Lucky Encounter (kỳ ngộ) conflation
    key_low = key.lower()
    has_fort = bool(RE_C7_FORTUITOUS.search(nfc_text))
    has_lucky = bool(RE_C7_LUCKY.search(nfc_text))
    has_cd = bool(RE_C7_CO_DUYEN.search(nfc_text))
    has_kn = bool(RE_C7_KY_NGO.search(nfc_text))
    c7_conflated = (
        (has_fort and has_kn)
        or (has_lucky and has_cd)
        or ("co_duyen" in key_low and (has_lucky or has_kn))
        or ("ky_ngo" in key_low and (has_fort or has_cd))
    )
    if c7_conflated:
        violations.append(
            Violation(
                "C7",
                location,
                "Conflated 'cơ duyên' (Fortuitous Encounter) with 'kỳ ngộ' (Lucky Encounter)",
                nfc_text[:80],
            )
        )

    # C8: chan_truyen / chân truyền requires explicit msgctxt ('sect_rank' or 'item_provenance')
    if check_c6_c8:
        if (RE_C8_CHAN_TRUYEN.search(key) or RE_C8_CHAN_TRUYEN.search(nfc_text)) and msgctxt not in VALID_C8_CONTEXTS:
            violations.append(
                Violation(
                    "C8",
                    location,
                    "chân truyền / chan_truyen string missing required msgctxt ('sect_rank' or 'item_provenance')",
                    nfc_text[:80],
                )
            )

    # C9: Unaccented ASCII huyet / unaccented Hán-Việt / raw talent IDs (valid 'tu vi' allowed)
    m9 = RE_C9_WORDS.search(nfc_text)
    if m9:
        violations.append(
            Violation(
                "C9",
                location,
                f"Unaccented Hán-Việt or raw talent ID '{m9.group(1)}' forbidden in player-facing text",
                m9.group(0),
            )
        )

    # C10: Square-bracket bilingual annotation like "Fire [Hỏa]" (exempt [MISSING:...] & BBCode)
    for m10 in RE_C10.finditer(nfc_text):
        inner = m10.group(2).strip()
        if inner.startswith("MISSING:"):
            continue
        tag_head = inner.lstrip("/").split("=", 1)[0].split(" ", 1)[0].lower()
        if tag_head in BBCODE_TAGS:
            continue
        # Require non-numeric alphabetic content inside brackets (avoid flagging "[1]" or "[id]")
        if any(ch.isalpha() for ch in inner):
            violations.append(
                Violation(
                    "C10",
                    location,
                    "Square-bracket bilingual gloss forbidden; use parentheses 'English (Hán-Việt)'",
                    m10.group(0),
                )
            )

    return violations


def compute_keys_fingerprint(keys: list[str]) -> tuple[int, str]:
    sorted_keys = sorted(keys)
    digest = hashlib.sha256("\n".join(sorted_keys).encode("utf-8")).hexdigest()
    return len(sorted_keys), digest


def check_key_immutability(
    combat_effects_path: Path,
    ui_hud_path: Path,
) -> list[Violation]:
    violations: list[Violation] = []

    ce_data = sync_glossary.load_json_nfc(combat_effects_path)
    if not isinstance(ce_data, dict) or not sync_glossary.is_valid_schema_version(ce_data.get("schema_version")):
        violations.append(Violation("SCHEMA_VERSION", str(combat_effects_path), "combat_effects.json must have integer schema_version >= 1"))
    effects = ce_data.get("effects") if isinstance(ce_data, dict) else None
    if not isinstance(effects, dict):
        violations.append(Violation("KEY_IMMUTABILITY", str(combat_effects_path), "missing 'effects' dictionary"))
    else:
        ce_count, ce_sha = compute_keys_fingerprint(list(effects.keys()))
        if ce_count != BASELINE_COMBAT_EFFECTS_COUNT or ce_sha != BASELINE_COMBAT_EFFECTS_SHA256:
            violations.append(
                Violation(
                    "KEY_IMMUTABILITY",
                    str(combat_effects_path),
                    f"combat_effects.json keys mutated (got count={ce_count}, sha256={ce_sha[:12]}...; expected count={BASELINE_COMBAT_EFFECTS_COUNT}, sha256={BASELINE_COMBAT_EFFECTS_SHA256[:12]}...)",
                )
            )

    hud_data = sync_glossary.load_json_nfc(ui_hud_path)
    effect_icons = hud_data.get("fight_screen", {}).get("effect_icons") if isinstance(hud_data, dict) else None
    if not isinstance(effect_icons, dict):
        violations.append(Violation("KEY_IMMUTABILITY", str(ui_hud_path), "missing fight_screen.effect_icons dictionary"))
    else:
        icon_keys = [k for k in effect_icons.keys() if not str(k).startswith("_")]
        ei_count, ei_sha = compute_keys_fingerprint(icon_keys)
        if ei_count != BASELINE_EFFECT_ICONS_COUNT or ei_sha != BASELINE_EFFECT_ICONS_SHA256:
            violations.append(
                Violation(
                    "KEY_IMMUTABILITY",
                    str(ui_hud_path),
                    f"ui_hud.json:fight_screen.effect_icons keys mutated (got count={ei_count}, sha256={ei_sha[:12]}...; expected count={BASELINE_EFFECT_ICONS_COUNT}, sha256={BASELINE_EFFECT_ICONS_SHA256[:12]}...)",
                )
            )

    return violations


def parse_po_entries(po_path: Path) -> list[dict[str, Any]]:
    """Minimal stdlib Gettext .po parser extracting (msgctxt, msgid, msgstr, line)."""
    entries: list[dict[str, Any]] = []
    cur: dict[str, Any] = {"msgctxt": "", "msgid": "", "msgstr": "", "line": 1}
    active_field: str | None = None

    def flush() -> None:
        if cur["msgid"] != "" or cur["msgstr"] != "":
            entries.append(dict(cur))

    for lineno, raw_line in enumerate(po_path.read_text(encoding="utf-8").splitlines(), start=1):
        line = raw_line.strip()
        if not line:
            flush()
            cur = {"msgctxt": "", "msgid": "", "msgstr": "", "line": lineno + 1}
            active_field = None
            continue
        if line.startswith("#"):
            continue
        for field in ("msgctxt", "msgid", "msgid_plural", "msgstr"):
            if line.startswith(field):
                m = re.search(r'"((?:[^"\\]|\\.)*)"', line)
                val = json.loads(f'"{m.group(1)}"') if m else ""
                key_name = "msgstr" if field == "msgstr" else field
                if field == "msgid" and cur["msgid"] == "":
                    cur["line"] = lineno
                cur[key_name] = (cur.get(key_name, "") + (" " if cur.get(key_name) and field == "msgstr" else "") + val)
                active_field = key_name
                break
        else:
            if line.startswith('"') and active_field is not None:
                m = re.match(r'^"((?:[^"\\]|\\.)*)"$', line)
                if m:
                    cur[active_field] = cur.get(active_field, "") + json.loads(f'"{m.group(1)}"')
    flush()
    return [e for e in entries if e["msgid"] != ""]


def lint_po_file(po_path: Path, exemptions: dict[str, list[str]]) -> list[Violation]:
    violations: list[Violation] = []
    for entry in parse_po_entries(po_path):
        loc = f"{po_path}:{entry['line']} ({entry['msgid']})"
        violations.extend(
            check_text_rules(
                entry["msgstr"],
                loc,
                exemptions,
                key=entry["msgid"],
                msgctxt=entry["msgctxt"],
                check_c6_c8=True,
            )
        )
    return violations


def lint_fixture_file(fixture_path: Path, exemptions: dict[str, list[str]]) -> list[Violation]:
    """Lints a synthetic test fixture (.json or .po) against C1-C10."""
    if fixture_path.suffix.lower() == ".po":
        return lint_po_file(fixture_path, exemptions)

    data = sync_glossary.load_json_nfc(fixture_path)
    violations: list[Violation] = []

    if isinstance(data, dict) and "entries" in data and isinstance(data["entries"], list):
        for idx, entry in enumerate(data["entries"]):
            if isinstance(entry, str):
                violations.extend(check_text_rules(entry, f"{fixture_path}:entries[{idx}]", exemptions))
            elif isinstance(entry, dict):
                text = str(entry.get("text", ""))
                key = str(entry.get("key", ""))
                msgctxt = str(entry.get("msgctxt", ""))
                ctx_tag = str(entry.get("context", ""))
                dual = bool(entry.get("dual_context", False))
                violations.extend(
                    check_text_rules(
                        text,
                        f"{fixture_path}:entries[{idx}]",
                        exemptions,
                        key=key,
                        msgctxt=msgctxt,
                        context_tag=ctx_tag,
                        dual_context=dual,
                        check_c6_c8=True,
                    )
                )
        return violations

    if isinstance(data, dict) and "text" in data:
        violations.extend(
            check_text_rules(
                str(data.get("text", "")),
                str(fixture_path),
                exemptions,
                key=str(data.get("key", "")),
                msgctxt=str(data.get("msgctxt", "")),
                context_tag=str(data.get("context", "")),
                dual_context=bool(data.get("dual_context", False)),
                check_c6_c8=True,
            )
        )
        return violations

    def walk(obj: Any, path_str: str) -> None:
        if isinstance(obj, dict):
            for k, v in obj.items():
                if str(k).startswith("_") or k in ("forbidden_aliases", "exemptions"):
                    continue
                walk(v, f"{path_str}.{k}")
        elif isinstance(obj, list):
            for idx, v in enumerate(obj):
                walk(v, f"{path_str}[{idx}]")
        elif isinstance(obj, str):
            violations.extend(check_text_rules(obj, path_str, exemptions, key=path_str.rsplit(".", 1)[-1]))

    walk(data, str(fixture_path))
    return violations


def lint_repo(
    data_dir: Path,
    po_dir: Path,
    combat_effects_override: Path | None = None,
    ui_hud_override: Path | None = None,
) -> list[Violation]:
    violations: list[Violation] = []

    l10n_config_path = data_dir / "l10n_config.json"
    glossary_path = data_dir / "glossary.json"
    ui_terms_path = data_dir / "ui_terms.json"
    stat_labels_path = data_dir / "character_stat_labels.json"
    combat_effects_path = combat_effects_override or (data_dir / "combat_effects.json")
    ui_hud_path = ui_hud_override or (data_dir / "ui_hud.json")

    # 1. l10n_config.json schema_version + SSOT sanity
    if not l10n_config_path.exists():
        violations.append(Violation("SCHEMA", str(l10n_config_path), "missing assets/data/l10n_config.json"))
    else:
        cfg = sync_glossary.load_json_nfc(l10n_config_path)
        if not isinstance(cfg, dict) or not sync_glossary.is_valid_schema_version(cfg.get("schema_version")):
            violations.append(Violation("SCHEMA_VERSION", str(l10n_config_path), "l10n_config.json must have integer schema_version >= 1"))
        else:
            profiles = cfg.get("locale_profiles", {})
            for loc_code in ("vi", "en", "zh_CN", "zh_TW"):
                if not isinstance(profiles, dict) or loc_code not in profiles:
                    violations.append(Violation("SCHEMA", str(l10n_config_path), f"missing locale_profiles['{loc_code}']"))

    # 2. glossary.json SSOT + ui_terms.json cross-links
    if not glossary_path.exists():
        violations.append(Violation("SCHEMA", str(glossary_path), "missing assets/data/glossary.json"))
        return violations

    glossary = sync_glossary.load_json_nfc(glossary_path)
    by_id, schema_errs = sync_glossary.validate_glossary(glossary, str(glossary_path))
    for err in schema_errs:
        rule = err.split("]", 1)[0].lstrip("[") if err.startswith("[") else "SCHEMA"
        violations.append(Violation(rule, str(glossary_path), err))

    exemptions: dict[str, list[str]] = glossary.get("exemptions", {}) if isinstance(glossary, dict) else {}

    # Check glossary display fields against C1-C10 (excluding forbidden_aliases & context_notes documentation)
    for tid, term in by_id.items():
        for field in ("en", "en_prose_case", "vi", "en_rich_format", "wiki_summary_en", "wiki_summary_vi", "wiki_body_en", "wiki_body_vi"):
            val = term.get(field, "")
            if isinstance(val, str) and val:
                violations.extend(
                    check_text_rules(
                        val,
                        f"{glossary_path}:{tid}.{field}",
                        exemptions,
                        key=tid,
                        check_c6_c8=False,
                    )
                )

    # 3. ui_terms.json schema_version + links + C1-C10
    if ui_terms_path.exists():
        ui_terms = sync_glossary.load_json_nfc(ui_terms_path)
        for err in sync_glossary.validate_ui_terms_links(ui_terms, by_id, str(ui_terms_path)):
            rule = err.split("]", 1)[0].lstrip("[") if err.startswith("[") else "SCHEMA"
            violations.append(Violation(rule, str(ui_terms_path), err))
        for section in ("terms", "wiki"):
            sec_map = ui_terms.get(section, {})
            if isinstance(sec_map, dict):
                for k, rec in sec_map.items():
                    if not isinstance(rec, dict):
                        continue
                    for field in ("title", "summary", "body", "fact"):
                        val = rec.get(field)
                        if isinstance(val, str) and val:
                            violations.extend(
                                check_text_rules(
                                    val,
                                    f"{ui_terms_path}:{section}.{k}.{field}",
                                    exemptions,
                                    key=k,
                                    check_c6_c8=False,
                                )
                            )

    # 4. character_stat_labels.json display labels (C1, C2, C3, C4, C5, C7, C9, C10)
    if stat_labels_path.exists():
        stat_data = sync_glossary.load_json_nfc(stat_labels_path)
        if not isinstance(stat_data, dict) or not sync_glossary.is_valid_schema_version(stat_data.get("schema_version")):
            violations.append(Violation("SCHEMA_VERSION", str(stat_labels_path), "character_stat_labels.json must have integer schema_version >= 1"))
        labels = stat_data.get("labels", {}) if isinstance(stat_data, dict) else {}
        if isinstance(labels, dict):
            for stat_key, rec in labels.items():
                if isinstance(rec, dict) and isinstance(rec.get("name"), str):
                    violations.extend(
                        check_text_rules(
                            rec["name"],
                            f"{stat_labels_path}:labels.{stat_key}.name",
                            exemptions,
                            key=stat_key,
                            check_c6_c8=False,
                        )
                    )

    # 5. Baseline live-code collision guards (refinery.gd C1, map_screen.gd C2)
    refinery_path = REPO_ROOT / "src" / "gameplay" / "crafting" / "refinery.gd"
    if refinery_path.exists():
        for lineno, line in enumerate(refinery_path.read_text(encoding="utf-8").splitlines(), start=1):
            if line.lstrip().startswith("#"):
                continue
            m1 = RE_C1.search(line)
            if m1:
                violations.append(Violation("C1", f"{refinery_path}:{lineno}", "Luyện Khí used for Artifact Refining", m1.group(0)))

    map_screen_path = REPO_ROOT / "src" / "ui" / "greybox" / "map_screen.gd"
    if map_screen_path.exists():
        for lineno, line in enumerate(map_screen_path.read_text(encoding="utf-8").splitlines(), start=1):
            if line.lstrip().startswith("#"):
                continue
            m2 = RE_C2.search(line)
            if m2:
                violations.append(Violation("C2", f"{map_screen_path}:{lineno}", "Forbidden 'Kim Đan' in map_screen.gd", m2.group(0)))

    # 6. Key immutability for combat_effects.json (474) and ui_hud.json:fight_screen.effect_icons (168)
    violations.extend(check_key_immutability(combat_effects_path, ui_hud_path))

    # 7. Any .po catalogs under assets/l10n/ui/
    if po_dir.exists():
        for po_path in sorted(po_dir.glob("*.po")):
            violations.extend(lint_po_file(po_path, exemptions))

    # 8. Any Tier-2 overlays under assets/data/l10n/<locale>/*.json
    l10n_overlay_root = data_dir / "l10n"
    if l10n_overlay_root.exists():
        for overlay_path in sorted(l10n_overlay_root.rglob("*.json")):
            ov = sync_glossary.load_json_nfc(overlay_path)
            if not isinstance(ov, dict) or not sync_glossary.is_valid_schema_version(ov.get("schema_version")):
                violations.append(Violation("SCHEMA_VERSION", str(overlay_path), "overlay must have integer schema_version >= 1"))
            records = ov.get("records", {}) if isinstance(ov, dict) else {}
            if isinstance(records, dict):
                for rec_id, rec in records.items():
                    if isinstance(rec, dict):
                        for field, val in rec.items():
                            if isinstance(val, str):
                                violations.extend(
                                    check_text_rules(
                                        val,
                                        f"{overlay_path}:{rec_id}.{field}",
                                        exemptions,
                                        key=f"{rec_id}.{field}",
                                        check_c6_c8=False,
                                    )
                                )

    return violations


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Lint glossary SSOT, C1-C10 rules, and key immutability.")
    parser.add_argument("--data-dir", type=Path, default=DEFAULT_DATA_DIR, help="Path to assets/data directory")
    parser.add_argument("--po-dir", type=Path, default=DEFAULT_PO_DIR, help="Path to assets/l10n/ui directory")
    parser.add_argument("--fixture", type=Path, default=None, help="Lint a single synthetic .json or .po fixture against C1-C10")
    parser.add_argument("--combat-effects", type=Path, default=None, help="Override combat_effects.json path for immutability testing")
    parser.add_argument("--ui-hud", type=Path, default=None, help="Override ui_hud.json path for effect_icons immutability testing")
    parser.add_argument("--json", action="store_true", help="Emit JSON summary to stdout")
    args = parser.parse_args(argv)

    if args.fixture is not None:
        glossary_path = args.data_dir / "glossary.json"
        exemptions: dict[str, list[str]] = {}
        if glossary_path.exists():
            g = sync_glossary.load_json_nfc(glossary_path)
            if isinstance(g, dict) and isinstance(g.get("exemptions"), dict):
                exemptions = g["exemptions"]
        violations = lint_fixture_file(args.fixture, exemptions)
    else:
        violations = lint_repo(
            args.data_dir,
            args.po_dir,
            combat_effects_override=args.combat_effects,
            ui_hud_override=args.ui_hud,
        )

    if args.json:
        payload = {
            "ok": len(violations) == 0,
            "k_collision": len(violations),
            "violations": [asdict(v) for v in violations],
        }
        sys.stdout.write(json.dumps(payload, ensure_ascii=False, indent=2) + "\n")
    else:
        if violations:
            for v in violations:
                print(v.format_line(), file=sys.stderr)
            print(f"FAIL: K_collision = {len(violations)}", file=sys.stderr)
        else:
            print(f"OK: K_collision = 0 (glossary SSOT, C1-C10, ui_terms links, and {BASELINE_COMBAT_EFFECTS_COUNT}+{BASELINE_EFFECT_ICONS_COUNT} key immutability passed).")

    return 0 if not violations else 1


if __name__ == "__main__":
    raise SystemExit(main())
