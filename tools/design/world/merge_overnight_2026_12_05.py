#!/usr/bin/env python3
"""Deterministic serial merger for the 7 overnight staging packs (2026-12-05).

Merges `design/world/depth/overnight_2026_12_05/pack_*.json` into live `assets/data/`,
`assets/data/l10n/{en,vi}/`, and `design/world/cast_dao.json`.

Usage:
  python -I tools/design/world/merge_overnight_2026_12_05.py --dry-run
  python -I tools/design/world/merge_overnight_2026_12_05.py
"""
from __future__ import annotations

import argparse
import copy
import json
import os
import re
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "overnight_2026_12_05"
DATA_DIR = REPO_ROOT / "assets" / "data"
L10N_EN_DIR = DATA_DIR / "l10n" / "en"
L10N_VI_DIR = DATA_DIR / "l10n" / "vi"
CAST_DAO_PATH = REPO_ROOT / "design" / "world" / "cast_dao.json"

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

REALM_ORDER = ("luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than")

# Clean copy-ready fields for world_history.json["events"] records
WH_EVENT_ALLOWED_KEYS = (
    "id",
    "tier",
    "year",
    "kind",
    "people",
    "sects",
    "text_vi",
    "text_en",
    "place",
    "region",
    "famous",
    "feature",
    "item",
    "judgement",
    "secret",
    "slot",
    "story_kind",
    "tile",
    "war",
    "writ",
)

# Clean copy-ready fields for world_history.json["ties"]
WH_TIE_KEYS = ("a", "b", "kind", "s")


def _load(path: Path) -> Any:
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def _save_json(path: Path, data: Any, indent: int = 2) -> None:
    text = json.dumps(data, ensure_ascii=False, indent=indent) + "\n"
    path.write_text(text, encoding="utf-8")


def _normalize_event_l10n_record(rec: dict[str, Any], *, keep_choices: bool = False) -> dict[str, Any]:
    """Normalize an event/story/hook l10n record to match existing live overlay schemas.

    Live assets/data/l10n/{en,vi}/events_stories.json and events_hooks.json store:
      - story records: {name, log_done, log_failed, log_timeout}
      - event/hook records: {title, text, log} (plus optional normalized choices if keep_choices=True)
    """
    out: dict[str, Any] = {}
    if "name" in rec:
        for fld in ("name", "log_done", "log_failed", "log_timeout"):
            if fld in rec and isinstance(rec[fld], str):
                out[fld] = rec[fld]
        return out

    for fld in ("title", "text", "log"):
        if fld in rec and isinstance(rec[fld], str):
            out[fld] = rec[fld]

    if keep_choices and isinstance(rec.get("choices"), list):
        norm_choices: list[dict[str, Any]] = []
        for ch in rec["choices"]:
            if not isinstance(ch, dict):
                continue
            nc: dict[str, Any] = {}
            if isinstance(ch.get("label"), str):
                nc["label"] = ch["label"]
            for outcome_key, flat_key in (("success", "success_text"), ("failure", "failure_text")):
                if isinstance(ch.get(outcome_key), dict) and isinstance(ch[outcome_key].get("text"), str):
                    nc[outcome_key] = {"text": ch[outcome_key]["text"]}
                elif isinstance(ch.get(flat_key), str):
                    nc[outcome_key] = {"text": ch[flat_key]}
            norm_choices.append(nc)
        if norm_choices:
            out["choices"] = norm_choices
    return out


def _normalize_person_l10n(person: dict[str, Any], overlay: dict[str, Any]) -> dict[str, Any]:
    """Build a person.<key> l10n record matching live world_history.json l10n schema."""
    out: dict[str, Any] = {
        "name": str(overlay.get("name") or person.get("name", "")),
        "name_han": str(overlay.get("name_han") or person.get("name_han", "")),
        "gloss": str(overlay.get("gloss") or person.get("gloss", "")),
        "role": str(overlay.get("role") or person.get("role", "")),
    }
    for fld in ("appearance", "wants", "secret", "cause"):
        val = overlay.get(fld)
        if isinstance(val, str) and val.strip():
            out[fld] = val
    return out


def _build_cast_dao_entry(
    person: dict[str, Any],
    cb: dict[str, Any],
    dao_by_id: dict[str, dict[str, Any]],
    sect_names: dict[str, str],
) -> dict[str, Any]:
    """Create a design/world/cast_dao.json entry for a new living Ket Dan+ cast member."""
    way_id = str(cb.get("canonical_dao", "")).strip()
    ways_unlocked = list(cb.get("ways_unlocked") or [])
    alpha_way_id = str(ways_unlocked[0]).strip() if ways_unlocked else way_id
    if alpha_way_id not in dao_by_id:
        alpha_way_id = way_id
    way_rec = dao_by_id.get(way_id, {})
    alpha_rec = dao_by_id.get(alpha_way_id, {})
    sect_key = str(person.get("sect", "")).strip()
    return {
        "name": str(person.get("name", "")),
        "name_han": str(person.get("name_han", "")),
        "realm": str(person.get("realm", "")),
        "stage": int(person.get("stage", 0)),
        "tier": str(person.get("tier", "A")),
        "sect": sect_key,
        "sect_name": sect_names.get(sect_key, ""),
        "start_state": "held",
        "way_id": way_id,
        "way_name": str(way_rec.get("name", way_id)),
        "way_title": str(way_rec.get("title", "")),
        "way_gloss": str(way_rec.get("gloss", "")),
        "facet": str(cb.get("dao_facet", "")),
        "alpha_way_id": alpha_way_id,
        "alpha_way_name": str(alpha_rec.get("name", alpha_way_id)),
        "extra": "",
        "scripted_trigger": "",
        "awakening_moment": "",
        "rationale": str(cb.get("note", "")),
    }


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


def _recompute_living_by_realm(people: list[dict[str, Any]]) -> dict[str, int]:
    counts = {r: 0 for r in REALM_ORDER}
    for p in people:
        if p.get("alive"):
            rlm = str(p.get("realm", ""))
            counts[rlm] = counts.get(rlm, 0) + 1
    return counts


def run_merge(*, dry_run: bool) -> int:
    # Load all 7 staging packs
    p_ys = _load(STAGING_DIR / "pack_young_seeds.json")
    p_he = _load(STAGING_DIR / "pack_heroines.json")
    p_wp = _load(STAGING_DIR / "pack_world_places_chronicles.json")
    p_sw = _load(STAGING_DIR / "pack_scripted_world_events.json")
    p_ss = _load(STAGING_DIR / "pack_stories_seeds.json")
    p_sh = _load(STAGING_DIR / "pack_stories_heroines.json")
    p_hr = _load(STAGING_DIR / "pack_hooks_world_romance.json")

    # Load live base & l10n files
    wh = _load(DATA_DIR / "world_history.json")
    wh_en = _load(L10N_EN_DIR / "world_history.json")
    wh_vi = _load(L10N_VI_DIR / "world_history.json")

    wpl = _load(DATA_DIR / "world_place_lore.json")
    wpl_en = _load(L10N_EN_DIR / "world_place_lore.json")
    wpl_vi = _load(L10N_VI_DIR / "world_place_lore.json")

    wse = _load(DATA_DIR / "world_scripted_events.json")
    wse_en = _load(L10N_EN_DIR / "world_scripted_events.json")
    wse_vi = _load(L10N_VI_DIR / "world_scripted_events.json")

    es = _load(DATA_DIR / "events_stories.json")
    es_en = _load(L10N_EN_DIR / "events_stories.json")
    es_vi = _load(L10N_VI_DIR / "events_stories.json")

    eh = _load(DATA_DIR / "events_hooks.json")
    eh_en = _load(L10N_EN_DIR / "events_hooks.json")
    eh_vi = _load(L10N_VI_DIR / "events_hooks.json")

    dao_doc = _load(DATA_DIR / "dao.json")
    dao_by_id = {str(w["id"]): w for w in dao_doc.get("ways", []) if isinstance(w, dict) and w.get("id")}
    cast_dao = _load(CAST_DAO_PATH)

    before = {
        "people_total": len(wh["people"]),
        "living_cast": sum(1 for p in wh["people"] if p.get("alive")),
        "living_by_realm": dict(wh["living_cast_by_realm"]),
        "cast_builds": len(wh["cast_builds"]),
        "ties": len(wh["ties"]),
        "wh_events": len(wh["events"]),
        "wh_l10n_en": len(wh_en["records"]),
        "wh_l10n_vi": len(wh_vi["records"]),
        "world_place_lore": len(wpl["places"]),
        "world_scripted_events": len(wse["events"]),
        "wse_l10n_en": len(wse_en["records"]),
        "wse_l10n_vi": len(wse_vi["records"]),
        "stories": len(es["stories"]),
        "story_events": len(es["events"]),
        "es_l10n_en": len(es_en["records"]),
        "es_l10n_vi": len(es_vi["records"]),
        "hooks": len(eh["templates"]),
        "eh_l10n_en": len(eh_en["records"]),
        "eh_l10n_vi": len(eh_vi["records"]),
        "cast_dao": len(cast_dao["daos"]),
    }

    errors: list[str] = []

    # -------------------------------------------------------------------------
    # 1. Merge 16 young seeds + 16 heroines + 18 chronicles -> world_history
    # -------------------------------------------------------------------------
    existing_pkeys = {p["key"] for p in wh["people"]}
    existing_pnames = {p["name"] for p in wh["people"]}
    sect_names = {s["key"]: s["name"] for s in wh["sects"]}

    new_cast_items = list(p_ys["seeds"]) + list(p_he["heroines"])
    added_people = 0
    added_builds = 0
    added_ties = 0
    added_cast_dao = 0

    new_keys_seen: set[str] = set()
    for item in new_cast_items:
        person = copy.deepcopy(item["person"])
        cb = copy.deepcopy(item["cast_build"])
        key = str(person["key"])
        name = str(person["name"])

        if key in existing_pkeys or key in new_keys_seen:
            errors.append(f"Duplicate person key: {key}")
            continue
        if name in existing_pnames:
            errors.append(f"Duplicate person name: {key} ({name})")
            continue
        new_keys_seen.add(key)
        existing_pkeys.add(key)
        existing_pnames.add(name)

        wh["people"].append(person)
        added_people += 1

        if key in wh["cast_builds"]:
            errors.append(f"Duplicate cast_build key: {key}")
        else:
            wh["cast_builds"][key] = cb
            added_builds += 1

        # Mirror person.<key> into l10n/{en,vi}/world_history.json
        wh_en["records"][f"person.{key}"] = _normalize_person_l10n(person, item.get("l10n_en", {}))
        wh_vi["records"][f"person.{key}"] = _normalize_person_l10n(person, item.get("l10n_vi", {}))

        # Add KD+ living cast into design/world/cast_dao.json
        if person.get("alive") and person.get("realm") in ("ket_dan", "nguyen_anh", "hoa_than"):
            if key not in cast_dao["daos"]:
                entry = _build_cast_dao_entry(person, cb, dao_by_id, sect_names)
                if entry["way_id"] not in dao_by_id and entry["alpha_way_id"] not in dao_by_id:
                    errors.append(f"KD+ person {key} has unknown way_id={entry['way_id']} / alpha={entry['alpha_way_id']}")
                cast_dao["daos"][key] = entry
                added_cast_dao += 1

    # Append organic ties (strictly {a, b, kind, s}, deduping exact pairs/kind)
    existing_tie_sig = {(t["a"], t["b"], t["kind"]) for t in wh["ties"]}
    for item in new_cast_items:
        for raw_tie in item.get("ties", []):
            a, b, kind, s = str(raw_tie["a"]), str(raw_tie["b"]), str(raw_tie["kind"]), int(raw_tie["s"])
            if a not in existing_pkeys:
                errors.append(f"Tie references unknown person a={a}")
                continue
            if b not in existing_pkeys:
                errors.append(f"Tie references unknown person b={b}")
                continue
            if (a, b, kind) in existing_tie_sig:
                continue
            existing_tie_sig.add((a, b, kind))
            wh["ties"].append({"a": a, "b": b, "kind": kind, "s": s})
            added_ties += 1

    # Recompute living_cast_by_realm accurately
    wh["living_cast_by_realm"] = _recompute_living_by_realm(wh["people"])

    # Update cast_dao.json summary counts
    held_cnt = sum(1 for v in cast_dao["daos"].values() if v.get("start_state") == "held")
    scripted_cnt = sum(1 for v in cast_dao["daos"].values() if v.get("start_state") == "scripted")
    by_r = {"hoa_than": 0, "nguyen_anh": 0, "ket_dan": 0}
    distinct_ways: set[str] = set()
    for v in cast_dao["daos"].values():
        r = str(v.get("realm", ""))
        if r in by_r:
            by_r[r] += 1
        if v.get("way_id"):
            distinct_ways.add(str(v["way_id"]))
    cast_dao["summary"] = {
        "total": len(cast_dao["daos"]),
        "held": held_cnt,
        "scripted": scripted_cnt,
        "by_realm": by_r,
        "distinct_ways": len(distinct_ways),
    }

    # Insert 18 historical chronicles chronologically into world_history.json["events"]
    existing_wh_eids = {str(e["id"]) for e in wh["events"]}
    added_chronicles = 0
    for raw_ev in p_wp["historical_chronicles"]:
        eid = str(raw_ev["id"])
        if eid in existing_wh_eids:
            errors.append(f"Duplicate world_history event id: {eid}")
            continue
        existing_wh_eids.add(eid)
        clean_ev: dict[str, Any] = {}
        for k in WH_EVENT_ALLOWED_KEYS:
            if k in raw_ev and raw_ev[k] is not None:
                clean_ev[k] = copy.deepcopy(raw_ev[k])
        # Verify no bare Hán-Việt realm names in text_en
        m_hv = BARE_HV_REALM_RE.search(str(clean_ev.get("text_en", "")))
        if m_hv:
            errors.append(f"Bare HV realm {m_hv.group(0)!r} in chronicle {eid} text_en")
        wh["events"].append(clean_ev)
        added_chronicles += 1

        # Mirror into l10n/{en,vi}/world_history.json
        wh_en["records"][eid] = {"text": str(clean_ev.get("text_en", ""))}
        wh_vi["records"][eid] = {"text": str(clean_ev.get("text_vi", ""))}

    # Sort world_history events chronologically (Python sort is stable, preserving existing order within same year)
    wh["events"].sort(key=lambda e: int(e.get("year", 0)))

    # -------------------------------------------------------------------------
    # 2. Merge 36 deepened places -> world_place_lore.json + l10n/{en,vi}
    # -------------------------------------------------------------------------
    wpl_en_recs = p_wp["l10n"]["en"]["world_place_lore"]["records"]
    wpl_vi_recs = p_wp["l10n"]["vi"]["world_place_lore"]["records"]
    updated_places = 0
    for pid, exp in p_wp["place_lore_expansions"].items():
        pid_s = str(pid)
        existing_place = copy.deepcopy(wpl["places"].get(pid_s, {}))
        existing_place.update(copy.deepcopy(exp))
        wpl["places"][pid_s] = existing_place
        updated_places += 1

        if pid_s in wpl_en_recs:
            cur_en = dict(wpl_en["records"].get(pid_s, {}))
            cur_en.update(copy.deepcopy(wpl_en_recs[pid_s]))
            wpl_en["records"][pid_s] = cur_en
        else:
            errors.append(f"Missing EN l10n for place {pid_s}")

        if pid_s in wpl_vi_recs:
            cur_vi = dict(wpl_vi["records"].get(pid_s, {}))
            cur_vi.update(copy.deepcopy(wpl_vi_recs[pid_s]))
            wpl_vi["records"][pid_s] = cur_vi
        else:
            errors.append(f"Missing VI l10n for place {pid_s}")

    # -------------------------------------------------------------------------
    # 3. Populate 48 scripted world events -> world_scripted_events.json + l10n
    # -------------------------------------------------------------------------
    sorted_swe = sorted(
        _sanitize_obj_c2(copy.deepcopy(p_sw["events"])),
        key=lambda e: (int(e.get("year", 0)), int(e.get("season", 0)), str(e.get("id", ""))),
    )
    wse["events"] = sorted_swe
    swe_branch_count = sum(len(e.get("branches", [])) for e in sorted_swe)

    # Mirror all 144 branch chronicle.id texts & headlines
    wse_en_recs: dict[str, Any] = {}
    wse_vi_recs: dict[str, Any] = {}
    for cid, rec in p_sw["l10n_en"].items():
        wse_en_recs[str(cid)] = _sanitize_obj_c2(copy.deepcopy(rec))
    for cid, rec in p_sw["l10n_vi"].items():
        wse_vi_recs[str(cid)] = _sanitize_obj_c2(copy.deepcopy(rec))
    # Cross-check every branch chronicle.id exists in both l10n dicts
    for ev in sorted_swe:
        for br in ev.get("branches", []):
            cid = str(br.get("chronicle", {}).get("id", ""))
            if cid not in wse_en_recs:
                errors.append(f"Missing EN l10n for scripted event chronicle {cid}")
            if cid not in wse_vi_recs:
                errors.append(f"Missing VI l10n for scripted event chronicle {cid}")
    wse_en["records"] = wse_en_recs
    wse_vi["records"] = wse_vi_recs

    # -------------------------------------------------------------------------
    # 4. Append 20 stories + 71 story events -> events_stories.json + l10n
    # -------------------------------------------------------------------------
    existing_sids = {str(s["id"]) for s in es["stories"]}
    existing_seids = {str(e["id"]) for e in es["events"]}

    added_stories = 0
    added_story_events = 0
    for pack in (p_ss, p_sh):
        for st in pack["stories"]:
            sid = str(st["id"])
            if sid in existing_sids:
                errors.append(f"Duplicate story id: {sid}")
                continue
            existing_sids.add(sid)
            es["stories"].append(copy.deepcopy(st))
            added_stories += 1

        for ev in pack["events"]:
            eid = str(ev["id"])
            if eid in existing_seids:
                errors.append(f"Duplicate story event id: {eid}")
                continue
            existing_seids.add(eid)
            es["events"].append(copy.deepcopy(ev))
            added_story_events += 1

        for rec_id, rec in pack["l10n_en"]["events_stories"].items():
            es_en["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)
        for rec_id, rec in pack["l10n_vi"]["events_stories"].items():
            es_vi["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)

    # Verify every story and story event has EN and VI l10n
    for sid in existing_sids:
        if sid not in es_en["records"]:
            errors.append(f"Missing EN l10n for story {sid}")
        if sid not in es_vi["records"]:
            errors.append(f"Missing VI l10n for story {sid}")
    for eid in existing_seids:
        if eid not in es_en["records"]:
            errors.append(f"Missing EN l10n for story event {eid}")
        if eid not in es_vi["records"]:
            errors.append(f"Missing VI l10n for story event {eid}")

    # -------------------------------------------------------------------------
    # 5. Append 36 hooks (24 + 6 + 6) -> events_hooks.json + l10n
    # -------------------------------------------------------------------------
    existing_hids = {str(t["id"]) for t in eh["templates"]}
    added_hooks = 0

    for h in p_hr["templates"]:
        hid = str(h["id"])
        if hid in existing_hids or hid in existing_seids:
            errors.append(f"Duplicate hook id: {hid}")
            continue
        existing_hids.add(hid)
        eh["templates"].append(copy.deepcopy(h))
        added_hooks += 1
    for rec_id, rec in p_hr["l10n_en"]["records"].items():
        eh_en["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)
    for rec_id, rec in p_hr["l10n_vi"]["records"].items():
        eh_vi["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)

    for pack, bkey in ((p_ss, "bonus_seed_hooks"), (p_sh, "bonus_heroine_hooks")):
        for h in pack[bkey]:
            hid = str(h["id"])
            if hid in existing_hids or hid in existing_seids:
                errors.append(f"Duplicate bonus hook id: {hid}")
                continue
            existing_hids.add(hid)
            eh["templates"].append(copy.deepcopy(h))
            added_hooks += 1
        for rec_id, rec in pack["l10n_en"]["events_hooks"].items():
            eh_en["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)
        for rec_id, rec in pack["l10n_vi"]["events_hooks"].items():
            eh_vi["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)

    for hid in existing_hids:
        if hid not in eh_en["records"]:
            errors.append(f"Missing EN l10n for hook {hid}")
        if hid not in eh_vi["records"]:
            errors.append(f"Missing VI l10n for hook {hid}")

    after = {
        "people_total": len(wh["people"]),
        "living_cast": sum(1 for p in wh["people"] if p.get("alive")),
        "living_by_realm": dict(wh["living_cast_by_realm"]),
        "cast_builds": len(wh["cast_builds"]),
        "ties": len(wh["ties"]),
        "wh_events": len(wh["events"]),
        "wh_l10n_en": len(wh_en["records"]),
        "wh_l10n_vi": len(wh_vi["records"]),
        "world_place_lore": len(wpl["places"]),
        "places_deepened": updated_places,
        "world_scripted_events": len(wse["events"]),
        "world_scripted_branches": swe_branch_count,
        "wse_l10n_en": len(wse_en["records"]),
        "wse_l10n_vi": len(wse_vi["records"]),
        "stories": len(es["stories"]),
        "story_events": len(es["events"]),
        "es_l10n_en": len(es_en["records"]),
        "es_l10n_vi": len(es_vi["records"]),
        "hooks": len(eh["templates"]),
        "eh_l10n_en": len(eh_en["records"]),
        "eh_l10n_vi": len(eh_vi["records"]),
        "cast_dao": len(cast_dao["daos"]),
        "cast_dao_summary": cast_dao["summary"],
    }

    print("=== OVERNIGHT 2026-12-05 MERGE SUMMARY ===")
    for k in before:
        print(f"  {k}: {before[k]} -> {after[k]}")
    print(f"  added: people={added_people}, builds={added_builds}, ties={added_ties}, chronicles={added_chronicles}, cast_dao={added_cast_dao}")
    print(f"  added: places_deepened={updated_places}, scripted_events={len(sorted_swe)} ({swe_branch_count} branches)")
    print(f"  added: stories={added_stories}, story_events={added_story_events}, hooks={added_hooks}")
    print(f"  cast_dao_summary: {after['cast_dao_summary']}")

    if errors:
        print(f"\n[FAIL] {len(errors)} error(s):", file=sys.stderr)
        for e in errors[:30]:
            print(f"  - {e}", file=sys.stderr)
        return 1

    if dry_run:
        print("\n[OK --dry-run] 0 errors; no files written.")
        return 0

    # Write all live files deterministically
    # world_history.json uses indent=1 (matching sync_cast_dao.py deterministic serializer)
    _save_json(DATA_DIR / "world_history.json", wh, indent=1)
    _save_json(L10N_EN_DIR / "world_history.json", wh_en, indent=2)
    _save_json(L10N_VI_DIR / "world_history.json", wh_vi, indent=2)

    _save_json(DATA_DIR / "world_place_lore.json", wpl, indent=2)
    _save_json(L10N_EN_DIR / "world_place_lore.json", wpl_en, indent=2)
    _save_json(L10N_VI_DIR / "world_place_lore.json", wpl_vi, indent=2)

    _save_json(DATA_DIR / "world_scripted_events.json", wse, indent=2)
    _save_json(L10N_EN_DIR / "world_scripted_events.json", wse_en, indent=2)
    _save_json(L10N_VI_DIR / "world_scripted_events.json", wse_vi, indent=2)

    _save_json(DATA_DIR / "events_stories.json", es, indent=2)
    _save_json(L10N_EN_DIR / "events_stories.json", es_en, indent=2)
    _save_json(L10N_VI_DIR / "events_stories.json", es_vi, indent=2)

    _save_json(DATA_DIR / "events_hooks.json", eh, indent=2)
    _save_json(L10N_EN_DIR / "events_hooks.json", eh_en, indent=2)
    _save_json(L10N_VI_DIR / "events_hooks.json", eh_vi, indent=2)

    _save_json(CAST_DAO_PATH, cast_dao, indent=2)

    print("\n[OK] All 16 live files written cleanly.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Merge 7 overnight 2026-12-05 staging packs into live game data.")
    parser.add_argument("--dry-run", action="store_true", help="Validate everything without writing files.")
    args = parser.parse_args()
    return run_merge(dry_run=args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())
