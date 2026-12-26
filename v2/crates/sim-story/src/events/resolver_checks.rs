//! Event choice check evaluation (`Chance`, `RealmCheck`, `Combat`, `Stat` with derived
//! equipped stealth/flee bonuses) extracted from `events::resolver` (`<= 780` LOC).

use sim_core::{GodotPcg32, ItemId, PersonId, gmath};
use sim_data::{GameData, ItemRecord};
use sim_rules::character::stat_sheet::{ModKind, ModSource, SheetContext, build_numeric};
use sim_rules::character::traits::effects_from_game_data;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::items::{EquipConfig, extract_equipped_ids};
use sim_state::WorldDb;
use sim_world::build_gen::cast_builds::extract_root_state;

use crate::cast_life::natal_sync::{
    collect_tech_side_tree_mods, collect_way_mods_and_effects, parse_active_masteries,
};
use crate::events::stories::EventCheck;

/// Inputs required to evaluate an [`EventCheck`] deterministically.
pub(super) struct CheckInputs<'a> {
    pub(super) db: &'a WorldDb,
    pub(super) gd: Option<&'a GameData>,
    pub(super) root_pid: PersonId,
    pub(super) root_realm: i64,
    pub(super) root_power: f64,
    pub(super) enemy_power: Option<f64>,
    pub(super) thien_phu: &'a sim_data::records_entities::ThienPhuRecord,
}

/// Evaluates `check` strictly matching v1 `event_resolver.gd:556-566`:
/// `evade`/`hide` bonuses come solely from derived/equipped `sheet.total("stealth")` or
/// `sheet.total("flee_score")`, never raw `thien_phu.than_hon`.
pub(super) fn evaluate_check(
    check: &EventCheck,
    inp: &CheckInputs<'_>,
    rng: &mut GodotPcg32,
) -> bool {
    match check {
        EventCheck::None => true,
        EventCheck::Chance { base_prob } => {
            f64::from(rng.randf()) < gmath::clamp_f64(*base_prob, 0.0, 1.0)
        }
        EventCheck::RealmCheck {
            difficulty_realm,
            base_prob,
            per_realm_delta,
        } => {
            let prob = base_prob + per_realm_delta * ((inp.root_realm - *difficulty_realm) as f64);
            f64::from(rng.randf()) < gmath::clamp_f64(prob, 0.05, 0.95)
        }
        EventCheck::Combat {
            base_prob,
            situation,
            no_heal,
            ..
        } => {
            let opp = inp.enemy_power.unwrap_or_else(|| {
                let b = 80.0 * gmath::pow(2.4, inp.root_realm.clamp(0, 4) as f64);
                let scale = (1.15 - *base_prob).clamp(0.65, 1.45);
                b * scale
            });
            let sit_bonus = match situation.as_str() {
                "foreseen" => 0.08,
                "ambush" => -0.08,
                _ => 0.0,
            };
            let heal_pen = if *no_heal { -0.04 } else { 0.0 };
            let ratio = inp.root_power / (inp.root_power + opp).max(1.0);
            let prob = gmath::clamp_f64(0.15 + 0.70 * ratio + sit_bonus + heal_pen, 0.08, 0.92);
            f64::from(rng.randf()) < prob
        }
        EventCheck::Stat {
            stat,
            difficulty,
            evade,
            evade_kind,
        } => {
            let cached = crate::data_cache::story_data();
            let facts = &cached.facts;
            let base = facts.budget_number("check", "base", 0.5);
            let per_pt = facts.budget_number("check", "per_point", 0.01);
            let kv_per_pt = facts.budget_number("check", "khi_van_per_point", 0.002);
            let kv_neutral = facts.budget_number("check", "khi_van_neutral", 50.0);
            let stealth_per = facts.budget_number("check", "stealth_per_point", 0.01);
            let flee_per = facts.budget_number("check", "flee_per_point", stealth_per);
            let p_min = facts.budget_number("check", "min", 0.05);
            let p_max = facts.budget_number("check", "max", 0.95);
            let person = inp.db.people.get(inp.root_pid);
            let sheet = build_check_sheet(inp.db, inp.gd.unwrap_or(&facts.rules), person);
            let val = match (sheet.as_ref(), person) {
                (Some(s), Some(p)) => s.effective(stat, p),
                _ => inp.thien_phu.get(stat).unwrap_or(50.0),
            };
            let kv_val = match (sheet.as_ref(), person) {
                (Some(s), Some(p)) => s.effective("khi_van", p),
                _ => inp.thien_phu.khi_van,
            };
            let kv_bonus = if stat != "khi_van" {
                (kv_val - kv_neutral) * kv_per_pt
            } else {
                0.0
            };
            let eff_kind = if evade_kind.is_empty() && *evade {
                "evade"
            } else {
                evade_kind.as_str()
            };
            let evade_bonus = if *evade || !eff_kind.is_empty() {
                sheet.as_ref().map_or(0.0, |s| {
                    let st = s.total("stealth").max(0.0);
                    let fl = s.total("flee_score").max(0.0);
                    let mut b = 0.0;
                    if *evade || matches!(eff_kind, "hide" | "stealth" | "sneak" | "evade") {
                        b += st * stealth_per;
                    }
                    if matches!(eff_kind, "flee" | "evade") {
                        b += fl * flee_per;
                    }
                    b
                })
            } else {
                0.0
            };
            let prob = gmath::clamp_f64(
                base + (val - *difficulty) * per_pt + kv_bonus + evade_bonus,
                p_min,
                p_max,
            );
            f64::from(rng.randf()) < prob
        }
    }
}

/// Builds a numeric [`sim_rules::character::stat_sheet::StatSheet`] from controlled equipped gear,
/// traits, Dao Do nodes, cluster masteries, 301-Way nodes, and side-tree techs (`RC15-4A-P1-04`).
fn build_check_sheet(
    db: &WorldDb,
    gd: &GameData,
    person: Option<&sim_data::PersonRecord>,
) -> Option<sim_rules::character::stat_sheet::StatSheet> {
    let person = person?;
    let eq_ids = extract_equipped_ids(person);
    let owned_items: Vec<ItemRecord> = eq_ids
        .iter()
        .filter_map(|id_s| id_s.parse::<ItemId>().ok())
        .filter_map(|iid| db.items.get(iid).cloned())
        .collect();
    let equip_cfg = EquipConfig::from_game_data(gd);
    let trait_fx = (!gd.traits.is_empty()).then(|| effects_from_game_data(gd));
    let has_tree = !person.tree_nodes.is_empty() && !gd.dao_do_map.nodes.is_empty();
    let active_masteries = parse_active_masteries(person.dao_do_masteries.as_ref());
    let dao_graph = ((has_tree || !active_masteries.is_empty()) && !gd.dao_do_map.nodes.is_empty())
        .then(|| DaoDoGraph::from_game_data(gd).ok())
        .flatten();
    let root = if has_tree || !active_masteries.is_empty() {
        extract_root_state(person)
    } else {
        sim_rules::dao::RootState::default()
    };
    let dao_do_mods: Vec<ModSource> = if has_tree && let Some(g) = dao_graph.as_ref() {
        g.collect_mods(&person.tree_nodes, &root, gd)
            .into_iter()
            .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
            .collect()
    } else {
        Vec::new()
    };
    let held_effects: Vec<String> = if has_tree && let Some(g) = dao_graph.as_ref() {
        g.held_effects(&person.tree_nodes)
    } else {
        Vec::new()
    };
    let (mastery_mods, mastery_held_effects) = if !active_masteries.is_empty()
        && let Some(g) = dao_graph.as_ref()
    {
        let mi = MasteryIndex::build(g, &gd.dao_do_masteries);
        let mm = mi
            .collect_mods(g, &person.tree_nodes, &active_masteries, &root, gd)
            .into_iter()
            .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
            .collect();
        let mh = mi.held_effects(&active_masteries);
        (mm, mh)
    } else {
        (Vec::new(), Vec::new())
    };
    let (way_mods, way_held_effects) = collect_way_mods_and_effects(person, gd);
    let side_tree_tech_mods = collect_tech_side_tree_mods(person, gd);
    let sctx = SheetContext {
        items: &owned_items,
        equipped_ids: &eq_ids,
        dao_do_mods: &dao_do_mods,
        side_tree_tech_mods: &side_tree_tech_mods,
        mastery_mods: &mastery_mods,
        way_mods: &way_mods,
        held_effects: &held_effects,
        mastery_held_effects: &mastery_held_effects,
        way_held_effects: &way_held_effects,
        trait_effects: trait_fx.as_ref(),
        equip_config: Some(&equip_cfg),
        ..SheetContext::default()
    };
    Some(build_numeric(person, gd, &sctx))
}
