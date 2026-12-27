//! JSON unpackers for `Setup`, `StatusSpec`, `FilterDef`, `ReadDef`, `CondDef`, and `ScaleDef`
//! matching `native/fight_core/src/pack_common.hpp`.

use serde_json::Value;
use sim_core::OrdMap;

use super::vocab::{
    parse_cond_op, parse_ctx_kind, parse_event_field, parse_layer_idx, parse_simple_side_read,
};
use super::{index_of_name, index_of_status};
use crate::types::{
    CondDef, Constants, FilterDef, FiredWithinWhat, MAXEL, ReadDef, ReadKeyId, Setup, StatusSpec,
    TAG_NONE, fnv1a_64_nz, life_key_hash,
};

pub(crate) fn j_f64(v: &Value, key: &str, default: f64) -> f64 {
    v.get(key)
        .and_then(|x| x.as_f64().or_else(|| x.as_i64().map(|i| i as f64)))
        .unwrap_or(default)
}

/// Decodes a JSON number or boolean (`true -> 1.0`, `false -> 0.0`) matching
/// v1 C++ `Adapter::as_double`.
pub(super) fn val_as_f64_or_bool(v: &Value) -> f64 {
    match v {
        Value::Bool(b) => {
            if *b {
                1.0
            } else {
                0.0
            }
        }
        _ => v.as_f64().unwrap_or(0.0),
    }
}

pub(crate) fn j_f64_req(v: &Value, key: &str) -> Result<f64, String> {
    v.get(key)
        .and_then(|x| x.as_f64().or_else(|| x.as_i64().map(|i| i as f64)))
        .ok_or_else(|| format!("missing numeric key: {key}"))
}

pub(crate) fn val_as_i64(v: &Value) -> Option<i64> {
    v.as_i64().or_else(|| v.as_f64().map(|f| f as i64))
}

pub(crate) fn j_i64(v: &Value, key: &str, default: i64) -> i64 {
    v.get(key).and_then(val_as_i64).unwrap_or(default)
}

pub(crate) fn j_bool(v: &Value, key: &str, default: bool) -> bool {
    v.get(key).and_then(Value::as_bool).unwrap_or(default)
}

pub(crate) fn j_str<'a>(v: &'a Value, key: &str) -> &'a str {
    v.get(key).and_then(Value::as_str).unwrap_or("")
}

pub(crate) fn j_strings(v: &Value) -> Result<Vec<String>, String> {
    let arr = v
        .as_array()
        .ok_or_else(|| "expected string array".to_owned())?;
    let mut out = Vec::with_capacity(arr.len());
    for elem in arr {
        if let Some(s) = elem.as_str() {
            out.push(s.to_owned());
        } else {
            return Err("expected string element in array".to_owned());
        }
    }
    Ok(out)
}

/// Unpacks a fight [`Setup`] from a JSON object (`pack_common.hpp::unpack_setup`).
pub fn unpack_setup_json(k: &Constants, setup: &Value) -> Setup {
    let mut out = Setup::default();
    if !setup.is_object() {
        return out;
    }
    out.no_heal = j_bool(setup, "no_heal", false);
    if let Some(v) = setup.get("start_health_share").filter(|x| !x.is_null()) {
        out.start_health_share = v.as_f64().unwrap_or(1.0);
    }
    if let Some(v) = setup.get("start_qi_share").filter(|x| !x.is_null()) {
        out.start_qi_share = v.as_f64().unwrap_or(1.0);
    }
    if let Some(arr) = setup.get("tags").and_then(Value::as_array) {
        for elem in arr {
            if let Some(ts) = elem.as_str() {
                let tid = k.intern_tag(ts);
                if tid != TAG_NONE && !out.tags.contains(&tid) {
                    out.tags.push(tid);
                }
            }
        }
    }
    out
}

pub(crate) fn apply_status_extra(
    k: &Constants,
    ex: &Value,
    sp: &mut StatusSpec,
) -> Result<(), String> {
    if let Some(v) = ex.get("dur") {
        if v.is_null() {
            sp.dur_mode = 1;
            sp.dur = 0.0;
        } else {
            sp.dur_mode = 2;
            sp.dur = v.as_f64().unwrap_or(0.0);
        }
    }
    if let Some(v) = ex.get("cap") {
        if v.is_null() {
            sp.cap_mode = 1;
            sp.cap = 0.0;
        } else {
            sp.cap_mode = 2;
            sp.cap = v.as_f64().unwrap_or(0.0);
        }
    }
    if let Some(v) = ex.get("layer") {
        sp.has_layer = true;
        sp.layer = v
            .as_i64()
            .or_else(|| v.as_f64().map(|f| f as i64))
            .unwrap_or(0) as i32;
    }
    if let Some(v) = ex.get("tag").and_then(Value::as_str) {
        sp.has_tag = true;
        sp.tag = k.intern_tag(v);
    }
    if let Some(v) = ex.get("crossing").and_then(Value::as_bool) {
        sp.has_crossing = true;
        sp.crossing = v;
    }
    if let Some(v) = ex.get("no_lockout").and_then(Value::as_bool) {
        sp.has_no_lockout = true;
        sp.no_lockout = v;
    }
    if let Some(v) = ex.get("every").filter(|x| !x.is_null()) {
        sp.has_every = true;
        sp.every = v.as_f64().unwrap_or(0.0);
    }
    if let Some(v) = ex.get("cleanse_resist").filter(|x| !x.is_null()) {
        sp.has_cleanse_resist = true;
        sp.cleanse_resist = v.as_f64().unwrap_or(0.0);
    }
    if let Some(v) = ex.get("dur_stack").and_then(Value::as_bool) {
        sp.has_dur_stack = true;
        sp.dur_stack = v;
    }
    if let Some(ds) = ex.get("dtype").and_then(Value::as_str)
        && !ds.is_empty()
    {
        let dt = index_of_name(&k.dt_names, ds);
        if dt < 0 {
            return Err(format!("status spec unknown dtype: {ds}"));
        }
        sp.dtype = dt;
    }
    Ok(())
}

/// Returns `true` when `key` is an allowed raw status spec field
/// (`build_compiler.hpp:370-374`).
#[must_use]
pub fn is_allowed_status_key(key: &str) -> bool {
    matches!(
        key,
        "id" | "stacks"
            | "chance"
            | "dur"
            | "cap"
            | "layer"
            | "tag"
            | "crossing"
            | "no_lockout"
            | "every"
            | "cleanse_resist"
            | "dur_stack"
            | "dtype"
    )
}

/// Unpacks a raw authored [`StatusSpec`] with strict unknown-key rejection
/// (`build_compiler.hpp:744-766`).
pub fn unpack_raw_status_spec(k: &Constants, sd: &Value) -> Result<StatusSpec, String> {
    let Some(obj) = sd.as_object() else {
        return Err("status spec must be a Dictionary".to_owned());
    };
    for ks in obj.keys() {
        if !is_allowed_status_key(ks) {
            return Err(format!("unknown status field {ks}"));
        }
    }
    unpack_status_spec(k, sd, true)
}

/// Unpacks a [`StatusSpec`] from JSON (`pack_common.hpp::unpack_status_spec`).
pub fn unpack_status_spec(
    k: &Constants,
    sd: &Value,
    allow_flat_extras: bool,
) -> Result<StatusSpec, String> {
    let id_str = sd
        .get("id")
        .and_then(Value::as_str)
        .ok_or_else(|| "status spec missing id".to_owned())?;
    let sid = index_of_status(k, id_str);
    if sid < 0 {
        return Err(format!("unknown status: {id_str}"));
    }
    let stacks = match sd.get("stacks").filter(|x| !x.is_null()) {
        Some(v) => v.as_f64().unwrap_or(1.0),
        None if allow_flat_extras => 1.0,
        None => return Err(format!("status {id_str} missing stacks")),
    };
    let chance = match sd.get("chance").filter(|x| !x.is_null()) {
        Some(v) => v.as_f64().unwrap_or(1.0),
        None if allow_flat_extras => 1.0,
        None => return Err(format!("status {id_str} missing chance")),
    };
    let mut sp = StatusSpec {
        sid,
        stacks,
        chance,
        ..StatusSpec::default()
    };
    if let Some(ex) = sd.get("extra").filter(|x| x.is_object()) {
        apply_status_extra(k, ex, &mut sp)?;
    }
    if allow_flat_extras {
        apply_status_extra(k, sd, &mut sp)?;
    }
    Ok(sp)
}

/// Applies one filter key/value pair onto `dst`.
pub fn unpack_filter_key(
    k: &Constants,
    fk: &str,
    val: &Value,
    dst: &mut FilterDef,
) -> Result<(), String> {
    match fk {
        "tags" => {
            let raw = if let Some(s) = val.as_str() {
                vec![s.to_owned()]
            } else {
                j_strings(val)?
            };
            dst.has_tags = true;
            dst.has_any = true;
            dst.tags.clear();
            for ts in raw {
                dst.tags.push(k.intern_tag(&ts));
            }
        }
        "not_tags" => {
            let raw = if let Some(s) = val.as_str() {
                vec![s.to_owned()]
            } else {
                j_strings(val)?
            };
            dst.has_not_tags = true;
            dst.has_any = true;
            dst.not_tags.clear();
            for ts in raw {
                dst.not_tags.push(k.intern_tag(&ts));
            }
        }
        "not_art_id" => {
            let raw = if let Some(s) = val.as_str() {
                vec![s.to_owned()]
            } else {
                j_strings(val)?
            };
            dst.has_not_art_id = true;
            dst.has_any = true;
            dst.not_art_ids.clear();
            for s in raw {
                dst.not_art_ids.push(fnv1a_64_nz(&s));
            }
        }
        "is_crit" => {
            dst.has_is_crit = true;
            dst.has_any = true;
            dst.is_crit = val.as_bool().unwrap_or(false);
        }
        "dtype" => {
            let ds = val.as_str().unwrap_or("");
            let dt = index_of_name(&k.dt_names, ds);
            if dt < 0 {
                return Err(format!("filter unknown dtype: {ds}"));
            }
            dst.has_dtype = true;
            dst.has_any = true;
            dst.dtype = dt;
        }
        "element" => {
            let es = val.as_str().unwrap_or("");
            let el = index_of_name(&k.el_names, es);
            if el < 0 {
                return Err(format!("filter unknown element: {es}"));
            }
            dst.has_element = true;
            dst.has_any = true;
            dst.element = el;
        }
        "kind" => {
            let ks = val.as_str().unwrap_or("");
            let ck = parse_ctx_kind(ks).ok_or_else(|| format!("filter unknown kind: {ks}"))?;
            dst.has_kind = true;
            dst.has_any = true;
            dst.kind = ck;
        }
        "status" => {
            dst.has_status = true;
            dst.has_any = true;
            if let Some(arr) = val.as_array() {
                dst.status_hashes.clear();
                for s in arr
                    .iter()
                    .filter_map(Value::as_str)
                    .filter(|s| !s.is_empty())
                {
                    dst.status_hashes.push(fnv1a_64_nz(s));
                }
                dst.status_hash = dst.status_hashes.first().copied().unwrap_or(0);
            } else {
                dst.status_hash = fnv1a_64_nz(val.as_str().unwrap_or(""));
            }
        }
        "art_id" => {
            dst.has_art_id = true;
            dst.has_any = true;
            dst.art_id_hash = fnv1a_64_nz(val.as_str().unwrap_or(""));
        }
        "source" => {
            dst.has_source = true;
            dst.has_any = true;
            dst.source_hash = fnv1a_64_nz(val.as_str().unwrap_or(""));
        }
        "group" => {
            dst.has_group = true;
            dst.has_any = true;
            dst.group_hash = fnv1a_64_nz(val.as_str().unwrap_or(""));
        }
        _ => return Err(format!("unknown filter key: {fk}")),
    }
    Ok(())
}

/// Unpacks a [`FilterDef`] from JSON.
pub fn unpack_filter(k: &Constants, fd: &Value) -> Result<FilterDef, String> {
    let mut dst = FilterDef::default();
    if let Some(obj) = fd.as_object() {
        for (fk, val) in obj {
            unpack_filter_key(k, fk, val, &mut dst)?;
        }
    }
    Ok(dst)
}

/// Unpacks a [`ReadDef`] from packed JSON (`pack_common.hpp::unpack_read`).
pub fn unpack_read(
    k: &Constants,
    counter_index: &OrdMap<String, i32>,
    rd: &Value,
) -> Result<ReadDef, String> {
    let side = rd
        .get("side")
        .and_then(|x| x.as_i64().or_else(|| x.as_f64().map(|f| f as i64)))
        .ok_or_else(|| "read missing side".to_owned())? as i32;
    let key = rd
        .get("key")
        .and_then(Value::as_str)
        .ok_or_else(|| "read missing key".to_owned())?;
    let param = j_str(rd, "param");
    let window_ms = j_i64(rd, "window_ms", 0);
    let what = j_str(rd, "what");
    let mut out = ReadDef {
        side: side as u8,
        ..ReadDef::default()
    };
    if side == 2 {
        match key {
            "time" => out.key = ReadKeyId::Time,
            "tag" => {
                out.key = ReadKeyId::Tag;
                out.tag_id = k.intern_tag(param);
            }
            "cycle" => {
                if window_ms < 1 {
                    return Err("cycle readable requires window_ms >= 1".to_owned());
                }
                out.key = ReadKeyId::Cycle;
                out.window_ms = window_ms;
            }
            "event" => {
                out.key = ReadKeyId::Event;
                out.event_field = parse_event_field(param)
                    .ok_or_else(|| format!("unknown event readable: event.{param}"))?;
            }
            _ => return Err(format!("unknown no-side readable: {key}")),
        }
        return Ok(out);
    }
    if side != 0 && side != 1 {
        return Err(format!("read invalid side: {side}"));
    }
    if let Some(rk) = parse_simple_side_read(key) {
        out.key = rk;
        return Ok(out);
    }
    match key {
        "buff" | "stack" => {
            let el = index_of_name(&k.el_names, param);
            if el < 0 {
                return Err(format!("read {key} unknown element: {param}"));
            }
            out.key = ReadKeyId::Buff;
            out.el = el;
        }
        "overcap_res" => {
            out.key = ReadKeyId::OvercapRes;
            if param.is_empty() || param == "all" {
                out.dt = -1;
            } else {
                let mut dt = index_of_name(&k.dt_names, param);
                if dt < 0 {
                    let el = index_of_name(&k.el_names, param);
                    if el >= 0 && (el as usize) < MAXEL {
                        dt = k.elem_dt[el as usize];
                    }
                }
                if dt < 0 {
                    return Err(format!("read overcap_res unknown dtype/element: {param}"));
                }
                out.dt = dt;
            }
        }
        "debuff" => {
            let el = index_of_name(&k.el_names, param);
            if el < 0 {
                return Err(format!("read debuff unknown element: {param}"));
            }
            out.key = ReadKeyId::Debuff;
            out.el = el;
        }
        "status" => {
            let sid = index_of_status(k, param);
            if sid < 0 {
                return Err(format!("read status unknown status: {param}"));
            }
            out.key = ReadKeyId::Status;
            out.sid = sid;
        }
        "counter" | "counter_hours" | "counter_this_hour" => {
            out.key = match key {
                "counter" => ReadKeyId::Counter,
                "counter_hours" => ReadKeyId::CounterHours,
                _ => ReadKeyId::CounterThisHour,
            };
            out.str_hash = fnv1a_64_nz(param);
            out.own_counter_idx = if side == 0 {
                counter_index.get(param).copied().unwrap_or(-1)
            } else {
                -1
            };
        }
        "state" => {
            out.key = ReadKeyId::State;
            out.str_hash = fnv1a_64_nz(param);
        }
        "fired_within" => {
            out.key = ReadKeyId::FiredWithin;
            out.window_ms = window_ms;
            match what {
                "all" => out.what = FiredWithinWhat::All,
                "tag" => {
                    out.what = FiredWithinWhat::Tag;
                    out.tag_id = k.intern_tag(param);
                }
                "group" => {
                    out.what = FiredWithinWhat::Group;
                    out.str_hash = fnv1a_64_nz(param);
                }
                "art" => {
                    out.what = FiredWithinWhat::Art;
                    out.str_hash = fnv1a_64_nz(param);
                }
                _ => return Err(format!("fired_within unknown what: {what}")),
            }
        }
        "since" => {
            out.key = ReadKeyId::Since;
            out.str_hash = fnv1a_64_nz(param);
        }
        "step" => {
            out.key = ReadKeyId::Step;
            out.str_hash = fnv1a_64_nz(param);
        }
        "lost_last" => {
            out.key = ReadKeyId::LostLast;
            out.lost_last_hp = param == "hp";
            out.window_ms = window_ms;
        }
        "tech_layer" => {
            out.key = ReadKeyId::TechLayer;
            out.str_hash = fnv1a_64_nz(param);
        }
        "layer" => {
            out.key = ReadKeyId::Layer;
            out.layer_idx = parse_layer_idx(param)
                .ok_or_else(|| format!("read layer unknown layer: {param}"))?;
        }
        "has_tag" => {
            if param.is_empty() {
                return Err("read has_tag missing tag".to_owned());
            }
            out.key = ReadKeyId::HasTag;
            out.tag_id = k.intern_tag(param);
        }
        "life" => {
            if param.is_empty() {
                return Err("read life missing key".to_owned());
            }
            out.key = ReadKeyId::Life;
            out.life_key = life_key_hash(param);
        }
        _ => return Err(format!("unknown or unported readable: {key}")),
    }
    Ok(out)
}

/// Unpacks a [`CondDef`] from packed JSON (`pack_common.hpp::unpack_cond`).
pub fn unpack_cond(
    k: &Constants,
    counter_index: &OrdMap<String, i32>,
    cd: &Value,
) -> Result<CondDef, String> {
    let mut out = CondDef::default();
    if j_bool(cd, "is_any", false) {
        out.is_any = true;
        let subs = cd
            .get("any")
            .and_then(Value::as_array)
            .ok_or_else(|| "any condition missing any array".to_owned())?;
        for elem in subs {
            out.any.push(unpack_cond(k, counter_index, elem)?);
        }
        return Ok(out);
    }
    let read_v = cd
        .get("read")
        .filter(|x| x.is_object())
        .ok_or_else(|| "condition missing read Dictionary".to_owned())?;
    out.read = unpack_read(k, counter_index, read_v)?;
    let op_s = cd.get("op").and_then(Value::as_str).unwrap_or(">=");
    out.op = parse_cond_op(op_s).ok_or_else(|| format!("unknown condition op: {op_s}"))?;
    out.value = j_f64(cd, "value", 0.0);
    Ok(out)
}

/// Unpacks a [`ScaleDef`] from packed JSON (`pack_common.hpp::unpack_scale`).
pub fn unpack_scale(
    k: &Constants,
    counter_index: &OrdMap<String, i32>,
    sd: &Value,
) -> Result<crate::types::ScaleDef, String> {
    let read_v = sd
        .get("read")
        .filter(|x| x.is_object())
        .ok_or_else(|| "scale missing read Dictionary".to_owned())?;
    let read = unpack_read(k, counter_index, read_v)?;
    let per = j_f64(sd, "per", 1.0);
    if per == 0.0 {
        return Err("scale per cannot be 0".to_owned());
    }
    let do_floor = sd
        .get("do_floor")
        .and_then(Value::as_bool)
        .unwrap_or_else(|| j_bool(sd, "floor", true));
    let has_cap = sd
        .get("has_cap")
        .and_then(Value::as_bool)
        .unwrap_or_else(|| sd.get("cap").is_some_and(|v| !v.is_null()));
    let cap = if has_cap { j_f64(sd, "cap", 0.0) } else { 0.0 };
    Ok(crate::types::ScaleDef {
        read,
        per,
        do_floor,
        has_cap,
        cap,
    })
}
