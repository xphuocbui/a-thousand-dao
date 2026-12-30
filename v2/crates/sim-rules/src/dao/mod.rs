//! Pure Dao Do v5, Cluster Mastery, Side-Trees, deterministic NPC allocator, and 301-Way catalog.
//!
//! All APIs are pure, deterministic across native and `wasm32`, free of `std::time` and
//! `HashMap`/`HashSet`, and return plans/deltas so callers debit ledgers and mutate state.

pub mod allocator;
pub mod allocator_mastery;
mod allocator_meta;
pub mod allocator_tables;
pub mod mastery;
pub mod side_tree;
mod side_tree_conn;
pub mod subsidies;
pub mod tree;
mod tree_ops;
mod tree_path;
pub mod way;
pub mod way_closes;
mod way_exclusions;
pub mod way_glimpse;
pub mod way_tables;

use sim_core::{OrdMap, gmath};
use sim_data::{DaoDoCapabilityDef, DataVal, GameData, PersonRecord};

/// Dedicated Meridian-Cleansing Pill accepted for Dao Do, Mastery, Side-Tree, and Way respec.
/// `tay_tuy_dan` (+6 root purity) is intentionally excluded.
pub const RESPEC_PILL_ID: &str = "tay_mach_dan";

pub use subsidies::{
    FREE_RESPEC_TOKENS_KEY, NATAL_SIDE_TREE_FREE_ALLOWANCE, NatalSideTreeAlloc,
    NatalSubsidyRevokeResult, WAY_GLIMPSE_INSIGHT_SUBSIDY_NODES, WAY_INSIGHT_SUBSIDY_KEY,
    WaySubsidyBalance, apply_way_insight_refund, consume_free_respec_token, count_unique_non_start,
    free_allowance_for_tree_with_natal, free_remaining_in_with_natal, free_respec_tokens,
    grant_free_respec_tokens, grant_way_insight_subsidy, is_natal_side_tree,
    plan_allocate_with_natal, preview_way_insight_refund, revoke_natal_side_tree_subsidy,
    revoke_natal_side_tree_subsidy_on_person, set_free_respec_tokens, spend_way_insight_subsidy,
    way_insight_subsidy_balance, way_insight_subsidy_remaining_total, way_insight_subsidy_spent,
};

/// Default Linh Thach cost per refunded Dao Do mark by realm index (`0..=4`).
/// Qi Refining (`realm_index == 0`) is free (`0 LT`, `T-036`).
pub const DEFAULT_RESPEC_COST_LT_BY_REALM: [i64; 5] = [0, 120, 800, 5_000, 30_000];
/// Default linear-to-concave knee node count for subtree respec.
pub const DEFAULT_RESPEC_SUBTREE_KNEE: u32 = 10;
/// Default logarithmic scale factor beyond the subtree respec knee.
pub const DEFAULT_RESPEC_LOG_SCALE: f64 = 3.6;
/// Default logarithmic divisor beyond the subtree respec knee.
pub const DEFAULT_RESPEC_LOG_DIV: f64 = 4.0;
/// Default linear tail slope beyond the subtree respec knee.
pub const DEFAULT_RESPEC_LINEAR_TAIL: f64 = 0.05;
/// Default pill knee node count for subtree respec.
pub const DEFAULT_RESPEC_PILL_KNEE: u32 = 12;
/// Default pill logarithmic divisor beyond the pill knee.
pub const DEFAULT_RESPEC_PILL_LOG_DIV: f64 = 6.0;

/// Canonical Dao Do capability ID suppressed by *Sun That Never Sets*.
pub const CAP_CONCEALED_BREATH: u32 = 20;
/// Canonical base English effect name for *Sun That Never Sets*.
pub const EFFECT_SUN_NEVER_SETS: &str = "Sun That Never Sets";
/// Canonical Chaos variant ID.
pub const CHAOS_ELEMENT: &str = "hon_don";
/// Default element cycle fallback when `character_elements.cycle` is empty.
pub const DEFAULT_ELEMENT_CYCLE: [&str; 5] = ["moc", "hoa", "tho", "kim", "thuy"];

/// Pure scaled stat modifier emitted by Dao Do, Cluster Masteries, Side-Trees, or Dao Ways.
#[derive(Debug, Clone, PartialEq)]
pub struct ScaledMod {
    /// Human-readable breakdown source label.
    pub source: String,
    /// Target stat key.
    pub stat: String,
    /// Scaled modifier value.
    pub value: f64,
    /// Optional scope tags (empty when unscoped).
    pub scope: Vec<String>,
}

/// Shared Dao Do point pool accounting summary.
///
/// Enforces conservation: `unspent == points_total - open_dao_marks - side_tree_points_spent - way_points_spent`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct DaoPointBudget {
    /// Total earned points (sum of spent pools plus `unspent`).
    pub points_total: u32,
    /// Allocated non-start Dao Do marks.
    pub open_dao_marks: u32,
    /// Shared points spent across all side-trees (excluding free Technique Mastery allowance).
    pub side_tree_points_spent: u32,
    /// Shared points spent across all unlocked Dao Ways (excluding free start nodes).
    pub way_points_spent: u32,
    /// Remaining unspent shared points.
    pub unspent: u32,
}

impl DaoPointBudget {
    /// Computes the shared budget summary from raw pool counts, guaranteeing exact conservation.
    #[must_use]
    pub const fn compute(
        open_dao_marks: u32,
        side_tree_points_spent: u32,
        way_points_spent: u32,
        unspent: u32,
    ) -> Self {
        let points_total = unspent
            .saturating_add(open_dao_marks)
            .saturating_add(side_tree_points_spent)
            .saturating_add(way_points_spent);
        Self {
            points_total,
            open_dao_marks,
            side_tree_points_spent,
            way_points_spent,
            unspent,
        }
    }

    /// Returns `true` iff `unspent == points_total - open_dao_marks - side_tree_points_spent - way_points_spent`.
    #[must_use]
    pub const fn is_conserved(&self) -> bool {
        let spent = self
            .open_dao_marks
            .saturating_add(self.side_tree_points_spent)
            .saturating_add(self.way_points_spent);
        self.points_total >= spent && self.points_total - spent == self.unspent
    }
}

/// Pure single-node allocation plan returned by Dao Do validation.
/// Callers apply the node, decrement points, debit road purity, and grant capabilities.
#[derive(Debug, Clone, PartialEq)]
pub struct AllocatePlan {
    /// Whether allocation is allowed.
    pub ok: bool,
    /// Machine-readable refusal code when `!ok`.
    pub reason_code: String,
    /// Human-readable message when `!ok`.
    pub reason: String,
    /// Target raw node ID.
    pub node_id: u32,
    /// Point cost (1 for Dao Do marks).
    pub point_cost: u32,
    /// Road purity deltas granted (`element_id -> amount * road_purity`).
    pub road_grants: OrdMap<String, f64>,
    /// Capability ID granted by this node (if any).
    pub cap_granted: Option<u32>,
    /// Optional trade-off / closure text declared on this node.
    pub closes: Option<String>,
    /// Optional combat effect name carried by this node.
    pub effect: Option<String>,
}

/// Pure respec/unallocation plan returned by Dao Do subtree/node respec previews.
/// Callers debit `cost_lt` from `MoneyLedger` (or consume `pill_cost` of `tay_mach_dan`).
#[derive(Debug, Clone, PartialEq)]
pub struct RespecPlan {
    /// Whether respec is allowed.
    pub ok: bool,
    /// Machine-readable refusal code when `!ok`.
    pub reason_code: String,
    /// Human-readable message when `!ok`.
    pub reason: String,
    /// Root raw node ID requested for pruning.
    pub root_node_id: u32,
    /// Minimal removed node set `P` (sorted ascending by raw node ID).
    pub nodes_to_remove: Vec<u32>,
    /// Points refunded to the shared pool (`nodes_to_remove.len()`).
    pub refunded_points: u32,
    /// Active mastery cluster IDs orphaned by pruning `P` (sorted ascending).
    pub orphaned_mastery_clusters: Vec<u32>,
    /// Road purity deltas to subtract when reversing pruned grant nodes.
    pub road_purity_reversals: OrdMap<String, f64>,
    /// Capability IDs no longer held by any surviving node.
    pub caps_removed: Vec<u32>,
    /// Unit respec Linh Thach cost at the character's realm.
    pub unit_cost_lt: i64,
    /// Knee Linh Thach cost (`knee * unit_cost_lt`).
    pub knee_cost_lt: i64,
    /// Concave Linh Thach cost for pruned nodes alone.
    pub node_cost_lt: i64,
    /// Additional Linh Thach cost for auto-unallocating orphaned Cluster Masteries.
    pub mastery_cost_lt: i64,
    /// Total Linh Thach cost (`node_cost_lt + mastery_cost_lt`).
    pub cost_lt: i64,
    /// Required count of `tay_mach_dan` pills if paying by pill.
    pub pill_cost: u32,
    /// Accepted pill template ID (`"tay_mach_dan"`).
    pub pill_id: &'static str,
}

/// Pure output of the deterministic op-capped NPC Dao Do allocator.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct AllocPlan {
    /// Newly opened raw node IDs in expansion order.
    pub opened: Vec<u32>,
    /// Road purity deltas accumulated during this allocation pass.
    pub road_grants: OrdMap<String, f64>,
    /// Final road purity values for every element/variant touched during allocation.
    pub road_final: OrdMap<String, f64>,
    /// Newly granted capability IDs in discovery order.
    pub new_caps: Vec<u32>,
    /// Total frontier heap pushes performed.
    pub pushes: u32,
    /// Total frontier heap pops (allocations) performed.
    pub pops: u32,
    /// `true` when expansion stopped because the deterministic `op_cap` was reached.
    pub op_cap_exceeded: bool,
}

/// Minimal spiritual-root snapshot used by pure Dao rules (decoupled from `sim-state`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct RootState {
    /// Owned base elements and their innate purity.
    pub elements: OrdMap<String, f64>,
    /// Owned variant elements and their derived/innate purity.
    pub variants: OrdMap<String, f64>,
    /// Accumulated road purity bonuses from Dao Do road nodes.
    pub road: OrdMap<String, f64>,
}

impl RootState {
    /// Total purity for `id` (owned element or variant base value plus road bonus).
    #[must_use]
    pub fn purity(&self, id: &str) -> f64 {
        let key = id.to_owned();
        let sanitize = |v: f64| if v.is_finite() { v } else { 0.0 };
        let road = sanitize(self.road.get(&key).copied().unwrap_or(0.0));
        let base = if let Some(&b) = self.elements.get(&key) {
            sanitize(b)
        } else {
            sanitize(self.variants.get(&key).copied().unwrap_or(0.0))
        };
        let sum = base + road;
        if sum.is_finite() {
            gmath::norm_zero(sum)
        } else if sum.is_infinite() && sum.is_sign_positive() {
            f64::MAX
        } else {
            0.0
        }
    }

    /// Returns the weakest owned base element in generating-cycle order (or `""` if none).
    #[must_use]
    pub fn weakest_element<'a>(&self, cycle: &'a [String]) -> &'a str {
        let mut best_el = "";
        let mut best_p = f64::MAX;
        for el in cycle {
            if self.elements.contains_key(el) {
                let p = self.purity(el);
                if p.is_finite() && (best_el.is_empty() || p < best_p) {
                    best_el = el.as_str();
                    best_p = p;
                }
            }
        }
        best_el
    }

    /// Recomputes derived variant purities after road purity changes, matching `LinhCan.recompute_derived`.
    pub fn recompute_derived(&mut self, meta: &VariantMeta) {
        let owned_vars: Vec<String> = self.variants.keys().cloned().collect();
        for vid in owned_vars {
            let Some(def) = meta.defs.get(&vid) else {
                self.variants.insert(vid, 0.0);
                continue;
            };
            if def.is_innate {
                let pp = self.geom_mean_rounded(&def.parents);
                let cur = self.variants.get(&vid).copied().unwrap_or(0.0);
                let safe_pp = gmath::norm_zero(if pp.is_finite() { pp.max(0.0) } else { 0.0 });
                if !cur.is_finite() || safe_pp > cur {
                    self.variants.insert(vid, safe_pp);
                } else if cur == 0.0 && cur.is_sign_negative() {
                    self.variants.insert(vid, 0.0);
                }
            } else if def.has_parents_entry {
                let pp = self.geom_mean_rounded(&def.parents);
                self.variants.insert(vid, pp.max(1.0));
            } else if def.requires.is_empty() {
                self.variants.insert(vid, 0.0);
            } else {
                let mean = self.geom_mean(&def.requires);
                let scaled = meta.variant_purity_factor * mean;
                let val = if scaled.is_finite() {
                    gmath::round(scaled)
                } else if scaled.is_infinite() && scaled.is_sign_positive() {
                    f64::MAX
                } else {
                    0.0
                };
                self.variants.insert(vid, val.max(1.0));
            }
        }
    }

    fn geom_mean(&self, ids: &[String]) -> f64 {
        if ids.is_empty() {
            return 0.0;
        }
        if ids.len() == 1 {
            let p = self.purity(&ids[0]);
            return if p.is_finite() && p > 0.0 { p } else { 0.0 };
        }
        let mut prod = 1.0;
        for id in ids {
            let p = self.purity(id);
            if !p.is_finite() || p <= 0.0 {
                return 0.0;
            }
            prod *= p;
        }
        let mean = if prod.is_finite() && prod > 0.0 {
            gmath::pow(prod, 1.0 / (ids.len() as f64))
        } else {
            let sum_ln: f64 = ids.iter().map(|id| gmath::ln(self.purity(id))).sum();
            let avg_ln = sum_ln / (ids.len() as f64);
            let exp_v = gmath::exp(avg_ln);
            if exp_v.is_finite() { exp_v } else { f64::MAX }
        };
        if mean.is_finite() { mean } else { 0.0 }
    }

    fn geom_mean_rounded(&self, ids: &[String]) -> f64 {
        if ids.is_empty() {
            return 0.0;
        }
        if ids.len() == 1 {
            let p = self.purity(&ids[0]);
            return if p.is_finite() && p > 0.0 { p } else { 0.0 };
        }
        let mean = self.geom_mean(ids);
        if mean <= 0.0 || !mean.is_finite() {
            return 0.0;
        }
        let rounded = gmath::round(mean);
        if rounded.is_finite() { rounded } else { 0.0 }
    }
}

/// Variant derivation metadata extracted from `character_elements.json` and `character_attributes.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct VariantRule {
    /// Whether the variant originates innately rather than derived solely from parents.
    pub is_innate: bool,
    /// Whether an explicit `variant_parents` entry exists.
    pub has_parents_entry: bool,
    /// Required base/source elements.
    pub requires: Vec<String>,
    /// Parent elements from `linh_can.variant_parents`.
    pub parents: Vec<String>,
}

/// Shared element-cycle and variant-parent rules loaded from [`GameData`].
#[derive(Debug, Clone, PartialEq)]
pub struct VariantMeta {
    /// Generating cycle order (`["moc", "hoa", "tho", "kim", "thuy"]`).
    pub cycle: Vec<String>,
    /// Variant definitions keyed by variant slug.
    pub defs: OrdMap<String, VariantRule>,
    /// Reverse index: base element -> child variant IDs.
    pub element_children: OrdMap<String, Vec<String>>,
    /// Multiplier for derived non-parent variants (`0.8`).
    pub variant_purity_factor: f64,
    /// Tree scale base for owned element/variant lands (`0.5`).
    pub tree_scale_base: f64,
    /// Tree scale base for absent element/variant lands (`0.25`).
    pub absent_element_tree_scale: f64,
}

impl Default for VariantMeta {
    fn default() -> Self {
        Self {
            cycle: DEFAULT_ELEMENT_CYCLE
                .iter()
                .map(|&s| s.to_owned())
                .collect(),
            defs: OrdMap::new(),
            element_children: OrdMap::new(),
            variant_purity_factor: 0.8,
            tree_scale_base: 0.5,
            absent_element_tree_scale: 0.25,
        }
    }
}

impl VariantMeta {
    /// Extracts element cycle, variant rules, parent mappings, and tree scale bases from [`GameData`].
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut meta = Self::default();
        if !gd.character_elements.cycle.is_empty() {
            meta.cycle = gd.character_elements.cycle.clone();
        }
        if let Some(&v) = gd.character_elements.element_effects.get("tree_scale_base") {
            meta.tree_scale_base = v;
        }
        if let Some(&v) = gd
            .character_elements
            .element_effects
            .get("absent_element_tree_scale")
        {
            meta.absent_element_tree_scale = v;
        }
        for dv in &gd.character_elements.variants {
            let Some(vid) = dv.get("id").and_then(DataVal::as_str) else {
                continue;
            };
            let vid_owned = vid.to_owned();
            if meta.defs.contains_key(&vid_owned) {
                continue;
            }
            let is_innate = dv.get("origin").and_then(DataVal::as_str) == Some("innate");
            let requires = dv
                .get("requires")
                .and_then(DataVal::as_list)
                .map(|list| {
                    list.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            meta.defs.insert(
                vid_owned,
                VariantRule {
                    is_innate,
                    has_parents_entry: false,
                    requires,
                    parents: Vec::new(),
                },
            );
        }
        if let Some(lc_sec) = gd.character_attributes.sections.get("linh_can") {
            if let Some(vpf) = lc_sec
                .get("variant_purity_factor")
                .and_then(DataVal::as_f64)
            {
                meta.variant_purity_factor = vpf;
            }
            if let Some(vp_map) = lc_sec.get("variant_parents").and_then(DataVal::as_map) {
                for (vid, val) in vp_map.iter() {
                    let parents: Vec<String> = val
                        .as_list()
                        .map(|list| {
                            list.iter()
                                .filter_map(DataVal::as_str)
                                .map(str::to_owned)
                                .collect()
                        })
                        .unwrap_or_default();
                    let rule = meta.defs.get_mut(vid);
                    if let Some(r) = rule {
                        r.has_parents_entry = true;
                        r.parents.clone_from(&parents);
                    } else {
                        meta.defs.insert(
                            vid.clone(),
                            VariantRule {
                                is_innate: false,
                                has_parents_entry: true,
                                requires: Vec::new(),
                                parents: parents.clone(),
                            },
                        );
                    }
                    for parent in parents {
                        if let Some(list) = meta.element_children.get_mut(&parent) {
                            if !list.contains(vid) {
                                list.push(vid.clone());
                            }
                        } else {
                            meta.element_children.insert(parent, vec![vid.clone()]);
                        }
                    }
                }
            }
        }
        meta
    }

    /// Returns all known variant IDs in deterministic insertion order.
    #[must_use]
    pub fn variant_ids(&self) -> Vec<String> {
        self.defs.keys().cloned().collect()
    }
}

/// Strips any trailing parenthesized gloss (e.g. `"Sun That Never Sets (Bất Lạc Nhật)"` -> `"Sun That Never Sets"`).
#[must_use]
pub fn base_effect_name(raw: &str) -> &str {
    raw.split(" (").next().unwrap_or(raw).trim()
}

/// Returns `true` iff `template_id` is an accepted respec pill (`"tay_mach_dan"` only, never `"tay_tuy_dan"`).
#[must_use]
pub fn accepts_respec_pill(template_id: &str) -> bool {
    template_id == RESPEC_PILL_ID
}

/// Looks up a Dao Do capability definition (`1..=25`) in `gd.dao_do_capabilities`.
#[must_use]
pub fn capability_def(gd: &GameData, cap_id: u32) -> Option<&DaoDoCapabilityDef> {
    let key = cap_id.to_string();
    gd.dao_do_capabilities.get_by_key(&key).or_else(|| {
        gd.dao_do_capabilities
            .iter()
            .find_map(|(_, _, c)| (c.id == cap_id).then_some(c))
    })
}

/// Reads a numeric parameter from `dao_do_capabilities.json` for `cap_id`.
#[must_use]
pub fn capability_param_f64(gd: &GameData, cap_id: u32, key: &str, default: f64) -> f64 {
    capability_def(gd, cap_id)
        .and_then(|c| c.params.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

/// Extracts all active Dao Do capability IDs held on `person`.
#[must_use]
pub fn person_capabilities(person: &PersonRecord) -> Vec<u32> {
    let mut out = Vec::new();
    let Some(raw) = &person.capabilities else {
        return out;
    };
    let val = DataVal::from_json(raw);
    match val {
        DataVal::List(list) => {
            for item in list {
                if let Some(id) = item.as_i64().and_then(|n| u32::try_from(n).ok())
                    && !out.contains(&id)
                {
                    out.push(id);
                }
            }
        }
        DataVal::Map(map) => {
            for (k, v) in map.iter() {
                if v.as_bool() == Some(true)
                    && let Ok(id) = k.parse::<u32>()
                    && !out.contains(&id)
                {
                    out.push(id);
                }
            }
        }
        _ => {}
    }
    out
}

/// Returns `true` when `person` holds Dao Do capability `cap_id`.
#[must_use]
pub fn has_capability(person: &PersonRecord, cap_id: u32) -> bool {
    person_capabilities(person).contains(&cap_id)
}
