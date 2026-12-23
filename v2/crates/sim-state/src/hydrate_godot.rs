//! Godot `world_db.gd` compaction hydration helpers for Wave 1 JSON save import.
//!
//! Expands `_tech_defs`, `_td_shared`, `_td_sub`, `_ll_tk`, `_cp_defs`, `_art_defs`,
//! `_ev_tk`, `_sm`, `_tref`/`_tm`, `_cp`, `_ad`, `_ty`/`_tk`/`_pr`/`_nf`/`_dk`/`_df`/
//! `_hk`/`_er`/`_tp_i`/`_tp_d`/`_rf_i`/`_rf_d`/`_dt`, base64 u16 LE `tree_nodes`,
//! 6-element `thien_phu`, `npc_traits._nm`, `linh_can._lm`, `agent._am`, `memories`,
//! and `life_ledger` without losing a single field.

use serde_json::{Map, Value};
use sim_core::{SimError, SimResult};

const LIFE_LEDGER_PACK_KINDS: &[&str] = &[
    "breakthrough",
    "sect_join",
    "sect_elder",
    "sect_defect",
    "marriage",
    "sworn_bond",
    "betrayal",
    "arc_climax",
    "relic_forged",
    "relic_claimed",
    "lineage_founded",
    "great_war",
    "milestone_climax",
    "death",
    "widowed",
];
const THIEN_PHU_PACK_KEYS: &[&str] = &[
    "ngo_tinh", "can_cot", "than_hon", "khi_van", "dao_tam", "mi_luc",
];
const NPC_TRAITS_EMPTY_ARR_KEYS: &[&str] = &["fate", "gained", "talent", "path", "health"];
const CONG_PHAP_EMPTY_ARRS: &[&str] = &["bonuses", "passives", "abilities", "seal_clusters"];
const TECH_DEF_ITEM_FIELDS: &[&str] = &[
    "name",
    "tier",
    "tier_name",
    "tech_kind",
    "names",
    "layers",
    "bonuses",
    "passives",
    "abilities",
    "seal_clusters",
    "origin",
];

/// Hydrated shared definition pools extracted from top-level `db._*` keys.
pub struct CompactionPools {
    /// Hydrated `_tech_defs` map keyed by tech ID.
    pub tech_defs: Map<String, Value>,
    /// `_cp_defs` array.
    pub cp_defs: Vec<Value>,
    /// `_art_defs` array.
    pub art_defs: Vec<Value>,
    /// `_ev_tk` string token array.
    pub ev_tk: Vec<Value>,
    /// `_td_sub` sub-array pool.
    pub td_sub: Vec<Value>,
    /// `_ll_tk` life-ledger token pool.
    pub ll_tk: Vec<Value>,
}

/// Extracts and hydrates all compaction pools from `raw_db`.
pub fn extract_pools(raw_db: &mut Map<String, Value>) -> CompactionPools {
    let raw_td = take_object(raw_db, "_tech_defs");
    let td_shared = take_array(raw_db, "_td_shared");
    let cp_defs = take_array(raw_db, "_cp_defs");
    let art_defs = take_array(raw_db, "_art_defs");
    let ev_tk = take_array(raw_db, "_ev_tk");
    let td_sub = take_array(raw_db, "_td_sub");
    let ll_tk = take_array(raw_db, "_ll_tk");

    let mut tech_defs = Map::new();
    for (tid, mut dv) in raw_td {
        if let Some(obj) = dv.as_object_mut() {
            if let Some(si) = obj.remove("_s").and_then(|v| v.as_u64())
                && let Some(shared_obj) = td_shared.get(si as usize).and_then(Value::as_object)
            {
                for (fk, fv) in shared_obj {
                    if !obj.contains_key(fk) {
                        obj.insert(fk.clone(), fv.clone());
                    }
                }
            }
            if !obj.contains_key("tech_id") {
                obj.insert("tech_id".to_owned(), Value::String(tid.clone()));
            }
            tech_defs.insert(tid, dv);
        }
    }

    CompactionPools {
        tech_defs,
        cp_defs,
        art_defs,
        ev_tk,
        td_sub,
        ll_tk,
    }
}

/// Hydrates a single event dictionary in place.
pub fn hydrate_event(ed: &mut Map<String, Value>, ev_tk: &[Value]) {
    if let Some(tyi) = ed.remove("_ty").and_then(val_to_usize)
        && let Some(tok) = ev_tk.get(tyi)
        && !ed.contains_key("type")
    {
        ed.insert("type".to_owned(), tok.clone());
    }
    ed.entry("people".to_owned())
        .or_insert_with(|| Value::Array(Vec::new()));
    ed.entry("places".to_owned())
        .or_insert_with(|| Value::Array(Vec::new()));
    ed.entry("items".to_owned())
        .or_insert_with(|| Value::Array(Vec::new()));
    ed.entry("text".to_owned())
        .or_insert_with(|| Value::String(String::new()));

    let year_val = ed.get("year").cloned();
    let season_val = ed.get("season").cloned();
    let people_val = ed.get("people").cloned();
    let places_val = ed.get("places").cloned();

    let mut lifted_text_key: Option<Value> = None;
    let mut lifted_text_params: Option<Value> = None;
    if let Some(ed_data) = ed.get_mut("data").and_then(Value::as_object_mut) {
        if let Some(tki) = ed_data.remove("_tk").and_then(val_to_usize)
            && let Some(tok) = ev_tk.get(tki)
            && !ed_data.contains_key("text_key")
        {
            ed_data.insert("text_key".to_owned(), tok.clone());
        }
        if let Some(pr_val) = ed_data.remove("_pr")
            && let Some(pr_arr) = pr_val.as_array()
            && pr_arr.len() == 2
            && let Some(cidi) = val_to_usize(pr_arr[0].clone())
            && let Some(comp_id) = ev_tk.get(cidi)
            && !ed_data.contains_key("prose")
        {
            let mut slots = pr_arr[1].clone();
            if let Some(sl) = slots.as_object_mut() {
                if let Some(oci) = sl.remove("_oc").and_then(val_to_usize)
                    && let Some(tok) = ev_tk.get(oci)
                    && !sl.contains_key("outcome")
                {
                    sl.insert("outcome".to_owned(), tok.clone());
                }
                if let Some(tti) = sl.remove("_tt").and_then(val_to_usize)
                    && let Some(tok) = ev_tk.get(tti)
                    && !sl.contains_key("trait_tag")
                {
                    sl.insert("trait_tag".to_owned(), tok.clone());
                }
                if sl.remove("_p0").is_some()
                    && let Some(p0) = places_val
                        .as_ref()
                        .and_then(Value::as_array)
                        .and_then(|a| a.first())
                    && !sl.contains_key("place_id")
                {
                    sl.insert("place_id".to_owned(), p0.clone());
                }
            }
            let mut prose = Map::new();
            prose.insert("comp_id".to_owned(), comp_id.clone());
            prose.insert("slots".to_owned(), slots);
            ed_data.insert("prose".to_owned(), Value::Object(prose));
        }
        if let Some(nf) = ed_data.remove("_nf").and_then(val_to_i64) {
            if (nf & 1) != 0 && !ed_data.contains_key("news") {
                ed_data.insert("news".to_owned(), Value::Bool(true));
            }
            if (nf & 2) != 0 && !ed_data.contains_key("newsworthy") {
                ed_data.insert("newsworthy".to_owned(), Value::Bool(true));
            }
            if (nf & 4) != 0 && !ed_data.contains_key("chronicle") {
                ed_data.insert("chronicle".to_owned(), Value::Bool(true));
            }
        }
        for (src, dst) in [("_dk", "kind"), ("_df", "family"), ("_hk", "hook_kind")] {
            if let Some(idx) = ed_data.remove(src).and_then(val_to_usize)
                && let Some(tok) = ev_tk.get(idx)
                && !ed_data.contains_key(dst)
            {
                ed_data.insert(dst.to_owned(), tok.clone());
            }
        }
        if let Some(er) = ed_data.remove("_er").and_then(val_to_i64) {
            if (er & 1) != 0
                && let Some(a) = people_val
                    .as_ref()
                    .and_then(Value::as_array)
                    .and_then(|arr| arr.first())
                && !ed_data.contains_key("a")
            {
                ed_data.insert("a".to_owned(), a.clone());
            }
            if (er & 2) != 0
                && let Some(b) = people_val
                    .as_ref()
                    .and_then(Value::as_array)
                    .and_then(|arr| arr.get(1))
                && !ed_data.contains_key("b")
            {
                ed_data.insert("b".to_owned(), b.clone());
            }
            if (er & 4) != 0
                && let Some(p) = places_val
                    .as_ref()
                    .and_then(Value::as_array)
                    .and_then(|arr| arr.first())
                && !ed_data.contains_key("place")
            {
                ed_data.insert("place".to_owned(), p.clone());
            }
        }
        hydrate_event_tp_keys(ed_data, ev_tk, year_val.as_ref(), season_val.as_ref());
        hydrate_event_rf_keys(ed_data, ev_tk);
        lifted_text_key = ed_data.get("text_key").cloned();
        lifted_text_params = ed_data.get("text_params").cloned();
    }

    if let Some(dt) = ed.remove("_dt").and_then(val_to_i64) {
        if (dt & 1) != 0
            && !ed.contains_key("text_key")
            && let Some(tk) = lifted_text_key
        {
            ed.insert("text_key".to_owned(), tk);
        }
        if (dt & 2) != 0
            && !ed.contains_key("text_params")
            && let Some(tp) = lifted_text_params
        {
            ed.insert("text_params".to_owned(), tp);
        }
    }
}

/// Hydrates a single item dictionary in place.
pub fn hydrate_item(it: &mut Map<String, Value>, pools: &CompactionPools) {
    if let Some(cpi) = it.remove("_cp").and_then(val_to_usize) {
        if !it.contains_key("kind") {
            it.insert("kind".to_owned(), Value::String("cong_phap".to_owned()));
        }
        if let Some(cpd) = pools.cp_defs.get(cpi).and_then(Value::as_object) {
            for (fk, fv) in cpd {
                if !it.contains_key(fk) {
                    it.insert(fk.clone(), fv.clone());
                }
            }
        }
        ensure_empty_arrays(it, CONG_PHAP_EMPTY_ARRS);
        return;
    }
    if let Some(adi) = it.remove("_ad").and_then(val_to_usize) {
        if !it.contains_key("kind") {
            it.insert("kind".to_owned(), Value::String("artifact".to_owned()));
        }
        if let Some(ard) = pools.art_defs.get(adi).and_then(Value::as_object) {
            for (fk, fv) in ard {
                if !it.contains_key(fk) {
                    it.insert(fk.clone(), fv.clone());
                }
            }
        }
        ensure_empty_arrays(it, &["affixes"]);
        return;
    }
    if let Some(tref) = it
        .remove("_tref")
        .and_then(|v| v.as_str().map(str::to_owned))
    {
        let tm = it.remove("_tm").and_then(val_to_i64).unwrap_or(-1);
        if !it.contains_key("kind") {
            it.insert("kind".to_owned(), Value::String("cong_phap".to_owned()));
        }
        if !it.contains_key("tech_id") {
            it.insert("tech_id".to_owned(), Value::String(tref.clone()));
        }
        if let Some(cdef) = pools.tech_defs.get(&tref).and_then(Value::as_object) {
            for (idx, fk) in TECH_DEF_ITEM_FIELDS.iter().enumerate() {
                if tm >= 0 && (tm & (1i64 << idx)) == 0 {
                    continue;
                }
                if !it.contains_key(*fk)
                    && let Some(cv) = cdef.get(*fk)
                {
                    it.insert((*fk).to_owned(), cv.clone());
                }
            }
        }
        ensure_empty_arrays(it, CONG_PHAP_EMPTY_ARRS);
        return;
    }
    match it.get("kind").and_then(Value::as_str) {
        Some("cong_phap") => ensure_empty_arrays(it, CONG_PHAP_EMPTY_ARRS),
        Some("artifact") => ensure_empty_arrays(it, &["affixes"]),
        _ => {}
    }
}

/// Hydrates a single person dictionary in place.
pub fn hydrate_person(person: &mut Map<String, Value>, pools: &CompactionPools) -> SimResult<()> {
    if let Some(sm) = person.remove("_sm").and_then(val_to_i64) {
        if (sm & 1) != 0 && !person.contains_key("created_by") {
            person.insert(
                "created_by".to_owned(),
                Value::String("worldgen".to_owned()),
            );
        }
        if (sm & 2) != 0 && !person.contains_key("death_cause") {
            person.insert(
                "death_cause".to_owned(),
                Value::String("Thọ nguyên cạn kiệt".to_owned()),
            );
        }
        if (sm & 4) != 0 && !person.contains_key("gender") {
            person.insert("gender".to_owned(), Value::String("male".to_owned()));
        } else if (sm & 8) != 0 && !person.contains_key("gender") {
            person.insert("gender".to_owned(), Value::String("female".to_owned()));
        }
        if (sm & 16) != 0 && !person.contains_key("compacted") {
            person.insert("compacted".to_owned(), Value::Bool(true));
        }
        if (sm & 32) != 0 && !person.contains_key("sect_rank") {
            person.insert(
                "sect_rank".to_owned(),
                Value::String("ngoai_mon".to_owned()),
            );
        } else if (sm & 64) != 0 && !person.contains_key("sect_rank") {
            person.insert("sect_rank".to_owned(), Value::String("noi_mon".to_owned()));
        }
        if (sm & 128) != 0 && !person.contains_key("home_id") {
            person.insert("home_id".to_owned(), Value::String(String::new()));
        }
        if (sm & 256) != 0 && !person.contains_key("has_ledger_or_biography_milestone") {
            person.insert(
                "has_ledger_or_biography_milestone".to_owned(),
                Value::Bool(true),
            );
        }
        if (sm & 512) != 0 && !person.contains_key("cast_compacted") {
            person.insert("cast_compacted".to_owned(), Value::Bool(true));
        }
    }

    if let Some(mems) = person.get_mut("memories").and_then(Value::as_array_mut) {
        hydrate_memories(mems);
    }
    if let Some(ll) = person.get_mut("life_ledger").and_then(Value::as_array_mut) {
        hydrate_life_ledger(ll, &pools.ll_tk);
    }

    if let Some(tn_b64) = person
        .get("tree_nodes")
        .and_then(Value::as_str)
        .map(str::to_owned)
    {
        let raw = decode_base64(&tn_b64)?;
        let mut decoded = Vec::with_capacity(raw.len() / 2);
        for &chunk in raw.as_chunks::<2>().0 {
            let v = u16::from_le_bytes(chunk);
            decoded.push(Value::Number(v.into()));
        }
        person.insert("tree_nodes".to_owned(), Value::Array(decoded));
    }

    if let Some(arr) = person.get("thien_phu").and_then(Value::as_array)
        && arr.len() == 6
    {
        let mut tp_obj = Map::new();
        for (i, k) in THIEN_PHU_PACK_KEYS.iter().enumerate() {
            tp_obj.insert((*k).to_owned(), arr[i].clone());
        }
        person.insert("thien_phu".to_owned(), Value::Object(tp_obj));
    }

    if let Some(nt) = person.get_mut("npc_traits").and_then(Value::as_object_mut)
        && let Some(nm) = nt.remove("_nm").and_then(val_to_i64)
    {
        for (i, k) in NPC_TRAITS_EMPTY_ARR_KEYS.iter().enumerate() {
            if (nm & (1i64 << i)) != 0 && !nt.contains_key(*k) {
                nt.insert((*k).to_owned(), Value::Array(Vec::new()));
            }
        }
        if (nm & (1i64 << 5)) != 0 && !nt.contains_key("coping") {
            nt.insert("coping".to_owned(), Value::Object(Map::new()));
        }
    }

    if let Some(lc) = person.get_mut("linh_can").and_then(Value::as_object_mut) {
        if let Some(lm) = lc.remove("_lm").and_then(val_to_i64) {
            if (lm & 1) != 0 && !lc.contains_key("variants") {
                lc.insert("variants".to_owned(), Value::Object(Map::new()));
            }
            if (lm & 2) != 0 && !lc.contains_key("declined") {
                lc.insert("declined".to_owned(), Value::Array(Vec::new()));
            }
            if (lm & 4) != 0 && !lc.contains_key("rolled") {
                lc.insert("rolled".to_owned(), Value::Array(Vec::new()));
            }
        } else if lc.contains_key("rolled") && !lc.contains_key("variants") {
            lc.insert("variants".to_owned(), Value::Object(Map::new()));
        }
    }

    if let Some(ag) = person.get_mut("agent").and_then(Value::as_object_mut)
        && let Some(am) = ag.remove("_am").and_then(val_to_i64)
    {
        if (am & 1) != 0 && !ag.contains_key("ambitions") {
            ag.insert("ambitions".to_owned(), Value::Array(Vec::new()));
        }
        if (am & 2) != 0 && !ag.contains_key("arc_id") {
            ag.insert("arc_id".to_owned(), Value::String(String::new()));
        }
        if (am & 4) != 0 && !ag.contains_key("goal_cooldowns") {
            ag.insert("goal_cooldowns".to_owned(), Value::Object(Map::new()));
        }
        if (am & 8) != 0 && !ag.contains_key("visited_cycle_ids") {
            ag.insert("visited_cycle_ids".to_owned(), Value::Array(Vec::new()));
        }
        if (am & 16) != 0 && !ag.contains_key("last_notable_season") {
            ag.insert(
                "last_notable_season".to_owned(),
                Value::Number((-1i64).into()),
            );
        }
        if (am & 32) != 0 && !ag.contains_key("promoted_season") {
            ag.insert("promoted_season".to_owned(), Value::Number((-1i64).into()));
        }
        if (am & 64) != 0 && !ag.contains_key("state") {
            ag.insert(
                "state".to_owned(),
                Value::String("IDLE_CULTIVATING".to_owned()),
            );
        }
        if (am & 128) != 0 && !ag.contains_key("sticky_tier") {
            ag.insert("sticky_tier".to_owned(), Value::Number(2.into()));
        }
        if (am & 256) != 0 && !ag.contains_key("tier") {
            ag.insert("tier".to_owned(), Value::Number(2.into()));
        }
    }

    if let Some(techs) = person.get_mut("techniques").and_then(Value::as_object_mut) {
        hydrate_person_techs(techs, pools);
    }

    Ok(())
}

fn hydrate_event_tp_keys(
    ed_data: &mut Map<String, Value>,
    ev_tk: &[Value],
    year_val: Option<&Value>,
    season_val: Option<&Value>,
) {
    let keys = if let Some(idx) = ed_data.remove("_tp_i").and_then(val_to_usize) {
        ev_tk
            .get(idx)
            .and_then(Value::as_str)
            .map(|s| {
                s.split(',')
                    .filter(|x| !x.is_empty())
                    .map(str::to_owned)
                    .collect::<Vec<_>>()
            })
            .unwrap_or_default()
    } else if let Some(arr) = ed_data.remove("_tp_d").and_then(|v| v.as_array().cloned()) {
        arr.into_iter()
            .filter_map(|v| v.as_str().map(str::to_owned))
            .collect()
    } else {
        Vec::new()
    };
    if keys.is_empty() {
        return;
    }
    let mut extra_from_data = Map::new();
    for k in &keys {
        if let Some(v) = ed_data.get(k)
            && k != "text_key"
            && k != "text_params"
            && k != "refs"
        {
            extra_from_data.insert(k.clone(), v.clone());
        }
    }
    if let Some(tp) = ed_data
        .get_mut("text_params")
        .and_then(Value::as_object_mut)
    {
        for k in keys {
            if tp.contains_key(&k) {
                continue;
            }
            if k == "year"
                && let Some(y) = year_val
            {
                tp.insert(k, y.clone());
            } else if k == "season"
                && let Some(s) = season_val
            {
                tp.insert(k, s.clone());
            } else if let Some(v) = extra_from_data.get(&k) {
                tp.insert(k, v.clone());
            } else if let Some(stem) = k.strip_suffix("_name")
                && let Some(v) = tp.get(stem).cloned()
            {
                tp.insert(k, v);
            }
        }
    }
}

fn hydrate_event_rf_keys(ed_data: &mut Map<String, Value>, ev_tk: &[Value]) {
    let keys = if let Some(idx) = ed_data.remove("_rf_i").and_then(val_to_usize) {
        ev_tk
            .get(idx)
            .and_then(Value::as_str)
            .map(|s| {
                s.split(',')
                    .filter(|x| !x.is_empty())
                    .map(str::to_owned)
                    .collect::<Vec<_>>()
            })
            .unwrap_or_default()
    } else if let Some(arr) = ed_data.remove("_rf_d").and_then(|v| v.as_array().cloned()) {
        arr.into_iter()
            .filter_map(|v| v.as_str().map(str::to_owned))
            .collect()
    } else {
        Vec::new()
    };
    if keys.is_empty() {
        return;
    }
    let tp_snap = ed_data
        .get("text_params")
        .and_then(Value::as_object)
        .cloned();
    if let (Some(tp), Some(rf)) = (
        tp_snap,
        ed_data.get_mut("refs").and_then(Value::as_object_mut),
    ) {
        for k in keys {
            if !rf.contains_key(&k)
                && let Some(v) = tp.get(&k)
            {
                rf.insert(k, v.clone());
            }
        }
    }
}

fn hydrate_memories(mems: &mut [Value]) {
    for slot in mems.iter_mut() {
        let Some(arr) = slot.as_array() else {
            continue;
        };
        if arr.len() < 3 {
            continue;
        }
        let mut obj = Map::new();
        obj.insert("yr".to_owned(), arr[0].clone());
        obj.insert("s".to_owned(), arr[1].clone());
        obj.insert("kind".to_owned(), arr[2].clone());
        if let Some(r) = arr.get(3)
            && !r.is_null()
        {
            obj.insert("ref_id".to_owned(), r.clone());
        }
        if let Some(p) = arr.get(4)
            && p.is_object()
        {
            obj.insert("params".to_owned(), p.clone());
        }
        if let Some(k) = arr.get(5)
            && !k.is_null()
        {
            obj.insert("key".to_owned(), k.clone());
        }
        *slot = Value::Object(obj);
    }
}

fn hydrate_life_ledger(ll: &mut [Value], ll_tk: &[Value]) {
    let str_at = |a: &[Value], idx: usize| -> Value {
        let Some(av) = a.get(idx) else {
            return Value::String(String::new());
        };
        if av.is_null() {
            return Value::String(String::new());
        }
        if idx >= 4
            && !ll_tk.is_empty()
            && let Some(ti) = val_to_usize(av.clone())
            && let Some(tok) = ll_tk.get(ti)
        {
            return tok.clone();
        }
        match av {
            Value::String(_) => av.clone(),
            other => Value::String(other.to_string()),
        }
    };
    for slot in ll.iter_mut() {
        let Some(arr) = slot.as_array() else {
            continue;
        };
        if arr.len() < 3 {
            continue;
        }
        let mut obj = Map::new();
        obj.insert("y".to_owned(), arr[0].clone());
        obj.insert("sn".to_owned(), arr[1].clone());
        if let Some(ki) = val_to_usize(arr[2].clone()) {
            let kind = LIFE_LEDGER_PACK_KINDS
                .get(ki)
                .map_or_else(|| ki.to_string(), |s| (*s).to_owned());
            obj.insert("kind".to_owned(), Value::String(kind));
            obj.insert("ev_id".to_owned(), str_at(arr, 3));
            obj.insert("place_id".to_owned(), str_at(arr, 4));
            obj.insert("sect_id".to_owned(), str_at(arr, 5));
            obj.insert("detail".to_owned(), str_at(arr, 6));
            obj.insert("other_id".to_owned(), str_at(arr, 7));
            obj.insert("other_name".to_owned(), str_at(arr, 8));
            obj.insert("item_name".to_owned(), str_at(arr, 9));
        } else {
            obj.insert("kind".to_owned(), arr[2].clone());
            obj.insert("other_id".to_owned(), str_at(arr, 3));
            obj.insert("other_name".to_owned(), str_at(arr, 4));
            obj.insert("place_id".to_owned(), str_at(arr, 5));
            obj.insert("sect_id".to_owned(), str_at(arr, 6));
            obj.insert("item_name".to_owned(), str_at(arr, 7));
            obj.insert("detail".to_owned(), str_at(arr, 8));
            obj.insert("ev_id".to_owned(), str_at(arr, 9));
        }
        *slot = Value::Object(obj);
    }
}

fn hydrate_person_techs(techs: &mut Map<String, Value>, pools: &CompactionPools) {
    let keys: Vec<String> = techs.keys().cloned().collect();
    for tk in keys {
        let Some(entry) = techs.get_mut(&tk) else {
            continue;
        };
        if let Some(layer) = val_to_i64(entry.clone())
            && let Some(def) = pools.tech_defs.get(&tk)
        {
            let mut m = Map::new();
            m.insert("def".to_owned(), def.clone());
            m.insert("layer".to_owned(), Value::Number(layer.into()));
            m.insert(
                "mastery".to_owned(),
                serde_json::Number::from_f64(0.0).map_or(Value::Null, Value::Number),
            );
            m.insert("seal_seasons".to_owned(), Value::Number(0.into()));
            *entry = Value::Object(m);
            continue;
        }
        let Some(ed) = entry.as_object_mut() else {
            continue;
        };
        if !ed.contains_key("def")
            && let Some(ref_id) = ed
                .remove("def_ref")
                .and_then(|v| v.as_str().map(str::to_owned))
            && let Some(def) = pools.tech_defs.get(&ref_id)
        {
            ed.insert("def".to_owned(), def.clone());
        }
        let tf = ed.remove("_tf").and_then(val_to_i64).unwrap_or(0);
        if (tf & 1) != 0 && !ed.contains_key("mastery") {
            ed.insert(
                "mastery".to_owned(),
                serde_json::Number::from_f64(0.0).map_or(Value::Null, Value::Number),
            );
        }
        if (tf & 2) != 0 && !ed.contains_key("seal_seasons") {
            ed.insert("seal_seasons".to_owned(), Value::Number(0.into()));
        }
        if let Some(dd) = ed.get_mut("def").and_then(Value::as_object_mut) {
            if (tf & 4) != 0 && !dd.contains_key("tech_id") {
                dd.insert("tech_id".to_owned(), Value::String(tk.clone()));
            }
            if (tf & 8) != 0 && !dd.contains_key("seal_clusters") {
                dd.insert("seal_clusters".to_owned(), Value::Array(Vec::new()));
            }
            for (rk, out_k) in [("_ab", "abilities"), ("_bn", "bonuses"), ("_nm", "names")] {
                if let Some(si) = dd.remove(rk).and_then(val_to_usize)
                    && let Some(sv) = pools.td_sub.get(si)
                    && !dd.contains_key(out_k)
                {
                    dd.insert(out_k.to_owned(), sv.clone());
                }
            }
        }
    }
}

fn ensure_empty_arrays(obj: &mut Map<String, Value>, keys: &[&str]) {
    for k in keys {
        if !obj.contains_key(*k) {
            obj.insert((*k).to_owned(), Value::Array(Vec::new()));
        }
    }
}

fn take_object(map: &mut Map<String, Value>, key: &str) -> Map<String, Value> {
    match map.remove(key) {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    }
}

fn take_array(map: &mut Map<String, Value>, key: &str) -> Vec<Value> {
    match map.remove(key) {
        Some(Value::Array(a)) => a,
        _ => Vec::new(),
    }
}

fn val_to_i64(v: Value) -> Option<i64> {
    match v {
        Value::Number(n) => n.as_i64().or_else(|| n.as_f64().map(|f| f as i64)),
        _ => None,
    }
}

fn val_to_usize(v: Value) -> Option<usize> {
    let i = val_to_i64(v)?;
    usize::try_from(i).ok()
}

fn decode_base64(input: &str) -> SimResult<Vec<u8>> {
    let mut out = Vec::with_capacity((input.len() / 4) * 3);
    let mut buf = [0u8; 4];
    let mut len = 0usize;
    let mut pad = 0usize;
    for b in input.bytes() {
        if b.is_ascii_whitespace() {
            continue;
        }
        let val = match b {
            b'A'..=b'Z' => b - b'A',
            b'a'..=b'z' => b - b'a' + 26,
            b'0'..=b'9' => b - b'0' + 52,
            b'+' => 62,
            b'/' => 63,
            b'=' => {
                pad += 1;
                0
            }
            _ => {
                return Err(SimError::SaveCorrupt {
                    reason: format!("invalid base64 byte {b} in tree_nodes"),
                });
            }
        };
        buf[len] = val;
        len += 1;
        if len == 4 {
            let n = (u32::from(buf[0]) << 18)
                | (u32::from(buf[1]) << 12)
                | (u32::from(buf[2]) << 6)
                | u32::from(buf[3]);
            out.push(((n >> 16) & 0xff) as u8);
            if pad < 2 {
                out.push(((n >> 8) & 0xff) as u8);
            }
            if pad < 1 {
                out.push((n & 0xff) as u8);
            }
            len = 0;
            pad = 0;
        }
    }
    Ok(out)
}
