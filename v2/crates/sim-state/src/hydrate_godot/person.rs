//! Person record compaction hydration extracted from `hydrate_godot/mod.rs`.

use serde_json::{Map, Value};
use sim_core::{SimError, SimResult};

use crate::base64::decode_base64;

use super::{
    CompactionPools, expand_legacy_def_tref, req_i64, req_pool_val, save_corrupt, val_to_i64,
};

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
const LOW_AUTHORED_RANKS: &[&str] = &["ngoai_mon", "noi_mon", "chap_su", "chan_truyen", "tap_dich"];
const HIGH_SECT_RANKS: &[&str] = &["truong_lao", "tong_chu", "mon_chu"];

/// Hydrates a single person dictionary in place, failing closed on corrupt pool refs.
pub fn hydrate_person(person: &mut Map<String, Value>, pools: &CompactionPools) -> SimResult<()> {
    if let Some(smv) = person.remove("_sm") {
        let sm = req_i64(smv, "person._sm")?;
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
        hydrate_life_ledger(ll, &pools.ll_tk)?;
    }

    restore_dead_legend_header(person);
    restore_dead_stub_defaults(person);

    if let Some(tn_b64) = person
        .get("tree_nodes")
        .and_then(Value::as_str)
        .map(str::to_owned)
    {
        let raw = decode_base64(&tn_b64)?;
        let (pairs, odd_tail) = raw.as_chunks::<2>();
        if !odd_tail.is_empty() {
            return Err(SimError::SaveCorrupt {
                reason: format!("tree_nodes decodes to an odd length of {} bytes", raw.len()),
            });
        }
        let mut decoded = Vec::with_capacity(pairs.len());
        for &chunk in pairs {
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

    if let Some(nt) = person.get_mut("npc_traits").and_then(Value::as_object_mut) {
        if let Some(nmv) = nt.remove("_nm") {
            let nm = req_i64(nmv, "person.npc_traits._nm")?;
            for (i, k) in NPC_TRAITS_EMPTY_ARR_KEYS.iter().enumerate() {
                if (nm & (1i64 << i)) != 0 && !nt.contains_key(*k) {
                    nt.insert((*k).to_owned(), Value::Array(Vec::new()));
                }
            }
            // Bit 5 encodes an empty coping object (`{}`), which corresponds to `None` in v2.
        }
        if nt
            .get("coping")
            .and_then(Value::as_object)
            .is_some_and(Map::is_empty)
        {
            nt.remove("coping");
        }
    }

    if let Some(lc) = person.get_mut("linh_can").and_then(Value::as_object_mut) {
        if let Some(lmv) = lc.remove("_lm") {
            let lm = req_i64(lmv, "person.linh_can._lm")?;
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
        && let Some(amv) = ag.remove("_am")
    {
        let am = req_i64(amv, "person.agent._am")?;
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
        hydrate_person_techs(techs, pools)?;
    }

    Ok(())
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

/// Restores `sect_id`/`last_sect_id`, `sect_rank`/`last_sect_rank`, `milestone_founded_clan`,
/// `signature_forged_item_name`, and clears stale low `authored_rank` on `cast_compacted` dead
/// legends (`world_db.gd:3118-3204`, `8656`).
fn restore_dead_legend_header(person: &mut Map<String, Value>) {
    let is = |key: &str, want: bool| person.get(key).and_then(Value::as_bool) == Some(want);
    if !is("alive", false) || !is("cast_compacted", true) {
        return;
    }
    let trimmed = |map: &Map<String, Value>, key: &str| -> String {
        map.get(key)
            .and_then(Value::as_str)
            .map(str::trim)
            .unwrap_or("")
            .to_owned()
    };
    let mut hint_sect = String::new();
    let mut hint_rank = String::new();
    let mut hint_founded = false;
    let mut hint_sig = String::new();
    if let Some(ll) = person.get("life_ledger").and_then(Value::as_array) {
        for raw_e in ll {
            let Some(ed) = raw_e.as_object() else {
                continue;
            };
            let ek = ed.get("kind").and_then(Value::as_str).unwrap_or("");
            let esid = ed
                .get("sect_id")
                .and_then(Value::as_str)
                .map(str::trim)
                .unwrap_or("");
            if !esid.is_empty() && ek != "sect_defect" {
                hint_sect = esid.to_owned();
            }
            if ek == "sect_elder" && !esid.is_empty() {
                hint_rank = "truong_lao".to_owned();
            }
            if ek == "lineage_founded" {
                let det_l = ed
                    .get("detail")
                    .and_then(Value::as_str)
                    .map(|s| s.trim().to_lowercase())
                    .unwrap_or_default();
                if !det_l.starts_with("su_mon:") && det_l != "su_mon" {
                    hint_founded = true;
                }
            } else if ek == "relic_forged" && hint_sig.is_empty() {
                let iname = ed
                    .get("item_name")
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .unwrap_or("");
                if !iname.is_empty() {
                    hint_sig = iname.to_owned();
                }
            }
        }
    }
    if hint_founded
        && person
            .get("milestone_founded_clan")
            .and_then(Value::as_bool)
            != Some(true)
    {
        person.insert("milestone_founded_clan".to_owned(), Value::Bool(true));
    }
    if !hint_sig.is_empty()
        && person
            .get("signature_forged_item_name")
            .and_then(Value::as_str)
            .is_none_or(|s| s.trim().is_empty())
    {
        person.insert(
            "signature_forged_item_name".to_owned(),
            Value::String(hint_sig),
        );
    }
    let mut sid = trimmed(person, "sect_id");
    if sid.is_empty() {
        sid = trimmed(person, "last_sect_id");
    }
    if sid.is_empty() {
        sid = hint_sect;
    }
    if !sid.is_empty() {
        person.insert("sect_id".to_owned(), Value::String(sid.clone()));
        person.insert("last_sect_id".to_owned(), Value::String(sid));
    }
    let mut srk = trimmed(person, "sect_rank");
    if srk.is_empty() {
        srk = trimmed(person, "last_sect_rank");
    }
    if srk.is_empty() {
        srk = hint_rank;
    }
    if !srk.is_empty() {
        person.insert("sect_rank".to_owned(), Value::String(srk.clone()));
        person.insert("last_sect_rank".to_owned(), Value::String(srk.clone()));
        if HIGH_SECT_RANKS.contains(&srk.as_str())
            && let Some(ark) = person
                .get("authored_rank")
                .and_then(Value::as_str)
                .map(|s| s.trim().to_ascii_lowercase())
            && LOW_AUTHORED_RANKS.contains(&ark.as_str())
        {
            person.insert("authored_rank".to_owned(), Value::String(String::new()));
        }
    }
}

/// Restores the fields v1 drops from compacted dead people (`world_db.gd` `_hydrate`).
fn restore_dead_stub_defaults(person: &mut Map<String, Value>) {
    let is = |key: &str, want: bool| person.get(key).and_then(Value::as_bool) == Some(want);
    if !is("alive", false) || !(is("compacted", true) || is("cast_compacted", true)) {
        return;
    }
    if !person.contains_key("level") {
        let realm = person
            .get("realm_index")
            .cloned()
            .and_then(val_to_i64)
            .unwrap_or(0);
        let level = realm.saturating_mul(10).saturating_add(1).max(1);
        person.insert("level".to_owned(), Value::Number(level.into()));
    }
    if !person.contains_key("tree_baseline") {
        person.insert("tree_baseline".to_owned(), Value::String("v5".to_owned()));
    }
}

fn hydrate_life_ledger(ll: &mut [Value], ll_tk: &[Value]) -> SimResult<()> {
    let str_at = |a: &[Value], idx: usize| -> SimResult<Value> {
        let Some(av) = a.get(idx) else {
            return Ok(Value::String(String::new()));
        };
        if av.is_null() {
            return Ok(Value::String(String::new()));
        }
        if idx >= 4
            && !ll_tk.is_empty()
            && let Some(ti_i64) = val_to_i64(av.clone())
        {
            let tok = usize::try_from(ti_i64)
                .ok()
                .and_then(|ti| ll_tk.get(ti))
                .ok_or_else(|| {
                    save_corrupt(format!(
                        "life_ledger[{idx}] _ll_tk index {ti_i64} out of bounds (pool len {})",
                        ll_tk.len()
                    ))
                })?;
            return Ok(tok.clone());
        }
        Ok(match av {
            Value::String(_) => av.clone(),
            other => Value::String(other.to_string()),
        })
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
        if let Some(ki) = val_to_i64(arr[2].clone()) {
            let kind = usize::try_from(ki)
                .ok()
                .and_then(|u| LIFE_LEDGER_PACK_KINDS.get(u))
                .map_or_else(|| ki.to_string(), |s| (*s).to_owned());
            obj.insert("kind".to_owned(), Value::String(kind));
            obj.insert("ev_id".to_owned(), str_at(arr, 3)?);
            obj.insert("place_id".to_owned(), str_at(arr, 4)?);
            obj.insert("sect_id".to_owned(), str_at(arr, 5)?);
            obj.insert("detail".to_owned(), str_at(arr, 6)?);
            obj.insert("other_id".to_owned(), str_at(arr, 7)?);
            obj.insert("other_name".to_owned(), str_at(arr, 8)?);
            obj.insert("item_name".to_owned(), str_at(arr, 9)?);
        } else {
            obj.insert("kind".to_owned(), arr[2].clone());
            obj.insert("other_id".to_owned(), str_at(arr, 3)?);
            obj.insert("other_name".to_owned(), str_at(arr, 4)?);
            obj.insert("place_id".to_owned(), str_at(arr, 5)?);
            obj.insert("sect_id".to_owned(), str_at(arr, 6)?);
            obj.insert("item_name".to_owned(), str_at(arr, 7)?);
            obj.insert("detail".to_owned(), str_at(arr, 8)?);
            obj.insert("ev_id".to_owned(), str_at(arr, 9)?);
        }
        *slot = Value::Object(obj);
    }
    Ok(())
}

fn hydrate_person_techs(techs: &mut Map<String, Value>, pools: &CompactionPools) -> SimResult<()> {
    let keys: Vec<String> = techs.keys().cloned().collect();
    for tk in keys {
        let Some(entry) = techs.get_mut(&tk) else {
            continue;
        };
        if let Some(layer) = val_to_i64(entry.clone()) {
            let Some(def) = pools.tech_defs.get(&tk) else {
                return Err(save_corrupt(format!(
                    "person technique '{tk}' missing from _tech_defs"
                )));
            };
            let mut m = Map::new();
            m.insert("def".to_owned(), def.clone());
            m.insert("layer".to_owned(), Value::Number(layer.into()));
            m.insert(
                "mastery".to_owned(),
                serde_json::Number::from_f64(0.0).map_or(Value::Null, Value::Number),
            );
            m.insert("seal_seasons".to_owned(), Value::Number(0.into()));
            *entry = Value::Object(m);
        }
        let Some(ed) = entry.as_object_mut() else {
            continue;
        };
        if let Some(ref_val) = ed.remove("def_ref") {
            let ref_id = ref_val
                .as_str()
                .ok_or_else(|| save_corrupt(format!("tech '{tk}'.def_ref must be a string")))?;
            let Some(def) = pools.tech_defs.get(ref_id) else {
                return Err(save_corrupt(format!(
                    "tech '{tk}'.def_ref '{ref_id}' not found in _tech_defs"
                )));
            };
            if !ed.contains_key("def") {
                ed.insert("def".to_owned(), def.clone());
            }
        }
        let tf = match ed.remove("_tf") {
            Some(tfv) => req_i64(tfv, &format!("tech '{tk}'._tf"))?,
            None => 0,
        };
        if (tf & 1) != 0 && !ed.contains_key("mastery") {
            ed.insert(
                "mastery".to_owned(),
                serde_json::Number::from_f64(0.0).map_or(Value::Null, Value::Number),
            );
        }
        if (tf & 2) != 0 && !ed.contains_key("seal_seasons") {
            ed.insert("seal_seasons".to_owned(), Value::Number(0.into()));
        }
        if let Some(def_val) = ed.get("def")
            && let Some(expanded) =
                expand_legacy_def_tref(def_val, &pools.tech_pool, &format!("tech '{tk}'.def"))?
        {
            ed.insert("def".to_owned(), expanded);
        }
        if let Some(dd) = ed.get_mut("def").and_then(Value::as_object_mut) {
            if (tf & 4) != 0 && !dd.contains_key("tech_id") {
                dd.insert("tech_id".to_owned(), Value::String(tk.clone()));
            }
            if (tf & 8) != 0 && !dd.contains_key("seal_clusters") {
                dd.insert("seal_clusters".to_owned(), Value::Array(Vec::new()));
            }
            for (rk, out_k) in [("_ab", "abilities"), ("_bn", "bonuses"), ("_nm", "names")] {
                if let Some(sv_idx) = dd.remove(rk) {
                    let sv = req_pool_val(&pools.td_sub, sv_idx, &format!("tech '{tk}'.def.{rk}"))?;
                    if !dd.contains_key(out_k) {
                        dd.insert(out_k.to_owned(), sv.clone());
                    }
                }
            }
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    fn empty_pools(ll_tk: Vec<Value>) -> CompactionPools {
        CompactionPools {
            tech_defs: Map::new(),
            tech_pool: Vec::new(),
            cp_defs: Vec::new(),
            art_defs: Vec::new(),
            ev_tk: Vec::new(),
            td_sub: Vec::new(),
            ll_tk,
        }
    }

    #[test]
    fn restore_dead_legend_header_derives_clan_and_signature_hints() {
        let mut p: Map<String, Value> = serde_json::from_value(json!({
            "alive": false,
            "cast_compacted": true,
            "life_ledger": [
                {"kind": "lineage_founded", "detail": "su_mon:thanh_van"},
                {"kind": "lineage_founded", "detail": "clan:do"},
                {"kind": "relic_forged", "item_name": "  Thiên Kiếm  "},
                {"kind": "relic_forged", "item_name": "Second Blade"}
            ]
        }))
        .expect("map");
        hydrate_person(&mut p, &empty_pools(Vec::new())).expect("hydrate");
        assert_eq!(
            p.get("milestone_founded_clan").and_then(Value::as_bool),
            Some(true)
        );
        assert_eq!(
            p.get("signature_forged_item_name").and_then(Value::as_str),
            Some("Thiên Kiếm")
        );

        let mut p_sumon: Map<String, Value> = serde_json::from_value(json!({
            "alive": false,
            "cast_compacted": true,
            "life_ledger": [
                {"kind": "lineage_founded", "detail": "su_mon"},
                {"kind": "lineage_founded", "detail": "SU_MON:abc"}
            ]
        }))
        .expect("map");
        hydrate_person(&mut p_sumon, &empty_pools(Vec::new())).expect("hydrate");
        assert!(p_sumon.get("milestone_founded_clan").is_none());
    }

    #[test]
    fn hydrate_life_ledger_rejects_oob_token_index_when_pool_present() {
        let mut p: Map<String, Value> = serde_json::from_value(json!({
            "life_ledger": [[10, 0, 0, "e1", 9999, "", "", "", "", ""]]
        }))
        .expect("map");
        let err = hydrate_person(&mut p, &empty_pools(vec![json!("l1")])).expect_err("oob _ll_tk");
        assert!(err.to_string().contains("out of bounds"), "{err}");

        let mut p_neg: Map<String, Value> = serde_json::from_value(json!({
            "life_ledger": [[10, 0, 0, "e1", -1, "", "", "", "", ""]]
        }))
        .expect("map");
        assert!(hydrate_person(&mut p_neg, &empty_pools(vec![json!("l1")])).is_err());
    }
}
