#!/usr/bin/env python3
"""Strict staging-pack validator for Act VIII: Roots, Laws & Ascension.

Mirrors the exact engine & CI validators plus all Act VII Review R1/R2 and Act VIII
craft/structural contracts:
  - src/gameplay/events/event_data_validator.gd + event_validator.gd + event_conditions.gd
  - src/gameplay/quests/quest_validator.gd + assets/data/quest_rules.json
  - src/gameplay/world/scripted_world_events.gd (incl. Formula H money conservation)
  - src/gameplay/world/cast_life_engine.gd
  - src/gameplay/interaction/interaction_validator.gd + dialogue_voice.gd
  - tools/l10n/lint_glossary.py + lint_strings.py + run_l10n_ci.py
  - tests/unit/events/special_branch_choices_test.gd (Contract #4)
  - Act VIII contracts: 3..5 flexible stages + >=2 stage counts per author pack,
    mercy_allowed:false on non-final cast/named combat, anti-snowclone Jaccard < 0.65
    (quest offer_text within/cross & story S1 openings in VI/EN), zero repeatable
    tree_point, restrained pulse (4..10) & hook (6..12) weights, CROSSLINK_CONTRACT.json
    track checks (@origins, @hoa-than, @dao-ways).

Usage:
  python -I tools/design/world/check_act8_packs.py <pack.json ...>
  python -I tools/design/world/check_act8_packs.py --all
  python -I tools/design/world/check_act8_packs.py --all --allow-remerge
  python -I tools/design/world/check_act8_packs.py --self-test
"""
from __future__ import annotations

import argparse
from collections import deque
import copy
import json
import re
import sys
import unicodedata
from dataclasses import dataclass, asdict
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DATA_DIR = REPO_ROOT / "assets" / "data"
STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act8_deepening"
DEFAULT_CONTRACT_PATH = STAGING_DIR / "CROSSLINK_CONTRACT.json"
L10N_TOOLS_DIR = REPO_ROOT / "tools" / "l10n"

if str(L10N_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(L10N_TOOLS_DIR))

import lint_glossary  # noqa: E402

# --- Compiled Regex Patterns ----------------------------------------------------------------------

PRINTF_RE = re.compile(r"(?<!%)%(?:[+\-0]?\d*(?:\.\d+)?[sdifxXo])")
HANZI_RE = re.compile(r"[\u4e00-\u9fff]")
TOKEN_RE = re.compile(r"\{([A-Za-z0-9_:]+)\}")
KIM_DAN_RE = re.compile(r"(?<!\w)kim\s+[đd]an(?!\w)", re.IGNORECASE)
PAREN_REALM_RE = re.compile(r"\(\{[a-z_]+_realm\}\)")
CLICHE_MOTIF_RE = re.compile(
    r"ngọc\s+giản|jade\s+slip|nods\s+warmly|back\s+(?:two|three)\s+(?:paces|steps)",
    re.IGNORECASE,
)
DAO_ORIGIN_RE = re.compile(r"\bdao\s+origin\b", re.IGNORECASE)
SILVER_CURRENCY_EN_RE = re.compile(
    r"\b(?:"
    r"taels?\s+of\s+silver|"
    r"silver\s+(?:taels?|coins?|ingots?|pieces?|currency|stipend|fee|bribe|fine|pay|payment|debt|bounty|reward|pouches?|notes?|wages?)|"
    r"(?:\d+|few|some|several|handful\s+of|pouch\s+of|bag\s+of|purse\s+of|pay(?:s|ing|ed)?|paid|cost(?:s|ing)?|worth|spend(?:s|ing)?|spent|earn(?:s|ed|ing)?|pocket(?:s|ed|ing)?)\s+(?:a\s+|some\s+|few\s+|several\s+)?silver"
    r")\b",
    re.IGNORECASE,
)
SILVER_CURRENCY_VI_RE = re.compile(
    r"\b(?:lạng\s+bạc|bạc\s+nén|nén\s+bạc|đồng\s+bạc)\b",
    re.IGNORECASE,
)

# Glossary C1 VI guard: reject artifact-refining uses of "luyện khí" outside "luyện khí phòng" / Realm 0 context
LUYEN_KHI_PHONG_RE = re.compile(r"luyện\s+khí\s+phòng", re.IGNORECASE)
ARTIFACT_LUYEN_KHI_VI_RE = re.compile(
    r"(?:"
    r"(?:chợ|lò|phường|tiệm|xưởng|thợ|nghề|đài|điện|đường|hội|phố|sạp|quầy|đồ|món|nghệ)\s+luyện\s+khí|"
    r"luyện\s+khí\s+(?:sư|đài|lò|đỉnh|thuật|pháp\s+khí|pháp\s+bảo|linh\s+khí|cổ\s+khí|vũ\s+khí)"
    r")",
    re.IGNORECASE,
)

# Modernism guards (VI & EN)
MODERNISM_VI_RE = re.compile(
    r"(?<!\w)(?:axit|công\s+nghiệp|hóa\s+chất|hoá\s+chất)(?!\w)",
    re.IGNORECASE,
)
MODERNISM_EN_RE = re.compile(
    r"(?:\bacid\b|acid-leach(?:ed|ing)?)",
    re.IGNORECASE,
)

BARE_HV_REALM_RE = re.compile(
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

# Spatial / multi-fighter rules banned in combat choice mechanics (no-spatial-fight)
SPATIAL_FIGHT_RES = [
    re.compile(r"\bat (a )?range\b", re.IGNORECASE),
    re.compile(r"\bfrom range\b", re.IGNORECASE),
    re.compile(r"\bclose range\b", re.IGNORECASE),
    re.compile(r"\bknock(s|ed|ing)? ((the|a|your) foe )?(back|aside|away)\b", re.IGNORECASE),
    re.compile(r"\b(rooted|pinned)\b", re.IGNORECASE),
    re.compile(r"\bfield pieces?\b", re.IGNORECASE),
    re.compile(r"\bspread(s|ing)? to (a )?(nearby|nearest|another) foe\b", re.IGNORECASE),
    re.compile(r"\b(every|all|each) foes?\b", re.IGNORECASE),
    re.compile(r"\byou and your allies\b", re.IGNORECASE),
    re.compile(r"\b(outnumbered|surrounded)\b", re.IGNORECASE),
]

# Environment-conditioned fight mechanics banned in combat choices (no-environment-conditions)
ENV_FIGHT_RES = [
    re.compile(
        r"\b(requires?|needs?|stalls? on|bonus on|penalty on) (a )?"
        r"(tree|trees|bare rock|water|ice|snow|rain|storm|mud|sand|forest|mountain|night|daytime|dusk|dawn)\b",
        re.IGNORECASE,
    ),
    re.compile(r"\b(standing on|fighting on|in the) (water|ice|snow|bare rock|rain|storm|mud)\b", re.IGNORECASE),
    re.compile(r"\b(cần địa hình|phụ thuộc địa hình|dựa vào thời tiết|trời mưa mới|đứng trên băng mới)\b", re.IGNORECASE),
]

BANNED_GROUND_TAGS = {
    "forest", "tree", "trees", "water", "lake", "river", "ice", "snow", "frost",
    "rock", "bare_rock", "mountain", "peak", "desert", "sand", "swamp", "mud",
    "rain", "storm", "thunder", "fog", "mist", "night", "day", "dusk", "dawn",
    "lava", "volcano", "fire_ground", "wind", "weather",
}

EVENT_TOKENS = {
    "player", "root", "place", "region", "sect", "npc", "other", "story_name",
    "root_realm", "npc_realm", "other_realm", "npc_history", "other_history",
}
QUEST_TOKENS = {"name", "offerer", "place", "target_person", "target_place", "adversary", "sect"}
ADDRESS_TOKENS = {"you", "self", "vocative", "vocative_lead"}

VALID_COMBAT_CHECK_KEYS = {"type", "enemy", "situation", "mercy_allowed", "no_heal"}
VALID_COMBAT_SITUATIONS = {"foreseen", "ambush", "blind"}
VALID_COMBAT_ENEMIES = {"event_npc", "other"}
RUNTIME_ONLY_CHOICE_KEYS = {
    "locked", "_lock_stamped", "special_branch",
    "lock_reason_vi", "lock_reason_en", "unlock_reason_vi", "unlock_reason_en",
}
BAD_LOCK_HINT_SUBSTRS = (
    "realm:", "rank:", "sect:", "trait:",
    "cảnh giới:", "chức vị:", "tông môn:", "đặc tính:",
)

VALID_SWE_MUTATION_KEYS = {
    "person", "awaken_dao", "realm", "stage", "rank", "home", "add_tech",
    "grant_traits", "set_coping", "grant_gear", "ties_add", "set_world_flags",
    "clear_world_flags", "sect_relations", "market_shock", "reveal_places",
    "place_scar", "sect_diplomacy", "sect_war_start", "sect_war_end",
    "trade_partnership", "royal_marriage", "vassal_loyalty",
    "region_qi_shift", "great_project_start", "technique_dissemination",
}
FORBIDDEN_SWE_MONEY_KEYS = {"linh_thach", "treasury", "money", "gold", "grant_money", "mint"}

VALID_TIE_KINDS = {
    "friend", "rival", "enmity", "debt",
    "kin", "su_do", "ket_nghia", "dao_lu", "companion",
}
VALID_TIE_HOLDERS = {"player", "npc"}
VALID_NPC_MODES = {
    "none", "", "bound", "new", "beast",
    "existing_sect", "sect_mate", "existing_any", "known",
    "past_tie", "cast_key", "flag",
}
PREEXISTING_NPC_MODES = {
    "cast_key", "existing_sect", "sect_mate", "existing_any",
    "known", "past_tie", "bound", "flag",
}
VALID_STORY_SCOPE_MODES = {
    "cast_key", "named_key", "named_continent_id", "current", "root_sect",
}
ACT8_STATEFUL_BFS_CAP = 4096
VALID_DIALOGUE_BANDS = {"hostile", "cold", "neutral", "warm", "friendly", "close"}
VALID_DIALOGUE_SENIORITIES = {"senior", "peer", "junior"}
VALID_WORLD_NAME_CATS = {
    "surnames", "given_male", "given_female", "sect_first",
    "sect_suffix", "regions", "place_words", "traits",
}
VALID_CAST_LIFE_CATEGORIES = {"bond", "cultivation", "expedition", "war"}
CAST_LIFE_TOKENS = {"a", "b", "c", "sect_a", "sect_b", "place"}
RETIRED_TREASURES = {"dao_an"}
VALID_MARKET_SHOCK_GOOD_KINDS = {"herb", "ore", "beast", "special", "pill", "talisman", "artifact"}
REMERGE_EXEMPT_RULES = {"LIVE_ID_COLLISION", "LIVE_SWE_CHRONICLE_DUP", "WN_DUPLICATE_LIVE"}
MAX_LOCK_HINT_CHARS = 120
EPS = 1e-6

# Act VIII specific bounds
ACT8_STAGE_MIN = 3
ACT8_STAGE_MAX = 5
ACT8_MAX_STAGE_NODES = 8
ACT8_PULSE_WEIGHT_MIN = 4.0
ACT8_PULSE_WEIGHT_MAX = 10.0
ACT8_HOOK_WEIGHT_MIN = 6.0
ACT8_HOOK_WEIGHT_MAX = 12.0
ACT8_SNOWCLONE_MAX_JACCARD = 0.65


@dataclass
class Issue:
    severity: str  # "ERROR" | "WARN"
    rule: str
    location: str
    message: str

    def format_line(self) -> str:
        return f"[{self.severity}:{self.rule}] {self.location}: {self.message}"


# --- Live Reference Data --------------------------------------------------------------------------

class LiveRef:
    """Loaded canonical engine data from assets/data/*.json."""

    def __init__(self, data_dir: Path = DATA_DIR) -> None:
        self.data_dir = data_dir
        self.budgets = self._load("events_budgets.json")
        self.quest_rules = self._load("quest_rules.json")
        self.glossary = self._load("glossary.json")
        self.exemptions: dict[str, list[str]] = (
            self.glossary.get("exemptions", {}) if isinstance(self.glossary, dict) else {}
        )

        # Realms
        cr = self._load("cultivation_realms.json")
        self.realm_ids: list[str] = [str(r["id"]) for r in cr.get("realms", []) if isinstance(r, dict) and r.get("id")]
        self.realm_index_map: dict[str, int] = {rid: i for i, rid in enumerate(self.realm_ids)}

        # World continent: sects, regions, places
        wc = self._load("world_continent.json")
        self.sect_keys: set[str] = set()
        for s in list(wc.get("great_sects", [])) + list(wc.get("minor_sects", [])):
            if isinstance(s, dict) and s.get("key"):
                self.sect_keys.add(str(s["key"]))
        self.region_ids: set[str] = set()
        self.region_ints: set[int] = set()
        for r in wc.get("regions", []):
            if isinstance(r, dict) and r.get("id") is not None:
                rid = int(r["id"])
                self.region_ints.add(rid)
                self.region_ids.add(str(rid))
                self.region_ids.add(f"r{rid}")
        self.place_cids: set[int] = set()
        for p in wc.get("places", []):
            if isinstance(p, dict) and p.get("id") is not None:
                self.place_cids.add(int(p["id"]))

        # World history + timed arrivals: cast_keys, person names, chronicle_ids
        wh = self._load("world_history.json")
        self.cast_keys: set[str] = set()
        self.cast_name_by_key: dict[str, str] = {}
        self.cast_key_by_name: dict[str, str] = {}
        for p in wh.get("people", []):
            if isinstance(p, dict):
                ck = str(p.get("key", p.get("cast_key", ""))).strip()
                if ck:
                    self.cast_keys.add(ck)
                    nm = str(p.get("name", "")).strip()
                    if nm:
                        self.cast_name_by_key[ck] = nm
                        self.cast_key_by_name[nm] = ck
        cle = self._load("cast_life_events.json")
        for ta in cle.get("timed_arrivals", []):
            if isinstance(ta, dict):
                ck = str(ta.get("cast_key", "")).strip()
                if ck:
                    self.cast_keys.add(ck)
                    nm = str(ta.get("name", "")).strip()
                    if nm and ck not in self.cast_name_by_key:
                        self.cast_name_by_key[ck] = nm
                        self.cast_key_by_name[nm] = ck

        self.chronicle_ids: set[str] = {
            str(e["id"]) for e in wh.get("events", []) if isinstance(e, dict) and e.get("id")
        }

        # Dao ways & categories
        dao = self._load("dao.json")
        self.way_ids: set[str] = {str(w["id"]) for w in dao.get("ways", []) if isinstance(w, dict) and w.get("id")}
        self.way_categories: set[str] = {
            str(c["id"]) for c in dao.get("categories", []) if isinstance(c, dict) and c.get("id")
        } | {
            str(w["category"]) for w in dao.get("ways", []) if isinstance(w, dict) and w.get("category")
        }

        # Traits & callings & event hooks
        tr = self._load("traits.json")
        self.trait_ids: set[str] = set()
        self.trait_names_lower: set[str] = set()
        self.calling_ids: set[str] = set()
        self.event_hooks: set[str] = set()
        for grp in (
            "personality", "callings", "fate", "gained", "upbringing",
            "talent", "path", "lifestyle", "health", "coping",
        ):
            for item in tr.get(grp, []):
                if not isinstance(item, dict):
                    continue
                tid = str(item.get("id", "")).strip()
                nm = str(item.get("name", "")).strip()
                if tid:
                    self.trait_ids.add(tid)
                    if grp == "callings":
                        self.calling_ids.add(tid)
                if nm:
                    self.trait_names_lower.add(nm.lower())
                    if grp == "callings":
                        self.calling_ids.add(nm.lower())
                for op in item.get("opens", []):
                    ops = str(op)
                    if ops.startswith("event:"):
                        self.event_hooks.add(ops)

        # Treasures, Techs, Talismans, Archetypes & Origins
        tre = self._load("items_treasures.json")
        self.treasure_ids: set[str] = {
            str(x["id"]) for x in tre.get("treasures", []) if isinstance(x, dict) and x.get("id")
        }
        cp = self._load("items_cong_phap.json")
        self.tech_ids: set[str] = {
            str(x["id"]) for x in cp.get("templates", []) if isinstance(x, dict) and x.get("id")
        }
        ct = self._load("crafting_talismans.json")
        self.talisman_ids: set[str] = {
            str(x["id"]) for x in ct.get("talismans", []) if isinstance(x, dict) and x.get("id")
        }
        wg = self._load("world_generation.json")
        raw_arch = wg.get("archetypes", {})
        if isinstance(raw_arch, dict):
            self.archetype_ids: set[str] = {str(k) for k in raw_arch.keys()}
        elif isinstance(raw_arch, list):
            self.archetype_ids = {str(x["id"]) for x in raw_arch if isinstance(x, dict) and x.get("id")}
        else:
            self.archetype_ids = set()
        ca = self._load("character_attributes.json")
        self.origin_ids: set[str] = {
            str(x["id"]) for x in ca.get("origins", []) if isinstance(x, dict) and x.get("id")
        } or {"tan_tu", "tong_mon", "gia_toc"}

        # Interactions & Dialogue
        ni = self._load("npc_interactions.json")
        self.verb_results: dict[str, set[str]] = {}
        for v in ni.get("verbs", []):
            if isinstance(v, dict) and v.get("id"):
                vid = str(v["id"])
                self.verb_results[vid] = {str(r) for r in v.get("required_results", ["accept", "refuse"])}

        ndl = self._load("npc_dialogue_lines.json")
        self.dialogue_tones: set[str] = {str(t) for t in ndl.get("tones", [])}
        self.dialogue_tokens: set[str] = {str(t).strip("{}") for t in ndl.get("supported_tokens", [])}
        for vid, rmap in ndl.get("lines", {}).items():
            if isinstance(rmap, dict):
                self.verb_results.setdefault(str(vid), set()).update(str(r) for r in rmap.keys())
        for _, vmap in ndl.get("person_lines", {}).items():
            if isinstance(vmap, dict):
                for vid, rmap in vmap.items():
                    if isinstance(rmap, dict):
                        self.verb_results.setdefault(str(vid), set()).update(str(r) for r in rmap.keys())

        self.live_wfl_ids: set[str] = {
            str(x["id"]) for x in ndl.get("world_flag_lines", []) if isinstance(x, dict) and x.get("id")
        }
        self.live_bl_ids: set[str] = {
            str(x["id"]) for x in ndl.get("bond_lines", []) if isinstance(x, dict) and x.get("id")
        }
        self.live_rr_ids: set[str] = {
            str(x["id"]) for x in ndl.get("regional_rumours", []) if isinstance(x, dict) and x.get("id")
        }
        wpl = self._load("world_place_lore.json")
        self.live_place_lore_ids: set[str] = {str(k) for k in wpl.get("places", {}).keys()}
        self.live_cast_life_scenario_ids: set[str] = {
            str(x["id"]) for x in cle.get("scenarios", []) if isinstance(x, dict) and x.get("id")
        }
        gp = self._load("great_projects.json")
        self.great_project_kinds: set[str] = {str(k) for k in gp.get("kinds", {}).keys()}

        # Live event, story, quest, scripted event IDs
        es = self._load("events_stories.json")
        et = self._load("events_templates.json")
        eh = self._load("events_hooks.json")
        qt = self._load("quest_templates.json")
        swe = self._load("world_scripted_events.json")
        wn = self._load("world_names.json")

        self.live_story_ids: set[str] = {
            str(s["id"]) for s in es.get("stories", []) if isinstance(s, dict) and s.get("id")
        }
        self.live_event_ids: set[str] = set()
        for doc, key in ((es, "events"), (et, "templates"), (eh, "templates")):
            for ev in doc.get(key, []):
                if isinstance(ev, dict) and ev.get("id"):
                    self.live_event_ids.add(str(ev["id"]))
        self.live_quest_ids: set[str] = {
            str(q["id"]) for q in qt.get("templates", []) if isinstance(q, dict) and q.get("id")
        }
        self.live_swe_ids: set[str] = set()
        self.live_swe_chron_ids: set[str] = set()
        for e in swe.get("events", []):
            if isinstance(e, dict):
                if e.get("id"):
                    self.live_swe_ids.add(str(e["id"]))
                for br in e.get("branches", []):
                    if isinstance(br, dict):
                        cid = str((br.get("chronicle") or {}).get("id", "")).strip()
                        if cid:
                            self.live_swe_chron_ids.add(cid)
        self.live_world_names: dict[str, set[str]] = {
            cat: {str(x) for x in wn.get(cat, [])}
            for cat in VALID_WORLD_NAME_CATS
        }

    def _load(self, name: str) -> dict[str, Any]:
        p = self.data_dir / name
        if not p.exists():
            return {}
        return json.loads(p.read_text(encoding="utf-8"))


# --- Shared Text, Token, Similarity & Contract Helpers --------------------------------------------

def _is_non_empty_str(v: Any) -> bool:
    return isinstance(v, str) and v.strip() != ""


def _extract_tokens(text: str) -> tuple[set[str], bool]:
    """Returns (set_of_token_names, has_unclosed_brace)."""
    toks: set[str] = set()
    i = 0
    n = len(text)
    while i < n:
        oi = text.find("{", i)
        if oi < 0:
            break
        ci = text.find("}", oi + 1)
        if ci < 0:
            return toks, True
        tok = text[oi + 1 : ci]
        toks.add(tok)
        i = ci + 1
    return toks, False


def _tokenize_for_jaccard(text: str) -> set[str]:
    """Lowercase word-token set with {placeholder} tokens stripped for anti-snowclone checks."""
    cleaned = re.sub(r"\{[^}]+\}", " ", text)
    return set(re.findall(r"[0-9a-zA-Z\u00C0-\u1EF9]+", cleaned.lower()))


def _jaccard_similarity(a: set[str], b: set[str]) -> float:
    if not a and not b:
        return 1.0
    if not a or not b:
        return 0.0
    return len(a & b) / len(a | b)


def _load_crosslink_contract(contract_path: Path | None = None) -> dict[str, Any]:
    path = contract_path or DEFAULT_CONTRACT_PATH
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def _extract_contract_dao_ways(contract: dict[str, Any]) -> set[str]:
    ways: set[str] = set()
    candidates: list[Any] = [
        contract.get("dao_ways"),
        contract.get("selected_dao_ways"),
        contract.get("uncovered_dao_ways"),
    ]
    tracks = contract.get("tracks")
    if isinstance(tracks, dict):
        for tk in ("dao_ways", "@dao-ways", "dao-ways"):
            tv = tracks.get(tk)
            if isinstance(tv, dict):
                candidates.extend([tv.get("dao_ways"), tv.get("ways"), tv.get("selected_dao_ways")])
    for cand in candidates:
        if isinstance(cand, list):
            for item in cand:
                if isinstance(item, str) and item.strip():
                    ways.add(item.strip())
                elif isinstance(item, dict):
                    wid = str(item.get("id", item.get("way_id", ""))).strip()
                    if wid:
                        ways.add(wid)
    return ways


def _validate_text_string(
    text: Any,
    *,
    lang: str,
    location: str,
    allowed_tokens: set[str] | None,
    allow_var_token: bool,
    ref: LiveRef,
    issues: list[Issue],
    max_len: int | None = None,
    allow_empty: bool = False,
) -> set[str]:
    if not isinstance(text, str):
        issues.append(Issue("ERROR", "TEXT_TYPE", location, f"Expected string, got {type(text).__name__}"))
        return set()
    s = text.strip()
    if not allow_empty and s == "":
        issues.append(Issue("ERROR", "TEXT_EMPTY", location, "Empty text string"))
        return set()
    if unicodedata.normalize("NFC", text) != text:
        issues.append(Issue("ERROR", "UTF8_NFC", location, "String is not UTF-8 NFC normalized"))
    if max_len is not None and len(text) > max_len:
        issues.append(Issue("ERROR", "TEXT_LENGTH", location, f"Length {len(text)} exceeds max {max_len} chars"))
    m_pf = PRINTF_RE.search(text)
    if m_pf:
        issues.append(Issue("ERROR", "PRINTF_FORBIDDEN", location, f"Positional printf specifier {m_pf.group(0)!r} forbidden; use {{token}}"))
    m_hz = HANZI_RE.search(text)
    if m_hz:
        issues.append(Issue("ERROR", "HANZI_FORBIDDEN", location, f"CJK/Hanzi character {m_hz.group(0)!r} forbidden in {lang} text"))
    m_kd = KIM_DAN_RE.search(text)
    if m_kd:
        issues.append(Issue("ERROR", "GLOSSARY_C2", location, f"Forbidden alias {m_kd.group(0)!r}; use 'Kết Đan' / 'Core Formation'"))
    if lang == "en":
        m_hv = BARE_HV_REALM_RE.search(text)
        if m_hv:
            issues.append(Issue("ERROR", "EN_BARE_HV_REALM", location, f"Bare Hán-Việt realm {m_hv.group(0)!r} forbidden in EN text"))
        m_do = DAO_ORIGIN_RE.search(text)
        if m_do:
            issues.append(Issue("ERROR", "GLOSSARY_DAO_ORIGIN", location, f"Forbidden alias {m_do.group(0)!r}; use 'Dao Source' / 'Đạo Nguyên'"))
        m_sc = SILVER_CURRENCY_EN_RE.search(text)
        if m_sc:
            issues.append(Issue("ERROR", "GLOSSARY_SILVER_CURRENCY", location, f"Forbidden silver currency {m_sc.group(0)!r}; use spirit stones"))
        m_mod_en = MODERNISM_EN_RE.search(text)
        if m_mod_en:
            issues.append(Issue("ERROR", "PROSE_MODERNISM", location, f"Anachronistic modern term {m_mod_en.group(0)!r} forbidden in EN xianxia prose"))
    if lang == "vi":
        if "{vocative_lead}{you}" in text:
            issues.append(Issue("ERROR", "VI_DOUBLE_ADDRESS", location, "Avoid '{vocative_lead}{you}' double-address stutter in VI"))
        m_svi = SILVER_CURRENCY_VI_RE.search(text)
        if m_svi:
            issues.append(Issue("ERROR", "GLOSSARY_SILVER_CURRENCY", location, f"Forbidden silver currency {m_svi.group(0)!r}; use linh thạch"))
        c1_vi_cleaned = LUYEN_KHI_PHONG_RE.sub(" ", text)
        m_lk = ARTIFACT_LUYEN_KHI_VI_RE.search(c1_vi_cleaned)
        if m_lk:
            issues.append(
                Issue(
                    "ERROR",
                    "GLOSSARY_C1",
                    location,
                    f"Artifact-refining phrase {m_lk.group(0)!r} violates Glossary C1 ('Luyện Khí' is Realm 0; use 'luyện bảo' / 'khí đạo')",
                )
            )
        m_mod_vi = MODERNISM_VI_RE.search(text)
        if m_mod_vi:
            issues.append(Issue("ERROR", "PROSE_MODERNISM", location, f"Anachronistic modern term {m_mod_vi.group(0)!r} forbidden in VI xianxia prose"))
    m_pr = PAREN_REALM_RE.search(text)
    if m_pr:
        issues.append(Issue("ERROR", "PAREN_REALM_FORBIDDEN", location, f"Parenthetical realm token {m_pr.group(0)!r} forbidden; weave realm naturally or omit"))
    m_cl = CLICHE_MOTIF_RE.search(text)
    if m_cl:
        issues.append(Issue("ERROR", "CLICHE_MOTIF", location, f"Banned cliché motif {m_cl.group(0)!r}"))

    for viol in lint_glossary.check_text_rules(text, location, ref.exemptions, check_c6_c8=False):
        if viol.rule == "C2" and m_kd:
            continue
        issues.append(Issue("ERROR", f"GLOSSARY_{viol.rule}", location, f"{viol.message} ({viol.snippet!r})"))

    toks, unclosed = _extract_tokens(text)
    if unclosed:
        issues.append(Issue("ERROR", "TOKEN_UNCLOSED", location, "Unclosed '{' placeholder"))
    if allowed_tokens is not None:
        for t in sorted(toks):
            if t in allowed_tokens:
                continue
            if allow_var_token and t.startswith("var:") and len(t) > 4:
                continue
            issues.append(Issue("ERROR", "TOKEN_UNKNOWN", location, f"Unsupported placeholder '{{{t}}}'"))
    return toks


def _check_token_parity(vi_toks: set[str], en_toks: set[str], location: str, issues: list[Issue]) -> None:
    vi_core = vi_toks - ADDRESS_TOKENS
    en_core = en_toks - ADDRESS_TOKENS
    if vi_core != en_core:
        issues.append(
            Issue(
                "ERROR",
                "L10N_TOKEN_PARITY",
                location,
                f"VI vs EN non-address tokens differ: vi={sorted(vi_core)} vs en={sorted(en_core)}",
            )
        )


# --- Condition AST Helpers ------------------------------------------------------------------------

def _has_opaque_predicate(cond: dict[str, Any]) -> bool:
    ctype = str(cond.get("type", ""))
    if ctype in ("has_flag", "person_alive", "var_cmp"):
        return True
    if ctype == "not":
        sub = cond.get("item", cond.get("cond"))
        return not (isinstance(sub, dict) and str(sub.get("type", "")) == "sect_at_war")
    if ctype in ("all", "any"):
        for it in cond.get("items", []):
            if isinstance(it, dict) and _has_opaque_predicate(it):
                return True
    return False


def _cond_types(node: Any) -> set[str]:
    found: set[str] = set()
    if isinstance(node, dict):
        t = node.get("type")
        if isinstance(t, str):
            found.add(t)
        for sub in node.get("items", []) if isinstance(node.get("items"), list) else []:
            found |= _cond_types(sub)
        if "item" in node:
            found |= _cond_types(node["item"])
        if "cond" in node:
            found |= _cond_types(node["cond"])
    return found


def _top_and_items(node: Any) -> list[dict[str, Any]]:
    if isinstance(node, dict) and node.get("type") == "all" and isinstance(node.get("items"), list):
        out: list[dict[str, Any]] = []
        for x in node["items"]:
            if isinstance(x, dict):
                if x.get("type") == "all" and isinstance(x.get("items"), list):
                    out.extend(_top_and_items(x))
                else:
                    out.append(x)
        return out
    return [node] if isinstance(node, dict) else []


def _cond_requires_has_sect(node: Any) -> bool:
    return any(
        it.get("type") == "has_sect" and it.get("value", True) is True
        for it in _top_and_items(node)
    )


def _extract_conjunctive_person_alive_keys(node: Any) -> set[str]:
    keys: set[str] = set()
    for it in _top_and_items(node):
        if it.get("type") == "person_alive" and it.get("value", True) is not False:
            ck = str(it.get("cast_key", "")).strip()
            if ck:
                keys.add(ck)
    return keys


def _extract_ways_from_condition(node: Any, valid_ways: set[str]) -> set[str]:
    found: set[str] = set()
    if isinstance(node, dict):
        t = str(node.get("type", ""))
        if t in ("player_has_way", "player_can_glimpse_way"):
            w = str(node.get("way_id", node.get("value", ""))).strip()
            if w in valid_ways:
                found.add(w)
        for sub in node.get("items", []) if isinstance(node.get("items"), list) else []:
            found |= _extract_ways_from_condition(sub, valid_ways)
        if "item" in node:
            found |= _extract_ways_from_condition(node["item"], valid_ways)
        if "cond" in node:
            found |= _extract_ways_from_condition(node["cond"], valid_ways)
    return found


def _validate_condition_ast(
    cond: Any,
    location: str,
    ref: LiveRef,
    issues: list[Issue],
) -> None:
    if cond is None or cond == {}:
        return
    if not isinstance(cond, dict):
        issues.append(Issue("ERROR", "COND_TYPE", location, "Condition must be an object"))
        return
    ctype = str(cond.get("type", ""))
    if ctype == "":
        issues.append(Issue("ERROR", "COND_MISSING_TYPE", location, "Condition missing 'type'"))
        return
    allowed = set(ref.budgets.get("allowed_conditions", [])) | {"origin"}
    if ctype not in allowed:
        issues.append(Issue("ERROR", "COND_UNKNOWN", location, f"Unknown condition type {ctype!r}"))
        return

    if ctype in ("all", "any"):
        items = cond.get("items")
        if not isinstance(items, list) or not items:
            issues.append(Issue("ERROR", "COND_ITEMS", location, f"Condition {ctype!r} requires non-empty 'items' array"))
            return
        for i, sub in enumerate(items):
            _validate_condition_ast(sub, f"{location}.{ctype}[{i}]", ref, issues)
    elif ctype == "not":
        sub = cond.get("item", cond.get("cond"))
        if not isinstance(sub, dict):
            issues.append(Issue("ERROR", "COND_NOT", location, "Condition 'not' requires 'item' object"))
        else:
            _validate_condition_ast(sub, f"{location}.not", ref, issues)
    elif ctype in ("player_has_way", "player_can_glimpse_way"):
        if "way_id" in cond:
            w = cond["way_id"]
            if not isinstance(w, str) or w.strip() not in ref.way_ids:
                issues.append(Issue("ERROR", "COND_WAY_ID", location, f"Unknown way_id {w!r}"))
        elif "value" in cond and isinstance(cond["value"], str):
            w = cond["value"].strip()
            if w not in ref.way_ids:
                issues.append(Issue("ERROR", "COND_WAY_ID", location, f"Unknown way_id {w!r}"))
        if "category" in cond:
            c = cond["category"]
            if not isinstance(c, str) or c.strip() not in ref.way_categories:
                issues.append(Issue("ERROR", "COND_WAY_CAT", location, f"Unknown Dao way category {c!r}"))
        if ctype == "player_has_way":
            if "min_count" in cond:
                mc = cond["min_count"]
                if not isinstance(mc, int) or isinstance(mc, bool) or mc < 1:
                    issues.append(Issue("ERROR", "COND_MIN_COUNT", location, f"Invalid min_count {mc!r}"))
            if "state" in cond:
                st = cond["state"]
                if not isinstance(st, str) or st.strip() not in {"glimpsed", "keystoned", "mastered"}:
                    issues.append(Issue("ERROR", "COND_WAY_STATE", location, f"Invalid state {st!r}"))
    elif ctype == "npc_has_scripted_dao" and "scope" in cond:
        sc = cond["scope"]
        if not isinstance(sc, str) or sc.strip() == "" or sc.strip() in {"world", "place", "sect", "story"}:
            issues.append(Issue("ERROR", "COND_DAO_SCOPE", location, f"Invalid npc_has_scripted_dao scope {sc!r}"))
    elif ctype in ("person_alive", "cast_key"):
        ck = str(cond.get("cast_key", cond.get("value", ""))).strip()
        if ctype == "person_alive" and "cast_key" not in cond and isinstance(cond.get("value"), bool):
            ck = ""
        if ck and ck not in ref.cast_keys:
            issues.append(Issue("ERROR", "REF_CAST_KEY", location, f"Unknown cast_key {ck!r}"))
    elif ctype in ("sect_id", "place_owner"):
        val = str(cond.get("value", "")).strip()
        if val and val != "none" and val not in ref.sect_keys:
            issues.append(Issue("ERROR", "REF_SECT", location, f"Unknown sect key {val!r}"))
    elif ctype == "region_id":
        val = str(cond.get("value", "")).strip()
        if val not in ref.region_ids:
            issues.append(Issue("ERROR", "REF_REGION", location, f"Unknown region_id {val!r}"))
    elif ctype == "has_trait":
        tid = str(cond.get("trait", cond.get("value", ""))).strip()
        if tid.lower() in ref.origin_ids:
            issues.append(
                Issue(
                    "ERROR",
                    "ORIGIN_VIA_HAS_TRAIT",
                    location,
                    f"Origin {tid!r} must use native {{'type': 'origin', 'value': {tid!r}}}, never Gen-1 has_trait",
                )
            )
        elif not tid or (tid not in ref.trait_ids and tid.lower() not in ref.trait_names_lower):
            issues.append(Issue("ERROR", "REF_TRAIT", location, f"Unknown trait {tid!r}"))
    elif ctype == "has_event_hook":
        hk = str(cond.get("hook", cond.get("value", ""))).strip()
        if hk and not hk.startswith("event:"):
            hk = "event:" + hk
        if not hk or hk not in ref.event_hooks:
            issues.append(Issue("ERROR", "REF_EVENT_HOOK", location, f"Unknown trait event hook {hk!r}"))
    elif ctype in ("realm_min", "realm_max"):
        rv = cond.get("value")
        if isinstance(rv, str) and rv not in ref.realm_index_map:
            issues.append(Issue("ERROR", "REF_REALM", location, f"Unknown realm {rv!r}"))
        elif isinstance(rv, int) and not isinstance(rv, bool) and not (0 <= rv < len(ref.realm_ids)):
            issues.append(Issue("ERROR", "REF_REALM", location, f"Realm index {rv} out of range"))
    elif ctype == "place_kind":
        allowed_pk = set(ref.budgets.get("allowed_place_kinds", []))
        vals = cond.get("value")
        val_list = vals if isinstance(vals, list) else [vals]
        for pk in val_list:
            if str(pk) not in allowed_pk:
                issues.append(Issue("ERROR", "REF_PLACE_KIND", location, f"Unknown place_kind {pk!r}"))
    elif ctype == "chronicle_hidden":
        cid = str(cond.get("chronicle_id", cond.get("value", ""))).strip()
        if not cid or cid not in ref.chronicle_ids:
            issues.append(Issue("ERROR", "REF_CHRONICLE", location, f"Unknown chronicle_id {cid!r}"))
    elif ctype == "tie_kind":
        tk = str(cond.get("value", "")).strip()
        if tk and tk not in VALID_TIE_KINDS:
            issues.append(Issue("ERROR", "REF_TIE_KIND", location, f"Unknown tie_kind {tk!r}"))
        ck = str(cond.get("cast_key", "")).strip()
        if ck and ck not in ref.cast_keys:
            issues.append(Issue("ERROR", "REF_CAST_KEY", location, f"Unknown cast_key {ck!r}"))
    elif ctype == "has_flag":
        if cond.get("value") is False:
            issues.append(
                Issue(
                    "ERROR",
                    "HAS_FLAG_VALUE_FALSE",
                    location,
                    "has_flag with 'value': false is ignored by EventConditions.evaluate; use {'type': 'not', 'item': {'type': 'has_flag', ...}}",
                )
            )
    elif ctype == "origin":
        ov = cond.get("value")
        ov_list = ov if isinstance(ov, list) else [ov]
        if not ov_list:
            issues.append(Issue("ERROR", "REF_ORIGIN", location, "origin condition requires non-empty value"))
        for item in ov_list:
            os_v = str(item or "").strip()
            if not os_v or os_v not in ref.origin_ids:
                issues.append(Issue("ERROR", "REF_ORIGIN", location, f"Unknown origin {item!r} (valid: {sorted(ref.origin_ids)})"))


# --- Event & Story Validation ---------------------------------------------------------------------

def _check_always_positive_reward_reason(fx: dict[str, Any]) -> str | None:
    ft = str(fx.get("type", ""))
    if ft == "dao_glimpse":
        return "dao_glimpse"
    if ft == "linh_thach":
        amt = fx.get("amount")
        if (isinstance(amt, (int, float)) and not isinstance(amt, bool) and float(amt) > 0) or (
            fx.get("budget_frac") is not None
        ):
            return f"positive linh_thach (amount={amt!r}, budget_frac={fx.get('budget_frac')!r})"
    if ft == "tu_vi":
        return "tu_vi"
    if ft == "tree_point":
        return "tree_point"
    if ft == "grant_trait":
        return f"grant_trait ({fx.get('trait', fx.get('value', ''))!r})"
    if ft == "tie_add":
        tk = str(fx.get("kind", "friend")).strip()
        if tk in ("friend", "debt"):
            return f"tie_add ({tk!r})"
    if ft == "sect_standing":
        amt = fx.get("amount")
        if isinstance(amt, (int, float)) and not isinstance(amt, bool) and float(amt) > 0:
            return f"positive sect_standing (+{amt})"
    if ft == "talisman":
        return f"talisman ({fx.get('talisman', '')!r})"
    if ft == "set_flag":
        return f"set_flag ({fx.get('flag', '')!r})"
    return None


def _validate_event_effect(
    fx: Any,
    is_npc_event: bool,
    is_repeatable: bool,
    location: str,
    ref: LiveRef,
    issues: list[Issue],
    *,
    has_bound_npc: bool = False,
    ev_npc_mode: str = "",
    story_other_scope_mode: str = "",
    can_resolve_sect: bool = False,
) -> None:
    if not isinstance(fx, dict):
        issues.append(Issue("ERROR", "FX_TYPE", location, "Effect must be an object"))
        return
    ftype = str(fx.get("type", ""))
    allowed_fx = set(ref.budgets.get("allowed_effect_types", []))
    if ftype not in allowed_fx:
        issues.append(Issue("ERROR", "FX_UNKNOWN", location, f"Unknown effect type {ftype!r}"))
        return

    # Co duyen effects forbidden in Act VIII packs
    co_duyen = set(ref.budgets.get("co_duyen_effects", []))
    po_key = ftype if ftype != "talisman" else f"talisman:{fx.get('talisman', '')}"
    if ftype in co_duyen or po_key in co_duyen:
        issues.append(Issue("ERROR", "FX_CO_DUYEN_FORBIDDEN", location, f"Protagonist co_duyen effect {po_key!r} forbidden in Act VIII packs"))

    # Player-only effects forbidden on npc_capable events
    if is_npc_event:
        player_only = set(ref.budgets.get("player_only_effects", []))
        if ftype in player_only or po_key in player_only:
            issues.append(Issue("ERROR", "FX_PLAYER_ONLY_ON_NPC", location, f"Player-only effect {po_key!r} forbidden on npc_capable event"))

    # ZERO repeatable tree_point
    if ftype == "tree_point" and is_repeatable:
        issues.append(
            Issue(
                "ERROR",
                "REPEATABLE_TREE_POINT",
                location,
                "tree_point effect is forbidden on repeatable pulses/hooks/stories (requires once_per_life: true or once_per_world: true)",
            )
        )

    if ftype == "treasure":
        tid = str(fx.get("treasure", "")).strip()
        if tid in RETIRED_TREASURES or not tid or tid not in ref.treasure_ids:
            issues.append(Issue("ERROR", "FX_TREASURE", location, f"Retired or unknown treasure {tid!r}"))
        if tid == "dao_slip" and "way_id" in fx:
            wid = fx["way_id"]
            if not isinstance(wid, str) or wid.strip() not in ref.way_ids:
                issues.append(Issue("ERROR", "FX_DAO_SLIP_WAY", location, f"Unknown dao_slip way_id {wid!r}"))
    elif ftype == "dao_glimpse":
        if "preferred_ways" in fx:
            pw = fx["preferred_ways"]
            if not isinstance(pw, list):
                issues.append(Issue("ERROR", "FX_DAO_GLIMPSE", location, "dao_glimpse.preferred_ways must be an array"))
            else:
                for w in pw:
                    if not isinstance(w, str) or w.strip() not in ref.way_ids:
                        issues.append(Issue("ERROR", "FX_DAO_GLIMPSE", location, f"Unknown preferred way_id {w!r}"))
        if "preferred_category" in fx:
            pc = fx["preferred_category"]
            if not isinstance(pc, str) or pc.strip() not in ref.way_categories:
                issues.append(Issue("ERROR", "FX_DAO_GLIMPSE", location, f"Unknown preferred_category {pc!r}"))
        if "offer_bonus" in fx:
            ob = fx["offer_bonus"]
            if not isinstance(ob, int) or isinstance(ob, bool) or ob < 0:
                issues.append(Issue("ERROR", "FX_DAO_GLIMPSE", location, f"Invalid offer_bonus {ob!r}"))
    elif ftype == "linh_thach":
        allowed_src = set(ref.budgets.get("allowed_money_sources", []))
        src = str(fx.get("source", "")).strip()
        if src and src not in allowed_src:
            issues.append(Issue("ERROR", "FX_MONEY_SOURCE", location, f"Unknown money source {src!r}"))
        s_explicit = str(fx.get("sect", "")).strip()
        if s_explicit and s_explicit not in ref.sect_keys:
            issues.append(Issue("ERROR", "REF_SECT", location, f"Unknown linh_thach sect key {s_explicit!r}"))
        amt = fx.get("amount")
        bfrac = fx.get("budget_frac")
        is_positive = (isinstance(amt, (int, float)) and not isinstance(amt, bool) and amt > 0) or (bfrac is not None)
        if src in ("other_purse", "victim"):
            if is_positive:
                target_npc = str(fx.get("npc", "event_npc")).strip() or "event_npc"
                if target_npc == "other":
                    resolved_mode = story_other_scope_mode if story_other_scope_mode else ev_npc_mode
                elif target_npc in ("event_npc", "npc"):
                    resolved_mode = (
                        ev_npc_mode if (ev_npc_mode and ev_npc_mode != "none") else story_other_scope_mode
                    )
                else:
                    resolved_mode = "cast_key"
                if resolved_mode == "new":
                    issues.append(
                        Issue(
                            "ERROR",
                            "LINH_THACH_NEW_NPC_EMPTY_PURSE",
                            location,
                            f"Positive linh_thach source={src!r} targets npc={target_npc!r} resolving to npc.mode='new' (0 linh thach purse); use 'commons', 'stash', or a pre-existing NPC",
                        )
                    )
                elif resolved_mode not in PREEXISTING_NPC_MODES:
                    issues.append(
                        Issue(
                            "ERROR",
                            "LINH_THACH_SOURCE_RESOLVABLE",
                            location,
                            f"Positive linh_thach source={src!r} targets npc={target_npc!r} (resolved mode={resolved_mode!r}); requires a pre-existing NPC ({sorted(PREEXISTING_NPC_MODES)}) or fx.npc='other' with scopes.other cast_key",
                        )
                    )
            elif src == "other_purse" and not has_bound_npc:
                issues.append(
                    Issue(
                        "ERROR",
                        "LINH_THACH_SOURCE_RESOLVABLE",
                        location,
                        "linh_thach source='other_purse' requires a bound NPC (npc.mode not in ('none', '')) or story scopes.other",
                    )
                )
        elif src == "sect" and not (s_explicit or can_resolve_sect):
            issues.append(
                Issue(
                    "ERROR",
                    "LINH_THACH_SOURCE_RESOLVABLE",
                    location,
                    "linh_thach source='sect' requires explicit 'sect' key or has_sect: true gate on event/story/choice",
                )
            )
        if is_positive and not src:
            issues.append(
                Issue(
                    "ERROR",
                    "FORMULA_H_SOURCE",
                    location,
                    "Positive linh_thach grant must specify a valid 'source' (commons|stash|victim|sect|other_purse)",
                )
            )
    elif ftype in ("tie_add", "tie_strengthen", "tie_weaken", "tie_end"):
        tk = str(fx.get("kind", "friend")).strip()
        if tk not in VALID_TIE_KINDS:
            issues.append(
                Issue(
                    "ERROR",
                    "REF_TIE_KIND",
                    location,
                    f"Invalid {ftype} kind {tk!r} (engine accepts only: {sorted(VALID_TIE_KINDS)})",
                )
            )
        if "holder" in fx:
            hl = str(fx.get("holder", "")).strip()
            if hl not in VALID_TIE_HOLDERS:
                issues.append(
                    Issue(
                        "ERROR",
                        "FX_TIE_HOLDER",
                        location,
                        f"Invalid {ftype} holder {fx.get('holder')!r} (valid: {sorted(VALID_TIE_HOLDERS)})",
                    )
                )
    elif ftype == "var_add":
        if "delta" in fx:
            issues.append(
                Issue(
                    "ERROR",
                    "FX_VAR_ADD_DELTA_KEY",
                    location,
                    "var_add must use 'amount' (not 'delta'; EventValidator reads 'amount' only)",
                )
            )
    elif ftype == "uncover_chronicle":
        cid = str(fx.get("chronicle_id", "")).strip()
        if not cid or cid not in ref.chronicle_ids:
            issues.append(Issue("ERROR", "FX_CHRONICLE", location, f"Unknown uncover_chronicle chronicle_id {cid!r}"))
    elif ftype == "npc_dao_awaken" and "scope" in fx:
        sc = fx["scope"]
        if not isinstance(sc, str) or sc.strip() == "" or sc.strip() in {"world", "place", "sect", "story"}:
            issues.append(Issue("ERROR", "FX_NPC_DAO_SCOPE", location, f"Invalid npc_dao_awaken scope {sc!r}"))
    elif ftype in ("grant_trait", "remove_trait"):
        tid = str(fx.get("trait", fx.get("value", ""))).strip()
        if not tid or (tid not in ref.trait_ids and tid.lower() not in ref.trait_names_lower):
            issues.append(Issue("ERROR", "FX_TRAIT", location, f"Unknown trait {tid!r}"))
    elif ftype in ("sect_standing", "sect_loyalty", "sect_attitude"):
        skey = str(fx.get("sect", "")).strip()
        if skey and skey not in ref.sect_keys:
            issues.append(Issue("ERROR", "REF_SECT", location, f"Unknown sect key {skey!r}"))
        if ftype == "sect_attitude":
            oskey = str(fx.get("other_sect", "")).strip()
            if oskey and oskey not in ref.sect_keys:
                issues.append(Issue("ERROR", "REF_SECT", location, f"Unknown sect_attitude other_sect key {oskey!r}"))
    elif ftype == "story_end":
        st = str(fx.get("status", "done"))
        if st not in {"done", "failed"}:
            issues.append(Issue("ERROR", "FX_STORY_END", location, f"story_end.status must be 'done' or 'failed', got {st!r}"))
    elif ftype == "story_stage":
        if not _is_non_empty_str(fx.get("stage", "")):
            issues.append(Issue("ERROR", "FX_STORY_STAGE", location, "story_stage missing non-empty 'stage'"))
    elif ftype == "talisman":
        if "talisman_id" in fx:
            issues.append(Issue("ERROR", "FX_TALISMAN", location, "Use 'talisman' (not 'talisman_id') on talisman effect"))
        tid_tal = str(fx.get("talisman", "")).strip()
        if not tid_tal or tid_tal not in ref.talisman_ids:
            issues.append(Issue("ERROR", "FX_TALISMAN", location, f"Missing or unknown talisman catalog id {tid_tal!r}"))
        for qk in ("qty", "count"):
            if qk in fx:
                qv = fx[qk]
                if not isinstance(qv, int) or isinstance(qv, bool) or not (1 <= qv <= 2):
                    issues.append(Issue("ERROR", "FX_TALISMAN_QTY", location, f"talisman {qk} must be integer in 1..2, got {qv!r}"))
    elif ftype == "market_shock":
        gk = str(fx.get("good_kind", fx.get("class_id", ""))).strip()
        if gk not in VALID_MARKET_SHOCK_GOOD_KINDS:
            issues.append(
                Issue(
                    "ERROR",
                    "FX_MARKET_SHOCK_GOOD_KIND",
                    location,
                    f"Invalid market_shock good_kind {gk!r} (valid: {sorted(VALID_MARKET_SHOCK_GOOD_KINDS)})",
                )
            )
        ms_sect = str(fx.get("sect", "")).strip()
        if ms_sect and ms_sect not in ref.sect_keys:
            issues.append(Issue("ERROR", "REF_SECT", location, f"Unknown market_shock sect {ms_sect!r}"))


def _validate_combat_prose_rules(text: str, location: str, issues: list[Issue]) -> None:
    for pat in SPATIAL_FIGHT_RES:
        m = pat.search(text)
        if m:
            issues.append(Issue("ERROR", "NO_SPATIAL_FIGHT", location, f"Spatial/multi-fighter combat rule phrase {m.group(0)!r} forbidden"))
    for pat in ENV_FIGHT_RES:
        m = pat.search(text)
        if m:
            issues.append(Issue("ERROR", "NO_ENV_CONDITIONS", location, f"Environment-gated combat rule phrase {m.group(0)!r} forbidden"))


def _validate_event_record(
    rec: dict[str, Any],
    domain: str,
    location: str,
    ref: LiveRef,
    issues: list[Issue],
    *,
    l10n_vi_map: dict[str, Any],
    l10n_en_map: dict[str, Any],
    story_has_other_scope: bool = False,
    story_other_scope_mode: str = "",
    story_has_sect_gate: bool = False,
    story_is_repeatable: bool = False,
) -> None:
    cfg = ref.budgets
    eid = str(rec.get("id", "")).strip()
    if not eid:
        issues.append(Issue("ERROR", "EVENT_ID", location, "Event missing 'id'"))
        return

    allowed_kinds = set(cfg.get("allowed_kinds", []))
    allowed_hooks = set(cfg.get("allowed_hooks", []))
    allowed_places = set(cfg.get("allowed_place_kinds", []))
    allowed_tags = set(cfg.get("allowed_choice_tags", []))
    allowed_stats = set(cfg.get("allowed_check_stats", []))
    min_ch = int(cfg.get("min_choices", 2))
    max_ch = int(cfg.get("max_choices", 4))
    max_fx = int(cfg.get("max_effects_per_outcome", 3))
    max_title = int(cfg.get("max_title_chars", 80))
    max_text = int(cfg.get("max_text_chars", 900))
    diff_min = float(cfg.get("difficulty", {}).get("min", 5))
    diff_max = float(cfg.get("difficulty", {}).get("max", 95))

    kind = str(rec.get("kind", "hook" if str(rec.get("hook", "")) != "" else "pulse"))
    if kind not in allowed_kinds:
        issues.append(Issue("ERROR", "EVENT_KIND", location, f"Unknown event kind {kind!r}"))
    if domain == "events_stories" and kind != "story":
        issues.append(Issue("ERROR", "EVENT_KIND", location, f"Story event must have kind='story', got {kind!r}"))
    if domain == "events_hooks" and kind not in ("hook", "pulse", "followup_only"):
        issues.append(Issue("ERROR", "EVENT_KIND", location, f"Unexpected kind {kind!r} in hook_templates"))

    hk = str(rec.get("hook", "")).strip()
    if kind == "hook":
        if not hk or hk not in allowed_hooks:
            issues.append(Issue("ERROR", "EVENT_HOOK", location, f"Invalid or missing hook {hk!r}"))
    elif hk and hk not in allowed_hooks:
        issues.append(Issue("ERROR", "EVENT_HOOK", location, f"Unknown hook {hk!r}"))

    # Weight checks (including Act VIII restrained weight bands)
    if domain in ("events_templates", "events_hooks") and kind != "followup_only":
        w = rec.get("weight", 0)
        if not isinstance(w, (int, float)) or isinstance(w, bool) or float(w) <= 0:
            issues.append(Issue("ERROR", "EVENT_WEIGHT", location, f"Template weight must be > 0, got {w!r}"))
        else:
            wf = float(w)
            if domain == "events_templates" and not (ACT8_PULSE_WEIGHT_MIN <= wf <= ACT8_PULSE_WEIGHT_MAX):
                issues.append(
                    Issue(
                        "ERROR",
                        "ACT8_PULSE_WEIGHT",
                        location,
                        f"Act VIII pulse weight {wf} outside restrained band [{ACT8_PULSE_WEIGHT_MIN:.0f}, {ACT8_PULSE_WEIGHT_MAX:.0f}]",
                    )
                )
            elif domain == "events_hooks" and not (ACT8_HOOK_WEIGHT_MIN <= wf <= ACT8_HOOK_WEIGHT_MAX):
                issues.append(
                    Issue(
                        "ERROR",
                        "ACT8_HOOK_WEIGHT",
                        location,
                        f"Act VIII hook weight {wf} outside restrained band [{ACT8_HOOK_WEIGHT_MIN:.0f}, {ACT8_HOOK_WEIGHT_MAX:.0f}]",
                    )
                )

    if "place_kinds" in rec:
        pks = rec["place_kinds"]
        if not isinstance(pks, list):
            issues.append(Issue("ERROR", "EVENT_PLACE_KINDS", location, "place_kinds must be an array"))
        else:
            for pk in pks:
                if str(pk) not in allowed_places:
                    issues.append(Issue("ERROR", "EVENT_PLACE_KINDS", location, f"Unknown place_kind {pk!r}"))
    if "place_types" in rec:
        pts = rec["place_types"]
        if isinstance(pts, list) and pts:
            if hk in ("on_talk", "interaction"):
                issues.append(Issue("ERROR", "EVENT_PLACE_TYPES", location, "Hooked on_talk/interaction template must have empty place_types"))
            for pt in pts:
                if str(pt) not in allowed_places:
                    issues.append(Issue("ERROR", "EVENT_PLACE_TYPES", location, f"Retired or unknown place_type {pt!r}"))

    for gt in rec.get("ground_tags", []) if isinstance(rec.get("ground_tags"), list) else []:
        if str(gt).lower() in BANNED_GROUND_TAGS:
            issues.append(Issue("ERROR", "NO_ENV_CONDITIONS", f"{location}.ground_tags", f"Terrain/weather ground_tag {gt!r} forbidden"))

    if "conditions" in rec:
        _validate_condition_ast(rec["conditions"], f"{location}.conditions", ref, issues)
    for i, wm in enumerate(rec.get("weight_mods", []) if isinstance(rec.get("weight_mods"), list) else []):
        if isinstance(wm, dict) and "conditions" in wm:
            _validate_condition_ast(wm["conditions"], f"{location}.weight_mods[{i}].conditions", ref, issues)

    npc_spec = rec.get("npc")
    has_event_npc = False
    ev_npc_mode = ""
    if isinstance(npc_spec, dict):
        nmode = str(npc_spec.get("mode", "")).strip()
        ev_npc_mode = nmode
        if nmode not in VALID_NPC_MODES:
            issues.append(
                Issue(
                    "ERROR",
                    "INVALID_NPC_MODE",
                    f"{location}.npc.mode",
                    f"Invalid npc.mode {nmode!r} (valid: {sorted(m for m in VALID_NPC_MODES if m)})",
                )
            )
        if nmode and nmode != "none":
            has_event_npc = True
        if nmode == "cast_key":
            ck = str(npc_spec.get("key", npc_spec.get("cast_key", ""))).strip()
            if ck not in ref.cast_keys:
                issues.append(Issue("ERROR", "REF_CAST_KEY", f"{location}.npc", f"Unknown npc cast_key {ck!r}"))
        if "archetype" in npc_spec:
            arch_v = str(npc_spec.get("archetype", "")).strip()
            if arch_v and arch_v not in ref.archetype_ids:
                issues.append(
                    Issue("ERROR", "REF_ARCHETYPE", f"{location}.npc.archetype", f"Unknown npc archetype {arch_v!r} (valid: {sorted(ref.archetype_ids)})")
                )
    has_bound_npc = has_event_npc or story_has_other_scope
    ev_can_resolve_sect = (
        story_has_sect_gate
        or _cond_requires_has_sect(rec.get("conditions"))
    )
    for ck in rec.get("cast_keys", []) if isinstance(rec.get("cast_keys"), list) else []:
        if str(ck) not in ref.cast_keys:
            issues.append(Issue("ERROR", "REF_CAST_KEY", f"{location}.cast_keys", f"Unknown cast_key {ck!r}"))

    is_npc_event = bool(rec.get("npc_capable", False)) or (isinstance(rec.get("npc"), bool) and rec["npc"])
    if domain == "events_stories":
        is_repeatable = story_is_repeatable
    else:
        is_repeatable = not (bool(rec.get("once_per_life", False)) or bool(rec.get("once_per_world", False)))

    title_vi_toks = _validate_text_string(
        rec.get("title"), lang="vi", location=f"{location}.title",
        allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_title,
    )
    text_vi_toks = _validate_text_string(
        rec.get("text"), lang="vi", location=f"{location}.text",
        allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_text,
    )
    log_vi_toks: set[str] | None = None
    if "log" in rec:
        log_vi_toks = _validate_text_string(
            rec.get("log"), lang="vi", location=f"{location}.log",
            allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_text,
        )

    choices = rec.get("choices")
    if not isinstance(choices, list):
        issues.append(Issue("ERROR", "CHOICES_TYPE", location, "choices must be an array"))
        return
    if not (min_ch <= len(choices) <= max_ch):
        issues.append(Issue("ERROR", "CHOICES_COUNT", location, f"Choice count {len(choices)} outside {min_ch}..{max_ch}"))

    free_unconditional_exists = False
    choice_vi_tokens: list[dict[str, set[str]]] = []

    for ci, ch in enumerate(choices):
        cloc = f"{location}.choices[{ci}]"
        if not isinstance(ch, dict):
            issues.append(Issue("ERROR", "CHOICE_TYPE", cloc, "Choice must be an object"))
            choice_vi_tokens.append({})
            continue

        for rk in RUNTIME_ONLY_CHOICE_KEYS:
            if rk in ch:
                issues.append(Issue("ERROR", "CONTRACT4_RUNTIME_KEY", cloc, f"Runtime-only key {rk!r} must not be authored"))

        lbl_toks = _validate_text_string(
            ch.get("label"), lang="vi", location=f"{cloc}.label",
            allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_title,
        )

        for tag in ch.get("tags", []) if isinstance(ch.get("tags"), list) else []:
            if str(tag) not in allowed_tags:
                issues.append(Issue("ERROR", "CHOICE_TAG", cloc, f"Unknown choice tag {tag!r}"))

        sc = ch.get("show_conditions")
        has_sc = False
        if "show_conditions" in ch:
            if not isinstance(sc, dict):
                issues.append(Issue("ERROR", "SHOW_COND_TYPE", cloc, "show_conditions must be an object"))
                sc = {}
            else:
                has_sc = bool(sc)
                _validate_condition_ast(sc, f"{cloc}.show_conditions", ref, issues)

        if "visible_when_locked" in ch and not isinstance(ch["visible_when_locked"], bool):
            issues.append(Issue("ERROR", "CONTRACT4_VWL_TYPE", cloc, "visible_when_locked must be boolean"))
        vwl_on = isinstance(ch.get("visible_when_locked"), bool) and ch["visible_when_locked"]
        if vwl_on:
            if not has_sc:
                issues.append(Issue("ERROR", "CONTRACT4_EMPTY_COND", cloc, "visible_when_locked=true requires non-empty show_conditions"))
            if is_npc_event:
                issues.append(Issue("ERROR", "CONTRACT4_NPC_EVENT", cloc, "visible_when_locked=true is forbidden on npc_capable events"))

        has_h_vi = "lock_hint_vi" in ch
        has_h_en = "lock_hint_en" in ch
        if has_h_vi != has_h_en:
            issues.append(Issue("ERROR", "CONTRACT4_HINT_PAIR", cloc, "lock_hint_vi and lock_hint_en must be provided as a pair"))
        for hk_name, hlang in (("lock_hint_vi", "vi"), ("lock_hint_en", "en")):
            if hk_name in ch:
                hv = ch[hk_name]
                _validate_text_string(
                    hv, lang=hlang, location=f"{cloc}.{hk_name}",
                    allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=MAX_LOCK_HINT_CHARS,
                )
                if isinstance(hv, str) and hv.strip():
                    s_hv = hv.strip()
                    if s_hv.count(":") != 1:
                        issues.append(
                            Issue(
                                "ERROR",
                                "CONTRACT4_HINT_COLON",
                                f"{cloc}.{hk_name}",
                                f"lock_hint must have exact count(':') == 1 (got {s_hv.count(':')}): {s_hv!r}",
                            )
                        )
                    prefix_pat = r"^Cần(\s+[^:]+)?:\s*" if hlang == "vi" else r"^Requires(\s+[^:]+)?:\s*"
                    if not re.match(prefix_pat, s_hv):
                        issues.append(
                            Issue(
                                "ERROR",
                                "CONTRACT4_HINT_PREFIX",
                                f"{cloc}.{hk_name}",
                                f"lock_hint_{hlang} must start with {'Cần...:' if hlang == 'vi' else 'Requires...:'} (got {s_hv!r})",
                            )
                        )
                    after = s_hv.split(":", 1)[1] if ":" in s_hv else s_hv
                    for bad in BAD_LOCK_HINT_SUBSTRS:
                        if bad in after.lower():
                            issues.append(
                                Issue(
                                    "ERROR",
                                    "CONTRACT4_HINT_STRAY_LABEL",
                                    f"{cloc}.{hk_name}",
                                    f"lock_hint contains forbidden secondary label {bad!r} after prefix",
                                )
                            )

        if vwl_on and has_sc and isinstance(sc, dict) and _has_opaque_predicate(sc) and not (has_h_vi and has_h_en):
            issues.append(
                Issue(
                    "ERROR",
                    "CONTRACT4_OPAQUE_HINT",
                    cloc,
                    "visible_when_locked with opaque predicate (has_flag/person_alive/var_cmp/not) requires lock_hint_vi and lock_hint_en",
                )
            )

        chk = ch.get("check", {"type": "none"})
        if not isinstance(chk, dict):
            issues.append(Issue("ERROR", "CHECK_TYPE", cloc, "check must be an object"))
            chk = {"type": "none"}
        chk_type = str(chk.get("type", "none"))
        if chk_type not in {"none", "stat", "combat"}:
            issues.append(Issue("ERROR", "CHECK_UNKNOWN", cloc, f"Unknown check type {chk_type!r}"))
        elif chk_type == "stat":
            st = str(chk.get("stat", ""))
            if st not in allowed_stats:
                issues.append(Issue("ERROR", "CHECK_STAT", cloc, f"Unknown check stat {st!r}"))
            diff = chk.get("difficulty")
            if not isinstance(diff, (int, float)) or isinstance(diff, bool) or not (diff_min <= float(diff) <= diff_max):
                issues.append(Issue("ERROR", "CHECK_DIFFICULTY", cloc, f"Stat check difficulty {diff!r} outside {diff_min}..{diff_max}"))
        elif chk_type == "combat":
            extra_keys = set(chk.keys()) - VALID_COMBAT_CHECK_KEYS
            if extra_keys:
                issues.append(Issue("ERROR", "COMBAT_CHECK_KEYS", cloc, f"Unexpected keys in combat check: {sorted(extra_keys)}"))
            enemy = str(chk.get("enemy", "")).strip()
            if enemy not in VALID_COMBAT_ENEMIES:
                issues.append(Issue("ERROR", "COMBAT_ENEMY", cloc, f"Combat check enemy must be 'event_npc' or 'other', got {enemy!r}"))
            if enemy == "event_npc" and not (has_event_npc or story_has_other_scope):
                issues.append(Issue("ERROR", "COMBAT_NO_OPPONENT", cloc, "Combat check enemy='event_npc' requires a non-'none' npc on event"))
            if enemy == "other" and not (has_event_npc or story_has_other_scope):
                issues.append(Issue("ERROR", "COMBAT_NO_OPPONENT", cloc, "Combat check enemy='other' requires story scopes.other or event npc"))
            if "situation" in chk and str(chk["situation"]) not in VALID_COMBAT_SITUATIONS:
                issues.append(Issue("ERROR", "COMBAT_SITUATION", cloc, f"Invalid combat situation {chk['situation']!r}"))
            if "mercy_allowed" in chk and not isinstance(chk["mercy_allowed"], bool):
                issues.append(Issue("ERROR", "COMBAT_MERCY", cloc, "combat.mercy_allowed must be boolean"))
            if "no_heal" in chk and not isinstance(chk["no_heal"], bool):
                issues.append(Issue("ERROR", "COMBAT_NO_HEAL", cloc, "combat.no_heal must be boolean"))
            if isinstance(ch.get("label"), str):
                _validate_combat_prose_rules(ch["label"], f"{cloc}.label", issues)

        ch_can_resolve_sect = ev_can_resolve_sect or _cond_requires_has_sect(sc)

        suc = ch.get("success")
        suc_toks: set[str] = set()
        if not isinstance(suc, dict):
            issues.append(Issue("ERROR", "OUTCOME_SUCCESS", cloc, "Missing 'success' object"))
        else:
            suc_toks = _validate_text_string(
                suc.get("text"), lang="vi", location=f"{cloc}.success.text",
                allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_text,
            )
            if chk_type == "combat" and isinstance(suc.get("text"), str):
                _validate_combat_prose_rules(suc["text"], f"{cloc}.success.text", issues)
            sfx = suc.get("effects", [])
            if not isinstance(sfx, list):
                issues.append(Issue("ERROR", "FX_LIST", f"{cloc}.success.effects", "effects must be an array"))
            else:
                if len(sfx) > max_fx:
                    issues.append(Issue("ERROR", "FX_BUDGET_CAP", f"{cloc}.success.effects", f"{len(sfx)} effects exceeds max {max_fx}"))
                for fi, fx in enumerate(sfx):
                    _validate_event_effect(
                        fx, is_npc_event, is_repeatable, f"{cloc}.success.effects[{fi}]", ref, issues,
                        has_bound_npc=has_bound_npc,
                        ev_npc_mode=ev_npc_mode,
                        story_other_scope_mode=story_other_scope_mode,
                        can_resolve_sect=ch_can_resolve_sect,
                    )

        fail = ch.get("failure")
        fail_toks: set[str] | None = None
        if chk_type in ("stat", "combat") and not isinstance(fail, dict):
            issues.append(Issue("ERROR", "OUTCOME_FAILURE_REQUIRED", cloc, f"{chk_type} check choice requires a 'failure' object"))
        if "failure" in ch:
            if not isinstance(fail, dict):
                issues.append(Issue("ERROR", "OUTCOME_FAILURE", cloc, "failure must be an object"))
            else:
                fail_toks = _validate_text_string(
                    fail.get("text"), lang="vi", location=f"{cloc}.failure.text",
                    allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_text,
                )
                if chk_type == "combat" and isinstance(fail.get("text"), str):
                    _validate_combat_prose_rules(fail["text"], f"{cloc}.failure.text", issues)
                ffx = fail.get("effects", [])
                if not isinstance(ffx, list):
                    issues.append(Issue("ERROR", "FX_LIST", f"{cloc}.failure.effects", "effects must be an array"))
                else:
                    if len(ffx) > max_fx:
                        issues.append(Issue("ERROR", "FX_BUDGET_CAP", f"{cloc}.failure.effects", f"{len(ffx)} effects exceeds max {max_fx}"))
                    for fi, fx in enumerate(ffx):
                        _validate_event_effect(
                            fx, is_npc_event, is_repeatable, f"{cloc}.failure.effects[{fi}]", ref, issues,
                            has_bound_npc=has_bound_npc,
                            ev_npc_mode=ev_npc_mode,
                            story_other_scope_mode=story_other_scope_mode,
                            can_resolve_sect=ch_can_resolve_sect,
                        )

        always_fx = ch.get("always", [])
        if not isinstance(always_fx, list):
            issues.append(Issue("ERROR", "FX_LIST", f"{cloc}.always", "always must be an array"))
            always_fx = []
        if len(always_fx) > max_fx:
            issues.append(Issue("ERROR", "FX_BUDGET_CAP", f"{cloc}.always", f"{len(always_fx)} effects exceeds max {max_fx}"))
        has_money_cost = False
        for fi, fx in enumerate(always_fx):
            _validate_event_effect(
                fx, is_npc_event, is_repeatable, f"{cloc}.always[{fi}]", ref, issues,
                has_bound_npc=has_bound_npc,
                ev_npc_mode=ev_npc_mode,
                story_other_scope_mode=story_other_scope_mode,
                can_resolve_sect=ch_can_resolve_sect,
            )
            if isinstance(fx, dict):
                ft_a = str(fx.get("type", ""))
                if ft_a == "linh_thach":
                    amt = fx.get("amount", 0)
                    if isinstance(amt, (int, float)) and not isinstance(amt, bool) and float(amt) < 0.0:
                        has_money_cost = True
                if chk_type in ("combat", "stat"):
                    if ft_a == "set_flag":
                        if str(fx.get("scope", "")) == "world" or str(fx.get("flag", "")).startswith("ov_"):
                            issues.append(
                                Issue(
                                    "ERROR",
                                    "CHECK_ALWAYS_WORLD_FLAG",
                                    f"{cloc}.always[{fi}]",
                                    f"{chk_type} check choice must not place world/ov_* set_flag {fx.get('flag')!r} in 'always' (move to success.effects)",
                                )
                            )
                        else:
                            issues.append(
                                Issue(
                                    "ERROR",
                                    "CHECK_ALWAYS_POSITIVE_REWARD",
                                    f"{cloc}.always[{fi}]",
                                    f"{chk_type} check choice must not place set_flag {fx.get('flag')!r} in 'always' (move to success.effects or failure.effects)",
                                )
                            )
                    elif ft_a == "var_add":
                        va_raw = fx.get("amount", fx.get("delta", 0))
                        if isinstance(va_raw, (int, float)) and not isinstance(va_raw, bool) and float(va_raw) > 0:
                            issues.append(
                                Issue(
                                    "ERROR",
                                    "CHECK_ALWAYS_POSITIVE_VAR_ADD",
                                    f"{cloc}.always[{fi}]",
                                    f"{chk_type} check choice must not place positive var_add ({fx.get('var')!r} +{va_raw}) in 'always' (move to success.effects)",
                                )
                            )
                    else:
                        pos_reason = _check_always_positive_reward_reason(fx)
                        if pos_reason is not None:
                            issues.append(
                                Issue(
                                    "ERROR",
                                    "CHECK_ALWAYS_POSITIVE_REWARD",
                                    f"{cloc}.always[{fi}]",
                                    f"{chk_type} check choice must not place positive reward {pos_reason} in 'always' (move to success.effects)",
                                )
                            )

        if not has_sc and not has_money_cost:
            free_unconditional_exists = True

        ct_rec: dict[str, set[str]] = {"label": lbl_toks, "success": suc_toks}
        if fail_toks is not None:
            ct_rec["failure"] = fail_toks
        choice_vi_tokens.append(ct_rec)

    if not free_unconditional_exists:
        issues.append(Issue("ERROR", "EVENT_SOFTLOCK", location, "Event must have >= 1 unconditional, zero-linh_thach-cost choice"))

    for loc_code, lmap in (("vi", l10n_vi_map), ("en", l10n_en_map)):
        lloc = f"l10n_{loc_code}.{domain}.{eid}"
        lrec = lmap.get(eid)
        if not isinstance(lrec, dict):
            issues.append(Issue("ERROR", "L10N_MISSING", lloc, f"Missing {loc_code} L10n record for event {eid!r}"))
            continue
        lt_toks = _validate_text_string(
            lrec.get("title"), lang=loc_code, location=f"{lloc}.title",
            allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_title,
        )
        lx_toks = _validate_text_string(
            lrec.get("text"), lang=loc_code, location=f"{lloc}.text",
            allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_text,
        )
        if loc_code == "en":
            _check_token_parity(title_vi_toks, lt_toks, f"{lloc}.title", issues)
            _check_token_parity(text_vi_toks, lx_toks, f"{lloc}.text", issues)
        if log_vi_toks is not None:
            ll_toks = _validate_text_string(
                lrec.get("log"), lang=loc_code, location=f"{lloc}.log",
                allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_text,
            )
            if loc_code == "en":
                _check_token_parity(log_vi_toks, ll_toks, f"{lloc}.log", issues)

        lchoices = lrec.get("choices")
        if not isinstance(lchoices, list) or len(lchoices) != len(choices):
            issues.append(
                Issue(
                    "ERROR",
                    "L10N_CHOICES_COUNT",
                    lloc,
                    f"Expected {len(choices)} choices in {loc_code} overlay, got {len(lchoices) if isinstance(lchoices, list) else type(lchoices).__name__}",
                )
            )
            continue
        for ci, (bch, lch) in enumerate(zip(choices, lchoices)):
            lcloc = f"{lloc}.choices[{ci}]"
            if not isinstance(lch, dict) or not isinstance(bch, dict):
                issues.append(Issue("ERROR", "L10N_CHOICE_TYPE", lcloc, "Choice must be an object"))
                continue
            is_combat = isinstance(bch.get("check"), dict) and bch["check"].get("type") == "combat"
            cl_toks = _validate_text_string(
                lch.get("label"), lang=loc_code, location=f"{lcloc}.label",
                allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_title,
            )
            if is_combat and isinstance(lch.get("label"), str):
                _validate_combat_prose_rules(lch["label"], f"{lcloc}.label", issues)
            lsuc = lch.get("success")
            lsuc_txt = lsuc.get("text") if isinstance(lsuc, dict) else None
            cs_toks = _validate_text_string(
                lsuc_txt, lang=loc_code, location=f"{lcloc}.success.text",
                allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_text,
            )
            if is_combat and isinstance(lsuc_txt, str):
                _validate_combat_prose_rules(lsuc_txt, f"{lcloc}.success.text", issues)
            if loc_code == "en":
                _check_token_parity(choice_vi_tokens[ci].get("label", set()), cl_toks, f"{lcloc}.label", issues)
                _check_token_parity(choice_vi_tokens[ci].get("success", set()), cs_toks, f"{lcloc}.success.text", issues)
            if "failure" in bch:
                lfail = lch.get("failure")
                lfail_txt = lfail.get("text") if isinstance(lfail, dict) else None
                cf_toks = _validate_text_string(
                    lfail_txt, lang=loc_code, location=f"{lcloc}.failure.text",
                    allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=max_text,
                )
                if is_combat and isinstance(lfail_txt, str):
                    _validate_combat_prose_rules(lfail_txt, f"{lcloc}.failure.text", issues)
                if loc_code == "en":
                    _check_token_parity(choice_vi_tokens[ci].get("failure", set()), cf_toks, f"{lcloc}.failure.text", issues)


def _cmp_int(a: int, op: str, b: int) -> bool:
    if op == ">=":
        return a >= b
    if op == ">":
        return a > b
    if op == "<=":
        return a <= b
    if op == "<":
        return a < b
    if op in ("==", "="):
        return a == b
    if op == "!=":
        return a != b
    return a >= b


def _eval_story_cond_3val(
    cond: Any,
    svars: dict[str, int],
    sflags: frozenset[str],
) -> bool | None:
    """Three-valued evaluator for story-scoped show_conditions:
    True = definitely satisfied in this story state,
    False = definitely unsatisfied in this story state,
    None = depends on external world/player state (may be either True or False).
    """
    if not isinstance(cond, dict) or not cond:
        return True
    ctype = str(cond.get("type", ""))
    if ctype == "all":
        items = cond.get("items", [])
        if not isinstance(items, list) or not items:
            return True
        vals = [_eval_story_cond_3val(x, svars, sflags) for x in items]
        if any(v is False for v in vals):
            return False
        if all(v is True for v in vals):
            return True
        return None
    if ctype == "any":
        items = cond.get("items", [])
        if not isinstance(items, list) or not items:
            return False
        vals = [_eval_story_cond_3val(x, svars, sflags) for x in items]
        if any(v is True for v in vals):
            return True
        if all(v is False for v in vals):
            return False
        return None
    if ctype == "not":
        sub = _eval_story_cond_3val(cond.get("item", cond.get("cond")), svars, sflags)
        return None if sub is None else (not sub)
    if ctype == "has_flag":
        if str(cond.get("scope", "root")) == "story":
            fname = str(cond.get("flag", cond.get("value", "")))
            return fname in sflags
        return None
    if ctype == "var_cmp":
        if str(cond.get("scope", "root")) == "story":
            vname = str(cond.get("var", ""))
            cur = svars.get(vname, 0)
            return _cmp_int(cur, str(cond.get("op", ">=")), int(cond.get("value", 0)))
        return None
    return None


def _apply_story_state_fx(
    fx_list: list[Any],
    svars: dict[str, int],
    sflags: frozenset[str],
    var_bounds: dict[str, tuple[int, int]],
) -> tuple[dict[str, int], frozenset[str], str, bool]:
    nv = dict(svars)
    nf = set(sflags)
    nxt_stage = ""
    ended = False
    for fx in fx_list:
        if not isinstance(fx, dict):
            continue
        ft = str(fx.get("type", ""))
        sc = str(fx.get("scope", "root"))
        if ft == "set_flag" and sc == "story":
            fn = str(fx.get("flag", "")).strip()
            if fn:
                if fx.get("value", True) is False:
                    nf.discard(fn)
                else:
                    nf.add(fn)
        elif ft == "clear_flag" and sc == "story":
            fn = str(fx.get("flag", "")).strip()
            if fn:
                nf.discard(fn)
        elif ft == "var_add" and sc == "story":
            vn = str(fx.get("var", "")).strip()
            if vn:
                amt = int(fx.get("amount", 0) or 0)
                lo, hi = var_bounds.get(vn, (-100, 100))
                if "min" in fx:
                    lo = int(fx["min"])
                if "max" in fx:
                    hi = int(fx["max"])
                nv[vn] = max(lo, min(hi, nv.get(vn, 0) + amt))
        elif ft == "var_set" and sc == "story":
            vn = str(fx.get("var", "")).strip()
            if vn:
                val = int(fx.get("value", 0) or 0)
                lo, hi = var_bounds.get(vn, (-100, 100))
                if "min" in fx:
                    lo = int(fx["min"])
                if "max" in fx:
                    hi = int(fx["max"])
                nv[vn] = max(lo, min(hi, val))
        elif ft == "story_stage":
            nxt_stage = str(fx.get("stage", "")).strip()
        elif ft == "story_end":
            ended = True
    return nv, frozenset(nf), nxt_stage, ended


def _validate_story_stateful_bfs_and_alive_guards(
    story: dict[str, Any],
    location: str,
    stage_ids: list[str],
    stage_to_ev: dict[str, str],
    reachable: set[str],
    other_cast_key: str,
    all_story_events: dict[str, dict[str, Any]],
    issues: list[Issue],
) -> None:
    # 1. person_alive guard check for scopes.other & mandatory stage cast_key NPCs
    start_cond = (story.get("start") or {}).get("conditions") if isinstance(story.get("start"), dict) else None
    start_alive_keys = _extract_conjunctive_person_alive_keys(start_cond)
    stage_def_by_id: dict[str, dict[str, Any]] = {
        str(st.get("id", "")).strip(): st
        for st in (story.get("stages") or [])
        if isinstance(st, dict) and str(st.get("id", "")).strip()
    }
    if other_cast_key and other_cast_key not in start_alive_keys:
        issues.append(
            Issue(
                "ERROR",
                "STORY_MISSING_PERSON_ALIVE",
                f"{location}.start.conditions",
                f"Story scopes.other cast_key {other_cast_key!r} lacks a person_alive guard in start.conditions",
            )
        )
    for stid in stage_ids:
        if stid not in reachable:
            continue
        evid = stage_to_ev.get(stid, "")
        ev = all_story_events.get(evid)
        if not isinstance(ev, dict):
            continue
        ev_npc = ev.get("npc") if isinstance(ev.get("npc"), dict) else {}
        if str(ev_npc.get("mode", "")).strip() == "cast_key":
            ck = str(ev_npc.get("key", ev_npc.get("cast_key", ""))).strip()
            if ck and ck != other_cast_key:
                st_alive = _extract_conjunctive_person_alive_keys(stage_def_by_id.get(stid, {}).get("conditions"))
                if ck not in start_alive_keys and ck not in st_alive:
                    issues.append(
                        Issue(
                            "ERROR",
                            "STORY_MISSING_PERSON_ALIVE",
                            f"{location}.start.conditions",
                            f"Reachable stage {stid!r} ({evid}) cast_key {ck!r} lacks a person_alive guard in start.conditions",
                        )
                    )

    # 2. Bounded stateful (stage_id, vars_tuple, flags_frozenset) BFS from stages[0]
    vdefs = story.get("variables", {}) if isinstance(story.get("variables"), dict) else {}
    var_bounds: dict[str, tuple[int, int]] = {}
    init_vars: dict[str, int] = {}
    for vk, vd in vdefs.items():
        if isinstance(vd, dict):
            lo = int(vd.get("min", -100))
            hi = int(vd.get("max", 100))
            var_bounds[str(vk)] = (lo, hi)
            init_vars[str(vk)] = max(lo, min(hi, int(vd.get("init", 0))))

    stage_set = set(stage_ids)
    start_stage = stage_ids[0]

    def _pack(stid: str, vd: dict[str, int], fl: frozenset[str]) -> tuple[str, tuple[tuple[str, int], ...], frozenset[str]]:
        return (stid, tuple(sorted(vd.items())), fl)

    init_flags: frozenset[str] = frozenset()
    q: deque[tuple[str, dict[str, int], frozenset[str]]] = deque()
    visited: set[tuple[str, tuple[tuple[str, int], ...], frozenset[str]]] = set()
    start_stage_cond = stage_def_by_id.get(start_stage, {}).get("conditions")
    if _eval_story_cond_3val(start_stage_cond, init_vars, init_flags) is not False:
        q.append((start_stage, init_vars, init_flags))
        visited.add(_pack(start_stage, init_vars, init_flags))
    choice_ever_sat: set[tuple[str, int]] = set()
    corridor_sample: dict[str, tuple[dict[str, int], list[str], int]] = {}
    bfs_reached_stages: set[str] = set()

    while q and len(visited) < ACT8_STATEFUL_BFS_CAP:
        stid, vd, fl = q.popleft()
        bfs_reached_stages.add(stid)
        evid = stage_to_ev.get(stid, "")
        ev = all_story_events.get(evid)
        if not isinstance(ev, dict):
            continue
        choices = ev.get("choices")
        if not isinstance(choices, list):
            continue
        guaranteed_selectable = 0
        for ci, ch in enumerate(choices):
            if not isinstance(ch, dict):
                continue
            ev_res = _eval_story_cond_3val(ch.get("show_conditions"), vd, fl)
            if ev_res is True:
                guaranteed_selectable += 1
            if ev_res is not False:
                choice_ever_sat.add((stid, ci))
                alw = ch.get("always", []) if isinstance(ch.get("always"), list) else []
                chk = ch.get("check") if isinstance(ch.get("check"), dict) else {}
                chk_type = str(chk.get("type", "none"))
                oks = ("success", "failure") if chk_type in ("stat", "combat") else ("success",)
                for ok in oks:
                    oc = ch.get(ok)
                    ofxs = oc.get("effects", []) if isinstance(oc, dict) and isinstance(oc.get("effects"), list) else []
                    nv, nf, nxt, ended = _apply_story_state_fx(list(alw) + list(ofxs), vd, fl, var_bounds)
                    if nxt and nxt in stage_set and not ended:
                        nxt_cond = stage_def_by_id.get(nxt, {}).get("conditions")
                        if _eval_story_cond_3val(nxt_cond, nv, nf) is False:
                            continue
                        key = _pack(nxt, nv, nf)
                        if key not in visited and len(visited) < ACT8_STATEFUL_BFS_CAP:
                            visited.add(key)
                            q.append((nxt, nv, nf))
        if guaranteed_selectable < 2 and stid not in corridor_sample:
            corridor_sample[stid] = (dict(vd), sorted(fl), guaranteed_selectable)

    if len(visited) < ACT8_STATEFUL_BFS_CAP:
        for stid in stage_ids:
            if stid in reachable and stid not in bfs_reached_stages:
                issues.append(
                    Issue(
                        "ERROR",
                        "STORY_UNREACHABLE_STAGE",
                        f"{location} (stage={stid})",
                        f"Stage {stid!r} conditions are never satisfied in any reachable (variables, story_flags) state from {start_stage!r}",
                    )
                )

    for stid in stage_ids:
        if stid not in bfs_reached_stages:
            continue
        evid = stage_to_ev.get(stid, "")
        ev = all_story_events.get(evid)
        if not isinstance(ev, dict):
            continue
        choices = ev.get("choices") if isinstance(ev.get("choices"), list) else []
        for ci, ch in enumerate(choices):
            if isinstance(ch, dict) and (stid, ci) not in choice_ever_sat:
                issues.append(
                    Issue(
                        "ERROR",
                        "STORY_UNREACHABLE_CHOICE",
                        f"{location} ({evid}.choices[{ci}])",
                        f"Choice show_conditions is never satisfied in any reachable (variables, story_flags) state from {start_stage!r}",
                    )
                )
        if stid in corridor_sample:
            vd_s, fl_s, cnt_s = corridor_sample[stid]
            issues.append(
                Issue(
                    "ERROR",
                    "STORY_ONE_CHOICE_CORRIDOR",
                    f"{location} (stage={stid}, ev={evid})",
                    f"Reachable 1-choice corridor: only {cnt_s} guaranteed-selectable choice(s) in state vars={vd_s}, flags={fl_s}",
                )
            )


def _compute_story_play_depth(start_stage: str, any_edges: dict[str, set[str]], end_node: str) -> int:
    """Computes longest simple-path play-depth (stages visited from start_stage to end_node)."""
    best = 0

    def _dfs(node: str, visited: set[str], depth: int) -> None:
        nonlocal best
        for nxt in any_edges.get(node, ()):
            if nxt == end_node:
                if depth > best:
                    best = depth
            elif nxt not in visited:
                visited.add(nxt)
                _dfs(nxt, visited, depth + 1)
                visited.remove(nxt)

    _dfs(start_stage, {start_stage}, 1)
    return best


def _validate_story_record_and_dfs(
    story: dict[str, Any],
    location: str,
    ref: LiveRef,
    all_story_events: dict[str, dict[str, Any]],
    l10n_vi_map: dict[str, Any],
    l10n_en_map: dict[str, Any],
    issues: list[Issue],
) -> int:
    sid = str(story.get("id", "")).strip()
    if not sid:
        issues.append(Issue("ERROR", "STORY_ID", location, "Story missing 'id'"))
        return 0

    cb = ref.budgets.get("chain_budgets", {})
    m_max = float(cb.get("m_story_max", 3.0))
    items_cap = int(cb.get("story_items_max", 4))

    mult = float(story.get("budget_mult", 1.5))
    if mult <= 0.0 or mult > m_max:
        issues.append(Issue("ERROR", "STORY_BUDGET_MULT", location, f"budget_mult {mult} outside (0, {m_max}]"))
    imax = int(story.get("items_max", 2))
    if imax < 0 or imax > items_cap:
        issues.append(Issue("ERROR", "STORY_ITEMS_MAX", location, f"items_max {imax} outside 0..{items_cap}"))

    vi_toks_map: dict[str, set[str]] = {}
    for fld, mlen in (("name", 80), ("log_done", 900), ("log_failed", 900), ("log_timeout", 900)):
        vi_toks_map[fld] = _validate_text_string(
            story.get(fld), lang="vi", location=f"{location}.{fld}",
            allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=mlen,
        )

    for loc_code, lmap in (("vi", l10n_vi_map), ("en", l10n_en_map)):
        lloc = f"l10n_{loc_code}.events_stories.{sid}"
        lrec = lmap.get(sid)
        if not isinstance(lrec, dict):
            issues.append(Issue("ERROR", "L10N_MISSING", lloc, f"Missing {loc_code} L10n record for story {sid!r}"))
            continue
        for fld, mlen in (("name", 80), ("log_done", 900), ("log_failed", 900), ("log_timeout", 900)):
            lt = _validate_text_string(
                lrec.get(fld), lang=loc_code, location=f"{lloc}.{fld}",
                allowed_tokens=EVENT_TOKENS, allow_var_token=True, ref=ref, issues=issues, max_len=mlen,
            )
            if loc_code == "en":
                _check_token_parity(vi_toks_map[fld], lt, f"{lloc}.{fld}", issues)

    # Start & early-realm on_arrive hijack guard
    start = story.get("start")
    if isinstance(start, dict) and "conditions" in start:
        _validate_condition_ast(start["conditions"], f"{location}.start.conditions", ref, issues)
        if str(start.get("mode", "")) == "hook" and str(start.get("hook", "")) == "on_arrive":
            scond = start.get("conditions")
            top_items = _top_and_items(scond)
            has_pk_or_owner = any(it.get("type") in ("place_kind", "place_owner") for it in top_items)
            ctypes = _cond_types(scond)
            has_safe_gate = any(
                (it.get("type") == "year_min" and int(it.get("value", 0) or 0) > 1200)
                or it.get("type") == "has_flag"
                or (it.get("type") == "has_sect" and it.get("value") is True)
                or (
                    it.get("type") == "realm_min"
                    and (
                        (isinstance(it.get("value"), int) and it["value"] >= 2)
                        or (isinstance(it.get("value"), str) and it["value"] in ("ket_dan", "nguyen_anh", "hoa_than"))
                    )
                )
                for it in top_items
            )
            if not has_safe_gate and not has_pk_or_owner:
                s_dump = json.dumps(scond, ensure_ascii=False)
                if "region_id" not in ctypes or '"2"' in s_dump:
                    issues.append(
                        Issue(
                            "ERROR",
                            "ON_ARRIVE_PLACE_KIND",
                            f"{location}.start.conditions",
                            "Early-realm (<=1) on_arrive story touching region 2 or any region must include a top-level place_kind or place_owner filter",
                        )
                    )

    scopes = story.get("scopes", {})
    other_scope: dict[str, Any] = {}
    if isinstance(scopes, dict):
        for sc_name, sc_def in scopes.items():
            if not isinstance(sc_def, dict):
                continue
            if sc_name == "other":
                other_scope = sc_def
            smode = str(sc_def.get("mode", "")).strip()
            skey = str(sc_def.get("key", "")).strip()
            if smode not in VALID_STORY_SCOPE_MODES:
                issues.append(
                    Issue(
                        "ERROR",
                        "STORY_SCOPE_MODE",
                        f"{location}.scopes.{sc_name}",
                        f"Invalid story scope mode {smode!r} (valid: {sorted(VALID_STORY_SCOPE_MODES)})",
                    )
                )
            if smode == "cast_key" and skey not in ref.cast_keys:
                issues.append(Issue("ERROR", "REF_CAST_KEY", f"{location}.scopes.{sc_name}", f"Unknown cast_key {skey!r}"))
            elif smode == "named_key" and skey not in ref.sect_keys:
                issues.append(Issue("ERROR", "REF_SECT", f"{location}.scopes.{sc_name}", f"Unknown sect key {skey!r}"))
            if "archetype" in sc_def:
                arch_s = str(sc_def.get("archetype", "")).strip()
                if arch_s and arch_s not in ref.archetype_ids:
                    issues.append(
                        Issue("ERROR", "REF_ARCHETYPE", f"{location}.scopes.{sc_name}.archetype", f"Unknown scope archetype {arch_s!r} (valid: {sorted(ref.archetype_ids)})")
                    )

    other_is_named_or_cast = bool(
        other_scope
        and (str(other_scope.get("mode", "")).strip() == "cast_key" or _is_non_empty_str(other_scope.get("name", "")))
    )
    other_cast_key = (
        str(other_scope.get("key", "")).strip()
        if str(other_scope.get("mode", "")).strip() == "cast_key"
        else ""
    )

    stages = story.get("stages")
    if not isinstance(stages, list) or not stages:
        issues.append(Issue("ERROR", "STORY_STAGES", location, "Story must define >= 1 stage"))
        return 0

    if len(stages) > ACT8_MAX_STAGE_NODES:
        issues.append(
            Issue(
                "ERROR",
                "STORY_STAGE_COUNT_ACT8",
                location,
                f"Act VIII story has {len(stages)} stage nodes, exceeding branching DAG cap {ACT8_MAX_STAGE_NODES}",
            )
        )

    stage_ids: list[str] = []
    stage_to_ev: dict[str, str] = {}
    for si, st in enumerate(stages):
        sloc = f"{location}.stages[{si}]"
        if not isinstance(st, dict):
            issues.append(Issue("ERROR", "STORY_STAGE_TYPE", sloc, "Stage must be an object"))
            continue
        stid = str(st.get("id", "")).strip()
        evid = str(st.get("event_id", "")).strip()
        if not stid:
            issues.append(Issue("ERROR", "STORY_STAGE_ID", sloc, "Stage missing 'id'"))
            continue
        if stid in stage_to_ev:
            issues.append(Issue("ERROR", "STORY_STAGE_DUP", sloc, f"Duplicate stage id {stid!r}"))
        stage_ids.append(stid)
        stage_to_ev[stid] = evid
        if not evid or (evid not in all_story_events and evid not in ref.live_event_ids):
            issues.append(Issue("ERROR", "STORY_STAGE_EVENT_MISSING", sloc, f"Stage {stid!r} references missing event_id {evid!r}"))
        if "conditions" in st:
            _validate_condition_ast(st["conditions"], f"{sloc}.conditions", ref, issues)

    if not stage_ids:
        return 0

    stage_set = set(stage_ids)
    any_edges: dict[str, set[str]] = {stid: set() for stid in stage_ids}
    uncond_edges: dict[str, set[str]] = {stid: set() for stid in stage_ids}
    stage_has_complete_uncond_choice: dict[str, bool] = {stid: False for stid in stage_ids}
    END_NODE = "__END__"

    for stid in stage_ids:
        evid = stage_to_ev[stid]
        ev = all_story_events.get(evid)
        if not isinstance(ev, dict):
            continue

        ev_npc = ev.get("npc") if isinstance(ev.get("npc"), dict) else {}
        ev_npc_mode = str(ev_npc.get("mode", "")).strip()
        ev_npc_key = str(ev_npc.get("key", ev_npc.get("cast_key", ""))).strip()
        if other_cast_key and ev_npc_mode == "cast_key" and ev_npc_key == other_cast_key:
            issues.append(
                Issue(
                    "WARN",
                    "REDUNDANT_STAGE_NPC",
                    f"{location} ({evid}.npc)",
                    f"Stage event re-declares cast_key {ev_npc_key!r} already bound in story.scopes.other",
                )
            )
        ev_npc_is_named_or_cast = (
            ev_npc_mode == "cast_key"
            or _is_non_empty_str(ev_npc.get("name", ""))
            or ((not ev_npc_mode or ev_npc_mode == "none") and other_is_named_or_cast)
        )

        for ci, ch in enumerate(ev.get("choices", [])):
            if not isinstance(ch, dict):
                continue
            sc = ch.get("show_conditions")
            is_cond = isinstance(sc, dict) and bool(sc)
            always_fx = ch.get("always", []) if isinstance(ch.get("always"), list) else []
            has_cost = any(
                isinstance(fx, dict) and fx.get("type") == "linh_thach" and isinstance(fx.get("amount"), (int, float)) and float(fx["amount"]) < 0
                for fx in always_fx
            )
            is_uncond = (not is_cond) and (not has_cost)
            chk = ch.get("check") if isinstance(ch.get("check"), dict) else {}
            chk_type = str(chk.get("type", "none"))
            outcome_keys = ["success", "failure"] if chk_type in ("stat", "combat") else ["success"]

            choice_all_outcomes_progress = True
            choice_transitions_to_stage = False
            for ok in outcome_keys:
                out_d = ch.get(ok)
                out_fx = out_d.get("effects", []) if isinstance(out_d, dict) and isinstance(out_d.get("effects"), list) else []
                combined = list(always_fx) + list(out_fx)
                targets_here: list[str] = []
                for fx in combined:
                    if not isinstance(fx, dict):
                        continue
                    ft = str(fx.get("type", ""))
                    if ft == "story_stage":
                        tgt = str(fx.get("stage", "")).strip()
                        if tgt not in stage_set:
                            issues.append(
                                Issue(
                                    "ERROR",
                                    "STORY_DANGLING_STAGE",
                                    f"{location} ({evid}.choices[{ci}].{ok})",
                                    f"story_stage targets unknown stage {tgt!r}",
                                )
                            )
                        else:
                            targets_here.append(tgt)
                            choice_transitions_to_stage = True
                    elif ft == "story_end":
                        targets_here.append(END_NODE)
                if not targets_here:
                    choice_all_outcomes_progress = False
                for tgt in targets_here:
                    any_edges[stid].add(tgt)
                    if is_uncond:
                        uncond_edges[stid].add(tgt)

            # Act VIII hard guard: non-final combat check against cast_key/named avatar MUST set mercy_allowed: false
            if chk_type == "combat" and choice_transitions_to_stage:
                enemy = str(chk.get("enemy", "")).strip()
                target_is_named_or_cast = (
                    (enemy == "other" and other_is_named_or_cast)
                    or (enemy == "event_npc" and ev_npc_is_named_or_cast)
                )
                if target_is_named_or_cast:
                    if chk.get("mercy_allowed") is not False:
                        issues.append(
                            Issue(
                                "ERROR",
                                "COMBAT_MERCY_NONFINAL_CAST",
                                f"{location} ({evid}.choices[{ci}].check)",
                                "Non-final combat check against cast_key/named avatar leading into story_stage MUST set mercy_allowed: false",
                            )
                        )
                    if bool(ev.get("mercy_choice", False)):
                        issues.append(
                            Issue(
                                "ERROR",
                                "COMBAT_MERCY_NONFINAL_CAST",
                                f"{location} ({evid})",
                                "Non-final story event with cast_key/named combat MUST NOT set mercy_choice: true",
                            )
                        )

            if is_uncond and choice_all_outcomes_progress:
                stage_has_complete_uncond_choice[stid] = True

    start_stage = stage_ids[0]
    reachable: set[str] = set()
    stack = [start_stage]
    while stack:
        cur = stack.pop()
        if cur in reachable or cur == END_NODE:
            continue
        reachable.add(cur)
        for nxt in any_edges.get(cur, ()):
            if nxt != END_NODE and nxt not in reachable:
                stack.append(nxt)

    for stid in stage_ids:
        if stid not in reachable:
            issues.append(Issue("ERROR", "STORY_UNREACHABLE_STAGE", location, f"Stage {stid!r} is unreachable from start stage {start_stage!r}"))

    can_end_uncond: set[str] = {END_NODE}
    changed = True
    while changed:
        changed = False
        for stid in stage_ids:
            if stid in can_end_uncond:
                continue
            if any(nxt in can_end_uncond for nxt in uncond_edges.get(stid, ())):
                can_end_uncond.add(stid)
                changed = True

    for stid in stage_ids:
        if stid not in reachable:
            continue
        if stid in stage_to_ev and stage_to_ev[stid] in all_story_events:
            if not stage_has_complete_uncond_choice[stid]:
                issues.append(
                    Issue(
                        "ERROR",
                        "STORY_DEAD_END_CHOICE",
                        f"{location} (stage={stid}, ev={stage_to_ev[stid]})",
                        "Stage lacks an unconditional, cost-free choice that progresses (story_stage/story_end) on all check outcomes",
                    )
                )
            if stid not in can_end_uncond:
                issues.append(
                    Issue(
                        "ERROR",
                        "STORY_SOFTLOCK_CYCLE",
                        f"{location} (stage={stid})",
                        "No unconditional path from this stage reaches story_end (dead-end or unbreakable cycle)",
                    )
                )

    _validate_story_stateful_bfs_and_alive_guards(
        story, location, stage_ids, stage_to_ev, reachable, other_cast_key, all_story_events, issues
    )

    play_depth = _compute_story_play_depth(start_stage, any_edges, END_NODE) if len(stage_ids) <= ACT8_MAX_STAGE_NODES else 0
    if play_depth > 0:
        if not (ACT8_STAGE_MIN <= play_depth <= ACT8_STAGE_MAX):
            issues.append(
                Issue(
                    "ERROR",
                    "STORY_STAGE_COUNT_ACT8",
                    location,
                    f"Act VIII story play-depth (longest path to story_end) must be {ACT8_STAGE_MIN}..{ACT8_STAGE_MAX} (got play_depth={play_depth}, total_nodes={len(stage_ids)})",
                )
            )
    elif len(stage_ids) < ACT8_STAGE_MIN:
        issues.append(
            Issue(
                "ERROR",
                "STORY_STAGE_COUNT_ACT8",
                location,
                f"Act VIII story must have play-depth {ACT8_STAGE_MIN}..{ACT8_STAGE_MAX} (got only {len(stage_ids)} stage node(s))",
            )
        )
    return play_depth


# --- Quest Template Validation --------------------------------------------------------------------

def _boon_weight(cfg: dict[str, Any], rare: dict[str, Any]) -> float:
    weights = cfg.get("boon_stat_weights", {})
    total = 0.0
    for m in rare.get("mods", []) if isinstance(rare.get("mods"), list) else []:
        if isinstance(m, dict):
            sk = str(m.get("stat", ""))
            total += float(weights.get(sk, 0.0)) * float(m.get("value", 0.0))
    for sk, val in (rare.get("stats") or {}).items() if isinstance(rare.get("stats"), dict) else []:
        total += float(weights.get(str(sk), 0.0)) * float(val)
    tp = int(rare.get("tree_points", 0))
    total += tp * float(cfg.get("tree_point_w", 2.58))
    return total


def _validate_quest_template(
    tpl: dict[str, Any],
    location: str,
    ref: LiveRef,
    l10n_vi_map: dict[str, Any],
    l10n_en_map: dict[str, Any],
    issues: list[Issue],
) -> None:
    cfg = ref.quest_rules
    qid = str(tpl.get("id", "")).strip()
    if not qid:
        issues.append(Issue("ERROR", "QUEST_ID", location, "Quest template missing 'id'"))
        return

    tiers = cfg.get("tiers", {})
    tier_order = list(cfg.get("tier_order", ["errand", "ordinary", "major", "legendary"]))
    tier = str(tpl.get("tier", ""))
    if tier not in tiers:
        issues.append(Issue("ERROR", "QUEST_TIER", location, f"Unknown tier {tier!r}"))
        return
    tcfg = tiers[tier]
    tier_rank = tier_order.index(tier)

    name_vi_toks = _validate_text_string(
        tpl.get("name"), lang="vi", location=f"{location}.name",
        allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=100,
    )

    offer_texts = tpl.get("offer_text")
    offer_vi_toks: list[set[str]] = []
    if not isinstance(offer_texts, list) or not offer_texts:
        issues.append(Issue("ERROR", "QUEST_OFFER_TEXT", location, "offer_text must be a non-empty array"))
        offer_texts = []
    else:
        for oi, line in enumerate(offer_texts):
            offer_vi_toks.append(
                _validate_text_string(
                    line, lang="vi", location=f"{location}.offer_text[{oi}]",
                    allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=600,
                )
            )
        # Within-template VI anti-snowclone check
        vi_word_sets = [_tokenize_for_jaccard(str(x)) for x in offer_texts if isinstance(x, str)]
        for i in range(len(vi_word_sets)):
            for j in range(i + 1, len(vi_word_sets)):
                sim = _jaccard_similarity(vi_word_sets[i], vi_word_sets[j])
                if sim >= ACT8_SNOWCLONE_MAX_JACCARD:
                    issues.append(
                        Issue(
                            "ERROR",
                            "SNOWCLONE_QUEST_OFFER_WITHIN",
                            f"{location}.offer_text[{i}]~[{j}]",
                            f"Within-template VI offer_text Jaccard similarity {sim:.2f} >= {ACT8_SNOWCLONE_MAX_JACCARD:.2f}",
                        )
                    )

    allowed_ok = set(cfg.get("offer_kinds", []))
    offer_kinds = tpl.get("offer_kinds")
    if not isinstance(offer_kinds, list) or not offer_kinds:
        issues.append(Issue("ERROR", "QUEST_OFFER_KINDS", location, "offer_kinds must be a non-empty array"))
        offer_kinds = []
    is_board = False
    is_person_or_sect = False
    for ok in offer_kinds:
        if str(ok) not in allowed_ok:
            issues.append(Issue("ERROR", "QUEST_OFFER_KINDS", location, f"Unknown offer_kind {ok!r}"))
        if ok == "board":
            is_board = True
        if ok in ("person", "sect"):
            is_person_or_sect = True
    if is_board and not bool(tcfg.get("board_allowed", False)):
        issues.append(Issue("ERROR", "QUEST_BOARD_TIER", location, f"Board template cannot have tier {tier!r}"))

    stake_vi_toks: set[str] | None = None
    if is_person_or_sect:
        stake_vi_toks = _validate_text_string(
            tpl.get("stake_text"), lang="vi", location=f"{location}.stake_text",
            allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=600,
        )
    elif "stake_text" in tpl and tpl["stake_text"]:
        stake_vi_toks = _validate_text_string(
            tpl.get("stake_text"), lang="vi", location=f"{location}.stake_text",
            allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=600,
        )

    allowed_places = set(cfg.get("allowed_place_kinds", []))
    for pk in tpl.get("place_kinds", ["any"]) if isinstance(tpl.get("place_kinds", ["any"]), list) else []:
        if str(pk) not in allowed_places:
            issues.append(Issue("ERROR", "QUEST_PLACE_KIND", location, f"Unknown place_kind {pk!r}"))

    allowed_binds = set(cfg.get("allowed_slot_binds", []))
    slots = tpl.get("slots", {})
    if isinstance(slots, dict):
        for sname, sdef in slots.items():
            if not isinstance(sdef, dict):
                issues.append(Issue("ERROR", "QUEST_SLOT", f"{location}.slots.{sname}", "Slot must be an object"))
                continue
            bkind = str(sdef.get("bind", ""))
            if bkind not in allowed_binds:
                issues.append(Issue("ERROR", "QUEST_SLOT_BIND", f"{location}.slots.{sname}", f"Unknown slot bind {bkind!r}"))
            if is_board and sname == "adversary" and bkind != "none" and not bool(sdef.get("optional", False)):
                issues.append(Issue("ERROR", "QUEST_BOARD_ADVERSARY", f"{location}.slots.adversary", "Board template cannot require an adversary slot"))
            if bkind == "cast_key":
                ck = str(sdef.get("cast_key", sdef.get("key", ""))).strip()
                if ck not in ref.cast_keys:
                    issues.append(Issue("ERROR", "REF_CAST_KEY", f"{location}.slots.{sname}", f"Unknown cast_key {ck!r}"))
            if "calling" in sdef:
                cal = str(sdef["calling"]).strip().lower()
                if cal and cal not in ref.calling_ids:
                    issues.append(Issue("ERROR", "REF_CALLING", f"{location}.slots.{sname}", f"Unknown calling {sdef['calling']!r}"))
            if bkind == "named_continent_id":
                cid = sdef.get("continent_id", sdef.get("id"))
                if not isinstance(cid, int) or cid not in ref.place_cids:
                    issues.append(Issue("ERROR", "REF_PLACE_CID", f"{location}.slots.{sname}", f"Unknown place continent_id {cid!r}"))

    max_r = len(ref.realm_ids) - 1
    rmin = int(tpl.get("realm_min", 0))
    rmax = int(tpl.get("realm_max", max_r))
    if rmin < 0 or rmax > max_r or rmin > rmax:
        issues.append(Issue("ERROR", "QUEST_REALM_BAND", location, f"Invalid realm band [{rmin}, {rmax}]"))
    leg_min = ref.realm_index_map.get(str(cfg.get("legendary_min_realm", "ket_dan")), 2)
    if tier == "legendary" and rmax < leg_min:
        issues.append(Issue("ERROR", "QUEST_LEGENDARY_REALM", location, f"Legendary realm_max {rmax} < legendary_min_realm {leg_min}"))

    params = tpl.get("params", {}) if isinstance(tpl.get("params"), dict) else {}
    if "cash_share" in params:
        cs = params["cash_share"]
        cs_lo = float(cs[0]) if isinstance(cs, list) and len(cs) >= 2 else float(cs)
        cs_hi = float(cs[1]) if isinstance(cs, list) and len(cs) >= 2 else float(cs)
        cs_cap = float(cfg.get("quest_cash_share", 0.2))
        if cs_lo < 0.0 or cs_hi < cs_lo or cs_hi > cs_cap + EPS:
            issues.append(Issue("ERROR", "QUEST_CASH_SHARE", location, f"params.cash_share [{cs_lo}, {cs_hi}] outside [0, {cs_cap}]"))
    max_mission_param = 0
    if "mission_seasons" in params:
        ms = params["mission_seasons"]
        if isinstance(ms, list) and len(ms) >= 2:
            m_lo, m_hi = int(ms[0]), int(ms[1])
            if m_lo < int(cfg.get("mission_seasons_min", 1)) or m_hi > int(cfg.get("mission_seasons_max", 4)) or m_lo > m_hi:
                issues.append(Issue("ERROR", "QUEST_MISSION_SEASONS", location, f"params.mission_seasons [{m_lo}, {m_hi}] out of bounds"))
            max_mission_param = m_hi

    stages = tpl.get("stages")
    if not isinstance(stages, list):
        issues.append(Issue("ERROR", "QUEST_STAGES", location, "stages must be an array"))
        return
    n = len(stages)
    if not (int(tcfg["stages_min"]) <= n <= int(tcfg["stages_max"])):
        issues.append(Issue("ERROR", "QUEST_STAGE_COUNT", location, f"Stage count {n} outside [{tcfg['stages_min']}, {tcfg['stages_max']}]"))

    allowed_kinds = set(cfg.get("stage_kinds", []))
    allowed_lost = set(cfg.get("if_target_lost_allowed", ["orphan", "skip", "drop"]))
    allowed_items = set(cfg.get("allowed_item_classes", []))
    allowed_effs = set(ref.budgets.get("allowed_effect_types", [])) | set(cfg.get("quest_extra_effect_types", []))
    s_defaults = cfg.get("stage_seasons_default", {})
    w_defaults = cfg.get("stage_window_default", {})
    w_max_limit = int(cfg.get("stage_window_max", 12))
    del_share_max = float(cfg.get("deliver_share", 0.5))

    reach_count = 0
    season_cost_stages = 0
    has_defeat = False
    w_sum_max = 0
    stage_vi_toks: list[dict[str, Any]] = []

    for i, st in enumerate(stages):
        sloc = f"{location}.stages[{i}]"
        if not isinstance(st, dict):
            issues.append(Issue("ERROR", "QUEST_STAGE_TYPE", sloc, "Stage must be an object"))
            stage_vi_toks.append({})
            continue
        kind = str(st.get("kind", ""))
        if kind not in allowed_kinds:
            issues.append(Issue("ERROR", "QUEST_STAGE_KIND", sloc, f"Unknown stage kind {kind!r}"))
        if kind == "reach":
            reach_count += 1
        if kind == "defeat":
            has_defeat = True

        s_i = int(st.get("seasons", s_defaults.get(kind, 1)))
        if kind == "mission":
            if s_i < int(cfg.get("mission_seasons_min", 1)) or s_i > int(cfg.get("mission_seasons_max", 4)):
                issues.append(Issue("ERROR", "QUEST_MISSION_SEASONS", sloc, f"mission seasons {s_i} out of bounds"))
            if bool(st.get("use_mission_param", False)) and max_mission_param > s_i:
                s_i = max_mission_param
        if s_i >= 1:
            season_cost_stages += 1

        w_i = int(st.get("window", w_defaults.get(kind, 2)))
        min_w = max(1, s_i)
        if w_i < min_w or w_i > w_max_limit:
            issues.append(Issue("ERROR", "QUEST_STAGE_WINDOW", sloc, f"window {w_i} outside [{min_w}, {w_max_limit}]"))
        w_sum_max += w_i

        if "if_target_lost" in st:
            lv = str(st["if_target_lost"])
            if lv not in allowed_lost:
                issues.append(Issue("ERROR", "QUEST_TARGET_LOST", sloc, f"Unknown if_target_lost {lv!r}"))
            elif lv == "skip" and i == n - 1:
                issues.append(Issue("ERROR", "QUEST_TARGET_LOST", sloc, "Final stage cannot use if_target_lost='skip'"))
        if kind == "deliver":
            if "deliver_share" in st and float(st["deliver_share"]) > del_share_max + EPS:
                issues.append(Issue("ERROR", "QUEST_DELIVER_SHARE", sloc, f"deliver_share exceeds {del_share_max}"))
            ic = str(st.get("item_class", ""))
            if ic and ic not in allowed_items:
                issues.append(Issue("ERROR", "QUEST_ITEM_CLASS", sloc, f"Unknown deliver item_class {ic!r}"))
        if kind == "craft":
            ic = str(st.get("item_class", ""))
            if ic and ic not in allowed_items:
                issues.append(Issue("ERROR", "QUEST_ITEM_CLASS", sloc, f"Unknown craft item_class {ic!r}"))

        raw_effs = st.get("rewards", st.get("effects", []))
        if isinstance(raw_effs, list):
            ecap = int(cfg.get("quest_final_effects_max", 6)) if i == n - 1 else int(cfg.get("non_final_effects_max", 3))
            if len(raw_effs) > ecap:
                issues.append(Issue("ERROR", "QUEST_STAGE_FX_CAP", sloc, f"{len(raw_effs)} effects exceeds max {ecap}"))
            for raw_e in raw_effs:
                if isinstance(raw_e, dict):
                    et = str(raw_e.get("type", ""))
                    if et == "recipe" and not bool(cfg.get("recipe_rewards_enabled", False)):
                        issues.append(Issue("ERROR", "QUEST_RECIPE_DISABLED", sloc, "recipe reward is disabled"))
                    elif et not in allowed_effs:
                        issues.append(Issue("ERROR", "QUEST_STAGE_FX", sloc, f"Unknown stage effect {et!r}"))
                    elif is_board and et == "relationship" and str(raw_e.get("role", "offerer")) == "offerer":
                        issues.append(Issue("ERROR", "QUEST_BOARD_REL", sloc, "Board template cannot pay relationship reward with sect head"))

        st_title_toks = _validate_text_string(
            st.get("title"), lang="vi", location=f"{sloc}.title",
            allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=100,
        )
        st_texts = st.get("text")
        st_text_toks: list[set[str]] = []
        if not isinstance(st_texts, list) or not st_texts:
            issues.append(Issue("ERROR", "QUEST_STAGE_TEXT", sloc, "Stage text must be a non-empty array"))
        else:
            for ti, line in enumerate(st_texts):
                st_text_toks.append(
                    _validate_text_string(
                        line, lang="vi", location=f"{sloc}.text[{ti}]",
                        allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=600,
                    )
                )
        stage_vi_toks.append({"title": st_title_toks, "text": st_text_toks})

    if reach_count > 1:
        issues.append(Issue("ERROR", "QUEST_REACH_COUNT", location, f"At most 1 reach stage allowed (got {reach_count})"))
    if n > 0 and season_cost_stages < 1:
        issues.append(Issue("ERROR", "QUEST_NO_SEASON_COST", location, "At least 1 stage must cost >= 1 season"))
    max_travel = int(cfg.get("template_travel_max", 4))
    dl_max = int(tcfg.get("deadline_max", 0))
    if w_sum_max + max_travel > dl_max:
        issues.append(Issue("ERROR", "QUEST_DEADLINE", location, f"windows ({w_sum_max}) + travel_max ({max_travel}) > {tier} deadline_max ({dl_max})"))

    rare = tpl.get("rare_reward")
    if rare is not None and rare != {}:
        if not isinstance(rare, dict):
            issues.append(Issue("ERROR", "QUEST_RARE_REWARD", location, "rare_reward must be object or null"))
        elif is_board or not bool(tcfg.get("rare_rewards", False)):
            issues.append(Issue("ERROR", "QUEST_RARE_REWARD", location, f"Tier {tier!r} (board={is_board}) cannot carry rare_reward"))
        else:
            rtype = str(rare.get("type", ""))
            if rtype == "recipe" and not bool(cfg.get("recipe_rewards_enabled", False)):
                issues.append(Issue("ERROR", "QUEST_RECIPE_DISABLED", location, "recipe rare_reward is disabled"))
            elif rtype in ("quest_boon", "tree_point"):
                weights = cfg.get("boon_stat_weights", {})
                for m in rare.get("mods", []) if isinstance(rare.get("mods"), list) else []:
                    if isinstance(m, dict):
                        if str(m.get("stat", "")) not in weights:
                            issues.append(Issue("ERROR", "QUEST_BOON_STAT", location, f"Unknown boon stat {m.get('stat')!r}"))
                        if float(m.get("value", 0.0)) < 0.0:
                            issues.append(Issue("ERROR", "QUEST_BOON_VAL", location, "Boon value must be >= 0"))
                bw = _boon_weight(cfg, rare)
                if bw > float(cfg.get("quest_boon_w", 8.0)) + EPS:
                    issues.append(Issue("ERROR", "QUEST_BOON_WEIGHT", location, f"Boon weight {bw:.2f} exceeds {cfg.get('quest_boon_w', 8.0)}"))
                if int(rare.get("tree_points", 0)) > int(cfg.get("quest_tree_point_cap", 3)):
                    issues.append(Issue("ERROR", "QUEST_TREE_POINTS", location, "rare_reward tree_points exceeds cap"))
            elif rtype == "insight":
                ns_idx = ref.realm_index_map.get("nguyen_anh", 3)
                if rmax < ns_idx or rmin > ns_idx:
                    issues.append(Issue("ERROR", "QUEST_INSIGHT_REALM", location, f"insight realm band [{rmin}, {rmax}] must cover Nascent Soul ({ns_idx})"))
            elif rtype == "above_cap_item":
                if not bool(tcfg.get("above_cap_item", False)):
                    issues.append(Issue("ERROR", "QUEST_ABOVE_CAP", location, "above_cap_item only allowed on legendary templates"))
            else:
                issues.append(Issue("ERROR", "QUEST_RARE_REWARD", location, f"Unknown rare_reward type {rtype!r}"))

    outcomes = tpl.get("outcomes", [])
    if not isinstance(outcomes, list):
        issues.append(Issue("ERROR", "QUEST_OUTCOMES", location, "outcomes must be an array"))
        outcomes = []
    allowed_on = set(cfg.get("allowed_outcome_on", ["completed", "failed"]))
    allowed_roles = set(cfg.get("allowed_outcome_roles", []))
    allowed_oc_fx = cfg.get("allowed_outcome_effects", {})
    max_per_end = int(tcfg.get("world_effects_max", 1))
    w_share_max = float(cfg.get("world_wealth_share", 0.5))
    inj_max = float(cfg.get("world_injury_max", 0.4))
    stand_max = int(cfg.get("world_standing_max", 10))
    count_by_on = {"completed": 0, "failed": 0}
    offerer_completed_gains = 0

    for idx, oc in enumerate(outcomes):
        oloc = f"{location}.outcomes[{idx}]"
        if not isinstance(oc, dict):
            issues.append(Issue("ERROR", "QUEST_OUTCOME", oloc, "Outcome must be an object"))
            continue
        on_v = str(oc.get("on", ""))
        role = str(oc.get("role", ""))
        eff = str(oc.get("effect", ""))
        if on_v not in allowed_on or role not in allowed_roles or eff not in allowed_oc_fx:
            issues.append(Issue("ERROR", "QUEST_OUTCOME", oloc, f"Invalid outcome on={on_v!r} role={role!r} effect={eff!r}"))
            continue
        count_by_on[on_v] += 1
        ecfg = allowed_oc_fx[eff]
        min_t = str(ecfg.get("min_tier", "errand"))
        if tier_rank < tier_order.index(min_t):
            issues.append(Issue("ERROR", "QUEST_OUTCOME_TIER", oloc, f"effect {eff!r} requires tier >= {min_t!r}"))
        if role not in ecfg.get("roles", []):
            issues.append(Issue("ERROR", "QUEST_OUTCOME_ROLE", oloc, f"effect {eff!r} disallowed on role {role!r}"))
        has_amt = "amount" in oc
        has_sh = "amount_share" in oc
        frule = str(ecfg.get("field", "none"))
        is_off_side = role in {"offerer", "offerer_ties", "offerer_sect"}
        is_gain = False
        is_loss = False
        if frule == "amount_or_share":
            if has_amt == has_sh:
                issues.append(Issue("ERROR", "QUEST_OUTCOME_FIELD", oloc, f"effect {eff!r} needs exactly one of amount or amount_share"))
                continue
            if has_sh:
                sh = float(oc["amount_share"])
                if abs(sh) > w_share_max + EPS or abs(sh) < EPS:
                    issues.append(Issue("ERROR", "QUEST_OUTCOME_BOUNDS", oloc, f"amount_share {sh} outside nonzero [-{w_share_max}, {w_share_max}]"))
                is_gain, is_loss = sh > 0.0, sh < 0.0
            else:
                amt = float(oc["amount"])
                if abs(amt) < EPS:
                    issues.append(Issue("ERROR", "QUEST_OUTCOME_BOUNDS", oloc, "wealth amount cannot be 0"))
                is_gain, is_loss = amt > 0.0, amt < 0.0
        elif frule == "amount":
            if has_sh or not has_amt:
                issues.append(Issue("ERROR", "QUEST_OUTCOME_FIELD", oloc, f"effect {eff!r} requires amount (not amount_share)"))
                continue
            amt = float(oc["amount"])
            if eff == "injury":
                if amt <= 0.0 or amt > inj_max + EPS:
                    issues.append(Issue("ERROR", "QUEST_OUTCOME_BOUNDS", oloc, f"injury amount {amt} outside (0, {inj_max}]"))
                is_loss = True
            elif eff == "standing":
                if abs(amt) < EPS or abs(amt) > stand_max + EPS:
                    issues.append(Issue("ERROR", "QUEST_OUTCOME_BOUNDS", oloc, f"standing {amt} outside nonzero [-{stand_max}, {stand_max}]"))
                is_gain, is_loss = amt > 0.0, amt < 0.0
        elif frule == "none":
            if has_amt or has_sh:
                issues.append(Issue("ERROR", "QUEST_OUTCOME_FIELD", oloc, f"effect {eff!r} must not carry amount/amount_share"))
                continue
            if eff == "death":
                if on_v != "completed" or not has_defeat:
                    issues.append(Issue("ERROR", "QUEST_OUTCOME_DEATH", oloc, "death outcome requires on='completed' and a defeat stage"))
                is_loss = True
            elif eff == "rank":
                exp_gain = (on_v == "completed" and is_off_side) or (on_v == "failed" and not is_off_side)
                is_gain, is_loss = exp_gain, not exp_gain

        if on_v == "completed":
            if is_off_side:
                if is_loss:
                    issues.append(Issue("ERROR", "QUEST_OUTCOME_DIR", oloc, "completed entry cannot harm offerer's side"))
                elif is_gain:
                    offerer_completed_gains += 1
            elif is_gain:
                issues.append(Issue("ERROR", "QUEST_OUTCOME_DIR", oloc, "completed entry cannot benefit adversary's side"))
        elif on_v == "failed":
            if is_off_side and is_gain:
                issues.append(Issue("ERROR", "QUEST_OUTCOME_DIR", oloc, "failed entry cannot benefit offerer's side"))
            if not is_off_side and is_loss:
                issues.append(Issue("ERROR", "QUEST_OUTCOME_DIR", oloc, "failed entry cannot harm adversary's side"))

    for ek in ("completed", "failed"):
        if count_by_on[ek] > max_per_end:
            issues.append(Issue("ERROR", "QUEST_OUTCOME_CAP", location, f"{ek} outcome count {count_by_on[ek]} exceeds {tier} max {max_per_end}"))
    if is_person_or_sect and offerer_completed_gains < 1:
        issues.append(Issue("ERROR", "QUEST_RULE15_STAKE", location, "person/sect quest requires >= 1 completed gain for offerer's side"))

    for loc_code, lmap in (("vi", l10n_vi_map), ("en", l10n_en_map)):
        lloc = f"l10n_{loc_code}.quest_templates.{qid}"
        lrec = lmap.get(qid)
        if not isinstance(lrec, dict):
            issues.append(Issue("ERROR", "L10N_MISSING", lloc, f"Missing {loc_code} L10n record for quest {qid!r}"))
            continue
        nt = _validate_text_string(
            lrec.get("name"), lang=loc_code, location=f"{lloc}.name",
            allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=100,
        )
        if loc_code == "en":
            _check_token_parity(name_vi_toks, nt, f"{lloc}.name", issues)
        if stake_vi_toks is not None:
            st_t = _validate_text_string(
                lrec.get("stake_text"), lang=loc_code, location=f"{lloc}.stake_text",
                allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=600,
            )
            if loc_code == "en":
                _check_token_parity(stake_vi_toks, st_t, f"{lloc}.stake_text", issues)
        loffer = lrec.get("offer_text")
        if not isinstance(loffer, list) or len(loffer) != len(offer_texts):
            issues.append(Issue("ERROR", "L10N_OFFER_TEXT", lloc, f"offer_text count mismatch in {loc_code}"))
        else:
            for oi, line in enumerate(loffer):
                ot = _validate_text_string(
                    line, lang=loc_code, location=f"{lloc}.offer_text[{oi}]",
                    allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=600,
                )
                if loc_code == "en" and oi < len(offer_vi_toks):
                    _check_token_parity(offer_vi_toks[oi], ot, f"{lloc}.offer_text[{oi}]", issues)
            # Within-template EN anti-snowclone check
            if loc_code == "en":
                en_word_sets = [_tokenize_for_jaccard(str(x)) for x in loffer if isinstance(x, str)]
                for i in range(len(en_word_sets)):
                    for j in range(i + 1, len(en_word_sets)):
                        sim = _jaccard_similarity(en_word_sets[i], en_word_sets[j])
                        if sim >= ACT8_SNOWCLONE_MAX_JACCARD:
                            issues.append(
                                Issue(
                                    "ERROR",
                                    "SNOWCLONE_QUEST_OFFER_WITHIN",
                                    f"{lloc}.offer_text[{i}]~[{j}]",
                                    f"Within-template EN offer_text Jaccard similarity {sim:.2f} >= {ACT8_SNOWCLONE_MAX_JACCARD:.2f}",
                                )
                            )
        lstages = lrec.get("stages")
        if not isinstance(lstages, list) or len(lstages) != len(stages):
            issues.append(Issue("ERROR", "L10N_STAGES_COUNT", lloc, f"stages count mismatch in {loc_code}"))
        else:
            for si, lst in enumerate(lstages):
                lsloc = f"{lloc}.stages[{si}]"
                if not isinstance(lst, dict):
                    issues.append(Issue("ERROR", "L10N_STAGE_TYPE", lsloc, "Stage overlay must be object"))
                    continue
                stt = _validate_text_string(
                    lst.get("title"), lang=loc_code, location=f"{lsloc}.title",
                    allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=100,
                )
                if loc_code == "en":
                    _check_token_parity(stage_vi_toks[si].get("title", set()), stt, f"{lsloc}.title", issues)
                ltxts = lst.get("text")
                btxts = stage_vi_toks[si].get("text", [])
                if not isinstance(ltxts, list) or len(ltxts) != len(btxts):
                    issues.append(Issue("ERROR", "L10N_STAGE_TEXT_COUNT", lsloc, f"stage text count mismatch in {loc_code}"))
                else:
                    for ti, line in enumerate(ltxts):
                        tt = _validate_text_string(
                            line, lang=loc_code, location=f"{lsloc}.text[{ti}]",
                            allowed_tokens=QUEST_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=600,
                        )
                        if loc_code == "en":
                            _check_token_parity(btxts[ti], tt, f"{lsloc}.text[{ti}]", issues)


# --- Scripted World Events Validation -------------------------------------------------------------

def _as_dict_list(v: Any) -> list[dict[str, Any]]:
    if isinstance(v, list):
        return [x for x in v if isinstance(x, dict)]
    if isinstance(v, dict) and v:
        return [v]
    return []


def _validate_scripted_world_event(
    ev: dict[str, Any],
    location: str,
    ref: LiveRef,
    seen_chron_ids: set[str],
    l10n_vi_map: dict[str, Any],
    l10n_en_map: dict[str, Any],
    issues: list[Issue],
) -> None:
    eid = str(ev.get("id", "")).strip()
    if not eid:
        issues.append(Issue("ERROR", "SWE_ID", location, "Scripted world event missing 'id'"))
        return

    yr = ev.get("year")
    sn = ev.get("season")
    if not isinstance(yr, int) or isinstance(yr, bool) or not (1200 <= yr <= 1349):
        issues.append(Issue("ERROR", "SWE_YEAR", location, f"Act VIII scripted world event year {yr!r} must be in 1200..1349"))
    if not isinstance(sn, int) or isinstance(sn, bool) or not (0 <= sn <= 3):
        issues.append(Issue("ERROR", "SWE_SEASON", location, f"season {sn!r} must be in 0..3"))

    ev_ck = str(ev.get("cast_key", "")).strip()
    if ev_ck and ev_ck not in ref.cast_keys:
        issues.append(Issue("ERROR", "REF_CAST_KEY", location, f"Unknown cast_key {ev_ck!r}"))
    ev_sect = str(ev.get("sect", "")).strip()
    if ev_sect and ev_sect not in ref.sect_keys:
        issues.append(Issue("ERROR", "REF_SECT", location, f"Unknown sect {ev_sect!r}"))
    req_alive = ev.get("requires_alive", [])
    if isinstance(req_alive, list) and req_alive:
        issues.append(
            Issue(
                "ERROR",
                "SWE_PROBE_REQUIRES_ALIVE",
                f"{location}.requires_alive",
                "Act VIII SWE must set requires_alive: [] so the 150-year probe fires 100% of SWEs even if a cast member dies",
            )
        )
        for ck in req_alive:
            if str(ck).strip() not in ref.cast_keys:
                issues.append(Issue("ERROR", "REF_CAST_KEY", f"{location}.requires_alive", f"Unknown cast_key {ck!r}"))

    branches = ev.get("branches")
    if not isinstance(branches, list) or not branches:
        issues.append(Issue("ERROR", "SWE_BRANCHES", location, "branches must be a non-empty array"))
        return

    seen_bids: set[str] = set()
    has_unconditional_fallback = False
    for bi, br in enumerate(branches):
        bloc = f"{location}.branches[{bi}]"
        if not isinstance(br, dict):
            issues.append(Issue("ERROR", "SWE_BRANCH_TYPE", bloc, "Branch must be an object"))
            continue
        rflags = br.get("requires_flags") or []
        fflags = br.get("forbidden_flags") or []
        if isinstance(rflags, list) and isinstance(fflags, list) and not rflags and not fflags:
            has_unconditional_fallback = True
        bid = str(br.get("branch_id", "")).strip()
        if not bid:
            issues.append(Issue("ERROR", "SWE_BRANCH_ID", bloc, "Branch missing branch_id"))
        elif bid in seen_bids:
            issues.append(Issue("ERROR", "SWE_BRANCH_DUP", bloc, f"Duplicate branch_id {bid!r}"))
        seen_bids.add(bid)

        _validate_text_string(br.get("headline_vi"), lang="vi", location=f"{bloc}.headline_vi", allowed_tokens=set(), allow_var_token=False, ref=ref, issues=issues, max_len=160)
        _validate_text_string(br.get("headline_en"), lang="en", location=f"{bloc}.headline_en", allowed_tokens=set(), allow_var_token=False, ref=ref, issues=issues, max_len=160)

        chron = br.get("chronicle")
        if not isinstance(chron, dict):
            issues.append(Issue("ERROR", "SWE_CHRONICLE", bloc, "Branch missing 'chronicle' object"))
            continue
        cid = str(chron.get("id", "")).strip()
        if not cid:
            issues.append(Issue("ERROR", "SWE_CHRONICLE_ID", f"{bloc}.chronicle", "chronicle missing 'id'"))
        else:
            if cid in seen_chron_ids:
                issues.append(Issue("ERROR", "PACK_SWE_CHRONICLE_DUP", f"{bloc}.chronicle", f"Duplicate chronicle id {cid!r} across packs"))
            elif cid in ref.live_swe_chron_ids:
                issues.append(Issue("ERROR", "LIVE_SWE_CHRONICLE_DUP", f"{bloc}.chronicle", f"Chronicle id {cid!r} already exists in live world_scripted_events.json"))
            seen_chron_ids.add(cid)

        _validate_text_string(chron.get("text_vi"), lang="vi", location=f"{bloc}.chronicle.text_vi", allowed_tokens=set(), allow_var_token=False, ref=ref, issues=issues, max_len=1200)
        _validate_text_string(chron.get("text_en"), lang="en", location=f"{bloc}.chronicle.text_en", allowed_tokens=set(), allow_var_token=False, ref=ref, issues=issues, max_len=1200)

        for ck in chron.get("people", []) if isinstance(chron.get("people"), list) else []:
            if str(ck).strip() not in ref.cast_keys:
                issues.append(Issue("ERROR", "REF_CAST_KEY", f"{bloc}.chronicle.people", f"Unknown cast_key {ck!r}"))
        for sk in chron.get("sects", []) if isinstance(chron.get("sects"), list) else []:
            if str(sk).strip() not in ref.sect_keys:
                issues.append(Issue("ERROR", "REF_SECT", f"{bloc}.chronicle.sects", f"Unknown sect {sk!r}"))
        if chron.get("place") is not None:
            pl = chron["place"]
            if isinstance(pl, int) and pl not in ref.place_cids:
                issues.append(Issue("ERROR", "REF_PLACE_CID", f"{bloc}.chronicle.place", f"Unknown place continent_id {pl!r}"))

        mut = br.get("mutations", {})
        if not isinstance(mut, dict):
            issues.append(Issue("ERROR", "SWE_MUTATIONS", f"{bloc}.mutations", "mutations must be an object"))
        else:
            for mk, mv in mut.items():
                mloc = f"{bloc}.mutations.{mk}"
                if mk in FORBIDDEN_SWE_MONEY_KEYS:
                    issues.append(Issue("ERROR", "FORMULA_H_MINT", mloc, f"Money-minting key {mk!r} strictly forbidden in world_scripted_events (Formula H)"))
                    continue
                if mk not in VALID_SWE_MUTATION_KEYS:
                    issues.append(Issue("ERROR", "SWE_MUTATION_KEY", mloc, f"Unknown mutation key {mk!r}"))
                    continue
                if mk == "person" and str(mv).strip() not in ref.cast_keys:
                    issues.append(Issue("ERROR", "REF_CAST_KEY", mloc, f"Unknown cast_key {mv!r}"))
                elif mk == "awaken_dao" and isinstance(mv, dict):
                    wid = str(mv.get("way_id", "")).strip()
                    if wid not in ref.way_ids:
                        issues.append(Issue("ERROR", "REF_WAY_ID", mloc, f"Unknown way_id {wid!r}"))
                elif mk == "realm":
                    if isinstance(mv, str) and mv not in ref.realm_index_map:
                        issues.append(Issue("ERROR", "REF_REALM", mloc, f"Unknown realm {mv!r}"))
                elif mk == "home" and isinstance(mv, int) and mv not in ref.place_cids:
                    issues.append(Issue("ERROR", "REF_PLACE_CID", mloc, f"Unknown place continent_id {mv!r}"))
                elif mk == "add_tech":
                    for te in _as_dict_list(mv):
                        tid = str(te.get("tech", te.get("id", ""))).strip()
                        if tid not in ref.tech_ids:
                            issues.append(Issue("ERROR", "REF_TECH", mloc, f"Unknown tech_id {tid!r}"))
                elif mk == "grant_traits" and isinstance(mv, list):
                    for tr_v in mv:
                        ts = str(tr_v).strip()
                        if ts not in ref.trait_ids and ts.lower() not in ref.trait_names_lower:
                            issues.append(Issue("ERROR", "REF_TRAIT", mloc, f"Unknown trait {ts!r}"))
                elif mk == "ties_add" and isinstance(mv, list):
                    for td in mv:
                        if isinstance(td, dict):
                            for pk in ("a", "b"):
                                if str(td.get(pk, "")).strip() not in ref.cast_keys:
                                    issues.append(Issue("ERROR", "REF_CAST_KEY", mloc, f"Unknown ties_add.{pk} {td.get(pk)!r}"))
                            if str(td.get("kind", "friend")) not in VALID_TIE_KINDS:
                                issues.append(Issue("ERROR", "REF_TIE_KIND", mloc, f"Unknown tie kind {td.get('kind')!r}"))
                elif mk in ("sect_relations", "sect_diplomacy", "sect_war_end", "trade_partnership"):
                    for entry in _as_dict_list(mv):
                        for sk in ("a", "b"):
                            if str(entry.get(sk, "")).strip() not in ref.sect_keys:
                                issues.append(Issue("ERROR", "REF_SECT", mloc, f"Unknown sect {entry.get(sk)!r}"))
                elif mk == "sect_war_start":
                    for entry in _as_dict_list(mv):
                        for sk in ("attacker", "defender"):
                            if str(entry.get(sk, "")).strip() not in ref.sect_keys:
                                issues.append(Issue("ERROR", "REF_SECT", mloc, f"Unknown sect {entry.get(sk)!r}"))
                elif mk == "market_shock":
                    for entry in _as_dict_list(mv):
                        if str(entry.get("sect", "")).strip() not in ref.sect_keys:
                            issues.append(Issue("ERROR", "REF_SECT", mloc, f"Unknown sect {entry.get('sect')!r}"))
                        gk = str(entry.get("good_kind", entry.get("class_id", ""))).strip()
                        if gk not in VALID_MARKET_SHOCK_GOOD_KINDS:
                            issues.append(Issue("ERROR", "FX_MARKET_SHOCK_GOOD_KIND", mloc, f"Invalid market_shock good_kind {gk!r}"))
                elif mk == "vassal_loyalty":
                    for entry in _as_dict_list(mv):
                        sk = str(entry.get("vassal", entry.get("sect", ""))).strip()
                        if sk not in ref.sect_keys:
                            issues.append(Issue("ERROR", "REF_SECT", mloc, f"Unknown sect {sk!r}"))
                elif mk == "royal_marriage":
                    for entry in _as_dict_list(mv):
                        for pk in ("spouse_a", "spouse_b"):
                            pv = str(entry.get(pk, "")).strip()
                            if pv and pv not in ref.cast_keys:
                                issues.append(Issue("ERROR", "REF_CAST_KEY", mloc, f"Unknown cast_key {pv!r}"))
                        for sk in ("sect_a", "sect_b"):
                            sv = str(entry.get(sk, "")).strip()
                            if sv and sv not in ref.sect_keys:
                                issues.append(Issue("ERROR", "REF_SECT", mloc, f"Unknown sect {sv!r}"))
                elif mk == "region_qi_shift":
                    for entry in _as_dict_list(mv):
                        rid = str(entry.get("region_id", entry.get("region", ""))).strip()
                        if rid not in ref.region_ids:
                            issues.append(Issue("ERROR", "REF_REGION", mloc, f"Unknown region_id {rid!r}"))
                elif mk == "place_scar":
                    for entry in _as_dict_list(mv):
                        pl = entry.get("place", entry.get("place_id"))
                        if isinstance(pl, int) and pl not in ref.place_cids:
                            issues.append(Issue("ERROR", "REF_PLACE_CID", mloc, f"Unknown place continent_id {pl!r}"))
                elif mk == "reveal_places" and isinstance(mv, list):
                    for pl in mv:
                        if isinstance(pl, int) and pl not in ref.place_cids:
                            issues.append(Issue("ERROR", "REF_PLACE_CID", mloc, f"Unknown place continent_id {pl!r}"))
                elif mk == "great_project_start":
                    for entry in _as_dict_list(mv):
                        if str(entry.get("sect", "")).strip() not in ref.sect_keys:
                            issues.append(Issue("ERROR", "REF_SECT", mloc, f"Unknown sect {entry.get('sect')!r}"))
                        pl = entry.get("place", entry.get("place_id"))
                        if isinstance(pl, int) and pl not in ref.place_cids:
                            issues.append(Issue("ERROR", "REF_PLACE_CID", mloc, f"Unknown place continent_id {pl!r}"))
                elif mk == "technique_dissemination":
                    for entry in _as_dict_list(mv):
                        tid = str(entry.get("tech_id", entry.get("tech", ""))).strip()
                        if tid not in ref.tech_ids:
                            issues.append(Issue("ERROR", "REF_TECH", mloc, f"Unknown tech_id {tid!r}"))
                        inv = str(entry.get("inventor", "")).strip()
                        if inv and inv not in ref.cast_keys:
                            issues.append(Issue("ERROR", "REF_CAST_KEY", mloc, f"Unknown inventor cast_key {inv!r}"))
                        sk = str(entry.get("sect", "")).strip()
                        if sk and sk not in ref.sect_keys:
                            issues.append(Issue("ERROR", "REF_SECT", mloc, f"Unknown sect {sk!r}"))

        if cid:
            for loc_code, lmap in (("vi", l10n_vi_map), ("en", l10n_en_map)):
                lloc = f"l10n_{loc_code}.world_scripted_events.{cid}"
                lrec = lmap.get(cid)
                if not isinstance(lrec, dict):
                    issues.append(Issue("ERROR", "L10N_MISSING", lloc, f"Missing {loc_code} L10n record for chronicle {cid!r}"))
                    continue
                _validate_text_string(lrec.get("text"), lang=loc_code, location=f"{lloc}.text", allowed_tokens=set(), allow_var_token=False, ref=ref, issues=issues, max_len=1200)
                _validate_text_string(lrec.get("headline"), lang=loc_code, location=f"{lloc}.headline", allowed_tokens=set(), allow_var_token=False, ref=ref, issues=issues, max_len=160)

    if not has_unconditional_fallback:
        issues.append(
            Issue(
                "ERROR",
                "SWE_FALLBACK_BRANCH",
                f"{location}.branches",
                "Act VIII SWE must include an unconditional fallback branch (requires_flags: [], forbidden_flags: [])",
            )
        )


# --- Dialogue, World Names, Place Lore & CastLife Validation --------------------------------------

def _valid_bucket_key(bk: str, tones: set[str]) -> bool:
    if bk == "generic" or bk in VALID_DIALOGUE_BANDS:
        return True
    parts = bk.split(":")
    if len(parts) == 2:
        return parts[0] in tones and parts[1] in VALID_DIALOGUE_BANDS
    if len(parts) == 3:
        return parts[0] in tones and parts[1] in VALID_DIALOGUE_BANDS and parts[2] in VALID_DIALOGUE_SENIORITIES
    return False


def _validate_dialogue_sections(
    pack: dict[str, Any],
    pack_label: str,
    ref: LiveRef,
    seen_wfl_ids: set[str],
    seen_bl_ids: set[str],
    seen_person_line_keys: set[str],
    issues: list[Issue],
) -> None:
    l10n_vi_dlg = (pack.get("l10n_vi") or {}).get("npc_dialogue_lines", {})
    l10n_en_dlg = (pack.get("l10n_en") or {}).get("npc_dialogue_lines", {})
    if not isinstance(l10n_vi_dlg, dict):
        l10n_vi_dlg = {}
    if not isinstance(l10n_en_dlg, dict):
        l10n_en_dlg = {}

    dl_add = pack.get("dialogue_lines_add")
    if isinstance(dl_add, dict) and dl_add:
        for vid, rmap in dl_add.items():
            if vid not in ref.verb_results:
                issues.append(Issue("ERROR", "DLG_VERB", f"{pack_label}.dialogue_lines_add.{vid}", f"Unknown interaction verb {vid!r}"))
                continue
            if not isinstance(rmap, dict):
                issues.append(Issue("ERROR", "DLG_SHAPE", f"{pack_label}.dialogue_lines_add.{vid}", "Verb map must be object"))
                continue
            for res, bmap in rmap.items():
                if res not in ref.verb_results[vid]:
                    issues.append(Issue("ERROR", "DLG_RESULT", f"{pack_label}.dialogue_lines_add.{vid}.{res}", f"Unknown result {res!r} for verb {vid!r}"))
                if not isinstance(bmap, dict):
                    issues.append(Issue("ERROR", "DLG_SHAPE", f"{pack_label}.dialogue_lines_add.{vid}.{res}", "Result map must be object"))
                    continue
                for bk, lines in bmap.items():
                    bloc = f"{pack_label}.dialogue_lines_add.{vid}.{res}.{bk}"
                    if not _valid_bucket_key(bk, ref.dialogue_tones):
                        issues.append(Issue("ERROR", "DLG_BUCKET", bloc, f"Invalid bucket key grammar {bk!r}"))
                    if not isinstance(lines, list) or not lines:
                        issues.append(Issue("ERROR", "DLG_LINES", bloc, "Bucket lines must be non-empty array"))
                        continue
                    vi_toks_list = [
                        _validate_text_string(ln, lang="vi", location=f"{bloc}[{i}]", allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues)
                        for i, ln in enumerate(lines)
                    ]
                    for loc_code, ldlg in (("vi", l10n_vi_dlg), ("en", l10n_en_dlg)):
                        lloc = f"l10n_{loc_code}.npc_dialogue_lines.lines.{vid}.{res}.{bk}"
                        llines = (((ldlg.get("lines") or {}).get(vid) or {}).get(res) or {}).get(bk)
                        if not isinstance(llines, list) or len(llines) != len(lines):
                            issues.append(Issue("ERROR", "L10N_MISSING", lloc, f"Expected {len(lines)} lines in {loc_code} overlay"))
                        else:
                            for i, ln in enumerate(llines):
                                lt = _validate_text_string(ln, lang=loc_code, location=f"{lloc}[{i}]", allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues)
                                if loc_code == "en":
                                    _check_token_parity(vi_toks_list[i], lt, f"{lloc}[{i}]", issues)

    pl_add = pack.get("person_lines_add")
    if isinstance(pl_add, dict) and pl_add:
        for ck, vmap in pl_add.items():
            if ck not in ref.cast_keys:
                issues.append(Issue("ERROR", "REF_CAST_KEY", f"{pack_label}.person_lines_add.{ck}", f"Unknown cast_key {ck!r}"))
                continue
            if ck in seen_person_line_keys:
                issues.append(Issue("ERROR", "PACK_ID_COLLISION", f"{pack_label}.person_lines_add.{ck}", f"Duplicate person_lines_add cast_key {ck!r} across packs"))
            seen_person_line_keys.add(ck)
            if not isinstance(vmap, dict):
                issues.append(Issue("ERROR", "DLG_SHAPE", f"{pack_label}.person_lines_add.{ck}", "Must be object"))
                continue
            for vid, rmap in vmap.items():
                if vid not in ref.verb_results:
                    issues.append(Issue("ERROR", "DLG_VERB", f"{pack_label}.person_lines_add.{ck}.{vid}", f"Unknown verb {vid!r}"))
                    continue
                if not isinstance(rmap, dict):
                    issues.append(Issue("ERROR", "DLG_SHAPE", f"{pack_label}.person_lines_add.{ck}.{vid}", "Result map must be object"))
                    continue
                for res, lines in rmap.items():
                    rloc = f"{pack_label}.person_lines_add.{ck}.{vid}.{res}"
                    if res not in ref.verb_results[vid]:
                        issues.append(Issue("ERROR", "DLG_RESULT", rloc, f"Unknown result {res!r} for verb {vid!r}"))
                    if not isinstance(lines, list) or not lines:
                        issues.append(Issue("ERROR", "DLG_LINES", rloc, "person_lines array must be non-empty"))
                        continue
                    vi_toks_list = [
                        _validate_text_string(ln, lang="vi", location=f"{rloc}[{i}]", allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues)
                        for i, ln in enumerate(lines)
                    ]
                    for loc_code, ldlg in (("vi", l10n_vi_dlg), ("en", l10n_en_dlg)):
                        lloc = f"l10n_{loc_code}.npc_dialogue_lines.person_lines.{ck}.{vid}.{res}"
                        llines = (((ldlg.get("person_lines") or {}).get(ck) or {}).get(vid) or {}).get(res)
                        if not isinstance(llines, list) or len(llines) != len(lines):
                            issues.append(Issue("ERROR", "L10N_MISSING", lloc, f"Expected {len(lines)} lines in {loc_code} overlay"))
                        else:
                            for i, ln in enumerate(llines):
                                lt = _validate_text_string(ln, lang=loc_code, location=f"{lloc}[{i}]", allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues)
                                if loc_code == "en":
                                    _check_token_parity(vi_toks_list[i], lt, f"{lloc}[{i}]", issues)

    wfl_add = pack.get("world_flag_lines_add")
    if isinstance(wfl_add, list) and wfl_add:
        vi_wfl_by_id = {str(x.get("id", "")): x for x in l10n_vi_dlg.get("world_flag_lines", []) if isinstance(x, dict)}
        en_wfl_by_id = {str(x.get("id", "")): x for x in l10n_en_dlg.get("world_flag_lines", []) if isinstance(x, dict)}
        for idx, entry in enumerate(wfl_add):
            wloc = f"{pack_label}.world_flag_lines_add[{idx}]"
            if not isinstance(entry, dict):
                issues.append(Issue("ERROR", "WFL_TYPE", wloc, "Entry must be object"))
                continue
            wid = str(entry.get("id", "")).strip()
            if not wid:
                issues.append(Issue("ERROR", "WFL_ID", wloc, "Missing id"))
                continue
            if wid in seen_wfl_ids:
                issues.append(Issue("ERROR", "PACK_ID_COLLISION", wloc, f"Duplicate world_flag_lines id {wid!r} across packs"))
            elif wid in ref.live_wfl_ids:
                issues.append(Issue("ERROR", "LIVE_ID_COLLISION", wloc, f"world_flag_lines id {wid!r} already exists in live npc_dialogue_lines.json"))
            seen_wfl_ids.add(wid)

            rflags = entry.get("requires_flags")
            if not isinstance(rflags, list) or not [f for f in rflags if str(f).strip()]:
                issues.append(Issue("ERROR", "WFL_FLAGS", wloc, "requires_flags must be non-empty array"))
            for v in entry.get("verbs", []) if isinstance(entry.get("verbs"), list) else []:
                if str(v) not in ref.verb_results:
                    issues.append(Issue("ERROR", "DLG_VERB", wloc, f"Unknown verb {v!r}"))
            for sk in entry.get("sect_keys", []) if isinstance(entry.get("sect_keys"), list) else []:
                if str(sk) not in ref.sect_keys:
                    issues.append(Issue("ERROR", "REF_SECT", wloc, f"Unknown sect_key {sk!r}"))
            for rg in entry.get("region_ids", []) if isinstance(entry.get("region_ids"), list) else []:
                if str(rg) not in ref.region_ids:
                    issues.append(Issue("ERROR", "REF_REGION", wloc, f"Unknown region_id {rg!r}"))
            for tn in entry.get("tones", []) if isinstance(entry.get("tones"), list) else []:
                if str(tn) not in ref.dialogue_tones:
                    issues.append(Issue("ERROR", "DLG_TONE", wloc, f"Unknown tone {tn!r}"))

            excl_set: set[str] = set()
            if "exclude_cast_keys" in entry:
                excl = entry["exclude_cast_keys"]
                if not isinstance(excl, list) or any(not isinstance(x, str) or not x.strip() for x in excl):
                    issues.append(Issue("ERROR", "WFL_EXCLUDE_CAST", wloc, "exclude_cast_keys must be an array of non-empty strings"))
                else:
                    for ck in excl:
                        cks = ck.strip()
                        if cks not in ref.cast_keys:
                            issues.append(Issue("ERROR", "REF_CAST_KEY", f"{wloc}.exclude_cast_keys", f"Unknown cast_key {cks!r}"))
                        excl_set.add(cks)

            vi_toks = _validate_text_string(
                entry.get("text"), lang="vi", location=f"{wloc}.text",
                allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues,
            )
            if isinstance(entry.get("text"), str):
                txt = entry["text"]
                for nm, ck in ref.cast_key_by_name.items():
                    if len(nm) >= 5 and nm in txt and ck not in excl_set:
                        issues.append(
                            Issue(
                                "ERROR",
                                "WFL_SELF_GOSSIP",
                                f"{wloc}.exclude_cast_keys",
                                f"Text mentions cast member {nm!r} ({ck}) but {ck!r} is missing from exclude_cast_keys",
                            )
                        )

            for loc_code, by_id in (("vi", vi_wfl_by_id), ("en", en_wfl_by_id)):
                lloc = f"l10n_{loc_code}.npc_dialogue_lines.world_flag_lines.{wid}"
                lrec = by_id.get(wid)
                if not isinstance(lrec, dict):
                    issues.append(Issue("ERROR", "L10N_MISSING", lloc, f"Missing {loc_code} world_flag_lines entry for {wid!r}"))
                    continue
                lt = _validate_text_string(
                    lrec.get("text"), lang=loc_code, location=f"{lloc}.text",
                    allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues,
                )
                if loc_code == "en":
                    _check_token_parity(vi_toks, lt, f"{lloc}.text", issues)

    bl_add = pack.get("bond_lines_add")
    if isinstance(bl_add, list) and bl_add:
        vi_bl_by_id = {str(x.get("id", "")): x for x in l10n_vi_dlg.get("bond_lines", []) if isinstance(x, dict)}
        en_bl_by_id = {str(x.get("id", "")): x for x in l10n_en_dlg.get("bond_lines", []) if isinstance(x, dict)}
        for idx, entry in enumerate(bl_add):
            bloc = f"{pack_label}.bond_lines_add[{idx}]"
            if not isinstance(entry, dict):
                issues.append(Issue("ERROR", "BL_TYPE", bloc, "Entry must be object"))
                continue
            bid = str(entry.get("id", "")).strip()
            if not bid:
                issues.append(Issue("ERROR", "BL_ID", bloc, "Missing id"))
                continue
            if bid in seen_bl_ids:
                issues.append(Issue("ERROR", "PACK_ID_COLLISION", bloc, f"Duplicate bond_lines id {bid!r} across packs"))
            elif bid in ref.live_bl_ids:
                issues.append(Issue("ERROR", "LIVE_ID_COLLISION", bloc, f"bond_lines id {bid!r} already exists in live npc_dialogue_lines.json"))
            seen_bl_ids.add(bid)

            tck = str(entry.get("target_cast_key", "")).strip()
            if tck not in ref.cast_keys:
                issues.append(Issue("ERROR", "REF_CAST_KEY", bloc, f"Unknown target_cast_key {tck!r}"))
            tks = entry.get("tie_kinds")
            if not isinstance(tks, list) or not tks:
                issues.append(Issue("ERROR", "BL_TIE_KINDS", bloc, "tie_kinds must be non-empty array"))
            else:
                for tk in tks:
                    if str(tk) not in VALID_TIE_KINDS:
                        issues.append(Issue("ERROR", "REF_TIE_KIND", bloc, f"Unknown tie_kind {tk!r}"))
            for sk in entry.get("speaker_sect_keys", []) if isinstance(entry.get("speaker_sect_keys"), list) else []:
                if str(sk) not in ref.sect_keys:
                    issues.append(Issue("ERROR", "REF_SECT", bloc, f"Unknown speaker_sect_key {sk!r}"))
            for v in entry.get("verbs", []) if isinstance(entry.get("verbs"), list) else []:
                if str(v) not in ref.verb_results:
                    issues.append(Issue("ERROR", "DLG_VERB", bloc, f"Unknown verb {v!r}"))

            vi_toks = _validate_text_string(
                entry.get("text"), lang="vi", location=f"{bloc}.text",
                allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues,
            )
            for loc_code, by_id in (("vi", vi_bl_by_id), ("en", en_bl_by_id)):
                lloc = f"l10n_{loc_code}.npc_dialogue_lines.bond_lines.{bid}"
                lrec = by_id.get(bid)
                if not isinstance(lrec, dict):
                    issues.append(Issue("ERROR", "L10N_MISSING", lloc, f"Missing {loc_code} bond_lines entry for {bid!r}"))
                    continue
                lt = _validate_text_string(
                    lrec.get("text"), lang=loc_code, location=f"{lloc}.text",
                    allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues,
                )
                if loc_code == "en":
                    _check_token_parity(vi_toks, lt, f"{lloc}.text", issues)


def _validate_world_names(
    wn_add: Any,
    pack_label: str,
    ref: LiveRef,
    seen_names: dict[str, set[str]],
    issues: list[Issue],
) -> None:
    if not wn_add:
        return
    if not isinstance(wn_add, dict):
        issues.append(Issue("ERROR", "WN_TYPE", f"{pack_label}.world_names_add", "world_names_add must be an object"))
        return
    for cat, vals in wn_add.items():
        cloc = f"{pack_label}.world_names_add.{cat}"
        if cat not in VALID_WORLD_NAME_CATS:
            issues.append(Issue("ERROR", "WN_CATEGORY", cloc, f"Unknown world_names category {cat!r}"))
            continue
        if not isinstance(vals, list):
            issues.append(Issue("ERROR", "WN_TYPE", cloc, "Category value must be an array"))
            continue
        live_set = ref.live_world_names.get(cat, set())
        pack_seen = seen_names.setdefault(cat, set())
        for i, name in enumerate(vals):
            nloc = f"{cloc}[{i}]"
            if not _is_non_empty_str(name):
                issues.append(Issue("ERROR", "WN_EMPTY", nloc, "Name must be non-empty string"))
                continue
            s = name.strip()
            if unicodedata.normalize("NFC", s) != s:
                issues.append(Issue("ERROR", "UTF8_NFC", nloc, f"Name {s!r} not UTF-8 NFC"))
            if HANZI_RE.search(s):
                issues.append(Issue("ERROR", "HANZI_FORBIDDEN", nloc, f"Hanzi forbidden in world_names {s!r}"))
            if s in live_set:
                issues.append(Issue("ERROR", "WN_DUPLICATE_LIVE", nloc, f"Name {s!r} already exists in live world_names.json.{cat}"))
            elif s in pack_seen:
                issues.append(Issue("ERROR", "WN_DUPLICATE_PACK", nloc, f"Duplicate name {s!r} across Act VIII packs in {cat}"))
            pack_seen.add(s)


def _validate_place_lore_deepen(
    entries: Any,
    pack_label: str,
    ref: LiveRef,
    seen_place_ids: set[str],
    issues: list[Issue],
) -> None:
    if not entries:
        return
    if not isinstance(entries, list):
        issues.append(Issue("ERROR", "PL_TYPE", f"{pack_label}.place_lore_deepen", "place_lore_deepen must be an array"))
        return
    seen_exact: dict[str, dict[str, str]] = {f: {} for f in ("look_vi", "look_en", "lore_vi", "lore_en", "history_vi", "history_en")}
    opener_counts: dict[str, dict[str, list[str]]] = {f: {} for f in ("look_vi", "look_en", "lore_vi", "lore_en", "history_vi", "history_en")}
    for i, entry in enumerate(entries):
        loc = f"{pack_label}.place_lore_deepen[{i}]"
        if not isinstance(entry, dict):
            issues.append(Issue("ERROR", "PL_TYPE", loc, "Entry must be an object"))
            continue
        pid = str(entry.get("place_id", "")).strip()
        if not pid or pid not in ref.live_place_lore_ids:
            issues.append(Issue("ERROR", "PL_ID", loc, f"Unknown place_id {pid!r} (not in world_place_lore.json)"))
            continue
        if pid in seen_place_ids:
            issues.append(Issue("ERROR", "PL_DUPLICATE", loc, f"Duplicate place_id {pid!r} across packs"))
        seen_place_ids.add(pid)
        ploc = f"{pack_label}.place_lore_deepen.{pid}"
        for fld, lang, mlen in (
            ("look_vi", "vi", 1200), ("lore_vi", "vi", 1800), ("history_vi", "vi", 1800),
            ("look_en", "en", 1200), ("lore_en", "en", 1800), ("history_en", "en", 1800),
        ):
            _validate_text_string(entry.get(fld), lang=lang, location=f"{ploc}.{fld}", allowed_tokens=set(), allow_var_token=False, ref=ref, issues=issues, max_len=mlen)
        for base_f in ("look", "lore", "history"):
            v_vi = str(entry.get(f"{base_f}_vi", "")).strip()
            v_en = str(entry.get(f"{base_f}_en", "")).strip()
            if v_vi and v_en and v_vi == v_en:
                issues.append(Issue("ERROR", "PL_UNTRANSLATED", f"{ploc}.{base_f}", f"{base_f}_vi must differ from {base_f}_en"))
        for fld in ("look_vi", "look_en", "lore_vi", "lore_en", "history_vi", "history_en"):
            val = str(entry.get(fld, "")).strip()
            if val and len(val) < 50:
                issues.append(Issue("ERROR", "PL_TOO_SHORT", f"{ploc}.{fld}", f"{fld} is too short ({len(val)} chars < 50)"))
            norm = re.sub(r"\s+", " ", val).strip().lower()
            if norm:
                if norm in seen_exact[fld]:
                    issues.append(Issue("ERROR", "PL_BOILERPLATE_DUP", f"{ploc}.{fld}", f"Duplicate {fld} matches place_id {seen_exact[fld][norm]!r}"))
                else:
                    seen_exact[fld][norm] = pid
                words = re.findall(r"[0-9a-zA-Z\u00C0-\u1EF9]+", norm)
                if len(words) >= 4:
                    opener_counts[fld].setdefault(" ".join(words[:4]), []).append(pid)
    for fld, omap in opener_counts.items():
        for opener, pids in omap.items():
            if len(pids) >= 6:
                issues.append(Issue("ERROR", "PL_BOILERPLATE_OPENER", f"{pack_label}.place_lore_deepen.{fld}", f"Repeated 4-word opener {opener!r} appears {len(pids)} times (>= 6)"))


def _validate_place_history_backfill(
    entries: Any,
    pack_label: str,
    ref: LiveRef,
    seen_hist_ids: set[str],
    issues: list[Issue],
) -> None:
    if not entries:
        return
    if not isinstance(entries, list):
        issues.append(Issue("ERROR", "PHB_TYPE", f"{pack_label}.place_history_backfill", "place_history_backfill must be an array"))
        return
    seen_exact: dict[str, dict[str, str]] = {"history_vi": {}, "history_en": {}}
    opener_counts: dict[str, dict[str, list[str]]] = {"history_vi": {}, "history_en": {}}
    for i, entry in enumerate(entries):
        loc = f"{pack_label}.place_history_backfill[{i}]"
        if not isinstance(entry, dict):
            issues.append(Issue("ERROR", "PHB_TYPE", loc, "Entry must be an object"))
            continue
        pid = str(entry.get("place_id", "")).strip()
        if not pid or pid not in ref.live_place_lore_ids:
            issues.append(Issue("ERROR", "PHB_ID", loc, f"Unknown place_id {pid!r}"))
            continue
        if pid in seen_hist_ids:
            issues.append(Issue("ERROR", "PHB_DUPLICATE", loc, f"Duplicate place_id {pid!r} in place_history_backfill"))
        seen_hist_ids.add(pid)
        ploc = f"{pack_label}.place_history_backfill.{pid}"
        for fld, lang in (("history_vi", "vi"), ("history_en", "en")):
            _validate_text_string(entry.get(fld), lang=lang, location=f"{ploc}.{fld}", allowed_tokens=set(), allow_var_token=False, ref=ref, issues=issues, max_len=1800)
        hvi = str(entry.get("history_vi", "")).strip()
        hen = str(entry.get("history_en", "")).strip()
        if hvi and hen and hvi == hen:
            issues.append(Issue("ERROR", "PHB_UNTRANSLATED", f"{ploc}.history", "history_vi must differ from history_en"))
        for fld, val in (("history_vi", hvi), ("history_en", hen)):
            if val and len(val) < 50:
                issues.append(Issue("ERROR", "PHB_TOO_SHORT", f"{ploc}.{fld}", f"{fld} is too short ({len(val)} chars < 50)"))
            norm = re.sub(r"\s+", " ", val).strip().lower()
            if norm:
                if norm in seen_exact[fld]:
                    issues.append(Issue("ERROR", "PHB_BOILERPLATE_DUP", f"{ploc}.{fld}", f"Duplicate {fld} matches place_id {seen_exact[fld][norm]!r}"))
                else:
                    seen_exact[fld][norm] = pid
                words = re.findall(r"[0-9a-zA-Z\u00C0-\u1EF9]+", norm)
                if len(words) >= 4:
                    opener_counts[fld].setdefault(" ".join(words[:4]), []).append(pid)
    for fld, omap in opener_counts.items():
        for opener, pids in omap.items():
            if len(pids) >= 6:
                issues.append(Issue("ERROR", "PHB_BOILERPLATE_OPENER", f"{pack_label}.place_history_backfill.{fld}", f"Repeated 4-word opener {opener!r} appears {len(pids)} times (>= 6)"))


def _validate_regional_rumours(
    pack: dict[str, Any],
    pack_label: str,
    ref: LiveRef,
    all_known_story_ids: set[str],
    seen_rr_ids: set[str],
    issues: list[Issue],
) -> None:
    rr_add = pack.get("regional_rumours_add")
    if not rr_add:
        return
    if not isinstance(rr_add, list):
        issues.append(Issue("ERROR", "RR_TYPE", f"{pack_label}.regional_rumours_add", "regional_rumours_add must be an array"))
        return
    l10n_vi_dlg = (pack.get("l10n_vi") or {}).get("npc_dialogue_lines", {})
    l10n_en_dlg = (pack.get("l10n_en") or {}).get("npc_dialogue_lines", {})
    vi_by_id = {str(x.get("id", "")): x for x in (l10n_vi_dlg.get("regional_rumours", []) if isinstance(l10n_vi_dlg, dict) else []) if isinstance(x, dict)}
    en_by_id = {str(x.get("id", "")): x for x in (l10n_en_dlg.get("regional_rumours", []) if isinstance(l10n_en_dlg, dict) else []) if isinstance(x, dict)}

    for i, entry in enumerate(rr_add):
        rloc = f"{pack_label}.regional_rumours_add[{i}]"
        if not isinstance(entry, dict):
            issues.append(Issue("ERROR", "RR_TYPE", rloc, "Entry must be an object"))
            continue
        rid = str(entry.get("id", "")).strip()
        if not rid:
            issues.append(Issue("ERROR", "RR_ID", rloc, "Missing id"))
            continue
        if rid in seen_rr_ids:
            issues.append(Issue("ERROR", "PACK_ID_COLLISION", rloc, f"Duplicate regional_rumours id {rid!r} across packs"))
        elif rid in ref.live_rr_ids:
            issues.append(Issue("ERROR", "LIVE_ID_COLLISION", rloc, f"regional_rumours id {rid!r} already exists in live npc_dialogue_lines.json"))
        seen_rr_ids.add(rid)

        reg = entry.get("region_id")
        if not isinstance(reg, int) or isinstance(reg, bool) or reg not in ref.region_ints:
            issues.append(Issue("ERROR", "REF_REGION", f"{rloc}.region_id", f"region_id {reg!r} must be an integer in 1..20"))
        sk = str(entry.get("sect_key", "")).strip()
        if sk and sk not in ref.sect_keys:
            issues.append(Issue("ERROR", "REF_SECT", f"{rloc}.sect_key", f"Unknown sect_key {sk!r}"))
        pcid = entry.get("place_cid")
        if pcid is not None and pcid != 0 and (not isinstance(pcid, int) or isinstance(pcid, bool) or pcid not in ref.place_cids):
            issues.append(Issue("ERROR", "REF_PLACE_CID", f"{rloc}.place_cid", f"Unknown place_cid {pcid!r}"))
        stid = str(entry.get("story_id", "")).strip()
        if stid and stid not in all_known_story_ids:
            issues.append(Issue("ERROR", "REF_STORY_ID", f"{rloc}.story_id", f"Unknown story_id {stid!r}"))

        vi_toks = _validate_text_string(entry.get("text"), lang="vi", location=f"{rloc}.text", allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues, max_len=500)
        for loc_code, by_id in (("vi", vi_by_id), ("en", en_by_id)):
            lloc = f"l10n_{loc_code}.npc_dialogue_lines.regional_rumours.{rid}"
            lrec = by_id.get(rid)
            if not isinstance(lrec, dict):
                issues.append(Issue("ERROR", "L10N_MISSING", lloc, f"Missing {loc_code} regional_rumours entry for {rid!r}"))
                continue
            lt = _validate_text_string(lrec.get("text"), lang=loc_code, location=f"{lloc}.text", allowed_tokens=ref.dialogue_tokens, allow_var_token=False, ref=ref, issues=issues, max_len=500)
            if loc_code == "en":
                _check_token_parity(vi_toks, lt, f"{lloc}.text", issues)


def _validate_cast_life_scenarios(
    entries: Any,
    pack_label: str,
    ref: LiveRef,
    seen_cl_ids: set[str],
    issues: list[Issue],
) -> None:
    if not entries:
        return
    if not isinstance(entries, list):
        issues.append(Issue("ERROR", "CL_TYPE", f"{pack_label}.cast_life_scenarios_add", "cast_life_scenarios_add must be an array"))
        return
    for i, sc in enumerate(entries):
        sloc = f"{pack_label}.cast_life_scenarios_add[{i}]"
        if not isinstance(sc, dict):
            issues.append(Issue("ERROR", "CL_TYPE", sloc, "Scenario must be an object"))
            continue
        sc_id = str(sc.get("id", "")).strip()
        if not sc_id:
            issues.append(Issue("ERROR", "CL_ID", sloc, "Missing id"))
            continue
        if sc_id in seen_cl_ids:
            issues.append(Issue("ERROR", "PACK_ID_COLLISION", sloc, f"Duplicate cast_life scenario id {sc_id!r} across packs"))
        elif sc_id in ref.live_cast_life_scenario_ids:
            issues.append(Issue("ERROR", "LIVE_ID_COLLISION", sloc, f"cast_life scenario id {sc_id!r} already exists in live cast_life_events.json"))
        seen_cl_ids.add(sc_id)
        sloc = f"{pack_label}.cast_life_scenarios_add.{sc_id}"

        cat = str(sc.get("category", "")).strip()
        if cat not in VALID_CAST_LIFE_CATEGORIES:
            issues.append(Issue("ERROR", "CL_CATEGORY", sloc, f"Unknown category {cat!r}"))
        ymin = int(sc.get("year_min", 0))
        ymax = int(sc.get("year_max", 0))
        if ymax > 0 and ymin > ymax:
            issues.append(Issue("ERROR", "CL_YEARS", sloc, f"year_min {ymin} > year_max {ymax}"))
        for rg in sc.get("regions", []) if isinstance(sc.get("regions"), list) else []:
            if str(rg) not in ref.region_ids:
                issues.append(Issue("ERROR", "REF_REGION", f"{sloc}.regions", f"Unknown region {rg!r}"))

        actors = sc.get("actors")
        if not isinstance(actors, list) or not actors:
            issues.append(Issue("ERROR", "CL_ACTORS", sloc, "actors must be a non-empty array"))
            actors = []
        for ai, act in enumerate(actors):
            aloc = f"{sloc}.actors[{ai}]"
            if not isinstance(act, dict):
                issues.append(Issue("ERROR", "CL_ACTOR_TYPE", aloc, "Actor slot must be object"))
                continue
            for ck in act.get("cast_keys", []) if isinstance(act.get("cast_keys"), list) else []:
                if str(ck).strip() not in ref.cast_keys:
                    issues.append(Issue("ERROR", "REF_CAST_KEY", aloc, f"Unknown cast_key {ck!r}"))
            for sk in act.get("sects", []) if isinstance(act.get("sects"), list) else []:
                if str(sk).strip() not in ref.sect_keys:
                    issues.append(Issue("ERROR", "REF_SECT", aloc, f"Unknown sect {sk!r}"))
            for tv in act.get("traits_any", []) if isinstance(act.get("traits_any"), list) else []:
                ts = str(tv).strip()
                if ts not in ref.trait_ids and ts.lower() not in ref.trait_names_lower:
                    issues.append(Issue("ERROR", "REF_TRAIT", aloc, f"Unknown trait {ts!r}"))

        outcomes = sc.get("outcomes")
        if not isinstance(outcomes, list) or not outcomes:
            issues.append(Issue("ERROR", "CL_OUTCOMES", sloc, "outcomes must be a non-empty array"))
            continue
        seen_oids: set[str] = set()
        for oi, oc in enumerate(outcomes):
            oloc = f"{sloc}.outcomes[{oi}]"
            if not isinstance(oc, dict):
                issues.append(Issue("ERROR", "CL_OUTCOME_TYPE", oloc, "Outcome must be object"))
                continue
            oid = str(oc.get("id", "")).strip()
            if not oid:
                issues.append(Issue("ERROR", "CL_OUTCOME_ID", oloc, "Outcome missing id"))
            elif oid in seen_oids:
                issues.append(Issue("ERROR", "CL_OUTCOME_DUP", oloc, f"Duplicate outcome id {oid!r}"))
            seen_oids.add(oid)
            w = oc.get("weight", 1)
            if not isinstance(w, (int, float)) or isinstance(w, bool) or float(w) <= 0:
                issues.append(Issue("ERROR", "CL_WEIGHT", oloc, f"Outcome weight must be > 0, got {w!r}"))

            for mk in FORBIDDEN_SWE_MONEY_KEYS:
                if mk in oc:
                    issues.append(Issue("ERROR", "FORMULA_H_MINT", f"{oloc}.{mk}", f"Money-minting key {mk!r} forbidden in cast_life scenarios (Formula H)"))

            hvi_t = _validate_text_string(oc.get("headline_vi"), lang="vi", location=f"{oloc}.headline_vi", allowed_tokens=CAST_LIFE_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=160)
            hen_t = _validate_text_string(oc.get("headline_en"), lang="en", location=f"{oloc}.headline_en", allowed_tokens=CAST_LIFE_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=160)
            _check_token_parity(hvi_t, hen_t, f"{oloc}.headline", issues)
            tvi_t = _validate_text_string(oc.get("text_vi"), lang="vi", location=f"{oloc}.text_vi", allowed_tokens=CAST_LIFE_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=900)
            ten_t = _validate_text_string(oc.get("text_en"), lang="en", location=f"{oloc}.text_en", allowed_tokens=CAST_LIFE_TOKENS, allow_var_token=False, ref=ref, issues=issues, max_len=900)
            _check_token_parity(tvi_t, ten_t, f"{oloc}.text", issues)

            for td in oc.get("ties_add", []) if isinstance(oc.get("ties_add"), list) else []:
                if isinstance(td, dict):
                    if str(td.get("kind", "friend")) not in VALID_TIE_KINDS:
                        issues.append(Issue("ERROR", "REF_TIE_KIND", f"{oloc}.ties_add", f"Unknown tie kind {td.get('kind')!r}"))
                    for pk in ("a", "b"):
                        if pk in td and str(td[pk]).strip() not in ref.cast_keys:
                            issues.append(Issue("ERROR", "REF_CAST_KEY", f"{oloc}.ties_add", f"Unknown cast_key {td[pk]!r}"))
            for tr_e in oc.get("grant_traits", []) if isinstance(oc.get("grant_traits"), list) else []:
                if isinstance(tr_e, dict):
                    tlist = tr_e.get("traits", [tr_e["trait"]] if tr_e.get("trait") else [])
                    for tv in tlist if isinstance(tlist, list) else []:
                        ts = str(tv).strip()
                        if ts not in ref.trait_ids and ts.lower() not in ref.trait_names_lower:
                            issues.append(Issue("ERROR", "REF_TRAIT", f"{oloc}.grant_traits", f"Unknown trait {ts!r}"))
            for ms in _as_dict_list(oc.get("market_shock")):
                if "sect" in ms and str(ms["sect"]).strip() not in ref.sect_keys:
                    issues.append(Issue("ERROR", "REF_SECT", f"{oloc}.market_shock", f"Unknown sect {ms['sect']!r}"))
                gk = str(ms.get("good_kind", ms.get("class_id", ""))).strip()
                if gk not in VALID_MARKET_SHOCK_GOOD_KINDS:
                    issues.append(Issue("ERROR", "FX_MARKET_SHOCK_GOOD_KIND", f"{oloc}.market_shock", f"Invalid market_shock good_kind {gk!r}"))
            for sr in oc.get("sect_relations", []) if isinstance(oc.get("sect_relations"), list) else []:
                if isinstance(sr, dict):
                    for sk in ("a", "b"):
                        if sk in sr and str(sr[sk]).strip() not in ref.sect_keys:
                            issues.append(Issue("ERROR", "REF_SECT", f"{oloc}.sect_relations", f"Unknown sect {sr[sk]!r}"))


# --- Act VIII Track-Specific & Cross-Pack Checks --------------------------------------------------

def _detect_track(label: str, pack: dict[str, Any]) -> str:
    owner = str(pack.get("owner", "")).strip().lower()
    pid = str(pack.get("pack_id", "")).strip().lower()
    lbl = label.lower()
    if owner == "@origins" or "origins" in pid or "origins" in lbl:
        return "origins"
    if owner == "@hoa-than" or "hoa_than" in pid or "hoa-than" in pid or "hoa_than" in lbl:
        return "hoa_than"
    if owner == "@dao-ways" or "dao_ways" in pid or "dao-ways" in pid or "dao_ways" in lbl:
        return "dao_ways"
    return ""


def _extract_story_referenced_ways(
    story: dict[str, Any],
    all_story_events: dict[str, dict[str, Any]],
    valid_ways: set[str],
) -> set[str]:
    ways: set[str] = set()
    start = story.get("start")
    if isinstance(start, dict) and "conditions" in start:
        ways |= _extract_ways_from_condition(start["conditions"], valid_ways)
    for st in story.get("stages", []) if isinstance(story.get("stages"), list) else []:
        if not isinstance(st, dict):
            continue
        if "conditions" in st:
            ways |= _extract_ways_from_condition(st["conditions"], valid_ways)
        ev = all_story_events.get(str(st.get("event_id", "")).strip())
        if not isinstance(ev, dict):
            continue
        if "conditions" in ev:
            ways |= _extract_ways_from_condition(ev["conditions"], valid_ways)
        for ch in ev.get("choices", []) if isinstance(ev.get("choices"), list) else []:
            if not isinstance(ch, dict):
                continue
            if "show_conditions" in ch:
                ways |= _extract_ways_from_condition(ch["show_conditions"], valid_ways)
            buckets = [
                ch.get("always", []),
                (ch.get("success") or {}).get("effects", []) if isinstance(ch.get("success"), dict) else [],
                (ch.get("failure") or {}).get("effects", []) if isinstance(ch.get("failure"), dict) else [],
            ]
            for b in buckets:
                for fx in b if isinstance(b, list) else []:
                    if not isinstance(fx, dict):
                        continue
                    ft = str(fx.get("type", ""))
                    if ft == "dao_glimpse" and isinstance(fx.get("preferred_ways"), list):
                        for w in fx["preferred_ways"]:
                            if isinstance(w, str) and w.strip() in valid_ways:
                                ways.add(w.strip())
                    elif ft == "treasure" and str(fx.get("treasure", "")).strip() == "dao_slip":
                        w = str(fx.get("way_id", "")).strip()
                        if w in valid_ways:
                            ways.add(w)
                    elif ft == "npc_dao_awaken":
                        w = str(fx.get("way_id", "")).strip()
                        if w in valid_ways:
                            ways.add(w)
    return ways


def _validate_track_contracts(
    label: str,
    pack: dict[str, Any],
    ref: LiveRef,
    all_story_events: dict[str, dict[str, Any]],
    story_play_depths: dict[str, int],
    contract: dict[str, Any],
    issues: list[Issue],
) -> None:
    track = _detect_track(label, pack)
    stories = [s for s in pack.get("stories", []) if isinstance(s, dict)]

    # Structural variety check: >= 2 distinct play-depths from {3,4,5} for any pack with >= 2 stories
    if len(stories) >= 2:
        depths = {
            story_play_depths.get(str(s.get("id", "")).strip(), len(s.get("stages", [])))
            for s in stories
            if isinstance(s.get("stages"), list)
        }
        depths.discard(0)
        if len(depths) < 2:
            issues.append(
                Issue(
                    "ERROR",
                    "STORY_STAGE_VARIETY",
                    label,
                    f"Act VIII author pack with {len(stories)} stories must use >= 2 distinct play-depths from {{3,4,5}} (got only {sorted(depths)})",
                )
            )

    if track == "origins":
        for st in stories:
            sid = str(st.get("id", ""))
            scond = (st.get("start") or {}).get("conditions") if isinstance(st.get("start"), dict) else None
            if "origin" not in _cond_types(scond):
                issues.append(
                    Issue("ERROR", "TRACK_ORIGINS_GATING", f"{label}.stories.{sid}.start.conditions", "@origins story MUST gate on native 'origin' condition")
                )
        for sec in ("pulse_templates", "hook_templates"):
            for ev in pack.get(sec, []) if isinstance(pack.get(sec), list) else []:
                if not isinstance(ev, dict):
                    continue
                if str(ev.get("kind", "")) == "followup_only":
                    continue
                eid = str(ev.get("id", ""))
                if "origin" not in _cond_types(ev.get("conditions")):
                    issues.append(
                        Issue("ERROR", "TRACK_ORIGINS_GATING", f"{label}.{sec}.{eid}.conditions", f"@origins {sec} record MUST gate on native 'origin' condition")
                    )

    elif track == "hoa_than":
        for st in stories:
            sid = str(st.get("id", ""))
            scond = (st.get("start") or {}).get("conditions") if isinstance(st.get("start"), dict) else None
            top_items = _top_and_items(scond)
            has_r4 = any(
                it.get("type") == "realm_min"
                and (
                    (isinstance(it.get("value"), int) and not isinstance(it.get("value"), bool) and it["value"] >= 4)
                    or (isinstance(it.get("value"), str) and it["value"].strip() == "hoa_than")
                )
                for it in top_items
            )
            if not has_r4:
                issues.append(
                    Issue("ERROR", "TRACK_HOA_THAN_REALM", f"{label}.stories.{sid}.start.conditions", "@hoa-than story MUST enforce realm_min >= 4 ('hoa_than')")
                )

    elif track == "dao_ways":
        contract_ways = _extract_contract_dao_ways(contract)
        covered: set[str] = set()
        for st in stories:
            sid = str(st.get("id", ""))
            st_ways = _extract_story_referenced_ways(st, all_story_events, ref.way_ids)
            if contract_ways:
                matched = st_ways & contract_ways
                if not matched:
                    issues.append(
                        Issue(
                            "ERROR",
                            "TRACK_DAO_WAY_REF",
                            f"{label}.stories.{sid}",
                            f"@dao-ways story must reference one of the {len(contract_ways)} contract Dao Ways (found {sorted(st_ways)})",
                        )
                    )
                covered |= matched
            else:
                if not st_ways:
                    issues.append(
                        Issue(
                            "ERROR",
                            "TRACK_DAO_WAY_REF",
                            f"{label}.stories.{sid}",
                            "@dao-ways story must reference a valid Dao Way via player_has_way/player_can_glimpse_way/dao_glimpse/dao_slip",
                        )
                    )
        if contract_ways and len(stories) >= len(contract_ways):
            missing = sorted(contract_ways - covered)
            if missing:
                issues.append(
                    Issue(
                        "ERROR",
                        "TRACK_DAO_WAY_COVERAGE",
                        label,
                        f"@dao-ways pack is missing contract Dao Ways: {missing}",
                    )
                )


def _validate_cross_pack_snowclones(
    packs: list[tuple[str, dict[str, Any]]],
    all_pack_story_events: dict[str, dict[str, Any]],
    issues: list[Issue],
) -> None:
    # 1. Cross-template quest offer_text (VI & EN)
    quest_offers_vi: list[tuple[str, int, set[str]]] = []
    quest_offers_en: list[tuple[str, int, set[str]]] = []
    # 2. Story S1 opening text (VI & EN)
    story_s1_vi: list[tuple[str, set[str]]] = []
    story_s1_en: list[tuple[str, set[str]]] = []

    for label, pack in packs:
        if not isinstance(pack, dict):
            continue
        l10n_en = pack.get("l10n_en") if isinstance(pack.get("l10n_en"), dict) else {}
        en_qt_map = l10n_en.get("quest_templates") if isinstance(l10n_en.get("quest_templates"), dict) else {}
        en_st_map = l10n_en.get("events_stories") if isinstance(l10n_en.get("events_stories"), dict) else {}

        for qt in pack.get("quest_templates", []) if isinstance(pack.get("quest_templates"), list) else []:
            if not isinstance(qt, dict):
                continue
            qid = str(qt.get("id", "")).strip()
            if not qid:
                continue
            for oi, txt in enumerate(qt.get("offer_text", []) if isinstance(qt.get("offer_text"), list) else []):
                if isinstance(txt, str) and txt.strip():
                    quest_offers_vi.append((f"{label}:{qid}", oi, _tokenize_for_jaccard(txt)))
            en_rec = en_qt_map.get(qid)
            if isinstance(en_rec, dict) and isinstance(en_rec.get("offer_text"), list):
                for oi, txt in enumerate(en_rec["offer_text"]):
                    if isinstance(txt, str) and txt.strip():
                        quest_offers_en.append((f"{label}:{qid}", oi, _tokenize_for_jaccard(txt)))

        for st in pack.get("stories", []) if isinstance(pack.get("stories"), list) else []:
            if not isinstance(st, dict):
                continue
            sid = str(st.get("id", "")).strip()
            stages = st.get("stages")
            if not sid or not isinstance(stages, list) or not stages or not isinstance(stages[0], dict):
                continue
            evid = str(stages[0].get("event_id", "")).strip()
            ev = all_pack_story_events.get(evid)
            if isinstance(ev, dict) and isinstance(ev.get("text"), str) and ev["text"].strip():
                story_s1_vi.append((f"{label}:{sid}({evid})", _tokenize_for_jaccard(ev["text"])))
            en_ev = en_st_map.get(evid)
            if isinstance(en_ev, dict) and isinstance(en_ev.get("text"), str) and en_ev["text"].strip():
                story_s1_en.append((f"{label}:{sid}({evid})", _tokenize_for_jaccard(en_ev["text"])))

    for lang_lbl, entries in (("VI", quest_offers_vi), ("EN", quest_offers_en)):
        for i in range(len(entries)):
            q1, oi1, w1 = entries[i]
            for j in range(i + 1, len(entries)):
                q2, oi2, w2 = entries[j]
                if q1 == q2:
                    continue  # within-template checked separately
                sim = _jaccard_similarity(w1, w2)
                if sim >= ACT8_SNOWCLONE_MAX_JACCARD:
                    issues.append(
                        Issue(
                            "ERROR",
                            "SNOWCLONE_QUEST_OFFER_CROSS",
                            f"{q1}.offer_text[{oi1}]~{q2}.offer_text[{oi2}]",
                            f"Cross-template {lang_lbl} quest offer_text Jaccard similarity {sim:.2f} >= {ACT8_SNOWCLONE_MAX_JACCARD:.2f}",
                        )
                    )

    for lang_lbl, entries in (("VI", story_s1_vi), ("EN", story_s1_en)):
        for i in range(len(entries)):
            s1, w1 = entries[i]
            for j in range(i + 1, len(entries)):
                s2, w2 = entries[j]
                sim = _jaccard_similarity(w1, w2)
                if sim >= ACT8_SNOWCLONE_MAX_JACCARD:
                    issues.append(
                        Issue(
                            "ERROR",
                            "SNOWCLONE_STORY_OPENING",
                            f"{s1}~{s2}",
                            f"Story Stage-1 {lang_lbl} opening Jaccard similarity {sim:.2f} >= {ACT8_SNOWCLONE_MAX_JACCARD:.2f}",
                        )
                    )


def _collect_world_has_flag_refs(node: Any, loc: str, out: list[tuple[str, str]]) -> None:
    if isinstance(node, dict):
        if str(node.get("type", "")) == "has_flag":
            fname = str(node.get("flag", node.get("value", ""))).strip()
            sc = str(node.get("scope", "root")).strip()
            if fname and (sc == "world" or fname.startswith(("ov_a8", "ov_act8_"))):
                out.append((fname, loc))
        for sub in node.get("items", []) if isinstance(node.get("items"), list) else []:
            _collect_world_has_flag_refs(sub, loc, out)
        if "item" in node:
            _collect_world_has_flag_refs(node["item"], loc, out)
        if "cond" in node:
            _collect_world_has_flag_refs(node["cond"], loc, out)


def _validate_act8_flag_producers(
    packs: list[tuple[str, dict[str, Any]]],
    contract: dict[str, Any],
    issues: list[Issue],
) -> None:
    """Verifies every referenced ov_a8* / ov_act8_* flag is produced by at least one pack."""
    produced: set[str] = set()
    referenced: list[tuple[str, str]] = []

    for label, pack in packs:
        if not isinstance(pack, dict):
            continue
        for st in pack.get("stories", []) if isinstance(pack.get("stories"), list) else []:
            if not isinstance(st, dict):
                continue
            sid = str(st.get("id", ""))
            _collect_world_has_flag_refs(
                (st.get("start") or {}).get("conditions") if isinstance(st.get("start"), dict) else None,
                f"{label}.stories.{sid}.start.conditions",
                referenced,
            )
            for sg in st.get("stages", []) if isinstance(st.get("stages"), list) else []:
                if isinstance(sg, dict) and "conditions" in sg:
                    _collect_world_has_flag_refs(
                        sg["conditions"],
                        f"{label}.stories.{sid}.stages.{sg.get('id', '')}.conditions",
                        referenced,
                    )

        for sec in ("story_events", "pulse_templates", "hook_templates"):
            for ev in pack.get(sec, []) if isinstance(pack.get(sec), list) else []:
                if not isinstance(ev, dict):
                    continue
                eid = str(ev.get("id", ""))
                _collect_world_has_flag_refs(ev.get("conditions"), f"{label}.{sec}.{eid}.conditions", referenced)
                for wi, wm in enumerate(ev.get("weight_mods", []) if isinstance(ev.get("weight_mods"), list) else []):
                    if isinstance(wm, dict) and "conditions" in wm:
                        _collect_world_has_flag_refs(
                            wm["conditions"], f"{label}.{sec}.{eid}.weight_mods[{wi}].conditions", referenced
                        )
                for ci, ch in enumerate(ev.get("choices", []) if isinstance(ev.get("choices"), list) else []):
                    if not isinstance(ch, dict):
                        continue
                    _collect_world_has_flag_refs(
                        ch.get("show_conditions"), f"{label}.{sec}.{eid}.choices[{ci}].show_conditions", referenced
                    )
                    for bucket in (
                        ch.get("always", []),
                        (ch.get("success") or {}).get("effects", []) if isinstance(ch.get("success"), dict) else [],
                        (ch.get("failure") or {}).get("effects", []) if isinstance(ch.get("failure"), dict) else [],
                    ):
                        for fx in bucket if isinstance(bucket, list) else []:
                            if not isinstance(fx, dict):
                                continue
                            if str(fx.get("type", "")) == "set_flag":
                                fn = str(fx.get("flag", "")).strip()
                                if fn and (
                                    str(fx.get("scope", "")) == "world"
                                    or fn.startswith(("ov_a8", "ov_act8_"))
                                ):
                                    produced.add(fn)

        for swe in pack.get("scripted_world_events", []) if isinstance(pack.get("scripted_world_events"), list) else []:
            if not isinstance(swe, dict):
                continue
            swid = str(swe.get("id", ""))
            for bi, br in enumerate(swe.get("branches", []) if isinstance(swe.get("branches"), list) else []):
                if not isinstance(br, dict):
                    continue
                bloc = f"{label}.scripted_world_events.{swid}.branches[{bi}]"
                for rk in ("requires_flags", "forbidden_flags"):
                    for fn in br.get(rk, []) if isinstance(br.get(rk), list) else []:
                        fns = str(fn).strip()
                        if fns.startswith(("ov_a8", "ov_act8_")):
                            referenced.append((fns, f"{bloc}.{rk}"))
                mut = br.get("mutations") if isinstance(br.get("mutations"), dict) else {}
                for fn in mut.get("set_world_flags", []) if isinstance(mut.get("set_world_flags"), list) else []:
                    fns = str(fn).strip()
                    if fns:
                        produced.add(fns)

        for wfl in pack.get("world_flag_lines_add", []) if isinstance(pack.get("world_flag_lines_add"), list) else []:
            if not isinstance(wfl, dict):
                continue
            wid = str(wfl.get("id", ""))
            for rk in ("requires_flags", "forbidden_flags"):
                for fn in wfl.get(rk, []) if isinstance(wfl.get(rk), list) else []:
                    fns = str(fn).strip()
                    if fns.startswith(("ov_a8", "ov_act8_")):
                        referenced.append((fns, f"{label}.world_flag_lines_add.{wid}.{rk}"))

        for cl in pack.get("cast_life_scenarios_add", []) if isinstance(pack.get("cast_life_scenarios_add"), list) else []:
            if not isinstance(cl, dict):
                continue
            cid = str(cl.get("id", ""))
            for rk in ("requires_flags", "forbidden_flags"):
                for fn in cl.get(rk, []) if isinstance(cl.get(rk), list) else []:
                    fns = str(fn).strip()
                    if fns.startswith(("ov_a8", "ov_act8_")):
                        referenced.append((fns, f"{label}.cast_life_scenarios_add.{cid}.{rk}"))
            for oc in cl.get("outcomes", []) if isinstance(cl.get("outcomes"), list) else []:
                if isinstance(oc, dict):
                    for fn in oc.get("set_world_flags", []) if isinstance(oc.get("set_world_flags"), list) else []:
                        fns = str(fn).strip()
                        if fns:
                            produced.add(fns)

    for fname, loc in referenced:
        if fname.startswith(("ov_a8", "ov_act8_")) and fname not in produced:
            issues.append(
                Issue(
                    "ERROR",
                    "ACT8_FLAG_NO_PRODUCER",
                    loc,
                    f"Referenced Act VIII world flag {fname!r} is never produced by any Act VIII pack",
                )
            )

    if isinstance(contract, dict) and isinstance(contract.get("world_flags"), list):
        for wf in contract["world_flags"]:
            if isinstance(wf, dict):
                uflag = str(wf.get("flag", "")).strip()
                if uflag and uflag not in produced:
                    issues.append(
                        Issue(
                            "ERROR",
                            "ACT8_CONTRACT_FLAG_UNPRODUCED",
                            "CROSSLINK_CONTRACT.json",
                            f"Contract umbrella flag {uflag!r} is not produced by any Act VIII pack",
                        )
                    )


# --- Multi-Pack Orchestrator ----------------------------------------------------------------------

def validate_packs(
    packs: list[tuple[str, dict[str, Any]]],
    ref: LiveRef,
    *,
    allow_remerge: bool = False,
    contract: dict[str, Any] | None = None,
    check_flag_producers: bool | None = None,
) -> list[Issue]:
    issues: list[Issue] = []
    active_contract = _load_crosslink_contract() if contract is None else contract

    seen_story_ids: set[str] = set()
    seen_event_ids: set[str] = set()
    seen_quest_ids: set[str] = set()
    seen_swe_ids: set[str] = set()
    seen_chron_ids: set[str] = set()
    seen_wfl_ids: set[str] = set()
    seen_bl_ids: set[str] = set()
    seen_person_line_keys: set[str] = set()
    seen_rr_ids: set[str] = set()
    seen_place_ids: set[str] = set()
    seen_hist_ids: set[str] = set()
    seen_cl_ids: set[str] = set()
    seen_names: dict[str, set[str]] = {}

    all_pack_story_events: dict[str, dict[str, Any]] = {}
    story_event_has_other_scope: dict[str, bool] = {}
    story_event_other_scope_mode: dict[str, str] = {}
    story_event_has_sect_gate: dict[str, bool] = {}
    story_event_is_repeatable: dict[str, bool] = {}

    # Pass 1: Global ID uniqueness & cross-reference table
    for label, pack in packs:
        if not isinstance(pack, dict):
            issues.append(Issue("ERROR", "PACK_TYPE", label, "Pack root must be a JSON object"))
            continue
        for st in pack.get("stories", []) if isinstance(pack.get("stories"), list) else []:
            if isinstance(st, dict):
                sid = str(st.get("id", "")).strip()
                if sid:
                    if sid in seen_story_ids:
                        issues.append(Issue("ERROR", "PACK_ID_COLLISION", f"{label}.stories.{sid}", f"Duplicate story id {sid!r} across packs"))
                    elif sid in ref.live_story_ids:
                        issues.append(Issue("ERROR", "LIVE_ID_COLLISION", f"{label}.stories.{sid}", f"Story id {sid!r} already exists in live events_stories.json"))
                    seen_story_ids.add(sid)
                    scopes_d = st.get("scopes") if isinstance(st.get("scopes"), dict) else {}
                    has_other = "other" in scopes_d
                    other_def = scopes_d.get("other") if isinstance(scopes_d.get("other"), dict) else {}
                    other_mode = str(other_def.get("mode", "")).strip()
                    has_sect_g = _cond_requires_has_sect(
                        (st.get("start") or {}).get("conditions") if isinstance(st.get("start"), dict) else None
                    )
                    is_rep = not (bool(st.get("once_per_world", False)) or bool(st.get("once_per_life", False)))
                    for sg in st.get("stages", []) if isinstance(st.get("stages"), list) else []:
                        if isinstance(sg, dict) and sg.get("event_id"):
                            evk = str(sg["event_id"])
                            story_event_has_other_scope[evk] = has_other
                            story_event_other_scope_mode[evk] = other_mode
                            story_event_has_sect_gate[evk] = has_sect_g
                            story_event_is_repeatable[evk] = is_rep

        for sec_key in ("story_events", "pulse_templates", "hook_templates"):
            for ev in pack.get(sec_key, []) if isinstance(pack.get(sec_key), list) else []:
                if isinstance(ev, dict):
                    eid = str(ev.get("id", "")).strip()
                    if eid:
                        if eid in seen_event_ids:
                            issues.append(Issue("ERROR", "PACK_ID_COLLISION", f"{label}.{sec_key}.{eid}", f"Duplicate event id {eid!r} across packs"))
                        elif eid in ref.live_event_ids:
                            issues.append(Issue("ERROR", "LIVE_ID_COLLISION", f"{label}.{sec_key}.{eid}", f"Event id {eid!r} already exists in live event tables"))
                        seen_event_ids.add(eid)
                        if sec_key == "story_events":
                            all_pack_story_events[eid] = ev

        for qt in pack.get("quest_templates", []) if isinstance(pack.get("quest_templates"), list) else []:
            if isinstance(qt, dict):
                qid = str(qt.get("id", "")).strip()
                if qid:
                    if qid in seen_quest_ids:
                        issues.append(Issue("ERROR", "PACK_ID_COLLISION", f"{label}.quest_templates.{qid}", f"Duplicate quest id {qid!r} across packs"))
                    elif qid in ref.live_quest_ids:
                        issues.append(Issue("ERROR", "LIVE_ID_COLLISION", f"{label}.quest_templates.{qid}", f"Quest id {qid!r} already exists in live quest_templates.json"))
                    seen_quest_ids.add(qid)

        for swe in pack.get("scripted_world_events", []) if isinstance(pack.get("scripted_world_events"), list) else []:
            if isinstance(swe, dict):
                swid = str(swe.get("id", "")).strip()
                if swid:
                    if swid in seen_swe_ids:
                        issues.append(Issue("ERROR", "PACK_ID_COLLISION", f"{label}.scripted_world_events.{swid}", f"Duplicate scripted_world_event id {swid!r} across packs"))
                    elif swid in ref.live_swe_ids:
                        issues.append(Issue("ERROR", "LIVE_ID_COLLISION", f"{label}.scripted_world_events.{swid}", f"scripted_world_event id {swid!r} already exists in live world_scripted_events.json"))
                    seen_swe_ids.add(swid)

    all_known_event_ids = ref.live_event_ids | seen_event_ids
    all_known_story_ids = ref.live_story_ids | seen_story_ids

    # Pass 2: Deep validation per pack
    for label, pack in packs:
        if not isinstance(pack, dict):
            continue
        l10n_vi = pack.get("l10n_vi") if isinstance(pack.get("l10n_vi"), dict) else {}
        l10n_en = pack.get("l10n_en") if isinstance(pack.get("l10n_en"), dict) else {}

        for sec_key, dom in (
            ("story_events", "events_stories"),
            ("pulse_templates", "events_templates"),
            ("hook_templates", "events_hooks"),
        ):
            vi_map = l10n_vi.get(dom) if isinstance(l10n_vi.get(dom), dict) else {}
            en_map = l10n_en.get(dom) if isinstance(l10n_en.get(dom), dict) else {}
            for i, ev in enumerate(pack.get(sec_key, []) if isinstance(pack.get(sec_key), list) else []):
                if not isinstance(ev, dict):
                    issues.append(Issue("ERROR", "EVENT_TYPE", f"{label}.{sec_key}[{i}]", "Event must be object"))
                    continue
                eid = str(ev.get("id", f"idx_{i}"))
                _validate_event_record(
                    ev, dom, f"{label}.{sec_key}.{eid}", ref, issues,
                    l10n_vi_map=vi_map, l10n_en_map=en_map,
                    story_has_other_scope=story_event_has_other_scope.get(eid, False),
                    story_other_scope_mode=story_event_other_scope_mode.get(eid, ""),
                    story_has_sect_gate=story_event_has_sect_gate.get(eid, False),
                    story_is_repeatable=story_event_is_repeatable.get(eid, False),
                )
                for ci, ch in enumerate(ev.get("choices", []) if isinstance(ev.get("choices"), list) else []):
                    if not isinstance(ch, dict):
                        continue
                    for bname, bucket in (
                        ("always", ch.get("always", [])),
                        ("success", (ch.get("success") or {}).get("effects", []) if isinstance(ch.get("success"), dict) else []),
                        ("failure", (ch.get("failure") or {}).get("effects", []) if isinstance(ch.get("failure"), dict) else []),
                    ):
                        for fx in bucket if isinstance(bucket, list) else []:
                            if not isinstance(fx, dict):
                                continue
                            ft = fx.get("type")
                            if ft == "schedule_followup":
                                tgt = str(fx.get("event_id", "")).strip()
                                if not tgt or tgt not in all_known_event_ids:
                                    issues.append(Issue("ERROR", "REF_FOLLOWUP", f"{label}.{sec_key}.{eid}.choices[{ci}].{bname}", f"schedule_followup references missing event_id {tgt!r}"))
                            elif ft == "story_start":
                                tgt = str(fx.get("story_id", "")).strip()
                                if not tgt or tgt not in all_known_story_ids:
                                    issues.append(Issue("ERROR", "REF_STORY_START", f"{label}.{sec_key}.{eid}.choices[{ci}].{bname}", f"story_start references missing story_id {tgt!r}"))

        vi_st = l10n_vi.get("events_stories") if isinstance(l10n_vi.get("events_stories"), dict) else {}
        en_st = l10n_en.get("events_stories") if isinstance(l10n_en.get("events_stories"), dict) else {}
        story_play_depths: dict[str, int] = {}
        for i, st in enumerate(pack.get("stories", []) if isinstance(pack.get("stories"), list) else []):
            if not isinstance(st, dict):
                issues.append(Issue("ERROR", "STORY_TYPE", f"{label}.stories[{i}]", "Story must be object"))
                continue
            sid = str(st.get("id", f"idx_{i}"))
            pdepth = _validate_story_record_and_dfs(st, f"{label}.stories.{sid}", ref, all_pack_story_events, vi_st, en_st, issues)
            story_play_depths[sid] = pdepth

        vi_qt = l10n_vi.get("quest_templates") if isinstance(l10n_vi.get("quest_templates"), dict) else {}
        en_qt = l10n_en.get("quest_templates") if isinstance(l10n_en.get("quest_templates"), dict) else {}
        for i, qt in enumerate(pack.get("quest_templates", []) if isinstance(pack.get("quest_templates"), list) else []):
            if not isinstance(qt, dict):
                issues.append(Issue("ERROR", "QUEST_TYPE", f"{label}.quest_templates[{i}]", "Quest must be object"))
                continue
            qid = str(qt.get("id", f"idx_{i}"))
            _validate_quest_template(qt, f"{label}.quest_templates.{qid}", ref, vi_qt, en_qt, issues)

        vi_swe = l10n_vi.get("world_scripted_events") if isinstance(l10n_vi.get("world_scripted_events"), dict) else {}
        en_swe = l10n_en.get("world_scripted_events") if isinstance(l10n_en.get("world_scripted_events"), dict) else {}
        for i, swe in enumerate(pack.get("scripted_world_events", []) if isinstance(pack.get("scripted_world_events"), list) else []):
            if not isinstance(swe, dict):
                issues.append(Issue("ERROR", "SWE_TYPE", f"{label}.scripted_world_events[{i}]", "Scripted event must be object"))
                continue
            swid = str(swe.get("id", f"idx_{i}"))
            _validate_scripted_world_event(swe, f"{label}.scripted_world_events.{swid}", ref, seen_chron_ids, vi_swe, en_swe, issues)

        _validate_dialogue_sections(pack, label, ref, seen_wfl_ids, seen_bl_ids, seen_person_line_keys, issues)
        _validate_regional_rumours(pack, label, ref, all_known_story_ids, seen_rr_ids, issues)
        _validate_place_lore_deepen(pack.get("place_lore_deepen"), label, ref, seen_place_ids, issues)
        _validate_place_history_backfill(pack.get("place_history_backfill"), label, ref, seen_hist_ids, issues)
        _validate_cast_life_scenarios(pack.get("cast_life_scenarios_add"), label, ref, seen_cl_ids, issues)
        _validate_world_names(pack.get("world_names_add"), label, ref, seen_names, issues)
        _validate_track_contracts(label, pack, ref, all_pack_story_events, story_play_depths, active_contract, issues)

    # Pass 3: Cross-pack anti-snowclone checks & Act VIII world-flag producer integrity
    _validate_cross_pack_snowclones(packs, all_pack_story_events, issues)
    run_flag_producers = (len(packs) >= 3) if check_flag_producers is None else check_flag_producers
    if run_flag_producers:
        _validate_act8_flag_producers(packs, active_contract, issues)

    if allow_remerge:
        issues = [iss for iss in issues if iss.rule not in REMERGE_EXEMPT_RULES]
    return issues


# --- Self-Test Suite ------------------------------------------------------------------------------

def _make_valid_pack() -> dict[str, Any]:
    """Builds a clean synthetic Act VIII pack exercising 3-stage + 4-stage variety and all domains."""
    return {
        "schema_version": 1,
        "pack_id": "pack_act8_selftest",
        "owner": "@act8-merger",
        "stories": [
            {
                "id": "story_a8_selftest_3s",
                "name": "Món Nợ Bến Sương",
                "priority": False,
                "once_per_world": True,
                "npc_capable": False,
                "budget_mult": 2.0,
                "items_max": 2,
                "timeout_seasons": 16,
                "start": {
                    "mode": "hook",
                    "hook": "on_arrive",
                    "conditions": {
                        "type": "all",
                        "items": [
                            {"type": "origin", "value": "tan_tu"},
                            {"type": "place_kind", "value": ["town", "market"]},
                            {"type": "person_alive", "cast_key": "manh_da_vu", "value": True},
                        ],
                    },
                },
                "scopes": {
                    "other": {"mode": "cast_key", "key": "manh_da_vu"},
                },
                "variables": {"trust": {"init": 0, "min": -2, "max": 3}},
                "stages": [
                    {"id": "s1", "event_id": "st_a8_selftest_3s_1", "wait_seasons": 0},
                    {"id": "s2", "event_id": "st_a8_selftest_3s_2", "wait_seasons": 2},
                    {"id": "s3", "event_id": "st_a8_selftest_3s_3", "wait_seasons": 2},
                ],
                "log_done": "{root} đã trả xong khoản nợ cũ tại {place}.",
                "log_failed": "{root} bỏ ngang cuộc hẹn bên bến {place}.",
                "log_timeout": "Bến sương tan vắng trước khi {root} kịp quay lại.",
            },
            {
                "id": "story_a8_selftest_4s",
                "name": "Hội Thề Đỉnh Tuyết",
                "priority": False,
                "once_per_world": True,
                "npc_capable": False,
                "budget_mult": 2.4,
                "items_max": 2,
                "timeout_seasons": 20,
                "start": {
                    "mode": "hook",
                    "hook": "on_arrive",
                    "conditions": {
                        "type": "all",
                        "items": [
                            {"type": "realm_min", "value": "hoa_than"},
                            {"type": "place_kind", "value": ["peak", "ruin"]},
                        ],
                    },
                },
                "stages": [
                    {"id": "s1", "event_id": "st_a8_selftest_4s_1", "wait_seasons": 0},
                    {"id": "s2", "event_id": "st_a8_selftest_4s_2", "wait_seasons": 2},
                    {"id": "s3", "event_id": "st_a8_selftest_4s_3", "wait_seasons": 2},
                    {"id": "s4", "event_id": "st_a8_selftest_4s_4", "wait_seasons": 2},
                ],
                "log_done": "{root} khắc dấu ước mới lên bia đá tại {place}.",
                "log_failed": "{root} thu tay khỏi mảnh bia tuyết tại {place}.",
                "log_timeout": "Bão tuyết phủ kín đỉnh cổ trước khi {root} trở lại.",
            },
        ],
        "story_events": [
            {
                "id": "st_a8_selftest_3s_1",
                "kind": "story",
                "title": "Quầy Thuốc Cuối Chợ",
                "text": "Dưới mái hiên ẩm mưa tại {place}, {other} gõ nhẹ lên cuốn sổ bìa nâu cũ kỹ rồi đặt chén trà nguội xuống bàn gỗ.",
                "log": "{root} gặp {other} tại quầy thuốc cuối chợ {place}.",
                "choices": [
                    {
                        "label": "Ngồi xuống đối chiếu sổ nợ",
                        "tags": ["pragmatic"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Từng trang mực nhòe dần hé lộ dấu ấn của một giao kèo bị bỏ quên.",
                            "effects": [{"type": "story_stage", "stage": "s2"}],
                        },
                    },
                    {
                        "label": "Trình mảnh phù cũ để mở lối sau",
                        "tags": ["cautious"],
                        "show_conditions": {"type": "has_flag", "scope": "world", "flag": "ov_act8_selftest_flag"},
                        "visible_when_locked": True,
                        "lock_hint_vi": "Cần: đã mang theo ấn ký bến sương",
                        "lock_hint_en": "Requires: the mist-pier seal is already held",
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Cánh cửa kho sau khẽ mở, tránh ánh mắt dò xét ngoài phố.",
                            "effects": [{"type": "var_add", "scope": "story", "var": "trust", "amount": 1}, {"type": "story_stage", "stage": "s2"}],
                        },
                    },
                    {
                        "label": "Hẹn gặp riêng sau kho lúc canh hai",
                        "tags": ["humble"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "{other} gật nhẹ rồi khép sổ lại, hẹn ngươi ở khoảng sân sau.",
                            "effects": [{"type": "story_stage", "stage": "s2"}],
                        },
                    },
                ],
            },
            {
                "id": "st_a8_selftest_3s_2",
                "kind": "story",
                "title": "Thử Kiếm Sau Kho Cũ",
                "text": "Trong khoảng sân rêu sau kho, {other} nhấc trường kiếm muốn thử bản lĩnh trước khi giao tờ khế gốc.",
                "choices": [
                    {
                        "label": "Đỡ ba chiêu định phân thắng bại",
                        "tags": ["bold"],
                        "check": {"type": "combat", "enemy": "other", "situation": "foreseen", "mercy_allowed": False},
                        "always": [],
                        "success": {
                            "text": "Lưỡi kiếm dừng cách cổ tay nửa tấc; {other} gật đầu thu thế.",
                            "effects": [{"type": "var_add", "scope": "story", "var": "trust", "amount": 1}, {"type": "story_stage", "stage": "s3"}],
                        },
                        "failure": {
                            "text": "Ngươi lùi sát bờ tường rêu, song {other} vẫn hẹn gặp lại ở bến sông.",
                            "effects": [{"type": "story_stage", "stage": "s3"}],
                        },
                    },
                    {
                        "label": "Dùng lý lẽ vạch rõ lợi hại",
                        "tags": ["cautious"],
                        "check": {"type": "stat", "stat": "dao_tam", "difficulty": 50},
                        "always": [],
                        "success": {
                            "text": "Lời phân tích gọn ghẽ khiến đối phương hạ mũi kiếm.",
                            "effects": [{"type": "story_stage", "stage": "s3"}],
                        },
                        "failure": {
                            "text": "Câu chuyện chùng xuống trong im lặng nặng nề trước buổi hẹn cuối.",
                            "effects": [{"type": "story_stage", "stage": "s3"}],
                        },
                    },
                ],
            },
            {
                "id": "st_a8_selftest_3s_3",
                "kind": "story",
                "title": "Đốt Khế Bên Bến Sông",
                "text": "Sương sáng phủ trắng cầu tàu ở {place}. {other} đặt tờ khế ước đã ố vàng trên phiến đá lạnh.",
                "choices": [
                    {
                        "label": "Nhận phần thù lao rồi đốt khế",
                        "tags": ["pragmatic"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Tro giấy cuốn theo gió nước; món nợ cũ coi như chấm dứt.",
                            "effects": [
                                {"type": "linh_thach", "budget_frac": [0.25, 0.4], "source": "stash"},
                                {"type": "talisman", "talisman": "an_than", "qty": 1},
                                {"type": "story_end", "status": "done"},
                            ],
                        },
                    },
                    {
                        "label": "Từ chối phần thưởng để giữ tình nghĩa",
                        "tags": ["humble"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Ngươi đẩy lại túi đá; giữa tán tu với nhau, một lời hứa sạch nợ còn quý hơn.",
                            "effects": [
                                {"type": "sect_attitude", "sect": "thinh_vu", "other_sect": "tung_dao", "amount": 5},
                                {"type": "story_end", "status": "done"},
                            ],
                        },
                    },
                ],
            },
            {
                "id": "st_a8_selftest_4s_1",
                "kind": "story",
                "title": "Bia Tuyết Trên Đỉnh Gió",
                "text": "Gió cao nguyên quét qua sườn đá đen ở {place}, làm lộ ra ba vết kiếm cổ đóng băng sương bạc bên rìa vực sâu.",
                "choices": [
                    {
                        "label": "Dò thần thức theo vết kiếm cổ",
                        "tags": ["diligent"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Dư ý cổ xưa rung lên yếu ớt, chỉ hướng xuống hang đá phía đông.",
                            "effects": [{"type": "story_stage", "stage": "s2"}],
                        },
                    },
                    {
                        "label": "Ghi chép lại đồ văn trên mặt đá",
                        "tags": ["cautious"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Những nét khắc mỏng hé lộ niên hiệu của một bậc tiền bối đã ẩn cư.",
                            "effects": [{"type": "story_stage", "stage": "s2"}],
                        },
                    },
                ],
            },
            {
                "id": "st_a8_selftest_4s_2",
                "kind": "story",
                "title": "Hang Đá Cạn Nguyên Khí",
                "text": "Bên trong thạch thất, linh mạch đã khô kiệt gần hết, chỉ còn một ngọn đèn dầu lạnh leo lét bên bồ đoàn.",
                "choices": [
                    {
                        "label": "Kiểm tra dấu vết trận pháp quanh bồ đoàn",
                        "tags": ["cautious"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Ngươi nhận ra trận tụ khí đã bị chủ nhân tự tay tháo bỏ từ trăm năm trước.",
                            "effects": [{"type": "story_stage", "stage": "s3"}],
                        },
                    },
                    {
                        "label": "Đọc mảnh thư để lại trên án đá",
                        "tags": ["humble"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Mấy dòng chữ ngắn chỉ nhắc đến sự hao mòn không thể đảo ngược của nguyên khí.",
                            "effects": [{"type": "story_stage", "stage": "s3"}],
                        },
                    },
                ],
            },
            {
                "id": "st_a8_selftest_4s_3",
                "kind": "story",
                "title": "Dư Âm Tàn Ý",
                "text": "Khi ngươi định rời thạch thất, một luồng thần niệm mỏng như tơ sương bỗng phủ khắp vách hang.",
                "choices": [
                    {
                        "label": "Ổn định đạo tâm đáp lời thần niệm",
                        "tags": ["cautious"],
                        "check": {"type": "stat", "stat": "than_hon", "difficulty": 60},
                        "always": [],
                        "success": {
                            "text": "Luồng tàn ý dịu xuống, nhường đường tới bệ đá trong cùng.",
                            "effects": [{"type": "story_stage", "stage": "s4"}],
                        },
                        "failure": {
                            "text": "Thần thức nhói buốt, nhưng tàn ý cũng dần tan thành tro bụi.",
                            "effects": [{"type": "story_stage", "stage": "s4"}],
                        },
                    },
                    {
                        "label": "Thu liễm khí tức đứng chờ qua cơn",
                        "tags": ["humble"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Sau một hồi lặng gió, thạch thất trở lại vẻ tĩnh mịch vốn có.",
                            "effects": [{"type": "story_stage", "stage": "s4"}],
                        },
                    },
                ],
            },
            {
                "id": "st_a8_selftest_4s_4",
                "kind": "story",
                "title": "Khép Kín Động Phủ",
                "text": "Bệ đá chỉ còn một mảnh ngọc ấn nứt đôi và mùi hương trầm đã phai tự bao giờ.",
                "choices": [
                    {
                        "label": "Khắc thêm niên hiệu rồi phong ấn cửa hang",
                        "tags": ["just"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Tảng đá khép lại trước gió tuyết; đạo tâm ngươi thêm phần trầm ổn.",
                            "effects": [{"type": "tu_vi", "amount": 40}, {"type": "story_end", "status": "done"}],
                        },
                    },
                    {
                        "label": "Mang mảnh ấn nứt xuống núi",
                        "tags": ["pragmatic"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {
                            "text": "Ngươi cất mảnh ấn vào tay áo rồi quay bước xuống sườn đá.",
                            "effects": [{"type": "story_end", "status": "done"}],
                        },
                    },
                ],
            },
        ],
        "pulse_templates": [
            {
                "id": "ev_a8p_selftest_pulse",
                "kind": "pulse",
                "weight": 6,
                "place_kinds": ["city", "town"],
                "conditions": {"type": "origin", "value": "tan_tu"},
                "npc": {"mode": "none"},
                "title": "Sổ Nợ Quán Trọ",
                "text": "Ở góc quán trọ tại {place}, chủ quán đang cãi vã với một tán tu trẻ vì tiền trọ mùa đông.",
                "choices": [
                    {
                        "label": "Hỏi thăm tin tức đường núi",
                        "tags": ["cautious"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {"text": "Ngươi biết thêm vài lối tránh trạm thu phí.", "effects": [{"type": "tu_vi", "amount": 10}]},
                    },
                    {
                        "label": "Rời quán trong im lặng",
                        "tags": ["humble"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {"text": "Ngươi trả chén trà rồi đi thẳng ra phố.", "effects": []},
                    },
                ],
            }
        ],
        "hook_templates": [
            {
                "id": "ev_a8h_selftest_hook",
                "kind": "hook",
                "hook": "on_arrive",
                "weight": 8,
                "place_types": ["market"],
                "conditions": {"type": "origin", "value": "tan_tu"},
                "npc": {"mode": "beast"},
                "title": "Thú Hoang Quấy Chợ Đêm",
                "text": "Một con linh thú bị thương xổng khỏi lồng sắt ngay đầu chợ {place}.",
                "choices": [
                    {
                        "label": "Chặn đường ép nó lùi ra rừng",
                        "tags": ["bold"],
                        "check": {"type": "combat", "enemy": "event_npc", "situation": "foreseen", "mercy_allowed": False},
                        "always": [],
                        "success": {"text": "Con thú rít lên rồi phóng mất vào màn đêm.", "effects": [{"type": "tu_vi", "amount": 12}]},
                        "failure": {"text": "Ngươi bị cào rách tay áo trước khi tuần vệ kịp tới.", "effects": []},
                    },
                    {
                        "label": "Nép sang bên tránh mũi nhọn",
                        "tags": ["cautious"],
                        "check": {"type": "none"},
                        "always": [],
                        "success": {"text": "Đám đông tản ra và chợ đêm sớm yên ắng trở lại.", "effects": []},
                    },
                ],
            }
        ],
        "quest_templates": [
            {
                "id": "qt_a8_selftest_1",
                "name": "Gửi hòm dược thảo cho {offerer}",
                "tier": "errand",
                "offer_kinds": ["person", "sect"],
                "place_kinds": ["city", "town"],
                "realm_min": 0,
                "realm_max": 3,
                "weight": 5,
                "stake_text": "{offerer} cần chuyển gấp lô thảo dược trước kỳ kiểm kho ở {place}.",
                "offer_text": [
                    "{offerer} đẩy hộp gỗ hương qua bàn, nhờ mang thẳng tới kho dược {target_place}.",
                    "Hôm nay xe thồ của {offerer} gãy trục nên cần người tin cậy áp tải hàng sang {target_place}.",
                ],
                "slots": {"target_place": {"bind": "same_region_settled", "optional": False}},
                "params": {"cash_share": [0.1, 0.2]},
                "stages": [
                    {"kind": "visit", "seasons": 0, "window": 2, "title": "Tới kho dược {target_place}", "text": ["Đi theo đường mòn ven sông tới {target_place}."]},
                    {"kind": "deliver", "seasons": 1, "window": 3, "item_class": "herb", "deliver_share": 0.3, "title": "Bàn giao hộp thuốc", "text": ["Kiểm niêm phong rồi giao tận tay thủ kho."]},
                ],
                "outcomes": [
                    {"on": "completed", "role": "offerer", "effect": "wealth", "amount_share": 0.2},
                    {"on": "failed", "role": "offerer", "effect": "wealth", "amount_share": -0.2},
                ],
            }
        ],
        "scripted_world_events": [
            {
                "id": "swe_a8_selftest_1310",
                "year": 1310,
                "season": 2,
                "cast_key": "dam_tung_lai",
                "sect": "tung_dao",
                "requires_alive": [],
                "branches": [
                    {
                        "branch_id": "default",
                        "requires_flags": [],
                        "forbidden_flags": [],
                        "headline_vi": "Nguyên Khí Phương Bắc Suy Giảm",
                        "headline_en": "Northern Yuan Qi Thins Across Old Peaks",
                        "mutations": {
                            "set_world_flags": ["ov_act8_selftest_flag"],
                            "region_qi_shift": [{"region_id": 1, "d_density": -0.03, "max_places": 2}],
                        },
                        "chronicle": {
                            "id": "SWE-a8-selftest-1310-default",
                            "tier": "era",
                            "kind": "scripted_world_event",
                            "people": ["dam_tung_lai"],
                            "sects": ["tung_dao"],
                            "place": 2,
                            "text_vi": "Thu năm 1310, mạch nguyên khí quanh vùng núi cổ phương Bắc mỏng đi rõ rệt.",
                            "text_en": "In autumn 1310, the primal veins beneath the old northern ridges thinned noticeably.",
                        },
                    }
                ],
            }
        ],
        "cast_life_scenarios_add": [
            {
                "id": "cl_a8_selftest_01",
                "category": "cultivation",
                "year_min": 1240,
                "year_max": 1345,
                "cooldown_seasons": 16,
                "max_fires": 1,
                "requires_flags": ["ov_act8_selftest_flag"],
                "forbidden_flags": ["cl_a8_selftest_done"],
                "requires_sect_war": False,
                "requires_market_shock": False,
                "same_region": False,
                "regions": [],
                "actors": [
                    {"slot": "a", "cast_keys": ["manh_da_vu"]},
                    {"slot": "b", "cast_keys": ["dam_tung_lai"]},
                ],
                "outcomes": [
                    {
                        "id": "quiet_accord",
                        "weight": 100,
                        "headline_vi": "{a} Và {b} Bàn Chuyện Mạch Khí Tại {place}",
                        "headline_en": "{a} and {b} Measure Thinning Veins at {place}",
                        "text_vi": "Tại {place}, {a} và {b} so chiếu địa đồ linh mạch suốt một đêm rồi lặng lẽ chia tay.",
                        "text_en": "At {place}, {a} and {b} compared spirit-vein surveys through the night before parting without fanfare.",
                        "set_world_flags": ["cl_a8_selftest_done"],
                    }
                ],
            }
        ],
        "world_flag_lines_add": [
            {
                "id": "wfl_991_a8_selftest",
                "verbs": ["greet", "news"],
                "results": ["accept"],
                "requires_flags": ["ov_act8_selftest_flag"],
                "forbidden_flags": [],
                "sect_keys": ["tung_dao"],
                "region_ids": [1],
                "tones": ["cold"],
                "exclude_cast_keys": ["dam_tung_lai"],
                "text": "{vocative_lead}nghe nói Đàm Tùng Lại vừa phong bế hai hang động cổ quanh {place}.",
            }
        ],
        "l10n_vi": {
            "events_stories": {
                "story_a8_selftest_3s": {
                    "name": "Món Nợ Bến Sương",
                    "log_done": "{root} đã trả xong khoản nợ cũ tại {place}.",
                    "log_failed": "{root} bỏ ngang cuộc hẹn bên bến {place}.",
                    "log_timeout": "Bến sương tan vắng trước khi {root} kịp quay lại.",
                },
                "story_a8_selftest_4s": {
                    "name": "Hội Thề Đỉnh Tuyết",
                    "log_done": "{root} khắc dấu ước mới lên bia đá tại {place}.",
                    "log_failed": "{root} thu tay khỏi mảnh bia tuyết tại {place}.",
                    "log_timeout": "Bão tuyết phủ kín đỉnh cổ trước khi {root} trở lại.",
                },
                "st_a8_selftest_3s_1": {
                    "title": "Quầy Thuốc Cuối Chợ",
                    "text": "Dưới mái hiên ẩm mưa tại {place}, {other} gõ nhẹ lên cuốn sổ bìa nâu cũ kỹ rồi đặt chén trà nguội xuống bàn gỗ.",
                    "log": "{root} gặp {other} tại quầy thuốc cuối chợ {place}.",
                    "choices": [
                        {"label": "Ngồi xuống đối chiếu sổ nợ", "success": {"text": "Từng trang mực nhòe dần hé lộ dấu ấn của một giao kèo bị bỏ quên."}},
                        {"label": "Trình mảnh phù cũ để mở lối sau", "success": {"text": "Cánh cửa kho sau khẽ mở, tránh ánh mắt dò xét ngoài phố."}},
                        {"label": "Hẹn gặp riêng sau kho lúc canh hai", "success": {"text": "{other} gật nhẹ rồi khép sổ lại, hẹn ngươi ở khoảng sân sau."}},
                    ],
                },
                "st_a8_selftest_3s_2": {
                    "title": "Thử Kiếm Sau Kho Cũ",
                    "text": "Trong khoảng sân rêu sau kho, {other} nhấc trường kiếm muốn thử bản lĩnh trước khi giao tờ khế gốc.",
                    "choices": [
                        {
                            "label": "Đỡ ba chiêu định phân thắng bại",
                            "success": {"text": "Lưỡi kiếm dừng cách cổ tay nửa tấc; {other} gật đầu thu thế."},
                            "failure": {"text": "Ngươi lùi sát bờ tường rêu, song {other} vẫn hẹn gặp lại ở bến sông."},
                        },
                        {
                            "label": "Dùng lý lẽ vạch rõ lợi hại",
                            "success": {"text": "Lời phân tích gọn ghẽ khiến đối phương hạ mũi kiếm."},
                            "failure": {"text": "Câu chuyện chùng xuống trong im lặng nặng nề trước buổi hẹn cuối."},
                        },
                    ],
                },
                "st_a8_selftest_3s_3": {
                    "title": "Đốt Khế Bên Bến Sông",
                    "text": "Sương sáng phủ trắng cầu tàu ở {place}. {other} đặt tờ khế ước đã ố vàng trên phiến đá lạnh.",
                    "choices": [
                        {"label": "Nhận phần thù lao rồi đốt khế", "success": {"text": "Tro giấy cuốn theo gió nước; món nợ cũ coi như chấm dứt."}},
                        {"label": "Từ chối phần thưởng để giữ tình nghĩa", "success": {"text": "Ngươi đẩy lại túi đá; giữa tán tu với nhau, một lời hứa sạch nợ còn quý hơn."}},
                    ],
                },
                "st_a8_selftest_4s_1": {
                    "title": "Bia Tuyết Trên Đỉnh Gió",
                    "text": "Gió cao nguyên quét qua sườn đá đen ở {place}, làm lộ ra ba vết kiếm cổ đóng băng sương bạc bên rìa vực sâu.",
                    "choices": [
                        {"label": "Dò thần thức theo vết kiếm cổ", "success": {"text": "Dư ý cổ xưa rung lên yếu ớt, chỉ hướng xuống hang đá phía đông."}},
                        {"label": "Ghi chép lại đồ văn trên mặt đá", "success": {"text": "Những nét khắc mỏng hé lộ niên hiệu của một bậc tiền bối đã ẩn cư."}},
                    ],
                },
                "st_a8_selftest_4s_2": {
                    "title": "Hang Đá Cạn Nguyên Khí",
                    "text": "Bên trong thạch thất, linh mạch đã khô kiệt gần hết, chỉ còn một ngọn đèn dầu lạnh leo lét bên bồ đoàn.",
                    "choices": [
                        {"label": "Kiểm tra dấu vết trận pháp quanh bồ đoàn", "success": {"text": "Ngươi nhận ra trận tụ khí đã bị chủ nhân tự tay tháo bỏ từ trăm năm trước."}},
                        {"label": "Đọc mảnh thư để lại trên án đá", "success": {"text": "Mấy dòng chữ ngắn chỉ nhắc đến sự hao mòn không thể đảo ngược của nguyên khí."}},
                    ],
                },
                "st_a8_selftest_4s_3": {
                    "title": "Dư Âm Tàn Ý",
                    "text": "Khi ngươi định rời thạch thất, một luồng thần niệm mỏng như tơ sương bỗng phủ khắp vách hang.",
                    "choices": [
                        {
                            "label": "Ổn định đạo tâm đáp lời thần niệm",
                            "success": {"text": "Luồng tàn ý dịu xuống, nhường đường tới bệ đá trong cùng."},
                            "failure": {"text": "Thần thức nhói buốt, nhưng tàn ý cũng dần tan thành tro bụi."},
                        },
                        {"label": "Thu liễm khí tức đứng chờ qua cơn", "success": {"text": "Sau một hồi lặng gió, thạch thất trở lại vẻ tĩnh mịch vốn có."}},
                    ],
                },
                "st_a8_selftest_4s_4": {
                    "title": "Khép Kín Động Phủ",
                    "text": "Bệ đá chỉ còn một mảnh ngọc ấn nứt đôi và mùi hương trầm đã phai tự bao giờ.",
                    "choices": [
                        {"label": "Khắc thêm niên hiệu rồi phong ấn cửa hang", "success": {"text": "Tảng đá khép lại trước gió tuyết; đạo tâm ngươi thêm phần trầm ổn."}},
                        {"label": "Mang mảnh ấn nứt xuống núi", "success": {"text": "Ngươi cất mảnh ấn vào tay áo rồi quay bước xuống sườn đá."}},
                    ],
                },
            },
            "events_templates": {
                "ev_a8p_selftest_pulse": {
                    "title": "Sổ Nợ Quán Trọ",
                    "text": "Ở góc quán trọ tại {place}, chủ quán đang cãi vã với một tán tu trẻ vì tiền trọ mùa đông.",
                    "choices": [
                        {"label": "Hỏi thăm tin tức đường núi", "success": {"text": "Ngươi biết thêm vài lối tránh trạm thu phí."}},
                        {"label": "Rời quán trong im lặng", "success": {"text": "Ngươi trả chén trà rồi đi thẳng ra phố."}},
                    ],
                }
            },
            "events_hooks": {
                "ev_a8h_selftest_hook": {
                    "title": "Thú Hoang Quấy Chợ Đêm",
                    "text": "Một con linh thú bị thương xổng khỏi lồng sắt ngay đầu chợ {place}.",
                    "choices": [
                        {
                            "label": "Chặn đường ép nó lùi ra rừng",
                            "success": {"text": "Con thú rít lên rồi phóng mất vào màn đêm."},
                            "failure": {"text": "Ngươi bị cào rách tay áo trước khi tuần vệ kịp tới."},
                        },
                        {"label": "Nép sang bên tránh mũi nhọn", "success": {"text": "Đám đông tản ra và chợ đêm sớm yên ắng trở lại."}},
                    ],
                }
            },
            "quest_templates": {
                "qt_a8_selftest_1": {
                    "name": "Gửi hòm dược thảo cho {offerer}",
                    "stake_text": "{offerer} cần chuyển gấp lô thảo dược trước kỳ kiểm kho ở {place}.",
                    "offer_text": [
                        "{offerer} đẩy hộp gỗ hương qua bàn, nhờ mang thẳng tới kho dược {target_place}.",
                        "Hôm nay xe thồ của {offerer} gãy trục nên cần người tin cậy áp tải hàng sang {target_place}.",
                    ],
                    "stages": [
                        {"title": "Tới kho dược {target_place}", "text": ["Đi theo đường mòn ven sông tới {target_place}."]},
                        {"title": "Bàn giao hộp thuốc", "text": ["Kiểm niêm phong rồi giao tận tay thủ kho."]},
                    ],
                }
            },
            "world_scripted_events": {
                "SWE-a8-selftest-1310-default": {
                    "text": "Thu năm 1310, mạch nguyên khí quanh vùng núi cổ phương Bắc mỏng đi rõ rệt.",
                    "headline": "Nguyên Khí Phương Bắc Suy Giảm",
                }
            },
            "npc_dialogue_lines": {
                "world_flag_lines": [
                    {
                        "id": "wfl_991_a8_selftest",
                        "text": "{vocative_lead}nghe nói Đàm Tùng Lại vừa phong bế hai hang động cổ quanh {place}.",
                    }
                ]
            },
        },
        "l10n_en": {
            "events_stories": {
                "story_a8_selftest_3s": {
                    "name": "Debt at the Mist Pier",
                    "log_done": "{root} settled the old ledger at {place}.",
                    "log_failed": "{root} walked away from the pier appointment at {place}.",
                    "log_timeout": "The mist pier emptied before {root} could return.",
                },
                "story_a8_selftest_4s": {
                    "name": "Vow on the Snow Ridge",
                    "log_done": "{root} carved a fresh date onto the ridge stele at {place}.",
                    "log_failed": "{root} drew back from the frost-bitten stele at {place}.",
                    "log_timeout": "Winter gales buried the high ridge before {root} returned.",
                },
                "st_a8_selftest_3s_1": {
                    "title": "Apothecary Stall at Market's End",
                    "text": "Beneath rain-soaked eaves at {place}, {other} taps a worn brown ledger and sets down a cooling cup of tea.",
                    "log": "{root} met {other} at the apothecary stall in {place}.",
                    "choices": [
                        {"label": "Sit and cross-check the ledger", "success": {"text": "Blotted ink pages uncover an old contract nobody closed."}},
                        {"label": "Show the weathered seal for the rear door", "success": {"text": "The storeroom latch clicks open out of sight from the street."}},
                        {"label": "Arrange a quiet meeting behind the storeroom", "success": {"text": "{other} nods once, closes the ledger, and names the back yard."}},
                    ],
                },
                "st_a8_selftest_3s_2": {
                    "title": "Three Exchanges in the Moss Yard",
                    "text": "In the damp yard behind the warehouse, {other} draws steel to test your poise before handing over the original deed.",
                    "choices": [
                        {
                            "label": "Meet three strikes cleanly",
                            "success": {"text": "Your edge stops a finger from their wrist; {other} lowers the blade."},
                            "failure": {"text": "You yield to the mossy wall, yet {other} still names the pier for dawn."},
                        },
                        {
                            "label": "Lay out the cost of bloodshed calmly",
                            "success": {"text": "Your dry arithmetic persuades them to sheathe the sword."},
                            "failure": {"text": "Silence settles thick across the yard ahead of the final meeting."},
                        },
                    ],
                },
                "st_a8_selftest_3s_3": {
                    "title": "Ash Over the River Pier",
                    "text": "Morning mist coats the planks at {place}. {other} lays the yellowed deed across a cold mooring stone.",
                    "choices": [
                        {"label": "Take your share and burn the deed", "success": {"text": "Paper ash drifts down the river; the old debt ends here."}},
                        {"label": "Refuse payment to keep the slate clean", "success": {"text": "You push the pouch back; among rogue cultivators, a clean name lasts longer."}},
                    ],
                },
                "st_a8_selftest_4s_1": {
                    "title": "Frost-Carved Stele on the Wind Crest",
                    "text": "Highland gusts scour black basalt at {place}, baring three ancient sword scars rimed in silver frost above the chasm.",
                    "choices": [
                        {"label": "Trace the old sword scars with spirit sense", "success": {"text": "A faint resonance points toward a low cave mouth on the eastern ledge."}},
                        {"label": "Copy the weathered era marks from the stone", "success": {"text": "Shallow chisel strokes name a hermit who sealed this crest centuries ago."}},
                    ],
                },
                "st_a8_selftest_4s_2": {
                    "title": "The Spent Cavern",
                    "text": "Inside the stone chamber, the spirit vein has nearly run dry; only a cold oil lamp flickers beside a meditation mat.",
                    "choices": [
                        {"label": "Inspect the dismantled gathering array", "success": {"text": "The chamber's owner pried up the array stones by hand a century ago."}},
                        {"label": "Read the brief note left on the stone table", "success": {"text": "Four dry lines record the irreversible thinning of heaven-earth Yuan Qi."}},
                    ],
                },
                "st_a8_selftest_4s_3": {
                    "title": "A Thread of Residual Will",
                    "text": "As you turn toward the exit, a hair-thin wisp of residual intent settles across the cavern walls.",
                    "choices": [
                        {
                            "label": "Steady your Dao Heart and answer the echo",
                            "success": {"text": "The pressure eases, opening the path to the inner plinth."},
                            "failure": {"text": "A sharp chill pricks your mind before the echo dissolves into dust."},
                        },
                        {"label": "Withdraw your aura and wait in stillness", "success": {"text": "After a quiet breath, the stone room returns to silence."}},
                    ],
                },
                "st_a8_selftest_4s_4": {
                    "title": "Sealing the Old Abode",
                    "text": "Only a split stone seal and the ghost of cold incense remain upon the inner plinth.",
                    "choices": [
                        {"label": "Add today's date and seal the cave mouth", "success": {"text": "The slab slides shut against the wind; your Dao Heart settles deeper."}},
                        {"label": "Pocket the cracked seal before descending", "success": {"text": "You tuck the broken stone into your sleeve and start down the slope."}},
                    ],
                },
            },
            "events_templates": {
                "ev_a8p_selftest_pulse": {
                    "title": "Innkeeper's Tally",
                    "text": "In the corner of an inn at {place}, the landlord argues with a young rogue cultivator over winter lodging.",
                    "choices": [
                        {"label": "Ask about mountain passes", "success": {"text": "You learn two back trails bypassing the toll gates."}},
                        {"label": "Finish your tea and walk out", "success": {"text": "You leave the dispute behind and step into the lane."}},
                    ],
                }
            },
            "events_hooks": {
                "ev_a8h_selftest_hook": {
                    "title": "Caged Beast Loose at Dusk",
                    "text": "A wounded spirit beast bursts from an iron cart at the gate of {place}.",
                    "choices": [
                        {
                            "label": "Block the alley and drive it toward the woods",
                            "success": {"text": "The beast snarls once and bolts into the dark pines."},
                            "failure": {"text": "Its claws tear your sleeve before the night watch arrives."},
                        },
                        {"label": "Step clear of the stampede", "success": {"text": "Shopkeepers shutter their stalls and the commotion fades."}},
                    ],
                }
            },
            "quest_templates": {
                "qt_a8_selftest_1": {
                    "name": "Deliver Herb Crate for {offerer}",
                    "stake_text": "{offerer} must clear this herb shipment before inventory closes at {place}.",
                    "offer_text": [
                        "{offerer} slides a cedar crate across the counter, asking you to haul it to {target_place}.",
                        "With a broken cart axle outside town, {offerer} needs a reliable escort to reach {target_place}.",
                    ],
                    "stages": [
                        {"title": "Reach the apothecary storehouse at {target_place}", "text": ["Follow the riverside track all the way to {target_place}."]},
                        {"title": "Hand over the sealed crate", "text": ["Verify the wax stamp with the quartermaster."]},
                    ],
                }
            },
            "world_scripted_events": {
                "SWE-a8-selftest-1310-default": {
                    "text": "In autumn 1310, the primal veins beneath the old northern ridges thinned noticeably.",
                    "headline": "Northern Yuan Qi Thins Across Old Peaks",
                }
            },
            "npc_dialogue_lines": {
                "world_flag_lines": [
                    {
                        "id": "wfl_991_a8_selftest",
                        "text": "{vocative_lead}word says Đàm Tùng Lại just sealed two old cliff caves near {place}.",
                    }
                ]
            },
        },
    }


def run_self_test(ref: LiveRef) -> int:
    failures: list[str] = []

    # 1. Clean baseline pack must produce 0 issues (also verifies poetic "silver frost" is allowed!)
    base = _make_valid_pack()
    iss = validate_packs([("selftest_clean", base)], ref, contract={})
    if iss:
        failures.append(f"Clean baseline had {len(iss)} unexpected issues: {[x.format_line() for x in iss[:5]]}")

    # 1b. Positive test: 6-node true-forking DAG (s1 -> s2 -> (s3_a->s4_a | s3_b->s4_b), play-depth 4) passes cleanly
    p_dag = copy.deepcopy(base)
    p_dag["stories"][1]["stages"] = [
        {"id": "s1", "event_id": "st_a8_selftest_4s_1", "wait_seasons": 0},
        {"id": "s2", "event_id": "st_a8_selftest_4s_2", "wait_seasons": 2},
        {"id": "s3_a", "event_id": "st_a8_selftest_4s_3", "wait_seasons": 2},
        {"id": "s4_a", "event_id": "st_a8_selftest_4s_4", "wait_seasons": 2},
        {"id": "s3_b", "event_id": "st_a8_selftest_4s_3b", "wait_seasons": 2},
        {"id": "s4_b", "event_id": "st_a8_selftest_4s_4b", "wait_seasons": 2},
    ]
    p_dag["story_events"][4]["choices"][0]["success"]["effects"] = [{"type": "story_stage", "stage": "s3_a"}]
    p_dag["story_events"][4]["choices"][1]["success"]["effects"] = [{"type": "story_stage", "stage": "s3_b"}]
    p_dag["story_events"][5]["choices"][0]["success"]["effects"] = [{"type": "story_stage", "stage": "s4_a"}]
    p_dag["story_events"][5]["choices"][0]["failure"]["effects"] = [{"type": "story_stage", "stage": "s4_a"}]
    p_dag["story_events"][5]["choices"][1]["success"]["effects"] = [{"type": "story_stage", "stage": "s4_a"}]
    ev3b = copy.deepcopy(p_dag["story_events"][5])
    ev3b["id"] = "st_a8_selftest_4s_3b"
    ev3b["choices"][0]["success"]["effects"] = [{"type": "story_stage", "stage": "s4_b"}]
    ev3b["choices"][0]["failure"]["effects"] = [{"type": "story_stage", "stage": "s4_b"}]
    ev3b["choices"][1]["success"]["effects"] = [{"type": "story_stage", "stage": "s4_b"}]
    ev4b = copy.deepcopy(p_dag["story_events"][6])
    ev4b["id"] = "st_a8_selftest_4s_4b"
    p_dag["story_events"].extend([ev3b, ev4b])
    p_dag["l10n_vi"]["events_stories"]["st_a8_selftest_4s_3b"] = copy.deepcopy(p_dag["l10n_vi"]["events_stories"]["st_a8_selftest_4s_3"])
    p_dag["l10n_en"]["events_stories"]["st_a8_selftest_4s_3b"] = copy.deepcopy(p_dag["l10n_en"]["events_stories"]["st_a8_selftest_4s_3"])
    p_dag["l10n_vi"]["events_stories"]["st_a8_selftest_4s_4b"] = copy.deepcopy(p_dag["l10n_vi"]["events_stories"]["st_a8_selftest_4s_4"])
    p_dag["l10n_en"]["events_stories"]["st_a8_selftest_4s_4b"] = copy.deepcopy(p_dag["l10n_en"]["events_stories"]["st_a8_selftest_4s_4"])
    dag_iss = validate_packs([("selftest_dag", p_dag)], ref, contract={})
    if dag_iss:
        failures.append(f"Positive 6-node branching DAG (play-depth 4) had unexpected issues: {[x.format_line() for x in dag_iss[:5]]}")

    def expect_rule(
        name: str,
        mutator,
        expected_rule: str,
        *,
        contract_override: dict[str, Any] | None = None,
        pack_label: str = "",
        check_flag_producers: bool | None = None,
    ) -> None:
        p = copy.deepcopy(base)
        mutator(p)
        lbl = pack_label or f"selftest_{name}"
        got = validate_packs(
            [(lbl, p)],
            ref,
            contract=({} if contract_override is None else contract_override),
            check_flag_producers=check_flag_producers,
        )
        rules = {x.rule for x in got}
        if expected_rule not in rules:
            failures.append(f"Negative test {name!r}: expected rule {expected_rule!r}, got {sorted(rules)}")

    # 2. Inherited Act VII + R1/R2 negative tests
    expect_rule(
        "kim_dan_c2",
        lambda p: p["pulse_templates"][0].__setitem__("text", "Một vị trưởng lão Kim Đan đi qua {place}."),
        "GLOSSARY_C2",
    )
    expect_rule(
        "en_bare_hv_realm",
        lambda p: p["l10n_en"]["events_templates"]["ev_a8p_selftest_pulse"].__setitem__("text", "A Kết Đan elder passes {place}."),
        "EN_BARE_HV_REALM",
    )
    expect_rule(
        "dao_origin_forbidden",
        lambda p: p["l10n_en"]["events_templates"]["ev_a8p_selftest_pulse"].__setitem__("text", "At {place}, a monk lectures on the Dao Origin."),
        "GLOSSARY_DAO_ORIGIN",
    )
    expect_rule(
        "silver_currency_en",
        lambda p: p["l10n_en"]["events_templates"]["ev_a8p_selftest_pulse"].__setitem__("text", "At {place}, the clerk demands 50 silver coins for passage."),
        "GLOSSARY_SILVER_CURRENCY",
    )
    expect_rule(
        "silver_currency_vi",
        lambda p: p["pulse_templates"][0].__setitem__("text", "Tại {place}, chưởng quỹ đòi mười lạng bạc tiền trọ."),
        "GLOSSARY_SILVER_CURRENCY",
    )
    expect_rule(
        "printf_forbidden",
        lambda p: p["l10n_en"]["events_templates"]["ev_a8p_selftest_pulse"].__setitem__("title", "Inn %s"),
        "PRINTF_FORBIDDEN",
    )
    expect_rule(
        "hanzi_forbidden",
        lambda p: p["l10n_vi"]["events_templates"]["ev_a8p_selftest_pulse"].__setitem__("title", "Sổ Nợ 仙人"),
        "HANZI_FORBIDDEN",
    )
    expect_rule(
        "contract4_missing_hint",
        lambda p: (
            p["story_events"][0]["choices"][1].pop("lock_hint_vi"),
            p["story_events"][0]["choices"][1].pop("lock_hint_en"),
        ),
        "CONTRACT4_OPAQUE_HINT",
    )
    expect_rule(
        "contract4_double_colon",
        lambda p: p["story_events"][0]["choices"][1].__setitem__("lock_hint_en", "Requires: seal: mist pier"),
        "CONTRACT4_HINT_COLON",
    )
    expect_rule(
        "on_arrive_missing_place_kind",
        lambda p: p["stories"][0]["start"].__setitem__(
            "conditions", {"type": "all", "items": [{"type": "origin", "value": "tan_tu"}, {"type": "realm_max", "value": 1}]}
        ),
        "ON_ARRIVE_PLACE_KIND",
    )
    expect_rule(
        "co_duyen_forbidden",
        lambda p: p["pulse_templates"][0]["choices"][0]["success"]["effects"].append({"type": "breakthrough_pill"}),
        "FX_CO_DUYEN_FORBIDDEN",
    )
    expect_rule(
        "formula_h_swe_mint",
        lambda p: p["scripted_world_events"][0]["branches"][0]["mutations"].__setitem__("linh_thach", 500),
        "FORMULA_H_MINT",
    )
    expect_rule(
        "formula_h_event_source",
        lambda p: p["story_events"][2]["choices"][0]["success"]["effects"][0].pop("source"),
        "FORMULA_H_SOURCE",
    )
    expect_rule(
        "story_dead_end",
        lambda p: (
            p["story_events"][0]["choices"][0]["success"].__setitem__("effects", []),
            p["story_events"][0]["choices"][2]["success"].__setitem__("effects", []),
        ),
        "STORY_DEAD_END_CHOICE",
    )
    expect_rule(
        "story_softlock_cycle",
        lambda p: (
            p["story_events"][2]["choices"][0]["success"].__setitem__("effects", [{"type": "story_stage", "stage": "s1"}]),
            p["story_events"][2]["choices"][1]["success"].__setitem__("effects", [{"type": "story_stage", "stage": "s1"}]),
        ),
        "STORY_SOFTLOCK_CYCLE",
    )
    expect_rule(
        "spatial_fight_rule",
        lambda p: p["l10n_en"]["events_stories"]["st_a8_selftest_3s_2"]["choices"][0]["success"].__setitem__(
            "text", "Your slash knocks the foe back across the yard; {other} lowers the blade."
        ),
        "NO_SPATIAL_FIGHT",
    )
    expect_rule(
        "env_condition_fight",
        lambda p: p["story_events"][1].__setitem__("ground_tags", ["rain"]),
        "NO_ENV_CONDITIONS",
    )
    expect_rule(
        "wfl_self_gossip",
        lambda p: p["world_flag_lines_add"][0].__setitem__("exclude_cast_keys", []),
        "WFL_SELF_GOSSIP",
    )
    expect_rule(
        "talisman_id_rejected",
        lambda p: p["story_events"][2]["choices"][0]["success"]["effects"][1].__setitem__("talisman_id", "an_than"),
        "FX_TALISMAN",
    )
    expect_rule(
        "talisman_qty_oob",
        lambda p: p["story_events"][2]["choices"][0]["success"]["effects"][1].__setitem__("qty", 4),
        "FX_TALISMAN_QTY",
    )
    expect_rule(
        "sect_attitude_bad_other",
        lambda p: p["story_events"][2]["choices"][1]["success"]["effects"][0].__setitem__("other_sect", "fake_sect"),
        "REF_SECT",
    )
    expect_rule(
        "bad_archetype",
        lambda p: p["pulse_templates"][0].__setitem__("npc", {"mode": "new", "archetype": "sect_disciple"}),
        "REF_ARCHETYPE",
    )
    expect_rule(
        "paren_realm_forbidden",
        lambda p: p["story_events"][0].__setitem__("text", "Tại {place}, {other} ({other_realm}) bước vào."),
        "PAREN_REALM_FORBIDDEN",
    )
    expect_rule(
        "cliche_motif_jade_slip",
        lambda p: p["l10n_en"]["events_templates"]["ev_a8p_selftest_pulse"].__setitem__("text", "At {place}, an elder nods warmly and hands over a jade slip."),
        "CLICHE_MOTIF",
    )
    expect_rule(
        "origin_via_has_trait",
        lambda p: p["pulse_templates"][0].__setitem__("conditions", {"type": "has_trait", "value": "tan_tu"}),
        "ORIGIN_VIA_HAS_TRAIT",
    )

    # 3. Act VIII new contracts negative tests
    expect_rule(
        "stage_count_too_few",
        lambda p: (
            p["stories"][0].__setitem__("stages", p["stories"][0]["stages"][:2]),
            p["story_events"][1]["choices"][0]["success"].__setitem__("effects", [{"type": "story_end", "status": "done"}]),
            p["story_events"][1]["choices"][0]["failure"].__setitem__("effects", [{"type": "story_end", "status": "failed"}]),
            p["story_events"][1]["choices"][1]["success"].__setitem__("effects", [{"type": "story_end", "status": "done"}]),
            p["story_events"][1]["choices"][1]["failure"].__setitem__("effects", [{"type": "story_end", "status": "failed"}]),
        ),
        "STORY_STAGE_COUNT_ACT8",
    )
    expect_rule(
        "stage_variety_missing",
        lambda p: (
            p["stories"][1].__setitem__("stages", p["stories"][1]["stages"][:3]),
            p["story_events"][5]["choices"][0]["success"].__setitem__("effects", [{"type": "story_end", "status": "done"}]),
            p["story_events"][5]["choices"][0]["failure"].__setitem__("effects", [{"type": "story_end", "status": "failed"}]),
            p["story_events"][5]["choices"][1]["success"].__setitem__("effects", [{"type": "story_end", "status": "done"}]),
        ),
        "STORY_STAGE_VARIETY",
    )
    expect_rule(
        "nonfinal_cast_combat_mercy_true",
        lambda p: p["story_events"][1]["choices"][0]["check"].__setitem__("mercy_allowed", True),
        "COMBAT_MERCY_NONFINAL_CAST",
    )
    expect_rule(
        "nonfinal_cast_combat_mercy_omitted",
        lambda p: p["story_events"][1]["choices"][0]["check"].pop("mercy_allowed"),
        "COMBAT_MERCY_NONFINAL_CAST",
    )
    expect_rule(
        "repeatable_tree_point",
        lambda p: p["pulse_templates"][0]["choices"][0]["success"]["effects"].append({"type": "tree_point", "amount": 1}),
        "REPEATABLE_TREE_POINT",
    )
    expect_rule(
        "pulse_weight_too_high",
        lambda p: p["pulse_templates"][0].__setitem__("weight", 20),
        "ACT8_PULSE_WEIGHT",
    )
    expect_rule(
        "hook_weight_too_low",
        lambda p: p["hook_templates"][0].__setitem__("weight", 2),
        "ACT8_HOOK_WEIGHT",
    )
    expect_rule(
        "snowclone_quest_within_en",
        lambda p: p["l10n_en"]["quest_templates"]["qt_a8_selftest_1"]["offer_text"].__setitem__(
            1, "{offerer} slides a cedar crate across the counter, asking you to haul it toward {target_place}."
        ),
        "SNOWCLONE_QUEST_OFFER_WITHIN",
    )
    def _mut_snowclone_quest_cross(p: dict[str, Any]) -> None:
        q2 = copy.deepcopy(p["quest_templates"][0])
        q2["id"] = "qt_a8_selftest_2"
        p["quest_templates"].append(q2)
        p["l10n_vi"]["quest_templates"]["qt_a8_selftest_2"] = copy.deepcopy(p["l10n_vi"]["quest_templates"]["qt_a8_selftest_1"])
        p["l10n_en"]["quest_templates"]["qt_a8_selftest_2"] = copy.deepcopy(p["l10n_en"]["quest_templates"]["qt_a8_selftest_1"])
    expect_rule("snowclone_quest_cross", _mut_snowclone_quest_cross, "SNOWCLONE_QUEST_OFFER_CROSS")
    expect_rule(
        "snowclone_story_opening",
        lambda p: p["story_events"][3].__setitem__(
            "text", "Dưới mái hiên ẩm mưa tại {place}, lão tăng gõ nhẹ lên cuốn sổ bìa nâu cũ kỹ rồi đặt chén trà nguội xuống bàn gỗ."
        ),
        "SNOWCLONE_STORY_OPENING",
    )

    # Track-specific tests
    expect_rule(
        "track_origins_missing_gate",
        lambda p: (
            p.__setitem__("owner", "@origins"),
            p["stories"][1]["start"].__setitem__("conditions", {"type": "place_kind", "value": ["peak"]}),
        ),
        "TRACK_ORIGINS_GATING",
        pack_label="pack_act8_origins.json",
    )
    expect_rule(
        "track_hoa_than_low_realm",
        lambda p: (
            p.__setitem__("owner", "@hoa-than"),
            p["stories"][0]["start"].__setitem__("conditions", {"type": "realm_min", "value": 2}),
        ),
        "TRACK_HOA_THAN_REALM",
        pack_label="pack_act8_hoa_than.json",
    )
    sample_ways = sorted(ref.way_ids)[:2]
    expect_rule(
        "track_dao_ways_missing_way",
        lambda p: p.__setitem__("owner", "@dao-ways"),
        "TRACK_DAO_WAY_REF",
        contract_override={"dao_ways": [{"id": w} for w in sample_ways]},
        pack_label="pack_act8_dao_ways.json",
    )

    expect_rule(
        "swe_probe_requires_alive",
        lambda p: p["scripted_world_events"][0].__setitem__("requires_alive", ["dam_tung_lai"]),
        "SWE_PROBE_REQUIRES_ALIVE",
    )
    expect_rule(
        "swe_missing_fallback",
        lambda p: p["scripted_world_events"][0]["branches"][0].__setitem__("requires_flags", ["ov_act8_selftest_flag"]),
        "SWE_FALLBACK_BRANCH",
    )

    # 4. Hardening R1/R2/R3 negative & positive contract tests
    # 4a. Positive: explicit sect on linh_thach + exempt 'luyện khí phòng' & Realm 0 'Luyện Khí' pass cleanly
    p_pos_hard = copy.deepcopy(base)
    p_pos_hard["pulse_templates"][0]["choices"][0]["success"]["effects"].append(
        {"type": "linh_thach", "amount": 25, "source": "sect", "sect": "thien_xu"}
    )
    p_pos_hard["pulse_templates"][0]["text"] = (
        "Bên ngoài luyện khí phòng ở {place}, một đệ tử Luyện Khí đang tính tiền trọ mùa đông."
    )
    p_pos_hard["l10n_vi"]["events_templates"]["ev_a8p_selftest_pulse"]["text"] = p_pos_hard["pulse_templates"][0]["text"]
    pos_hard_iss = validate_packs([("selftest_pos_hard", p_pos_hard)], ref, contract={}, check_flag_producers=True)
    if pos_hard_iss:
        failures.append(f"Positive hardening test (explicit sect + C1 exemptions + flag producers) had issues: {[x.format_line() for x in pos_hard_iss[:5]]}")

    expect_rule(
        "tie_add_invalid_favour",
        lambda p: p["story_events"][2]["choices"][1]["success"]["effects"].append(
            {"type": "tie_add", "kind": "favour", "holder": "npc", "delta": 20, "npc": "other"}
        ),
        "REF_TIE_KIND",
    )
    expect_rule(
        "tie_add_invalid_benefactor",
        lambda p: p["story_events"][2]["choices"][1]["success"]["effects"].append(
            {"type": "tie_add", "kind": "benefactor", "holder": "npc", "delta": 25, "npc": "other"}
        ),
        "REF_TIE_KIND",
    )
    expect_rule(
        "npc_mode_generated_rejected",
        lambda p: p["pulse_templates"][0].__setitem__("npc", {"mode": "generated", "archetype": "tan_tu"}),
        "INVALID_NPC_MODE",
    )
    expect_rule(
        "has_flag_value_false_rejected",
        lambda p: p["story_events"][0]["choices"][1].__setitem__(
            "show_conditions", {"type": "has_flag", "scope": "world", "flag": "ov_act8_selftest_flag", "value": False}
        ),
        "HAS_FLAG_VALUE_FALSE",
    )
    expect_rule(
        "linh_thach_other_purse_no_npc",
        lambda p: p["pulse_templates"][0]["choices"][0]["success"]["effects"].append(
            {"type": "linh_thach", "amount": 20, "source": "other_purse"}
        ),
        "LINH_THACH_SOURCE_RESOLVABLE",
    )
    expect_rule(
        "linh_thach_sect_unresolvable",
        lambda p: p["pulse_templates"][0]["choices"][0]["success"]["effects"].append(
            {"type": "linh_thach", "amount": 20, "source": "sect"}
        ),
        "LINH_THACH_SOURCE_RESOLVABLE",
    )
    expect_rule(
        "story_unreachable_choice",
        lambda p: (
            p["story_events"][2]["choices"][1].__setitem__(
                "show_conditions", {"type": "var_cmp", "scope": "story", "var": "trust", "op": ">=", "value": 99}
            ),
            p["story_events"][2]["choices"].append(copy.deepcopy(p["story_events"][2]["choices"][0])),
            p["l10n_vi"]["events_stories"]["st_a8_selftest_3s_3"]["choices"].append(
                copy.deepcopy(p["l10n_vi"]["events_stories"]["st_a8_selftest_3s_3"]["choices"][0])
            ),
            p["l10n_en"]["events_stories"]["st_a8_selftest_3s_3"]["choices"].append(
                copy.deepcopy(p["l10n_en"]["events_stories"]["st_a8_selftest_3s_3"]["choices"][0])
            ),
        ),
        "STORY_UNREACHABLE_CHOICE",
    )
    expect_rule(
        "story_one_choice_corridor",
        lambda p: p["story_events"][2]["choices"][1].__setitem__(
            "show_conditions", {"type": "var_cmp", "scope": "story", "var": "trust", "op": ">=", "value": 1}
        ),
        "STORY_ONE_CHOICE_CORRIDOR",
    )
    expect_rule(
        "story_missing_person_alive_other",
        lambda p: p["stories"][0]["start"]["conditions"]["items"].pop(2),
        "STORY_MISSING_PERSON_ALIVE",
    )
    expect_rule(
        "story_missing_person_alive_stage_npc",
        lambda p: p["story_events"][4].__setitem__("npc", {"mode": "cast_key", "key": "dam_tung_lai"}),
        "STORY_MISSING_PERSON_ALIVE",
    )
    expect_rule(
        "check_always_world_flag",
        lambda p: p["story_events"][1]["choices"][0]["always"].append(
            {"type": "set_flag", "scope": "world", "flag": "ov_act8_selftest_flag", "value": True}
        ),
        "CHECK_ALWAYS_WORLD_FLAG",
    )
    expect_rule(
        "check_always_positive_var_add",
        lambda p: p["story_events"][1]["choices"][1]["always"].append(
            {"type": "var_add", "scope": "story", "var": "trust", "amount": 1}
        ),
        "CHECK_ALWAYS_POSITIVE_VAR_ADD",
    )
    expect_rule(
        "glossary_c1_cho_luyen_khi",
        lambda p: p["pulse_templates"][0].__setitem__("text", "Gạch linh thổ bán rất chạy ở chợ luyện khí tại {place}."),
        "GLOSSARY_C1",
    )
    expect_rule(
        "modernism_vi_cong_nghiep",
        lambda p: p["pulse_templates"][0].__setitem__("text", "Mùi thuốc tẩy quặng công nghiệp bốc lên quanh {place}."),
        "PROSE_MODERNISM",
    )
    expect_rule(
        "modernism_vi_hoa_chat",
        lambda p: p["pulse_templates"][0].__setitem__("text", "Sổ kho ghi rõ thùng hóa chất và bình axit đặt ở {place}."),
        "PROSE_MODERNISM",
    )
    expect_rule(
        "modernism_en_acid",
        lambda p: p["l10n_en"]["events_templates"]["ev_a8p_selftest_pulse"].__setitem__(
            "text", "An acid-leach crust coats the timber props in the mine at {place}."
        ),
        "PROSE_MODERNISM",
    )
    expect_rule(
        "act8_flag_no_producer",
        lambda p: p["world_flag_lines_add"][0].__setitem__("requires_flags", ["ov_a8h_unproduced_ghost_flag"]),
        "ACT8_FLAG_NO_PRODUCER",
        check_flag_producers=True,
    )

    # 5. Round-2 Hardening (R2F1) positive & negative contract tests
    sample_trait = sorted(ref.trait_ids)[0]

    # 5a. Positive: penalties in check.always + pre-existing NPC / scopes.other purse + stage.conditions pruning
    p_r2_pos = copy.deepcopy(base)
    p_r2_pos["story_events"][1]["choices"][0]["always"].extend(
        [
            {"type": "tam_ma", "amount": 5},
            {"type": "khi_huyet_loss_pct", "amount": 0.05},
            {"type": "tie_add", "kind": "enmity", "holder": "npc", "delta": 15, "npc": "other"},
        ]
    )
    p_r2_pos["story_events"][1]["choices"][1]["always"].extend(
        [
            {"type": "dan_doc", "amount": 5},
            {"type": "sect_standing", "sect": "thien_xu", "amount": -5},
            {"type": "tie_add", "kind": "rival", "holder": "player", "delta": 10, "npc": "other"},
        ]
    )
    p_r2_pos["story_events"][2]["npc"] = {"mode": "new", "archetype": "tan_tu"}
    p_r2_pos["story_events"][2]["choices"][0]["success"]["effects"][0] = {
        "type": "linh_thach",
        "budget_frac": [0.25, 0.4],
        "source": "other_purse",
        "npc": "other",
    }
    p_r2_pos["stories"][0]["stages"][2]["conditions"] = {
        "type": "var_cmp",
        "scope": "story",
        "var": "trust",
        "op": ">=",
        "value": 1,
    }
    p_r2_pos["story_events"][2]["choices"][1]["show_conditions"] = {
        "type": "var_cmp",
        "scope": "story",
        "var": "trust",
        "op": ">=",
        "value": 1,
    }
    r2_pos_iss = validate_packs([("selftest_r2_pos", p_r2_pos)], ref, contract={})
    if r2_pos_iss:
        failures.append(
            f"Positive R2 hardening test (penalties in always + scopes.other purse + stage.conditions BFS pruning) had issues: {[x.format_line() for x in r2_pos_iss[:5]]}"
        )

    # 5b. Negative P1-1: CHECK_ALWAYS_POSITIVE_REWARD for every positive reward type on combat/stat checks
    expect_rule(
        "check_always_dao_glimpse",
        lambda p: p["story_events"][1]["choices"][0]["always"].append({"type": "dao_glimpse"}),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_pos_linh_thach_amt",
        lambda p: p["story_events"][1]["choices"][0]["always"].append(
            {"type": "linh_thach", "amount": 30, "source": "stash"}
        ),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_pos_linh_thach_bfrac",
        lambda p: p["story_events"][1]["choices"][1]["always"].append(
            {"type": "linh_thach", "budget_frac": [0.1, 0.2], "source": "stash"}
        ),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_tu_vi",
        lambda p: p["story_events"][1]["choices"][1]["always"].append({"type": "tu_vi", "amount": 20}),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_tree_point",
        lambda p: p["story_events"][1]["choices"][0]["always"].append({"type": "tree_point", "amount": 1}),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_grant_trait",
        lambda p: p["story_events"][1]["choices"][1]["always"].append({"type": "grant_trait", "trait": sample_trait}),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_tie_add_friend",
        lambda p: p["story_events"][1]["choices"][0]["always"].append(
            {"type": "tie_add", "kind": "friend", "holder": "npc", "delta": 20, "npc": "other"}
        ),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_tie_add_debt",
        lambda p: p["story_events"][1]["choices"][1]["always"].append(
            {"type": "tie_add", "kind": "debt", "holder": "npc", "delta": 20, "npc": "other"}
        ),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_pos_sect_standing",
        lambda p: p["story_events"][1]["choices"][0]["always"].append(
            {"type": "sect_standing", "sect": "thien_xu", "amount": 10}
        ),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_talisman",
        lambda p: p["story_events"][1]["choices"][1]["always"].append(
            {"type": "talisman", "talisman": "an_than", "qty": 1}
        ),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )
    expect_rule(
        "check_always_story_set_flag",
        lambda p: p["story_events"][1]["choices"][0]["always"].append(
            {"type": "set_flag", "scope": "story", "flag": "st_selftest_flag", "value": True}
        ),
        "CHECK_ALWAYS_POSITIVE_REWARD",
    )

    # 5c. Negative P1-2: LINH_THACH_NEW_NPC_EMPTY_PURSE & non-preexisting NPC purse rejection
    expect_rule(
        "linh_thach_new_npc_other_purse",
        lambda p: (
            p["pulse_templates"][0].__setitem__("npc", {"mode": "new", "archetype": "tan_tu"}),
            p["pulse_templates"][0]["choices"][0]["success"]["effects"].append(
                {"type": "linh_thach", "amount": 25, "source": "other_purse"}
            ),
        ),
        "LINH_THACH_NEW_NPC_EMPTY_PURSE",
    )
    expect_rule(
        "linh_thach_new_npc_victim",
        lambda p: (
            p["pulse_templates"][0].__setitem__("npc", {"mode": "new", "archetype": "tan_tu"}),
            p["pulse_templates"][0]["choices"][0]["success"]["effects"].append(
                {"type": "linh_thach", "budget_frac": [0.1, 0.2], "source": "victim"}
            ),
        ),
        "LINH_THACH_NEW_NPC_EMPTY_PURSE",
    )
    expect_rule(
        "linh_thach_new_stage_npc_default_target",
        lambda p: (
            p["story_events"][2].__setitem__("npc", {"mode": "new", "archetype": "tan_tu"}),
            p["story_events"][2]["choices"][0]["success"]["effects"].__setitem__(
                0, {"type": "linh_thach", "budget_frac": [0.25, 0.4], "source": "other_purse"}
            ),
        ),
        "LINH_THACH_NEW_NPC_EMPTY_PURSE",
    )
    expect_rule(
        "linh_thach_beast_victim",
        lambda p: p["hook_templates"][0]["choices"][0]["success"]["effects"].append(
            {"type": "linh_thach", "amount": 25, "source": "victim"}
        ),
        "LINH_THACH_SOURCE_RESOLVABLE",
    )

    # 5d. Negative P2-1: story scopes.sect alone does not satisfy linh_thach source='sect'
    expect_rule(
        "linh_thach_sect_story_scope_insufficient",
        lambda p: (
            p["stories"][0]["scopes"].__setitem__("sect", {"mode": "named_key", "key": "thien_xu"}),
            p["story_events"][2]["choices"][0]["success"]["effects"].__setitem__(
                0, {"type": "linh_thach", "budget_frac": [0.25, 0.4], "source": "sect"}
            ),
        ),
        "LINH_THACH_SOURCE_RESOLVABLE",
    )

    # 5e. Negative P2-2: exact effect keys & story scope modes
    expect_rule(
        "var_add_delta_rejected",
        lambda p: p["story_events"][0]["choices"][0]["success"]["effects"].insert(
            0, {"type": "var_add", "scope": "story", "var": "trust", "delta": 1}
        ),
        "FX_VAR_ADD_DELTA_KEY",
    )
    expect_rule(
        "tie_add_invalid_holder",
        lambda p: p["story_events"][2]["choices"][1]["success"]["effects"].append(
            {"type": "tie_add", "kind": "friend", "holder": "other", "delta": 20, "npc": "other"}
        ),
        "FX_TIE_HOLDER",
    )
    expect_rule(
        "story_scope_invalid_mode",
        lambda p: p["stories"][0]["scopes"].__setitem__("sect", {"mode": "new", "key": "thien_xu"}),
        "STORY_SCOPE_MODE",
    )

    # 5f. Negative P2-3: stateful BFS evaluates stage.conditions on nxt transition
    expect_rule(
        "story_stage_cond_unreachable",
        lambda p: p["stories"][0]["stages"][2].__setitem__(
            "conditions", {"type": "var_cmp", "scope": "story", "var": "trust", "op": ">=", "value": 99}
        ),
        "STORY_UNREACHABLE_STAGE",
    )

    # Cross-pack duplicate must fail even with allow_remerge=True
    p_dup_a = copy.deepcopy(base)
    p_dup_b = copy.deepcopy(base)
    remerge_cross_iss = validate_packs([("dup_a", p_dup_a), ("dup_b", p_dup_b)], ref, allow_remerge=True, contract={})
    remerge_rules = {x.rule for x in remerge_cross_iss}
    if "PACK_ID_COLLISION" not in remerge_rules or "PACK_SWE_CHRONICLE_DUP" not in remerge_rules:
        failures.append(f"Cross-pack collision under allow_remerge=True expected PACK_ID_COLLISION + PACK_SWE_CHRONICLE_DUP, got {sorted(remerge_rules)}")

    if failures:
        for f in failures:
            print(f"SELF-TEST FAIL: {f}", file=sys.stderr)
        return 1
    print("OK: check_act8_packs.py --self-test passed (4 positive incl. branching DAG + R1/R2 hardening + 78 negative/track/remerge contract checks).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Validate Act VIII staging packs against engine, L10n, and Act VIII contracts.")
    parser.add_argument("packs", nargs="*", type=Path, help="Staging pack JSON file(s) to validate")
    parser.add_argument("--all", action="store_true", help="Validate all pack_act8_*.json in design/world/depth/act8_deepening/")
    parser.add_argument("--allow-remerge", action="store_true", help="Exempt LIVE_* / WN_DUPLICATE_LIVE collisions only (never masks cross-pack collisions)")
    parser.add_argument("--contract", type=Path, default=None, help="Optional path to CROSSLINK_CONTRACT.json")
    parser.add_argument("--self-test", action="store_true", help="Run built-in positive/negative self-tests")
    parser.add_argument("--json", action="store_true", help="Emit JSON report")
    args = parser.parse_args(argv)

    ref = LiveRef(DATA_DIR)

    if args.self_test:
        return run_self_test(ref)

    paths: list[Path] = list(args.packs)
    if args.all:
        paths.extend(sorted(STAGING_DIR.glob("pack_act8_*.json")))
    if not paths:
        print("Usage: check_act8_packs.py [--all | --allow-remerge | --self-test | <pack.json ...>]", file=sys.stderr)
        return 2

    loaded: list[tuple[str, dict[str, Any]]] = []
    parse_issues: list[Issue] = []
    for p in paths:
        if not p.exists():
            parse_issues.append(Issue("ERROR", "FILE_NOT_FOUND", str(p), "Pack file does not exist"))
            continue
        try:
            data = json.loads(p.read_text(encoding="utf-8"))
        except Exception as exc:
            parse_issues.append(Issue("ERROR", "JSON_SYNTAX", str(p), f"Invalid JSON: {exc}"))
            continue
        loaded.append((p.name, data))

    contract = _load_crosslink_contract(args.contract)
    issues = parse_issues + validate_packs(
        loaded,
        ref,
        allow_remerge=args.allow_remerge,
        contract=contract,
        check_flag_producers=(True if args.all else None),
    )
    errors = [x for x in issues if x.severity == "ERROR"]

    if args.json:
        print(
            json.dumps(
                {
                    "ok": len(errors) == 0,
                    "packs_checked": len(loaded),
                    "error_count": len(errors),
                    "issue_count": len(issues),
                    "issues": [asdict(x) for x in issues],
                },
                ensure_ascii=False,
                indent=2,
            )
        )
    else:
        for iss in issues:
            print(iss.format_line(), file=sys.stderr if iss.severity == "ERROR" else sys.stdout)
        status = "PASS" if not errors else "FAIL"
        print(f"check_act8_packs [{status}]: packs={len(loaded)} errors={len(errors)} warnings={len(issues) - len(errors)}")

    return 0 if not errors else 1


if __name__ == "__main__":
    raise SystemExit(main())
