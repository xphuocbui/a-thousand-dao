//! Dao Do Cluster Mastery index and pure allocation/unallocation rules (19 groups, 863 clusters).
//!
//! Honors live JSON `dao_do_masteries.json` fields including `npc_use: true`,
//! `npc_budget_by_realm: [0, 0, 1, 2, 3]`, `allow_reallocate: true`, and
//! `reallocate_cost_lt_by_realm`.

use sim_core::OrdMap;
use sim_data::{DaoDoMasteriesDef, GameData, MasteryClassificationDef, MasteryOptionDef};

use crate::dao::tree::{DaoDoBitset, DaoDoGraph, NodeKind};
use crate::dao::{RootState, ScaledMod, VariantMeta};

/// Canonical 19 Cluster Mastery group IDs.
pub const VALID_GROUPS: [&str; 19] = [
    "fire_offense",
    "water_ice",
    "wood_wind",
    "earth_weight",
    "metal_blade",
    "variant_chaos",
    "crit_precision",
    "art_tempo",
    "penetration",
    "ailment_curse",
    "vitality_regen",
    "linh_luc_flow",
    "guard_ward",
    "evasion_shadow",
    "soul_mind",
    "companion",
    "formation_alchemy",
    "cult_breakthrough",
    "cult_talents",
];

/// Default player Mastery Point budget by realm index (`0..=4`).
pub const DEFAULT_BUDGET_BY_REALM: [u32; 5] = [1, 1, 2, 4, 8];
/// Default NPC Mastery Point budget by realm index (`0..=4`).
pub const DEFAULT_NPC_BUDGET_BY_REALM: [u32; 5] = [0, 0, 1, 2, 3];

/// Pure validation result for Cluster Mastery allocation or reallocation.
#[derive(Debug, Clone, PartialEq)]
pub struct MasteryPlan {
    /// Whether the requested allocation/batch/unallocation is valid.
    pub ok: bool,
    /// Machine-readable refusal code when `!ok`.
    pub reason_code: String,
    /// Human-readable message when `!ok`.
    pub reason: String,
    /// Net new Mastery Points spent (excludes reallocations).
    pub spent: u32,
    /// Number of existing cluster slots overwritten.
    pub reallocated_count: u32,
    /// Total Linh Thach fee for reallocations/unallocations.
    pub reallocate_fee_lt: i64,
    /// Resulting mastery map (`cluster_id -> mastery_id`) when valid.
    pub final_masteries: OrdMap<u32, String>,
}

/// Precomputed cluster classification and option lookup over a [`DaoDoGraph`].
#[derive(Debug, Clone)]
pub struct MasteryIndex {
    /// Cluster ID -> all raw node IDs (sorted ascending).
    pub cluster_nodes: OrdMap<u32, Vec<u32>>,
    /// Cluster ID -> notable raw node IDs (sorted ascending).
    pub cluster_notables: OrdMap<u32, Vec<u32>>,
    /// Cluster ID -> mastery group slug (`""` for keystone-only/empty clusters).
    pub cluster_group: OrdMap<u32, String>,
    /// All non-keystone clusters with at least one notable (863 on v5), sorted ascending.
    pub non_keystone_clusters: Vec<u32>,
    /// All keystone-only clusters (58 on live v5 data), sorted ascending.
    pub keystone_clusters: Vec<u32>,
    /// Option ID -> `(group_id, MasteryOptionDef)`.
    pub options_by_id: OrdMap<String, (String, MasteryOptionDef)>,
    /// Group ID -> ordered option IDs.
    pub option_ids_by_group: OrdMap<String, Vec<String>>,
}

/// Allocation context passed to [`MasteryIndex::can_allocate`].
#[derive(Debug, Clone, Copy)]
pub struct MasteryAllocState<'a> {
    /// Currently open Dao Do raw node IDs.
    pub open_ids: &'a [u32],
    /// Currently active cluster masteries (`cluster_id -> mastery_id`).
    pub active_masteries: &'a OrdMap<u32, String>,
    /// Total Mastery Point budget available.
    pub points_total: u32,
}

impl MasteryIndex {
    /// Builds the mastery index over `graph` and `def` using deterministic classification rules.
    #[must_use]
    pub fn build(graph: &DaoDoGraph, def: &DaoDoMasteriesDef) -> Self {
        let mut by_cluster: OrdMap<u32, Vec<usize>> = OrdMap::new();
        for (dense, nd) in graph.nodes.iter().enumerate() {
            let Some(cid) = nd.cluster else {
                continue;
            };
            if let Some(list) = by_cluster.get_mut(&cid) {
                list.push(dense);
            } else {
                by_cluster.insert(cid, vec![dense]);
            }
        }
        let mut cids: Vec<u32> = by_cluster.keys().copied().collect();
        cids.sort();

        let mut cluster_nodes = OrdMap::new();
        let mut cluster_notables = OrdMap::new();
        let mut cluster_group = OrdMap::new();
        let mut non_keystone_clusters = Vec::new();
        let mut keystone_clusters = Vec::new();

        for cid in cids {
            let Some(mut dlist) = by_cluster.get(&cid).cloned() else {
                continue;
            };
            dlist.sort_by_key(|&d| graph.nodes[d].raw_id);
            let mut all_ids = Vec::with_capacity(dlist.len());
            let mut not_ids = Vec::new();
            let mut keystone_only = true;
            for &d in &dlist {
                let nd = &graph.nodes[d];
                all_ids.push(nd.raw_id);
                if nd.kind == NodeKind::Notable {
                    not_ids.push(nd.raw_id);
                }
                if nd.kind != NodeKind::Keystone {
                    keystone_only = false;
                }
            }
            cluster_nodes.insert(cid, all_ids);
            let has_notables = !not_ids.is_empty();
            cluster_notables.insert(cid, not_ids);
            if keystone_only || !has_notables {
                cluster_group.insert(cid, String::new());
                if keystone_only {
                    keystone_clusters.push(cid);
                }
            } else {
                let gid = classify_cluster_nodes(graph, &dlist, &def.classification);
                if !gid.is_empty() {
                    non_keystone_clusters.push(cid);
                }
                cluster_group.insert(cid, gid);
            }
        }

        let mut options_by_id = OrdMap::new();
        let mut option_ids_by_group = OrdMap::new();
        for (gid, grp) in def.groups.iter() {
            let mut ids = Vec::with_capacity(grp.options.len());
            for opt in &grp.options {
                let oid = opt.id.trim();
                if oid.is_empty() {
                    continue;
                }
                options_by_id.insert(oid.to_owned(), (gid.clone(), opt.clone()));
                ids.push(oid.to_owned());
            }
            option_ids_by_group.insert(gid.clone(), ids);
        }

        Self {
            cluster_nodes,
            cluster_notables,
            cluster_group,
            non_keystone_clusters,
            keystone_clusters,
            options_by_id,
            option_ids_by_group,
        }
    }

    /// Returns the mastery group ID owning `cluster_id`, or `None` for invalid/keystone clusters.
    #[must_use]
    pub fn cluster_group(&self, cluster_id: u32) -> Option<&str> {
        self.cluster_group
            .get(&cluster_id)
            .map(String::as_str)
            .filter(|s| !s.is_empty())
    }

    /// Returns the owning group ID and definition for `mastery_id`.
    #[must_use]
    pub fn option(&self, mastery_id: &str) -> Option<(&str, &MasteryOptionDef)> {
        self.options_by_id
            .get(&mastery_id.to_owned())
            .map(|(g, o)| (g.as_str(), o))
    }

    /// Returns `true` iff `cluster_id` is a valid non-keystone cluster with at least one open notable.
    #[must_use]
    pub fn is_cluster_unlocked(
        &self,
        graph: &DaoDoGraph,
        open_ids: &[u32],
        cluster_id: u32,
    ) -> bool {
        if self.cluster_group(cluster_id).is_none() {
            return false;
        }
        let Some(notables) = self.cluster_notables.get(&cluster_id) else {
            return false;
        };
        let open_bs = DaoDoBitset::from_raw_ids(graph, open_ids);
        notables
            .iter()
            .any(|&nid| graph.to_dense(nid).is_some_and(|ix| open_bs.contains(ix)))
    }

    /// Returns sorted non-keystone cluster IDs with at least one allocated notable in `open_ids`.
    #[must_use]
    pub fn unlocked_clusters(&self, graph: &DaoDoGraph, open_ids: &[u32]) -> Vec<u32> {
        let mut out = Vec::new();
        for &nid in open_ids {
            let Some(nd) = graph.node(nid) else {
                continue;
            };
            if nd.kind == NodeKind::Notable
                && let Some(cid) = nd.cluster
                && self.cluster_group(cid).is_some()
                && !out.contains(&cid)
            {
                out.push(cid);
            }
        }
        out.sort();
        out
    }

    /// Validates allocating `mastery_id` on `cluster_id` against budget, group match, unlock, and global uniqueness.
    pub fn can_allocate(
        &self,
        graph: &DaoDoGraph,
        state: &MasteryAllocState<'_>,
        gd: &GameData,
        cluster_id: u32,
        mastery_id: &str,
    ) -> Result<bool, (&'static str, String)> {
        if gd.dao_do_masteries.groups.is_empty() {
            return Err((
                "catalog_missing",
                "Cluster Mastery catalog is not loaded.".to_owned(),
            ));
        }
        let Some(gid) = self.cluster_group(cluster_id) else {
            return Err((
                "invalid_cluster",
                format!("Cluster #{cluster_id} does not support Cluster Mastery."),
            ));
        };
        let mid = mastery_id.trim();
        if mid.is_empty() {
            return Err(("invalid_option", "Mastery id cannot be empty.".to_owned()));
        }
        let Some((opt_gid, _)) = self.option(mid) else {
            return Err(("invalid_option", format!("Unknown Mastery option '{mid}'.")));
        };
        if opt_gid != gid {
            return Err((
                "group_mismatch",
                format!(
                    "Mastery '{mid}' belongs to group '{opt_gid}', not cluster #{cluster_id}'s group '{gid}'."
                ),
            ));
        }
        let existing = state.active_masteries.get(&cluster_id);
        let is_reallocate = existing.is_some();
        if let Some(cur_mid) = existing {
            if !allow_reallocate(gd) {
                return Err((
                    "cluster_already_allocated",
                    format!("Cluster #{cluster_id} already has a Mastery allocated."),
                ));
            }
            if cur_mid == mid {
                return Err((
                    "already_chosen",
                    format!("Cluster #{cluster_id} already holds Mastery '{mid}'."),
                ));
            }
        }
        if !self.is_cluster_unlocked(graph, state.open_ids, cluster_id) {
            return Err((
                "cluster_locked",
                format!("Allocate at least one notable in cluster #{cluster_id} first."),
            ));
        }
        if !is_reallocate && state.active_masteries.len() >= state.points_total as usize {
            return Err((
                "insufficient_points",
                format!(
                    "Not enough Mastery Points ({} / {} spent).",
                    state.active_masteries.len(),
                    state.points_total
                ),
            ));
        }
        for (&other_cid, other_mid) in state.active_masteries.iter() {
            if other_cid != cluster_id && other_mid == mid {
                return Err((
                    "already_taken_globally",
                    format!("Mastery '{mid}' is already taken in cluster #{other_cid}."),
                ));
            }
        }
        Ok(is_reallocate)
    }

    /// Validates an all-or-nothing batch of `(cluster_id, mastery_id)` picks and computes reallocation fees.
    #[must_use]
    pub fn plan_allocate_batch(
        &self,
        graph: &DaoDoGraph,
        state: &MasteryAllocState<'_>,
        realm_index: u32,
        gd: &GameData,
        picks: &[(u32, String)],
    ) -> MasteryPlan {
        let reject = |code: &str, msg: String| MasteryPlan {
            ok: false,
            reason_code: code.to_owned(),
            reason: msg,
            spent: 0,
            reallocated_count: 0,
            reallocate_fee_lt: 0,
            final_masteries: OrdMap::new(),
        };
        if picks.is_empty() {
            return reject(
                "empty_picks",
                "No Cluster Mastery picks specified.".to_owned(),
            );
        }
        let mut sim = state.active_masteries.clone();
        let mut seen_clusters: Vec<u32> = Vec::new();
        let mut spent = 0_u32;
        let mut reallocated_count = 0_u32;
        for (cid, mid) in picks {
            if seen_clusters.contains(cid) {
                return reject(
                    "duplicate_cluster_in_batch",
                    format!("Duplicate mastery pick for cluster #{cid}."),
                );
            }
            let step_state = MasteryAllocState {
                open_ids: state.open_ids,
                active_masteries: &sim,
                points_total: state.points_total,
            };
            match self.can_allocate(graph, &step_state, gd, *cid, mid) {
                Ok(is_realloc) => {
                    seen_clusters.push(*cid);
                    if is_realloc {
                        reallocated_count += 1;
                    } else {
                        spent += 1;
                    }
                    sim.insert(*cid, mid.trim().to_owned());
                }
                Err((code, msg)) => return reject(code, msg),
            }
        }
        let reallocate_fee_lt = i64::from(reallocated_count) * reallocate_cost_lt(realm_index, gd);
        MasteryPlan {
            ok: true,
            reason_code: String::new(),
            reason: String::new(),
            spent,
            reallocated_count,
            reallocate_fee_lt,
            final_masteries: sim,
        }
    }

    /// Validates whether an allocated Cluster Mastery on `cluster_id` can be unallocated.
    pub fn can_unallocate(
        &self,
        active_masteries: &OrdMap<u32, String>,
        realm_index: u32,
        gd: &GameData,
        cluster_id: u32,
    ) -> Result<i64, (&'static str, String)> {
        if !gd.dao_do_masteries.groups.is_empty() && !allow_reallocate(gd) {
            return Err((
                "reallocate_disabled",
                "Cluster Mastery reallocation is disabled.".to_owned(),
            ));
        }
        if !active_masteries.contains_key(&cluster_id) {
            return Err((
                "not_allocated",
                format!("No allocated Cluster Mastery found for cluster #{cluster_id}."),
            ));
        }
        Ok(reallocate_cost_lt(realm_index, gd))
    }

    /// Identifies active mastery cluster IDs that have zero surviving notables in `surviving_open_ids`.
    #[must_use]
    pub fn orphaned_clusters(
        &self,
        graph: &DaoDoGraph,
        surviving_open_ids: &[u32],
        active_masteries: &OrdMap<u32, String>,
    ) -> Vec<u32> {
        let mut out: Vec<u32> = active_masteries
            .keys()
            .copied()
            .filter(|&cid| !self.is_cluster_unlocked(graph, surviving_open_ids, cid))
            .collect();
        out.sort();
        out
    }

    /// Returns deduplicated effect names held across `active_masteries`, sorted ascending.
    #[must_use]
    pub fn held_effects(&self, active_masteries: &OrdMap<u32, String>) -> Vec<String> {
        let mut out = Vec::new();
        for mid in active_masteries.values() {
            if let Some((_, opt)) = self.option(mid) {
                let eff = opt.effect.trim();
                if !eff.is_empty() && !out.iter().any(|e: &String| e == eff) {
                    out.push(eff.to_owned());
                }
            }
        }
        out.sort();
        out
    }

    /// Collects all direct Mastery modifiers plus `cluster_amp_pct` amplified cluster marks.
    #[must_use]
    pub fn collect_mods(
        &self,
        graph: &DaoDoGraph,
        open_ids: &[u32],
        active_masteries: &OrdMap<u32, String>,
        root: &RootState,
        gd: &GameData,
    ) -> Vec<ScaledMod> {
        let mut out = Vec::new();
        if active_masteries.is_empty() {
            return out;
        }
        let mut cids: Vec<u32> = active_masteries.keys().copied().collect();
        cids.sort_by_key(|a| a.to_string());
        let mut amp_by_cluster: OrdMap<u32, (f64, String)> = OrdMap::new();
        for cid in cids {
            let Some(mid) = active_masteries.get(&cid) else {
                continue;
            };
            let Some((_, opt)) = self.option(mid) else {
                continue;
            };
            let src = format!("Đạo Đồ Mastery: {}", opt.name);
            for m in &opt.mods {
                if !m.stat.is_empty() && m.value != 0.0 {
                    out.push(ScaledMod {
                        source: src.clone(),
                        stat: m.stat.clone(),
                        value: m.value,
                        scope: m.scope.clone(),
                    });
                }
            }
            if opt.cluster_amp_pct != 0.0 {
                amp_by_cluster.insert(cid, (opt.cluster_amp_pct / 100.0, src));
            }
        }
        if amp_by_cluster.is_empty() || open_ids.is_empty() {
            return out;
        }
        let meta = VariantMeta::from_game_data(gd);
        let scales = graph.area_scales(root, &meta, f64::from(gd.dao_do_tree.chaos_gate_purity));
        for &nid in open_ids {
            let Some(nd) = graph.node(nid) else {
                continue;
            };
            let Some(cid) = nd.cluster else {
                continue;
            };
            let Some((amp_factor, amp_src)) = amp_by_cluster.get(&cid) else {
                continue;
            };
            let area_scale = scales.get(nd.area_idx as usize).copied().unwrap_or(1.0);
            for m in &nd.mods {
                let val = m.value * area_scale * *amp_factor;
                if !m.stat.is_empty() && val != 0.0 {
                    out.push(ScaledMod {
                        source: amp_src.clone(),
                        stat: m.stat.clone(),
                        value: val,
                        scope: m.scope.clone(),
                    });
                }
            }
        }
        out
    }
}

/// Returns `true` when NPCs are permitted to allocate Cluster Masteries (live JSON: `true`).
#[must_use]
pub const fn npc_use(gd: &GameData) -> bool {
    gd.dao_do_masteries.npc_use
}

/// Returns `true` when Cluster Mastery reallocation is enabled (live JSON: `true`).
#[must_use]
pub const fn allow_reallocate(gd: &GameData) -> bool {
    gd.dao_do_masteries.allow_reallocate
}

/// Player Mastery Point total for `peak_realm` plus any bonus grants.
#[must_use]
pub fn points_total(peak_realm: u32, bonus_points: u32, gd: &GameData) -> u32 {
    let table: &[u32] = if gd.dao_do_masteries.budget_by_realm.is_empty() {
        &DEFAULT_BUDGET_BY_REALM
    } else {
        &gd.dao_do_masteries.budget_by_realm
    };
    let idx = (peak_realm as usize).min(table.len().saturating_sub(1));
    table
        .get(idx)
        .copied()
        .unwrap_or(0)
        .saturating_add(bonus_points)
}

/// NPC Mastery Point budget for `realm_index` (returns `0` if `npc_use` is `false`).
#[must_use]
pub fn npc_points_total(realm_index: u32, gd: &GameData) -> u32 {
    if !npc_use(gd) {
        return 0;
    }
    let table: &[u32] = if gd.dao_do_masteries.npc_budget_by_realm.is_empty() {
        &DEFAULT_NPC_BUDGET_BY_REALM
    } else {
        &gd.dao_do_masteries.npc_budget_by_realm
    };
    let idx = (realm_index as usize).min(table.len().saturating_sub(1));
    table.get(idx).copied().unwrap_or(0)
}

/// Linh Thach reallocation fee per Cluster Mastery slot at `realm_index`.
#[must_use]
pub fn reallocate_cost_lt(realm_index: u32, gd: &GameData) -> i64 {
    let table = &gd.dao_do_masteries.reallocate_cost_lt_by_realm;
    if table.is_empty() {
        return 0;
    }
    let idx = (realm_index as usize).min(table.len().saturating_sub(1));
    table.get(idx).copied().unwrap_or(0).max(0)
}

fn classify_cluster_nodes(
    graph: &DaoDoGraph,
    dense_ids: &[usize],
    cls: &MasteryClassificationDef,
) -> String {
    // Preserve node-ID insertion order matching GDScript Dictionary iteration (`dao_do_mastery.gd:447-492`).
    let mut w_stat: Vec<(&str, f64)> = Vec::new();
    let mut area_counts: Vec<(&str, u32)> = Vec::new();
    let mut offense_groups: Vec<(&str, f64)> = Vec::new();

    for &d in dense_ids {
        let nd = &graph.nodes[d];
        let area_key = graph
            .areas
            .get(nd.area_idx as usize)
            .map_or("exact", |a| a.key.as_str());
        if let Some((_, c)) = area_counts.iter_mut().find(|(k, _)| *k == area_key) {
            *c += 1;
        } else {
            area_counts.push((area_key, 1));
        }
        for m in &nd.mods {
            if m.stat.is_empty() {
                continue;
            }
            let w = m.w.unwrap_or(1.0);
            let st = m.stat.as_str();
            if let Some((_, acc)) = w_stat.iter_mut().find(|(k, _)| *k == st) {
                *acc += w;
            } else {
                w_stat.push((st, w));
            }
            if (st == "attack_pct" || st == "convert_pct") && !m.scope.is_empty() {
                let og = offense_group_from_scope(&m.scope, cls);
                if !og.is_empty() {
                    if let Some((_, acc)) = offense_groups.iter_mut().find(|(k, _)| *k == og) {
                        *acc += w;
                    } else {
                        offense_groups.push((og, w));
                    }
                }
            }
        }
    }

    if w_stat.is_empty() {
        return String::new();
    }
    let mut dom_stat = "";
    let mut best_w = -1.0_f64;
    for &(st, w) in &w_stat {
        if w > best_w + 1e-9 {
            best_w = w;
            dom_stat = st;
        }
    }
    let mut dom_area = "exact";
    let mut best_a = 0_u32;
    for &(ak, ac) in &area_counts {
        if ac > best_a {
            best_a = ac;
            dom_area = ak;
        }
    }

    if dom_stat == "attack_pct" || dom_stat == "convert_pct" {
        let mut best_og = "";
        let mut best_ow = -1.0_f64;
        for &(og, ow) in &offense_groups {
            if ow > best_ow + 1e-9 {
                best_ow = ow;
                best_og = og;
            }
        }
        if !best_og.is_empty() {
            return best_og.to_owned();
        }
        return area_fallback_group(dom_area, cls).to_owned();
    }
    if let Some(mapped) = cls.stat_groups.get(&dom_stat.to_owned()) {
        return mapped.clone();
    }
    area_fallback_group(dom_area, cls).to_owned()
}

fn offense_group_from_scope<'a>(scope: &[String], cls: &'a MasteryClassificationDef) -> &'a str {
    for priority in [
        &["over_time", "poison", "burn"][..],
        &["companion"][..],
        &["formation", "talisman"][..],
        &["hoa", "fire", "physical>fire"][..],
        &["thuy", "bang", "cold"][..],
        &["moc", "phong"][..],
        &["tho", "slow"][..],
        &["kim", "sword", "physical"][..],
        &["loi", "lightning", "light", "chaos"][..],
    ] {
        for s in scope {
            if priority.contains(&s.as_str())
                && let Some(g) = cls.attack_scope_groups.get(s)
            {
                return g.as_str();
            }
        }
    }
    ""
}

fn area_fallback_group<'a>(area: &str, cls: &'a MasteryClassificationDef) -> &'a str {
    // Matches `dao_do_mastery.gd:565-576` canonical area mapping (resolving JSON drift on
    // `border:hoa:tho`, `border:tho:kim`, and `var:phong`).
    match area {
        "el:hoa" | "border:moc:hoa" => "fire_offense",
        "el:thuy" | "border:kim:thuy" => "water_ice",
        "el:moc" | "border:thuy:moc" | "var:phong" => "wood_wind",
        "el:tho" | "border:hoa:tho" => "earth_weight",
        "el:kim" | "border:tho:kim" => "metal_blade",
        _ => cls
            .area_fallback_groups
            .get(&area.to_owned())
            .map_or("variant_chaos", String::as_str),
    }
}
