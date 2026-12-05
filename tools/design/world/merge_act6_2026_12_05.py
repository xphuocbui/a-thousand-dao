#!/usr/bin/env python3
"""Deterministic idempotent serial merger for all 5 Act VI staging packs (2026-12-05).

Merges `design/world/depth/act6_2026_12_05/pack_act6_*.json` into live `assets/data/`
and `assets/data/l10n/{vi,en}/`:
  1. `assets/data/cast_life_events.json` + `assets/data/l10n/{vi,en}/cast_life_events.json` —
     +24 deep-weave scenarios (`cl_dw_01..24`, 36 -> 60) and +4 next-gen courtship arcs
     (`court_09..12`, 8 -> 12 / 36 stages), normalized to CastLifeEngine's exact runtime
     schema (`market_shock.sect_from` -> `actor_idx`, slot normalization, etc.), plus
     complete VI/EN L10n overlay rebuild.
  2. `assets/data/events_stories.json` + `assets/data/l10n/{vi,en}/events_stories.json` —
     +16 stories (`8` arrival stories `story_arr_01..08` + `8` world-era sagas `story_a5_01..08`,
     144 -> 160) and +60 story events (311 -> 371) with +76 VI & +76 EN L10n records.
  3. `assets/data/events_hooks.json` + `assets/data/l10n/{vi,en}/events_hooks.json` —
     +12 deep-weave hooks (`ev_a6_cl_01..12`, 561 -> 573) with VI/EN L10n records.
  4. `assets/data/quest_templates.json` + `assets/data/l10n/{vi,en}/quest_templates.json` —
     +12 era-connected quest templates (`qt_a6_01..12`, 54 -> 66) with VI/EN L10n records.
  5. `assets/data/npc_dialogue_lines.json` + `assets/data/l10n/{vi,en}/npc_dialogue_lines.json` —
     +42 bilingual `person_lines` (48 -> 90), +42 `bond_lines` (`bl_25..66`, 24 -> 66),
     and +40 `regional_rumours` (`rr_a6_r01_01..rr_a6_r20_02`, 40 -> 80) in base + VI + EN.

Usage:
  python -I tools/design/world/merge_act6_2026_12_05.py --dry-run
  python -I tools/design/world/merge_act6_2026_12_05.py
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
STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act6_2026_12_05"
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


def _sanitize_vi_person_lines(obj: Any) -> Any:
    """Sanitize VI person_lines: Glossary C2 + collapse '{vocative_lead}{you}' double-address stutter."""
    if isinstance(obj, str):
        return _sanitize_vi_c2(obj.replace("{vocative_lead}{you}", "{you}"))
    if isinstance(obj, list):
        return [_sanitize_vi_person_lines(x) for x in obj]
    if isinstance(obj, dict):
        return {k: _sanitize_vi_person_lines(v) for k, v in obj.items()}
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
            if k in (
                "id",
                "story_id",
                "event_id",
                "branch_id",
                "cast_key",
                "target_cast_key",
                "requires_flags",
                "forbidden_flags",
                "requires_any_flags",
                "set_world_flags",
                "clear_world_flags",
                "sets_flags",
                "realm",
                "sect",
                "sect_key",
                "sect_a",
                "sect_b",
                "actor_a",
                "actor_b",
                "protected_romance_flags",
                "speaker_sect_keys",
                "tie_kinds",
                "verbs",
                "results",
                "tones",
            ):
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


def _upsert_list_by_id(
    existing: list[dict[str, Any]],
    incoming: list[dict[str, Any]],
    *,
    label: str,
    errors: list[str],
    sanitize_c2: bool = True,
) -> tuple[list[dict[str, Any]], int, int]:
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
        item = _sanitize_obj_c2(copy.deepcopy(raw)) if sanitize_c2 else copy.deepcopy(raw)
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


def _normalize_courtship_arc(
    raw: dict[str, Any],
    *,
    valid_pkeys: set[str],
    errors: list[str],
) -> dict[str, Any]:
    arc = copy.deepcopy(raw)
    aid = str(arc.get("id", "")).strip()
    ca = str(arc.get("actor_a", "")).strip()
    cb = str(arc.get("actor_b", "")).strip()
    if ca not in valid_pkeys:
        errors.append(f"courtship_arcs.{aid}: unknown actor_a {ca!r}")
    if cb not in valid_pkeys:
        errors.append(f"courtship_arcs.{aid}: unknown actor_b {cb!r}")

    norm_stages: list[dict[str, Any]] = []
    for st in arc.get("stages", []):
        if not isinstance(st, dict):
            continue
        st_num = int(st.get("stage", len(norm_stages) + 1))
        name_vi = _sanitize_vi_c2(str(st.get("name_vi", "")).strip())
        name_en = str(st.get("name_en", "")).strip()
        _check_en_bare_hv(name_en, f"courtship_arcs.{aid}.s{st_num}.name_en", errors)

        eff_min_friend = 0 if st_num == 1 else int(st.get("min_friend", 0))
        norm_st: dict[str, Any] = {
            "stage": st_num,
            "name_vi": name_vi,
            "name_en": name_en,
            "min_year": int(st.get("min_year", 0)),
            "min_seasons_since_prev": int(st.get("min_seasons_since_prev", 0)),
            "min_friend": eff_min_friend,
            "requires_flags": list(st.get("requires_flags", [])),
            "forbidden_flags": list(st.get("forbidden_flags", [])),
        }
        if st.get("requires_any_flags"):
            norm_st["requires_any_flags"] = list(st["requires_any_flags"])

        raw_branches = st.get("branches")
        norm_branches: list[dict[str, Any]] = []
        if isinstance(raw_branches, list) and raw_branches:
            for br in raw_branches:
                if not isinstance(br, dict):
                    continue
                bid = str(br.get("branch_id", f"stage_{st_num}")).strip()
                t_vi = _sanitize_vi_c2(str(br.get("text_vi", br.get("news_vi", ""))).strip())
                t_en = str(br.get("text_en", br.get("news_en", ""))).strip()
                h_vi = _sanitize_vi_c2(str(br.get("headline_vi", name_vi)).strip())
                h_en = str(br.get("headline_en", name_en)).strip()
                _check_en_bare_hv(t_en, f"courtship_arcs.{aid}.s{st_num}.{bid}.text_en", errors)
                _check_en_bare_hv(h_en, f"courtship_arcs.{aid}.s{st_num}.{bid}.headline_en", errors)

                nb: dict[str, Any] = {
                    "branch_id": bid,
                    "requires_sect_war": br.get("requires_sect_war", False),
                    "requires_flags": list(br.get("requires_flags", [])),
                    "forbidden_flags": list(br.get("forbidden_flags", [])),
                    "set_world_flags": list(br.get("set_world_flags", br.get("sets_flags", []))),
                    "headline_vi": h_vi,
                    "headline_en": h_en,
                    "text_vi": t_vi,
                    "text_en": t_en,
                }
                outcome = str(br.get("outcome", "")).strip()
                if outcome:
                    nb["outcome"] = outcome
                if "grant_dao_lu" in br:
                    nb["grant_dao_lu"] = bool(br["grant_dao_lu"])
                if br.get("sect_relations_delta"):
                    nb["sect_relations_delta"] = float(br["sect_relations_delta"])

                if "tie_delta" in br:
                    nb["tie_delta"] = copy.deepcopy(br["tie_delta"])
                elif outcome == "parted" and br.get("rival_delta"):
                    nb["tie_delta"] = {"kind": "rival", "delta": int(br["rival_delta"]), "deed": True}
                elif br.get("friend_delta"):
                    fd = int(br["friend_delta"])
                    if st_num == 2:
                        fd = max(45, fd)
                    nb["tie_delta"] = {"kind": "friend", "delta": fd, "deed": True}
                elif br.get("rival_delta"):
                    nb["tie_delta"] = {"kind": "rival", "delta": int(br["rival_delta"]), "deed": True}
                norm_branches.append(nb)
        else:
            t_vi = _sanitize_vi_c2(str(st.get("text_vi", st.get("news_vi", ""))).strip())
            t_en = str(st.get("text_en", st.get("news_en", ""))).strip()
            _check_en_bare_hv(t_en, f"courtship_arcs.{aid}.s{st_num}.text_en", errors)
            nb = {
                "branch_id": "spark_default",
                "requires_sect_war": False,
                "requires_flags": [],
                "forbidden_flags": [],
                "set_world_flags": list(st.get("set_world_flags", st.get("sets_flags", []))),
                "headline_vi": name_vi,
                "headline_en": name_en,
                "text_vi": t_vi,
                "text_en": t_en,
            }
            if st.get("friend_delta"):
                fd = max(45, int(st["friend_delta"])) if st_num == 1 else int(st["friend_delta"])
                nb["tie_delta"] = {"kind": "friend", "delta": fd, "deed": True}
            norm_branches.append(nb)

        norm_st["branches"] = norm_branches
        norm_stages.append(norm_st)

    arc["title_vi"] = _sanitize_vi_c2(str(arc.get("title_vi", "")).strip())
    _check_en_bare_hv(str(arc.get("title_en", "")), f"courtship_arcs.{aid}.title_en", errors)
    arc["stages"] = norm_stages
    return arc


def _normalize_scenario(
    raw: dict[str, Any],
    *,
    valid_pkeys: set[str],
    all_skeys: set[str],
    errors: list[str],
) -> dict[str, Any]:
    sc = copy.deepcopy(raw)
    sc_id = str(sc.get("id", "")).strip()
    actors = sc.get("actors", [])
    slot_to_idx: dict[str, int] = {}
    norm_actors: list[dict[str, Any]] = []
    for i, a in enumerate(actors):
        if not isinstance(a, dict):
            continue
        na = copy.deepcopy(a)
        slot_name = str(na.get("slot", chr(ord("a") + i))).strip()
        slot_to_idx[slot_name] = i
        for ck in na.get("cast_keys", []):
            if ck not in valid_pkeys:
                errors.append(f"scenario.{sc_id}.actors[{i}]: unknown cast_key {ck!r}")
        for sk in na.get("sects", []):
            if sk not in all_skeys:
                errors.append(f"scenario.{sc_id}.actors[{i}]: unknown sect {sk!r}")
        np_val = na.pop("not_pinned", None)
        if np_val:
            toks = [t.strip() for t in str(na.get("tie_to_first", "")).split(",") if t.strip()]
            np_list = np_val if isinstance(np_val, list) else [np_val]
            for pk in np_list:
                tok = f"not_pinned:{str(pk).strip()}"
                if tok not in toks:
                    toks.append(tok)
            na["tie_to_first"] = ",".join(toks)
        norm_actors.append(na)
    sc["actors"] = norm_actors

    norm_outcomes: list[dict[str, Any]] = []
    for o in sc.get("outcomes", []):
        if not isinstance(o, dict):
            continue
        no = copy.deepcopy(o)
        oid = str(no.get("id", "default")).strip()
        for vi_k in ("headline_vi", "text_vi"):
            if isinstance(no.get(vi_k), str):
                no[vi_k] = _sanitize_vi_c2(no[vi_k])
        for en_k in ("headline_en", "text_en"):
            if isinstance(no.get(en_k), str):
                _check_en_bare_hv(no[en_k], f"scenario.{sc_id}.{oid}.{en_k}", errors)

        raw_ties = no.pop("ties", None)
        if raw_ties is None:
            raw_ties = no.get("ties_add", [])
        norm_ties: list[dict[str, Any]] = []
        for t in raw_ties or []:
            if not isinstance(t, dict):
                continue
            nt: dict[str, Any] = {"kind": str(t.get("kind", "friend")).strip()}
            if "delta" in t:
                nt["delta"] = int(t["delta"])
            elif "s" in t:
                nt["delta"] = int(t["s"])
            if "deed" in t:
                nt["deed"] = bool(t["deed"])
            if "a_idx" in t:
                nt["a_idx"] = int(t["a_idx"])
            elif str(t.get("a", "")) in slot_to_idx:
                nt["a_idx"] = slot_to_idx[str(t["a"])]
            elif "a" in t:
                nt["a"] = str(t["a"])
            if "b_idx" in t:
                nt["b_idx"] = int(t["b_idx"])
            elif str(t.get("b", "")) in slot_to_idx:
                nt["b_idx"] = slot_to_idx[str(t["b"])]
            elif "b" in t:
                nt["b"] = str(t["b"])
            norm_ties.append(nt)
        if norm_ties:
            no["ties_add"] = norm_ties

        if "grant_traits" in no and isinstance(no["grant_traits"], list):
            norm_gt: list[dict[str, Any]] = []
            for gt in no["grant_traits"]:
                if not isinstance(gt, dict):
                    continue
                ngt = copy.deepcopy(gt)
                if "actor_idx" not in ngt and str(ngt.get("actor", "")) in slot_to_idx:
                    ngt["actor_idx"] = slot_to_idx[str(ngt.pop("actor"))]
                norm_gt.append(ngt)
            no["grant_traits"] = norm_gt

        if "grant_gear" in no and isinstance(no["grant_gear"], list):
            norm_gg: list[dict[str, Any]] = []
            for gg in no["grant_gear"]:
                if not isinstance(gg, dict):
                    continue
                ngg = copy.deepcopy(gg)
                if "actor_idx" not in ngg and str(ngg.get("actor", "")) in slot_to_idx:
                    ngg["actor_idx"] = slot_to_idx[str(ngg.pop("actor"))]
                if isinstance(ngg.get("name_vi"), str):
                    ngg["name_vi"] = _sanitize_vi_c2(ngg["name_vi"])
                if isinstance(ngg.get("name_en"), str):
                    _check_en_bare_hv(ngg["name_en"], f"scenario.{sc_id}.{oid}.gear.name_en", errors)
                norm_gg.append(ngg)
            no["grant_gear"] = norm_gg

        if "sect_relations" in no and isinstance(no["sect_relations"], list):
            norm_sr: list[dict[str, Any]] = []
            for sr in no["sect_relations"]:
                if not isinstance(sr, dict):
                    continue
                nsr = copy.deepcopy(sr)
                if "a_idx" not in nsr and str(nsr.get("actor_a", "")) in slot_to_idx:
                    nsr["a_idx"] = slot_to_idx[str(nsr.pop("actor_a"))]
                if "b_idx" not in nsr and str(nsr.get("actor_b", "")) in slot_to_idx:
                    nsr["b_idx"] = slot_to_idx[str(nsr.pop("actor_b"))]
                norm_sr.append(nsr)
            no["sect_relations"] = norm_sr

        # Normalize `market_shock`: actor / sect_from slot -> actor_idx (CastLifeEngine._resolve_sect_ref)
        if "market_shock" in no and isinstance(no["market_shock"], list):
            norm_ms: list[dict[str, Any]] = []
            for ms in no["market_shock"]:
                if not isinstance(ms, dict):
                    continue
                nms = copy.deepcopy(ms)
                if "actor_idx" not in nms:
                    if str(nms.get("actor", "")) in slot_to_idx:
                        nms["actor_idx"] = slot_to_idx[str(nms.pop("actor"))]
                    elif str(nms.get("sect_from", "")) in slot_to_idx:
                        nms["actor_idx"] = slot_to_idx[str(nms.pop("sect_from"))]
                    elif "sect_from" in nms and str(nms["sect_from"]) in all_skeys:
                        nms["sect"] = str(nms.pop("sect_from"))
                norm_ms.append(nms)
            no["market_shock"] = norm_ms

        norm_outcomes.append(no)
    sc["outcomes"] = norm_outcomes
    return sc


def _build_cast_life_l10n(doc: dict[str, Any]) -> tuple[dict[str, Any], dict[str, Any]]:
    vi_recs: dict[str, Any] = {}
    en_recs: dict[str, Any] = {}

    for ta in doc.get("timed_arrivals", []):
        ck = str(ta["cast_key"])
        vi_recs[f"arrival.{ck}"] = {
            "headline": str(ta.get("headline_vi", "")),
            "text": str(ta.get("text_vi", "")),
            "bio": str(ta.get("bio_vi", "")),
        }
        en_recs[f"arrival.{ck}"] = {
            "headline": str(ta.get("headline_en", "")),
            "text": str(ta.get("text_en", "")),
            "bio": str(ta.get("bio_en", "")),
        }

    for arc in doc.get("courtship_arcs", []):
        aid = str(arc["id"])
        vi_recs[f"courtship.{aid}"] = {"title": str(arc.get("title_vi", ""))}
        en_recs[f"courtship.{aid}"] = {"title": str(arc.get("title_en", ""))}
        for st in arc.get("stages", []):
            sn = int(st.get("stage", 0))
            for br in st.get("branches", []):
                bid = str(br.get("branch_id", f"s{sn}"))
                rid = f"courtship.{aid}.s{sn}.{bid}"
                vi_recs[rid] = {
                    "headline": str(br.get("headline_vi", "")),
                    "text": str(br.get("text_vi", "")),
                }
                en_recs[rid] = {
                    "headline": str(br.get("headline_en", "")),
                    "text": str(br.get("text_en", "")),
                }

    for sc in doc.get("scenarios", []):
        sid = str(sc["id"])
        for o in sc.get("outcomes", []):
            oid = str(o.get("id", "default"))
            rid = f"scenario.{sid}.{oid}"
            vi_recs[rid] = {
                "headline": str(o.get("headline_vi", "")),
                "text": str(o.get("text_vi", "")),
            }
            en_recs[rid] = {
                "headline": str(o.get("headline_en", "")),
                "text": str(o.get("text_en", "")),
            }

    vi_overlay = {
        "schema_version": 1,
        "locale": "vi",
        "domain": "cast_life_events",
        "records": vi_recs,
    }
    en_overlay = {
        "schema_version": 1,
        "locale": "en",
        "domain": "cast_life_events",
        "records": en_recs,
    }
    return vi_overlay, en_overlay


def run_merge(*, dry_run: bool) -> int:
    # Load all 5 Act VI staging packs
    p_dw = _load(STAGING_DIR / "pack_act6_cast_life_deep_weave.json")
    p_arr = _load(STAGING_DIR / "pack_act6_arrival_stories.json")
    p_era = _load(STAGING_DIR / "pack_act6_world_era_sagas.json")
    p_vb = _load(STAGING_DIR / "pack_act6_full_cast_voices_and_bonds.json")
    p_rq = _load(STAGING_DIR / "pack_act6_rumors_and_era_quests.json")

    # Load live reference data
    wh = _load(DATA_DIR / "world_history.json")
    wc = _load(DATA_DIR / "world_continent.json")

    # Load target live data + L10n overlays
    cle = _load(DATA_DIR / "cast_life_events.json")
    cle_vi_before = _load(L10N_VI_DIR / "cast_life_events.json")
    cle_en_before = _load(L10N_EN_DIR / "cast_life_events.json")

    es = _load(DATA_DIR / "events_stories.json")
    es_vi = _load(L10N_VI_DIR / "events_stories.json")
    es_en = _load(L10N_EN_DIR / "events_stories.json")

    eh = _load(DATA_DIR / "events_hooks.json")
    eh_vi = _load(L10N_VI_DIR / "events_hooks.json")
    eh_en = _load(L10N_EN_DIR / "events_hooks.json")

    qt = _load(DATA_DIR / "quest_templates.json")
    qt_vi = _load(L10N_VI_DIR / "quest_templates.json")
    qt_en = _load(L10N_EN_DIR / "quest_templates.json")

    ndl = _load(DATA_DIR / "npc_dialogue_lines.json")
    ndl_vi = _load(L10N_VI_DIR / "npc_dialogue_lines.json")
    ndl_en = _load(L10N_EN_DIR / "npc_dialogue_lines.json")

    wh_pkeys = {str(p["key"]) for p in wh["people"]}
    arrival_keys = {str(ta["cast_key"]) for ta in cle.get("timed_arrivals", [])}
    valid_pkeys = wh_pkeys | arrival_keys
    all_skeys = {str(s["key"]) for s in wh.get("sects", [])}
    place_cids = {int(p["id"]) for p in wc.get("places", []) if "id" in p}
    region_cids = {int(r["id"]) for r in wc.get("regions", []) if "id" in r}

    before = {
        "cast_life_scenarios": len(cle.get("scenarios", [])),
        "cast_life_courtships": len(cle.get("courtship_arcs", [])),
        "cast_life_courtship_stages": sum(len(a.get("stages", [])) for a in cle.get("courtship_arcs", [])),
        "cast_life_l10n_vi": len(cle_vi_before.get("records", {})),
        "cast_life_l10n_en": len(cle_en_before.get("records", {})),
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
        "person_lines_base": len(ndl.get("person_lines", {})),
        "person_lines_vi": len(ndl_vi.get("person_lines", {})),
        "person_lines_en": len(ndl_en.get("person_lines", {})),
        "bond_lines_base": len(ndl.get("bond_lines", [])),
        "bond_lines_vi": len(ndl_vi.get("bond_lines", [])),
        "bond_lines_en": len(ndl_en.get("bond_lines", [])),
        "regional_rumours_base": len(ndl.get("regional_rumours", [])),
        "regional_rumours_vi": len(ndl_vi.get("regional_rumours", [])),
        "regional_rumours_en": len(ndl_en.get("regional_rumours", [])),
    }

    errors: list[str] = []

    # -------------------------------------------------------------------------
    # 1. Upsert +24 scenarios & +4 courtship_arcs -> cast_life_events + l10n/{vi,en}
    # -------------------------------------------------------------------------
    norm_scenarios = [
        _normalize_scenario(sc, valid_pkeys=valid_pkeys, all_skeys=all_skeys, errors=errors)
        for sc in p_dw.get("scenarios", [])
    ]
    cle["scenarios"], added_sc, updated_sc = _upsert_list_by_id(
        cle.get("scenarios", []),
        norm_scenarios,
        label="cast_life_events.scenarios",
        errors=errors,
        sanitize_c2=False,
    )

    norm_courtships = [
        _normalize_courtship_arc(arc, valid_pkeys=valid_pkeys, errors=errors)
        for arc in p_dw.get("courtship_arcs", [])
    ]
    cle["courtship_arcs"], added_ct, updated_ct = _upsert_list_by_id(
        cle.get("courtship_arcs", []),
        norm_courtships,
        label="cast_life_events.courtship_arcs",
        errors=errors,
        sanitize_c2=False,
    )

    cle_vi, cle_en = _build_cast_life_l10n(cle)

    # -------------------------------------------------------------------------
    # 2. Upsert +16 stories & +60 story events -> events_stories + l10n/{vi,en}
    # -------------------------------------------------------------------------
    incoming_stories = list(p_arr.get("stories", [])) + list(p_era.get("stories", []))
    incoming_sevents = list(p_arr.get("events", [])) + list(p_era.get("events", []))
    incoming_es_en: dict[str, Any] = {}
    incoming_es_en.update(p_arr.get("en_l10n", {}).get("records", {}))
    incoming_es_en.update(p_era.get("en_l10n", {}).get("records", {}))

    es["stories"], added_stories, updated_stories = _upsert_list_by_id(
        es["stories"], incoming_stories, label="events_stories.stories", errors=errors
    )
    es["events"], added_sevents, updated_sevents = _upsert_list_by_id(
        es["events"], incoming_sevents, label="events_stories.events", errors=errors
    )

    for st in incoming_stories:
        sid = str(st["id"])
        es_vi["records"][sid] = _normalize_story_or_event_l10n(st, keep_choices=False)
        if sid not in incoming_es_en:
            errors.append(f"act6 stories: missing en_l10n for story {sid!r}")
        else:
            rec_en = _normalize_story_or_event_l10n(incoming_es_en[sid], keep_choices=False)
            _check_en_bare_hv(rec_en, f"events_stories.en.{sid}", errors)
            es_en["records"][sid] = rec_en

    for ev in incoming_sevents:
        eid = str(ev["id"])
        es_vi["records"][eid] = _normalize_story_or_event_l10n(ev, keep_choices=True)
        if eid not in incoming_es_en:
            errors.append(f"act6 story events: missing en_l10n for event {eid!r}")
        else:
            rec_en = _normalize_story_or_event_l10n(incoming_es_en[eid], keep_choices=True)
            _check_en_bare_hv(rec_en, f"events_stories.en.{eid}", errors)
            es_en["records"][eid] = rec_en

    all_se_ids = {str(x["id"]) for x in es["stories"]} | {str(x["id"]) for x in es["events"]}
    for rid in sorted(all_se_ids):
        if rid not in es_vi["records"]:
            errors.append(f"events_stories VI l10n missing {rid!r}")
        if rid not in es_en["records"]:
            errors.append(f"events_stories EN l10n missing {rid!r}")

    # -------------------------------------------------------------------------
    # 3. Upsert +12 deep-weave hooks -> events_hooks + l10n/{vi,en}
    # -------------------------------------------------------------------------
    story_ev_id_set = {str(x["id"]) for x in es["events"]}
    incoming_hooks = list(p_dw.get("hooks", []))
    incoming_hooks_en: dict[str, Any] = dict(p_dw.get("hooks_en_l10n", {}))

    for h in incoming_hooks:
        hid = str(h.get("id", "")).strip()
        if hid in story_ev_id_set:
            errors.append(f"act6 hooks: id {hid!r} collides with events_stories.events")

    eh["templates"], added_hooks, updated_hooks = _upsert_list_by_id(
        eh["templates"], incoming_hooks, label="events_hooks.templates", errors=errors
    )

    for h in incoming_hooks:
        hid = str(h["id"])
        eh_vi["records"][hid] = _normalize_story_or_event_l10n(h, keep_choices=True)
        if hid not in incoming_hooks_en:
            errors.append(f"act6 hooks: missing hooks_en_l10n for {hid!r}")
        else:
            rec_en = _normalize_story_or_event_l10n(incoming_hooks_en[hid], keep_choices=True)
            _check_en_bare_hv(rec_en, f"events_hooks.en.{hid}", errors)
            eh_en["records"][hid] = rec_en

    for t in eh["templates"]:
        hid = str(t["id"])
        if hid not in eh_vi["records"]:
            errors.append(f"events_hooks VI l10n missing {hid!r}")
        if hid not in eh_en["records"]:
            errors.append(f"events_hooks EN l10n missing {hid!r}")

    # -------------------------------------------------------------------------
    # 4. Upsert +12 quest templates -> quest_templates + l10n/{vi,en}
    # -------------------------------------------------------------------------
    incoming_qts = list(p_rq.get("quest_templates", []))
    incoming_qts_en: dict[str, Any] = dict(p_rq.get("quest_templates_en_l10n", {}))

    qt["templates"], added_qts, updated_qts = _upsert_list_by_id(
        qt["templates"], incoming_qts, label="quest_templates.templates", errors=errors
    )

    for q in incoming_qts:
        qid = str(q["id"])
        qt_vi["records"][qid] = _normalize_quest_template_l10n(q)
        if qid not in incoming_qts_en:
            errors.append(f"act6 quest_templates: missing quest_templates_en_l10n for {qid!r}")
        else:
            rec_en = _normalize_quest_template_l10n(incoming_qts_en[qid])
            _check_en_bare_hv(rec_en, f"quest_templates.en.{qid}", errors)
            qt_en["records"][qid] = rec_en

    for q in qt["templates"]:
        qid = str(q["id"])
        if qid not in qt_vi["records"]:
            errors.append(f"quest_templates VI l10n missing {qid!r}")
        if qid not in qt_en["records"]:
            errors.append(f"quest_templates EN l10n missing {qid!r}")

    # -------------------------------------------------------------------------
    # 5. Upsert +42 person_lines, +42 bond_lines, +40 regional_rumours
    #    into npc_dialogue_lines + l10n/{vi,en}
    # -------------------------------------------------------------------------
    sup_toks = list(ndl.get("supported_tokens", []))
    for tok in ("{vocative}", "{vocative_lead}"):
        if tok not in sup_toks:
            sup_toks.append(tok)
    ndl["supported_tokens"] = sup_toks

    pl_vi_pack: dict[str, Any] = p_vb["person_lines"]["vi"]
    pl_en_pack: dict[str, Any] = p_vb["person_lines"]["en"]
    if set(pl_vi_pack.keys()) != set(pl_en_pack.keys()):
        errors.append(f"person_lines VI/EN cast_key mismatch: {set(pl_vi_pack.keys()) ^ set(pl_en_pack.keys())}")

    added_pl = 0
    updated_pl = 0
    for ck in pl_vi_pack:
        if ck not in valid_pkeys:
            errors.append(f"person_lines: unknown cast_key {ck!r}")
            continue
        if ck in ndl.get("person_lines", {}):
            updated_pl += 1
        else:
            added_pl += 1
        vi_val = _sanitize_vi_person_lines(copy.deepcopy(pl_vi_pack[ck]))
        en_val = copy.deepcopy(pl_en_pack[ck])
        _check_en_bare_hv(en_val, f"person_lines.en.{ck}", errors)
        ndl["person_lines"][ck] = vi_val
        ndl_vi["person_lines"][ck] = copy.deepcopy(vi_val)
        ndl_en["person_lines"][ck] = en_val

    # bond_lines (+42)
    bl_vi_in = p_vb["bond_lines"]["vi"]
    bl_en_in = p_vb["bond_lines"]["en"]
    bl_vi_ids = [str(x.get("id", "")) for x in bl_vi_in]
    bl_en_ids = [str(x.get("id", "")) for x in bl_en_in]
    if set(bl_vi_ids) != set(bl_en_ids):
        errors.append(f"bond_lines: VI/EN id mismatch: {set(bl_vi_ids) ^ set(bl_en_ids)}")
    for b in bl_vi_in:
        if str(b.get("target_cast_key", "")) not in valid_pkeys:
            errors.append(f"bond_lines.{b.get('id')}: unknown target_cast_key {b.get('target_cast_key')!r}")
    _check_en_bare_hv(bl_en_in, "npc_dialogue_lines.en.bond_lines", errors)

    ndl["bond_lines"], added_bl, updated_bl = _upsert_list_by_id(
        ndl.get("bond_lines", []), bl_vi_in, label="base.bond_lines", errors=errors
    )
    ndl_vi["bond_lines"], _, _ = _upsert_list_by_id(
        ndl_vi.get("bond_lines", []), bl_vi_in, label="vi.bond_lines", errors=errors
    )
    ndl_en["bond_lines"], _, _ = _upsert_list_by_id(
        ndl_en.get("bond_lines", []), bl_en_in, label="en.bond_lines", errors=errors, sanitize_c2=False
    )

    # regional_rumours (+40)
    rr_vi_in = p_rq["regional_rumours"]["vi"]
    rr_en_in = p_rq["regional_rumours"]["en"]
    rr_vi_ids = [str(x.get("id", "")) for x in rr_vi_in]
    rr_en_ids = [str(x.get("id", "")) for x in rr_en_in]
    if set(rr_vi_ids) != set(rr_en_ids):
        errors.append(f"regional_rumours: VI/EN id mismatch: {set(rr_vi_ids) ^ set(rr_en_ids)}")
    all_story_ids = {str(s["id"]) for s in es["stories"]}
    for r in rr_vi_in:
        rid = str(r.get("id", ""))
        if r.get("region_id") not in region_cids:
            errors.append(f"regional_rumours.{rid}: invalid region_id {r.get('region_id')!r}")
        if r.get("place_cid") and int(r["place_cid"]) not in place_cids:
            errors.append(f"regional_rumours.{rid}: invalid place_cid {r.get('place_cid')!r}")
        if r.get("sect_key") and str(r["sect_key"]) not in all_skeys:
            errors.append(f"regional_rumours.{rid}: invalid sect_key {r.get('sect_key')!r}")
        if r.get("story_id") and str(r["story_id"]) not in all_story_ids:
            errors.append(f"regional_rumours.{rid}: unknown story_id {r.get('story_id')!r}")
    _check_en_bare_hv(rr_en_in, "npc_dialogue_lines.en.regional_rumours", errors)

    ndl["regional_rumours"], added_rr, updated_rr = _upsert_list_by_id(
        ndl.get("regional_rumours", []), rr_vi_in, label="base.regional_rumours", errors=errors
    )
    ndl_vi["regional_rumours"], _, _ = _upsert_list_by_id(
        ndl_vi.get("regional_rumours", []), rr_vi_in, label="vi.regional_rumours", errors=errors
    )
    ndl_en["regional_rumours"], _, _ = _upsert_list_by_id(
        ndl_en.get("regional_rumours", []), rr_en_in, label="en.regional_rumours", errors=errors, sanitize_c2=False
    )

    after = {
        "cast_life_scenarios": len(cle.get("scenarios", [])),
        "cast_life_courtships": len(cle.get("courtship_arcs", [])),
        "cast_life_courtship_stages": sum(len(a.get("stages", [])) for a in cle.get("courtship_arcs", [])),
        "cast_life_l10n_vi": len(cle_vi.get("records", {})),
        "cast_life_l10n_en": len(cle_en.get("records", {})),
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
        "person_lines_base": len(ndl.get("person_lines", {})),
        "person_lines_vi": len(ndl_vi.get("person_lines", {})),
        "person_lines_en": len(ndl_en.get("person_lines", {})),
        "bond_lines_base": len(ndl.get("bond_lines", [])),
        "bond_lines_vi": len(ndl_vi.get("bond_lines", [])),
        "bond_lines_en": len(ndl_en.get("bond_lines", [])),
        "regional_rumours_base": len(ndl.get("regional_rumours", [])),
        "regional_rumours_vi": len(ndl_vi.get("regional_rumours", [])),
        "regional_rumours_en": len(ndl_en.get("regional_rumours", [])),
    }

    print("=== ACT VI 2026-12-05 MERGE SUMMARY ===")
    for k in before:
        print(f"  {k}: {before[k]} -> {after[k]}")
    print(
        f"  ops: scenarios=+{added_sc}/upd={updated_sc}, courtships=+{added_ct}/upd={updated_ct}, "
        f"stories=+{added_stories}/upd={updated_stories}, story_events=+{added_sevents}/upd={updated_sevents}, "
        f"hooks=+{added_hooks}/upd={updated_hooks}, quest_templates=+{added_qts}/upd={updated_qts}, "
        f"person_lines=+{added_pl}/upd={updated_pl}, bond_lines=+{added_bl}/upd={updated_bl}, "
        f"regional_rumours=+{added_rr}/upd={updated_rr}"
    )

    if errors:
        print(f"\n[FAIL] {len(errors)} error(s):", file=sys.stderr)
        for e in errors[:40]:
            print(f"  - {e}", file=sys.stderr)
        return 1

    if dry_run:
        print("\n[OK --dry-run] 0 errors; no files written.")
        return 0

    _save_json(DATA_DIR / "cast_life_events.json", cle, indent=2)
    _save_json(L10N_VI_DIR / "cast_life_events.json", cle_vi, indent=2)
    _save_json(L10N_EN_DIR / "cast_life_events.json", cle_en, indent=2)

    _save_json(DATA_DIR / "events_stories.json", es, indent=2)
    _save_json(L10N_VI_DIR / "events_stories.json", es_vi, indent=2)
    _save_json(L10N_EN_DIR / "events_stories.json", es_en, indent=2)

    _save_json(DATA_DIR / "events_hooks.json", eh, indent=2)
    _save_json(L10N_VI_DIR / "events_hooks.json", eh_vi, indent=2)
    _save_json(L10N_EN_DIR / "events_hooks.json", eh_en, indent=2)

    _save_json(DATA_DIR / "quest_templates.json", qt, indent=2)
    _save_json(L10N_VI_DIR / "quest_templates.json", qt_vi, indent=2)
    _save_json(L10N_EN_DIR / "quest_templates.json", qt_en, indent=2)

    _save_json(DATA_DIR / "npc_dialogue_lines.json", ndl, indent=2)
    _save_json(L10N_VI_DIR / "npc_dialogue_lines.json", ndl_vi, indent=2)
    _save_json(L10N_EN_DIR / "npc_dialogue_lines.json", ndl_en, indent=2)

    print("\n[OK] All 15 live Act VI files written cleanly.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Merge all 5 Act VI 2026-12-05 staging packs into live game data.")
    parser.add_argument("--dry-run", action="store_true", help="Validate everything without writing files.")
    args = parser.parse_args()
    return run_merge(dry_run=args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())
