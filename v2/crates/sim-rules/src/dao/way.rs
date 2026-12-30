//! 301-Way constellation graph catalog (44,599 nodes / 60,251 edges).
//!
//! Handles CSR graph traversal, capstone/node allocation, dynamic 301-Way build-affinity
//! glimpse draws (1 Sect Signature + 2 Build Affinity slots using [`GodotPcg32`]),
//! shared point pool conservation, 5th-Way unlock (*The Avatar Walks*),
//! *Every Move Was Planned*, *Innate Understanding*, and `way_respec_mult = 2`.

use std::collections::VecDeque;

use sim_core::{OrdMap, SimError, SimResult};
use sim_data::{DaoNodeDef, DaoWayDef, DataVal, GameData, ScopedModDef};

use crate::dao::tree::respec_unit_cost_lt;
use crate::dao::way_exclusions::{is_shared_minor, names_rival, rival_error};
pub use crate::dao::way_exclusions::{rival_conflict, shared_minor_holder};
pub use crate::dao::way_glimpse::{
    BuildSignals, GlimpseDrawParams, ManualAffinity, can_glimpse, glimpse_offers,
    glimpse_offers_with_manuals, glimpse_slot_key, meets_requirement, meets_requirement_with_techs,
};
use crate::dao::way_tables::{
    AVATAR_CAPSTONE_EFFECT, AVATAR_MAX_WAYS, AVATAR_STAT_SCALE, AVATAR_WAY_ID, BASE_MAX_WAYS,
    DEFAULT_WAY_RESPEC_MULT, TWO_GUARDS_EFFECT,
};
use crate::dao::{RESPEC_PILL_ID, RootState, ScaledMod};

/// Expected canonical number of Dao Ways.
pub const CANONICAL_WAY_COUNT: usize = 301;
/// Expected canonical total nodes across all 301 Ways.
pub const CANONICAL_WAY_NODE_COUNT: usize = 44_599;
/// Expected canonical total undirected edges across all 301 Ways.
pub const CANONICAL_WAY_EDGE_COUNT: usize = 60_251;

/// Precomputed CSR graph and affinity metadata for one Dao Way.
#[derive(Debug, Clone)]
pub struct WayGraph {
    /// Canonical Way slug ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Way category (`"arms"`, `"arts"`, `"element"`, etc.).
    pub category: String,
    /// Free start node local ID.
    pub start_id: u32,
    /// Undirected edge pair count from `dao.json`.
    pub edge_count: usize,
    /// Decoded nodes indexed by dense local ID.
    pub nodes: Vec<DaoNodeDef>,
    /// Effect base name granted by each node (`None` for nodes that only carry a display gloss).
    pub node_effects: Vec<Option<String>>,
    /// Decoded `mods_pack` rows referenced by `DaoNodeDef::mod_row`.
    pub mod_rows: Vec<Vec<ScopedModDef>>,
    /// CSR adjacency offsets (`len == nodes.len() + 1`).
    pub adj_off: Vec<u32>,
    /// CSR adjacency neighbor node indices.
    pub adj_dst: Vec<u32>,
    /// Theme stats emphasized by this Way.
    pub theme_stats: Vec<String>,
    /// Distinct modifier scopes present in this Way (for dynamic affinity scoring).
    pub scopes: Vec<String>,
    /// Spiritual root requirement to glimpse this Way (`req`; an empty map means none).
    pub req: DataVal,
    /// Deduplicated element/variant slugs named in `req.{elements, elements_any, variants, variant}`.
    pub req_elems: Vec<String>,
}

impl WayGraph {
    /// Builds a CSR graph from a [`DaoWayDef`].
    #[must_use]
    pub fn from_def(def: &DaoWayDef) -> Self {
        let n = def.nodes.len();
        let mut adj_lists: Vec<Vec<u32>> = vec![Vec::new(); n];
        for e in &def.edges {
            let a = e.from as usize;
            let b = e.to as usize;
            if a < n && b < n && a != b {
                if !adj_lists[a].contains(&e.to) {
                    adj_lists[a].push(e.to);
                }
                if !adj_lists[b].contains(&e.from) {
                    adj_lists[b].push(e.from);
                }
            }
        }
        let mut adj_off = Vec::with_capacity(n + 1);
        let mut adj_dst = Vec::with_capacity(def.edges.len() * 2);
        for list in adj_lists {
            adj_off.push(adj_dst.len() as u32);
            adj_dst.extend(list);
        }
        adj_off.push(adj_dst.len() as u32);

        let node_effects: Vec<Option<String>> = def
            .nodes
            .iter()
            .map(|nd| nd.effect.clone().filter(|e| !e.is_empty()))
            .collect();

        let mut scopes = Vec::new();
        for row in &def.mods {
            for m in row {
                for sc in &m.scope {
                    let s = sc.trim();
                    if !s.is_empty() && !scopes.iter().any(|existing: &String| existing == s) {
                        scopes.push(s.to_owned());
                    }
                }
            }
        }
        scopes.sort();

        let mut req_elems = Vec::new();
        let mut push_req_el = |s: &str| {
            let trimmed = s.trim();
            if !trimmed.is_empty()
                && !req_elems
                    .iter()
                    .any(|existing: &String| existing == trimmed)
            {
                req_elems.push(trimmed.to_owned());
            }
        };
        for key in ["elements", "elements_any", "variants", "variant"] {
            match def.req.get(key) {
                Some(DataVal::Map(m)) => {
                    for el in m.keys() {
                        push_req_el(el);
                    }
                }
                Some(DataVal::List(list)) => {
                    for v in list {
                        if let Some(el) = v.as_str() {
                            push_req_el(el);
                        }
                    }
                }
                _ => {}
            }
        }
        req_elems.sort();

        Self {
            id: def.id.clone(),
            name: def.name.clone(),
            category: def.category.clone(),
            start_id: def.start_id,
            edge_count: def.edges.len(),
            nodes: def.nodes.clone(),
            node_effects,
            mod_rows: def.mods.clone(),
            adj_off,
            adj_dst,
            theme_stats: def.theme_stats.clone(),
            scopes,
            req: def.req.clone(),
            req_elems,
        }
    }

    /// Returns adjacent local node IDs for `node_id`.
    #[must_use]
    pub fn neighbors(&self, node_id: u32) -> &[u32] {
        let i = node_id as usize;
        match (self.adj_off.get(i), self.adj_off.get(i + 1)) {
            (Some(&lo), Some(&hi)) if hi >= lo => &self.adj_dst[lo as usize..hi as usize],
            _ => &[],
        }
    }

    /// Returns the extracted base effect name for `node_id`, if any.
    #[must_use]
    pub fn effect_of(&self, node_id: u32) -> Option<&str> {
        self.node_effects
            .get(node_id as usize)
            .and_then(Option::as_deref)
    }

    /// Player-facing node name, or `#<id>` for unlabeled nodes.
    #[must_use]
    pub fn node_name(&self, node_id: u32) -> String {
        self.nodes
            .get(node_id as usize)
            .map(|n| n.label.as_str())
            .filter(|l| !l.is_empty())
            .map_or_else(|| format!("#{node_id}"), str::to_owned)
    }

    /// Returns decoded modifiers attached to `node_id`.
    #[must_use]
    pub fn mods_of(&self, node_id: u32) -> &[ScopedModDef] {
        self.nodes
            .get(node_id as usize)
            .and_then(|nd| nd.mod_row)
            .and_then(|row| self.mod_rows.get(row as usize))
            .map_or(&[], Vec::as_slice)
    }

    /// Computes a deterministic BFS shortest path from `from_id` to `to_id` (inclusive).
    #[must_use]
    pub fn shortest_path(&self, from_id: u32, to_id: u32) -> Vec<u32> {
        let n = self.nodes.len();
        if from_id as usize >= n || to_id as usize >= n {
            return Vec::new();
        }
        if from_id == to_id {
            return vec![from_id];
        }
        let mut parent = vec![u32::MAX; n];
        parent[from_id as usize] = from_id;
        let mut q = VecDeque::new();
        q.push_back(from_id);
        let mut found = false;
        while let Some(u) = q.pop_front() {
            for &v in self.neighbors(u) {
                if parent[v as usize] == u32::MAX {
                    parent[v as usize] = u;
                    if v == to_id {
                        found = true;
                        break;
                    }
                    q.push_back(v);
                }
            }
            if found {
                break;
            }
        }
        if !found {
            return Vec::new();
        }
        let mut rev = Vec::new();
        let mut cur = to_id;
        loop {
            rev.push(cur);
            if cur == from_id {
                break;
            }
            cur = parent[cur as usize];
        }
        rev.reverse();
        rev
    }

    /// Computes BFS distances from `start_id` to every capstone node (`kind == "K"`).
    #[must_use]
    pub fn capstone_depths(&self) -> OrdMap<u32, i32> {
        let n = self.nodes.len();
        let mut out = OrdMap::new();
        if self.start_id as usize >= n {
            return out;
        }
        let mut dist = vec![-1_i32; n];
        dist[self.start_id as usize] = 0;
        let mut q = VecDeque::new();
        q.push_back(self.start_id);
        while let Some(u) = q.pop_front() {
            let next_d = dist[u as usize] + 1;
            for &v in self.neighbors(u) {
                if dist[v as usize] < 0 {
                    dist[v as usize] = next_d;
                    q.push_back(v);
                }
            }
        }
        for (i, nd) in self.nodes.iter().enumerate() {
            if nd.kind == "K" {
                out.insert(nd.local_id, dist[i]);
            }
        }
        out
    }
}

/// Complete catalog of all 301 Dao Ways indexed for O(1) lookup.
#[derive(Debug, Clone)]
pub struct DaoWayCatalog {
    /// Sorted canonical Way IDs.
    pub way_ids: Vec<String>,
    /// Way ID -> precomputed [`WayGraph`].
    pub ways: OrdMap<String, WayGraph>,
    /// Total node count across all Ways.
    pub total_nodes: usize,
    /// Total undirected edge count across all Ways.
    pub total_edges: usize,
    /// Data-driven `closes.life_rules.max_ways` caps keyed by effect name (`RC-W6AR1-10`).
    pub close_max_ways: OrdMap<String, usize>,
    /// Data-driven `closes.life_rules.dao_stat_scale` multipliers keyed by effect name (`RC-W6AR1-10`).
    pub close_dao_stat_scale: OrdMap<String, f64>,
}

impl DaoWayCatalog {
    /// Builds the CSR catalog from [`GameData::dao_ways`] and verifies canonical 301-Way counts.
    pub fn from_game_data(gd: &GameData) -> SimResult<Self> {
        let cat = Self::from_game_data_unchecked(gd);
        cat.verify_canonical_counts()?;
        Ok(cat)
    }

    /// Builds the CSR catalog from [`GameData::dao_ways`] without asserting canonical counts (for synthetic tests).
    #[must_use]
    pub fn from_game_data_unchecked(gd: &GameData) -> Self {
        let mut ways = OrdMap::new();
        let mut way_ids = Vec::with_capacity(gd.dao_ways.len());
        let mut total_nodes = 0_usize;
        let mut total_edges = 0_usize;
        for (_, wid, def) in gd.dao_ways.iter() {
            let graph = WayGraph::from_def(def);
            total_nodes += graph.nodes.len();
            total_edges += graph.edge_count;
            way_ids.push(wid.to_owned());
            ways.insert(wid.to_owned(), graph);
        }
        way_ids.sort();
        let (close_max_ways, close_dao_stat_scale) =
            super::way_closes::parse_catalog_close_rules(gd);

        Self {
            way_ids,
            ways,
            total_nodes,
            total_edges,
            close_max_ways,
            close_dao_stat_scale,
        }
    }

    /// Asserts `301` Ways, `44,599` nodes, and `60,251` edges.
    pub fn verify_canonical_counts(&self) -> SimResult<()> {
        if self.ways.len() != CANONICAL_WAY_COUNT
            || self.total_nodes != CANONICAL_WAY_NODE_COUNT
            || self.total_edges != CANONICAL_WAY_EDGE_COUNT
        {
            return Err(SimError::Invariant {
                reason: format!(
                    "dao.json count mismatch: ways={} nodes={} edges={}",
                    self.ways.len(),
                    self.total_nodes,
                    self.total_edges
                ),
            });
        }
        Ok(())
    }

    /// Looks up one Way graph by ID.
    #[must_use]
    pub fn way(&self, way_id: &str) -> Option<&WayGraph> {
        self.ways.get(&way_id.to_owned())
    }

    /// Shortest BFS path inside `way_id`.
    #[must_use]
    pub fn shortest_path(&self, way_id: &str, from_id: u32, to_id: u32) -> Vec<u32> {
        self.way(way_id)
            .map_or_else(Vec::new, |w| w.shortest_path(from_id, to_id))
    }

    /// Capstone BFS depths inside `way_id`.
    #[must_use]
    pub fn capstone_depths(&self, way_id: &str) -> OrdMap<u32, i32> {
        self.way(way_id)
            .map_or_else(OrdMap::new, WayGraph::capstone_depths)
    }
}

/// Character Way progression snapshot (decoupled from `sim-state`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct WayCharState {
    /// Person identifier for deterministic keyed RNG streams.
    pub id: String,
    /// Current cultivation realm index (`0..=4`).
    pub realm_index: u32,
    /// Current sect key (empty for rogue/clan cultivators).
    pub sect_key: String,
    /// Unlocked Way IDs.
    pub ways_unlocked: Vec<String>,
    /// Way ID -> open local node IDs.
    pub way_nodes_open: OrdMap<String, Vec<u32>>,
    /// Glimpse slot keys already consumed (`"1"`, `"2"`, `"avatar"`, ...).
    pub way_glimpses_used: OrdMap<String, bool>,
    /// Bound 5th Way ID granted by *The Avatar Walks* (scaled by `0.5`).
    pub avatar_way_id: Option<String>,
    /// Remaining unspent shared Dao Do points.
    pub tree_points: u32,
    /// Spiritual root state (for Slot-2 root/manual affinity fallback).
    pub root: RootState,
}

/// Pure result of validating a within-Way leaf node respec.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WayRespecPlan {
    /// Target Way ID.
    pub way_id: String,
    /// Target local node ID.
    pub node_id: u32,
    /// Shared points refunded (`dao_node_cost`, default `2`).
    pub refunded_points: u32,
    /// Linh Thach fee (`respec_unit_cost_lt * way_respec_mult`).
    pub cost_lt: i64,
    /// Accepted respec pill ID (`"tay_mach_dan"`).
    pub pill_id: &'static str,
}

/// Pure result of validating allocating an ordered sequence of nodes in one Way.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WayAllocPlan {
    /// Target Way ID.
    pub way_id: String,
    /// Validated node IDs to open in order.
    pub node_ids: Vec<u32>,
    /// Total shared points debited (`node_ids.len() * dao_node_cost`).
    pub point_cost: u32,
    /// Capstone node IDs included in this plan.
    pub capstones_bought: Vec<u32>,
}

/// Flat shared-point cost per Way node (`dao_node_cost`, default `2`).
#[must_use]
pub fn node_cost(gd: &GameData) -> u32 {
    if gd.dao_constants.dao_node_cost > 0 {
        gd.dao_constants.dao_node_cost
    } else {
        2
    }
}

/// Multiplier applied to Dao Do node respec cost for within-Way respec (`way_respec_mult`, default `2`).
#[must_use]
pub fn way_respec_mult(gd: &GameData) -> u32 {
    let m = gd.dao_do_side_trees.way_respec_mult;
    if m > 0 { m } else { DEFAULT_WAY_RESPEC_MULT }
}

/// Linh Thach cost to unallocate one within-Way leaf node (`way_respec_mult * dao_do_unit`).
#[must_use]
pub fn respec_cost_lt(realm_index: u32, gd: &GameData) -> i64 {
    respec_unit_cost_lt(realm_index, Some(gd)) * i64::from(way_respec_mult(gd))
}

/// Total shared points spent inside one Way (excludes free `start_id`).
#[must_use]
pub fn points_spent_in(
    catalog: &DaoWayCatalog,
    state: &WayCharState,
    gd: &GameData,
    way_id: &str,
) -> u32 {
    let Some(open) = state.way_nodes_open.get(&way_id.to_owned()) else {
        return 0;
    };
    let start_id = catalog.way(way_id).map_or(0, |w| w.start_id);
    let mut seen: Vec<u32> = Vec::new();
    for &nid in open {
        if nid != start_id && !seen.contains(&nid) {
            seen.push(nid);
        }
    }
    (seen.len() as u32).saturating_mul(node_cost(gd))
}

/// Total shared points spent across all Ways (for shared pool conservation).
#[must_use]
pub fn points_spent_total(catalog: &DaoWayCatalog, state: &WayCharState, gd: &GameData) -> u32 {
    state
        .way_nodes_open
        .keys()
        .map(|wid| points_spent_in(catalog, state, gd, wid))
        .sum()
}

/// Returns deduplicated sorted effect names held across all open Way nodes.
#[must_use]
pub fn held_effects(catalog: &DaoWayCatalog, state: &WayCharState) -> Vec<String> {
    let mut out = Vec::new();
    for (wid, open) in state.way_nodes_open.iter() {
        let Some(w) = catalog.way(wid) else {
            continue;
        };
        for &nid in open {
            if let Some(eff) = w.effect_of(nid)
                && !out.iter().any(|existing: &String| existing == eff)
            {
                out.push(eff.to_owned());
            }
        }
    }
    out.sort();
    out
}

/// Returns `true` iff *The Avatar Walks* capstone is open in `phan_than`.
#[must_use]
pub fn has_avatar_fifth_dao(catalog: &DaoWayCatalog, state: &WayCharState) -> bool {
    if !state.ways_unlocked.iter().any(|w| w == AVATAR_WAY_ID) {
        return false;
    }
    let Some(w) = catalog.way(AVATAR_WAY_ID) else {
        return false;
    };
    let Some(open) = state.way_nodes_open.get(&AVATAR_WAY_ID.to_owned()) else {
        return false;
    };
    open.iter()
        .any(|&nid| w.effect_of(nid) == Some(AVATAR_CAPSTONE_EFFECT))
}

/// Maximum number of unlocked Ways (`2` with *Return to Simplicity*, `5` with *The Avatar Walks*, else `4`).
#[must_use]
pub fn max_ways(catalog: &DaoWayCatalog, state: &WayCharState) -> usize {
    let base = if has_avatar_fifth_dao(catalog, state) {
        AVATAR_MAX_WAYS
    } else {
        BASE_MAX_WAYS
    };
    held_effects(catalog, state)
        .iter()
        .filter_map(|e| catalog.close_max_ways.get(e).copied())
        .fold(base, usize::min)
}

/// Stat-line multiplier for `way_id` (`0.5` for the Avatar's 5th Way, else `1.0`).
#[must_use]
pub fn way_stat_scale(state: &WayCharState, way_id: &str) -> f64 {
    if state.avatar_way_id.as_deref() == Some(way_id) {
        AVATAR_STAT_SCALE
    } else {
        1.0
    }
}

/// Maximum guard conditions allowed per art/talisman (`2` with *Every Move Was Planned*, else `1`).
#[must_use]
pub fn max_guards_per_art(catalog: &DaoWayCatalog, state: &WayCharState) -> u32 {
    if held_effects(catalog, state)
        .iter()
        .any(|e| e == TWO_GUARDS_EFFECT)
    {
        2
    } else {
        1
    }
}

/// Validates whether `node_ids` may be opened sequentially inside unlocked `way_id`.
///
/// Enforces capstone rival exclusion (`rival_locked`) and refuses a modifier-less node whose shared
/// minor Effect another Way already grants (`duplicate_shared_minor`, AC-DAO-23).
pub fn can_open(
    catalog: &DaoWayCatalog,
    state: &WayCharState,
    gd: &GameData,
    way_id: &str,
    node_ids: &[u32],
) -> Result<WayAllocPlan, (&'static str, String)> {
    if node_ids.is_empty() {
        return Err(("empty_plan", "No Way nodes specified.".to_owned()));
    }
    if !state.ways_unlocked.iter().any(|w| w == way_id) {
        return Err((
            "not_glimpsed",
            format!("Way '{way_id}' has not been glimpsed."),
        ));
    }
    let Some(w) = catalog.way(way_id) else {
        return Err(("unknown_way", format!("Unknown Way '{way_id}'.")));
    };
    let mut sim_open = open_set_with_start(state, way_id, w.start_id);
    let mut capstones_bought = Vec::new();
    for &nid in node_ids {
        let Some(nd) = w.nodes.get(nid as usize) else {
            return Err((
                "unknown_node",
                format!("Unknown node #{nid} in {}.", w.name),
            ));
        };
        if sim_open.contains(&nid) {
            return Err((
                "already_open",
                format!("Node #{nid} is already open in {}.", w.name),
            ));
        }
        if !w.neighbors(nid).iter().any(|nb| sim_open.contains(nb)) {
            return Err((
                "not_adjacent",
                format!("Node #{nid} is not adjacent to an open node in {}.", w.name),
            ));
        }
        if nd.kind == "K" {
            let in_plan = capstones_bought.iter().find(|&&held| {
                w.nodes
                    .get(held as usize)
                    .is_some_and(|h| names_rival(nd, way_id, h) || names_rival(h, way_id, nd))
            });
            let conflict = rival_conflict(catalog, state, way_id, nid)
                .or_else(|| in_plan.map(|&held| (way_id.to_owned(), held)));
            if let Some(rival) = conflict {
                return Err(rival_error(catalog, w, nid, &rival));
            }
            capstones_bought.push(nid);
        }
        if is_shared_minor(nd)
            && w.mods_of(nid).is_empty()
            && let Some(eff) = nd.effect.as_deref()
            && let Some((held_way, _)) = shared_minor_holder(catalog, state, eff)
            && held_way != way_id
        {
            let held_name = catalog.way(&held_way).map_or("", |h| h.name.as_str());
            return Err((
                "duplicate_shared_minor",
                format!(
                    "Shared minor Effect '{eff}' is already held through {held_name} ({held_way})."
                ),
            ));
        }
        sim_open.push(nid);
    }
    let point_cost = (node_ids.len() as u32).saturating_mul(node_cost(gd));
    if point_cost > state.tree_points {
        return Err((
            "insufficient_points",
            format!(
                "Way plan costs {point_cost} points; only {} available.",
                state.tree_points
            ),
        ));
    }
    Ok(WayAllocPlan {
        way_id: way_id.to_owned(),
        node_ids: node_ids.to_vec(),
        point_cost,
        capstones_bought,
    })
}

/// Validates unallocating one connectivity-safe leaf node inside `way_id` at `way_respec_mult = 2`.
pub fn preview_respec(
    catalog: &DaoWayCatalog,
    state: &WayCharState,
    gd: &GameData,
    way_id: &str,
    node_id: u32,
) -> Result<WayRespecPlan, (&'static str, String)> {
    if !state.ways_unlocked.iter().any(|w| w == way_id) {
        return Err((
            "not_glimpsed",
            format!("Way '{way_id}' has not been glimpsed."),
        ));
    }
    let Some(w) = catalog.way(way_id) else {
        return Err(("unknown_way", format!("Unknown Way '{way_id}'.")));
    };
    if node_id as usize >= w.nodes.len() {
        return Err((
            "unknown_node",
            format!("Unknown node #{node_id} in {}.", w.name),
        ));
    }
    if node_id == w.start_id {
        return Err((
            "root_node",
            "The Way's starting node cannot be unallocated; chosen Way slots remain permanent."
                .to_owned(),
        ));
    }
    let open_set = open_set_with_start(state, way_id, w.start_id);
    if !open_set.contains(&node_id) {
        return Err((
            "not_allocated",
            format!("Node #{node_id} is not allocated in {}.", w.name),
        ));
    }
    if way_id == AVATAR_WAY_ID
        && w.effect_of(node_id) == Some(AVATAR_CAPSTONE_EFFECT)
        && (state.avatar_way_id.is_some() || state.ways_unlocked.len() > BASE_MAX_WAYS)
    {
        return Err((
            "avatar_fifth_way_bound",
            "Cannot unallocate The Avatar Walks after binding a 5th Dao slot.".to_owned(),
        ));
    }
    let remain: Vec<u32> = open_set.into_iter().filter(|&id| id != node_id).collect();
    if remain.contains(&w.start_id) {
        let mut visited = vec![w.start_id];
        let mut q = VecDeque::new();
        q.push_back(w.start_id);
        while let Some(cur) = q.pop_front() {
            for &nb in w.neighbors(cur) {
                if remain.contains(&nb) && !visited.contains(&nb) {
                    visited.push(nb);
                    q.push_back(nb);
                }
            }
        }
        if visited.len() < remain.len() {
            return Err((
                "would_disconnect",
                format!(
                    "Unallocating #{node_id} would disconnect {} downstream Way node(s).",
                    remain.len() - visited.len()
                ),
            ));
        }
    }
    Ok(WayRespecPlan {
        way_id: way_id.to_owned(),
        node_id,
        refunded_points: node_cost(gd),
        cost_lt: respec_cost_lt(state.realm_index, gd),
        pill_id: RESPEC_PILL_ID,
    })
}

/// Collects all active stat modifiers across open Way nodes, applying `0.5` scale to `avatar_way_id`
/// and `0.85` global Dao stat scale when *The Hidden Dragon* is held (`T-007`).
#[must_use]
pub fn add_mods(catalog: &DaoWayCatalog, state: &WayCharState) -> Vec<ScaledMod> {
    let mut out = Vec::new();
    let global_scale = held_effects(catalog, state)
        .iter()
        .filter_map(|e| catalog.close_dao_stat_scale.get(e).copied())
        .fold(1.0_f64, f64::min);
    let mut wids: Vec<String> = state.way_nodes_open.keys().cloned().collect();
    wids.sort();
    for wid in wids {
        let Some(w) = catalog.way(&wid) else {
            continue;
        };
        let Some(open) = state.way_nodes_open.get(&wid) else {
            continue;
        };
        let scale = way_stat_scale(state, &wid) * global_scale;
        for &nid in open {
            let label = w.nodes.get(nid as usize).map_or("?", |n| n.label.as_str());
            let src = if label.is_empty() {
                format!("The Way: {} — #{nid}", w.name)
            } else {
                format!("The Way: {} — {label}", w.name)
            };
            for m in w.mods_of(nid) {
                let val = m.value * scale;
                if !m.stat.is_empty() && val != 0.0 {
                    out.push(ScaledMod {
                        source: src.clone(),
                        stat: m.stat.clone(),
                        value: val,
                        scope: m.scope.clone(),
                    });
                }
            }
        }
    }
    out
}

fn open_set_with_start(state: &WayCharState, way_id: &str, start_id: u32) -> Vec<u32> {
    let mut out = vec![start_id];
    if let Some(list) = state.way_nodes_open.get(&way_id.to_owned()) {
        for &nid in list {
            if !out.contains(&nid) {
                out.push(nid);
            }
        }
    }
    out
}
