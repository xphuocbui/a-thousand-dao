//! NPC build generator calling `sim_rules::dao::allocator` + `StatSheet`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId};
use sim_data::GameData;
use sim_rules::character::stat_sheet::{SheetContext, StatSheet, build_with_context};
use sim_rules::dao::allocator::{AllocProfile, AllocatorConfig, AllocatorInput, allocate_npc};
use sim_rules::dao::{AllocPlan, tree::DaoDoGraph};
use sim_state::WorldDb;

use crate::build_gen::cast_builds::extract_root_state;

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
    let initial_open: Vec<u32> = person
        .tree_nodes
        .iter()
        .filter_map(|v| v.as_u64().map(|u| u as u32))
        .collect();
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
    let cfg = AllocatorConfig::from_game_data(gd);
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
    let ctx = SheetContext::default();
    let sheet = build_with_context(gd, person, &ctx, &[]);
    let estimated_power = estimate_power(person.realm_index, person.stage, &sheet);
    Some(GeneratedBuild {
        plan,
        sheet,
        estimated_power,
    })
}

/// Refreshes cached `power` on `pid` from realm/stage and current `StatSheet`.
pub fn refresh_power(db: &mut WorldDb, pid: PersonId, gd: &GameData) -> Option<f64> {
    let (realm, stage, power) = {
        let person = db.people.get(pid)?;
        let ctx = SheetContext::default();
        let sheet = build_with_context(gd, person, &ctx, &[]);
        (
            person.realm_index,
            person.stage,
            estimate_power(person.realm_index, person.stage, &sheet),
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
        .and_then(|nt| nt.get("health"))
        .is_some_and(|h| match h {
            Value::Array(arr) => arr.iter().any(|v| v.as_str() == Some("waning_years")),
            Value::String(s) => s == "waning_years",
            _ => false,
        });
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
        let nv = json!(nid);
        if !p.tree_nodes.contains(&nv) {
            p.tree_nodes.push(nv);
        }
    }
    p.power = Some(built.estimated_power);
}

fn estimate_power(realm_index: i64, stage: i64, sheet: &StatSheet) -> f64 {
    let base = match realm_index.clamp(0, 4) {
        0 => 10.0,
        1 => 40.0,
        2 => 160.0,
        3 => 640.0,
        _ => 2_560.0,
    };
    let stage_mult = 1.0 + 0.25 * (stage.max(0) as f64);
    let dmg_bonus = 1.0 + (sheet.total("damage_pct").max(-50.0) * 0.01);
    (base * stage_mult * dmg_bonus).max(1.0)
}
