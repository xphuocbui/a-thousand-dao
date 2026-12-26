//! Typed Dao Do, Cluster Mastery, Side-Tree, and Dao Way definitions.

use sim_core::OrdMap;

/// Scoped stat modifier shared by Dao Do nodes, Dao Ways, masteries, and side-trees.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ScopedModDef {
    /// Target stat key (for example `"attack_pct"`).
    pub stat: String,
    /// Numeric modifier magnitude.
    pub value: f64,
    /// Optional weight/rank multiplier stored in Dao Do and `mods_pack`.
    pub w: Option<f64>,
    /// Optional scope tags (for example `["hoa"]`, `["chaos"]`, `["hoa", "debuff"]`).
    pub scope: Vec<String>,
}

/// Way facet descriptor inside `dao.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoFacetDef {
    /// Facet slug.
    pub id: String,
    /// Primary display name.
    pub name: String,
    /// English gloss.
    pub gloss: String,
    /// Angular layout placement in degrees.
    pub angle_deg: f32,
    /// Short name used for minor nodes in this facet.
    pub small_name: String,
}

/// Global tuning constants from `dao.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoConstantsDef {
    /// Top-level `dao.json` baseline identifier (e.g., `"v5"`).
    pub baseline: String,
    /// Base point cost per Dao Way node.
    pub dao_node_cost: u32,
    /// Premium multiplier.
    pub dao_premium: f64,
    /// Target node count per Way.
    pub dao_node_count: u32,
    /// Minimum nodes per Way.
    pub dao_node_min: u32,
    /// Maximum nodes per Way.
    pub dao_node_max: u32,
    /// Minimum keystones per Way.
    pub dao_keystone_min: u32,
    /// Maximum keystones per Way.
    pub dao_keystone_max: u32,
    /// Minimum depth to capstone node.
    pub dao_capstone_depth: u32,
    /// Node count tolerance fraction.
    pub dao_node_tol: f64,
    /// Rate cap percentage.
    pub dao_rate_cap_pct: f64,
    /// Required purity minimum to open a Way.
    pub dao_req_purity_min: u32,
    /// Shared minor node cap.
    pub dao_shared_minor_max: u32,
    /// Maximum art share fraction.
    pub dao_art_share_max: f64,
    /// Maximum two-art nodes.
    pub dao_two_art_max: u32,
    /// Glimpses granted per realm.
    pub dao_glimpses_per_realm: u32,
    /// Minimum realm index for glimpses.
    pub dao_glimpse_realm_min: u32,
    /// Number of Ways offered per glimpse.
    pub dao_offer_size: u32,
    /// Minimum open nodes before opening additional Ways.
    pub dao_open_min: u32,
    /// Chance an NPC opens a Way.
    pub npc_dao_chance: f64,
    /// Share of points an NPC invests into Ways.
    pub npc_dao_share: f64,
    /// Complete key-value map for forward-compatible lookup.
    pub raw: OrdMap<String, f64>,
}

/// Start-node topological target bounds inside `dao_do_tree.json`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct StartTargetsDef {
    /// Maximum distance to first notable.
    pub first_notable_max: u32,
    /// Minimum distance to a keystone.
    pub keystone_min: u32,
    /// Maximum distance to a keystone.
    pub keystone_max: u32,
    /// Maximum distance to farthest node.
    pub farthest_max: u32,
}

/// Dao Do tree rule constants from `dao_do_tree.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoDoTreeDef {
    /// Display name (`"Đạo Đồ"`).
    pub name: String,
    /// Road purity factor.
    pub road_purity: f64,
    /// Purity price scaling factor.
    pub purity_price: f64,
    /// Diminishing-return breakthrough curve `k`.
    pub tree_breakthrough_k: u32,
    /// Minimum realm index for capability nodes.
    pub cap_realm_min: u32,
    /// Minimum weakest-element purity to unlock the Chaos gate.
    pub chaos_gate_purity: u32,
    /// Target weight per Dao mark.
    pub w_target: f64,
    /// Start-node layout targets.
    pub start_targets: StartTargetsDef,
    /// Sword weapon base slugs recognized by Dao Do nodes.
    pub sword_bases: Vec<String>,
}

/// Deterministic 19-group classification rule maps from `dao_do_masteries.json`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct MasteryClassificationDef {
    /// Stat key -> mastery group slug.
    pub stat_groups: OrdMap<String, String>,
    /// Attack scope key -> mastery group slug.
    pub attack_scope_groups: OrdMap<String, String>,
    /// Map area key -> fallback mastery group slug.
    pub area_fallback_groups: OrdMap<String, String>,
}

/// Single selectable option inside a Dao Do mastery group.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct MasteryOptionDef {
    /// Option identifier.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Prose description.
    pub desc: String,
    /// Percentage amplification applied to allocated marks in the owning cluster.
    pub cluster_amp_pct: f64,
    /// Flat/scoped modifiers granted while active.
    pub mods: Vec<ScopedModDef>,
    /// Optional combat effect name.
    pub effect: String,
}

/// One of the 19 Dao Do mastery groups.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct MasteryGroupDef {
    /// Group key slug.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Accent hex color.
    pub accent: String,
    /// Selectable mastery options.
    pub options: Vec<MasteryOptionDef>,
}

/// Complete Cluster Mastery catalogue from `dao_do_masteries.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoDoMasteriesDef {
    /// Player mastery budget indexed by realm (`0..=4`).
    pub budget_by_realm: Vec<u32>,
    /// Whether mastery reallocation is enabled.
    pub allow_reallocate: bool,
    /// Linh thach reallocation fee per orphaned cluster indexed by realm (`0..=4`).
    pub reallocate_cost_lt_by_realm: Vec<i64>,
    /// Whether NPCs allocate cluster masteries.
    pub npc_use: bool,
    /// NPC mastery budget indexed by realm (`0..=4`).
    pub npc_budget_by_realm: Vec<u32>,
    /// Deterministic 19-group classification rules.
    pub classification: MasteryClassificationDef,
    /// All 19 mastery groups keyed by slug.
    pub groups: OrdMap<String, MasteryGroupDef>,
}

/// Single node inside a Dao Do side-tree template.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SideTreeNodeDef {
    /// Local node ID within the template.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Node kind (`"root"`, `"minor"`, `"notable"`, etc.).
    pub kind: String,
    /// Normalized horizontal layout position.
    pub x: f32,
    /// Normalized vertical layout position.
    pub y: f32,
    /// Maximum investable rank.
    pub max_rank: u32,
    /// Required parent node IDs.
    pub parents: Vec<String>,
    /// Scoped stat modifiers per rank.
    pub mods: Vec<ScopedModDef>,
    /// Description text.
    pub desc: String,
}

/// Reusable cultivation-technique or artifact side-tree template.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SideTreeTemplateDef {
    /// Template ID (for example `"tech_kim"`).
    pub id: String,
    /// Display title.
    pub title: String,
    /// Subtitle.
    pub subtitle: String,
    /// Template kind (`"tech"` / `"item"`).
    pub kind: String,
    /// Associated element slug (if any).
    pub element: String,
    /// Ordered template nodes.
    pub nodes: Vec<SideTreeNodeDef>,
}

/// Complete Side-Tree catalogue and respec curve parameters from `dao_do_side_trees.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoDoSideTreesDef {
    /// Explicit technique ID -> template ID bindings.
    pub tech_bindings: OrdMap<String, String>,
    /// Explicit named item ID -> template ID bindings.
    pub item_bindings: OrdMap<String, String>,
    /// Item family slug -> template ID fallback bindings.
    pub item_family_templates: OrdMap<String, String>,
    /// Item base slug -> template ID fallback bindings.
    pub item_base_templates: OrdMap<String, String>,
    /// Minimum item grade required to unlock a side-tree.
    pub min_item_grade_for_tree: u32,
    /// Free mastery allowance keyed by technique layer threshold.
    pub free_mastery_allowance_by_tech_layer: OrdMap<u32, u32>,
    /// Maximum free mastery points per technique tree.
    pub free_mastery_allowance_max_per_tree: u32,
    /// Subtree respec unit cost in linh thach by realm (`0..=4`).
    pub respec_cost_lt_by_realm: Vec<i64>,
    /// Knee count multiplier before logarithmic softening applies.
    pub respec_subtree_cap_mult: u32,
    /// Logarithmic knee scale constant (`3.6`).
    pub respec_subtree_log_scale: f64,
    /// Logarithmic knee divisor constant (`4.0`).
    pub respec_subtree_log_div: f64,
    /// Linear tail slope beyond the knee (`0.05`).
    pub respec_subtree_linear_tail: f64,
    /// Pill knee count (`12`).
    pub respec_subtree_pill_knee: u32,
    /// Pill logarithmic divisor (`6.0`).
    pub respec_subtree_pill_log_div: f64,
    /// Respec cost multiplier for Dao Ways (`2`).
    pub way_respec_mult: u32,
    /// All side-tree templates keyed by template ID.
    pub templates: OrdMap<String, SideTreeTemplateDef>,
}
