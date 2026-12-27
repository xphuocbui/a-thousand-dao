//! Typed DTOs for `DaoDoState`, `DaoDoTopology`, and `DaoWayGraph` views (zero `Value`).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Shared Dao Do point budget summary conserving total points.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoPointBudgetDto {
    /// Total earned points.
    pub total: u32,
    /// Open non-start Dao Do marks.
    pub open: u32,
    /// Points spent in side-trees (excluding free technique mastery).
    pub side: u32,
    /// Points spent in Dao Ways (excluding free start nodes).
    pub way: u32,
    /// Remaining unspent points.
    pub unspent: u32,
}

/// Active or available Cluster Mastery slot.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoMasterySlotDto {
    /// Cluster ID.
    pub cluster_id: u32,
    /// Mastery group slug.
    pub group_id: String,
    /// Selected mastery option ID when allocated.
    pub active_mastery_id: Option<String>,
    /// Allocated node count inside the cluster.
    pub open_nodes_in_cluster: u32,
}

/// Node inside a Dao Do side-tree template.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoSideTreeNodeDto {
    /// Local node ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Node kind (`"root"`, `"minor"`, `"notable"`).
    pub kind: String,
    /// Normalized layout X.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f32")]
    pub x: f32,
    /// Normalized layout Y.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f32")]
    pub y: f32,
    /// Current rank invested.
    pub rank: u32,
    /// Maximum rank.
    pub max_rank: u32,
    /// Parent node IDs.
    pub parents: Vec<String>,
    /// Description text.
    pub desc: String,
}

/// Held cultivation-technique or artifact side-tree summary.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoSideTreeDto {
    /// Side-tree key (`"tech:..."` or `"item:..."`).
    pub tree_id: String,
    /// Kind (`"technique"` or `"item"`).
    pub kind: String,
    /// Template ID.
    pub template_id: String,
    /// Display title.
    pub title: String,
    /// Total points invested.
    pub points_spent: u32,
    /// Free mastery points spent (not charged to shared pool).
    pub free_spent: u32,
    /// Remaining free mastery ranks available on this side-tree.
    #[serde(default)]
    pub free_remaining: u32,
    /// Total free mastery ranks granted to this side-tree.
    #[serde(default)]
    pub free_available: u32,
    /// Ordered template nodes with live ranks.
    pub nodes: Vec<DaoSideTreeNodeDto>,
}

/// Unlocked Dao Way summary entry.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoWaySummaryDto {
    /// Way slug ID.
    pub way_id: String,
    /// Display name.
    pub name: String,
    /// Category slug.
    pub category: String,
    /// Accent color token or hex.
    pub accent: String,
    /// Allocated local node IDs.
    pub open_nodes: Vec<u32>,
    /// Total nodes in this Way graph.
    pub node_count: u32,
}

/// Glimpse offer card for discovering a new Dao Way.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoWayOfferDto {
    /// Offer slot index (`0..=2`).
    pub slot_index: u32,
    /// Way slug ID.
    pub way_id: String,
    /// Display name.
    pub name: String,
    /// Category slug.
    pub category: String,
    /// Offer source (`"sect_signature"` or `"build_affinity"`).
    pub source: String,
    /// Short prose summary.
    pub summary: String,
}

/// Single stat delta row for Dao Do build-delta preview.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoBuildDeltaDto {
    /// Stat key.
    pub stat: String,
    /// Signed delta magnitude.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub delta: f64,
}

/// Live character Dao Do progression state.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoDoView {
    /// Target person ID.
    pub person_id: String,
    /// Shared point pool budget.
    pub budget: DaoPointBudgetDto,
    /// Chosen starting node ID, or `null` if unchosen.
    pub start_id: Option<u32>,
    /// Raw open node IDs in purchase order.
    pub open_nodes: Vec<u32>,
    /// Active and eligible mastery slots.
    pub masteries: Vec<DaoMasterySlotDto>,
    /// Held side-trees.
    pub side_trees: Vec<DaoSideTreeDto>,
    /// Unlocked Dao Ways.
    pub unlocked_ways: Vec<DaoWaySummaryDto>,
    /// Current glimpse offers.
    pub glimpse_offers: Vec<DaoWayOfferDto>,
    /// Whether the Chaos gate (`hon_don`) is currently open.
    pub chaos_gate_open: bool,
    /// Active build-delta preview rows.
    pub build_deltas: Vec<DaoBuildDeltaDto>,
    /// Whether Dao Do static definitions are loaded.
    pub topology_loaded: bool,
    /// Whether a Dao Way glimpse choice is currently pending resolution.
    #[serde(default)]
    pub has_pending_glimpse: bool,
    /// Optional pinned Way ID for the pending glimpse (e.g. from a `dao_glimpse_slip`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pending_glimpse_way_id: Option<String>,
    /// True when `person_id` is the active player character.
    #[serde(default)]
    pub is_player: bool,
    /// Unlocked Dao Do capability IDs granted by open nodes.
    #[serde(default)]
    pub capabilities: Vec<u32>,
    /// Number of rerolls already spent on the current pending Dao Way glimpse (`IC-W16-M1-04`).
    #[serde(default)]
    pub pending_glimpse_rerolls_used: u32,
    /// Active Dao Way category focus filter (`IC-W16-M1-04`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dao_focus_category: Option<String>,
}

/// Columnar static topology for all 8,066 Dao Do v5 nodes, 8,933 edges, and cluster hulls.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoDoTopologyView {
    /// Baseline string (`"v5"`).
    pub baseline: String,
    /// Verified `map_sha256`.
    pub map_sha256: String,
    /// Total node count (`8,066`).
    pub node_count: u32,
    /// Total edge count (`8,933`).
    pub edge_count: u32,
    /// Raw node IDs (`len == node_count`).
    pub node_ids: Vec<u32>,
    /// Node X coordinates (`len == node_count`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_vec_finite_f32")]
    pub node_x: Vec<f32>,
    /// Node Y coordinates (`len == node_count`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_vec_finite_f32")]
    pub node_y: Vec<f32>,
    /// Node kinds (`"start"`, `"minor"`, `"notable"`, `"keystone"`, `"road"`, ...).
    pub node_kinds: Vec<String>,
    /// Node display names.
    pub node_names: Vec<String>,
    /// Node area slugs.
    pub node_areas: Vec<String>,
    /// Cluster ID per node (`0` when unassigned).
    pub node_clusters: Vec<u32>,
    /// Flags bitfield (`1` = Chaos gated, `2` = capability grant, `4` = has effect).
    pub node_flags: Vec<u8>,
    /// Edge source node IDs (`len == edge_count`).
    pub edge_from: Vec<u32>,
    /// Edge target node IDs (`len == edge_count`).
    pub edge_to: Vec<u32>,
    /// Distinct non-keystone cluster count (`862`).
    pub non_keystone_cluster_count: u32,
    /// Distinct keystone-only cluster count (`43` / `58` on live JSON).
    pub keystone_cluster_count: u32,
    /// Flattened cluster hull centers `[cluster_id, cx, cy, radius, is_keystone]` encoded via parallel arrays.
    pub cluster_ids: Vec<u32>,
    /// Cluster centroid X coordinates.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_vec_finite_f32")]
    pub cluster_cx: Vec<f32>,
    /// Cluster centroid Y coordinates.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_vec_finite_f32")]
    pub cluster_cy: Vec<f32>,
    /// Cluster enclosing radii.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_vec_finite_f32")]
    pub cluster_radii: Vec<f32>,
    /// True when cluster is keystone-only.
    pub cluster_is_keystone: Vec<bool>,
}

/// Single node inside a 301-Way constellation graph.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoWayGraphNodeDto {
    /// Local node index.
    pub id: u32,
    /// Layout X coordinate.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f32")]
    pub x: f32,
    /// Layout Y coordinate.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f32")]
    pub y: f32,
    /// Normalized Way node kind (`"start"`, `"road"`, `"small"`, `"notable"`, `"keystone"`, `"capstone"`).
    pub kind: String,
    /// Display label.
    pub label: String,
    /// Optional effect name.
    pub effect: Option<String>,
    /// Compact modifier summary lines.
    pub mod_summaries: Vec<String>,
    /// True when allocated by the active character.
    pub open: bool,
}

/// Edge pair inside a 301-Way constellation graph.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoWayGraphEdgeDto {
    /// First local node index.
    pub from: u32,
    /// Second local node index.
    pub to: u32,
}

/// Complete graph payload for one of the 301 Dao Ways.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoWayGraphView {
    /// Canonical Way ID.
    pub way_id: String,
    /// Display name.
    pub name: String,
    /// Subtitle / title.
    pub title: String,
    /// Category slug.
    pub category: String,
    /// Prose summary.
    pub summary: String,
    /// Accent color string.
    pub accent: String,
    /// Free starting node local ID.
    pub start_id: u32,
    /// Local graph nodes.
    pub nodes: Vec<DaoWayGraphNodeDto>,
    /// Local graph edges.
    pub edges: Vec<DaoWayGraphEdgeDto>,
    /// Local node IDs currently open on the active character.
    pub open_nodes: Vec<u32>,
    /// Primary elemental affinity slug of this Dao Way when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub element: Option<String>,
}
