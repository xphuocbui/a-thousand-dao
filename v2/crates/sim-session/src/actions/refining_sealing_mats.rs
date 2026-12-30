//! Phù Bảo sealing configuration, source-item validation, material resolution, and value helpers
//! (`RC14-5A-03`, `RC14-5A-39`).

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::Reply;
use sim_core::{MAX_TABLE_ID, PersonId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::crafting::talismans::round_half_up;
use sim_state::WorldDb;

use crate::actions::{
    ActionCtx, ack, err, is_usable_craft_material, item_template_id, parse_item_id,
};

use super::refining_quotes::is_named_unique;
use super::refining_talisman::{
    catalyst_elements_for, is_item_equipped, is_material_kind, material_rarity_val_elem,
};

pub(super) struct SealCfg<'a> {
    pub(super) min_realm: i64,
    pub(super) max_r: i64,
    pub(super) pb_min_skill: i64,
    pub(super) charges: f64,
    pub(super) exhaust_ok: i64,
    pub(super) exhaust_fail: i64,
    pub(super) xp_base: f64,
    pub(super) xp_mult: f64,
    pub(super) fail_frac: f64,
    pub(super) xp_per_lv: f64,
    pub(super) max_lv: i64,
    pub(super) skill_key: &'a str,
    pub(super) fail_refund_frac: f64,
}

impl<'a> SealCfg<'a> {
    pub(super) fn from_gd(gd: &'a GameData, tier_hint: i64) -> Self {
        let cfg = &gd.crafting_talismans.config;
        let pb = cfg.get("phu_bao");
        let min_realm = pb.and_then(|c| c.get("min_realm")?.as_i64()).unwrap_or(2);
        let max_r = (gd.realms.len().saturating_sub(1) as i64).max(min_realm);
        let ex = pb.and_then(|c| c.get("exhaustion_seasons")?.as_list());
        let tidx = tier_hint.clamp(0, max_r) as usize;
        Self {
            min_realm,
            max_r,
            pb_min_skill: pb.and_then(|c| c.get("min_level")?.as_i64()).unwrap_or(5),
            charges: pb
                .and_then(|c| c.get("charges")?.as_f64())
                .unwrap_or(3.0)
                .max(1.0),
            exhaust_ok: ex.and_then(|l| l.first()?.as_i64()).unwrap_or(4),
            exhaust_fail: ex.and_then(|l| l.get(1)?.as_i64()).unwrap_or(2),
            xp_base: cfg
                .get("xp_base")
                .and_then(DataVal::as_list)
                .and_then(|l| l.get(tidx.min(l.len().saturating_sub(1)))?.as_f64())
                .unwrap_or(100.0),
            xp_mult: cfg
                .get("phu_bao_xp_mult")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.5),
            fail_frac: cfg
                .get("fail_xp_fraction")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.5),
            xp_per_lv: cfg
                .get("xp_per_level")
                .and_then(DataVal::as_f64)
                .unwrap_or(100.0)
                .max(1.0),
            max_lv: cfg.get("max_level").and_then(DataVal::as_i64).unwrap_or(9),
            skill_key: cfg
                .get("skill")
                .and_then(DataVal::as_str)
                .unwrap_or("phu_luc"),
            fail_refund_frac: cfg
                .get("calligrapher_fail_refund")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.5),
        }
    }
}

pub(super) fn can_alloc_items(db: &WorldDb, needed: u32) -> bool {
    if needed == 0 {
        return true;
    }
    let next = db
        .items
        .next_id()
        .max(db.next_ids.get("items").copied().unwrap_or(1))
        .max(1);
    next.saturating_add(needed - 1) <= MAX_TABLE_ID
}

pub(super) fn is_non_empty_obj(val: Option<&Value>) -> bool {
    val.and_then(Value::as_object)
        .is_some_and(|m| !m.is_empty())
}

pub(super) fn has_phu_bao_pattern(p: &PersonRecord, eff_tier: i64) -> bool {
    let (want_t, alt_t) = (format!("phu_bao_t{eff_tier}"), format!("pb_t{eff_tier}"));
    p.known_talisman_patterns.iter().any(|v| {
        v.as_str()
            .is_some_and(|s| s == want_t || s == alt_t || s == "phu_bao")
    })
}

pub(super) fn seat_talisman_hall_success(
    ctx: &ActionCtx<'_>,
    gd: &GameData,
    p: &PersonRecord,
) -> f64 {
    use crate::views::fight::fight_compile::fight_compile_sheet::{
        build_hall_defs, collect_sect_halls, collect_sheet_env_and_injuries,
    };
    if !collect_sheet_env_and_injuries(p, ctx.db).3 {
        return 0.0;
    }
    let defs = build_hall_defs(gd);
    let lv = collect_sect_halls(p, ctx.db, gd, &defs)
        .get("talisman_hall")
        .copied()
        .unwrap_or(0.0)
        .max(0.0);
    lv * defs
        .get("talisman_hall")
        .and_then(|d| d.seat_stats.get("talisman_success").copied())
        .unwrap_or(3.0)
}

/// Collects all unlocked combat art IDs from `p.techniques`, honoring legacy `td.level` and
/// template-only `td.def == None` techniques (`RC-W4R7-03`).
pub(crate) fn collect_known_art_ids(p: &PersonRecord, gd: &GameData) -> Vec<String> {
    use crate::views::fight::fight_compile::fight_compile_extra::{
        resolve_tech_template, tpl_abilities,
    };
    let mut known = Vec::new();
    for (key, td) in p.techniques.iter() {
        let layer = td.layer.or(td.level).unwrap_or(1);
        if let Some(def) = td.def.as_deref() {
            for ab in &def.abilities {
                if !ab.ability_id.is_empty()
                    && layer >= ab.unlock_layer.round() as i64
                    && !known.iter().any(|x| x == &ab.ability_id)
                {
                    known.push(ab.ability_id.clone());
                }
            }
        } else if let Some(tpl) = resolve_tech_template(gd, key, td) {
            for (aid, ul) in tpl_abilities(tpl) {
                if !aid.is_empty() && layer >= ul.round() as i64 && !known.iter().any(|x| x == &aid)
                {
                    known.push(aid);
                }
            }
        }
    }
    known.sort();
    known
}

pub(super) fn phu_bao_unit_value(gd: Option<&GameData>, eff_tier: i64) -> i64 {
    let base_v = gd
        .and_then(|d| {
            d.crafting_talismans
                .config
                .get("phu_bao")?
                .get("base_value")
        })
        .and_then(DataVal::as_f64)
        .unwrap_or(60.0);
    let defs = [1.0, 6.0, 35.0, 200.0, 1200.0];
    let idx = eff_tier.clamp(0, 4) as usize;
    let sc = gd
        .and_then(|d| {
            d.crafting_talismans
                .config
                .get("talisman_value_scale")?
                .as_list()
        })
        .and_then(|l| l.get(idx.min(l.len().saturating_sub(1)))?.as_f64())
        .unwrap_or(defs[idx]);
    round_half_up(base_v * sc).max(1)
}

pub(super) fn phu_bao_sealed_l4_pts(
    gd: Option<&GameData>,
    skill_lv: i64,
    talisman_power_pct: f64,
) -> i64 {
    let cfg = gd.and_then(|d| d.crafting_talismans.config.get("phu_bao"));
    let f = |k: &str, def: f64| cfg.and_then(|c| c.get(k)?.as_f64()).unwrap_or(def);
    let raw = (skill_lv.max(0) as f64) * f("sealer_l4_per_level", 2.0)
        + talisman_power_pct.max(0.0) * f("sealer_l4_per_tp", 0.25);
    if raw <= 0.0 {
        0
    } else {
        round_half_up(
            f("sealer_l4_asym", 40.0) * raw / (raw + f("sealer_l4_half_k", 28.0).max(1e-6)),
        )
        .max(0)
    }
}

pub(super) fn phu_bao_v_req(gd: &GameData, eff_tier: i64) -> i64 {
    let defs = [10.0, 55.0, 300.0, 1600.0, 9000.0];
    let idx = eff_tier.clamp(0, 4) as usize;
    let base_v = gd
        .crafting_talismans
        .config
        .get("V_mat_talisman")
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(idx.min(l.len().saturating_sub(1)))?.as_f64())
        .unwrap_or(defs[idx]);
    let mult = gd
        .crafting_talismans
        .config
        .get("phu_bao")
        .and_then(|c| c.get("mat_mult")?.as_f64())
        .unwrap_or(4.0);
    round_half_up(base_v * mult).max(1)
}

pub(super) fn phu_bao_min_rarity(gd: &GameData, eff_tier: i64) -> i64 {
    let defs = [1_i64, 2, 3, 4, 4];
    let idx = eff_tier.clamp(0, 4) as usize;
    gd.crafting_talismans
        .config
        .get("min_rarity")
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(idx.min(l.len().saturating_sub(1)))?.as_i64())
        .unwrap_or(defs[idx])
}

pub(super) fn accepted_sealing_elements(gd: &GameData, elem: &str) -> Vec<String> {
    if elem.is_empty() {
        return Vec::new();
    }
    let mut out = vec![elem.to_owned()];
    for e in catalyst_elements_for(Some(gd), elem) {
        if !out.iter().any(|x| x == &e) {
            out.push(e);
        }
    }
    out
}

fn mat_elem_matches(gd: &GameData, it: &ItemRecord, accepted: &[String]) -> bool {
    if accepted.is_empty() {
        return true;
    }
    if it.kind.as_deref() == Some("herb") {
        let tpl = item_template_id(it);
        return gd.items_herbs.herbs.get_by_key(tpl).map_or_else(
            || {
                it.element
                    .as_deref()
                    .is_some_and(|e| accepted.iter().any(|a| a == e))
            },
            |h| {
                accepted
                    .iter()
                    .any(|e| e == &h.element || h.elements.iter().any(|he| he == e))
            },
        );
    }
    let (_, _, el) = material_rarity_val_elem(Some(gd), it);
    !el.is_empty() && accepted.iter().any(|a| a == &el)
}

pub(super) fn validate_sealing_source_item(
    gd: &GameData,
    p: &PersonRecord,
    it: &ItemRecord,
    p_str: &str,
) -> Result<(), Box<Reply>> {
    if it.owner_id.as_deref() != Some(p_str)
        || it.reserved.unwrap_or(false)
        || it.consigned.unwrap_or(false)
        || it.lost == Some(true)
        || it.qty.unwrap_or(0.0) <= 0.0
        || it
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
    {
        return Err(Box::new(err(
            "invalid_item",
            format!("Item '{}' is not an eligible owned source item.", it.id),
        )));
    }
    if it.bound == Some(true) {
        return Err(Box::new(err(
            "bound_item",
            format!("Bound item '{}' cannot be consumed in sealing.", it.id),
        )));
    }
    if p.natal_item_id.as_deref() == Some(it.id.as_str()) {
        return Err(Box::new(err(
            "natal_item",
            "Natal artifact cannot be consumed in sealing.",
        )));
    }
    if is_item_equipped(p, &it.id) {
        return Err(Box::new(err(
            "item_equipped",
            format!("Unequip '{}' before using it in sealing.", it.id),
        )));
    }
    let is_unique = it.unique == Some(true)
        || it.extras.get("unique").and_then(Value::as_bool) == Some(true)
        || it
            .named
            .as_deref()
            .and_then(|n| gd.named_items.get_by_key(n))
            .is_some_and(|nd| is_named_unique(gd, nd));
    if is_unique {
        return Err(Box::new(err(
            "unique_item",
            format!("Unique item '{}' cannot be consumed in sealing.", it.id),
        )));
    }
    let ok_kind = match it.kind.as_deref() {
        Some("talisman") => {
            it.is_phu_bao != Some(true)
                && gd
                    .crafting_talismans
                    .talismans
                    .get_by_key(item_template_id(it))
                    .is_some_and(|td| td.fields.contains_key("art_spec"))
        }
        Some("artifact") => {
            it.base.as_deref().is_some_and(|b| !b.is_empty()) || !item_template_id(it).is_empty()
        }
        _ => false,
    };
    if !ok_kind {
        return Err(Box::new(err(
            "invalid_item",
            format!("Item '{}' is not an eligible sealing source.", it.id),
        )));
    }
    Ok(())
}

/// Validates or smart-picks structural materials (+ optional catalyst) meeting `phu_bao_v_req`,
/// `min_rarity`, and `sealed_element` (`RC14-5A-03`). Returns `Vec<(u32, usize)>` (raw ItemId, qty).
pub(super) fn resolve_sealing_materials(
    ctx: &ActionCtx<'_>,
    gd: &GameData,
    pid: PersonId,
    p: &PersonRecord,
    material_ids: &[String],
    eff_tier: i64,
    sealed_element: &str,
) -> Result<Vec<(u32, usize)>, Box<Reply>> {
    let v_req = phu_bao_v_req(gd, eff_tier) as f64;
    let min_r = phu_bao_min_rarity(gd, eff_tier);
    let accepted = accepted_sealing_elements(gd, sealed_element);
    let p_str = pid.to_string();
    let eligible = |it: &ItemRecord| -> bool {
        it.owner_id.as_deref() == Some(p_str.as_str())
            && it.bound != Some(true)
            && is_usable_craft_material(it)
            && crate::actions::item_template_id(it) != "linh_thach_khoang"
            && !is_item_equipped(p, &it.id)
            && p.natal_item_id.as_deref() != Some(it.id.as_str())
            && it.unique != Some(true)
    };
    if !material_ids.is_empty() {
        let mut taken: BTreeMap<u32, usize> = BTreeMap::new();
        let (mut v_struct, mut elem_ok, mut cat_cnt) = (0.0_f64, accepted.is_empty(), 0_usize);
        for raw in material_ids {
            let Some(iid) = parse_item_id(raw) else {
                return Err(Box::new(err(
                    "invalid_material",
                    format!("Unknown material '{raw}'."),
                )));
            };
            let Some(it) = ctx.db.items.get(iid) else {
                return Err(Box::new(err(
                    "invalid_material",
                    format!("Material '{raw}' not found."),
                )));
            };
            if it.owner_id.as_deref() != Some(p_str.as_str()) {
                return Err(Box::new(err(
                    "not_owned",
                    format!("Material '{raw}' is not owned."),
                )));
            }
            if !eligible(it) {
                return Err(Box::new(err(
                    "material_locked",
                    format!("Material '{raw}' cannot be consumed in sealing."),
                )));
            }
            let avail = it.qty.unwrap_or(1.0).floor().max(0.0) as usize;
            let entry = taken.entry(iid.as_u32()).or_insert(0);
            if *entry >= avail {
                return Err(Box::new(err(
                    "insufficient_material_qty",
                    format!("Material '{raw}' only has {avail} unit(s)."),
                )));
            }
            *entry += 1;
            if it.kind.as_deref() == Some("herb") {
                if it
                    .plot
                    .as_ref()
                    .and_then(Value::as_f64)
                    .is_some_and(|v| v >= 0.0)
                {
                    return Err(Box::new(err(
                        "planted_herb",
                        "Planted herb cannot be used.",
                    )));
                }
                cat_cnt += 1;
                if cat_cnt > 1 || accepted.is_empty() || !mat_elem_matches(gd, it, &accepted) {
                    return Err(Box::new(err(
                        "invalid_catalyst",
                        format!("Herb '{raw}' is not a valid sealing catalyst."),
                    )));
                }
                elem_ok = true;
            } else if is_material_kind(it.kind.as_deref().unwrap_or("")) {
                let (rar, val, _) = material_rarity_val_elem(Some(gd), it);
                if rar < min_r {
                    cat_cnt += 1;
                    if rar < 1 || cat_cnt > 1 || !mat_elem_matches(gd, it, &accepted) {
                        return Err(Box::new(err(
                            "low_rarity_material",
                            format!("Material '{raw}' rarity {rar} is below required {min_r}."),
                        )));
                    }
                    elem_ok = true;
                } else {
                    v_struct += val;
                    if !elem_ok && mat_elem_matches(gd, it, &accepted) {
                        elem_ok = true;
                    }
                }
            } else {
                return Err(Box::new(err(
                    "invalid_material",
                    format!("Item '{raw}' is not a sealing material."),
                )));
            }
        }
        if v_struct + 1e-6 < v_req {
            return Err(Box::new(err(
                "insufficient_materials",
                format!(
                    "Structural materials total {v_struct:.0} LT; need {v_req:.0} LT (rarity >= {min_r})."
                ),
            )));
        }
        if !elem_ok {
            return Err(Box::new(err(
                "missing_catalyst",
                format!("Requires a matching '{sealed_element}' structural material or catalyst."),
            )));
        }
        return Ok(taken.into_iter().collect());
    }

    type SealQualRow = (i64, u8, i64, u32, usize, f64, bool);
    let mut qual: Vec<SealQualRow> = Vec::new();
    let mut cats: Vec<(i64, i64, u32)> = Vec::new();
    for &iid in ctx.db.items_by_owner(&p_str) {
        let Some(it) = ctx.db.items.get(iid).filter(|i| eligible(i)) else {
            continue;
        };
        let avail = it.qty.unwrap_or(1.0).floor().max(0.0) as usize;
        if avail == 0 {
            continue;
        }
        let m = mat_elem_matches(gd, it, &accepted);
        if is_material_kind(it.kind.as_deref().unwrap_or("")) {
            let (rar, val, _) = material_rarity_val_elem(Some(gd), it);
            if rar >= min_r {
                qual.push((
                    rar,
                    u8::from(!m),
                    val.round() as i64,
                    iid.as_u32(),
                    avail,
                    val,
                    m,
                ));
            } else if rar >= 1 && !accepted.is_empty() && m {
                cats.push((rar, val.round() as i64, iid.as_u32()));
            }
        } else if it.kind.as_deref() == Some("herb")
            && !accepted.is_empty()
            && m
            && !it
                .plot
                .as_ref()
                .and_then(Value::as_f64)
                .is_some_and(|v| v >= 0.0)
        {
            cats.push((
                100,
                it.value.unwrap_or(10.0).max(1.0).round() as i64,
                iid.as_u32(),
            ));
        }
    }
    qual.sort_by_key(|r| (r.0, r.1, r.2, r.3));
    cats.sort_by_key(|r| (r.0, r.1, r.2));
    let (mut taken, mut v_struct, mut elem_ok): (BTreeMap<u32, usize>, f64, bool) =
        (BTreeMap::new(), 0.0, accepted.is_empty());
    for &(_, _, _, raw_id, avail, val, m) in &qual {
        for _ in 0..avail {
            if v_struct + 1e-6 >= v_req {
                break;
            }
            *taken.entry(raw_id).or_insert(0) += 1;
            v_struct += val;
            if m {
                elem_ok = true;
            }
        }
        if v_struct + 1e-6 >= v_req {
            break;
        }
    }
    if v_struct + 1e-6 < v_req {
        return Err(Box::new(err(
            "insufficient_materials",
            format!(
                "Structural materials total {v_struct:.0} LT; need {v_req:.0} LT (rarity >= {min_r})."
            ),
        )));
    }
    if !elem_ok {
        if let Some(&(_, _, cat_id)) = cats.first() {
            *taken.entry(cat_id).or_insert(0) += 1;
            elem_ok = true;
        } else if let Some(&(_, _, _, m_id, _, _, _)) = qual.iter().find(|r| r.6) {
            *taken.entry(m_id).or_insert(0) += 1;
            elem_ok = true;
        }
    }
    if !elem_ok {
        return Err(Box::new(err(
            "missing_catalyst",
            format!("Requires a matching '{sealed_element}' structural material or catalyst."),
        )));
    }
    Ok(taken.into_iter().collect())
}

pub(super) fn op_multi_continue(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let raw = [p.sealing_job.as_ref(), p.extras.get("multi_job")]
        .into_iter()
        .flatten()
        .find(|v| v.as_object().is_some_and(|m| !m.is_empty()));
    let Some(mut job) = raw.and_then(Value::as_object).cloned() else {
        return err("no_paused_job", "no paused multi-season job to continue");
    };
    if job.get("paused").and_then(Value::as_bool) != Some(true) {
        return err("job_not_paused", "multi-season job is not paused");
    }
    job.insert("paused".to_owned(), Value::Bool(false));
    let jv = Value::Object(job);
    p.sealing_job = Some(jv.clone());
    p.extras.insert("multi_job".to_owned(), jv);
    ack("multi_continue", "resumed multi-season job".to_owned())
}
