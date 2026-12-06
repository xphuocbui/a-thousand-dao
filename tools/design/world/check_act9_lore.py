#!/usr/bin/env python3
r"""Strict staging-pack validator for Act IX: Artifacts, Canons & Arts Provenance Lore.

Validates staging packs under `design/world/depth/act9_provenance_lore/pack_act9_*.json`
against `PACK_SCHEMA.md`, live `assets/data/{items_named,items_cong_phap,combat_library}.json`,
`PROVENANCE_INDEX.json` (when present), and `tools/l10n/lint_glossary.py` (Glossary C1-C10).

Enforces:
  - Exact top-level & entry schema (schema_version=1, pack_id, owner, domain, wave, entries).
  - Exact live ID existence (666 items_named + 269 items_cong_phap templates + 634 combat_library
    arts = 1,569 total; never `tier.*` records) and shard ownership via PROVENANCE_INDEX.json.
  - Zero duplicate IDs within or across packs; full coverage check under `--all` (wave or 1,569).
  - Length bounds (45..260 chars each for lore_vi and lore_en), VI != EN, UTF-8 NFC,
    zero CJK/Hanzi, zero positional printf, zero exclamation marks, zero `{tokens}`.
  - Zero stat-parroting (`+\d+%`, `cooldown`, `HP`/`ATK`/`DEF`, raw stat keys, etc.).
  - Glossary C1-C10 + bare Hán-Việt realms in EN + silver-currency bans.
  - Modernism & cliché bans (VI & EN).
  - 7-angle rotation (`>= 5` of 7 angles per pack with >=5 entries; no angle `> 35%` for >=10).
  - 3-word opener diversity cap (`< 5` occurrences per 150 entries, VI & EN separately).
  - Cross-entry token Jaccard anti-snowclone (`< 0.60` within pack, `< 0.65` across packs).

Usage:
  python -I tools/design/world/check_act9_lore.py <pack.json ...>
  python -I tools/design/world/check_act9_lore.py --all
  python -I tools/design/world/check_act9_lore.py --all --wave pilot
  python -I tools/design/world/check_act9_lore.py --all --json
  python -I tools/design/world/check_act9_lore.py --self-test
"""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass
import json
import math
from pathlib import Path
import re
import sys
import tempfile
import unicodedata
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_DATA_DIR = REPO_ROOT / "assets" / "data"
DEFAULT_STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act9_provenance_lore"
L10N_TOOLS_DIR = REPO_ROOT / "tools" / "l10n"

if str(L10N_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(L10N_TOOLS_DIR))

import lint_glossary  # noqa: E402

# --- Schema Constants -----------------------------------------------------------------------------

VALID_DOMAINS = ("items_named", "items_cong_phap", "combat_library")
VALID_WAVES = ("pilot", "b1", "b2")
VALID_OWNERS = ("@a9-gear-1", "@a9-gear-2", "@a9-tech", "@a9-arts-1", "@a9-arts-2")
OWNER_EXPECTED_DOMAIN: dict[str, str] = {
    "@a9-gear-1": "items_named",
    "@a9-gear-2": "items_named",
    "@a9-tech": "items_cong_phap",
    "@a9-arts-1": "combat_library",
    "@a9-arts-2": "combat_library",
}
VALID_ANGLES = (
    "maker_quirk",
    "historical_scar",
    "side_effect",
    "sect_ledger",
    "mortal_origin",
    "lineage_dispute",
    "field_test",
)
VALID_TOP_KEYS = {"schema_version", "pack_id", "owner", "domain", "wave", "entries"}
VALID_ENTRY_KEYS = {"id", "angle", "lore_vi", "lore_en"}

MIN_LORE_LEN = 45
MAX_LORE_LEN = 260
MIN_ANGLES_PER_PACK = 5
MAX_SINGLE_ANGLE_SHARE = 0.35
WITHIN_PACK_JACCARD_LIMIT = 0.60
CROSS_PACK_JACCARD_LIMIT = 0.65

# --- Compiled Regex Patterns ----------------------------------------------------------------------

HANZI_RE = re.compile(r"[\u4e00-\u9fff\u3400-\u4dbf]")
PRINTF_RE = re.compile(r"(?<!%)%(?:[+\-0]?\d*(?:\.\d+)?[sdifxXo])")
TOKEN_BRACE_RE = re.compile(r"\{[^{}\n]*\}")
EXCLAMATION_RE = re.compile(r"!")
CONTROL_WS_RE = re.compile(r"[\r\n\t]")

# Stat-parroting patterns
STAT_PCT_RE = re.compile(r"[+\-]\s*\d+(?:\.\d+)?\s*%")
STAT_VI_PCT_RE = re.compile(r"(?<!\w)(?:tăng|cộng|giảm)\s+\d+(?:\.\d+)?\s*%", re.IGNORECASE)
STAT_KEYWORD_CI_RE = re.compile(
    r"(?<!\w)("
    r"cooldown|hồi\s+chiêu|dps|buffs?|debuffs?|stat\s+bonus|"
    r"crit(?:ical)?\s+(?:rate|chance|damage|dmg)|"
    r"evade_pct|khi_huyet_pct|linh_luc_pct|than_thuc_pct|resist_pct|"
    r"tam_ma_resist_pct|artifact_attack_pct|artifact_defense_pct"
    r")(?!\w)",
    re.IGNORECASE,
)
STAT_ABBR_CS_RE = re.compile(r"\b(?:HP|ATK|DEF|CD|DPS)\b")

# Glossary C1-C10 extensions
LUYEN_KHI_PHONG_RE = re.compile(r"luyện\s+khí\s+phòng", re.IGNORECASE)
ARTIFACT_LUYEN_KHI_VI_RE = re.compile(
    r"(?:"
    r"(?:chợ|lò|phường|tiệm|xưởng|thợ|nghề|đài|điện|đường|hội|phố|sạp|quầy|đồ|món|nghệ)\s+luyện\s+khí|"
    r"luyện\s+khí\s+(?:sư|đài|lò|đỉnh|thuật|pháp\s+khí|pháp\s+bảo|linh\s+khí|cổ\s+khí|vũ\s+khí)"
    r")",
    re.IGNORECASE,
)
DAO_ORIGIN_RE = re.compile(r"\bdao\s+origin\b", re.IGNORECASE)
BARE_HV_REALM_EN_RE = re.compile(
    r"\b("
    r"Luyện\s+Khí|Luyen\s+Khi|"
    r"Trúc\s+Cơ|Truc\s+Co|"
    r"Kết\s+Đan|Ket\s+Dan|"
    r"Kim\s+Đan|Kim\s+Dan|"
    r"Nguyên\s+Anh|Nguyen\s+Anh|"
    r"Hóa\s+Thần|Hoá\s+Thần|Hoa\s+Than"
    r")\b",
    re.IGNORECASE,
)
SILVER_CURRENCY_EN_RE = re.compile(
    r"\b(?:"
    r"taels?\s+of\s+silver|"
    r"silver\s+(?:taels?|coins?|ingots?|pieces?|currency|stipend|fee|bribe|fine|pay|payment|debt|bounty|reward|pouches?|notes?|wages?|price|cost)|"
    r"(?:\d+|few|some|several|handful\s+of|pouch\s+of|bag\s+of|purse\s+of|pay(?:s|ing|ed)?|paid|cost(?:s|ing)?|worth|spend(?:s|ing)?|spent|earn(?:s|ed|ing)?|pocket(?:s|ed|ing)?|for|in)\s+(?:a\s+|some\s+|few\s+|several\s+)?silver"
    r")\b",
    re.IGNORECASE,
)
SILVER_CURRENCY_VI_RE = re.compile(
    r"(?<!\w)(?:lạng\s+bạc|bạc\s+nén|nén\s+bạc|đồng\s+bạc|bạc\s+vụn|tiền\s+bạc)(?!\w)",
    re.IGNORECASE,
)

# Modernism & cliché bans (brief #286)
MODERNISM_EN_RE = re.compile(
    r"(?<!\w)("
    r"acid(?:ic|s|-leach\w*)?|"
    r"audit(?:s|ed|ing)?|"
    r"(?:re)?calibrat\w*|"
    r"(?:over|under|high-|low-)?pressur(?:e|es|ed|ing|iz\w*)?|"
    r"checkpoints?|"
    r"pharmac(?:y|ies|ist|ists)|"
    r"whistleblow(?:er|ers|ing)|"
    r"credit\s+lines?|"
    r"censor[\-\s]agents?|"
    r"jade\s+slips?|"
    r"nods?\s+warmly"
    r")(?!\w)",
    re.IGNORECASE,
)
MODERNISM_VI_RE = re.compile(
    r"(?<!\w)("
    r"tụt\s+áp|sụt\s+áp|áp\s+lực|hiệu\s+chuẩn|"
    r"công\s+nghiệp|hóa\s+chất|hoá\s+chất|axit|"
    r"hóa\s+đơn|hoá\s+đơn|về\s+hưu|kiểm\s+toán|tích\s+điện|"
    r"ngọc\s+giản|khẽ\s+gật\s+đầu|cười\s+lạnh|khóe\s+môi|khoé\s+môi"
    r")(?!\w)|"
    r"(?<!\w)van\s+(?!xin\b|lạy\b|nài\b|vỉ\b)",
    re.IGNORECASE,
)

# Craft rubric C4 template openers (advisory WARN)
TEMPLATE_OPENER_VI_RE = re.compile(
    r"^(?:được\s+rèn\s+từ|rèn\s+từ|tương\s+truyền|một\s+môn\s+công\s+pháp|bản\s+công\s+pháp|"
    r"chiêu\s+thức\s+này|pháp\s+khí\s+này|bảo\s+vật\s+này)\b",
    re.IGNORECASE,
)
TEMPLATE_OPENER_EN_RE = re.compile(
    r"^(?:forged\s+from|crafted\s+from|legend\s+says|said\s+to\s+be|a\s+cultivation\s+technique|"
    r"this\s+art|this\s+artifact|passed\s+down\s+from)\b",
    re.IGNORECASE,
)

WORD_RE = re.compile(r"[^\W_]+", re.UNICODE)

STOPWORDS_EN = {
    "the", "and", "for", "that", "with", "from", "this", "into", "over", "under",
    "after", "before", "when", "where", "while", "whose", "which", "their", "they",
    "them", "than", "then", "still", "only", "once", "each", "every", "some", "have",
    "has", "had", "were", "was", "are", "been", "being", "will", "would", "could",
    "should", "about", "through", "between", "against", "without", "within", "along",
    "until", "since", "because", "though", "more", "most", "much", "very", "just",
    "also", "even", "back", "down", "away", "near", "upon", "onto", "your", "ours",
}
STOPWORDS_VI = {
    "của", "và", "các", "những", "một", "trong", "cho", "với", "từ", "đến",
    "tới", "trên", "dưới", "sau", "trước", "khi", "nơi", "mà", "đã", "đang",
    "sẽ", "vẫn", "còn", "chỉ", "không", "chưa", "chẳng", "hay", "hoặc", "nhưng",
    "nên", "vì", "bởi", "theo", "như", "được", "bị", "lại", "rồi", "để",
    "tại", "về", "qua", "ra", "vào", "lên", "xuống", "này", "đó", "kia",
    "ấy", "người", "kẻ", "cả", "mỗi", "từng", "cũng", "đều", "thì", "là",
}


@dataclass
class Issue:
    severity: str  # "ERROR" | "WARN"
    rule: str
    location: str
    message: str

    def format_line(self) -> str:
        return f"[{self.severity}:{self.rule}] {self.location}: {self.message}"


# --- Reference Loaders ----------------------------------------------------------------------------


class LiveLoreRef:
    """Loads canonical live IDs and glossary exemptions from assets/data/."""

    def __init__(self, data_dir: Path = DEFAULT_DATA_DIR) -> None:
        self.data_dir = data_dir
        self.domain_ids: dict[str, set[str]] = {}

        named_doc = self._load("items_named.json")
        self.domain_ids["items_named"] = {
            str(x["id"]) for x in named_doc.get("named", []) if isinstance(x, dict) and x.get("id")
        }

        cp_doc = self._load("items_cong_phap.json")
        self.domain_ids["items_cong_phap"] = {
            str(x["id"]) for x in cp_doc.get("templates", []) if isinstance(x, dict) and x.get("id")
        }

        cl_doc = self._load("combat_library.json")
        arts = cl_doc.get("arts", {})
        self.domain_ids["combat_library"] = (
            {str(k) for k in arts.keys()} if isinstance(arts, dict) else set()
        )

        glossary_path = data_dir / "glossary.json"
        if glossary_path.exists():
            g = json.loads(glossary_path.read_text(encoding="utf-8"))
            self.exemptions: dict[str, list[str]] = (
                g.get("exemptions", {}) if isinstance(g, dict) and isinstance(g.get("exemptions"), dict) else {}
            )
        else:
            self.exemptions = {}

    def _load(self, fname: str) -> dict[str, Any]:
        p = self.data_dir / fname
        if not p.exists():
            return {}
        return json.loads(p.read_text(encoding="utf-8"))

    def total_ids(self) -> int:
        return sum(len(s) for s in self.domain_ids.values())


def load_provenance_index(index_path: Path) -> dict[tuple[str, str], dict[str, str]]:
    """Loads PROVENANCE_INDEX.json (when present) into {(domain, id): {owner, wave}}.

    Supports multiple clean JSON shapes so advisor and merger stay decoupled:
      1. {"entries": [{"id": ..., "domain": ..., "owner": ..., "wave": ...}, ...]}
      2. {"entries": {"<id>": {"domain": ..., "owner": ..., "wave": ...}, ...}}
      3. {"shards": {"@a9-gear-1": {"domain": ..., "pilot": [...], "b1": [...], "b2": [...]} | [...]}}
      4. {"domains": {"items_named": {"<id>": {"owner": ..., "wave": ...}} | [...]}}
    """
    if not index_path.exists():
        return {}
    raw = json.loads(index_path.read_text(encoding="utf-8"))
    if not isinstance(raw, dict):
        return {}

    out: dict[tuple[str, str], dict[str, str]] = {}

    def _record(domain: str, eid: str, owner: str, wave: str = "") -> None:
        if not domain or not eid:
            return
        norm_owner = owner.strip()
        if norm_owner and not norm_owner.startswith("@") and f"@{norm_owner}" in VALID_OWNERS:
            norm_owner = f"@{norm_owner}"
        out[(domain, eid)] = {"owner": norm_owner, "wave": wave.strip()}

    def _infer_domain(rec: dict[str, Any], owner: str, fallback: str = "") -> str:
        dom = str(rec.get("domain", fallback)).strip()
        if dom:
            return dom
        norm_o = owner.strip()
        if norm_o and not norm_o.startswith("@"):
            norm_o = f"@{norm_o}"
        return OWNER_EXPECTED_DOMAIN.get(norm_o, "")

    entries = raw.get("entries")
    if isinstance(entries, list):
        for rec in entries:
            if not isinstance(rec, dict):
                continue
            eid = str(rec.get("id", "")).strip()
            owner = str(rec.get("owner", rec.get("author", rec.get("shard", "")))).strip()
            wave = str(rec.get("wave", rec.get("batch", ""))).strip()
            dom = _infer_domain(rec, owner)
            _record(dom, eid, owner, wave)
    elif isinstance(entries, dict):
        for k, rec in entries.items():
            if not isinstance(rec, dict):
                continue
            eid = str(rec.get("id", k)).strip()
            owner = str(rec.get("owner", rec.get("author", rec.get("shard", "")))).strip()
            wave = str(rec.get("wave", rec.get("batch", ""))).strip()
            dom = _infer_domain(rec, owner)
            _record(dom, eid, owner, wave)

    shards = raw.get("shards")
    if isinstance(shards, dict):
        for s_owner, s_val in shards.items():
            norm_o = str(s_owner).strip()
            if norm_o and not norm_o.startswith("@") and f"@{norm_o}" in VALID_OWNERS:
                norm_o = f"@{norm_o}"
            if isinstance(s_val, dict):
                dom = str(s_val.get("domain", OWNER_EXPECTED_DOMAIN.get(norm_o, ""))).strip()
                if isinstance(s_val.get("ids"), list):
                    for eid in s_val["ids"]:
                        _record(dom, str(eid).strip(), norm_o, "")
                for w in VALID_WAVES:
                    w_list = s_val.get(w) or (s_val.get("waves", {}).get(w) if isinstance(s_val.get("waves"), dict) else None)
                    if isinstance(w_list, list):
                        for item in w_list:
                            eid = str(item.get("id", "") if isinstance(item, dict) else item).strip()
                            _record(dom, eid, norm_o, w)
                if isinstance(s_val.get("entries"), list):
                    for item in s_val["entries"]:
                        if isinstance(item, dict):
                            _record(
                                str(item.get("domain", dom)).strip(),
                                str(item.get("id", "")).strip(),
                                norm_o,
                                str(item.get("wave", item.get("batch", ""))).strip(),
                            )
            elif isinstance(s_val, list):
                dom = OWNER_EXPECTED_DOMAIN.get(norm_o, "")
                for item in s_val:
                    if isinstance(item, dict):
                        _record(
                            str(item.get("domain", dom)).strip(),
                            str(item.get("id", "")).strip(),
                            norm_o,
                            str(item.get("wave", item.get("batch", ""))).strip(),
                        )
                    else:
                        _record(dom, str(item).strip(), norm_o, "")

    domains = raw.get("domains")
    if isinstance(domains, dict):
        for dom_k, d_val in domains.items():
            dom = str(dom_k).strip()
            if isinstance(d_val, dict):
                for eid, rec in d_val.items():
                    if isinstance(rec, dict):
                        owner = str(rec.get("owner", rec.get("author", rec.get("shard", "")))).strip()
                        wave = str(rec.get("wave", rec.get("batch", ""))).strip()
                        _record(dom, str(rec.get("id", eid)).strip(), owner, wave)
            elif isinstance(d_val, list):
                for rec in d_val:
                    if isinstance(rec, dict):
                        owner = str(rec.get("owner", rec.get("author", rec.get("shard", "")))).strip()
                        wave = str(rec.get("wave", rec.get("batch", ""))).strip()
                        _record(dom, str(rec.get("id", "")).strip(), owner, wave)

    return out


# --- Text & Similarity Helpers --------------------------------------------------------------------


def _words(text: str) -> list[str]:
    return [w.lower() for w in WORD_RE.findall(unicodedata.normalize("NFC", text))]


def _three_word_opener(text: str) -> str:
    ws = _words(text)
    if len(ws) < 3:
        return ""
    return " ".join(ws[:3])


def _content_tokens(text: str, lang: str) -> set[str]:
    stops = STOPWORDS_VI if lang == "vi" else STOPWORDS_EN
    return {w for w in _words(text) if len(w) >= 2 and w not in stops}


def _jaccard(a: set[str], b: set[str]) -> float:
    if not a or not b:
        return 0.0
    inter = len(a & b)
    if inter == 0:
        return 0.0
    return inter / float(len(a | b))


def _opener_limit(n_entries: int) -> int:
    # "< 5 occurrences per 150 entries" -> max 4 for <= 150 entries; scaled smoothly above 150.
    return max(4, (n_entries * 4) // 150)


# --- Per-Text Hygiene & Policy Checks -------------------------------------------------------------


def _check_lore_text(
    text: str,
    lang: str,
    loc: str,
    exemptions: dict[str, list[str]],
    issues: list[Issue],
) -> None:
    if text != text.strip():
        issues.append(Issue("ERROR", "WHITESPACE_TRIM", loc, "Leading or trailing whitespace forbidden."))
    if CONTROL_WS_RE.search(text):
        issues.append(Issue("ERROR", "CONTROL_CHAR", loc, "Newline or tab character forbidden inside single-line lore."))
    if unicodedata.normalize("NFC", text) != text:
        issues.append(Issue("ERROR", "NON_NFC", loc, "Text is not UTF-8 NFC normalized."))

    length = len(text)
    if length < MIN_LORE_LEN or length > MAX_LORE_LEN:
        issues.append(
            Issue(
                "ERROR",
                "LENGTH_BOUNDS",
                loc,
                f"Length {length} outside [{MIN_LORE_LEN}, {MAX_LORE_LEN}].",
            )
        )

    m_hanzi = HANZI_RE.search(text)
    if m_hanzi:
        issues.append(Issue("ERROR", "HANZI", loc, f"CJK/Hanzi character {m_hanzi.group(0)!r} forbidden in lore."))

    m_printf = PRINTF_RE.search(text)
    if m_printf:
        issues.append(Issue("ERROR", "PRINTF", loc, f"Printf specifier {m_printf.group(0)!r} forbidden."))

    if EXCLAMATION_RE.search(text):
        issues.append(Issue("ERROR", "EXCLAMATION", loc, "Exclamation mark '!' forbidden in lore prose."))

    m_tok = TOKEN_BRACE_RE.search(text)
    if m_tok:
        issues.append(Issue("ERROR", "TOKEN_PLACEHOLDER", loc, f"Brace token {m_tok.group(0)!r} forbidden in plain lore."))

    # Stat-parroting checks
    m_pct = STAT_PCT_RE.search(text)
    if m_pct:
        issues.append(Issue("ERROR", "STAT_PARROT", loc, f"Signed percentage stat {m_pct.group(0)!r} forbidden in lore."))
    if lang == "vi":
        m_vpct = STAT_VI_PCT_RE.search(text)
        if m_vpct:
            issues.append(Issue("ERROR", "STAT_PARROT", loc, f"Vietnamese stat percentage {m_vpct.group(0)!r} forbidden in lore."))
    m_skw = STAT_KEYWORD_CI_RE.search(text)
    if m_skw:
        issues.append(Issue("ERROR", "STAT_PARROT", loc, f"Stat/mechanics term {m_skw.group(0)!r} forbidden in lore."))
    m_sabbr = STAT_ABBR_CS_RE.search(text)
    if m_sabbr:
        issues.append(Issue("ERROR", "STAT_PARROT", loc, f"Stat abbreviation {m_sabbr.group(0)!r} forbidden in lore."))

    # Glossary C1-C10 via lint_glossary SSOT
    for gv in lint_glossary.check_text_rules(text, loc, exemptions, key=loc, check_c6_c8=True):
        issues.append(Issue("ERROR", f"GLOSSARY_{gv.rule}", loc, f"{gv.message} ({gv.snippet!r})"))

    # Extended C1 VI (chợ luyện khí, lò luyện khí, luyện khí sư, ...) & Dao Origin
    if lang == "vi":
        c1_clean = LUYEN_KHI_PHONG_RE.sub(" ", text)
        m_c1vi = ARTIFACT_LUYEN_KHI_VI_RE.search(c1_clean)
        if m_c1vi:
            issues.append(
                Issue(
                    "ERROR",
                    "GLOSSARY_C1",
                    loc,
                    f"Artifact-refining 'luyện khí' phrase {m_c1vi.group(0)!r} forbidden (use Luyện Bảo / Khí Đạo).",
                )
            )
        m_sil_vi = SILVER_CURRENCY_VI_RE.search(text)
        if m_sil_vi:
            issues.append(
                Issue(
                    "ERROR",
                    "CURRENCY_SILVER",
                    loc,
                    f"Silver currency {m_sil_vi.group(0)!r} forbidden (currency is linh thạch).",
                )
            )
        m_mod_vi = MODERNISM_VI_RE.search(text)
        if m_mod_vi:
            issues.append(
                Issue(
                    "ERROR",
                    "MODERNISM_CLICHE",
                    loc,
                    f"Banned VI modernism/cliché {m_mod_vi.group(0).strip()!r}.",
                )
            )
        m_top_vi = TEMPLATE_OPENER_VI_RE.search(text)
        if m_top_vi:
            issues.append(
                Issue(
                    "WARN",
                    "TEMPLATE_OPENER",
                    loc,
                    f"Craft C4 banned VI template opener {m_top_vi.group(0)!r}.",
                )
            )
    else:
        m_do = DAO_ORIGIN_RE.search(text)
        if m_do:
            issues.append(Issue("ERROR", "GLOSSARY_C4", loc, "Forbidden 'Dao Origin' (use 'Dao Source')."))
        m_hv = BARE_HV_REALM_EN_RE.search(text)
        if m_hv:
            issues.append(
                Issue(
                    "ERROR",
                    "BARE_HV_REALM_EN",
                    loc,
                    f"Bare Hán-Việt realm {m_hv.group(0)!r} forbidden in lore_en (use canonical English realm name).",
                )
            )
        m_sil_en = SILVER_CURRENCY_EN_RE.search(text)
        if m_sil_en:
            issues.append(
                Issue(
                    "ERROR",
                    "CURRENCY_SILVER",
                    loc,
                    f"Silver currency phrase {m_sil_en.group(0)!r} forbidden (currency is spirit stones).",
                )
            )
        m_mod_en = MODERNISM_EN_RE.search(text)
        if m_mod_en:
            issues.append(
                Issue(
                    "ERROR",
                    "MODERNISM_CLICHE",
                    loc,
                    f"Banned EN modernism/cliché {m_mod_en.group(0)!r}.",
                )
            )
        m_top_en = TEMPLATE_OPENER_EN_RE.search(text)
        if m_top_en:
            issues.append(
                Issue(
                    "WARN",
                    "TEMPLATE_OPENER",
                    loc,
                    f"Craft C4 banned EN template opener {m_top_en.group(0)!r}.",
                )
            )


# --- Pack & Cross-Pack Validation -----------------------------------------------------------------


def validate_packs(
    pack_paths: list[Path],
    ref: LiveLoreRef,
    index_map: dict[tuple[str, str], dict[str, str]],
    *,
    require_coverage: bool = False,
    wave_filter: str | None = None,
) -> dict[str, Any]:
    issues: list[Issue] = []
    seen_global: dict[tuple[str, str], str] = {}
    all_records: list[dict[str, Any]] = []
    pack_summaries: list[dict[str, Any]] = []

    if not pack_paths:
        issues.append(Issue("ERROR", "NO_PACKS", "staging", "No staging pack files matched."))

    for ppath in pack_paths:
        pname = ppath.name
        try:
            raw_text = ppath.read_text(encoding="utf-8")
        except Exception as exc:
            issues.append(Issue("ERROR", "READ_ERROR", pname, f"Failed to read UTF-8 file: {exc}"))
            continue
        if raw_text.startswith("\ufeff"):
            issues.append(Issue("ERROR", "UTF8_BOM", pname, "UTF-8 BOM forbidden."))
            raw_text = raw_text.lstrip("\ufeff")
        if "\r" in raw_text:
            issues.append(Issue("ERROR", "CRLF", pname, "CRLF line endings forbidden; use LF ('\\n')."))
        if unicodedata.normalize("NFC", raw_text) != raw_text:
            issues.append(Issue("ERROR", "NON_NFC_FILE", pname, "File contains non-NFC Unicode sequences."))

        try:
            doc = json.loads(raw_text)
        except Exception as exc:
            issues.append(Issue("ERROR", "JSON_PARSE", pname, f"Invalid JSON: {exc}"))
            continue

        if not isinstance(doc, dict):
            issues.append(Issue("ERROR", "SCHEMA_TOP", pname, "Top-level JSON value must be an object."))
            continue

        missing_top = sorted(VALID_TOP_KEYS - set(doc.keys()))
        extra_top = sorted(set(doc.keys()) - VALID_TOP_KEYS)
        if missing_top:
            issues.append(Issue("ERROR", "SCHEMA_TOP_MISSING", pname, f"Missing required top-level keys: {missing_top}"))
        if extra_top:
            issues.append(Issue("ERROR", "SCHEMA_TOP_EXTRA", pname, f"Unknown top-level keys: {extra_top}"))

        sv = doc.get("schema_version")
        if not isinstance(sv, int) or isinstance(sv, bool) or sv != 1:
            issues.append(Issue("ERROR", "SCHEMA_VERSION", pname, f"schema_version must be integer 1 (got {sv!r})."))

        pack_id = str(doc.get("pack_id", "")).strip()
        if not pack_id:
            issues.append(Issue("ERROR", "PACK_ID", pname, "Missing non-empty pack_id."))
        elif pack_id != ppath.stem:
            issues.append(
                Issue("ERROR", "PACK_ID_MISMATCH", pname, f"pack_id {pack_id!r} must match filename stem {ppath.stem!r}.")
            )

        owner = str(doc.get("owner", "")).strip()
        if owner not in VALID_OWNERS:
            issues.append(Issue("ERROR", "INVALID_OWNER", pname, f"Invalid owner {owner!r}; expected one of {list(VALID_OWNERS)}."))

        domain = str(doc.get("domain", "")).strip()
        if domain not in VALID_DOMAINS:
            issues.append(Issue("ERROR", "INVALID_DOMAIN", pname, f"Invalid domain {domain!r}; expected one of {list(VALID_DOMAINS)}."))
        elif owner in OWNER_EXPECTED_DOMAIN and OWNER_EXPECTED_DOMAIN[owner] != domain:
            issues.append(
                Issue(
                    "ERROR",
                    "OWNER_DOMAIN_MISMATCH",
                    pname,
                    f"Owner {owner} owns domain {OWNER_EXPECTED_DOMAIN[owner]!r}, not {domain!r}.",
                )
            )

        wave = str(doc.get("wave", "")).strip()
        if wave not in VALID_WAVES:
            issues.append(Issue("ERROR", "INVALID_WAVE", pname, f"Invalid wave {wave!r}; expected one of {list(VALID_WAVES)}."))
        elif wave_filter and wave != wave_filter:
            issues.append(
                Issue("ERROR", "WAVE_MISMATCH", pname, f"Pack wave {wave!r} does not match requested --wave {wave_filter!r}.")
            )

        entries = doc.get("entries")
        if not isinstance(entries, list) or len(entries) == 0:
            issues.append(Issue("ERROR", "EMPTY_ENTRIES", pname, "entries must be a non-empty JSON array."))
            continue

        valid_ids_for_domain = ref.domain_ids.get(domain, set())
        seen_in_pack: set[str] = set()
        angle_counts: Counter[str] = Counter()
        opener_vi: dict[str, list[str]] = defaultdict(list)
        opener_en: dict[str, list[str]] = defaultdict(list)
        pack_tok_vi: list[tuple[str, set[str]]] = []
        pack_tok_en: list[tuple[str, set[str]]] = []

        for idx, raw_e in enumerate(entries):
            eloc = f"{pname}:entries[{idx}]"
            if not isinstance(raw_e, dict):
                issues.append(Issue("ERROR", "ENTRY_TYPE", eloc, "Entry must be a JSON object."))
                continue
            missing_ek = sorted(VALID_ENTRY_KEYS - set(raw_e.keys()))
            extra_ek = sorted(set(raw_e.keys()) - VALID_ENTRY_KEYS)
            if missing_ek:
                issues.append(Issue("ERROR", "ENTRY_MISSING_KEYS", eloc, f"Missing entry keys: {missing_ek}"))
                continue
            if extra_ek:
                issues.append(Issue("ERROR", "ENTRY_EXTRA_KEYS", eloc, f"Unknown entry keys: {extra_ek}"))

            eid = raw_e.get("id")
            angle = raw_e.get("angle")
            lore_vi = raw_e.get("lore_vi")
            lore_en = raw_e.get("lore_en")

            if not isinstance(eid, str) or not eid.strip() or eid != eid.strip():
                issues.append(Issue("ERROR", "INVALID_ID", eloc, f"Entry id must be a non-empty trimmed string (got {eid!r})."))
                continue
            eloc = f"{pname}:{eid}"

            if domain in VALID_DOMAINS and eid not in valid_ids_for_domain:
                issues.append(
                    Issue("ERROR", "UNKNOWN_LIVE_ID", eloc, f"ID {eid!r} does not exist in live assets/data/{domain}.json.")
                )

            if eid in seen_in_pack:
                issues.append(Issue("ERROR", "DUPLICATE_ID_PACK", eloc, f"Duplicate ID {eid!r} inside pack {pname}."))
            else:
                seen_in_pack.add(eid)

            gkey = (domain, eid)
            if gkey in seen_global:
                issues.append(
                    Issue(
                        "ERROR",
                        "DUPLICATE_ID_CROSS_PACK",
                        eloc,
                        f"ID {eid!r} in domain {domain!r} already claimed by {seen_global[gkey]}.",
                    )
                )
            else:
                seen_global[gkey] = pname

            # Shard ownership check against PROVENANCE_INDEX.json
            if index_map:
                idx_rec = index_map.get(gkey)
                if idx_rec is None:
                    issues.append(
                        Issue(
                            "ERROR",
                            "FOREIGN_INDEX_ID",
                            eloc,
                            f"ID ({domain}, {eid}) is not listed in PROVENANCE_INDEX.json.",
                        )
                    )
                else:
                    exp_owner = idx_rec.get("owner", "")
                    exp_wave = idx_rec.get("wave", "")
                    if exp_owner and owner and exp_owner != owner:
                        issues.append(
                            Issue(
                                "ERROR",
                                "FOREIGN_SHARD_OWNER",
                                eloc,
                                f"ID {eid!r} belongs to {exp_owner}, not pack owner {owner}.",
                            )
                        )
                    if exp_wave and wave and exp_wave != wave:
                        issues.append(
                            Issue(
                                "ERROR",
                                "FOREIGN_SHARD_WAVE",
                                eloc,
                                f"ID {eid!r} is scheduled for wave {exp_wave!r}, not {wave!r}.",
                            )
                        )

            if not isinstance(angle, str) or angle not in VALID_ANGLES:
                issues.append(
                    Issue("ERROR", "INVALID_ANGLE", eloc, f"Invalid angle {angle!r}; expected one of {list(VALID_ANGLES)}.")
                )
            else:
                angle_counts[angle] += 1

            if not isinstance(lore_vi, str) or not isinstance(lore_en, str):
                issues.append(Issue("ERROR", "LORE_TYPE", eloc, "lore_vi and lore_en must be strings."))
                continue

            if lore_vi.strip() == lore_en.strip():
                issues.append(Issue("ERROR", "VI_EQ_EN", eloc, "lore_vi and lore_en must not be identical."))

            _check_lore_text(lore_vi, "vi", f"{eloc}.lore_vi", ref.exemptions, issues)
            _check_lore_text(lore_en, "en", f"{eloc}.lore_en", ref.exemptions, issues)

            op_v = _three_word_opener(lore_vi)
            op_e = _three_word_opener(lore_en)
            if op_v:
                opener_vi[op_v].append(eid)
            if op_e:
                opener_en[op_e].append(eid)

            tv = _content_tokens(lore_vi, "vi")
            te = _content_tokens(lore_en, "en")
            pack_tok_vi.append((eid, tv))
            pack_tok_en.append((eid, te))

            all_records.append(
                {
                    "pack": pname,
                    "domain": domain,
                    "owner": owner,
                    "wave": wave,
                    "id": eid,
                    "tok_vi": tv,
                    "tok_en": te,
                }
            )

        # Angle distribution check per pack
        n_valid_entries = len(entries)
        if n_valid_entries >= MIN_ANGLES_PER_PACK:
            used_angles = len(angle_counts)
            if used_angles < MIN_ANGLES_PER_PACK:
                issues.append(
                    Issue(
                        "ERROR",
                        "ANGLE_DIVERSITY",
                        pname,
                        f"Only {used_angles}/7 angles used in pack (minimum {MIN_ANGLES_PER_PACK} required): {dict(angle_counts)}.",
                    )
                )
        if n_valid_entries >= 10:
            for ang, cnt in sorted(angle_counts.items()):
                share = cnt / float(n_valid_entries)
                if share > MAX_SINGLE_ANGLE_SHARE + 1e-9:
                    issues.append(
                        Issue(
                            "ERROR",
                            "ANGLE_CAP",
                            pname,
                            f"Angle {ang!r} accounts for {cnt}/{n_valid_entries} ({share*100:.1f}% > 35.0% cap).",
                        )
                    )

        # 3-word opener diversity cap per pack
        op_limit = _opener_limit(n_valid_entries)
        for lang_lbl, op_map in (("vi", opener_vi), ("en", opener_en)):
            for op, eids in sorted(op_map.items()):
                if len(eids) > op_limit:
                    issues.append(
                        Issue(
                            "ERROR",
                            "OPENER_CAP",
                            f"{pname} ({lang_lbl})",
                            f"3-word opener {op!r} appears {len(eids)} times (cap <= {op_limit} for {n_valid_entries} entries): {eids[:6]}",
                        )
                    )
                elif wave == "pilot" and len(eids) >= 2:
                    issues.append(
                        Issue(
                            "WARN",
                            "PILOT_OPENER_REPEAT",
                            f"{pname} ({lang_lbl})",
                            f"Craft C4 pilot advisory: 3-word opener {op!r} repeats {len(eids)} times: {eids[:4]}",
                        )
                    )

        # Within-pack pairwise Jaccard (< 0.60)
        for lang_lbl, tok_list in (("vi", pack_tok_vi), ("en", pack_tok_en)):
            n_t = len(tok_list)
            for i in range(n_t):
                id_a, set_a = tok_list[i]
                if not set_a:
                    continue
                for j in range(i + 1, n_t):
                    id_b, set_b = tok_list[j]
                    sim = _jaccard(set_a, set_b)
                    if sim >= WITHIN_PACK_JACCARD_LIMIT - 1e-9:
                        issues.append(
                            Issue(
                                "ERROR",
                                "SNOWCLONE_WITHIN_PACK",
                                f"{pname} ({lang_lbl})",
                                f"Pair ({id_a}, {id_b}) token Jaccard={sim:.3f} >= {WITHIN_PACK_JACCARD_LIMIT:.2f}.",
                            )
                        )

        pack_summaries.append(
            {
                "pack": pname,
                "pack_id": pack_id,
                "owner": owner,
                "domain": domain,
                "wave": wave,
                "entries": len(entries),
                "angles": dict(sorted(angle_counts.items())),
            }
        )

    # Cross-pack Jaccard (< 0.65) via inverted index (fast for 1,569+ entries)
    if len(pack_paths) >= 2 and len(all_records) >= 2:
        for lang_lbl, tok_key in (("vi", "tok_vi"), ("en", "tok_en")):
            inv: dict[str, list[int]] = defaultdict(list)
            for idx, rec in enumerate(all_records):
                for t in rec[tok_key]:
                    inv[t].append(idx)
            shared_counts: dict[tuple[int, int], int] = defaultdict(int)
            for idxs in inv.values():
                if len(idxs) < 2 or len(idxs) > 400:
                    continue
                m_len = len(idxs)
                for a_pos in range(m_len):
                    ia = idxs[a_pos]
                    pa = all_records[ia]["pack"]
                    for b_pos in range(a_pos + 1, m_len):
                        ib = idxs[b_pos]
                        if pa == all_records[ib]["pack"]:
                            continue
                        pair = (ia, ib) if ia < ib else (ib, ia)
                        shared_counts[pair] += 1
            for (ia, ib), sh_cnt in shared_counts.items():
                if sh_cnt < 2:
                    continue
                ra = all_records[ia]
                rb = all_records[ib]
                sim = _jaccard(ra[tok_key], rb[tok_key])
                if sim >= CROSS_PACK_JACCARD_LIMIT - 1e-9:
                    issues.append(
                        Issue(
                            "ERROR",
                            "SNOWCLONE_CROSS_PACK",
                            f"cross-pack ({lang_lbl})",
                            f"Pair ({ra['pack']}:{ra['id']}, {rb['pack']}:{rb['id']}) token Jaccard={sim:.3f} >= {CROSS_PACK_JACCARD_LIMIT:.2f}.",
                        )
                    )

    # Full coverage check on --all
    coverage_report: dict[str, Any] = {}
    if require_coverage:
        if wave_filter and index_map:
            expected_keys = {k for k, v in index_map.items() if v.get("wave") == wave_filter}
            if expected_keys:
                missing_keys = sorted(expected_keys - set(seen_global.keys()))
                coverage_report = {
                    "mode": f"wave:{wave_filter}",
                    "expected": len(expected_keys),
                    "covered": len(expected_keys) - len(missing_keys),
                    "missing_count": len(missing_keys),
                }
                for dom, mid in missing_keys[:20]:
                    issues.append(
                        Issue("ERROR", "MISSING_WAVE_ID", f"{dom}:{mid}", f"Missing wave {wave_filter!r} ID {mid!r} in domain {dom!r}.")
                    )
                if len(missing_keys) > 20:
                    issues.append(
                        Issue("ERROR", "MISSING_WAVE_ID", f"wave:{wave_filter}", f"... and {len(missing_keys) - 20} more missing wave IDs.")
                    )
        elif not wave_filter:
            expected_all: set[tuple[str, str]] = {
                (dom, eid) for dom, idset in ref.domain_ids.items() for eid in idset
            }
            missing_all = sorted(expected_all - set(seen_global.keys()))
            coverage_report = {
                "mode": "all_live",
                "expected": len(expected_all),
                "covered": len(expected_all) - len(missing_all),
                "missing_count": len(missing_all),
            }
            for dom, mid in missing_all[:25]:
                issues.append(
                    Issue("ERROR", "MISSING_LIVE_ID", f"{dom}:{mid}", f"Live ID {mid!r} in {dom}.json has no provenance lore entry.")
                )
            if len(missing_all) > 25:
                issues.append(
                    Issue("ERROR", "MISSING_LIVE_ID", "all", f"... and {len(missing_all) - 25} more uncovered live IDs.")
                )

    errors = [x for x in issues if x.severity == "ERROR"]
    warns = [x for x in issues if x.severity == "WARN"]
    return {
        "ok": len(errors) == 0,
        "packs_checked": len(pack_paths),
        "entries_checked": len(all_records),
        "unique_ids_checked": len(seen_global),
        "live_total_ids": ref.total_ids(),
        "index_loaded": bool(index_map),
        "coverage": coverage_report,
        "error_count": len(errors),
        "warn_count": len(warns),
        "packs": pack_summaries,
        "issues": [asdict(x) for x in issues],
    }


def discover_packs(staging_dir: Path, wave_filter: str | None = None) -> list[Path]:
    if not staging_dir.exists():
        return []
    found = sorted(staging_dir.glob("pack_act9_*.json"))
    if not wave_filter:
        return found
    filtered: list[Path] = []
    for p in found:
        if p.stem.endswith(f"_{wave_filter}"):
            filtered.append(p)
            continue
        try:
            doc = json.loads(p.read_text(encoding="utf-8"))
            if isinstance(doc, dict) and doc.get("wave") == wave_filter:
                filtered.append(p)
        except Exception:
            pass
    return filtered


# --- Self-Test Suite ------------------------------------------------------------------------------


def _make_clean_entry(eid: str, angle: str, idx: int) -> dict[str, str]:
    # Distinct vocabulary per idx so clean fixture has zero opener/Jaccard collisions.
    vi_subjects = [
        "Thợ rèn già ở bến sông Bắc",
        "Chưởng khố ngoại môn đời thứ ba",
        "Người chèo đò mù vùng đầm lau",
        "Bà bán muối chợ phiên cuối năm",
        "Đệ tử tạp dịch từng gác lầu chuông",
        "Kẻ khắc bia đá sườn núi sương",
        "Lão thầy thuốc hẻm phố cũ",
        "Người thợ mộc đóng quan tài gỗ trầm",
        "Sư huynh bị đuổi khỏi sơn môn",
        "Phu mỏ than đá miền bắc biên",
        "Kẻ vá lưới đánh cá cửa biển",
        "Học trò chép sổ thuế trấn nhỏ",
    ]
    vi_tails = [
        "từng khắc dấu móng tay dưới cán gỗ lim để nhận hàng lúc trời tối.",
        "giấu mảnh giấy vàng trong khe vỏ bọc sau mùa lụt lớn năm ấy.",
        "trả lại xưởng cũ vì mỗi lần chạm vào đều nghe mùi tro củi ướt.",
        "đem đổi lấy ba đấu gạo tẻ rồi bỏ quên ở góc kho ẩm mốc.",
        "cắt ngắn dây tua đi nửa tấc cho khỏi vướng tay áo khi bước qua cửa.",
        "dán thêm miếng sáp ong đen lên vết nứt dọc sống lưng đồ vật.",
        "nhắc người đến sau phải hơ qua khói ngải trước đêm sương xuống.",
        "ghi riêng một dòng mực son bên lề sổ tịch thu cuối tháng chạp.",
        "đập méo góc khuyên đồng để kẻ trộm ngoài chợ không dám nhận vơ.",
        "chỉ dùng lúc trời nổi gió bấc vì mùi nhựa thông nồng làm cay mắt.",
        "để lại ba vết khứa mảnh trên vành đá trước khi rời khỏi trấn cổ.",
        "gói kỹ bằng lá chuối khô suốt bảy mùa mưa mà không hề hoen gỉ.",
    ]
    en_subjects = [
        "An old riverbank smith in North Crossing",
        "The third-generation outer-court quartermaster",
        "A blind reed-marsh ferryman",
        "A year-end market salt-peddler",
        "A bell-tower sweeping novice",
        "A misty-ridge gravestone carver",
        "An alley-end herbalist",
        "A cedar coffin-maker",
        "An expelled senior disciple",
        "A northern border coal-digger",
        "An estuary net-mender",
        "A small-town tax-ledger clerk",
    ]
    en_tails = [
        "notched the ironwood grip with a thumbnail to tell it apart in the dark.",
        "tucked a yellow paper slip inside the lining after that autumn flood.",
        "returned it to the workshop because handling it smelled of damp woodsmoke.",
        "traded it away for three measures of coarse rice and left it in a damp bin.",
        "trimmed half an inch off the tassel so it stopped catching on doorways.",
        "pressed dark beeswax into the hairline crack running along its spine.",
        "warned newcomers to warm it over mugwort smoke before frost settled.",
        "entered a single vermilion margin note in the winter confiscation roll.",
        "dented the brass ring on purpose so street thieves could not pass it off.",
        "kept it wrapped unless north winds blew, as pine resin stung the eyes.",
        "scratched three faint tally marks on the rim before leaving the old town.",
        "kept it rolled in dried plantain leaves through seven monsoons without rust.",
    ]
    k = idx % len(vi_subjects)
    m = (idx * 5 + 1) % len(vi_tails)
    return {
        "id": eid,
        "angle": angle,
        "lore_vi": f"{vi_subjects[k]} số {idx + 1} {vi_tails[m]}",
        "lore_en": f"{en_subjects[k]} batch {idx + 1} {en_tails[m]}",
    }


def _write_pack(path: Path, doc: dict[str, Any]) -> None:
    raw = unicodedata.normalize("NFC", json.dumps(doc, ensure_ascii=False, indent=2) + "\n")
    path.write_text(raw, encoding="utf-8", newline="\n")


def run_self_test(data_dir: Path = DEFAULT_DATA_DIR) -> int:
    ref = LiveLoreRef(data_dir)
    assert ref.total_ids() == 1569, f"Expected 1,569 live IDs, got {ref.total_ids()}"
    assert len(ref.domain_ids["items_named"]) == 666
    assert len(ref.domain_ids["items_cong_phap"]) == 269
    assert len(ref.domain_ids["combat_library"]) == 634

    named_ids = sorted(ref.domain_ids["items_named"])
    cp_ids = sorted(ref.domain_ids["items_cong_phap"])
    art_ids = sorted(ref.domain_ids["combat_library"])

    with tempfile.TemporaryDirectory(prefix="act9_check_selftest_") as td:
        tdir = Path(td)

        # 1. Clean passing pack (10 entries, 7 angles, clean index)
        clean_entries = [_make_clean_entry(named_ids[i], VALID_ANGLES[i % 7], i) for i in range(10)]
        p_clean = tdir / "pack_act9_gear1_pilot.json"
        _write_pack(
            p_clean,
            {
                "schema_version": 1,
                "pack_id": "pack_act9_gear1_pilot",
                "owner": "@a9-gear-1",
                "domain": "items_named",
                "wave": "pilot",
                "entries": clean_entries,
            },
        )
        idx_map = {
            ("items_named", named_ids[i]): {"owner": "@a9-gear-1", "wave": "pilot"}
            for i in range(10)
        }
        rep_clean = validate_packs([p_clean], ref, idx_map, require_coverage=True, wave_filter="pilot")
        assert rep_clean["ok"], f"Clean pack failed: {rep_clean['issues']}"

        # Helper to run a single mutated entry and assert expected error rule
        def _expect_rule(mut_fn, expected_rule: str, label: str, extra_index: dict | None = None) -> None:
            entries = [_make_clean_entry(named_ids[i], VALID_ANGLES[i % 7], i) for i in range(10)]
            doc = {
                "schema_version": 1,
                "pack_id": "pack_act9_gear1_pilot",
                "owner": "@a9-gear-1",
                "domain": "items_named",
                "wave": "pilot",
                "entries": entries,
            }
            mut_fn(doc)
            p_mut = tdir / f"{doc['pack_id']}.json"
            _write_pack(p_mut, doc)
            rep = validate_packs([p_mut], ref, extra_index if extra_index is not None else idx_map)
            rules = {x["rule"] for x in rep["issues"] if x["severity"] == "ERROR"}
            assert not rep["ok"] and expected_rule in rules, (
                f"[{label}] Expected ERROR {expected_rule}, got ok={rep['ok']} rules={sorted(rules)}"
            )

        # 2. Negative checks covering EVERY brief rule
        _expect_rule(lambda d: d["entries"][0].update({"id": "nonexistent-artifact-id"}), "UNKNOWN_LIVE_ID", "unknown_id", extra_index={})
        _expect_rule(lambda d: d["entries"][1].update({"id": d["entries"][0]["id"]}), "DUPLICATE_ID_PACK", "dup_in_pack")
        _expect_rule(
            lambda d: d["entries"][0].update({"id": named_ids[11]}),
            "FOREIGN_SHARD_OWNER",
            "foreign_owner",
            extra_index={**idx_map, ("items_named", named_ids[11]): {"owner": "@a9-gear-2", "wave": "pilot"}},
        )
        _expect_rule(lambda d: d["entries"][0].update({"lore_vi": "Quá ngắn."}), "LENGTH_BOUNDS", "short_vi")
        _expect_rule(lambda d: d["entries"][0].update({"lore_en": "A" * 265}), "LENGTH_BOUNDS", "long_en")
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_vi": d["entries"][0]["lore_en"]}),
            "VI_EQ_EN",
            "vi_eq_en",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_vi": d["entries"][0]["lore_vi"] + " 劍"}),
            "HANZI",
            "hanzi",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_en": d["entries"][0]["lore_en"] + " %s"}),
            "PRINTF",
            "printf",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_en": d["entries"][0]["lore_en"][:-1] + "!"}),
            "EXCLAMATION",
            "exclamation",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_en": d["entries"][0]["lore_en"] + " {player}"}),
            "TOKEN_PLACEHOLDER",
            "token",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_en": d["entries"][0]["lore_en"] + " Grants +12% evade."}),
            "STAT_PARROT",
            "stat_pct",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_en": d["entries"][0]["lore_en"] + " Short cooldown."}),
            "STAT_PARROT",
            "stat_cooldown",
        )
        # Glossary C1-C10 + realms + silver
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_vi": "Mua lại từ sạp chợ luyện khí ven sông vào năm đói kém trước hội mùa thu."}),
            "GLOSSARY_C1",
            "c1_cho_luyen_khi",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_vi": "Từng theo một trưởng lão Kim Đan qua ba mùa tuyết biên ải phía bắc."}),
            "GLOSSARY_C2",
            "c2_kim_dan",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_vi": "Mỗi khi thúc khí sẽ làm Đan Điền nóng rát suốt nửa canh giờ sau đó."}),
            "GLOSSARY_C4",
            "c4_dan_dien",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_en": "Pulled out of a flooded secret realm after the ferry truce collapsed."}),
            "GLOSSARY_C5",
            "c5_secret_realm",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_en": "Carried by a Kết Đan elder across three frozen passes near the border."}),
            "BARE_HV_REALM_EN",
            "bare_hv_realm_en",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_en": "Pawned at the riverside quay for twelve taels of silver during a famine."}),
            "CURRENCY_SILVER",
            "silver_currency_en",
        )
        _expect_rule(
            lambda d: d["entries"][0].update({"lore_vi": "Bị đem cầm ở bến đò lấy ba lạng bạc trong năm mất mùa gió bấc."}),
            "CURRENCY_SILVER",
            "silver_currency_vi",
        )

        # Modernisms & clichés (spot-check every group from brief #286)
        for phrase_en in (
            "etched with acid in a dark cellar before dawn.",
            "inspected while auditing relics for the second seat.",
            "carefully calibrated by a sect clerk in autumn.",
            "cracked under sudden pressure inside the kiln.",
            "confiscated at a border checkpoint during winter.",
            "bought from a roadside pharmacy near the pier.",
            "leaked by an outer-court whistleblower in anger.",
            "pledged against a merchant credit line after harvest.",
            "sealed by a censor-agent from the northern hall.",
            "copied onto a cracked jade slip by torchlight.",
        ):
            _expect_rule(
                lambda d, ph=phrase_en: d["entries"][0].update({"lore_en": "Old iron piece " + ph}),
                "MODERNISM_CLICHE",
                f"mod_en:{phrase_en[:16]}",
            )

        for phrase_vi in (
            "Mỗi lần rót khí vào là lò bị tụt áp giữa chừng không rõ nguyên do.",
            "Nồi luyện bị sụt áp ngay đêm mưa gió làm méo cả vành đồng cũ.",
            "Gánh chịu áp lực nặng nề suốt ba mùa đông ở sơn môn phía bắc.",
            "Luyện theo lối công nghiệp nên mặt thép lạnh trơ không còn vân búa.",
            "Ngâm qua thứ hóa chất cay mắt để giữ màu mực không phai dưới mưa.",
            "Rửa lưỡi bằng axit loãng khiến sống kiếm mờ đục thành vệt xám tro.",
            "Kèm theo tờ hóa đơn cũ nhòe mực ghi ngày cầm cố ngoài bến chợ.",
            "Chủ cũ đem cất kho sau ngày về hưu khỏi chức chưởng khố ngoại môn.",
            "Bị sổ sách kiểm toán lật ra vết sửa mực từ bảy năm trước đại loạn.",
            "Bọc thêm lớp đồng tích điện dọc sống lưng để xua sương muối đêm.",
            "Thợ rèn lắp thêm van đồng nhỏ bên hông bầu lò cho dễ xả hơi nóng.",
            "Chép vội lên mảnh ngọc giản sứt góc rồi giấu dưới bậc thềm đá cũ.",
            "Lão sư huynh chỉ khẽ gật đầu rồi ném thanh kiếm mẻ vào sọt sắt vụn.",
            "Kẻ thắng trận cười lạnh một tiếng rồi bẻ gãy nửa chuôi gỗ mun kia.",
            "Gã nhếch khóe môi giữ lại mảnh giáp cháy như một món nợ chưa đòi.",
        ):
            _expect_rule(
                lambda d, ph=phrase_vi: d["entries"][0].update({"lore_vi": ph}),
                "MODERNISM_CLICHE",
                f"mod_vi:{phrase_vi[:18]}",
            )

        # Verify exempt phrases do NOT false-positive (luyện khí phòng, van xin, silver-inlaid)
        p_exempt = tdir / "pack_act9_gear1_pilot.json"
        ex_entries = [_make_clean_entry(named_ids[i], VALID_ANGLES[i % 7], i) for i in range(10)]
        ex_entries[0]["lore_vi"] = "Món đồ này vốn treo ở góc luyện khí phòng, từng có kẻ van xin chuộc lại."
        ex_entries[0]["lore_en"] = "Hung by the refining-hall rafter with silver-inlaid wire along its worn leather collar."
        _write_pack(
            p_exempt,
            {
                "schema_version": 1,
                "pack_id": "pack_act9_gear1_pilot",
                "owner": "@a9-gear-1",
                "domain": "items_named",
                "wave": "pilot",
                "entries": ex_entries,
            },
        )
        rep_ex = validate_packs([p_exempt], ref, idx_map)
        assert rep_ex["ok"], f"Exempt phrases falsely triggered: {rep_ex['issues']}"

        # Verify tier.* is rejected in items_cong_phap
        p_cp = tdir / "pack_act9_tech_pilot.json"
        _write_pack(
            p_cp,
            {
                "schema_version": 1,
                "pack_id": "pack_act9_tech_pilot",
                "owner": "@a9-tech",
                "domain": "items_cong_phap",
                "wave": "pilot",
                "entries": [_make_clean_entry("tier.hoang", "sect_ledger", 0)]
                + [_make_clean_entry(cp_ids[i], VALID_ANGLES[i % 7], i + 1) for i in range(5)],
            },
        )
        rep_cp = validate_packs([p_cp], ref, {})
        assert "UNKNOWN_LIVE_ID" in {x["rule"] for x in rep_cp["issues"] if x["severity"] == "ERROR"}, "tier.hoang must fail"

        # Angle diversity (<5) and cap (>35%)
        _expect_rule(
            lambda d: [e.update({"angle": "maker_quirk"}) for e in d["entries"]],
            "ANGLE_DIVERSITY",
            "angle_diversity",
        )
        _expect_rule(
            lambda d: [e.update({"angle": "maker_quirk"}) for e in d["entries"][:4]]
            + [d["entries"][4 + k].update({"angle": VALID_ANGLES[k + 1]}) for k in range(6)],
            "ANGLE_CAP",
            "angle_cap_40pct",
        )

        # Opener cap (>= 5 identical 3-word openers)
        def _mut_openers(d: dict[str, Any]) -> None:
            for i in range(5):
                d["entries"][i]["lore_en"] = f"Under winter frost batch {i + 1} " + d["entries"][i]["lore_en"][25:]
        _expect_rule(_mut_openers, "OPENER_CAP", "opener_cap_5")

        # Within-pack Jaccard (>= 0.60)
        def _mut_jaccard_within(d: dict[str, Any]) -> None:
            d["entries"][1]["lore_en"] = d["entries"][0]["lore_en"].replace("batch 1", "batch 2")
        _expect_rule(_mut_jaccard_within, "SNOWCLONE_WITHIN_PACK", "jaccard_within")

        # Cross-pack Jaccard (>= 0.65) and cross-pack duplicate ID
        p_a = tdir / "pack_act9_gear1_b1.json"
        p_b = tdir / "pack_act9_arts1_b1.json"
        a_entries = [_make_clean_entry(named_ids[i], VALID_ANGLES[i % 7], i) for i in range(6)]
        b_entries = [_make_clean_entry(art_ids[i], VALID_ANGLES[i % 7], i + 20) for i in range(6)]
        b_entries[0]["lore_en"] = a_entries[0]["lore_en"].replace("batch 1", "copy 9")
        _write_pack(
            p_a,
            {
                "schema_version": 1,
                "pack_id": "pack_act9_gear1_b1",
                "owner": "@a9-gear-1",
                "domain": "items_named",
                "wave": "b1",
                "entries": a_entries,
            },
        )
        _write_pack(
            p_b,
            {
                "schema_version": 1,
                "pack_id": "pack_act9_arts1_b1",
                "owner": "@a9-arts-1",
                "domain": "combat_library",
                "wave": "b1",
                "entries": b_entries,
            },
        )
        rep_x = validate_packs([p_a, p_b], ref, {})
        x_rules = {x["rule"] for x in rep_x["issues"] if x["severity"] == "ERROR"}
        assert "SNOWCLONE_CROSS_PACK" in x_rules, f"Expected SNOWCLONE_CROSS_PACK, got {x_rules}"

        # Non-NFC check
        p_nfc = tdir / "pack_act9_gear1_b2.json"
        nfc_entries = [_make_clean_entry(named_ids[i], VALID_ANGLES[i % 7], i) for i in range(6)]
        nfc_entries[0]["lore_vi"] = unicodedata.normalize("NFD", nfc_entries[0]["lore_vi"])
        raw_nfd = json.dumps(
            {
                "schema_version": 1,
                "pack_id": "pack_act9_gear1_b2",
                "owner": "@a9-gear-1",
                "domain": "items_named",
                "wave": "b2",
                "entries": nfc_entries,
            },
            ensure_ascii=False,
            indent=2,
        ) + "\n"
        p_nfc.write_text(raw_nfd, encoding="utf-8", newline="\n")
        rep_nfc = validate_packs([p_nfc], ref, {})
        nfc_rules = {x["rule"] for x in rep_nfc["issues"] if x["severity"] == "ERROR"}
        assert "NON_NFC" in nfc_rules and "NON_NFC_FILE" in nfc_rules, f"Expected NON_NFC, got {nfc_rules}"

        # Coverage check fails when --all misses IDs (p_clean has 10 clean entries -> 1569 - 10 = 1559)
        _write_pack(
            p_clean,
            {
                "schema_version": 1,
                "pack_id": "pack_act9_gear1_pilot",
                "owner": "@a9-gear-1",
                "domain": "items_named",
                "wave": "pilot",
                "entries": clean_entries,
            },
        )
        rep_cov = validate_packs([p_clean], ref, {}, require_coverage=True)
        assert not rep_cov["ok"] and rep_cov["coverage"]["missing_count"] == 1559

    print("PASS: check_act9_lore.py --self-test (all schema, live-ID, shard, hygiene, C1-C10, modernism, angle, opener, Jaccard, NFC, and coverage checks verified).")
    return 0


# --- CLI Entrypoint -------------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Validate Act IX provenance lore staging packs.")
    parser.add_argument("packs", nargs="*", type=Path, help="Explicit pack JSON file(s) to validate.")
    parser.add_argument("--all", action="store_true", help="Discover and validate all pack_act9_*.json in staging dir.")
    parser.add_argument("--wave", choices=VALID_WAVES, default=None, help="Restrict discovery & coverage check to one wave.")
    parser.add_argument("--staging-dir", type=Path, default=DEFAULT_STAGING_DIR)
    parser.add_argument("--data-dir", type=Path, default=DEFAULT_DATA_DIR)
    parser.add_argument("--index", type=Path, default=None, help="Override path to PROVENANCE_INDEX.json.")
    parser.add_argument("--json", action="store_true", help="Emit JSON report.")
    parser.add_argument("--self-test", action="store_true", help="Run built-in positive and negative unit tests.")
    args = parser.parse_args(argv)

    if args.self_test:
        return run_self_test(args.data_dir.resolve())

    data_dir = args.data_dir.resolve()
    staging_dir = args.staging_dir.resolve()
    index_path = (args.index or (staging_dir / "PROVENANCE_INDEX.json")).resolve()

    ref = LiveLoreRef(data_dir)
    index_map = load_provenance_index(index_path)

    if args.all:
        pack_paths = discover_packs(staging_dir, wave_filter=args.wave)
    elif args.packs:
        pack_paths = [p.resolve() for p in args.packs]
    else:
        parser.error("Provide pack path(s), --all, or --self-test.")

    report = validate_packs(
        pack_paths,
        ref,
        index_map,
        require_coverage=bool(args.all),
        wave_filter=args.wave,
    )

    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        for item in report["issues"]:
            stream = sys.stderr if item["severity"] == "ERROR" else sys.stdout
            print(f"[{item['severity']}:{item['rule']}] {item['location']}: {item['message']}", file=stream)
        status = "PASS" if report["ok"] else "FAIL"
        cov_str = ""
        if report["coverage"]:
            c = report["coverage"]
            cov_str = f" | coverage({c['mode']})={c['covered']}/{c['expected']}"
        print(
            f"ACT9 LORE CHECK {status}: packs={report['packs_checked']} entries={report['entries_checked']} "
            f"unique_ids={report['unique_ids_checked']}/{report['live_total_ids']} "
            f"index={'loaded' if report['index_loaded'] else 'absent'}{cov_str} "
            f"errors={report['error_count']} warns={report['warn_count']}"
        )

    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
