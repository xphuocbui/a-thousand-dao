#!/usr/bin/env python3
"""Deterministic idempotent serial merger for the Act IV staging packs (2026-12-05).

Merges `design/world/depth/act4_2026_12_05/pack_act4_*.json` into live `assets/data/`
and `assets/data/l10n/{vi,en}/`:
  1. `assets/data/cast_life_events.json` + `assets/data/l10n/{vi,en}/cast_life_events.json` —
     66 featured_cast, 16 timed_arrivals (12F + 4M), 8 3-stage courtship_arcs (24 stages),
     and 36 autonomous cast-life scenarios (12 exp + 10 war + 8 cul + 6 bond), normalized to
     CastLifeEngine's exact runtime schema.
  2. `assets/data/events_hooks.json` + `assets/data/l10n/{vi,en}/events_hooks.json` —
     +28 hooks (16 `ev_a4_cl_01..16` + 12 `ev_a4_arr_01..12`, 493 -> 521).
  3. `assets/data/npc_dialogue_lines.json` + `assets/data/l10n/{vi,en}/npc_dialogue_lines.json` —
     +16 bilingual `person_lines` (32 -> 48) and +24 `world_flag_lines` (36 -> 60).

Usage:
  python -I tools/design/world/merge_act4_2026_12_05.py --dry-run
  python -I tools/design/world/merge_act4_2026_12_05.py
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
STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act4_2026_12_05"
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
                "sets_flags",
                "realm",
                "sect",
                "sect_a",
                "sect_b",
                "actor_a",
                "actor_b",
                "protected_romance_flags",
            ):
                continue
            _check_en_bare_hv(v, f"{label}.{k}", errors)


def _normalize_story_or_event_l10n(rec: dict[str, Any], *, keep_choices: bool = True) -> dict[str, Any]:
    """Normalize a hook L10n record to match live overlay schemas."""
    out: dict[str, Any] = {}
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


def _upsert_list_by_id(
    existing: list[dict[str, Any]],
    incoming: list[dict[str, Any]],
    *,
    label: str,
    errors: list[str],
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


def _normalize_gender(raw: str) -> str:
    s = str(raw).strip().lower()
    if s in ("f", "female"):
        return "female"
    if s in ("m", "male"):
        return "male"
    return s or "female"


def _normalize_timed_arrival(
    raw: dict[str, Any],
    *,
    all_pkeys: set[str],
    all_skeys: set[str],
    errors: list[str],
) -> dict[str, Any]:
    ta = copy.deepcopy(raw)
    ck = str(ta.get("cast_key", "")).strip()
    if not ck:
        errors.append("timed_arrivals: entry missing cast_key")
        return ta
    if ck in all_pkeys:
        errors.append(f"timed_arrivals: cast_key {ck!r} collides with world_history.json")
    sect = str(ta.get("sect", "")).strip()
    if sect and sect not in all_skeys:
        errors.append(f"timed_arrivals.{ck}: unknown sect {sect!r}")

    ta["gender"] = _normalize_gender(str(ta.get("gender", "female")))

    for vi_key in ("bio_vi", "headline_vi", "text_vi"):
        if isinstance(ta.get(vi_key), str):
            ta[vi_key] = _sanitize_vi_c2(ta[vi_key])
    for en_key in ("bio_en", "headline_en", "text_en"):
        if isinstance(ta.get(en_key), str):
            _check_en_bare_hv(ta[en_key], f"timed_arrivals.{ck}.{en_key}", errors)

    norm_ties: list[dict[str, Any]] = []
    for raw_t in ta.get("ties_add", []):
        if not isinstance(raw_t, dict):
            continue
        kind = str(raw_t.get("kind", "friend")).strip()
        other = str(raw_t.get("other", "")).strip()
        if other and other not in all_pkeys:
            errors.append(f"timed_arrivals.{ck}: unknown tie target {other!r}")
        if kind == "master" and other:
            # Canonical Ties.PINNED su_do convention: a = master, b = disciple
            norm_ties.append({"a": other, "b": ck, "kind": "su_do"})
        elif kind in ("kin", "ket_nghia", "dao_lu", "su_do") and other:
            norm_ties.append({"other": other, "kind": kind})
        elif other:
            delta = int(raw_t.get("delta", raw_t.get("s", 20)))
            norm_ties.append({"other": other, "kind": kind, "delta": delta})
        else:
            t_copy = copy.deepcopy(raw_t)
            if "s" in t_copy and "delta" not in t_copy:
                t_copy["delta"] = int(t_copy.pop("s"))
            norm_ties.append(t_copy)
    ta["ties_add"] = norm_ties
    return ta


def _normalize_courtship_arc(
    raw: dict[str, Any],
    *,
    all_pkeys: set[str],
    errors: list[str],
) -> dict[str, Any]:
    arc = copy.deepcopy(raw)
    aid = str(arc.get("id", "")).strip()
    ca = str(arc.get("actor_a", "")).strip()
    cb = str(arc.get("actor_b", "")).strip()
    if ca not in all_pkeys:
        errors.append(f"courtship_arcs.{aid}: unknown actor_a {ca!r}")
    if cb not in all_pkeys:
        errors.append(f"courtship_arcs.{aid}: unknown actor_b {cb!r}")

    norm_stages: list[dict[str, Any]] = []
    for st in arc.get("stages", []):
        if not isinstance(st, dict):
            continue
        st_num = int(st.get("stage", len(norm_stages) + 1))
        name_vi = _sanitize_vi_c2(str(st.get("name_vi", "")).strip())
        name_en = str(st.get("name_en", "")).strip()
        _check_en_bare_hv(name_en, f"courtship_arcs.{aid}.s{st_num}.name_en", errors)

        # Compensate for Ties Formula B soft-tie fade (1.0 pt/season = 4 pt/year):
        # 1) Year-1200 friend ties (40-50) fade to 0 before Stage 1 min_year (1220-1228),
        #    so Stage 1 gates on min_year + requires_flags rather than faded year-1200 friend.
        # 2) Across two 12-season gaps (-24 pts total fade), Stage 1 (+45) and Stage 2 (+45)
        #    yield 45 - 12 + 45 - 12 = 66 >= Stage 3 min_friend (65) when undisrupted.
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

                # Map friend_delta / rival_delta into CastLifeEngine's tie_delta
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
            # Stage 1 flat format -> single default branch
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
    all_pkeys: set[str],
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
        # Validate explicit cast_keys and sects
        for ck in na.get("cast_keys", []):
            if ck not in all_pkeys:
                errors.append(f"scenario.{sc_id}.actors[{i}]: unknown cast_key {ck!r}")
        for sk in na.get("sects", []):
            if sk not in all_skeys:
                errors.append(f"scenario.{sc_id}.actors[{i}]: unknown sect {sk!r}")
        # Fold standalone `not_pinned` cleanly into `tie_to_first`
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

        # Normalize `ties` -> `ties_add` with slot letters mapped to a_idx / b_idx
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

        # Normalize `grant_traits`: actor slot -> actor_idx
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

        # Normalize `grant_gear`: actor slot -> actor_idx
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

        # Normalize `sect_relations`: actor_a/actor_b -> a_idx/b_idx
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

        # Normalize `market_shock`: actor -> actor_idx
        if "market_shock" in no and isinstance(no["market_shock"], list):
            norm_ms: list[dict[str, Any]] = []
            for ms in no["market_shock"]:
                if not isinstance(ms, dict):
                    continue
                nms = copy.deepcopy(ms)
                if "actor_idx" not in nms and str(nms.get("actor", "")) in slot_to_idx:
                    nms["actor_idx"] = slot_to_idx[str(nms.pop("actor"))]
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
    # Load all 3 Act IV staging packs
    p_sc = _load(STAGING_DIR / "pack_act4_cast_life_scenarios.json")
    p_ch = _load(STAGING_DIR / "pack_act4_courtships_and_hooks.json")
    p_ta = _load(STAGING_DIR / "pack_act4_timed_arrivals.json")

    # Load live reference & target files
    wh = _load(DATA_DIR / "world_history.json")
    es = _load(DATA_DIR / "events_stories.json")

    eh = _load(DATA_DIR / "events_hooks.json")
    eh_en = _load(L10N_EN_DIR / "events_hooks.json")
    eh_vi = _load(L10N_VI_DIR / "events_hooks.json")

    ndl = _load(DATA_DIR / "npc_dialogue_lines.json")
    ndl_en = _load(L10N_EN_DIR / "npc_dialogue_lines.json")
    ndl_vi = _load(L10N_VI_DIR / "npc_dialogue_lines.json")

    cle_path = DATA_DIR / "cast_life_events.json"
    cle_before = _load(cle_path) if cle_path.exists() else {}

    all_pkeys = {str(p["key"]) for p in wh["people"]}
    living_pkeys = {str(p["key"]) for p in wh["people"] if p.get("died") is None}
    all_skeys = {str(s["key"]) for s in wh.get("sects", [])}

    before = {
        "cast_life_featured": len(cle_before.get("featured_cast", [])),
        "cast_life_arrivals": len(cle_before.get("timed_arrivals", [])),
        "cast_life_courtships": len(cle_before.get("courtship_arcs", [])),
        "cast_life_scenarios": len(cle_before.get("scenarios", [])),
        "hooks": len(eh["templates"]),
        "eh_l10n_vi": len(eh_vi["records"]),
        "eh_l10n_en": len(eh_en["records"]),
        "person_lines_base": len(ndl.get("person_lines", {})),
        "person_lines_vi": len(ndl_vi.get("person_lines", {})),
        "person_lines_en": len(ndl_en.get("person_lines", {})),
        "world_flag_lines_base": len(ndl.get("world_flag_lines", [])),
        "world_flag_lines_vi": len(ndl_vi.get("world_flag_lines", [])),
        "world_flag_lines_en": len(ndl_en.get("world_flag_lines", [])),
    }

    errors: list[str] = []

    # -------------------------------------------------------------------------
    # 1. Build assets/data/cast_life_events.json + l10n/{vi,en}/cast_life_events.json
    # -------------------------------------------------------------------------
    featured_cast = [str(k).strip() for k in p_sc.get("featured_cast", []) if str(k).strip()]
    for ck in featured_cast:
        if ck not in living_pkeys:
            errors.append(f"featured_cast: {ck!r} is missing or dead in world_history.json")

    knobs = p_sc.get("knobs", {})
    max_sc = int(knobs.get("max_scenarios_per_season", 2))
    max_ct = int(knobs.get("max_courtships_per_season", knobs.get("max_courtship_advances_per_season", 1)))

    norm_arrivals = [
        _normalize_timed_arrival(ta, all_pkeys=all_pkeys, all_skeys=all_skeys, errors=errors)
        for ta in p_ta.get("timed_arrivals", [])
    ]
    arrival_keys = {str(ta["cast_key"]) for ta in norm_arrivals}

    norm_courtships = [
        _normalize_courtship_arc(arc, all_pkeys=all_pkeys, errors=errors)
        for arc in p_ch.get("courtship_arcs", [])
    ]

    norm_scenarios = [
        _normalize_scenario(sc, all_pkeys=all_pkeys, all_skeys=all_skeys, errors=errors)
        for sc in p_sc.get("scenarios", [])
    ]

    cle_doc: dict[str, Any] = {
        "schema_version": 1,
        "max_scenarios_per_season": max_sc,
        "max_courtships_per_season": max_ct,
        "featured_cast": featured_cast,
        "timed_arrivals": norm_arrivals,
        "courtship_arcs": norm_courtships,
        "scenarios": norm_scenarios,
    }
    cle_vi, cle_en = _build_cast_life_l10n(cle_doc)

    # -------------------------------------------------------------------------
    # 2. Upsert +28 hooks (16 player_hooks + 12 welcome_hooks) -> events_hooks + l10n/{vi,en}
    # -------------------------------------------------------------------------
    story_ev_ids = {str(x["id"]) for x in es.get("events", [])}
    incoming_hooks = list(p_ch.get("player_hooks", [])) + list(p_ta.get("welcome_hooks", []))
    incoming_hooks_en: dict[str, Any] = {}
    incoming_hooks_en.update(p_ch.get("player_hooks_en_l10n", {}))
    incoming_hooks_en.update(p_ta.get("welcome_hooks_en_l10n", {}))

    for h in incoming_hooks:
        hid = str(h.get("id", "")).strip()
        if hid in story_ev_ids:
            errors.append(f"act4 hooks: id {hid!r} collides with events_stories.events")

    eh["templates"], added_hooks, updated_hooks = _upsert_list_by_id(
        eh["templates"], incoming_hooks, label="events_hooks.templates", errors=errors
    )

    for h in incoming_hooks:
        hid = str(h["id"])
        eh_vi["records"][hid] = _normalize_story_or_event_l10n(h, keep_choices=True)
        if hid not in incoming_hooks_en:
            errors.append(f"act4 hooks: missing EN l10n for {hid!r}")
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
    # 3. Merge +16 person_lines (32 -> 48) and +24 world_flag_lines (36 -> 60)
    # -------------------------------------------------------------------------
    pl_vi_pack: dict[str, Any] = p_ta["person_lines"]["vi"]
    pl_en_pack: dict[str, Any] = p_ta["person_lines"]["en"]
    if set(pl_vi_pack.keys()) != set(pl_en_pack.keys()):
        errors.append(f"person_lines VI/EN cast_key mismatch: {set(pl_vi_pack.keys()) ^ set(pl_en_pack.keys())}")

    valid_pl_keys = all_pkeys | arrival_keys
    for ck in pl_vi_pack:
        if ck not in valid_pl_keys:
            errors.append(f"person_lines: unknown cast_key {ck!r}")
            continue
        vi_val = _sanitize_obj_c2(copy.deepcopy(pl_vi_pack[ck]))
        en_val = copy.deepcopy(pl_en_pack[ck])
        _check_en_bare_hv(en_val, f"person_lines.en.{ck}", errors)
        ndl["person_lines"][ck] = vi_val
        ndl_vi["person_lines"][ck] = copy.deepcopy(vi_val)
        ndl_en["person_lines"][ck] = en_val

    wfl_vi_in = p_ta["living_cast_dialogue"]["vi"]["world_flag_lines"]
    wfl_en_in = p_ta["living_cast_dialogue"]["en"]["world_flag_lines"]
    vi_ids = [str(x.get("id", "")) for x in wfl_vi_in]
    en_ids = [str(x.get("id", "")) for x in wfl_en_in]
    if set(vi_ids) != set(en_ids):
        errors.append(f"world_flag_lines: VI/EN id mismatch: {set(vi_ids) ^ set(en_ids)}")
    _check_en_bare_hv(wfl_en_in, "npc_dialogue_lines.en.world_flag_lines", errors)

    ndl["world_flag_lines"], added_wfl, updated_wfl = _upsert_list_by_id(
        ndl.get("world_flag_lines", []), wfl_vi_in, label="base.world_flag_lines", errors=errors
    )
    ndl_vi["world_flag_lines"], _, _ = _upsert_list_by_id(
        ndl_vi.get("world_flag_lines", []), wfl_vi_in, label="vi.world_flag_lines", errors=errors
    )
    ndl_en["world_flag_lines"], _, _ = _upsert_list_by_id(
        ndl_en.get("world_flag_lines", []), wfl_en_in, label="en.world_flag_lines", errors=errors
    )

    after = {
        "cast_life_featured": len(cle_doc["featured_cast"]),
        "cast_life_arrivals": len(cle_doc["timed_arrivals"]),
        "cast_life_courtships": len(cle_doc["courtship_arcs"]),
        "cast_life_scenarios": len(cle_doc["scenarios"]),
        "hooks": len(eh["templates"]),
        "eh_l10n_vi": len(eh_vi["records"]),
        "eh_l10n_en": len(eh_en["records"]),
        "person_lines_base": len(ndl.get("person_lines", {})),
        "person_lines_vi": len(ndl_vi.get("person_lines", {})),
        "person_lines_en": len(ndl_en.get("person_lines", {})),
        "world_flag_lines_base": len(ndl.get("world_flag_lines", [])),
        "world_flag_lines_vi": len(ndl_vi.get("world_flag_lines", [])),
        "world_flag_lines_en": len(ndl_en.get("world_flag_lines", [])),
    }

    print("=== ACT IV 2026-12-05 MERGE SUMMARY ===")
    for k in before:
        print(f"  {k}: {before[k]} -> {after[k]}")
    print(f"  cast_life_l10n_records: vi={len(cle_vi['records'])}, en={len(cle_en['records'])}")
    print(f"  ops: hooks=+{added_hooks}/upd={updated_hooks}, world_flag_lines=+{added_wfl}/upd={updated_wfl}")

    if errors:
        print(f"\n[FAIL] {len(errors)} error(s):", file=sys.stderr)
        for e in errors[:30]:
            print(f"  - {e}", file=sys.stderr)
        return 1

    if dry_run:
        print("\n[OK --dry-run] 0 errors; no files written.")
        return 0

    _save_json(DATA_DIR / "cast_life_events.json", cle_doc, indent=2)
    _save_json(L10N_VI_DIR / "cast_life_events.json", cle_vi, indent=2)
    _save_json(L10N_EN_DIR / "cast_life_events.json", cle_en, indent=2)

    _save_json(DATA_DIR / "events_hooks.json", eh, indent=2)
    _save_json(L10N_VI_DIR / "events_hooks.json", eh_vi, indent=2)
    _save_json(L10N_EN_DIR / "events_hooks.json", eh_en, indent=2)

    _save_json(DATA_DIR / "npc_dialogue_lines.json", ndl, indent=2)
    _save_json(L10N_VI_DIR / "npc_dialogue_lines.json", ndl_vi, indent=2)
    _save_json(L10N_EN_DIR / "npc_dialogue_lines.json", ndl_en, indent=2)

    print("\n[OK] All 9 live Act IV files written cleanly.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Merge Act IV 2026-12-05 staging packs into live game data.")
    parser.add_argument("--dry-run", action="store_true", help="Validate everything without writing files.")
    args = parser.parse_args()
    return run_merge(dry_run=args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())
