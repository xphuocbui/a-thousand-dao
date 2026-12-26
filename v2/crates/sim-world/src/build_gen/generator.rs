//! NPC build generator calling `sim_rules::dao::allocator`, `MasteryIndex`, and `StatSheet`.

use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, PersonId, gmath};
use sim_data::{DataVal, GameData, ItemRecord};
use sim_rules::character::stat_sheet::{
    ModKind, ModSource, SheetContext, StatSheet, build_numeric, build_numeric_with_meta,
    build_with_context_and_meta,
};
use sim_rules::dao::allocator::{
    AllocatorInput, NpcMasteryContext, allocate_npc, allocate_npc_masteries_scored,
};
use sim_rules::dao::side_tree::shared_points_spent_total;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::{AllocPlan, RootState};
use sim_rules::items::extract_equipped_ids;
use sim_state::WorldDb;

use crate::build_gen::alloc_profile::{
    AllocProfileCtx, build_alloc_profile_with_meta, is_rec_authored_cast,
};
use crate::build_gen::cast_builds::extract_root_state;
use crate::build_gen::natal_pause::{
    advance_slotted_techniques, attune_npc_natal_on_breakthrough, read_capability_ids,
    sync_natal_pause_cached,
};
pub use crate::build_gen::natal_pause::{
    natal_seasons_eff, person_has_capability, sync_natal_pause, sync_natal_pause_with_gd,
    sync_natal_pause_with_graph,
};

#[path = "generator_cache.rs"]
pub(super) mod cache;
pub use cache::{BuildGenCache, clear_build_gen_cache};
use cache::{
    cached_build_cfg, cached_mastery_index_for_key, collect_mastery_mods, merge_held_effects,
    parse_existing_masteries, parse_side_tree_ranks, way_points_spent_from_record,
};

fn clone_equipped_items(db: &WorldDb, owner_id: &str, equipped_ids: &[String]) -> Vec<ItemRecord> {
    if equipped_ids.is_empty() {
        return Vec::new();
    }
    db.items_by_owner(owner_id)
        .iter()
        .filter_map(|&iid| {
            let it = db.items.get(iid)?;
            equipped_ids
                .iter()
                .any(|eq| eq == &it.id)
                .then(|| it.clone())
        })
        .collect()
}

/// Generated build plan, newly allocated cluster masteries, and derived [`StatSheet`] for an NPC.
#[derive(Debug, Clone)]
pub struct GeneratedBuild {
    pub plan: AllocPlan,
    pub picked_masteries: OrdMap<u32, String>,
    pub sheet: StatSheet,
    pub estimated_power: f64,
}

/// Borrowed environment bundle for cached NPC build generation (keeps call signatures compact).
#[derive(Clone, Copy)]
pub struct BuildGenEnv<'a> {
    pub graph: &'a DaoDoGraph,
    pub gd: &'a GameData,
    pub cache: &'a BuildGenCache,
}

/// Generates an NPC build using the op-capped Dao Do allocator, scored Cluster Masteries,
/// held effects, and Wave 2 8-phase `StatSheet`.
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
    let cache = BuildGenCache::build(gd, graph);
    let env = BuildGenEnv {
        graph,
        gd,
        cache: &cache,
    };
    generate_npc_build_cached(db, pid, env, points, op_cap, rng)
}

/// Generates an NPC build reusing a prebuilt [`BuildGenCache`] (zero `GameData` fingerprinting).
#[must_use]
pub fn generate_npc_build_cached(
    db: &WorldDb,
    pid: PersonId,
    env: BuildGenEnv<'_>,
    points: u32,
    op_cap: u32,
    rng: &mut GodotPcg32,
) -> Option<GeneratedBuild> {
    generate_npc_build_inner(db, pid, env, points, op_cap, false, rng)
}

fn generate_npc_build_inner(
    db: &WorldDb,
    pid: PersonId,
    env: BuildGenEnv<'_>,
    points: u32,
    op_cap: u32,
    allow_synergy_ks: bool,
    rng: &mut GodotPcg32,
) -> Option<GeneratedBuild> {
    let BuildGenEnv { graph, gd, cache } = env;
    let bundle = &cache.bundle;
    let m_idx_opt = cache.mastery_idx.as_deref();
    let sheet_meta = &cache.sheet_meta;
    let person = db.people.get(pid)?;
    let root = extract_root_state(person);
    let mut initial_open: Vec<u32> = person.tree_nodes.clone();
    if initial_open.is_empty()
        && let Some(start_nid) = graph.npc_start(&root, &bundle.cfg.variant_meta)
    {
        initial_open.push(start_nid);
    }
    let initial_caps = read_capability_ids(person.capabilities.as_ref());
    let mut focus: Vec<String> = Vec::new();
    if let Some(first_nid) = initial_open.first()
        && let Some(start_id) = graph.start_of.get(first_nid)
        && !start_id.is_empty()
    {
        focus.push(start_id.clone());
    }
    if let Some(arch_id) = person.archetype.as_deref().filter(|s| !s.is_empty())
        && let Some(arch_def) = gd
            .world_generation
            .archetypes
            .iter()
            .find(|a| a.get("id").and_then(DataVal::as_str) == Some(arch_id))
        && let Some(DataVal::List(tf)) = arch_def.get("tree_focus")
    {
        for f in tf {
            if let Some(fs) = f.as_str().filter(|s| !s.is_empty())
                && !focus.iter().any(|x| x == fs)
            {
                focus.push(fs.to_owned());
            }
        }
    }
    if focus.is_empty()
        && let Some((strongest, _)) = root
            .elements
            .iter()
            .max_by(|a, b| a.1.total_cmp(b.1).then_with(|| b.0.cmp(a.0)))
    {
        focus.push(strongest.clone());
    }
    let realm_u = person.realm_index.max(0) as u32;
    let is_authored = is_rec_authored_cast(person);
    let profile = build_alloc_profile_with_meta(&AllocProfileCtx {
        db,
        person,
        tree_nodes: &initial_open,
        graph,
        gd,
        meta: &bundle.alloc_meta,
        is_authored_cast: is_authored,
        allow_synergy_ks,
    });
    let input = AllocatorInput {
        initial_open: initial_open.clone(),
        tree_points: points,
        realm_index: realm_u,
        initial_caps,
        root,
        focus: focus.clone(),
        profile,
        op_cap_override: Some(op_cap),
    };
    let plan = allocate_npc(graph, &bundle.cfg, &input, rng);
    let equipped_ids = extract_equipped_ids(person);
    let owned_items = clone_equipped_items(db, &person.id, &equipped_ids);
    let mut open_after = initial_open;
    for &nid in &plan.opened {
        if !open_after.contains(&nid) {
            open_after.push(nid);
        }
    }
    let mut post_root = extract_root_state(person);
    for (k, &v) in plan.road_final.iter() {
        post_root.road.insert(k.clone(), v);
    }
    let existing_masteries = parse_existing_masteries(person.dao_do_masteries.as_ref());
    let mut picked_masteries = OrdMap::new();
    let mut all_masteries = existing_masteries.clone();
    let mut held = graph.held_effects(&open_after);
    let mut mastery_mods = Vec::new();
    if let Some(m_idx) = m_idx_opt {
        let has_colonies = match person.insect_colonies.as_ref() {
            Some(Value::Array(arr)) => !arr.is_empty(),
            Some(Value::Object(map)) => !map.is_empty(),
            _ => false,
        };
        let peak_realm = if person.level_peak > 0 {
            sim_rules::cultivation::ladder::realm_of_level(gd, person.level_peak).max(0) as u32
        } else {
            realm_u
        };
        let mctx = NpcMasteryContext {
            person_id: &person.id,
            archetype: person.archetype.as_deref().unwrap_or(""),
            focus: &focus,
            has_companions: !person.beasts.is_empty() || has_colonies,
            bonus_mastery_points: person.bonus_mastery_points.unwrap_or(0).max(0) as u32,
            existing_masteries: (!existing_masteries.is_empty()).then_some(&existing_masteries),
        };
        picked_masteries =
            allocate_npc_masteries_scored(graph, m_idx, gd, &open_after, peak_realm, &mctx);
        for (cid, mid) in picked_masteries.iter() {
            all_masteries.insert(*cid, mid.clone());
        }
        mastery_mods =
            collect_mastery_mods(m_idx, graph, &open_after, &all_masteries, &post_root, gd);
        merge_held_effects(&mut held, m_idx.held_effects(&all_masteries));
    }
    let dao_mods = collect_dao_mods_for_person(graph, gd, &open_after, &post_root);
    let ctx = SheetContext {
        items: &owned_items,
        equipped_ids: &equipped_ids,
        dao_do_mods: &dao_mods,
        mastery_mods: &mastery_mods,
        held_effects: &held,
        trait_effects: bundle.trait_fx.as_deref(),
        cong_phap_config: Some(&bundle.cong_phap_cfg),
        equip_config: Some(&bundle.equip_cfg),
        ..SheetContext::default()
    };
    let sheet =
        build_with_context_and_meta(gd, person, &ctx, std::sync::Arc::clone(sheet_meta), &[]);
    let estimated_power = estimate_power(gd, person.realm_index, person.stage, &sheet);
    Some(GeneratedBuild {
        plan,
        picked_masteries,
        sheet,
        estimated_power,
    })
}

/// Refreshes cached `power` on `pid` from realm/stage, traits, owned gear, and current `StatSheet`.
pub fn refresh_power(db: &mut WorldDb, pid: PersonId, gd: &GameData) -> Option<f64> {
    refresh_power_impl(db, pid, None, gd, None)
}

/// Refreshes cached `power` on `pid`, including `dao_do_mods`, `mastery_mods`, and `held_effects`.
pub fn refresh_power_with_graph(
    db: &mut WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    gd: &GameData,
) -> Option<f64> {
    refresh_power_impl(db, pid, Some(graph), gd, None)
}

/// Refreshes cached `power` on `pid` reusing a prebuilt [`BuildGenCache`] (zero fingerprinting).
pub fn refresh_power_with_cache(
    db: &mut WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    gd: &GameData,
    cache: &BuildGenCache,
) -> Option<f64> {
    refresh_power_impl(db, pid, Some(graph), gd, Some(cache))
}

fn refresh_power_impl(
    db: &mut WorldDb,
    pid: PersonId,
    graph: Option<&DaoDoGraph>,
    gd: &GameData,
    cache: Option<&BuildGenCache>,
) -> Option<f64> {
    let power = {
        let person = db.people.get(pid)?;
        let equipped_ids = extract_equipped_ids(person);
        let owned_items = clone_equipped_items(db, &person.id, &equipped_ids);
        let owned_bundle;
        let (gd_key, bundle) = match cache {
            Some(c) => (0_u64, c.bundle.as_ref()),
            None => {
                owned_bundle = cached_build_cfg(gd);
                (owned_bundle.0, owned_bundle.1.as_ref())
            }
        };
        let has_tree = !person.tree_nodes.is_empty();
        let active_masteries = if graph.is_some() && person.dao_do_masteries.is_some() {
            parse_existing_masteries(person.dao_do_masteries.as_ref())
        } else {
            OrdMap::new()
        };
        let root = if has_tree || !active_masteries.is_empty() {
            extract_root_state(person)
        } else {
            RootState::default()
        };
        let dao_mods = if has_tree {
            graph.map_or_else(Vec::new, |g| {
                collect_dao_mods_for_person(g, gd, &person.tree_nodes, &root)
            })
        } else {
            Vec::new()
        };
        let mut held = if has_tree {
            graph.map_or_else(Vec::new, |g| g.held_effects(&person.tree_nodes))
        } else {
            Vec::new()
        };
        let mut mastery_mods = Vec::new();
        if let Some(g) = graph
            && !active_masteries.is_empty()
        {
            let owned_mi;
            let m_idx_opt = match cache {
                Some(c) => c.mastery_idx.as_deref(),
                None => {
                    owned_mi = cached_mastery_index_for_key(gd_key, gd, g);
                    owned_mi.as_deref()
                }
            };
            if let Some(m_idx) = m_idx_opt {
                mastery_mods = collect_mastery_mods(
                    m_idx,
                    g,
                    &person.tree_nodes,
                    &active_masteries,
                    &root,
                    gd,
                );
                merge_held_effects(&mut held, m_idx.held_effects(&active_masteries));
            }
        }
        let ctx = SheetContext {
            items: &owned_items,
            equipped_ids: &equipped_ids,
            dao_do_mods: &dao_mods,
            mastery_mods: &mastery_mods,
            held_effects: &held,
            trait_effects: bundle.trait_fx.as_deref(),
            cong_phap_config: Some(&bundle.cong_phap_cfg),
            equip_config: Some(&bundle.equip_cfg),
            ..SheetContext::default()
        };
        let sheet = match cache {
            Some(c) => {
                build_numeric_with_meta(person, gd, &ctx, std::sync::Arc::clone(&c.sheet_meta))
            }
            None => build_numeric(person, gd, &ctx),
        };
        estimate_power(gd, person.realm_index, person.stage, &sheet)
    };
    if let Some(p) = db.people.get_mut(pid) {
        p.power = Some(power);
    }
    Some(power)
}

/// Computes remaining unspent Dao Do points for `p` (`PersonRecord.tree_points` is **remaining
/// unspent**, matching `v1:cast_builds.gd:157`). When `None`, delegates side-tree spend to
/// `shared_points_spent_total` (excluding `__free_spent__`) and counts unique non-start nodes in
/// `p.way_nodes_open`.
#[must_use]
pub fn unspent_tree_points(graph: &DaoDoGraph, gd: &GameData, p: &sim_data::PersonRecord) -> i64 {
    if let Some(unspent) = p.tree_points {
        return unspent.max(0);
    }
    let total = sim_rules::cultivation::ladder::points_total(gd, p.level_peak.max(p.level)).max(0);
    let mut uniq_nodes = p.tree_nodes.clone();
    uniq_nodes.sort();
    uniq_nodes.dedup();
    let open_non_start = uniq_nodes
        .iter()
        .filter(|nid| !graph.start_of.contains_key(*nid))
        .count() as i64;
    let side_ranks = parse_side_tree_ranks(p.side_tree_ranks.as_ref());
    let side_spent = i64::from(shared_points_spent_total(&side_ranks));
    let way_spent = way_points_spent_from_record(gd, p.way_nodes_open.as_ref());
    (total - open_non_start - side_spent - way_spent).max(0)
}

fn seed_empty_tree_nodes(
    db: &mut WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    meta: &sim_rules::dao::VariantMeta,
) -> Option<u32> {
    let start_nid = {
        let p = db.people.get(pid)?;
        if !p.tree_nodes.is_empty() {
            return None;
        }
        let root = extract_root_state(p);
        graph.npc_start(&root, meta)?
    };
    if let Some(p) = db.people.get_mut(pid)
        && p.tree_nodes.is_empty()
    {
        p.tree_nodes.push(start_nid);
    }
    Some(start_nid)
}

fn bank_natal_on_cap3_unlock(db: &mut WorldDb, pid: PersonId, had_cap3: bool, abs_season: i64) {
    if had_cap3 {
        return;
    }
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    if person_has_capability(p, 3)
        && p.natal_item_id.as_deref().is_some_and(|s| !s.is_empty())
        && !p.natal_paused.unwrap_or(false)
        && let Some(anchor) = p.natal_anchor_season
        && anchor >= 0
    {
        let base_s = p.natal_base_seasons.unwrap_or(0).max(0);
        p.natal_base_seasons = Some(base_s + (abs_season - anchor).max(0));
        p.natal_anchor_season = Some(abs_season);
    }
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
    let cache = BuildGenCache::build(gd, graph);
    on_stage_up_cached(db, pid, graph, gd, &cache, seed, abs_season)
}

/// Cached variant of [`on_stage_up`] avoiding per-call `GameData` fingerprinting.
pub fn on_stage_up_cached(
    db: &mut WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    gd: &GameData,
    cache: &BuildGenCache,
    seed: u64,
    abs_season: i64,
) -> Option<AllocPlan> {
    if db
        .people
        .get(pid)
        .is_none_or(|p| !p.alive || p.is_beast || p.is_player)
    {
        return None;
    }
    advance_slotted_techniques(db, pid, gd);
    let had_cap3 = db
        .people
        .get(pid)
        .is_some_and(|p| person_has_capability(p, 3));
    let starting_unspent = db
        .people
        .get(pid)
        .map_or(0, |p| unspent_tree_points(graph, gd, p));
    let pts = starting_unspent.clamp(0, 64) as u32;
    if pts == 0 {
        sync_natal_pause_cached(db, Some(gd), Some(graph), Some(cache), pid, abs_season);
        db.mark_hook_dirty(pid);
        return None;
    }
    let seeded_start = seed_empty_tree_nodes(db, pid, graph, &cache.bundle.cfg.variant_meta);
    let mut rng = GodotPcg32::keyed(seed, &format!("stage_up:{pid}:{abs_season}"));
    let env = BuildGenEnv { graph, gd, cache };
    // Match `build_generator.gd:3834`: `allow_synergy_ks = false` on within-realm stage-up (`RC3B-P2-04`).
    let built = generate_npc_build_inner(db, pid, env, pts, 2_000, false, &mut rng)?;
    apply_plan_to_person(db, pid, graph, starting_unspent, seeded_start, &built);
    bank_natal_on_cap3_unlock(db, pid, had_cap3, abs_season);
    sync_natal_pause_cached(db, Some(gd), Some(graph), Some(cache), pid, abs_season);
    db.mark_hook_dirty(pid);
    Some(built.plan)
}

/// Handles Dao Do point allocation, stage reset, natal pause sync, and power refresh on breakthrough.
pub fn on_breakthrough(
    db: &mut WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    gd: &GameData,
    seed: u64,
    abs_season: i64,
) -> Option<AllocPlan> {
    let cache = BuildGenCache::build(gd, graph);
    on_breakthrough_cached(db, pid, graph, gd, &cache, seed, abs_season)
}

/// Cached variant of [`on_breakthrough`] avoiding per-call `GameData` fingerprinting.
pub fn on_breakthrough_cached(
    db: &mut WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    gd: &GameData,
    cache: &BuildGenCache,
    seed: u64,
    abs_season: i64,
) -> Option<AllocPlan> {
    if db
        .people
        .get(pid)
        .is_none_or(|p| !p.alive || p.is_beast || p.is_player)
    {
        return None;
    }
    let had_cap3 = db
        .people
        .get(pid)
        .is_some_and(|p| person_has_capability(p, 3));
    if let Some(p) = db.people.get_mut(pid) {
        p.stage = 0;
    }
    advance_slotted_techniques(db, pid, gd);
    attune_npc_natal_on_breakthrough(db, pid, Some(gd), Some(graph), Some(cache), abs_season);
    let starting_unspent = db
        .people
        .get(pid)
        .map_or(0, |p| unspent_tree_points(graph, gd, p));
    let pts = starting_unspent.clamp(0, 128) as u32;
    if pts == 0 {
        sync_natal_pause_cached(db, Some(gd), Some(graph), Some(cache), pid, abs_season);
        db.mark_hook_dirty(pid);
        return None;
    }
    let seeded_start = seed_empty_tree_nodes(db, pid, graph, &cache.bundle.cfg.variant_meta);
    let mut rng = GodotPcg32::keyed(seed, &format!("bt:{pid}:{abs_season}"));
    let env = BuildGenEnv { graph, gd, cache };
    let built = generate_npc_build_inner(db, pid, env, pts, 2_000, true, &mut rng)?;
    apply_plan_to_person(db, pid, graph, starting_unspent, seeded_start, &built);
    bank_natal_on_cap3_unlock(db, pid, had_cap3, abs_season);
    sync_natal_pause_cached(db, Some(gd), Some(graph), Some(cache), pid, abs_season);
    db.mark_hook_dirty(pid);
    Some(built.plan)
}

fn apply_plan_to_person(
    db: &mut WorldDb,
    pid: PersonId,
    graph: &DaoDoGraph,
    starting_unspent: i64,
    seeded_start: Option<u32>,
    built: &GeneratedBuild,
) {
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    if let Some(start_nid) = seeded_start
        && !p.tree_nodes.contains(&start_nid)
    {
        p.tree_nodes.insert(0, start_nid);
    }
    let mut opened_cost = 0_i64;
    for &nid in &built.plan.opened {
        if !p.tree_nodes.contains(&nid) {
            p.tree_nodes.push(nid);
            if !graph.start_of.contains_key(&nid) {
                opened_cost += 1;
            }
        }
    }
    if !built.plan.road_final.is_empty() {
        let mut lc = match p.linh_can.take() {
            Some(Value::Object(m)) => m,
            _ => serde_json::Map::new(),
        };
        let mut road = match lc.remove("road") {
            Some(Value::Object(m)) => m,
            _ => serde_json::Map::new(),
        };
        for (k, &v) in built.plan.road_final.iter() {
            road.insert(k.clone(), Value::from(v));
        }
        lc.insert("road".to_owned(), Value::Object(road));
        p.linh_can = Some(Value::Object(lc));
    }
    if !built.plan.new_caps.is_empty() {
        let mut cap_ids = read_capability_ids(p.capabilities.as_ref());
        for &cid in &built.plan.new_caps {
            cap_ids.push(cid);
        }
        cap_ids.sort();
        cap_ids.dedup();
        p.capabilities = Some(Value::Array(
            cap_ids
                .into_iter()
                .map(|c| Value::from(u64::from(c)))
                .collect(),
        ));
    }
    if !built.picked_masteries.is_empty() {
        let mut mast = match p.dao_do_masteries.take() {
            Some(Value::Object(m)) => m,
            _ => serde_json::Map::new(),
        };
        for (cid, mid) in built.picked_masteries.iter() {
            mast.insert(cid.to_string(), Value::String(mid.clone()));
        }
        p.dao_do_masteries = Some(Value::Object(mast));
    }
    p.tree_points = Some((starting_unspent - opened_cost).max(0));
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
            0 => 100.0,
            1 => 1_000.0,
            2 => 10_000.0,
            3 => 100_000.0,
            _ => 1_000_000.0,
        });
    let weights = &gd.combat_rules.power;
    let w = |k: &str, d: f64| weights.get(k).copied().unwrap_or(d);
    let off_share = w("base_offense_share", 0.5);
    let def_share = w("base_defense_share", 0.5);
    let kh_w = w("khi_huyet_weight", 0.02);
    let ll_w = w("linh_luc_weight", 0.02);

    let stage_step = gd
        .cultivation_realms_meta
        .sections
        .get("ladder")
        .and_then(|l| l.get("stage_power_step"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.37);
    let stage_mult = gmath::pow(1.0 + stage_step, stage.clamp(0, 3) as f64);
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
