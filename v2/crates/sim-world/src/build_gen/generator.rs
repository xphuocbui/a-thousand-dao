//! NPC build generator calling `sim_rules::dao::allocator` + `StatSheet`.

use std::sync::Mutex;

use serde_json::Value;
use sim_core::{GodotPcg32, PersonId};
use sim_data::{GameData, ItemRecord};
use sim_rules::character::stat_sheet::{
    ModKind, ModSource, SheetContext, StatSheet, build_with_context,
};
use sim_rules::character::traits::{TraitEffects, effects_from_game_data};
use sim_rules::dao::allocator::{AllocProfile, AllocatorConfig, AllocatorInput, allocate_npc};
use sim_rules::dao::{AllocPlan, RootState, tree::DaoDoGraph};
use sim_state::WorldDb;

use crate::build_gen::cast_builds::extract_root_state;

static BUILD_GEN_CACHE: Mutex<Option<(String, AllocatorConfig, Option<TraitEffects>)>> =
    Mutex::new(None);

fn cached_cfg_and_traits(gd: &GameData) -> (AllocatorConfig, Option<TraitEffects>) {
    let first_t = gd.traits.iter().next().map_or("", |(_, k, _)| k);
    let key = format!(
        "{}:{}:{}:{}:{}",
        gd.traits.len(),
        gd.dao_do_map.nodes.len(),
        gd.realms.len(),
        gd.combat_rules.power.len(),
        first_t
    );
    if let Ok(guard) = BUILD_GEN_CACHE.lock()
        && let Some((k, cfg, tfx)) = guard.as_ref()
        && k == &key
    {
        return (cfg.clone(), tfx.clone());
    }
    let cfg = AllocatorConfig::from_game_data(gd);
    let tfx = (!gd.traits.is_empty()).then(|| effects_from_game_data(gd));
    if let Ok(mut guard) = BUILD_GEN_CACHE.lock() {
        *guard = Some((key, cfg.clone(), tfx.clone()));
    }
    (cfg, tfx)
}

/// Generated build plan + derived [`StatSheet`] for an NPC.
#[derive(Debug, Clone)]
pub struct GeneratedBuild {
    pub plan: AllocPlan,
    pub sheet: StatSheet,
    pub estimated_power: f64,
}

/// Generates an NPC build using the op-capped Dao Do allocator and Wave 2 8-phase `StatSheet`.
#[must_use]
pub fn generate_npc_build(
    db: &WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    gd: &GameData,
    points: u32,
    op_cap: u32,
    rng: &mut GodotPcg32,
) -> Option<GeneratedBuild> {
    let person = db.people.get(pid)?;
    let root = extract_root_state(person);
    let initial_open: Vec<u32> = person.tree_nodes.clone();
    let initial_caps: Vec<u32> = person
        .capabilities
        .as_ref()
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|v| v.as_u64().map(|u| u as u32))
                .collect()
        })
        .unwrap_or_default();
    let mut focus: Vec<String> = root.elements.keys().cloned().collect();
    focus.extend(root.variants.keys().cloned());
    let realm_u = person.realm_index.max(0) as u32;
    let (cfg, trait_fx) = cached_cfg_and_traits(gd);
    let input = AllocatorInput {
        initial_open,
        tree_points: points,
        realm_index: realm_u,
        initial_caps,
        root,
        focus,
        profile: AllocProfile::npc_default(realm_u, false),
        op_cap_override: Some(op_cap),
    };
    let plan = allocate_npc(graph, &cfg, &input, rng);
    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid).cloned())
        .collect();
    let mut open_after = person.tree_nodes.clone();
    for &nid in &plan.opened {
        if !open_after.contains(&nid) {
            open_after.push(nid);
        }
    }
    let dao_mods = collect_dao_mods_for_person(graph, gd, &open_after, &extract_root_state(person));
    let ctx = SheetContext {
        items: &owned_items,
        dao_do_mods: &dao_mods,
        trait_effects: trait_fx.as_ref(),
        ..SheetContext::default()
    };
    let sheet = build_with_context(gd, person, &ctx, &[]);
    let estimated_power = estimate_power(gd, person.realm_index, person.stage, &sheet);
    Some(GeneratedBuild {
        plan,
        sheet,
        estimated_power,
    })
}

/// Refreshes cached `power` on `pid` from realm/stage, traits, owned gear, and current `StatSheet`.
pub fn refresh_power(db: &mut WorldDb, pid: PersonId, gd: &GameData) -> Option<f64> {
    let (realm, stage, power) = {
        let person = db.people.get(pid)?;
        let owned_items: Vec<ItemRecord> = db
            .items_by_owner(&person.id)
            .iter()
            .filter_map(|&iid| db.items.get(iid).cloned())
            .collect();
        let (_, trait_fx) = cached_cfg_and_traits(gd);
        let ctx = SheetContext {
            items: &owned_items,
            trait_effects: trait_fx.as_ref(),
            ..SheetContext::default()
        };
        let sheet = build_with_context(gd, person, &ctx, &[]);
        (
            person.realm_index,
            person.stage,
            estimate_power(gd, person.realm_index, person.stage, &sheet),
        )
    };
    if let Some(p) = db.people.get_mut(pid) {
        p.realm_index = realm;
        p.stage = stage;
        p.power = Some(power);
    }
    Some(power)
}

/// Handles incremental Dao Do point allocation on a within-realm stage-up (`AC-NB-10`).
pub fn on_stage_up(
    db: &mut WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    gd: &GameData,
    seed: u64,
    abs_season: i64,
) -> Option<AllocPlan> {
    let mut rng = GodotPcg32::keyed(seed, &format!("stage_up:{pid}:{abs_season}"));
    let built = generate_npc_build(db, pid, graph, gd, 1, 2_000, &mut rng)?;
    apply_plan_to_person(db, pid, &built);
    Some(built.plan)
}

/// Handles Dao Do point allocation and power refresh on a realm breakthrough.
pub fn on_breakthrough(
    db: &mut WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    gd: &GameData,
    seed: u64,
    abs_season: i64,
) -> Option<AllocPlan> {
    let mut rng = GodotPcg32::keyed(seed, &format!("bt:{pid}:{abs_season}"));
    let built = generate_npc_build(db, pid, graph, gd, 4, 2_000, &mut rng)?;
    apply_plan_to_person(db, pid, &built);
    db.mark_hook_dirty(pid);
    Some(built.plan)
}

/// Synchronizes `natal_paused` on `pid` when waning or losing artifact slot capacity.
pub fn sync_natal_pause(db: &mut WorldDb, pid: PersonId, abs_season: i64) -> bool {
    let Some(p) = db.people.get_mut(pid) else {
        return false;
    };
    if p.natal_item_id.as_deref().unwrap_or("").is_empty() {
        return false;
    }
    let has_waning = p
        .npc_traits
        .as_ref()
        .is_some_and(|nt| nt.health.iter().any(|s| s == "waning_years"));
    let changed = p.natal_paused.unwrap_or(false) != has_waning;
    if changed {
        p.natal_paused = Some(has_waning);
        p.natal_anchor_season = Some(abs_season);
    }
    changed
}

fn apply_plan_to_person(db: &mut WorldDb, pid: PersonId, built: &GeneratedBuild) {
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    for &nid in &built.plan.opened {
        if !p.tree_nodes.contains(&nid) {
            p.tree_nodes.push(nid);
        }
    }
    p.power = Some(built.estimated_power);
}

fn collect_dao_mods_for_person(
    graph: &DaoDoGraph,
    gd: &GameData,
    open_ids: &[u32],
    root: &RootState,
) -> Vec<ModSource> {
    if open_ids.is_empty() {
        return Vec::new();
    }
    graph
        .collect_mods(open_ids, root, gd)
        .into_iter()
        .map(|m| ModSource::scoped(m.source, m.stat, m.value, ModKind::Tree, m.scope))
        .collect()
}

fn estimate_power(gd: &GameData, realm_index: i64, stage: i64, sheet: &StatSheet) -> f64 {
    let r_idx = realm_index.clamp(0, 4) as usize;
    let base = gd
        .realms
        .iter()
        .nth(r_idx)
        .map(|(_, _, r)| r.power_base)
        .filter(|&v| v > 0.0)
        .unwrap_or(match r_idx {
            0 => 10.0,
            1 => 40.0,
            2 => 160.0,
            3 => 640.0,
            _ => 2_560.0,
        });
    let weights = &gd.combat_rules.power;
    let w = |k: &str, d: f64| weights.get(&k.to_owned()).copied().unwrap_or(d);
    let off_share = w("base_offense_share", 0.5);
    let def_share = w("base_defense_share", 0.5);
    let kh_w = w("khi_huyet_weight", 0.02);
    let ll_w = w("linh_luc_weight", 0.02);

    let stage_mult = 1.0 + 0.25 * (stage.max(0) as f64);
    let off_mult = 1.0
        + (sheet.total("attack_pct")
            + sheet.total("damage_pct")
            + sheet.total("artifact_power_pct"))
        .max(-50.0)
            * 0.01
        + sheet.total("crit_chance_pct").max(0.0) * 0.004;
    let def_mult = 1.0
        + (sheet.total("defense_pct") + sheet.total("resist_pct")).max(-50.0) * 0.01
        + sheet.total("evade_pct").max(0.0) * 0.005;
    let pool_bonus = 1.0
        + sheet.total("khi_huyet_pct").max(-50.0) * 0.01 * (kh_w / 0.02).clamp(0.1, 5.0) * 0.25
        + sheet.total("linh_luc_pct").max(-50.0) * 0.01 * (ll_w / 0.02).clamp(0.1, 5.0) * 0.25;
    let combined = (off_share * off_mult + def_share * def_mult).max(0.2);
    (base * stage_mult * combined * pool_bonus.max(0.5)).max(1.0)
}
