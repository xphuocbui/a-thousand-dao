#!/usr/bin/env python3
"""Strict schema validator & incremental multi-wave compiler for v2 Deep Expressive Build Reviews.

Enforces disjoint per-advisor per-wave staging files, exact wave build coverage,
strict half-point scoring matching VERDICT_BANDS, minimum prose depth (no stubs),
creative wishlist diversity (>=2 of 3 categories per build), and incremental
compilation across all completed waves into:
  1. ``design/builds/cast-reviews/v2/compiled_reviews.json``
  2. ``design/builds/cast-reviews/v2/RANKING.md``
  3. ``design/builds/cast-reviews/v2/NEW-CONTENT-WISHLIST.md``
  4. ``design/builds/cast-reviews/v2/reports/<cast_id>.md`` (one per compiled build)

Disjoint Staging Contract:
  - ``staging/<advisor>_<wave_id>.json`` for advisor in
    ``("lore-advisor", "game-master", "poe-vet", "sts-vet", "autobattler-vet")``
  - Optional ``staging/synthesis_<wave_id>.json`` (bilingual EN/VI synthesis + disagreement + actions)

Usage:
  python -I tools/design/world/validate_build_reviews_v2.py --check-advisor poe-vet --wave w01
  python -I tools/design/world/validate_build_reviews_v2.py --check-wave w01
  python -I tools/design/world/validate_build_reviews_v2.py --check-synthesis w01
  python -I tools/design/world/validate_build_reviews_v2.py --status
  python -I tools/design/world/validate_build_reviews_v2.py --compile
"""

from __future__ import annotations

import argparse
import json
import math
import re
import statistics
import sys
from collections import Counter
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_BASE_DIR = REPO_ROOT / "design" / "builds" / "cast-reviews" / "v2"

ADVISOR_IDS: tuple[str, ...] = (
    "lore-advisor",
    "game-master",
    "poe-vet",
    "sts-vet",
    "autobattler-vet",
)

ADVISOR_LABELS: dict[str, tuple[str, str]] = {
    "lore-advisor": ("Lore", "Lore & Xianxia Advisor"),
    "game-master": ("GM", "Game Master / System Architect"),
    "poe-vet": ("PoE", "Path of Exile Veteran"),
    "sts-vet": ("StS", "Slay the Spire Veteran"),
    "autobattler-vet": ("AB", "Autobattler Meta Veteran"),
}

VALID_VERDICTS: tuple[str, ...] = (
    "masterpiece",
    "strong",
    "solid",
    "flawed",
    "broken",
)

VERDICT_BANDS: dict[str, tuple[float, float]] = {
    "masterpiece": (8.5, 10.0),
    "strong": (7.0, 9.0),
    "solid": (5.5, 7.5),
    "flawed": (3.5, 6.0),
    "broken": (1.0, 4.5),
}

VERDICT_ORDER: dict[str, int] = {v: i for i, v in enumerate(VALID_VERDICTS)}

REQUIRED_TOP_KEYS: frozenset[str] = frozenset({"schema_version", "advisor", "wave", "reviews"})

REQUIRED_REVIEW_KEYS: frozenset[str] = frozenset(
    {"score", "verdict", "deep_dive", "how_to_improve", "wishlist_additions", "highlights"}
)

WISHLIST_CATEGORIES: tuple[tuple[str, str], ...] = (
    ("new_arts_or_wards", "New Combat Arts, Wards & Reserve Arts"),
    ("new_items_or_sets", "New Named Artifacts, Relics & Artifact Sets"),
    ("new_effects_or_systems", "New Combat Effects, Keystones, Statuses & Game Systems"),
)
WISHLIST_CATEGORY_KEYS: frozenset[str] = frozenset(k for k, _ in WISHLIST_CATEGORIES)

HIGHLIGHT_KEYS: frozenset[str] = frozenset({"best_thing", "biggest_gap"})

MIN_DEEP_DIVE_WORDS: int = 80
MIN_HOW_TO_IMPROVE_WORDS: int = 30
MIN_WISHLIST_NON_EMPTY_CATS: int = 2
MAX_WISHLIST_ITEMS_PER_CAT: int = 4
MIN_WISHLIST_ITEM_CHARS: int = 15
MIN_HIGHLIGHT_CHARS: int = 15

GRADE_THRESHOLDS: tuple[tuple[str, float], ...] = (
    ("S", 8.8),
    ("A", 7.8),
    ("B", 6.6),
    ("C", 5.2),
    ("D", 0.0),
)

PLACEHOLDER_PATTERNS: tuple[re.Pattern[str], ...] = (
    re.compile(r"\b(?:TODO|TBD|FIXME|XXX|PLACEHOLDER)\b", re.IGNORECASE),
    re.compile(r"\blorem\s+ipsum\b", re.IGNORECASE),
    re.compile(r"^\s*(?:n/?a|none|tbd|todo|\.{3,}|-+)\s*$", re.IGNORECASE),
    re.compile(r"<(?:fill|insert|add|todo)[^>]*>", re.IGNORECASE),
    re.compile(r"\[(?:fill|insert|todo|tbd)[^\]]*\]", re.IGNORECASE),
)


def _load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def staging_path_for(base_dir: Path, advisor: str, wave_id: str) -> Path:
    return base_dir / "staging" / f"{advisor}_{wave_id}.json"


def synthesis_path_for(base_dir: Path, wave_id: str) -> Path:
    return base_dir / "staging" / f"synthesis_{wave_id}.json"


def _has_placeholder(text: str) -> bool:
    for pat in PLACEHOLDER_PATTERNS:
        if pat.search(text):
            return True
    return False


def _word_count(text: str) -> int:
    return len(text.split())


def _validate_string(value: Any, field_label: str, min_len: int, errors: list[str]) -> str:
    if not isinstance(value, str):
        errors.append(f"{field_label}: expected string, got {type(value).__name__}")
        return ""
    stripped = value.strip()
    if len(stripped) < min_len:
        errors.append(f"{field_label}: too short ({len(stripped)} chars, minimum {min_len})")
    elif _has_placeholder(stripped):
        errors.append(f"{field_label}: contains placeholder/TODO marker ({stripped[:60]!r})")
    return stripped


def _validate_prose(value: Any, field_label: str, min_words: int, errors: list[str]) -> tuple[str, int]:
    if not isinstance(value, str):
        errors.append(f"{field_label}: expected string, got {type(value).__name__}")
        return "", 0
    stripped = value.strip()
    wc = _word_count(stripped)
    if wc < min_words:
        errors.append(f"{field_label}: too short ({wc} words, minimum {min_words} words)")
    elif _has_placeholder(stripped):
        errors.append(f"{field_label}: contains placeholder/TODO marker ({stripped[:60]!r})")
    return stripped, wc


def _validate_string_list(
    value: Any,
    field_label: str,
    min_items: int,
    max_items: int,
    min_len: int,
    errors: list[str],
) -> list[str]:
    if not isinstance(value, list):
        errors.append(f"{field_label}: expected list of strings, got {type(value).__name__}")
        return []
    if not (min_items <= len(value) <= max_items):
        errors.append(f"{field_label}: expected {min_items}..{max_items} items, got {len(value)}")
    cleaned: list[str] = []
    for idx, item in enumerate(value):
        s = _validate_string(item, f"{field_label}[{idx}]", min_len, errors)
        cleaned.append(s)
    return cleaned


def load_manifest(base_dir: Path) -> dict[str, Any]:
    manifest_path = base_dir / "packets" / "manifest.json"
    if not manifest_path.exists():
        raise FileNotFoundError(
            f"Missing v2 manifest: {manifest_path}. Run "
            "export_build_review_packets.py --v2 --scope handcrafted --wave-size 15 first."
        )
    data = _load_json(manifest_path)
    if data.get("schema_version") != 2 or not isinstance(data.get("waves"), list):
        raise ValueError(f"Invalid v2 manifest format at {manifest_path}")
    return data


def _waves_by_id(manifest: dict[str, Any]) -> dict[str, dict[str, Any]]:
    return {str(w["id"]): w for w in manifest["waves"]}


def validate_advisor_wave(
    base_dir: Path,
    manifest: dict[str, Any],
    advisor: str,
    wave_id: str,
) -> dict[str, Any]:
    """Strictly validate one advisor's v2 wave staging file."""
    errors: list[str] = []
    warnings: list[str] = []

    if advisor not in ADVISOR_IDS:
        errors.append(f"Unknown advisor '{advisor}'. Expected one of {ADVISOR_IDS}.")
        return {
            "ok": False,
            "present": False,
            "advisor": advisor,
            "wave": wave_id,
            "errors": errors,
            "warnings": warnings,
            "stats": {},
            "data": None,
        }

    waves_map = _waves_by_id(manifest)
    if wave_id not in waves_map:
        valid_waves = [w["id"] for w in manifest["waves"]]
        errors.append(
            f"Unknown wave '{wave_id}'. Valid waves: {valid_waves[0]}..{valid_waves[-1]} ({len(valid_waves)} total)."
        )
        return {
            "ok": False,
            "present": False,
            "advisor": advisor,
            "wave": wave_id,
            "errors": errors,
            "warnings": warnings,
            "stats": {},
            "data": None,
        }

    path = staging_path_for(base_dir, advisor, wave_id)
    if not path.exists():
        errors.append(f"Missing staging file: {path}")
        return {
            "ok": False,
            "present": False,
            "path": str(path),
            "advisor": advisor,
            "wave": wave_id,
            "errors": errors,
            "warnings": warnings,
            "stats": {},
            "data": None,
        }

    try:
        data = _load_json(path)
    except Exception as exc:
        errors.append(f"{path.name}: invalid JSON ({exc})")
        return {
            "ok": False,
            "present": True,
            "path": str(path),
            "advisor": advisor,
            "wave": wave_id,
            "errors": errors,
            "warnings": warnings,
            "stats": {},
            "data": None,
        }

    if not isinstance(data, dict):
        errors.append(f"{path.name}: top-level JSON must be an object")
        return {
            "ok": False,
            "present": True,
            "path": str(path),
            "advisor": advisor,
            "wave": wave_id,
            "errors": errors,
            "warnings": warnings,
            "stats": {},
            "data": None,
        }

    top_keys = set(data.keys())
    missing_top = sorted(REQUIRED_TOP_KEYS - top_keys)
    extra_top = sorted(top_keys - REQUIRED_TOP_KEYS)
    if missing_top:
        errors.append(f"{path.name}: missing top-level keys {missing_top}")
    if extra_top:
        errors.append(f"{path.name}: unexpected top-level keys {extra_top}")

    sv_raw = data.get("schema_version")
    if isinstance(sv_raw, bool) or sv_raw != 2:
        errors.append(f"{path.name}: 'schema_version' must be 2, got {sv_raw!r}")
    if data.get("advisor") != advisor:
        errors.append(f"{path.name}: 'advisor' must be '{advisor}', got {data.get('advisor')!r}")
    if data.get("wave") != wave_id:
        errors.append(f"{path.name}: 'wave' must be '{wave_id}', got {data.get('wave')!r}")

    reviews = data.get("reviews")
    if not isinstance(reviews, dict):
        errors.append(f"{path.name}: 'reviews' must be an object keyed by cast_id")
        return {
            "ok": False,
            "present": True,
            "path": str(path),
            "advisor": advisor,
            "wave": wave_id,
            "errors": errors,
            "warnings": warnings,
            "stats": {},
            "data": None,
        }

    expected_ids = list(waves_map[wave_id]["ids"])
    expected_set = set(expected_ids)
    actual_set = set(reviews.keys())

    missing_ids = [cid for cid in expected_ids if cid not in actual_set]
    extra_ids = sorted(actual_set - expected_set)
    if missing_ids:
        errors.append(f"{path.name}: missing {len(missing_ids)} build IDs: {missing_ids}")
    if extra_ids:
        errors.append(f"{path.name}: unexpected {len(extra_ids)} extra build IDs: {extra_ids}")

    scores: list[float] = []
    verdicts: list[str] = []
    dd_words: list[int] = []
    imp_words: list[int] = []
    total_wishlist_pitches = 0

    for cid in expected_ids:
        if cid not in reviews:
            continue
        rev = reviews[cid]
        prefix = f"{path.name}:{cid}"
        if not isinstance(rev, dict):
            errors.append(f"{prefix}: review entry must be an object")
            continue

        rev_keys = set(rev.keys())
        missing_k = sorted(REQUIRED_REVIEW_KEYS - rev_keys)
        extra_k = sorted(rev_keys - REQUIRED_REVIEW_KEYS)
        if missing_k:
            errors.append(f"{prefix}: missing required keys {missing_k}")
        if extra_k:
            errors.append(f"{prefix}: unexpected extra keys {extra_k}")

        raw_score = rev.get("score")
        score_val: float | None = None
        if isinstance(raw_score, bool) or not isinstance(raw_score, (int, float)):
            errors.append(f"{prefix}.score: must be a number in 1.0..10.0, got {raw_score!r}")
        else:
            sv = float(raw_score)
            if math.isnan(sv) or math.isinf(sv) or not (1.0 <= sv <= 10.0):
                errors.append(f"{prefix}.score: out of range 1.0..10.0 ({sv})")
            elif abs(sv * 2.0 - round(sv * 2.0)) > 1e-9:
                errors.append(f"{prefix}.score: must use 0.5-point steps (got {sv})")
            else:
                score_val = round(sv, 1)
                scores.append(score_val)

        raw_verdict = rev.get("verdict")
        verdict_val: str | None = None
        if not isinstance(raw_verdict, str) or raw_verdict not in VALID_VERDICTS:
            errors.append(f"{prefix}.verdict: must be one of {VALID_VERDICTS}, got {raw_verdict!r}")
        else:
            verdict_val = raw_verdict
            verdicts.append(verdict_val)

        if score_val is not None and verdict_val is not None:
            lo, hi = VERDICT_BANDS[verdict_val]
            if not (lo <= score_val <= hi):
                errors.append(
                    f"{prefix}: score {score_val:.1f} does not match verdict '{verdict_val}' band [{lo:.1f}, {hi:.1f}]"
                )

        _, dwc = _validate_prose(rev.get("deep_dive"), f"{prefix}.deep_dive", MIN_DEEP_DIVE_WORDS, errors)
        _, iwc = _validate_prose(
            rev.get("how_to_improve"), f"{prefix}.how_to_improve", MIN_HOW_TO_IMPROVE_WORDS, errors
        )
        dd_words.append(dwc)
        imp_words.append(iwc)

        # wishlist_additions: dict of 3 lists (0..4 items each), >= 2 non-empty lists
        wl = rev.get("wishlist_additions")
        if not isinstance(wl, dict):
            errors.append(f"{prefix}.wishlist_additions: expected object, got {type(wl).__name__}")
        else:
            wl_keys = set(wl.keys())
            missing_wl = sorted(WISHLIST_CATEGORY_KEYS - wl_keys)
            extra_wl = sorted(wl_keys - WISHLIST_CATEGORY_KEYS)
            if missing_wl:
                errors.append(f"{prefix}.wishlist_additions: missing keys {missing_wl}")
            if extra_wl:
                errors.append(f"{prefix}.wishlist_additions: unexpected extra keys {extra_wl}")
            non_empty_cats = 0
            for cat_key, _ in WISHLIST_CATEGORIES:
                if cat_key not in wl:
                    continue
                items = _validate_string_list(
                    wl.get(cat_key),
                    f"{prefix}.wishlist_additions.{cat_key}",
                    0,
                    MAX_WISHLIST_ITEMS_PER_CAT,
                    MIN_WISHLIST_ITEM_CHARS,
                    errors,
                )
                if items:
                    non_empty_cats += 1
                    total_wishlist_pitches += len(items)
            if non_empty_cats < MIN_WISHLIST_NON_EMPTY_CATS:
                errors.append(
                    f"{prefix}.wishlist_additions: at least {MIN_WISHLIST_NON_EMPTY_CATS} of 3 categories "
                    f"must be non-empty (got {non_empty_cats})"
                )

        # highlights: {best_thing, biggest_gap}
        hl = rev.get("highlights")
        if not isinstance(hl, dict):
            errors.append(f"{prefix}.highlights: expected object, got {type(hl).__name__}")
        else:
            hl_keys = set(hl.keys())
            missing_hl = sorted(HIGHLIGHT_KEYS - hl_keys)
            extra_hl = sorted(hl_keys - HIGHLIGHT_KEYS)
            if missing_hl:
                errors.append(f"{prefix}.highlights: missing keys {missing_hl}")
            if extra_hl:
                errors.append(f"{prefix}.highlights: unexpected extra keys {extra_hl}")
            _validate_string(hl.get("best_thing"), f"{prefix}.highlights.best_thing", MIN_HIGHLIGHT_CHARS, errors)
            _validate_string(hl.get("biggest_gap"), f"{prefix}.highlights.biggest_gap", MIN_HIGHLIGHT_CHARS, errors)

    stats: dict[str, Any] = {}
    if scores:
        s_min = min(scores)
        s_max = max(scores)
        s_mean = round(statistics.mean(scores), 2)
        s_med = round(statistics.median(scores), 2)
        s_stdev = round(statistics.pstdev(scores), 2)
        s_range = round(s_max - s_min, 2)
        v_counts = dict(Counter(verdicts))
        sc_counts = Counter(scores)
        top_score, top_score_cnt = sc_counts.most_common(1)[0]
        stats = {
            "count": len(scores),
            "min": s_min,
            "max": s_max,
            "range": s_range,
            "mean": s_mean,
            "median": s_med,
            "stdev": s_stdev,
            "verdicts": v_counts,
            "avg_deep_dive_words": round(statistics.mean(dd_words), 1) if dd_words else 0.0,
            "avg_improve_words": round(statistics.mean(imp_words), 1) if imp_words else 0.0,
            "wishlist_pitches": total_wishlist_pitches,
        }
        if len(scores) >= 5 and (s_stdev < 0.50 or s_range < 1.5):
            warnings.append(
                f"Narrow wave score spread (range={s_range}, stdev={s_stdev}, min={s_min}, max={s_max})"
            )
        if len(scores) >= 5 and (top_score_cnt / len(scores)) > 0.55:
            warnings.append(
                f"Over-concentrated score: {top_score_cnt}/{len(scores)} builds scored exactly {top_score}"
            )
        if s_mean > 9.0:
            warnings.append(f"Possible grade inflation (wave mean={s_mean} > 9.0)")
        elif s_mean < 3.0:
            warnings.append(f"Possible excessive harshness (wave mean={s_mean} < 3.0)")

    return {
        "ok": len(errors) == 0,
        "present": True,
        "path": str(path),
        "advisor": advisor,
        "wave": wave_id,
        "errors": errors,
        "warnings": warnings,
        "stats": stats,
        "data": data if len(errors) == 0 else None,
    }


def validate_wave_synthesis(
    base_dir: Path,
    manifest: dict[str, Any],
    wave_id: str,
) -> dict[str, Any]:
    """Validate optional ``staging/synthesis_<wave_id>.json``."""
    waves_map = _waves_by_id(manifest)
    if wave_id not in waves_map:
        return {
            "present": False,
            "ok": False,
            "wave": wave_id,
            "path": "",
            "errors": [f"Unknown wave '{wave_id}'"],
            "data": None,
        }

    path = synthesis_path_for(base_dir, wave_id)
    if not path.exists():
        return {"present": False, "ok": True, "wave": wave_id, "path": str(path), "errors": [], "data": None}

    errors: list[str] = []
    try:
        data = _load_json(path)
    except Exception as exc:
        return {
            "present": True,
            "ok": False,
            "wave": wave_id,
            "path": str(path),
            "errors": [f"{path.name}: invalid JSON ({exc})"],
            "data": None,
        }

    if not isinstance(data, dict):
        return {
            "present": True,
            "ok": False,
            "wave": wave_id,
            "path": str(path),
            "errors": [f"{path.name}: top-level JSON must be an object"],
            "data": None,
        }

    allowed_top = {"schema_version", "wave", "syntheses"}
    extra_top = sorted(set(data.keys()) - allowed_top)
    if extra_top:
        errors.append(f"{path.name}: unexpected top-level keys {extra_top}")
    if "schema_version" in data and (isinstance(data["schema_version"], bool) or data["schema_version"] != 2):
        errors.append(f"{path.name}: 'schema_version' must be 2 if present, got {data['schema_version']!r}")
    if data.get("wave") != wave_id:
        errors.append(f"{path.name}: 'wave' must be '{wave_id}', got {data.get('wave')!r}")

    syn_map = data.get("syntheses")
    if not isinstance(syn_map, dict):
        errors.append(f"{path.name}: 'syntheses' must be an object keyed by cast_id")
        return {
            "present": True,
            "ok": False,
            "wave": wave_id,
            "path": str(path),
            "errors": errors,
            "data": None,
        }

    expected_ids = list(waves_map[wave_id]["ids"])
    expected_set = set(expected_ids)
    actual_set = set(syn_map.keys())
    missing = [cid for cid in expected_ids if cid not in actual_set]
    extra = sorted(actual_set - expected_set)
    if missing:
        errors.append(f"{path.name}: missing {len(missing)} build IDs: {missing[:10]}")
    if extra:
        errors.append(f"{path.name}: unexpected {len(extra)} extra build IDs: {extra[:10]}")

    allowed_entry_keys = {"syn_en", "syn_vi", "disagree", "priority_actions", "headline_en"}
    for cid in expected_ids:
        if cid not in syn_map:
            continue
        entry = syn_map[cid]
        prefix = f"{path.name}:{cid}"
        if not isinstance(entry, dict):
            errors.append(f"{prefix}: synthesis entry must be an object")
            continue
        extra_k = sorted(set(entry.keys()) - allowed_entry_keys)
        if extra_k:
            errors.append(f"{prefix}: unexpected keys {extra_k}")
        _validate_string(entry.get("syn_en"), f"{prefix}.syn_en", 30, errors)
        _validate_string(entry.get("syn_vi"), f"{prefix}.syn_vi", 30, errors)
        if "disagree" in entry and entry["disagree"] is not None:
            if not isinstance(entry["disagree"], str):
                errors.append(f"{prefix}.disagree: expected string, got {type(entry['disagree']).__name__}")
            elif entry["disagree"].strip():
                _validate_string(entry["disagree"], f"{prefix}.disagree", 10, errors)
        if "headline_en" in entry and entry["headline_en"] is not None and str(entry["headline_en"]).strip():
            _validate_string(entry["headline_en"], f"{prefix}.headline_en", 10, errors)
        _validate_string_list(entry.get("priority_actions"), f"{prefix}.priority_actions", 1, 5, 10, errors)

    return {
        "present": True,
        "ok": len(errors) == 0,
        "wave": wave_id,
        "path": str(path),
        "errors": errors,
        "data": syn_map if len(errors) == 0 else None,
    }


def validate_wave(
    base_dir: Path,
    manifest: dict[str, Any],
    wave_id: str,
) -> dict[str, Any]:
    """Validate all 5 advisors (+ optional synthesis) for a single wave."""
    adv_reports: dict[str, dict[str, Any]] = {}
    for adv in ADVISOR_IDS:
        adv_reports[adv] = validate_advisor_wave(base_dir, manifest, adv, wave_id)
    syn_rep = validate_wave_synthesis(base_dir, manifest, wave_id)

    all_advisors_ok = all(r["ok"] for r in adv_reports.values())
    any_present = any(r["present"] for r in adv_reports.values()) or syn_rep["present"]
    any_invalid_present = any(r["present"] and not r["ok"] for r in adv_reports.values()) or (
        syn_rep["present"] and not syn_rep["ok"]
    )
    wave_ready = all_advisors_ok and syn_rep["ok"]

    return {
        "wave": wave_id,
        "ok": wave_ready,
        "all_advisors_ok": all_advisors_ok,
        "any_present": any_present,
        "any_invalid_present": any_invalid_present,
        "advisors": adv_reports,
        "synthesis": syn_rep,
    }


def _tier_grade_for_score(score: float) -> str:
    for grade, threshold in GRADE_THRESHOLDS:
        if score >= threshold:
            return grade
    return "D"


def _expected_verdict_for_score(score: float) -> str:
    if score >= 8.8:
        return "masterpiece"
    if score >= 7.5:
        return "strong"
    if score >= 6.0:
        return "solid"
    if score >= 4.2:
        return "flawed"
    return "broken"


def _consensus_verdict(verdicts: list[str], composite_score: float) -> str:
    counts = Counter(verdicts)
    top_count = max(counts.values())
    tied = [v for v, c in counts.items() if c == top_count]
    if len(tied) == 1:
        return tied[0]
    target_idx = VERDICT_ORDER[_expected_verdict_for_score(composite_score)]
    return min(tied, key=lambda v: (abs(VERDICT_ORDER[v] - target_idx), VERDICT_ORDER[v]))


def _pick_representative_highlight(reviews_by_adv: dict[str, dict[str, Any]], field: str) -> str:
    for pref in ("game-master", "poe-vet", "lore-advisor", "sts-vet", "autobattler-vet"):
        val = str(((reviews_by_adv.get(pref) or {}).get("highlights") or {}).get(field) or "").strip()
        if val:
            return val
    return ""


def _md_escape(text: str) -> str:
    return text.replace("|", "\\|").replace("\n", " ").strip()


def _format_pitch_md(pitch: str) -> str:
    """Bold leading pitch name before ':' or '—' if present for crisp wishlist readability."""
    s = pitch.strip()
    if s.startswith("**"):
        return s
    for sep in (" — ", " - ", ": "):
        idx = s.find(sep)
        if 2 <= idx <= 75:
            return f"**{s[:idx].strip()}**{sep}{s[idx + len(sep):].strip()}"
    return s


def compile_completed_waves(base_dir: Path, *, strict: bool = False) -> tuple[bool, dict[str, Any]]:
    """Incrementally compile ALL completed passing waves into JSON, RANKING, WISHLIST, and reports."""
    manifest = load_manifest(base_dir)
    data_path = base_dir / "packets" / "all_packets_data.json"
    if not data_path.exists():
        raise FileNotFoundError(f"Missing packet data: {data_path}")
    packets_payload = _load_json(data_path)
    packets_by_id: dict[str, dict[str, Any]] = {
        pk["character"]["id"]: pk for pk in (packets_payload.get("packets") or [])
    }

    wave_results: list[dict[str, Any]] = []
    completed_waves: list[str] = []
    waves_with_synthesis: list[str] = []
    skipped_incomplete_waves: list[str] = []
    invalid_waves: list[str] = []

    reviews_matrix: dict[str, dict[str, dict[str, Any]]] = {}  # cast_id -> advisor -> review
    syn_by_cast: dict[str, dict[str, Any]] = {}
    compiled_wave_ids_set: set[str] = set()

    for w_meta in manifest["waves"]:
        wid = str(w_meta["id"])
        wres = validate_wave(base_dir, manifest, wid)
        wave_results.append(wres)

        if wres["ok"]:
            completed_waves.append(wid)
            compiled_wave_ids_set.add(wid)
            for adv in ADVISOR_IDS:
                adv_data = wres["advisors"][adv]["data"]
                for cid, rev in adv_data["reviews"].items():
                    dd = str(rev["deep_dive"]).strip()
                    imp = str(rev["how_to_improve"]).strip()
                    wl = rev["wishlist_additions"]
                    hl = rev["highlights"]
                    reviews_matrix.setdefault(cid, {})[adv] = {
                        "score": round(float(rev["score"]), 1),
                        "verdict": str(rev["verdict"]),
                        "deep_dive": dd,
                        "deep_dive_words": _word_count(dd),
                        "how_to_improve": imp,
                        "how_to_improve_words": _word_count(imp),
                        "wishlist_additions": {
                            cat_key: [str(x).strip() for x in wl[cat_key]]
                            for cat_key, _ in WISHLIST_CATEGORIES
                        },
                        "highlights": {
                            "best_thing": str(hl["best_thing"]).strip(),
                            "biggest_gap": str(hl["biggest_gap"]).strip(),
                        },
                    }
            if wres["synthesis"]["present"] and wres["synthesis"]["data"]:
                waves_with_synthesis.append(wid)
                for cid, s_entry in wres["synthesis"]["data"].items():
                    syn_by_cast[cid] = s_entry
        elif wres["any_invalid_present"]:
            invalid_waves.append(wid)
        else:
            skipped_incomplete_waves.append(wid)

    if strict and invalid_waves:
        return False, {
            "wave_results": wave_results,
            "completed_waves": completed_waves,
            "invalid_waves": invalid_waves,
            "skipped_incomplete_waves": skipped_incomplete_waves,
            "reason": f"Strict mode aborted due to invalid staging files in waves: {invalid_waves}",
        }

    if not completed_waves:
        return False, {
            "wave_results": wave_results,
            "completed_waves": [],
            "invalid_waves": invalid_waves,
            "skipped_incomplete_waves": skipped_incomplete_waves,
            "reason": "No completed waves passed validation yet.",
        }

    # Assemble compiled build entries for every build in completed waves
    compiled_builds: list[dict[str, Any]] = []
    for m_entry in manifest["builds"]:
        wid = str(m_entry["wave"])
        if wid not in compiled_wave_ids_set:
            continue
        cid = str(m_entry["id"])
        pk = packets_by_id[cid]
        c = pk["character"]
        f = pk["foundation"]
        d = pk["diagnostics"]
        revs = reviews_matrix[cid]

        adv_scores = {adv: revs[adv]["score"] for adv in ADVISOR_IDS}
        adv_verdicts = {adv: revs[adv]["verdict"] for adv in ADVISOR_IDS}
        score_vals = [adv_scores[adv] for adv in ADVISOR_IDS]
        composite = round(sum(score_vals) / len(score_vals), 2)
        spread = round(max(score_vals) - min(score_vals), 2)
        adv_stdev = round(statistics.pstdev(score_vals), 2)
        grade = _tier_grade_for_score(composite)
        consensus = _consensus_verdict(list(adv_verdicts.values()), composite)

        best_thing = _pick_representative_highlight(revs, "best_thing")
        biggest_gap = _pick_representative_highlight(revs, "biggest_gap")

        syn_entry = syn_by_cast.get(cid)
        if syn_entry:
            synthesis_obj: dict[str, Any] = {
                "status": "complete",
                "syn_en": str(syn_entry["syn_en"]).strip(),
                "syn_vi": str(syn_entry["syn_vi"]).strip(),
                "disagree": str(syn_entry.get("disagree") or "").strip(),
                "priority_actions": [str(x).strip() for x in syn_entry["priority_actions"]],
                "headline_en": str(syn_entry.get("headline_en") or "").strip() or best_thing,
            }
        else:
            synthesis_obj = {
                "status": "pending_synthesis",
                "syn_en": "",
                "syn_vi": "",
                "disagree": "",
                "priority_actions": [],
                "headline_en": best_thing,
            }

        wishlist_rollup: dict[str, list[dict[str, Any]]] = {cat_key: [] for cat_key, _ in WISHLIST_CATEGORIES}
        for adv in ADVISOR_IDS:
            for cat_key, _ in WISHLIST_CATEGORIES:
                for pitch in revs[adv]["wishlist_additions"][cat_key]:
                    wishlist_rollup[cat_key].append(
                        {
                            "advisor": adv,
                            "advisor_short": ADVISOR_LABELS[adv][0],
                            "advisor_score": revs[adv]["score"],
                            "pitch": pitch,
                        }
                    )

        compiled_builds.append(
            {
                "rank": 0,  # assigned after deterministic global sort
                "manifest_index": int(pk["index"]),
                "wave": wid,
                "wave_pos": int(pk["wave_pos"]),
                "tier_group": str(pk["tier_group"]),
                "id": cid,
                "name": c["name"],
                "name_han": c["name_han"],
                "realm": c["realm"],
                "realm_label": c["realm_label"],
                "stage": c["stage"],
                "tier": c["tier"],
                "heroine": c["heroine"],
                "sect_name": (c["sect"]["name"] if c["sect"] else "Unaffiliated"),
                "archetype": f["archetype"],
                "build_level": c["build_level"],
                "content_level": c["content_level"],
                "elo": d["elo"],
                "global_rank": d["global_rank"],
                "realm_elo_pct": d["realm_elo_pct"],
                "synergy_coherence": d["synergy_coherence"],
                "scoped_mods_matched": d["scoped_mods_matched"],
                "scoped_mods_dead": d["scoped_mods_dead"],
                "dead_mod_details": d["dead_mod_details"],
                "only_tag_stripped_count": d["only_tag_stripped_count"],
                "mimic_rating": d["mimic_rating"],
                "focal_tag": d["focal_tag"],
                "focal_layers": d["focal_layers"],
                "synergy_summary": d["synergy_summary"],
                "synergy_summary_vi": d["synergy_summary_vi"],
                "build_next_level_gaps": d["build_next_level_gaps"],
                "composite_score": composite,
                "tier_grade": grade,
                "consensus_verdict": consensus,
                "advisor_scores": adv_scores,
                "advisor_verdicts": adv_verdicts,
                "advisor_spread": spread,
                "advisor_stdev": adv_stdev,
                "best_thing": best_thing,
                "biggest_gap": biggest_gap,
                "synthesis": synthesis_obj,
                "wishlist_rollup": wishlist_rollup,
                "reviews": revs,
            }
        )

    # Deterministic Global Ranking sort
    compiled_builds.sort(
        key=lambda b: (
            -b["composite_score"],
            -b["build_level"],
            -b["synergy_coherence"],
            -(b["elo"] if b["elo"] is not None else -1e18),
            b["id"],
        )
    )
    for r_idx, b in enumerate(compiled_builds, start=1):
        b["rank"] = r_idx

    # Summary statistics
    grade_dist = {g: sum(1 for b in compiled_builds if b["tier_grade"] == g) for g, _ in GRADE_THRESHOLDS}
    verdict_dist = {v: sum(1 for b in compiled_builds if b["consensus_verdict"] == v) for v in VALID_VERDICTS}

    tier_group_order = list(dict.fromkeys(b["tier_group"] for b in compiled_builds))
    group_stats: dict[str, dict[str, Any]] = {}
    for grp in tier_group_order:
        gb = [b for b in compiled_builds if b["tier_group"] == grp]
        vals = [b["composite_score"] for b in gb]
        group_stats[grp] = {
            "count": len(gb),
            "mean_composite": round(statistics.mean(vals), 2),
            "median_composite": round(statistics.median(vals), 2),
            "min_composite": min(vals),
            "max_composite": max(vals),
        }

    bl_stats: dict[str, dict[str, Any]] = {}
    for bl in sorted({b["build_level"] for b in compiled_builds}, reverse=True):
        bb = [b for b in compiled_builds if b["build_level"] == bl]
        vals = [b["composite_score"] for b in bb]
        bl_stats[str(bl)] = {
            "count": len(bb),
            "mean_composite": round(statistics.mean(vals), 2),
            "median_composite": round(statistics.median(vals), 2),
            "min_composite": min(vals),
            "max_composite": max(vals),
        }

    advisor_stats: dict[str, dict[str, Any]] = {}
    wishlist_by_cat: dict[str, int] = {cat_key: 0 for cat_key, _ in WISHLIST_CATEGORIES}
    wishlist_by_advisor: dict[str, int] = {adv: 0 for adv in ADVISOR_IDS}
    for adv in ADVISOR_IDS:
        vals = [b["advisor_scores"][adv] for b in compiled_builds]
        dd_ws = [b["reviews"][adv]["deep_dive_words"] for b in compiled_builds]
        imp_ws = [b["reviews"][adv]["how_to_improve_words"] for b in compiled_builds]
        v_cnts = {v: sum(1 for b in compiled_builds if b["advisor_verdicts"][adv] == v) for v in VALID_VERDICTS}
        adv_pitches = 0
        for b in compiled_builds:
            for cat_key, _ in WISHLIST_CATEGORIES:
                cnt = len(b["reviews"][adv]["wishlist_additions"][cat_key])
                adv_pitches += cnt
                wishlist_by_cat[cat_key] += cnt
        wishlist_by_advisor[adv] = adv_pitches
        advisor_stats[adv] = {
            "mean": round(statistics.mean(vals), 2),
            "median": round(statistics.median(vals), 2),
            "stdev": round(statistics.pstdev(vals), 2),
            "min": min(vals),
            "max": max(vals),
            "avg_deep_dive_words": round(statistics.mean(dd_ws), 1),
            "avg_improve_words": round(statistics.mean(imp_ws), 1),
            "wishlist_pitches": adv_pitches,
            "verdict_counts": v_cnts,
        }

    composites = [b["composite_score"] for b in compiled_builds]
    spreads = [b["advisor_spread"] for b in compiled_builds]
    total_pitches = sum(wishlist_by_cat.values())

    compiled_payload: dict[str, Any] = {
        "schema_version": 2,
        "scope": manifest["scope"],
        "total_scope_builds": manifest["total_builds"],
        "compiled_builds_count": len(compiled_builds),
        "total_waves": manifest["total_waves"],
        "completed_waves": completed_waves,
        "waves_with_synthesis": waves_with_synthesis,
        "advisors": list(ADVISOR_IDS),
        "grade_thresholds": {g: thr for g, thr in GRADE_THRESHOLDS},
        "summary_stats": {
            "overall_mean": round(statistics.mean(composites), 2),
            "overall_median": round(statistics.median(composites), 2),
            "overall_stdev": round(statistics.pstdev(composites), 2),
            "mean_spread": round(statistics.mean(spreads), 2),
            "max_spread": max(spreads),
            "grade_distribution": grade_dist,
            "verdict_distribution": verdict_dist,
            "group_stats": group_stats,
            "build_level_stats": bl_stats,
            "advisor_stats": advisor_stats,
            "wishlist_stats": {
                "total_pitches": total_pitches,
                "by_category": wishlist_by_cat,
                "by_advisor": wishlist_by_advisor,
            },
        },
        "ranking_ids": [b["id"] for b in compiled_builds],
        "builds": compiled_builds,
    }

    # Write all 4 compiled outputs
    base_dir.mkdir(parents=True, exist_ok=True)
    compiled_json_path = base_dir / "compiled_reviews.json"
    ranking_md_path = base_dir / "RANKING.md"
    wishlist_md_path = base_dir / "NEW-CONTENT-WISHLIST.md"
    reports_dir = base_dir / "reports"
    reports_dir.mkdir(parents=True, exist_ok=True)

    compiled_json_path.write_text(
        json.dumps(compiled_payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    ranking_md_path.write_text(_render_ranking_md(compiled_payload), encoding="utf-8", newline="\n")
    wishlist_md_path.write_text(_render_wishlist_md(compiled_payload), encoding="utf-8", newline="\n")

    for b in compiled_builds:
        rep_path = reports_dir / f"{b['id']}.md"
        rep_path.write_text(_render_build_report_md(b), encoding="utf-8", newline="\n")

    return True, {
        "wave_results": wave_results,
        "completed_waves": completed_waves,
        "waves_with_synthesis": waves_with_synthesis,
        "invalid_waves": invalid_waves,
        "skipped_incomplete_waves": skipped_incomplete_waves,
        "compiled_json": str(compiled_json_path),
        "ranking_md": str(ranking_md_path),
        "wishlist_md": str(wishlist_md_path),
        "reports_dir": str(reports_dir),
        "reports_count": len(compiled_builds),
        "total_wishlist_pitches": total_pitches,
        "summary_stats": compiled_payload["summary_stats"],
    }


def _render_ranking_md(payload: dict[str, Any]) -> str:
    stats = payload["summary_stats"]
    wl_stats = stats["wishlist_stats"]
    builds = payload["builds"]
    n_comp = payload["compiled_builds_count"]
    n_scope = payload["total_scope_builds"]
    w_comp = len(payload["completed_waves"])
    w_total = payload["total_waves"]
    w_syn = len(payload["waves_with_synthesis"])

    lines: list[str] = [
        "# v2 Deep Expressive Build Review — Master Ranking",
        "",
        f"Compiled incrementally from **{w_comp}/{w_total} completed waves** "
        f"(**{n_comp}/{n_scope}** `{payload['scope']}` builds × 5 advisors = **{n_comp * 5}** long-form reviews).",
        f"Completed waves: `{', '.join(payload['completed_waves'])}` · Waves with bilingual synthesis: `{w_syn}/{w_comp}`.",
        f"Creative wishlist pitches harvested: **{wl_stats['total_pitches']}** -> see [NEW-CONTENT-WISHLIST.md](NEW-CONTENT-WISHLIST.md).",
        "",
        "## Overview",
        f"- **Composite Mean / Median / Stdev:** `{stats['overall_mean']:.2f}` / `{stats['overall_median']:.2f}` / `{stats['overall_stdev']:.2f}`",
        f"- **Mean / Max Advisor Spread (`max - min`):** `{stats['mean_spread']:.2f}` / `{stats['max_spread']:.2f}`",
        "- **Tier Grades (`S >= 8.8`, `A >= 7.8`, `B >= 6.6`, `C >= 5.2`, `D < 5.2`):** "
        + " · ".join(f"**{g}**: {stats['grade_distribution'][g]}" for g, _ in GRADE_THRESHOLDS),
        "- **Consensus Verdicts:** "
        + " · ".join(f"`{v}`: {stats['verdict_distribution'][v]}" for v in VALID_VERDICTS),
        "",
        f"## Master Ranking Table (1–{n_comp})",
        "| Rank | Grade | Build | Wave | Realm | BL | Elo (Realm%) | Lore | GM | PoE | StS | AB | Comp | Sprd | Verdict | Best Thing | Biggest Gap |",
        "|---:|:---:|---|---|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---|---|---|",
    ]
    for b in builds:
        sc = b["advisor_scores"]
        elo_s = f"{b['elo']:.0f} ({b['realm_elo_pct']*100:.0f}%)" if b["elo"] is not None else "-"
        link = f"[{_md_escape(b['name'])}](reports/{b['id']}.md) (`{b['id']}`)"
        lines.append(
            f"| {b['rank']:03d} | **{b['tier_grade']}** | {link} | `{b['wave']}` | `{b['realm']}` | "
            f"{b['build_level']} | {elo_s} | "
            f"{sc['lore-advisor']:.1f} | {sc['game-master']:.1f} | {sc['poe-vet']:.1f} | "
            f"{sc['sts-vet']:.1f} | {sc['autobattler-vet']:.1f} | **{b['composite_score']:.2f}** | "
            f"{b['advisor_spread']:.1f} | `{b['consensus_verdict']}` | "
            f"{_md_escape(b['best_thing'])} | {_md_escape(b['biggest_gap'])} |"
        )
    lines.append("")

    lines.append("## Breakdown by Build Level")
    lines.append("| Build Level | Count | Mean | Median | Min | Max |")
    lines.append("|---:|---:|---:|---:|---:|---:|")
    for bl, bs in stats["build_level_stats"].items():
        lines.append(
            f"| BL {bl} | {bs['count']} | {bs['mean_composite']:.2f} | {bs['median_composite']:.2f} | "
            f"{bs['min_composite']:.2f} | {bs['max_composite']:.2f} |"
        )
    lines.append("")

    lines.append("## Breakdown by Tier Group")
    lines.append("| Tier Group | Count | Mean | Median | Min | Max |")
    lines.append("|---|---:|---:|---:|---:|---:|")
    for grp, gs in stats["group_stats"].items():
        lines.append(
            f"| `{grp}` | {gs['count']} | {gs['mean_composite']:.2f} | {gs['median_composite']:.2f} | "
            f"{gs['min_composite']:.2f} | {gs['max_composite']:.2f} |"
        )
    lines.append("")

    lines.append("## Advisor Calibration & Depth Summary")
    lines.append(
        "| Advisor | Mean | Median | Stdev | Min | Max | Avg Deep Dive (w) | Avg Improve (w) | Pitches | Masterpiece | Strong | Solid | Flawed | Broken |"
    )
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
    for adv in ADVISOR_IDS:
        ast = stats["advisor_stats"][adv]
        vc = ast["verdict_counts"]
        lines.append(
            f"| `{adv}` ({ADVISOR_LABELS[adv][1]}) | {ast['mean']:.2f} | {ast['median']:.2f} | {ast['stdev']:.2f} | "
            f"{ast['min']:.1f} | {ast['max']:.1f} | {ast['avg_deep_dive_words']:.1f} | {ast['avg_improve_words']:.1f} | "
            f"{ast['wishlist_pitches']} | {vc['masterpiece']} | {vc['strong']} | {vc['solid']} | "
            f"{vc['flawed']} | {vc['broken']} |"
        )
    lines.append("")

    lines.append("## Highest Panelist Disagreement (Top 15 by Spread)")
    lines.append("| Rank | Build | Wave | Composite | Spread | Lore | GM | PoE | StS | AB | Verdict |")
    lines.append("|---:|---|---|---:|---:|---:|---:|---:|---:|---:|---|")
    most_div = sorted(builds, key=lambda b: (-b["advisor_spread"], -b["advisor_stdev"], b["rank"]))[:15]
    for b in most_div:
        sc = b["advisor_scores"]
        lines.append(
            f"| {b['rank']:03d} | [{_md_escape(b['name'])}](reports/{b['id']}.md) (`{b['id']}`) | `{b['wave']}` | "
            f"{b['composite_score']:.2f} | **{b['advisor_spread']:.1f}** | "
            f"{sc['lore-advisor']:.1f} | {sc['game-master']:.1f} | {sc['poe-vet']:.1f} | "
            f"{sc['sts-vet']:.1f} | {sc['autobattler-vet']:.1f} | `{b['consensus_verdict']}` |"
        )
    lines.append("")
    return "\n".join(lines)


def _render_wishlist_md(payload: dict[str, Any]) -> str:
    stats = payload["summary_stats"]
    wl_stats = stats["wishlist_stats"]
    builds = payload["builds"]
    n_comp = payload["compiled_builds_count"]
    w_comp = len(payload["completed_waves"])
    w_total = payload["total_waves"]

    lines: list[str] = [
        "# v2 New Content & Systems Wishlist Catalogue",
        "",
        f"Automatically aggregated creative proposals pitched by the 5 specialist advisors across "
        f"**{n_comp} compiled builds** (`{w_comp}/{w_total}` waves: `{', '.join(payload['completed_waves'])}`).",
        "See [RANKING.md](RANKING.md) for the Master Ranking and individual character dossiers under `reports/`.",
        "",
        "## Catalogue Overview",
        f"- **Total Creative Pitches:** **{wl_stats['total_pitches']}**",
    ]
    for cat_key, cat_title in WISHLIST_CATEGORIES:
        lines.append(f"- **{cat_title} (`{cat_key}`):** `{wl_stats['by_category'][cat_key]}` pitches")
    lines.append(
        "- **By Advisor:** "
        + " · ".join(f"`{adv}` ({ADVISOR_LABELS[adv][0]}): {wl_stats['by_advisor'][adv]}" for adv in ADVISOR_IDS)
    )
    lines.append("")

    for sec_idx, (cat_key, cat_title) in enumerate(WISHLIST_CATEGORIES, start=1):
        entries: list[tuple[dict[str, Any], str, str]] = []
        for b in builds:
            for adv in ADVISOR_IDS:
                for pitch in b["reviews"][adv]["wishlist_additions"][cat_key]:
                    entries.append((b, adv, pitch))

        lines.append(f"## {sec_idx}. {cat_title} ({len(entries)} pitches)")
        lines.append("")
        if not entries:
            lines.append("*(No pitches recorded in this category yet.)*")
            lines.append("")
            continue

        for b, adv, pitch in entries:
            adv_short = ADVISOR_LABELS[adv][0]
            adv_score = b["advisor_scores"][adv]
            char_link = f"[{_md_escape(b['name'])}](reports/{b['id']}.md)"
            lines.append(
                f"- {_format_pitch_md(pitch)} — "
                f"*inspired by {char_link} (`{b['id']}`, BL {b['build_level']}, `{b['realm']}`, "
                f"Rank #{b['rank']:03d}, `{b['wave']}`) · pitched by `[{adv_short}] {adv}` ({adv_score:.1f}/10)*"
            )
        lines.append("")

    return "\n".join(lines)


def _render_build_report_md(b: dict[str, Any]) -> str:
    han = f" ({b['name_han']})" if b["name_han"] else ""
    elo_s = (
        f"{b['elo']:.1f} (Global #{b['global_rank'] or '-'}, {b['realm_elo_pct']*100:.1f}% realm)"
        if b["elo"] is not None
        else "-"
    )
    lines: list[str] = [
        f"# Rank #{b['rank']:03d} [{b['tier_grade']}] — {b['name']}{han} (`{b['id']}`)",
        "",
        f"- **Composite Score:** **{b['composite_score']:.2f} / 10.0** · **Grade:** `{b['tier_grade']}` · "
        f"**Consensus Verdict:** `{b['consensus_verdict']}` · **Advisor Spread:** `{b['advisor_spread']:.1f}` (stdev `{b['advisor_stdev']:.2f}`)",
        f"- **Profile:** Wave `{b['wave']}` (#{b['wave_pos']:02d}, manifest #{b['manifest_index']:03d}) · "
        f"Group `{b['tier_group']}` · Realm `{b['realm']}` ({b['realm_label']} s{b['stage']}) · "
        f"Tier `{b['tier']}` · Sect `{b['sect_name']}` · Archetype `{b['archetype']}` · "
        f"BL `{b['build_level']}` / CL `{b['content_level']}`",
        f"- **Engine Diagnostics:** Elo {elo_s} · Focal `{b['focal_tag'] or '-'}` ({b['focal_layers']}L) · "
        f"Coherence `{b['synergy_coherence']*100:.1f}%` (`{b['scoped_mods_matched']}` matched / `{b['scoped_mods_dead']}` dead) · "
        f"Stripped by `only_tag`: `{b['only_tag_stripped_count']}` · Mimic: `{b['mimic_rating']}`",
        f"- **Synergy Summary:** {b['synergy_summary']}",
        "",
        "## 5-Advisor Scoreboard",
        "| Advisor | Score | Verdict | Best Thing | Biggest Gap |",
        "|---|---:|---|---|---|",
    ]
    for adv in ADVISOR_IDS:
        r = b["reviews"][adv]
        hl = r["highlights"]
        lines.append(
            f"| **{ADVISOR_LABELS[adv][1]}** (`{adv}`) | **{r['score']:.1f}** | `{r['verdict']}` | "
            f"{_md_escape(hl['best_thing'])} | {_md_escape(hl['biggest_gap'])} |"
        )
    lines.append("")

    syn = b["synthesis"]
    lines.append("## Executive Synthesis & Priority Actions")
    if syn["status"] == "complete":
        lines.append(f"**EN:** {syn['syn_en']}")
        lines.append("")
        lines.append(f"**VI:** {syn['syn_vi']}")
        lines.append("")
        if syn["disagree"]:
            lines.append(f"**Panelist Disagreement:** {syn['disagree']}")
            lines.append("")
        lines.append("### Priority Action Plan")
        for idx, act in enumerate(syn["priority_actions"], start=1):
            lines.append(f"{idx}. {act}")
    else:
        lines.append("*(Pending optional wave bilingual synthesis — showing representative panelist highlights below.)*")
        lines.append("")
        lines.append(f"- **Headline Best Thing:** {b['best_thing']}")
        lines.append(f"- **Headline Biggest Gap:** {b['biggest_gap']}")
    lines.append("")

    lines.append("## Full Panelist Essays")
    for adv in ADVISOR_IDS:
        r = b["reviews"][adv]
        hl = r["highlights"]
        lines.append(
            f"### {ADVISOR_LABELS[adv][1]} (`{adv}`) — {r['score']:.1f}/10 (`{r['verdict']}`)"
        )
        lines.append(f"- **Best Thing:** {hl['best_thing']}")
        lines.append(f"- **Biggest Gap:** {hl['biggest_gap']}")
        lines.append("")
        lines.append("#### Deep Dive")
        lines.append(r["deep_dive"])
        lines.append("")
        lines.append("#### How to Improve")
        lines.append(r["how_to_improve"])
        lines.append("")
        wl = r["wishlist_additions"]
        has_any_wl = any(wl[ck] for ck, _ in WISHLIST_CATEGORIES)
        if has_any_wl:
            lines.append("#### Creative Wishlist Additions")
            for cat_key, cat_title in WISHLIST_CATEGORIES:
                if not wl[cat_key]:
                    continue
                lines.append(f"- **{cat_title}:**")
                for pitch in wl[cat_key]:
                    lines.append(f"  - {_format_pitch_md(pitch)}")
            lines.append("")

    lines.append("## Combined Creative Wishlist for This Character")
    total_char_pitches = sum(len(b["wishlist_rollup"][ck]) for ck, _ in WISHLIST_CATEGORIES)
    if total_char_pitches == 0:
        lines.append("*(None)*")
    else:
        for cat_key, cat_title in WISHLIST_CATEGORIES:
            items = b["wishlist_rollup"][cat_key]
            if not items:
                continue
            lines.append(f"### {cat_title} ({len(items)})")
            for it in items:
                lines.append(
                    f"- `[{it['advisor_short']}]` {_format_pitch_md(it['pitch'])}"
                )
            lines.append("")

    lines.append("## Ground-Truth Engine Flags")
    if b["dead_mod_details"]:
        lines.append(f"- **Dead Scoped Mods:** `{'; '.join(b['dead_mod_details'])}`")
    else:
        lines.append("- **Dead Scoped Mods:** none")
    if b["build_next_level_gaps"]:
        lines.append(f"- **Blocking Build Level {b['build_level'] + 1}:**")
        for g in b["build_next_level_gaps"]:
            lines.append(f"  - `{g['id']}` ({g['axis']}): {g['label_en']} — `{g['detail']}`")
    else:
        lines.append("- **Next Build Level Gaps:** none")
    lines.append("")
    return "\n".join(lines)


def _print_advisor_report(rep: dict[str, Any]) -> None:
    adv = rep.get("advisor", "?")
    wid = rep.get("wave", "?")
    status = "PASS" if rep["ok"] else ("MISS" if not rep.get("present") else "FAIL")
    st = rep.get("stats") or {}
    if st:
        info = (
            f"n={st['count']} min={st['min']:.1f} max={st['max']:.1f} mean={st['mean']:.2f} "
            f"stdev={st['stdev']:.2f} dd_w={st['avg_deep_dive_words']:.0f} "
            f"imp_w={st['avg_improve_words']:.0f} pitches={st['wishlist_pitches']}"
        )
    else:
        info = "no valid scores"
    print(f"[{status}] {adv:16s} {wid:4s} | {info}")
    for w in rep.get("warnings") or []:
        print(f"  WARN : {w}")
    for e in rep.get("errors") or []:
        print(f"  ERROR: {e}")


def _print_status_grid(base_dir: Path, manifest: dict[str, Any]) -> None:
    compiled_path = base_dir / "compiled_reviews.json"
    compiled_waves_set: set[str] = set()
    compiled_builds_count = 0
    if compiled_path.exists():
        try:
            cp = _load_json(compiled_path)
            compiled_waves_set = set(cp.get("completed_waves") or [])
            compiled_builds_count = int(cp.get("compiled_builds_count") or 0)
        except Exception:
            pass

    print(
        f"v2 Build Review Progress — Scope: {manifest['scope']} "
        f"({manifest['total_builds']} builds across {manifest['total_waves']} waves, wave_size={manifest['wave_size']})"
    )
    print(
        f"{'Wave':5s} {'Cnt':>3s} | {'Lore':5s} {'GM':5s} {'PoE':5s} {'StS':5s} {'AB':5s} | {'Syn':5s} | {'State':10s}"
    )
    print("-" * 74)

    ready_waves = 0
    ready_builds = 0
    syn_ready = 0
    invalid_waves = 0

    for w_meta in manifest["waves"]:
        wid = str(w_meta["id"])
        cnt = int(w_meta["count"])
        wres = validate_wave(base_dir, manifest, wid)

        cells: list[str] = []
        for adv in ADVISOR_IDS:
            r = wres["advisors"][adv]
            if r["ok"]:
                cells.append("PASS")
            elif r["present"]:
                cells.append("FAIL")
            else:
                cells.append("----")

        syn = wres["synthesis"]
        syn_cell = "PASS" if (syn["present"] and syn["ok"]) else ("FAIL" if syn["present"] else "----")
        if syn["present"] and syn["ok"]:
            syn_ready += 1

        if wres["ok"]:
            ready_waves += 1
            ready_builds += cnt
            state = "COMPILED" if wid in compiled_waves_set else "READY"
        elif wres["any_invalid_present"]:
            invalid_waves += 1
            state = "ERRORS"
        elif wres["any_present"]:
            state = "IN_PROG"
        else:
            state = "PENDING"

        print(
            f"{wid:5s} {cnt:3d} | {cells[0]:5s} {cells[1]:5s} {cells[2]:5s} {cells[3]:5s} {cells[4]:5s} | "
            f"{syn_cell:5s} | {state:10s}"
        )

    print("-" * 74)
    print(
        f"Ready waves: {ready_waves}/{manifest['total_waves']} ({ready_builds}/{manifest['total_builds']} builds) | "
        f"Syntheses: {syn_ready}/{manifest['total_waves']} | "
        f"Waves with errors: {invalid_waves} | "
        f"Currently compiled: {len(compiled_waves_set)} waves ({compiled_builds_count} builds)"
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Validate v2 Deep Expressive Build Review staging files and compile outputs incrementally."
    )
    parser.add_argument(
        "--base-dir",
        type=Path,
        default=DEFAULT_BASE_DIR,
        help=f"Base v2 cast-reviews directory (default: {DEFAULT_BASE_DIR}).",
    )
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument(
        "--check-advisor",
        type=str,
        choices=ADVISOR_IDS,
        help="Validate one advisor's wave staging file (requires --wave).",
    )
    mode.add_argument(
        "--check-wave",
        type=str,
        metavar="WAVE_ID",
        help="Validate all 5 advisors (+ optional synthesis) for one wave (e.g. w01).",
    )
    mode.add_argument(
        "--check-synthesis",
        type=str,
        metavar="WAVE_ID",
        help="Validate optional staging/synthesis_<wave_id>.json for one wave.",
    )
    mode.add_argument(
        "--status",
        action="store_true",
        help="Print wave-by-wave progress grid across all waves and advisors.",
    )
    mode.add_argument(
        "--compile",
        action="store_true",
        help="Incrementally compile all completed waves into JSON, RANKING.md, NEW-CONTENT-WISHLIST.md, and reports.",
    )
    parser.add_argument(
        "--wave",
        type=str,
        help="Wave ID for --check-advisor (e.g. w01).",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="With --compile, abort if any partially populated wave contains invalid staging files.",
    )

    args = parser.parse_args(argv)
    base_dir: Path = args.base_dir
    manifest = load_manifest(base_dir)

    if args.check_advisor:
        if not args.wave:
            parser.error("--check-advisor requires --wave (e.g. --wave w01)")
        rep = validate_advisor_wave(base_dir, manifest, args.check_advisor, args.wave)
        _print_advisor_report(rep)
        return 0 if rep["ok"] else 1

    if args.check_synthesis:
        syn_res = validate_wave_synthesis(base_dir, manifest, args.check_synthesis)
        if not syn_res["present"]:
            print(f"[MISSING] {syn_res['path']} does not exist")
            return 1
        if syn_res["ok"]:
            print(f"[PASS] synthesis_{args.check_synthesis}.json validated cleanly ({len(syn_res['data'])} builds)")
            return 0
        print(f"[FAIL] synthesis_{args.check_synthesis}.json ({len(syn_res['errors'])} errors):")
        for e in syn_res["errors"]:
            print(f"  ERROR: {e}")
        return 1

    if args.check_wave:
        wid = args.check_wave
        wres = validate_wave(base_dir, manifest, wid)
        total_ok_reviews = 0
        for adv in ADVISOR_IDS:
            rep = wres["advisors"][adv]
            _print_advisor_report(rep)
            if rep["ok"]:
                total_ok_reviews += rep["stats"].get("count", 0)
        syn = wres["synthesis"]
        if syn["present"]:
            if syn["ok"]:
                print(f"[PASS] synthesis_{wid}.json ({len(syn['data'])} builds)")
            else:
                print(f"[FAIL] synthesis_{wid}.json ({len(syn['errors'])} errors):")
                for e in syn["errors"]:
                    print(f"  ERROR: {e}")
        else:
            print(f"[OPT ] synthesis_{wid}.json not present (optional)")
        waves_map = _waves_by_id(manifest)
        expected_total = waves_map[wid]["count"] * len(ADVISOR_IDS) if wid in waves_map else 0
        print(
            f"\nWave {wid} Summary: {'PASS' if wres['ok'] else 'FAILED'} "
            f"({total_ok_reviews}/{expected_total} validated reviews)"
        )
        return 0 if wres["ok"] else 1

    if args.status:
        _print_status_grid(base_dir, manifest)
        return 0

    if args.compile:
        ok, res = compile_completed_waves(base_dir, strict=args.strict)
        for wres in res["wave_results"]:
            if wres["any_invalid_present"]:
                print(f"[WARN/INVALID WAVE] {wres['wave']}:")
                for adv in ADVISOR_IDS:
                    r = wres["advisors"][adv]
                    if r["present"] and not r["ok"]:
                        _print_advisor_report(r)
                syn = wres["synthesis"]
                if syn["present"] and not syn["ok"]:
                    print(f"[FAIL] synthesis_{wres['wave']}.json ({len(syn['errors'])} errors):")
                    for e in syn["errors"]:
                        print(f"  ERROR: {e}")
        if not ok:
            print(f"\nCompile aborted: {res.get('reason', 'unknown error')}")
            return 1
        print("Incremental v2 compile succeeded:")
        print(
            f"  waves compiled   : {len(res['completed_waves'])}/{manifest['total_waves']} "
            f"({', '.join(res['completed_waves'])})"
        )
        print(
            f"  with synthesis   : {len(res['waves_with_synthesis'])}/{len(res['completed_waves'])}"
            + (f" ({', '.join(res['waves_with_synthesis'])})" if res["waves_with_synthesis"] else "")
        )
        if res["invalid_waves"]:
            print(f"  invalid (skipped): {', '.join(res['invalid_waves'])}")
        print(f"  compiled_json    : {res['compiled_json']}")
        print(f"  ranking_md       : {res['ranking_md']}")
        print(f"  wishlist_md      : {res['wishlist_md']} ({res['total_wishlist_pitches']} pitches)")
        print(f"  reports_dir      : {res['reports_dir']} ({res['reports_count']} individual reports)")
        return 0

    return 1


if __name__ == "__main__":
    raise SystemExit(main())
