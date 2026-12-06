#!/usr/bin/env python3
"""Deterministic idempotent serial merger for Act VII staging packs (2026-12-06).

Reads `design/world/depth/act7_2026_12_06/pack_act7_*.json` and idempotently upserts
by ID into live `assets/data/` and `assets/data/l10n/{vi,en}/` without disturbing any
existing or parallel-thread uncommitted records:
  1. `events_stories.json` + `l10n/{vi,en}/events_stories.json` (`stories`, `story_events`)
  2. `events_templates.json` + `l10n/{vi,en}/events_templates.json` (`pulse_templates`)
  3. `events_hooks.json` + `l10n/{vi,en}/events_hooks.json` (`hook_templates`)
  4. `quest_templates.json` + `l10n/{vi,en}/quest_templates.json` (`quest_templates`)
  5. `world_scripted_events.json` + `l10n/{vi,en}/world_scripted_events.json` (`scripted_world_events`)
  6. `npc_dialogue_lines.json` + `l10n/{vi,en}/npc_dialogue_lines.json`
     (`dialogue_lines_add`, `person_lines_add`, `world_flag_lines_add`, `bond_lines_add`, `regional_rumours_add`)
  7. `world_names.json` (`world_names_add`; NO sidecar L10n overlay)
  8. `world_place_lore.json` + `l10n/{vi,en}/world_place_lore.json`
     (`place_lore_deepen`, `place_history_backfill`)
  9. `cast_life_events.json` + `l10n/{vi,en}/cast_life_events.json` (`cast_life_scenarios_add`)

Never touches `assets/data/l10n/zh_CN/`, `design/audio/`, or `prototypes/audio/`.

Usage:
  python -I tools/design/world/merge_act7_2026_12_06.py --self-test
  python -I tools/design/world/merge_act7_2026_12_06.py --dry-run
  python -I tools/design/world/merge_act7_2026_12_06.py
  python -I tools/design/world/merge_act7_2026_12_06.py --allow-remerge --dry-run
"""
from __future__ import annotations

import argparse
import copy
import json
import sys
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act7_2026_12_06"
DATA_DIR = REPO_ROOT / "assets" / "data"
L10N_VI_DIR = DATA_DIR / "l10n" / "vi"
L10N_EN_DIR = DATA_DIR / "l10n" / "en"

if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import check_act7_packs  # noqa: E402


def _load(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _save_json(path: Path, data: Any, indent: int = 2) -> None:
    path.write_text(json.dumps(data, ensure_ascii=False, indent=indent) + "\n", encoding="utf-8", newline="\n")


def _upsert_list_by_id(
    existing: list[dict[str, Any]],
    incoming: list[dict[str, Any]],
    *,
    label: str,
    errors: list[str],
) -> tuple[list[dict[str, Any]], int, int]:
    """Idempotently upserts dicts by `id`, preserving existing order and untouched records."""
    out = [copy.deepcopy(x) for x in existing]
    idx_by_id: dict[str, int] = {}
    for i, item in enumerate(out):
        if isinstance(item, dict):
            iid = str(item.get("id", "")).strip()
            if iid:
                idx_by_id[iid] = i

    added = 0
    updated = 0
    seen_in_batch: set[str] = set()
    for raw in incoming:
        if not isinstance(raw, dict):
            errors.append(f"{label}: non-object record")
            continue
        item = copy.deepcopy(raw)
        iid = str(item.get("id", "")).strip()
        if not iid:
            errors.append(f"{label}: record missing 'id'")
            continue
        if iid in seen_in_batch:
            errors.append(f"{label}: duplicate id {iid!r} inside incoming packs")
            continue
        seen_in_batch.add(iid)
        if iid in idx_by_id:
            out[idx_by_id[iid]] = item
            updated += 1
        else:
            idx_by_id[iid] = len(out)
            out.append(item)
            added += 1
    return out, added, updated


def _append_unique_strings(existing: list[str], incoming: list[str]) -> tuple[list[str], int]:
    out = list(existing)
    seen = set(out)
    added = 0
    for s in incoming:
        if s not in seen:
            out.append(s)
            seen.add(s)
            added += 1
    return out, added


def _build_l10n_dialogue_entry(base_entry: dict[str, Any], l10n_entry: dict[str, Any]) -> dict[str, Any]:
    """Mirrors all filter metadata from base world_flag_lines/bond_lines onto L10n overlay entry."""
    merged = copy.deepcopy(base_entry)
    merged["text"] = str(l10n_entry.get("text", merged.get("text", "")))
    return merged


def _normalize_event_l10n(rec: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, Any] = {}
    for fld in ("title", "text", "log"):
        if fld in rec and isinstance(rec[fld], str):
            out[fld] = rec[fld]
    if isinstance(rec.get("choices"), list):
        nch: list[dict[str, Any]] = []
        for ch in rec["choices"]:
            if not isinstance(ch, dict):
                continue
            nc: dict[str, Any] = {}
            if isinstance(ch.get("label"), str):
                nc["label"] = ch["label"]
            if isinstance(ch.get("success"), dict) and isinstance(ch["success"].get("text"), str):
                nc["success"] = {"text": ch["success"]["text"]}
            if isinstance(ch.get("failure"), dict) and isinstance(ch["failure"].get("text"), str):
                nc["failure"] = {"text": ch["failure"]["text"]}
            nch.append(nc)
        out["choices"] = nch
    return out


def _normalize_story_l10n(rec: dict[str, Any]) -> dict[str, Any]:
    return {
        fld: rec[fld]
        for fld in ("name", "log_done", "log_failed", "log_timeout")
        if fld in rec and isinstance(rec[fld], str)
    }


def _normalize_quest_l10n(rec: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, Any] = {}
    if isinstance(rec.get("name"), str):
        out["name"] = rec["name"]
    if isinstance(rec.get("stake_text"), str):
        out["stake_text"] = rec["stake_text"]
    if isinstance(rec.get("offer_text"), list):
        out["offer_text"] = [str(x) for x in rec["offer_text"]]
    if isinstance(rec.get("stages"), list):
        st_out: list[dict[str, Any]] = []
        for st in rec["stages"]:
            if not isinstance(st, dict):
                continue
            nst: dict[str, Any] = {}
            if isinstance(st.get("title"), str):
                nst["title"] = st["title"]
            if isinstance(st.get("text"), list):
                nst["text"] = [str(x) for x in st["text"]]
            st_out.append(nst)
        out["stages"] = st_out
    return out


def load_live_state() -> dict[str, Any]:
    """Loads all 25 target live JSON files (9 base + 8 VI + 8 EN)."""
    return {
        "events_stories": _load(DATA_DIR / "events_stories.json"),
        "events_stories_vi": _load(L10N_VI_DIR / "events_stories.json"),
        "events_stories_en": _load(L10N_EN_DIR / "events_stories.json"),
        "events_templates": _load(DATA_DIR / "events_templates.json"),
        "events_templates_vi": _load(L10N_VI_DIR / "events_templates.json"),
        "events_templates_en": _load(L10N_EN_DIR / "events_templates.json"),
        "events_hooks": _load(DATA_DIR / "events_hooks.json"),
        "events_hooks_vi": _load(L10N_VI_DIR / "events_hooks.json"),
        "events_hooks_en": _load(L10N_EN_DIR / "events_hooks.json"),
        "quest_templates": _load(DATA_DIR / "quest_templates.json"),
        "quest_templates_vi": _load(L10N_VI_DIR / "quest_templates.json"),
        "quest_templates_en": _load(L10N_EN_DIR / "quest_templates.json"),
        "world_scripted_events": _load(DATA_DIR / "world_scripted_events.json"),
        "world_scripted_events_vi": _load(L10N_VI_DIR / "world_scripted_events.json"),
        "world_scripted_events_en": _load(L10N_EN_DIR / "world_scripted_events.json"),
        "npc_dialogue_lines": _load(DATA_DIR / "npc_dialogue_lines.json"),
        "npc_dialogue_lines_vi": _load(L10N_VI_DIR / "npc_dialogue_lines.json"),
        "npc_dialogue_lines_en": _load(L10N_EN_DIR / "npc_dialogue_lines.json"),
        "world_place_lore": _load(DATA_DIR / "world_place_lore.json"),
        "world_place_lore_vi": _load(L10N_VI_DIR / "world_place_lore.json"),
        "world_place_lore_en": _load(L10N_EN_DIR / "world_place_lore.json"),
        "cast_life_events": _load(DATA_DIR / "cast_life_events.json"),
        "cast_life_events_vi": _load(L10N_VI_DIR / "cast_life_events.json"),
        "cast_life_events_en": _load(L10N_EN_DIR / "cast_life_events.json"),
        "world_names": _load(DATA_DIR / "world_names.json"),
    }


def _snapshot_counts(state: dict[str, Any]) -> dict[str, int]:
    ndl = state["npc_dialogue_lines"]
    ndl_vi = state["npc_dialogue_lines_vi"]
    ndl_en = state["npc_dialogue_lines_en"]
    wn = state["world_names"]
    dlg_lines_count = sum(
        len(arr)
        for vmap in ndl.get("lines", {}).values()
        if isinstance(vmap, dict)
        for bmap in vmap.values()
        if isinstance(bmap, dict)
        for arr in bmap.values()
        if isinstance(arr, list)
    )
    wpl_vi = state["world_place_lore_vi"].get("records", {})
    wpl_en = state["world_place_lore_en"].get("records", {})
    deepened_places = sum(
        1 for k in state["world_place_lore"].get("places", {})
        if wpl_vi.get(k, {}).get("look", "") != wpl_en.get(k, {}).get("look", "")
    )
    places_with_history = sum(
        1 for k in state["world_place_lore"].get("places", {})
        if str(wpl_vi.get(k, {}).get("history", "")).strip()
        and str(wpl_en.get(k, {}).get("history", "")).strip()
        and wpl_vi.get(k, {}).get("history", "") != wpl_en.get(k, {}).get("history", "")
    )
    cle = state["cast_life_events"]
    return {
        "stories": len(state["events_stories"].get("stories", [])),
        "story_events": len(state["events_stories"].get("events", [])),
        "events_stories_vi": len(state["events_stories_vi"].get("records", {})),
        "events_stories_en": len(state["events_stories_en"].get("records", {})),
        "pulse_templates": len(state["events_templates"].get("templates", [])),
        "events_templates_vi": len(state["events_templates_vi"].get("records", {})),
        "events_templates_en": len(state["events_templates_en"].get("records", {})),
        "hook_templates": len(state["events_hooks"].get("templates", [])),
        "events_hooks_vi": len(state["events_hooks_vi"].get("records", {})),
        "events_hooks_en": len(state["events_hooks_en"].get("records", {})),
        "quest_templates": len(state["quest_templates"].get("templates", [])),
        "quest_templates_vi": len(state["quest_templates_vi"].get("records", {})),
        "quest_templates_en": len(state["quest_templates_en"].get("records", {})),
        "scripted_world_events": len(state["world_scripted_events"].get("events", [])),
        "world_scripted_events_vi": len(state["world_scripted_events_vi"].get("records", {})),
        "world_scripted_events_en": len(state["world_scripted_events_en"].get("records", {})),
        "dialogue_verb_lines": dlg_lines_count,
        "person_lines_base": len(ndl.get("person_lines", {})),
        "person_lines_vi": len(ndl_vi.get("person_lines", {})),
        "person_lines_en": len(ndl_en.get("person_lines", {})),
        "world_flag_lines_base": len(ndl.get("world_flag_lines", [])),
        "world_flag_lines_vi": len(ndl_vi.get("world_flag_lines", [])),
        "world_flag_lines_en": len(ndl_en.get("world_flag_lines", [])),
        "bond_lines_base": len(ndl.get("bond_lines", [])),
        "bond_lines_vi": len(ndl_vi.get("bond_lines", [])),
        "bond_lines_en": len(ndl_en.get("bond_lines", [])),
        "regional_rumours_base": len(ndl.get("regional_rumours", [])),
        "regional_rumours_vi": len(ndl_vi.get("regional_rumours", [])),
        "regional_rumours_en": len(ndl_en.get("regional_rumours", [])),
        "place_lore_deepened": deepened_places,
        "place_lore_with_history": places_with_history,
        "cast_life_scenarios": len(cle.get("scenarios", [])),
        "cast_life_featured_cast": len(cle.get("featured_cast", [])),
        "cast_life_vi": len(state["cast_life_events_vi"].get("records", {})),
        "cast_life_en": len(state["cast_life_events_en"].get("records", {})),
        "world_names_surnames": len(wn.get("surnames", [])),
        "world_names_given_male": len(wn.get("given_male", [])),
        "world_names_given_female": len(wn.get("given_female", [])),
    }


def merge_in_memory(
    state_in: dict[str, Any],
    packs: list[tuple[str, dict[str, Any]]],
    ref: check_act7_packs.LiveRef,
    *,
    allow_remerge: bool = False,
) -> tuple[dict[str, Any], dict[str, int], dict[str, int], list[str]]:
    """Pure in-memory merge returning (new_state, before_counts, after_counts, errors)."""
    state = copy.deepcopy(state_in)
    before = _snapshot_counts(state)
    errors: list[str] = []

    # Step 1: Run check_act7_packs validator over all packs
    remerge_exempt_rules = (
        {"LIVE_ID_COLLISION", "LIVE_SWE_CHRONICLE_DUP", "WN_DUPLICATE_LIVE"} if allow_remerge else set()
    )
    issues = check_act7_packs.validate_packs(packs, ref)
    for iss in issues:
        if iss.severity == "ERROR" and iss.rule not in remerge_exempt_rules:
            errors.append(iss.format_line())
    if errors:
        return state, before, _snapshot_counts(state), errors

    # Aggregate incoming records across all packs in deterministic pack order
    inc_stories: list[dict[str, Any]] = []
    inc_story_events: list[dict[str, Any]] = []
    inc_pulses: list[dict[str, Any]] = []
    inc_hooks: list[dict[str, Any]] = []
    inc_quests: list[dict[str, Any]] = []
    inc_swes: list[dict[str, Any]] = []

    inc_l10n_vi: dict[str, dict[str, Any]] = {
        "events_stories": {},
        "events_templates": {},
        "events_hooks": {},
        "quest_templates": {},
        "world_scripted_events": {},
    }
    inc_l10n_en: dict[str, dict[str, Any]] = {
        "events_stories": {},
        "events_templates": {},
        "events_hooks": {},
        "quest_templates": {},
        "world_scripted_events": {},
    }

    for _, pack in packs:
        inc_stories.extend(pack.get("stories", []))
        inc_story_events.extend(pack.get("story_events", []))
        inc_pulses.extend(pack.get("pulse_templates", []))
        inc_hooks.extend(pack.get("hook_templates", []))
        inc_quests.extend(pack.get("quest_templates", []))
        inc_swes.extend(pack.get("scripted_world_events", []))

        p_vi = pack.get("l10n_vi") or {}
        p_en = pack.get("l10n_en") or {}
        for dom in inc_l10n_vi:
            if isinstance(p_vi.get(dom), dict):
                inc_l10n_vi[dom].update(p_vi[dom])
            if isinstance(p_en.get(dom), dict):
                inc_l10n_en[dom].update(p_en[dom])

    # 1. events_stories
    es = state["events_stories"]
    es_vi = state["events_stories_vi"]
    es_en = state["events_stories_en"]
    if inc_stories:
        es["stories"], _, _ = _upsert_list_by_id(es["stories"], inc_stories, label="events_stories.stories", errors=errors)
        for st in inc_stories:
            sid = str(st["id"])
            es_vi["records"][sid] = _normalize_story_l10n(inc_l10n_vi["events_stories"][sid])
            es_en["records"][sid] = _normalize_story_l10n(inc_l10n_en["events_stories"][sid])
    if inc_story_events:
        es["events"], _, _ = _upsert_list_by_id(es["events"], inc_story_events, label="events_stories.events", errors=errors)
        for ev in inc_story_events:
            eid = str(ev["id"])
            es_vi["records"][eid] = _normalize_event_l10n(inc_l10n_vi["events_stories"][eid])
            es_en["records"][eid] = _normalize_event_l10n(inc_l10n_en["events_stories"][eid])

    # 2. events_templates (pulses)
    et = state["events_templates"]
    et_vi = state["events_templates_vi"]
    et_en = state["events_templates_en"]
    if inc_pulses:
        et["templates"], _, _ = _upsert_list_by_id(et["templates"], inc_pulses, label="events_templates.templates", errors=errors)
        for ev in inc_pulses:
            eid = str(ev["id"])
            et_vi["records"][eid] = _normalize_event_l10n(inc_l10n_vi["events_templates"][eid])
            et_en["records"][eid] = _normalize_event_l10n(inc_l10n_en["events_templates"][eid])

    # 3. events_hooks
    eh = state["events_hooks"]
    eh_vi = state["events_hooks_vi"]
    eh_en = state["events_hooks_en"]
    if inc_hooks:
        eh["templates"], _, _ = _upsert_list_by_id(eh["templates"], inc_hooks, label="events_hooks.templates", errors=errors)
        for ev in inc_hooks:
            eid = str(ev["id"])
            eh_vi["records"][eid] = _normalize_event_l10n(inc_l10n_vi["events_hooks"][eid])
            eh_en["records"][eid] = _normalize_event_l10n(inc_l10n_en["events_hooks"][eid])

    # 4. quest_templates
    qt = state["quest_templates"]
    qt_vi = state["quest_templates_vi"]
    qt_en = state["quest_templates_en"]
    if inc_quests:
        qt["templates"], _, _ = _upsert_list_by_id(qt["templates"], inc_quests, label="quest_templates.templates", errors=errors)
        for q in inc_quests:
            qid = str(q["id"])
            qt_vi["records"][qid] = _normalize_quest_l10n(inc_l10n_vi["quest_templates"][qid])
            qt_en["records"][qid] = _normalize_quest_l10n(inc_l10n_en["quest_templates"][qid])

    # 5. world_scripted_events
    swe = state["world_scripted_events"]
    swe_vi = state["world_scripted_events_vi"]
    swe_en = state["world_scripted_events_en"]
    if inc_swes:
        swe["events"], _, _ = _upsert_list_by_id(swe["events"], inc_swes, label="world_scripted_events.events", errors=errors)
        for ev in inc_swes:
            for br in ev.get("branches", []):
                cid = str((br.get("chronicle") or {}).get("id", "")).strip()
                if cid:
                    vi_r = inc_l10n_vi["world_scripted_events"][cid]
                    en_r = inc_l10n_en["world_scripted_events"][cid]
                    swe_vi["records"][cid] = {"text": str(vi_r["text"]), "headline": str(vi_r["headline"])}
                    swe_en["records"][cid] = {"text": str(en_r["text"]), "headline": str(en_r["headline"])}

    # 6. npc_dialogue_lines
    ndl = state["npc_dialogue_lines"]
    ndl_vi = state["npc_dialogue_lines_vi"]
    ndl_en = state["npc_dialogue_lines_en"]

    for _, pack in packs:
        lvi_dlg = (pack.get("l10n_vi") or {}).get("npc_dialogue_lines", {})
        len_dlg = (pack.get("l10n_en") or {}).get("npc_dialogue_lines", {})

        # 6a. dialogue_lines_add (append unique per bucket across base, vi, en)
        dl_add = pack.get("dialogue_lines_add") or {}
        for vid, rmap in dl_add.items():
            for res, bmap in rmap.items():
                for bk, base_lines in bmap.items():
                    vi_lines = (((lvi_dlg.get("lines") or {}).get(vid) or {}).get(res) or {}).get(bk, base_lines)
                    en_lines = (((len_dlg.get("lines") or {}).get(vid) or {}).get(res) or {}).get(bk, [])
                    for target_doc, add_lines in ((ndl, base_lines), (ndl_vi, vi_lines), (ndl_en, en_lines)):
                        bucket_list = (
                            target_doc.setdefault("lines", {})
                            .setdefault(vid, {})
                            .setdefault(res, {})
                            .setdefault(bk, [])
                        )
                        target_doc["lines"][vid][res][bk], _ = _append_unique_strings(bucket_list, add_lines)

        # 6b. person_lines_add (upsert by cast_key across base, vi, en)
        pl_add = pack.get("person_lines_add") or {}
        for ck, base_vmap in pl_add.items():
            vi_vmap = (lvi_dlg.get("person_lines") or {}).get(ck, base_vmap)
            en_vmap = (len_dlg.get("person_lines") or {}).get(ck, {})
            ndl.setdefault("person_lines", {})[ck] = copy.deepcopy(base_vmap)
            ndl_vi.setdefault("person_lines", {})[ck] = copy.deepcopy(vi_vmap)
            ndl_en.setdefault("person_lines", {})[ck] = copy.deepcopy(en_vmap)

        # 6c. world_flag_lines_add (upsert by id, preserving filter metadata across vi & en)
        wfl_add = pack.get("world_flag_lines_add") or []
        if wfl_add:
            vi_by_id = {str(x.get("id", "")): x for x in lvi_dlg.get("world_flag_lines", []) if isinstance(x, dict)}
            en_by_id = {str(x.get("id", "")): x for x in len_dlg.get("world_flag_lines", []) if isinstance(x, dict)}
            vi_entries = [_build_l10n_dialogue_entry(e, vi_by_id[str(e["id"])]) for e in wfl_add]
            en_entries = [_build_l10n_dialogue_entry(e, en_by_id[str(e["id"])]) for e in wfl_add]
            ndl["world_flag_lines"], _, _ = _upsert_list_by_id(ndl.get("world_flag_lines", []), wfl_add, label="base.wfl", errors=errors)
            ndl_vi["world_flag_lines"], _, _ = _upsert_list_by_id(ndl_vi.get("world_flag_lines", []), vi_entries, label="vi.wfl", errors=errors)
            ndl_en["world_flag_lines"], _, _ = _upsert_list_by_id(ndl_en.get("world_flag_lines", []), en_entries, label="en.wfl", errors=errors)

        # 6d. bond_lines_add (upsert by id, preserving filter metadata across vi & en)
        bl_add = pack.get("bond_lines_add") or []
        if bl_add:
            vi_by_id = {str(x.get("id", "")): x for x in lvi_dlg.get("bond_lines", []) if isinstance(x, dict)}
            en_by_id = {str(x.get("id", "")): x for x in len_dlg.get("bond_lines", []) if isinstance(x, dict)}
            vi_entries = [_build_l10n_dialogue_entry(e, vi_by_id[str(e["id"])]) for e in bl_add]
            en_entries = [_build_l10n_dialogue_entry(e, en_by_id[str(e["id"])]) for e in bl_add]
            ndl["bond_lines"], _, _ = _upsert_list_by_id(ndl.get("bond_lines", []), bl_add, label="base.bl", errors=errors)
            ndl_vi["bond_lines"], _, _ = _upsert_list_by_id(ndl_vi.get("bond_lines", []), vi_entries, label="vi.bl", errors=errors)
            ndl_en["bond_lines"], _, _ = _upsert_list_by_id(ndl_en.get("bond_lines", []), en_entries, label="en.bl", errors=errors)

        # 6e. regional_rumours_add (upsert by id, preserving filter metadata across vi & en)
        rr_add = pack.get("regional_rumours_add") or []
        if rr_add:
            vi_by_id = {str(x.get("id", "")): x for x in lvi_dlg.get("regional_rumours", []) if isinstance(x, dict)}
            en_by_id = {str(x.get("id", "")): x for x in len_dlg.get("regional_rumours", []) if isinstance(x, dict)}
            vi_entries = [_build_l10n_dialogue_entry(e, vi_by_id[str(e["id"])]) for e in rr_add]
            en_entries = [_build_l10n_dialogue_entry(e, en_by_id[str(e["id"])]) for e in rr_add]
            ndl["regional_rumours"], _, _ = _upsert_list_by_id(ndl.get("regional_rumours", []), rr_add, label="base.rr", errors=errors)
            ndl_vi["regional_rumours"], _, _ = _upsert_list_by_id(ndl_vi.get("regional_rumours", []), vi_entries, label="vi.rr", errors=errors)
            ndl_en["regional_rumours"], _, _ = _upsert_list_by_id(ndl_en.get("regional_rumours", []), en_entries, label="en.rr", errors=errors)

        # 7. world_names_add (deduped append, no L10n overlay)
        wn_add = pack.get("world_names_add") or {}
        wn = state["world_names"]
        for cat, vals in wn_add.items():
            wn[cat], _ = _append_unique_strings(wn.get(cat, []), [str(v).strip() for v in vals])

        # 8. place_lore_deepen -> world_place_lore.json + l10n/{vi,en}/world_place_lore.json
        #    Strictly preserves existing special/levels/projects/new keys on base!
        pl_add = pack.get("place_lore_deepen") or []
        if pl_add:
            wpl_places = state["world_place_lore"].setdefault("places", {})
            wpl_vi_recs = state["world_place_lore_vi"].setdefault("records", {})
            wpl_en_recs = state["world_place_lore_en"].setdefault("records", {})
            for entry in pl_add:
                pid = str(entry["place_id"]).strip()
                base_rec = wpl_places.get(pid, {})
                nm = str(base_rec.get("name", entry.get("name", ""))).strip()
                base_rec["name"] = nm
                base_rec["look"] = str(entry["look_en"])
                base_rec["lore"] = str(entry["lore_en"])
                base_rec["history"] = str(entry["history_en"])
                wpl_places[pid] = base_rec
                wpl_vi_recs[pid] = {
                    "name": nm,
                    "look": str(entry["look_vi"]),
                    "lore": str(entry["lore_vi"]),
                    "history": str(entry["history_vi"]),
                }
                wpl_en_recs[pid] = {
                    "name": nm,
                    "look": str(entry["look_en"]),
                    "lore": str(entry["lore_en"]),
                    "history": str(entry["history_en"]),
                }

        # 8b. place_history_backfill -> updates ONLY history on base + VI + EN, preserving rich look/lore/metadata verbatim!
        phb_add = pack.get("place_history_backfill") or []
        if phb_add:
            wpl_places = state["world_place_lore"].setdefault("places", {})
            wpl_vi_recs = state["world_place_lore_vi"].setdefault("records", {})
            wpl_en_recs = state["world_place_lore_en"].setdefault("records", {})
            for entry in phb_add:
                pid = str(entry["place_id"]).strip()
                base_rec = wpl_places.get(pid, {})
                base_rec["history"] = str(entry["history_en"])
                wpl_places[pid] = base_rec
                if pid in wpl_vi_recs and isinstance(wpl_vi_recs[pid], dict):
                    wpl_vi_recs[pid]["history"] = str(entry["history_vi"])
                if pid in wpl_en_recs and isinstance(wpl_en_recs[pid], dict):
                    wpl_en_recs[pid]["history"] = str(entry["history_en"])

        # 9. cast_life_scenarios_add -> cast_life_events.json + l10n/{vi,en}/cast_life_events.json
        cl_add = pack.get("cast_life_scenarios_add") or []
        if cl_add:
            cle = state["cast_life_events"]
            cle_vi_recs = state["cast_life_events_vi"].setdefault("records", {})
            cle_en_recs = state["cast_life_events_en"].setdefault("records", {})
            cle["scenarios"], _, _ = _upsert_list_by_id(cle.get("scenarios", []), cl_add, label="cast_life.scenarios", errors=errors)
            new_featured: list[str] = []
            for sc in cl_add:
                sc_id = str(sc["id"]).strip()
                for act in sc.get("actors", []):
                    for ck in act.get("cast_keys", []):
                        cks = str(ck).strip()
                        if cks:
                            new_featured.append(cks)
                for oc in sc.get("outcomes", []):
                    oid = str(oc.get("id", "default")).strip()
                    rid = f"scenario.{sc_id}.{oid}"
                    cle_vi_recs[rid] = {"headline": str(oc.get("headline_vi", "")), "text": str(oc.get("text_vi", ""))}
                    cle_en_recs[rid] = {"headline": str(oc.get("headline_en", "")), "text": str(oc.get("text_en", ""))}
            cle["featured_cast"], _ = _append_unique_strings(cle.get("featured_cast", []), new_featured)

    # Post-merge integrity verification:
    # A. 100% VI/EN overlay coverage for every base record across ALL 8 localized domains
    for dom, base_key, items_key in (
        ("events_stories", "events_stories", "stories"),
        ("events_stories", "events_stories", "events"),
        ("events_templates", "events_templates", "templates"),
        ("events_hooks", "events_hooks", "templates"),
        ("quest_templates", "quest_templates", "templates"),
    ):
        vi_recs = state[f"{dom}_vi"].get("records", {})
        en_recs = state[f"{dom}_en"].get("records", {})
        for rec in state[base_key].get(items_key, []):
            rid = str(rec.get("id", ""))
            if rid and rid not in vi_recs:
                errors.append(f"POST_MERGE_L10N: {dom} VI missing {rid!r}")
            if rid and rid not in en_recs:
                errors.append(f"POST_MERGE_L10N: {dom} EN missing {rid!r}")

    # A2. world_scripted_events chronicle IDs
    swe_vi_recs = state["world_scripted_events_vi"].get("records", {})
    swe_en_recs = state["world_scripted_events_en"].get("records", {})
    for ev in state["world_scripted_events"].get("events", []):
        for br in ev.get("branches", []):
            cid = str((br.get("chronicle") or {}).get("id", "")).strip()
            if cid and cid not in swe_vi_recs:
                errors.append(f"POST_MERGE_L10N: world_scripted_events VI missing {cid!r}")
            if cid and cid not in swe_en_recs:
                errors.append(f"POST_MERGE_L10N: world_scripted_events EN missing {cid!r}")

    # A3. npc_dialogue_lines (person_lines, world_flag_lines, bond_lines, regional_rumours)
    ndl_b = state["npc_dialogue_lines"]
    ndl_v = state["npc_dialogue_lines_vi"]
    ndl_e = state["npc_dialogue_lines_en"]
    for ck in ndl_b.get("person_lines", {}):
        if ck not in ndl_v.get("person_lines", {}):
            errors.append(f"POST_MERGE_L10N: npc_dialogue_lines.person_lines VI missing {ck!r}")
        if ck not in ndl_e.get("person_lines", {}):
            errors.append(f"POST_MERGE_L10N: npc_dialogue_lines.person_lines EN missing {ck!r}")
    for sec in ("world_flag_lines", "bond_lines", "regional_rumours"):
        vi_ids = {str(x.get("id", "")) for x in ndl_v.get(sec, []) if isinstance(x, dict)}
        en_ids = {str(x.get("id", "")) for x in ndl_e.get(sec, []) if isinstance(x, dict)}
        for rec in ndl_b.get(sec, []):
            rid = str(rec.get("id", "")) if isinstance(rec, dict) else ""
            if rid and rid not in vi_ids:
                errors.append(f"POST_MERGE_L10N: npc_dialogue_lines.{sec} VI missing {rid!r}")
            if rid and rid not in en_ids:
                errors.append(f"POST_MERGE_L10N: npc_dialogue_lines.{sec} EN missing {rid!r}")

    # A4. world_place_lore
    wpl_vi_recs = state["world_place_lore_vi"].get("records", {})
    wpl_en_recs = state["world_place_lore_en"].get("records", {})
    for pid in state["world_place_lore"].get("places", {}):
        if pid not in wpl_vi_recs:
            errors.append(f"POST_MERGE_L10N: world_place_lore VI missing {pid!r}")
        if pid not in wpl_en_recs:
            errors.append(f"POST_MERGE_L10N: world_place_lore EN missing {pid!r}")

    # A5. cast_life_events
    cle_vi_recs = state["cast_life_events_vi"].get("records", {})
    cle_en_recs = state["cast_life_events_en"].get("records", {})
    for sc in state["cast_life_events"].get("scenarios", []):
        sc_id = str(sc.get("id", "")).strip()
        for oc in sc.get("outcomes", []):
            oid = str(oc.get("id", "default")).strip()
            rid = f"scenario.{sc_id}.{oid}"
            if sc_id and rid not in cle_vi_recs:
                errors.append(f"POST_MERGE_L10N: cast_life_events VI missing {rid!r}")
            if sc_id and rid not in cle_en_recs:
                errors.append(f"POST_MERGE_L10N: cast_life_events EN missing {rid!r}")

    # B. Choice-condition-aware DFS proof on every merged Act VII story against the full live+merged event table
    if inc_stories:
        merged_ev_map = {str(ev["id"]): ev for ev in state["events_stories"].get("events", []) if isinstance(ev, dict) and ev.get("id")}
        dfs_issues: list[check_act7_packs.Issue] = []
        for st in inc_stories:
            check_act7_packs._validate_story_record_and_dfs(
                st,
                f"post_merge.stories.{st.get('id')}",
                ref,
                merged_ev_map,
                state["events_stories_vi"]["records"],
                state["events_stories_en"]["records"],
                dfs_issues,
            )
        for iss in dfs_issues:
            if iss.severity == "ERROR":
                errors.append(iss.format_line())

    after = _snapshot_counts(state)
    return state, before, after, errors


def write_live_state(state: dict[str, Any]) -> None:
    targets = [
        (DATA_DIR / "events_stories.json", state["events_stories"]),
        (L10N_VI_DIR / "events_stories.json", state["events_stories_vi"]),
        (L10N_EN_DIR / "events_stories.json", state["events_stories_en"]),
        (DATA_DIR / "events_templates.json", state["events_templates"]),
        (L10N_VI_DIR / "events_templates.json", state["events_templates_vi"]),
        (L10N_EN_DIR / "events_templates.json", state["events_templates_en"]),
        (DATA_DIR / "events_hooks.json", state["events_hooks"]),
        (L10N_VI_DIR / "events_hooks.json", state["events_hooks_vi"]),
        (L10N_EN_DIR / "events_hooks.json", state["events_hooks_en"]),
        (DATA_DIR / "quest_templates.json", state["quest_templates"]),
        (L10N_VI_DIR / "quest_templates.json", state["quest_templates_vi"]),
        (L10N_EN_DIR / "quest_templates.json", state["quest_templates_en"]),
        (DATA_DIR / "world_scripted_events.json", state["world_scripted_events"]),
        (L10N_VI_DIR / "world_scripted_events.json", state["world_scripted_events_vi"]),
        (L10N_EN_DIR / "world_scripted_events.json", state["world_scripted_events_en"]),
        (DATA_DIR / "npc_dialogue_lines.json", state["npc_dialogue_lines"]),
        (L10N_VI_DIR / "npc_dialogue_lines.json", state["npc_dialogue_lines_vi"]),
        (L10N_EN_DIR / "npc_dialogue_lines.json", state["npc_dialogue_lines_en"]),
        (DATA_DIR / "world_place_lore.json", state["world_place_lore"]),
        (L10N_VI_DIR / "world_place_lore.json", state["world_place_lore_vi"]),
        (L10N_EN_DIR / "world_place_lore.json", state["world_place_lore_en"]),
        (DATA_DIR / "cast_life_events.json", state["cast_life_events"]),
        (L10N_VI_DIR / "cast_life_events.json", state["cast_life_events_vi"]),
        (L10N_EN_DIR / "cast_life_events.json", state["cast_life_events_en"]),
        (DATA_DIR / "world_names.json", state["world_names"]),
    ]
    for path, doc in targets:
        _save_json(path, doc, indent=2)


def run_self_test() -> int:
    ref = check_act7_packs.LiveRef(DATA_DIR)
    live = load_live_state()
    syn_pack = check_act7_packs._make_valid_pack()
    # Pick a currently untranslated place_id so pass 1 verifies a real +1 place_lore_deepened increment
    vi_wpl = live["world_place_lore_vi"].get("records", {})
    en_wpl = live["world_place_lore_en"].get("records", {})
    untrans_pid = next(
        (pid for pid in live["world_place_lore"].get("places", {}) if vi_wpl.get(pid, {}).get("look", "") == en_wpl.get(pid, {}).get("look", "")),
        None,
    )
    if untrans_pid is not None:
        syn_pack["place_lore_deepen"][0]["place_id"] = str(untrans_pid)

    # Pass 1: fresh merge in memory
    state1, before1, after1, err1 = merge_in_memory(live, [("selftest", syn_pack)], ref, allow_remerge=False)
    if err1:
        print(f"SELF-TEST FAIL (pass 1): {err1[:5]}", file=sys.stderr)
        return 1
    expected_pl_delta = 1 if untrans_pid is not None else 0
    if after1["stories"] != before1["stories"] + 1 or after1["world_names_surnames"] != before1["world_names_surnames"] + 1 or after1["place_lore_deepened"] != before1["place_lore_deepened"] + expected_pl_delta or after1["cast_life_scenarios"] != before1["cast_life_scenarios"] + 1 or after1["regional_rumours_base"] != before1["regional_rumours_base"] + 1:
        print("SELF-TEST FAIL (pass 1): expected count increments did not occur", file=sys.stderr)
        return 1

    # Pass 2: idempotent re-merge into state1 must produce 100% byte-identical state
    state2, before2, after2, err2 = merge_in_memory(state1, [("selftest", syn_pack)], ref, allow_remerge=True)
    if err2:
        print(f"SELF-TEST FAIL (pass 2): {err2[:5]}", file=sys.stderr)
        return 1
    if state1 != state2 or before2 != after2:
        print("SELF-TEST FAIL (pass 2): merge is NOT idempotent!", file=sys.stderr)
        return 1

    print("OK: merge_act7_2026_12_06.py --self-test passed (fresh merge across all 25 targets + byte-identical idempotency verified in memory).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Deterministic idempotent merger for Act VII staging packs.")
    parser.add_argument("--dry-run", action="store_true", help="Validate and report counts without writing live files.")
    parser.add_argument("--allow-remerge", action="store_true", help="Permit re-merging already-merged Act VII IDs (idempotency check).")
    parser.add_argument("--wave2", action="store_true", help="Merge Wave 2 pack_act7_w2_*.json packs only.")
    parser.add_argument("--wave3", action="store_true", help="Merge Wave 3 pack_act7_w3_*.json packs only.")
    parser.add_argument("--wave4", action="store_true", help="Merge Wave 4 pack_act7_w4_*.json packs only.")
    parser.add_argument("--wave5", action="store_true", help="Merge Wave 5 pack_act7_w5_*.json packs only.")
    parser.add_argument("--wave6", action="store_true", help="Merge Wave 6 pack_act7_w6_*.json packs only.")
    parser.add_argument("--wave7", action="store_true", help="Merge Wave 7 pack_act7_w7_*.json packs only.")
    parser.add_argument("--wave8", action="store_true", help="Merge Wave 8 pack_act7_w8_*.json packs only.")
    parser.add_argument("--wave9", action="store_true", help="Merge Wave 9 pack_act7_w9_*.json packs only.")
    parser.add_argument("--wave10", action="store_true", help="Merge Wave 10 pack_act7_w10_*.json packs only.")
    parser.add_argument("--all-waves", action="store_true", help="Merge all waves (W1->W2->W3->W4->W5->W6->...) in deterministic wave order.")
    parser.add_argument("--self-test", action="store_true", help="Run in-memory merge + idempotency self-test.")
    parser.add_argument("--packs", nargs="*", type=Path, default=None, help="Explicit pack JSON path(s); defaults to staging pack_act7_*.json.")
    args = parser.parse_args(argv)

    if args.self_test:
        return run_self_test()

    if args.packs:
        pack_paths = sorted(args.packs, key=check_act7_packs._wave_sort_key)
    elif args.wave2:
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_w2_*.json"), key=check_act7_packs._wave_sort_key)
    elif args.wave3:
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_w3_*.json"), key=check_act7_packs._wave_sort_key)
    elif args.wave4:
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_w4_*.json"), key=check_act7_packs._wave_sort_key)
    elif args.wave5:
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_w5_*.json"), key=check_act7_packs._wave_sort_key)
    elif args.wave6:
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_w6_*.json"), key=check_act7_packs._wave_sort_key)
    elif args.wave7:
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_w7_*.json"), key=check_act7_packs._wave_sort_key)
    elif args.wave8:
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_w8_*.json"), key=check_act7_packs._wave_sort_key)
    elif args.wave9:
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_w9_*.json"), key=check_act7_packs._wave_sort_key)
    elif args.wave10:
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_w10_*.json"), key=check_act7_packs._wave_sort_key)
    else:
        # Default and --all-waves both merge W1 -> W2 -> W3 -> W4 -> W5 -> W6 -> ... deterministically
        pack_paths = sorted(STAGING_DIR.glob("pack_act7_*.json"), key=check_act7_packs._wave_sort_key)
    if not pack_paths:
        print(f"No Act VII staging packs found in {STAGING_DIR}", file=sys.stderr)
        return 0 if args.dry_run else 1

    packs: list[tuple[str, dict[str, Any]]] = []
    for p in pack_paths:
        if not p.exists():
            print(f"ERROR: pack not found: {p}", file=sys.stderr)
            return 1
        packs.append((p.name, _load(p)))

    ref = check_act7_packs.LiveRef(DATA_DIR)
    live = load_live_state()
    merged_state, before, after, errors = merge_in_memory(live, packs, ref, allow_remerge=args.allow_remerge)

    print(f"=== ACT VII 2026-12-06 MERGE SUMMARY ({len(packs)} pack(s)) ===")
    for k in before:
        delta = after[k] - before[k]
        sign = f"+{delta}" if delta >= 0 else str(delta)
        print(f"  {k}: {before[k]} -> {after[k]} ({sign})")

    if errors:
        print(f"\n[FAIL] {len(errors)} error(s):", file=sys.stderr)
        for e in errors[:50]:
            print(f"  - {e}", file=sys.stderr)
        return 1

    if args.dry_run:
        print("\n[OK --dry-run] 0 errors; no files written.")
        return 0

    write_live_state(merged_state)
    print("\n[OK] All 25 live Act VII data & L10n files written cleanly.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
