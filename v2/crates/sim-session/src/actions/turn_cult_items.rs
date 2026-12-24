//! Real `items_recipes.json` pill and `items_treasures.json` treasure consumption helpers
//! plus full tribulation reward materialization used by `turn_cult`.

use serde_json::{Value, json};
use sim_core::{PersonId, gmath};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::character::linh_can::{LinhCan, weakest_element};
use sim_rules::character::stat_sheet::{
    ModKind, ModSource, SheetContext, StatSheet, build_with_context,
};
use sim_rules::character::traits::effects_from_game_data as trait_effects_from_gd;
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::cultivation::rules::{pill_toxicity, tu_vi_step_plan};
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::{
    DaoWayCatalog, add_mods as way_add_mods, held_effects as way_held_effects,
};
use sim_rules::items::EquipConfig;

use crate::actions::ActionCtx;
use crate::views::dao::way_state_from_person;
use crate::views::{
    equipped_slot_map, extract_masteries, extract_open_tree_nodes, extract_root_state,
};

/// Builds a full [`StatSheet`] with Dao Do, Cluster Masteries, Dao Ways, traits, items,
/// `EquipConfig::from_game_data`, and `CongPhapConfig::from_game_data`.
pub(super) fn build_player_sheet(
    person: &PersonRecord,
    gd: &GameData,
    owned_items: &[ItemRecord],
    ctx: &ActionCtx<'_>,
) -> StatSheet {
    let eq_map = equipped_slot_map(person);
    let equipped_ids: Vec<String> = eq_map.values().cloned().collect();
    let root = extract_root_state(person);
    let open_nodes = extract_open_tree_nodes(person);

    let owned_graph = if ctx.dao_graph.is_none()
        && (!open_nodes.is_empty() || person.dao_do_masteries.is_some())
        && !gd.dao_do_map.nodes.is_empty()
    {
        DaoDoGraph::from_map(&gd.dao_do_map).ok()
    } else {
        None
    };
    let graph_ref = ctx.dao_graph.or(owned_graph.as_ref());
    let owned_mi = if ctx.mastery_idx.is_none() && person.dao_do_masteries.is_some() {
        graph_ref.map(|g| MasteryIndex::build(g, &gd.dao_do_masteries))
    } else {
        None
    };
    let mi_ref = ctx.mastery_idx.or(owned_mi.as_ref());
    let owned_wc = if ctx.way_catalog.is_none()
        && person.way_nodes_open.is_some()
        && !gd.dao_ways.is_empty()
    {
        Some(DaoWayCatalog::from_game_data_unchecked(gd))
    } else {
        None
    };
    let wc_ref = ctx.way_catalog.or(owned_wc.as_ref());

    let mut held_effects = Vec::new();
    let mut dao_do_mods = Vec::new();
    let mut mastery_mods = Vec::new();
    if let Some(g) = graph_ref {
        if !open_nodes.is_empty() {
            dao_do_mods = g
                .collect_mods(&open_nodes, &root, gd)
                .into_iter()
                .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
                .collect();
            held_effects.extend(g.held_effects(&open_nodes));
        }
        if let Some(mi) = mi_ref {
            let active = extract_masteries(person);
            if !active.is_empty() {
                held_effects.extend(mi.held_effects(&active));
                mastery_mods = mi
                    .collect_mods(g, &open_nodes, &active, &root, gd)
                    .into_iter()
                    .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
                    .collect();
            }
        }
    }
    let way_state = way_state_from_person(person, ctx.db);
    let way_mods: Vec<ModSource> = wc_ref
        .map(|wc| {
            held_effects.extend(way_held_effects(wc, &way_state));
            way_add_mods(wc, &way_state)
                .into_iter()
                .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Way, m.scope))
                .collect()
        })
        .unwrap_or_default();
    let trait_fx = (!gd.traits.is_empty()).then(|| trait_effects_from_gd(gd));
    let eq_cfg = EquipConfig::from_game_data(gd);
    let cp_cfg = CongPhapConfig::from_game_data(gd);
    build_with_context(
        gd,
        person,
        &SheetContext {
            items: owned_items,
            equipped_ids: &equipped_ids,
            dao_do_mods: &dao_do_mods,
            mastery_mods: &mastery_mods,
            way_mods: &way_mods,
            held_effects: &held_effects,
            trait_effects: trait_fx.as_ref(),
            equip_config: Some(&eq_cfg),
            cong_phap_config: Some(&cp_cfg),
            ..SheetContext::default()
        },
        &[],
    )
}

pub(super) fn apply_tu_vi_gain(p: &mut PersonRecord, gd: &GameData, gain: f64) -> (i64, i64) {
    let plan = tu_vi_step_plan(p, gd, gain);
    p.level = plan.level;
    p.stage = plan.stage;
    p.tu_vi = plan.tu_vi;
    p.level_peak = p.level_peak.max(plan.level);
    if plan.tree_points_gained > 0 {
        p.tree_points = Some(p.tree_points.unwrap_or(0) + plan.tree_points_gained);
    }
    (plan.levels_gained, plan.tree_points_gained)
}

pub(super) fn base_talent_of(p: &PersonRecord, stat: &str) -> f64 {
    let Some(tp) = p.thien_phu.as_ref() else {
        return 45.0;
    };
    match stat {
        "ngo_tinh" => tp.ngo_tinh,
        "can_cot" => tp.can_cot,
        "than_hon" => tp.than_hon,
        "khi_van" => tp.khi_van,
        "dao_tam" => tp.dao_tam,
        "mi_luc" => tp.mi_luc,
        _ => 45.0,
    }
}

pub(super) fn raise_base_talent(p: &mut PersonRecord, stat: &str, gain: f64) -> f64 {
    let tp = p.thien_phu.get_or_insert_with(Default::default);
    match stat {
        "ngo_tinh" => {
            tp.ngo_tinh = (tp.ngo_tinh + gain).clamp(1.0, 100.0);
            tp.ngo_tinh
        }
        "can_cot" => {
            tp.can_cot = (tp.can_cot + gain).clamp(1.0, 100.0);
            tp.can_cot
        }
        "than_hon" => {
            tp.than_hon = (tp.than_hon + gain).clamp(1.0, 100.0);
            tp.than_hon
        }
        "khi_van" => {
            tp.khi_van = (tp.khi_van + gain).clamp(1.0, 100.0);
            tp.khi_van
        }
        "dao_tam" => {
            tp.dao_tam = (tp.dao_tam + gain).clamp(1.0, 100.0);
            tp.dao_tam
        }
        "mi_luc" => {
            tp.mi_luc = (tp.mi_luc + gain).clamp(1.0, 100.0);
            tp.mi_luc
        }
        _ => 0.0,
    }
}

pub(super) fn apply_real_pill_effect(
    pid: PersonId,
    item: &ItemRecord,
    tpl_id: &str,
    gd: &GameData,
    ctx: &mut ActionCtx<'_>,
) -> Result<String, (&'static str, String)> {
    let Some(recipe) = gd.items_recipes.recipes.get_by_key(tpl_id) else {
        return Err((
            "unknown_recipe",
            format!("Unknown pill recipe for '{tpl_id}'."),
        ));
    };
    let fx = &recipe.effect;
    let fx_type = fx.get("type").and_then(DataVal::as_str).unwrap_or("");
    if fx_type == "breakthrough" {
        return Err((
            "use_breakthrough",
            format!("{} is used by the breakthrough command.", recipe.name),
        ));
    }
    if fx_type == "respec" {
        return Err((
            "use_respec",
            format!(
                "{} is used when respeccing Dao Do or Way nodes.",
                recipe.name
            ),
        ));
    }
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return Err(("no_player", "character missing".to_owned()));
    };
    let max_uses = fx.get("max_uses").and_then(DataVal::as_i64).unwrap_or(0);
    let used_so_far = person
        .pill_uses
        .as_ref()
        .and_then(|v| v.get(tpl_id))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if max_uses > 0 && used_so_far >= max_uses {
        return Err((
            "max_uses_reached",
            format!(
                "Your body no longer responds to {} (limit {max_uses}).",
                recipe.name
            ),
        ));
    }

    // Pre-consume refusal guards (never waste pills, dan_doc, or pill_uses for zero effect).
    let lc_check = LinhCan::from_person(&person);
    match fx_type {
        "stat" => {
            let st = fx.get("stat").and_then(DataVal::as_str).unwrap_or("");
            if base_talent_of(&person, st) >= 100.0 {
                return Err((
                    "already_max",
                    format!("{} can do nothing: {st} is already at 100.", recipe.name),
                ));
            }
        }
        "purity" => {
            let all_max = !lc_check.elements.is_empty()
                && lc_check
                    .elements
                    .keys()
                    .all(|k| lc_check.purity(k) >= 100.0);
            if all_max {
                return Err((
                    "already_max",
                    format!(
                        "{} can do nothing: every root is at full purity.",
                        recipe.name
                    ),
                ));
            }
        }
        "element_purity" => {
            let target_el = fx.get("element").and_then(DataVal::as_str).unwrap_or("");
            if target_el.is_empty() || !lc_check.elements.contains_key(&target_el.to_owned()) {
                return Err((
                    "missing_root",
                    format!("{} requires a {target_el} spiritual root.", recipe.name),
                ));
            }
            if lc_check.purity(target_el) >= 100.0 {
                return Err((
                    "already_max",
                    format!(
                        "{} can do nothing: {target_el} root is already at 100.",
                        recipe.name
                    ),
                ));
            }
        }
        "dual_cleanse" if person.dan_doc <= 0.0 && person.tam_ma <= 0.0 => {
            return Err((
                "nothing_to_cleanse",
                format!(
                    "{} can do nothing: đan độc and tâm ma are already clear.",
                    recipe.name
                ),
            ));
        }
        "tu_vi" | "dan_doc" | "tam_ma" | "heal_pct" | "lifespan" | "dual_cleanse" => {}
        _ => {
            return Err((
                "unknown_pill_effect",
                format!("Unknown pill effect '{fx_type}' for {}.", recipe.name),
            ));
        }
    }

    let owned_items: Vec<ItemRecord> = ctx
        .db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&id| ctx.db.items.get(id))
        .filter(|it| it.extras.get("destroyed_year").is_none_or(Value::is_null))
        .cloned()
        .collect();
    let sheet = build_player_sheet(&person, gd, &owned_items, ctx);
    let pill_cfg = gd.session_actions.sections.get("pill");
    let q_step = pill_cfg
        .and_then(|c| c.get("quality_effect_step"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let tox_div = pill_cfg
        .and_then(|c| c.get("toxicity_effect_divisor"))
        .and_then(DataVal::as_f64)
        .unwrap_or(100.0)
        .max(1.0);
    let realm_pen = pill_cfg
        .and_then(|c| c.get("realm_scale_penalty"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let cleanse_floor = gd
        .character_attributes
        .sections
        .get("derived")
        .and_then(|d| d.get("cleanse_potency_floor"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let quality = item
        .quality
        .as_ref()
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
        .max(0.0);
    let mut m = 1.0 + quality * q_step;
    if person.dan_doc > 0.0 && !sheet.has_flag("dan_doc_no_penalty") {
        let floor_c = if matches!(fx_type, "dan_doc" | "tam_ma" | "dual_cleanse") {
            cleanse_floor
        } else {
            0.0
        };
        m *= (1.0 - person.dan_doc / tox_div).max(floor_c);
    }
    m *= sheet.mult("pill_effect_pct");
    if let Some(rs) = fx.get("realm_scale").and_then(DataVal::as_str)
        && let Some(r_idx) = sim_combat::tribulation_rules::realm_slug_index(gd, rs)
        && r_idx < person.realm_index
    {
        m *= realm_pen;
    }
    let val = fx.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
    let tox_add = pill_toxicity(
        gd,
        recipe.toxicity.max(0.0),
        sheet.total("dan_doc_resist_pct"),
    );

    let Some(p) = ctx.db.people.get_mut(pid) else {
        return Err(("no_player", "character missing".to_owned()));
    };
    let msg = match fx_type {
        "tu_vi" => {
            let gain = val * m;
            let (lvs, pts) = apply_tu_vi_gain(p, gd, gain);
            format!(
                "consumed {}: +{gain:.1} tu_vi (x{m:.2}, +{lvs} lv, +{pts} pts, dan_doc +{tox_add:.1})",
                recipe.name
            )
        }
        "dan_doc" => {
            let before = p.dan_doc;
            p.dan_doc = (p.dan_doc + val * m).max(0.0);
            format!(
                "consumed {}: dan_doc {before:.1} -> {:.1}",
                recipe.name, p.dan_doc
            )
        }
        "tam_ma" => {
            let before = p.tam_ma;
            p.tam_ma = (p.tam_ma + val * m).max(0.0);
            format!(
                "consumed {}: tam_ma {before:.1} -> {:.1}",
                recipe.name, p.tam_ma
            )
        }
        "heal_pct" => {
            p.vitality = (p.vitality + (val / 100.0) * m).clamp(0.0, 1.0);
            format!(
                "consumed {}: vitality {:.0}%",
                recipe.name,
                p.vitality * 100.0
            )
        }
        "stat" => {
            let st = fx.get("stat").and_then(DataVal::as_str).unwrap_or("");
            let gain = gmath::roundf(val * m).max(1.0);
            let now = raise_base_talent(p, st, gain);
            format!("consumed {}: {st} +{gain:.0} (now {now:.0})", recipe.name)
        }
        "lifespan" => {
            let gain = val * m;
            p.lifespan_bonus += gain;
            format!("consumed {}: lifespan +{gain:.1} years", recipe.name)
        }
        "purity" | "element_purity" => {
            let lc = LinhCan::from_person(p);
            let el = if fx_type == "element_purity" {
                fx.get("element")
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned()
            } else {
                let Some(w) = weakest_element(&lc, gd) else {
                    return Err((
                        "no_elements",
                        "No spiritual root elements found.".to_owned(),
                    ));
                };
                w
            };
            let gain = gmath::roundf(val * m).max(1.0);
            if let Some(cur) = lc.elements.get(&el).copied() {
                let next_p = (cur + gain).clamp(0.0, 100.0);
                if let Some(Value::Object(root)) = p.linh_can.as_mut()
                    && let Some(Value::Object(elems)) = root.get_mut("elements")
                {
                    elems.insert(el.clone(), json!(next_p));
                }
            }
            format!("consumed {}: {el} purity +{gain:.0}", recipe.name)
        }
        "dual_cleanse" => {
            let dd = fx.get("dan_doc").and_then(DataVal::as_f64).unwrap_or(0.0) * m;
            let tm = fx.get("tam_ma").and_then(DataVal::as_f64).unwrap_or(0.0) * m;
            p.dan_doc = (p.dan_doc + dd).max(0.0);
            p.tam_ma = (p.tam_ma + tm).max(0.0);
            format!(
                "consumed {}: dan_doc {:.1}, tam_ma {:.1}",
                recipe.name, p.dan_doc, p.tam_ma
            )
        }
        _ => {
            return Err((
                "unknown_pill_effect",
                format!("Unknown pill effect '{fx_type}'."),
            ));
        }
    };
    p.dan_doc = (p.dan_doc + tox_add).max(0.0);
    let uses = p.pill_uses.get_or_insert_with(|| json!({}));
    if let Some(map) = uses.as_object_mut() {
        map.insert(tpl_id.to_owned(), json!(used_so_far + 1));
    }
    Ok(msg)
}
