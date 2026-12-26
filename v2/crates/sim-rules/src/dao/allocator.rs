//! Op-capped deterministic NPC Dao Do greedy frontier allocator.
//!
//! Pure Rust port of `native/fight_core/src/dao_do_allocator.cpp` with ALL wall-clock
//! `std::chrono` / `std::time::Instant` budgets removed: expansion stops strictly at
//! `op_cap` (`alloc_max_pops`) so fast/slow CPUs and `wasm32` produce bit-identical trees.

use std::cmp::Ordering;
use std::collections::BinaryHeap;

use sim_core::{GodotPcg32, OrdMap};
use sim_data::{DataVal, GameData};

pub use crate::dao::allocator_mastery::{NpcMasteryContext, allocate_npc_masteries_scored};

use crate::dao::allocator_meta::{
    DynState, FilterCtx, build_node_alloc_meta, grant_cap_local, is_node_blocked, score_node,
};
use crate::dao::allocator_tables::{
    CapIncompatTable, MECH_COMPANION, MECH_CURSE, MECH_HEAL, MECH_RESERVE, MECH_STATUS, MECH_WARD,
    NSTAT_ART_SPEED, NSTAT_BLOCK, NSTAT_CRIT, NSTAT_EVADE, NSTAT_HEAL, NSTAT_WARD, PROF_ACTIVE,
    PROF_BOOST_SYNERGY_KS, PROF_CLOSED_ART_SPEED, PROF_CLOSED_BLOCK, PROF_CLOSED_CRIT,
    PROF_CLOSED_EVADE, PROF_CLOSED_HEAL, PROF_CLOSED_WARD, PROF_FORBID_KEYSTONES,
    PROF_HAS_BUILD_ARTS, PROF_HAS_COMPANION, PROF_HAS_CURSE, PROF_HAS_HEAL, PROF_HAS_RESERVE,
    PROF_HAS_STATUS, PROF_HAS_WARD, PROF_LIMIT_ONE_KEYSTONE, PROF_MULTI_COMPANION,
};
use crate::dao::mastery::MasteryIndex;
use crate::dao::tree::{DaoDoGraph, NODE_FLAG_GATED, NodeIx, NodeKind};
use crate::dao::{AllocPlan, RootState, VariantMeta, base_effect_name};

/// Default NPC allocator op cap matching `world_generation.json:npc_builds.tree_alloc_max_pops`.
pub const DEFAULT_ALLOC_MAX_POPS: u32 = 2_000;
/// Default kind score table matching `world_generation.json:npc_builds.tree_kind_scores`.
/// Order: `[start, road, small, notable, keystone]`.
pub const DEFAULT_KIND_SCORES: [f64; 5] = [1.0, 1.0, 1.0, 4.0, 1.5];

/// Deterministic allocator configuration derived from [`GameData`].
#[derive(Debug, Clone)]
pub struct AllocatorConfig {
    /// Scores for `[start, road, small, notable, keystone]`.
    pub kind_scores: [f64; 5],
    /// Multiplier applied when a node matches a build focus token.
    pub focus_weight: f64,
    /// Random score jitter amplitude multiplied by `rng.randf()`.
    pub score_jitter: f64,
    /// Deterministic max node pops before stopping (`0` = unbounded).
    pub op_cap: u32,
    /// Minimum realm index for capability notables (`2`).
    pub cap_realm_min: u32,
    /// Road purity multiplier per grant weight (`0.5`).
    pub road_purity: f64,
    /// Minimum weakest-element purity to open the Chaos gate (`30.0`).
    pub chaos_gate_purity: f64,
    /// Element cycle, variant derivation rules, and tree scale bases.
    pub variant_meta: VariantMeta,
    /// Symmetrized capability incompatibility table (`16 <-> 17` plus overflow).
    pub cap_incompat: CapIncompatTable,
    /// Effect names forbidden on NPCs (`npc == false` in `combat_effects.json`).
    pub forbidden_effects: Vec<String>,
    /// Known effect names in `combat_effects.json` (used for exact vs short-name lookup).
    pub known_effects: Vec<String>,
}

impl AllocatorConfig {
    /// Builds an [`AllocatorConfig`] from [`GameData`] with live `world_generation.json` defaults.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut forbidden_effects = Vec::new();
        let mut known_effects = Vec::new();
        for (_, key, eff) in gd.combat_effects.iter() {
            known_effects.push(key.to_owned());
            if matches!(eff.npc, Some(DataVal::Bool(false))) {
                forbidden_effects.push(key.to_owned());
            }
        }
        forbidden_effects.sort();
        known_effects.sort();
        let nb = gd.world_generation.sections.get("npc_builds");
        let mut kind_scores = DEFAULT_KIND_SCORES;
        if let Some(m) = nb
            .and_then(|v| v.get("tree_kind_scores"))
            .and_then(DataVal::as_map)
        {
            for (i, k) in ["start", "road", "small", "notable", "keystone"]
                .iter()
                .enumerate()
            {
                if let Some(sc) = m.get(*k).and_then(DataVal::as_f64) {
                    kind_scores[i] = sc;
                }
            }
        }
        let focus_weight = nb
            .and_then(|v| v.get("tree_focus_weight"))
            .and_then(DataVal::as_f64)
            .unwrap_or(2.0);
        let score_jitter = nb
            .and_then(|v| v.get("tree_score_jitter"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.5);
        let op_cap = nb
            .and_then(|v| v.get("tree_alloc_max_pops"))
            .and_then(DataVal::as_f64)
            .map_or(DEFAULT_ALLOC_MAX_POPS, |v| v.max(0.0) as u32);
        let cap_incompat = if gd.dao_do_capabilities.is_empty() {
            CapIncompatTable::default()
        } else {
            let mut t = CapIncompatTable {
                mask: [0; 64],
                high: OrdMap::new(),
            };
            for (_, _, def) in gd.dao_do_capabilities.iter() {
                for &rv in def
                    .incompatible
                    .iter()
                    .chain(def.mutually_exclusive_with.iter())
                {
                    t.add_edge(def.id, rv);
                }
            }
            t
        };
        Self {
            kind_scores,
            focus_weight,
            score_jitter,
            op_cap,
            cap_realm_min: gd.dao_do_tree.cap_realm_min,
            road_purity: gd.dao_do_tree.road_purity,
            chaos_gate_purity: f64::from(gd.dao_do_tree.chaos_gate_purity),
            variant_meta: VariantMeta::from_game_data(gd),
            cap_incompat,
            forbidden_effects,
            known_effects,
        }
    }

    pub(crate) fn is_effect_forbidden(&self, effect_name: &str) -> bool {
        if effect_name.is_empty() || self.forbidden_effects.is_empty() {
            return false;
        }
        if self
            .forbidden_effects
            .binary_search_by(|s| s.as_str().cmp(effect_name))
            .is_ok()
        {
            return true;
        }
        if self
            .known_effects
            .binary_search_by(|s| s.as_str().cmp(effect_name))
            .is_ok()
        {
            return false;
        }
        let short = base_effect_name(effect_name);
        self.forbidden_effects
            .binary_search_by(|s| s.as_str().cmp(short))
            .is_ok()
    }
}

/// Per-art tag entry inside [`AllocProfile`] (`mask`, `is_damaging`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ProfArtEntry {
    /// Combined 31-bit tag mask (including physical->element conversions >= 15%).
    pub mask: u32,
    /// Whether this art deals direct damage.
    pub is_damaging: bool,
}

/// Build-aware profile controlling keystone/notable/small filtering and scoring.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct AllocProfile {
    /// Bitmask of `PROF_*` flags (bits `0..=36`).
    pub flags: u64,
    /// Bitmask of all active `TAG_*` tags across the build.
    pub active_tags: u32,
    /// Bitmask of `TAG_*` tags on damaging arts.
    pub dmg_tags: u32,
    /// Bitmask of `ELEMENT_TAG_MASK` bits present on active arts.
    pub art_els: u32,
    /// Per-art tag entries for multi-tag scoped mod matching.
    pub art_entries: Vec<ProfArtEntry>,
}

impl AllocProfile {
    /// Default NPC profile allowing up to one synergistic keystone at realm >= 2.
    #[must_use]
    pub fn npc_default(realm_index: u32, has_initial_keystone: bool) -> Self {
        let mut flags = PROF_ACTIVE | PROF_LIMIT_ONE_KEYSTONE;
        if realm_index >= 2 && !has_initial_keystone {
            flags |= PROF_BOOST_SYNERGY_KS;
        }
        Self {
            flags,
            ..Self::default()
        }
    }

    pub(crate) fn smod_matches(&self, req: u32, is_atk: bool) -> bool {
        if req == 0 {
            return true;
        }
        if req.is_power_of_two() || self.art_entries.is_empty() {
            let tgt = if is_atk {
                self.dmg_tags
            } else {
                self.active_tags
            };
            return (tgt & req) == req;
        }
        for entry in &self.art_entries {
            if is_atk && !entry.is_damaging {
                continue;
            }
            if (entry.mask & req) == req {
                return true;
            }
        }
        false
    }
}

/// Inputs for one deterministic [`allocate_npc`] run.
#[derive(Debug, Clone)]
pub struct AllocatorInput {
    /// Already-open raw node IDs (typically `[start_id]`).
    pub initial_open: Vec<u32>,
    /// Available points to allocate.
    pub tree_points: u32,
    /// Character realm index (`0..=4`).
    pub realm_index: u32,
    /// Already-held capability IDs.
    pub initial_caps: Vec<u32>,
    /// Initial spiritual root state (elements, variants, road).
    pub root: RootState,
    /// Focus element/variant slugs boosting node scores by `focus_weight`.
    pub focus: Vec<String>,
    /// Build profile controlling keystones and scoped mod penalties.
    pub profile: AllocProfile,
    /// Optional deterministic op-cap override (`None` uses `cfg.op_cap`).
    pub op_cap_override: Option<u32>,
}

#[derive(Debug, Default, Clone)]
pub(crate) struct NodeAllocMeta {
    pub(crate) focus_tags: Vec<String>,
    pub(crate) mech_req: u8,
    pub(crate) stat_flags: u8,
    pub(crate) smods: Vec<(u32, bool)>,
    pub(crate) ks_flags: u8,
    pub(crate) ks_forbid_prof: u64,
    pub(crate) ks_req_prof: u64,
    pub(crate) ks_forbid_el: u32,
    pub(crate) ks_req_el: u32,
    pub(crate) ks_req_tag: u32,
}

#[derive(Debug, Default)]
pub(crate) struct CachedAllocMeta(std::sync::OnceLock<std::sync::Arc<Vec<NodeAllocMeta>>>);

impl Clone for CachedAllocMeta {
    fn clone(&self) -> Self {
        let cell = std::sync::OnceLock::new();
        if let Some(v) = self.0.get() {
            let _ = cell.set(std::sync::Arc::clone(v));
        }
        Self(cell)
    }
}

impl CachedAllocMeta {
    pub(crate) fn get_or_build(&self, graph: &DaoDoGraph) -> &[NodeAllocMeta] {
        self.0
            .get_or_init(|| std::sync::Arc::new(build_node_alloc_meta(graph)))
            .as_slice()
    }
}

#[derive(Debug, Clone, Copy)]
struct HeapItem {
    score: f64,
    seq: u32,
    dense_id: u32,
}

impl PartialEq for HeapItem {
    fn eq(&self, other: &Self) -> bool {
        self.score.to_bits() == other.score.to_bits() && self.seq == other.seq
    }
}

impl Eq for HeapItem {}

impl Ord for HeapItem {
    fn cmp(&self, other: &Self) -> Ordering {
        // Max-heap: higher score wins; exact ties break FIFO (smaller seq wins).
        if self.score > other.score {
            Ordering::Greater
        } else if self.score < other.score {
            Ordering::Less
        } else {
            other.seq.cmp(&self.seq)
        }
    }
}

impl PartialOrd for HeapItem {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

/// Executes the pure deterministic op-capped greedy frontier allocator.
///
/// Zero wall-clock timers are consulted; results are 100% bit-identical across native
/// CPU speeds and `wasm32`.
#[must_use]
pub fn allocate_npc(
    graph: &DaoDoGraph,
    cfg: &AllocatorConfig,
    input: &AllocatorInput,
    rng: &mut GodotPcg32,
) -> AllocPlan {
    let op_cap = input.op_cap_override.unwrap_or(cfg.op_cap);
    let n = graph.nodes.len();
    let meta_table = graph.alloc_meta.get_or_build(graph);
    let mut root = input.root.clone();
    let mut road_delta: OrdMap<String, f64> = OrdMap::new();
    let mut seen = vec![false; n];
    let mut parked: Vec<u32> = Vec::new();
    let mut heap: BinaryHeap<HeapItem> = BinaryHeap::new();
    let mut opened: Vec<u32> = Vec::new();
    let mut dyn_state = DynState {
        opened_keystones: 0,
        held_caps_mask: 0,
        held_caps_high: Vec::new(),
        new_caps: Vec::new(),
    };
    for &cid in &input.initial_caps {
        grant_cap_local(
            cid,
            &mut dyn_state.held_caps_mask,
            &mut dyn_state.held_caps_high,
            false,
            &mut dyn_state.new_caps,
        );
    }

    let prof = &input.profile;
    let prof_active = (prof.flags & PROF_ACTIVE) != 0;
    let forbid_ks = prof_active && (prof.flags & PROF_FORBID_KEYSTONES) != 0;
    let limit_one_ks = prof_active && (prof.flags & PROF_LIMIT_ONE_KEYSTONE) != 0;
    let boost_synergy_ks = prof_active && (prof.flags & PROF_BOOST_SYNERGY_KS) != 0;
    let multi_comp = (prof.flags & PROF_MULTI_COMPANION) != 0;
    let has_build_arts = prof_active && (prof.flags & PROF_HAS_BUILD_ARTS) != 0;

    let mut owned_mech = 0_u8;
    let mut closed_nstat = 0_u8;
    if prof_active {
        if (prof.flags & PROF_HAS_COMPANION) != 0 {
            owned_mech |= MECH_COMPANION;
        }
        if (prof.flags & PROF_HAS_HEAL) != 0 {
            owned_mech |= MECH_HEAL;
        }
        if (prof.flags & PROF_HAS_CURSE) != 0 {
            owned_mech |= MECH_CURSE;
        }
        if (prof.flags & PROF_HAS_STATUS) != 0 {
            owned_mech |= MECH_STATUS;
        }
        if (prof.flags & PROF_HAS_WARD) != 0 {
            owned_mech |= MECH_WARD;
        }
        if (prof.flags & PROF_HAS_RESERVE) != 0 {
            owned_mech |= MECH_RESERVE;
        }
        if (prof.flags & PROF_CLOSED_BLOCK) != 0 {
            closed_nstat |= NSTAT_BLOCK;
        }
        if (prof.flags & PROF_CLOSED_EVADE) != 0 {
            closed_nstat |= NSTAT_EVADE;
        }
        if (prof.flags & PROF_CLOSED_CRIT) != 0 {
            closed_nstat |= NSTAT_CRIT;
        }
        if (prof.flags & PROF_CLOSED_WARD) != 0 {
            closed_nstat |= NSTAT_WARD;
        }
        if (prof.flags & PROF_CLOSED_HEAL) != 0 {
            closed_nstat |= NSTAT_HEAL;
        }
        if (prof.flags & PROF_CLOSED_ART_SPEED) != 0 {
            closed_nstat |= NSTAT_ART_SPEED;
        }
    }

    let mut gate_open = graph.gate_open(&root, &cfg.variant_meta, cfg.chaos_gate_purity);
    let mut area_scales = graph.area_scales(&root, &cfg.variant_meta, cfg.chaos_gate_purity);
    let mut push_seq = 0_u32;
    let mut pushes = 0_u32;
    let mut pops = 0_u32;
    let mut op_cap_exceeded = false;

    for &raw_id in &input.initial_open {
        if let Some(ix) = graph.to_dense(raw_id) {
            seen[ix.0 as usize] = true;
            if graph.nodes[ix.0 as usize].kind == NodeKind::Keystone {
                dyn_state.opened_keystones += 1;
            }
        }
    }

    let ctx = FilterCtx {
        cfg,
        prof,
        focus: &input.focus,
        prof_active,
        forbid_ks,
        limit_one_ks,
        boost_synergy_ks,
        multi_comp,
        has_build_arts,
        owned_mech,
        closed_nstat,
        realm_index: input.realm_index,
    };

    for &raw_id in &input.initial_open {
        if let Some(ix) = graph.to_dense(raw_id) {
            for &nb in graph.neighbors_dense(ix) {
                if seen[nb as usize] {
                    continue;
                }
                seen[nb as usize] = true;
                if is_node_blocked(
                    graph,
                    &meta_table[nb as usize],
                    nb as usize,
                    &ctx,
                    true,
                    &dyn_state,
                ) {
                    continue;
                }
                if (graph.nodes[nb as usize].flags & NODE_FLAG_GATED) != 0 && !gate_open {
                    parked.push(nb);
                } else {
                    let s = score_node(
                        graph,
                        &meta_table[nb as usize],
                        nb as usize,
                        &ctx,
                        &area_scales,
                        dyn_state.opened_keystones,
                        rng,
                    );
                    heap.push(HeapItem {
                        score: s,
                        seq: push_seq,
                        dense_id: nb,
                    });
                    push_seq = push_seq.wrapping_add(1);
                    pushes += 1;
                }
            }
        }
    }

    let mut points_left = input.tree_points;
    while points_left > 0
        && let Some(item) = heap.pop()
    {
        if op_cap > 0 && pops >= op_cap {
            op_cap_exceeded = true;
            break;
        }
        let best = item.dense_id as usize;
        if is_node_blocked(graph, &meta_table[best], best, &ctx, false, &dyn_state) {
            continue;
        }
        pops += 1;
        points_left -= 1;
        let nd = &graph.nodes[best];
        opened.push(nd.raw_id);
        if nd.kind == NodeKind::Keystone {
            dyn_state.opened_keystones += 1;
        }
        let had_grants = !nd.grants.is_empty();
        if had_grants {
            let has_vars = !root.variants.is_empty();
            for (el, w) in &nd.grants {
                let amt = w * cfg.road_purity;
                if let Some(cur) = root.road.get_mut(el) {
                    *cur += amt;
                } else {
                    root.road.insert(el.clone(), amt);
                }
                if let Some(cur) = road_delta.get_mut(el) {
                    *cur += amt;
                } else {
                    road_delta.insert(el.clone(), amt);
                }
                if has_vars {
                    root.recompute_derived(&cfg.variant_meta);
                }
            }
        }
        if let Some(cap_id) = nd.cap {
            grant_cap_local(
                cap_id,
                &mut dyn_state.held_caps_mask,
                &mut dyn_state.held_caps_high,
                true,
                &mut dyn_state.new_caps,
            );
        }
        let flipped_gate = !gate_open
            && had_grants
            && graph.gate_open(&root, &cfg.variant_meta, cfg.chaos_gate_purity);
        if flipped_gate {
            gate_open = true;
        }
        if had_grants || flipped_gate {
            area_scales = graph.area_scales(&root, &cfg.variant_meta, cfg.chaos_gate_purity);
        }
        if flipped_gate {
            let repark = std::mem::take(&mut parked);
            for pid in repark {
                if is_node_blocked(
                    graph,
                    &meta_table[pid as usize],
                    pid as usize,
                    &ctx,
                    false,
                    &dyn_state,
                ) {
                    continue;
                }
                let s = score_node(
                    graph,
                    &meta_table[pid as usize],
                    pid as usize,
                    &ctx,
                    &area_scales,
                    dyn_state.opened_keystones,
                    rng,
                );
                heap.push(HeapItem {
                    score: s,
                    seq: push_seq,
                    dense_id: pid,
                });
                push_seq = push_seq.wrapping_add(1);
                pushes += 1;
            }
        }
        for &nb in graph.neighbors_dense(NodeIx(best as u32)) {
            if seen[nb as usize] {
                continue;
            }
            seen[nb as usize] = true;
            if is_node_blocked(
                graph,
                &meta_table[nb as usize],
                nb as usize,
                &ctx,
                true,
                &dyn_state,
            ) {
                continue;
            }
            if (graph.nodes[nb as usize].flags & NODE_FLAG_GATED) != 0 && !gate_open {
                parked.push(nb);
            } else {
                let s = score_node(
                    graph,
                    &meta_table[nb as usize],
                    nb as usize,
                    &ctx,
                    &area_scales,
                    dyn_state.opened_keystones,
                    rng,
                );
                heap.push(HeapItem {
                    score: s,
                    seq: push_seq,
                    dense_id: nb,
                });
                push_seq = push_seq.wrapping_add(1);
                pushes += 1;
            }
        }
    }

    let mut road_final = OrdMap::new();
    for key in road_delta.keys() {
        if let Some(&v) = root.road.get(key) {
            road_final.insert(key.clone(), v);
        }
    }

    AllocPlan {
        opened,
        road_grants: road_delta,
        road_final,
        new_caps: dyn_state.new_caps,
        pushes,
        pops,
        op_cap_exceeded,
    }
}

/// **Deprecated legacy wrapper** forwarding to [`allocate_npc_masteries_scored`] with a
/// seed-derived tie-break `person_id` and default archetype/focus context.
/// Prefer [`allocate_npc_masteries_scored`] directly when full [`NpcMasteryContext`] is available.
#[must_use]
pub fn allocate_npc_masteries(
    graph: &DaoDoGraph,
    mastery_idx: &MasteryIndex,
    gd: &GameData,
    open_ids: &[u32],
    realm_index: u32,
    rng: &mut GodotPcg32,
) -> OrdMap<u32, String> {
    let seed_id = format!("rng:{:016x}", rng.state());
    let ctx = NpcMasteryContext {
        person_id: &seed_id,
        ..NpcMasteryContext::default()
    };
    allocate_npc_masteries_scored(graph, mastery_idx, gd, open_ids, realm_index, &ctx)
}
