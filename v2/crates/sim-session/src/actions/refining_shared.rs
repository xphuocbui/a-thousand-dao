//! Shared named-artifact hydration, material provenance, and variant-convergence helpers
//! (`RC15-5A-41`, `RC15-5A-45`, `RC15-5A-69`).

use serde_json::{Value, json};
use sim_core::ItemId;
use sim_data::{DataVal, GameData, ItemRecord};

use super::artifact_rarity;
use crate::actions::ActionCtx;

/// Copies every authored metadata + combat field of a named artifact onto `rec` (`RC15-5A-41`):
/// identity, `unique`, element, grade-rarity, `modifiers`, `effects`, `arts`, `reserve_arts`,
/// `wards`, and `lore`. Shared by named forging, tribulation rewards, and shadow auction items.
pub(crate) fn hydrate_named_item_fields(rec: &mut ItemRecord, n: &sim_data::NamedItemDef) {
    rec.template_id = Some(n.id.clone());
    rec.named = Some(n.id.clone());
    rec.name = Some(n.name.clone());
    rec.unique = Some(n.unique);
    if !n.base.is_empty() {
        rec.base = Some(n.base.clone());
    }
    if !n.element.is_empty() {
        rec.element = Some(n.element.clone());
    }
    let grade = i64::from(n.grade.max(1));
    rec.grade = Some(grade);
    if rec.rarity.is_none() {
        rec.rarity = Some(artifact_rarity(None, grade as usize));
    }
    let mods: Vec<Value> = n
        .modifiers
        .iter()
        .map(|md| json!({"key": md.key, "op": "add", "value": md.value, "scope": md.scope}))
        .collect();
    let id_of = |dv: &DataVal| -> Option<Value> {
        dv.as_str()
            .or_else(|| dv.get("id").and_then(DataVal::as_str))
            .filter(|s| !s.is_empty())
            .map(|s| Value::String(s.to_owned()))
    };
    let arts: Vec<Value> = n.arts.iter().filter_map(id_of).collect();
    let reserve: Vec<Value> = n.reserve_arts.iter().filter_map(id_of).collect();
    let effects: Vec<Value> = n
        .effects
        .iter()
        .map(sim_world::economy::config::data_val_to_json)
        .filter(|v| !v.is_null())
        .collect();
    let wards: Vec<Value> = n
        .wards
        .iter()
        .filter(|w| !w.id.is_empty())
        .map(|w| Value::String(w.id.clone()))
        .collect();
    let non_empty = |v: Vec<Value>| (!v.is_empty()).then_some(Value::Array(v));
    rec.modifiers = non_empty(mods);
    rec.arts = non_empty(arts);
    rec.reserve_arts = non_empty(reserve);
    rec.effects = non_empty(effects);
    rec.wards = non_empty(wards);
    if !n.lore.is_empty() {
        rec.extras
            .insert("lore".to_owned(), Value::String(n.lore.clone()));
    }
}

/// Dominant `origin_market` among structural materials (`RC15-5A-45`, `refinery.gd:1332`): the
/// highest-value stack carrying an origin wins, ties resolving to the first submitted.
#[must_use]
pub(crate) fn origin_market_of_materials(
    db: &sim_state::WorldDb,
    mats: &[(ItemId, f64, f64)],
) -> Option<String> {
    let mut best: Option<(f64, String)> = None;
    for &(iid, _, val) in mats {
        let Some(origin) = db
            .items
            .get(iid)
            .and_then(|it| it.origin_market.clone())
            .filter(|s| !s.is_empty())
        else {
            continue;
        };
        if best.as_ref().is_none_or(|(bv, _)| val > *bv) {
            best = Some((val, origin));
        }
    }
    best.map(|(_, o)| o)
}

/// Forgeable variant elements for Custom Forging convergence (`refinery.gd:39`).
const FORGEABLE_VARIANTS: &[&str] = &["loi", "am", "hon_don", "bang", "quang", "phong"];

/// Oracle `refinery.gd::can_converge_variant` (`RC15-5A-69`): the forger must hold the variant
/// root and the structural element shares must meet its convergence requirement.
#[must_use]
pub(crate) fn can_converge_variant(
    lc: &sim_rules::character::linh_can::LinhCan,
    variant_id: &str,
    shares: &std::collections::BTreeMap<String, f64>,
) -> bool {
    if !FORGEABLE_VARIANTS.contains(&variant_id) || !lc.has(variant_id) {
        return false;
    }
    let s = |e: &str| shares.get(e).copied().unwrap_or(0.0);
    match variant_id {
        "loi" => s("hoa") >= 0.25 - 1e-9 && s("kim") >= 0.25 - 1e-9,
        "am" => s("tho") >= 0.25 - 1e-9 && s("thuy") >= 0.25 - 1e-9,
        "bang" => s("thuy") >= 0.50 - 1e-9,
        "quang" => s("hoa") >= 0.50 - 1e-9,
        "phong" => true,
        "hon_don" => {
            ["kim", "moc", "thuy", "hoa", "tho"]
                .iter()
                .filter(|e| s(e) >= 0.20 - 1e-9)
                .count()
                >= 3
        }
        _ => false,
    }
}

/// Structural element value shares (`refinery.gd` F4) used by variant convergence.
pub(super) fn structural_element_shares(
    ctx: &ActionCtx<'_>,
    gd: &GameData,
    mats: &[(ItemId, f64, f64)],
) -> std::collections::BTreeMap<String, f64> {
    let mut vals: std::collections::BTreeMap<String, f64> = std::collections::BTreeMap::new();
    let mut total = 0.0_f64;
    for &(iid, _, val) in mats {
        let Some(it) = ctx.db.items.get(iid) else {
            continue;
        };
        let v = val.max(1.0);
        total += v;
        let el = it.element.clone().filter(|s| !s.is_empty()).or_else(|| {
            gd.items_materials
                .get_by_key(crate::actions::item_template_id(it))
                .map(|m| m.element.clone())
                .filter(|s| !s.is_empty())
        });
        if let Some(el) = el {
            *vals.entry(el).or_insert(0.0) += v;
        }
    }
    if total > 0.0 {
        for v in vals.values_mut() {
            *v /= total;
        }
    }
    vals
}
