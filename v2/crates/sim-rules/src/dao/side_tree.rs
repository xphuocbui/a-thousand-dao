//! Artifact and cultivation-technique Side-Trees (10 reusable templates).
//!
//! Tracks exact `__free_spent__` metadata inside each tree rank map so free Technique
//! Mastery points at layer 3/6 are never conflated with shared Dao Do points, gates
//! activation on `slotted_cong_phap` and caller-supplied `controlled_items`, and
//! provides idempotent `refund_item_tree` strictly for permanent ownership loss.

use std::collections::VecDeque;

use sim_core::OrdMap;
use sim_data::{GameData, SideTreeTemplateDef};

use crate::dao::tree::respec_unit_cost_lt;
use crate::dao::{RESPEC_PILL_ID, ScaledMod};

/// Prefix identifying technique side-tree keys (`"tech:<tech_key>"`).
pub const TREE_PREFIX_TECH: &str = "tech:";
/// Prefix identifying item side-tree keys (`"item:<item_id>"`).
pub const TREE_PREFIX_ITEM: &str = "item:";
/// Reserved metadata key tracking free Technique Mastery points spent inside a tree rank map.
pub const META_FREE_SPENT: &str = "__free_spent__";
/// Kind string for technique side-trees.
pub const KIND_TECHNIQUE: &str = "technique";
/// Kind string for item side-trees.
pub const KIND_ITEM: &str = "item";

/// Lightweight technique snapshot passed in by callers (zero `sim-state` coupling).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct TechEntryView {
    /// Character technique slot key.
    pub key: String,
    /// Canonical technique template ID.
    pub tech_id: String,
    /// Technique kind (`"main"`, `"body"`, etc.).
    pub tech_kind: String,
    /// Display name.
    pub name: String,
    /// Current cultivated layer.
    pub layer: u32,
    /// Element names attached to the technique.
    pub names: Vec<String>,
    /// Optional explicit side-tree template override.
    pub side_tree_template: Option<String>,
}

/// Lightweight item snapshot passed in by callers (zero `sim-state` / `sim-combat` coupling).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ItemEntryView {
    /// Unique item instance ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Item kind (`"artifact"`, `"pill"`, etc.).
    pub kind: String,
    /// Optional named item template ID.
    pub named: Option<String>,
    /// Base weapon/gear slug.
    pub base: String,
    /// Family slug.
    pub family: String,
    /// Numeric grade (`1..=5`).
    pub grade: u32,
    /// Optional explicit side-tree template override.
    pub side_tree_template: Option<String>,
    /// Whether the item has been destroyed.
    pub destroyed: bool,
    /// Current owner person ID (or `"claim:..."` escrow key).
    pub owner_id: String,
    /// Whether the item is actively consigned in auction escrow.
    pub consigned: bool,
    /// Optional consignor ID when held in auction escrow.
    pub consignor_id: Option<String>,
}

/// Descriptor for one side-tree currently held on a character.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SideTreeDescriptor {
    /// Full tree key (`"tech:<key>"` or `"item:<id>"`).
    pub tree_id: String,
    /// `"technique"` or `"item"`.
    pub kind: &'static str,
    /// Underlying technique key or item ID.
    pub source_id: String,
    /// Display name.
    pub name: String,
    /// Resolved template ID.
    pub template_id: String,
    /// Whether this tree's bonuses are active under the live loadout.
    pub active: bool,
    /// Total node ranks invested (excludes `__` metadata keys).
    pub points_spent: u32,
    /// Free Technique Mastery allowance earned for this tree (`0` for items).
    pub free_allowance: u32,
    /// Unused free Technique Mastery points remaining.
    pub free_remaining: u32,
}

/// Pure plan returned when allocating steps inside a side-tree.
#[derive(Debug, Clone, PartialEq)]
pub struct SideTreeAllocPlan {
    /// Full tree key.
    pub tree_id: String,
    /// Shared Dao Do points to debit from `tree_points`.
    pub shared_cost: u32,
    /// Free Technique Mastery points consumed from allowance.
    pub free_used: u32,
    /// Updated rank map including `__free_spent__`.
    pub final_ranks: OrdMap<String, u32>,
}

/// Pure plan returned when unallocating one rank from a side-tree node.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SideTreeRespecPlan {
    /// Full tree key.
    pub tree_id: String,
    /// Node ID being reduced.
    pub node_id: String,
    /// Rank after removing 1 step.
    pub next_rank: u32,
    /// `true` when refunding a shared Dao Do point (`+1`), `false` when returning a free point.
    pub refunds_shared: bool,
    /// Linh Thach cost (`0` when returning a free point).
    pub cost_lt: i64,
    /// Accepted respec pill ID (`"tay_mach_dan"`).
    pub pill_id: &'static str,
}

/// Result of permanently refunding an item side-tree.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RefundResult {
    /// Normalized tree key (`"item:<id>"`).
    pub tree_id: String,
    /// Shared Dao Do points returned (`0` on duplicate/idempotent call).
    pub refunded_points: u32,
    /// `true` iff the entry existed and was erased.
    pub removed: bool,
}

/// Result of reconciling orphaned item side-trees against owned/escrowed items.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ReconcileResult {
    /// Number of orphaned trees removed.
    pub refunded_trees: u32,
    /// Total shared Dao Do points returned.
    pub refunded_points: u32,
    /// Removed tree IDs in sorted order.
    pub removed_tree_ids: Vec<String>,
}

/// Resolves the side-tree template ID for a cultivated technique.
#[must_use]
pub fn resolve_tech_template_id<'a>(gd: &'a GameData, tech: &TechEntryView) -> Option<&'a str> {
    let st = &gd.dao_do_side_trees;
    if st.templates.is_empty() {
        return None;
    }
    if let Some(ref explicit) = tech.side_tree_template
        && let Some((k, _)) = st.templates.iter().find(|(tk, _)| *tk == explicit)
    {
        return Some(k.as_str());
    }
    if let Some(bound) = st
        .tech_bindings
        .get(&tech.key)
        .filter(|b| st.templates.contains_key(*b))
        .or_else(|| {
            st.tech_bindings
                .get(&tech.tech_id)
                .filter(|b| st.templates.contains_key(*b))
        })
    {
        return Some(bound.as_str());
    }
    if tech.tech_kind == "body"
        && let Some((k, _)) = st
            .templates
            .iter()
            .find(|(tk, _)| tk.as_str() == "tech_body")
    {
        return Some(k.as_str());
    }
    for el in &tech.names {
        let cand = format!("tech_{el}");
        if let Some((k, _)) = st.templates.iter().find(|(tk, _)| **tk == cand) {
            return Some(k.as_str());
        }
    }
    st.templates
        .iter()
        .find(|(tk, _)| tk.as_str() == "tech_general")
        .map(|(k, _)| k.as_str())
}

/// Resolves the side-tree template ID for an artifact item, or `None` if ineligible.
#[must_use]
pub fn resolve_item_template_id<'a>(gd: &'a GameData, item: &ItemEntryView) -> Option<&'a str> {
    if item.id.is_empty() || item.destroyed {
        return None;
    }
    let st = &gd.dao_do_side_trees;
    if st.templates.is_empty() {
        return None;
    }
    if let Some(ref explicit) = item.side_tree_template
        && let Some((k, _)) = st.templates.iter().find(|(tk, _)| *tk == explicit)
    {
        return Some(k.as_str());
    }
    if item.kind != "artifact" {
        return None;
    }
    let named_id = item.named.as_deref().unwrap_or("");
    if !named_id.is_empty()
        && let Some(bound) = st.item_bindings.get(&named_id.to_owned())
        && st.templates.contains_key(bound)
    {
        return Some(bound.as_str());
    }
    let is_named = !named_id.is_empty();
    let named_def = if is_named {
        gd.named_items.get_by_key(named_id)
    } else {
        None
    };
    if !is_named && item.grade < st.min_item_grade_for_tree {
        return None;
    }
    let base = if !item.base.is_empty() {
        item.base.as_str()
    } else {
        named_def.map_or("", |d| d.base.as_str())
    };
    let family = if !item.family.is_empty() {
        item.family.as_str()
    } else {
        named_def.map_or("", |d| d.family.as_str())
    };
    if !base.is_empty()
        && let Some(bt) = st.item_base_templates.get(base)
        && (bt == "item_blade" || bt == "item_defence")
        && st.templates.contains_key(bt)
    {
        return Some(bt.as_str());
    }
    if !family.is_empty()
        && let Some(ft) = st.item_family_templates.get(family)
        && st.templates.contains_key(ft)
    {
        return Some(ft.as_str());
    }
    if !base.is_empty()
        && let Some(bt) = st.item_base_templates.get(base)
        && st.templates.contains_key(bt)
    {
        return Some(bt.as_str());
    }
    st.templates
        .iter()
        .find(|(tk, _)| tk.as_str() == "item_vessel")
        .map(|(k, _)| k.as_str())
}

/// Sums invested node ranks inside one side-tree map, strictly ignoring `"__*"` metadata keys.
#[must_use]
pub fn points_spent_in(ranks: &OrdMap<String, u32>) -> u32 {
    ranks
        .iter()
        .filter(|(k, _)| !k.starts_with("__"))
        .map(|(_, &v)| v)
        .sum()
}

/// Sums invested node ranks across all side-trees, excluding `"__*"` metadata keys.
#[must_use]
pub fn points_spent_total(all_ranks: &OrdMap<String, OrdMap<String, u32>>) -> u32 {
    all_ranks.values().map(points_spent_in).sum()
}

/// Returns the actual free Technique Mastery points spent inside `ranks`, clamped to `points_spent_in`.
#[must_use]
pub fn free_spent_in(ranks: &OrdMap<String, u32>) -> u32 {
    let raw = ranks.get(&META_FREE_SPENT.to_owned()).copied().unwrap_or(0);
    raw.min(points_spent_in(ranks))
}

/// Returns the free Technique Mastery point allowance for `tree_id` (`1` at layer >= 3, `2` at >= 6; items = `0`).
#[must_use]
pub fn free_allowance_for_tree(gd: &GameData, techs: &[TechEntryView], tree_id: &str) -> u32 {
    let Some(tech_key) = tree_id.strip_prefix(TREE_PREFIX_TECH) else {
        return 0;
    };
    let Some(tech) = techs.iter().find(|t| t.key == tech_key) else {
        return 0;
    };
    let st = &gd.dao_do_side_trees;
    let max_per = st.free_mastery_allowance_max_per_tree;
    let mut grant = 0_u32;
    for (&req_layer, &allow) in st.free_mastery_allowance_by_tech_layer.iter() {
        if req_layer > 0 && tech.layer >= req_layer {
            grant = grant.max(allow);
        }
    }
    grant.min(max_per)
}

/// Returns remaining unused free Technique Mastery points for `tree_id`.
#[must_use]
pub fn free_remaining_in(
    gd: &GameData,
    techs: &[TechEntryView],
    all_ranks: &OrdMap<String, OrdMap<String, u32>>,
    tree_id: &str,
) -> u32 {
    let allow = free_allowance_for_tree(gd, techs, tree_id);
    let spent = all_ranks.get(&tree_id.to_owned()).map_or(0, free_spent_in);
    allow.saturating_sub(spent)
}

/// Returns shared Dao Do points actually paid inside one side-tree (`points_spent_in - free_spent_in`).
#[must_use]
pub fn shared_points_spent_in(ranks: &OrdMap<String, u32>) -> u32 {
    points_spent_in(ranks).saturating_sub(free_spent_in(ranks))
}

/// Returns shared Dao Do points spent across all side-trees (for shared pool conservation).
#[must_use]
pub fn shared_points_spent_total(all_ranks: &OrdMap<String, OrdMap<String, u32>>) -> u32 {
    all_ranks.values().map(shared_points_spent_in).sum()
}

/// Returns `true` iff `tree_id` is active under the live loadout.
///
/// Technique trees require membership in `slotted_cong_phap`. Item trees require intact
/// ownership, being equipped, and membership in `controlled_items` (overflow stays dormant).
#[must_use]
pub fn is_tree_active(
    owner_id: &str,
    tree_id: &str,
    slotted_cong_phap: &[String],
    equipped_ids: &[String],
    controlled_items: &[String],
    items: &[ItemEntryView],
) -> bool {
    if let Some(tech_key) = tree_id.strip_prefix(TREE_PREFIX_TECH) {
        return slotted_cong_phap.iter().any(|s| s == tech_key);
    }
    if let Some(item_id) = tree_id.strip_prefix(TREE_PREFIX_ITEM) {
        let Some(item) = items.iter().find(|i| i.id == item_id) else {
            return false;
        };
        if item.destroyed || item.owner_id != owner_id {
            return false;
        }
        return equipped_ids.iter().any(|e| e == item_id)
            && controlled_items.iter().any(|c| c == item_id);
    }
    false
}

/// Active-loadout context passed into side-tree queries (keeps zero `sim-combat` cycle).
#[derive(Debug, Clone, Copy)]
pub struct LoadoutView<'a> {
    /// Owning character ID.
    pub owner_id: &'a str,
    /// Cultivated techniques on the character.
    pub techs: &'a [TechEntryView],
    /// Items owned by the character (including overflow or escrowed items).
    pub items: &'a [ItemEntryView],
    /// Currently slotted `CongPhap` technique keys.
    pub slotted_cong_phap: &'a [String],
    /// Currently equipped item IDs.
    pub equipped_ids: &'a [String],
    /// Actively controlled item IDs computed by caller (overflow excluded).
    pub controlled_items: &'a [String],
    /// Allocated side-tree rank maps (`tree_id -> (node_id | "__free_spent__" -> val)`).
    pub all_ranks: &'a OrdMap<String, OrdMap<String, u32>>,
}

/// Builds descriptors for all side-trees held on a character (slotted techniques first, then equipped items).
#[must_use]
pub fn trees_for(gd: &GameData, loadout: &LoadoutView<'_>) -> Vec<SideTreeDescriptor> {
    let mut out = Vec::new();
    let mut sorted_techs: Vec<&TechEntryView> = loadout.techs.iter().collect();
    sorted_techs.sort_by(|a, b| {
        let pa = loadout.slotted_cong_phap.iter().position(|s| s == &a.key);
        let pb = loadout.slotted_cong_phap.iter().position(|s| s == &b.key);
        match (pa, pb) {
            (Some(ia), Some(ib)) => ia.cmp(&ib),
            (Some(_), None) => std::cmp::Ordering::Less,
            (None, Some(_)) => std::cmp::Ordering::Greater,
            (None, None) => a.key.cmp(&b.key),
        }
    });
    for tech in sorted_techs {
        let Some(tmpl_id) = resolve_tech_template_id(gd, tech) else {
            continue;
        };
        let tree_id = format!("{TREE_PREFIX_TECH}{}", tech.key);
        let active = loadout.slotted_cong_phap.iter().any(|s| s == &tech.key);
        let spent = loadout.all_ranks.get(&tree_id).map_or(0, points_spent_in);
        let free_allowance = free_allowance_for_tree(gd, loadout.techs, &tree_id);
        let free_remaining = free_remaining_in(gd, loadout.techs, loadout.all_ranks, &tree_id);
        out.push(SideTreeDescriptor {
            tree_id,
            kind: KIND_TECHNIQUE,
            source_id: tech.key.clone(),
            name: tech.name.clone(),
            template_id: tmpl_id.to_owned(),
            active,
            points_spent: spent,
            free_allowance,
            free_remaining,
        });
    }
    let mut sorted_items: Vec<&ItemEntryView> = loadout
        .items
        .iter()
        .filter(|it| !it.destroyed && it.owner_id == loadout.owner_id)
        .collect();
    sorted_items.sort_by(|a, b| {
        let ea = loadout.equipped_ids.iter().any(|e| e == &a.id);
        let eb = loadout.equipped_ids.iter().any(|e| e == &b.id);
        eb.cmp(&ea).then_with(|| a.id.cmp(&b.id))
    });
    for item in sorted_items {
        let Some(tmpl_id) = resolve_item_template_id(gd, item) else {
            continue;
        };
        let tree_id = format!("{TREE_PREFIX_ITEM}{}", item.id);
        let active = loadout.equipped_ids.iter().any(|e| e == &item.id)
            && loadout.controlled_items.iter().any(|c| c == &item.id);
        let spent = loadout.all_ranks.get(&tree_id).map_or(0, points_spent_in);
        out.push(SideTreeDescriptor {
            tree_id,
            kind: KIND_ITEM,
            source_id: item.id.clone(),
            name: item.name.clone(),
            template_id: tmpl_id.to_owned(),
            active,
            points_spent: spent,
            free_allowance: 0,
            free_remaining: 0,
        });
    }
    out
}

/// Validates an ordered all-or-nothing batch of +1 rank allocations inside `tree_id`,
/// consuming free Technique Mastery allowance first and recording `__free_spent__`.
pub fn plan_allocate(
    gd: &GameData,
    techs: &[TechEntryView],
    items: &[ItemEntryView],
    all_ranks: &OrdMap<String, OrdMap<String, u32>>,
    tree_points: u32,
    tree_id: &str,
    allocations: &[String],
) -> Result<SideTreeAllocPlan, String> {
    if allocations.is_empty() {
        return Err("No side-tree allocations specified.".to_owned());
    }
    let tmpl = resolve_template_for_tree(gd, techs, items, tree_id)
        .ok_or_else(|| format!("Side tree '{tree_id}' is not available."))?;
    let total_steps = allocations.len() as u32;
    let free_rem = free_remaining_in(gd, techs, all_ranks, tree_id);
    let free_used = total_steps.min(free_rem);
    let shared_cost = total_steps - free_used;
    if shared_cost > tree_points {
        return Err(format!(
            "Plan costs {shared_cost} shared points ({free_used} free); only {tree_points} available."
        ));
    }
    let mut sim = all_ranks
        .get(&tree_id.to_owned())
        .cloned()
        .unwrap_or_default();
    let prev_free = free_spent_in(&sim);
    for nid in allocations {
        let node = tmpl
            .nodes
            .iter()
            .find(|n| &n.id == nid)
            .ok_or_else(|| format!("Unknown side-tree node '{nid}'."))?;
        let max_rank = node.max_rank.max(1);
        let cur_rank = sim.get(nid).copied().unwrap_or(0);
        if cur_rank >= max_rank {
            return Err(format!(
                "Node '{}' is already at max rank ({cur_rank}/{max_rank}).",
                node.name
            ));
        }
        if !node.parents.is_empty()
            && !node
                .parents
                .iter()
                .any(|p| sim.get(p).copied().unwrap_or(0) >= 1)
        {
            return Err(format!(
                "Node '{}' requires an adjacent parent node first.",
                node.name
            ));
        }
        sim.insert(nid.clone(), cur_rank + 1);
    }
    let new_free = prev_free + free_used;
    if new_free > 0 {
        sim.insert(META_FREE_SPENT.to_owned(), new_free);
    } else {
        sim.shift_remove(&META_FREE_SPENT.to_owned());
    }
    Ok(SideTreeAllocPlan {
        tree_id: tree_id.to_owned(),
        shared_cost,
        free_used,
        final_ranks: sim,
    })
}

/// Previews unallocating 1 rank from `node_id` in `tree_id` with DAG connectivity enforcement.
pub fn preview_respec(
    gd: &GameData,
    techs: &[TechEntryView],
    items: &[ItemEntryView],
    all_ranks: &OrdMap<String, OrdMap<String, u32>>,
    realm_index: u32,
    tree_id: &str,
    node_id: &str,
) -> Result<SideTreeRespecPlan, String> {
    let tmpl = resolve_template_for_tree(gd, techs, items, tree_id)
        .ok_or_else(|| format!("Side tree '{tree_id}' is not available."))?;
    let ranks = all_ranks
        .get(&tree_id.to_owned())
        .ok_or_else(|| format!("Node '{node_id}' has no allocated ranks."))?;
    let cur_rank = ranks.get(&node_id.to_owned()).copied().unwrap_or(0);
    if cur_rank == 0 {
        return Err(format!("Node '{node_id}' has no allocated ranks."));
    }
    if !tmpl.nodes.iter().any(|n| n.id == node_id) {
        return Err(format!("Unknown side-tree node '{node_id}'."));
    }
    if cur_rank == 1 {
        check_side_tree_connectivity(tmpl, ranks, node_id)?;
    }
    let refunds_shared = shared_points_spent_in(ranks) > 0;
    let cost_lt = if refunds_shared {
        respec_unit_cost_lt(realm_index, Some(gd))
    } else {
        0
    };
    Ok(SideTreeRespecPlan {
        tree_id: tree_id.to_owned(),
        node_id: node_id.to_owned(),
        next_rank: cur_rank - 1,
        refunds_shared,
        cost_lt,
        pill_id: RESPEC_PILL_ID,
    })
}

/// Permanently refunds an item side-tree on sale, gift, transfer, or destruction.
///
/// Idempotent: calling twice returns `refunded_points: 0, removed: false`.
/// Never call on temporary unequip!
pub fn refund_item_tree(
    all_ranks: &mut OrdMap<String, OrdMap<String, u32>>,
    tree_points: &mut u32,
    item_id: &str,
) -> RefundResult {
    let trimmed = item_id.trim();
    let clean = trimmed.strip_prefix(TREE_PREFIX_ITEM).unwrap_or(trimmed);
    let tree_id = if clean.is_empty() {
        String::new()
    } else {
        format!("{TREE_PREFIX_ITEM}{clean}")
    };
    if tree_id.is_empty() {
        return RefundResult {
            tree_id,
            refunded_points: 0,
            removed: false,
        };
    }
    let Some(removed_ranks) = all_ranks.shift_remove(&tree_id) else {
        return RefundResult {
            tree_id,
            refunded_points: 0,
            removed: false,
        };
    };
    let refunded = shared_points_spent_in(&removed_ranks);
    *tree_points = tree_points.saturating_add(refunded);
    RefundResult {
        tree_id,
        refunded_points: refunded,
        removed: true,
    }
}

/// Idempotently refunds every `"item:<id>"` tree whose item is missing, destroyed, or no longer
/// owned (preserving auction consignment escrow and `claim:*:<owner_id>` escrow).
pub fn reconcile_orphaned_item_trees(
    owner_id: &str,
    all_ranks: &mut OrdMap<String, OrdMap<String, u32>>,
    tree_points: &mut u32,
    items: &[ItemEntryView],
) -> ReconcileResult {
    let mut keys: Vec<String> = all_ranks
        .keys()
        .filter(|k| k.starts_with(TREE_PREFIX_ITEM))
        .cloned()
        .collect();
    keys.sort();
    let mut out = ReconcileResult::default();
    let claim_suffix = format!(":{owner_id}");
    for tid in keys {
        let iid = &tid[TREE_PREFIX_ITEM.len()..];
        let orphaned = match items.iter().find(|it| it.id == iid) {
            None => true,
            Some(it) => {
                let in_escrow = (it.consigned && it.consignor_id.as_deref() == Some(owner_id))
                    || (it.owner_id.starts_with("claim:") && it.owner_id.ends_with(&claim_suffix));
                it.destroyed || (it.owner_id != owner_id && !in_escrow)
            }
        };
        if orphaned {
            let r = refund_item_tree(all_ranks, tree_points, iid);
            if r.removed {
                out.refunded_trees += 1;
                out.refunded_points += r.refunded_points;
                out.removed_tree_ids.push(r.tree_id);
            }
        }
    }
    out
}

/// Collects all active side-tree modifiers in deterministic sorted tree-ID order.
#[must_use]
pub fn collect_mods(gd: &GameData, loadout: &LoadoutView<'_>) -> Vec<ScaledMod> {
    let mut out = Vec::new();
    let mut tids: Vec<String> = loadout.all_ranks.keys().cloned().collect();
    tids.sort();
    for tid in tids {
        if !is_tree_active(
            loadout.owner_id,
            &tid,
            loadout.slotted_cong_phap,
            loadout.equipped_ids,
            loadout.controlled_items,
            loadout.items,
        ) {
            continue;
        }
        let Some(ranks) = loadout.all_ranks.get(&tid) else {
            continue;
        };
        let Some(tmpl) = resolve_template_for_tree(gd, loadout.techs, loadout.items, &tid) else {
            continue;
        };
        let tree_name = if let Some(tk) = tid.strip_prefix(TREE_PREFIX_TECH) {
            loadout
                .techs
                .iter()
                .find(|t| t.key == tk)
                .map_or(tk, |t| &t.name)
        } else if let Some(iid) = tid.strip_prefix(TREE_PREFIX_ITEM) {
            loadout
                .items
                .iter()
                .find(|i| i.id == iid)
                .map_or(iid, |i| &i.name)
        } else {
            continue;
        };
        for nd in &tmpl.nodes {
            let max_rank = nd.max_rank.max(1);
            let rk = ranks.get(&nd.id).copied().unwrap_or(0).min(max_rank);
            if rk == 0 {
                continue;
            }
            let src = format!("Side-Tree: {tree_name} — {} R{rk}", nd.name);
            for m in &nd.mods {
                let val = m.value * f64::from(rk);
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

fn resolve_template_for_tree<'a>(
    gd: &'a GameData,
    techs: &[TechEntryView],
    items: &[ItemEntryView],
    tree_id: &str,
) -> Option<&'a SideTreeTemplateDef> {
    let tid = if let Some(tk) = tree_id.strip_prefix(TREE_PREFIX_TECH) {
        let tech = techs.iter().find(|t| t.key == tk)?;
        resolve_tech_template_id(gd, tech)?
    } else {
        let iid = tree_id.strip_prefix(TREE_PREFIX_ITEM)?;
        let item = items.iter().find(|i| i.id == iid)?;
        resolve_item_template_id(gd, item)?
    };
    gd.dao_do_side_trees.templates.get(&tid.to_owned())
}

fn check_side_tree_connectivity(
    tmpl: &SideTreeTemplateDef,
    ranks: &OrdMap<String, u32>,
    removing_id: &str,
) -> Result<(), String> {
    let mut children: OrdMap<String, Vec<&str>> = OrdMap::new();
    let mut roots: Vec<&str> = Vec::new();
    for nd in &tmpl.nodes {
        if nd.parents.is_empty() {
            roots.push(&nd.id);
        } else {
            for p in &nd.parents {
                if let Some(list) = children.get_mut(p) {
                    list.push(&nd.id);
                } else {
                    children.insert(p.clone(), vec![&nd.id]);
                }
            }
        }
    }
    let remain: Vec<&str> = ranks
        .iter()
        .filter(|(k, v)| !k.starts_with("__") && k.as_str() != removing_id && **v >= 1)
        .map(|(k, _)| k.as_str())
        .collect();
    if remain.is_empty() {
        return Ok(());
    }
    let mut visited: Vec<&str> = Vec::new();
    let mut q = VecDeque::new();
    for rid in roots {
        if remain.contains(&rid) && !visited.contains(&rid) {
            visited.push(rid);
            q.push_back(rid);
        }
    }
    while let Some(cur) = q.pop_front() {
        if let Some(ch_list) = children.get(&cur.to_owned()) {
            for &ch in ch_list {
                if remain.contains(&ch) && !visited.contains(&ch) {
                    visited.push(ch);
                    q.push_back(ch);
                }
            }
        }
    }
    if visited.len() < remain.len() {
        return Err(format!(
            "Unallocating '{removing_id}' would disconnect {} downstream side-tree node(s).",
            remain.len() - visited.len()
        ));
    }
    Ok(())
}
