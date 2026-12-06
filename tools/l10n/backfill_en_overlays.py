#!/usr/bin/env python3
"""Cost-guarded Gemini Batch/Live English (en) overlay backfill tool.

Scans `assets/data/events_stories.json` vs `assets/data/l10n/en/events_stories.json`
and `assets/data/events_hooks.json` vs `assets/data/l10n/en/events_hooks.json` to find:
  1. Every omitted or incomplete `choices` array (matching the exact `en` overlay
     choice schema: `label`, `success.text`, and optional `failure.text`).
  2. Every untranslated Vietnamese stub field (`name`, `log_done`, `log_failed`,
     `log_timeout`, `title`, `text`, `log`) detected via VI base equality, generic
     `Story '...' concluded/failed/expired.` placeholders, missing fields present in
     base, or non-proper-noun Vietnamese prose.

Grounding & Quality Controls:
  - Injects `assets/data/glossary.json` 5-tier definitions, canonical English terms,
    and C1-C10 collision guards (`Kết Đan` -> `Core Formation` never `Golden Core`/
    `Kim Đan`; `Luyện Khí` -> `Qi Refining` for Realm 0 vs `Artifact Refining` for
    crafting; `Đạo Đồ`, `Đạo Nguyên`/`Dao Source`; `Secret Domain` never `secret realm`;
    `Physique`, `Soul Strength`; `Fortuitous Encounter` vs `Lucky Encounter`;
    parentheses `English (Hán-Việt)` never square brackets).
  - Injects canonical character sex/pronoun lore from `assets/data/world_history.json`
    (both bound story `scopes` `cast_key` targets and named cast mentioned in prose)
    plus existing already-translated English event title/text context when backfilling
    `choices` so tone, pronouns, and proper nouns stay 100% consistent.
  - Pure Python 3 stdlib (`python -I`); lazy-imports `google.genai` ONLY when calling
    the Gemini API (`run --confirm-spend`, `poll`, `collect --job`, `--retry-live`).
  - Resolves `GEMINI_API_KEY` from process environment or Windows `HKCU\\Environment`.
  - Uses `gemini-4-hydrogen` with `ThinkingLevel.LOW` and JSONL `file` transport
    Batch API (50% off Live: $0.75/1M input, $3.75/1M output, Dec 2026 rates),
    guarded by `--confirm-spend` and `--max-cost-usd` (default $6.00).

Subcommands:
  plan     Scan gaps, build JSONL requests & cost estimate (0 API calls).
  run      Plan, check spend guard, submit Batch job (optional `--wait`, `--retry-live`, `--apply`).
  poll     Poll a submitted Batch job until terminal state.
  collect  Download Batch results, validate all strings (P0/P1), optional `--retry-live`.
  apply    Patch validated translations into `assets/data/l10n/en/events_{stories,hooks}.json`.
"""

from __future__ import annotations

import argparse
import copy
import datetime as dt
import json
import os
import pathlib
import re
import sys
import time
import unicodedata
from collections import Counter
from dataclasses import dataclass, field
from typing import Any

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import lint_glossary  # noqa: E402

DEFAULT_REPO_ROOT = SCRIPT_DIR.parents[1]
DEFAULT_MODEL = "gemini-4-hydrogen"
DEFAULT_THINKING_LEVEL = "low"
DEFAULT_MAX_COST_USD = 6.00
DEFAULT_POLL_INTERVAL = 20
DEFAULT_MAX_LIVE_RETRIES = 10
DEFAULT_TARGET_STRINGS_PER_REQ = 90
USD_TO_EUR = 0.92

VALID_THINKING_LEVELS: tuple[str, ...] = ("minimal", "low", "medium", "high", "xhigh")
THINKING_OUTPUT_MULTIPLIERS: dict[str, float] = {
    "minimal": 1.0,
    "low": 1.35,
    "medium": 1.85,
    "high": 2.5,
    "xhigh": 3.5,
}

# Verified Dec 2026 Live API list rates in USD per 1,000,000 tokens (live_in, live_out).
# Gemini Batch API is 50% off Live rates ($0.75 / $3.75 for gemini-4-hydrogen).
MODEL_PRICING_USD_PER_1M: dict[str, tuple[float, float]] = {
    "gemini-4-hydrogen": (1.50, 7.50),
    "gemini-3.8-flash": (0.75, 3.75),
    "gemini-3.8-flash-lite": (0.25, 1.25),
    "gemini-4-neon": (4.00, 20.00),
}

DOMAINS: tuple[str, ...] = ("events_stories", "events_hooks")

# Validation & detection regexes
PRINTF_RE = re.compile(r"(?<!%)%(?:[+\-0]?\d*(?:\.\d+)?[sdifxXo])")
TOKEN_RE = re.compile(r"\{([A-Za-z0-9_]+)\}")
WIKI_LINK_RE = re.compile(r"\[\[([^\]|\n]+)(?:\|([^\]\n]*))?\]\]")
BBCODE_TAG_NAMES = (
    "b", "i", "u", "s", "code", "center", "right", "fill", "indent",
    "url", "img", "font", "font_size", "color", "bgcolor", "fgcolor",
    "outline_size", "outline_color", "table", "cell", "ul", "ol",
    "lb", "rb", "hint", "p", "pulse", "wave", "tornado", "shake",
    "fade", "rainbow", "dropcap",
)
BBCODE_RE = re.compile(
    r"\[/?(?:" + "|".join(BBCODE_TAG_NAMES) + r")(?:=[^\]]*)?\]",
    re.IGNORECASE,
)
VI_DIACRITIC_RE = re.compile(
    r"[ăâđêôơưĂÂĐÊÔƠƯ"
    r"àáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩị"
    r"òóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ"
    r"ÀÁẢÃẠẰẮẲẴẶẦẤẨẪẬÈÉẺẼẸỀẾỂỄỆÌÍỈĨỊ"
    r"ÒÓỎÕỌỒỐỔỖỘỜỚỞỠỢÙÚỦŨỤỪỨỬỮỰỲÝỶỸỴ]"
)
STORY_PLACEHOLDER_RE = re.compile(
    r"^Story '.*' (?:concluded|failed|expired)\.$"
)
GOLDEN_CORE_RE = re.compile(r"(?<!\w)golden\s+cores?(?!\w)", re.IGNORECASE)
DANTIAN_RE = re.compile(r"(?<!\w)(?:đan\s+điền|dan\s+dien|dantian)(?!\w)", re.IGNORECASE)

# Lowercase Vietnamese function/prose words that never appear in idiomatic English
# (case-sensitive lowercase match avoids false-positives on capitalized proper nouns like "Tư Không").
VI_PROSE_LOWER_RE = re.compile(
    r"(?<![A-Za-z\u00C0-\u024F\u1E00-\u1EFF])("
    r"ngươi|người|không|được|nhưng|những|của|trong|với|rằng|từng|giữa|dưới|trên|"
    r"vẫn|đang|hắn|nàng|chúng|này|một|tại|nhiều|cũng|nếu|bởi|hơn|đều|thấy|biết|"
    r"muốn|phải|vừa|chợt|bỗng|khiến|giúp|nhận|tìm|bước|tiếng|chỉ|còn|đã|sẽ|"
    r"nhờ|rồi|lại|về|vào|đến|để|như|mà|từ|bị|trước|sau|ngoài|khác"
    r")(?![A-Za-z\u00C0-\u024F\u1E00-\u1EFF])"
)

STAT_CANON_EN: dict[str, str] = {
    "ngo_tinh": "Comprehension",
    "can_cot": "Physique",
    "than_hon": "Soul Strength",
    "khi_van": "Fortune",
    "dao_tam": "Dao Heart",
    "mi_luc": "Presence",
}


@dataclass
class FieldTask:
    """Single missing or untranslated string slot within a record."""

    entry_id: str  # unique ID across domains, e.g. "events_stories::st_lang_dao_1::title"
    domain: str
    record_id: str
    record_kind: str  # "story" | "story_event" | "hook_template"
    field_label: str  # human-readable slot label for prompt
    vi_text: str
    json_path: list[str | int]  # path inside overlay["records"][record_id]
    check_stat: str = ""
    reason: str = ""


@dataclass
class RecordBundle:
    """Groups all FieldTasks belonging to one story/event/template with shared context."""

    domain: str
    record_id: str
    record_kind: str
    tasks: list[FieldTask] = field(default_factory=list)
    existing_en_context: dict[str, str] = field(default_factory=dict)
    base_vi_context: dict[str, str] = field(default_factory=dict)
    character_notes: list[str] = field(default_factory=list)


@dataclass
class CanonData:
    """Loaded repository SSOT for glossary, collision exemptions, and world_history cast."""

    glossary_terms: list[dict[str, Any]]
    collision_rules: dict[str, str]
    exemptions: dict[str, list[str]]
    people_by_key: dict[str, dict[str, Any]]
    people_by_name: dict[str, list[dict[str, Any]]]
    sorted_person_names: list[str]
    sects_by_key: dict[str, dict[str, Any]]


def utc_now_iso() -> str:
    """Returns an ISO-8601 UTC timestamp string."""
    return dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat()


def nfc(text: str) -> str:
    """Normalizes text to Unicode NFC."""
    return unicodedata.normalize("NFC", text)


def resolve_gemini_api_key() -> str:
    """Resolves `GEMINI_API_KEY` from process environment or Windows HKCU registry."""
    for env_name in ("GEMINI_API_KEY", "GOOGLE_API_KEY"):
        val = os.environ.get(env_name, "").strip()
        if val:
            return val
    if sys.platform == "win32":
        try:
            import winreg  # stdlib on Windows

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Environment") as reg_key:
                for reg_name in ("GEMINI_API_KEY", "GOOGLE_API_KEY"):
                    try:
                        val, _ = winreg.QueryValueEx(reg_key, reg_name)
                        if isinstance(val, str) and val.strip():
                            return val.strip()
                    except FileNotFoundError:
                        continue
        except OSError:
            pass
    return ""


def _import_genai() -> tuple[Any, Any]:
    """Lazily imports `google.genai` and `google.genai.types` only for API operations."""
    try:
        from google import genai  # type: ignore[import-not-found]
        from google.genai import types  # type: ignore[import-not-found]
    except ImportError as exc:
        raise RuntimeError(
            "google-genai is required for API calls. Install it or run `plan` for dry-run."
        ) from exc
    return genai, types


def make_genai_client() -> tuple[Any, Any]:
    """Constructs an authenticated `google.genai.Client` using the resolved API key."""
    api_key = resolve_gemini_api_key()
    if not api_key:
        raise RuntimeError(
            "GEMINI_API_KEY not found in environment or Windows HKCU\\Environment."
        )
    genai, types = _import_genai()
    return genai.Client(api_key=api_key), types


def check_model_allowed(model: str) -> None:
    """Enforces project model policy (forbids `gemini-4-carbon`)."""
    low = model.strip().lower()
    if "carbon" in low:
        raise ValueError(
            f"Model {model!r} is forbidden for EN overlay backfill; use {DEFAULT_MODEL!r}."
        )


def load_canon(repo_root: pathlib.Path) -> CanonData:
    """Loads glossary.json and world_history.json SSOT canon."""
    glossary_path = repo_root / "assets" / "data" / "glossary.json"
    glossary = json.loads(glossary_path.read_text(encoding="utf-8"))
    terms = glossary.get("terms", []) if isinstance(glossary, dict) else []
    collision_rules = glossary.get("collision_rules", {}) if isinstance(glossary, dict) else {}
    exemptions = glossary.get("exemptions", {}) if isinstance(glossary, dict) else {}

    wh_path = repo_root / "assets" / "data" / "world_history.json"
    wh = json.loads(wh_path.read_text(encoding="utf-8"))
    people_by_key: dict[str, dict[str, Any]] = {}
    people_by_name: dict[str, list[dict[str, Any]]] = {}
    for p in wh.get("people", []):
        if not isinstance(p, dict):
            continue
        key = str(p.get("key", "")).strip()
        name = str(p.get("name", "")).strip()
        if key:
            people_by_key[key] = p
        if name and len(name) >= 4:
            people_by_name.setdefault(name, []).append(p)

    sects_by_key: dict[str, dict[str, Any]] = {}
    for s in wh.get("sects", []):
        if isinstance(s, dict) and s.get("key"):
            sects_by_key[str(s["key"])] = s

    sorted_names = sorted(people_by_name.keys(), key=len, reverse=True)
    return CanonData(
        glossary_terms=terms,
        collision_rules=collision_rules,
        exemptions=exemptions,
        people_by_key=people_by_key,
        people_by_name=people_by_name,
        sorted_person_names=sorted_names,
        sects_by_key=sects_by_key,
    )


def format_person_canon(person: dict[str, Any], role_prefix: str = "") -> str:
    """Formats a character's canonical sex/pronoun and role snippet for prompt injection."""
    name = str(person.get("name", "")).strip()
    sex = str(person.get("sex", "")).strip().upper()
    pronouns = "female: she/her/hers" if sex == "F" else ("male: he/him/his" if sex == "M" else "unknown")
    role = str(person.get("role", "")).strip()
    if len(role) > 90:
        role = role[:87] + "..."
    head = f"{role_prefix}{name}" if role_prefix else name
    return f"{head} ({pronouns}" + (f"; {role}" if role else "") + ")"


def find_mentioned_people(texts: list[str], canon: CanonData, already_keys: set[str]) -> list[str]:
    """Finds world_history characters named directly in VI/EN text snippets."""
    joined = "\n".join(t for t in texts if t)
    if not joined:
        return []
    found: list[str] = []
    seen_names: set[str] = set()
    for pname in canon.sorted_person_names:
        if pname in seen_names:
            continue
        if pname in joined:
            matches = canon.people_by_name[pname]
            # Only inject unambiguous sex canon (or match single person)
            sexes = {str(p.get("sex", "")).upper() for p in matches if p.get("sex")}
            if len(sexes) == 1:
                p = matches[0]
                pkey = str(p.get("key", ""))
                if pkey not in already_keys:
                    already_keys.add(pkey)
                    found.append(format_person_canon(p))
                    seen_names.add(pname)
        if len(found) >= 6:
            break
    return found


def is_untranslated_vi_prose(en_val: str, vi_val: str, *, field_name: str = "") -> str:
    """Returns non-empty reason string if `en_val` is missing, placeholder, or untranslated VI."""
    if not vi_val or not vi_val.strip():
        return ""
    if not en_val or not en_val.strip():
        return "missing"
    if en_val.strip() == vi_val.strip():
        if VI_DIACRITIC_RE.search(vi_val) or len(vi_val.strip()) > 6:
            return "equals_vi"
    if field_name in ("log_done", "log_failed", "log_timeout") and STORY_PLACEHOLDER_RE.match(en_val.strip()):
        return "generic_placeholder"
    # Detect Vietnamese prose (2+ lowercase VI function words, or 1+ with VI diacritics in prose)
    vi_hits = VI_PROSE_LOWER_RE.findall(en_val)
    if len(vi_hits) >= 2:
        return f"vi_prose({','.join(vi_hits[:3])})"
    if len(vi_hits) == 1 and VI_DIACRITIC_RE.search(vi_hits[0]):
        # Single accented Vietnamese function word like "ngươi", "không", "được", "của"
        if vi_hits[0] in {
            "ngươi", "người", "không", "được", "nhưng", "những", "của",
            "rằng", "từng", "giữa", "dưới", "trên", "vẫn", "hắn", "nàng",
            "chúng", "này", "một", "tại", "nhiều", "cũng", "nếu", "bởi",
            "hơn", "đều", "thấy", "biết", "muốn", "phải", "vừa", "chợt",
            "bỗng", "khiến", "giúp", "nhận", "tìm", "bước", "tiếng", "chỉ",
            "còn", "đã", "sẽ", "nhờ", "rồi", "lại", "về", "đến", "để",
        }:
            return f"vi_word({vi_hits[0]})"
    return ""


def scan_backfill_bundles(
    repo_root: pathlib.Path,
    canon: CanonData,
    domains: tuple[str, ...] = DOMAINS,
) -> tuple[list[RecordBundle], dict[str, Any]]:
    """Scans base VI files vs EN overlays and returns RecordBundles needing backfill."""
    bundles: list[RecordBundle] = []
    stats: dict[str, Any] = {
        "events_stories": {
            "total_stories": 0,
            "stories_needing_backfill": 0,
            "total_events": 0,
            "events_needing_fields": 0,
            "events_needing_choices": 0,
            "strings_total": 0,
        },
        "events_hooks": {
            "total_templates": 0,
            "templates_needing_fields": 0,
            "templates_needing_choices": 0,
            "strings_total": 0,
        },
    }

    if "events_stories" in domains:
        base_s = json.loads((repo_root / "assets/data/events_stories.json").read_text(encoding="utf-8"))
        en_s = json.loads((repo_root / "assets/data/l10n/en/events_stories.json").read_text(encoding="utf-8"))
        en_recs = en_s.get("records", {})
        stories_list = base_s.get("stories", [])
        events_list = base_s.get("events", [])
        stats["events_stories"]["total_stories"] = len(stories_list)
        stats["events_stories"]["total_events"] = len(events_list)

        # Build event -> story map & story -> cast canon map
        event_to_story: dict[str, dict[str, Any]] = {}
        story_cast_notes: dict[str, tuple[list[str], set[str]]] = {}
        for story in stories_list:
            sid = str(story["id"])
            notes: list[str] = []
            seen_keys: set[str] = set()
            scopes = story.get("scopes") or {}
            if isinstance(scopes, dict):
                for sc_name, sc_def in scopes.items():
                    if isinstance(sc_def, dict) and sc_def.get("mode") == "cast_key":
                        ckey = str(sc_def.get("key", "")).strip()
                        person = canon.people_by_key.get(ckey)
                        if person:
                            seen_keys.add(ckey)
                            notes.append(format_person_canon(person, role_prefix=f"{{{sc_name}}} = "))
            story_cast_notes[sid] = (notes, seen_keys)
            for st in story.get("stages", []):
                if isinstance(st, dict) and st.get("event_id"):
                    event_to_story[str(st["event_id"])] = story

        # 1. Story metadata records
        for story in stories_list:
            sid = str(story["id"])
            en_rec = en_recs.get(sid) or {}
            bundle = RecordBundle(
                domain="events_stories",
                record_id=sid,
                record_kind="story",
            )
            notes, seen_keys = story_cast_notes.get(sid, ([], set()))
            bundle.character_notes.extend(notes)
            vi_texts_for_scan: list[str] = []

            for fld in ("name", "log_done", "log_failed", "log_timeout"):
                vi_v = str(story.get(fld, "") or "")
                en_v = str(en_rec.get(fld, "") or "")
                vi_texts_for_scan.append(vi_v)
                reason = is_untranslated_vi_prose(en_v, vi_v, field_name=fld)
                if reason:
                    bundle.tasks.append(
                        FieldTask(
                            entry_id=f"events_stories::{sid}::{fld}",
                            domain="events_stories",
                            record_id=sid,
                            record_kind="story",
                            field_label=f"story.{fld}",
                            vi_text=vi_v,
                            json_path=[fld],
                            reason=reason,
                        )
                    )
                elif en_v:
                    bundle.existing_en_context[fld] = en_v

            if bundle.tasks:
                bundle.character_notes.extend(
                    find_mentioned_people(vi_texts_for_scan, canon, set(seen_keys))
                )
                bundles.append(bundle)
                stats["events_stories"]["stories_needing_backfill"] += 1
                stats["events_stories"]["strings_total"] += len(bundle.tasks)

        # 2. Story event records
        for ev in events_list:
            eid = str(ev["id"])
            en_rec = en_recs.get(eid) or {}
            bundle = RecordBundle(
                domain="events_stories",
                record_id=eid,
                record_kind="story_event",
            )
            parent_story = event_to_story.get(eid)
            seen_keys: set[str] = set()
            if parent_story is not None:
                psid = str(parent_story["id"])
                pnotes, pkeys = story_cast_notes.get(psid, ([], set()))
                bundle.character_notes.extend(pnotes)
                seen_keys.update(pkeys)
                en_story_name = str((en_recs.get(psid) or {}).get("name", "") or "")
                if en_story_name and en_story_name != str(parent_story.get("name", "")):
                    bundle.existing_en_context["story_name"] = en_story_name

            vi_texts_for_scan: list[str] = []
            need_fields = False
            for fld in ("title", "text", "log"):
                vi_v = str(ev.get(fld, "") or "")
                en_v = str(en_rec.get(fld, "") or "")
                if vi_v:
                    vi_texts_for_scan.append(vi_v)
                    bundle.base_vi_context[fld] = vi_v
                reason = is_untranslated_vi_prose(en_v, vi_v, field_name=fld)
                if reason:
                    need_fields = True
                    bundle.tasks.append(
                        FieldTask(
                            entry_id=f"events_stories::{eid}::{fld}",
                            domain="events_stories",
                            record_id=eid,
                            record_kind="story_event",
                            field_label=f"event.{fld}",
                            vi_text=vi_v,
                            json_path=[fld],
                            reason=reason,
                        )
                    )
                elif en_v:
                    bundle.existing_en_context[fld] = en_v

            base_choices = ev.get("choices") or []
            en_choices = en_rec.get("choices")
            need_choices = False
            for ci, bc in enumerate(base_choices):
                ec = (
                    en_choices[ci]
                    if isinstance(en_choices, list) and ci < len(en_choices) and isinstance(en_choices[ci], dict)
                    else {}
                )
                chk = bc.get("check") if isinstance(bc.get("check"), dict) else {}
                chk_stat = str(chk.get("stat", "") or "") if chk.get("type") == "stat" else ""

                # label
                vi_lbl = str(bc.get("label", "") or "")
                en_lbl = str(ec.get("label", "") or "")
                vi_texts_for_scan.append(vi_lbl)
                lbl_reason = is_untranslated_vi_prose(en_lbl, vi_lbl, field_name="choice.label")
                if lbl_reason:
                    need_choices = True
                    lbl_tag = f"choice[{ci}].label"
                    if chk_stat and chk_stat in STAT_CANON_EN:
                        lbl_tag += f" (stat_check={STAT_CANON_EN[chk_stat]})"
                    bundle.tasks.append(
                        FieldTask(
                            entry_id=f"events_stories::{eid}::choices[{ci}].label",
                            domain="events_stories",
                            record_id=eid,
                            record_kind="story_event",
                            field_label=lbl_tag,
                            vi_text=vi_lbl,
                            json_path=["choices", ci, "label"],
                            check_stat=chk_stat,
                            reason=lbl_reason,
                        )
                    )

                # success.text and failure.text
                for outcome in ("success", "failure"):
                    b_out = bc.get(outcome)
                    vi_out = str(b_out.get("text", "") or "") if isinstance(b_out, dict) else ""
                    if not vi_out:
                        continue
                    vi_texts_for_scan.append(vi_out)
                    e_out = ec.get(outcome)
                    en_out = str(e_out.get("text", "") or "") if isinstance(e_out, dict) else ""
                    out_reason = is_untranslated_vi_prose(en_out, vi_out, field_name=f"choice.{outcome}.text")
                    if out_reason:
                        need_choices = True
                        bundle.tasks.append(
                            FieldTask(
                                entry_id=f"events_stories::{eid}::choices[{ci}].{outcome}.text",
                                domain="events_stories",
                                record_id=eid,
                                record_kind="story_event",
                                field_label=f"choice[{ci}].{outcome}.text",
                                vi_text=vi_out,
                                json_path=["choices", ci, outcome, "text"],
                                reason=out_reason,
                            )
                        )

            if bundle.tasks:
                bundle.character_notes.extend(
                    find_mentioned_people(vi_texts_for_scan, canon, seen_keys)
                )
                bundles.append(bundle)
                if need_fields:
                    stats["events_stories"]["events_needing_fields"] += 1
                if need_choices:
                    stats["events_stories"]["events_needing_choices"] += 1
                stats["events_stories"]["strings_total"] += len(bundle.tasks)

    if "events_hooks" in domains:
        base_h = json.loads((repo_root / "assets/data/events_hooks.json").read_text(encoding="utf-8"))
        en_h = json.loads((repo_root / "assets/data/l10n/en/events_hooks.json").read_text(encoding="utf-8"))
        en_recs = en_h.get("records", {})
        templates = base_h.get("templates", [])
        stats["events_hooks"]["total_templates"] = len(templates)

        for tmpl in templates:
            tid = str(tmpl["id"])
            en_rec = en_recs.get(tid) or {}
            bundle = RecordBundle(
                domain="events_hooks",
                record_id=tid,
                record_kind="hook_template",
            )
            seen_keys: set[str] = set()
            npc_cfg = tmpl.get("npc")
            if isinstance(npc_cfg, dict) and npc_cfg.get("mode") == "cast_key" and npc_cfg.get("key"):
                ckey = str(npc_cfg["key"]).strip()
                person = canon.people_by_key.get(ckey)
                if person:
                    seen_keys.add(ckey)
                    bundle.character_notes.append(format_person_canon(person, role_prefix="{other} = "))

            vi_texts_for_scan: list[str] = []
            need_fields = False
            for fld in ("title", "text", "log"):
                vi_v = str(tmpl.get(fld, "") or "")
                en_v = str(en_rec.get(fld, "") or "")
                if vi_v:
                    vi_texts_for_scan.append(vi_v)
                    bundle.base_vi_context[fld] = vi_v
                reason = is_untranslated_vi_prose(en_v, vi_v, field_name=fld)
                if reason:
                    need_fields = True
                    bundle.tasks.append(
                        FieldTask(
                            entry_id=f"events_hooks::{tid}::{fld}",
                            domain="events_hooks",
                            record_id=tid,
                            record_kind="hook_template",
                            field_label=f"event.{fld}",
                            vi_text=vi_v,
                            json_path=[fld],
                            reason=reason,
                        )
                    )
                elif en_v:
                    bundle.existing_en_context[fld] = en_v

            base_choices = tmpl.get("choices") or []
            en_choices = en_rec.get("choices")
            need_choices = False
            for ci, bc in enumerate(base_choices):
                ec = (
                    en_choices[ci]
                    if isinstance(en_choices, list) and ci < len(en_choices) and isinstance(en_choices[ci], dict)
                    else {}
                )
                chk = bc.get("check") if isinstance(bc.get("check"), dict) else {}
                chk_stat = str(chk.get("stat", "") or "") if chk.get("type") == "stat" else ""

                vi_lbl = str(bc.get("label", "") or "")
                en_lbl = str(ec.get("label", "") or "")
                vi_texts_for_scan.append(vi_lbl)
                lbl_reason = is_untranslated_vi_prose(en_lbl, vi_lbl, field_name="choice.label")
                if lbl_reason:
                    need_choices = True
                    lbl_tag = f"choice[{ci}].label"
                    if chk_stat and chk_stat in STAT_CANON_EN:
                        lbl_tag += f" (stat_check={STAT_CANON_EN[chk_stat]})"
                    bundle.tasks.append(
                        FieldTask(
                            entry_id=f"events_hooks::{tid}::choices[{ci}].label",
                            domain="events_hooks",
                            record_id=tid,
                            record_kind="hook_template",
                            field_label=lbl_tag,
                            vi_text=vi_lbl,
                            json_path=["choices", ci, "label"],
                            check_stat=chk_stat,
                            reason=lbl_reason,
                        )
                    )

                for outcome in ("success", "failure"):
                    b_out = bc.get(outcome)
                    vi_out = str(b_out.get("text", "") or "") if isinstance(b_out, dict) else ""
                    if not vi_out:
                        continue
                    vi_texts_for_scan.append(vi_out)
                    e_out = ec.get(outcome)
                    en_out = str(e_out.get("text", "") or "") if isinstance(e_out, dict) else ""
                    out_reason = is_untranslated_vi_prose(en_out, vi_out, field_name=f"choice.{outcome}.text")
                    if out_reason:
                        need_choices = True
                        bundle.tasks.append(
                            FieldTask(
                                entry_id=f"events_hooks::{tid}::choices[{ci}].{outcome}.text",
                                domain="events_hooks",
                                record_id=tid,
                                record_kind="hook_template",
                                field_label=f"choice[{ci}].{outcome}.text",
                                vi_text=vi_out,
                                json_path=["choices", ci, outcome, "text"],
                                reason=out_reason,
                            )
                        )

            if bundle.tasks:
                bundle.character_notes.extend(
                    find_mentioned_people(vi_texts_for_scan, canon, seen_keys)
                )
                bundles.append(bundle)
                if need_fields:
                    stats["events_hooks"]["templates_needing_fields"] += 1
                if need_choices:
                    stats["events_hooks"]["templates_needing_choices"] += 1
                stats["events_hooks"]["strings_total"] += len(bundle.tasks)

    return bundles, stats


def build_system_instruction(canon: CanonData) -> str:
    """Builds the English localization system prompt grounded in glossary.json C1-C10."""
    lines: list[str] = [
        "You are the lead literary English localizer for the xianxia cultivation RPG *Ten Thousand Daos* (*Vạn Đạo Trường Sinh*).",
        "Translate Vietnamese (vi) narrative event strings into vivid, idiomatic, concise literary xianxia English (en).",
        "",
        "STRICT RULES (MANDATORY — VIOLATIONS FAIL AUTOMATED CI):",
        "1. PLACEHOLDERS: Preserve EVERY `{placeholder}` token verbatim (`{place}`, `{root}`, `{other}`, `{other_realm}`, `{player}`, `{sect}`, `{story_name}`). NEVER drop, rename, translate, or invent placeholders.",
        "2. ZERO PRINTF: NEVER output `%s`, `%d`, `%f`, or any printf format specifier.",
        "3. PROPER NOUNS (Tier 1a): Keep Hán-Việt proper nouns of people, sects, places, and named Daos with exact Vietnamese diacritics (e.g., `Tùng Đào Cung`, `Lãng Đào Môn`, `Băng Tâm Các`, `Thải Chi Cốc`, `Vạn Hác Viện`, `Sở Ngọc Hồ`, `Mạnh Dạ Vũ`, `Lạc Hà`, `Đao Đạo`, `Ngọc Đạo`, `Thủ Đạo`, `Đạo Đồ`, `Vấn Đỉnh Bảng`, `Thiên Thư`, `Thiên Nguyên`). NEVER strip diacritics from Hán-Việt words.",
        "4. HONORIFICS (Tier 1b): You may translate honorifics naturally (`Senior`, `Junior`, `Fellow Cultivator`) or keep canonical accented Hán-Việt (`tiền bối`, `đạo hữu`) — NEVER strip diacritics.",
        "5. COLLISION RULES C1-C10 (CRITICAL):",
    ]
    for cid in sorted(canon.collision_rules.keys()):
        lines.append(f"   - {cid}: {canon.collision_rules[cid]}")
    lines.extend(
        [
            "   - EXTRA C2 GUARD: Realm 2 `Kết Đan` MUST be `Core Formation` — NEVER `Golden Core` and NEVER `Kim Đan`!",
            "   - EXTRA C4 GUARD: NEVER write `Đan Điền` or `dantian` or `Khởi Nguyên`; use `Dao Source` (`Đạo Nguyên`) or `energy core`/`meridians` as appropriate.",
            "   - EXTRA C5 GUARD: `Bí cảnh` MUST be `Secret Domain` — NEVER `secret realm`!",
            "   - EXTRA C9 GUARD: NEVER write unaccented Hán-Việt (`huyet`, `linh luc`, `khi huyet`, `ngo tinh`, `can cot`, `dan doc`, `tam ma`, `linh thach`, `canh gioi`, `tho nguyen`) or raw snake_case stat IDs.",
            "   - EXTRA C10 GUARD: ALWAYS use parentheses `English (Hán-Việt)` or choice stat tags like `Examine the seal (Soul Strength)` — NEVER square brackets `English [Hán-Việt]`.",
            "6. CANONICAL STAT TAGS IN CHOICE LABELS: When a Vietnamese choice label ends with a parenthetical stat check, use the exact canonical English stat name:",
            "   - `(Ngộ tính)` -> `(Comprehension)`",
            "   - `(Căn cốt)` / `(Cốt cách)` / `(Thể chất)` / `(Thể phách)` / `(Thân thể)` -> `(Physique)`",
            "   - `(Thần hồn)` / `(Thần thức)` -> `(Soul Strength)`",
            "   - `(Khí vận)` -> `(Fortune)`",
            "   - `(Đạo tâm)` -> `(Dao Heart)`",
            "   - `(Mị lực)` -> `(Presence)`",
            "   - `(Kết Đan+)` -> `(Core Formation+)`",
            "7. PRONOUN CANON: Follow the provided character sex canon strictly (`female: she/her/hers`, `male: he/him/his`). When `{other}` has no specified character sex (generic/procedural NPC), use gender-neutral English (`they/them/their` or `the cultivator`/`{other}`), never guess `he` or `she`.",
            "8. POINT OF VIEW & TONE: Second-person (`you`/`your`) for `ngươi` in event `text`, choice `label`, and choice `success.text`/`failure.text`. Third-person chronicle style for `log`, `log_done`, `log_failed`, `log_timeout`.",
            "9. EXISTING CONTEXT ALIGNMENT: When `existing_en` title/text is provided for an event, match its exact phrasing, proper-noun spelling, and tone in the translated choices.",
            "10. NO UNTRANSLATED VIETNAMESE PROSE: Translate ALL Vietnamese narrative prose into natural English; zero Vietnamese function words (`ngươi`, `của`, `trong`, `không`, `được`, etc.) may remain.",
            "11. SINGLE-LINE DISCIPLINE: Do not inject newlines into single-line source strings.",
            "12. OUTPUT FORMAT: Return ONLY a single valid JSON object mapping each string key (`\"0\"`, `\"1\"`, ...) to its translated English string. No markdown fences, no commentary, no missing keys.",
            "",
            "CANONICAL GLOSSARY (VI -> EN):",
        ]
    )
    for term in canon.glossary_terms:
        if not isinstance(term, dict):
            continue
        vi_t = str(term.get("vi", "")).strip()
        en_t = str(term.get("en", "")).strip()
        tier = str(term.get("tier", "")).strip()
        if vi_t and en_t:
            lines.append(f"- [T{tier}] {vi_t} -> {en_t}")
    return "\n".join(lines)


def build_batch_user_prompt(bundles: list[RecordBundle]) -> tuple[str, list[dict[str, Any]]]:
    """Builds the user prompt for one Batch request covering several RecordBundles."""
    records_payload: list[dict[str, Any]] = []
    flat_items: list[dict[str, Any]] = []
    local_idx = 0

    for b in bundles:
        rec_obj: dict[str, Any] = {
            "record_id": b.record_id,
            "kind": b.record_kind,
        }
        if b.character_notes:
            rec_obj["character_canon"] = b.character_notes
        if b.existing_en_context:
            rec_obj["existing_en_context"] = b.existing_en_context
        elif b.base_vi_context and not any(t.field_label == "event.text" for t in b.tasks):
            rec_obj["vi_context"] = b.base_vi_context

        slots: list[dict[str, str]] = []
        for task in b.tasks:
            lid = str(local_idx)
            local_idx += 1
            slots.append(
                {
                    "id": lid,
                    "field": task.field_label,
                    "vi": task.vi_text,
                }
            )
            flat_items.append(
                {
                    "local_id": lid,
                    "entry_id": task.entry_id,
                    "domain": task.domain,
                    "record_id": task.record_id,
                    "record_kind": task.record_kind,
                    "field_label": task.field_label,
                    "vi_text": task.vi_text,
                    "json_path": task.json_path,
                    "check_stat": task.check_stat,
                    "reason": task.reason,
                }
            )
        rec_obj["translate"] = slots
        records_payload.append(rec_obj)

    prompt = (
        "Translate every `vi` string under `translate` across all records below into natural literary xianxia English.\n"
        f"Return a JSON object containing EXACTLY {len(flat_items)} keys: \"0\" through \"{len(flat_items) - 1}\".\n\n"
        + json.dumps(records_payload, ensure_ascii=False, indent=2)
    )
    return prompt, flat_items


def estimate_tokens(text: str) -> int:
    """Conservative UTF-8 token estimate (~3.2 chars/token for Vietnamese/English JSON)."""
    if not text:
        return 0
    return max(1, int(len(text) / 3.2))


def estimate_costs(
    model: str,
    input_tokens: int,
    visible_output_tokens: int,
    *,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> dict[str, Any]:
    """Computes realistic Dec 2026 Batch (50% off) & Live USD/EUR cost estimates."""
    live_in, live_out = MODEL_PRICING_USD_PER_1M.get(
        model, MODEL_PRICING_USD_PER_1M[DEFAULT_MODEL]
    )
    mult = THINKING_OUTPUT_MULTIPLIERS.get(thinking_level, 1.35)
    billed_out = int(round(visible_output_tokens * mult))
    est_thinking = max(0, billed_out - visible_output_tokens)
    live_usd = (input_tokens * live_in + billed_out * live_out) / 1_000_000.0
    batch_usd = live_usd * 0.5
    return {
        "model": model,
        "thinking_level": thinking_level,
        "thinking_output_multiplier": mult,
        "live_rates_usd_per_1m": {"input": live_in, "output": live_out},
        "batch_rates_usd_per_1m": {"input": live_in * 0.5, "output": live_out * 0.5},
        "estimated_input_tokens": input_tokens,
        "estimated_visible_output_tokens": visible_output_tokens,
        "estimated_thinking_tokens": est_thinking,
        "estimated_output_tokens": billed_out,
        "batch_usd": round(batch_usd, 4),
        "batch_eur": round(batch_usd * USD_TO_EUR, 4),
        "live_usd": round(live_usd, 4),
        "live_eur": round(live_usd * USD_TO_EUR, 4),
    }


def build_plan(
    *,
    repo_root: pathlib.Path,
    out_dir: pathlib.Path,
    model: str = DEFAULT_MODEL,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
    target_strings_per_req: int = DEFAULT_TARGET_STRINGS_PER_REQ,
    domains: tuple[str, ...] = DOMAINS,
) -> dict[str, Any]:
    """Scans gaps, groups RecordBundles into Batch JSONL requests, and writes plan artifacts."""
    check_model_allowed(model)
    thinking_level = thinking_level.strip().lower()
    if thinking_level not in VALID_THINKING_LEVELS:
        raise ValueError(f"Invalid thinking_level {thinking_level!r}")

    canon = load_canon(repo_root)
    bundles, gap_stats = scan_backfill_bundles(repo_root, canon, domains)
    sys_instruction = build_system_instruction(canon)
    sys_tokens = estimate_tokens(sys_instruction)

    # Chunk bundles by domain keeping each record intact inside one request
    by_domain: dict[str, list[RecordBundle]] = {}
    for b in bundles:
        by_domain.setdefault(b.domain, []).append(b)

    jsonl_lines: list[str] = []
    manifest_requests: list[dict[str, Any]] = []
    total_in_tok = 0
    total_vis_out_tok = 0
    req_idx = 0

    for domain in domains:
        dom_bundles = by_domain.get(domain, [])
        chunk: list[RecordBundle] = []
        chunk_strings = 0

        def flush_chunk() -> None:
            nonlocal req_idx, total_in_tok, total_vis_out_tok, chunk, chunk_strings
            if not chunk:
                return
            req_key = f"en-backfill-{req_idx:04d}"
            req_idx += 1
            user_prompt, flat_items = build_batch_user_prompt(chunk)
            in_tok = sys_tokens + estimate_tokens(user_prompt)
            # English output is ~1.15x VI char length plus JSON overhead
            vis_out_tok = max(
                16,
                int(sum(len(it["vi_text"]) * 1.15 + 14 for it in flat_items) / 3.4),
            )
            total_in_tok += in_tok
            total_vis_out_tok += vis_out_tok

            batch_line = {
                "key": req_key,
                "request": {
                    "systemInstruction": {"parts": [{"text": sys_instruction}]},
                    "contents": [{"role": "user", "parts": [{"text": user_prompt}]}],
                    "generationConfig": {
                        "responseMimeType": "application/json",
                        "temperature": 0.15,
                        "thinkingConfig": {
                            "thinkingLevel": thinking_level.upper(),
                        },
                    },
                },
            }
            jsonl_lines.append(json.dumps(batch_line, ensure_ascii=False))
            manifest_requests.append(
                {
                    "key": req_key,
                    "domain": domain,
                    "record_count": len(chunk),
                    "string_count": len(flat_items),
                    "estimated_input_tokens": in_tok,
                    "estimated_visible_output_tokens": vis_out_tok,
                    "items": flat_items,
                    "bundle_contexts": {
                        b.record_id: {
                            "existing_en_context": b.existing_en_context,
                            "character_notes": b.character_notes,
                        }
                        for b in chunk
                    },
                }
            )
            chunk = []
            chunk_strings = 0

        for b in dom_bundles:
            n_str = len(b.tasks)
            if chunk and (chunk_strings + n_str > target_strings_per_req):
                flush_chunk()
            chunk.append(b)
            chunk_strings += n_str
        flush_chunk()

    costs = estimate_costs(
        model,
        total_in_tok,
        total_vis_out_tok,
        thinking_level=thinking_level,
    )

    out_dir.mkdir(parents=True, exist_ok=True)
    requests_path = out_dir / "requests.jsonl"
    requests_path.write_text(
        "\n".join(jsonl_lines) + ("\n" if jsonl_lines else ""),
        encoding="utf-8",
        newline="\n",
    )

    manifest = {
        "schema_version": 1,
        "created_at": utc_now_iso(),
        "repo_root": repo_root.resolve().as_posix(),
        "model": model,
        "thinking_level": thinking_level,
        "domains": list(domains),
        "system_instruction_tokens": sys_tokens,
        "gap_stats": gap_stats,
        "requests": manifest_requests,
    }
    manifest_path = out_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")

    total_strings = sum(r["string_count"] for r in manifest_requests)
    plan = {
        "schema_version": 1,
        "created_at": utc_now_iso(),
        "model": model,
        "thinking_level": thinking_level,
        "domains": list(domains),
        "total_records_to_backfill": len(bundles),
        "total_strings_to_translate": total_strings,
        "request_count": len(manifest_requests),
        "gap_stats": gap_stats,
        "cost_estimate": costs,
        "artifacts": {
            "plan_json": (out_dir / "plan.json").as_posix(),
            "manifest_json": manifest_path.as_posix(),
            "requests_jsonl": requests_path.as_posix(),
        },
    }
    (out_dir / "plan.json").write_text(json.dumps(plan, ensure_ascii=False, indent=2), encoding="utf-8")
    return plan


def print_plan_summary(plan: dict[str, Any], *, spent: bool = False) -> None:
    """Prints a concise human-readable plan and cost summary."""
    cost = plan["cost_estimate"]
    gs = plan["gap_stats"]
    tag = "SUBMITTING" if spent else "DRY-RUN (0 API calls)"
    print(f"=== backfill_en_overlays [{tag}] ===")
    print(
        f"Model        : {plan['model']} | Thinking: {cost['thinking_level']} "
        f"({cost['thinking_output_multiplier']:.2f}x output)"
    )
    es = gs.get("events_stories", {})
    eh = gs.get("events_hooks", {})
    print(
        f"Stories gaps : {es.get('stories_needing_backfill', 0)}/{es.get('total_stories', 0)} stories, "
        f"{es.get('events_needing_fields', 0)} events w/ stub fields, "
        f"{es.get('events_needing_choices', 0)}/{es.get('total_events', 0)} events w/ missing choices "
        f"({es.get('strings_total', 0)} strings)"
    )
    print(
        f"Hooks gaps   : {eh.get('templates_needing_fields', 0)} templates w/ stub fields, "
        f"{eh.get('templates_needing_choices', 0)}/{eh.get('total_templates', 0)} templates w/ missing choices "
        f"({eh.get('strings_total', 0)} strings)"
    )
    print(
        f"Batch plan   : {plan['total_strings_to_translate']} strings across "
        f"{plan['total_records_to_backfill']} records in {plan['request_count']} JSONL requests"
    )
    print(
        f"Tokens (est) : input={cost['estimated_input_tokens']:,} | "
        f"visible_out={cost['estimated_visible_output_tokens']:,} | "
        f"est_thinking={cost['estimated_thinking_tokens']:,} "
        f"(billed_out={cost['estimated_output_tokens']:,})"
    )
    print(
        f"Batch cost   : ~${cost['batch_usd']:.4f} USD / ~€{cost['batch_eur']:.4f} EUR "
        f"($0.75/$3.75 per 1M, 50% off Live)"
    )
    print(f"Live cost    : ~${cost['live_usd']:.4f} USD / ~€{cost['live_eur']:.4f} EUR")


# ---------------------------------------------------------------------------
# Gemini Batch API Execution, Polling & Live Retry
# ---------------------------------------------------------------------------


def _extract_response_text(resp_obj: Any) -> str:
    """Extracts non-thought text payload from a Gemini response dict or SDK object."""
    if resp_obj is None:
        return ""
    if isinstance(resp_obj, dict):
        cands = resp_obj.get("candidates") or []
        if cands and isinstance(cands[0], dict):
            parts = cands[0].get("content", {}).get("parts") or []
            return "".join(
                str(p.get("text", ""))
                for p in parts
                if isinstance(p, dict) and not p.get("thought")
            )
        return str(resp_obj.get("text", ""))
    txt = getattr(resp_obj, "text", None)
    if isinstance(txt, str) and txt:
        return txt
    cands = getattr(resp_obj, "candidates", None) or []
    if cands:
        content = getattr(cands[0], "content", None)
        parts = getattr(content, "parts", None) or []
        return "".join(
            str(getattr(p, "text", "") or "")
            for p in parts
            if not getattr(p, "thought", False)
        )
    return ""


def _extract_usage_dict(resp_obj: Any) -> dict[str, int]:
    """Extracts token usage metadata from a Gemini response dict or SDK object."""
    usage: dict[str, int] = {
        "prompt_tokens": 0,
        "candidates_tokens": 0,
        "thoughts_tokens": 0,
        "total_tokens": 0,
    }
    if resp_obj is None:
        return usage
    if isinstance(resp_obj, dict):
        um = resp_obj.get("usageMetadata") or {}
        if isinstance(um, dict):
            usage["prompt_tokens"] = int(um.get("promptTokenCount") or 0)
            usage["candidates_tokens"] = int(um.get("candidatesTokenCount") or 0)
            usage["thoughts_tokens"] = int(um.get("thoughtsTokenCount") or 0)
            usage["total_tokens"] = int(um.get("totalTokenCount") or 0)
        return usage
    um = getattr(resp_obj, "usage_metadata", None)
    if um is not None:
        usage["prompt_tokens"] = int(getattr(um, "prompt_token_count", 0) or 0)
        usage["candidates_tokens"] = int(getattr(um, "candidates_token_count", 0) or 0)
        usage["thoughts_tokens"] = int(getattr(um, "thoughts_token_count", 0) or 0)
        usage["total_tokens"] = int(getattr(um, "total_token_count", 0) or 0)
    return usage


def submit_batch_job(out_dir: pathlib.Path, model: str, thinking_level: str) -> dict[str, Any]:
    """Uploads `<out>/requests.jsonl` via Files API and creates a Gemini Batch job."""
    check_model_allowed(model)
    requests_path = out_dir / "requests.jsonl"
    raw_lines = [ln for ln in requests_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
    if not raw_lines:
        raise RuntimeError("No requests to submit (0 gaps found).")

    client, types = make_genai_client()
    display_name = f"ttd-l10n-en-backfill-{dt.datetime.now(dt.timezone.utc).strftime('%Y%m%d-%H%M%S')}"
    uploaded = client.files.upload(
        file=str(requests_path),
        config=types.UploadFileConfig(display_name=display_name, mime_type="jsonl"),
    )
    uploaded_name = getattr(uploaded, "name", None)
    job = client.batches.create(
        model=model,
        src=uploaded_name,
        config=types.CreateBatchJobConfig(display_name=display_name),
    )

    job_info = {
        "schema_version": 1,
        "created_at": utc_now_iso(),
        "model": model,
        "thinking_level": thinking_level,
        "transport": "file",
        "job_name": getattr(job, "name", ""),
        "display_name": getattr(job, "display_name", display_name),
        "state": str(getattr(job, "state", "")),
        "uploaded_file": uploaded_name,
        "request_count": len(raw_lines),
    }
    (out_dir / "job.json").write_text(json.dumps(job_info, ensure_ascii=False, indent=2), encoding="utf-8")
    return job_info


def poll_batch_job(
    job_name: str,
    *,
    poll_interval: int = DEFAULT_POLL_INTERVAL,
    max_wait_seconds: int = 3600,
) -> dict[str, Any]:
    """Polls Gemini Batch API every `poll_interval` seconds until a terminal state is reached."""
    client, _ = make_genai_client()
    t0 = time.monotonic()
    while True:
        job = client.batches.get(name=job_name)
        state = str(getattr(job, "state", ""))
        stats = getattr(job, "completion_stats", None)
        elapsed = int(time.monotonic() - t0)
        print(
            f"[poll +{elapsed:4d}s] {job_name} state={state} stats={stats}",
            flush=True,
        )
        if any(term in state for term in ("SUCCEEDED", "FAILED", "CANCELLED", "EXPIRED")):
            dest = getattr(job, "dest", None)
            return {
                "job_name": getattr(job, "name", job_name),
                "state": state,
                "error": str(getattr(job, "error", "")) if getattr(job, "error", None) else None,
                "dest_file_name": getattr(dest, "file_name", None) if dest else None,
                "completion_stats": str(stats) if stats else None,
                "elapsed_seconds": elapsed,
            }
        if elapsed >= max_wait_seconds:
            raise TimeoutError(f"Batch job {job_name!r} did not complete within {max_wait_seconds}s.")
        time.sleep(poll_interval)


def download_batch_responses(job_name: str, out_dir: pathlib.Path) -> pathlib.Path:
    """Downloads completed Batch JSONL results to `<out>/batch_responses.jsonl`."""
    client, _ = make_genai_client()
    job = client.batches.get(name=job_name)
    state = str(getattr(job, "state", ""))
    if "SUCCEEDED" not in state:
        raise RuntimeError(f"Batch job {job_name!r} has not succeeded (state={state!r}).")
    dest = getattr(job, "dest", None)
    dest_file = getattr(dest, "file_name", None) if dest else None
    if not dest_file:
        raise RuntimeError(f"Batch job {job_name!r} has no dest.file_name.")
    raw_bytes = client.files.download(file=dest_file)
    if not isinstance(raw_bytes, (bytes, bytearray)):
        raise RuntimeError(f"Unexpected download payload type for {dest_file!r}")
    out_path = out_dir / "batch_responses.jsonl"
    out_path.write_bytes(bytes(raw_bytes))
    return out_path


def parse_model_json_payload(raw_text: str) -> dict[str, str]:
    """Extracts `{local_id: translated_text}` from a Gemini JSON response string."""
    txt = raw_text.strip()
    if txt.startswith("```"):
        txt = re.sub(r"^```(?:json)?\s*", "", txt)
        txt = re.sub(r"\s*```$", "", txt)
    data = json.loads(txt)
    if isinstance(data, dict) and isinstance(data.get("translations"), dict):
        data = data["translations"]
    if not isinstance(data, dict):
        raise ValueError("Response JSON is not an object")
    return {str(k): nfc(str(v)) for k, v in data.items() if v is not None}


def load_batch_responses(
    responses_path: pathlib.Path,
) -> tuple[dict[str, dict[str, str]], list[str], dict[str, int]]:
    """Parses `<out>/batch_responses.jsonl` and aggregates actual token usage."""
    parsed: dict[str, dict[str, str]] = {}
    errors: list[str] = []
    usage_totals: dict[str, int] = {
        "prompt_tokens": 0,
        "candidates_tokens": 0,
        "thoughts_tokens": 0,
        "total_tokens": 0,
    }
    for lineno, raw in enumerate(responses_path.read_text(encoding="utf-8").splitlines(), 1):
        if not raw.strip():
            continue
        try:
            obj = json.loads(raw)
        except Exception as exc:
            errors.append(f"{responses_path.name}:{lineno}: malformed JSONL: {exc}")
            continue
        req_key = str(obj.get("key") or f"req-{lineno - 1:04d}")
        if obj.get("error"):
            errors.append(f"{req_key}: API error: {obj['error']}")
            continue
        resp_obj = obj.get("response")
        u = _extract_usage_dict(resp_obj)
        for k, v in u.items():
            usage_totals[k] += v
        text_payload = obj["text"] if isinstance(obj.get("text"), str) else _extract_response_text(resp_obj)
        try:
            parsed[req_key] = parse_model_json_payload(text_payload)
        except Exception as exc:
            errors.append(f"{req_key}: failed to parse JSON payload: {exc}")
    return parsed, errors, usage_totals


# ---------------------------------------------------------------------------
# Deterministic Validation (P0/P1) & Live Retry for Tiny Validation Failures
# ---------------------------------------------------------------------------


def validate_en_translation(
    *,
    item: dict[str, Any],
    translated: str | None,
    canon: CanonData,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Validates one translated English string against P0/P1 rules."""
    p0: list[dict[str, Any]] = []
    p1: list[dict[str, Any]] = []
    eid = str(item["entry_id"])
    vi_text = str(item["vi_text"])
    field_label = str(item["field_label"])

    def add_p0(rule: str, msg: str) -> None:
        p0.append({"entry_id": eid, "severity": "P0", "rule": rule, "message": msg})

    def add_p1(rule: str, msg: str) -> None:
        p1.append({"entry_id": eid, "severity": "P1", "rule": rule, "message": msg})

    if translated is None or (vi_text.strip() and not translated.strip()):
        add_p0("MISSING_TRANSLATION", "Missing or empty English translation.")
        return p0, p1

    val = nfc(translated)

    # 1. Zero printf specifiers
    pm = PRINTF_RE.search(val)
    if pm:
        add_p0("PRINTF_SPECIFIER", f"Forbidden printf specifier {pm.group(0)!r}.")

    # 2. Exact {placeholder} parity against base VI
    src_toks = Counter(TOKEN_RE.findall(vi_text))
    dst_toks = Counter(TOKEN_RE.findall(val))
    if set(src_toks.keys()) != set(dst_toks.keys()):
        missing = sorted(set(src_toks.keys()) - set(dst_toks.keys()))
        extra = sorted(set(dst_toks.keys()) - set(src_toks.keys()))
        if missing:
            add_p0("PLACEHOLDER_MISSING", f"Dropped required placeholder(s): {missing}")
        if extra:
            add_p0("PLACEHOLDER_EXTRA", f"Unexpected placeholder(s): {extra}")

    # 3. BBCode & Wiki links parity
    if Counter(m.lower() for m in BBCODE_RE.findall(vi_text)) != Counter(m.lower() for m in BBCODE_RE.findall(val)):
        add_p0("BBCODE_MISMATCH", "BBCode tag mismatch against VI base.")
    if Counter(m.group(1).strip() for m in WIKI_LINK_RE.finditer(vi_text)) != Counter(
        m.group(1).strip() for m in WIKI_LINK_RE.finditer(val)
    ):
        add_p0("WIKI_LINK_MISMATCH", "Wiki link key mismatch against VI base.")

    # 4. Newline discipline
    if vi_text.count("\n") == 0 and val.count("\n") > 0:
        add_p0("NEWLINE_INJECTED", "Injected newline into single-line source string.")

    # 5. C1-C10 glossary collision rules (reusing lint_glossary.py directly!)
    gl_viols = lint_glossary.check_text_rules(
        val,
        eid,
        canon.exemptions,
        key=eid,
        check_c6_c8=False,
    )
    for gv in gl_viols:
        add_p0(f"GLOSSARY_{gv.rule}", f"{gv.message} ({gv.snippet!r})")

    # 6. Extra strict C2 (Golden Core) & C4 (dantian) guards
    if GOLDEN_CORE_RE.search(val):
        add_p0("GLOSSARY_C2_GOLDEN_CORE", "Forbidden 'Golden Core' — Realm 2 must be 'Core Formation'.")
    if DANTIAN_RE.search(val):
        add_p0("GLOSSARY_C4_DANTIAN", "Forbidden 'Đan Điền'/'dantian' — use 'Dao Source' or 'meridians'.")

    # 7. Untranslated Vietnamese prose / placeholder check
    vi_reason = is_untranslated_vi_prose(val, vi_text, field_name=field_label.split(".")[-1])
    if vi_reason:
        add_p0("UNTRANSLATED_VI", f"Output still appears untranslated or placeholder ({vi_reason}): {val[:100]!r}")

    # 8. Advisory stat-check parenthetical alignment
    chk_stat = str(item.get("check_stat", "") or "")
    if chk_stat and chk_stat in STAT_CANON_EN and field_label.startswith("choice[") and ".label" in field_label:
        expected_stat = STAT_CANON_EN[chk_stat]
        if f"({expected_stat})" not in val and "(" in vi_text and ")" in vi_text:
            add_p1("STAT_LABEL_DRIFT", f"Choice label missing canonical stat tag ({expected_stat}): {val!r}")

    return p0, p1


def retry_failed_items_live(
    *,
    failed_items: list[tuple[dict[str, Any], list[dict[str, Any]], dict[str, Any]]],
    canon: CanonData,
    model: str,
    thinking_level: str,
) -> tuple[dict[str, str], dict[str, int]]:
    """Retries a small set of P0-failing strings via Live `gemini-4-hydrogen` with explicit error feedback."""
    check_model_allowed(model)
    if not failed_items:
        return {}, {"prompt_tokens": 0, "candidates_tokens": 0, "thoughts_tokens": 0, "total_tokens": 0}

    client, types = make_genai_client()
    sys_instruction = build_system_instruction(canon)
    thinking_cfg = types.ThinkingConfig(
        thinking_level=types.ThinkingLevel[thinking_level.strip().upper()]
    )

    payload: list[dict[str, Any]] = []
    for idx, (item, errs, ctx) in enumerate(failed_items):
        payload.append(
            {
                "id": str(idx),
                "record_id": item["record_id"],
                "field": item["field_label"],
                "vi": item["vi_text"],
                "character_canon": ctx.get("character_notes", []),
                "existing_en_context": ctx.get("existing_en_context", {}),
                "previous_validation_errors": [f"{e['rule']}: {e['message']}" for e in errs],
            }
        )

    user_prompt = (
        "The following English translations failed automated validation. "
        "Fix EVERY validation error completely while preserving exact `{placeholders}`, C1-C10 glossary canon, and literary xianxia English.\n"
        f"Return a JSON object with EXACTLY {len(payload)} keys: \"0\" through \"{len(payload) - 1}\".\n\n"
        + json.dumps(payload, ensure_ascii=False, indent=2)
    )

    resp = client.models.generate_content(
        model=model,
        contents=user_prompt,
        config=types.GenerateContentConfig(
            system_instruction=sys_instruction,
            response_mime_type="application/json",
            temperature=0.1,
            thinking_config=thinking_cfg,
        ),
    )
    usage = _extract_usage_dict(resp)
    raw_text = _extract_response_text(resp)
    parsed = parse_model_json_payload(raw_text)

    fixed: dict[str, str] = {}
    for idx, (item, _, _) in enumerate(failed_items):
        val = parsed.get(str(idx))
        if val is not None:
            fixed[str(item["entry_id"])] = val
    return fixed, usage


def collect_and_validate(
    *,
    repo_root: pathlib.Path,
    out_dir: pathlib.Path,
    job_name: str | None = None,
    retry_live: bool = False,
    max_live_retries: int = DEFAULT_MAX_LIVE_RETRIES,
) -> dict[str, Any]:
    """Downloads (if needed), parses, validates, optionally live-retries, and writes validation_report.json."""
    manifest = json.loads((out_dir / "manifest.json").read_text(encoding="utf-8"))
    model = str(manifest.get("model", DEFAULT_MODEL))
    thinking_level = str(manifest.get("thinking_level", DEFAULT_THINKING_LEVEL))
    canon = load_canon(repo_root)

    resp_path = out_dir / "batch_responses.jsonl"
    if not resp_path.exists():
        resolved_job = job_name
        if not resolved_job and (out_dir / "job.json").exists():
            resolved_job = str(json.loads((out_dir / "job.json").read_text(encoding="utf-8")).get("job_name", ""))
        if not resolved_job:
            raise FileNotFoundError("Missing batch_responses.jsonl and no --job / job.json available.")
        resp_path = download_batch_responses(resolved_job, out_dir)

    resp_map, transport_errors, batch_usage = load_batch_responses(resp_path)

    translations: dict[str, str] = {}
    p0_errors: list[dict[str, Any]] = []
    p1_warnings: list[dict[str, Any]] = []
    failed_items: list[tuple[dict[str, Any], list[dict[str, Any]], dict[str, Any]]] = []

    for terr in transport_errors:
        p0_errors.append({"entry_id": "<transport>", "severity": "P0", "rule": "TRANSPORT_ERROR", "message": terr})

    all_items_with_ctx: list[tuple[dict[str, Any], dict[str, Any]]] = []
    for req in manifest.get("requests", []):
        req_key = str(req["key"])
        req_resp = resp_map.get(req_key, {})
        b_ctxs = req.get("bundle_contexts") or {}
        for item in req.get("items", []):
            eid = str(item["entry_id"])
            lid = str(item["local_id"])
            val = req_resp.get(lid)
            ctx = b_ctxs.get(str(item["record_id"]), {})
            all_items_with_ctx.append((item, ctx))
            if val is not None:
                translations[eid] = val
            ip0, ip1 = validate_en_translation(item=item, translated=val, canon=canon)
            p1_warnings.extend(ip1)
            if ip0:
                p0_errors.extend(ip0)
                failed_items.append((item, ip0, ctx))

    live_usage: dict[str, int] = {"prompt_tokens": 0, "candidates_tokens": 0, "thoughts_tokens": 0, "total_tokens": 0}
    retried_count = 0

    if retry_live and failed_items:
        if len(failed_items) > max_live_retries:
            print(
                f"WARNING: {len(failed_items)} failed items exceeds --max-live-retries={max_live_retries}; skipping automatic live retry.",
                file=sys.stderr,
            )
        else:
            print(f"Retrying {len(failed_items)} validation failure(s) via Live {model}...", flush=True)
            fixed_map, live_usage = retry_failed_items_live(
                failed_items=failed_items,
                canon=canon,
                model=model,
                thinking_level=thinking_level,
            )
            retried_count = len(fixed_map)
            translations.update(fixed_map)

            # Re-validate everything cleanly after live retry
            p0_errors = [e for e in p0_errors if e["rule"] == "TRANSPORT_ERROR"]
            p1_warnings = []
            for item, _ in all_items_with_ctx:
                eid = str(item["entry_id"])
                ip0, ip1 = validate_en_translation(item=item, translated=translations.get(eid), canon=canon)
                p0_errors.extend(ip0)
                p1_warnings.extend(ip1)

    # Calculate actual cost from usageMetadata
    live_in, live_out = MODEL_PRICING_USD_PER_1M.get(model, MODEL_PRICING_USD_PER_1M[DEFAULT_MODEL])
    batch_billed_out = batch_usage["candidates_tokens"] + batch_usage["thoughts_tokens"]
    batch_actual_usd = (
        batch_usage["prompt_tokens"] * (live_in * 0.5)
        + batch_billed_out * (live_out * 0.5)
    ) / 1_000_000.0
    live_billed_out = live_usage["candidates_tokens"] + live_usage["thoughts_tokens"]
    live_actual_usd = (
        live_usage["prompt_tokens"] * live_in
        + live_billed_out * live_out
    ) / 1_000_000.0
    total_actual_usd = batch_actual_usd + live_actual_usd

    (out_dir / "translations.json").write_text(
        json.dumps(translations, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )

    report = {
        "schema_version": 1,
        "generated_at": utc_now_iso(),
        "model": model,
        "thinking_level": thinking_level,
        "total_items": len(all_items_with_ctx),
        "translated_items": len(translations),
        "live_retried_items": retried_count,
        "p0_error_count": len(p0_errors),
        "p1_warning_count": len(p1_warnings),
        "p0_errors": p0_errors,
        "p1_warnings": p1_warnings[:200],
        "usage": {
            "batch": batch_usage,
            "live_retry": live_usage,
            "batch_actual_usd": round(batch_actual_usd, 4),
            "live_retry_actual_usd": round(live_actual_usd, 4),
            "total_actual_usd": round(total_actual_usd, 4),
            "total_actual_eur": round(total_actual_usd * USD_TO_EUR, 4),
        },
    }
    (out_dir / "validation_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    return report


# ---------------------------------------------------------------------------
# Overlay Application (Preserving Exact Formatting, Key Ordering & Untouched Records)
# ---------------------------------------------------------------------------


def _detect_line_ending(raw_bytes: bytes) -> tuple[str, bool]:
    """Detects whether a file uses CRLF or LF and whether it ends with a newline."""
    crlf = raw_bytes.count(b"\r\n")
    lf_only = raw_bytes.count(b"\n") - crlf
    nl = "\r\n" if crlf > lf_only else "\n"
    ends_nl = raw_bytes.endswith(b"\n")
    return nl, ends_nl


def apply_translations(
    *,
    repo_root: pathlib.Path,
    out_dir: pathlib.Path,
    dry_run: bool = False,
    force: bool = False,
) -> dict[str, Any]:
    """Applies validated translations into `assets/data/l10n/en/events_{stories,hooks}.json`."""
    report = json.loads((out_dir / "validation_report.json").read_text(encoding="utf-8"))
    if report["p0_error_count"] > 0 and not force:
        raise RuntimeError(
            f"Refusing to apply: validation_report.json has {report['p0_error_count']} P0 error(s)."
        )

    manifest = json.loads((out_dir / "manifest.json").read_text(encoding="utf-8"))
    translations = json.loads((out_dir / "translations.json").read_text(encoding="utf-8"))
    domains = list(manifest.get("domains", DOMAINS))

    # Group items by domain & record_id
    items_by_domain_rec: dict[str, dict[str, list[dict[str, Any]]]] = {}
    for req in manifest.get("requests", []):
        for it in req.get("items", []):
            items_by_domain_rec.setdefault(it["domain"], {}).setdefault(it["record_id"], []).append(it)

    summary: dict[str, Any] = {}

    for domain in domains:
        base_path = repo_root / "assets" / "data" / f"{domain}.json"
        en_path = repo_root / "assets" / "data" / "l10n" / "en" / f"{domain}.json"
        raw_en = en_path.read_bytes()
        nl, ends_nl = _detect_line_ending(raw_en)

        base_doc = json.loads(base_path.read_text(encoding="utf-8"))
        en_doc = json.loads(raw_en.decode("utf-8"))
        en_recs = en_doc.get("records", {})

        # Index base events/templates for exact choice structure reconstruction
        base_ev_map: dict[str, dict[str, Any]] = {}
        if domain == "events_stories":
            for ev in base_doc.get("events", []):
                base_ev_map[str(ev["id"])] = ev
        else:
            for tmpl in base_doc.get("templates", []):
                base_ev_map[str(tmpl["id"])] = tmpl

        rec_updates = items_by_domain_rec.get(domain, {})
        records_modified = 0
        fields_written = 0
        choices_filled = 0

        for rec_id, rec_items in rec_updates.items():
            if rec_id not in en_recs:
                en_recs[rec_id] = {}
            rec = en_recs[rec_id]

            # Separate top-level fields from choice updates
            top_updates: dict[str, str] = {}
            choice_updates: dict[int, dict[str, str]] = {}
            for it in rec_items:
                val = translations.get(it["entry_id"])
                if val is None:
                    continue
                val = nfc(val)
                jp = it["json_path"]
                if jp[0] == "choices":
                    ci = int(jp[1])
                    slot = jp[2] if len(jp) == 3 else f"{jp[2]}.{jp[3]}"
                    choice_updates.setdefault(ci, {})[slot] = val
                else:
                    top_updates[str(jp[0])] = val

            # Rebuild record preserving canonical field order (title, text, log, choices)
            # or (name, log_done, log_failed, log_timeout) for story records.
            if rec_id in base_ev_map:
                base_ev = base_ev_map[rec_id]
                new_rec: dict[str, Any] = {}
                for fld in ("title", "text", "log"):
                    if fld in top_updates:
                        new_rec[fld] = top_updates[fld]
                        fields_written += 1
                    elif fld in rec:
                        new_rec[fld] = rec[fld]
                # Copy any other existing non-choice keys
                for k, v in rec.items():
                    if k not in ("title", "text", "log", "choices") and k not in new_rec:
                        new_rec[k] = v

                # Build/update choices matching exact base choice length & outcome presence
                base_choices = base_ev.get("choices") or []
                existing_choices = rec.get("choices") if isinstance(rec.get("choices"), list) else None
                if choice_updates or existing_choices is not None:
                    new_choices: list[dict[str, Any]] = []
                    for ci, bc in enumerate(base_choices):
                        prev_c = (
                            copy.deepcopy(existing_choices[ci])
                            if existing_choices and ci < len(existing_choices) and isinstance(existing_choices[ci], dict)
                            else {}
                        )
                        cu = choice_updates.get(ci, {})
                        c_obj: dict[str, Any] = {}
                        if "label" in cu:
                            c_obj["label"] = cu["label"]
                            fields_written += 1
                        elif "label" in prev_c:
                            c_obj["label"] = prev_c["label"]

                        for outcome in ("success", "failure"):
                            b_out = bc.get(outcome)
                            has_base_out = isinstance(b_out, dict) and bool(b_out.get("text"))
                            okey = f"{outcome}.text"
                            if okey in cu:
                                c_obj[outcome] = {"text": cu[okey]}
                                fields_written += 1
                            elif has_base_out and isinstance(prev_c.get(outcome), dict):
                                c_obj[outcome] = prev_c[outcome]
                        new_choices.append(c_obj)
                    new_rec["choices"] = new_choices
                    if choice_updates:
                        choices_filled += 1
                en_recs[rec_id] = new_rec
            else:
                for fld in ("name", "log_done", "log_failed", "log_timeout"):
                    if fld in top_updates:
                        rec[fld] = top_updates[fld]
                        fields_written += 1

            records_modified += 1

        # Verify structural coverage before writing
        if domain == "events_stories":
            for ev in base_doc.get("events", []):
                eid = str(ev["id"])
                ec = en_recs.get(eid, {}).get("choices")
                bc = ev.get("choices") or []
                if not isinstance(ec, list) or len(ec) != len(bc):
                    raise RuntimeError(
                        f"Post-apply choice count mismatch for {eid}: en={len(ec) if isinstance(ec, list) else None} vs base={len(bc)}"
                    )
        else:
            for tmpl in base_doc.get("templates", []):
                tid = str(tmpl["id"])
                ec = en_recs.get(tid, {}).get("choices")
                bc = tmpl.get("choices") or []
                if not isinstance(ec, list) or len(ec) != len(bc):
                    raise RuntimeError(
                        f"Post-apply choice count mismatch for {tid}: en={len(ec) if isinstance(ec, list) else None} vs base={len(bc)}"
                    )

        serialized = json.dumps(en_doc, ensure_ascii=False, indent=2)
        if ends_nl:
            serialized += "\n"
        if nl == "\r\n":
            serialized = serialized.replace("\n", "\r\n")

        if not dry_run:
            en_path.write_bytes(serialized.encode("utf-8"))

        summary[domain] = {
            "path": en_path.as_posix(),
            "records_modified": records_modified,
            "fields_written": fields_written,
            "choices_arrays_filled": choices_filled,
            "line_ending": "CRLF" if nl == "\r\n" else "LF",
            "dry_run": dry_run,
        }

    return summary


# ---------------------------------------------------------------------------
# CLI Entrypoint
# ---------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint for `backfill_en_overlays.py`."""
    parser = argparse.ArgumentParser(
        description="Backfill missing English choices and untranslated VI stubs in events_stories.json and events_hooks.json via Gemini Batch API."
    )
    parser.add_argument("--repo-root", type=pathlib.Path, default=DEFAULT_REPO_ROOT)
    parser.add_argument("--out", type=pathlib.Path, required=True, help="Working directory for plan/manifest/JSONL/report artifacts.")

    sub = parser.add_subparsers(dest="cmd", required=True)

    p_plan = sub.add_parser("plan", help="Scan gaps and estimate Batch cost (0 API calls).")
    p_plan.add_argument("--model", default=DEFAULT_MODEL)
    p_plan.add_argument("--thinking-level", default=DEFAULT_THINKING_LEVEL)
    p_plan.add_argument("--strings-per-req", type=int, default=DEFAULT_TARGET_STRINGS_PER_REQ)

    p_run = sub.add_parser("run", help="Plan and submit Gemini Batch API job (requires --confirm-spend).")
    p_run.add_argument("--model", default=DEFAULT_MODEL)
    p_run.add_argument("--thinking-level", default=DEFAULT_THINKING_LEVEL)
    p_run.add_argument("--strings-per-req", type=int, default=DEFAULT_TARGET_STRINGS_PER_REQ)
    p_run.add_argument("--confirm-spend", action="store_true", help="Required to make billable API calls.")
    p_run.add_argument("--max-cost-usd", type=float, default=DEFAULT_MAX_COST_USD, help="Abort if estimated Batch cost exceeds this USD cap.")
    p_run.add_argument("--wait", action="store_true", help="Poll until Batch job completes, then collect & validate.")
    p_run.add_argument("--poll-interval", type=int, default=DEFAULT_POLL_INTERVAL)
    p_run.add_argument("--retry-live", action="store_true", help="Retry <= max-live-retries P0 failures via Live API.")
    p_run.add_argument("--max-live-retries", type=int, default=DEFAULT_MAX_LIVE_RETRIES)
    p_run.add_argument("--apply", action="store_true", help="Apply validated translations to repo overlays if P0 == 0.")

    p_poll = sub.add_parser("poll", help="Poll an existing Batch job until terminal state.")
    p_poll.add_argument("--job", required=True)
    p_poll.add_argument("--poll-interval", type=int, default=DEFAULT_POLL_INTERVAL)

    p_collect = sub.add_parser("collect", help="Download, validate, and optionally live-retry a completed Batch job.")
    p_collect.add_argument("--job", default=None)
    p_collect.add_argument("--retry-live", action="store_true")
    p_collect.add_argument("--max-live-retries", type=int, default=DEFAULT_MAX_LIVE_RETRIES)

    p_apply = sub.add_parser("apply", help="Apply validated translations to assets/data/l10n/en/.")
    p_apply.add_argument("--dry-run", action="store_true")
    p_apply.add_argument("--force", action="store_true")

    args = parser.parse_args(argv)
    repo_root = args.repo_root.resolve()
    out_dir = args.out.resolve()

    if args.cmd == "plan":
        plan = build_plan(
            repo_root=repo_root,
            out_dir=out_dir,
            model=args.model,
            thinking_level=args.thinking_level,
            target_strings_per_req=args.strings_per_req,
        )
        print_plan_summary(plan, spent=False)
        return 0

    if args.cmd == "run":
        plan = build_plan(
            repo_root=repo_root,
            out_dir=out_dir,
            model=args.model,
            thinking_level=args.thinking_level,
            target_strings_per_req=args.strings_per_req,
        )
        print_plan_summary(plan, spent=args.confirm_spend)
        if not args.confirm_spend:
            print("Dry-run only (pass --confirm-spend to submit Batch job).")
            return 0

        est_usd = float(plan["cost_estimate"]["batch_usd"])
        if est_usd > args.max_cost_usd:
            print(
                f"ABORT: Estimated Batch cost ${est_usd:.4f} exceeds cap ${args.max_cost_usd:.2f}.",
                file=sys.stderr,
            )
            return 2

        if plan["request_count"] == 0:
            print("Nothing to backfill (0 gaps detected).")
            return 0

        job_info = submit_batch_job(out_dir, args.model, args.thinking_level)
        job_name = str(job_info["job_name"])
        print(f"Submitted Batch job: {job_name} (state={job_info['state']}, requests={job_info['request_count']})", flush=True)

        if not args.wait:
            return 0

        poll_res = poll_batch_job(job_name, poll_interval=args.poll_interval)
        if "SUCCEEDED" not in str(poll_res["state"]):
            print(f"ERROR: Batch job did not succeed: {json.dumps(poll_res, ensure_ascii=False)}", file=sys.stderr)
            return 1

        report = collect_and_validate(
            repo_root=repo_root,
            out_dir=out_dir,
            job_name=job_name,
            retry_live=args.retry_live,
            max_live_retries=args.max_live_retries,
        )
        print(
            f"Validation: items={report['translated_items']}/{report['total_items']} | "
            f"P0={report['p0_error_count']} | P1={report['p1_warning_count']} | "
            f"live_retried={report['live_retried_items']}",
            flush=True,
        )
        print(f"Actual usage: {json.dumps(report['usage'], ensure_ascii=False)}", flush=True)

        if report["p0_error_count"] > 0:
            print("P0 errors remain; see validation_report.json:", file=sys.stderr)
            for err in report["p0_errors"][:20]:
                print("  ", err, file=sys.stderr)
            return 1

        if args.apply:
            summary = apply_translations(repo_root=repo_root, out_dir=out_dir)
            print("Applied overlays:", json.dumps(summary, ensure_ascii=False, indent=2), flush=True)
        return 0

    if args.cmd == "poll":
        res = poll_batch_job(args.job, poll_interval=args.poll_interval)
        print(json.dumps(res, ensure_ascii=False, indent=2))
        return 0 if "SUCCEEDED" in str(res["state"]) else 1

    if args.cmd == "collect":
        report = collect_and_validate(
            repo_root=repo_root,
            out_dir=out_dir,
            job_name=args.job,
            retry_live=args.retry_live,
            max_live_retries=args.max_live_retries,
        )
        print(
            f"Validation: items={report['translated_items']}/{report['total_items']} | "
            f"P0={report['p0_error_count']} | P1={report['p1_warning_count']} | "
            f"live_retried={report['live_retried_items']}"
        )
        print(f"Actual usage: {json.dumps(report['usage'], ensure_ascii=False)}")
        return 0 if report["p0_error_count"] == 0 else 1

    if args.cmd == "apply":
        summary = apply_translations(
            repo_root=repo_root,
            out_dir=out_dir,
            dry_run=args.dry_run,
            force=args.force,
        )
        print(json.dumps(summary, ensure_ascii=False, indent=2))
        return 0

    return 1


if __name__ == "__main__":
    raise SystemExit(main())
