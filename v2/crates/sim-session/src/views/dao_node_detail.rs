//! Live builders for [`DaoDoNodeDetailView`] and [`DaoDoClusterMasteryView`].
//!
//! Strictly delegates all graph scaling, pathfinding, capability suppression/rivalry,
//! Cluster Mastery validation, subtree respec pricing, and breakthrough soft-knee math
//! to `sim-rules` (zero duplicated gameplay formulas).

use serde_json::Value;
use sim_api::{
    DaoClusterMasteryOptionDto, DaoDoClusterMasteryView, DaoDoNodeDetailView,
    DaoNodeMasteryHintDto, DaoPurityGrantDto, DaoPurityPreviewDto, DaoScaledModDto,
};
use sim_core::OrdMap;
use sim_data::{CombatEffectDef, GameData, PersonRecord};
use sim_rules::cultivation::ladder;
use sim_rules::cultivation::rules::{breakthrough_extras_breakdown, soft_knee_extras_pp};
use sim_rules::dao::mastery::{self, MasteryAllocState, MasteryIndex};
use sim_rules::dao::tree::{DaoDoGraph, NODE_FLAG_GATED, RespecRequest, respec_unit_cost_lt};
use sim_rules::dao::way::DaoWayCatalog;
use sim_rules::dao::{
    VariantMeta, accepts_respec_pill, base_effect_name, capability_def, person_capabilities,
};
use sim_state::{SessionState, WorldDb};

use super::character::build_full_character_sheet_with_graphs;
use super::fight::fight_compile::CompileGraphs;
use super::{
    extract_masteries, extract_open_tree_nodes, extract_root_state, is_item_not_lost_or_destroyed,
    item_template_id, len_u32, realm_display_name, resolve_person_id,
};

/// Query parameters for [`build_dao_do_node_detail`].
pub struct DaoNodeDetailQuery<'a> {
    /// Raw Dao Do node ID.
    pub node_id: u32,
    /// Currently staged pending node IDs (exclusive of committed open nodes).
    pub pending_nodes: &'a [u32],
    /// Optional target person ID (defaults to active player).
    pub requested_person_id: Option<&'a str>,
    /// Active session state.
    pub session: &'a SessionState,
    /// Live world database.
    pub db: &'a WorldDb,
    /// Loaded static game data.
    pub gd: &'a GameData,
    /// Optional cached Dao Do CSR graph.
    pub dao_graph: Option<&'a DaoDoGraph>,
    /// Optional cached Cluster Mastery index.
    pub mastery_idx: Option<&'a MasteryIndex>,
    /// Optional cached 301-Way catalog.
    pub way_catalog: Option<&'a DaoWayCatalog>,
}

/// Query parameters for [`build_dao_do_cluster_mastery`].
pub struct DaoClusterMasteryQuery<'a> {
    /// Target cluster ID.
    pub cluster_id: u32,
    /// Currently staged pending node IDs (counted toward cluster unlock preview).
    pub pending_nodes: &'a [u32],
    /// Optional target person ID (defaults to active player).
    pub requested_person_id: Option<&'a str>,
    /// Active session state.
    pub session: &'a SessionState,
    /// Live world database.
    pub db: &'a WorldDb,
    /// Loaded static game data.
    pub gd: &'a GameData,
    /// Optional cached Dao Do CSR graph.
    pub dao_graph: Option<&'a DaoDoGraph>,
    /// Optional cached Cluster Mastery index.
    pub mastery_idx: Option<&'a MasteryIndex>,
}

/// Resolves a `CombatEffectDef` by stripping any trailing bilingual gloss (`"Name (Gloss)"`).
#[must_use]
pub(crate) fn lookup_effect_def<'a>(
    gd: &'a GameData,
    raw_effect: &str,
) -> Option<&'a CombatEffectDef> {
    let trimmed = raw_effect.trim();
    if trimmed.is_empty() {
        return None;
    }
    let base = base_effect_name(trimmed);
    gd.combat_effects
        .get_by_key(base)
        .or_else(|| gd.combat_effects.get_by_key(trimmed))
}

/// Counts unreserved, non-consigned, non-lost/destroyed Meridian-Cleansing Pills (`tay_mach_dan`).
#[must_use]
pub(crate) fn count_respec_pills(db: &WorldDb, person_id: &str) -> u32 {
    let mut total = 0.0_f64;
    for &iid in db.items_by_owner(person_id) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it.reserved.unwrap_or(false)
            || it.consigned.unwrap_or(false)
            || !is_item_not_lost_or_destroyed(it)
            || it.kind.as_deref() != Some("pill")
        {
            continue;
        }
        let tpl = item_template_id(it).unwrap_or("");
        if accepts_respec_pill(tpl) {
            total += it.qty.unwrap_or(1.0).max(0.0);
        }
    }
    total.floor().clamp(0.0, f64::from(u32::MAX)) as u32
}

pub(crate) fn mastery_budget_for_person(person: &PersonRecord, gd: &GameData) -> u32 {
    let bonus_pts = person
        .bonus_mastery_points
        .map(|v| v.max(0) as u32)
        .or_else(|| {
            person
                .extras
                .get("bonus_mastery_points")
                .and_then(Value::as_u64)
                .map(|v| v.min(u64::from(u32::MAX)) as u32)
        })
        .unwrap_or(0);
    let peak_lv = person.level_peak.max(person.level);
    let peak_realm = ladder::realm_of_level(gd, peak_lv)
        .max(person.realm_index)
        .max(0) as u32;
    mastery::points_total(peak_realm, bonus_pts, gd)
}

fn merge_open_and_pending(open_nodes: &[u32], pending_nodes: &[u32]) -> Vec<u32> {
    let mut combined = Vec::with_capacity(open_nodes.len() + pending_nodes.len());
    for &nid in open_nodes.iter().chain(pending_nodes.iter()) {
        if !combined.contains(&nid) {
            combined.push(nid);
        }
    }
    combined
}

/// Builds an authoritative live [`DaoDoNodeDetailView`] mirroring v1 `GameQuery.dao_do_node`.
#[must_use]
pub fn build_dao_do_node_detail(q: &DaoNodeDetailQuery<'_>) -> Option<DaoDoNodeDetailView> {
    let pid = resolve_person_id(q.requested_person_id, q.session, q.db)?;
    let person = q.db.people.get(pid)?;

    let owned_graph;
    let graph = match q.dao_graph {
        Some(g) => g,
        None => {
            owned_graph = DaoDoGraph::from_map(&q.gd.dao_do_map).ok()?;
            &owned_graph
        }
    };
    let owned_midx;
    let midx = match q.mastery_idx {
        Some(m) => m,
        None => {
            owned_midx = MasteryIndex::build(graph, &q.gd.dao_do_masteries);
            &owned_midx
        }
    };

    let nd = graph.node(q.node_id)?;
    let area = graph
        .areas
        .get(nd.area_idx as usize)
        .map_or_else(|| "exact".to_owned(), |a| a.key.clone());
    let gated = (nd.flags & NODE_FLAG_GATED) != 0;

    let root = extract_root_state(person);
    let meta = VariantMeta::from_game_data(q.gd);
    let chaos_gate_purity = f64::from(q.gd.dao_do_tree.chaos_gate_purity);
    let gate_open = graph.gate_open(&root, &meta, chaos_gate_purity);
    let scale = graph.node_scale(q.node_id, &root, &meta, chaos_gate_purity);

    let mods: Vec<DaoScaledModDto> = nd
        .mods
        .iter()
        .map(|m| DaoScaledModDto {
            stat: m.stat.clone(),
            value: m.value * scale,
            scope: m.scope.clone(),
        })
        .collect();

    let rp = q.gd.dao_do_tree.road_purity;
    let mut grants: Vec<DaoPurityGrantDto> = nd
        .grants
        .iter()
        .map(|(el, w)| DaoPurityGrantDto {
            element: el.clone(),
            amount: w * rp,
        })
        .collect();
    grants.sort_by(|a, b| a.element.cmp(&b.element));

    let effect = nd
        .effect
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let effect_rule = effect
        .as_deref()
        .and_then(|eff| lookup_effect_def(q.gd, eff))
        .map(|def| def.rule.trim())
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let closes = nd
        .closes
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);

    let open_nodes = extract_open_tree_nodes(person);
    let open_plus_pending = merge_open_and_pending(&open_nodes, q.pending_nodes);
    let open = open_nodes.contains(&q.node_id);
    let planned = !open && q.pending_nodes.contains(&q.node_id);

    let cap_id = nd.cap.filter(|&c| c > 0);
    let cap_def = cap_id.and_then(|cid| capability_def(q.gd, cid));
    let cap_name = cap_def
        .map(|d| {
            if !d.name.is_empty() {
                d.name.clone()
            } else {
                d.name_en.clone()
            }
        })
        .filter(|s| !s.is_empty());
    let cap_desc = cap_def
        .map(|d| d.desc.trim())
        .filter(|s| !s.is_empty())
        .map(str::to_owned);

    let mut held_caps = person_capabilities(person);
    for &nid in &open_plus_pending {
        if let Some(c) = graph.node(nid).and_then(|n| n.cap).filter(|&c| c > 0)
            && !held_caps.contains(&c)
        {
            held_caps.push(c);
        }
    }
    let held_effects = graph.held_effects(&open_nodes);
    let suppressed_by_effect =
        cap_id.is_some_and(|cid| graph.is_capability_suppressed(cid, &held_effects));
    let rival_conflict =
        cap_id.and_then(|cid| DaoDoGraph::rival_cap_conflict_gd(q.gd, cid, &held_caps));
    let cap_suppressed = suppressed_by_effect || rival_conflict.is_some();
    let cap_reason = if suppressed_by_effect {
        Some(
            "Suppressed by Sun That Never Sets (Bất Lạc Nhật): Concealed Breath cannot act."
                .to_owned(),
        )
    } else if let Some(rival) = rival_conflict {
        let rname = capability_def(q.gd, rival)
            .map(|d| {
                if !d.name_en.is_empty() {
                    d.name_en.clone()
                } else {
                    d.name.clone()
                }
            })
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| format!("#{rival}"));
        Some(format!("Mutually exclusive with {rname} (#{rival})."))
    } else {
        None
    };

    let realm_index = person.realm_index.max(0) as u32;
    let route = if open || planned {
        Vec::new()
    } else {
        graph.path_to(&open_plus_pending, &root, realm_index, q.gd, q.node_id)
    };
    let route_cost = len_u32(route.len());

    let reason = if open {
        Some("already open".to_owned())
    } else if planned {
        Some("already in the plan".to_owned())
    } else if gated && !gate_open {
        Some(format!(
            "the Chaos land opens only to Primordial Chaos or five elements above {}",
            q.gd.dao_do_tree.chaos_gate_purity
        ))
    } else if cap_id.is_some() && realm_index < q.gd.dao_do_tree.cap_realm_min {
        Some(format!(
            "a capability notable needs {}",
            realm_display_name(Some(q.gd), i64::from(q.gd.dao_do_tree.cap_realm_min))
        ))
    } else if rival_conflict.is_some() {
        cap_reason.clone()
    } else if route.is_empty() {
        Some("no route from your open marks".to_owned())
    } else {
        None
    };
    let ok = reason.is_none();

    let route_net_mods = if route.len() > 1 {
        aggregate_scaled_mods(graph.collect_mods(&route, &root, q.gd))
    } else {
        Vec::new()
    };

    let mut route_gains: OrdMap<String, f64> = OrdMap::new();
    for &nid in &route {
        if let Some(rnd) = graph.node(nid) {
            for (el, w) in &rnd.grants {
                let delta = w * rp;
                if let Some(cur) = route_gains.get_mut(el) {
                    *cur += delta;
                } else {
                    route_gains.insert(el.clone(), delta);
                }
            }
        }
    }
    let mut gain_keys: Vec<String> = route_gains.keys().cloned().collect();
    gain_keys.sort();
    let route_purity_previews: Vec<DaoPurityPreviewDto> = gain_keys
        .into_iter()
        .filter_map(|el| {
            let gain = route_gains.get(&el).copied().unwrap_or(0.0);
            if gain.abs() <= 1e-12 {
                return None;
            }
            let now = root.purity(&el);
            Some(DaoPurityPreviewDto {
                element: el,
                now,
                after: now + gain,
            })
        })
        .collect();

    let has_bt_mod = nd.mods.iter().any(|m| m.stat == "breakthrough_chance");
    let (breakthrough_raw_pp, breakthrough_curved_pp) = if has_bt_mod {
        let owned_items: Vec<_> =
            q.db.items_by_owner(&person.id)
                .iter()
                .filter_map(|&iid| q.db.items.get(iid))
                .filter(|it| is_item_not_lost_or_destroyed(it))
                .cloned()
                .collect();
        let graphs = CompileGraphs {
            dao_graph: Some(graph),
            mastery_idx: Some(midx),
            way_catalog: q.way_catalog,
            ..CompileGraphs::default()
        };
        let sheet =
            build_full_character_sheet_with_graphs(person, q.db, q.gd, &owned_items, graphs);
        let extras = breakthrough_extras_breakdown(person, q.gd, &sheet, 0, 0.0);
        if extras.is_pill {
            (Some(extras.raw_extras_pp), Some(extras.effective_extras_pp))
        } else {
            let raw = sheet.tree_breakthrough();
            let knee_frac = if extras.ceiling_pp > 0.0 {
                extras.soft_knee_pp / extras.ceiling_pp
            } else {
                0.7
            };
            let curved = soft_knee_extras_pp(raw, extras.ceiling_pp, knee_frac);
            (Some(raw), Some(curved))
        }
    } else {
        (None, None)
    };

    let active_masteries = extract_masteries(person);
    let cluster_mastery = nd.cluster.and_then(|cid| {
        let gid = midx.cluster_group(cid)?;
        let gdef = q.gd.dao_do_masteries.groups.get(&gid.to_owned());
        let budget = mastery_budget_for_person(person, q.gd);
        let spent = len_u32(active_masteries.len());
        let chosen_id = active_masteries.get(&cid).cloned();
        let chosen_opt = chosen_id.as_deref().and_then(|mid| midx.option(mid));
        Some(DaoNodeMasteryHintDto {
            cluster_id: cid,
            group_id: gid.to_owned(),
            group_name: gdef.map_or_else(|| gid.to_owned(), |g| g.name.clone()),
            unlocked: midx.is_cluster_unlocked(graph, &open_plus_pending, cid),
            remaining_points: budget.saturating_sub(spent),
            chosen_mastery_id: chosen_id,
            chosen_mastery_name: chosen_opt.map(|(_, o)| o.name.clone()),
            chosen_mastery_desc: chosen_opt.map(|(_, o)| o.desc.clone()),
            option_names: gdef.map_or_else(Vec::new, |g| {
                g.options.iter().map(|o| o.name.clone()).collect()
            }),
        })
    });

    let respec_pills = count_respec_pills(q.db, &person.id);
    let unit_cost_lt = respec_unit_cost_lt(realm_index, Some(q.gd))
        .max(0)
        .min(i64::from(u32::MAX)) as u32;
    let (
        can_unallocate_leaf,
        unallocate_cost_lt,
        subtree_respec_count,
        subtree_respec_cost_lt,
        subtree_respec_pills,
        subtree_orphaned_masteries,
    ) = if open {
        let plan = graph.preview_respec_subtree(&RespecRequest {
            open_ids: &open_nodes,
            active_masteries: &active_masteries,
            realm_index,
            root_node_id: q.node_id,
            gd: Some(q.gd),
            unallocate_orphaned_masteries: true,
            mastery_idx: Some(midx),
        });
        if plan.ok {
            let cost_u32 = plan.cost_lt.max(0).min(i64::from(u32::MAX)) as u32;
            let leaf_ok =
                plan.nodes_to_remove.len() == 1 && plan.orphaned_mastery_clusters.is_empty();
            (
                leaf_ok,
                if leaf_ok { cost_u32 } else { unit_cost_lt },
                len_u32(plan.nodes_to_remove.len()),
                cost_u32,
                plan.pill_cost,
                len_u32(plan.orphaned_mastery_clusters.len()),
            )
        } else {
            (
                false,
                unit_cost_lt,
                len_u32(plan.nodes_to_remove.len()),
                0,
                0,
                len_u32(plan.orphaned_mastery_clusters.len()),
            )
        }
    } else {
        (false, unit_cost_lt, 0, 0, 0, 0)
    };

    Some(DaoDoNodeDetailView {
        node_id: nd.raw_id,
        name: nd.name.clone(),
        node_kind: nd.kind_str.clone(),
        area,
        gated,
        gate_open,
        scale,
        mods,
        grants,
        effect,
        effect_rule,
        closes,
        cap_id,
        cap_name,
        cap_desc,
        cap_suppressed,
        cap_reason,
        open,
        planned,
        ok,
        reason,
        route,
        route_cost,
        route_net_mods,
        route_purity_previews,
        breakthrough_raw_pp,
        breakthrough_curved_pp,
        cluster_mastery,
        can_unallocate_leaf,
        unallocate_cost_lt,
        respec_pills,
        subtree_respec_count,
        subtree_respec_cost_lt,
        subtree_respec_pills,
        subtree_orphaned_masteries,
    })
}

/// Builds an authoritative live [`DaoDoClusterMasteryView`] mirroring v1 `GameQuery.dao_do_cluster_mastery`.
#[must_use]
pub fn build_dao_do_cluster_mastery(
    q: &DaoClusterMasteryQuery<'_>,
) -> Option<DaoDoClusterMasteryView> {
    let pid = resolve_person_id(q.requested_person_id, q.session, q.db)?;
    let person = q.db.people.get(pid)?;

    let owned_graph;
    let graph = match q.dao_graph {
        Some(g) => g,
        None => {
            owned_graph = DaoDoGraph::from_map(&q.gd.dao_do_map).ok()?;
            &owned_graph
        }
    };
    let owned_midx;
    let midx = match q.mastery_idx {
        Some(m) => m,
        None => {
            owned_midx = MasteryIndex::build(graph, &q.gd.dao_do_masteries);
            &owned_midx
        }
    };

    let open_nodes = extract_open_tree_nodes(person);
    let open_plus_pending = merge_open_and_pending(&open_nodes, q.pending_nodes);
    let active_masteries = extract_masteries(person);
    let allow_reallocate = mastery::allow_reallocate(q.gd);
    let budget = mastery_budget_for_person(person, q.gd);
    let spent = len_u32(active_masteries.len());
    let remaining_points = budget.saturating_sub(spent);

    let Some(gid) = midx.cluster_group(q.cluster_id) else {
        return Some(DaoDoClusterMasteryView {
            cluster_id: q.cluster_id,
            valid: false,
            group_id: String::new(),
            group_name: String::new(),
            accent: String::new(),
            unlocked: false,
            notable_ids: Vec::new(),
            chosen_mastery_id: None,
            chosen_mastery_name: None,
            chosen_mastery_desc: None,
            allow_reallocate,
            budget,
            spent,
            remaining_points,
            options: Vec::new(),
        });
    };

    let gdef = q.gd.dao_do_masteries.groups.get(&gid.to_owned());
    let notable_ids = midx
        .cluster_notables
        .get(&q.cluster_id)
        .cloned()
        .unwrap_or_default();
    let unlocked = midx.is_cluster_unlocked(graph, &open_plus_pending, q.cluster_id);
    let chosen_mastery_id = active_masteries.get(&q.cluster_id).cloned();
    let chosen_opt = chosen_mastery_id
        .as_deref()
        .and_then(|mid| midx.option(mid));

    let alloc_state = MasteryAllocState {
        open_ids: &open_plus_pending,
        active_masteries: &active_masteries,
        points_total: budget,
    };

    let options = gdef.map_or_else(Vec::new, |g| {
        g.options
            .iter()
            .filter(|o| !o.id.trim().is_empty())
            .map(|opt| {
                let opt_id = opt.id.trim();
                let committed = chosen_mastery_id.as_deref() == Some(opt_id);
                let taken_elsewhere = active_masteries
                    .iter()
                    .any(|(&cid, mid)| cid != q.cluster_id && mid == opt_id);
                let (selectable, disable_reason) =
                    match midx.can_allocate(graph, &alloc_state, q.gd, q.cluster_id, opt_id) {
                        Ok(_) => (true, None),
                        Err((_code, reason)) => (false, Some(reason)),
                    };
                let effect = (!opt.effect.trim().is_empty()).then(|| opt.effect.trim().to_owned());
                let effect_rule = effect
                    .as_deref()
                    .and_then(|e| lookup_effect_def(q.gd, e))
                    .map(|d| d.rule.trim())
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned);
                let mods = opt
                    .mods
                    .iter()
                    .filter(|m| !m.stat.is_empty() && m.value.abs() > 1e-12)
                    .map(|m| DaoScaledModDto {
                        stat: m.stat.clone(),
                        value: m.value,
                        scope: m.scope.clone(),
                    })
                    .collect();
                DaoClusterMasteryOptionDto {
                    id: opt_id.to_owned(),
                    name: opt.name.clone(),
                    desc: opt.desc.clone(),
                    mods,
                    cluster_amp_pct: opt.cluster_amp_pct,
                    effect,
                    effect_rule,
                    taken_elsewhere,
                    committed,
                    selectable,
                    disable_reason,
                }
            })
            .collect()
    });

    Some(DaoDoClusterMasteryView {
        cluster_id: q.cluster_id,
        valid: true,
        group_id: gid.to_owned(),
        group_name: gdef.map_or_else(|| gid.to_owned(), |g| g.name.clone()),
        accent: gdef.map_or_else(String::new, |g| g.accent.clone()),
        unlocked,
        notable_ids,
        chosen_mastery_id,
        chosen_mastery_name: chosen_opt.map(|(_, o)| o.name.clone()),
        chosen_mastery_desc: chosen_opt.map(|(_, o)| o.desc.clone()),
        allow_reallocate,
        budget,
        spent,
        remaining_points,
        options,
    })
}

fn aggregate_scaled_mods(mods: Vec<sim_rules::dao::ScaledMod>) -> Vec<DaoScaledModDto> {
    let mut totals: OrdMap<(String, Vec<String>), f64> = OrdMap::new();
    for m in mods {
        if m.stat.is_empty() {
            continue;
        }
        let key = (m.stat, m.scope);
        if let Some(cur) = totals.get_mut(&key) {
            *cur += m.value;
        } else {
            totals.insert(key, m.value);
        }
    }
    totals
        .iter()
        .filter(|(_, val)| val.abs() > 1e-12)
        .map(|((stat, scope), &value)| DaoScaledModDto {
            stat: stat.clone(),
            value,
            scope: scope.clone(),
        })
        .collect()
}
