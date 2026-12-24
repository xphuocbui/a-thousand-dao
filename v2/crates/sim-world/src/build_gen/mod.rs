//! NPC build generation, cast build loading, and preflight analysis backed by Wave 2
//! `sim-rules::dao::allocator` and `StatSheet`.
//!
//! Preserves the frozen cross-crate seam [`allocate_npc_build`] used by `sim-story`.

pub mod cast_builds;
pub mod generator;
pub mod preflight;

use sim_core::GodotPcg32;
use sim_data::GameData;
use sim_rules::dao::allocator::{AllocProfile, AllocatorConfig, AllocatorInput, allocate_npc};
use sim_rules::dao::{AllocPlan, RootState, tree::DaoDoGraph};

pub use cast_builds::{CastBuildEntry, apply_cast_build_to_person, extract_root_state};
pub use generator::{
    GeneratedBuild, generate_npc_build, on_breakthrough, on_stage_up, refresh_power,
    sync_natal_pause,
};
pub use preflight::{
    ArtTagGrantRule, PreflightArt, PreflightInput, PreflightReport, PreflightRootLock,
    PreflightScopedMatch, PreflightScopedMod, PreflightStripReason, analyze, canon_tag,
    root_key_by_canon,
};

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
    let cfg = AllocatorConfig::from_game_data(gd);
    let mut seed_key = format!("npc_alloc:{realm_index}:{points}:{op_cap}");
    for id in open_ids {
        seed_key.push(':');
        seed_key.push_str(&id.to_string());
    }
    let mut rng = GodotPcg32::keyed_str(&seed_key);
    let mut focus: Vec<String> = root.elements.keys().cloned().collect();
    focus.extend(root.variants.keys().cloned());
    let input = AllocatorInput {
        initial_open: open_ids.to_vec(),
        tree_points: points,
        realm_index,
        initial_caps: Vec::new(),
        root: root.clone(),
        focus,
        profile: AllocProfile::npc_default(realm_index, false),
        op_cap_override: Some(op_cap),
    };
    allocate_npc(graph, &cfg, &input, &mut rng)
}
