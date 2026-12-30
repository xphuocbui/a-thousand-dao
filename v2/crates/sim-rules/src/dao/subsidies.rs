//! Dao Do point subsidies and breakthrough free-respec token helpers (`T-036`).
//!
//! Covers:
//! - Breakthrough free-respec tokens (`1` granted per major realm breakthrough).
//! - Way Glimpse Insight subsidy (free non-start node points granted upon unlocking a Way via glimpse).
//! - Natal Side-Tree point subsidy (free ranks on the character's attuned `natal_item_id` side-tree).

use sim_core::OrdMap;
use sim_data::{
    DataVal, GameData, ItemRecord, PersonRecord, SideTreeTemplateDef, parse_json_strict,
};

use crate::dao::side_tree::{
    ItemEntryView, META_FREE_SPENT, SideTreeAllocPlan, TREE_PREFIX_ITEM, TechEntryView,
    free_allowance_for_tree, free_spent_in, points_spent_in, refund_item_tree,
    resolve_item_template,
};

/// `person.extras` key storing unspent breakthrough free-respec tokens.
pub const FREE_RESPEC_TOKENS_KEY: &str = "free_respec_tokens";
/// `person.extras` key storing per-Way glimpse insight subsidy state (`{ way_id: { available, spent } }`).
pub const WAY_INSIGHT_SUBSIDY_KEY: &str = "way_insight_subsidy";
/// Free side-tree ranks subsidized on the character's attuned Natal artifact (`natal_item_id`).
pub const NATAL_SIDE_TREE_FREE_ALLOWANCE: u32 = 2;
/// Number of non-start Way nodes subsidized when unlocking a Way via glimpse.
pub const WAY_GLIMPSE_INSIGHT_SUBSIDY_NODES: u32 = 1;

/// Per-Way insight subsidy balance persisted in `person.extras[WAY_INSIGHT_SUBSIDY_KEY]`.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct WaySubsidyBalance {
    /// Total subsidy points granted for this Way.
    pub available: u32,
    /// Subsidy points currently backing allocated non-start nodes in this Way.
    pub spent: u32,
}

impl WaySubsidyBalance {
    /// Remaining unspent subsidy points (`available.saturating_sub(spent)`).
    #[must_use]
    pub const fn remaining(self) -> u32 {
        self.available.saturating_sub(self.spent)
    }
}

/// Returns the character's remaining breakthrough free-respec tokens.
#[must_use]
pub fn free_respec_tokens(person: &PersonRecord) -> u32 {
    person
        .extras
        .get(FREE_RESPEC_TOKENS_KEY)
        .map(DataVal::from_json)
        .and_then(|v| v.as_i64())
        .map_or(0, |n| n.max(0).min(i64::from(u32::MAX)) as u32)
}

/// Persists `count` breakthrough free-respec tokens on `person` (removes the key at `0`).
pub fn set_free_respec_tokens(person: &mut PersonRecord, count: u32) {
    if count == 0 {
        person.extras.shift_remove(FREE_RESPEC_TOKENS_KEY);
    } else if let Ok(val) = parse_json_strict(count.to_string().as_bytes(), FREE_RESPEC_TOKENS_KEY)
    {
        person.extras.insert(FREE_RESPEC_TOKENS_KEY.to_owned(), val);
    }
}

/// Adds `delta` breakthrough free-respec tokens (saturating) and returns the new balance.
pub fn grant_free_respec_tokens(person: &mut PersonRecord, delta: u32) -> u32 {
    let next = free_respec_tokens(person).saturating_add(delta);
    set_free_respec_tokens(person, next);
    next
}

/// Consumes 1 breakthrough free-respec token if available, returning `true` when consumed.
pub fn consume_free_respec_token(person: &mut PersonRecord) -> bool {
    let cur = free_respec_tokens(person);
    if cur == 0 {
        return false;
    }
    set_free_respec_tokens(person, cur - 1);
    true
}

/// Returns `true` iff `tree_id` is `"item:<id>"` matching the character's non-empty `natal_item_id`.
#[must_use]
pub fn is_natal_side_tree(tree_id: &str, natal_item_id: Option<&str>) -> bool {
    let Some(nid) = natal_item_id.map(str::trim).filter(|s| !s.is_empty()) else {
        return false;
    };
    tree_id
        .strip_prefix(TREE_PREFIX_ITEM)
        .is_some_and(|item_id| item_id == nid)
}

/// Free side-tree allowance for `tree_id`, granting [`NATAL_SIDE_TREE_FREE_ALLOWANCE`] to the
/// character's attuned Natal artifact side-tree while preserving technique mastery allowances.
#[must_use]
pub fn free_allowance_for_tree_with_natal(
    gd: &GameData,
    techs: &[TechEntryView],
    tree_id: &str,
    natal_item_id: Option<&str>,
) -> u32 {
    let base = free_allowance_for_tree(gd, techs, tree_id);
    if is_natal_side_tree(tree_id, natal_item_id) {
        base.max(NATAL_SIDE_TREE_FREE_ALLOWANCE)
    } else {
        base
    }
}

/// Remaining unused free points for `tree_id`, accounting for the Natal artifact subsidy.
#[must_use]
pub fn free_remaining_in_with_natal(
    gd: &GameData,
    techs: &[TechEntryView],
    all_ranks: &OrdMap<String, OrdMap<String, u32>>,
    tree_id: &str,
    natal_item_id: Option<&str>,
) -> u32 {
    let allow = free_allowance_for_tree_with_natal(gd, techs, tree_id, natal_item_id);
    let spent = all_ranks.get(&tree_id.to_owned()).map_or(0, free_spent_in);
    allow.saturating_sub(spent)
}

/// Inputs for [`plan_allocate_with_natal`].
#[derive(Debug, Clone, Copy)]
pub struct NatalSideTreeAlloc<'a> {
    /// Known techniques for resolving technique templates and free mastery allowance.
    pub techs: &'a [TechEntryView],
    /// Owned items for resolving artifact templates.
    pub items: &'a [ItemEntryView],
    /// Currently allocated side-tree ranks.
    pub all_ranks: &'a OrdMap<String, OrdMap<String, u32>>,
    /// Available unspent shared Dao Do points.
    pub tree_points: u32,
    /// Target side-tree ID (`"tech:..."` or `"item:..."`).
    pub tree_id: &'a str,
    /// Ordered node IDs to increment by +1 rank.
    pub allocations: &'a [String],
    /// Character's attuned Natal artifact item ID, if any.
    pub natal_item_id: Option<&'a str>,
}

/// Validates side-tree allocation while honoring the Natal artifact free-point subsidy.
pub fn plan_allocate_with_natal(
    gd: &GameData,
    input: &NatalSideTreeAlloc<'_>,
) -> Result<SideTreeAllocPlan, String> {
    let free_rem = free_remaining_in_with_natal(
        gd,
        input.techs,
        input.all_ranks,
        input.tree_id,
        input.natal_item_id,
    );
    crate::dao::side_tree::plan_allocate_with_free_rem(
        gd,
        &crate::dao::side_tree::SideTreeAllocInput {
            techs: input.techs,
            items: input.items,
            all_ranks: input.all_ranks,
            tree_points: input.tree_points,
            tree_id: input.tree_id,
            allocations: input.allocations,
            free_rem,
        },
    )
}

fn read_way_subsidy_entries(person: &PersonRecord) -> OrdMap<String, WaySubsidyBalance> {
    let mut out = OrdMap::new();
    let Some(raw) = person.extras.get(WAY_INSIGHT_SUBSIDY_KEY) else {
        return out;
    };
    let DataVal::Map(map) = DataVal::from_json(raw) else {
        return out;
    };
    for (wid, entry) in map.iter() {
        let available = entry
            .get("available")
            .and_then(DataVal::as_i64)
            .map_or(0, |n| n.max(0).min(i64::from(u32::MAX)) as u32);
        let spent = entry
            .get("spent")
            .and_then(DataVal::as_i64)
            .map_or(0, |n| n.max(0).min(i64::from(u32::MAX)) as u32)
            .min(available);
        if available > 0 || spent > 0 {
            out.insert(wid.clone(), WaySubsidyBalance { available, spent });
        }
    }
    out
}

fn write_way_subsidy_entries(
    person: &mut PersonRecord,
    entries: &OrdMap<String, WaySubsidyBalance>,
) {
    if entries.is_empty() {
        person.extras.shift_remove(WAY_INSIGHT_SUBSIDY_KEY);
        return;
    }
    let mut keys: Vec<&String> = entries.keys().collect();
    keys.sort();
    let mut json = String::from("{");
    for (i, wid) in keys.into_iter().enumerate() {
        let Some(bal) = entries.get(wid) else {
            continue;
        };
        if i > 0 {
            json.push(',');
        }
        let escaped = wid.replace('\\', "\\\\").replace('"', "\\\"");
        json.push_str(&format!(
            "\"{escaped}\":{{\"available\":{},\"spent\":{}}}",
            bal.available, bal.spent
        ));
    }
    json.push('}');
    if let Ok(val) = parse_json_strict(json.as_bytes(), WAY_INSIGHT_SUBSIDY_KEY) {
        person
            .extras
            .insert(WAY_INSIGHT_SUBSIDY_KEY.to_owned(), val);
    }
}

/// Returns the persisted Way Glimpse Insight subsidy balance for `way_id`.
#[must_use]
pub fn way_insight_subsidy_balance(person: &PersonRecord, way_id: &str) -> WaySubsidyBalance {
    read_way_subsidy_entries(person)
        .get(&way_id.to_owned())
        .copied()
        .unwrap_or_default()
}

/// Returns effective subsidy points currently backing `raw_way_cost` in `way_id`.
#[must_use]
pub fn way_insight_subsidy_spent(person: &PersonRecord, way_id: &str, raw_way_cost: u32) -> u32 {
    way_insight_subsidy_balance(person, way_id)
        .spent
        .min(raw_way_cost)
}

/// Sums remaining unspent Way Glimpse Insight subsidy points across `unlocked_ways`.
#[must_use]
pub fn way_insight_subsidy_remaining_total(person: &PersonRecord, unlocked_ways: &[String]) -> u32 {
    unlocked_ways
        .iter()
        .map(|wid| way_insight_subsidy_balance(person, wid).remaining())
        .fold(0_u32, u32::saturating_add)
}

/// Grants `points` of Way Glimpse Insight subsidy to `way_id` when unlocked via glimpse.
pub fn grant_way_insight_subsidy(person: &mut PersonRecord, way_id: &str, points: u32) {
    if points == 0 || way_id.is_empty() {
        return;
    }
    let mut entries = read_way_subsidy_entries(person);
    let key = way_id.to_owned();
    let mut bal = entries.get(&key).copied().unwrap_or_default();
    bal.available = bal.available.max(points);
    entries.insert(key, bal);
    write_way_subsidy_entries(person, &entries);
}

/// Consumes Way Glimpse Insight subsidy toward `cost`, returning `(subsidy_used, shared_cost)`.
pub fn spend_way_insight_subsidy(person: &mut PersonRecord, way_id: &str, cost: u32) -> (u32, u32) {
    let mut entries = read_way_subsidy_entries(person);
    let key = way_id.to_owned();
    let mut bal = entries.get(&key).copied().unwrap_or_default();
    let free_used = cost.min(bal.remaining());
    if free_used > 0 {
        bal.spent = bal.spent.saturating_add(free_used).min(bal.available);
        entries.insert(key, bal);
        write_way_subsidy_entries(person, &entries);
    }
    (free_used, cost.saturating_sub(free_used))
}

/// Computes refund split when unallocating a Way node costing `refund_points` when total
/// non-start cost before removal is `raw_cost_before`.
///
/// Refunds shared points first; only refunds subsidy points (at `0 LT`, no pill/token) once
/// all shared points in that Way have been removed, preventing free-point minting.
#[must_use]
pub fn preview_way_insight_refund(
    person: &PersonRecord,
    way_id: &str,
    refund_points: u32,
    raw_cost_before: u32,
) -> (u32, u32) {
    let sub_spent = way_insight_subsidy_spent(person, way_id, raw_cost_before);
    let shared_spent = raw_cost_before.saturating_sub(sub_spent);
    let shared_refund = refund_points.min(shared_spent);
    let free_refund = refund_points.saturating_sub(shared_refund).min(sub_spent);
    (free_refund, shared_refund)
}

/// Applies a previously computed subsidy refund back to `way_id`'s balance.
pub fn apply_way_insight_refund(person: &mut PersonRecord, way_id: &str, free_refund: u32) {
    if free_refund == 0 {
        return;
    }
    let mut entries = read_way_subsidy_entries(person);
    let key = way_id.to_owned();
    let mut bal = entries.get(&key).copied().unwrap_or_default();
    bal.spent = bal.spent.saturating_sub(free_refund);
    if bal.available == 0 && bal.spent == 0 {
        entries.shift_remove(&key);
    } else {
        entries.insert(key, bal);
    }
    write_way_subsidy_entries(person, &entries);
}

/// Counts unique non-start node IDs in `nodes` (`RC-W5AR3-04`, matches `way.rs::points_spent_in`).
#[must_use]
pub fn count_unique_non_start(nodes: &[u32], start_id: u32) -> u32 {
    let mut seen: Vec<u32> = Vec::new();
    for &nid in nodes {
        if nid != start_id && !seen.contains(&nid) {
            seen.push(nid);
        }
    }
    seen.len() as u32
}

/// Result of revoking the Natal artifact free-point subsidy (`RC-W5AR3-01`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct NatalSubsidyRevokeResult {
    /// Normalized `"item:<id>"` side-tree key.
    pub tree_id: String,
    /// Number of free Natal ranks peeled away (`0` shared points minted).
    pub revoked_free_ranks: u32,
    /// Number of legitimately paid shared ranks preserved in place.
    pub preserved_shared_ranks: u32,
    /// Shared points refunded only if template-less / corrupted fallback erased the tree.
    pub fallback_refunded_shared: u32,
    /// `true` iff `all_ranks` or `tree_points` changed.
    pub mutated: bool,
}

fn json_escape(s: &str) -> String {
    s.replace('\\', "\\\\").replace('"', "\\\"")
}

fn parse_side_tree_ranks_from_person(person: &PersonRecord) -> OrdMap<String, OrdMap<String, u32>> {
    let mut out = OrdMap::new();
    let Some(raw) = person.side_tree_ranks.as_ref() else {
        return out;
    };
    let DataVal::Map(outer) = DataVal::from_json(raw) else {
        return out;
    };
    for (tid, nv) in outer.iter() {
        let DataVal::Map(nodes) = nv else {
            continue;
        };
        let mut inner = OrdMap::new();
        for (nid, rv) in nodes.iter() {
            if let Some(rk) = rv.as_i64().filter(|&n| n >= 0) {
                inner.insert(nid.clone(), rk.min(i64::from(u32::MAX)) as u32);
            }
        }
        out.insert(tid.clone(), inner);
    }
    out
}

fn encode_side_tree_ranks_json(ranks: &OrdMap<String, OrdMap<String, u32>>) -> String {
    let mut tids: Vec<&String> = ranks.keys().collect();
    tids.sort();
    let mut out = String::from("{");
    for (i, tid) in tids.into_iter().enumerate() {
        let Some(nodes) = ranks.get(tid) else {
            continue;
        };
        if i > 0 {
            out.push(',');
        }
        out.push('"');
        out.push_str(&json_escape(tid));
        out.push_str("\":{");
        let mut nids: Vec<&String> = nodes.keys().collect();
        nids.sort();
        for (j, nid) in nids.into_iter().enumerate() {
            let val = nodes.get(nid).copied().unwrap_or(0);
            if j > 0 {
                out.push(',');
            }
            out.push('"');
            out.push_str(&json_escape(nid));
            out.push_str("\":");
            out.push_str(&val.to_string());
        }
        out.push('}');
    }
    out.push('}');
    out
}

fn peel_natal_ranks_dag_safe(
    ranks: &OrdMap<String, u32>,
    free_to_peel: u32,
    tmpl: &SideTreeTemplateDef,
) -> Option<OrdMap<String, u32>> {
    let mut sim = ranks.clone();
    let mut depth: OrdMap<String, u32> = OrdMap::new();
    let mut tmpl_idx: OrdMap<String, usize> = OrdMap::new();
    for (idx, nd) in tmpl.nodes.iter().enumerate() {
        tmpl_idx.insert(nd.id.clone(), idx);
        if nd.parents.is_empty() {
            depth.insert(nd.id.clone(), 0);
        }
    }
    for _ in 0..tmpl.nodes.len() {
        let mut changed = false;
        for nd in &tmpl.nodes {
            if let Some(best_parent) = nd
                .parents
                .iter()
                .filter_map(|p| depth.get(p).copied())
                .min()
            {
                let cand = best_parent.saturating_add(1);
                if depth.get(&nd.id).copied().is_none_or(|c| cand < c) {
                    depth.insert(nd.id.clone(), cand);
                    changed = true;
                }
            }
        }
        if !changed {
            break;
        }
    }
    let mut remaining = free_to_peel;
    let mut unknown_keys: Vec<String> = sim
        .keys()
        .filter(|k| !k.starts_with("__") && !tmpl_idx.contains_key(*k))
        .cloned()
        .collect();
    unknown_keys.sort_by(|a, b| b.cmp(a));
    for k in unknown_keys {
        if remaining == 0 {
            break;
        }
        let rk = sim.get(&k).copied().unwrap_or(0);
        let take = rk.min(remaining);
        if take >= rk {
            sim.shift_remove(&k);
        } else {
            sim.insert(k, rk - take);
        }
        remaining -= take;
    }
    while remaining > 0 {
        let mut best: Option<(u32, usize, String, u32)> = None;
        for (k, &rk) in sim.iter() {
            if k.starts_with("__") || rk == 0 {
                continue;
            }
            let safe = rk >= 2
                || crate::dao::side_tree_conn::check_side_tree_connectivity(tmpl, &sim, k).is_ok();
            if !safe {
                continue;
            }
            let key_tuple = (
                depth.get(k).copied().unwrap_or(0),
                tmpl_idx.get(k).copied().unwrap_or(0),
                k.as_str(),
            );
            let is_better = best
                .as_ref()
                .is_none_or(|(bd, bi, bk, _)| key_tuple > (*bd, *bi, bk.as_str()));
            if is_better {
                best = Some((key_tuple.0, key_tuple.1, k.clone(), rk));
            }
        }
        let (_, _, pick, rk) = best?;
        if rk <= 1 {
            sim.shift_remove(&pick);
        } else {
            sim.insert(pick, rk - 1);
        }
        remaining -= 1;
    }
    sim.shift_remove(&META_FREE_SPENT.to_owned());
    Some(sim)
}

/// Revokes the Natal free-point subsidy on `old_natal_id` via deterministic DAG-safe deepest-leaf
/// peeling, preserving all legitimately paid shared ranks in place with `+0` `tree_points`.
/// Falls back to [`refund_item_tree`] only when `tmpl` is `None` or the tree is disconnected.
pub fn revoke_natal_side_tree_subsidy(
    all_ranks: &mut OrdMap<String, OrdMap<String, u32>>,
    tree_points: &mut u32,
    old_natal_id: &str,
    tmpl: Option<&SideTreeTemplateDef>,
) -> NatalSubsidyRevokeResult {
    let trimmed = old_natal_id.trim();
    let clean = trimmed.strip_prefix(TREE_PREFIX_ITEM).unwrap_or(trimmed);
    if clean.is_empty() {
        return NatalSubsidyRevokeResult::default();
    }
    let tree_id = format!("{TREE_PREFIX_ITEM}{clean}");
    let Some(ranks) = all_ranks.get(&tree_id).cloned() else {
        return NatalSubsidyRevokeResult {
            tree_id,
            ..NatalSubsidyRevokeResult::default()
        };
    };
    let total = points_spent_in(&ranks);
    let free_spent = free_spent_in(&ranks);
    let shared = total.saturating_sub(free_spent);
    let meta_key = META_FREE_SPENT.to_owned();
    if free_spent == 0 {
        let had_spurious_meta = ranks.contains_key(&meta_key);
        if had_spurious_meta {
            let mut next = ranks;
            next.shift_remove(&meta_key);
            if total == 0 {
                all_ranks.shift_remove(&tree_id);
            } else {
                all_ranks.insert(tree_id.clone(), next);
            }
        }
        return NatalSubsidyRevokeResult {
            tree_id,
            preserved_shared_ranks: shared,
            mutated: had_spurious_meta,
            ..NatalSubsidyRevokeResult::default()
        };
    }
    if shared == 0 {
        all_ranks.shift_remove(&tree_id);
        return NatalSubsidyRevokeResult {
            tree_id,
            revoked_free_ranks: free_spent,
            mutated: true,
            ..NatalSubsidyRevokeResult::default()
        };
    }
    if let Some(t) = tmpl
        && let Some(peeled) = peel_natal_ranks_dag_safe(&ranks, free_spent, t)
    {
        let has_ranks = peeled.iter().any(|(k, &v)| !k.starts_with("__") && v > 0);
        if has_ranks {
            all_ranks.insert(tree_id.clone(), peeled);
        } else {
            all_ranks.shift_remove(&tree_id);
        }
        return NatalSubsidyRevokeResult {
            tree_id,
            revoked_free_ranks: free_spent,
            preserved_shared_ranks: shared,
            mutated: true,
            ..NatalSubsidyRevokeResult::default()
        };
    }
    let fallback = refund_item_tree(all_ranks, tree_points, clean);
    NatalSubsidyRevokeResult {
        tree_id,
        revoked_free_ranks: free_spent,
        fallback_refunded_shared: fallback.refunded_points,
        mutated: fallback.removed,
        ..NatalSubsidyRevokeResult::default()
    }
}

/// Convenience `PersonRecord` wrapper for [`revoke_natal_side_tree_subsidy`] (`RC-W5AR3-01`).
pub fn revoke_natal_side_tree_subsidy_on_person(
    person: &mut PersonRecord,
    old_natal_id: &str,
    item: Option<&ItemRecord>,
    gd: Option<&GameData>,
) -> NatalSubsidyRevokeResult {
    if old_natal_id.trim().is_empty() || person.side_tree_ranks.is_none() {
        return NatalSubsidyRevokeResult::default();
    }
    let mut all_ranks = parse_side_tree_ranks_from_person(person);
    let mut tree_points = person.tree_points.unwrap_or(0).max(0) as u32;
    let tmpl = match (gd, item) {
        (Some(data), Some(it)) => {
            let view = ItemEntryView {
                id: it.id.clone(),
                name: it.name.clone().unwrap_or_default(),
                kind: it.kind.clone().unwrap_or_default(),
                named: it.named.clone(),
                base: it.base.clone().unwrap_or_default(),
                family: it.family_id.clone().unwrap_or_default(),
                grade: it.grade.unwrap_or(0).max(0) as u32,
                side_tree_template: it
                    .extras
                    .get("side_tree_template")
                    .map(DataVal::from_json)
                    .and_then(|v| v.as_str().map(str::to_owned))
                    .filter(|s| !s.is_empty()),
                destroyed: it
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null()),
                owner_id: it.owner_id.clone().unwrap_or_default(),
                consigned: it.consigned.unwrap_or(false),
                consignor_id: it.consignor_id.clone(),
            };
            resolve_item_template(data, &view)
        }
        _ => None,
    };
    let res = revoke_natal_side_tree_subsidy(&mut all_ranks, &mut tree_points, old_natal_id, tmpl);
    if res.mutated {
        if all_ranks.is_empty() {
            person.side_tree_ranks = None;
        } else {
            let json = encode_side_tree_ranks_json(&all_ranks);
            if let Ok(val) = parse_json_strict(json.as_bytes(), "side_tree_ranks") {
                person.side_tree_ranks = Some(val);
            }
        }
        if res.fallback_refunded_shared > 0 {
            person.tree_points = Some(i64::from(tree_points));
        }
    }
    res
}
