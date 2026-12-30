//! Allocation planning, subtree BFS respec with orphan-mastery guard, and concave respec curve.

use std::collections::VecDeque;

use sim_core::{OrdMap, gmath};
use sim_data::GameData;

use crate::dao::mastery::MasteryIndex;
use crate::dao::tree::{
    DaoDoBitset, DaoDoGraph, NODE_FLAG_GATED, NodeIx, NodeKind, rival_cap_conflict,
};
use crate::dao::{
    AllocatePlan, DEFAULT_RESPEC_COST_LT_BY_REALM, DEFAULT_RESPEC_LINEAR_TAIL,
    DEFAULT_RESPEC_LOG_DIV, DEFAULT_RESPEC_LOG_SCALE, DEFAULT_RESPEC_PILL_KNEE,
    DEFAULT_RESPEC_PILL_LOG_DIV, DEFAULT_RESPEC_SUBTREE_KNEE, RESPEC_PILL_ID, RespecPlan,
    RootState, VariantMeta,
};

/// Request parameters for [`DaoDoGraph::plan_allocate`].
#[derive(Debug, Clone, Copy)]
pub struct AllocateRequest<'a> {
    /// Currently allocated raw node IDs.
    pub open_ids: &'a [u32],
    /// Available unspent shared points.
    pub tree_points: u32,
    /// Character cultivation realm index (`0..=4`).
    pub realm_index: u32,
    /// Currently held capability IDs.
    pub held_caps: &'a [u32],
    /// Spiritual root state for Chaos gate checks.
    pub root: &'a RootState,
    /// Target raw node ID to allocate.
    pub node_id: u32,
}

/// Request parameters for [`DaoDoGraph::preview_respec_subtree`].
#[derive(Debug, Clone, Copy)]
pub struct RespecRequest<'a> {
    /// Currently allocated raw node IDs.
    pub open_ids: &'a [u32],
    /// Active Cluster Masteries (`cluster_id -> mastery_id`).
    pub active_masteries: &'a OrdMap<u32, String>,
    /// Character cultivation realm index (`0..=4`).
    pub realm_index: u32,
    /// Root raw node ID requested for pruning.
    pub root_node_id: u32,
    /// Optional game data (required when pruning grant nodes or orphaned masteries).
    pub gd: Option<&'a GameData>,
    /// Whether orphaned masteries are automatically unallocated and billed.
    pub unallocate_orphaned_masteries: bool,
    /// Optional prebuilt mastery index.
    pub mastery_idx: Option<&'a MasteryIndex>,
}

impl DaoDoGraph {
    /// Formats the canonical `"insufficient_points"` message for allocating `needed` marks while
    /// holding `avail` unspent points: emits `"No unspent Dao Do points."` only when `avail == 0`,
    /// and a clear shortfall message when `0 < avail < needed`.
    #[must_use]
    pub fn insufficient_points_reason(needed: u32, avail: u32) -> String {
        if avail == 0 {
            "No unspent Dao Do points.".to_owned()
        } else {
            format!("Need {needed} Dao Do points ({avail} unspent).")
        }
    }

    /// Plans allocating `req.node_id` against `req.open_ids`, shared points, realm gate, Chaos gate, and rival capabilities.
    #[must_use]
    pub fn plan_allocate(&self, req: &AllocateRequest<'_>, gd: &GameData) -> AllocatePlan {
        let node_id = req.node_id;
        let reject = |code: &str, msg: String| AllocatePlan {
            ok: false,
            reason_code: code.to_owned(),
            reason: msg,
            node_id,
            point_cost: 0,
            road_grants: OrdMap::new(),
            cap_granted: None,
            closes: None,
            effect: None,
        };
        let Some(ix) = self.to_dense(node_id) else {
            return reject("unknown_node", format!("No such Dao mark #{node_id}."));
        };
        let nd = &self.nodes[ix.0 as usize];
        let open_bs = DaoDoBitset::from_raw_ids(self, req.open_ids);
        if open_bs.contains(ix) {
            return reject(
                "already_open",
                format!("Dao mark #{node_id} is already open."),
            );
        }
        if req.tree_points == 0 {
            return reject(
                "insufficient_points",
                Self::insufficient_points_reason(1, req.tree_points),
            );
        }
        let meta = VariantMeta::from_game_data(gd);
        if (nd.flags & NODE_FLAG_GATED) != 0
            && !self.gate_open(req.root, &meta, f64::from(gd.dao_do_tree.chaos_gate_purity))
        {
            return reject(
                "chaos_gate_closed",
                "The Chaos land opens only to Primordial Chaos or five elements above gate purity."
                    .to_owned(),
            );
        }
        if nd.cap.is_some_and(|c| c > 0) && req.realm_index < gd.dao_do_tree.cap_realm_min {
            return reject(
                "realm_too_low",
                format!(
                    "Capability notable requires realm index >= {}.",
                    gd.dao_do_tree.cap_realm_min
                ),
            );
        }
        if let Some(cap_id) = nd.cap
            && cap_id > 0
            && let Some(rival) = rival_cap_conflict_gd(gd, cap_id, req.held_caps)
        {
            return reject(
                "cap_conflict",
                format!("Capability #{cap_id} is mutually exclusive with held #{rival}."),
            );
        }
        let adjacent = self
            .neighbors_dense(ix)
            .iter()
            .any(|&nb| open_bs.contains(NodeIx(nb)));
        if !adjacent {
            return reject(
                "not_adjacent",
                format!("Dao mark #{node_id} is not connected to an open mark."),
            );
        }
        let mut road_grants = OrdMap::new();
        let rp = gd.dao_do_tree.road_purity;
        for (el, w) in &nd.grants {
            road_grants.insert(el.clone(), w * rp);
        }
        AllocatePlan {
            ok: true,
            reason_code: String::new(),
            reason: String::new(),
            node_id,
            point_cost: 1,
            road_grants,
            cap_granted: nd.cap.filter(|&c| c > 0),
            closes: nd.closes.clone(),
            effect: nd.effect.clone(),
        }
    }

    /// Previews pruning `req.root_node_id` and every mark disconnected from the start node via BFS,
    /// checking `would_orphan_mastery`, `reallocate_disabled`, and `missing_game_data`, and
    /// pricing the removal along the concave respec knee curve.
    #[must_use]
    pub fn preview_respec_subtree(&self, req: &RespecRequest<'_>) -> RespecPlan {
        let root_node_id = req.root_node_id;
        let open_ids = req.open_ids;
        let gd = req.gd;
        let reject = |code: &str, msg: String, to_remove: Vec<u32>, orphans: Vec<u32>| RespecPlan {
            ok: false,
            reason_code: code.to_owned(),
            reason: msg,
            root_node_id,
            nodes_to_remove: to_remove,
            refunded_points: 0,
            orphaned_mastery_clusters: orphans,
            road_purity_reversals: OrdMap::new(),
            caps_removed: Vec::new(),
            unit_cost_lt: 0,
            knee_cost_lt: 0,
            node_cost_lt: 0,
            mastery_cost_lt: 0,
            cost_lt: 0,
            pill_cost: 0,
            pill_id: RESPEC_PILL_ID,
        };
        let Some(root_ix) = self.to_dense(root_node_id) else {
            return reject(
                "unknown_node",
                format!("No such Dao mark #{root_node_id}."),
                Vec::new(),
                Vec::new(),
            );
        };
        let open_bs = DaoDoBitset::from_raw_ids(self, open_ids);
        if !open_bs.contains(root_ix) {
            return reject(
                "not_allocated",
                format!("Dao mark #{root_node_id} is not allocated."),
                Vec::new(),
                Vec::new(),
            );
        }
        let start_id = self
            .start_of_open(open_ids)
            .or_else(|| open_ids.first().copied());
        if start_id == Some(root_node_id) {
            return reject(
                "root_node",
                "The starting Dao Source cannot be unallocated.".to_owned(),
                Vec::new(),
                Vec::new(),
            );
        }
        let mut remain_bs = open_bs;
        remain_bs.clear(root_ix);
        let mut visited_bs = DaoDoBitset::new();
        if let Some(sid) = start_id
            && let Some(six) = self.to_dense(sid)
            && remain_bs.contains(six)
        {
            let _ = visited_bs.set(six);
            let mut q = VecDeque::new();
            q.push_back(six.0);
            while let Some(cur) = q.pop_front() {
                for &nb in self.neighbors_dense(NodeIx(cur)) {
                    let nix = NodeIx(nb);
                    if remain_bs.contains(nix) && !visited_bs.contains(nix) {
                        let _ = visited_bs.set(nix);
                        q.push_back(nb);
                    }
                }
            }
        }
        let mut to_remove = Vec::new();
        for &raw in open_ids {
            if let Some(ix) = self.to_dense(raw)
                && !visited_bs.contains(ix)
                && !to_remove.contains(&raw)
            {
                to_remove.push(raw);
            }
        }
        to_remove.sort();
        if gd.is_none()
            && to_remove
                .iter()
                .any(|&rid| self.node(rid).is_some_and(|n| !n.grants.is_empty()))
        {
            return reject(
                "missing_game_data",
                "GameData is required to respec a subtree carrying road purity grants.".to_owned(),
                to_remove,
                Vec::new(),
            );
        }
        let orphaned = if let Some(midx) = req.mastery_idx {
            if req.active_masteries.is_empty() {
                Vec::new()
            } else {
                let remaining_open: Vec<u32> = open_ids
                    .iter()
                    .copied()
                    .filter(|&raw| self.to_dense(raw).is_some_and(|ix| visited_bs.contains(ix)))
                    .collect();
                midx.orphaned_clusters(self, &remaining_open, req.active_masteries)
            }
        } else {
            find_orphaned_clusters(self, &visited_bs, req.active_masteries)
        };
        if !orphaned.is_empty() {
            if !req.unallocate_orphaned_masteries {
                return reject(
                    "would_orphan_mastery",
                    format!(
                        "Pruning #{root_node_id} would orphan {} active Cluster Mastery allocation(s).",
                        orphaned.len()
                    ),
                    to_remove,
                    orphaned,
                );
            }
            let Some(gdata) = gd else {
                return reject(
                    "missing_game_data",
                    "GameData is required to unallocate orphaned Cluster Mastery allocation(s)."
                        .to_owned(),
                    to_remove,
                    orphaned,
                );
            };
            if !gdata.dao_do_masteries.groups.is_empty() && !gdata.dao_do_masteries.allow_reallocate
            {
                return reject(
                    "reallocate_disabled",
                    "Cluster Mastery reallocation is disabled.".to_owned(),
                    to_remove,
                    orphaned,
                );
            }
        }
        let mut reversals: OrdMap<String, f64> = OrdMap::new();
        let mut candidate_caps = Vec::new();
        let rp = gd.map_or(0.5, |g| g.dao_do_tree.road_purity);
        for &rid in &to_remove {
            if let Some(nd) = self.node(rid) {
                for (el, w) in &nd.grants {
                    let amt = w * rp;
                    if let Some(cur) = reversals.get_mut(el) {
                        *cur += amt;
                    } else {
                        reversals.insert(el.clone(), amt);
                    }
                }
                if let Some(cap) = nd.cap
                    && cap > 0
                    && !candidate_caps.contains(&cap)
                {
                    candidate_caps.push(cap);
                }
            }
        }
        let mut caps_removed = Vec::new();
        for cap in candidate_caps {
            let kept = open_ids.iter().any(|&oid| {
                self.to_dense(oid).is_some_and(|ix| {
                    visited_bs.contains(ix) && self.nodes[ix.0 as usize].cap == Some(cap)
                })
            });
            if !kept {
                caps_removed.push(cap);
            }
        }
        caps_removed.sort();
        let unit_cost_lt = respec_unit_cost_lt(req.realm_index, gd);
        let knee = subtree_respec_knee(gd);
        let knee_cost_lt = i64::from(knee) * unit_cost_lt;
        let node_cost_lt = subtree_respec_cost_lt(req.realm_index, to_remove.len(), gd);
        let mastery_cost_lt = match gd {
            Some(gdata) if !orphaned.is_empty() => {
                crate::dao::mastery::reallocate_cost_lt(req.realm_index, gdata)
                    * (orphaned.len() as i64)
            }
            _ => 0,
        };
        let cost_lt = node_cost_lt + mastery_cost_lt;
        let pill_cost = if cost_lt <= 0 {
            0
        } else {
            subtree_respec_pill_cost(to_remove.len(), gd)
        };
        RespecPlan {
            ok: true,
            reason_code: String::new(),
            reason: String::new(),
            root_node_id,
            refunded_points: to_remove.len() as u32,
            nodes_to_remove: to_remove,
            orphaned_mastery_clusters: orphaned,
            road_purity_reversals: reversals,
            caps_removed,
            unit_cost_lt,
            knee_cost_lt,
            node_cost_lt,
            mastery_cost_lt,
            cost_lt,
            pill_cost,
            pill_id: RESPEC_PILL_ID,
        }
    }
}

/// Returns the unit Linh Thach respec cost per refunded Dao Do mark at `realm_index`.
/// Qi Refining (`realm_index == 0`) respecs are free (`0 LT`, `T-036`).
#[must_use]
pub fn respec_unit_cost_lt(realm_index: u32, gd: Option<&GameData>) -> i64 {
    if realm_index == 0 {
        return 0;
    }
    let table: &[i64] = match gd {
        Some(g) if !g.dao_do_side_trees.respec_cost_lt_by_realm.is_empty() => {
            &g.dao_do_side_trees.respec_cost_lt_by_realm
        }
        _ => &DEFAULT_RESPEC_COST_LT_BY_REALM,
    };
    let idx = (realm_index as usize).min(table.len().saturating_sub(1));
    table.get(idx).copied().unwrap_or(0).max(0)
}

/// Returns the subtree respec knee multiplier (default `10`).
#[must_use]
pub fn subtree_respec_knee(gd: Option<&GameData>) -> u32 {
    gd.map(|g| g.dao_do_side_trees.respec_subtree_cap_mult)
        .filter(|&k| k > 0)
        .unwrap_or(DEFAULT_RESPEC_SUBTREE_KNEE)
}

/// Computes the smooth concave Linh Thach fee for respecing `node_count` marks.
///
/// Linear up to `knee` (`10`): `cost = n * unit`.
/// Beyond `knee`: `eff = knee + log_scale * ln(1 + extra / log_div) + linear_tail * extra`,
/// `cost = max(knee * unit + 1, round_away(eff * unit))`.
#[must_use]
pub fn subtree_respec_cost_lt(realm_index: u32, node_count: usize, gd: Option<&GameData>) -> i64 {
    if node_count == 0 {
        return 0;
    }
    let unit = respec_unit_cost_lt(realm_index, gd);
    if unit <= 0 {
        return 0;
    }
    let knee = subtree_respec_knee(gd) as usize;
    if node_count <= knee {
        return (node_count as i64) * unit;
    }
    let (log_scale, log_div, linear_tail) = gd.map_or(
        (
            DEFAULT_RESPEC_LOG_SCALE,
            DEFAULT_RESPEC_LOG_DIV,
            DEFAULT_RESPEC_LINEAR_TAIL,
        ),
        |g| {
            let st = &g.dao_do_side_trees;
            let ls = if st.respec_subtree_log_scale > 0.0 {
                st.respec_subtree_log_scale
            } else {
                DEFAULT_RESPEC_LOG_SCALE
            };
            let ld = if st.respec_subtree_log_div > 1e-6 {
                st.respec_subtree_log_div
            } else {
                DEFAULT_RESPEC_LOG_DIV
            };
            let lt = if st.respec_subtree_linear_tail > 0.0 {
                st.respec_subtree_linear_tail
            } else {
                DEFAULT_RESPEC_LINEAR_TAIL
            };
            (ls, ld, lt)
        },
    );
    let extra = (node_count - knee) as f64;
    let eff = (knee as f64) + log_scale * gmath::ln(1.0 + extra / log_div) + linear_tail * extra;
    let floor_val = (knee as i64) * unit + 1;
    let rounded = gmath::roundf(eff * (unit as f64)) as i64;
    floor_val.max(rounded)
}

/// Computes the uncapped concave `tay_mach_dan` pill cost for respecing `pruned_nodes` marks.
#[must_use]
pub fn subtree_respec_pill_cost(pruned_nodes: usize, gd: Option<&GameData>) -> u32 {
    if pruned_nodes == 0 {
        return 0;
    }
    let (pill_knee, pill_log_div) = gd.map_or(
        (DEFAULT_RESPEC_PILL_KNEE, DEFAULT_RESPEC_PILL_LOG_DIV),
        |g| {
            let st = &g.dao_do_side_trees;
            let pk = if st.respec_subtree_pill_knee > 0 {
                st.respec_subtree_pill_knee.max(4)
            } else {
                DEFAULT_RESPEC_PILL_KNEE
            };
            let pld = if st.respec_subtree_pill_log_div > 1e-6 {
                st.respec_subtree_pill_log_div
            } else {
                DEFAULT_RESPEC_PILL_LOG_DIV
            };
            (pk, pld)
        },
    );
    let knee_usize = pill_knee as usize;
    if pruned_nodes <= knee_usize {
        return gmath::ceili((pruned_nodes as f64) / 4.0) as u32;
    }
    let base_pills = gmath::ceili((pill_knee as f64) / 4.0);
    let extra = (pruned_nodes - knee_usize) as f64;
    let bonus = gmath::floori(gmath::ln(1.0 + extra / pill_log_div));
    (base_pills + bonus).max(0) as u32
}

fn find_orphaned_clusters(
    graph: &DaoDoGraph,
    visited_bs: &DaoDoBitset,
    active_masteries: &OrdMap<u32, String>,
) -> Vec<u32> {
    if active_masteries.is_empty() {
        return Vec::new();
    }
    let mut surviving_notable_clusters: Vec<u32> = Vec::new();
    for (dense, nd) in graph.nodes.iter().enumerate() {
        if nd.kind == NodeKind::Notable
            && visited_bs.contains(NodeIx(dense as u32))
            && let Some(cid) = nd.cluster
            && !surviving_notable_clusters.contains(&cid)
        {
            surviving_notable_clusters.push(cid);
        }
    }
    let mut orphaned: Vec<u32> = active_masteries
        .keys()
        .copied()
        .filter(|cid| !surviving_notable_clusters.contains(cid))
        .collect();
    orphaned.sort();
    orphaned
}

pub(crate) fn rival_cap_conflict_gd(gd: &GameData, cap_id: u32, held_caps: &[u32]) -> Option<u32> {
    if gd.dao_do_capabilities.is_empty() {
        return rival_cap_conflict(cap_id, held_caps);
    }
    if let Some(def) = crate::dao::capability_def(gd, cap_id)
        && let Some(rid) = def
            .mutually_exclusive_with
            .iter()
            .chain(def.incompatible.iter())
            .copied()
            .find(|&rid| rid > 0 && held_caps.contains(&rid))
    {
        return Some(rid);
    }
    held_caps.iter().copied().find(|&held| {
        held > 0
            && crate::dao::capability_def(gd, held).is_some_and(|hdef| {
                hdef.mutually_exclusive_with
                    .iter()
                    .chain(hdef.incompatible.iter())
                    .any(|&x| x == cap_id)
            })
    })
}

#[cfg(test)]
mod tests {
    use super::DaoDoGraph;

    #[test]
    fn insufficient_points_reason_distinguishes_zero_vs_shortfall() {
        assert_eq!(
            DaoDoGraph::insufficient_points_reason(1, 0),
            "No unspent Dao Do points."
        );
        assert_eq!(
            DaoDoGraph::insufficient_points_reason(5, 0),
            "No unspent Dao Do points."
        );
        assert_eq!(
            DaoDoGraph::insufficient_points_reason(5, 3),
            "Need 5 Dao Do points (3 unspent)."
        );
    }
}
