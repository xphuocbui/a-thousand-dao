#!/usr/bin/env python3
"""Deterministic, cost-guarded Gemini Batch/Live prose & canon QA sweeper.

Sweeps *Ten Thousand Daos*'s bilingual (VI + EN) narrative corpus against
ground-truth character canon cards (`assets/data/world_history.json` +
`assets/data/cast_life_events.json` timed arrivals) and C1-C10 / retired-term
glossary rules (`assets/data/glossary.json`), plus choice conditions, lock
hints, checks, effects, and mutations so Gemini can catch:

  - canon_gender           (pronoun/honorific/gender/sect/realm contradiction)
  - gate_prose_mismatch    (conditions / show_conditions / lock_hint / check vs prose)
  - reward_text_mismatch   (effects / mutations / outcomes / rare_reward vs prose)
  - vi_en_parity           (semantic drift, missing translation, or name/number mismatch)
  - glossary_retired_term  (C1-C10 collision or forbidden alias violation)
  - prose_repetition       (duplicated sentences/clauses across stages/choices/lines)
  - token_or_placeholder   (broken braces, mismatched {tokens} between VI and EN)

Stdlib-only for corpus extraction, canon matching, hashing, planning, and
reporting (`python -I`). Lazily imports `google.genai` only on live/batch API
calls (`run --confirm-spend`, `status`, `collect`).

Safety:
  `plan` and `run` (without `--confirm-spend`) NEVER make network or API calls.
  They build all requests, write `<out>/plan.json`, print exact corpus/batch/
  canon/token/cost estimates, and exit 0.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import re
import sys
import time
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

# Ensure Windows consoles with legacy codepages never crash on Vietnamese text.
if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass
if hasattr(sys.stderr, "reconfigure"):
    try:
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

PROMPT_VERSION = "2026-12-05-v2"
CACHE_SCHEMA_VERSION = 1
DEFAULT_MODEL = "gemini-4-hydrogen"
DEFAULT_THINKING_LEVEL = "medium"
DEFAULT_BATCH_TRANSPORT = "file"
VALID_THINKING_LEVELS: tuple[str, ...] = ("minimal", "low", "medium", "high", "xhigh")
THINKING_OUTPUT_MULTIPLIERS: dict[str, float] = {
    "minimal": 1.0,
    "low": 1.35,
    "medium": 1.85,
    "high": 2.5,
    "xhigh": 3.5,
}
MAX_OUTPUT_TOKENS = 16384  # Shared with thinking tokens on Gemini 3.8/4 models; prevents mid-JSON truncation
DEFAULT_OUT_DIR = "build/qa-prose"
DEFAULT_MAX_USD = 15.0
INLINE_BATCH_MAX_BYTES = 15 * 1024 * 1024  # Conservative margin under 20 MB API cap
MAX_PROSE_EXTRA_CANON_CARDS = 40  # Explicit cast_keys are never dropped; prose-only extras capped
USD_TO_EUR = 0.92  # Approximate display conversion; USD is authoritative billing unit

ALL_SCOPES = ("stories", "hooks", "dialogue", "world_events", "cast_life", "quests")

SCOPE_TO_FILE = {
    "stories": "events_stories.json",
    "hooks": "events_hooks.json",
    "dialogue": "npc_dialogue_lines.json",
    "world_events": "world_scripted_events.json",
    "cast_life": "cast_life_events.json",
    "quests": "quest_templates.json",
}

DEFAULT_BATCH_SIZES = {
    "stories": 10,
    "hooks": 30,
    "dialogue": 40,
    "world_events": 20,
    "cast_life": 20,
    "quests": 20,
}

# Verified Dec 2026 list pricing in USD per 1M tokens (Live). Batch API applies a 50% discount.
MODEL_PRICING_LIVE_PER_1M: dict[str, tuple[float, float]] = {
    "gemini-4-carbon": (4.00, 20.00),
    "gemini-4-hydrogen": (1.50, 7.50),
    "gemini-3.8-flash": (0.75, 3.75),  # intro through 2026-12-31; $1.50/$7.50 standard from 2027-01-01
    "gemini-3.8-flash-lite": (0.25, 1.25),
    "gemini-4-neon": (4.00, 20.00),  # conservative frontier fallback
}

VALID_SEVERITIES = ("P0", "P1", "P2")
SEVERITY_RANK = {"P0": 0, "P1": 1, "P2": 2}
VALID_CATEGORIES = (
    "canon_gender",
    "gate_prose_mismatch",
    "reward_text_mismatch",
    "vi_en_parity",
    "glossary_retired_term",
    "prose_repetition",
    "token_or_placeholder",
)

FINDINGS_RESPONSE_SCHEMA: dict[str, Any] = {
    "type": "OBJECT",
    "properties": {
        "findings": {
            "type": "ARRAY",
            "items": {
                "type": "OBJECT",
                "properties": {
                    "file": {"type": "STRING"},
                    "item_id": {"type": "STRING"},
                    "stage_or_choice": {"type": "STRING"},
                    "severity": {"type": "STRING", "enum": list(VALID_SEVERITIES)},
                    "category": {"type": "STRING", "enum": list(VALID_CATEGORIES)},
                    "quote_vi": {"type": "STRING"},
                    "quote_en": {"type": "STRING"},
                    "issue": {"type": "STRING"},
                    "suggested_fix": {"type": "STRING"},
                },
                "required": [
                    "file",
                    "item_id",
                    "stage_or_choice",
                    "severity",
                    "category",
                    "quote_vi",
                    "quote_en",
                    "issue",
                    "suggested_fix",
                ],
            },
        }
    },
    "required": ["findings"],
}

SYSTEM_INSTRUCTION = """You are a strict, zero-hallucination narrative & canon QA auditor for the bilingual (Vietnamese + English) xianxia RPG *Ten Thousand Daos*.

You will receive:
1. A compact Glossary & Collision Rules reference (C1-C10, exemptions, and forbidden retired aliases).
2. Ground-truth Character Canon Cards for the specific NPCs referenced in this batch (name, gender, sect, realm/stage, traits, persona, key ties).
3. A JSON batch of authored narrative items containing both VI and EN text alongside logic metadata (conditions, show_conditions, lock_hint_vi/en, check, always/success/failure effects, mutations, outcomes, rare_reward).

Your task: identify ONLY concrete, verifiable defects across these 7 categories:
- `canon_gender`: Wrong gender/pronoun/honorific (e.g., calling a `female` NPC ông/hắn/huynh/sư huynh/he/him/his, or a `male` NPC bà/nàng/tỷ/sư tỷ/she/her/hers) OR direct contradiction of a character's canon sect, realm, rank, living status, or tie.
- `gate_prose_mismatch`: Choice label, lock_hint_vi/en, or narrative prose contradicts `conditions`, `show_conditions`, `requires_flags`, `forbidden_flags`, or `check` (e.g., prose says Comprehension check while `check.stat` is `mi_luc`, or lock hint names wrong realm/stat/condition).
- `reward_text_mismatch`: Outcome/success/failure prose promises or describes a reward, penalty, gear, trait, realm breakthrough, or tie change that contradicts `effects`, `always`, `mutations`, `outcomes`, or `rare_reward`.
- `vi_en_parity`: Material semantic divergence between VI and EN (wrong character/place/sect name, wrong number/year, opposite outcome, missing clause, or untranslated Vietnamese prose left inside an EN field — note that proper nouns of people/sects/places/techniques legitimately remain in Hán-Việt, whereas full untranslated Vietnamese titles/sentences in `title_en`/`text_en`/`name_en` are P0 defects; consolidate untranslated `title_en`/`text_en` to one P0 finding per event with `stage_or_choice: "event:<event_id>"`). Note: if an event choice has `label_en == ""` solely because `l10n/en` omits that event's `choices` array (`en_choices_omitted_in_l10n: true`), report a single P1 `vi_en_parity` finding per event (`stage_or_choice: "event:<event_id>/choices"` for stories, or `"choices"` for hooks), NOT one per choice.
- `glossary_retired_term`: Violation of C1-C10 collision rules or use of a listed forbidden alias in player-facing text, respecting all listed exemptions (e.g. `Luyện khí phòng`, body-meridian lore like `Sealed Meridian`, `Khởi Nguyên` notable node, valid Vietnamese `tu vi`, `[MISSING:` dev sentinels).
- `prose_repetition`: Noticeable verbatim or near-verbatim duplicated sentences/clauses across stages, choices, or lines within the batch.
- `token_or_placeholder`: Malformed brace syntax (`{foo` or `foo}`), mismatched runtime placeholders between VI and EN (e.g. VI uses `{place}` while EN drops it or uses `{location}`), or raw internal snake_case IDs leaked into player-facing prose. Valid runtime tokens include `{player}`, `{root}`, `{you}`, `{self}`, `{npc}`, `{other}`, `{place}`, `{sect}`, `{realm}`, `{vocative_lead}`, `{target}`, `{offerer}`, `{target_place}`, `{target_person}`, `{item}`, `{amount}`, `{lesson}`, `{rumour}`, `{history}`, `{a}`, `{b}`, `{c}`.

Severity rubric:
- `P0`: Canon contradiction (especially wrong gender/pronoun), broken placeholder token or leaked raw ID, major gate-vs-prose or reward-vs-text lie, or untranslated Vietnamese leaked into an EN field.
- `P1`: VI/EN semantic parity drift, glossary C1-C10 / retired term violation, minor gate/reward mismatch, or missing EN choices block.
- `P2`: Awkward prose repetition, minor honorific/tone inconsistency, or minor typo.

Rules:
- Return `{"findings": []}` if there are no genuine defects. Never invent nitpicks.
- Use the exact `file` and `item_id` from each item. Set `stage_or_choice` to the specific path (e.g. `event:st_foo/choice[1].success`, `branch:guided`, `stage[2].branch:war_crossed`, `line`, `title`).
- Quote short exact substrings in `quote_vi` and `quote_en` (empty string `""` if not applicable).
- Keep `issue` and `suggested_fix` concise, concrete, and actionable.
"""


# ---------------------------------------------------------------------------
# Helpers: paths, hashing, token estimation, pricing, API key resolution
# ---------------------------------------------------------------------------


def default_repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def read_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def canonical_json(obj: Any) -> str:
    return json.dumps(obj, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def estimate_tokens(text: str) -> int:
    """Estimate Gemini SentencePiece tokens for mixed VI/EN/JSON text.

    ASCII/JSON averages ~4.0 chars/token; accented Vietnamese / CJK characters
    average ~1.8 chars/token.
    """
    if not text:
        return 0
    ascii_chars = sum(1 for ch in text if ord(ch) < 128)
    non_ascii_chars = len(text) - ascii_chars
    return max(1, int(math.ceil(ascii_chars / 4.0 + non_ascii_chars / 1.8)))


def estimate_costs(
    model: str,
    input_tokens: int,
    visible_output_tokens: int,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> dict[str, Any]:
    known = model in MODEL_PRICING_LIVE_PER_1M
    in_rate, out_rate = MODEL_PRICING_LIVE_PER_1M.get(
        model, MODEL_PRICING_LIVE_PER_1M[DEFAULT_MODEL]
    )
    tl = thinking_level.strip().lower()
    thinking_mult = THINKING_OUTPUT_MULTIPLIERS.get(
        tl, THINKING_OUTPUT_MULTIPLIERS[DEFAULT_THINKING_LEVEL]
    )
    est_thinking_tokens = max(0, int(round(visible_output_tokens * (thinking_mult - 1.0))))
    billed_output_tokens = visible_output_tokens + est_thinking_tokens

    live_usd = (input_tokens * in_rate + billed_output_tokens * out_rate) / 1_000_000.0
    batch_usd = live_usd * 0.5
    return {
        "model": model,
        "thinking_level": tl,
        "thinking_output_multiplier": thinking_mult,
        "pricing_known": known,
        "live_rates_usd_per_1m": {"input": in_rate, "output": out_rate},
        "batch_rates_usd_per_1m": {"input": in_rate * 0.5, "output": out_rate * 0.5},
        "est_visible_output_tokens": visible_output_tokens,
        "est_thinking_tokens": est_thinking_tokens,
        "est_billed_output_tokens": billed_output_tokens,
        "live_usd": round(live_usd, 6),
        "live_eur": round(live_usd * USD_TO_EUR, 6),
        "batch_usd": round(batch_usd, 6),
        "batch_eur": round(batch_usd * USD_TO_EUR, 6),
        "usd_to_eur": USD_TO_EUR,
    }


def resolve_api_key() -> tuple[str, str]:
    """Resolve GEMINI_API_KEY from environment or Windows HKCU\\Environment.

    Returns (api_key, source_label). Raises RuntimeError if unavailable.
    """
    env_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if env_key:
        return env_key, "env:GEMINI_API_KEY"

    if sys.platform == "win32":
        try:
            import winreg  # stdlib on Windows

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Environment") as reg:
                value, reg_type = winreg.QueryValueEx(reg, "GEMINI_API_KEY")
                if isinstance(value, str):
                    if reg_type == winreg.REG_EXPAND_SZ:
                        value = os.path.expandvars(value)
                    value = value.strip()
                    if value:
                        return value, r"registry:HKCU\Environment\GEMINI_API_KEY"
        except OSError:
            pass

    fallback = os.environ.get("GOOGLE_API_KEY", "").strip()
    if fallback:
        return fallback, "env:GOOGLE_API_KEY"

    raise RuntimeError(
        "GEMINI_API_KEY not found in environment or Windows HKCU\\Environment registry."
    )


def _import_genai() -> tuple[Any, Any]:
    """Lazily import google.genai and google.genai.types."""
    try:
        from google import genai
        from google.genai import types
    except ImportError as exc:
        raise RuntimeError(
            "google-genai SDK is required for live/batch API calls. "
            "Install it with: pip install google-genai"
        ) from exc
    return genai, types


def _clip(text: Any, max_len: int = 160) -> str:
    if not isinstance(text, str):
        return ""
    cleaned = " ".join(text.split())
    if len(cleaned) <= max_len:
        return cleaned
    return cleaned[: max_len - 1].rstrip() + "…"


# ---------------------------------------------------------------------------
# Glossary & Canon Registry
# ---------------------------------------------------------------------------


def load_glossary_rules(repo_root: Path) -> dict[str, Any]:
    """Extract compact C1-C10 collision rules, exemptions, and forbidden aliases."""
    gl_path = repo_root / "assets" / "data" / "glossary.json"
    gl = read_json(gl_path)
    retired_terms = []
    for term in gl.get("terms", []):
        aliases = term.get("forbidden_aliases") or []
        if aliases:
            retired_terms.append(
                {
                    "id": term.get("id", ""),
                    "vi": term.get("vi", ""),
                    "en": term.get("en", ""),
                    "forbidden_aliases": aliases,
                }
            )
    payload = {
        "collision_rules": gl.get("collision_rules", {}),
        "exemptions": gl.get("exemptions", {}),
        "retired_aliases": retired_terms,
    }
    return payload


class CanonRegistry:
    """Ground-truth character & sect registry built from world_history + timed_arrivals."""

    def __init__(self, repo_root: Path) -> None:
        wh = read_json(repo_root / "assets" / "data" / "world_history.json")
        cle = read_json(repo_root / "assets" / "data" / "cast_life_events.json")

        self.sects: dict[str, dict[str, Any]] = {}
        for sect in wh.get("sects", []):
            key = sect.get("key")
            if key:
                self.sects[key] = {
                    "key": key,
                    "name": sect.get("name", key),
                    "alignment": sect.get("alignment"),
                    "kind": sect.get("kind"),
                }
        for sect in wh.get("fallen_sects", []):
            key = sect.get("key")
            if key and key not in self.sects:
                self.sects[key] = {
                    "key": key,
                    "name": sect.get("name", key),
                    "fallen": True,
                }

        # Index ties per person key (keep top ties by strength for concise cards)
        ties_by_key: dict[str, list[dict[str, Any]]] = {}
        for tie in wh.get("ties", []):
            a = tie.get("a")
            b = tie.get("b")
            kind = tie.get("kind")
            strength = tie.get("s", 0)
            if a and b and kind:
                ties_by_key.setdefault(a, []).append(
                    {"with": b, "kind": kind, "s": strength}
                )
                ties_by_key.setdefault(b, []).append(
                    {"with": a, "kind": kind, "s": strength}
                )

        # Quick name+sex lookup before building tie descriptions
        raw_people: dict[str, dict[str, Any]] = {}
        for p in wh.get("people", []):
            if p.get("key"):
                raw_people[p["key"]] = p
        for a in cle.get("timed_arrivals", []):
            ck = a.get("cast_key")
            if ck and ck not in raw_people:
                raw_people[ck] = a

        def _norm_gender(val: Any) -> str:
            if not isinstance(val, str):
                return "unknown"
            low = val.strip().lower()
            if low in ("m", "male", "nam"):
                return "male"
            if low in ("f", "female", "nu", "nữ"):
                return "female"
            return low or "unknown"

        def _short_label(k: str) -> str:
            rec = raw_people.get(k)
            if not rec:
                return k
            nm = rec.get("name") or rec.get("name_hv") or k
            gd = _norm_gender(rec.get("sex") or rec.get("gender"))
            tag = "M" if gd == "male" else ("F" if gd == "female" else "?")
            return f"{nm} ({k}, {tag})"

        self.cards: dict[str, dict[str, Any]] = {}
        self.counts = {"people": 0, "beasts": 0, "timed_arrivals": 0, "sects": len(self.sects)}

        # 1. world_history people
        for p in wh.get("people", []):
            key = p.get("key")
            if not key:
                continue
            sect_key = p.get("sect") or ""
            sect_name = self.sects.get(sect_key, {}).get("name", sect_key)
            traits_obj = p.get("traits") or {}
            trait_list: list[str] = []
            if isinstance(traits_obj, dict):
                trait_list.extend(traits_obj.get("personality") or [])
                if traits_obj.get("calling"):
                    trait_list.append(f"calling:{traits_obj['calling']}")
                if traits_obj.get("upbringing"):
                    trait_list.append(f"upbringing:{traits_obj['upbringing']}")
                trait_list.extend(traits_obj.get("fate_given") or [])
                trait_list.extend(traits_obj.get("gained") or [])

            persona_parts = []
            if p.get("role"):
                persona_parts.append(_clip(p["role"], 100))
            if p.get("appearance"):
                persona_parts.append(_clip(p["appearance"], 90))
            if p.get("wants"):
                persona_parts.append("Wants: " + _clip(p["wants"], 80))
            if p.get("secret"):
                persona_parts.append("Secret: " + _clip(p["secret"], 80))

            # Top 4 ties sorted by priority kind then strength
            priority_kinds = {"dao_lu": 0, "master": 1, "ket_nghia": 2, "kin": 3, "rival": 4, "enmity": 5, "feud": 6, "friend": 7, "debt": 8}
            raw_ties = sorted(
                ties_by_key.get(key, []),
                key=lambda t: (priority_kinds.get(t["kind"], 99), -int(t.get("s") or 0), t["with"]),
            )[:4]
            tie_strs = [f"{t['kind']}:{_short_label(t['with'])}" for t in raw_ties]

            card: dict[str, Any] = {
                "cast_key": key,
                "name": p.get("name", key),
                "gender": _norm_gender(p.get("sex")),
                "alive_at_start": bool(p.get("alive", True)),
                "sect": f"{sect_name} ({sect_key})" if sect_key else "rogue/unaffiliated",
                "rank": p.get("rank") or "",
                "realm": p.get("realm") or "",
                "stage": p.get("stage"),
                "traits": trait_list[:8],
                "persona": " | ".join(persona_parts),
                "ties": tie_strs,
            }
            self.cards[key] = card
            self.counts["people"] += 1

        # 2. world_history beasts
        for b in wh.get("beasts", []):
            key = b.get("key")
            if not key or key in self.cards:
                continue
            card = {
                "cast_key": key,
                "name": b.get("name_hv") or b.get("name") or key,
                "gender": _norm_gender(b.get("sex")),
                "is_beast": True,
                "species": b.get("species", ""),
                "owner_id": b.get("owner_id", ""),
                "realm": b.get("realm") or "",
                "stage": b.get("stage"),
                "persona": _clip(b.get("backstory") or b.get("appearance") or "", 160),
            }
            self.cards[key] = card
            self.counts["beasts"] += 1

        # 3. cast_life_events timed_arrivals (not present in world_history.json)
        for arr in cle.get("timed_arrivals", []):
            key = arr.get("cast_key")
            if not key or key in self.cards:
                continue
            sect_key = arr.get("sect") or ""
            sect_name = self.sects.get(sect_key, {}).get("name", sect_key)
            tie_strs = []
            for t in (arr.get("ties_add") or [])[:4]:
                if isinstance(t, dict):
                    other = t.get("target") or t.get("b") or t.get("with") or ""
                    kind = t.get("kind") or "tie"
                    if other:
                        tie_strs.append(f"{kind}:{_short_label(other)}")
            persona = _clip(arr.get("bio_en") or arr.get("bio_vi") or "", 200)
            traits = list(arr.get("personality") or [])
            if arr.get("canonical_dao"):
                traits.append(f"dao:{arr['canonical_dao']}")
            self.cards[key] = {
                "cast_key": key,
                "name": arr.get("name") or arr.get("name_en") or key,
                "gender": _norm_gender(arr.get("gender")),
                "timed_arrival": True,
                "sect": f"{sect_name} ({sect_key})" if sect_key else "rogue/unaffiliated",
                "rank": arr.get("rank") or "",
                "realm": arr.get("realm") or "",
                "stage": arr.get("stage"),
                "traits": traits[:8],
                "persona": persona,
                "ties": tie_strs,
            }
            self.counts["timed_arrivals"] += 1

        # Build name -> list[cast_key] index for prose matching (require >=2 words and >=6 chars)
        self.name_to_keys: dict[str, list[str]] = {}
        for key, card in self.cards.items():
            name = (card.get("name") or "").strip()
            if len(name) >= 6 and " " in name:
                self.name_to_keys.setdefault(name, []).append(key)

        # Precompile regex for prose name matching (longest names first)
        sorted_names = sorted(self.name_to_keys.keys(), key=len, reverse=True)
        if sorted_names:
            # Use Unicode word-boundary-like lookarounds so substrings inside words don't match.
            pattern = "|".join(re.escape(nm) for nm in sorted_names)
            self._name_re: re.Pattern[str] | None = re.compile(
                rf"(?<![\w])(?:{pattern})(?![\w])", re.UNICODE
            )
        else:
            self._name_re = None

        # Precompile regex for snake_case cast_keys appearing inside IDs / flags
        snake_keys = sorted(
            (k for k in self.cards.keys() if "_" in k and len(k) >= 6),
            key=len,
            reverse=True,
        )
        if snake_keys:
            kpat = "|".join(re.escape(k) for k in snake_keys)
            self._key_in_token_re: re.Pattern[str] | None = re.compile(
                rf"(?<![a-z0-9])(?:{kpat})(?![a-z0-9])"
            )
        else:
            self._key_in_token_re = None

    def scan_text_for_keys(self, text: str) -> set[str]:
        found: set[str] = set()
        if not text:
            return found
        if self._name_re is not None:
            for m in self._name_re.finditer(text):
                for k in self.name_to_keys.get(m.group(0), ()):
                    found.add(k)
        if self._key_in_token_re is not None:
            for m in self._key_in_token_re.finditer(text):
                found.add(m.group(0))
        return found


# ---------------------------------------------------------------------------
# Corpus Extractors (all 6 live scopes + VI/EN overlays + logic metadata)
# ---------------------------------------------------------------------------


@dataclass
class NarrativeItem:
    scope: str
    file: str
    item_id: str
    subtype: str
    payload: dict[str, Any]
    explicit_cast_keys: set[str] = field(default_factory=set)
    prose_blob: str = ""
    extra_counts: dict[str, int] = field(default_factory=dict)


def _collect_strings(obj: Any, out: list[str]) -> None:
    if isinstance(obj, str):
        if obj:
            out.append(obj)
    elif isinstance(obj, list):
        for x in obj:
            _collect_strings(x, out)
    elif isinstance(obj, dict):
        for v in obj.values():
            _collect_strings(v, out)


def _extract_cast_keys_from_obj(obj: Any, known_keys: set[str], out: set[str]) -> None:
    """Recursively pull explicit cast_key fields from condition/effect/scope dicts."""
    if isinstance(obj, dict):
        mode = obj.get("mode")
        if mode == "cast_key" and isinstance(obj.get("key"), str) and obj["key"]:
            out.add(obj["key"])
        for field_name in (
            "cast_key",
            "target_cast_key",
            "speaker_cast_key",
            "actor_a",
            "actor_b",
            "person",
            "a",
            "b",
        ):
            val = obj.get(field_name)
            if isinstance(val, str) and val and (val in known_keys or field_name in ("cast_key", "target_cast_key", "actor_a", "actor_b")):
                out.add(val)
        for list_field in ("cast_keys", "requires_alive", "people"):
            val = obj.get(list_field)
            if isinstance(val, list):
                for entry in val:
                    if isinstance(entry, str) and entry:
                        out.add(entry)
        for v in obj.values():
            _extract_cast_keys_from_obj(v, known_keys, out)
    elif isinstance(obj, list):
        for item in obj:
            _extract_cast_keys_from_obj(item, known_keys, out)


def _merge_choices(
    base_choices: list[dict[str, Any]],
    vi_rec: dict[str, Any],
    en_rec: dict[str, Any],
) -> tuple[list[dict[str, Any]], bool]:
    """Merge base choice logic (conditions, lock_hint, check, effects) with VI/EN l10n."""
    vi_choices = vi_rec.get("choices") if isinstance(vi_rec.get("choices"), list) else None
    en_choices = en_rec.get("choices") if isinstance(en_rec.get("choices"), list) else None
    has_inline_en = any(isinstance(ch, dict) and bool(ch.get("label_en")) for ch in (base_choices or []))
    en_choices_missing = bool(base_choices) and not en_choices and not has_inline_en

    merged: list[dict[str, Any]] = []
    for idx, ch in enumerate(base_choices or []):
        vi_ch = vi_choices[idx] if (vi_choices and idx < len(vi_choices) and isinstance(vi_choices[idx], dict)) else {}
        en_ch = en_choices[idx] if (en_choices and idx < len(en_choices) and isinstance(en_choices[idx], dict)) else {}

        base_succ = ch.get("success") if isinstance(ch.get("success"), dict) else {}
        base_fail = ch.get("failure") if isinstance(ch.get("failure"), dict) else {}
        vi_succ = vi_ch.get("success") if isinstance(vi_ch.get("success"), dict) else {}
        en_succ = en_ch.get("success") if isinstance(en_ch.get("success"), dict) else {}
        vi_fail = vi_ch.get("failure") if isinstance(vi_ch.get("failure"), dict) else {}
        en_fail = en_ch.get("failure") if isinstance(en_ch.get("failure"), dict) else {}

        entry: dict[str, Any] = {
            "index": idx,
            "label_vi": vi_ch.get("label") or ch.get("label", ""),
            "label_en": en_ch.get("label") or ch.get("label_en", ""),
        }
        for logic_k in (
            "conditions",
            "show_conditions",
            "visible_when_locked",
            "lock_hint_vi",
            "lock_hint_en",
            "trait_badge",
            "check",
            "always",
        ):
            if logic_k in ch and ch[logic_k] not in (None, [], {}):
                entry[logic_k] = ch[logic_k]
        if base_succ or vi_succ or en_succ:
            succ_obj: dict[str, Any] = {
                "text_vi": vi_succ.get("text") or base_succ.get("text", ""),
                "text_en": en_succ.get("text") or base_succ.get("text_en", ""),
            }
            if base_succ.get("effects"):
                succ_obj["effects"] = base_succ["effects"]
            entry["success"] = succ_obj
        if base_fail or vi_fail or en_fail:
            fail_obj: dict[str, Any] = {
                "text_vi": vi_fail.get("text") or base_fail.get("text", ""),
                "text_en": en_fail.get("text") or base_fail.get("text_en", ""),
            }
            if base_fail.get("effects"):
                fail_obj["effects"] = base_fail["effects"]
            entry["failure"] = fail_obj
        merged.append(entry)
    return merged, en_choices_missing


def extract_stories(repo_root: Path, canon: CanonRegistry) -> list[NarrativeItem]:
    base = read_json(repo_root / "assets" / "data" / "events_stories.json")
    l10n_vi = read_json(repo_root / "assets" / "data" / "l10n" / "vi" / "events_stories.json").get("records", {})
    l10n_en = read_json(repo_root / "assets" / "data" / "l10n" / "en" / "events_stories.json").get("records", {})

    ev_by_id = {ev["id"]: ev for ev in base.get("events", []) if ev.get("id")}
    evs_by_story: dict[str, list[dict[str, Any]]] = {}
    for ev in base.get("events", []):
        sid = ev.get("story_id")
        if sid:
            evs_by_story.setdefault(sid, []).append(ev)

    known_keys = set(canon.cards.keys())
    items: list[NarrativeItem] = []

    for story in base.get("stories", []):
        sid = story["id"]
        s_vi = l10n_vi.get(sid) or {}
        s_en = l10n_en.get(sid) or {}

        # Preserve stage order, plus any story events not listed in stages
        seen_eids: set[str] = set()
        stage_events_payload: list[dict[str, Any]] = []

        def _pack_event(ev: dict[str, Any], stage_id: str | None, stage_conds: Any) -> dict[str, Any]:
            eid = ev["id"]
            e_vi = l10n_vi.get(eid) or {}
            e_en = l10n_en.get(eid) or {}
            choices, en_ch_missing = _merge_choices(ev.get("choices") or [], e_vi, e_en)
            packed: dict[str, Any] = {
                "event_id": eid,
                "stage_id": stage_id or "",
                "title_vi": e_vi.get("title") or ev.get("title", ""),
                "title_en": e_en.get("title") or ev.get("title_en", ""),
                "text_vi": e_vi.get("text") or ev.get("text", ""),
                "text_en": e_en.get("text") or ev.get("text_en", ""),
                "log_vi": e_vi.get("log") or ev.get("log", ""),
                "log_en": e_en.get("log") or ev.get("log_en", ""),
                "choices": choices,
            }
            if stage_conds:
                packed["stage_conditions"] = stage_conds
            if ev.get("npc") and ev["npc"].get("mode") != "none":
                packed["npc"] = ev["npc"]
            if ev.get("conditions"):
                packed["conditions"] = ev["conditions"]
            if en_ch_missing:
                packed["en_choices_omitted_in_l10n"] = True
            return packed

        for st in story.get("stages") or []:
            eid = st.get("event_id")
            if eid and eid in ev_by_id and eid not in seen_eids:
                seen_eids.add(eid)
                stage_events_payload.append(_pack_event(ev_by_id[eid], st.get("id"), st.get("conditions")))
        for ev in evs_by_story.get(sid, []):
            if ev["id"] not in seen_eids:
                seen_eids.add(ev["id"])
                stage_events_payload.append(_pack_event(ev, None, None))

        payload: dict[str, Any] = {
            "file": SCOPE_TO_FILE["stories"],
            "item_id": sid,
            "name_vi": s_vi.get("name") or story.get("name", ""),
            "name_en": s_en.get("name", ""),
            "log_done_vi": s_vi.get("log_done") or story.get("log_done", ""),
            "log_done_en": s_en.get("log_done", ""),
            "log_failed_vi": s_vi.get("log_failed") or story.get("log_failed", ""),
            "log_failed_en": s_en.get("log_failed", ""),
            "log_timeout_vi": s_vi.get("log_timeout") or story.get("log_timeout", ""),
            "log_timeout_en": s_en.get("log_timeout", ""),
            "start": story.get("start"),
            "scopes": story.get("scopes"),
            "events": stage_events_payload,
        }
        if story.get("fail_flags"):
            payload["fail_flags"] = story["fail_flags"]
        if story.get("required_living_scopes"):
            payload["required_living_scopes"] = story["required_living_scopes"]

        explicit_keys: set[str] = set()
        _extract_cast_keys_from_obj(story, known_keys, explicit_keys)
        for eid in seen_eids:
            _extract_cast_keys_from_obj(ev_by_id[eid], known_keys, explicit_keys)

        strings: list[str] = []
        _collect_strings(payload, strings)
        items.append(
            NarrativeItem(
                scope="stories",
                file=SCOPE_TO_FILE["stories"],
                item_id=sid,
                subtype="story",
                payload=payload,
                explicit_cast_keys=explicit_keys,
                prose_blob="\n".join(strings),
                extra_counts={"events": len(seen_eids)},
            )
        )
    return items


def extract_hooks(repo_root: Path, canon: CanonRegistry) -> list[NarrativeItem]:
    base = read_json(repo_root / "assets" / "data" / "events_hooks.json")
    l10n_vi = read_json(repo_root / "assets" / "data" / "l10n" / "vi" / "events_hooks.json").get("records", {})
    l10n_en = read_json(repo_root / "assets" / "data" / "l10n" / "en" / "events_hooks.json").get("records", {})

    known_keys = set(canon.cards.keys())
    items: list[NarrativeItem] = []

    for tpl in base.get("templates", []):
        tid = tpl["id"]
        h_vi = l10n_vi.get(tid) or {}
        h_en = l10n_en.get(tid) or {}
        choices, en_ch_missing = _merge_choices(tpl.get("choices") or [], h_vi, h_en)

        payload: dict[str, Any] = {
            "file": SCOPE_TO_FILE["hooks"],
            "item_id": tid,
            "kind": tpl.get("kind", ""),
            "place_kinds": tpl.get("place_kinds") or [],
            "title_vi": h_vi.get("title") or tpl.get("title", ""),
            "title_en": h_en.get("title") or tpl.get("title_en", ""),
            "text_vi": h_vi.get("text") or tpl.get("text", ""),
            "text_en": h_en.get("text") or tpl.get("text_en", ""),
            "log_vi": h_vi.get("log") or tpl.get("log", ""),
            "log_en": h_en.get("log") or tpl.get("log_en", ""),
            "choices": choices,
        }
        if tpl.get("conditions"):
            payload["conditions"] = tpl["conditions"]
        if tpl.get("npc") and tpl["npc"].get("mode") != "none":
            payload["npc"] = tpl["npc"]
        if en_ch_missing:
            payload["en_choices_omitted_in_l10n"] = True

        explicit_keys: set[str] = set()
        _extract_cast_keys_from_obj(tpl, known_keys, explicit_keys)

        strings: list[str] = []
        _collect_strings(payload, strings)
        items.append(
            NarrativeItem(
                scope="hooks",
                file=SCOPE_TO_FILE["hooks"],
                item_id=tid,
                subtype="hook",
                payload=payload,
                explicit_cast_keys=explicit_keys,
                prose_blob="\n".join(strings),
            )
        )
    return items


def extract_dialogue(repo_root: Path, canon: CanonRegistry) -> list[NarrativeItem]:
    base = read_json(repo_root / "assets" / "data" / "npc_dialogue_lines.json")
    l10n_vi = read_json(repo_root / "assets" / "data" / "l10n" / "vi" / "npc_dialogue_lines.json")
    l10n_en = read_json(repo_root / "assets" / "data" / "l10n" / "en" / "npc_dialogue_lines.json")

    known_keys = set(canon.cards.keys())
    items: list[NarrativeItem] = []

    # 1. person_lines (sorted by cast_key so each character's lines group together)
    pl_base = base.get("person_lines") or {}
    pl_vi = l10n_vi.get("person_lines") or {}
    pl_en = l10n_en.get("person_lines") or {}
    for cast_key in sorted(pl_base.keys()):
        verbs_d = pl_base[cast_key] or {}
        for verb in sorted(verbs_d.keys()):
            res_d = verbs_d[verb] or {}
            for result in sorted(res_d.keys()):
                base_arr = res_d[result] or []
                vi_arr = ((pl_vi.get(cast_key) or {}).get(verb) or {}).get(result) or []
                en_arr = ((pl_en.get(cast_key) or {}).get(verb) or {}).get(result) or []
                for idx, base_text in enumerate(base_arr):
                    t_vi = vi_arr[idx] if idx < len(vi_arr) else base_text
                    t_en = en_arr[idx] if idx < len(en_arr) else ""
                    item_id = f"person:{cast_key}:{verb}:{result}[{idx}]"
                    payload = {
                        "file": SCOPE_TO_FILE["dialogue"],
                        "item_id": item_id,
                        "subtype": "person_line",
                        "speaker_cast_key": cast_key,
                        "verb": verb,
                        "result": result,
                        "text_vi": t_vi,
                        "text_en": t_en,
                    }
                    items.append(
                        NarrativeItem(
                            scope="dialogue",
                            file=SCOPE_TO_FILE["dialogue"],
                            item_id=item_id,
                            subtype="person_line",
                            payload=payload,
                            explicit_cast_keys={cast_key},
                            prose_blob=f"{t_vi}\n{t_en}",
                        )
                    )

    # 2. generic lines
    gl_base = base.get("lines") or {}
    gl_vi = l10n_vi.get("lines") or {}
    gl_en = l10n_en.get("lines") or {}
    for verb in sorted(gl_base.keys()):
        res_d = gl_base[verb] or {}
        for result in sorted(res_d.keys()):
            band_d = res_d[result] or {}
            for band in sorted(band_d.keys()):
                base_arr = band_d[band] or []
                vi_arr = ((gl_vi.get(verb) or {}).get(result) or {}).get(band) or []
                en_arr = ((gl_en.get(verb) or {}).get(result) or {}).get(band) or []
                for idx, base_text in enumerate(base_arr):
                    t_vi = vi_arr[idx] if idx < len(vi_arr) else base_text
                    t_en = en_arr[idx] if idx < len(en_arr) else ""
                    item_id = f"generic:{verb}:{result}:{band}[{idx}]"
                    payload = {
                        "file": SCOPE_TO_FILE["dialogue"],
                        "item_id": item_id,
                        "subtype": "generic_line",
                        "verb": verb,
                        "result": result,
                        "band": band,
                        "text_vi": t_vi,
                        "text_en": t_en,
                    }
                    items.append(
                        NarrativeItem(
                            scope="dialogue",
                            file=SCOPE_TO_FILE["dialogue"],
                            item_id=item_id,
                            subtype="generic_line",
                            payload=payload,
                            explicit_cast_keys=set(),
                            prose_blob=f"{t_vi}\n{t_en}",
                        )
                    )

    # 3. world_flag_lines
    wfl_vi = {r["id"]: r for r in (l10n_vi.get("world_flag_lines") or []) if r.get("id")}
    wfl_en = {r["id"]: r for r in (l10n_en.get("world_flag_lines") or []) if r.get("id")}
    for rec in base.get("world_flag_lines") or []:
        rid = rec["id"]
        t_vi = (wfl_vi.get(rid) or {}).get("text") or rec.get("text", "")
        t_en = (wfl_en.get(rid) or {}).get("text", "")
        payload = {
            "file": SCOPE_TO_FILE["dialogue"],
            "item_id": rid,
            "subtype": "world_flag_line",
            "verbs": rec.get("verbs") or [],
            "results": rec.get("results") or [],
            "requires_flags": rec.get("requires_flags") or [],
            "forbidden_flags": rec.get("forbidden_flags") or [],
            "sect_keys": rec.get("sect_keys") or [],
            "text_vi": t_vi,
            "text_en": t_en,
        }
        explicit_keys: set[str] = set()
        _extract_cast_keys_from_obj(rec, known_keys, explicit_keys)
        items.append(
            NarrativeItem(
                scope="dialogue",
                file=SCOPE_TO_FILE["dialogue"],
                item_id=rid,
                subtype="world_flag_line",
                payload=payload,
                explicit_cast_keys=explicit_keys,
                prose_blob=f"{rid}\n{' '.join(rec.get('requires_flags') or [])}\n{t_vi}\n{t_en}",
            )
        )

    # 4. bond_lines
    bl_vi = {r["id"]: r for r in (l10n_vi.get("bond_lines") or []) if r.get("id")}
    bl_en = {r["id"]: r for r in (l10n_en.get("bond_lines") or []) if r.get("id")}
    for rec in base.get("bond_lines") or []:
        rid = rec["id"]
        t_vi = (bl_vi.get(rid) or {}).get("text") or rec.get("text", "")
        t_en = (bl_en.get(rid) or {}).get("text", "")
        target_ck = rec.get("target_cast_key") or ""
        payload = {
            "file": SCOPE_TO_FILE["dialogue"],
            "item_id": rid,
            "subtype": "bond_line",
            "target_cast_key": target_ck,
            "tie_kinds": rec.get("tie_kinds") or [],
            "speaker_sect_keys": rec.get("speaker_sect_keys") or [],
            "verbs": rec.get("verbs") or [],
            "results": rec.get("results") or [],
            "text_vi": t_vi,
            "text_en": t_en,
        }
        explicit_keys = {target_ck} if target_ck else set()
        items.append(
            NarrativeItem(
                scope="dialogue",
                file=SCOPE_TO_FILE["dialogue"],
                item_id=rid,
                subtype="bond_line",
                payload=payload,
                explicit_cast_keys=explicit_keys,
                prose_blob=f"{rid}\n{t_vi}\n{t_en}",
            )
        )

    # 5. regional_rumours
    rr_vi = {r["id"]: r for r in (l10n_vi.get("regional_rumours") or []) if r.get("id")}
    rr_en = {r["id"]: r for r in (l10n_en.get("regional_rumours") or []) if r.get("id")}
    for rec in base.get("regional_rumours") or []:
        rid = rec["id"]
        t_vi = (rr_vi.get(rid) or {}).get("text") or rec.get("text", "")
        t_en = (rr_en.get(rid) or {}).get("text", "")
        payload = {
            "file": SCOPE_TO_FILE["dialogue"],
            "item_id": rid,
            "subtype": "regional_rumour",
            "region_id": rec.get("region_id"),
            "sect_key": rec.get("sect_key", ""),
            "story_id": rec.get("story_id", ""),
            "requires_flags": rec.get("requires_flags") or [],
            "forbidden_flags": rec.get("forbidden_flags") or [],
            "text_vi": t_vi,
            "text_en": t_en,
        }
        items.append(
            NarrativeItem(
                scope="dialogue",
                file=SCOPE_TO_FILE["dialogue"],
                item_id=rid,
                subtype="regional_rumour",
                payload=payload,
                explicit_cast_keys=set(),
                prose_blob=f"{rec.get('story_id', '')}\n{t_vi}\n{t_en}",
            )
        )

    return items


def extract_world_events(repo_root: Path, canon: CanonRegistry) -> list[NarrativeItem]:
    base = read_json(repo_root / "assets" / "data" / "world_scripted_events.json")
    l10n_vi = read_json(repo_root / "assets" / "data" / "l10n" / "vi" / "world_scripted_events.json").get("records", {})
    l10n_en = read_json(repo_root / "assets" / "data" / "l10n" / "en" / "world_scripted_events.json").get("records", {})

    known_keys = set(canon.cards.keys())
    items: list[NarrativeItem] = []

    for ev in base.get("events", []):
        eid = ev["id"]
        branches_out: list[dict[str, Any]] = []
        for br in ev.get("branches") or []:
            chron = br.get("chronicle") or {}
            cid = chron.get("id") or ""
            c_vi = l10n_vi.get(cid) or {}
            c_en = l10n_en.get(cid) or {}
            b_obj: dict[str, Any] = {
                "branch_id": br.get("branch_id", ""),
                "chronicle_id": cid,
                "requires_flags": br.get("requires_flags") or [],
                "forbidden_flags": br.get("forbidden_flags") or [],
                "headline_vi": c_vi.get("headline") or br.get("headline_vi", ""),
                "headline_en": c_en.get("headline") or br.get("headline_en", ""),
                "text_vi": c_vi.get("text") or chron.get("text_vi", ""),
                "text_en": c_en.get("text") or chron.get("text_en", ""),
                "people": chron.get("people") or [],
                "sects": chron.get("sects") or [],
            }
            if br.get("mutations"):
                b_obj["mutations"] = br["mutations"]
            branches_out.append(b_obj)

        payload = {
            "file": SCOPE_TO_FILE["world_events"],
            "item_id": eid,
            "year": ev.get("year"),
            "season": ev.get("season"),
            "cast_key": ev.get("cast_key", ""),
            "requires_alive": ev.get("requires_alive") or [],
            "branches": branches_out,
        }
        explicit_keys: set[str] = set()
        _extract_cast_keys_from_obj(ev, known_keys, explicit_keys)

        strings: list[str] = []
        _collect_strings(payload, strings)
        items.append(
            NarrativeItem(
                scope="world_events",
                file=SCOPE_TO_FILE["world_events"],
                item_id=eid,
                subtype="world_event",
                payload=payload,
                explicit_cast_keys=explicit_keys,
                prose_blob="\n".join(strings),
                extra_counts={"branches": len(branches_out)},
            )
        )
    return items


def extract_cast_life(repo_root: Path, canon: CanonRegistry) -> list[NarrativeItem]:
    base = read_json(repo_root / "assets" / "data" / "cast_life_events.json")
    l10n_vi = read_json(repo_root / "assets" / "data" / "l10n" / "vi" / "cast_life_events.json").get("records", {})
    l10n_en = read_json(repo_root / "assets" / "data" / "l10n" / "en" / "cast_life_events.json").get("records", {})

    known_keys = set(canon.cards.keys())
    items: list[NarrativeItem] = []

    # 1. scenarios (60)
    for sc in base.get("scenarios", []):
        sid = sc["id"]
        outcomes_out = []
        for out in sc.get("outcomes") or []:
            oid = out.get("id", "")
            lkey = f"scenario.{sid}.{oid}"
            o_vi = l10n_vi.get(lkey) or {}
            o_en = l10n_en.get(lkey) or {}
            o_obj: dict[str, Any] = {
                "id": oid,
                "weight": out.get("weight"),
                "headline_vi": o_vi.get("headline") or out.get("headline_vi", ""),
                "headline_en": o_en.get("headline") or out.get("headline_en", ""),
                "text_vi": o_vi.get("text") or out.get("text_vi", ""),
                "text_en": o_en.get("text") or out.get("text_en", ""),
            }
            for eff_k in (
                "grant_gear",
                "grant_traits",
                "market_shock",
                "sect_relations",
                "set_world_flags",
                "ties_add",
            ):
                if out.get(eff_k):
                    o_obj[eff_k] = out[eff_k]
            outcomes_out.append(o_obj)

        payload = {
            "file": SCOPE_TO_FILE["cast_life"],
            "item_id": sid,
            "subtype": "scenario",
            "category": sc.get("category", ""),
            "year_min": sc.get("year_min"),
            "year_max": sc.get("year_max"),
            "requires_flags": sc.get("requires_flags") or [],
            "forbidden_flags": sc.get("forbidden_flags") or [],
            "requires_sect_war": sc.get("requires_sect_war", False),
            "requires_market_shock": sc.get("requires_market_shock", False),
            "actors": sc.get("actors") or [],
            "outcomes": outcomes_out,
        }
        explicit_keys: set[str] = set()
        _extract_cast_keys_from_obj(sc, known_keys, explicit_keys)
        strings: list[str] = []
        _collect_strings(payload, strings)
        items.append(
            NarrativeItem(
                scope="cast_life",
                file=SCOPE_TO_FILE["cast_life"],
                item_id=sid,
                subtype="scenario",
                payload=payload,
                explicit_cast_keys=explicit_keys,
                prose_blob="\n".join(strings),
                extra_counts={"scenarios": 1},
            )
        )

    # 2. courtship_arcs (12)
    for ca in base.get("courtship_arcs", []):
        cid = ca["id"]
        c_vi = l10n_vi.get(f"courtship.{cid}") or {}
        c_en = l10n_en.get(f"courtship.{cid}") or {}
        stages_out = []
        for st in ca.get("stages") or []:
            st_num = st.get("stage")
            br_out = []
            for br in st.get("branches") or []:
                bid = br.get("branch_id", "")
                lkey = f"courtship.{cid}.s{st_num}.{bid}"
                b_vi = l10n_vi.get(lkey) or {}
                b_en = l10n_en.get(lkey) or {}
                b_obj: dict[str, Any] = {
                    "branch_id": bid,
                    "requires_sect_war": br.get("requires_sect_war", False),
                    "requires_flags": br.get("requires_flags") or [],
                    "forbidden_flags": br.get("forbidden_flags") or [],
                    "headline_vi": b_vi.get("headline") or br.get("headline_vi", ""),
                    "headline_en": b_en.get("headline") or br.get("headline_en", ""),
                    "text_vi": b_vi.get("text") or br.get("text_vi", ""),
                    "text_en": b_en.get("text") or br.get("text_en", ""),
                }
                for eff_k in (
                    "outcome",
                    "grant_dao_lu",
                    "tie_delta",
                    "sect_relations_delta",
                    "set_world_flags",
                ):
                    if br.get(eff_k) not in (None, False, [], {}):
                        b_obj[eff_k] = br[eff_k]
                br_out.append(b_obj)
            stages_out.append(
                {
                    "stage": st_num,
                    "name_vi": st.get("name_vi", ""),
                    "name_en": st.get("name_en", ""),
                    "min_year": st.get("min_year"),
                    "requires_flags": st.get("requires_flags") or [],
                    "forbidden_flags": st.get("forbidden_flags") or [],
                    "branches": br_out,
                }
            )
        payload = {
            "file": SCOPE_TO_FILE["cast_life"],
            "item_id": cid,
            "subtype": "courtship_arc",
            "pairing_type": ca.get("pairing_type", ""),
            "title_vi": c_vi.get("title") or ca.get("title_vi", ""),
            "title_en": c_en.get("title") or ca.get("title_en", ""),
            "actor_a": ca.get("actor_a", ""),
            "actor_b": ca.get("actor_b", ""),
            "sect_a": ca.get("sect_a", ""),
            "sect_b": ca.get("sect_b", ""),
            "protected_romance_flags": ca.get("protected_romance_flags") or [],
            "stages": stages_out,
        }
        explicit_keys = set()
        _extract_cast_keys_from_obj(ca, known_keys, explicit_keys)
        strings = []
        _collect_strings(payload, strings)
        items.append(
            NarrativeItem(
                scope="cast_life",
                file=SCOPE_TO_FILE["cast_life"],
                item_id=cid,
                subtype="courtship_arc",
                payload=payload,
                explicit_cast_keys=explicit_keys,
                prose_blob="\n".join(strings),
                extra_counts={"courtships": 1},
            )
        )

    # 3. timed_arrivals (16)
    for arr in base.get("timed_arrivals", []):
        ck = arr["cast_key"]
        lkey = f"arrival.{ck}"
        a_vi = l10n_vi.get(lkey) or {}
        a_en = l10n_en.get(lkey) or {}
        payload = {
            "file": SCOPE_TO_FILE["cast_life"],
            "item_id": lkey,
            "subtype": "timed_arrival",
            "cast_key": ck,
            "name": arr.get("name", ""),
            "name_en": arr.get("name_en", ""),
            "gender": arr.get("gender", ""),
            "sect": arr.get("sect", ""),
            "rank": arr.get("rank", ""),
            "realm": arr.get("realm", ""),
            "stage": arr.get("stage"),
            "trigger": arr.get("trigger"),
            "ties_add": arr.get("ties_add") or [],
            "set_world_flags": arr.get("set_world_flags") or [],
            "bio_vi": a_vi.get("bio") or arr.get("bio_vi", ""),
            "bio_en": a_en.get("bio") or arr.get("bio_en", ""),
            "headline_vi": a_vi.get("headline") or arr.get("headline_vi", ""),
            "headline_en": a_en.get("headline") or arr.get("headline_en", ""),
            "text_vi": a_vi.get("text") or arr.get("text_vi", ""),
            "text_en": a_en.get("text") or arr.get("text_en", ""),
        }
        explicit_keys = {ck}
        _extract_cast_keys_from_obj(arr, known_keys, explicit_keys)
        strings = []
        _collect_strings(payload, strings)
        items.append(
            NarrativeItem(
                scope="cast_life",
                file=SCOPE_TO_FILE["cast_life"],
                item_id=lkey,
                subtype="timed_arrival",
                payload=payload,
                explicit_cast_keys=explicit_keys,
                prose_blob="\n".join(strings),
                extra_counts={"timed_arrivals": 1},
            )
        )

    return items


def extract_quests(repo_root: Path, canon: CanonRegistry) -> list[NarrativeItem]:
    base = read_json(repo_root / "assets" / "data" / "quest_templates.json")
    l10n_vi = read_json(repo_root / "assets" / "data" / "l10n" / "vi" / "quest_templates.json").get("records", {})
    l10n_en = read_json(repo_root / "assets" / "data" / "l10n" / "en" / "quest_templates.json").get("records", {})

    known_keys = set(canon.cards.keys())
    items: list[NarrativeItem] = []

    for q in base.get("templates", []):
        qid = q["id"]
        q_vi = l10n_vi.get(qid) or {}
        q_en = l10n_en.get(qid) or {}
        vi_stages = q_vi.get("stages") if isinstance(q_vi.get("stages"), list) else []
        en_stages = q_en.get("stages") if isinstance(q_en.get("stages"), list) else []

        stages_out = []
        for idx, st in enumerate(q.get("stages") or []):
            svi = vi_stages[idx] if idx < len(vi_stages) and isinstance(vi_stages[idx], dict) else {}
            sen = en_stages[idx] if idx < len(en_stages) and isinstance(en_stages[idx], dict) else {}
            st_obj: dict[str, Any] = {
                "stage_index": idx,
                "kind": st.get("kind", ""),
                "title_vi": svi.get("title") or st.get("title", ""),
                "title_en": sen.get("title", ""),
                "text_vi": svi.get("text") or st.get("text", []),
                "text_en": sen.get("text", []),
            }
            for meta_k in (
                "window",
                "place_slot",
                "target_slot",
                "item_class",
                "quality_min",
                "deliver_share",
                "seasons",
                "target_level",
            ):
                if st.get(meta_k) is not None:
                    st_obj[meta_k] = st[meta_k]
            stages_out.append(st_obj)

        payload: dict[str, Any] = {
            "file": SCOPE_TO_FILE["quests"],
            "item_id": qid,
            "tier": q.get("tier", ""),
            "realm_min": q.get("realm_min"),
            "realm_max": q.get("realm_max"),
            "offer_kinds": q.get("offer_kinds") or [],
            "place_kinds": q.get("place_kinds") or [],
            "slots": q.get("slots") or {},
            "params": q.get("params") or {},
            "name_vi": q_vi.get("name") or q.get("name", ""),
            "name_en": q_en.get("name", ""),
            "stake_text_vi": q_vi.get("stake_text") or q.get("stake_text", ""),
            "stake_text_en": q_en.get("stake_text", ""),
            "offer_text_vi": q_vi.get("offer_text") or q.get("offer_text", []),
            "offer_text_en": q_en.get("offer_text", []),
            "stages": stages_out,
            "rare_reward": q.get("rare_reward"),
            "outcomes": q.get("outcomes") or [],
        }
        explicit_keys: set[str] = set()
        _extract_cast_keys_from_obj(q, known_keys, explicit_keys)
        strings: list[str] = []
        _collect_strings(payload, strings)
        items.append(
            NarrativeItem(
                scope="quests",
                file=SCOPE_TO_FILE["quests"],
                item_id=qid,
                subtype="quest",
                payload=payload,
                explicit_cast_keys=explicit_keys,
                prose_blob="\n".join(strings),
            )
        )
    return items


EXTRACTORS = {
    "stories": extract_stories,
    "hooks": extract_hooks,
    "dialogue": extract_dialogue,
    "world_events": extract_world_events,
    "cast_life": extract_cast_life,
    "quests": extract_quests,
}


# ---------------------------------------------------------------------------
# Planning, Hashing, Canon Injection, Batch Construction
# ---------------------------------------------------------------------------


def parse_scopes(scope_arg: str) -> list[str]:
    if not scope_arg or scope_arg.strip().lower() == "all":
        return list(ALL_SCOPES)
    parts = [p.strip().lower() for p in scope_arg.split(",") if p.strip()]
    invalid = [p for p in parts if p not in EXTRACTORS]
    if invalid:
        raise ValueError(
            f"Unknown scope(s): {invalid}. Valid: {', '.join(ALL_SCOPES)}, all"
        )
    # Deduplicate preserving canonical order
    seen: set[str] = set()
    ordered: list[str] = []
    for p in parts:
        if p not in seen:
            seen.add(p)
            ordered.append(p)
    return ordered


def load_cache(out_dir: Path) -> dict[str, Any]:
    cache_path = out_dir / "cache.json"
    if not cache_path.exists():
        return {
            "schema_version": CACHE_SCHEMA_VERSION,
            "prompt_version": PROMPT_VERSION,
            "items": {},
        }
    try:
        data = read_json(cache_path)
        if isinstance(data, dict) and isinstance(data.get("items"), dict):
            return data
    except Exception:
        pass
    return {
        "schema_version": CACHE_SCHEMA_VERSION,
        "prompt_version": PROMPT_VERSION,
        "items": {},
    }


def save_cache(out_dir: Path, cache: dict[str, Any]) -> Path:
    cache["schema_version"] = CACHE_SCHEMA_VERSION
    cache["prompt_version"] = PROMPT_VERSION
    cache["updated_at"] = datetime.now(timezone.utc).isoformat()
    cache_path = out_dir / "cache.json"
    write_json(cache_path, cache)
    return cache_path


def compute_item_hash(
    item: NarrativeItem,
    canon: CanonRegistry,
    glossary_hash: str,
) -> tuple[str, list[str], list[str], list[str]]:
    """Return (sha256_hash, explicit_resolved_keys, prose_resolved_keys, unresolved_explicit_keys)."""
    explicit_resolved = sorted(k for k in item.explicit_cast_keys if k in canon.cards)
    unresolved = sorted(k for k in item.explicit_cast_keys if k not in canon.cards)
    prose_hits = sorted(
        k for k in canon.scan_text_for_keys(item.prose_blob) if k not in explicit_resolved
    )
    all_keys = explicit_resolved + prose_hits[:MAX_PROSE_EXTRA_CANON_CARDS]
    canon_slice = [canon.cards[k] for k in all_keys]
    blob = "|".join(
        [
            PROMPT_VERSION,
            glossary_hash,
            canonical_json(item.payload),
            canonical_json(canon_slice),
        ]
    )
    return sha256_text(blob), explicit_resolved, prose_hits, unresolved


def build_batch_prompt(
    batch_id: str,
    scope: str,
    items: list[NarrativeItem],
    canon_cards: list[dict[str, Any]],
    glossary_rules: dict[str, Any],
) -> str:
    """Build deterministic user prompt for one QA batch."""
    body = {
        "batch_id": batch_id,
        "scope": scope,
        "file": SCOPE_TO_FILE[scope],
        "glossary_rules": glossary_rules,
        "character_canon_cards": canon_cards,
        "items": [it.payload for it in items],
    }
    return (
        "Audit the following narrative QA batch from *Ten Thousand Daos*.\n"
        "Return strict JSON matching the schema `{\"findings\": [...]}`.\n\n"
        + json.dumps(body, ensure_ascii=False, separators=(",", ":"))
    )


@dataclass
class PlannedBatch:
    batch_id: str
    scope: str
    file: str
    item_ids: list[str]
    item_cache_keys: list[str]
    item_hashes: dict[str, str]
    canon_keys: list[str]
    explicit_canon_hits: int
    prose_canon_hits: int
    unresolved_cast_keys: list[str]
    prompt_text: str
    est_input_tokens: int
    est_output_tokens: int


def build_plan(
    repo_root: Path,
    scopes: list[str],
    mode: str,
    model: str,
    changed_only: bool,
    limit: int | None,
    batch_size_override: int | None,
    out_dir: Path,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> tuple[dict[str, Any], list[PlannedBatch]]:
    thinking_level = thinking_level.strip().lower()
    if thinking_level not in VALID_THINKING_LEVELS:
        raise ValueError(
            f"Unsupported thinking_level {thinking_level!r}; valid: {', '.join(VALID_THINKING_LEVELS)}"
        )
    canon = CanonRegistry(repo_root)
    glossary_rules = load_glossary_rules(repo_root)
    glossary_hash = sha256_text(canonical_json(glossary_rules))
    cache = load_cache(out_dir) if changed_only else {"items": {}}
    cache_items: dict[str, Any] = cache.get("items") or {}

    scope_stats: dict[str, dict[str, Any]] = {}
    planned_batches: list[PlannedBatch] = []
    sys_tokens = estimate_tokens(SYSTEM_INSTRUCTION)

    remaining_limit = limit

    for scope in scopes:
        extracted = EXTRACTORS[scope](repo_root, canon)
        total_extracted = len(extracted)

        # Track helpful sub-counts (e.g., story events, cast_life scenarios/courtships/arrivals)
        sub_counts: dict[str, int] = {}
        for it in extracted:
            for k, v in it.extra_counts.items():
                sub_counts[k] = sub_counts.get(k, 0) + v

        # Compute hashes + canon resolution per item
        enriched: list[tuple[NarrativeItem, str, list[str], list[str], list[str]]] = []
        cached_skipped = 0
        explicit_ref_items = 0
        explicit_resolved_refs = 0
        explicit_total_refs = 0
        items_with_any_canon = 0
        all_unresolved: set[str] = set()

        for it in extracted:
            h, exp_res, prose_res, unres = compute_item_hash(it, canon, glossary_hash)
            explicit_total_refs += len(exp_res) + len(unres)
            explicit_resolved_refs += len(exp_res)
            if exp_res or unres:
                explicit_ref_items += 1
            if exp_res or prose_res:
                items_with_any_canon += 1
            all_unresolved.update(unres)

            ckey = f"{scope}:{it.item_id}"
            if changed_only and cache_items.get(ckey, {}).get("hash") == h:
                cached_skipped += 1
                continue
            enriched.append((it, h, exp_res, prose_res, unres))

        limit_trimmed = 0
        if remaining_limit is not None:
            if len(enriched) > remaining_limit:
                limit_trimmed = len(enriched) - remaining_limit
                enriched = enriched[:remaining_limit]
            remaining_limit = max(0, remaining_limit - len(enriched))

        bsize = batch_size_override or DEFAULT_BATCH_SIZES[scope]
        scope_batch_count = 0
        scope_in_tokens = 0
        scope_out_tokens = 0
        scope_canon_cards_total = 0

        for idx in range(0, len(enriched), bsize):
            chunk = enriched[idx : idx + bsize]
            scope_batch_count += 1
            batch_id = f"{scope}_{scope_batch_count:03d}"

            # Prioritize explicit cast_keys over prose-scanned names, deduped & capped
            exp_keys_order: list[str] = []
            prose_keys_order: list[str] = []
            seen_k: set[str] = set()
            batch_unres: set[str] = set()

            for _, _, exp_res, prose_res, unres in chunk:
                batch_unres.update(unres)
                for k in exp_res:
                    if k not in seen_k:
                        seen_k.add(k)
                        exp_keys_order.append(k)
            for _, _, _, prose_res, _ in chunk:
                for k in prose_res:
                    if k not in seen_k:
                        seen_k.add(k)
                        prose_keys_order.append(k)

            selected_keys = exp_keys_order + prose_keys_order[:MAX_PROSE_EXTRA_CANON_CARDS]
            canon_cards = [canon.cards[k] for k in selected_keys]
            scope_canon_cards_total += len(canon_cards)

            batch_items = [row[0] for row in chunk]
            prompt_text = build_batch_prompt(
                batch_id=batch_id,
                scope=scope,
                items=batch_items,
                canon_cards=canon_cards,
                glossary_rules=glossary_rules,
            )
            in_tok = sys_tokens + estimate_tokens(prompt_text)
            out_tok = min(8192, max(500, len(batch_items) * 75))
            scope_in_tokens += in_tok
            scope_out_tokens += out_tok

            item_hashes = {f"{scope}:{row[0].item_id}": row[1] for row in chunk}
            planned_batches.append(
                PlannedBatch(
                    batch_id=batch_id,
                    scope=scope,
                    file=SCOPE_TO_FILE[scope],
                    item_ids=[row[0].item_id for row in chunk],
                    item_cache_keys=[f"{scope}:{row[0].item_id}" for row in chunk],
                    item_hashes=item_hashes,
                    canon_keys=selected_keys,
                    explicit_canon_hits=len(exp_keys_order),
                    prose_canon_hits=len(prose_keys_order),
                    unresolved_cast_keys=sorted(batch_unres),
                    prompt_text=prompt_text,
                    est_input_tokens=in_tok,
                    est_output_tokens=out_tok,
                )
            )

        explicit_hit_rate = (
            round(100.0 * explicit_resolved_refs / explicit_total_refs, 2)
            if explicit_total_refs
            else 100.0
        )
        scope_stats[scope] = {
            "file": SCOPE_TO_FILE[scope],
            "total_items": total_extracted,
            "sub_counts": sub_counts,
            "cached_skipped": cached_skipped,
            "limit_trimmed": limit_trimmed,
            "to_sweep": len(enriched),
            "batches": scope_batch_count,
            "batch_size": bsize,
            "items_with_canon_cards": items_with_any_canon,
            "explicit_cast_refs_total": explicit_total_refs,
            "explicit_cast_refs_resolved": explicit_resolved_refs,
            "explicit_canon_hit_rate_pct": explicit_hit_rate,
            "unresolved_cast_keys": sorted(all_unresolved),
            "avg_canon_cards_per_batch": (
                round(scope_canon_cards_total / scope_batch_count, 1)
                if scope_batch_count
                else 0.0
            ),
            "est_input_tokens": scope_in_tokens,
            "est_output_tokens": scope_out_tokens,
        }

    total_in = sum(b.est_input_tokens for b in planned_batches)
    total_out = sum(b.est_output_tokens for b in planned_batches)
    total_exp_refs = sum(s["explicit_cast_refs_total"] for s in scope_stats.values())
    total_exp_res = sum(s["explicit_cast_refs_resolved"] for s in scope_stats.values())
    overall_hit_rate = (
        round(100.0 * total_exp_res / total_exp_refs, 2) if total_exp_refs else 100.0
    )
    total_payload_bytes = sum(len(b.prompt_text.encode("utf-8")) for b in planned_batches)

    cost_est = estimate_costs(model, total_in, total_out, thinking_level=thinking_level)

    plan_doc: dict[str, Any] = {
        "schema_version": 1,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "prompt_version": PROMPT_VERSION,
        "glossary_hash": glossary_hash,
        "mode": mode,
        "model": model,
        "thinking_level": thinking_level,
        "scopes": scopes,
        "changed_only": changed_only,
        "limit": limit,
        "canon_registry": canon.counts,
        "summary": {
            "total_items_extracted": sum(s["total_items"] for s in scope_stats.values()),
            "total_cached_skipped": sum(s["cached_skipped"] for s in scope_stats.values()),
            "total_items_to_sweep": sum(s["to_sweep"] for s in scope_stats.values()),
            "total_batches": len(planned_batches),
            "total_payload_bytes": total_payload_bytes,
            "explicit_cast_refs_total": total_exp_refs,
            "explicit_cast_refs_resolved": total_exp_res,
            "explicit_canon_hit_rate_pct": overall_hit_rate,
            "est_input_tokens": total_in,
            "est_visible_output_tokens": total_out,
            "est_thinking_tokens": cost_est["est_thinking_tokens"],
            "est_output_tokens": cost_est["est_billed_output_tokens"],
            "cost_estimate": cost_est,
        },
        "scopes_detail": scope_stats,
        "batches": [
            {
                "batch_id": b.batch_id,
                "scope": b.scope,
                "file": b.file,
                "item_count": len(b.item_ids),
                "item_ids": b.item_ids,
                "item_cache_keys": b.item_cache_keys,
                "item_hashes": b.item_hashes,
                "canon_card_count": len(b.canon_keys),
                "canon_keys": b.canon_keys,
                "explicit_canon_hits": b.explicit_canon_hits,
                "prose_canon_hits": b.prose_canon_hits,
                "unresolved_cast_keys": b.unresolved_cast_keys,
                "est_input_tokens": b.est_input_tokens,
                "est_output_tokens": b.est_output_tokens,
            }
            for b in planned_batches
        ],
    }
    return plan_doc, planned_batches


def print_plan_summary(plan: dict[str, Any], plan_path: Path) -> None:
    summ = plan["summary"]
    cost = summ["cost_estimate"]
    print("=== Gemini Prose & Canon QA Plan ===")
    print(
        f"Model: {plan['model']} | Mode: {plan['mode']} | "
        f"Thinking: {cost['thinking_level']} ({cost['thinking_output_multiplier']:.2f}x) | "
        f"Changed-only: {plan['changed_only']} | Limit: {plan['limit']}"
    )
    cr = plan["canon_registry"]
    print(
        f"Canon registry: {cr['people']} people + {cr['timed_arrivals']} timed arrivals + "
        f"{cr['beasts']} beasts ({cr['sects']} sects)"
    )
    print("")
    print(
        f"{'Scope':<14} {'Items':>6} {'Skip':>5} {'Sweep':>6} {'Batches':>7} "
        f"{'Canon%':>7} {'AvgCards':>8} {'EstInTok':>10}  Details"
    )
    print("-" * 92)
    for scope, st in plan["scopes_detail"].items():
        sub = ", ".join(f"{k}={v}" for k, v in (st.get("sub_counts") or {}).items())
        if st.get("unresolved_cast_keys"):
            sub += ("; " if sub else "") + f"unresolved={len(st['unresolved_cast_keys'])}"
        print(
            f"{scope:<14} {st['total_items']:>6} {st['cached_skipped']:>5} "
            f"{st['to_sweep']:>6} {st['batches']:>7} "
            f"{st['explicit_canon_hit_rate_pct']:>6.1f}% {st['avg_canon_cards_per_batch']:>8.1f} "
            f"{st['est_input_tokens']:>10,}  {sub}"
        )
    print("-" * 92)
    print(
        f"{'TOTAL':<14} {summ['total_items_extracted']:>6} {summ['total_cached_skipped']:>5} "
        f"{summ['total_items_to_sweep']:>6} {summ['total_batches']:>7} "
        f"{summ['explicit_canon_hit_rate_pct']:>6.1f}% {'':>8} {summ['est_input_tokens']:>10,}"
    )
    print("")
    print(
        f"Estimated tokens: input={summ['est_input_tokens']:,}, "
        f"visible output~={summ['est_visible_output_tokens']:,}, "
        f"est. thinking~={summ['est_thinking_tokens']:,} "
        f"(billed output~={summ['est_output_tokens']:,}; "
        f"payload={summ['total_payload_bytes'] / (1024 * 1024):.2f} MB)"
    )
    note = "" if cost["pricing_known"] else " [fallback pricing]"
    print(
        f"Estimated cost ({plan['model']}{note}):\n"
        f"  Batch (50% off): ${cost['batch_usd']:.4f} USD (~€{cost['batch_eur']:.4f} EUR)\n"
        f"  Live           : ${cost['live_usd']:.4f} USD (~€{cost['live_eur']:.4f} EUR)"
    )
    print(f"Plan written to: {plan_path}")


# ---------------------------------------------------------------------------
# Response Parsing, Deduplication, Cache Updating, Report Rendering
# ---------------------------------------------------------------------------


def _extract_json_text(raw_text: str) -> str:
    txt = (raw_text or "").strip()
    if txt.startswith("```"):
        txt = re.sub(r"^```(?:json)?\s*", "", txt)
        txt = re.sub(r"\s*```$", "", txt)
    return txt.strip()


def parse_findings_response(
    raw_text: str,
    default_file: str = "",
    batch_id: str = "",
) -> tuple[list[dict[str, Any]], str | None]:
    """Parse one model response JSON into normalized finding dicts."""
    cleaned = _extract_json_text(raw_text)
    if not cleaned:
        return [], f"Empty response text for batch {batch_id}"
    try:
        parsed = json.loads(cleaned)
    except json.JSONDecodeError as exc:
        return [], f"Invalid JSON in batch {batch_id}: {exc}"

    if isinstance(parsed, dict) and isinstance(parsed.get("findings"), list):
        raw_list = parsed["findings"]
    elif isinstance(parsed, list):
        raw_list = parsed
    else:
        return [], f"Unexpected JSON root in batch {batch_id}: expected object with 'findings' list"

    normalized: list[dict[str, Any]] = []
    for entry in raw_list:
        if not isinstance(entry, dict):
            continue
        sev = str(entry.get("severity") or "P2").strip().upper()
        if sev not in SEVERITY_RANK:
            sev = "P2"
        cat = str(entry.get("category") or "vi_en_parity").strip()
        if cat not in VALID_CATEGORIES:
            cat = "vi_en_parity"
        normalized.append(
            {
                "file": str(entry.get("file") or default_file).strip(),
                "item_id": str(entry.get("item_id") or "").strip(),
                "stage_or_choice": str(entry.get("stage_or_choice") or "").strip(),
                "severity": sev,
                "category": cat,
                "quote_vi": str(entry.get("quote_vi") or "").strip(),
                "quote_en": str(entry.get("quote_en") or "").strip(),
                "issue": str(entry.get("issue") or "").strip(),
                "suggested_fix": str(entry.get("suggested_fix") or "").strip(),
                "batch_id": batch_id,
            }
        )
    return normalized, None


def _norm_dedup_str(s: str) -> str:
    return " ".join((s or "").strip().lower().split())


def deduplicate_findings(findings: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Deduplicate findings by (file, item_id, stage_or_choice, category, quotes).

    When duplicates collide, retains the highest severity (P0 > P1 > P2) and
    longest issue/fix description.
    """
    best: dict[tuple[str, ...], dict[str, Any]] = {}
    for f in findings:
        key = (
            _norm_dedup_str(f.get("file", "")),
            _norm_dedup_str(f.get("item_id", "")),
            _norm_dedup_str(f.get("stage_or_choice", "")),
            _norm_dedup_str(f.get("category", "")),
            _norm_dedup_str(f.get("quote_vi", ""))[:120],
            _norm_dedup_str(f.get("quote_en", ""))[:120],
        )
        prev = best.get(key)
        if prev is None:
            best[key] = dict(f)
        else:
            prev_rank = SEVERITY_RANK.get(prev.get("severity", "P2"), 99)
            cur_rank = SEVERITY_RANK.get(f.get("severity", "P2"), 99)
            if cur_rank < prev_rank or (
                cur_rank == prev_rank
                and len(f.get("issue", "")) > len(prev.get("issue", ""))
            ):
                best[key] = dict(f)

    ranked = sorted(
        best.values(),
        key=lambda x: (
            SEVERITY_RANK.get(x.get("severity", "P2"), 99),
            x.get("file", ""),
            x.get("item_id", ""),
            x.get("stage_or_choice", ""),
            x.get("category", ""),
        ),
    )
    return ranked


def render_report_markdown(report: dict[str, Any]) -> str:
    """Render a crisp ranked P0 -> P1 -> P2 Markdown QA report."""
    lines: list[str] = []
    meta = report.get("meta") or {}
    summ = report.get("summary") or {}
    findings = report.get("findings") or []
    errors = report.get("errors") or []

    lines.append("# Gemini Prose & Canon QA Report")
    lines.append("")
    lines.append(f"- **Generated:** `{meta.get('generated_at', '')}`")
    lines.append(f"- **Job / Run:** `{meta.get('job_id', 'unknown')}`")
    lines.append(f"- **Model:** `{meta.get('model', 'unknown')}` (`{meta.get('mode', 'unknown')}`)")
    lines.append(
        f"- **Batches succeeded:** {summ.get('batches_succeeded', 0)} / {summ.get('batches_total', 0)}"
    )
    lines.append(
        f"- **Findings (deduplicated):** **{summ.get('total_findings', 0)}** "
        f"(raw: {summ.get('raw_findings', 0)}, duplicates removed: {summ.get('duplicates_removed', 0)})"
    )
    if errors:
        lines.append(f"- **Batch/Parse Errors:** {len(errors)} (see Errors section)")
    lines.append("")

    # Summary by severity
    by_sev = summ.get("by_severity") or {}
    lines.append("## Summary by Severity")
    lines.append("")
    lines.append("| Severity | Count |")
    lines.append("|---|---:|")
    for sev in VALID_SEVERITIES:
        lines.append(f"| **{sev}** | {by_sev.get(sev, 0)} |")
    lines.append("")

    # Summary by category
    by_cat = summ.get("by_category") or {}
    lines.append("## Summary by Category")
    lines.append("")
    lines.append("| Category | P0 | P1 | P2 | Total |")
    lines.append("|---|---:|---:|---:|---:|")
    for cat in VALID_CATEGORIES:
        cinfo = by_cat.get(cat) or {}
        tot = cinfo.get("total", 0)
        if tot == 0 and summ.get("total_findings", 0) > 0:
            lines.append(f"| `{cat}` | 0 | 0 | 0 | 0 |")
        else:
            lines.append(
                f"| `{cat}` | {cinfo.get('P0', 0)} | {cinfo.get('P1', 0)} | "
                f"{cinfo.get('P2', 0)} | {tot} |"
            )
    lines.append("")

    # Summary by scope / file
    by_file = summ.get("by_file") or {}
    if by_file:
        lines.append("## Summary by File / Scope")
        lines.append("")
        lines.append("| File | P0 | P1 | P2 | Total |")
        lines.append("|---|---:|---:|---:|---:|")
        for fname in sorted(by_file.keys()):
            finfo = by_file[fname]
            lines.append(
                f"| `{fname}` | {finfo.get('P0', 0)} | {finfo.get('P1', 0)} | "
                f"{finfo.get('P2', 0)} | {finfo.get('total', 0)} |"
            )
        lines.append("")

    if errors:
        lines.append("## Batch / Parse Errors")
        lines.append("")
        for err in errors:
            lines.append(f"- `{err.get('batch_id', '?')}`: {err.get('error', '')}")
        lines.append("")

    sev_titles = {
        "P0": "P0 — Critical (Canon, Broken Tokens, Gate/Reward Lies)",
        "P1": "P1 — Major (VI/EN Parity, Glossary/Retired Terms)",
        "P2": "P2 — Minor (Repetition, Polish)",
    }
    for sev in VALID_SEVERITIES:
        sev_items = [f for f in findings if f.get("severity") == sev]
        lines.append(f"## {sev_titles[sev]} ({len(sev_items)})")
        lines.append("")
        if not sev_items:
            lines.append("_None._")
            lines.append("")
            continue
        for idx, f in enumerate(sev_items, 1):
            loc = f"`{f.get('file', '')}` · `{f.get('item_id', '')}`"
            if f.get("stage_or_choice"):
                loc += f" · `{f['stage_or_choice']}`"
            lines.append(f"### {sev}-{idx:03d} [{f.get('category', '')}] — {loc}")
            lines.append("")
            if f.get("quote_vi"):
                lines.append(f"- **VI:** `{f['quote_vi']}`")
            if f.get("quote_en"):
                lines.append(f"- **EN:** `{f['quote_en']}`")
            lines.append(f"- **Issue:** {f.get('issue', '')}")
            lines.append(f"- **Suggested fix:** {f.get('suggested_fix', '')}")
            lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def finalize_report_and_cache(
    out_dir: Path,
    job_id: str,
    model: str,
    mode: str,
    batch_results: list[dict[str, Any]],
    batch_manifest: dict[str, dict[str, Any]],
    usage_totals: dict[str, int] | None = None,
) -> tuple[dict[str, Any], Path, Path]:
    """Parse batch_results, deduplicate, update cache.json, and write report.{json,md}.

    Each element of `batch_results` has:
      {"batch_id": str, "text": str | None, "error": str | None, "file": str (optional)}
    """
    raw_findings: list[dict[str, Any]] = []
    errors: list[dict[str, Any]] = []
    succeeded_batches = 0

    cache = load_cache(out_dir)
    cache_items: dict[str, Any] = cache.setdefault("items", {})
    now_iso = datetime.now(timezone.utc).isoformat()

    for res in batch_results:
        bid = str(res.get("batch_id") or "")
        meta = batch_manifest.get(bid) or {}
        default_file = str(res.get("file") or meta.get("file") or "")
        if res.get("error"):
            errors.append({"batch_id": bid, "error": str(res["error"])})
            continue
        parsed, err = parse_findings_response(
            str(res.get("text") or ""),
            default_file=default_file,
            batch_id=bid,
        )
        if err:
            errors.append({"batch_id": bid, "error": err})
            continue

        succeeded_batches += 1
        raw_findings.extend(parsed)

        # Group findings by item_id to record per-item cache entries
        by_item_id: dict[str, list[dict[str, Any]]] = {}
        for f in parsed:
            by_item_id.setdefault(f.get("item_id", ""), []).append(f)

        scope = meta.get("scope") or ""
        item_hashes = meta.get("item_hashes") or {}
        for ckey, h in item_hashes.items():
            iid = ckey.split(":", 1)[1] if ":" in ckey else ckey
            cache_items[ckey] = {
                "hash": h,
                "scope": scope,
                "item_id": iid,
                "checked_at": now_iso,
                "model": model,
                "job_id": job_id,
                "findings": by_item_id.get(iid, []),
            }

    deduped = deduplicate_findings(raw_findings)

    by_sev = {s: 0 for s in VALID_SEVERITIES}
    by_cat: dict[str, dict[str, int]] = {
        c: {"P0": 0, "P1": 0, "P2": 0, "total": 0} for c in VALID_CATEGORIES
    }
    by_file: dict[str, dict[str, int]] = {}

    for f in deduped:
        s = f["severity"]
        c = f["category"]
        fn = f["file"] or "unknown"
        by_sev[s] = by_sev.get(s, 0) + 1
        by_cat.setdefault(c, {"P0": 0, "P1": 0, "P2": 0, "total": 0})
        by_cat[c][s] += 1
        by_cat[c]["total"] += 1
        by_file.setdefault(fn, {"P0": 0, "P1": 0, "P2": 0, "total": 0})
        by_file[fn][s] += 1
        by_file[fn]["total"] += 1

    report: dict[str, Any] = {
        "schema_version": 1,
        "meta": {
            "generated_at": now_iso,
            "job_id": job_id,
            "model": model,
            "mode": mode,
            "prompt_version": PROMPT_VERSION,
        },
        "summary": {
            "batches_total": len(batch_results),
            "batches_succeeded": succeeded_batches,
            "batches_failed": len(errors),
            "raw_findings": len(raw_findings),
            "total_findings": len(deduped),
            "duplicates_removed": len(raw_findings) - len(deduped),
            "by_severity": by_sev,
            "by_category": by_cat,
            "by_file": by_file,
            "usage": usage_totals or {},
        },
        "errors": errors,
        "findings": deduped,
    }

    save_cache(out_dir, cache)
    report_json_path = out_dir / "report.json"
    report_md_path = out_dir / "report.md"
    write_json(report_json_path, report)
    report_md_path.write_text(render_report_markdown(report), encoding="utf-8")
    return report, report_json_path, report_md_path


# ---------------------------------------------------------------------------
# Gemini API Execution (Batch + Live + Status + Collect)
# ---------------------------------------------------------------------------


def _make_client() -> Any:
    api_key, source = resolve_api_key()
    genai, _ = _import_genai()
    print(f"Resolved Gemini API key from {source}")
    return genai.Client(api_key=api_key)


def _extract_response_text(resp: Any) -> str:
    """Safely extract text from GenerateContentResponse or raw JSON dict."""
    if resp is None:
        return ""
    if isinstance(resp, dict):
        cands = resp.get("candidates") or []
        if cands and isinstance(cands[0], dict):
            parts = ((cands[0].get("content") or {}).get("parts")) or []
            return "".join(
                p.get("text", "")
                for p in parts
                if isinstance(p, dict) and p.get("text") and not p.get("thought")
            )
        return ""
    try:
        if getattr(resp, "text", None):
            return str(resp.text)
    except Exception:
        pass
    cands = getattr(resp, "candidates", None) or []
    if cands:
        content = getattr(cands[0], "content", None)
        parts = getattr(content, "parts", None) or []
        return "".join(
            str(getattr(p, "text", "") or "")
            for p in parts
            if not getattr(p, "thought", False)
        )
    return ""


def _extract_usage(resp: Any, totals: dict[str, int]) -> None:
    if resp is None:
        return
    if isinstance(resp, dict):
        um = resp.get("usageMetadata") or resp.get("usage_metadata") or {}
        totals["prompt_tokens"] = totals.get("prompt_tokens", 0) + int(
            um.get("promptTokenCount") or um.get("prompt_token_count") or 0
        )
        totals["candidates_tokens"] = totals.get("candidates_tokens", 0) + int(
            um.get("candidatesTokenCount") or um.get("candidates_token_count") or 0
        )
        thoughts = int(um.get("thoughtsTokenCount") or um.get("thoughts_token_count") or 0)
        if thoughts:
            totals["thoughts_tokens"] = totals.get("thoughts_tokens", 0) + thoughts
        return
    um = getattr(resp, "usage_metadata", None)
    if um is not None:
        totals["prompt_tokens"] = totals.get("prompt_tokens", 0) + int(
            getattr(um, "prompt_token_count", 0) or 0
        )
        totals["candidates_tokens"] = totals.get("candidates_tokens", 0) + int(
            getattr(um, "candidates_token_count", 0) or 0
        )
        thoughts = int(getattr(um, "thoughts_token_count", 0) or 0)
        if thoughts:
            totals["thoughts_tokens"] = totals.get("thoughts_tokens", 0) + thoughts


def _safe_job_filename(job_name: str) -> str:
    return re.sub(r"[^A-Za-z0-9._-]+", "_", job_name.strip())


def _build_generate_content_config(
    types: Any,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> Any:
    """Build a google-genai GenerateContentConfig with explicit ThinkingConfig."""
    level_enum = types.ThinkingLevel[thinking_level.strip().upper()]
    return types.GenerateContentConfig(
        system_instruction=SYSTEM_INSTRUCTION,
        temperature=0.0,
        max_output_tokens=MAX_OUTPUT_TOKENS,
        response_mime_type="application/json",
        response_schema=FINDINGS_RESPONSE_SCHEMA,
        thinking_config=types.ThinkingConfig(thinking_level=level_enum),
    )


def serialize_batch_request_line(
    batch: PlannedBatch,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
    api_client: Any = None,
) -> dict[str, Any]:
    """Serialize one PlannedBatch to Gemini Batch JSONL wire format via google-genai."""
    _, types = _import_genai()
    from google.genai import _common, batches as bmod

    gen_config = _build_generate_content_config(types, thinking_level)
    req = types.InlinedRequest(
        contents=batch.prompt_text,
        metadata={"batch_id": batch.batch_id},
        config=gen_config,
    )
    wire = bmod._InlinedRequest_to_mldev(api_client, req)
    wire = _common.encode_unserializable_types(_common.convert_to_dict(wire))
    gen_cfg = wire.get("request", {}).get("generationConfig")
    if isinstance(gen_cfg, dict) and isinstance(gen_cfg.get("thinkingConfig"), dict):
        tc = gen_cfg["thinkingConfig"]
        if "thinking_level" in tc and "thinkingLevel" not in tc:
            tc["thinkingLevel"] = tc.pop("thinking_level")
    return {"key": batch.batch_id, "request": wire["request"]}


def submit_batch_job(
    plan: dict[str, Any],
    batches: list[PlannedBatch],
    out_dir: Path,
    transport: str,
    display_name: str | None,
) -> dict[str, Any]:
    _, types = _import_genai()
    client = _make_client()

    model = plan["model"]
    thinking_level = str(plan.get("thinking_level") or DEFAULT_THINKING_LEVEL)
    gen_config = _build_generate_content_config(types, thinking_level)

    payload_bytes = plan["summary"]["total_payload_bytes"]
    use_file = transport == "file" or (
        transport == "auto" and payload_bytes > INLINE_BATCH_MAX_BYTES
    )

    job_display = display_name or f"ttd-prose-qa-{datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S')}"
    batch_config = types.CreateBatchJobConfig(display_name=job_display)

    if use_file:
        jsonl_path = out_dir / "batch_requests.jsonl"
        jsonl_path.parent.mkdir(parents=True, exist_ok=True)
        with jsonl_path.open("w", encoding="utf-8") as fh:
            for b in batches:
                line = serialize_batch_request_line(
                    b,
                    thinking_level=thinking_level,
                    api_client=client._api_client,
                )
                fh.write(json.dumps(line, ensure_ascii=False) + "\n")

        print(f"Uploading batch JSONL ({jsonl_path})...")
        uploaded = client.files.upload(
            file=str(jsonl_path),
            config=types.UploadFileConfig(
                display_name=job_display,
                mime_type="jsonl",
            ),
        )
        print(f"Uploaded file: {uploaded.name}. Creating batch job...")
        job = client.batches.create(
            model=model,
            src=uploaded.name,
            config=batch_config,
        )
        transport_used = f"file:{uploaded.name}"
    else:
        inlined_requests = [
            types.InlinedRequest(
                contents=b.prompt_text,
                metadata={"batch_id": b.batch_id},
                config=gen_config,
            )
            for b in batches
        ]
        print(f"Submitting {len(inlined_requests)} inlined batch requests to {model}...")
        job = client.batches.create(
            model=model,
            src=inlined_requests,
            config=batch_config,
        )
        transport_used = "inline"

    job_name = str(getattr(job, "name", "") or "")
    job_state = str(getattr(job, "state", "") or "")

    manifest = {
        "job_name": job_name,
        "display_name": job_display,
        "state": job_state,
        "model": model,
        "thinking_level": thinking_level,
        "mode": "batch",
        "transport": transport_used,
        "submitted_at": datetime.now(timezone.utc).isoformat(),
        "prompt_version": PROMPT_VERSION,
        "batch_order": [b.batch_id for b in batches],
        "batches": {
            b.batch_id: {
                "batch_id": b.batch_id,
                "scope": b.scope,
                "file": b.file,
                "item_ids": b.item_ids,
                "item_cache_keys": b.item_cache_keys,
                "item_hashes": b.item_hashes,
            }
            for b in batches
        },
    }
    write_json(out_dir / "latest_job.json", manifest)
    if job_name:
        write_json(out_dir / "jobs" / f"{_safe_job_filename(job_name)}.json", manifest)

    print("")
    print(f"Batch job submitted: {job_name}")
    print(f"State: {job_state}")
    print(f"Next:  python -I tools/qa/gemini_prose_qa.py status --job {job_name}")
    print(f"Then:  python -I tools/qa/gemini_prose_qa.py collect --job {job_name} --out {out_dir}")
    return manifest


def run_live_sweep(
    plan: dict[str, Any],
    batches: list[PlannedBatch],
    out_dir: Path,
) -> dict[str, Any]:
    _, types = _import_genai()
    client = _make_client()

    model = plan["model"]
    thinking_level = str(plan.get("thinking_level") or DEFAULT_THINKING_LEVEL)
    gen_config = _build_generate_content_config(types, thinking_level)

    batch_manifest = {
        b.batch_id: {
            "batch_id": b.batch_id,
            "scope": b.scope,
            "file": b.file,
            "item_ids": b.item_ids,
            "item_cache_keys": b.item_cache_keys,
            "item_hashes": b.item_hashes,
        }
        for b in batches
    }

    results: list[dict[str, Any]] = []
    usage_totals: dict[str, int] = {"prompt_tokens": 0, "candidates_tokens": 0}
    run_id = f"live-{datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S')}"

    for idx, b in enumerate(batches, 1):
        print(f"[{idx}/{len(batches)}] Live sweep {b.batch_id} ({len(b.item_ids)} items)...")
        try:
            resp = client.models.generate_content(
                model=model,
                contents=b.prompt_text,
                config=gen_config,
            )
            _extract_usage(resp, usage_totals)
            text = _extract_response_text(resp)
            results.append({"batch_id": b.batch_id, "file": b.file, "text": text, "error": None})
        except Exception as exc:
            results.append({"batch_id": b.batch_id, "file": b.file, "text": None, "error": str(exc)})
            print(f"  ERROR on {b.batch_id}: {exc}", file=sys.stderr)
        if idx < len(batches):
            time.sleep(0.2)

    write_json(out_dir / "live_responses.json", {"run_id": run_id, "results": results})
    report, rj, rm = finalize_report_and_cache(
        out_dir=out_dir,
        job_id=run_id,
        model=model,
        mode="live",
        batch_results=results,
        batch_manifest=batch_manifest,
        usage_totals=usage_totals,
    )
    print("")
    print(
        f"Live sweep complete: {report['summary']['total_findings']} findings "
        f"(P0={report['summary']['by_severity']['P0']}, "
        f"P1={report['summary']['by_severity']['P1']}, "
        f"P2={report['summary']['by_severity']['P2']})"
    )
    print(f"Report JSON: {rj}")
    print(f"Report MD  : {rm}")
    return report


def _resolve_job_name(job_arg: str, out_dir: Path) -> str:
    if job_arg.strip().lower() == "latest":
        latest = out_dir / "latest_job.json"
        if not latest.exists():
            raise FileNotFoundError(f"No latest_job.json found under {out_dir}")
        data = read_json(latest)
        name = str(data.get("job_name") or "").strip()
        if not name:
            raise ValueError(f"{latest} is missing job_name")
        return name
    return job_arg.strip()


def _load_job_manifest(job_name: str, out_dir: Path) -> dict[str, Any]:
    candidates = [
        out_dir / "jobs" / f"{_safe_job_filename(job_name)}.json",
        out_dir / "latest_job.json",
    ]
    for p in candidates:
        if p.exists():
            data = read_json(p)
            if data.get("job_name") == job_name or p.name == "latest_job.json":
                return data
    plan_path = out_dir / "plan.json"
    if plan_path.exists():
        plan = read_json(plan_path)
        batches_map = {b["batch_id"]: b for b in plan.get("batches") or []}
        return {
            "job_name": job_name,
            "model": plan.get("model", DEFAULT_MODEL),
            "mode": "batch",
            "batch_order": [b["batch_id"] for b in plan.get("batches") or []],
            "batches": batches_map,
        }
    return {"job_name": job_name, "model": DEFAULT_MODEL, "mode": "batch", "batch_order": [], "batches": {}}


def cmd_status(args: argparse.Namespace) -> int:
    out_dir = Path(args.out)
    job_name = _resolve_job_name(args.job, out_dir)
    client = _make_client()
    job = client.batches.get(name=job_name)

    print(f"Job:         {getattr(job, 'name', job_name)}")
    print(f"Display:     {getattr(job, 'display_name', '')}")
    print(f"Model:       {getattr(job, 'model', '')}")
    print(f"State:       {getattr(job, 'state', '')}")
    print(f"Created:     {getattr(job, 'create_time', '')}")
    print(f"Updated:     {getattr(job, 'update_time', '')}")
    if getattr(job, "completion_stats", None):
        print(f"Stats:       {job.completion_stats}")
    if getattr(job, "error", None):
        print(f"Error:       {job.error}")
    dest = getattr(job, "dest", None)
    if dest is not None:
        if getattr(dest, "file_name", None):
            print(f"Output file: {dest.file_name}")
        if getattr(dest, "inlined_responses", None) is not None:
            print(f"Inlined out: {len(dest.inlined_responses)} responses")
    return 0


def cmd_collect(args: argparse.Namespace) -> int:
    out_dir = Path(args.out)
    if args.from_file:
        src_path = Path(args.from_file)
        raw = read_json(src_path)
        job_id = str(raw.get("job_id") or args.job or src_path.stem)
        manifest = _load_job_manifest(job_id, out_dir)
        batch_manifest = manifest.get("batches") or {}
        results = raw.get("results") or []
        report, rj, rm = finalize_report_and_cache(
            out_dir=out_dir,
            job_id=job_id,
            model=str(raw.get("model") or manifest.get("model") or DEFAULT_MODEL),
            mode=str(raw.get("mode") or "offline-collect"),
            batch_results=results,
            batch_manifest=batch_manifest,
            usage_totals=raw.get("usage") or {},
        )
        print(
            f"Collected (offline): {report['summary']['total_findings']} findings "
            f"(P0={report['summary']['by_severity']['P0']}, "
            f"P1={report['summary']['by_severity']['P1']}, "
            f"P2={report['summary']['by_severity']['P2']})"
        )
        print(f"Report JSON: {rj}")
        print(f"Report MD  : {rm}")
        return 0

    if not args.job:
        print("ERROR: --job is required (or pass --from-file for offline collection).", file=sys.stderr)
        return 2

    job_name = _resolve_job_name(args.job, out_dir)
    manifest = _load_job_manifest(job_name, out_dir)
    batch_order: list[str] = manifest.get("batch_order") or []
    batch_manifest: dict[str, dict[str, Any]] = manifest.get("batches") or {}

    client = _make_client()
    job = client.batches.get(name=job_name)
    state_str = str(getattr(job, "state", "") or "")
    print(f"Job {job_name} state: {state_str}")
    if not any(ok in state_str for ok in ("SUCCEEDED", "PARTIALLY_SUCCEEDED")):
        print("Job has not finished yet. Re-run `collect` once state is JOB_STATE_SUCCEEDED.", file=sys.stderr)
        return 1

    results: list[dict[str, Any]] = []
    usage_totals: dict[str, int] = {"prompt_tokens": 0, "candidates_tokens": 0}
    dest = getattr(job, "dest", None)

    if dest is not None and getattr(dest, "inlined_responses", None):
        for idx, item in enumerate(dest.inlined_responses):
            meta = getattr(item, "metadata", None) or {}
            bid = (
                meta.get("batch_id")
                if isinstance(meta, dict)
                else None
            ) or (batch_order[idx] if idx < len(batch_order) else f"batch_{idx + 1:03d}")
            err = getattr(item, "error", None)
            if err:
                results.append({"batch_id": bid, "text": None, "error": str(err)})
                continue
            resp = getattr(item, "response", None)
            _extract_usage(resp, usage_totals)
            results.append({"batch_id": bid, "text": _extract_response_text(resp), "error": None})
    elif dest is not None and getattr(dest, "file_name", None):
        raw_bytes = client.files.download(file=dest.file_name)
        raw_text = raw_bytes.decode("utf-8", errors="replace") if isinstance(raw_bytes, (bytes, bytearray)) else str(raw_bytes)
        raw_jsonl_path = out_dir / f"raw_{_safe_job_filename(job_name)}.jsonl"
        raw_jsonl_path.parent.mkdir(parents=True, exist_ok=True)
        raw_jsonl_path.write_text(raw_text, encoding="utf-8")
        for idx, line in enumerate(raw_text.splitlines()):
            line = line.strip()
            if not line:
                continue
            rec = json.loads(line)
            bid = str(rec.get("key") or (batch_order[idx] if idx < len(batch_order) else f"batch_{idx + 1:03d}"))
            if rec.get("error"):
                results.append({"batch_id": bid, "text": None, "error": str(rec["error"])})
                continue
            resp = rec.get("response")
            _extract_usage(resp, usage_totals)
            results.append({"batch_id": bid, "text": _extract_response_text(resp), "error": None})
    else:
        print("ERROR: Completed batch job contained neither inlined_responses nor file_name.", file=sys.stderr)
        return 1

    model = str(getattr(job, "model", "") or manifest.get("model") or DEFAULT_MODEL)
    report, rj, rm = finalize_report_and_cache(
        out_dir=out_dir,
        job_id=job_name,
        model=model,
        mode="batch",
        batch_results=results,
        batch_manifest=batch_manifest,
        usage_totals=usage_totals,
    )
    print(
        f"Collected {report['summary']['batches_succeeded']}/{report['summary']['batches_total']} batches: "
        f"{report['summary']['total_findings']} findings "
        f"(P0={report['summary']['by_severity']['P0']}, "
        f"P1={report['summary']['by_severity']['P1']}, "
        f"P2={report['summary']['by_severity']['P2']})"
    )
    print(f"Report JSON: {rj}")
    print(f"Report MD  : {rm}")
    return 0


def cmd_plan_or_run(args: argparse.Namespace, is_run: bool) -> int:
    repo_root = Path(args.repo_root).resolve()
    out_dir = Path(args.out)
    scopes = parse_scopes(args.scope)
    plan, batches = build_plan(
        repo_root=repo_root,
        scopes=scopes,
        mode=args.mode,
        model=args.model,
        changed_only=args.changed_only,
        limit=args.limit,
        batch_size_override=args.batch_size,
        out_dir=out_dir,
        thinking_level=args.thinking_level,
    )
    plan_path = out_dir / "plan.json"
    write_json(plan_path, plan)
    print_plan_summary(plan, plan_path)

    confirm = bool(getattr(args, "confirm_spend", False))
    if not is_run or not confirm:
        print("")
        print("DRY RUN COMPLETE — 0 API calls made.")
        if is_run:
            print("Pass --confirm-spend to execute this sweep against the Gemini API.")
        return 0

    if not batches:
        print("")
        print("Nothing to sweep (0 batches after --changed-only / --limit filtering). 0 API calls made.")
        return 0

    cost = plan["summary"]["cost_estimate"]
    est_usd = cost["batch_usd"] if args.mode == "batch" else cost["live_usd"]
    if est_usd > args.max_usd:
        print(
            f"ERROR: Estimated {args.mode} spend (${est_usd:.4f} USD) exceeds --max-usd (${args.max_usd:.2f}). "
            "Aborting with 0 API calls.",
            file=sys.stderr,
        )
        return 2

    if args.mode == "batch":
        submit_batch_job(
            plan=plan,
            batches=batches,
            out_dir=out_dir,
            transport=args.batch_transport,
            display_name=args.display_name,
        )
    else:
        run_live_sweep(plan=plan, batches=batches, out_dir=out_dir)
    return 0


# ---------------------------------------------------------------------------
# CLI Argument Parser
# ---------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="gemini_prose_qa.py",
        description="Deterministic, cost-guarded Gemini Batch/Live prose & canon QA sweeper for Ten Thousand Daos.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    def _add_common_plan_args(p: argparse.ArgumentParser) -> None:
        p.add_argument(
            "--scope",
            default="all",
            help="Scope(s): stories|hooks|dialogue|world_events|cast_life|quests|all (comma-separated allowed; default: all).",
        )
        p.add_argument(
            "--mode",
            choices=("batch", "live"),
            default="batch",
            help="Execution mode: batch (50%% off Batch API, default) or live (immediate sequential calls).",
        )
        p.add_argument(
            "--model",
            default=DEFAULT_MODEL,
            help=f"Gemini model ID (default: {DEFAULT_MODEL}; e.g. gemini-3.8-flash).",
        )
        p.add_argument(
            "--thinking-level",
            choices=VALID_THINKING_LEVELS,
            default=DEFAULT_THINKING_LEVEL,
            help=f"Gemini thinking level controlling thought tokens (default: {DEFAULT_THINKING_LEVEL}).",
        )
        p.add_argument(
            "--changed-only",
            action="store_true",
            help="Skip items whose SHA-256 hash matches <out>/cache.json.",
        )
        p.add_argument(
            "--limit",
            type=int,
            default=None,
            help="Optional cap on total narrative items to include across selected scope(s).",
        )
        p.add_argument(
            "--batch-size",
            type=int,
            default=None,
            help="Optional override for items per batch.",
        )
        p.add_argument(
            "--out",
            default=DEFAULT_OUT_DIR,
            help=f"Output directory for plan.json, cache.json, report.json, report.md (default: {DEFAULT_OUT_DIR}).",
        )
        p.add_argument(
            "--repo-root",
            default=str(default_repo_root()),
            help="Repository root directory (default: auto-detected).",
        )

    p_plan = sub.add_parser("plan", help="Dry-run plan: extract corpus, inject canon cards, write plan.json (0 API calls).")
    _add_common_plan_args(p_plan)

    p_run = sub.add_parser("run", help="Plan and (with --confirm-spend) submit Batch API job or execute Live sweep.")
    _add_common_plan_args(p_run)
    p_run.add_argument(
        "--confirm-spend",
        action="store_true",
        help="REQUIRED before making any Gemini API call. Without this flag, exits 0 after writing plan.json.",
    )
    p_run.add_argument(
        "--max-usd",
        type=float,
        default=DEFAULT_MAX_USD,
        help=f"Cost guardrail: abort if estimated USD cost exceeds this threshold (default: ${DEFAULT_MAX_USD:.2f}).",
    )
    p_run.add_argument(
        "--batch-transport",
        choices=("auto", "inline", "file"),
        default=DEFAULT_BATCH_TRANSPORT,
        help="Batch request transport: file (JSONL upload, default), auto (inline <=15MB else JSONL upload), or inline.",
    )
    p_run.add_argument(
        "--display-name",
        default=None,
        help="Optional display name for Batch API jobs.",
    )

    p_status = sub.add_parser("status", help="Check Gemini Batch API job status.")
    p_status.add_argument("--job", required=True, help="Batch job name (e.g. batches/...) or 'latest'.")
    p_status.add_argument("--out", default=DEFAULT_OUT_DIR, help=f"Output directory (default: {DEFAULT_OUT_DIR}).")

    p_collect = sub.add_parser("collect", help="Collect finished Batch API job, update cache.json, and write report.{json,md}.")
    p_collect.add_argument("--job", default="", help="Batch job name (e.g. batches/...) or 'latest'.")
    p_collect.add_argument("--out", default=DEFAULT_OUT_DIR, help=f"Output directory (default: {DEFAULT_OUT_DIR}).")
    p_collect.add_argument(
        "--from-file",
        default=None,
        help="Offline collection from a local JSON file of batch responses (for testing/replay, 0 API calls).",
    )

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.command == "plan":
        return cmd_plan_or_run(args, is_run=False)
    if args.command == "run":
        return cmd_plan_or_run(args, is_run=True)
    if args.command == "status":
        return cmd_status(args)
    if args.command == "collect":
        return cmd_collect(args)
    parser.error(f"Unknown command: {args.command}")
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
