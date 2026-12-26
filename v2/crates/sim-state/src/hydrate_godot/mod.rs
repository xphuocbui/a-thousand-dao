//! Godot `world_db.gd` compaction hydration helpers for Wave 1 JSON save import.
//!
//! Expands `_tech_defs`, `_tech_pool`, `_td_shared`, `_td_sub`, `_ll_tk`, `_cp_defs`,
//! `_art_defs`, `_ev_tk`, `_sm`, `_tref`/`_tm`, `_cp`, `_ad`, `_ty`/`_tk`/`_pr`/`_nf`/
//! `_dk`/`_df`/`_hk`/`_er`/`_tp_i`/`_tp_d`/`_rf_i`/`_rf_d`/`_dt`, base64 u16 LE
//! `tree_nodes`, 6-element `thien_phu`, `npc_traits._nm`, `linh_can._lm`, `agent._am`,
//! `memories`, and `life_ledger`, failing closed on corrupt pool references.

mod person;

use serde_json::{Map, Value};
use sim_core::{SimError, SimResult};

pub use person::hydrate_person;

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
    /// Legacy `_tech_pool` array (`world_db.gd:8389-8400`).
    pub tech_pool: Vec<Value>,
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

/// Extracts and hydrates all compaction pools from `raw_db`, failing closed on bad types or refs.
pub fn extract_pools(raw_db: &mut Map<String, Value>) -> SimResult<CompactionPools> {
    let raw_td = take_object_checked(raw_db, "_tech_defs")?;
    let tech_pool = take_array_checked(raw_db, "_tech_pool")?;
    let td_shared = take_array_checked(raw_db, "_td_shared")?;
    let cp_defs = take_array_checked(raw_db, "_cp_defs")?;
    let art_defs = take_array_checked(raw_db, "_art_defs")?;
    let ev_tk = take_array_checked(raw_db, "_ev_tk")?;
    let td_sub = take_array_checked(raw_db, "_td_sub")?;
    let ll_tk = take_array_checked(raw_db, "_ll_tk")?;

    let mut tech_defs = Map::new();
    for (tid, mut dv) in raw_td {
        let Some(obj) = dv.as_object_mut() else {
            return Err(save_corrupt(format!("_tech_defs[{tid}] must be an object")));
        };
        if let Some(sv) = obj.remove("_s") {
            let shared_obj = req_pool_obj(&td_shared, sv, &format!("_tech_defs[{tid}]._s"))?;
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

    Ok(CompactionPools {
        tech_defs,
        tech_pool,
        cp_defs,
        art_defs,
        ev_tk,
        td_sub,
        ll_tk,
    })
}

/// Hydrates a single event dictionary in place, failing closed on invalid pool references.
pub fn hydrate_event(ed: &mut Map<String, Value>, ev_tk: &[Value]) -> SimResult<()> {
    if let Some(tyv) = ed.remove("_ty") {
        let tok = req_pool_val(ev_tk, tyv, "event._ty")?;
        if !ed.contains_key("type") {
            ed.insert("type".to_owned(), tok.clone());
        }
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
        if let Some(tkv) = ed_data.remove("_tk") {
            let tok = req_pool_val(ev_tk, tkv, "event.data._tk")?;
            if !ed_data.contains_key("text_key") {
                ed_data.insert("text_key".to_owned(), tok.clone());
            }
        }
        if let Some(pr_val) = ed_data.remove("_pr") {
            let Some(pr_arr) = pr_val.as_array() else {
                return Err(save_corrupt("event.data._pr must be a 2-element array"));
            };
            if pr_arr.len() != 2 {
                return Err(save_corrupt(format!(
                    "event.data._pr expected length 2, got {}",
                    pr_arr.len()
                )));
            }
            let comp_id = req_pool_val(ev_tk, pr_arr[0].clone(), "event.data._pr[0]")?;
            let mut slots = pr_arr[1].clone();
            if let Some(sl) = slots.as_object_mut() {
                if let Some(ocv) = sl.remove("_oc") {
                    let tok = req_pool_val(ev_tk, ocv, "event.data._pr[1]._oc")?;
                    if !sl.contains_key("outcome") {
                        sl.insert("outcome".to_owned(), tok.clone());
                    }
                }
                if let Some(ttv) = sl.remove("_tt") {
                    let tok = req_pool_val(ev_tk, ttv, "event.data._pr[1]._tt")?;
                    if !sl.contains_key("trait_tag") {
                        sl.insert("trait_tag".to_owned(), tok.clone());
                    }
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
            if !ed_data.contains_key("prose") {
                let mut prose = Map::new();
                prose.insert("comp_id".to_owned(), comp_id.clone());
                prose.insert("slots".to_owned(), slots);
                ed_data.insert("prose".to_owned(), Value::Object(prose));
            }
        }
        if let Some(nfv) = ed_data.remove("_nf") {
            let nf = req_i64(nfv, "event.data._nf")?;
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
            if let Some(v) = ed_data.remove(src) {
                let tok = req_pool_val(ev_tk, v, &format!("event.data.{src}"))?;
                if !ed_data.contains_key(dst) {
                    ed_data.insert(dst.to_owned(), tok.clone());
                }
            }
        }
        if let Some(erv) = ed_data.remove("_er") {
            let er = req_i64(erv, "event.data._er")?;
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
        hydrate_event_tp_keys(ed_data, ev_tk, year_val.as_ref(), season_val.as_ref())?;
        hydrate_event_rf_keys(ed_data, ev_tk)?;
        lifted_text_key = ed_data.get("text_key").cloned();
        lifted_text_params = ed_data.get("text_params").cloned();
    }

    if let Some(dtv) = ed.remove("_dt") {
        let dt = req_i64(dtv, "event._dt")?;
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
    Ok(())
}

/// Hydrates a single item dictionary in place, failing closed on corrupt pool references.
pub fn hydrate_item(it: &mut Map<String, Value>, pools: &CompactionPools) -> SimResult<()> {
    if let Some(cpv) = it.remove("_cp") {
        if !it.contains_key("kind") {
            it.insert("kind".to_owned(), Value::String("cong_phap".to_owned()));
        }
        let cpd = req_pool_obj(&pools.cp_defs, cpv, "item._cp")?;
        for (fk, fv) in cpd {
            if !it.contains_key(fk) {
                it.insert(fk.clone(), fv.clone());
            }
        }
        ensure_empty_arrays(it, CONG_PHAP_EMPTY_ARRS);
        return Ok(());
    }
    if let Some(adv) = it.remove("_ad") {
        if !it.contains_key("kind") {
            it.insert("kind".to_owned(), Value::String("artifact".to_owned()));
        }
        let ard = req_pool_obj(&pools.art_defs, adv, "item._ad")?;
        for (fk, fv) in ard {
            if !it.contains_key(fk) {
                it.insert(fk.clone(), fv.clone());
            }
        }
        ensure_empty_arrays(it, &["affixes"]);
        return Ok(());
    }
    if let Some(tref_val) = it.remove("_tref") {
        if let Some(tref) = tref_val.as_str() {
            let tm = match it.remove("_tm") {
                Some(tmv) => req_i64(tmv, "item._tm")?,
                None => -1,
            };
            if !it.contains_key("kind") {
                it.insert("kind".to_owned(), Value::String("cong_phap".to_owned()));
            }
            if !it.contains_key("tech_id") {
                it.insert("tech_id".to_owned(), Value::String(tref.to_owned()));
            }
            let Some(cdef) = pools.tech_defs.get(tref).and_then(Value::as_object) else {
                return Err(save_corrupt(format!(
                    "item._tref '{tref}' not found in _tech_defs"
                )));
            };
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
            ensure_empty_arrays(it, CONG_PHAP_EMPTY_ARRS);
            return Ok(());
        }
        let tpl = req_pool_obj(&pools.tech_pool, tref_val, "item._tref")?;
        for (mk, mv) in tpl {
            if !it.contains_key(mk) {
                it.insert(mk.clone(), mv.clone());
            }
        }
        ensure_empty_arrays(it, CONG_PHAP_EMPTY_ARRS);
    }
    if let Some(def_val) = it.get("def")
        && let Some(expanded) = expand_legacy_def_tref(def_val, &pools.tech_pool, "item.def")?
    {
        it.insert("def".to_owned(), expanded);
    }
    match it.get("kind").and_then(Value::as_str) {
        Some("cong_phap") => ensure_empty_arrays(it, CONG_PHAP_EMPTY_ARRS),
        Some("artifact") => ensure_empty_arrays(it, &["affixes"]),
        _ => {}
    }
    Ok(())
}

fn hydrate_event_tp_keys(
    ed_data: &mut Map<String, Value>,
    ev_tk: &[Value],
    year_val: Option<&Value>,
    season_val: Option<&Value>,
) -> SimResult<()> {
    if ed_data.contains_key("_tp_i") && ed_data.contains_key("_tp_d") {
        return Err(save_corrupt(
            "event.data cannot contain both _tp_i and _tp_d",
        ));
    }
    let keys = if let Some(v) = ed_data.remove("_tp_i") {
        let s = req_pool_val(ev_tk, v, "event.data._tp_i")?
            .as_str()
            .ok_or_else(|| save_corrupt("event.data._tp_i target must be a string"))?;
        s.split(',')
            .filter(|x| !x.is_empty())
            .map(str::to_owned)
            .collect::<Vec<_>>()
    } else if let Some(v) = ed_data.remove("_tp_d") {
        req_str_list(v, "event.data._tp_d")?
    } else {
        Vec::new()
    };
    if keys.is_empty() {
        return Ok(());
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
    Ok(())
}

fn hydrate_event_rf_keys(ed_data: &mut Map<String, Value>, ev_tk: &[Value]) -> SimResult<()> {
    if ed_data.contains_key("_rf_i") && ed_data.contains_key("_rf_d") {
        return Err(save_corrupt(
            "event.data cannot contain both _rf_i and _rf_d",
        ));
    }
    let keys = if let Some(v) = ed_data.remove("_rf_i") {
        let s = req_pool_val(ev_tk, v, "event.data._rf_i")?
            .as_str()
            .ok_or_else(|| save_corrupt("event.data._rf_i target must be a string"))?;
        s.split(',')
            .filter(|x| !x.is_empty())
            .map(str::to_owned)
            .collect::<Vec<_>>()
    } else if let Some(v) = ed_data.remove("_rf_d") {
        req_str_list(v, "event.data._rf_d")?
    } else {
        Vec::new()
    };
    if keys.is_empty() {
        return Ok(());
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
    Ok(())
}

pub(super) fn expand_legacy_def_tref(
    def_val: &Value,
    tech_pool: &[Value],
    ctx: &str,
) -> SimResult<Option<Value>> {
    let Some(dd) = def_val.as_object() else {
        return Ok(None);
    };
    let Some(tref) = dd.get("_tref") else {
        return Ok(None);
    };
    let mut hydrated = req_pool_obj(tech_pool, tref.clone(), &format!("{ctx}._tref"))?.clone();
    if dd.get("_np").and_then(Value::as_bool) == Some(true) {
        hydrated.insert("passives".to_owned(), Value::Null);
    }
    Ok(Some(Value::Object(hydrated)))
}

fn ensure_empty_arrays(obj: &mut Map<String, Value>, keys: &[&str]) {
    for k in keys {
        if !obj.contains_key(*k) {
            obj.insert((*k).to_owned(), Value::Array(Vec::new()));
        }
    }
}

fn take_object_checked(map: &mut Map<String, Value>, key: &str) -> SimResult<Map<String, Value>> {
    match map.remove(key) {
        None | Some(Value::Null) => Ok(Map::new()),
        Some(Value::Object(m)) => Ok(m),
        Some(_) => Err(save_corrupt(format!("db.{key} must be an object"))),
    }
}

fn take_array_checked(map: &mut Map<String, Value>, key: &str) -> SimResult<Vec<Value>> {
    match map.remove(key) {
        None | Some(Value::Null) => Ok(Vec::new()),
        Some(Value::Array(a)) => Ok(a),
        Some(_) => Err(save_corrupt(format!("db.{key} must be an array"))),
    }
}

pub(super) fn save_corrupt(reason: impl Into<String>) -> SimError {
    SimError::SaveCorrupt {
        reason: reason.into(),
    }
}

pub(super) fn req_i64(v: Value, ctx: &str) -> SimResult<i64> {
    val_to_i64(v).ok_or_else(|| save_corrupt(format!("{ctx} must be an integer")))
}

fn req_str_list(v: Value, ctx: &str) -> SimResult<Vec<String>> {
    let Some(arr) = v.as_array() else {
        return Err(save_corrupt(format!("{ctx} must be an array of strings")));
    };
    arr.iter()
        .map(|item| {
            item.as_str()
                .map(str::to_owned)
                .ok_or_else(|| save_corrupt(format!("{ctx} entry must be a string")))
        })
        .collect()
}

pub(super) fn req_pool_val<'a>(
    pool: &'a [Value],
    idx_val: Value,
    ctx: &str,
) -> SimResult<&'a Value> {
    let idx = val_to_usize(idx_val)
        .ok_or_else(|| save_corrupt(format!("{ctx} must be a non-negative integer index")))?;
    pool.get(idx).ok_or_else(|| {
        save_corrupt(format!(
            "{ctx} index {idx} out of bounds (pool len {})",
            pool.len()
        ))
    })
}

pub(super) fn req_pool_obj<'a>(
    pool: &'a [Value],
    idx_val: Value,
    ctx: &str,
) -> SimResult<&'a Map<String, Value>> {
    req_pool_val(pool, idx_val, ctx)?
        .as_object()
        .ok_or_else(|| save_corrupt(format!("{ctx} target must be an object")))
}

pub(super) fn val_to_i64(v: Value) -> Option<i64> {
    match v {
        Value::Number(n) => n.as_i64().or_else(|| {
            n.as_f64()
                .filter(|f| {
                    f.is_finite()
                        && *f == f.trunc()
                        && *f >= (i64::MIN as f64)
                        && *f < 9_223_372_036_854_775_808.0
                })
                .map(|f| f as i64)
        }),
        _ => None,
    }
}

pub(super) fn val_to_usize(v: Value) -> Option<usize> {
    let i = val_to_i64(v)?;
    usize::try_from(i).ok()
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn extract_pools_and_hydrators_fail_closed_on_bad_refs() {
        let mut bad_tp: Map<String, Value> =
            serde_json::from_value(json!({"_tech_pool": {}})).expect("map");
        assert!(extract_pools(&mut bad_tp).is_err());

        let pools = CompactionPools {
            tech_defs: Map::new(),
            tech_pool: vec![json!({"tech_id": "legacy_a", "passives": []})],
            cp_defs: Vec::new(),
            art_defs: Vec::new(),
            ev_tk: vec![json!("duel")],
            td_sub: Vec::new(),
            ll_tk: Vec::new(),
        };
        let mut item_cp: Map<String, Value> =
            serde_json::from_value(json!({"_cp": 0})).expect("map");
        assert!(hydrate_item(&mut item_cp, &pools).is_err());
        let mut item_ad: Map<String, Value> =
            serde_json::from_value(json!({"_ad": 0})).expect("map");
        assert!(hydrate_item(&mut item_ad, &pools).is_err());
        let mut item_tref: Map<String, Value> =
            serde_json::from_value(json!({"_tref": "missing"})).expect("map");
        assert!(hydrate_item(&mut item_tref, &pools).is_err());
        let mut item_legacy: Map<String, Value> =
            serde_json::from_value(json!({"_tref": 0, "def": {"_tref": 0, "_np": true}}))
                .expect("map");
        hydrate_item(&mut item_legacy, &pools).expect("legacy _tech_pool");
        assert_eq!(
            item_legacy.get("tech_id").and_then(Value::as_str),
            Some("legacy_a")
        );
        assert_eq!(
            item_legacy
                .get("def")
                .and_then(|d| d.get("tech_id"))
                .and_then(Value::as_str),
            Some("legacy_a")
        );
        assert!(
            item_legacy
                .get("def")
                .and_then(|d| d.get("passives"))
                .is_some_and(Value::is_null)
        );
        let mut ev_bad: Map<String, Value> =
            serde_json::from_value(json!({"_ty": 9})).expect("map");
        assert!(hydrate_event(&mut ev_bad, &pools.ev_tk).is_err());
    }

    #[test]
    fn person_hydration_drops_empty_coping_restores_legend_and_keeps_negative_ll_layout() {
        let pools = CompactionPools {
            tech_defs: Map::new(),
            tech_pool: Vec::new(),
            cp_defs: Vec::new(),
            art_defs: Vec::new(),
            ev_tk: Vec::new(),
            td_sub: Vec::new(),
            ll_tk: Vec::new(),
        };
        let mut p: Map<String, Value> = serde_json::from_value(json!({
            "alive": false,
            "cast_compacted": true,
            "last_sect_id": "s2",
            "last_sect_rank": "truong_lao",
            "authored_rank": "noi_mon",
            "npc_traits": {"_nm": 32},
            "life_ledger": [[10, 1, -2, "ev7", "l3", "s2", "det", "p9", "Han", "Sword"]],
            "techniques": {"missing_tech": {"def_ref": "missing_tech"}}
        }))
        .expect("map");
        assert!(hydrate_person(&mut p, &pools).is_err());

        p.remove("techniques");
        hydrate_person(&mut p, &pools).expect("hydrate ok");
        assert!(p.get("npc_traits").and_then(|v| v.get("coping")).is_none());
        assert_eq!(p.get("sect_id").and_then(Value::as_str), Some("s2"));
        assert_eq!(
            p.get("sect_rank").and_then(Value::as_str),
            Some("truong_lao")
        );
        assert_eq!(p.get("authored_rank").and_then(Value::as_str), Some(""));
        let ll0 = p
            .get("life_ledger")
            .and_then(Value::as_array)
            .and_then(|a| a.first())
            .expect("ll0");
        assert_eq!(ll0.get("kind").and_then(Value::as_str), Some("-2"));
        assert_eq!(ll0.get("ev_id").and_then(Value::as_str), Some("ev7"));
        assert_eq!(ll0.get("other_id").and_then(Value::as_str), Some("p9"));

        let mut p_empty_coping: Map<String, Value> =
            serde_json::from_value(json!({"npc_traits": {"coping": {}}})).expect("map");
        hydrate_person(&mut p_empty_coping, &pools).expect("hydrate ok");
        assert!(
            p_empty_coping
                .get("npc_traits")
                .and_then(|v| v.get("coping"))
                .is_none()
        );
    }
}
