//! Pure JSON & count helpers extracted from `build_compile.rs` to keep modules concise.

use serde_json::Value;
use sim_core::OrdMap;

use super::build_compile::BuildState;
use super::index_of_name;
use super::library::{CompiledEffect, LibCountSpec, LibItemEntry, LibraryData};
use crate::types::{Constants, EffectDef, MAXEL, ModKeyId, VerbId};

/// Returns `true` when `ef` carries a positive `ModKeyId::DisableFullSet` modifier.
pub(super) fn effect_has_disable_full_set(ef: &EffectDef) -> bool {
    ef.actions.iter().any(|act| {
        act.verb == VerbId::Mod
            && act
                .mod_entries
                .iter()
                .any(|kv| kv.key == ModKeyId::DisableFullSet && kv.val > 0.0)
    })
}

/// Returns `true` when library effect `sh` disables full-set bonuses via flag, passive lines, or records.
pub(super) fn lib_effect_disables_full_set(lib: &LibraryData, sh: &str) -> bool {
    let Some(CompiledEffect::Active(le)) = lib.effects.get(sh) else {
        return false;
    };
    if le.disable_full_set {
        return true;
    }
    if le
        .lines_passive
        .as_deref()
        .is_some_and(effect_has_disable_full_set)
    {
        return true;
    }
    le.records
        .iter()
        .any(|rec| effect_has_disable_full_set(&rec.def))
}

/// Evaluates a library effect `count` specification against worn items and compiled build counts.
pub(super) fn compute_lib_count(
    spec: &LibCountSpec,
    worn: &[Option<&LibItemEntry>],
    counts: &OrdMap<String, f64>,
) -> f64 {
    let res = if spec.has_of {
        let c = counts.get(&spec.of).copied().unwrap_or(0.0);
        if spec.has_cap { c.min(spec.cap) } else { c }
    } else {
        let mut n = 0i32;
        for it in worn.iter().flatten() {
            if spec.has_role {
                if !spec.role.is_empty() && it.role == spec.role {
                    n += 1;
                }
            } else if it
                .art_tags
                .iter()
                .any(|ts| ts.iter().any(|t| t == &spec.art_tag))
            {
                n += 1;
            }
        }
        (n - spec.minus).max(0) as f64
    };
    if spec.has_exact {
        if (res - spec.exact_val).abs() < 1e-9 {
            1.0
        } else {
            0.0
        }
    } else {
        res
    }
}

/// Returns `true` when `key` is an allowed top-level key in `compile_build_json`
/// (`build_compiler.hpp::is_allowed_build_key` + v2 `has_worn_gear` flag).
pub(super) fn is_allowed_build_key(key: &str) -> bool {
    matches!(
        key,
        "name"
            | "realm"
            | "layers"
            | "n_body"
            | "n_qi"
            | "ward"
            | "arts"
            | "items"
            | "modifiers"
            | "purity"
            | "effects"
            | "counters"
            | "states"
            | "unmodelled"
            | "wards"
            | "reserved"
            | "stack_eff"
            | "stack_dur"
            | "body"
            | "divine_sense"
            | "stage_mult"
            | "tree_effects"
            | "tree_lines_on_sheet"
            | "counts"
            | "stack_alias"
            | "no_ward"
            | "diagram_always"
            | "pill"
            | "tech_layers"
            | "tech_effects"
            | "meters"
            | "companions"
            | "bonus_slots"
            | "max_companions"
            | "phu_bao"
            | "diagram"
            | "tags"
            | "life"
            | "free_slots"
            | "prep_choices"
            | "alt_arts"
            | "chosen_tag"
            | "art_guards"
            | "plain_order"
            | "has_worn_gear"
    )
}

fn is_allowed_ward_key(key: &str) -> bool {
    matches!(
        key,
        "model"
            | "payload"
            | "drain_base"
            | "ws_base"
            | "we"
            | "layers"
            | "block"
            | "shield_prep_pts"
    )
}

fn is_allowed_body_key(key: &str) -> bool {
    matches!(key, "block" | "resistance" | "shield" | "layers")
}

/// Validates and parses optional build-level `ward` and `body` dicts onto `st`.
pub(super) fn parse_ward_and_body(who: &str, d: &Value, st: &mut BuildState) -> Result<(), String> {
    if let Some(ward_v) = d.get("ward").filter(|v| !v.is_null()) {
        let Some(wobj) = ward_v.as_object() else {
            return Err(format!("{who}.ward must be a Dictionary"));
        };
        for wk in wobj.keys() {
            if !is_allowed_ward_key(wk) {
                return Err(format!("{who}.ward: unknown field {wk}"));
            }
        }
        let model_s = wobj.get("model").and_then(Value::as_str).unwrap_or("drain");
        if model_s != "drain" {
            return Err(format!(
                "{who}.ward: model '{model_s}' is not compiled for a Character (a drain ward)"
            ));
        }
        st.ward_ws_base = wobj.get("ws_base").and_then(Value::as_f64);
        st.ward_we = wobj.get("we").and_then(Value::as_f64);
        st.ward_payload = wobj.get("payload").and_then(Value::as_f64);
        st.ward_drain_base = wobj.get("drain_base").and_then(Value::as_f64);
        st.ward_block = wobj.get("block").and_then(Value::as_f64);
        st.ward_shield_prep_pts = wobj
            .get("shield_prep_pts")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if let Some(arr) = wobj.get("layers").and_then(Value::as_array) {
            let mut l = [0.0; 4];
            for (i, e) in arr.iter().enumerate().take(4) {
                l[i] = e.as_f64().unwrap_or(0.0);
            }
            st.ward_layers = Some(l);
        }
    }
    if let Some(body_v) = d.get("body").filter(|v| !v.is_null()) {
        let Some(bv) = body_v.as_object() else {
            return Err(format!("{who}.body must be a Dictionary"));
        };
        for bk in bv.keys() {
            if !is_allowed_body_key(bk) {
                return Err(format!("{who}.body: unknown field {bk}"));
            }
        }
        if !bv.is_empty() {
            st.body_present = true;
            st.body_block = bv.get("block").and_then(Value::as_f64).unwrap_or(0.0);
            st.body_resistance = bv.get("resistance").and_then(Value::as_f64).unwrap_or(0.0);
            st.body_shield = bv.get("shield").and_then(Value::as_f64).unwrap_or(0.0);
            if let Some(arr) = bv.get("layers").and_then(Value::as_array) {
                let mut l = [0.0; 4];
                for (i, e) in arr.iter().enumerate().take(4) {
                    l[i] = e.as_f64().unwrap_or(0.0);
                }
                st.body_layers = Some(l);
            }
        }
    }
    Ok(())
}

/// Parses `stack_eff`, `stack_dur`, and validates `stack_alias` build dicts onto `st`.
pub(super) fn parse_stack_dicts(
    k: &Constants,
    who: &str,
    d: &Value,
    st: &mut BuildState,
) -> Result<(), String> {
    for (key, dst, flag) in [
        ("stack_eff", &mut st.stack_eff, &mut st.has_stack_eff),
        ("stack_dur", &mut st.stack_dur, &mut st.has_stack_dur),
    ] {
        if let Some(obj) = d.get(key).and_then(Value::as_object) {
            for (sk, vv) in obj {
                if let Some((el_sv, kd_sv)) = sk.split_once('|') {
                    let ei = if el_sv == "*" {
                        MAXEL as i32
                    } else {
                        index_of_name(&k.el_names, el_sv)
                    };
                    let ki = match kd_sv {
                        "buff" => 0,
                        "debuff" => 1,
                        "*" => 2,
                        _ => continue,
                    };
                    if ei >= 0 {
                        dst[ei as usize][ki] += vv.as_f64().unwrap_or(0.0);
                        *flag = true;
                    }
                }
            }
        }
    }
    if let Some(obj) = d.get("stack_alias").and_then(Value::as_object) {
        for (el_s, lst) in obj {
            let ei = index_of_name(&k.el_names, el_s);
            if ei < 0 {
                return Err(format!(
                    "{who}: stack_alias element {el_s} is not an element"
                ));
            }
            if let Some(arr) = lst.as_array() {
                for e2 in arr {
                    let e2s = e2.as_str().unwrap_or("");
                    let ei2 = index_of_name(&k.el_names, e2s);
                    if !(0..32).contains(&ei2) {
                        return Err(format!(
                            "{who}: stack_alias element {e2s} is not an element"
                        ));
                    }
                    st.stack_alias_mask[ei as usize] |= 1_u32 << (ei2 as u32);
                }
            }
        }
    }
    Ok(())
}
