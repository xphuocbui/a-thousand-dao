#!/usr/bin/env python3
"""Deterministic idempotent serial merger for all 4 Act V staging packs (2026-12-05).

Merges `design/world/depth/act5_2026_12_05/pack_act5_*.json` into live `assets/data/`
and `assets/data/l10n/{vi,en}/`:
  1. `assets/data/world_scripted_events.json` + `assets/data/l10n/{vi,en}/world_scripted_events.json` —
     +60 events / +180 branches (108 -> 168 events, 324 -> 504 branches):
       - 24 Geopolitical events (`swe_geo_01..24`)
       - 20 World Eras, Wonders & Qi events (`swe_era_01..20`)
       - 16 Wild World Phenomena events (`swe_phen_01..16`)
     Includes cross-link normalization (`geo_*_fired` flags on all 3 branches of `swe_geo_01..24`,
     `ev_a5_geo_05..08` mediation flags on `swe_geo_01..04` Branch 1, `royal_marriage` `a/b` ->
     `spouse_a/spouse_b`, canonical Wu Xing element normalization for `place_scar`/`region_qi_shift`
     `push`, and `requires_alive: []` on late-era `swe_geo_22`).
  2. `assets/data/events_hooks.json` + `assets/data/l10n/{vi,en}/events_hooks.json` —
     +40 playable hooks (16 geo + 12 era + 12 phen, 521 -> 561) with full VI/EN L10n.
  3. `assets/data/npc_dialogue_lines.json` + `assets/data/l10n/{vi,en}/npc_dialogue_lines.json` —
     +60 `world_flag_lines` (`wfl_61..120`, 60 -> 120) in base + VI + EN.

Usage:
  python -I tools/design/world/merge_act5_2026_12_05.py --dry-run
  python -I tools/design/world/merge_act5_2026_12_05.py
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
STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act5_2026_12_05"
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

# Canonical 1:1 mapping from swe_geo_01..24 event ID -> canonical fired flag required by wfl_61..84.
GEO_FIRED_FLAG_BY_EVENT: dict[str, str] = {
    "swe_geo_01_thunder_sword_ridge_war": "geo_war_1215_fired",
    "swe_geo_02_southern_crucible_clash": "geo_war_1234_fired",
    "swe_geo_03_northern_vein_war": "geo_war_1254_fired",
    "swe_geo_04_star_pivot_compact_campaign": "geo_war_1278_fired",
    "swe_geo_05_flame_and_sword_campaign": "geo_war_1318_fired",
    "swe_geo_06_star_pine_compact": "geo_pact_1210_fired",
    "swe_geo_07_northern_frost_sword_alliance": "geo_pact_1227_fired",
    "swe_geo_08_verdant_tide_maritime_pact": "geo_pact_1245_fired",
    "swe_geo_09_four_pavilion_middle_pact": "geo_pact_1296_fired",
    "swe_geo_10_century_peace_compact": "geo_pact_1338_fired",
    "swe_geo_11_frost_and_flame_schism": "geo_feud_1212_fired",
    "swe_geo_12_sword_and_herb_feud": "geo_feud_1231_fired",
    "swe_geo_13_cauldron_and_thunder_rivalry": "geo_feud_1264_fired",
    "swe_geo_14_star_and_phoenix_rivalry": "geo_feud_1308_fired",
    "swe_geo_15_heaven_treasure_ore_charter": "geo_trade_1208_fired",
    "swe_geo_16_eastern_herb_southern_crucible": "geo_trade_1223_fired",
    "swe_geo_17_southern_sea_beast_corridor": "geo_trade_1249_fired",
    "swe_geo_18_ice_and_flame_stabilizer_pact": "geo_trade_1288_fired",
    "swe_geo_19_verdant_pine_dynastic_wedding": "geo_marriage_1217_fired",
    "swe_geo_20_sunset_phoenix_alliance_marriage": "geo_marriage_1237_fired",
    "swe_geo_21_glacier_moon_noble_union": "geo_marriage_1262_fired",
    "swe_geo_22_grand_century_alliance_wedding": "geo_marriage_1324_fired",
    "swe_geo_23_middle_sect_tribute_dispute": "geo_vassal_1240_fired",
    "swe_geo_24_charter_of_middle_sect_autonomy": "geo_vassal_1302_fired",
}

# Align swe_geo_01..04 Branch 1 (`brokered`) requires_flags directly to ev_a5_geo_05..08 mediation flags.
GEO_WAR_MEDIATION_FLAG_BY_EVENT: dict[str, str] = {
    "swe_geo_01_thunder_sword_ridge_war": "ov_geo_war_1215_mediated",
    "swe_geo_02_southern_crucible_clash": "ov_geo_war_1234_mediated",
    "swe_geo_03_northern_vein_war": "ov_geo_war_1254_mediated",
    "swe_geo_04_star_pivot_compact_campaign": "ov_geo_war_1278_mediated",
}

# Late-era events whose diplomatic pact/dissemination must still fire even if an elder died earlier.
CLEAR_REQUIRES_ALIVE_EVENTS: set[str] = {
    "swe_geo_22_grand_century_alliance_wedding",
}

CANONICAL_MUTATION_KEYS: set[str] = {
    "person",
    "awaken_dao",
    "realm",
    "stage",
    "rank",
    "home",
    "add_tech",
    "grant_traits",
    "set_coping",
    "grant_gear",
    "ties_add",
    "set_world_flags",
    "clear_world_flags",
    "sect_relations",
    "market_shock",
    "reveal_places",
    "place_scar",
    "sect_diplomacy",
    "sect_war_start",
    "sect_war_end",
    "trade_partnership",
    "royal_marriage",
    "vassal_loyalty",
    "region_qi_shift",
    "great_project_start",
    "technique_dissemination",
}

WUXING_ELEMENTS: set[str] = {"kim", "moc", "thuy", "hoa", "tho"}
VARIANT_TO_WUXING: dict[str, str] = {
    "bang": "thuy",
    "loi": "kim",
    "phong": "moc",
}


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
                "requires_flags",
                "forbidden_flags",
                "set_world_flags",
                "clear_world_flags",
                "sect_keys",
                "region_ids",
                "verbs",
                "results",
                "tones",
            ):
                continue
            _check_en_bare_hv(v, f"{label}.{k}", errors)


def _normalize_hook_l10n(rec: dict[str, Any]) -> dict[str, Any]:
    """Normalize a hook L10n record to match live `l10n/{vi,en}/events_hooks.json` schema."""
    out: dict[str, Any] = {}
    for fld in ("title", "text", "log"):
        if fld in rec and isinstance(rec[fld], str):
            out[fld] = _sanitize_vi_c2(rec[fld])
    if isinstance(rec.get("choices"), list):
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


def _normalize_push(push: dict[str, Any], label: str, errors: list[str]) -> dict[str, float]:
    out: dict[str, float] = {}
    for elem, val in push.items():
        canon = VARIANT_TO_WUXING.get(str(elem).strip(), str(elem).strip())
        if canon not in WUXING_ELEMENTS:
            errors.append(f"{label}: unknown qi push element {elem!r}")
            continue
        out[canon] = round(out.get(canon, 0.0) + float(val), 6)
    return out


def _normalize_scripted_event(
    raw_ev: dict[str, Any],
    *,
    all_pkeys: set[str],
    all_skeys: set[str],
    place_cids: set[int],
    region_cids: set[int],
    tech_ids: set[str],
    gp_kinds: set[str],
    errors: list[str],
) -> dict[str, Any]:
    ev = copy.deepcopy(raw_ev)
    eid = str(ev.get("id", "")).strip()
    if not eid:
        errors.append("scripted event missing id")
        return ev

    if eid in CLEAR_REQUIRES_ALIVE_EVENTS:
        ev["requires_alive"] = []

    if ev.get("sect") and str(ev["sect"]) not in all_skeys:
        errors.append(f"{eid}: unknown sect {ev['sect']!r}")

    for ck in ev.get("requires_alive", []):
        if str(ck) not in all_pkeys:
            errors.append(f"{eid}: unknown requires_alive cast_key {ck!r}")

    geo_fired_flag = GEO_FIRED_FLAG_BY_EVENT.get(eid)
    geo_med_flag = GEO_WAR_MEDIATION_FLAG_BY_EVENT.get(eid)

    branches = ev.get("branches", [])
    if len(branches) != 3:
        errors.append(f"{eid}: expected 3 branches, got {len(branches)}")

    for b_idx, br in enumerate(branches):
        bid = str(br.get("branch_id", f"b{b_idx}")).strip()
        blabel = f"{eid}.{bid}"

        # Sanitize VI & check EN bare HV
        if isinstance(br.get("headline_vi"), str):
            br["headline_vi"] = _sanitize_vi_c2(br["headline_vi"])
        if isinstance(br.get("headline_en"), str):
            _check_en_bare_hv(br["headline_en"], f"{blabel}.headline_en", errors)

        chron = br.get("chronicle")
        if not isinstance(chron, dict) or not str(chron.get("id", "")).strip():
            errors.append(f"{blabel}: missing chronicle or chronicle.id")
        else:
            if isinstance(chron.get("text_vi"), str):
                chron["text_vi"] = _sanitize_vi_c2(chron["text_vi"])
            if isinstance(chron.get("text_en"), str):
                _check_en_bare_hv(chron["text_en"], f"{blabel}.chronicle.text_en", errors)
            if chron.get("place") is not None and int(chron["place"]) not in place_cids:
                errors.append(f"{blabel}: invalid chronicle.place {chron['place']!r}")
            for sk in chron.get("sects", []):
                if str(sk) not in all_skeys:
                    errors.append(f"{blabel}: invalid chronicle.sect {sk!r}")
            for pk in chron.get("people", []):
                if str(pk) not in all_pkeys:
                    errors.append(f"{blabel}: invalid chronicle.person {pk!r}")

        # Align swe_geo_01..04 Branch 1 (`brokered`) requires_flags to ev_a5_geo_05..08 mediation flags
        if b_idx == 0 and geo_med_flag is not None:
            br["requires_flags"] = [geo_med_flag]

        mut = br.get("mutations")
        if not isinstance(mut, dict):
            mut = {}
            br["mutations"] = mut

        # Validate mutation keys against ScriptedWorldEvents._apply_mutations
        unknown_muts = set(mut.keys()) - CANONICAL_MUTATION_KEYS
        if unknown_muts:
            errors.append(f"{blabel}: unknown mutation keys {sorted(unknown_muts)}")

        # Ensure canonical geo_*_fired flag on ALL 3 branches of swe_geo_01..24
        if geo_fired_flag is not None:
            wflags = list(mut.get("set_world_flags", []))
            if geo_fired_flag not in wflags:
                wflags.append(geo_fired_flag)
            mut["set_world_flags"] = wflags

        # Normalize royal_marriage: `a`/`b` -> `spouse_a`/`spouse_b`
        if "royal_marriage" in mut:
            raw_rms = mut["royal_marriage"]
            if isinstance(raw_rms, dict):
                raw_rms = [raw_rms]
            norm_rms: list[dict[str, Any]] = []
            for rm in raw_rms:
                nrm = copy.deepcopy(rm)
                if "spouse_a" not in nrm and "a" in nrm:
                    nrm["spouse_a"] = nrm.pop("a")
                if "spouse_b" not in nrm and "b" in nrm:
                    nrm["spouse_b"] = nrm.pop("b")
                for k in ("spouse_a", "spouse_b"):
                    if nrm.get(k) and str(nrm[k]) not in all_pkeys:
                        errors.append(f"{blabel}.royal_marriage: unknown {k}={nrm[k]!r}")
                for k in ("sect_a", "sect_b"):
                    if nrm.get(k) and str(nrm[k]) not in all_skeys:
                        errors.append(f"{blabel}.royal_marriage: unknown {k}={nrm[k]!r}")
                norm_rms.append(nrm)
            mut["royal_marriage"] = norm_rms

        # Normalize vassal_loyalty: canonical `vassal` key (ScriptedWorldEvents accepts `vassal` or `sect`)
        if "vassal_loyalty" in mut:
            raw_vls = mut["vassal_loyalty"]
            if isinstance(raw_vls, dict):
                raw_vls = [raw_vls]
            norm_vls: list[dict[str, Any]] = []
            for vl in raw_vls:
                nvl = copy.deepcopy(vl)
                if "vassal" not in nvl and "sect" in nvl:
                    nvl["vassal"] = nvl.pop("sect")
                nvl.pop("lord", None)
                if str(nvl.get("vassal", "")) not in all_skeys:
                    errors.append(f"{blabel}.vassal_loyalty: unknown vassal={nvl.get('vassal')!r}")
                norm_vls.append(nvl)
            mut["vassal_loyalty"] = norm_vls

        # Normalize place_scar & region_qi_shift push elements to canonical Wu Xing
        if "place_scar" in mut:
            raw_ps = mut["place_scar"]
            if isinstance(raw_ps, dict):
                raw_ps = [raw_ps]
            for ps in raw_ps:
                if int(ps.get("place", -1)) not in place_cids:
                    errors.append(f"{blabel}.place_scar: invalid place={ps.get('place')!r}")
                if isinstance(ps.get("push"), dict):
                    ps["push"] = _normalize_push(ps["push"], f"{blabel}.place_scar", errors)
            mut["place_scar"] = raw_ps

        if "region_qi_shift" in mut:
            raw_rqs = mut["region_qi_shift"]
            if isinstance(raw_rqs, dict):
                raw_rqs = [raw_rqs]
            for rqs in raw_rqs:
                if int(rqs.get("region_id", -1)) not in region_cids:
                    errors.append(f"{blabel}.region_qi_shift: invalid region_id={rqs.get('region_id')!r}")
                if isinstance(rqs.get("push"), dict):
                    rqs["push"] = _normalize_push(rqs["push"], f"{blabel}.region_qi_shift", errors)
            mut["region_qi_shift"] = raw_rqs

        # Validate great_project_start
        if "great_project_start" in mut:
            raw_gps = mut["great_project_start"]
            if isinstance(raw_gps, dict):
                raw_gps = [raw_gps]
            for gpe in raw_gps:
                if str(gpe.get("sect", "")) not in all_skeys:
                    errors.append(f"{blabel}.great_project_start: unknown sect={gpe.get('sect')!r}")
                if int(gpe.get("place", -1)) not in place_cids:
                    errors.append(f"{blabel}.great_project_start: invalid place={gpe.get('place')!r}")
                if str(gpe.get("kind", "")) not in gp_kinds:
                    errors.append(f"{blabel}.great_project_start: unknown kind={gpe.get('kind')!r}")
            mut["great_project_start"] = raw_gps

        # Validate technique_dissemination
        if "technique_dissemination" in mut:
            raw_tds = mut["technique_dissemination"]
            if isinstance(raw_tds, dict):
                raw_tds = [raw_tds]
            for tde in raw_tds:
                tid = str(tde.get("tech_id", tde.get("tech", "")))
                if tid not in tech_ids:
                    errors.append(f"{blabel}.technique_dissemination: unknown tech_id={tid!r}")
                if tde.get("sect") and str(tde["sect"]) not in all_skeys:
                    errors.append(f"{blabel}.technique_dissemination: unknown sect={tde['sect']!r}")
                if tde.get("inventor") and str(tde["inventor"]) not in all_pkeys:
                    errors.append(f"{blabel}.technique_dissemination: unknown inventor={tde['inventor']!r}")
            mut["technique_dissemination"] = raw_tds

    return ev


def run_merge(*, dry_run: bool) -> int:
    # Load all 4 Act V staging packs
    p_geo_ev = _load(STAGING_DIR / "pack_act5_geopolitical_events.json")
    p_geo_hd = _load(STAGING_DIR / "pack_act5_geo_hooks_and_dialogue.json")
    p_era = _load(STAGING_DIR / "pack_act5_eras_wonders_and_qi.json")
    p_phen = _load(STAGING_DIR / "pack_act5_wild_world_phenomena.json")

    # Load live reference data
    wh = _load(DATA_DIR / "world_history.json")
    wc = _load(DATA_DIR / "world_continent.json")
    es = _load(DATA_DIR / "events_stories.json")
    techs_doc = _load(DATA_DIR / "items_cong_phap.json")
    gp_doc = _load(DATA_DIR / "great_projects.json")

    all_pkeys = {str(p["key"]) for p in wh["people"]}
    all_skeys = {str(s["key"]) for s in wh.get("sects", [])}
    place_cids = {int(p["id"]) for p in wc.get("places", []) if "id" in p}
    region_cids = {int(r["id"]) for r in wc.get("regions", []) if "id" in r}
    tech_list = techs_doc.get("templates", techs_doc.get("techniques", [])) if isinstance(techs_doc, dict) else techs_doc
    tech_ids = {str(t["id"]) for t in tech_list if isinstance(t, dict) and "id" in t}
    gp_kinds = set(gp_doc.get("projects", gp_doc.get("kinds", {})).keys())

    # Load target live data + L10n overlays
    wse = _load(DATA_DIR / "world_scripted_events.json")
    wse_vi = _load(L10N_VI_DIR / "world_scripted_events.json")
    wse_en = _load(L10N_EN_DIR / "world_scripted_events.json")

    eh = _load(DATA_DIR / "events_hooks.json")
    eh_vi = _load(L10N_VI_DIR / "events_hooks.json")
    eh_en = _load(L10N_EN_DIR / "events_hooks.json")

    ndl = _load(DATA_DIR / "npc_dialogue_lines.json")
    ndl_vi = _load(L10N_VI_DIR / "npc_dialogue_lines.json")
    ndl_en = _load(L10N_EN_DIR / "npc_dialogue_lines.json")

    before = {
        "wse_events": len(wse["events"]),
        "wse_branches": sum(len(e.get("branches", [])) for e in wse["events"]),
        "wse_l10n_vi": len(wse_vi["records"]),
        "wse_l10n_en": len(wse_en["records"]),
        "hooks": len(eh["templates"]),
        "eh_l10n_vi": len(eh_vi["records"]),
        "eh_l10n_en": len(eh_en["records"]),
        "world_flag_lines_base": len(ndl.get("world_flag_lines", [])),
        "world_flag_lines_vi": len(ndl_vi.get("world_flag_lines", [])),
        "world_flag_lines_en": len(ndl_en.get("world_flag_lines", [])),
    }

    errors: list[str] = []

    # Verify geo_fired_flag coverage matches wfl_61..84 requires_flags exactly
    wfl_geo_flags = {
        str(f)
        for wf in p_geo_hd["geo_world_flag_lines"]["vi"]
        for f in wf.get("requires_flags", [])
    }
    mapped_geo_flags = set(GEO_FIRED_FLAG_BY_EVENT.values())
    if wfl_geo_flags != mapped_geo_flags:
        errors.append(f"GEO_FIRED_FLAG_BY_EVENT mismatch vs wfl_61..84: {wfl_geo_flags ^ mapped_geo_flags}")

    # -------------------------------------------------------------------------
    # 1. Upsert +60 Scripted World Events + 180 L10n records (VI + EN)
    # -------------------------------------------------------------------------
    raw_incoming_events = (
        list(p_geo_ev["events"]) + list(p_era["events"]) + list(p_phen["events"])
    )
    norm_events = [
        _normalize_scripted_event(
            ev,
            all_pkeys=all_pkeys,
            all_skeys=all_skeys,
            place_cids=place_cids,
            region_cids=region_cids,
            tech_ids=tech_ids,
            gp_kinds=gp_kinds,
            errors=errors,
        )
        for ev in raw_incoming_events
    ]

    wse["events"], added_wse, updated_wse = _upsert_list_by_id(
        wse["events"], norm_events, label="world_scripted_events.events", errors=errors, sanitize_c2=False
    )

    for ev in norm_events:
        for br in ev.get("branches", []):
            chron = br.get("chronicle", {})
            cid = str(chron.get("id", "")).strip()
            if not cid:
                continue
            wse_vi["records"][cid] = {
                "text": str(chron.get("text_vi", "")),
                "headline": str(br.get("headline_vi", "")),
            }
            wse_en["records"][cid] = {
                "text": str(chron.get("text_en", "")),
                "headline": str(br.get("headline_en", "")),
            }

    # Verify 100% chronicle ID parity across base, VI, EN
    all_chron_ids: set[str] = set()
    for ev in wse["events"]:
        for br in ev.get("branches", []):
            cid = str(br.get("chronicle", {}).get("id", "")).strip()
            if cid:
                all_chron_ids.add(cid)
    if set(wse_vi["records"].keys()) != all_chron_ids:
        errors.append(f"world_scripted_events VI l10n key mismatch: {set(wse_vi['records'].keys()) ^ all_chron_ids}")
    if set(wse_en["records"].keys()) != all_chron_ids:
        errors.append(f"world_scripted_events EN l10n key mismatch: {set(wse_en['records'].keys()) ^ all_chron_ids}")

    # -------------------------------------------------------------------------
    # 2. Upsert +40 Playable Hooks (16 geo + 12 era + 12 phen) + VI/EN L10n
    # -------------------------------------------------------------------------
    story_ev_ids = {str(x["id"]) for x in es.get("events", [])}
    incoming_hooks = (
        list(p_geo_hd["geo_hooks"]) + list(p_era["era_hooks"]) + list(p_phen["phen_hooks"])
    )
    incoming_hooks_en: dict[str, Any] = {}
    incoming_hooks_en.update(p_geo_hd["geo_hooks_en_l10n"])
    incoming_hooks_en.update(p_era["era_hooks_en_l10n"])
    incoming_hooks_en.update(p_phen["phen_hooks_en_l10n"])

    for h in incoming_hooks:
        hid = str(h.get("id", "")).strip()
        if hid in story_ev_ids:
            errors.append(f"act5 hooks: id {hid!r} collides with events_stories.events")

    eh["templates"], added_hooks, updated_hooks = _upsert_list_by_id(
        eh["templates"], incoming_hooks, label="events_hooks.templates", errors=errors
    )

    for h in incoming_hooks:
        hid = str(h["id"])
        eh_vi["records"][hid] = _normalize_hook_l10n(h)
        if hid not in incoming_hooks_en:
            errors.append(f"act5 hooks: missing EN l10n for {hid!r}")
        else:
            rec_en = _normalize_hook_l10n(incoming_hooks_en[hid])
            _check_en_bare_hv(rec_en, f"events_hooks.en.{hid}", errors)
            eh_en["records"][hid] = rec_en

    for t in eh["templates"]:
        hid = str(t["id"])
        if hid not in eh_vi["records"]:
            errors.append(f"events_hooks VI l10n missing {hid!r}")
        if hid not in eh_en["records"]:
            errors.append(f"events_hooks EN l10n missing {hid!r}")

    # -------------------------------------------------------------------------
    # 3. Upsert +60 world_flag_lines (wfl_61..120) in base + VI + EN
    # -------------------------------------------------------------------------
    wfl_vi_in = (
        list(p_geo_hd["geo_world_flag_lines"]["vi"])
        + list(p_era["era_world_flag_lines"]["vi"])
        + list(p_phen["phen_world_flag_lines"]["vi"])
    )
    wfl_en_in = (
        list(p_geo_hd["geo_world_flag_lines"]["en"])
        + list(p_era["era_world_flag_lines"]["en"])
        + list(p_phen["phen_world_flag_lines"]["en"])
    )

    vi_ids = [str(x.get("id", "")) for x in wfl_vi_in]
    en_ids = [str(x.get("id", "")) for x in wfl_en_in]
    if set(vi_ids) != set(en_ids):
        errors.append(f"world_flag_lines: VI/EN id mismatch: {set(vi_ids) ^ set(en_ids)}")
    _check_en_bare_hv(wfl_en_in, "npc_dialogue_lines.en.world_flag_lines", errors)

    # Verify every incoming wfl's requires_flags is set by at least one Act V scripted event!
    all_set_flags: set[str] = set()
    for ev in norm_events:
        for br in ev.get("branches", []):
            for wf in br.get("mutations", {}).get("set_world_flags", []):
                all_set_flags.add(str(wf))
    for wfl in wfl_vi_in:
        wid = str(wfl.get("id", ""))
        for rf in wfl.get("requires_flags", []):
            if str(rf) not in all_set_flags:
                errors.append(f"world_flag_lines.{wid}: requires_flag {rf!r} is never set by any Act V event")

    ndl["world_flag_lines"], added_wfl, updated_wfl = _upsert_list_by_id(
        ndl.get("world_flag_lines", []), wfl_vi_in, label="base.world_flag_lines", errors=errors
    )
    ndl_vi["world_flag_lines"], _, _ = _upsert_list_by_id(
        ndl_vi.get("world_flag_lines", []), wfl_vi_in, label="vi.world_flag_lines", errors=errors
    )
    ndl_en["world_flag_lines"], _, _ = _upsert_list_by_id(
        ndl_en.get("world_flag_lines", []), wfl_en_in, label="en.world_flag_lines", errors=errors, sanitize_c2=False
    )

    after = {
        "wse_events": len(wse["events"]),
        "wse_branches": sum(len(e.get("branches", [])) for e in wse["events"]),
        "wse_l10n_vi": len(wse_vi["records"]),
        "wse_l10n_en": len(wse_en["records"]),
        "hooks": len(eh["templates"]),
        "eh_l10n_vi": len(eh_vi["records"]),
        "eh_l10n_en": len(eh_en["records"]),
        "world_flag_lines_base": len(ndl.get("world_flag_lines", [])),
        "world_flag_lines_vi": len(ndl_vi.get("world_flag_lines", [])),
        "world_flag_lines_en": len(ndl_en.get("world_flag_lines", [])),
    }

    print("=== ACT V 2026-12-05 MERGE SUMMARY ===")
    for k in before:
        print(f"  {k}: {before[k]} -> {after[k]}")
    print(
        f"  ops: wse=+{added_wse}/upd={updated_wse}, "
        f"hooks=+{added_hooks}/upd={updated_hooks}, "
        f"world_flag_lines=+{added_wfl}/upd={updated_wfl}"
    )

    if errors:
        print(f"\n[FAIL] {len(errors)} error(s):", file=sys.stderr)
        for e in errors[:30]:
            print(f"  - {e}", file=sys.stderr)
        return 1

    if dry_run:
        print("\n[OK --dry-run] 0 errors; no files written.")
        return 0

    _save_json(DATA_DIR / "world_scripted_events.json", wse, indent=2)
    _save_json(L10N_VI_DIR / "world_scripted_events.json", wse_vi, indent=2)
    _save_json(L10N_EN_DIR / "world_scripted_events.json", wse_en, indent=2)

    _save_json(DATA_DIR / "events_hooks.json", eh, indent=2)
    _save_json(L10N_VI_DIR / "events_hooks.json", eh_vi, indent=2)
    _save_json(L10N_EN_DIR / "events_hooks.json", eh_en, indent=2)

    _save_json(DATA_DIR / "npc_dialogue_lines.json", ndl, indent=2)
    _save_json(L10N_VI_DIR / "npc_dialogue_lines.json", ndl_vi, indent=2)
    _save_json(L10N_EN_DIR / "npc_dialogue_lines.json", ndl_en, indent=2)

    print("\n[OK] All 9 live Act V files written cleanly.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Merge Act V 2026-12-05 staging packs into live game data.")
    parser.add_argument("--dry-run", action="store_true", help="Validate everything without writing files.")
    args = parser.parse_args()
    return run_merge(dry_run=args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())
