#!/usr/bin/env python3
"""Deterministic idempotent serial merger for the 5 Act II staging packs (2026-12-05).

Merges `design/world/depth/act2_2026_12_05/pack_act2_*.json` into live `assets/data/`,
`assets/data/l10n/{en,vi}/`, and `design/world/cast_dao.json`.

Usage:
  python -I tools/design/world/merge_act2_2026_12_05.py --dry-run
  python -I tools/design/world/merge_act2_2026_12_05.py
"""
from __future__ import annotations

import argparse
import copy
import json
import re
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act2_2026_12_05"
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


def _load(path: Path) -> Any:
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def _save_json(path: Path, data: Any, indent: int = 2) -> None:
    text = json.dumps(data, ensure_ascii=False, indent=indent) + "\n"
    path.write_text(text, encoding="utf-8")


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


def _normalize_event_l10n_record(rec: dict[str, Any], *, keep_choices: bool = False) -> dict[str, Any]:
    """Normalize an event/story/hook l10n record to match live overlay schemas."""
    out: dict[str, Any] = {}
    if "name" in rec:
        for fld in ("name", "log_done", "log_failed", "log_timeout"):
            if fld in rec and isinstance(rec[fld], str):
                out[fld] = _sanitize_vi_c2(rec[fld])
        return out

    for fld in ("title", "text", "log"):
        if fld in rec and isinstance(rec[fld], str):
            out[fld] = _sanitize_vi_c2(rec[fld])

    if keep_choices and isinstance(rec.get("choices"), list):
        norm_choices: list[dict[str, Any]] = []
        for ch in rec["choices"]:
            if not isinstance(ch, dict):
                continue
            nc: dict[str, Any] = {}
            if isinstance(ch.get("label"), str):
                nc["label"] = _sanitize_vi_c2(ch["label"])
            for outcome_key, flat_key in (("success", "success_text"), ("failure", "failure_text")):
                if isinstance(ch.get(outcome_key), dict) and isinstance(ch[outcome_key].get("text"), str):
                    nc[outcome_key] = {"text": _sanitize_vi_c2(ch[outcome_key]["text"])}
                elif isinstance(ch.get(flat_key), str):
                    nc[outcome_key] = {"text": _sanitize_vi_c2(ch[flat_key])}
            norm_choices.append(nc)
        if norm_choices:
            out["choices"] = norm_choices
    return out


def _normalize_person_l10n(person: dict[str, Any], overlay: dict[str, Any]) -> dict[str, Any]:
    """Build a person.<key> l10n record matching live world_history.json l10n schema."""
    out: dict[str, Any] = {
        "name": str(overlay.get("name") or person.get("name", "")),
        "name_han": str(overlay.get("name_han") or person.get("name_han", "")),
        "gloss": _sanitize_vi_c2(str(overlay.get("gloss") or person.get("gloss", ""))),
        "role": _sanitize_vi_c2(str(overlay.get("role") or person.get("role", ""))),
    }
    for fld in ("appearance", "wants", "secret", "cause"):
        val = overlay.get(fld)
        if isinstance(val, str) and val.strip():
            out[fld] = _sanitize_vi_c2(val)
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


def _recompute_living_by_realm(people: list[dict[str, Any]]) -> dict[str, int]:
    counts = {r: 0 for r in REALM_ORDER}
    for p in people:
        if p.get("alive"):
            rlm = str(p.get("realm", ""))
            counts[rlm] = counts.get(rlm, 0) + 1
    return counts


def run_merge(*, dry_run: bool) -> int:
    # Load all 5 Act II staging packs
    p_ex = _load(STAGING_DIR / "pack_act2_existing_cast_arcs.json")
    p_ms = _load(STAGING_DIR / "pack_act2_middle_sects_and_crises.json")
    p_ph = _load(STAGING_DIR / "pack_act2_places_hooks_chronicles.json")
    p_rs = _load(STAGING_DIR / "pack_act2_romance_sequels.json")
    p_ss = _load(STAGING_DIR / "pack_act2_seed_sequels.json")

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
        "world_scripted_branches": sum(len(e.get("branches", [])) for e in wse["events"]),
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
    # 1. Merge 16 Middle-Sect cast + ties + 12 chronicles -> world_history
    # -------------------------------------------------------------------------
    people_idx_by_key = {str(p["key"]): i for i, p in enumerate(wh["people"])}
    existing_pnames_by_key = {str(p["key"]): str(p["name"]) for p in wh["people"]}
    sect_names = {str(s["key"]): str(s["name"]) for s in wh["sects"]}

    pack_cast_keys = {str(item["person"]["key"]) for item in p_ms["cast"]}
    added_people = 0
    updated_people = 0
    added_builds = 0
    added_ties = 0
    added_cast_dao = 0

    ms_wh_l10n_en = p_ms.get("l10n_en", {}).get("world_history", {})
    ms_wh_l10n_vi = p_ms.get("l10n_vi", {}).get("world_history", {})

    seen_in_pack: set[str] = set()
    for item in p_ms["cast"]:
        person = _sanitize_obj_c2(copy.deepcopy(item["person"]))
        cb = copy.deepcopy(item["cast_build"])
        key = str(person["key"])
        name = str(person["name"])

        if key in seen_in_pack:
            errors.append(f"Duplicate person key inside pack: {key}")
            continue
        seen_in_pack.add(key)

        # Check name collision against people NOT in this pack
        for other_k, other_n in existing_pnames_by_key.items():
            if other_k != key and other_n == name:
                errors.append(f"Duplicate person name: {key} collides with {other_k} ({name})")

        if key in people_idx_by_key:
            # Idempotent update in place
            wh["people"][people_idx_by_key[key]] = person
            updated_people += 1
        else:
            people_idx_by_key[key] = len(wh["people"])
            wh["people"].append(person)
            added_people += 1
        existing_pnames_by_key[key] = name

        if key not in wh["cast_builds"]:
            added_builds += 1
        wh["cast_builds"][key] = cb

        # Mirror person.<key> into l10n/{en,vi}/world_history.json
        ov_en = ms_wh_l10n_en.get(f"person.{key}") or item.get("l10n_en", {})
        ov_vi = ms_wh_l10n_vi.get(f"person.{key}") or item.get("l10n_vi", {})
        wh_en["records"][f"person.{key}"] = _normalize_person_l10n(person, ov_en)
        wh_vi["records"][f"person.{key}"] = _normalize_person_l10n(person, ov_vi)

        # Add KD+ living cast into design/world/cast_dao.json
        if person.get("alive") and person.get("realm") in ("ket_dan", "nguyen_anh", "hoa_than"):
            entry = _build_cast_dao_entry(person, cb, dao_by_id, sect_names)
            if entry["way_id"] not in dao_by_id and entry["alpha_way_id"] not in dao_by_id:
                errors.append(f"KD+ person {key} has unknown way_id={entry['way_id']} / alpha={entry['alpha_way_id']}")
            if key not in cast_dao["daos"]:
                added_cast_dao += 1
            cast_dao["daos"][key] = entry

    all_pkeys = set(people_idx_by_key.keys())

    # Append organic ties (strictly {a, b, kind, s}, deduping exact (a, b, kind))
    existing_tie_idx = {(str(t["a"]), str(t["b"]), str(t["kind"])): i for i, t in enumerate(wh["ties"])}
    for item in p_ms["cast"]:
        for raw_tie in item.get("ties", []):
            a, b, kind, s = str(raw_tie["a"]), str(raw_tie["b"]), str(raw_tie["kind"]), int(raw_tie["s"])
            if a not in all_pkeys:
                errors.append(f"Tie references unknown person a={a}")
                continue
            if b not in all_pkeys:
                errors.append(f"Tie references unknown person b={b}")
                continue
            sig = (a, b, kind)
            rec = {"a": a, "b": b, "kind": kind, "s": s}
            if sig in existing_tie_idx:
                wh["ties"][existing_tie_idx[sig]] = rec
            else:
                existing_tie_idx[sig] = len(wh["ties"])
                wh["ties"].append(rec)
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

    # Insert 12 pre-1200 historical chronicles (N-mid-01..12) chronologically into world_history.json["events"]
    wh_ev_idx_by_id = {str(e["id"]): i for i, e in enumerate(wh["events"])}
    ph_wh_en = p_ph.get("l10n_en", {}).get("world_history", {})
    ph_wh_vi = p_ph.get("l10n_vi", {}).get("world_history", {})
    added_chronicles = 0
    seen_cids: set[str] = set()

    for raw_ev in p_ph["historical_chronicles"]:
        eid = str(raw_ev["id"])
        if eid in seen_cids:
            errors.append(f"Duplicate chronicle id inside pack: {eid}")
            continue
        seen_cids.add(eid)

        clean_ev: dict[str, Any] = {}
        for k in WH_EVENT_ALLOWED_KEYS:
            if k in raw_ev and raw_ev[k] is not None:
                clean_ev[k] = _sanitize_obj_c2(copy.deepcopy(raw_ev[k]))
        # Verify no bare Hán-Việt realm names in text_en
        m_hv = BARE_HV_REALM_RE.search(str(clean_ev.get("text_en", "")))
        if m_hv:
            errors.append(f"Bare HV realm {m_hv.group(0)!r} in chronicle {eid} text_en")

        if eid in wh_ev_idx_by_id:
            wh["events"][wh_ev_idx_by_id[eid]] = clean_ev
        else:
            wh_ev_idx_by_id[eid] = len(wh["events"])
            wh["events"].append(clean_ev)
            added_chronicles += 1

        # Mirror into l10n/{en,vi}/world_history.json
        en_txt = str((ph_wh_en.get(eid) or {}).get("text") or clean_ev.get("text_en", ""))
        vi_txt = _sanitize_vi_c2(str((ph_wh_vi.get(eid) or {}).get("text") or clean_ev.get("text_vi", "")))
        wh_en["records"][eid] = {"text": en_txt}
        wh_vi["records"][eid] = {"text": vi_txt}

    # Sort world_history events chronologically (Python sort is stable)
    wh["events"].sort(key=lambda e: int(e.get("year", 0)))

    # -------------------------------------------------------------------------
    # 2. Merge 100 deepened places -> world_place_lore.json + l10n/{en,vi}
    # -------------------------------------------------------------------------
    updated_places = 0
    seen_pids: set[str] = set()
    for item in p_ph["place_lore_expansions"]:
        pid_s = str(item["place_id"])
        if pid_s in seen_pids:
            errors.append(f"Duplicate place_id inside pack: {pid_s}")
            continue
        seen_pids.add(pid_s)
        if pid_s not in wpl["places"]:
            errors.append(f"Unknown place_id in place_lore_expansions: {pid_s}")
            continue

        entry = _sanitize_obj_c2(copy.deepcopy(item["entry"]))
        existing_place = copy.deepcopy(wpl["places"].get(pid_s, {}))
        existing_place.update(entry)
        wpl["places"][pid_s] = existing_place
        updated_places += 1

        l10n_blk = item.get("l10n", {})
        if isinstance(l10n_blk.get("en"), dict):
            cur_en = dict(wpl_en["records"].get(pid_s, {}))
            cur_en.update(copy.deepcopy(l10n_blk["en"]))
            wpl_en["records"][pid_s] = cur_en
        else:
            errors.append(f"Missing EN l10n for place {pid_s}")

        if isinstance(l10n_blk.get("vi"), dict):
            cur_vi = dict(wpl_vi["records"].get(pid_s, {}))
            cur_vi.update(_sanitize_obj_c2(copy.deepcopy(l10n_blk["vi"])))
            wpl_vi["records"][pid_s] = cur_vi
        else:
            errors.append(f"Missing VI l10n for place {pid_s}")

    # -------------------------------------------------------------------------
    # 3. Merge +60 scripted world events (36 existing + 24 crises) -> 108 total
    # -------------------------------------------------------------------------
    swe_by_id: dict[str, dict[str, Any]] = {str(e["id"]): copy.deepcopy(e) for e in wse["events"]}
    wse_en_recs: dict[str, Any] = copy.deepcopy(wse_en.get("records", {}))
    wse_vi_recs: dict[str, Any] = copy.deepcopy(wse_vi.get("records", {}))

    added_swe = 0
    seen_act2_swe: set[str] = set()
    for pack_label, pack in (("existing_cast_arcs", p_ex), ("middle_sects_and_crises", p_ms)):
        for raw_ev in pack["scripted_world_events"]:
            ev = _sanitize_obj_c2(copy.deepcopy(raw_ev))
            eid = str(ev["id"])
            if eid in seen_act2_swe:
                errors.append(f"Duplicate Act II scripted_world_event id: {eid} ({pack_label})")
                continue
            seen_act2_swe.add(eid)
            if eid not in swe_by_id:
                added_swe += 1
            swe_by_id[eid] = ev

        for cid, rec in pack["l10n_en"]["world_scripted_events"].items():
            wse_en_recs[str(cid)] = _sanitize_obj_c2(copy.deepcopy(rec))
        for cid, rec in pack["l10n_vi"]["world_scripted_events"].items():
            wse_vi_recs[str(cid)] = _sanitize_obj_c2(copy.deepcopy(rec))

    sorted_swe = sorted(
        swe_by_id.values(),
        key=lambda e: (int(e.get("year", 0)), int(e.get("season", 0)), str(e.get("id", ""))),
    )
    wse["events"] = sorted_swe
    swe_branch_count = sum(len(e.get("branches", [])) for e in sorted_swe)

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
    # 4. Append +22 stories (12 + 10) & +74 story events (40 + 34) -> events_stories
    # -------------------------------------------------------------------------
    story_idx_by_id = {str(s["id"]): i for i, s in enumerate(es["stories"])}
    sev_idx_by_id = {str(e["id"]): i for i, e in enumerate(es["events"])}

    added_stories = 0
    added_story_events = 0
    seen_pack_sids: set[str] = set()
    seen_pack_seids: set[str] = set()

    for pack in (p_rs, p_ss):
        for raw_st in pack["stories"]:
            st = _sanitize_obj_c2(copy.deepcopy(raw_st))
            sid = str(st["id"])
            if sid in seen_pack_sids:
                errors.append(f"Duplicate Act II story id: {sid}")
                continue
            seen_pack_sids.add(sid)
            if sid in story_idx_by_id:
                es["stories"][story_idx_by_id[sid]] = st
            else:
                story_idx_by_id[sid] = len(es["stories"])
                es["stories"].append(st)
                added_stories += 1

        for raw_ev in pack["events"]:
            ev = _sanitize_obj_c2(copy.deepcopy(raw_ev))
            eid = str(ev["id"])
            if eid in seen_pack_seids:
                errors.append(f"Duplicate Act II story event id: {eid}")
                continue
            seen_pack_seids.add(eid)
            if eid in sev_idx_by_id:
                es["events"][sev_idx_by_id[eid]] = ev
            else:
                sev_idx_by_id[eid] = len(es["events"])
                es["events"].append(ev)
                added_story_events += 1

        for rec_id, rec in pack["l10n_en"]["events_stories"].items():
            es_en["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)
        for rec_id, rec in pack["l10n_vi"]["events_stories"].items():
            es_vi["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)

    # Verify every story and story event has EN and VI l10n
    for sid in story_idx_by_id:
        if sid not in es_en["records"]:
            errors.append(f"Missing EN l10n for story {sid}")
        if sid not in es_vi["records"]:
            errors.append(f"Missing VI l10n for story {sid}")
    for eid in sev_idx_by_id:
        if eid not in es_en["records"]:
            errors.append(f"Missing EN l10n for story event {eid}")
        if eid not in es_vi["records"]:
            errors.append(f"Missing VI l10n for story event {eid}")

    # -------------------------------------------------------------------------
    # 5. Append +42 hooks (18 existing cast + 24 middle sect) -> events_hooks
    # -------------------------------------------------------------------------
    hook_idx_by_id = {str(t["id"]): i for i, t in enumerate(eh["templates"])}
    added_hooks = 0
    seen_pack_hids: set[str] = set()

    for pack, hkey in ((p_ex, "hooks"), (p_ph, "middle_sect_hooks")):
        for raw_h in pack[hkey]:
            h = _sanitize_obj_c2(copy.deepcopy(raw_h))
            hid = str(h["id"])
            if hid in seen_pack_hids:
                errors.append(f"Duplicate Act II hook id: {hid}")
                continue
            if hid in sev_idx_by_id:
                errors.append(f"Hook id collides with story event id: {hid}")
                continue
            seen_pack_hids.add(hid)
            if hid in hook_idx_by_id:
                eh["templates"][hook_idx_by_id[hid]] = h
            else:
                hook_idx_by_id[hid] = len(eh["templates"])
                eh["templates"].append(h)
                added_hooks += 1

        for rec_id, rec in pack["l10n_en"]["events_hooks"].items():
            eh_en["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)
        for rec_id, rec in pack["l10n_vi"]["events_hooks"].items():
            eh_vi["records"][str(rec_id)] = _normalize_event_l10n_record(rec, keep_choices=True)

    for hid in hook_idx_by_id:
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
    }

    print("=== ACT II 2026-12-05 MERGE SUMMARY ===")
    for k in before:
        print(f"  {k}: {before[k]} -> {after[k]}")
    print(
        f"  added: people={added_people} (updated={updated_people}), builds={added_builds}, "
        f"ties={added_ties}, chronicles={added_chronicles}, cast_dao={added_cast_dao}"
    )
    print(
        f"  added: places_deepened={updated_places}, scripted_events=+{added_swe} "
        f"(total {len(sorted_swe)}, {swe_branch_count} branches)"
    )
    print(f"  added: stories=+{added_stories}, story_events=+{added_story_events}, hooks=+{added_hooks}")
    print(f"  cast_dao_summary: {cast_dao['summary']}")

    if errors:
        print(f"\n[FAIL] {len(errors)} error(s):", file=sys.stderr)
        for e in errors[:30]:
            print(f"  - {e}", file=sys.stderr)
        return 1

    if dry_run:
        print("\n[OK --dry-run] 0 errors; no files written.")
        return 0

    # Write all 16 live files deterministically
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
    parser = argparse.ArgumentParser(description="Merge 5 Act II 2026-12-05 staging packs into live game data.")
    parser.add_argument("--dry-run", action="store_true", help="Validate everything without writing files.")
    args = parser.parse_args()
    return run_merge(dry_run=args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())
