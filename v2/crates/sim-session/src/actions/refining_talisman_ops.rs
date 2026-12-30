//! Refining material validation, catalyst checks, auto-picking, and XP grants.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, OrdMap, PersonId};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::crafting::refinery::{
    OP_COMMISSION, OP_NAMED, OP_TIER_RAISE, artifact_affix_count_for_grade,
    roll_weighted_affixes_gd,
};

use crate::actions::{ActionCtx, err, is_usable_craft_material, item_template_id, parse_item_id};

use super::super::refining_quotes::{ELEMENT_TIE_ORDER, add_skill_xp, artifact_base_roles};

/// Validated refining material split separating structural mass from decoupled catalysts.
#[derive(Debug, Default, Clone)]
pub(crate) struct ValidatedMaterials {
    pub(crate) all_units: Vec<(ItemId, f64, f64)>,
    pub(crate) structural: Vec<(ItemId, f64, f64)>,
    pub(crate) v_struct: f64,
}

pub(crate) fn is_material_kind(kind: &str) -> bool {
    matches!(
        kind,
        "material" | "ore" | "beast_material" | "special" | "beast_core"
    )
}

fn is_equipped_id(equipped_vals: Option<&Value>, id_s: &str) -> bool {
    match equipped_vals {
        Some(Value::Object(m)) => m.values().any(|v| v.as_str() == Some(id_s)),
        Some(Value::Array(a)) => a.iter().any(|v| v.as_str() == Some(id_s)),
        _ => false,
    }
}

/// Base elements satisfying an element catalyst for `target_elem` (`refinery.gd:1396-1408`).
pub(crate) fn catalyst_elements_for(gd: Option<&GameData>, target_elem: &str) -> Vec<String> {
    let elem = target_elem.trim();
    if elem.is_empty() || elem == "phong" {
        return Vec::new();
    }
    if ELEMENT_TIE_ORDER.contains(&elem) {
        return vec![elem.to_owned()];
    }
    let mut out = Vec::new();
    if let Some(d) = gd {
        let mut push_list = |list: Option<&[DataVal]>| {
            for r in list.into_iter().flatten().filter_map(DataVal::as_str) {
                if !r.is_empty() && !out.iter().any(|x| x == r) {
                    out.push(r.to_owned());
                }
            }
        };
        push_list(
            d.character_elements
                .variants
                .iter()
                .find(|v| v.get("id").and_then(DataVal::as_str) == Some(elem))
                .and_then(|v| v.get("requires")?.as_list()),
        );
        push_list(
            d.character_attributes
                .sections
                .get("linh_can")
                .and_then(|s| s.get("variant_parents")?.get(elem)?.as_list()),
        );
    }
    out
}

pub(crate) fn material_rarity_val_elem(
    gd: Option<&GameData>,
    it: &ItemRecord,
) -> (i64, f64, String) {
    let mdef = gd.and_then(|d| d.items_materials.get_by_key(item_template_id(it)));
    let rar = it
        .rarity
        .or_else(|| mdef.map(|m| i64::from(m.rarity)))
        .unwrap_or(1);
    let val = it
        .value
        .filter(|&v| v > 0.0)
        .or_else(|| mdef.map(|m| m.base_value))
        .unwrap_or(10.0)
        .max(1.0);
    let el = it
        .element
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| mdef.map(|m| m.element.as_str()).filter(|s| !s.is_empty()))
        .unwrap_or("")
        .to_owned();
    (rar, val, el)
}

pub(crate) fn item_matches_element(
    gd: Option<&GameData>,
    it: &ItemRecord,
    req_elems: &[String],
    target_elem: &str,
) -> bool {
    let (rar, _, el) = material_rarity_val_elem(gd, it);
    rar >= 1 && !el.is_empty() && (el == target_elem || req_elems.iter().any(|r| r == &el))
}

/// Validates submitted refining materials, enforcing `is_usable_craft_material` (`RC14-5A-57`),
/// structural mass `V_req`, and decoupled `missing_element_catalyst` on catalyst ops (`RC14-5A-28`).
pub(crate) fn validate_materials(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    material_ids: &[String],
    tier_idx: usize,
    op: &str,
    grade: usize,
    target_elem: &str,
) -> Result<ValidatedMaterials, Box<Reply>> {
    if material_ids.is_empty() {
        return Err(Box::new(err(
            "missing_materials",
            "Requires at least 1 owned material(s).".to_owned(),
        )));
    }
    let min_rarity = ctx
        .game_data
        .and_then(|gd| gd.crafting_refining.config.get("min_rarity"))
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(tier_idx))
        .and_then(DataVal::as_i64)
        .unwrap_or(1);
    let allow_cat = matches!(op, OP_NAMED | OP_TIER_RAISE | OP_COMMISSION);
    let req_elems = if allow_cat {
        catalyst_elements_for(ctx.game_data, target_elem)
    } else {
        Vec::new()
    };
    let p_str = pid.to_string();
    let eq_vals = ctx.db.people.get(pid).and_then(|p| p.equipped.as_ref());
    let (mut all_units, mut structural) = (
        Vec::with_capacity(material_ids.len()),
        Vec::with_capacity(material_ids.len()),
    );
    let mut drawn: std::collections::BTreeMap<u32, usize> = std::collections::BTreeMap::new();
    let (mut v_struct, mut elem_ok) = (0.0_f64, req_elems.is_empty());
    for mid in material_ids {
        let Some(iid) = parse_item_id(mid) else {
            return Err(Box::new(err(
                "invalid_material",
                format!("Unknown material '{mid}'."),
            )));
        };
        let Some(it) = ctx.db.items.get(iid) else {
            return Err(Box::new(err(
                "invalid_material",
                format!("Material '{mid}' not found."),
            )));
        };
        if it.owner_id.as_deref() != Some(p_str.as_str()) {
            return Err(Box::new(err(
                "not_owned",
                format!("Material '{mid}' is not owned."),
            )));
        }
        let avail = it.qty.unwrap_or(1.0).floor().max(0.0) as usize;
        let used = drawn.entry(iid.as_u32()).or_insert(0);
        if *used >= avail {
            return Err(Box::new(err(
                "insufficient_material_qty",
                format!("Material '{mid}' only has {avail} unit(s) available."),
            )));
        }
        *used += 1;
        let tpl = item_template_id(it);
        if tpl == "linh_thach_khoang"
            || it.base.as_deref() == Some("linh_thach_khoang")
            || it.id == "linh_thach_khoang"
        {
            return Err(Box::new(err(
                "forbidden_material",
                format!("Material '{mid}' cannot be used for forging."),
            )));
        }
        if it.bound == Some(true) || !is_usable_craft_material(it) {
            return Err(Box::new(err(
                "material_locked",
                format!("Material '{mid}' cannot be consumed."),
            )));
        }
        if is_equipped_id(eq_vals, &iid.to_string()) {
            return Err(Box::new(err(
                "material_equipped",
                format!("Unequip '{mid}' first."),
            )));
        }
        let kind = it.kind.as_deref().unwrap_or("");
        if !is_material_kind(kind) {
            return Err(Box::new(err(
                "invalid_material",
                format!("Item '{mid}' (kind '{kind}') is not a forging material."),
            )));
        }
        let (rar, val, _) = material_rarity_val_elem(ctx.game_data, it);
        if rar < min_rarity {
            if !allow_cat || rar < 1 {
                return Err(Box::new(err(
                    "rarity_too_low",
                    format!("Material '{mid}' rarity {rar} is below required {min_rarity}."),
                )));
            }
        } else {
            v_struct += val;
            structural.push((iid, rar as f64, val));
        }
        if !elem_ok && item_matches_element(ctx.game_data, it, &req_elems, target_elem) {
            elem_ok = true;
        }
        all_units.push((iid, rar as f64, val));
    }
    if let Some(gd) = ctx.game_data {
        let v_req =
            sim_rules::crafting::refinery::required_v_struct(gd, tier_idx, op, grade) as f64;
        if v_req > 0.0 && v_struct + 1e-6 < v_req {
            return Err(Box::new(err(
                "insufficient_material_value",
                format!("Materials total {v_struct:.0} LT; need at least {v_req:.0} LT."),
            )));
        }
    }
    if !elem_ok {
        return Err(Box::new(err(
            "missing_element_catalyst",
            format!(
                "Requires at least one material (rarity >= 1) of element {}.",
                req_elems.join("/")
            ),
        )));
    }
    Ok(ValidatedMaterials {
        all_units,
        structural,
        v_struct,
    })
}

/// Deterministically selects owned structural materials satisfying `required_v_struct`
/// (`RC14-5A-41`, `RC14-5A-57`). When `target_elem` is non-empty, element-matching materials
/// are sorted ahead of non-matching materials at the same rarity tier.
pub(crate) fn auto_pick_structural_materials(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    tier_idx: usize,
    op: &str,
    grade: usize,
) -> Result<ValidatedMaterials, Box<Reply>> {
    auto_pick_structural_inner(ctx, pid, tier_idx, op, grade, "")
}

fn auto_pick_structural_inner(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    tier_idx: usize,
    op: &str,
    grade: usize,
    target_elem: &str,
) -> Result<ValidatedMaterials, Box<Reply>> {
    let min_r = ctx
        .game_data
        .and_then(|gd| gd.crafting_refining.config.get("min_rarity"))
        .and_then(DataVal::as_list)
        .and_then(|l| l.get(tier_idx))
        .and_then(DataVal::as_i64)
        .unwrap_or(1);
    let v_req = ctx.game_data.map_or(15.0, |gd| {
        sim_rules::crafting::refinery::required_v_struct(gd, tier_idx, op, grade) as f64
    });
    let req_elems = catalyst_elements_for(ctx.game_data, target_elem);
    let p_str = pid.to_string();
    let eq_vals = ctx.db.people.get(pid).and_then(|p| p.equipped.as_ref());
    let mut cands: Vec<(i64, u8, i64, u32, ItemId, usize, f64)> = ctx
        .db
        .items_by_owner(&p_str)
        .iter()
        .copied()
        .filter_map(|iid| {
            let it = ctx.db.items.get(iid)?;
            if it.owner_id.as_deref() != Some(p_str.as_str())
                || it.bound == Some(true)
                || !is_usable_craft_material(it)
                || crate::actions::item_template_id(it) == "linh_thach_khoang"
                || is_equipped_id(eq_vals, &iid.to_string())
                || !is_material_kind(it.kind.as_deref().unwrap_or(""))
            {
                return None;
            }
            let (rar, val, _) = material_rarity_val_elem(ctx.game_data, it);
            let avail = it.qty.unwrap_or(1.0).floor().max(0.0) as usize;
            let pref = u8::from(
                !req_elems.is_empty()
                    && !item_matches_element(ctx.game_data, it, &req_elems, target_elem),
            );
            (rar >= min_r && avail > 0).then_some((
                rar,
                pref,
                val.round() as i64,
                iid.as_u32(),
                iid,
                avail,
                val,
            ))
        })
        .collect();
    cands.sort_by_key(|c| (c.0, c.1, c.2, c.3));
    let (mut structural, mut v_struct) = (Vec::new(), 0.0_f64);
    for (rar, _, _, _, iid, avail, val) in cands {
        for _ in 0..avail {
            structural.push((iid, rar as f64, val));
            v_struct += val;
            if v_struct + 1e-6 >= v_req {
                return Ok(ValidatedMaterials {
                    all_units: structural.clone(),
                    structural,
                    v_struct,
                });
            }
        }
    }
    Err(Box::new(err(
        "insufficient_material_value",
        format!("Materials total {v_struct:.0} LT; need at least {v_req:.0} LT."),
    )))
}

/// Auto-picks structural materials + optional element catalyst IDs for `handle_tier_raise` (`RC14-5A-41`).
pub(crate) fn auto_pick_tier_raise_materials(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    tier_idx: usize,
    grade: usize,
    target_elem: &str,
) -> Result<Vec<String>, Box<Reply>> {
    let picked = auto_pick_structural_inner(ctx, pid, tier_idx, OP_TIER_RAISE, grade, target_elem)?;
    let mut ids: Vec<String> = picked
        .all_units
        .iter()
        .map(|(iid, _, _)| iid.to_string())
        .collect();
    let req_elems = catalyst_elements_for(ctx.game_data, target_elem);
    if req_elems.is_empty()
        || picked.all_units.iter().any(|(iid, _, _)| {
            ctx.db
                .items
                .get(*iid)
                .is_some_and(|it| item_matches_element(ctx.game_data, it, &req_elems, target_elem))
        })
    {
        return Ok(ids);
    }
    let mut used: std::collections::BTreeMap<u32, usize> = std::collections::BTreeMap::new();
    for (iid, _, _) in &picked.all_units {
        *used.entry(iid.as_u32()).or_insert(0) += 1;
    }
    let p_str = pid.to_string();
    let eq_vals = ctx.db.people.get(pid).and_then(|p| p.equipped.as_ref());
    let mut cats: Vec<(i64, i64, u32, ItemId)> = ctx
        .db
        .items_by_owner(&p_str)
        .iter()
        .copied()
        .filter_map(|iid| {
            let it = ctx.db.items.get(iid)?;
            if it.owner_id.as_deref() != Some(p_str.as_str())
                || it.bound == Some(true)
                || !is_usable_craft_material(it)
                || crate::actions::item_template_id(it) == "linh_thach_khoang"
                || is_equipped_id(eq_vals, &iid.to_string())
                || !is_material_kind(it.kind.as_deref().unwrap_or(""))
                || !item_matches_element(ctx.game_data, it, &req_elems, target_elem)
            {
                return None;
            }
            let avail = it.qty.unwrap_or(1.0).floor().max(0.0) as usize;
            if used.get(&iid.as_u32()).copied().unwrap_or(0) >= avail {
                return None;
            }
            let (rar, val, _) = material_rarity_val_elem(ctx.game_data, it);
            Some((rar, val.round() as i64, iid.as_u32(), iid))
        })
        .collect();
    cats.sort_by_key(|c| (c.0, c.1, c.2));
    if let Some((_, _, _, cat_iid)) = cats.first() {
        ids.push(cat_iid.to_string());
    }
    Ok(ids)
}

pub(crate) fn consume_material_units(ctx: &mut ActionCtx<'_>, mats: &[(ItemId, f64, f64)]) {
    for &(iid, _, _) in mats {
        let rem = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0) - 1.0;
        if rem <= 1e-6 {
            let _ = ctx.db.remove_item(iid);
        } else if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(rem);
        }
    }
}

pub(crate) fn grant_refining_xp_for_op(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    tier_idx: usize,
    op_slug: &str,
    succeeded: bool,
) -> f64 {
    let (sk, ml, xpl, xb, om, ff) = ctx.game_data.map_or_else(
        || ("luyen_khi".to_owned(), 9_i64, 100.0, 40.0, 1.0, 0.5),
        |gd| {
            let c = &gd.crafting_refining.config;
            (
                c.get("skill")
                    .and_then(DataVal::as_str)
                    .unwrap_or("luyen_khi")
                    .to_owned(),
                c.get("max_level").and_then(DataVal::as_i64).unwrap_or(9),
                c.get("xp_per_level")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(100.0)
                    .max(1.0),
                c.get("xp_base")
                    .and_then(DataVal::as_list)
                    .and_then(|l| l.get(tier_idx.min(l.len().saturating_sub(1))))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(40.0),
                c.get("op_xp_mult")
                    .and_then(DataVal::as_map)
                    .and_then(|m| m.get(op_slug))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(1.0),
                c.get("fail_xp_fraction")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.5),
            )
        },
    );
    let amount = xb * om * if succeeded { 1.0 } else { ff };
    if amount > 0.0
        && let Some(p) = ctx.db.people.get_mut(pid)
    {
        add_skill_xp(p, &sk, amount, xpl, ml);
        amount
    } else {
        0.0
    }
}

pub(crate) fn resolve_temper_lock(
    old_affixes: &[Value],
    extra_key: Option<&str>,
) -> Result<Option<(usize, String)>, Box<Reply>> {
    let Some(req_lock) = extra_key.map(str::trim).filter(|s| !s.is_empty()) else {
        return Ok(None);
    };
    if old_affixes.len() <= 1 {
        return Err(Box::new(err(
            "cannot_lock_only_affix",
            "Locking the only affix leaves nothing to re-roll.",
        )));
    }
    if let Ok(idx) = req_lock.parse::<usize>() {
        if idx < old_affixes.len() {
            let aid = old_affixes[idx]
                .get("id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            return Ok(Some((idx, aid)));
        }
        return Err(Box::new(err(
            "invalid_lock_affix",
            format!("lock_index {idx} out of range"),
        )));
    }
    for (idx, a) in old_affixes.iter().enumerate() {
        if a.get("id").and_then(Value::as_str) == Some(req_lock) {
            return Ok(Some((idx, req_lock.to_owned())));
        }
    }
    Err(Box::new(err(
        "invalid_lock_affix",
        format!("Affix '{req_lock}' is not present on item."),
    )))
}

pub(crate) fn roll_weighted_affixes_json(
    ctx: &mut ActionCtx<'_>,
    base_id: &str,
    tier_idx: usize,
    grade: usize,
    element: &str,
    affix_weights: &OrdMap<String, f64>,
) -> Vec<Value> {
    let Some(gd) = ctx.game_data else {
        return Vec::new();
    };
    roll_weighted_affixes_count_json(
        ctx,
        base_id,
        tier_idx,
        artifact_affix_count_for_grade(gd, grade),
        element,
        affix_weights,
    )
}

pub(crate) fn roll_weighted_affixes_count_json(
    ctx: &mut ActionCtx<'_>,
    base_id: &str,
    tier_idx: usize,
    count: usize,
    element: &str,
    affix_weights: &OrdMap<String, f64>,
) -> Vec<Value> {
    let Some(gd) = ctx.game_data else {
        return Vec::new();
    };
    if count == 0 {
        return Vec::new();
    }
    let roles = artifact_base_roles(gd, base_id);
    roll_weighted_affixes_gd(gd, tier_idx.min(4), &roles, element, count, affix_weights, ctx.rng)
        .into_iter()
        .map(|a| json!({"id": a.id, "word": a.word, "stat": a.stat, "op": "add", "value": a.value, "scope": a.scope}))
        .collect()
}
