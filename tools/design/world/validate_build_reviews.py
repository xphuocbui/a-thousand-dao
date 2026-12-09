#!/usr/bin/env python3
"""Strict schema validator & deterministic compiler for the Pilot 50 Build Review Swarm.

Enforces disjoint per-advisor staging files, exact 25-build batch coverage, strict
scoring/verdict/bullet schemas, calibration/spread diagnostics, and deterministic
compilation into:
  1. ``design/builds/cast-reviews/pilot50_compiled.json``
  2. ``design/builds/cast-reviews/PILOT50-RANKING.md``
  3. ``design/builds/cast-reviews/reports/<cast_id>.md`` (50 reports)

Staging contract (5 advisors x 2 batches = 250 reviews):
  - ``staging/lore-advisor_b01.json``    & ``staging/lore-advisor_b02.json``
  - ``staging/game-master_b01.json``     & ``staging/game-master_b02.json``
  - ``staging/poe-vet_b01.json``         & ``staging/poe-vet_b02.json``
  - ``staging/sts-vet_b01.json``         & ``staging/sts-vet_b02.json``
  - ``staging/autobattler-vet_b01.json`` & ``staging/autobattler-vet_b02.json``
  - Optional ``staging/compiler_synthesis.json`` (bilingual EN/VI synthesis + priority actions)

Usage:
  python -I tools/design/world/validate_build_reviews.py --check-advisor poe-vet --batch batch_01
  python -I tools/design/world/validate_build_reviews.py --check-all
  python -I tools/design/world/validate_build_reviews.py --check-synthesis
  python -I tools/design/world/validate_build_reviews.py --compile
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
DEFAULT_BASE_DIR = REPO_ROOT / "design" / "builds" / "cast-reviews"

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

BATCH_SLUGS: dict[str, str] = {
    "batch_01": "b01",
    "batch_02": "b02",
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

REQUIRED_REVIEW_KEYS: frozenset[str] = frozenset(
    {"score", "verdict", "strengths", "weaknesses", "improvements", "summary"}
)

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


def staging_path_for(base_dir: Path, advisor: str, batch: str) -> Path:
    slug = BATCH_SLUGS[batch]
    return base_dir / "staging" / f"{advisor}_{slug}.json"


def synthesis_path_for(base_dir: Path) -> Path:
    return base_dir / "staging" / "compiler_synthesis.json"


def _has_placeholder(text: str) -> bool:
    for pat in PLACEHOLDER_PATTERNS:
        if pat.search(text):
            return True
    return False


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
    manifest_path = base_dir / "packets" / "pilot50_manifest.json"
    if not manifest_path.exists():
        raise FileNotFoundError(
            f"Missing manifest: {manifest_path}. Run export_build_review_packets.py --pilot 50 first."
        )
    return _load_json(manifest_path)


def validate_advisor_batch(
    base_dir: Path,
    manifest: dict[str, Any],
    advisor: str,
    batch: str,
) -> dict[str, Any]:
    """Validate one advisor's batch file strictly; return report dict with errors, warnings, stats, data."""
    errors: list[str] = []
    warnings: list[str] = []

    if advisor not in ADVISOR_IDS:
        errors.append(f"Unknown advisor '{advisor}'. Expected one of {ADVISOR_IDS}.")
        return {"ok": False, "errors": errors, "warnings": warnings, "stats": {}, "data": None}
    if batch not in BATCH_SLUGS:
        errors.append(f"Unknown batch '{batch}'. Expected one of {tuple(BATCH_SLUGS)}.")
        return {"ok": False, "errors": errors, "warnings": warnings, "stats": {}, "data": None}

    path = staging_path_for(base_dir, advisor, batch)
    if not path.exists():
        errors.append(f"Missing staging file: {path}")
        return {"ok": False, "path": str(path), "errors": errors, "warnings": warnings, "stats": {}, "data": None}

    try:
        data = _load_json(path)
    except Exception as exc:
        errors.append(f"{path.name}: invalid JSON ({exc})")
        return {"ok": False, "path": str(path), "errors": errors, "warnings": warnings, "stats": {}, "data": None}

    if not isinstance(data, dict):
        errors.append(f"{path.name}: top-level JSON must be an object")
        return {"ok": False, "path": str(path), "errors": errors, "warnings": warnings, "stats": {}, "data": None}

    allowed_top = {"advisor", "batch", "reviews"}
    extra_top = sorted(set(data.keys()) - allowed_top)
    if extra_top:
        errors.append(f"{path.name}: unexpected top-level keys {extra_top}")

    if data.get("advisor") != advisor:
        errors.append(f"{path.name}: 'advisor' must be '{advisor}', got {data.get('advisor')!r}")
    if data.get("batch") != batch:
        errors.append(f"{path.name}: 'batch' must be '{batch}', got {data.get('batch')!r}")

    reviews = data.get("reviews")
    if not isinstance(reviews, dict):
        errors.append(f"{path.name}: 'reviews' must be a dict keyed by cast_id")
        return {"ok": False, "path": str(path), "errors": errors, "warnings": warnings, "stats": {}, "data": None}

    expected_ids = list(manifest["batches"][batch]["ids"])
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
    band_mismatches: list[str] = []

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
                band_mismatches.append(f"{cid}({score_val}/{verdict_val})")

        _validate_string_list(rev.get("strengths"), f"{prefix}.strengths", 1, 3, 10, errors)
        _validate_string_list(rev.get("weaknesses"), f"{prefix}.weaknesses", 0, 3, 10, errors)
        _validate_string_list(rev.get("improvements"), f"{prefix}.improvements", 1, 3, 10, errors)
        _validate_string(rev.get("summary"), f"{prefix}.summary", 40, errors)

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
        }
        if s_stdev < 0.70 or s_range < 2.0:
            warnings.append(
                f"Flat/uncalibrated score spread (range={s_range}, stdev={s_stdev}, min={s_min}, max={s_max})"
            )
        if len(scores) >= 5 and (top_score_cnt / len(scores)) > 0.50:
            warnings.append(
                f"Over-concentrated score: {top_score_cnt}/{len(scores)} builds scored exactly {top_score}"
            )
        if verdicts:
            top_v, top_v_cnt = Counter(verdicts).most_common(1)[0]
            if len(verdicts) >= 5 and (top_v_cnt / len(verdicts)) >= 0.80:
                warnings.append(
                    f"Over-concentrated verdict: {top_v_cnt}/{len(verdicts)} builds marked '{top_v}'"
                )
        if s_mean > 8.8:
            warnings.append(f"Possible grade inflation (batch mean={s_mean} > 8.8)")
        elif s_mean < 3.5:
            warnings.append(f"Possible excessive harshness (batch mean={s_mean} < 3.5)")
        if band_mismatches:
            warnings.append(
                f"Score/verdict band tension on {len(band_mismatches)} builds: {', '.join(band_mismatches[:6])}"
            )

    return {
        "ok": len(errors) == 0,
        "path": str(path),
        "advisor": advisor,
        "batch": batch,
        "errors": errors,
        "warnings": warnings,
        "stats": stats,
        "data": data if len(errors) == 0 else None,
    }


def validate_compiler_synthesis(
    base_dir: Path,
    manifest: dict[str, Any],
) -> dict[str, Any]:
    """Validate optional ``staging/compiler_synthesis.json``."""
    path = synthesis_path_for(base_dir)
    errors: list[str] = []
    if not path.exists():
        return {"present": False, "ok": True, "path": str(path), "errors": [], "data": None}
    try:
        data = _load_json(path)
    except Exception as exc:
        return {"present": True, "ok": False, "path": str(path), "errors": [f"Invalid JSON: {exc}"], "data": None}

    if not isinstance(data, dict) or not isinstance(data.get("syntheses"), dict):
        return {
            "present": True,
            "ok": False,
            "path": str(path),
            "errors": ["compiler_synthesis.json must contain a top-level 'syntheses' object"],
            "data": None,
        }

    expected_ids = [b["id"] for b in manifest["builds"]]
    expected_set = set(expected_ids)
    syn_map = data["syntheses"]
    actual_set = set(syn_map.keys())
    missing = [cid for cid in expected_ids if cid not in actual_set]
    extra = sorted(actual_set - expected_set)
    if missing:
        errors.append(f"compiler_synthesis.json: missing {len(missing)} build IDs: {missing[:10]}")
    if extra:
        errors.append(f"compiler_synthesis.json: unexpected {len(extra)} extra build IDs: {extra[:10]}")

    allowed_syn_keys = {"en", "vi", "headline_en", "priority_actions"}
    for cid in expected_ids:
        if cid not in syn_map:
            continue
        entry = syn_map[cid]
        prefix = f"compiler_synthesis.json:{cid}"
        if not isinstance(entry, dict):
            errors.append(f"{prefix}: entry must be an object")
            continue
        extra_k = sorted(set(entry.keys()) - allowed_syn_keys)
        if extra_k:
            errors.append(f"{prefix}: unexpected keys {extra_k}")
        _validate_string(entry.get("en"), f"{prefix}.en", 30, errors)
        _validate_string(entry.get("vi"), f"{prefix}.vi", 30, errors)
        if "headline_en" in entry and entry["headline_en"] is not None:
            _validate_string(entry.get("headline_en"), f"{prefix}.headline_en", 10, errors)
        _validate_string_list(entry.get("priority_actions"), f"{prefix}.priority_actions", 1, 4, 10, errors)

    return {
        "present": True,
        "ok": len(errors) == 0,
        "path": str(path),
        "errors": errors,
        "data": syn_map if len(errors) == 0 else None,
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


def _default_headline(reviews_by_adv: dict[str, dict[str, Any]], composite_score: float, verdict: str) -> str:
    # Pick concise first sentence from game-master or poe-vet summary as clean default takeaway
    for pref in ("game-master", "poe-vet", "lore-advisor", "sts-vet", "autobattler-vet"):
        s = str((reviews_by_adv.get(pref) or {}).get("summary") or "").strip()
        if s:
            first = re.split(r"(?<=[.!?])\s+", s, maxsplit=1)[0].strip()
            if len(first) > 120:
                first = first[:117].rstrip() + "..."
            return first
    return f"Composite {composite_score:.2f} ({verdict})"


def _md_escape(text: str) -> str:
    return text.replace("|", "\\|").replace("\n", " ").strip()


def compile_reviews(base_dir: Path) -> tuple[bool, dict[str, Any]]:
    """Validate all 5x2 advisor batch files (+ optional synthesis) and compile all outputs."""
    manifest = load_manifest(base_dir)
    data_path = base_dir / "packets" / "pilot50_data.json"
    if not data_path.exists():
        raise FileNotFoundError(f"Missing packet data: {data_path}")
    packets_payload = _load_json(data_path)
    packets_by_id: dict[str, dict[str, Any]] = {
        pk["character"]["id"]: pk for pk in (packets_payload.get("packets") or [])
    }

    # Step 1: Strictly validate all 5 advisors x 2 batches
    all_reports: list[dict[str, Any]] = []
    reviews_matrix: dict[str, dict[str, dict[str, Any]]] = {}  # cast_id -> advisor -> review
    total_errors = 0

    for adv in ADVISOR_IDS:
        for batch in ("batch_01", "batch_02"):
            rep = validate_advisor_batch(base_dir, manifest, adv, batch)
            all_reports.append(rep)
            if not rep["ok"]:
                total_errors += len(rep["errors"])
            else:
                for cid, rev in rep["data"]["reviews"].items():
                    reviews_matrix.setdefault(cid, {})[adv] = {
                        "score": round(float(rev["score"]), 1),
                        "verdict": str(rev["verdict"]),
                        "strengths": [str(x).strip() for x in rev["strengths"]],
                        "weaknesses": [str(x).strip() for x in rev["weaknesses"]],
                        "improvements": [str(x).strip() for x in rev["improvements"]],
                        "summary": str(rev["summary"]).strip(),
                    }

    # Step 2: Validate optional compiler synthesis if present
    syn_res = validate_compiler_synthesis(base_dir, manifest)
    if not syn_res["ok"]:
        total_errors += len(syn_res["errors"])

    if total_errors > 0:
        return False, {"reports": all_reports, "synthesis": syn_res, "total_errors": total_errors}

    syn_map: dict[str, dict[str, Any]] = syn_res["data"] or {}
    has_synthesis = bool(syn_res["present"] and syn_map)

    # Step 3: Assemble per-build compiled records
    compiled_builds: list[dict[str, Any]] = []
    for m_entry in manifest["builds"]:
        cid = m_entry["id"]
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

        syn_entry = syn_map.get(cid)
        if syn_entry:
            synthesis_obj = {
                "status": "complete",
                "en": str(syn_entry["en"]).strip(),
                "vi": str(syn_entry["vi"]).strip(),
                "priority_actions": [str(x).strip() for x in syn_entry["priority_actions"]],
            }
            top_improvements = list(synthesis_obj["priority_actions"])
            headline_en = str(syn_entry.get("headline_en") or "").strip() or _default_headline(revs, composite, consensus)
        else:
            synthesis_obj = {
                "status": "pending_compiler_synthesis",
                "en": "",
                "vi": "",
                "priority_actions": [],
            }
            top_improvements = [
                f"[{ADVISOR_LABELS[adv][0]}] {revs[adv]['improvements'][0]}" for adv in ADVISOR_IDS
            ]
            headline_en = _default_headline(revs, composite, consensus)

        compiled_builds.append(
            {
                "rank": 0,  # assigned after deterministic sort
                "pilot_index": pk["pilot_index"],
                "id": cid,
                "name": c["name"],
                "name_han": c["name_han"],
                "pilot_group": pk["pilot_group"],
                "batch": pk["batch"],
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
                "headline_en": headline_en,
                "top_improvements": top_improvements,
                "synthesis": synthesis_obj,
                "reviews": revs,
            }
        )

    # Deterministic Master Ranking sort
    compiled_builds.sort(
        key=lambda b: (
            -b["composite_score"],
            -b["build_level"],
            -b["synergy_coherence"],
            -(b["elo"] if b["elo"] is not None else -1.0),
            b["id"],
        )
    )
    for r_idx, b in enumerate(compiled_builds, start=1):
        b["rank"] = r_idx

    # Summary statistics
    grade_dist = {g: sum(1 for b in compiled_builds if b["tier_grade"] == g) for g, _ in GRADE_THRESHOLDS}
    verdict_dist = {v: sum(1 for b in compiled_builds if b["consensus_verdict"] == v) for v in VALID_VERDICTS}

    group_stats: dict[str, dict[str, Any]] = {}
    for grp in ("apex_lv9", "mastercraft_lv8", "flagship_heroine", "flagged_trap", "additional"):
        gb = [b for b in compiled_builds if b["pilot_group"] == grp]
        if not gb:
            continue
        vals = [b["composite_score"] for b in gb]
        group_stats[grp] = {
            "count": len(gb),
            "mean_composite": round(statistics.mean(vals), 2),
            "median_composite": round(statistics.median(vals), 2),
            "min_composite": min(vals),
            "max_composite": max(vals),
        }

    advisor_stats: dict[str, dict[str, Any]] = {}
    for adv in ADVISOR_IDS:
        vals = [b["advisor_scores"][adv] for b in compiled_builds]
        v_cnts = {v: sum(1 for b in compiled_builds if b["advisor_verdicts"][adv] == v) for v in VALID_VERDICTS}
        advisor_stats[adv] = {
            "mean": round(statistics.mean(vals), 2),
            "median": round(statistics.median(vals), 2),
            "stdev": round(statistics.pstdev(vals), 2),
            "min": min(vals),
            "max": max(vals),
            "verdict_counts": v_cnts,
        }

    composites = [b["composite_score"] for b in compiled_builds]
    spreads = [b["advisor_spread"] for b in compiled_builds]

    compiled_payload: dict[str, Any] = {
        "schema_version": 1,
        "pilot_count": len(compiled_builds),
        "advisors": list(ADVISOR_IDS),
        "has_compiler_synthesis": has_synthesis,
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
            "advisor_stats": advisor_stats,
        },
        "ranking_ids": [b["id"] for b in compiled_builds],
        "builds": compiled_builds,
    }

    # Step 4: Write pilot50_compiled.json, PILOT50-RANKING.md, and 50 individual reports
    compiled_json_path = base_dir / "pilot50_compiled.json"
    ranking_md_path = base_dir / "PILOT50-RANKING.md"
    reports_dir = base_dir / "reports"
    reports_dir.mkdir(parents=True, exist_ok=True)

    compiled_json_path.write_text(
        json.dumps(compiled_payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    ranking_md_path.write_text(_render_ranking_md(compiled_payload), encoding="utf-8", newline="\n")

    for b in compiled_builds:
        rep_path = reports_dir / f"{b['id']}.md"
        rep_path.write_text(_render_build_report_md(b), encoding="utf-8", newline="\n")

    return True, {
        "reports": all_reports,
        "synthesis": syn_res,
        "compiled_json": str(compiled_json_path),
        "ranking_md": str(ranking_md_path),
        "reports_dir": str(reports_dir),
        "reports_count": len(compiled_builds),
        "summary_stats": compiled_payload["summary_stats"],
    }


def _render_ranking_md(payload: dict[str, Any]) -> str:
    stats = payload["summary_stats"]
    builds = payload["builds"]
    lines: list[str] = [
        "# Pilot 50 Master Build Quality Ranking",
        "",
        f"Compiled from **5 specialist advisors × {payload['pilot_count']} ground-truth build dossiers = {payload['pilot_count'] * 5} individual reviews**.",
        f"Compiler bilingual synthesis merged: `{'YES' if payload['has_compiler_synthesis'] else 'PENDING'}`.",
        "",
        "## Overview",
        f"- **Composite Mean / Median / Stdev:** `{stats['overall_mean']:.2f}` / `{stats['overall_median']:.2f}` / `{stats['overall_stdev']:.2f}`",
        f"- **Mean / Max Advisor Spread (`max - min`):** `{stats['mean_spread']:.2f}` / `{stats['max_spread']:.2f}`",
        "- **Tier Grades (`S >= 8.8`, `A >= 7.8`, `B >= 6.6`, `C >= 5.2`, `D < 5.2`):** "
        + " · ".join(f"**{g}**: {stats['grade_distribution'][g]}" for g, _ in GRADE_THRESHOLDS),
        "- **Consensus Verdicts:** "
        + " · ".join(f"`{v}`: {stats['verdict_distribution'][v]}" for v in VALID_VERDICTS),
        "",
        "## Master Ranking Table (1–50)",
        "| Rank | Grade | Build | Group | Realm | BL | Elo (Realm%) | Lore | GM | PoE | StS | AB | Comp | Sprd | Verdict | Top Takeaway |",
        "|---:|:---:|---|---|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---|---|",
    ]
    for b in builds:
        sc = b["advisor_scores"]
        elo_s = f"{b['elo']:.0f} ({b['realm_elo_pct']*100:.0f}%)" if b["elo"] is not None else "-"
        link = f"[{_md_escape(b['name'])}](reports/{b['id']}.md) (`{b['id']}`)"
        lines.append(
            f"| {b['rank']:02d} | **{b['tier_grade']}** | {link} | `{b['pilot_group']}` | `{b['realm']}` | "
            f"{b['build_level']} | {elo_s} | "
            f"{sc['lore-advisor']:.1f} | {sc['game-master']:.1f} | {sc['poe-vet']:.1f} | "
            f"{sc['sts-vet']:.1f} | {sc['autobattler-vet']:.1f} | **{b['composite_score']:.2f}** | "
            f"{b['advisor_spread']:.1f} | `{b['consensus_verdict']}` | {_md_escape(b['headline_en'])} |"
        )
    lines.append("")

    lines.append("## Breakdown by Pilot Group")
    lines.append("| Pilot Group | Count | Mean | Median | Min | Max |")
    lines.append("|---|---:|---:|---:|---:|---:|")
    for grp, gs in stats["group_stats"].items():
        lines.append(
            f"| `{grp}` | {gs['count']} | {gs['mean_composite']:.2f} | {gs['median_composite']:.2f} | "
            f"{gs['min_composite']:.2f} | {gs['max_composite']:.2f} |"
        )
    lines.append("")

    lines.append("## Advisor Calibration Summary")
    lines.append("| Advisor | Mean | Median | Stdev | Min | Max | Masterpiece | Strong | Solid | Flawed | Broken |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
    for adv in ADVISOR_IDS:
        ast = stats["advisor_stats"][adv]
        vc = ast["verdict_counts"]
        lines.append(
            f"| `{adv}` ({ADVISOR_LABELS[adv][1]}) | {ast['mean']:.2f} | {ast['median']:.2f} | {ast['stdev']:.2f} | "
            f"{ast['min']:.1f} | {ast['max']:.1f} | {vc['masterpiece']} | {vc['strong']} | {vc['solid']} | "
            f"{vc['flawed']} | {vc['broken']} |"
        )
    lines.append("")

    lines.append("## Highest Panelist Disagreement (Top 10 by Spread)")
    lines.append("| Rank | Build | Composite | Spread | Lore | GM | PoE | StS | AB | Verdict |")
    lines.append("|---:|---|---:|---:|---:|---:|---:|---:|---:|---|")
    most_div = sorted(builds, key=lambda b: (-b["advisor_spread"], -b["advisor_stdev"], b["rank"]))[:10]
    for b in most_div:
        sc = b["advisor_scores"]
        lines.append(
            f"| {b['rank']:02d} | [{_md_escape(b['name'])}](reports/{b['id']}.md) (`{b['id']}`) | "
            f"{b['composite_score']:.2f} | **{b['advisor_spread']:.1f}** | "
            f"{sc['lore-advisor']:.1f} | {sc['game-master']:.1f} | {sc['poe-vet']:.1f} | "
            f"{sc['sts-vet']:.1f} | {sc['autobattler-vet']:.1f} | `{b['consensus_verdict']}` |"
        )
    lines.append("")
    return "\n".join(lines)


def _render_build_report_md(b: dict[str, Any]) -> str:
    han = f" ({b['name_han']})" if b["name_han"] else ""
    elo_s = f"{b['elo']:.1f} (Global #{b['global_rank'] or '-'}, {b['realm_elo_pct']*100:.1f}% realm)" if b["elo"] is not None else "-"
    lines: list[str] = [
        f"# Rank #{b['rank']:02d} [{b['tier_grade']}] — {b['name']}{han} (`{b['id']}`)",
        "",
        f"- **Composite Score:** **{b['composite_score']:.2f} / 10.0** · **Grade:** `{b['tier_grade']}` · "
        f"**Consensus Verdict:** `{b['consensus_verdict']}` · **Advisor Spread:** `{b['advisor_spread']:.1f}` (stdev `{b['advisor_stdev']:.2f}`)",
        f"- **Profile:** Pilot Group `{b['pilot_group']}` (`{b['batch']}`, #{b['pilot_index']:02d}) · "
        f"Realm `{b['realm']}` ({b['realm_label']} s{b['stage']}) · Tier `{b['tier']}` · "
        f"Sect `{b['sect_name']}` · Archetype `{b['archetype']}` · BL `{b['build_level']}` / CL `{b['content_level']}`",
        f"- **Engine Diagnostics:** Elo {elo_s} · Focal `{b['focal_tag'] or '-'}` ({b['focal_layers']}L) · "
        f"Coherence `{b['synergy_coherence']*100:.1f}%` (`{b['scoped_mods_matched']}` matched / `{b['scoped_mods_dead']}` dead) · "
        f"Stripped by `only_tag`: `{b['only_tag_stripped_count']}` · Mimic: `{b['mimic_rating']}`",
        f"- **Synergy Summary:** {b['synergy_summary']}",
        "",
        "## 5-Advisor Scoreboard",
        "| Advisor | Score | Verdict | Summary |",
        "|---|---:|---|---|",
    ]
    for adv in ADVISOR_IDS:
        r = b["reviews"][adv]
        lines.append(
            f"| **{ADVISOR_LABELS[adv][1]}** (`{adv}`) | **{r['score']:.1f}** | `{r['verdict']}` | {_md_escape(r['summary'])} |"
        )
    lines.append("")

    syn = b["synthesis"]
    lines.append("## Executive Synthesis & Priority Improvements")
    if syn["status"] == "complete":
        lines.append(f"**EN:** {syn['en']}")
        lines.append("")
        lines.append(f"**VI:** {syn['vi']}")
        lines.append("")
        lines.append("### Priority Action Plan")
        for idx, act in enumerate(syn["priority_actions"], start=1):
            lines.append(f"{idx}. {act}")
    else:
        lines.append("*(Pending `@compiler` bilingual synthesis — showing top improvement from each panelist)*")
        lines.append("")
        for idx, act in enumerate(b["top_improvements"], start=1):
            lines.append(f"{idx}. {act}")
    lines.append("")

    lines.append("## Detailed Panelist Reviews")
    for adv in ADVISOR_IDS:
        r = b["reviews"][adv]
        lines.append(f"### {ADVISOR_LABELS[adv][1]} (`{adv}`) — {r['score']:.1f}/10 (`{r['verdict']}`)")
        lines.append(r["summary"])
        lines.append("")
        lines.append("- **Strengths:**")
        for s in r["strengths"]:
            lines.append(f"  - {s}")
        if r["weaknesses"]:
            lines.append("- **Weaknesses:**")
            for w in r["weaknesses"]:
                lines.append(f"  - {w}")
        else:
            lines.append("- **Weaknesses:** none noted")
        lines.append("- **Recommended Improvements:**")
        for imp in r["improvements"]:
            lines.append(f"  - {imp}")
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


def _print_batch_report(rep: dict[str, Any]) -> None:
    adv = rep.get("advisor", "?")
    batch = rep.get("batch", "?")
    status = "PASS" if rep["ok"] else "FAIL"
    st = rep.get("stats") or {}
    spread_s = (
        f"n={st['count']} min={st['min']:.1f} max={st['max']:.1f} mean={st['mean']:.2f} "
        f"med={st['median']:.2f} stdev={st['stdev']:.2f} verdicts={st['verdicts']}"
        if st
        else "no scores"
    )
    print(f"[{status}] {adv:16s} {batch:8s} | {spread_s}")
    for w in rep.get("warnings") or []:
        print(f"  WARN : {w}")
    for e in rep.get("errors") or []:
        print(f"  ERROR: {e}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Validate Pilot 50 build review staging files and compile final ranking & reports."
    )
    parser.add_argument(
        "--base-dir",
        type=Path,
        default=DEFAULT_BASE_DIR,
        help=f"Base cast-reviews directory (default: {DEFAULT_BASE_DIR}).",
    )
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument(
        "--check-advisor",
        type=str,
        choices=ADVISOR_IDS,
        help="Validate a single advisor's staging file (requires --batch).",
    )
    mode.add_argument(
        "--check-all",
        action="store_true",
        help="Validate all 5 advisors x 2 batches (250 individual reviews).",
    )
    mode.add_argument(
        "--check-synthesis",
        action="store_true",
        help="Validate staging/compiler_synthesis.json.",
    )
    mode.add_argument(
        "--compile",
        action="store_true",
        help="Validate all 5x2 batches (+ optional synthesis) and compile JSON, Master Ranking, and 50 reports.",
    )
    parser.add_argument(
        "--batch",
        type=str,
        choices=tuple(BATCH_SLUGS.keys()),
        help="Batch name for --check-advisor (batch_01 or batch_02).",
    )

    args = parser.parse_args(argv)
    base_dir: Path = args.base_dir

    if args.check_advisor:
        if not args.batch:
            parser.error("--check-advisor requires --batch (batch_01 or batch_02)")
        manifest = load_manifest(base_dir)
        rep = validate_advisor_batch(base_dir, manifest, args.check_advisor, args.batch)
        _print_batch_report(rep)
        return 0 if rep["ok"] else 1

    if args.check_synthesis:
        manifest = load_manifest(base_dir)
        syn_res = validate_compiler_synthesis(base_dir, manifest)
        if not syn_res["present"]:
            print(f"[MISSING] {syn_res['path']} does not exist")
            return 1
        if syn_res["ok"]:
            print(f"[PASS] compiler_synthesis.json validated cleanly ({len(syn_res['data'])} builds)")
            return 0
        print(f"[FAIL] compiler_synthesis.json ({len(syn_res['errors'])} errors):")
        for e in syn_res["errors"]:
            print(f"  ERROR: {e}")
        return 1

    if args.check_all:
        manifest = load_manifest(base_dir)
        all_ok = True
        total_reviews = 0
        for adv in ADVISOR_IDS:
            for batch in ("batch_01", "batch_02"):
                rep = validate_advisor_batch(base_dir, manifest, adv, batch)
                _print_batch_report(rep)
                if rep["ok"]:
                    total_reviews += rep["stats"].get("count", 0)
                else:
                    all_ok = False
        print(
            f"\nSummary: {'ALL PASS' if all_ok else 'FAILED'} "
            f"({total_reviews}/{manifest['pilot_count'] * len(ADVISOR_IDS)} validated reviews)"
        )
        return 0 if all_ok else 1

    if args.compile:
        ok, res = compile_reviews(base_dir)
        for rep in res["reports"]:
            _print_batch_report(rep)
        syn = res["synthesis"]
        if syn["present"] and not syn["ok"]:
            print(f"[FAIL] compiler_synthesis.json ({len(syn['errors'])} errors):")
            for e in syn["errors"]:
                print(f"  ERROR: {e}")
        if not ok:
            print(f"\nCompile aborted: {res['total_errors']} validation error(s) found.")
            return 1
        print("\nCompile succeeded:")
        print(f"  compiled_json : {res['compiled_json']}")
        print(f"  ranking_md    : {res['ranking_md']}")
        print(f"  reports_dir   : {res['reports_dir']} ({res['reports_count']} individual reports)")
        print(f"  synthesis     : {'merged' if syn['present'] else 'pending_compiler_synthesis'}")
        return 0

    return 1


if __name__ == "__main__":
    raise SystemExit(main())
