//! Packed JSON unpackers for [`OverrideOp`], [`ArtOverrideDef`], and [`ArtBase`].

use serde_json::Value;

use super::pack_expr::{j_bool, j_f64, j_f64_req, j_i64, j_str, j_strings, unpack_status_spec};
use super::{index_of_name, req_vocab_idx};
use crate::types::{
    ArtBase, ArtDef, ArtOverrideDef, Constants, DT_LEAST_RESISTED, OverrideFieldKind, OverrideOp,
    Pool, TAG_NONE, fnv1a_64_nz, rebuild_art_ctx,
};

pub fn unpack_override_field(k: &Constants, ks: &str, val: &Value) -> Result<OverrideOp, String> {
    let mut op = OverrideOp::default();
    match ks {
        "c_art" | "c" => {
            op.kind = OverrideFieldKind::C;
            op.num = val.as_f64().unwrap_or(0.0);
        }
        "statuses" => {
            op.kind = OverrideFieldKind::Statuses;
            let arr = val
                .as_array()
                .ok_or_else(|| "override statuses must be array".to_owned())?;
            for elem in arr {
                op.statuses.push(unpack_status_spec(k, elem, true)?);
            }
        }
        "buff" | "debuff" => {
            op.kind = if ks == "buff" {
                OverrideFieldKind::Buff
            } else {
                OverrideFieldKind::Debuff
            };
            if let Some(arr) = val.as_array() {
                op.num = arr.first().and_then(Value::as_f64).unwrap_or(0.0);
                op.num2 = arr.get(1).and_then(Value::as_f64).unwrap_or(-1.0);
            } else if val.is_object() {
                op.num = j_f64(val, "n", 0.0);
                op.num2 = j_f64(val, "dur", -1.0);
            }
        }
        "split" => {
            op.kind = OverrideFieldKind::Split;
            for e in val
                .as_array()
                .ok_or_else(|| "override split must be array".to_owned())?
            {
                op.split.push(e.as_f64().unwrap_or(0.0));
            }
        }
        "convert" => {
            op.kind = OverrideFieldKind::Convert;
            if val.is_null() {
                op.num = 0.0;
                op.int_val = -1;
            } else {
                let share = val
                    .get("share")
                    .or_else(|| val.get("convert_share"))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                op.num = share;
                if share != 0.0 {
                    let to_s = val
                        .get("to")
                        .or_else(|| val.get("convert_to"))
                        .and_then(Value::as_str)
                        .ok_or_else(|| "override convert missing to".to_owned())?;
                    op.int_val = if to_s == "least_resisted" {
                        DT_LEAST_RESISTED
                    } else {
                        req_vocab_idx(&k.dt_names, to_s, "override convert unknown dtype")?
                    };
                } else {
                    op.int_val = -1;
                }
            }
        }
        "bypass" => {
            op.kind = OverrideFieldKind::Bypass;
            op.num = val.as_f64().unwrap_or(0.0);
        }
        "c_heal" | "heal" => {
            op.kind = OverrideFieldKind::Heal;
            op.num = val.as_f64().unwrap_or(0.0);
        }
        "qi_restore" => {
            op.kind = OverrideFieldKind::QiRestore;
            op.num = val.as_f64().unwrap_or(0.0);
        }
        "cleanse" => {
            op.kind = OverrideFieldKind::Cleanse;
            op.int_val = val
                .as_i64()
                .or_else(|| val.as_f64().map(|f| f as i64))
                .unwrap_or(0) as i32;
        }
        "soul_part" => {
            op.kind = OverrideFieldKind::SoulPart;
            op.num = val.as_f64().unwrap_or(0.0);
        }
        "dtype" | "kind" => {
            op.kind = OverrideFieldKind::Dtype;
            let ds = val.as_str().unwrap_or("");
            op.int_val = req_vocab_idx(&k.dt_names, ds, "override unknown dtype")?;
        }
        "tags" => {
            op.kind = OverrideFieldKind::Tags;
            for ts in j_strings(val)? {
                let tid = k.intern_tag(&ts);
                if tid != TAG_NONE {
                    op.tags.push(tid);
                }
            }
        }
        _ => return Err(format!("unknown art override key: {ks}")),
    }
    Ok(op)
}

/// Unpacks an [`ArtOverrideDef`] from packed JSON (`pack_common.hpp::unpack_override`).
pub fn unpack_override(k: &Constants, ovd: &Value) -> Result<ArtOverrideDef, String> {
    let mut ov = ArtOverrideDef::default();
    if let Some(vals) = ovd
        .get("values")
        .or_else(|| ovd.get("fields"))
        .filter(|x| x.is_object())
    {
        if let Some(keys_v) = ovd.get("keys").filter(|x| !x.is_null()) {
            for ks in j_strings(keys_v)? {
                let v = vals
                    .get(&ks)
                    .ok_or_else(|| format!("override missing value for {ks}"))?;
                ov.ops.push(unpack_override_field(k, &ks, v)?);
            }
        } else if let Some(obj) = vals.as_object() {
            for (ks, v) in obj {
                ov.ops.push(unpack_override_field(k, ks, v)?);
            }
        }
    } else if let Some(obj) = ovd.as_object() {
        if let Some(keys_v) = ovd.get("keys").filter(|x| !x.is_null())
            && !j_strings(keys_v)?.is_empty()
        {
            return Err("override has non-empty keys without values/fields Dictionary".to_owned());
        }
        for (ks, v) in obj {
            if matches!(
                ks.as_str(),
                "keys" | "values" | "fields" | "has_c_mult" | "c_mult" | "add_statuses"
            ) {
                continue;
            }
            ov.ops.push(unpack_override_field(k, ks, v)?);
        }
    }
    if let Some(hcm) = ovd.get("has_c_mult").and_then(Value::as_bool) {
        ov.has_c_mult = hcm;
        if hcm {
            ov.c_mult = j_f64(ovd, "c_mult", 1.0);
        }
    } else if let Some(cm) = ovd.get("c_mult").and_then(Value::as_f64) {
        ov.has_c_mult = true;
        ov.c_mult = cm;
    }
    if let Some(asts) = ovd.get("add_statuses").and_then(Value::as_array) {
        for elem in asts {
            ov.add_statuses.push(unpack_status_spec(k, elem, true)?);
        }
    }
    Ok(ov)
}

/// Unpacks base [`ArtDef`] fields from packed JSON (`pack_common.hpp::unpack_art_base`).
pub fn unpack_art_base(k: &Constants, ad: &Value) -> Result<ArtDef, String> {
    let id = ad
        .get("id")
        .and_then(Value::as_str)
        .ok_or_else(|| "art missing id".to_owned())?;
    let el_s = ad
        .get("element")
        .and_then(Value::as_str)
        .ok_or_else(|| "art missing element".to_owned())?;
    let dt_s = ad
        .get("dtype")
        .and_then(Value::as_str)
        .ok_or_else(|| "art missing dtype".to_owned())?;
    let pool_s = ad
        .get("pool")
        .and_then(Value::as_str)
        .ok_or_else(|| "art missing pool".to_owned())?;
    let element = index_of_name(&k.el_names, el_s);
    let dtype = index_of_name(&k.dt_names, dt_s);
    if element < 0 || dtype < 0 {
        return Err(format!("art {id} unknown element or dtype"));
    }
    let mut extra_elements_mask = 0_u32;
    if let Some(arr) = ad.get("extra_elements").and_then(Value::as_array) {
        for ev in arr {
            if let Some(es) = ev.as_str().filter(|s| !s.is_empty()) {
                let eel = index_of_name(&k.el_names, es);
                if !(0..32).contains(&eel) {
                    return Err(format!("art {id} unknown extra_element: {es}"));
                }
                extra_elements_mask |= 1_u32 << (eel as u32);
            }
        }
    }
    let convert_share = j_f64_req(ad, "convert_share")?;
    let convert_to = if convert_share != 0.0 {
        let cto = ad
            .get("convert_to")
            .and_then(Value::as_str)
            .ok_or_else(|| format!("art {id} missing convert_to"))?;
        if cto == "least_resisted" {
            DT_LEAST_RESISTED
        } else {
            req_vocab_idx(
                &k.dt_names,
                cto,
                &format!("art {id} converts to unknown type"),
            )?
        }
    } else {
        -1
    };
    let pool = match pool_s {
        "qi" => Pool::Qi,
        "tam_ma" => Pool::TamMa,
        "than_thuc" => Pool::ThanThuc,
        _ => return Err(format!("unknown pool: {pool_s}")),
    };
    let mut tags = Vec::new();
    let mut has_talisman_tag = false;
    let mut is_movement = false;
    if let Some(tv) = ad.get("tags").filter(|x| !x.is_null()) {
        for ts in j_strings(tv)? {
            let tid = k.intern_tag(&ts);
            if tid != TAG_NONE {
                tags.push(tid);
                if tid == k.tag_talisman {
                    has_talisman_tag = true;
                }
                if tid == k.tag_movement {
                    is_movement = true;
                }
            }
        }
    }
    let is_common_rolled = j_bool(ad, "is_common_rolled", false);
    if is_common_rolled && element > 0 && (element as usize) < k.el_names.len() {
        let el_name = k.el_names[element as usize].clone();
        let el_tid = k.intern_tag(&el_name);
        if el_tid != TAG_NONE && !tags.contains(&el_tid) {
            tags.push(el_tid);
        }
    }
    let mc = j_str(ad, "movement_counter").to_owned();
    let mc_hash = if mc.is_empty() { 0 } else { fnv1a_64_nz(&mc) };
    let mut art = ArtDef {
        base: ArtBase {
            id: id.to_owned(),
            id_hash: fnv1a_64_nz(id),
            group: j_str(ad, "group").to_owned(),
            group_hash: fnv1a_64_nz(j_str(ad, "group")),
            movement_counter: mc,
            movement_counter_hash: mc_hash,
            movement_counter_idx: -1,
            c: j_f64_req(ad, "c")?,
            cost: j_f64_req(ad, "cost")?,
            cd: j_f64_req(ad, "cd")?,
            element,
            extra_elements_mask,
            dtype,
            m_mult: j_f64_req(ad, "m_mult")?,
            charges: j_f64_req(ad, "charges")? as i32,
            heal: j_f64_req(ad, "heal")?,
            qi_restore: j_f64_req(ad, "qi_restore")?,
            hp_cost: j_f64_req(ad, "hp_cost")?,
            bypass: j_f64_req(ad, "bypass")?,
            convert_share,
            convert_to,
            buff_n: j_f64_req(ad, "buff_n")?,
            buff_dur: j_f64_req(ad, "buff_dur")?,
            debuff_n: j_f64_req(ad, "debuff_n")?,
            debuff_dur: j_f64_req(ad, "debuff_dur")?,
            cleanse: j_f64_req(ad, "cleanse")? as i32,
            soul_pct: j_f64_req(ad, "soul_pct")?,
            soul_part: j_f64_req(ad, "soul_part")?,
            escape: j_f64_req(ad, "escape")?,
            pool,
            node_speed_pct: j_f64_req(ad, "node_speed_pct")?,
            node_cost_pct: j_f64_req(ad, "node_cost_pct")?,
            tags,
            is_talisman: j_bool(ad, "is_talisman", false),
            talisman_tier: j_i64(ad, "talisman_tier", -1) as i32,
            talisman_stock: j_i64(ad, "talisman_stock", -1) as i32,
            talisman_ward_s: j_f64(ad, "talisman_ward_s", 0.0),
            talisman_ward_dur: j_f64(ad, "talisman_ward_dur", 0.0),
            talisman_cleanse_share: j_f64(ad, "talisman_cleanse_share", 0.0),
            talisman_cleanse_curses: j_i64(ad, "talisman_cleanse_curses", 0) as i32,
            talisman_template: j_str(ad, "talisman_template").to_owned(),
            talisman_free_slot: j_bool(ad, "talisman_free_slot", false),
            talisman_cost_cd_mult: j_f64(ad, "talisman_cost_cd_mult", 1.0),
            free_slot_kind: j_str(ad, "free_slot_kind").to_owned(),
            is_common_rolled,
            has_user_guard: j_bool(ad, "has_user_guard", false),
            has_talisman_tag,
            is_movement,
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    if let Some(arr) = ad.get("split").and_then(Value::as_array) {
        for e in arr {
            art.base.split.push(e.as_f64().unwrap_or(0.0));
        }
    }
    super::raw_art::validate_art_bounds(k, &art.base)?;
    if let Some(sts) = ad.get("statuses").and_then(Value::as_array) {
        for elem in sts {
            art.base.statuses.push(unpack_status_spec(k, elem, false)?);
        }
    }
    rebuild_art_ctx(&mut art, k);
    Ok(art)
}
