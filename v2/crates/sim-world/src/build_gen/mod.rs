//! NPC build generation, cast build loading, and preflight analysis backed by Wave 2
//! `sim-rules::dao::allocator` and `StatSheet`.
//!
//! Preserves the frozen cross-crate seam [`allocate_npc_build`] used by `sim-story`.

pub mod alloc_profile;
mod alloc_profile_meta;
pub mod cast_builds;
pub mod generator;
pub mod natal_pause;
pub mod preflight;
mod preflight_clocks;
mod preflight_extract;
mod preflight_extract_sources;

use sim_core::GodotPcg32;
use sim_data::GameData;
use sim_rules::dao::allocator::{AllocatorConfig, AllocatorInput, allocate_npc};
use sim_rules::dao::{AllocPlan, RootState, tree::DaoDoGraph};

pub use alloc_profile::{
    AllocLibMeta, build_alloc_profile, build_alloc_profile_from_open_nodes,
    build_alloc_profile_opts, is_rec_authored_cast,
};
pub use cast_builds::{CastBuildEntry, apply_cast_build_to_person, extract_root_state};
pub use generator::{
    BuildGenCache, BuildGenEnv, GeneratedBuild, clear_build_gen_cache, generate_npc_build,
    generate_npc_build_cached, on_breakthrough, on_breakthrough_cached, on_stage_up,
    on_stage_up_cached, refresh_power, refresh_power_with_cache, refresh_power_with_graph,
    sync_natal_pause, sync_natal_pause_with_gd,
};
pub use natal_pause::{natal_seasons_eff, person_has_capability, sync_natal_pause_with_graph};
pub use preflight::{
    ArtTagGrantRule, PreflightArt, PreflightClockConflict, PreflightGroupMatch, PreflightInput,
    PreflightReport, PreflightRootLock, PreflightScopedMatch, PreflightScopedMod,
    PreflightStanceClash, PreflightStancePair, PreflightStatOverride, PreflightStateDef,
    PreflightStatusDef, PreflightStripReason, analyze, analyze_person, analyze_with_gd, canon_tag,
    min_time_to_n_casts, resolve_art_from_lib, root_key_by_canon, short_eff_name,
    states_can_coexist,
};

/// Seeded options for [`allocate_npc_build_seeded`] (`RC15-3B-P3-09`).
#[derive(Debug, Clone, Copy)]
pub struct NpcAllocOpts {
    pub points: u32,
    pub realm_index: u32,
    pub op_cap: u32,
    pub game_seed: u64,
}

/// Allocates up to `points` Dao Do nodes for an NPC deterministically (cross-crate seam for `sim-story`).
#[must_use]
pub fn allocate_npc_build(
    graph: &DaoDoGraph,
    open_ids: &[u32],
    points: u32,
    root: &RootState,
    realm_index: u32,
    gd: &GameData,
    op_cap: u32,
) -> AllocPlan {
    allocate_npc_build_seeded(
        graph,
        open_ids,
        root,
        gd,
        NpcAllocOpts {
            points,
            realm_index,
            op_cap,
            game_seed: 0,
        },
    )
}

/// Allocates up to `opts.points` Dao Do nodes for an NPC with an explicit `game_seed` (`RC15-3B-P3-09`).
#[must_use]
pub fn allocate_npc_build_seeded(
    graph: &DaoDoGraph,
    open_ids: &[u32],
    root: &RootState,
    gd: &GameData,
    opts: NpcAllocOpts,
) -> AllocPlan {
    let NpcAllocOpts {
        points,
        realm_index,
        op_cap,
        game_seed,
    } = opts;
    let cfg = AllocatorConfig::from_game_data(gd);
    let mut seed_key = if game_seed == 0 {
        format!("npc_alloc:{realm_index}:{points}:{op_cap}")
    } else {
        format!("npc_alloc:{game_seed}:{realm_index}:{points}:{op_cap}")
    };
    for id in open_ids {
        seed_key.push(':');
        seed_key.push_str(&id.to_string());
    }
    let mut rng = GodotPcg32::keyed_str(&seed_key);
    let mut focus: Vec<String> = root.elements.keys().cloned().collect();
    focus.extend(root.variants.keys().cloned());
    let mut initial_open = open_ids.to_vec();
    if initial_open.is_empty()
        && let Some(start_nid) = graph.npc_start(root, &cfg.variant_meta)
    {
        initial_open.push(start_nid);
    }
    let profile = build_alloc_profile_from_open_nodes(graph, &initial_open, realm_index, gd);
    let input = AllocatorInput {
        initial_open,
        tree_points: points,
        realm_index,
        initial_caps: Vec::new(),
        root: root.clone(),
        focus,
        profile,
        op_cap_override: Some(op_cap),
    };
    allocate_npc(graph, &cfg, &input, &mut rng)
}
