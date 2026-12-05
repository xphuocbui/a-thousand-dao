#!/usr/bin/env python3
"""Deterministic idempotent merger for Task 7 Story Polish Pass (2026-12-05).

Merges all 5 validated Neon-High polish batches in
`design/world/depth/task7_polish_2026_12_05/polish_batch_01..05.json`
(14 + 14 + 14 + 13 + 13 = 68 stories, 243 events, 311 EN L10n records)
in-place into live data and L10n overlays:
  1. `assets/data/events_stories.json` (160 stories / 371 events unchanged in count,
     68 stories & 243 events upgraded in-place preserving exact list order)
  2. `assets/data/l10n/vi/events_stories.json` (synced from updated VI base records)
  3. `assets/data/l10n/en/events_stories.json` (all 311 updated EN records upserted)

Hard verification guards (fail loudly with exit 1):
  - All 68 story_ids and 243 event_ids are disjoint across batches and exist in live data.
  - 100% of original `set_flag`, `has_flag`, and `fail_flags` strings across all
    68 stories and 243 events are preserved (zero dropped flags).
  - Choice count parity between upgraded base events and EN L10n records.
  - Zero bare Hán-Việt realm names in EN records; Glossary C2 (`Kim Đan` -> `Kết Đan`) clean in VI.
  - Complete VI and EN coverage for all 160 stories + 371 events (531/531 records).

Usage:
  python -I tools/design/world/merge_task7_story_polish_2026_12_05.py --dry-run
  python -I tools/design/world/merge_task7_story_polish_2026_12_05.py
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
BATCH_DIR = REPO_ROOT / "design" / "world" / "depth" / "task7_polish_2026_12_05"
DATA_DIR = REPO_ROOT / "assets" / "data"
L10N_VI_DIR = DATA_DIR / "l10n" / "vi"
L10N_EN_DIR = DATA_DIR / "l10n" / "en"

BATCH_FILES = [f"polish_batch_0{i}.json" for i in range(1, 6)]
EXPECTED_BATCH_STORIES = 68
EXPECTED_BATCH_EVENTS = 243
EXPECTED_BATCH_EN_RECS = 311
EXPECTED_TOTAL_STORIES = 160
EXPECTED_TOTAL_EVENTS = 371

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


def _load(path: Path) -> Any:
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def _save_json(path: Path, data: Any, indent: int = 2) -> None:
    text = json.dumps(data, ensure_ascii=False, indent=indent) + "\n"
    path.write_text(text, encoding="utf-8")


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _sanitize_vi_c2(text: str) -> str:
    """Replace forbidden Realm 2 alias 'Kim Đan' with canonical 'Kết Đan' (Glossary Rule C2)."""
    s = text.replace("kết thành Kim Đan", "ngưng tụ Kết Đan")
    s = s.replace("Kết Thành Kim Đan", "Thành Tựu Kết Đan")
    s = s.replace("ngưng kết Kim Đan", "ngưng tụ Kết Đan")
    s = s.replace("Kim Đan", "Kết Đan")
    return s


def _sanitize_obj_c2(obj: Any) -> Any:
    if isinstance(obj, str):
        return _sanitize_vi_c2(obj)
    if isinstance(obj, list):
        return [_sanitize_obj_c2(x) for x in obj]
    if isinstance(obj, dict):
        return {k: _sanitize_obj_c2(v) for k, v in obj.items()}
    return obj


def _check_en_bare_hv(obj: Any, label: str, errors: list[str]) -> None:
    if isinstance(obj, str):
        m = BARE_HV_REALM_RE.search(obj)
        if m:
            errors.append(f"Bare HV realm {m.group(0)!r} in EN text at {label}")
    elif isinstance(obj, list):
        for i, item in enumerate(obj):
            _check_en_bare_hv(item, f"{label}[{i}]", errors)
    elif isinstance(obj, dict):
        for k, v in obj.items():
            if k in ("id", "story_id", "event_id", "flag", "fail_flags"):
                continue
            _check_en_bare_hv(v, f"{label}.{k}", errors)


def _collect_flags(obj: Any) -> tuple[set[str], set[str], set[str]]:
    """Return (set_flags, has_flags, fail_flags) referenced anywhere inside obj."""
    set_flags: set[str] = set()
    has_flags: set[str] = set()
    fail_flags: set[str] = set()

    def walk(x: Any) -> None:
        if isinstance(x, dict):
            node_type = x.get("type")
            flag_val = x.get("flag")
            if isinstance(flag_val, str) and flag_val:
                if node_type == "set_flag":
                    set_flags.add(flag_val)
                elif node_type == "has_flag":
                    has_flags.add(flag_val)
            for k, v in x.items():
                if k == "set_flag" and isinstance(v, str) and v:
                    set_flags.add(v)
                elif k == "has_flag" and isinstance(v, str) and v:
                    has_flags.add(v)
                elif k == "fail_flags" and isinstance(v, list):
                    for item in v:
                        if isinstance(item, str) and item:
                            fail_flags.add(item)
                walk(v)
        elif isinstance(x, list):
            for item in x:
                walk(item)

    walk(obj)
    return set_flags, has_flags, fail_flags


def _normalize_story_or_event_l10n(
    rec: dict[str, Any], *, keep_choices: bool = True, sanitize_c2: bool = True
) -> dict[str, Any]:
    """Normalize a story or story-event L10n record matching merge_act6_2026_12_05.py."""
    clean = _sanitize_vi_c2 if sanitize_c2 else (lambda s: s)
    out: dict[str, Any] = {}
    if "name" in rec and "title" not in rec:
        for fld in ("name", "log_done", "log_failed", "log_timeout"):
            if fld in rec and isinstance(rec[fld], str):
                out[fld] = clean(rec[fld])
        return out

    for fld in ("title", "text", "log"):
        if fld in rec and isinstance(rec[fld], str):
            out[fld] = clean(rec[fld])

    if keep_choices and isinstance(rec.get("choices"), list):
        norm_choices: list[dict[str, Any]] = []
        for ch in rec["choices"]:
            if not isinstance(ch, dict):
                continue
            nc: dict[str, Any] = {}
            if isinstance(ch.get("label"), str):
                nc["label"] = clean(ch["label"])
            for outcome_key, flat_key in (("success", "success_text"), ("failure", "failure_text")):
                if isinstance(ch.get(outcome_key), dict) and isinstance(ch[outcome_key].get("text"), str):
                    nc[outcome_key] = {"text": clean(ch[outcome_key]["text"])}
                elif isinstance(ch.get(flat_key), str):
                    nc[outcome_key] = {"text": clean(ch[flat_key])}
            norm_choices.append(nc)
        if norm_choices:
            out["choices"] = norm_choices
    return out


def run_merge(*, dry_run: bool) -> int:
    es_path = DATA_DIR / "events_stories.json"
    es_vi_path = L10N_VI_DIR / "events_stories.json"
    es_en_path = L10N_EN_DIR / "events_stories.json"

    hashes_before = {
        "events_stories": _sha256(es_path),
        "l10n_vi": _sha256(es_vi_path),
        "l10n_en": _sha256(es_en_path),
    }

    es = _load(es_path)
    es_vi = _load(es_vi_path)
    es_en = _load(es_en_path)

    live_story_idx: dict[str, int] = {str(s["id"]): i for i, s in enumerate(es["stories"])}
    live_event_idx: dict[str, int] = {str(e["id"]): i for i, e in enumerate(es["events"])}

    errors: list[str] = []

    if len(es["stories"]) != EXPECTED_TOTAL_STORIES:
        errors.append(f"Expected {EXPECTED_TOTAL_STORIES} live stories, found {len(es['stories'])}")
    if len(es["events"]) != EXPECTED_TOTAL_EVENTS:
        errors.append(f"Expected {EXPECTED_TOTAL_EVENTS} live events, found {len(es['events'])}")

    incoming_stories: dict[str, dict[str, Any]] = {}
    incoming_events: dict[str, dict[str, Any]] = {}
    incoming_en: dict[str, dict[str, Any]] = {}

    for fname in BATCH_FILES:
        bpath = BATCH_DIR / fname
        if not bpath.is_file():
            errors.append(f"Missing batch file: {bpath}")
            continue
        batch = _load(bpath)
        en_recs = batch.get("en_l10n", {}).get("records", {})
        if not isinstance(en_recs, dict):
            errors.append(f"{fname}: en_l10n.records missing or not a dict")
            en_recs = {}

        for raw_s in batch.get("stories", []):
            sid = str(raw_s.get("id", "")).strip()
            if not sid:
                errors.append(f"{fname}: story missing id")
                continue
            if sid in incoming_stories:
                errors.append(f"{fname}: duplicate story_id {sid!r} across batches")
                continue
            if sid not in live_story_idx:
                errors.append(f"{fname}: story_id {sid!r} does not exist in live events_stories.json")
                continue
            incoming_stories[sid] = _sanitize_obj_c2(copy.deepcopy(raw_s))

        for raw_e in batch.get("events", []):
            eid = str(raw_e.get("id", "")).strip()
            if not eid:
                errors.append(f"{fname}: event missing id")
                continue
            if eid in incoming_events:
                errors.append(f"{fname}: duplicate event_id {eid!r} across batches")
                continue
            if eid not in live_event_idx:
                errors.append(f"{fname}: event_id {eid!r} does not exist in live events_stories.json")
                continue
            incoming_events[eid] = _sanitize_obj_c2(copy.deepcopy(raw_e))

        for rid, rec in en_recs.items():
            if rid in incoming_en:
                errors.append(f"{fname}: duplicate en_l10n record {rid!r} across batches")
                continue
            incoming_en[rid] = copy.deepcopy(rec)

    if len(incoming_stories) != EXPECTED_BATCH_STORIES:
        errors.append(f"Expected {EXPECTED_BATCH_STORIES} batch stories, got {len(incoming_stories)}")
    if len(incoming_events) != EXPECTED_BATCH_EVENTS:
        errors.append(f"Expected {EXPECTED_BATCH_EVENTS} batch events, got {len(incoming_events)}")
    if len(incoming_en) != EXPECTED_BATCH_EN_RECS:
        errors.append(f"Expected {EXPECTED_BATCH_EN_RECS} batch EN records, got {len(incoming_en)}")

    expected_en_keys = set(incoming_stories.keys()) | set(incoming_events.keys())
    if set(incoming_en.keys()) != expected_en_keys:
        missing_en = sorted(expected_en_keys - set(incoming_en.keys()))
        extra_en = sorted(set(incoming_en.keys()) - expected_en_keys)
        if missing_en:
            errors.append(f"Missing EN records for upgraded IDs: {missing_en[:10]}")
        if extra_en:
            errors.append(f"Unexpected extra EN records not in upgraded IDs: {extra_en[:10]}")

    # Guard: 100% flag preservation across all 68 stories and 243 events
    total_set_flags_checked = 0
    total_has_flags_checked = 0
    total_fail_flags_checked = 0

    for sid, new_s in incoming_stories.items():
        old_s = es["stories"][live_story_idx[sid]]
        o_set, o_has, o_fail = _collect_flags(old_s)
        n_set, n_has, n_fail = _collect_flags(new_s)
        total_set_flags_checked += len(o_set)
        total_has_flags_checked += len(o_has)
        total_fail_flags_checked += len(o_fail)
        if not o_set.issubset(n_set):
            errors.append(f"FLAG LOSS in story {sid}: dropped set_flag {sorted(o_set - n_set)}")
        if not o_has.issubset(n_has):
            errors.append(f"FLAG LOSS in story {sid}: dropped has_flag {sorted(o_has - n_has)}")
        if not o_fail.issubset(n_fail):
            errors.append(f"FLAG LOSS in story {sid}: dropped fail_flags {sorted(o_fail - n_fail)}")

    for eid, new_e in incoming_events.items():
        old_e = es["events"][live_event_idx[eid]]
        o_set, o_has, o_fail = _collect_flags(old_e)
        n_set, n_has, n_fail = _collect_flags(new_e)
        total_set_flags_checked += len(o_set)
        total_has_flags_checked += len(o_has)
        total_fail_flags_checked += len(o_fail)
        if not o_set.issubset(n_set):
            errors.append(f"FLAG LOSS in event {eid}: dropped set_flag {sorted(o_set - n_set)}")
        if not o_has.issubset(n_has):
            errors.append(f"FLAG LOSS in event {eid}: dropped has_flag {sorted(o_has - n_has)}")
        if not o_fail.issubset(n_fail):
            errors.append(f"FLAG LOSS in event {eid}: dropped fail_flags {sorted(o_fail - n_fail)}")

        en_rec = incoming_en.get(eid)
        if isinstance(en_rec, dict):
            base_choices = len(new_e.get("choices", []))
            en_choices = len(en_rec.get("choices", []))
            if base_choices != en_choices:
                errors.append(f"Choice count mismatch on {eid}: base={base_choices} en={en_choices}")

    # Apply in-place upgrades preserving exact list order
    for sid, new_s in incoming_stories.items():
        es["stories"][live_story_idx[sid]] = new_s
        es_vi["records"][sid] = _normalize_story_or_event_l10n(new_s, keep_choices=False, sanitize_c2=True)
        if sid in incoming_en:
            rec_en = _normalize_story_or_event_l10n(incoming_en[sid], keep_choices=False, sanitize_c2=False)
            _check_en_bare_hv(rec_en, f"events_stories.en.{sid}", errors)
            es_en["records"][sid] = rec_en

    for eid, new_e in incoming_events.items():
        es["events"][live_event_idx[eid]] = new_e
        es_vi["records"][eid] = _normalize_story_or_event_l10n(new_e, keep_choices=True, sanitize_c2=True)
        if eid in incoming_en:
            rec_en = _normalize_story_or_event_l10n(incoming_en[eid], keep_choices=True, sanitize_c2=False)
            _check_en_bare_hv(rec_en, f"events_stories.en.{eid}", errors)
            es_en["records"][eid] = rec_en

    # Verify full 531/531 L10n coverage
    all_ids = {str(s["id"]) for s in es["stories"]} | {str(e["id"]) for e in es["events"]}
    for rid in sorted(all_ids):
        if rid not in es_vi["records"]:
            errors.append(f"events_stories VI l10n missing {rid!r}")
        if rid not in es_en["records"]:
            errors.append(f"events_stories EN l10n missing {rid!r}")

    if errors:
        print(f"MERGE FAILED with {len(errors)} error(s):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        f"Validated Task 7 Story Polish merge: "
        f"{len(incoming_stories)} stories, {len(incoming_events)} events, "
        f"{len(incoming_en)} EN records (totals: {len(es['stories'])} stories / "
        f"{len(es['events'])} events / {len(es_vi['records'])} VI / {len(es_en['records'])} EN)."
    )
    print(
        f"Flag preservation verified 100%: "
        f"set_flag={total_set_flags_checked}, has_flag={total_has_flags_checked}, "
        f"fail_flags={total_fail_flags_checked} (0 dropped)."
    )

    if dry_run:
        print("DRY RUN: no files written.")
        return 0

    _save_json(es_path, es)
    _save_json(es_vi_path, es_vi)
    _save_json(es_en_path, es_en)

    hashes_after = {
        "events_stories": _sha256(es_path),
        "l10n_vi": _sha256(es_vi_path),
        "l10n_en": _sha256(es_en_path),
    }
    changed = [k for k in hashes_before if hashes_before[k] != hashes_after[k]]
    print(f"Wrote 3 files (changed={len(changed)}): {changed if changed else '0 byte diffs (idempotent)'}")
    for k, h in hashes_after.items():
        print(f"  {k}: {h}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Merge Task 7 Story Polish batches into live data.")
    parser.add_argument("--dry-run", action="store_true", help="Validate without writing files.")
    args = parser.parse_args()
    return run_merge(dry_run=args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())
