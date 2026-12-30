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
    /// True when at least one notable in this cluster is allocated (authoritative unlock check).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unlocked: bool,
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
    /// True when this side-tree is currently active under the character's live loadout.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub active: Option<bool>,
    /// True when this side-tree is dormant (unslotted technique or unequipped/uncontrolled item).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dormant: Option<bool>,
    /// Primary elemental affinity slug of the backing technique or artifact when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub element: Option<String>,
    /// Linh Thach cost per rank to respec this side-tree at the character's current realm.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub respec_cost_lt: Option<u32>,
    /// True when this item side-tree belongs to the character's attuned Natal artifact (`T-036`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_natal: Option<bool>,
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
    /// Free Way Glimpse Insight subsidy points granted for this Way (`T-036`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub free_available: Option<u32>,
    /// Free Way Glimpse Insight subsidy points currently spent in this Way (`T-036`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub free_spent: Option<u32>,
    /// Remaining free Way Glimpse Insight subsidy points for this Way (`T-036`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub free_remaining: Option<u32>,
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
    /// Unreserved Meridian-Cleansing Pill (`tay_mach_dan`) count held by this character.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub respec_pills: Option<u32>,
    /// Character's current cultivation realm index (`0..=4`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_index: Option<i32>,
    /// Localized display name of the character's current cultivation realm.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_label: Option<String>,
    /// Total Cluster Mastery point budget granted by peak realm and bonuses.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub mastery_budget: Option<u32>,
    /// Remaining unspent Cluster Mastery points (`mastery_budget - allocated`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub mastery_remaining: Option<u32>,
    /// True when the character has unlocked the 5th Avatar Dao Way slot (`The Avatar Walks`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub has_fifth_dao_slot: Option<bool>,
    /// Canonical Way ID bound to the 5th Avatar slot when unlocked.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub avatar_way_id: Option<String>,
    /// True when the active/pending glimpse draw is for the 5th Avatar slot.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_avatar_glimpse: Option<bool>,
    /// Maximum allowed rerolls on the current pending Dao Way glimpse (`0` for fixed offers).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub max_rerolls: Option<u32>,
    /// True when the pending Dao Way glimpse was resumed from persisted state.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub resumed: Option<bool>,
    /// Linh Thach fee to unallocate one Dao Do mark at the character's current realm.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub respec_unit_cost_lt: Option<u32>,
    /// Linh Thach fee to unallocate one side-tree rank at the character's current realm.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub side_tree_respec_cost_lt: Option<u32>,
    /// Multiplier applied to Dao Do node respec cost for within-Way leaf respec (default `2`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub way_respec_mult: Option<u32>,
    /// Linh Thach fee to unallocate one within-Way leaf node (`way_respec_mult * respec_unit_cost_lt`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub way_respec_cost_lt: Option<u32>,
    /// Linh Thach fee to reallocate one Cluster Mastery slot at the character's current realm.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub mastery_reallocate_cost_lt: Option<u32>,
    /// Free respec tokens earned from major breakthroughs (`T-036`; each waives LT fee on one paid respec).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub free_respec_tokens: Option<u32>,
    /// Unspent shared Dao Do points mirrored from `budget.unspent` (`T-036`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unspent_dao_points: Option<u32>,
    /// Remaining Way Glimpse Insight subsidy points across unlocked Ways (`T-036`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub way_insight_subsidy_remaining: Option<u32>,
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

/// Single scaled stat modifier row preserving scope tags.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoScaledModDto {
    /// Stat key slug (e.g., `"attack_pct"`, `"breakthrough_chance"`).
    pub stat: String,
    /// Modifier value after applying root/area or Avatar scaling.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub value: f64,
    /// Optional scope tags (empty when unscoped).
    pub scope: Vec<String>,
}

/// Single road-node spiritual root purity grant (`weight * road_purity`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoPurityGrantDto {
    /// Element or variant slug (e.g., `"hoa"`, `"kim"`).
    pub element: String,
    /// Purity amount granted on allocation.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub amount: f64,
}

/// Spiritual root purity preview across a planned Dao Do route (`now -> after`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoPurityPreviewDto {
    /// Element or variant slug.
    pub element: String,
    /// Character's current total purity in this element.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub now: f64,
    /// Projected total purity after allocating the route.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub after: f64,
}

/// Compact Cluster Mastery summary attached to a Dao Do node hover card.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoNodeMasteryHintDto {
    /// Owning cluster ID.
    pub cluster_id: u32,
    /// Mastery group slug (one of the 19 groups).
    pub group_id: String,
    /// Mastery group display name.
    pub group_name: String,
    /// True when at least one notable in this cluster is open or staged.
    pub unlocked: bool,
    /// Remaining unspent Cluster Mastery points for the character.
    pub remaining_points: u32,
    /// Currently committed mastery option ID on this cluster, if any.
    pub chosen_mastery_id: Option<String>,
    /// Display name of the committed mastery option, if any.
    pub chosen_mastery_name: Option<String>,
    /// Description of the committed mastery option, if any.
    pub chosen_mastery_desc: Option<String>,
    /// Ordered display names of all selectable options in this mastery group.
    pub option_names: Vec<String>,
}

/// Authoritative live detail payload for a single Dao Do node hover card and route preview.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoDoNodeDetailView {
    /// Raw Dao Do node ID.
    pub node_id: u32,
    /// Display name (never empty).
    pub name: String,
    /// Node kind (`"start"`, `"road"`, `"small"`, `"notable"`, `"keystone"`).
    /// Named `node_kind` to avoid colliding with `Reply`'s internally tagged `"kind"` field.
    pub node_kind: String,
    /// Area slug (`"exact"`, `"el:hoa"`, `"border:moc:hoa"`, `"var:bang"`, `"chaos"`).
    pub area: String,
    /// True when this node sits behind the Chaos land gate.
    pub gated: bool,
    /// True when the Chaos land gate is currently open for the character.
    pub gate_open: bool,
    /// Root/area scaling multiplier applied to this node's modifiers.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub scale: f64,
    /// Node stat modifiers already multiplied by `scale`, preserving scope tags.
    pub mods: Vec<DaoScaledModDto>,
    /// Road purity grants (`w * road_purity`) conferred by this node.
    pub grants: Vec<DaoPurityGrantDto>,
    /// Optional combat/rule effect name.
    pub effect: Option<String>,
    /// Optional inline combat/rule prose resolved from `combat_effects.json`.
    pub effect_rule: Option<String>,
    /// Optional trade-off / closure description (`closes`).
    pub closes: Option<String>,
    /// Optional capability ID (`1..=25`).
    pub cap_id: Option<u32>,
    /// Capability display name when `cap_id` is present.
    pub cap_name: Option<String>,
    /// Capability description when `cap_id` is present.
    pub cap_desc: Option<String>,
    /// True when the capability is suppressed by a held effect or rival capability conflict.
    pub cap_suppressed: bool,
    /// Human-readable suppression or mutual-exclusion reason when `cap_suppressed` is true.
    pub cap_reason: Option<String>,
    /// True when this node is currently committed open.
    pub open: bool,
    /// True when this node is in the staged `pending_nodes` plan (and not yet committed open).
    pub planned: bool,
    /// True when this node can currently be planned/reached along `route`.
    pub ok: bool,
    /// Refusal or status reason when `!ok`.
    pub reason: Option<String>,
    /// Shortest value-maximizing route from open+pending marks to `node_id` (inclusive).
    pub route: Vec<u32>,
    /// Point cost of `route` (`route.len()`).
    pub route_cost: u32,
    /// Aggregated net scaled stat modifiers across `route` (populated when `route.len() > 1`).
    pub route_net_mods: Vec<DaoScaledModDto>,
    /// Spiritual root purity previews (`now -> after`) for all road grants along `route`.
    pub route_purity_previews: Vec<DaoPurityPreviewDto>,
    /// Pre-curve breakthrough extras (percentage points) when this node carries a `breakthrough_chance` mod.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    pub breakthrough_raw_pp: Option<f64>,
    /// Soft-knee curved breakthrough extras (percentage points) when this node carries a `breakthrough_chance` mod.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    pub breakthrough_curved_pp: Option<f64>,
    /// Owning cluster's Mastery hint when this node belongs to a non-keystone mastery cluster.
    pub cluster_mastery: Option<DaoNodeMasteryHintDto>,
    /// True when this open node can be unallocated as a single leaf without disconnecting or orphaning masteries.
    pub can_unallocate_leaf: bool,
    /// Linh Thach cost to unallocate a single leaf mark at the character's realm.
    pub unallocate_cost_lt: u32,
    /// Unreserved Meridian-Cleansing Pill (`tay_mach_dan`) count held by the character.
    pub respec_pills: u32,
    /// Total marks pruned if this open node's subtree is respecced (`0` when not open).
    pub subtree_respec_count: u32,
    /// Total Linh Thach fee (nodes + orphaned mastery reallocation) to respec this subtree.
    pub subtree_respec_cost_lt: u32,
    /// Required `tay_mach_dan` pills to respec this subtree.
    pub subtree_respec_pills: u32,
    /// Number of active Cluster Masteries that would be orphaned by pruning this subtree.
    pub subtree_orphaned_masteries: u32,
}

/// Single selectable option inside a Dao Do Cluster Mastery hover/picker card.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoClusterMasteryOptionDto {
    /// Option slug ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Prose description.
    pub desc: String,
    /// Direct scoped modifiers granted while this mastery is active.
    pub mods: Vec<DaoScaledModDto>,
    /// Optional percentage amplification applied to allocated marks in the owning cluster.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cluster_amp_pct: f64,
    /// Optional combat/rule effect name.
    pub effect: Option<String>,
    /// Optional inline combat/rule prose resolved from `combat_effects.json`.
    pub effect_rule: Option<String>,
    /// True when another cluster already holds this globally-unique mastery option.
    pub taken_elsewhere: bool,
    /// True when this option is currently committed on this cluster.
    pub committed: bool,
    /// True when the character can currently allocate/switch to this option on this cluster.
    pub selectable: bool,
    /// Human-readable refusal reason when `!selectable`.
    pub disable_reason: Option<String>,
}

/// Authoritative live Cluster Mastery detail payload for one Dao Do cluster.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoDoClusterMasteryView {
    /// Target cluster ID.
    pub cluster_id: u32,
    /// True when `cluster_id` is a valid non-keystone cluster supporting Mastery.
    pub valid: bool,
    /// Mastery group slug (empty when `!valid`).
    pub group_id: String,
    /// Mastery group display name.
    pub group_name: String,
    /// Accent hex color from `dao_do_masteries.json`.
    pub accent: String,
    /// True when at least one notable in this cluster is open or staged in `pending_nodes`.
    pub unlocked: bool,
    /// Raw node IDs of notables belonging to this cluster.
    pub notable_ids: Vec<u32>,
    /// Currently committed mastery option ID on this cluster, if any.
    pub chosen_mastery_id: Option<String>,
    /// Display name of the committed mastery option, if any.
    pub chosen_mastery_name: Option<String>,
    /// Description of the committed mastery option, if any.
    pub chosen_mastery_desc: Option<String>,
    /// True when Cluster Mastery reallocation is enabled in `dao_do_masteries.json`.
    pub allow_reallocate: bool,
    /// Total Mastery Point budget for the character.
    pub budget: u32,
    /// Mastery Points currently spent across all clusters.
    pub spent: u32,
    /// Remaining unspent Mastery Points (`budget.saturating_sub(spent)`).
    pub remaining_points: u32,
    /// Ordered selectable options in this cluster's mastery group.
    pub options: Vec<DaoClusterMasteryOptionDto>,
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
    /// Owning facet display name (empty for start/unfaceted nodes).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub facet: Option<String>,
    /// Structured scoped modifiers with Avatar 5th-Way `way_stat_scale` applied.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub mods: Option<Vec<DaoScaledModDto>>,
    /// Optional inline combat/rule prose resolved from `combat_effects.json`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub effect_rule: Option<String>,
    /// Optional effect tier (`"major"`, `"minor"`, `"keystone"`, `"enabler"`, or empty).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub effect_tier: Option<String>,
    /// Optional trade-off / closure description (`closes`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub closes: Option<String>,
    /// Optional rival capstone references (`"<way_id>:<node_id>"` or effect names).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub rivals: Option<Vec<String>>,
    /// Optional bound combat art ID granted by this node.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub art_id: Option<String>,
    /// True when this node's effect is marked `not_run` (non-combat / inert in combat engine).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub not_run: Option<bool>,
    /// Canonical Way ID that already holds this node's shared minor effect on the character, if another Way holds it.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub shared_minor_source_way: Option<String>,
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
