//! Dao Do v5 constellation graph (8,066 nodes / 8,933 edges / 70 effects / 25 caps / 751 grants).
//!
//! Uses a fixed 1,016-byte bitset (`DaoDoBitset([u64; 127])`) over dense internal [`NodeIx`]
//! indices while keeping all public and serialized APIs keyed strictly by raw node IDs.

use sim_core::{OrdMap, SimError, SimResult};
use sim_data::{DaoDoMapDef, DaoDoNodeDef, GameData, ScopedModDef};

pub use crate::dao::tree_ops::{
    AllocateRequest, RespecRequest, respec_unit_cost_lt, subtree_respec_cost_lt,
    subtree_respec_knee, subtree_respec_pill_cost,
};
use crate::dao::{
    CAP_CONCEALED_BREATH, CHAOS_ELEMENT, EFFECT_SUN_NEVER_SETS, RootState, ScaledMod, VariantMeta,
    base_effect_name,
};

/// Expected canonical v5 map node count.
pub const V5_NODE_COUNT: usize = 8_066;
/// Expected canonical v5 map undirected edge count.
pub const V5_EDGE_COUNT: usize = 8_933;
/// Expected canonical v5 map combat/rule effect node count.
pub const V5_EFFECT_COUNT: usize = 70;
/// Expected canonical v5 map capability node count.
pub const V5_CAP_COUNT: usize = 25;
/// Expected canonical v5 map road purity grant node count.
pub const V5_GRANT_COUNT: usize = 751;
/// Canonical v5 `map_sha256` anchor from `assets/data/dao_do_map.json`.
pub const V5_MAP_SHA256: &str = "3a0e49a43d16042d21ac876b6b0e3f244f138f59a21fbc4b1321c07031c7aec6";

/// Bit flag marking a Chaos-gated node.
pub const NODE_FLAG_GATED: u8 = 1 << 0;
/// Bit flag marking a node that grants a capability.
pub const NODE_FLAG_HAS_CAP: u8 = 1 << 1;

/// Number of `u64` words in [`DaoDoBitset`] (`127 * 64 = 8,128 >= 8,066`).
pub const BITSET_WORDS: usize = 127;

/// Dense internal graph index (`0..node_count`). Never serialize directly; serialize raw node IDs.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct NodeIx(pub u32);

/// Fixed 1,016-byte bitset indexed by dense [`NodeIx`].
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct DaoDoBitset([u64; BITSET_WORDS]);

impl Default for DaoDoBitset {
    fn default() -> Self {
        Self([0; BITSET_WORDS])
    }
}

impl DaoDoBitset {
    /// Creates an empty bitset.
    #[must_use]
    pub const fn new() -> Self {
        Self([0; BITSET_WORDS])
    }

    /// Inserts dense index `idx`; returns `false` if out of range.
    pub fn set(&mut self, idx: NodeIx) -> bool {
        let word = (idx.0 as usize) / 64;
        let bit = idx.0 % 64;
        if let Some(slot) = self.0.get_mut(word) {
            *slot |= 1_u64 << bit;
            true
        } else {
            false
        }
    }

    /// Clears dense index `idx`.
    pub fn clear(&mut self, idx: NodeIx) {
        let word = (idx.0 as usize) / 64;
        let bit = idx.0 % 64;
        if let Some(slot) = self.0.get_mut(word) {
            *slot &= !(1_u64 << bit);
        }
    }

    /// Returns `true` iff dense index `idx` is set.
    #[must_use]
    pub fn contains(&self, idx: NodeIx) -> bool {
        let word = (idx.0 as usize) / 64;
        let bit = idx.0 % 64;
        self.0
            .get(word)
            .is_some_and(|slot| (*slot & (1_u64 << bit)) != 0)
    }

    /// Number of set bits.
    #[must_use]
    pub fn count(&self) -> usize {
        self.0.iter().map(|w| w.count_ones() as usize).sum()
    }

    /// Builds a bitset from raw node IDs using `graph`'s raw-to-dense lookup.
    #[must_use]
    pub fn from_raw_ids(graph: &DaoDoGraph, raw_ids: &[u32]) -> Self {
        let mut bs = Self::new();
        for &raw in raw_ids {
            if let Some(ix) = graph.to_dense(raw) {
                let _ = bs.set(ix);
            }
        }
        bs
    }

    /// Exports set bits as ascending raw node IDs (safe for serialization).
    #[must_use]
    pub fn to_raw_ids(&self, graph: &DaoDoGraph) -> Vec<u32> {
        let mut out = Vec::with_capacity(self.count());
        for (wi, &word) in self.0.iter().enumerate() {
            let mut rem = word;
            while rem != 0 {
                let tz = rem.trailing_zeros();
                let dense = wi * 64 + tz as usize;
                if let Some(&raw) = graph.dense_to_raw.get(dense) {
                    out.push(raw);
                }
                rem &= rem - 1;
            }
        }
        out.sort();
        out
    }
}

/// Area scaling classification matching `dao_do_tree.gd`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AreaKind {
    /// Exact `1.0` multiplier (starts, roads, keystones, hub).
    Exact,
    /// Base element land (`el:<elem>`).
    Element,
    /// Variant land (`var:<variant>`).
    Variant,
    /// Border land between two base elements (`border:<e0>:<e1>`).
    Border,
    /// Chaos land (`chaos`).
    Chaos,
}

/// Parsed area definition shared by nodes in the same land.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AreaDef {
    /// Original area string key (e.g. `"el:hoa"`).
    pub key: String,
    /// Scaling rule kind.
    pub kind: AreaKind,
    /// Primary element/variant slug (empty for `Exact` / `Chaos`).
    pub id0: String,
    /// Secondary element slug (populated for `Border`).
    pub id1: String,
}

/// Canonical node kind inside `dao_do_map.json`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NodeKind {
    /// Starting Dao Source node.
    Start,
    /// Connecting road node (often carries purity grants).
    Road,
    /// Minor Dao mark.
    Small,
    /// Notable cluster node (unlocks Cluster Mastery).
    Notable,
    /// Keystone node.
    Keystone,
    /// Forward-compatible custom kind.
    Other,
}

impl NodeKind {
    /// Parses a kind string from `dao_do_map.json`.
    #[must_use]
    pub fn parse(raw: &str) -> Self {
        match raw {
            "start" => Self::Start,
            "road" => Self::Road,
            "small" => Self::Small,
            "notable" => Self::Notable,
            "keystone" => Self::Keystone,
            _ => Self::Other,
        }
    }
}

/// Dense immutable node metadata stored in [`DaoDoGraph`].
#[derive(Debug, Clone, PartialEq)]
pub struct GraphNode {
    /// Raw node ID from `dao_do_map.json`.
    pub raw_id: u32,
    /// Display name.
    pub name: String,
    /// Parsed node kind.
    pub kind: NodeKind,
    /// Raw kind string.
    pub kind_str: String,
    /// Index into `DaoDoGraph::areas`.
    pub area_idx: u16,
    /// Flags (`NODE_FLAG_GATED`, `NODE_FLAG_HAS_CAP`).
    pub flags: u8,
    /// Optional owning cluster ID.
    pub cluster: Option<u32>,
    /// Optional capability ID (`> 0` when granting a capability).
    pub cap: Option<u32>,
    /// Optional combat/rule effect name.
    pub effect: Option<String>,
    /// Optional trade-off / closure description (`DaoDoNodeDef::closes: Option<String>`).
    pub closes: Option<String>,
    /// Pre-summed `w` across all modifiers on this node.
    pub mod_w: f64,
    /// Scoped and plain modifiers authored on this node.
    pub mods: Vec<ScopedModDef>,
    /// Road purity grant entries (`(element_id, weight)`).
    pub grants: Vec<(String, f64)>,
}

/// Immutable CSR graph built once from `GameData::dao_do_map`.
#[derive(Debug, Clone)]
pub struct DaoDoGraph {
    /// Baseline tag (expected `"v5"`).
    pub baseline: String,
    /// Verified `map_sha256`.
    pub map_sha256: String,
    /// Undirected edge count declared by `dao_do_map.json`.
    pub edge_count: usize,
    /// Start element/variant -> raw node ID.
    pub starts: OrdMap<String, u32>,
    /// Raw start node ID -> element/variant.
    pub start_of: OrdMap<u32, String>,
    /// Dense index -> raw node ID.
    pub dense_to_raw: Vec<u32>,
    /// Raw node ID -> dense index (when contiguous/bounded <= 65,536).
    pub(crate) raw_to_dense_flat: Vec<i32>,
    /// Fallback map when raw IDs exceed 65,536.
    pub(crate) raw_to_dense_map: OrdMap<u32, u32>,
    pub(crate) use_dense_id: bool,
    /// CSR adjacency offsets (`len == node_count + 1`).
    pub adj_off: Vec<u32>,
    /// CSR adjacency neighbor dense indices.
    pub adj_dst: Vec<u32>,
    /// Deduplicated area definitions.
    pub areas: Vec<AreaDef>,
    /// Per-dense-node metadata (`len == node_count`).
    pub nodes: Vec<GraphNode>,
    /// Effect-bearing node count.
    pub effect_node_count: usize,
    /// Capability-bearing node count.
    pub cap_node_count: usize,
    /// Road-purity-grant-bearing node count.
    pub grant_node_count: usize,
    /// Lazily cached static allocator metadata across all nodes.
    pub(crate) alloc_meta: crate::dao::allocator::CachedAllocMeta,
}

impl DaoDoGraph {
    /// Builds a CSR graph from [`GameData::dao_do_map`] and asserts canonical v5 anchors.
    pub fn from_game_data(gd: &GameData) -> SimResult<Self> {
        let graph = Self::from_map(&gd.dao_do_map)?;
        graph.verify_v5_anchors()?;
        Ok(graph)
    }

    /// Builds a CSR graph from any [`DaoDoMapDef`] (supports small synthetic unit-test graphs).
    pub fn from_map(map: &DaoDoMapDef) -> SimResult<Self> {
        let n = map.nodes.len();
        if n > BITSET_WORDS * 64 {
            return Err(SimError::Invariant {
                reason: format!(
                    "dao_do_map node count {n} exceeds DaoDoBitset capacity {}",
                    BITSET_WORDS * 64
                ),
            });
        }
        let mut min_id = u32::MAX;
        let mut max_id = 0_u32;
        for nd in &map.nodes {
            min_id = min_id.min(nd.id);
            max_id = max_id.max(nd.id);
        }
        let use_dense_id = n > 0 && max_id <= 65_536;
        let mut raw_to_dense_flat = if use_dense_id {
            vec![-1_i32; (max_id as usize) + 1]
        } else {
            Vec::new()
        };
        let mut raw_to_dense_map = OrdMap::new();
        let mut dense_to_raw = Vec::with_capacity(n);

        let mut area_map: OrdMap<String, u16> = OrdMap::new();
        let mut areas: Vec<AreaDef> = Vec::new();
        let mut nodes = Vec::with_capacity(n);
        let mut effect_node_count = 0_usize;
        let mut cap_node_count = 0_usize;
        let mut grant_node_count = 0_usize;

        for (idx, nd) in map.nodes.iter().enumerate() {
            let Ok(idx_u32) = u32::try_from(idx) else {
                return Err(SimError::Invariant {
                    reason: "dao_do_map node index overflow".to_owned(),
                });
            };
            dense_to_raw.push(nd.id);
            if use_dense_id {
                if let Some(slot) = raw_to_dense_flat.get_mut(nd.id as usize) {
                    *slot = idx_u32 as i32;
                }
            } else {
                raw_to_dense_map.insert(nd.id, idx_u32);
            }
            let area_key = if nd.area.is_empty() {
                "exact".to_owned()
            } else {
                nd.area.clone()
            };
            let area_idx = if let Some(&ai) = area_map.get(&area_key) {
                ai
            } else {
                let def = parse_area_def(&area_key);
                let ai = u16::try_from(areas.len()).map_err(|_| SimError::Invariant {
                    reason: "dao_do_map area count exceeds u16".to_owned(),
                })?;
                areas.push(def);
                area_map.insert(area_key, ai);
                ai
            };
            if nd.effect.is_some() {
                effect_node_count += 1;
            }
            if nd.cap.is_some_and(|c| c > 0) {
                cap_node_count += 1;
            }
            if !nd.grants.is_empty() {
                grant_node_count += 1;
            }
            nodes.push(build_graph_node(nd, area_idx));
        }

        let mut adj_lists: Vec<Vec<u32>> = vec![Vec::new(); n];
        for e in &map.edges {
            let a = lookup_dense(use_dense_id, &raw_to_dense_flat, &raw_to_dense_map, e.from);
            let b = lookup_dense(use_dense_id, &raw_to_dense_flat, &raw_to_dense_map, e.to);
            if let (Some(da), Some(db)) = (a, b) {
                adj_lists[da.0 as usize].push(db.0);
                adj_lists[db.0 as usize].push(da.0);
            }
        }
        let mut adj_off = Vec::with_capacity(n + 1);
        let mut adj_dst = Vec::with_capacity(map.edges.len() * 2);
        for list in adj_lists {
            adj_off.push(adj_dst.len() as u32);
            adj_dst.extend(list);
        }
        adj_off.push(adj_dst.len() as u32);

        let mut start_of = OrdMap::new();
        for (k, &sid) in map.starts.iter() {
            start_of.insert(sid, k.clone());
        }

        Ok(Self {
            baseline: map.baseline.clone(),
            map_sha256: map.map_sha256.clone(),
            edge_count: map.edges.len(),
            starts: map.starts.clone(),
            start_of,
            dense_to_raw,
            raw_to_dense_flat,
            raw_to_dense_map,
            use_dense_id,
            adj_off,
            adj_dst,
            areas,
            nodes,
            effect_node_count,
            cap_node_count,
            grant_node_count,
            alloc_meta: Default::default(),
        })
    }

    /// Asserts canonical v5 graph invariants (`8,066` nodes, `8,933` edges, `70` effects, `25` caps, `751` grants, `map_sha256`).
    pub fn verify_v5_anchors(&self) -> SimResult<()> {
        if self.baseline != "v5" {
            return Err(SimError::Invariant {
                reason: format!("expected dao_do_map baseline 'v5', got '{}'", self.baseline),
            });
        }
        if self.nodes.len() != V5_NODE_COUNT
            || self.edge_count != V5_EDGE_COUNT
            || self.effect_node_count != V5_EFFECT_COUNT
            || self.cap_node_count != V5_CAP_COUNT
            || self.grant_node_count != V5_GRANT_COUNT
        {
            return Err(SimError::Invariant {
                reason: format!(
                    "dao_do_map count mismatch: nodes={} edges={} effects={} caps={} grants={}",
                    self.nodes.len(),
                    self.edge_count,
                    self.effect_node_count,
                    self.cap_node_count,
                    self.grant_node_count
                ),
            });
        }
        if self.map_sha256 != V5_MAP_SHA256 {
            return Err(SimError::Invariant {
                reason: format!("dao_do_map map_sha256 mismatch: {}", self.map_sha256),
            });
        }
        Ok(())
    }

    /// Maps a raw node ID to its dense internal [`NodeIx`].
    #[must_use]
    pub fn to_dense(&self, raw_id: u32) -> Option<NodeIx> {
        lookup_dense(
            self.use_dense_id,
            &self.raw_to_dense_flat,
            &self.raw_to_dense_map,
            raw_id,
        )
    }

    /// Returns metadata for a raw node ID.
    #[must_use]
    pub fn node(&self, raw_id: u32) -> Option<&GraphNode> {
        self.to_dense(raw_id)
            .and_then(|ix| self.nodes.get(ix.0 as usize))
    }

    /// Returns dense neighbor indices adjacent to `ix`.
    #[must_use]
    pub fn neighbors_dense(&self, ix: NodeIx) -> &[u32] {
        let i = ix.0 as usize;
        match (self.adj_off.get(i), self.adj_off.get(i + 1)) {
            (Some(&lo), Some(&hi)) if hi >= lo => &self.adj_dst[lo as usize..hi as usize],
            _ => &[],
        }
    }

    /// Returns raw neighbor node IDs adjacent to `raw_id`.
    #[must_use]
    pub fn neighbors(&self, raw_id: u32) -> Vec<u32> {
        let Some(ix) = self.to_dense(raw_id) else {
            return Vec::new();
        };
        self.neighbors_dense(ix)
            .iter()
            .filter_map(|&nb| self.dense_to_raw.get(nb as usize).copied())
            .collect()
    }

    /// Returns valid starting raw node IDs for `root` in generating-cycle order, then variants.
    #[must_use]
    pub fn starts_for(&self, root: &RootState, meta: &VariantMeta) -> Vec<u32> {
        let mut out = Vec::new();
        for el in &meta.cycle {
            if root.elements.contains_key(el)
                && let Some(&sid) = self.starts.get(el)
            {
                out.push(sid);
            }
        }
        for vid in meta.defs.keys() {
            if root.variants.contains_key(vid)
                && let Some(&sid) = self.starts.get(vid)
            {
                out.push(sid);
            }
        }
        out
    }

    /// Selects an NPC's start node (highest purity start; ties break in generating-cycle order).
    #[must_use]
    pub fn npc_start(&self, root: &RootState, meta: &VariantMeta) -> Option<u32> {
        let mut best: Option<u32> = None;
        let mut best_p = -1.0_f64;
        for sid in self.starts_for(root, meta) {
            if let Some(el) = self.start_of.get(&sid) {
                let p = root.purity(el);
                if p > best_p {
                    best_p = p;
                    best = Some(sid);
                }
            }
        }
        best
    }

    /// Returns the first open node ID that is a valid start node in this graph.
    #[must_use]
    pub fn start_of_open(&self, open_ids: &[u32]) -> Option<u32> {
        open_ids
            .iter()
            .copied()
            .find(|nid| self.start_of.contains_key(nid))
    }

    /// Returns `true` when the Chaos land gate is open: holds `hon_don` OR all 5 base elements above `chaos_gate_purity`.
    #[must_use]
    pub fn gate_open(&self, root: &RootState, meta: &VariantMeta, chaos_gate_purity: f64) -> bool {
        if root.variants.contains_key(&CHAOS_ELEMENT.to_owned()) {
            return true;
        }
        for el in &meta.cycle {
            if !root.elements.contains_key(el) || root.purity(el) <= chaos_gate_purity {
                return false;
            }
        }
        true
    }

    /// Computes area scaling multipliers for every deduplicated area in this graph.
    #[must_use]
    pub fn area_scales(
        &self,
        root: &RootState,
        meta: &VariantMeta,
        chaos_gate_purity: f64,
    ) -> Vec<f64> {
        let gate = self.gate_open(root, meta, chaos_gate_purity);
        let mut out = Vec::with_capacity(self.areas.len());
        for area in &self.areas {
            let scale = match area.kind {
                AreaKind::Exact => 1.0,
                AreaKind::Element => element_scale(&area.id0, root, meta),
                AreaKind::Variant => {
                    let owned = root.variants.contains_key(&area.id0);
                    rate(owned, root.purity(&area.id0), meta)
                }
                AreaKind::Border => {
                    (element_scale(&area.id0, root, meta) + element_scale(&area.id1, root, meta))
                        / 2.0
                }
                AreaKind::Chaos => {
                    if root.variants.contains_key(&CHAOS_ELEMENT.to_owned()) {
                        rate(true, root.purity(CHAOS_ELEMENT), meta)
                    } else if gate {
                        let weak = root.weakest_element(&meta.cycle);
                        rate(true, root.purity(weak), meta)
                    } else {
                        rate(false, root.purity(CHAOS_ELEMENT), meta)
                    }
                }
            };
            out.push(scale);
        }
        out
    }

    /// Returns the scaling multiplier for a single raw node ID.
    #[must_use]
    pub fn node_scale(
        &self,
        raw_id: u32,
        root: &RootState,
        meta: &VariantMeta,
        chaos_gate_purity: f64,
    ) -> f64 {
        let Some(nd) = self.node(raw_id) else {
            return 1.0;
        };
        let scales = self.area_scales(root, meta, chaos_gate_purity);
        scales.get(nd.area_idx as usize).copied().unwrap_or(1.0)
    }

    /// Collects all scaled stat modifiers from `open_ids`.
    #[must_use]
    pub fn collect_mods(
        &self,
        open_ids: &[u32],
        root: &RootState,
        gd: &GameData,
    ) -> Vec<ScaledMod> {
        let meta = VariantMeta::from_game_data(gd);
        let scales = self.area_scales(root, &meta, f64::from(gd.dao_do_tree.chaos_gate_purity));
        let mut out = Vec::new();
        for &nid in open_ids {
            let Some(nd) = self.node(nid) else {
                continue;
            };
            if nd.mods.is_empty() {
                continue;
            }
            let scale = scales.get(nd.area_idx as usize).copied().unwrap_or(1.0);
            let source = format!("Đạo Đồ: {} #{nid}", nd.name);
            for m in &nd.mods {
                out.push(ScaledMod {
                    source: source.clone(),
                    stat: m.stat.clone(),
                    value: m.value * scale,
                    scope: m.scope.clone(),
                });
            }
        }
        out
    }

    /// Returns deduplicated held effect names from `open_ids` in ascending raw node ID order.
    #[must_use]
    pub fn held_effects(&self, open_ids: &[u32]) -> Vec<String> {
        let mut ids: Vec<u32> = open_ids
            .iter()
            .copied()
            .filter(|&nid| self.node(nid).is_some_and(|n| n.effect.is_some()))
            .collect();
        ids.sort();
        let mut out = Vec::new();
        for nid in ids {
            if let Some(eff) = self.node(nid).and_then(|n| n.effect.as_deref())
                && !out.iter().any(|existing: &String| existing == eff)
            {
                out.push(eff.to_owned());
            }
        }
        out
    }

    /// Returns the authored `closes` trade-off description on `node_id`, if any.
    #[must_use]
    pub fn closes_of(&self, node_id: u32) -> Option<&str> {
        self.node(node_id).and_then(|n| n.closes.as_deref())
    }

    /// Returns `true` iff `cap_id` is suppressed by a held closing effect
    /// (currently Cap #20 Concealed Breath under *Sun That Never Sets*).
    #[must_use]
    pub fn is_capability_suppressed(&self, cap_id: u32, held_effects: &[String]) -> bool {
        cap_id == CAP_CONCEALED_BREATH
            && held_effects
                .iter()
                .any(|e| base_effect_name(e) == EFFECT_SUN_NEVER_SETS)
    }

    /// Returns the conflicting rival capability ID for `cap_id` (symmetric `16 <-> 17`).
    #[must_use]
    pub fn rival_cap_conflict(cap_id: u32, held_caps: &[u32]) -> Option<u32> {
        rival_cap_conflict(cap_id, held_caps)
    }

    /// Returns the conflicting rival capability ID for `cap_id` from `gd.dao_do_capabilities`
    /// (`mutually_exclusive_with` + `incompatible`), falling back to `16 <-> 17` when unloaded.
    #[must_use]
    pub fn rival_cap_conflict_gd(gd: &GameData, cap_id: u32, held_caps: &[u32]) -> Option<u32> {
        crate::dao::tree_ops::rival_cap_conflict_gd(gd, cap_id, held_caps)
    }
}

pub(crate) fn rival_cap_conflict(cap_id: u32, held_caps: &[u32]) -> Option<u32> {
    match cap_id {
        16 => held_caps.contains(&17).then_some(17),
        17 => held_caps.contains(&16).then_some(16),
        _ => None,
    }
}

fn lookup_dense(
    use_dense_id: bool,
    flat: &[i32],
    map: &OrdMap<u32, u32>,
    raw_id: u32,
) -> Option<NodeIx> {
    if use_dense_id {
        flat.get(raw_id as usize)
            .copied()
            .filter(|&v| v >= 0)
            .map(|v| NodeIx(v as u32))
    } else {
        map.get(&raw_id).copied().map(NodeIx)
    }
}

fn parse_area_def(area_key: &str) -> AreaDef {
    let mut parts = area_key.split(':');
    let head = parts.next().unwrap_or("exact");
    let id0 = parts.next().unwrap_or("").to_owned();
    let id1 = parts.next().unwrap_or("").to_owned();
    let kind = match head {
        "el" => AreaKind::Element,
        "var" => AreaKind::Variant,
        "border" => AreaKind::Border,
        "chaos" => AreaKind::Chaos,
        _ => AreaKind::Exact,
    };
    AreaDef {
        key: area_key.to_owned(),
        kind,
        id0,
        id1,
    }
}

fn build_graph_node(nd: &DaoDoNodeDef, area_idx: u16) -> GraphNode {
    let kind = NodeKind::parse(&nd.kind);
    let name = if !nd.name.is_empty() {
        nd.name.clone()
    } else if kind == NodeKind::Small {
        "Đạo văn".to_owned()
    } else if kind == NodeKind::Road {
        "Road".to_owned()
    } else {
        nd.kind.clone()
    };
    let flags = (if nd.gate == "chaos" {
        NODE_FLAG_GATED
    } else {
        0
    }) | (if nd.cap.is_some_and(|c| c > 0) {
        NODE_FLAG_HAS_CAP
    } else {
        0
    });
    let mod_w = nd.mods.iter().map(|m| m.w.unwrap_or(0.0)).sum();
    let grants: Vec<(String, f64)> = nd.grants.iter().map(|(k, &v)| (k.clone(), v)).collect();
    GraphNode {
        raw_id: nd.id,
        name,
        kind,
        kind_str: nd.kind.clone(),
        area_idx,
        flags,
        cluster: nd.cluster,
        cap: nd.cap.filter(|&c| c > 0),
        effect: nd.effect.clone(),
        closes: nd.closes.clone(),
        mod_w,
        mods: nd.mods.clone(),
        grants,
    }
}

fn element_scale(el: &str, root: &RootState, meta: &VariantMeta) -> f64 {
    let key = el.to_owned();
    let mut owned = root.elements.contains_key(&key);
    let mut best = root.purity(el);
    if let Some(children) = meta.element_children.get(&key) {
        for vid in children {
            if root.variants.contains_key(vid) {
                owned = true;
                best = best.max(root.purity(vid));
            }
        }
    }
    rate(owned, best, meta)
}

fn rate(owned: bool, purity: f64, meta: &VariantMeta) -> f64 {
    let base = if owned {
        meta.tree_scale_base
    } else {
        meta.absent_element_tree_scale
    };
    base + purity / 100.0
}
