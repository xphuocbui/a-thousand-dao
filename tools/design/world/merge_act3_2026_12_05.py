#!/usr/bin/env python3
"""Deterministic idempotent serial merger for the 4 Act III staging packs (2026-12-05).

Merges `design/world/depth/act3_2026_12_05/pack_act3_*.json` into live `assets/data/`
and `assets/data/l10n/{vi,en}/`:
  1. `world_history.json` — +180 cross-sect ties (deduplicated by unordered `(a, b)` pair)
  2. `world_scripted_events.json` — 73 systemic ripple patches across 43 events
  3. `npc_dialogue_lines.json` + `l10n/{vi,en}/npc_dialogue_lines.json` —
     +24 bilingual `person_lines` (8 -> 32), +36 `world_flag_lines`,
     +24 `bond_lines`, +40 `regional_rumours`
  4. `events_stories.json` + `l10n/{vi,en}/events_stories.json` —
     +10 ensemble stories (134 -> 144), +38 story events (273 -> 311)
  5. `events_hooks.json` + `l10n/{vi,en}/events_hooks.json` —
     +20 crisis intervention hooks (473 -> 493)
  6. `quest_templates.json` + `l10n/{vi,en}/quest_templates.json` —
     +12 world-connected quest templates (42 -> 54)

Usage:
  python -I tools/design/world/merge_act3_2026_12_05.py --dry-run
  python -I tools/design/world/merge_act3_2026_12_05.py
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
STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act3_2026_12_05"
DATA_DIR = REPO_ROOT / "assets" / "data"
L10N_EN_DIR = DATA_DIR / "l10n" / "en"
L10N_VI_DIR = DATA_DIR / "l10n" / "vi"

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
            if k in ("id", "story_id", "event_id", "branch_id", "cast_key", "target_cast_key", "requires_flags", "forbidden_flags"):
                continue
            _check_en_bare_hv(v, f"{label}.{k}", errors)


def _normalize_story_or_event_l10n(rec: dict[str, Any], *, keep_choices: bool = True) -> dict[str, Any]:
    """Normalize a story, story event, or hook L10n record to match live overlay schemas."""
    out: dict[str, Any] = {}
    if "name" in rec and "title" not in rec:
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


def _normalize_quest_template_l10n(rec: dict[str, Any]) -> dict[str, Any]:
    """Normalize a quest_templates L10n record (name, stake_text, offer_text, stages)."""
    out: dict[str, Any] = {}
    if isinstance(rec.get("name"), str):
        out["name"] = _sanitize_vi_c2(rec["name"])
    if isinstance(rec.get("stake_text"), str):
        out["stake_text"] = _sanitize_vi_c2(rec["stake_text"])
    if isinstance(rec.get("offer_text"), list):
        out["offer_text"] = [_sanitize_vi_c2(str(x)) for x in rec["offer_text"]]
    if isinstance(rec.get("stages"), list):
        stages_out: list[dict[str, Any]] = []
        for st in rec["stages"]:
            if not isinstance(st, dict):
                continue
            nst: dict[str, Any] = {}
            if isinstance(st.get("title"), str):
                nst["title"] = _sanitize_vi_c2(st["title"])
            if isinstance(st.get("text"), list):
                nst["text"] = [_sanitize_vi_c2(str(x)) for x in st["text"]]
            stages_out.append(nst)
        out["stages"] = stages_out
    return out


def _upsert_list_by_id(existing: list[dict[str, Any]], incoming: list[dict[str, Any]], *, label: str, errors: list[str]) -> tuple[list[dict[str, Any]], int, int]:
    """Idempotently upsert list of dicts keyed by `id`, preserving existing order."""
    out = [copy.deepcopy(x) for x in existing]
    idx_by_id: dict[str, int] = {}
    for i, item in enumerate(out):
        iid = str(item.get("id", "")).strip()
        if iid:
            idx_by_id[iid] = i

    added = 0
    updated = 0
    seen_in_pack: set[str] = set()
    for raw in incoming:
        item = _sanitize_obj_c2(copy.deepcopy(raw))
        iid = str(item.get("id", "")).strip()
        if not iid:
            errors.append(f"{label}: entry missing id")
            continue
        if iid in seen_in_pack:
            errors.append(f"{label}: duplicate id {iid!r} inside staging pack")
            continue
        seen_in_pack.add(iid)
        if iid in idx_by_id:
            out[idx_by_id[iid]] = item
            updated += 1
        else:
            idx_by_id[iid] = len(out)
            out.append(item)
            added += 1
    return out, added, updated


def run_merge(*, dry_run: bool) -> int:
    # Load all 4 Act III staging packs
    p_sw = _load(STAGING_DIR / "pack_act3_social_web_and_ripples.json")
    p_es = _load(STAGING_DIR / "pack_act3_ensemble_sagas.json")
    p_cq = _load(STAGING_DIR / "pack_act3_crisis_hooks_and_quests.json")
    p_rd = _load(STAGING_DIR / "pack_act3_reactive_dialogue_rumors.json")

    # Load live base & L10n files
    wh = _load(DATA_DIR / "world_history.json")
    wse = _load(DATA_DIR / "world_scripted_events.json")
    wse_en = _load(L10N_EN_DIR / "world_scripted_events.json")
    wse_vi = _load(L10N_VI_DIR / "world_scripted_events.json")

    ndl = _load(DATA_DIR / "npc_dialogue_lines.json")
    ndl_en = _load(L10N_EN_DIR / "npc_dialogue_lines.json")
    ndl_vi = _load(L10N_VI_DIR / "npc_dialogue_lines.json")

    es = _load(DATA_DIR / "events_stories.json")
    es_en = _load(L10N_EN_DIR / "events_stories.json")
    es_vi = _load(L10N_VI_DIR / "events_stories.json")

    eh = _load(DATA_DIR / "events_hooks.json")
    eh_en = _load(L10N_EN_DIR / "events_hooks.json")
    eh_vi = _load(L10N_VI_DIR / "events_hooks.json")

    qt = _load(DATA_DIR / "quest_templates.json")
    qt_en = _load(L10N_EN_DIR / "quest_templates.json")
    qt_vi = _load(L10N_VI_DIR / "quest_templates.json")

    p_sect = {str(p["key"]): str(p.get("sect", "")) for p in wh["people"]}
    all_pkeys = set(p_sect.keys())
    all_skeys = {str(s["key"]) for s in wh.get("sects", [])}

    def _cross_sect_count(ties: list[dict[str, Any]]) -> int:
        return sum(1 for t in ties if p_sect.get(str(t.get("a", "")), "") != p_sect.get(str(t.get("b", "")), ""))

    def _ripple_stats(wse_doc: dict[str, Any]) -> dict[str, int]:
        sr = ms = rp = ps = 0
        evs_with = set()
        for ev in wse_doc.get("events", []):
            eid = str(ev.get("id", ""))
            for br in ev.get("branches", []):
                m = br.get("mutations") or {}
                hit = False
                if m.get("sect_relations"):
                    sr += 1
                    hit = True
                if m.get("market_shock"):
                    ms += 1
                    hit = True
                if m.get("reveal_places"):
                    rp += 1
                    hit = True
                if m.get("place_scar"):
                    ps += 1
                    hit = True
                if hit:
                    evs_with.add(eid)
        return {
            "events_with_ripples": len(evs_with),
            "branches_sect_relations": sr,
            "branches_market_shock": ms,
            "branches_reveal_places": rp,
            "branches_place_scar": ps,
        }

    before = {
        "ties": len(wh["ties"]),
        "ties_cross_sect": _cross_sect_count(wh["ties"]),
        "ripples": _ripple_stats(wse),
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
        "stories": len(es["stories"]),
        "story_events": len(es["events"]),
        "es_l10n_vi": len(es_vi["records"]),
        "es_l10n_en": len(es_en["records"]),
        "hooks": len(eh["templates"]),
        "eh_l10n_vi": len(eh_vi["records"]),
        "eh_l10n_en": len(eh_en["records"]),
        "quest_templates": len(qt["templates"]),
        "qt_l10n_vi": len(qt_vi["records"]),
        "qt_l10n_en": len(qt_en["records"]),
    }

    errors: list[str] = []

    # -------------------------------------------------------------------------
    # 1. Merge 180 cross-sect ties into world_history.json (idempotent by unordered pair)
    # -------------------------------------------------------------------------
    tie_idx_by_pair: dict[frozenset[str], int] = {}
    for i, t in enumerate(wh["ties"]):
        pair = frozenset((str(t["a"]), str(t["b"])))
        if pair not in tie_idx_by_pair:
            tie_idx_by_pair[pair] = i

    added_ties = 0
    updated_ties = 0
    seen_pack_pairs: set[frozenset[str]] = set()
    for raw_tie in p_sw["cross_sect_ties"]:
        a = str(raw_tie["a"]).strip()
        b = str(raw_tie["b"]).strip()
        kind = str(raw_tie["kind"]).strip()
        s = int(raw_tie["s"])
        if a not in all_pkeys:
            errors.append(f"cross_sect_ties: unknown person a={a!r}")
            continue
        if b not in all_pkeys:
            errors.append(f"cross_sect_ties: unknown person b={b!r}")
            continue
        if a == b:
            errors.append(f"cross_sect_ties: self-tie on {a!r}")
            continue
        pair = frozenset((a, b))
        if pair in seen_pack_pairs:
            errors.append(f"cross_sect_ties: duplicate unordered pair ({a}, {b}) inside pack")
            continue
        seen_pack_pairs.add(pair)
        rec = {"a": a, "b": b, "kind": kind, "s": s}
        if pair in tie_idx_by_pair:
            wh["ties"][tie_idx_by_pair[pair]] = rec
            updated_ties += 1
        else:
            tie_idx_by_pair[pair] = len(wh["ties"])
            wh["ties"].append(rec)
            added_ties += 1

    # -------------------------------------------------------------------------
    # 2. Apply 73 scripted_event_ripples patches onto world_scripted_events.json
    # -------------------------------------------------------------------------
    branch_lookup: dict[tuple[str, str], dict[str, Any]] = {}
    for ev in wse["events"]:
        eid = str(ev["id"])
        for br in ev.get("branches", []):
            bid = str(br["branch_id"])
            branch_lookup[(eid, bid)] = br

    patched_ripples = 0
    seen_eb: set[tuple[str, str]] = set()
    for patch in p_sw["scripted_event_ripples"]:
        eid = str(patch["event_id"]).strip()
        bid = str(patch["branch_id"]).strip()
        key = (eid, bid)
        if key in seen_eb:
            errors.append(f"scripted_event_ripples: duplicate patch for {key}")
            continue
        seen_eb.add(key)
        br = branch_lookup.get(key)
        if br is None:
            errors.append(f"scripted_event_ripples: missing target (event_id={eid!r}, branch_id={bid!r})")
            continue
        mut = br.get("mutations")
        if not isinstance(mut, dict):
            mut = {}
            br["mutations"] = mut

        sr = patch.get("sect_relations")
        if isinstance(sr, list) and sr:
            for item in sr:
                sa, sb = str(item.get("a", "")), str(item.get("b", ""))
                if sa not in all_skeys:
                    errors.append(f"ripple {key}: unknown sect_relations.a={sa!r}")
                if sb not in all_skeys:
                    errors.append(f"ripple {key}: unknown sect_relations.b={sb!r}")
            mut["sect_relations"] = copy.deepcopy(sr)

        ms = patch.get("market_shock")
        if isinstance(ms, list) and ms:
            for item in ms:
                sk = str(item.get("sect", ""))
                if sk not in all_skeys:
                    errors.append(f"ripple {key}: unknown market_shock.sect={sk!r}")
            mut["market_shock"] = copy.deepcopy(ms)
        elif isinstance(ms, dict) and ms:
            sk = str(ms.get("sect", ""))
            if sk not in all_skeys:
                errors.append(f"ripple {key}: unknown market_shock.sect={sk!r}")
            mut["market_shock"] = copy.deepcopy(ms)

        rp = patch.get("reveal_places")
        if isinstance(rp, list) and rp:
            mut["reveal_places"] = copy.deepcopy(rp)
        else:
            mut.pop("reveal_places", None)

        ps = patch.get("place_scar")
        if (isinstance(ps, dict) and ps) or (isinstance(ps, list) and ps):
            mut["place_scar"] = copy.deepcopy(ps)
        else:
            mut.pop("place_scar", None)

        patched_ripples += 1

    # Verify world_scripted_events L10n coverage remains 100% clean
    wse_en_recs = wse_en.get("records", {})
    wse_vi_recs = wse_vi.get("records", {})
    for ev in wse["events"]:
        for br in ev.get("branches", []):
            cid = str(br.get("chronicle", {}).get("id", ""))
            if cid not in wse_en_recs:
                errors.append(f"world_scripted_events EN l10n missing chronicle {cid!r}")
            if cid not in wse_vi_recs:
                errors.append(f"world_scripted_events VI l10n missing chronicle {cid!r}")

    # -------------------------------------------------------------------------
    # 3. Merge person_lines (+24), world_flag_lines (36), bond_lines (24),
    #    and regional_rumours (40) into npc_dialogue_lines & l10n/{vi,en}
    # -------------------------------------------------------------------------
    pl_vi_pack: dict[str, Any] = p_sw["person_lines"]["vi"]
    pl_en_pack: dict[str, Any] = p_sw["person_lines"]["en"]
    if set(pl_vi_pack.keys()) != set(pl_en_pack.keys()):
        errors.append(f"person_lines VI/EN cast_key mismatch: {set(pl_vi_pack.keys()) ^ set(pl_en_pack.keys())}")

    for ck in pl_vi_pack:
        if ck not in all_pkeys:
            errors.append(f"person_lines: unknown cast_key {ck!r}")
            continue
        vi_val = _sanitize_obj_c2(copy.deepcopy(pl_vi_pack[ck]))
        en_val = copy.deepcopy(pl_en_pack[ck])
        _check_en_bare_hv(en_val, f"person_lines.en.{ck}", errors)
        ndl["person_lines"][ck] = vi_val
        ndl_vi["person_lines"][ck] = copy.deepcopy(vi_val)
        ndl_en["person_lines"][ck] = en_val

    for bucket in ("world_flag_lines", "bond_lines", "regional_rumours"):
        vi_in = p_rd["vi"][bucket]
        en_in = p_rd["en"][bucket]
        vi_ids = [str(x.get("id", "")) for x in vi_in]
        en_ids = [str(x.get("id", "")) for x in en_in]
        if set(vi_ids) != set(en_ids):
            errors.append(f"{bucket}: VI/EN id mismatch: {set(vi_ids) ^ set(en_ids)}")
        _check_en_bare_hv(en_in, f"npc_dialogue_lines.en.{bucket}", errors)

        merged_base, _, _ = _upsert_list_by_id(ndl.get(bucket, []), vi_in, label=f"base.{bucket}", errors=errors)
        merged_vi, _, _ = _upsert_list_by_id(ndl_vi.get(bucket, []), vi_in, label=f"vi.{bucket}", errors=errors)
        merged_en, _, _ = _upsert_list_by_id(ndl_en.get(bucket, []), en_in, label=f"en.{bucket}", errors=errors)
        ndl[bucket] = merged_base
        ndl_vi[bucket] = merged_vi
        ndl_en[bucket] = merged_en

    # -------------------------------------------------------------------------
    # 4. Upsert +10 ensemble stories & +38 story events -> events_stories + l10n/{vi,en}
    # -------------------------------------------------------------------------
    es["stories"], added_stories, updated_stories = _upsert_list_by_id(
        es["stories"], p_es["stories"], label="events_stories.stories", errors=errors
    )
    es["events"], added_sevents, updated_sevents = _upsert_list_by_id(
        es["events"], p_es["events"], label="events_stories.events", errors=errors
    )

    es_pack_en_recs: dict[str, Any] = p_es["en_l10n"]["records"]
    for st in p_es["stories"]:
        sid = str(st["id"])
        es_vi["records"][sid] = _normalize_story_or_event_l10n(st, keep_choices=False)
        if sid not in es_pack_en_recs:
            errors.append(f"pack_act3_ensemble_sagas: missing en_l10n for story {sid!r}")
        else:
            rec_en = _normalize_story_or_event_l10n(es_pack_en_recs[sid], keep_choices=False)
            _check_en_bare_hv(rec_en, f"events_stories.en.{sid}", errors)
            es_en["records"][sid] = rec_en

    for ev in p_es["events"]:
        eid = str(ev["id"])
        es_vi["records"][eid] = _normalize_story_or_event_l10n(ev, keep_choices=True)
        if eid not in es_pack_en_recs:
            errors.append(f"pack_act3_ensemble_sagas: missing en_l10n for event {eid!r}")
        else:
            rec_en = _normalize_story_or_event_l10n(es_pack_en_recs[eid], keep_choices=True)
            _check_en_bare_hv(rec_en, f"events_stories.en.{eid}", errors)
            es_en["records"][eid] = rec_en

    # Cross-check all stories & story events have VI and EN l10n
    all_se_ids = {str(x["id"]) for x in es["stories"]} | {str(x["id"]) for x in es["events"]}
    for rid in sorted(all_se_ids):
        if rid not in es_vi["records"]:
            errors.append(f"events_stories VI l10n missing {rid!r}")
        if rid not in es_en["records"]:
            errors.append(f"events_stories EN l10n missing {rid!r}")

    # -------------------------------------------------------------------------
    # 5. Upsert +20 crisis intervention hooks -> events_hooks + l10n/{vi,en}
    # -------------------------------------------------------------------------
    story_ev_id_set = {str(x["id"]) for x in es["events"]}
    for h in p_cq["crisis_hooks"]:
        hid = str(h["id"])
        if hid in story_ev_id_set:
            errors.append(f"crisis_hooks: id {hid!r} collides with events_stories.events")

    eh["templates"], added_hooks, updated_hooks = _upsert_list_by_id(
        eh["templates"], p_cq["crisis_hooks"], label="events_hooks.templates", errors=errors
    )

    hooks_en_pack: dict[str, Any] = p_cq["crisis_hooks_en_l10n"]
    for h in p_cq["crisis_hooks"]:
        hid = str(h["id"])
        eh_vi["records"][hid] = _normalize_story_or_event_l10n(h, keep_choices=True)
        if hid not in hooks_en_pack:
            errors.append(f"pack_act3_crisis_hooks_and_quests: missing crisis_hooks_en_l10n for {hid!r}")
        else:
            rec_en = _normalize_story_or_event_l10n(hooks_en_pack[hid], keep_choices=True)
            _check_en_bare_hv(rec_en, f"events_hooks.en.{hid}", errors)
            eh_en["records"][hid] = rec_en

    for t in eh["templates"]:
        hid = str(t["id"])
        if hid not in eh_vi["records"]:
            errors.append(f"events_hooks VI l10n missing {hid!r}")
        if hid not in eh_en["records"]:
            errors.append(f"events_hooks EN l10n missing {hid!r}")

    # -------------------------------------------------------------------------
    # 6. Upsert +12 world-connected quest templates -> quest_templates + l10n/{vi,en}
    # -------------------------------------------------------------------------
    qt["templates"], added_qts, updated_qts = _upsert_list_by_id(
        qt["templates"], p_cq["quest_templates"], label="quest_templates.templates", errors=errors
    )

    qt_en_pack: dict[str, Any] = p_cq["quest_templates_en_l10n"]
    for q in p_cq["quest_templates"]:
        qid = str(q["id"])
        qt_vi["records"][qid] = _normalize_quest_template_l10n(q)
        if qid not in qt_en_pack:
            errors.append(f"pack_act3_crisis_hooks_and_quests: missing quest_templates_en_l10n for {qid!r}")
        else:
            rec_en = _normalize_quest_template_l10n(qt_en_pack[qid])
            _check_en_bare_hv(rec_en, f"quest_templates.en.{qid}", errors)
            qt_en["records"][qid] = rec_en

    for q in qt["templates"]:
        qid = str(q["id"])
        if qid not in qt_vi["records"]:
            errors.append(f"quest_templates VI l10n missing {qid!r}")
        if qid not in qt_en["records"]:
            errors.append(f"quest_templates EN l10n missing {qid!r}")

    after = {
        "ties": len(wh["ties"]),
        "ties_cross_sect": _cross_sect_count(wh["ties"]),
        "ripples": _ripple_stats(wse),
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
        "stories": len(es["stories"]),
        "story_events": len(es["events"]),
        "es_l10n_vi": len(es_vi["records"]),
        "es_l10n_en": len(es_en["records"]),
        "hooks": len(eh["templates"]),
        "eh_l10n_vi": len(eh_vi["records"]),
        "eh_l10n_en": len(eh_en["records"]),
        "quest_templates": len(qt["templates"]),
        "qt_l10n_vi": len(qt_vi["records"]),
        "qt_l10n_en": len(qt_en["records"]),
    }

    cs_pct = 100.0 * after["ties_cross_sect"] / max(1, after["ties"])
    print("=== ACT III 2026-12-05 MERGE SUMMARY ===")
    for k in before:
        print(f"  {k}: {before[k]} -> {after[k]}")
    print(f"  cross_sect_tie_share: {after['ties_cross_sect']}/{after['ties']} ({cs_pct:.1f}%)")
    print(
        f"  ops: ties=+{added_ties}/upd={updated_ties}, ripples_patched={patched_ripples}, "
        f"stories=+{added_stories}/upd={updated_stories}, story_events=+{added_sevents}/upd={updated_sevents}, "
        f"hooks=+{added_hooks}/upd={updated_hooks}, quest_templates=+{added_qts}/upd={updated_qts}"
    )

    if errors:
        print(f"\n[FAIL] {len(errors)} error(s):", file=sys.stderr)
        for e in errors[:30]:
            print(f"  - {e}", file=sys.stderr)
        return 1

    if dry_run:
        print("\n[OK --dry-run] 0 errors; no files written.")
        return 0

    # Write all 14 live files deterministically
    _save_json(DATA_DIR / "world_history.json", wh, indent=1)
    _save_json(DATA_DIR / "world_scripted_events.json", wse, indent=2)

    _save_json(DATA_DIR / "npc_dialogue_lines.json", ndl, indent=2)
    _save_json(L10N_VI_DIR / "npc_dialogue_lines.json", ndl_vi, indent=2)
    _save_json(L10N_EN_DIR / "npc_dialogue_lines.json", ndl_en, indent=2)

    _save_json(DATA_DIR / "events_stories.json", es, indent=2)
    _save_json(L10N_VI_DIR / "events_stories.json", es_vi, indent=2)
    _save_json(L10N_EN_DIR / "events_stories.json", es_en, indent=2)

    _save_json(DATA_DIR / "events_hooks.json", eh, indent=2)
    _save_json(L10N_VI_DIR / "events_hooks.json", eh_vi, indent=2)
    _save_json(L10N_EN_DIR / "events_hooks.json", eh_en, indent=2)

    _save_json(DATA_DIR / "quest_templates.json", qt, indent=2)
    _save_json(L10N_VI_DIR / "quest_templates.json", qt_vi, indent=2)
    _save_json(L10N_EN_DIR / "quest_templates.json", qt_en, indent=2)

    print("\n[OK] All 14 live files written cleanly.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Merge 4 Act III 2026-12-05 staging packs into live game data.")
    parser.add_argument("--dry-run", action="store_true", help="Validate everything without writing files.")
    args = parser.parse_args()
    return run_merge(dry_run=args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())
