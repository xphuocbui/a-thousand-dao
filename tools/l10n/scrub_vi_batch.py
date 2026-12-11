#!/usr/bin/env python3
"""Cost-guarded Gemini Batch/Live Vietnamese (vi) Home-Language Scrub pipeline (MP-24 / NL-05).

Detects and translates ONLY genuine English-in-Vietnamese and broken EN/VI hybrid
leaks across the target Vietnamese localization files:
  - Tier-2 overlays under `assets/data/l10n/vi/`:
      * `world_history.json`   (role, appearance, gloss, wants, secret, cause, story, note)
      * `world_provinces.json` (gloss, lore)
      * `combat_effects.json`  ("Hiệu ứng chiến đấu: <EN>" summaries + EN effect names)
      * `items_sets.json`      (EN set stories)
      * `dao_do_map.json`      (deterministic $0 scrub: strip EN prefix from "EN (Hán-Việt)"
                                and localize the 11 elemental start nodes)
      * `ui_terms.json`        (scanned for any remaining EN leaks)
  - Tier-1 UI catalog:
      * `assets/l10n/ui/vi.po` (untranslated EN strings and broken glossary-substituted hybrids)

Model & Safety Policy (docs/gemini-ultra-workflows.md):
  - Default model: `gemini-4-hydrogen` with `--thinking-level low` (FORBIDS `gemini-4-carbon`).
  - Batch API is 50% off Live rates ($0.75 / $3.75 per 1M input/output tokens).
  - Enforces `--max-cost-usd` (default $6.00) and checks Tier-1 3,000,000 concurrent Batch token cap.
  - Pure Python 3 stdlib (`python -I`) for `plan`, `apply`, deterministic validation, and assembly.
  - Lazy-imports `google.genai` ONLY for API subcommands (`run --confirm-spend`, `status`,
    `poll`, `collect --job`, `--retry-live`).
  - Resolves `GEMINI_API_KEY` from `os.environ` with Windows `HKCU\\Environment` fallback
    and NEVER prints the key.
  - Resumable SHA-256 cache under `build/l10n-vi-scrub/cache.json`.

Subcommands:
  plan     Detect leaks, run deterministic dao_do_map preview, build JSONL & cost estimate (0 API calls).
  run      Plan, check spend/token caps, submit Batch job (requires `--confirm-spend`).
  status   Check Gemini Batch job status.
  poll     Poll submitted Batch job until terminal state (`SUCCEEDED`/`FAILED`).
  collect  Download Batch results, compute actual API spend, validate P0/P1 rules,
           optionally `--retry-live` any P0 failures, and assemble staged outputs.
  apply    Copy validated staged files into `assets/` (refuses if `p0_error_count > 0`).
"""

from __future__ import annotations

import argparse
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
import unicodedata
from collections import Counter
from dataclasses import dataclass, field
from typing import Any

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
DEFAULT_REPO_ROOT = SCRIPT_DIR.parents[1]
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import lint_glossary  # noqa: E402
import translate_zh_batch as tzb  # noqa: E402

DEFAULT_OUT_DIR = DEFAULT_REPO_ROOT / "build" / "l10n-vi-scrub"
DEFAULT_MODEL = "gemini-4-hydrogen"
DEFAULT_THINKING_LEVEL = "low"
DEFAULT_BATCH_SIZE = 100
DEFAULT_MAX_COST_USD = 6.00
DEFAULT_POLL_INTERVAL = 20
TIER1_CONCURRENT_TOKEN_CAP = 3_000_000
USD_TO_EUR = 0.92

TARGET_DATA_DOMAINS: tuple[str, ...] = (
    "world_history",
    "world_provinces",
    "combat_effects",
    "items_sets",
    "dao_do_map",
    "ui_terms",
)

# Verified Dec 2026 Live API list rates in USD per 1,000,000 tokens (live_in, live_out).
# Batch API is 50% off Live rates ($0.75 / $3.75 for gemini-4-hydrogen).
MODEL_PRICING_USD_PER_1M: dict[str, tuple[float, float]] = {
    "gemini-4-hydrogen": (1.50, 7.50),
    "gemini-3.8-flash": (0.75, 3.75),
    "gemini-3.8-flash-lite": (0.25, 1.25),
    "gemini-4-neon": (4.00, 20.00),
}

THINKING_OUTPUT_MULTIPLIERS: dict[str, float] = {
    "minimal": 1.0,
    "low": 1.35,
    "medium": 1.85,
    "high": 2.5,
    "xhigh": 3.5,
}

# Regexes
VI_CHAR_RE = re.compile(
    r"[ăâđêôơưĂÂĐÊÔƠƯ"
    r"àáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩị"
    r"òóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ"
    r"ÀÁẢÃẠẰẮẲẴẶẦẤẨẪẬÈÉẺẼẸỀẾỂỄỆÌÍỈĨỊ"
    r"ÒÓỎÕỌỒỐỔỖỘỜỚỞỠỢÙÚỦŨỤỪỨỬỮỰỲÝỶỸỴ]"
)
PRINTF_RE = tzb.PRINTF_RE
TOKEN_RE = tzb.TOKEN_RE
WIKI_LINK_RE = tzb.WIKI_LINK_RE
BBCODE_RE = tzb.BBCODE_RE
COMBAT_EFFECT_PREFIX = "Hiệu ứng chiến đấu:"

# Deterministic Dao Do root start node names (matching canonical Vietnamese elemental names
# without colliding with the distinct "X Khởi" notable nodes like "Hỗn Độn Khởi").
DAO_DO_START_NAMES: dict[str, str] = {
    "0": "Khởi Điểm Hỗn Độn",
    "36": "Khởi Điểm Hỏa",
    "69": "Khởi Điểm Thổ",
    "104": "Khởi Điểm Kim",
    "133": "Khởi Điểm Thủy",
    "174": "Khởi Điểm Băng",
    "187": "Khởi Điểm Mộc",
    "296": "Khởi Điểm Phong",
    "520": "Khởi Điểm Quang",
    "551": "Khởi Điểm Lôi",
    "624": "Khởi Điểm Ám",
}
DAO_DO_PAREN_RE = re.compile(r"^(.+?)\s*\(([^()]+)\)\s*$")

# Letters and letter clusters that NEVER occur in native Vietnamese or Hán-Việt words
NON_VI_LETTER_RE = re.compile(r"[fjwzFJWZ]")
NON_VI_CLUSTER_RE = re.compile(
    r"(?:sh|wh|wr|ck|dg|kn|tw|bl|br|cl|cr|dr|fl|fr|gl|gr|pl|pr|sc|sk|sl|sm|sn|sp|st|sw|"
    r"ct|ft|ld|lf|lk|lm|lp|lt|mp|nd|nk|nt|pt|rb|rc|rd|rf|rg|rk|rl|rm|rn|rp|rs|rt|rv|xt|"
    r"ll|ss|tt|dd|ff|pp|rr|bb|cc|gg|mm|nn|zz|ee|oo|ou|ow|ew|aw|igh|tion|ment|ness|able|ible|less|'s|n't)",
    re.IGNORECASE,
)

# Exact universal / already-Vietnamese UI tokens that should NOT be flagged even if vi == en
UI_EXEMPT_EXACT: set[str] = {
    "Kim", "Phong", "Quang", "Sao", "Tu vi", "Tu Vi",
    "LT", "NPC", "HP", "MP", "OK", "UI", "FPS", "SFX", "BGM", "VFX", "AI", "ID", "XP", "KN", "Lv",
    "VSync", "Dev:", "PLACEHOLDER",
    "vs", "×", "x", "—", "–", "-", "•", "·", "...", "…",
    "Đạo Đồ", "Lạc Hà Tông", "Thiên Xu Tông", "Minh Loan Các", "Thính Vũ Lâu", "Phượng Minh",
    "Công pháp", "CÔNG PHÁP", "Linh căn", "Linh lực", "linh lực", "LINH LỰC", "THẦN THỨC",
    "Linh thạch", "linh thạch", "Thiên Kiếp", "Thiên mệnh", "Thiên phú", "Vấn Đỉnh Bảng",
    "Tụ Linh Đại Trận", "Linh Mạch Cừ", "Linh Điền", "chỉ số",
}
UI_EXEMPT_WORDS_LOWER: set[str] = {
    # Universal UI/tech abbreviations, keyboard/gamepad keys, and unit symbols
    "lt", "npc", "hp", "mp", "ok", "ui", "fps", "sfx", "bgm", "vfx", "ai", "id", "xp", "kn", "lv",
    "vs", "vsync", "dpi", "hud", "menu", "wiki", "json", "dev", "placeholder", "ms", "pp", "ci",
    "na", "ht",
    "d", "q", "e", "w", "a", "s", "n", "m", "i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x",
    "shift", "ctrl", "alt", "enter", "esc", "escape", "del", "delete", "space", "home", "backspace",
    "tab", "pad", "lb", "rb", "rt", "wasd", "pgup", "pgdn",
    "t0", "t1", "t2", "t3", "t4", "t5", "t", "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8",
    "f9", "f10", "f11", "f12",
    # Valid Vietnamese / Hán-Việt words that have no diacritics and never collide with English UI words
    "kim", "phong", "quang", "sao", "tu", "linh", "thach", "dao", "phu", "bao", "thu", "trung",
    "tong", "mon", "chi", "so", "kiem", "tra", "tinh", "huong", "tiep", "noi", "co", "duyen", "tang",
    "cong", "phap", "luc", "thien", "kiep", "menh", "ngu", "dien", "tran", "mach", "cu", "cac",
    "lac", "ha", "an", "than", "suc", "dia", "van", "dinh", "bang", "chien", "tuoi", "nam",
    "dung", "nham", "hoa", "thuy", "tho", "moc", "loi", "am", "duong", "minh", "nguyet",
    "tam", "xuan", "nhi", "dai", "tieu", "hac", "bach", "thanh", "hoang", "xich", "huyen",
    "long", "hai", "giang", "lam", "ngoc", "thiet", "dong", "ngan", "tuyet", "mai",
    "truc", "tung", "cuc", "sen", "lien", "hong", "bich", "thai", "vo", "nguyen", "anh",
    "ket", "luyen", "huyet", "hon", "phach", "cot", "kinh", "khai", "thoat", "nhap", "xuat",
    "chinh", "ta", "ac", "lap", "vinh", "hang", "truong", "sinh", "diet", "su", "huynh",
    "de", "ty", "muoi", "lao", "chu", "khach", "khanh", "uy", "tri", "nhan", "tin", "le",
    "hieu", "phi", "tuong", "hanh", "thuc", "khong", "huu", "dieu", "bi", "mat", "hien",
    "lo", "thang", "tien", "thoai", "ky", "hu", "cao", "thap", "lon", "nho", "moi", "mua", "ban",
    "ngang", "nguy", "bia", "giai", "danh", "ma", "do", "cung", "vien", "lau", "khi",
}

# High-precision English words that unambiguously identify English prose / UI / hybrids
EN_INDICATOR_WORDS: set[str] = {
    "the", "and", "of", "to", "in", "for", "on", "at", "by", "with", "from", "is", "are", "be",
    "or", "an", "as", "if", "not", "all", "per", "max", "min", "bid", "bids", "buy", "sell",
    "rent", "claim", "build", "built", "level", "levels", "slot", "slots", "grade", "grades",
    "tier", "tiers", "step", "steps", "fee", "fees", "age", "qty", "val", "won", "hit", "hits",
    "foe", "foes", "you", "your", "yours", "use", "used", "using", "eat", "low", "high", "pin",
    "lot", "lots", "art", "arts", "bar", "dev", "hop", "hops", "set", "sets", "up", "down",
    "left", "right", "wake", "sleep", "sleeps", "ruin", "ruined", "cap", "caps", "capped",
    "open", "opened", "close", "closed", "back", "next", "prev", "done", "none", "empty",
    "hide", "show", "shown", "sort", "clear", "reset", "save", "load", "exit", "quit", "menu",
    "help", "info", "map", "news", "log", "tab", "tabs", "mode", "rule", "rules", "turn",
    "turns", "base", "free", "home", "pen", "war", "tax", "pay", "pays", "paid", "unpaid",
    "cost", "costs", "gain", "gains", "deal", "deals", "take", "takes", "give", "gives",
    "hold", "holds", "keep", "keeps", "drop", "drops", "need", "needs", "want", "wants",
    "know", "knows", "look", "looks", "make", "makes", "made", "live", "work", "works",
    "play", "run", "runs", "stop", "end", "new", "old", "top", "hot", "cold", "warm", "big",
    "raw", "any", "one", "two", "three", "four", "five", "no", "yes", "off", "out", "away",
    "here", "there", "more", "less", "most", "only", "each", "every", "both", "same", "own",
    "too", "very", "just", "still", "even", "also", "yet", "now", "once", "again", "first",
    "second", "third", "last", "total", "active", "passive", "idle", "ready", "locked",
    "unlocked", "armed", "valid", "invalid", "custom", "auto", "manual", "spare", "goods",
    "item", "items", "sect", "sects", "realm", "realms", "stat", "stats", "point", "points",
    "effect", "effects", "target", "enemy", "enemies", "ally", "allies", "combat", "duel",
    "spar", "battle", "quest", "quests", "event", "events", "story", "lore", "guide", "wiki",
    "codex", "abode", "cave", "plot", "plots", "room", "rooms", "beast", "beasts", "insect",
    "insects", "spirit", "soul", "blood", "pill", "pills", "herb", "herbs", "seed", "seeds",
    "recipe", "recipes", "skill", "skills", "way", "ways", "node", "nodes", "tree", "fire",
    "water", "earth", "metal", "wood", "ice", "wind", "light", "thunder", "dark", "shadow",
    "chaos", "guard", "pouch", "altar", "furnace", "workshop", "workbench", "window", "screen",
    "screens", "button", "click", "press", "drag", "scroll", "hover", "select", "selected",
    "apply", "cancel", "confirm", "accept", "decline", "borrow", "haggle", "trade", "trades",
    "trading", "market", "auction", "barter", "showcase", "upgrade", "repair", "refresh",
    "advance", "retreat", "flee", "kill", "mercy", "death", "life", "year", "years", "season",
    "seasons", "day", "days", "time", "chance", "rate", "limit", "limits", "clamp", "clamps",
    "density", "upkeep", "dormant", "colony", "atrophy", "unslot", "equip", "equipped",
    "context", "return", "returning", "reserve", "reserves", "charge", "threshold",
    "immediate", "immediately", "available", "unavailable", "unreachable", "aligned",
    "raised", "raising", "fixed", "exempt", "carried", "foreseen", "ambush", "blind",
    "direct", "pushing", "harvest", "harvests", "plant", "plants", "plan", "ripe", "stock",
    "schedule", "optimal", "staggered", "brew", "brews", "refill", "attempt", "short",
    "default", "latest", "choose", "which", "whose", "where", "when", "while", "what", "who",
    "why", "how", "that", "this", "these", "those", "it", "its", "they", "them", "their",
    "we", "us", "our", "he", "him", "his", "she", "her", "hers", "my", "mine", "me", "into",
    "onto", "upon", "over", "under", "above", "below", "before", "after", "between", "through",
    "against", "without", "within", "about", "around", "across", "along", "among", "behind",
    "beside", "beyond", "during", "until", "unless", "because", "though", "although",
    "however", "instead", "rather", "either", "neither", "than", "then", "since", "whereas",
    "whether", "cannot", "can", "could", "may", "might", "must", "shall", "should", "will",
    "would", "do", "does", "did", "have", "has", "had", "was", "were", "been", "being",
    "grants", "prevents", "becomes", "enters", "leaves", "opens", "closes", "prices",
    "residence", "residences", "wilderness", "tile", "tiles", "travel", "settlements",
    "grounds", "companions", "taming", "mastery", "devouring", "evolution", "talismans",
    "crafts", "destiny", "perk", "perks", "hammer", "leading", "owner", "owners", "buyer",
    "seller", "bidder", "winner", "status", "details", "summary", "filter", "search",
    "history", "notes", "value", "price", "weight", "bonus", "penalty", "damage", "defense",
    "attack", "shield", "heal", "health", "energy", "power", "speed", "range", "stack",
    "stacks", "buff", "debuff", "stance", "ward", "wards", "formation", "array", "treasure",
    "artifact", "refining", "alchemy", "forging", "brewing", "planting", "harvesting",
    "building", "upgrading", "repairing", "claiming", "renting", "buying", "selling",
    "bidding", "trading", "fighting", "cultivating", "meditating", "breakthrough",
    "tribulation", "succession", "karma", "reputation", "rank", "ranking", "rankings",
    "score", "count", "number", "amount", "percent", "ratio", "chance", "odds", "risk",
    "safe", "danger", "warning", "error", "failed", "success", "complete", "completed",
    "pending", "running", "paused", "stopped", "enabled", "disabled", "true", "false",
    "unknown", "missing", "hidden", "visible", "public", "private", "personal", "global",
    "local", "regional", "world", "province", "place", "site", "city", "town", "village",
    "mountain", "river", "valley", "sea", "forest", "road", "gate", "hall", "pavilion",
    "temple", "sword", "blade", "spear", "staff", "bow", "fan", "bell", "seal", "mirror",
    "cauldron", "scroll", "book", "manual", "jade", "gold", "silver", "iron", "stone",
    "copper", "bronze", "crystal", "pearl", "lotus", "pine", "bamboo", "plum", "orchid",
    "dragon", "phoenix", "tiger", "crane", "turtle", "snake", "wolf", "fox", "bear", "deer",
    "bird", "fish", "worm", "bug", "ant", "bee", "spider", "scorpion", "centipede",
    "elder", "master", "disciple", "novice", "adept", "grandmaster", "patriarch", "matriarch",
    "head", "chief", "leader", "keeper", "guardian", "warden", "merchant", "pedlar", "smith",
    "alchemist", "scholar", "monk", "nun", "priest", "general", "captain", "envoy", "heir",
    "founder", "bandit", "pirate", "hunter", "fisher", "clerk", "steward", "servant", "guest",
    "friend", "rival", "foe", "mentor", "student", "parent", "child", "brother", "sister",
    "son", "daughter", "wife", "husband", "kin", "clan", "house", "family", "order", "pact",
    "oath", "vow", "debt", "loan", "bond", "tie", "ties", "trust", "fear", "respect", "fame",
    "favor", "favour", "grudge", "hatred", "love", "grief", "pride", "shame", "wrath",
    "spend", "spent", "budget", "wallet", "purse", "treasury", "vault", "storage", "bag",
    "pack", "inventory", "equipped", "carried", "stored", "dropped", "loot", "reward",
    "rewards", "prize", "bounty", "offer", "request", "contract", "commission", "task",
    "mission", "stage", "phase", "step", "choice", "option", "options", "action", "actions",
    "ability", "abilities", "trait", "traits", "talent", "talents", "root", "roots",
    "physique", "comprehension", "fortune", "presence", "lifespan", "cultivation",
    "only", "still", "never", "always", "often", "rarely", "already", "soon", "later",
    "today", "tomorrow", "yesterday", "spring", "summer", "autumn", "winter", "north",
    "south", "east", "west", "central", "inner", "outer", "upper", "lower", "front", "rear",
    "single", "double", "triple", "full", "half", "quarter", "extra", "bonus", "minor",
    "major", "great", "grand", "supreme", "divine", "heavenly", "earthly", "mortal",
    "immortal", "ancient", "modern", "lost", "hidden", "secret", "sacred", "cursed",
    "blessed", "broken", "cracked", "damaged", "worn", "pure", "impure", "refined", "crude",
    "rare", "common", "uncommon", "epic", "legendary", "mythic", "unique", "special",
    "normal", "standard", "basic", "advanced", "master", "perfect", "flawed", "failed",
    "wt", "step(s)", "brew(s)", "slot(s)", "day(s)", "year(s)", "season(s)", "turn(s)",
    "item(s)", "point(s)", "stack(s)", "level(s)", "piece(s)", "charge(s)",
}


@dataclass
class ScrubItem:
    """Single EN-in-VI leak item scheduled for translation or deterministic scrub."""

    entry_id: str
    kind: str  # "ui" | "data"
    domain: str  # "ui" or overlay stem
    vi_current: str  # current VI string in repo
    en_source: str  # authoritative EN string (or stripped EN rules text for combat_effects)
    context: str
    reason: str
    source_hash: str
    deterministic_value: str | None = None
    # Metadata for validation & re-assembly
    po_key: tuple[str, str] | None = None
    po_msgctxt: str = ""
    json_path: list[str | int] | None = None
    record_id: str = ""
    field_name: str = ""


def utc_now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat()


def nfc(text: str) -> str:
    return unicodedata.normalize("NFC", text)


def check_model_allowed(model: str) -> None:
    low = model.strip().lower()
    if "carbon" in low:
        raise ValueError(
            f"Model {model!r} is forbidden by docs/gemini-ultra-workflows.md; use {DEFAULT_MODEL!r}."
        )


def compute_source_hash(entry_id: str, vi_current: str, en_source: str, context: str) -> str:
    payload = f"vi-scrub-v1\0{entry_id}\0{vi_current}\0{en_source}\0{context}".encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


def _strip_markup(text: str) -> str:
    s = TOKEN_RE.sub(" ", text)
    s = BBCODE_RE.sub(" ", s)
    s = re.sub(r"\[\[([^\]|\n]+)(?:\|([^\]\n]*))?\]\]", lambda m: " " + (m.group(2) or "") + " ", s)
    s = re.sub(r"\b(?:Ctrl|Shift|Alt)\+[A-Za-z0-9]+\b", " ", s, flags=re.IGNORECASE)
    s = re.sub(r"\bAND/OR\b", " ", s)
    s = re.sub(r"\b(?:min|max)\s*\(", "(", s)
    return s


def _extract_ascii_words(text: str) -> list[str]:
    stripped = _strip_markup(text)
    words = re.findall(r"[A-Za-z\u00C0-\u024F\u1E00-\u1EFF']+", stripped)
    return [w.strip("'") for w in words if w.strip("'") and not VI_CHAR_RE.search(w)]


def _has_english_word(text: str) -> tuple[bool, list[str]]:
    """Returns (is_english, matched_words) using strict non-VI morphology + EN vocabulary."""
    ascii_words = _extract_ascii_words(text)
    hits: list[str] = []
    for w in ascii_words:
        wl = w.lower()
        if wl in UI_EXEMPT_WORDS_LOWER:
            continue
        if len(w) <= 1 and wl not in ("a",):
            continue
        if wl in EN_INDICATOR_WORDS:
            hits.append(w)
            continue
        if NON_VI_LETTER_RE.search(w) and len(w) >= 2:
            hits.append(w)
            continue
        if len(w) >= 3 and NON_VI_CLUSTER_RE.search(w):
            hits.append(w)
            continue
    return (len(hits) > 0, hits)


def detect_po_leak(msgid: str, vi_val: str, en_val: str) -> str | None:
    """Returns leak reason string if `vi_val` in `vi.po` is an EN or hybrid leak, else None."""
    if not vi_val or not vi_val.strip():
        return None
    s = vi_val.strip()
    if s in UI_EXEMPT_EXACT:
        return None

    stripped = _strip_markup(s)
    words = re.findall(r"[A-Za-z\u00C0-\u024F\u1E00-\u1EFF]+", stripped)
    if not words:
        return None

    has_vi = bool(VI_CHAR_RE.search(stripped))
    is_en, en_hits = _has_english_word(s)

    if en_val and s == en_val.strip():
        # Identical to English
        if not has_vi:
            # Check if every word is exempt (e.g. "Kim", "{v} LT", "NPC")
            non_exempt = [w for w in words if w.lower() not in UI_EXEMPT_WORDS_LOWER]
            if not non_exempt:
                return None
            # Single-word ASCII equal to EN: flag if English indicator, non-VI cluster/letter, or len >= 3
            if is_en or len(non_exempt) >= 2 or any(len(w) >= 3 for w in non_exempt):
                return "po_eq_en_no_vi"
            return None
        else:
            # Has Vietnamese diacritics AND equals EN: flag if English words are present
            # (e.g. "Spirit Insects (Linh Trùng)", "Borrow {p0} / {p1} linh thạch")
            if is_en:
                return f"po_eq_en_mixed({','.join(en_hits[:3])})"
            return None

    # vi_val != en_val: catch broken glossary-substituted hybrids
    # e.g. "Phẩm giai and slots", "Mua {p0} from {p1}", "Tất cả-In Bid is only available..."
    if not has_vi:
        if is_en and len(en_hits) >= 1:
            # Make sure it's not a pure Vietnamese ASCII label like "Tu vi: {from} -> {to}" or "Dung nham"
            non_exempt = [w for w in words if w.lower() not in UI_EXEMPT_WORDS_LOWER]
            if non_exempt:
                return f"po_hybrid_no_vi({','.join(en_hits[:3])})"
        return None

    # Has VI diacritics AND differs from EN:
    # 1. Catch any multi-word English leak
    strong_hits = [w for w in en_hits if w.lower() not in ("a", "in", "on", "to", "no", "an", "as", "at", "do", "go", "so", "up", "by", "or", "be", "me", "my", "we", "us", "he", "it", "am", "is", "of", "if")]
    if len(en_hits) >= 2 and len(strong_hits) >= 1:
        return f"po_hybrid({','.join(en_hits[:3])})"

    # 2. Catch ANY non-exempt ASCII word shared verbatim with en_val (catches all 1-word
    #    Việt-Anh hybrids like "Advance Mùa", "Xác nhận or Hủy", "Attempt đột phá",
    #    "Đấu giá House", "Phường thị Closed", "Great tông môn", "(Accept)", etc.)
    if en_val:
        vi_no_bool = re.sub(r"\bAND/OR\b", " ", s)
        vi_ascii = _extract_ascii_words(vi_no_bool)
        en_ascii_low = {w.lower() for w in _extract_ascii_words(en_val)}
        shared_leaks: list[str] = []
        for w in vi_ascii:
            wl = w.lower()
            if len(w) < 2:
                continue
            if wl in UI_EXEMPT_WORDS_LOWER:
                continue
            if wl in en_ascii_low:
                # Confirm it's either an English indicator, non-VI morphology, or len >= 3 ASCII word
                if (
                    wl in EN_INDICATOR_WORDS
                    or NON_VI_LETTER_RE.search(w)
                    or (len(w) >= 3 and NON_VI_CLUSTER_RE.search(w))
                    or len(w) >= 3
                ):
                    shared_leaks.append(w)
        if shared_leaks:
            return f"po_hybrid_shared({','.join(shared_leaks[:3])})"
    return None


def scan_all_targets(
    repo_root: pathlib.Path,
    *,
    scope: str = "all",
    files: list[str] | None = None,
) -> tuple[list[ScrubItem], dict[str, Any]]:
    """Scans the 6 target VI data overlays + vi.po and returns all genuine EN-in-VI leak items."""
    items: list[ScrubItem] = []
    stats: dict[str, Any] = {
        "by_domain": {},
        "total_api_items": 0,
        "total_deterministic_items": 0,
    }

    # Load base world_history for character sex/canon context
    base_wh_people: dict[str, dict[str, Any]] = {}
    base_wh_path = repo_root / "assets" / "data" / "world_history.json"
    if base_wh_path.exists():
        bwh = json.loads(base_wh_path.read_text(encoding="utf-8"))
        for p in bwh.get("people", []):
            if isinstance(p, dict) and p.get("key"):
                base_wh_people[str(p["key"])] = p

    selected_domains = list(TARGET_DATA_DOMAINS)
    if files:
        norm = [f.strip().removesuffix(".json") for f in files if f.strip()]
        bad = [f for f in norm if f not in TARGET_DATA_DOMAINS]
        if bad:
            raise ValueError(f"Unsupported domain(s) {bad}; allowed: {TARGET_DATA_DOMAINS}")
        selected_domains = norm

    vi_data_dir = repo_root / "assets" / "data" / "l10n" / "vi"
    en_data_dir = repo_root / "assets" / "data" / "l10n" / "en"

    if scope in ("data", "all"):
        for dom in selected_domains:
            vi_path = vi_data_dir / f"{dom}.json"
            en_path = en_data_dir / f"{dom}.json"
            vi_doc = json.loads(vi_path.read_text(encoding="utf-8"))
            en_doc = json.loads(en_path.read_text(encoding="utf-8")) if en_path.exists() else {}
            vi_recs = vi_doc.get("records", {})
            en_recs = en_doc.get("records", {})
            dom_count = 0
            dom_det = 0
            dom_by_field: Counter[str] = Counter()

            if dom == "dao_do_map":
                for rec_id, rec in vi_recs.items():
                    if not isinstance(rec, dict):
                        continue
                    nm = str(rec.get("name", ""))
                    if not nm:
                        continue
                    det_val: str | None = None
                    reason = ""
                    if rec_id in DAO_DO_START_NAMES:
                        if nm != DAO_DO_START_NAMES[rec_id]:
                            det_val = DAO_DO_START_NAMES[rec_id]
                            reason = "dao_do_start_node"
                    else:
                        m = DAO_DO_PAREN_RE.match(nm)
                        if m:
                            inner = m.group(2).strip()
                            if inner and inner != nm:
                                det_val = inner
                                reason = "dao_do_strip_en_prefix"
                    if det_val is not None:
                        en_nm = str((en_recs.get(rec_id) or {}).get("name", nm))
                        eid = f"data::dao_do_map::{rec_id}.name"
                        ctx = f"overlay=dao_do_map; node_id={rec_id}"
                        items.append(
                            ScrubItem(
                                entry_id=eid,
                                kind="data",
                                domain="dao_do_map",
                                vi_current=nm,
                                en_source=en_nm,
                                context=ctx,
                                reason=reason,
                                source_hash=compute_source_hash(eid, nm, en_nm, ctx),
                                deterministic_value=det_val,
                                json_path=["records", rec_id, "name"],
                                record_id=rec_id,
                                field_name="name",
                            )
                        )
                        dom_det += 1
                        dom_by_field["name"] += 1

            elif dom == "world_history":
                target_fields = ("role", "appearance", "gloss", "wants", "secret", "cause", "story", "note")
                for rec_id, rec in vi_recs.items():
                    if not isinstance(rec, dict):
                        continue
                    # Never touch chronicle events (already 100% VI) or beasts (already 100% VI)
                    if "." not in rec_id or rec_id.startswith("beast."):
                        continue
                    en_rec = en_recs.get(rec_id) or {}
                    rec_name = str(rec.get("name", ""))
                    rec_han = str(rec.get("name_han", ""))
                    sex_note = ""
                    if rec_id.startswith("person."):
                        pkey = rec_id.split(".", 1)[1]
                        bp = base_wh_people.get(pkey) or {}
                        sx = str(bp.get("sex", "")).upper()
                        if sx == "F":
                            sex_note = "; sex=F (nữ: bà/nàng/cô)"
                        elif sx == "M":
                            sex_note = "; sex=M (nam: ông/hắn/y)"
                    for fk in target_fields:
                        fv = rec.get(fk)
                        if not isinstance(fv, str) or not fv.strip():
                            continue
                        efv = str(en_rec.get(fk, "") or "")
                        if fv.strip() == efv.strip():
                            reason = "wh_eq_en"
                        else:
                            # Also check if somehow hybrid EN prose slipped into a diff field
                            is_en, hits = _has_english_word(fv)
                            if is_en and len(hits) >= 3 and not VI_CHAR_RE.search(fv):
                                reason = f"wh_en_prose({','.join(hits[:3])})"
                            else:
                                continue
                        eid = f"data::world_history::{rec_id}.{fk}"
                        ctx = f"overlay=world_history; rec={rec_id}; field={fk}; name={rec_name}" + (
                            f" ({rec_han})" if rec_han else ""
                        ) + sex_note
                        items.append(
                            ScrubItem(
                                entry_id=eid,
                                kind="data",
                                domain="world_history",
                                vi_current=fv,
                                en_source=efv or fv,
                                context=ctx,
                                reason=reason,
                                source_hash=compute_source_hash(eid, fv, efv or fv, ctx),
                                json_path=["records", rec_id, fk],
                                record_id=rec_id,
                                field_name=fk,
                            )
                        )
                        dom_count += 1
                        dom_by_field[fk] += 1

            elif dom == "world_provinces":
                for rec_id, rec in vi_recs.items():
                    if not isinstance(rec, dict):
                        continue
                    en_rec = en_recs.get(rec_id) or {}
                    rec_name = str(rec.get("name", ""))
                    rec_han = str(rec.get("name_han", ""))
                    for fk in ("gloss", "lore"):
                        fv = rec.get(fk)
                        if not isinstance(fv, str) or not fv.strip():
                            continue
                        efv = str(en_rec.get(fk, "") or "")
                        if fv.strip() == efv.strip():
                            reason = "wp_eq_en"
                        else:
                            is_en, hits = _has_english_word(fv)
                            if is_en and len(hits) >= 3 and not VI_CHAR_RE.search(fv):
                                reason = f"wp_en_prose({','.join(hits[:3])})"
                            else:
                                continue
                        eid = f"data::world_provinces::{rec_id}.{fk}"
                        ctx = f"overlay=world_provinces; rec={rec_id}; field={fk}; province={rec_name}" + (
                            f" ({rec_han})" if rec_han else ""
                        )
                        items.append(
                            ScrubItem(
                                entry_id=eid,
                                kind="data",
                                domain="world_provinces",
                                vi_current=fv,
                                en_source=efv or fv,
                                context=ctx,
                                reason=reason,
                                source_hash=compute_source_hash(eid, fv, efv or fv, ctx),
                                json_path=["records", rec_id, fk],
                                record_id=rec_id,
                                field_name=fk,
                            )
                        )
                        dom_count += 1
                        dom_by_field[fk] += 1

            elif dom == "combat_effects":
                for rec_id, rec in vi_recs.items():
                    if not isinstance(rec, dict):
                        continue
                    en_rec = en_recs.get(rec_id) or {}
                    nm = str(rec.get("name", "") or "")
                    sm = str(rec.get("summary", "") or "")
                    enm = str(en_rec.get("name", "") or "")
                    esm = str(en_rec.get("summary", "") or "")

                    # 1. Combat effect name: EN if eq EN without VI chars, or eq EN with EN indicator words
                    nm_flag = False
                    if nm and enm and nm.strip() == enm.strip():
                        if not VI_CHAR_RE.search(nm) and re.search(r"[A-Za-z]{2,}", nm):
                            nm_flag = True
                        else:
                            is_en, hits = _has_english_word(nm)
                            if is_en and any(h.lower() in {"sit", "as", "sat", "walked", "out", "of", "the", "and", "in", "on", "to", "for", "from", "with"} for h in hits):
                                nm_flag = True
                    if nm_flag:
                        eid = f"data::combat_effects::{rec_id}.name"
                        en_hint = esm[:160] if esm else sm[:160]
                        ctx = f"overlay=combat_effects; field=effect_name; key={rec_id}; rules_hint={en_hint}"
                        items.append(
                            ScrubItem(
                                entry_id=eid,
                                kind="data",
                                domain="combat_effects",
                                vi_current=nm,
                                en_source=enm or nm,
                                context=ctx,
                                reason="ce_name_en",
                                source_hash=compute_source_hash(eid, nm, enm or nm, ctx),
                                json_path=["records", rec_id, "name"],
                                record_id=rec_id,
                                field_name="name",
                            )
                        )
                        dom_count += 1
                        dom_by_field["name"] += 1

                    # 2. Combat effect summary: machine-prefixed "Hiệu ứng chiến đấu: <EN>" or raw EN
                    sm_flag = False
                    en_clean = esm
                    if sm.startswith(COMBAT_EFFECT_PREFIX):
                        rest = sm[len(COMBAT_EFFECT_PREFIX):].strip()
                        sm_flag = True
                        en_clean = esm.strip() if esm.strip() else rest
                        if en_clean.startswith(COMBAT_EFFECT_PREFIX):
                            en_clean = en_clean[len(COMBAT_EFFECT_PREFIX):].strip()
                    elif sm and esm and sm.strip() == esm.strip() and not VI_CHAR_RE.search(sm):
                        sm_flag = True
                        en_clean = esm.strip()
                    if sm_flag and en_clean:
                        eid = f"data::combat_effects::{rec_id}.summary"
                        ctx = f"overlay=combat_effects; field=effect_summary; key={rec_id}"
                        items.append(
                            ScrubItem(
                                entry_id=eid,
                                kind="data",
                                domain="combat_effects",
                                vi_current=sm,
                                en_source=en_clean,
                                context=ctx,
                                reason="ce_prefixed_summary",
                                source_hash=compute_source_hash(eid, sm, en_clean, ctx),
                                json_path=["records", rec_id, "summary"],
                                record_id=rec_id,
                                field_name="summary",
                            )
                        )
                        dom_count += 1
                        dom_by_field["summary"] += 1

            elif dom == "items_sets":
                for rec_id, rec in vi_recs.items():
                    if not isinstance(rec, dict):
                        continue
                    en_rec = en_recs.get(rec_id) or {}
                    set_name = str(rec.get("name", "") or "")
                    st = str(rec.get("story", "") or "")
                    est = str(en_rec.get("story", "") or "")
                    if not st.strip():
                        continue
                    if st.strip() == est.strip() or (not VI_CHAR_RE.search(st) and _has_english_word(st)[0]):
                        eid = f"data::items_sets::{rec_id}.story"
                        ctx = f"overlay=items_sets; rec={rec_id}; field=story; set_name={set_name}"
                        items.append(
                            ScrubItem(
                                entry_id=eid,
                                kind="data",
                                domain="items_sets",
                                vi_current=st,
                                en_source=est or st,
                                context=ctx,
                                reason="sets_story_en",
                                source_hash=compute_source_hash(eid, st, est or st, ctx),
                                json_path=["records", rec_id, "story"],
                                record_id=rec_id,
                                field_name="story",
                            )
                        )
                        dom_count += 1
                        dom_by_field["story"] += 1

            elif dom == "ui_terms":
                for rec_id, rec in vi_recs.items():
                    if not isinstance(rec, dict):
                        continue
                    en_rec = en_recs.get(rec_id) or {}
                    for fk, fv in rec.items():
                        if not isinstance(fv, str) or not fv.strip():
                            continue
                        efv = str(en_rec.get(fk, "") or "")
                        reason = detect_po_leak(f"{rec_id}.{fk}", fv, efv)
                        if reason:
                            eid = f"data::ui_terms::{rec_id}.{fk}"
                            ctx = f"overlay=ui_terms; rec={rec_id}; field={fk}"
                            items.append(
                                ScrubItem(
                                    entry_id=eid,
                                    kind="data",
                                    domain="ui_terms",
                                    vi_current=fv,
                                    en_source=efv or fv,
                                    context=ctx,
                                    reason=reason,
                                    source_hash=compute_source_hash(eid, fv, efv or fv, ctx),
                                    json_path=["records", rec_id, fk],
                                    record_id=rec_id,
                                    field_name=fk,
                                )
                            )
                            dom_count += 1
                            dom_by_field[fk] += 1

            stats["by_domain"][dom] = {
                "api_items": dom_count,
                "deterministic_items": dom_det,
                "by_field": dict(sorted(dom_by_field.items())),
            }
            stats["total_api_items"] += dom_count
            stats["total_deterministic_items"] += dom_det

    if scope in ("ui", "all"):
        ui_dir = repo_root / "assets" / "l10n" / "ui"
        _, vi_entries, vi_errs = tzb.parse_po_file(ui_dir / "vi.po")
        _, en_entries, en_errs = tzb.parse_po_file(ui_dir / "en.po")
        if vi_errs or en_errs:
            raise RuntimeError(f"PO parse errors: {vi_errs + en_errs}")
        en_map = {e.key: (e.values[0] if e.values else "") for e in en_entries}
        ui_count = 0
        ui_by_reason: Counter[str] = Counter()

        for entry in vi_entries:
            vi_val = entry.values[0] if entry.values else ""
            en_val = en_map.get(entry.key, "")
            reason = detect_po_leak(entry.msgid, vi_val, en_val)
            if not reason:
                continue
            eid = f"ui::{entry.msgctxt}::{entry.msgid}"
            ctx_parts = [f"ui_key={entry.msgid}"]
            if entry.msgctxt:
                ctx_parts.append(f"msgctxt={entry.msgctxt}")
            ctx = "; ".join(ctx_parts)
            # Use clean EN source when available (crucial for broken hybrids like "Tất cả-In Bid")
            en_src = en_val if en_val.strip() else vi_val
            items.append(
                ScrubItem(
                    entry_id=eid,
                    kind="ui",
                    domain="ui",
                    vi_current=vi_val,
                    en_source=en_src,
                    context=ctx,
                    reason=reason,
                    source_hash=compute_source_hash(eid, vi_val, en_src, ctx),
                    po_key=entry.key,
                    po_msgctxt=entry.msgctxt,
                )
            )
            ui_count += 1
            ui_by_reason[reason.split("(")[0]] += 1

        stats["by_domain"]["ui_po"] = {
            "api_items": ui_count,
            "deterministic_items": 0,
            "by_reason": dict(sorted(ui_by_reason.items())),
        }
        stats["total_api_items"] += ui_count

    return items, stats


# ---------------------------------------------------------------------------
# System Prompt & Batch Request Construction
# ---------------------------------------------------------------------------


def load_glossary_doc(repo_root: pathlib.Path) -> dict[str, Any]:
    return json.loads((repo_root / "assets" / "data" / "glossary.json").read_text(encoding="utf-8"))


def build_vi_system_instruction(glossary_doc: dict[str, Any]) -> str:
    """Builds the deterministic Vietnamese xianxia localization system prompt."""
    term_lines: list[str] = []
    for t in glossary_doc.get("terms", []):
        if not isinstance(t, dict):
            continue
        vi_v = str(t.get("vi", "")).strip()
        en_v = str(t.get("en", "")).strip()
        tier = str(t.get("tier", "")).strip()
        if vi_v and en_v:
            term_lines.append(f"  [{tier}] EN: {en_v} => VI: {vi_v}")

    collision_lines = [
        f"- {k}: {v}" for k, v in sorted((glossary_doc.get("collision_rules") or {}).items())
    ]

    return "\n".join(
        [
            "You are the lead Vietnamese xianxia (tu tiên / tiên hiệp) localization writer and editor for the game *Vạn Đạo Trường Sinh* (*Ten Thousand Daos*).",
            "Your task is to translate leaked English prose, English combat effect names/rules, province/set/character lore, and untranslated or broken-hybrid UI strings into authentic, crisp, idiomatic **Vietnamese** (Tiếng Việt chuẩn, giàu văn phong tiên hiệp Hán-Việt).",
            "",
            "## Style & Register",
            "- **Pure Vietnamese + Hán-Việt**: Never add English parenthetical glosses in Vietnamese! If an English UI string is formatted as `English Term (Hán-Việt)` (e.g. `Spirit Insects (Linh Trùng)`, `Advance Realm (Thú Đột Phá)`, `Crafts (đạo nghệ)`), render cleanly in Vietnamese ONLY (`Linh Trùng`, `Thú Đột Phá`, `Đạo nghệ`).",
            "- **Keep canon Hán-Việt proper nouns intact**: Never translate or alter existing Hán-Việt person names, sect names, province/place names, artifact names, or Dao Way names (e.g. `Thiên Xu Tông`, `Bắc Thần Ấn`, `Chiết Kích Nguyên`, `Tinh Tủy Mạch`, `Thính Vũ Lâu`, `Lạc Hà Tông`, `U Lan`, `Cựu Các`, `Thôi Sat`, `Hàn Giang Độc Điếu`).",
            "- **Character gender & pronouns**: When `sex=F (nữ)` is provided in `ctx`, use feminine Vietnamese pronouns (`bà`, `nàng`, `cô`, `nữ tu`); when `sex=M (nam)` is provided, use masculine pronouns (`ông`, `hắn`, `y`, `nam tu`).",
            "- **Combat effects (`overlay=combat_effects`)**:",
            "  - For `field=effect_name`: translate into a concise, evocative 2–5 word Vietnamese / Hán-Việt combat effect name matching xianxia martial/cultivation style (e.g. `Ageless Pine` -> `Tùng Cổ Bất Lão`, `A Bite on the Line` -> `Cá Cắn Câu`, `Answering Wave` -> `Ứng Ba`, `Called Blow` -> `Đòn Ấn Định`).",
            "  - For `field=effect_summary`: translate the rules text cleanly into natural Vietnamese combat rules prose. **NEVER** prepend `Hiệu ứng chiến đấu:`! Keep numeric values, percentages, seconds (`s` or `giây`), stack counts, and set piece counts (`bộ đủ 3 món`) crystal clear and accurate.",
            "- **World history & province `gloss`**: translate the English poetic gloss/meaning into a concise, evocative Vietnamese phrase explaining the name's meaning (e.g. `Ice Heart` -> `Băng Tâm — Trái tim băng giá` or simply `Băng tâm / Lòng băng giá`; `Sect of the Heavenly Pivot` -> `Tông môn của Thiên Xu`; `North Star Seal` -> `Ấn Bắc Thần`). Keep it short and natural.",
            "- **UI strings (`ui_key=...`)**: match UI conciseness for buttons, tabs, tooltips, and labels. Fix broken hybrids cleanly from the authoritative `en` field (e.g. `All-In Bid` -> `Đặt cược tất tay`, `Grade and slots` -> `Phẩm giai và ô công trình`, `Buy {p0} from {p1} ({p2})` -> `Mua {p0} từ {p1} ({p2})`). Keep `LT` for linh thạch abbreviations when `en` uses `LT`.",
            "",
            "## HARD INVARIANTS (P0 — violations fail CI)",
            "1. PLACEHOLDERS: Keep EVERY `{...}` placeholder (e.g. `{p0}`, `{p1}`, `{name}`, `{t}`, `{who}`, `{n}`, `{target}`, `{v}`, `{stat}`) verbatim with exact spelling and braces. Never translate, drop, rename, or invent placeholders.",
            "2. ZERO PRINTF SPECIFIERS: Never output `%s`, `%d`, `%f`, `%.1f`, `%x`, etc. (Note: literal percentage signs like `10%` or `+15%` are fine; only printf format specifiers like `%s`/`%d` are forbidden.)",
            "3. BBCODE TAGS: Preserve every Godot BBCode tag verbatim (`[b]`, `[/b]`, `[i]`, `[/i]`, `[color=...]`, `[/color]`, `[url=...]`, `[/url]`, etc.).",
            "4. WIKI LINKS: For `[[key|display]]`, keep `key` verbatim in ASCII snake_case and translate ONLY `display` -> `[[key|hiển thị tiếng Việt]]`. For `[[key]]`, keep `[[key]]` verbatim.",
            "5. NEWLINES: Never insert `\\n` into single-line strings; preserve intentional `\\n` line breaks in multiline strings.",
            "6. GLOSSARY COLLISION RULES (C1–C10 — STRICT):",
            "   - C1: NEVER use `Luyện Khí` for Artifact Refining — always use `Luyện Bảo` / `Luyện Chế` / `Khí Đạo`. `Luyện Khí` is ONLY Realm 0 (Qi Refining).",
            "   - C2: NEVER write `Kim Đan` — Realm 2 is ALWAYS `Kết Đan`.",
            "   - C3: NEVER write `Kinh Mạch Đồ` — ALWAYS `Đạo Đồ`.",
            "   - C4: NEVER write `Khởi Nguyên` or `Đan Điền` — Dao Source is ALWAYS `Đạo Nguyên` (for generic 'origin/beginning' use `khởi đầu`, `nguồn gốc`, `nguyên thủy`, `khởi nguồn`, NEVER `Khởi Nguyên`!).",
            "   - C5: NEVER write `secret realm` — ALWAYS `Bí Cảnh`.",
            "   - C6: In `ui_key` entries mentioning techniques/manuals (`công pháp`, `technique`, `cong_phap`, `layer`) that do NOT have `msgctxt=tech_layer` or `msgctxt=realm_layer`, write `tầng công pháp` instead of bare `tầng`.",
            "   - C7: NEVER conflate `cơ duyên` (Fortuitous Encounter) with `kỳ ngộ` (Lucky Encounter).",
            "   - C8: NEVER introduce the phrase `chân truyền` into `ui_key` entries unless `msgctxt=sect_rank` or `msgctxt=item_provenance` (use `đệ tử thân truyền` or `bí tịch truyền thừa` instead!).",
            "   - C9: Always write full Vietnamese diacritics on Hán-Việt terms (`huyết`, `linh lực`, `khí huyết`, `ngộ tính`, `căn cốt`, `đan độc`, `tâm ma`, `linh thạch`, `cảnh giới`, `thọ nguyên`; valid `tu vi` has no diacritics). Never output raw snake_case stat IDs (`ngo_tinh`, `can_cot`, etc.).",
            "   - C10: Never use square brackets for bilingual glosses.",
            "7. NO LEAKED ENGLISH PROSE: Translate all English prose completely into natural Vietnamese (except placeholders, BBCode tags, Wiki keys, and standard abbreviations like `LT`, `NPC`, `HP`, `FPS`, `OK`, `vs`).",
            "8. OUTPUT FORMAT: Return STRICT JSON of the form `{\"translations\": {\"<id>\": \"<vietnamese_text>\", ...}}` containing EVERY requested item id.",
            "",
            "## Collision Rules Reference (assets/data/glossary.json)",
            *collision_lines,
            "",
            "## Authoritative Glossary (EN => VI)",
            *term_lines,
        ]
    )


def estimate_vi_output_tokens(items: list[ScrubItem]) -> int:
    """Estimates Vietnamese JSON output tokens (Vietnamese is ~1.15-1.30x English char length, ~2.8 chars/token)."""
    total = 24
    for it in items:
        src = it.en_source or it.vi_current
        total += max(8, int(len(src) * 0.48)) + 8
    return total


def estimate_costs(
    model: str,
    input_tokens: int,
    visible_output_tokens: int,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> dict[str, Any]:
    live_in_rate, live_out_rate = MODEL_PRICING_USD_PER_1M.get(
        model, MODEL_PRICING_USD_PER_1M[DEFAULT_MODEL]
    )
    tl = thinking_level.strip().lower()
    mult = THINKING_OUTPUT_MULTIPLIERS.get(tl, THINKING_OUTPUT_MULTIPLIERS[DEFAULT_THINKING_LEVEL])
    est_thinking = max(0, int(round(visible_output_tokens * (mult - 1.0))))
    billed_out = visible_output_tokens + est_thinking
    live_usd = (input_tokens / 1_000_000.0) * live_in_rate + (billed_out / 1_000_000.0) * live_out_rate
    batch_usd = live_usd * 0.5
    return {
        "model": model,
        "thinking_level": tl,
        "thinking_output_multiplier": mult,
        "rates_usd_per_1m_batch": {"input": live_in_rate * 0.5, "output": live_out_rate * 0.5},
        "estimated_input_tokens": input_tokens,
        "estimated_visible_output_tokens": visible_output_tokens,
        "estimated_thinking_tokens": est_thinking,
        "estimated_output_tokens": billed_out,
        "live_usd": round(live_usd, 4),
        "batch_usd": round(batch_usd, 4),
        "batch_eur": round(batch_usd * USD_TO_EUR, 4),
    }


def build_batch_user_prompt(chunk: list[ScrubItem]) -> str:
    payload: list[dict[str, Any]] = []
    for idx, it in enumerate(chunk):
        obj: dict[str, Any] = {
            "id": str(idx),
            "ctx": it.context,
            "en": it.en_source,
        }
        if it.vi_current and it.vi_current != it.en_source and not it.vi_current.startswith(COMBAT_EFFECT_PREFIX):
            obj["current_vi_hybrid"] = it.vi_current
        req_tokens = sorted(set(TOKEN_RE.findall(it.vi_current) + TOKEN_RE.findall(it.en_source)))
        if req_tokens:
            obj["required_tokens"] = [f"{{{t}}}" for t in req_tokens]
        payload.append(obj)

    return "\n".join(
        [
            f"Translate the following {len(chunk)} entries into natural, idiomatic Vietnamese (Tiếng Việt tiên hiệp).",
            'Return ONLY valid JSON: {"translations": {"0": "...", ...}}.',
            "",
            "Entries:",
            json.dumps(payload, ensure_ascii=False, indent=2),
        ]
    )


def load_cache(cache_path: pathlib.Path) -> dict[str, dict[str, Any]]:
    if not cache_path.exists():
        return {}
    try:
        doc = json.loads(cache_path.read_text(encoding="utf-8"))
        if isinstance(doc, dict) and isinstance(doc.get("entries"), dict):
            return doc["entries"]
    except Exception:
        pass
    return {}


def save_cache(cache_path: pathlib.Path, entries: dict[str, dict[str, Any]]) -> None:
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "schema_version": 1,
        "locale": "vi",
        "updated_at": utc_now_iso(),
        "entry_count": len(entries),
        "entries": entries,
    }
    cache_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")


def build_plan(
    *,
    repo_root: pathlib.Path,
    out_dir: pathlib.Path,
    scope: str,
    files: list[str] | None,
    model: str,
    thinking_level: str,
    batch_size: int,
    limit: int | None,
    changed_only: bool,
) -> dict[str, Any]:
    check_model_allowed(model)
    glossary_doc = load_glossary_doc(repo_root)
    system_instruction = build_vi_system_instruction(glossary_doc)
    sys_tokens = tzb.estimate_tokens(system_instruction)

    all_items, scan_stats = scan_all_targets(repo_root, scope=scope, files=files)
    cache_path = out_dir / "cache.json"
    cache = load_cache(cache_path) if changed_only else {}

    det_items: list[ScrubItem] = []
    cached_items: list[ScrubItem] = []
    pending_items: list[ScrubItem] = []

    for it in all_items:
        if it.deterministic_value is not None:
            det_items.append(it)
            continue
        if changed_only:
            c_rec = cache.get(it.entry_id)
            if isinstance(c_rec, dict) and c_rec.get("source_hash") == it.source_hash:
                cached_items.append(it)
                continue
        pending_items.append(it)

    if limit is not None and limit >= 0:
        pending_items = pending_items[:limit]

    # Group pending items by domain so prompts keep shared style context
    by_domain: dict[str, list[ScrubItem]] = {}
    for it in pending_items:
        by_domain.setdefault(it.domain, []).append(it)

    requests_jsonl_lines: list[str] = []
    manifest_requests: list[dict[str, Any]] = []
    total_input_tokens = 0
    total_output_tokens = 0
    req_idx = 0

    for domain, dom_items in by_domain.items():
        # Use slightly smaller batches for longer prose (world_provinces lore, items_sets story)
        eff_bs = min(batch_size, 60) if domain in ("world_provinces", "items_sets") else batch_size
        for start in range(0, len(dom_items), eff_bs):
            chunk = dom_items[start : start + eff_bs]
            req_key = f"req-{req_idx:05d}"
            req_idx += 1
            user_prompt = build_batch_user_prompt(chunk)
            in_tok = sys_tokens + tzb.estimate_tokens(user_prompt)
            out_tok = estimate_vi_output_tokens(chunk)
            total_input_tokens += in_tok
            total_output_tokens += out_tok

            batch_line = {
                "key": req_key,
                "request": {
                    "systemInstruction": {"parts": [{"text": system_instruction}]},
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
                            "vi_current": it.vi_current,
                            "en_source": it.en_source,
                            "context": it.context,
                            "reason": it.reason,
                            "po_key": list(it.po_key) if it.po_key is not None else None,
                            "po_msgctxt": it.po_msgctxt,
                            "json_path": it.json_path,
                            "record_id": it.record_id,
                            "field_name": it.field_name,
                        }
                        for i, it in enumerate(chunk)
                    ],
                }
            )

    costs = estimate_costs(model, total_input_tokens, total_output_tokens, thinking_level)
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
        "locale": "vi",
        "scope": scope,
        "files": files or list(TARGET_DATA_DOMAINS),
        "model": model,
        "thinking_level": thinking_level,
        "batch_size": batch_size,
        "limit": limit,
        "changed_only": changed_only,
        "system_instruction_tokens": sys_tokens,
        "requests": manifest_requests,
        "deterministic": [
            {
                "entry_id": it.entry_id,
                "kind": it.kind,
                "domain": it.domain,
                "vi_current": it.vi_current,
                "en_source": it.en_source,
                "value": it.deterministic_value,
                "json_path": it.json_path,
                "record_id": it.record_id,
                "field_name": it.field_name,
            }
            for it in det_items
        ],
        "cached_items": [
            {
                "entry_id": it.entry_id,
                "kind": it.kind,
                "domain": it.domain,
                "po_key": list(it.po_key) if it.po_key is not None else None,
                "json_path": it.json_path,
            }
            for it in cached_items
        ],
    }
    manifest_path = out_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")

    plan = {
        "schema_version": 1,
        "created_at": utc_now_iso(),
        "locale": "vi",
        "scope": scope,
        "files": files or list(TARGET_DATA_DOMAINS),
        "model": model,
        "thinking_level": thinking_level,
        "batch_size": batch_size,
        "limit": limit,
        "changed_only": changed_only,
        "scan_stats": scan_stats,
        "counts": {
            "total_flagged": len(all_items),
            "deterministic_scrub": len(det_items),
            "cached_skipped": len(cached_items),
            "to_translate_api": len(pending_items),
            "request_count": len(manifest_requests),
        },
        "token_cap_ok": total_input_tokens <= TIER1_CONCURRENT_TOKEN_CAP,
        "tier1_token_cap": TIER1_CONCURRENT_TOKEN_CAP,
        "cost_estimate": costs,
        "artifacts": {
            "plan_json": (out_dir / "plan.json").as_posix(),
            "manifest_json": manifest_path.as_posix(),
            "requests_jsonl": requests_path.as_posix(),
            "cache_json": cache_path.as_posix(),
        },
    }
    (out_dir / "plan.json").write_text(json.dumps(plan, ensure_ascii=False, indent=2), encoding="utf-8")
    return plan


def print_plan_summary(plan: dict[str, Any], *, spent: bool = False) -> None:
    c = plan["counts"]
    cost = plan["cost_estimate"]
    tag = "EXECUTING" if spent else "DRY-RUN (0 API calls)"
    print(f"=== scrub_vi_batch [{tag}] ===")
    print(
        f"Model        : {plan['model']} | Thinking: {cost['thinking_level']} ({cost['thinking_output_multiplier']:.2f}x) | Scope: {plan['scope']}"
    )
    print(
        f"Flagged      : total={c['total_flagged']} (api={c['to_translate_api']}, deterministic={c['deterministic_scrub']}, cached={c['cached_skipped']})"
    )
    print(f"Requests     : {c['request_count']} (batch_size={plan['batch_size']}, limit={plan['limit']})")
    for dom, info in sorted(plan["scan_stats"]["by_domain"].items()):
        print(f"  - {dom:16s}: api={info['api_items']:5d}, det={info['deterministic_items']:5d} | {info.get('by_field') or info.get('by_reason') or {}}")
    print(
        f"Tokens (est) : input={cost['estimated_input_tokens']:,} / cap {plan['tier1_token_cap']:,} (ok={plan['token_cap_ok']}) | "
        f"visible_out={cost['estimated_visible_output_tokens']:,} | billed_out={cost['estimated_output_tokens']:,}"
    )
    print(f"Batch cost   : ~${cost['batch_usd']:.4f} USD / ~€{cost['batch_eur']:.4f} EUR (50% off Live)")
    print(f"Plan written : {plan['artifacts']['plan_json']}")


# ---------------------------------------------------------------------------
# Gemini Batch API Submission, Polling, Usage Accounting & Live Retry
# ---------------------------------------------------------------------------


def submit_batch(out_dir: pathlib.Path, model: str, thinking_level: str) -> dict[str, Any]:
    check_model_allowed(model)
    requests_path = out_dir / "requests.jsonl"
    raw_lines = [ln for ln in requests_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
    if not raw_lines:
        raise RuntimeError("No API requests to submit (0 pending entries).")

    client, types = tzb.make_genai_client()
    display_name = f"ttd-vi-scrub-{dt.datetime.now(dt.timezone.utc).strftime('%Y%m%d-%H%M%S')}"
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
        "job_name": getattr(job, "name", ""),
        "display_name": getattr(job, "display_name", display_name),
        "state": str(getattr(job, "state", "")),
        "uploaded_file": uploaded_name,
        "request_count": len(raw_lines),
    }
    (out_dir / "job.json").write_text(json.dumps(job_info, ensure_ascii=False, indent=2), encoding="utf-8")
    return job_info


def poll_batch(job_name: str, interval: int = DEFAULT_POLL_INTERVAL) -> dict[str, Any]:
    terminal = ("SUCCEEDED", "FAILED", "CANCELLED", "EXPIRED")
    while True:
        info = tzb.fetch_batch_status(job_name)
        st = str(info.get("state", ""))
        print(f"[{utc_now_iso()}] {job_name} state={st} stats={info.get('completion_stats')}", flush=True)
        if any(t in st for t in terminal):
            return info
        time.sleep(max(5, interval))


def compute_actual_usage_from_jsonl(responses_path: pathlib.Path, model: str, *, is_batch: bool = True) -> dict[str, Any]:
    """Sums actual promptTokenCount / candidatesTokenCount / thoughtsTokenCount from response JSONL."""
    prompt_tok = 0
    cand_tok = 0
    thought_tok = 0
    total_tok = 0
    counted = 0
    if responses_path.exists():
        for raw in responses_path.read_text(encoding="utf-8").splitlines():
            if not raw.strip():
                continue
            try:
                obj = json.loads(raw)
            except Exception:
                continue
            resp = obj.get("response") if isinstance(obj, dict) else None
            um = None
            if isinstance(resp, dict):
                um = resp.get("usageMetadata")
            elif isinstance(obj, dict) and isinstance(obj.get("usageMetadata"), dict):
                um = obj.get("usageMetadata")
            if isinstance(um, dict):
                counted += 1
                prompt_tok += int(um.get("promptTokenCount") or 0)
                cand_tok += int(um.get("candidatesTokenCount") or 0)
                thought_tok += int(um.get("thoughtsTokenCount") or 0)
                total_tok += int(um.get("totalTokenCount") or 0)
    billed_out = cand_tok + thought_tok
    if billed_out == 0 and total_tok > prompt_tok:
        billed_out = total_tok - prompt_tok
    live_in, live_out = MODEL_PRICING_USD_PER_1M.get(model, MODEL_PRICING_USD_PER_1M[DEFAULT_MODEL])
    mult = 0.5 if is_batch else 1.0
    usd = (prompt_tok / 1_000_000.0) * live_in * mult + (billed_out / 1_000_000.0) * live_out * mult
    return {
        "responses_with_usage": counted,
        "prompt_tokens": prompt_tok,
        "candidates_tokens": cand_tok,
        "thoughts_tokens": thought_tok,
        "billed_output_tokens": billed_out,
        "total_tokens": total_tok,
        "mode": "batch" if is_batch else "live",
        "actual_usd": round(usd, 4),
        "actual_eur": round(usd * USD_TO_EUR, 4),
    }


# ---------------------------------------------------------------------------
# Deterministic P0 / P1 Validation
# ---------------------------------------------------------------------------


def validate_vi_translation(
    *,
    item: dict[str, Any],
    translated: str | None,
    exemptions: dict[str, list[str]],
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Validates one translated Vietnamese string against P0 (blocking) and P1 (advisory) rules."""
    p0: list[dict[str, Any]] = []
    p1: list[dict[str, Any]] = []
    eid = str(item["entry_id"])
    vi_cur = str(item["vi_current"])
    en_src = str(item["en_source"])
    kind = str(item["kind"])
    domain = str(item["domain"])
    field_name = str(item.get("field_name", ""))
    po_msgctxt = str(item.get("po_msgctxt", ""))
    po_key = item.get("po_key")
    msgid = str(po_key[1]) if isinstance(po_key, list) and len(po_key) == 2 else ""

    def add_p0(rule: str, msg: str) -> None:
        p0.append({"entry_id": eid, "severity": "P0", "rule": rule, "message": msg})

    def add_p1(rule: str, msg: str) -> None:
        p1.append({"entry_id": eid, "severity": "P1", "rule": rule, "message": msg})

    if translated is None or not str(translated).strip():
        add_p0("MISSING_TRANSLATION", "Missing or empty translation.")
        return p0, p1

    val = nfc(str(translated))

    # 1. Zero printf specifiers
    pm = PRINTF_RE.search(val)
    if pm:
        add_p0("PRINTF_SPECIFIER", f"Forbidden printf specifier {pm.group(0)!r}.")

    # 2. Exact {token} placeholder parity (against vi_current & en_source)
    ref_text = vi_cur if TOKEN_RE.findall(vi_cur) else en_src
    src_toks = set(TOKEN_RE.findall(ref_text))
    dst_toks = set(TOKEN_RE.findall(val))
    miss = sorted(src_toks - dst_toks)
    extra = sorted(dst_toks - src_toks)
    if miss:
        add_p0("PLACEHOLDER_MISSING", f"Dropped required token(s): {', '.join('{' + t + '}' for t in miss)}")
    if extra:
        add_p0("PLACEHOLDER_EXTRA", f"Unexpected token(s): {', '.join('{' + t + '}' for t in extra)}")

    # 3. Exact Godot BBCode tag preservation
    src_bb = Counter(m.lower() for m in BBCODE_RE.findall(ref_text))
    dst_bb = Counter(m.lower() for m in BBCODE_RE.findall(val))
    if src_bb != dst_bb:
        add_p0("BBCODE_MISMATCH", f"BBCode mismatch: src={dict(src_bb)} vs dst={dict(dst_bb)}")

    # 4. Wiki link key preservation
    src_wiki = Counter(m.group(1).strip() for m in WIKI_LINK_RE.finditer(ref_text))
    dst_wiki = Counter(m.group(1).strip() for m in WIKI_LINK_RE.finditer(val))
    if src_wiki != dst_wiki:
        add_p0("WIKI_LINK_MISMATCH", f"Wiki link key mismatch: src={dict(src_wiki)} vs dst={dict(dst_wiki)}")

    # 5. Newline sanity
    src_nl = en_src.count("\n")
    dst_nl = val.count("\n")
    if src_nl == 0 and dst_nl > 0:
        add_p0("NEWLINE_INJECTED", f"Injected {dst_nl} newline(s) into single-line string.")

    # 6. No machine prefix in combat_effects summaries
    if domain == "combat_effects" and field_name == "summary":
        if val.lstrip().startswith(COMBAT_EFFECT_PREFIX):
            add_p0("PREFIX_NOT_STRIPPED", "Summary still starts with machine prefix 'Hiệu ứng chiến đấu:'.")

    # 7. Glossary C1-C10 collision lint (EXACTLY what run_l10n_ci.py checks!)
    key_for_lint = msgid if kind == "ui" else f"{item.get('record_id', '')}.{field_name}"
    loc_for_lint = f"vi.po ({msgid})" if kind == "ui" else f"vi/{domain}.json:{key_for_lint}"
    g_viols = lint_glossary.check_text_rules(
        val,
        loc_for_lint,
        exemptions,
        key=key_for_lint,
        msgctxt=po_msgctxt,
        context_tag="dao_do_notable" if domain == "dao_do_map" else "",
        check_c6_c8=(kind == "ui"),
    )
    for gv in g_viols:
        add_p0(f"GLOSSARY_{gv.rule}", f"{gv.message} ({gv.snippet!r})")

    # 8. Untranslated English check (P0 if multi-word still identical to English; P1 if residual EN words)
    stripped = _strip_markup(val)
    en_words_in_src = _extract_ascii_words(en_src)
    if val.strip() == en_src.strip() and len(en_words_in_src) >= 2 and not VI_CHAR_RE.search(stripped):
        add_p0("UNTRANSLATED_EQ_EN", f"Output is still identical to multi-word English source: {val[:80]!r}")
    else:
        is_en, hits = _has_english_word(val)
        if is_en and len(hits) >= 3:
            add_p1("RESIDUAL_EN_WORDS", f"Residual English word(s) {hits[:4]} in: {val[:90]!r}")

    return p0, p1


def retry_failed_live(
    *,
    repo_root: pathlib.Path,
    out_dir: pathlib.Path,
    model: str,
    thinking_level: str,
    failed_items: list[tuple[dict[str, Any], list[dict[str, Any]]]],
    exemptions: dict[str, list[str]],
    max_attempts: int = 2,
) -> tuple[dict[str, str], dict[str, Any]]:
    """Retries only P0-failing entries via live Gemini calls with explicit error feedback."""
    if not failed_items:
        return {}, {"live_retry_calls": 0, "prompt_tokens": 0, "billed_output_tokens": 0, "actual_usd": 0.0}

    check_model_allowed(model)
    glossary_doc = load_glossary_doc(repo_root)
    sys_inst = build_vi_system_instruction(glossary_doc)
    client, types = tzb.make_genai_client()
    thinking_cfg = types.ThinkingConfig(
        thinking_level=types.ThinkingLevel[thinking_level.strip().upper()]
    )

    fixed: dict[str, str] = {}
    remaining = list(failed_items)
    calls = 0
    prompt_tok = 0
    billed_out = 0

    for attempt in range(1, max_attempts + 1):
        if not remaining:
            break
        next_remaining: list[tuple[dict[str, Any], list[dict[str, Any]]]] = []
        # Process in small chunks of 25
        for start in range(0, len(remaining), 25):
            chunk = remaining[start : start + 25]
            payload = []
            for idx, (it, errs) in enumerate(chunk):
                obj: dict[str, Any] = {
                    "id": str(idx),
                    "ctx": it["context"],
                    "en": it["en_source"],
                    "fix_these_errors": [f"{e['rule']}: {e['message']}" for e in errs],
                }
                req_toks = sorted(
                    set(TOKEN_RE.findall(it["vi_current"]) + TOKEN_RE.findall(it["en_source"]))
                )
                if req_toks:
                    obj["required_tokens"] = [f"{{{t}}}" for t in req_toks]
                payload.append(obj)

            prompt = "\n".join(
                [
                    f"Retry {attempt}: fix EVERY listed validation error and translate cleanly into idiomatic Vietnamese.",
                    'Return ONLY valid JSON: {"translations": {"0": "...", ...}}.',
                    json.dumps(payload, ensure_ascii=False, indent=2),
                ]
            )
            calls += 1
            print(f"[retry-live attempt {attempt} chunk {start // 25 + 1}] {len(chunk)} item(s)...", flush=True)
            try:
                resp = client.models.generate_content(
                    model=model,
                    contents=prompt,
                    config=types.GenerateContentConfig(
                        system_instruction=sys_inst,
                        response_mime_type="application/json",
                        temperature=0.1,
                        thinking_config=thinking_cfg,
                    ),
                )
                um = getattr(resp, "usage_metadata", None)
                if um is not None:
                    p_t = int(getattr(um, "prompt_token_count", 0) or 0)
                    c_t = int(getattr(um, "candidates_token_count", 0) or 0)
                    th_t = int(getattr(um, "thoughts_token_count", 0) or 0)
                    prompt_tok += p_t
                    billed_out += c_t + th_t
                txt = tzb._extract_response_text(resp)
                parsed = tzb.parse_model_json_payload(txt)
            except Exception as exc:
                print(f"  [retry-live error] {exc}", file=sys.stderr)
                next_remaining.extend(chunk)
                time.sleep(2.0)
                continue

            for idx, (it, _) in enumerate(chunk):
                cand = parsed.get(str(idx))
                p0, _ = validate_vi_translation(item=it, translated=cand, exemptions=exemptions)
                if not p0 and cand is not None:
                    fixed[str(it["entry_id"])] = nfc(cand)
                else:
                    next_remaining.append((it, p0))
        remaining = next_remaining

    live_in, live_out = MODEL_PRICING_USD_PER_1M.get(model, MODEL_PRICING_USD_PER_1M[DEFAULT_MODEL])
    usd = (prompt_tok / 1_000_000.0) * live_in + (billed_out / 1_000_000.0) * live_out
    usage = {
        "live_retry_calls": calls,
        "prompt_tokens": prompt_tok,
        "billed_output_tokens": billed_out,
        "actual_usd": round(usd, 4),
        "actual_eur": round(usd * USD_TO_EUR, 4),
    }
    return fixed, usage


def collect_and_stage(
    *,
    repo_root: pathlib.Path,
    out_dir: pathlib.Path,
    job_name: str | None = None,
    responses_path: pathlib.Path | None = None,
    retry_live: bool = False,
) -> dict[str, Any]:
    manifest_path = out_dir / "manifest.json"
    if not manifest_path.exists():
        raise FileNotFoundError(f"Missing {manifest_path.as_posix()}; run `plan` or `run` first.")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    model = str(manifest.get("model", DEFAULT_MODEL))
    thinking_level = str(manifest.get("thinking_level", DEFAULT_THINKING_LEVEL))
    scope = str(manifest.get("scope", "all"))
    selected_files = list(manifest.get("files") or TARGET_DATA_DOMAINS)

    glossary_doc = load_glossary_doc(repo_root)
    exemptions: dict[str, list[str]] = glossary_doc.get("exemptions", {})

    resolved_resp = responses_path
    if resolved_resp is None:
        if job_name:
            resolved_resp = tzb.download_batch_responses(job_name, out_dir)
        elif (out_dir / "batch_responses.jsonl").exists():
            resolved_resp = out_dir / "batch_responses.jsonl"
        elif (out_dir / "job.json").exists():
            jinfo = json.loads((out_dir / "job.json").read_text(encoding="utf-8"))
            if jinfo.get("job_name"):
                resolved_resp = tzb.download_batch_responses(str(jinfo["job_name"]), out_dir)

    resp_map: dict[str, dict[str, str]] = {}
    transport_errors: list[str] = []
    batch_usage: dict[str, Any] = {}
    if manifest.get("requests"):
        if resolved_resp is None:
            raise FileNotFoundError("No responses found. Pass --job <batch_name> or --responses <path>.")
        resp_map, transport_errors = tzb.load_responses_jsonl(resolved_resp)
        batch_usage = compute_actual_usage_from_jsonl(resolved_resp, model, is_batch=True)

    cache_path = out_dir / "cache.json"
    cache = load_cache(cache_path)

    translations: dict[str, str] = {}
    # 1. Deterministic entries (dao_do_map)
    for det in manifest.get("deterministic") or []:
        translations[str(det["entry_id"])] = nfc(str(det["value"]))

    # 2. Cached entries
    for cit in manifest.get("cached_items") or []:
        eid = str(cit["entry_id"])
        rec = cache.get(eid)
        if isinstance(rec, dict) and isinstance(rec.get("translation"), str):
            translations[eid] = nfc(rec["translation"])

    # 3. Validate API entries
    p0_errors: list[dict[str, Any]] = []
    p1_warnings: list[dict[str, Any]] = []
    failed_for_retry: list[tuple[dict[str, Any], list[dict[str, Any]]]] = []
    validated_count = 0
    cache_updated = 0

    for req in manifest.get("requests") or []:
        req_key = str(req["key"])
        req_resp = resp_map.get(req_key, {})
        for it in req.get("items") or []:
            eid = str(it["entry_id"])
            lid = str(it["local_id"])
            raw_val = req_resp.get(lid)
            item_p0, item_p1 = validate_vi_translation(item=it, translated=raw_val, exemptions=exemptions)
            validated_count += 1
            if item_p0:
                failed_for_retry.append((it, item_p0))
            else:
                val = nfc(str(raw_val))
                translations[eid] = val
                cache[eid] = {
                    "source_hash": it["source_hash"],
                    "translation": val,
                    "model": model,
                    "updated_at": utc_now_iso(),
                }
                cache_updated += 1
                p1_warnings.extend(item_p1)

    live_retry_usage: dict[str, Any] = {"live_retry_calls": 0, "actual_usd": 0.0, "actual_eur": 0.0}
    if failed_for_retry and retry_live:
        fixed_map, live_retry_usage = retry_failed_live(
            repo_root=repo_root,
            out_dir=out_dir,
            model=model,
            thinking_level=thinking_level,
            failed_items=failed_for_retry,
            exemptions=exemptions,
        )
        still_failed: list[tuple[dict[str, Any], list[dict[str, Any]]]] = []
        for it, orig_errs in failed_for_retry:
            eid = str(it["entry_id"])
            if eid in fixed_map:
                val = fixed_map[eid]
                translations[eid] = val
                cache[eid] = {
                    "source_hash": it["source_hash"],
                    "translation": val,
                    "model": model,
                    "updated_at": utc_now_iso(),
                }
                cache_updated += 1
            else:
                still_failed.append((it, orig_errs))
        failed_for_retry = still_failed

    for _, errs in failed_for_retry:
        p0_errors.extend(errs)
    for terr in transport_errors:
        # Only count transport error as P0 if its items were not rescued by retry-live
        if failed_for_retry:
            p0_errors.append({"entry_id": "<transport>", "severity": "P0", "rule": "TRANSPORT_ERROR", "message": terr})

    save_cache(cache_path, cache)

    # Assemble staged outputs
    staged_root = out_dir / "staged"
    staged_files: list[str] = []

    if scope in ("ui", "all"):
        vi_po_path = repo_root / "assets" / "l10n" / "ui" / "vi.po"
        _, vi_entries, po_errs = tzb.parse_po_file(vi_po_path)
        if po_errs:
            p0_errors.append({"entry_id": "vi.po", "severity": "P0", "rule": "PO_PARSE_ERROR", "message": str(po_errs)})
        patched_po = 0
        out_entries: list[tzb.PoEntry] = []
        for entry in vi_entries:
            eid = f"ui::{entry.msgctxt}::{entry.msgid}"
            if eid in translations:
                new_val = translations[eid]
                if new_val != (entry.values[0] if entry.values else ""):
                    patched_po += 1
                out_entries.append(
                    tzb.PoEntry(
                        msgctxt=entry.msgctxt,
                        msgid=entry.msgid,
                        msgid_plural=entry.msgid_plural,
                        values=[new_val],
                        comments=entry.comments,
                    )
                )
            else:
                out_entries.append(entry)
        staged_po = staged_root / "assets" / "l10n" / "ui" / "vi.po"
        tzb.write_po_file(staged_po, "vi", out_entries)
        _, reparsed, reparse_errs = tzb.parse_po_file(staged_po)
        if reparse_errs or len(reparsed) != len(vi_entries):
            p0_errors.append(
                {
                    "entry_id": staged_po.as_posix(),
                    "severity": "P0",
                    "rule": "PO_ROUNDTRIP_ERROR",
                    "message": f"Roundtrip failed: errs={reparse_errs}, count={len(reparsed)}/{len(vi_entries)}",
                }
            )
        staged_files.append(staged_po.as_posix())

    if scope in ("data", "all"):
        # Group translated paths by domain
        patches_by_domain: dict[str, list[tuple[list[str | int], str]]] = {}
        for det in manifest.get("deterministic") or []:
            eid = str(det["entry_id"])
            if eid in translations and det.get("json_path"):
                patches_by_domain.setdefault(str(det["domain"]), []).append((det["json_path"], translations[eid]))
        for cit in manifest.get("cached_items") or []:
            eid = str(cit["entry_id"])
            if cit.get("kind") == "data" and eid in translations and cit.get("json_path"):
                patches_by_domain.setdefault(str(cit["domain"]), []).append((cit["json_path"], translations[eid]))
        for req in manifest.get("requests") or []:
            for it in req.get("items") or []:
                eid = str(it["entry_id"])
                if it.get("kind") == "data" and eid in translations and it.get("json_path"):
                    patches_by_domain.setdefault(str(it["domain"]), []).append((it["json_path"], translations[eid]))

        for dom in selected_files:
            patches = patches_by_domain.get(dom)
            if not patches:
                continue
            src_json = repo_root / "assets" / "data" / "l10n" / "vi" / f"{dom}.json"
            doc = json.loads(src_json.read_text(encoding="utf-8"))
            orig_keys = set((doc.get("records") or {}).keys())
            for jpath, new_val in patches:
                tzb._set_by_path(doc, jpath, new_val)
            new_keys = set((doc.get("records") or {}).keys())
            if orig_keys != new_keys:
                p0_errors.append(
                    {
                        "entry_id": f"{dom}.json",
                        "severity": "P0",
                        "rule": "RECORD_KEYS_MUTATED",
                        "message": f"Record keys changed in {dom}.json!",
                    }
                )
            staged_json = staged_root / "assets" / "data" / "l10n" / "vi" / f"{dom}.json"
            staged_json.parent.mkdir(parents=True, exist_ok=True)
            staged_json.write_text(
                json.dumps(doc, ensure_ascii=False, indent=2) + "\n",
                encoding="utf-8",
                newline="\n",
            )
            # Round-trip JSON check
            try:
                json.loads(staged_json.read_text(encoding="utf-8"))
            except Exception as exc:
                p0_errors.append(
                    {
                        "entry_id": staged_json.as_posix(),
                        "severity": "P0",
                        "rule": "JSON_ROUNDTRIP_ERROR",
                        "message": str(exc),
                    }
                )
            staged_files.append(staged_json.as_posix())

    total_actual_usd = round(
        float(batch_usage.get("actual_usd", 0.0)) + float(live_retry_usage.get("actual_usd", 0.0)),
        4,
    )
    report = {
        "schema_version": 1,
        "generated_at": utc_now_iso(),
        "locale": "vi",
        "model": model,
        "responses_source": resolved_resp.as_posix() if resolved_resp else None,
        "validated_api_entries": validated_count,
        "deterministic_entries": len(manifest.get("deterministic") or []),
        "cache_entries_updated": cache_updated,
        "batch_usage": batch_usage,
        "live_retry_usage": live_retry_usage,
        "total_actual_usd": total_actual_usd,
        "total_actual_eur": round(total_actual_usd * USD_TO_EUR, 4),
        "staged_file_count": len(staged_files),
        "staged_files": staged_files,
        "p0_error_count": len(p0_errors),
        "p1_warning_count": len(p1_warnings),
        "p0_errors": p0_errors,
        "p1_warnings": p1_warnings[:300],
    }
    (out_dir / "validation_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    return report


def apply_staged(
    *,
    repo_root: pathlib.Path,
    out_dir: pathlib.Path,
    dry_run: bool = False,
    force: bool = False,
) -> int:
    report_path = out_dir / "validation_report.json"
    if not report_path.exists():
        print(f"ERROR: Missing {report_path.as_posix()}. Run `collect` first.", file=sys.stderr)
        return 2
    report = json.loads(report_path.read_text(encoding="utf-8"))
    p0 = int(report.get("p0_error_count", 0))
    if p0 > 0 and not force:
        print(f"REFUSED: {p0} P0 validation error(s) in {report_path.as_posix()}.", file=sys.stderr)
        return 2

    staged_root = out_dir / "staged"
    allowed_rel = {
        "assets/l10n/ui/vi.po",
        *(f"assets/data/l10n/vi/{d}.json" for d in TARGET_DATA_DOMAINS),
    }
    copies: list[tuple[pathlib.Path, pathlib.Path]] = []
    for rel in sorted(allowed_rel):
        src = staged_root / rel
        if src.exists():
            copies.append((src, repo_root / rel))

    if not copies:
        print(f"ERROR: No staged files found under {staged_root.as_posix()}.", file=sys.stderr)
        return 2

    lbl = "DRY-RUN" if dry_run else "APPLIED"
    print(f"=== scrub_vi_batch apply [{lbl}] (p0={p0}, p1={report.get('p1_warning_count', 0)}) ===")
    for src, dst in copies:
        print(f"  {src.as_posix()} -> {dst.as_posix()} ({src.stat().st_size:,} bytes)")
        if not dry_run:
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
    return 0


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def build_arg_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="scrub_vi_batch.py",
        description="Cost-guarded Gemini Batch Vietnamese home-language scrub pipeline (MP-24 / NL-05).",
    )
    sub = p.add_subparsers(dest="command")

    def add_common(sp: argparse.ArgumentParser, allow_confirm: bool) -> None:
        sp.add_argument("--scope", choices=("ui", "data", "all"), default="all")
        sp.add_argument("--files", default="", help="Comma-separated target domains.")
        sp.add_argument("--model", default=DEFAULT_MODEL)
        sp.add_argument("--thinking-level", choices=tzb.VALID_THINKING_LEVELS, default=DEFAULT_THINKING_LEVEL)
        sp.add_argument("--batch-size", type=int, default=DEFAULT_BATCH_SIZE)
        sp.add_argument("--limit", type=int, default=None)
        sp.add_argument("--changed-only", action="store_true")
        sp.add_argument("--max-cost-usd", type=float, default=DEFAULT_MAX_COST_USD)
        sp.add_argument("--out", default=str(DEFAULT_OUT_DIR))
        sp.add_argument("--repo-root", default=str(DEFAULT_REPO_ROOT))
        if allow_confirm:
            sp.add_argument("--confirm-spend", action="store_true")
            sp.add_argument("--wait", action="store_true", help="Poll until Batch finishes.")
            sp.add_argument("--retry-live", action="store_true", help="Auto-retry P0 errors live after collect.")
            sp.add_argument("--apply", action="store_true", help="Apply staged files if p0_errors == 0.")

    add_common(sub.add_parser("plan"), allow_confirm=False)
    add_common(sub.add_parser("run"), allow_confirm=True)

    ps = sub.add_parser("status")
    ps.add_argument("--job", default=None)
    ps.add_argument("--out", default=str(DEFAULT_OUT_DIR))

    pp = sub.add_parser("poll")
    pp.add_argument("--job", default=None)
    pp.add_argument("--out", default=str(DEFAULT_OUT_DIR))
    pp.add_argument("--interval", type=int, default=DEFAULT_POLL_INTERVAL)

    pc = sub.add_parser("collect")
    pc.add_argument("--job", default=None)
    pc.add_argument("--responses", default=None)
    pc.add_argument("--out", default=str(DEFAULT_OUT_DIR))
    pc.add_argument("--repo-root", default=str(DEFAULT_REPO_ROOT))
    pc.add_argument("--retry-live", action="store_true")

    pa = sub.add_parser("apply")
    pa.add_argument("--out", default=str(DEFAULT_OUT_DIR))
    pa.add_argument("--repo-root", default=str(DEFAULT_REPO_ROOT))
    pa.add_argument("--dry-run", action="store_true")
    pa.add_argument("--force", action="store_true")

    return p


def _resolve_job_name(job_arg: str | None, out_dir: pathlib.Path) -> str:
    if job_arg:
        return job_arg
    jp = out_dir / "job.json"
    if jp.exists():
        jn = str(json.loads(jp.read_text(encoding="utf-8")).get("job_name", "")).strip()
        if jn:
            return jn
    raise RuntimeError("Provide --job <batches/...> or --out <dir> containing job.json.")


def main(argv: list[str] | None = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)
    if not args.command:
        args = parser.parse_args(["plan"])

    if args.command in ("plan", "run"):
        repo_root = pathlib.Path(args.repo_root).resolve()
        out_dir = pathlib.Path(args.out).resolve()
        files = [f.strip() for f in args.files.split(",") if f.strip()] if args.files else None
        plan = build_plan(
            repo_root=repo_root,
            out_dir=out_dir,
            scope=args.scope,
            files=files,
            model=args.model,
            thinking_level=args.thinking_level,
            batch_size=args.batch_size,
            limit=args.limit,
            changed_only=args.changed_only,
        )
        confirm = bool(getattr(args, "confirm_spend", False)) and args.command == "run"
        print_plan_summary(plan, spent=confirm)
        if not confirm:
            return 0

        est_usd = float(plan["cost_estimate"]["batch_usd"])
        if est_usd > float(args.max_cost_usd):
            print(
                f"REFUSED: Estimated Batch cost ${est_usd:.4f} exceeds --max-cost-usd ${args.max_cost_usd:.2f}.",
                file=sys.stderr,
            )
            return 2
        if not plan["token_cap_ok"]:
            print(
                f"REFUSED: Estimated input tokens {plan['cost_estimate']['estimated_input_tokens']:,} "
                f"exceeds Tier-1 {TIER1_CONCURRENT_TOKEN_CAP:,} cap. Use --limit or --files to chunk.",
                file=sys.stderr,
            )
            return 2

        if plan["counts"]["request_count"] == 0:
            print("0 pending API requests; assembling deterministic/cached entries locally...")
            report = collect_and_stage(repo_root=repo_root, out_dir=out_dir)
            print(f"Assembled {report['staged_file_count']} file(s), p0={report['p0_error_count']}.")
            if getattr(args, "apply", False) and report["p0_error_count"] == 0:
                return apply_staged(repo_root=repo_root, out_dir=out_dir)
            return 0 if report["p0_error_count"] == 0 else 1

        job_info = submit_batch(out_dir, args.model, args.thinking_level)
        jname = job_info["job_name"]
        print(f"Submitted Batch job: {jname} (state={job_info['state']})")
        if not getattr(args, "wait", False):
            return 0

        final_status = poll_batch(jname)
        if "SUCCEEDED" not in str(final_status.get("state", "")):
            print(f"ERROR: Batch job ended in state {final_status.get('state')}: {final_status.get('error')}", file=sys.stderr)
            return 1

        report = collect_and_stage(
            repo_root=repo_root,
            out_dir=out_dir,
            job_name=jname,
            retry_live=bool(getattr(args, "retry_live", False)),
        )
        print(
            f"Collect complete: api_validated={report['validated_api_entries']}, "
            f"det={report['deterministic_entries']}, p0={report['p0_error_count']}, "
            f"p1={report['p1_warning_count']}, actual_usd=${report['total_actual_usd']:.4f}"
        )
        if getattr(args, "apply", False) and report["p0_error_count"] == 0:
            return apply_staged(repo_root=repo_root, out_dir=out_dir)
        return 0 if report["p0_error_count"] == 0 else 1

    if args.command == "status":
        jname = _resolve_job_name(args.job, pathlib.Path(args.out).resolve())
        print(json.dumps(tzb.fetch_batch_status(jname), ensure_ascii=False, indent=2))
        return 0

    if args.command == "poll":
        jname = _resolve_job_name(args.job, pathlib.Path(args.out).resolve())
        info = poll_batch(jname, interval=args.interval)
        print(json.dumps(info, ensure_ascii=False, indent=2))
        return 0 if "SUCCEEDED" in str(info.get("state", "")) else 1

    if args.command == "collect":
        out_dir = pathlib.Path(args.out).resolve()
        repo_root = pathlib.Path(args.repo_root).resolve()
        resp_p = pathlib.Path(args.responses).resolve() if args.responses else None
        report = collect_and_stage(
            repo_root=repo_root,
            out_dir=out_dir,
            job_name=args.job,
            responses_path=resp_p,
            retry_live=args.retry_live,
        )
        print(
            f"Collect complete: api_validated={report['validated_api_entries']}, "
            f"det={report['deterministic_entries']}, p0={report['p0_error_count']}, "
            f"p1={report['p1_warning_count']}, actual_usd=${report['total_actual_usd']:.4f} "
            f"(~€{report['total_actual_eur']:.4f})"
        )
        return 0 if report["p0_error_count"] == 0 else 1

    if args.command == "apply":
        return apply_staged(
            repo_root=pathlib.Path(args.repo_root).resolve(),
            out_dir=pathlib.Path(args.out).resolve(),
            dry_run=args.dry_run,
            force=args.force,
        )

    parser.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
