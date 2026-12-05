#!/usr/bin/env python3
"""Cost-guarded Gemini Batch/Live Chinese (zh_CN / zh_TW) localization pipeline.

Translates *Ten Thousand Daos* Tier-1 UI Gettext catalogs (`assets/l10n/ui/{vi,en}.po`)
and Tier-2 data overlays (`assets/data/l10n/{vi,en}/*.json`) into Simplified Chinese
(`zh_CN`) or Traditional Chinese (`zh_TW`), grounded in the repository's localization
SSOT:

  - `assets/data/glossary.json` (5-tier rules, `tiers.*.zh_rule`, `terms[*].zh_cn`/`zh_tw`)
  - `assets/data/l10n_config.json` (`zh_CN`/`zh_TW` relational address & plural rules)
  - `assets/data/world_history.json` & `assets/data/world_continent.json` (authoritative
    `name_han` proper-noun Hán tự tables so Tier-1a proper nouns never drift)

Safety & Spend Guard:
  - Pure Python 3 stdlib (`python -I`) for `plan`, `apply`, validation, and assembly.
  - Lazy-imports `google.genai` ONLY when executing API calls (`run --confirm-spend`,
    `status`, or `collect --job`).
  - `plan` and `run` (without `--confirm-spend`) NEVER call any external API: they build
    all requests, write `<out>/plan.json`, `<out>/manifest.json`, and `<out>/requests.jsonl`,
    report exact entry/request/token counts and Batch vs Live USD/EUR cost estimates, and
    exit 0.

Subcommands:
  plan    Dry-run planning & cost estimation (0 API calls).
  run     Plan and, ONLY when `--confirm-spend` is passed, submit Batch or Live job.
  status  Inspect a submitted Gemini Batch job state.
  collect Download/read responses, run deterministic P0/P1 validation, assemble staged outputs.
  apply   Copy validated staged `.po` and overlay JSONs into `assets/` (blocks on P0 errors).

Examples:
  python -I tools/l10n/translate_zh_batch.py plan --locale zh_CN --scope all
  python -I tools/l10n/translate_zh_batch.py run --locale zh_CN --files ui_terms --mode live --limit 10 --confirm-spend
  python -I tools/l10n/translate_zh_batch.py run --locale zh_CN --scope all --mode batch --changed-only --confirm-spend
  python -I tools/l10n/translate_zh_batch.py status --job batches/123456
  python -I tools/l10n/translate_zh_batch.py collect --job batches/123456 --out build/l10n-zh/zh_CN
  python -I tools/l10n/translate_zh_batch.py apply --src build/l10n-zh/zh_CN --locale zh_CN --dry-run
"""

from __future__ import annotations

import argparse
import ast
import copy
import datetime as dt
import hashlib
import json
import os
import pathlib
import re
import shutil
import sys
import time
from collections import Counter
from dataclasses import dataclass, field
from typing import Any

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
DEFAULT_REPO_ROOT = SCRIPT_DIR.parents[1]

SUPPORTED_LOCALES = ("zh_CN", "zh_TW")
DEFAULT_MODEL = "gemini-4-hydrogen"
DEFAULT_BATCH_SIZE = 80
DEFAULT_THINKING_LEVEL = "low"
VALID_THINKING_LEVELS: tuple[str, ...] = ("minimal", "low", "medium", "high", "xhigh")
THINKING_OUTPUT_MULTIPLIERS: dict[str, float] = {
    "minimal": 1.0,
    "low": 1.35,
    "medium": 1.85,
    "high": 2.5,
    "xhigh": 3.5,
}
USD_TO_EUR = 0.92
MAX_PROPER_NOUNS_PER_BATCH = 80

# Verified Dec 2026 list rates in USD per 1,000,000 tokens (live_in, live_out).
# Gemini Batch API is 50% off Live API rates.
MODEL_PRICING_USD_PER_1M: dict[str, tuple[float, float]] = {
    "gemini-4-carbon": (4.00, 20.00),
    "gemini-4-hydrogen": (1.50, 7.50),
    "gemini-3.8-flash": (0.75, 3.75),  # intro through 2026-12-31; $1.50/$7.50 standard from 2027-01-01
    "gemini-3.8-flash-lite": (0.25, 1.25),
    "gemini-4-neon": (4.00, 20.00),  # conservative frontier fallback
}

# Validation regexes aligned with tools/l10n/lint_strings.py and tools/l10n/run_l10n_ci.py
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
VI_SPECIFIC_CHAR_RE = re.compile(
    r"[ăâđêôơưĂÂĐÊÔƠƯ"
    r"àáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩị"
    r"òóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ"
    r"ÀÁẢÃẠẰẮẲẴẶẦẤẨẪẬÈÉẺẼẸỀẾỂỄỆÌÍỈĨỊ"
    r"ÒÓỎÕỌỒỐỔỖỘỜỚỞỠỢÙÚỦŨỤỪỨỬỮỰỲÝỶỸỴ]"
)
PURE_CJK_HAN_RE = re.compile(r"^[\u3400-\u9FFF\uF900-\uFAFF\s·・\-]+$")
WORD_TOKEN_RE = re.compile(r"[^\s.,;:!?()\[\]{}\"'“”‘’/\\—–\-]+")
HAS_LETTER_RE = re.compile(r"[A-Za-z\u00C0-\u024F\u1E00-\u1EFF\u3400-\u9FFF]")

# npc_dialogue_lines.json top-level sections with translatable text
NPC_DIALOGUE_LIST_SECTIONS = ("world_flag_lines", "bond_lines", "regional_rumours")
NPC_DIALOGUE_TREE_SECTIONS = ("address_table", "default_tokens", "person_lines", "lines")


@dataclass
class PoEntry:
    """Single Gettext `.po` catalog entry preserving ordering and context."""

    msgctxt: str
    msgid: str
    msgid_plural: str | None
    values: list[str]
    comments: list[str] = field(default_factory=list)
    line: int = 0

    @property
    def key(self) -> tuple[str, str]:
        return (self.msgctxt, self.msgid)


@dataclass
class TranslationItem:
    """Normalized translatable unit across Tier-1 UI `.po` and Tier-2 data overlays."""

    entry_id: str
    kind: str  # "ui" | "data"
    domain: str  # "ui" or overlay basename (e.g. "world_history")
    vi_text: str
    en_text: str
    context: str
    source_hash: str
    passthrough_value: str | None = None
    name_han: str = ""
    # Structural locator for re-assembly
    po_key: tuple[str, str] | None = None
    json_path: list[str | int] | None = None


def utc_now_iso() -> str:
    """Returns an ISO-8601 UTC timestamp string."""
    return dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat()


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
            "google-genai is required for API calls. Install it or run without --confirm-spend for dry-run."
        ) from exc
    return genai, types


def make_genai_client() -> tuple[Any, Any]:
    """Constructs an authenticated `google.genai.Client` using resolved API key."""
    api_key = resolve_gemini_api_key()
    if not api_key:
        raise RuntimeError(
            "GEMINI_API_KEY not found in environment or Windows HKCU\\Environment."
        )
    genai, types = _import_genai()
    return genai.Client(api_key=api_key), types


# ---------------------------------------------------------------------------
# Gettext .po parser & serializer (pure stdlib, aligned with lint_strings.py)
# ---------------------------------------------------------------------------


def _unescape_po_str(quoted: str) -> str:
    return str(ast.literal_eval(quoted))


def _escape_po_str(text: str) -> str:
    return (
        text.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\t", "\\t")
        .replace("\r", "")
    )


def _format_po_field(prefix: str, value: str) -> list[str]:
    """Formats a `.po` field, emitting Gettext multiline form when `\\n` is present."""
    if "\n" not in value:
        return [f'{prefix} "{_escape_po_str(value)}"']
    parts = value.split("\n")
    out = [f'{prefix} ""']
    for idx, part in enumerate(parts):
        suffix = "\\n" if idx < len(parts) - 1 else ""
        if idx == len(parts) - 1 and part == "":
            continue
        out.append(f'"{_escape_po_str(part)}{suffix}"')
    return out


def parse_po_file(path: pathlib.Path) -> tuple[str, list[PoEntry], list[str]]:
    """Parses a Gettext `.po` file preserving entry order, comments, `msgctxt`, and plurals."""
    entries: list[PoEntry] = []
    seen: set[tuple[str, str]] = set()
    errors: list[str] = []
    header = ""

    cur_comments: list[str] = []
    cur_ctx = ""
    cur_id: str | None = None
    cur_plural: str | None = None
    cur_line = 0
    cur_vals: dict[int, str] = {}
    active_field: tuple[str, int] | None = None

    def flush() -> None:
        nonlocal header, cur_comments, cur_ctx, cur_id, cur_plural, cur_line, cur_vals, active_field
        if cur_id is not None:
            vals = [cur_vals[i] for i in sorted(cur_vals.keys())]
            if cur_id == "" and cur_ctx == "":
                header = vals[0] if vals else ""
            else:
                key = (cur_ctx, cur_id)
                if key in seen:
                    errors.append(
                        f"{path.as_posix()}:{cur_line}: duplicate entry msgctxt={cur_ctx!r} msgid={cur_id!r}"
                    )
                seen.add(key)
                entries.append(
                    PoEntry(
                        msgctxt=cur_ctx,
                        msgid=cur_id,
                        msgid_plural=cur_plural,
                        values=vals,
                        comments=list(cur_comments),
                        line=cur_line,
                    )
                )
        cur_comments = []
        cur_ctx = ""
        cur_id = None
        cur_plural = None
        cur_line = 0
        cur_vals = {}
        active_field = None

    lines = path.read_text(encoding="utf-8").splitlines()
    for lineno, raw in enumerate(lines, 1):
        s = raw.strip()
        if not s:
            flush()
            continue
        if s.startswith("#"):
            if cur_id is None:
                cur_comments.append(raw)
            continue
        try:
            if s.startswith("msgctxt "):
                flush()
                cur_ctx = _unescape_po_str(s[8:].strip())
                cur_line = lineno
                active_field = ("ctx", 0)
            elif s.startswith("msgid_plural "):
                cur_plural = _unescape_po_str(s[13:].strip())
                active_field = ("plural", 0)
            elif s.startswith("msgid "):
                if cur_id is not None:
                    flush()
                cur_id = _unescape_po_str(s[6:].strip())
                if cur_line == 0:
                    cur_line = lineno
                active_field = ("id", 0)
            elif s.startswith("msgstr["):
                m = re.match(r"msgstr\[(\d+)\]\s+(.*)$", s)
                if not m:
                    raise ValueError("malformed msgstr[n]")
                idx = int(m.group(1))
                cur_vals[idx] = _unescape_po_str(m.group(2).strip())
                active_field = ("val", idx)
            elif s.startswith("msgstr "):
                cur_vals[0] = _unescape_po_str(s[7:].strip())
                active_field = ("val", 0)
            elif s.startswith('"') and active_field is not None:
                chunk = _unescape_po_str(s)
                kind, idx = active_field
                if kind == "ctx":
                    cur_ctx += chunk
                elif kind == "id" and cur_id is not None:
                    cur_id += chunk
                elif kind == "plural" and cur_plural is not None:
                    cur_plural += chunk
                elif kind == "val":
                    cur_vals[idx] = cur_vals.get(idx, "") + chunk
            else:
                raise ValueError(f"unexpected line: {s[:60]!r}")
        except Exception as exc:
            errors.append(f"{path.as_posix()}:{lineno}: parse error: {exc}")
    flush()
    return header, entries, errors


def write_po_file(path: pathlib.Path, locale: str, entries: list[PoEntry]) -> None:
    """Writes a valid UTF-8 Gettext `.po` catalog for `zh_CN` or `zh_TW` (`nplurals=1`)."""
    lines: list[str] = [
        'msgid ""',
        'msgstr ""',
        f'"Language: {locale}\\n"',
        '"MIME-Version: 1.0\\n"',
        '"Content-Type: text/plain; charset=UTF-8\\n"',
        '"Content-Transfer-Encoding: 8bit\\n"',
        '"Plural-Forms: nplurals=1; plural=0;\\n"',
        "",
    ]
    for entry in entries:
        for comment in entry.comments:
            lines.append(comment)
        if entry.msgctxt:
            lines.extend(_format_po_field("msgctxt", entry.msgctxt))
        lines.extend(_format_po_field("msgid", entry.msgid))
        if entry.msgid_plural is not None:
            lines.extend(_format_po_field("msgid_plural", entry.msgid_plural))
            val = entry.values[0] if entry.values else ""
            lines.extend(_format_po_field("msgstr[0]", val))
        else:
            val = entry.values[0] if entry.values else ""
            lines.extend(_format_po_field("msgstr", val))
        lines.append("")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines), encoding="utf-8", newline="\n")


# ---------------------------------------------------------------------------
# Authoritative Glossary & Proper Noun (name_han) SSOT Loader
# ---------------------------------------------------------------------------


@dataclass
class LocalizationSSOT:
    """Read-only glossary rules, canonical terms, and `name_han` proper-noun index."""

    tiers: dict[str, dict[str, Any]]
    collision_rules: dict[str, str]
    terms: list[dict[str, Any]]
    proper_nouns: dict[str, list[str]]  # name_vi -> list of unique name_han
    proper_nouns_by_wlen: dict[int, dict[str, list[str]]]
    locale_profile: dict[str, Any]


def _collect_name_han_pairs(obj: Any, out: dict[str, list[str]]) -> None:
    if isinstance(obj, dict):
        name = obj.get("name")
        name_han = obj.get("name_han")
        if (
            isinstance(name, str)
            and isinstance(name_han, str)
            and name.strip()
            and name_han.strip()
            and PURE_CJK_HAN_RE.match(name_han.strip())
        ):
            nv = name.strip()
            nh = name_han.strip()
            bucket = out.setdefault(nv, [])
            if nh not in bucket:
                bucket.append(nh)
        for v in obj.values():
            _collect_name_han_pairs(v, out)
    elif isinstance(obj, list):
        for item in obj:
            _collect_name_han_pairs(item, out)


def load_ssot(repo_root: pathlib.Path, locale: str) -> LocalizationSSOT:
    """Loads `glossary.json`, `l10n_config.json`, and `name_han` proper nouns."""
    data_dir = repo_root / "assets" / "data"

    glossary_doc: dict[str, Any] = {}
    glossary_path = data_dir / "glossary.json"
    if glossary_path.exists():
        glossary_doc = json.loads(glossary_path.read_text(encoding="utf-8"))

    l10n_cfg_path = data_dir / "l10n_config.json"
    locale_profile: dict[str, Any] = {}
    if l10n_cfg_path.exists():
        cfg = json.loads(l10n_cfg_path.read_text(encoding="utf-8"))
        locale_profile = cfg.get("locale_profiles", {}).get(locale, {})

    proper_nouns: dict[str, list[str]] = {}
    for src_name in ("world_history.json", "world_continent.json"):
        src_path = data_dir / src_name
        if src_path.exists():
            doc = json.loads(src_path.read_text(encoding="utf-8"))
            _collect_name_han_pairs(doc, proper_nouns)

    # Index proper nouns by word count for O(words) per-batch lookup
    by_wlen: dict[int, dict[str, list[str]]] = {}
    for nv, nh_list in proper_nouns.items():
        wlen = len(WORD_TOKEN_RE.findall(nv))
        if wlen >= 1:
            by_wlen.setdefault(wlen, {})[nv] = nh_list

    return LocalizationSSOT(
        tiers=glossary_doc.get("tiers", {}),
        collision_rules=glossary_doc.get("collision_rules", {}),
        terms=glossary_doc.get("terms", []),
        proper_nouns=proper_nouns,
        proper_nouns_by_wlen=by_wlen,
        locale_profile=locale_profile,
    )


def find_relevant_proper_nouns(
    ssot: LocalizationSSOT,
    texts: list[str],
    *,
    max_items: int = MAX_PROPER_NOUNS_PER_BATCH,
) -> list[tuple[str, list[str]]]:
    """Finds canonical `name_han` proper nouns mentioned in a batch's texts."""
    if not ssot.proper_nouns_by_wlen:
        return []
    found: dict[str, list[str]] = {}
    max_wlen = max(ssot.proper_nouns_by_wlen.keys())
    for text in texts:
        if not text:
            continue
        tokens = WORD_TOKEN_RE.findall(text)
        n_tok = len(tokens)
        if n_tok == 0:
            continue
        for wlen, table in ssot.proper_nouns_by_wlen.items():
            if wlen > n_tok:
                continue
            if wlen == 1:
                for tok in tokens:
                    if tok in table and tok not in found:
                        found[tok] = table[tok]
            else:
                for i in range(n_tok - wlen + 1):
                    cand = " ".join(tokens[i : i + wlen])
                    if cand in table and cand not in found:
                        found[cand] = table[cand]
        if len(found) >= max_items * 2:
            break
    # Prefer multi-word proper nouns first, then alphabetical for determinism
    ranked = sorted(found.items(), key=lambda kv: (-len(kv[0]), kv[0]))
    return ranked[:max_items]


def build_system_instruction(ssot: LocalizationSSOT, locale: str) -> str:
    """Builds the deterministic system prompt encoding glossary, style, and hard constraints."""
    zh_field = "zh_cn" if locale == "zh_CN" else "zh_tw"
    script_name = "Simplified Chinese (简体中文)" if locale == "zh_CN" else "Traditional Chinese (繁體中文)"
    han_rule = (
        "Convert authoritative Traditional `name_han` characters to standard Simplified Chinese "
        "(简体中文) while preserving the EXACT morphemes/characters (never substitute homophones)."
        if locale == "zh_CN"
        else "Preserve authoritative Traditional `name_han` characters verbatim in Traditional Chinese (繁體中文)."
    )

    tier_lines: list[str] = []
    for tid in ("1a", "1b", "2", "3", "4", "5"):
        tinfo = ssot.tiers.get(tid)
        if isinstance(tinfo, dict):
            tier_lines.append(f"- Tier {tid} ({tinfo.get('name', '')}): {tinfo.get('zh_rule', '')}")

    term_lines: list[str] = []
    for term in ssot.terms:
        if not isinstance(term, dict):
            continue
        zh_val = str(term.get(zh_field, "")).strip()
        if not zh_val:
            continue
        vi_val = str(term.get("vi", "")).strip()
        en_val = str(term.get("en", "")).strip()
        tier = str(term.get("tier", "")).strip()
        term_lines.append(f"  [{tier}] VI: {vi_val} | EN: {en_val} => {locale}: {zh_val}")

    collision_lines = [f"- {k}: {v}" for k, v in sorted(ssot.collision_rules.items())]

    return "\n".join(
        [
            f"You are the lead Chinese xianxia (修仙/玄幻) localization translator for the game *Ten Thousand Daos* (万道 / 萬道).",
            f"Target locale: {locale} — {script_name}.",
            "",
            "## Style & Register",
            "- Use authentic, literary yet readable Chinese xianxia terminology and UI phrasing.",
            "- Match the source length and conciseness (especially short UI labels, buttons, tooltips, and HUD headers).",
            "- Do NOT add English parenthetical glosses (has_parenthetical_gloss = false).",
            "- Address system is relational (`{you}`, `{self}` matching the Vietnamese source, NOT English vocative syntax).",
            f"- {han_rule}",
            "",
            "## HARD INVARIANTS (P0 — violations fail CI)",
            "1. PLACEHOLDERS: Keep EVERY `{...}` placeholder (e.g., `{you}`, `{self}`, `{p0}`, `{name}`, `{n}`, `{place}`, `{player}`, `{vocative_lead}`) verbatim with exact spelling and braces. Never translate, drop, rename, or invent placeholders.",
            "2. ZERO PRINTF SPECIFIERS: Never output `%s`, `%d`, `%f`, `%.1f`, `%x`, etc. Always use the source `{...}` tokens.",
            "3. BBCODE TAGS: Preserve every Godot BBCode tag verbatim (`[b]`, `[/b]`, `[i]`, `[/i]`, `[url=...]`, `[/url]`, `[color=...]`, `[/color]`, etc.).",
            "4. WIKI LINKS: For `[[key|display]]`, keep `key` verbatim in ASCII snake_case and translate ONLY `display` -> `[[key|中文显示]]`. For `[[key]]`, keep `[[key]]` verbatim.",
            "5. NEWLINES: Do NOT insert `\\n` into single-line strings; preserve intentional `\\n` line breaks in multiline strings.",
            "6. NO LEAKED VIETNAMESE OR ENGLISH: Translate all Vietnamese/English prose completely into natural target-locale Chinese (except placeholders, BBCode tags, Wiki keys, and Tier-5 ASCII IDs).",
            "7. OUTPUT FORMAT: Return STRICT JSON of the form `{\"translations\": {\"<id>\": \"<translated_text>\", ...}}` containing EVERY requested item id.",
            "",
            "## Tier Rules (assets/data/glossary.json)",
            *tier_lines,
            "",
            "## Disambiguation & Collision Rules",
            *collision_lines,
            "",
            f"## Authoritative Glossary ({locale})",
            *term_lines,
        ]
    )


# ---------------------------------------------------------------------------
# Source Extraction & Hashing
# ---------------------------------------------------------------------------


def compute_source_hash(vi_text: str, en_text: str, locale: str, name_han: str = "") -> str:
    """Computes a stable SHA-256 hash over VI+EN source text, locale, and `name_han`."""
    payload = f"{locale}\0{vi_text}\0{en_text}\0{name_han}".encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


def _is_passthrough_text(text: str) -> bool:
    """Returns True when a string contains no translatable letters (pure placeholders/numbers)."""
    stripped = TOKEN_RE.sub("", text)
    stripped = BBCODE_RE.sub("", stripped)
    return not HAS_LETTER_RE.search(stripped)


def _format_json_path(path: list[str | int]) -> str:
    parts: list[str] = []
    for seg in path:
        if isinstance(seg, int):
            parts.append(f"[{seg}]")
        else:
            if parts:
                parts.append(f".{seg}")
            else:
                parts.append(seg)
    return "".join(parts)


def _get_by_path(obj: Any, path: list[str | int]) -> Any:
    cur = obj
    for seg in path:
        if isinstance(seg, int):
            if isinstance(cur, list) and 0 <= seg < len(cur):
                cur = cur[seg]
            else:
                return None
        else:
            if isinstance(cur, dict) and seg in cur:
                cur = cur[seg]
            else:
                return None
    return cur


def _set_by_path(obj: Any, path: list[str | int], value: Any) -> None:
    cur = obj
    for seg in path[:-1]:
        cur = cur[seg]
    cur[path[-1]] = value


def extract_ui_items(repo_root: pathlib.Path, locale: str) -> tuple[list[PoEntry], list[TranslationItem], list[str]]:
    """Extracts Tier-1 UI `.po` entries from `assets/l10n/ui/{vi,en}.po`."""
    ui_dir = repo_root / "assets" / "l10n" / "ui"
    vi_path = ui_dir / "vi.po"
    en_path = ui_dir / "en.po"
    if not vi_path.exists():
        raise FileNotFoundError(f"Missing source catalog: {vi_path}")

    _, vi_entries, vi_errs = parse_po_file(vi_path)
    en_map: dict[tuple[str, str], PoEntry] = {}
    en_errs: list[str] = []
    if en_path.exists():
        _, en_entries, en_errs = parse_po_file(en_path)
        en_map = {e.key: e for e in en_entries}

    items: list[TranslationItem] = []
    for entry in vi_entries:
        vi_val = entry.values[0] if entry.values else ""
        en_entry = en_map.get(entry.key)
        if en_entry and en_entry.values:
            if len(en_entry.values) > 1:
                en_val = f"singular: {en_entry.values[0]} | plural: {en_entry.values[1]}"
            else:
                en_val = en_entry.values[0]
        else:
            en_val = ""
        ctx_parts = [f"ui_key={entry.msgid}"]
        if entry.msgctxt:
            ctx_parts.append(f"msgctxt={entry.msgctxt}")
        if entry.msgid_plural:
            ctx_parts.append("plural_form=single_zh")
        entry_id = f"ui::{entry.msgctxt}::{entry.msgid}"
        passthrough = vi_val if _is_passthrough_text(vi_val) else None
        items.append(
            TranslationItem(
                entry_id=entry_id,
                kind="ui",
                domain="ui",
                vi_text=vi_val,
                en_text=en_val,
                context="; ".join(ctx_parts),
                source_hash=compute_source_hash(vi_val, en_val, locale),
                passthrough_value=passthrough,
                po_key=entry.key,
            )
        )
    return vi_entries, items, vi_errs + en_errs


def _extract_overlay_tree(
    domain: str,
    locale: str,
    vi_obj: Any,
    en_doc: Any,
    path: list[str | int],
    out: list[TranslationItem],
    parent_name_han: str = "",
) -> None:
    if isinstance(vi_obj, str):
        en_val_raw = _get_by_path(en_doc, path)
        en_val = en_val_raw if isinstance(en_val_raw, str) else ""
        field_name = str(path[-1]) if path else ""
        path_str = _format_json_path(path)
        entry_id = f"data::{domain}::{path_str}"

        # Canonical name_han fields are already Traditional Hán tự: always passthrough verbatim.
        passthrough: str | None = None
        hint_han = ""
        if field_name == "name_han" and PURE_CJK_HAN_RE.match(vi_obj.strip()):
            passthrough = vi_obj
        elif field_name == "name" and parent_name_han:
            hint_han = parent_name_han
            if locale == "zh_TW":
                # For zh_TW, authoritative name_han IS the canonical Traditional Chinese name.
                passthrough = parent_name_han
        elif _is_passthrough_text(vi_obj):
            passthrough = vi_obj

        out.append(
            TranslationItem(
                entry_id=entry_id,
                kind="data",
                domain=domain,
                vi_text=vi_obj,
                en_text=en_val,
                context=f"overlay={domain}; path={path_str}",
                source_hash=compute_source_hash(vi_obj, en_val, locale, hint_han),
                passthrough_value=passthrough,
                name_han=hint_han,
                json_path=list(path),
            )
        )
    elif isinstance(vi_obj, dict):
        sib_han = ""
        raw_han = vi_obj.get("name_han")
        if isinstance(raw_han, str) and raw_han.strip() and PURE_CJK_HAN_RE.match(raw_han.strip()):
            sib_han = raw_han.strip()
        for k, v in vi_obj.items():
            _extract_overlay_tree(domain, locale, v, en_doc, [*path, k], out, sib_han)
    elif isinstance(vi_obj, list):
        for idx, elem in enumerate(vi_obj):
            _extract_overlay_tree(domain, locale, elem, en_doc, [*path, idx], out, "")


def extract_data_items(
    repo_root: pathlib.Path,
    locale: str,
    selected_files: list[str] | None = None,
) -> tuple[dict[str, dict[str, Any]], list[TranslationItem], list[str]]:
    """Extracts Tier-2 overlay strings from `assets/data/l10n/{vi,en}/*.json`."""
    vi_dir = repo_root / "assets" / "data" / "l10n" / "vi"
    en_dir = repo_root / "assets" / "data" / "l10n" / "en"
    if not vi_dir.exists():
        raise FileNotFoundError(f"Missing Tier-2 overlay directory: {vi_dir}")

    available = {p.stem: p for p in sorted(vi_dir.glob("*.json"))}
    if selected_files:
        wanted: list[str] = []
        for raw in selected_files:
            stem = raw.strip()
            if stem.endswith(".json"):
                stem = stem[:-5]
            if not stem:
                continue
            if stem not in available:
                raise FileNotFoundError(
                    f"Overlay basename {stem!r} not found under {vi_dir.as_posix()}. "
                    f"Available ({len(available)}): {', '.join(sorted(available.keys())[:10])}..."
                )
            if stem not in wanted:
                wanted.append(stem)
        target_stems = wanted
    else:
        target_stems = sorted(available.keys())

    base_docs: dict[str, dict[str, Any]] = {}
    items: list[TranslationItem] = []
    errors: list[str] = []

    for stem in target_stems:
        vi_path = available[stem]
        en_path = en_dir / f"{stem}.json"
        try:
            vi_doc = json.loads(vi_path.read_text(encoding="utf-8"))
        except Exception as exc:
            errors.append(f"{vi_path.as_posix()}: JSON parse error: {exc}")
            continue

        en_doc: dict[str, Any] = {}
        if en_path.exists():
            try:
                en_doc = json.loads(en_path.read_text(encoding="utf-8"))
            except Exception as exc:
                errors.append(f"{en_path.as_posix()}: JSON parse error: {exc}")

        if not isinstance(vi_doc, dict) or "records" not in vi_doc:
            errors.append(f"{vi_path.as_posix()}: missing top-level 'records' object")
            continue

        base_docs[stem] = vi_doc

        if stem == "npc_dialogue_lines":
            # Special schema: preserve tone_by_trait & metadata; translate dialogue sections
            # and mirror default_tokens/fallback_empty/address_table into records on assembly.
            if isinstance(vi_doc.get("fallback_empty"), str):
                _extract_overlay_tree(stem, locale, vi_doc["fallback_empty"], en_doc, ["fallback_empty"], items)
            for sec in NPC_DIALOGUE_TREE_SECTIONS:
                if sec in vi_doc:
                    _extract_overlay_tree(stem, locale, vi_doc[sec], en_doc, [sec], items)
            for sec in NPC_DIALOGUE_LIST_SECTIONS:
                arr = vi_doc.get(sec)
                if isinstance(arr, list):
                    for idx, rec in enumerate(arr):
                        if isinstance(rec, dict) and isinstance(rec.get("text"), str):
                            _extract_overlay_tree(
                                stem, locale, rec["text"], en_doc, [sec, idx, "text"], items
                            )
        else:
            _extract_overlay_tree(stem, locale, vi_doc["records"], en_doc, ["records"], items)

    return base_docs, items, errors


# ---------------------------------------------------------------------------
# Token & Cost Estimation + Request Building
# ---------------------------------------------------------------------------


def estimate_tokens(text: str) -> int:
    """Estimates Gemini token count for mixed Latin/Vietnamese and CJK text (stdlib)."""
    if not text:
        return 0
    cjk = sum(1 for ch in text if "\u3400" <= ch <= "\u9FFF" or "\uF900" <= ch <= "\uFAFF")
    other = len(text) - cjk
    return max(1, int(cjk / 1.4 + other / 3.4) + 1)


def estimate_output_tokens(items: list[TranslationItem]) -> int:
    """Estimates Chinese JSON output tokens for a batch of items."""
    total = 24  # outer {"translations": {...}}
    for item in items:
        src = item.vi_text or item.en_text
        # Chinese prose is typically ~0.55-0.70x character count of Vietnamese/English, ~1.4 chars/token
        total += max(6, int(len(src) * 0.45)) + 8
    return total


def estimate_costs(
    model: str,
    input_tokens: int,
    visible_output_tokens: int,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> dict[str, Any]:
    """Computes estimated Live vs Batch (50%-off) USD and EUR costs including thinking tokens."""
    known = model in MODEL_PRICING_USD_PER_1M
    live_in_rate, live_out_rate = MODEL_PRICING_USD_PER_1M.get(
        model, MODEL_PRICING_USD_PER_1M[DEFAULT_MODEL]
    )
    tl = thinking_level.strip().lower()
    thinking_mult = THINKING_OUTPUT_MULTIPLIERS.get(
        tl, THINKING_OUTPUT_MULTIPLIERS[DEFAULT_THINKING_LEVEL]
    )
    est_thinking_tokens = max(0, int(round(visible_output_tokens * (thinking_mult - 1.0))))
    billed_output_tokens = visible_output_tokens + est_thinking_tokens

    live_usd = (input_tokens / 1_000_000.0) * live_in_rate + (
        billed_output_tokens / 1_000_000.0
    ) * live_out_rate
    batch_usd = live_usd * 0.5
    return {
        "model": model,
        "thinking_level": tl,
        "thinking_output_multiplier": thinking_mult,
        "pricing_known": known,
        "rates_usd_per_1m_live": {"input": live_in_rate, "output": live_out_rate},
        "rates_usd_per_1m_batch": {"input": live_in_rate * 0.5, "output": live_out_rate * 0.5},
        "estimated_input_tokens": input_tokens,
        "estimated_visible_output_tokens": visible_output_tokens,
        "estimated_thinking_tokens": est_thinking_tokens,
        "estimated_output_tokens": billed_output_tokens,
        "live_usd": round(live_usd, 4),
        "live_eur": round(live_usd * USD_TO_EUR, 4),
        "batch_usd": round(batch_usd, 4),
        "batch_eur": round(batch_usd * USD_TO_EUR, 4),
        "usd_to_eur": USD_TO_EUR,
    }


def load_cache(cache_path: pathlib.Path) -> dict[str, dict[str, Any]]:
    """Loads incremental SHA-256 translation cache from `<out>/cache.json`."""
    if not cache_path.exists():
        return {}
    try:
        doc = json.loads(cache_path.read_text(encoding="utf-8"))
        if isinstance(doc, dict) and isinstance(doc.get("entries"), dict):
            return doc["entries"]
    except Exception:
        pass
    return {}


def save_cache(cache_path: pathlib.Path, locale: str, entries: dict[str, dict[str, Any]]) -> None:
    """Persists incremental SHA-256 translation cache."""
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "schema_version": 1,
        "locale": locale,
        "updated_at": utc_now_iso(),
        "entry_count": len(entries),
        "entries": entries,
    }
    cache_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")


def build_batch_user_prompt(
    batch_items: list[TranslationItem],
    ssot: LocalizationSSOT,
    locale: str,
) -> str:
    """Constructs the user prompt for one batch request with matched `name_han` hints."""
    combined_texts = [it.vi_text for it in batch_items] + [it.en_text for it in batch_items]
    matched_nouns = find_relevant_proper_nouns(ssot, combined_texts)

    payload_items: list[dict[str, Any]] = []
    for idx, it in enumerate(batch_items):
        obj: dict[str, Any] = {
            "id": str(idx),
            "ctx": it.context,
            "vi": it.vi_text,
        }
        if it.en_text and it.en_text != it.vi_text:
            obj["en"] = it.en_text
        if it.name_han:
            obj["name_han"] = it.name_han
        req_tokens = sorted(set(TOKEN_RE.findall(it.vi_text)))
        if req_tokens:
            obj["required_tokens"] = [f"{{{t}}}" for t in req_tokens]
        payload_items.append(obj)

    lines: list[str] = [
        f"Translate the following {len(batch_items)} entries into {locale}.",
        'Return ONLY valid JSON: {"translations": {"0": "...", ...}}.',
    ]
    if matched_nouns:
        lines.append("")
        lines.append("Authoritative proper nouns (name_han) referenced in this batch:")
        for nv, nh_list in matched_nouns:
            lines.append(f"- {nv} => {' / '.join(nh_list)}")
    lines.append("")
    lines.append("Entries:")
    lines.append(json.dumps(payload_items, ensure_ascii=False, indent=2))
    return "\n".join(lines)


def build_requests_and_plan(
    *,
    repo_root: pathlib.Path,
    out_dir: pathlib.Path,
    locale: str,
    scope: str,
    files: list[str] | None,
    mode: str,
    model: str,
    batch_size: int,
    limit: int | None,
    changed_only: bool,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> dict[str, Any]:
    """Builds all translation items, applies cache/passthrough filters, and writes plan artifacts."""
    thinking_level = thinking_level.strip().lower()
    if thinking_level not in VALID_THINKING_LEVELS:
        raise ValueError(
            f"Unsupported thinking_level {thinking_level!r}; valid: {', '.join(VALID_THINKING_LEVELS)}"
        )
    ssot = load_ssot(repo_root, locale)
    system_instruction = build_system_instruction(ssot, locale)
    sys_tokens = estimate_tokens(system_instruction)

    parse_errors: list[str] = []
    all_items: list[TranslationItem] = []
    ui_count = 0
    data_count = 0
    data_domains: list[str] = []

    if scope in ("ui", "all"):
        _, ui_items, ui_errs = extract_ui_items(repo_root, locale)
        parse_errors.extend(ui_errs)
        all_items.extend(ui_items)
        ui_count = len(ui_items)

    if scope in ("data", "all"):
        base_docs, data_items, data_errs = extract_data_items(repo_root, locale, files)
        parse_errors.extend(data_errs)
        all_items.extend(data_items)
        data_count = len(data_items)
        data_domains = sorted(base_docs.keys())

    cache_path = out_dir / "cache.json"
    cache = load_cache(cache_path) if changed_only else {}

    passthrough_items: list[TranslationItem] = []
    cached_items: list[TranslationItem] = []
    pending_items: list[TranslationItem] = []

    for item in all_items:
        if item.passthrough_value is not None:
            passthrough_items.append(item)
            continue
        if changed_only:
            c_rec = cache.get(item.entry_id)
            if isinstance(c_rec, dict) and c_rec.get("source_hash") == item.source_hash:
                cached_items.append(item)
                continue
        pending_items.append(item)

    if limit is not None and limit >= 0:
        pending_items = pending_items[:limit]

    # Group pending items by domain so prompts share proper nouns and style context
    by_domain: dict[str, list[TranslationItem]] = {}
    for item in pending_items:
        by_domain.setdefault(item.domain, []).append(item)

    requests_jsonl_lines: list[str] = []
    manifest_requests: list[dict[str, Any]] = []
    total_input_tokens = 0
    total_output_tokens = 0

    req_idx = 0
    for domain, domain_items in by_domain.items():
        for start in range(0, len(domain_items), batch_size):
            chunk = domain_items[start : start + batch_size]
            req_key = f"req-{req_idx:05d}"
            req_idx += 1
            user_prompt = build_batch_user_prompt(chunk, ssot, locale)
            in_tok = sys_tokens + estimate_tokens(user_prompt)
            out_tok = estimate_output_tokens(chunk)
            total_input_tokens += in_tok
            total_output_tokens += out_tok

            # Canonical Gemini Developer API Batch JSONL line
            batch_line = {
                "key": req_key,
                "request": {
                    "systemInstruction": {"parts": [{"text": system_instruction}]},
                    "contents": [{"role": "user", "parts": [{"text": user_prompt}]}],
                    "generationConfig": {
                        "responseMimeType": "application/json",
                        "temperature": 0.1,
                        "thinkingConfig": {
                            "thinkingLevel": thinking_level.upper(),
                        },
                    },
                },
            }
            requests_jsonl_lines.append(json.dumps(batch_line, ensure_ascii=False))
            manifest_requests.append(
                {
                    "key": req_key,
                    "domain": domain,
                    "estimated_input_tokens": in_tok,
                    "estimated_output_tokens": out_tok,
                    "items": [
                        {
                            "local_id": str(i),
                            "entry_id": it.entry_id,
                            "kind": it.kind,
                            "domain": it.domain,
                            "source_hash": it.source_hash,
                            "vi_text": it.vi_text,
                            "en_text": it.en_text,
                            "name_han": it.name_han,
                            "po_key": list(it.po_key) if it.po_key is not None else None,
                            "json_path": it.json_path,
                        }
                        for i, it in enumerate(chunk)
                    ],
                }
            )

    costs = estimate_costs(
        model,
        total_input_tokens,
        total_output_tokens,
        thinking_level=thinking_level,
    )

    out_dir.mkdir(parents=True, exist_ok=True)
    requests_path = out_dir / "requests.jsonl"
    requests_path.write_text(
        "\n".join(requests_jsonl_lines) + ("\n" if requests_jsonl_lines else ""),
        encoding="utf-8",
        newline="\n",
    )

    manifest = {
        "schema_version": 1,
        "created_at": utc_now_iso(),
        "repo_root": repo_root.resolve().as_posix(),
        "locale": locale,
        "scope": scope,
        "files": files or [],
        "data_domains": data_domains,
        "mode": mode,
        "model": model,
        "thinking_level": thinking_level,
        "batch_size": batch_size,
        "limit": limit,
        "changed_only": changed_only,
        "system_instruction_tokens": sys_tokens,
        "requests": manifest_requests,
        "passthrough": {it.entry_id: it.passthrough_value for it in passthrough_items},
        "cached_entry_ids": [it.entry_id for it in cached_items],
    }
    manifest_path = out_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")

    plan = {
        "schema_version": 1,
        "created_at": utc_now_iso(),
        "locale": locale,
        "scope": scope,
        "files": files or [],
        "mode": mode,
        "model": model,
        "thinking_level": thinking_level,
        "batch_size": batch_size,
        "limit": limit,
        "changed_only": changed_only,
        "parse_error_count": len(parse_errors),
        "parse_errors": parse_errors[:50],
        "counts": {
            "total_entries": len(all_items),
            "ui_entries": ui_count,
            "data_entries": data_count,
            "data_overlay_files": len(data_domains),
            "passthrough_entries": len(passthrough_items),
            "cached_skipped_entries": len(cached_items),
            "to_translate_entries": len(pending_items),
            "request_count": len(manifest_requests),
        },
        "ssot": {
            "glossary_terms": len(ssot.terms),
            "proper_nouns_name_han": len(ssot.proper_nouns),
            "system_instruction_tokens": sys_tokens,
        },
        "cost_estimate": costs,
        "artifacts": {
            "plan_json": (out_dir / "plan.json").as_posix(),
            "manifest_json": manifest_path.as_posix(),
            "requests_jsonl": requests_path.as_posix(),
            "cache_json": cache_path.as_posix(),
        },
    }
    plan_path = out_dir / "plan.json"
    plan_path.write_text(json.dumps(plan, ensure_ascii=False, indent=2), encoding="utf-8")
    return plan


def print_plan_summary(plan: dict[str, Any], *, spent: bool = False) -> None:
    """Prints a concise human-readable plan & cost summary."""
    c = plan["counts"]
    cost = plan["cost_estimate"]
    tag = "EXECUTING" if spent else "DRY-RUN (0 API calls)"
    print(f"=== translate_zh_batch [{tag}] ===")
    print(
        f"Locale       : {plan['locale']} | Scope: {plan['scope']} | Mode: {plan['mode']} | "
        f"Model: {plan['model']} | Thinking: {cost['thinking_level']} ({cost['thinking_output_multiplier']:.2f}x)"
    )
    print(f"Parse errors : {plan['parse_error_count']}")
    print(
        f"Entries      : total={c['total_entries']} (ui={c['ui_entries']}, data={c['data_entries']} across {c['data_overlay_files']} overlays)"
    )
    print(
        f"Breakdown    : to_translate={c['to_translate_entries']}, passthrough={c['passthrough_entries']}, cached_skipped={c['cached_skipped_entries']}"
    )
    print(f"Requests     : {c['request_count']} (batch_size={plan['batch_size']}, limit={plan['limit']})")
    print(
        f"SSOT context : {plan['ssot']['glossary_terms']} glossary terms, "
        f"{plan['ssot']['proper_nouns_name_han']} name_han proper nouns, "
        f"~{plan['ssot']['system_instruction_tokens']} sys tokens/req"
    )
    print(
        f"Tokens (est) : input={cost['estimated_input_tokens']:,} | "
        f"visible output={cost['estimated_visible_output_tokens']:,} | "
        f"est. thinking={cost['estimated_thinking_tokens']:,} "
        f"(billed output={cost['estimated_output_tokens']:,})"
    )
    print(
        f"Batch cost   : ~${cost['batch_usd']:.4f} USD / ~€{cost['batch_eur']:.4f} EUR (50% off Live)"
    )
    print(
        f"Live cost    : ~${cost['live_usd']:.4f} USD / ~€{cost['live_eur']:.4f} EUR"
    )
    if not cost["pricing_known"]:
        print(f"  [note] Model {cost['model']!r} not in local pricing table; defaulted to {DEFAULT_MODEL} rates.")
    print(f"Plan written : {plan['artifacts']['plan_json']}")
    print(f"Preview JSONL: {plan['artifacts']['requests_jsonl']}")
    if not spent:
        print("Re-run with `run ... --confirm-spend` to submit API requests.")


# ---------------------------------------------------------------------------
# API Execution (Lazy google.genai — ONLY invoked on --confirm-spend / status / collect)
# ---------------------------------------------------------------------------


def _extract_response_text(resp_obj: Any) -> str:
    """Extracts text payload from a `GenerateContentResponse` or raw dict."""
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
    if isinstance(txt, str):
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


def _resolve_thinking_config(types: Any, req: dict[str, Any], fallback_level: str) -> Any:
    """Builds a `google.genai.types.ThinkingConfig` from a request dict or fallback level."""
    tc = (req.get("generationConfig") or {}).get("thinkingConfig") or {}
    raw_level = tc.get("thinkingLevel") or tc.get("thinking_level") or fallback_level
    level_enum = types.ThinkingLevel[str(raw_level).strip().upper()]
    return types.ThinkingConfig(thinking_level=level_enum)


def submit_batch_job(
    out_dir: pathlib.Path,
    model: str,
    locale: str,
    *,
    inlined: bool = False,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> dict[str, Any]:
    """Submits `<out>/requests.jsonl` to Gemini Batch API via file upload or `InlinedRequest`."""
    requests_path = out_dir / "requests.jsonl"
    raw_lines = [ln for ln in requests_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
    if not raw_lines:
        raise RuntimeError("No requests to submit (0 pending entries).")

    client, types = make_genai_client()
    display_name = f"ttd-l10n-{locale.lower()}-{dt.datetime.now(dt.timezone.utc).strftime('%Y%m%d-%H%M%S')}"
    uploaded_name: str | None = None

    if inlined:
        inlined_reqs: list[Any] = []
        for ln in raw_lines:
            obj = json.loads(ln)
            req = obj["request"]
            sys_text = req["systemInstruction"]["parts"][0]["text"]
            usr_text = req["contents"][0]["parts"][0]["text"]
            inlined_reqs.append(
                types.InlinedRequest(
                    contents=usr_text,
                    metadata={"key": obj["key"]},
                    config=types.GenerateContentConfig(
                        system_instruction=sys_text,
                        response_mime_type="application/json",
                        temperature=0.1,
                        thinking_config=_resolve_thinking_config(types, req, thinking_level),
                    ),
                )
            )
        job = client.batches.create(
            model=model,
            src=inlined_reqs,
            config=types.CreateBatchJobConfig(display_name=display_name),
        )
    else:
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
        "locale": locale,
        "model": model,
        "thinking_level": thinking_level,
        "mode": "batch_inlined" if inlined else "batch_file",
        "job_name": getattr(job, "name", ""),
        "display_name": getattr(job, "display_name", display_name),
        "state": str(getattr(job, "state", "")),
        "uploaded_file": uploaded_name,
        "request_count": len(raw_lines),
    }
    job_path = out_dir / "job.json"
    job_path.write_text(json.dumps(job_info, ensure_ascii=False, indent=2), encoding="utf-8")
    return job_info


def execute_live_requests(
    out_dir: pathlib.Path,
    model: str,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> pathlib.Path:
    """Executes requests sequentially via `client.models.generate_content`, resuming completed keys."""
    requests_path = out_dir / "requests.jsonl"
    responses_path = out_dir / "live_responses.jsonl"
    raw_lines = [ln for ln in requests_path.read_text(encoding="utf-8").splitlines() if ln.strip()]

    done_keys: set[str] = set()
    if responses_path.exists():
        for ln in responses_path.read_text(encoding="utf-8").splitlines():
            if not ln.strip():
                continue
            try:
                rec = json.loads(ln)
                if rec.get("key") and not rec.get("error"):
                    done_keys.add(str(rec["key"]))
            except Exception:
                continue

    if not raw_lines:
        responses_path.write_text("", encoding="utf-8")
        return responses_path

    client, types = make_genai_client()
    with responses_path.open("a", encoding="utf-8", newline="\n") as fh:
        for idx, ln in enumerate(raw_lines, 1):
            obj = json.loads(ln)
            req_key = str(obj["key"])
            if req_key in done_keys:
                continue
            req = obj["request"]
            sys_text = req["systemInstruction"]["parts"][0]["text"]
            usr_text = req["contents"][0]["parts"][0]["text"]
            thinking_cfg = _resolve_thinking_config(types, req, thinking_level)
            print(f"[live {idx}/{len(raw_lines)}] {req_key} ...", flush=True)

            last_err = ""
            resp_text = ""
            for attempt in range(3):
                try:
                    resp = client.models.generate_content(
                        model=model,
                        contents=usr_text,
                        config=types.GenerateContentConfig(
                            system_instruction=sys_text,
                            response_mime_type="application/json",
                            temperature=0.1,
                            thinking_config=thinking_cfg,
                        ),
                    )
                    resp_text = _extract_response_text(resp)
                    last_err = ""
                    break
                except Exception as exc:
                    last_err = str(exc)
                    time.sleep(2.0 * (attempt + 1))

            record = {
                "key": req_key,
                "text": resp_text,
                "error": last_err or None,
            }
            fh.write(json.dumps(record, ensure_ascii=False) + "\n")
            fh.flush()
    return responses_path


def fetch_batch_status(job_name: str) -> dict[str, Any]:
    """Queries Gemini Batch API for a job's current state."""
    client, _ = make_genai_client()
    job = client.batches.get(name=job_name)
    dest = getattr(job, "dest", None)
    stats = getattr(job, "completion_stats", None)
    return {
        "job_name": getattr(job, "name", job_name),
        "display_name": getattr(job, "display_name", ""),
        "state": str(getattr(job, "state", "")),
        "model": getattr(job, "model", ""),
        "create_time": str(getattr(job, "create_time", "")),
        "update_time": str(getattr(job, "update_time", "")),
        "error": str(getattr(job, "error", "")) if getattr(job, "error", None) else None,
        "dest_file_name": getattr(dest, "file_name", None) if dest else None,
        "inlined_response_count": len(getattr(dest, "inlined_responses", None) or []) if dest else 0,
        "completion_stats": str(stats) if stats else None,
    }


def download_batch_responses(job_name: str, out_dir: pathlib.Path) -> pathlib.Path:
    """Downloads completed Gemini Batch API results into `<out>/batch_responses.jsonl`."""
    client, _ = make_genai_client()
    job = client.batches.get(name=job_name)
    state_str = str(getattr(job, "state", ""))
    if "SUCCEEDED" not in state_str:
        raise RuntimeError(
            f"Batch job {job_name!r} is not completed (state={state_str!r}). "
            "Check again later with `status --job ...`."
        )

    out_path = out_dir / "batch_responses.jsonl"
    dest = getattr(job, "dest", None)
    if dest is None:
        raise RuntimeError(f"Batch job {job_name!r} has no destination payload.")

    dest_file = getattr(dest, "file_name", None)
    if dest_file:
        raw_bytes = client.files.download(file=dest_file)
        if not isinstance(raw_bytes, (bytes, bytearray)):
            raise RuntimeError(f"Unexpected download return type for {dest_file!r}")
        out_path.write_bytes(bytes(raw_bytes))
        return out_path

    inlined_resps = getattr(dest, "inlined_responses", None) or []
    if inlined_resps:
        lines: list[str] = []
        for idx, ir in enumerate(inlined_resps):
            meta = getattr(ir, "metadata", None) or {}
            key = str(meta.get("key") or f"req-{idx:05d}")
            err = getattr(ir, "error", None)
            txt = _extract_response_text(getattr(ir, "response", None))
            lines.append(
                json.dumps(
                    {"key": key, "text": txt, "error": str(err) if err else None},
                    ensure_ascii=False,
                )
            )
        out_path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
        return out_path

    raise RuntimeError(f"Batch job {job_name!r} completed with neither dest.file_name nor inlined_responses.")


# ---------------------------------------------------------------------------
# Response Parsing, Deterministic Validation & Staged Output Assembly
# ---------------------------------------------------------------------------


def parse_model_json_payload(raw_text: str) -> dict[str, str]:
    """Extracts `{local_id: translated_str}` from a Gemini JSON response string."""
    txt = raw_text.strip()
    if txt.startswith("```"):
        txt = re.sub(r"^```(?:json)?\s*", "", txt)
        txt = re.sub(r"\s*```$", "", txt)
    data = json.loads(txt)
    if isinstance(data, dict) and isinstance(data.get("translations"), dict):
        inner = data["translations"]
    elif isinstance(data, dict):
        inner = data
    else:
        raise ValueError("Model response JSON is not an object")
    return {str(k): str(v) for k, v in inner.items() if v is not None}


def load_responses_jsonl(responses_path: pathlib.Path) -> tuple[dict[str, dict[str, str]], list[str]]:
    """Loads request responses from batch or live JSONL into `req_key -> {local_id: text}`."""
    parsed: dict[str, dict[str, str]] = {}
    errors: list[str] = []
    if not responses_path.exists():
        return parsed, [f"Responses file not found: {responses_path.as_posix()}"]

    for lineno, raw in enumerate(responses_path.read_text(encoding="utf-8").splitlines(), 1):
        if not raw.strip():
            continue
        try:
            obj = json.loads(raw)
        except Exception as exc:
            errors.append(f"{responses_path.name}:{lineno}: malformed JSONL line: {exc}")
            continue

        req_key = str(obj.get("key") or f"req-{lineno - 1:05d}")
        if obj.get("error"):
            errors.append(f"{req_key}: API error: {obj['error']}")
            continue

        if "text" in obj and isinstance(obj["text"], str):
            text_payload = obj["text"]
        elif "response" in obj:
            text_payload = _extract_response_text(obj["response"])
        else:
            errors.append(f"{req_key}: missing 'text' or 'response' payload")
            continue

        try:
            parsed[req_key] = parse_model_json_payload(text_payload)
        except Exception as exc:
            errors.append(f"{req_key}: failed to parse model JSON payload: {exc}")
    return parsed, errors


def validate_translation(
    *,
    entry_id: str,
    vi_text: str,
    en_text: str,
    translated: str | None,
    locale: str,
    ssot: LocalizationSSOT,
    name_han: str = "",
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Deterministically validates one translated string against P0 and P1 rules.

    Returns `(p0_errors, p1_warnings)`.
    """
    p0: list[dict[str, Any]] = []
    p1: list[dict[str, Any]] = []

    def add_p0(rule: str, msg: str) -> None:
        p0.append({"entry_id": entry_id, "severity": "P0", "rule": rule, "message": msg})

    def add_p1(rule: str, msg: str) -> None:
        p1.append({"entry_id": entry_id, "severity": "P1", "rule": rule, "message": msg})

    if translated is None or (vi_text.strip() and not translated.strip()):
        add_p0("MISSING_TRANSLATION", "Missing or empty translation for non-empty source string.")
        return p0, p1

    # 1. Zero printf specifiers (aligned with run_l10n_ci.py / lint_strings.py)
    pm = PRINTF_RE.search(translated)
    if pm:
        add_p0("PRINTF_SPECIFIER", f"Forbidden printf specifier {pm.group(0)!r} in translation.")

    # 2. Exact placeholder token preservation (against VI relational source)
    src_tokens = set(TOKEN_RE.findall(vi_text))
    dst_tokens = set(TOKEN_RE.findall(translated))
    missing_toks = sorted(src_tokens - dst_tokens)
    extra_toks = sorted(dst_tokens - src_tokens)
    if missing_toks:
        add_p0(
            "PLACEHOLDER_MISSING",
            f"Dropped required placeholder(s): {', '.join('{' + t + '}' for t in missing_toks)}",
        )
    if extra_toks:
        add_p0(
            "PLACEHOLDER_EXTRA",
            f"Unexpected/hallucinated placeholder(s): {', '.join('{' + t + '}' for t in extra_toks)}",
        )

    # 3. Exact Godot BBCode tag preservation
    src_bb = Counter(m.lower() for m in BBCODE_RE.findall(vi_text))
    dst_bb = Counter(m.lower() for m in BBCODE_RE.findall(translated))
    if src_bb != dst_bb:
        add_p0(
            "BBCODE_MISMATCH",
            f"BBCode tag mismatch: source={dict(src_bb)} vs translated={dict(dst_bb)}",
        )

    # 4. Wiki link key preservation (`[[key|display]]` -> key stays exact)
    src_wiki = Counter(m.group(1).strip() for m in WIKI_LINK_RE.finditer(vi_text))
    dst_wiki = Counter(m.group(1).strip() for m in WIKI_LINK_RE.finditer(translated))
    if src_wiki != dst_wiki:
        add_p0(
            "WIKI_LINK_MISMATCH",
            f"Wiki link key mismatch: source={dict(src_wiki)} vs translated={dict(dst_wiki)}",
        )

    # 5. Newline sanity
    src_nl = vi_text.count("\n")
    dst_nl = translated.count("\n")
    if src_nl == 0 and dst_nl > 0:
        add_p0("NEWLINE_INJECTED", f"Injected {dst_nl} newline(s) into single-line source string.")
    elif src_nl > 0 and dst_nl != src_nl:
        add_p1("NEWLINE_COUNT_DIFF", f"Newline count differs: source={src_nl} vs translated={dst_nl}.")

    # 6. Authoritative name_han check on direct `name` field
    if name_han:
        if locale == "zh_TW" and translated.strip() != name_han.strip():
            add_p0(
                "NAME_HAN_MISMATCH_TW",
                f"zh_TW name {translated!r} must match authoritative name_han {name_han!r}.",
            )
        elif locale == "zh_CN" and len(translated.strip()) != len(name_han.strip()):
            add_p1(
                "NAME_HAN_LENGTH_DIFF",
                f"zh_CN name {translated!r} length differs from canonical name_han {name_han!r}.",
            )

    # 7. Leaked Vietnamese diacritics check (advisory P1)
    if VI_SPECIFIC_CHAR_RE.search(translated):
        add_p1("VI_DIACRITIC_LEAK", "Translation still contains Vietnamese-specific accented characters.")

    # 8. Glossary term alignment check (advisory P1 for Tier 1a/1b/2 exact mentions)
    zh_field = "zh_cn" if locale == "zh_CN" else "zh_tw"
    vi_low = vi_text.lower()
    for term in ssot.terms:
        if not isinstance(term, dict):
            continue
        tier = str(term.get("tier", ""))
        if tier not in ("1a", "1b", "2"):
            continue
        vi_term = str(term.get("vi", "")).strip()
        zh_term = str(term.get(zh_field, "")).strip()
        if not vi_term or not zh_term or len(vi_term) < 4:
            continue
        if re.search(rf"(?<!\w){re.escape(vi_term.lower())}(?!\w)", vi_low):
            if zh_term not in translated:
                add_p1(
                    "GLOSSARY_TERM_DRIFT",
                    f"Source mentions glossary term {vi_term!r} (expected {locale} {zh_term!r}).",
                )

    return p0, p1


def collect_and_assemble(
    *,
    repo_root: pathlib.Path,
    out_dir: pathlib.Path,
    responses_path: pathlib.Path | None = None,
    job_name: str | None = None,
) -> dict[str, Any]:
    """Collects responses, validates every entry, updates cache, and assembles staged files."""
    manifest_path = out_dir / "manifest.json"
    if not manifest_path.exists():
        raise FileNotFoundError(
            f"Missing {manifest_path.as_posix()}. Run `plan` or `run` first for this output directory."
        )
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    locale = str(manifest["locale"])
    scope = str(manifest["scope"])
    model = str(manifest.get("model", DEFAULT_MODEL))
    selected_files = manifest.get("files") or None
    ssot = load_ssot(repo_root, locale)

    # Locate or download responses JSONL
    resolved_resp_path = responses_path
    if resolved_resp_path is None:
        if job_name:
            resolved_resp_path = download_batch_responses(job_name, out_dir)
        elif (out_dir / "batch_responses.jsonl").exists():
            resolved_resp_path = out_dir / "batch_responses.jsonl"
        elif (out_dir / "live_responses.jsonl").exists():
            resolved_resp_path = out_dir / "live_responses.jsonl"
        elif (out_dir / "job.json").exists():
            jinfo = json.loads((out_dir / "job.json").read_text(encoding="utf-8"))
            if jinfo.get("job_name"):
                resolved_resp_path = download_batch_responses(str(jinfo["job_name"]), out_dir)

    resp_map: dict[str, dict[str, str]] = {}
    transport_errors: list[str] = []
    if manifest.get("requests"):
        if resolved_resp_path is None:
            raise FileNotFoundError(
                "No responses found. Pass `--job <batch_name>` or `--responses <path>`."
            )
        resp_map, transport_errors = load_responses_jsonl(resolved_resp_path)

    cache_path = out_dir / "cache.json"
    cache = load_cache(cache_path)

    translations: dict[str, str] = {}
    # 1. Seed passthrough entries
    for eid, pval in (manifest.get("passthrough") or {}).items():
        translations[str(eid)] = str(pval)

    # 2. Seed cached entries
    for eid in manifest.get("cached_entry_ids") or []:
        rec = cache.get(str(eid))
        if isinstance(rec, dict) and isinstance(rec.get("translation"), str):
            translations[str(eid)] = rec["translation"]

    # 3. Validate newly returned API translations
    p0_errors: list[dict[str, Any]] = []
    p1_warnings: list[dict[str, Any]] = []
    for terr in transport_errors:
        p0_errors.append({"entry_id": "<transport>", "severity": "P0", "rule": "TRANSPORT_ERROR", "message": terr})

    validated_count = 0
    cache_updated = 0
    for req in manifest.get("requests") or []:
        req_key = str(req["key"])
        req_resp = resp_map.get(req_key, {})
        for it in req.get("items") or []:
            eid = str(it["entry_id"])
            lid = str(it["local_id"])
            vi_text = str(it["vi_text"])
            en_text = str(it["en_text"])
            name_han = str(it.get("name_han", ""))
            tr_val = req_resp.get(lid)

            item_p0, item_p1 = validate_translation(
                entry_id=eid,
                vi_text=vi_text,
                en_text=en_text,
                translated=tr_val,
                locale=locale,
                ssot=ssot,
                name_han=name_han,
            )
            validated_count += 1
            p0_errors.extend(item_p0)
            p1_warnings.extend(item_p1)
            if tr_val is not None:
                translations[eid] = tr_val
                if not item_p0:
                    cache[eid] = {
                        "source_hash": it["source_hash"],
                        "translation": tr_val,
                        "model": model,
                        "updated_at": utc_now_iso(),
                    }
                    cache_updated += 1

    save_cache(cache_path, locale, cache)

    staged_files: list[str] = []

    # Assemble staged Tier-1 UI .po
    if scope in ("ui", "all"):
        vi_entries, _, _ = extract_ui_items(repo_root, locale)
        out_entries: list[PoEntry] = []
        for entry in vi_entries:
            eid = f"ui::{entry.msgctxt}::{entry.msgid}"
            fallback = entry.values[0] if entry.values else ""
            zh_val = translations.get(eid, fallback)
            out_entries.append(
                PoEntry(
                    msgctxt=entry.msgctxt,
                    msgid=entry.msgid,
                    msgid_plural=entry.msgid_plural,
                    values=[zh_val],
                    comments=entry.comments,
                )
            )
        staged_po = out_dir / "ui" / f"{locale}.po"
        write_po_file(staged_po, locale, out_entries)
        # Round-trip verify written .po
        _, reparsed, reparse_errs = parse_po_file(staged_po)
        if reparse_errs or len(reparsed) != len(out_entries):
            p0_errors.append(
                {
                    "entry_id": staged_po.as_posix(),
                    "severity": "P0",
                    "rule": "PO_ROUNDTRIP_ERROR",
                    "message": f"Staged .po round-trip check failed: errors={reparse_errs}, count={len(reparsed)}/{len(out_entries)}",
                }
            )
        staged_files.append(staged_po.as_posix())

    # Assemble staged Tier-2 data overlays
    if scope in ("data", "all"):
        base_docs, data_items, _ = extract_data_items(repo_root, locale, selected_files)
        items_by_domain: dict[str, list[TranslationItem]] = {}
        for it in data_items:
            items_by_domain.setdefault(it.domain, []).append(it)

        en_dir = repo_root / "assets" / "data" / "l10n" / "en"
        for domain, base_doc in sorted(base_docs.items()):
            out_doc = copy.deepcopy(base_doc)
            out_doc["locale"] = locale
            # Preserve exact schema_version from EN overlay if present
            en_path = en_dir / f"{domain}.json"
            if en_path.exists():
                try:
                    en_meta = json.loads(en_path.read_text(encoding="utf-8"))
                    if "schema_version" in en_meta:
                        out_doc["schema_version"] = en_meta["schema_version"]
                except Exception:
                    pass

            for it in items_by_domain.get(domain, []):
                if it.json_path is not None and it.entry_id in translations:
                    _set_by_path(out_doc, it.json_path, translations[it.entry_id])

            if domain == "npc_dialogue_lines":
                # Keep relational address_mode & deterministically sync mirrored `records`
                out_doc["address_mode"] = "relational"
                recs = out_doc.get("records")
                if isinstance(recs, dict):
                    if "default_tokens" in out_doc:
                        recs["default_tokens"] = copy.deepcopy(out_doc["default_tokens"])
                    if "fallback_empty" in out_doc:
                        recs["fallback_empty"] = {"text": out_doc["fallback_empty"]}
                    if isinstance(out_doc.get("address_table"), dict):
                        for rel_key, rel_map in out_doc["address_table"].items():
                            recs[f"address.{rel_key}"] = copy.deepcopy(rel_map)

            staged_json = out_dir / "data" / locale / f"{domain}.json"
            staged_json.parent.mkdir(parents=True, exist_ok=True)
            staged_json.write_text(
                json.dumps(out_doc, ensure_ascii=False, indent=2) + "\n",
                encoding="utf-8",
                newline="\n",
            )
            staged_files.append(staged_json.as_posix())

    report = {
        "schema_version": 1,
        "generated_at": utc_now_iso(),
        "locale": locale,
        "scope": scope,
        "model": model,
        "responses_source": resolved_resp_path.as_posix() if resolved_resp_path else None,
        "validated_entries": validated_count,
        "cache_entries_updated": cache_updated,
        "staged_file_count": len(staged_files),
        "staged_files": staged_files,
        "p0_error_count": len(p0_errors),
        "p1_warning_count": len(p1_warnings),
        "p0_errors": p0_errors,
        "p1_warnings": p1_warnings[:500],
        "p1_warnings_truncated": max(0, len(p1_warnings) - 500),
    }
    report_path = out_dir / "validation_report.json"
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    return report


# ---------------------------------------------------------------------------
# Staged -> Repo Apply Command (gated on validation_report.json)
# ---------------------------------------------------------------------------


def apply_staged_outputs(
    *,
    repo_root: pathlib.Path,
    src_dir: pathlib.Path,
    locale: str,
    dry_run: bool = False,
    force: bool = False,
) -> int:
    """Copies validated staged `.po` and overlay JSONs into `assets/`."""
    report_path = src_dir / "validation_report.json"
    if not report_path.exists():
        print(
            f"ERROR: Missing validation report at {report_path.as_posix()}. Run `collect` first.",
            file=sys.stderr,
        )
        return 2

    report = json.loads(report_path.read_text(encoding="utf-8"))
    if report.get("locale") != locale:
        print(
            f"ERROR: Staged report locale {report.get('locale')!r} does not match --locale {locale!r}.",
            file=sys.stderr,
        )
        return 2

    p0_count = int(report.get("p0_error_count", 0))
    if p0_count > 0 and not force:
        print(
            f"REFUSED: {report_path.as_posix()} reports {p0_count} P0 validation error(s). "
            "Fix errors or re-run with `--force` to override.",
            file=sys.stderr,
        )
        return 2

    copies: list[tuple[pathlib.Path, pathlib.Path]] = []
    staged_po = src_dir / "ui" / f"{locale}.po"
    if staged_po.exists():
        copies.append((staged_po, repo_root / "assets" / "l10n" / "ui" / f"{locale}.po"))

    staged_data_dir = src_dir / "data" / locale
    if staged_data_dir.exists():
        for jf in sorted(staged_data_dir.glob("*.json")):
            copies.append((jf, repo_root / "assets" / "data" / "l10n" / locale / jf.name))

    if not copies:
        print(f"ERROR: No staged files found under {src_dir.as_posix()} for locale {locale}.", file=sys.stderr)
        return 2

    mode_lbl = "DRY-RUN" if dry_run else "APPLIED"
    print(f"=== apply [{mode_lbl}] locale={locale} (p0_errors={p0_count}, p1_warnings={report.get('p1_warning_count', 0)}) ===")
    for src, dst in copies:
        print(f"  {src.as_posix()} -> {dst.as_posix()} ({src.stat().st_size:,} bytes)")
        if not dry_run:
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
    print(f"Total files: {len(copies)}")
    return 0


# ---------------------------------------------------------------------------
# CLI Entrypoint
# ---------------------------------------------------------------------------


def _add_plan_args(parser: argparse.ArgumentParser, *, allow_confirm: bool) -> None:
    parser.add_argument(
        "--locale",
        choices=SUPPORTED_LOCALES,
        default="zh_CN",
        help="Target Chinese locale (default: zh_CN).",
    )
    parser.add_argument(
        "--scope",
        choices=("ui", "data", "all"),
        default="all",
        help="Localization scope: ui (.po), data (Tier-2 overlays), or all (default: all).",
    )
    parser.add_argument(
        "--files",
        default="",
        help="Comma-separated Tier-2 overlay basenames (e.g. ui_terms,events_stories).",
    )
    parser.add_argument(
        "--mode",
        choices=("batch", "live"),
        default="batch",
        help="Execution mode: batch (50%% off Gemini Batch API) or live (instant small tests).",
    )
    parser.add_argument(
        "--inlined",
        action="store_true",
        help="For --mode batch, submit InlinedRequest list instead of uploading requests.jsonl.",
    )
    parser.add_argument(
        "--model",
        default=DEFAULT_MODEL,
        help=f"Gemini model ID (default: {DEFAULT_MODEL}; e.g. gemini-3.8-flash).",
    )
    parser.add_argument(
        "--thinking-level",
        choices=VALID_THINKING_LEVELS,
        default=DEFAULT_THINKING_LEVEL,
        help=f"Gemini thinking level controlling thought tokens (default: {DEFAULT_THINKING_LEVEL}).",
    )
    parser.add_argument(
        "--batch-size",
        type=int,
        default=DEFAULT_BATCH_SIZE,
        help=f"Entries per prompt request (default: {DEFAULT_BATCH_SIZE}).",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=None,
        help="Optional cap on translatable entries for small test runs.",
    )
    parser.add_argument(
        "--changed-only",
        action="store_true",
        help="Skip entries whose VI+EN SHA-256 hash matches <out>/cache.json.",
    )
    parser.add_argument(
        "--out",
        default=None,
        help="Output staging directory (default: build/l10n-zh/<locale>).",
    )
    parser.add_argument(
        "--repo-root",
        default=str(DEFAULT_REPO_ROOT),
        help="Repository root directory (default: auto-detected).",
    )
    if allow_confirm:
        parser.add_argument(
            "--confirm-spend",
            action="store_true",
            help="REQUIRED to execute paid API calls. Without this flag, exits 0 after dry-run planning.",
        )


def build_arg_parser() -> argparse.ArgumentParser:
    """Builds the CLI argument parser with `plan`, `run`, `status`, `collect`, and `apply`."""
    parser = argparse.ArgumentParser(
        prog="translate_zh_batch.py",
        description="Cost-guarded Gemini Batch/Live Chinese (zh_CN / zh_TW) localization pipeline.",
    )
    sub = parser.add_subparsers(dest="command")

    p_plan = sub.add_parser("plan", help="Dry-run planning & cost estimation (0 API calls).")
    _add_plan_args(p_plan, allow_confirm=False)

    p_run = sub.add_parser("run", help="Plan and (with --confirm-spend) execute Batch or Live translation.")
    _add_plan_args(p_run, allow_confirm=True)

    p_status = sub.add_parser("status", help="Inspect Gemini Batch job status.")
    p_status.add_argument("--job", default=None, help="Gemini Batch job name (e.g. batches/123456).")
    p_status.add_argument("--out", default=None, help="Staging dir containing job.json if --job omitted.")

    p_collect = sub.add_parser("collect", help="Download/read results, validate P0/P1 rules, assemble staged files.")
    p_collect.add_argument("--job", default=None, help="Completed Gemini Batch job name.")
    p_collect.add_argument("--responses", default=None, help="Local responses JSONL path (offline/live).")
    p_collect.add_argument("--out", required=True, help="Staging directory created by plan/run.")
    p_collect.add_argument("--repo-root", default=str(DEFAULT_REPO_ROOT), help="Repository root directory.")

    p_apply = sub.add_parser("apply", help="Copy validated staged outputs into assets/ (blocks on P0 errors).")
    p_apply.add_argument("--src", required=True, help="Staging directory containing validation_report.json.")
    p_apply.add_argument("--locale", choices=SUPPORTED_LOCALES, required=True, help="Target locale to apply.")
    p_apply.add_argument("--dry-run", action="store_true", help="Show planned file copies without writing.")
    p_apply.add_argument("--force", action="store_true", help="Apply even if validation_report.json has P0 errors.")
    p_apply.add_argument("--repo-root", default=str(DEFAULT_REPO_ROOT), help="Repository root directory.")

    return parser


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint."""
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    # Default to `plan` when invoked with no subcommand
    if not args.command:
        args = parser.parse_args(["plan"])

    if args.command in ("plan", "run"):
        repo_root = pathlib.Path(args.repo_root).resolve()
        out_dir = (
            pathlib.Path(args.out)
            if args.out
            else repo_root / "build" / "l10n-zh" / args.locale
        )
        selected_files = [f.strip() for f in args.files.split(",") if f.strip()] if args.files else None
        if args.batch_size < 1:
            print("ERROR: --batch-size must be >= 1.", file=sys.stderr)
            return 2

        plan = build_requests_and_plan(
            repo_root=repo_root,
            out_dir=out_dir,
            locale=args.locale,
            scope=args.scope,
            files=selected_files,
            mode=args.mode,
            model=args.model,
            batch_size=args.batch_size,
            limit=args.limit,
            changed_only=args.changed_only,
            thinking_level=args.thinking_level,
        )

        confirm = bool(getattr(args, "confirm_spend", False)) and args.command == "run"
        print_plan_summary(plan, spent=confirm)

        if plan["parse_error_count"] > 0:
            print(f"ERROR: {plan['parse_error_count']} source parse error(s) found.", file=sys.stderr)
            return 1

        if not confirm:
            return 0

        if plan["counts"]["request_count"] == 0:
            print("0 pending requests (all entries cached or passthrough). Running local assembly...")
            report = collect_and_assemble(repo_root=repo_root, out_dir=out_dir)
            print(
                f"Assembled {report['staged_file_count']} file(s) "
                f"(p0_errors={report['p0_error_count']}, p1_warnings={report['p1_warning_count']})."
            )
            return 0 if report["p0_error_count"] == 0 else 1

        if args.mode == "batch":
            job_info = submit_batch_job(
                out_dir,
                args.model,
                args.locale,
                inlined=args.inlined,
                thinking_level=args.thinking_level,
            )
            print(f"Submitted Batch job: {job_info['job_name']} (state={job_info['state']})")
            print(f"Check status : python -I tools/l10n/translate_zh_batch.py status --job {job_info['job_name']}")
            print(
                f"Collect later: python -I tools/l10n/translate_zh_batch.py collect "
                f"--job {job_info['job_name']} --out {out_dir.as_posix()}"
            )
            return 0

        # Live mode: execute, then immediately validate and assemble
        resp_path = execute_live_requests(out_dir, args.model, thinking_level=args.thinking_level)
        report = collect_and_assemble(repo_root=repo_root, out_dir=out_dir, responses_path=resp_path)
        print(
            f"Live run complete: validated={report['validated_entries']}, "
            f"p0_errors={report['p0_error_count']}, p1_warnings={report['p1_warning_count']}, "
            f"staged_files={report['staged_file_count']}"
        )
        print(f"Validation report: {(out_dir / 'validation_report.json').as_posix()}")
        return 0 if report["p0_error_count"] == 0 else 1

    if args.command == "status":
        job_name = args.job
        if not job_name and args.out:
            jp = pathlib.Path(args.out) / "job.json"
            if jp.exists():
                job_name = json.loads(jp.read_text(encoding="utf-8")).get("job_name")
        if not job_name:
            print("ERROR: Provide --job <batch_name> or --out <dir> containing job.json.", file=sys.stderr)
            return 2
        info = fetch_batch_status(str(job_name))
        print(json.dumps(info, ensure_ascii=False, indent=2))
        return 0

    if args.command == "collect":
        repo_root = pathlib.Path(args.repo_root).resolve()
        out_dir = pathlib.Path(args.out)
        resp_path = pathlib.Path(args.responses) if args.responses else None
        report = collect_and_assemble(
            repo_root=repo_root,
            out_dir=out_dir,
            responses_path=resp_path,
            job_name=args.job,
        )
        print(
            f"Collected & assembled locale={report['locale']}: "
            f"validated={report['validated_entries']}, "
            f"p0_errors={report['p0_error_count']}, "
            f"p1_warnings={report['p1_warning_count']}, "
            f"staged_files={report['staged_file_count']}"
        )
        print(f"Validation report: {(out_dir / 'validation_report.json').as_posix()}")
        return 0 if report["p0_error_count"] == 0 else 1

    if args.command == "apply":
        return apply_staged_outputs(
            repo_root=pathlib.Path(args.repo_root).resolve(),
            src_dir=pathlib.Path(args.src),
            locale=args.locale,
            dry_run=args.dry_run,
            force=args.force,
        )

    parser.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
