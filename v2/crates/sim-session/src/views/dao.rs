//! Live `DaoDoState`, `DaoDoTopology` (8,066 / 8,933), and `DaoWayGraph` (301-Way) builders.

#[path = "dao_helpers.rs"]
mod dao_helpers;
#[path = "dao_view_extras.rs"]
mod dao_view_extras;

pub use dao_helpers::build_signals_from_person;
pub(crate) use dao_helpers::{
    apply_road_delta_to_person, build_pending_glimpse_offers, build_side_tree_inputs_with_data,
    way_state_from_person,
};

use serde_json::Value;
use sim_api::{
    DaoBuildDeltaDto, DaoDoTopologyView, DaoDoView, DaoMasterySlotDto, DaoPointBudgetDto,
    DaoScaledModDto, DaoWayGraphEdgeDto, DaoWayGraphNodeDto, DaoWayGraphView, DaoWaySummaryDto,
};
use sim_core::{OrdMap, gmath};
use sim_data::{DaoWayDef, DataVal, GameData};
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::{DaoDoGraph, NODE_FLAG_GATED, NODE_FLAG_HAS_CAP, NodeKind};
use sim_rules::dao::way::{
    DaoWayCatalog, node_cost as way_node_cost, shared_minor_holder, way_stat_scale,
};
use sim_rules::dao::{DaoPointBudget, VariantMeta};
use sim_state::{SessionState, WorldDb};

use super::fight::fight_compile::CompileGraphs;
use super::{
    extract_masteries, extract_open_tree_nodes, extract_root_state, extract_unlocked_ways,
    extract_way_nodes_open, len_u32, resolve_person_id,
};

/// Returns `true` iff `pending_way_glimpse` represents a fixed single-Way grant (tribulation
/// reward, pinned story way, or single-offer Dao slip) where rerolling is disallowed (`IC-W17-M3-01`).
#[must_use]
pub(crate) fn is_fixed_way_glimpse(pending: &Value) -> bool {
    let offer_count = pending
        .get("offers")
        .or_else(|| pending.get("offer"))
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    let has_pinned = pending
        .get("pinned_way_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .is_some_and(|s| !s.is_empty());
    let has_way_id = pending
        .get("way_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .is_some_and(|s| !s.is_empty());
    pending.get("fixed_offer").and_then(Value::as_bool) == Some(true)
        || has_pinned
        || pending.get("slot_key").and_then(Value::as_str) == Some("tribulation_reward")
        || pending
            .get("source_event")
            .and_then(Value::as_str)
            .is_some_and(|s| {
                s.starts_with("tribulation_reward:")
                    || (s.starts_with("dao_slip:") && offer_count <= 1)
            })
        || (offer_count <= 1 && has_way_id)
}

/// Returns the fixed single-Way ID for a pending glimpse, or `None` for rerollable multi-offer
/// glimpses (`RC17-5C-01`, `IC-W17-M3-01`).
#[must_use]
pub(crate) fn fixed_way_glimpse_id(pending: &Value) -> Option<String> {
    if !is_fixed_way_glimpse(pending) {
        return None;
    }
    pending
        .get("way_id")
        .or_else(|| pending.get("pinned_way_id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// Builds columnar static topology for all 8,066 Dao Do v5 nodes, 8,933 edges, and cluster hulls.
#[must_use]
pub fn build_dao_do_topology(gd: &GameData) -> DaoDoTopologyView {
    let map = &gd.dao_do_map;
    let n = map.nodes.len();
    let e = map.edges.len();
    let mut node_ids = Vec::with_capacity(n);
    let mut node_x = Vec::with_capacity(n);
    let mut node_y = Vec::with_capacity(n);
    let mut node_kinds = Vec::with_capacity(n);
    let mut node_names = Vec::with_capacity(n);
    let mut node_areas = Vec::with_capacity(n);
    let mut node_clusters = Vec::with_capacity(n);
    let mut node_flags = Vec::with_capacity(n);

    let mut cluster_pts: OrdMap<u32, Vec<(f32, f32, bool)>> = OrdMap::new();
    for nd in &map.nodes {
        node_ids.push(nd.id);
        node_x.push(nd.x);
        node_y.push(nd.y);
        node_kinds.push(nd.kind.clone());
        node_names.push(nd.name.clone());
        node_areas.push(nd.area.clone());
        let cid = nd.cluster.unwrap_or(0);
        node_clusters.push(cid);
        let mut flags = 0_u8;
        if !nd.gate.is_empty() {
            flags |= NODE_FLAG_GATED;
        }
        if nd.cap.is_some() {
            flags |= NODE_FLAG_HAS_CAP;
        }
        if nd.effect.is_some() {
            flags |= 4;
        }
        node_flags.push(flags);

        if cid > 0 {
            let is_ks = nd.kind == "keystone";
            if let Some(pts) = cluster_pts.get_mut(&cid) {
                pts.push((nd.x, nd.y, is_ks));
            } else {
                cluster_pts.insert(cid, vec![(nd.x, nd.y, is_ks)]);
            }
        }
    }

    let mut edge_from = Vec::with_capacity(e);
    let mut edge_to = Vec::with_capacity(e);
    for ed in &map.edges {
        edge_from.push(ed.from);
        edge_to.push(ed.to);
    }

    let mut cluster_ids = Vec::with_capacity(cluster_pts.len());
    let mut cluster_cx = Vec::with_capacity(cluster_pts.len());
    let mut cluster_cy = Vec::with_capacity(cluster_pts.len());
    let mut cluster_radii = Vec::with_capacity(cluster_pts.len());
    let mut cluster_is_keystone = Vec::with_capacity(cluster_pts.len());
    let mut non_ks_count = 0_u32;
    let mut ks_count = 0_u32;

    let mut sorted_cids: Vec<u32> = cluster_pts.keys().copied().collect();
    sorted_cids.sort();
    for cid in sorted_cids {
        let Some(pts) = cluster_pts.get(&cid) else {
            continue;
        };
        let count = pts.len().max(1) as f32;
        let cx = pts.iter().map(|p| p.0).sum::<f32>() / count;
        let cy = pts.iter().map(|p| p.1).sum::<f32>() / count;
        let max_d2 = pts
            .iter()
            .map(|p| {
                let dx = p.0 - cx;
                let dy = p.1 - cy;
                dx * dx + dy * dy
            })
            .fold(0.0_f32, f32::max);
        let radius = gmath::sqrt(f64::from(max_d2)) as f32 + 24.0;
        let ks_only = pts.iter().all(|p| p.2);
        if ks_only {
            ks_count = ks_count.saturating_add(1);
        } else {
            non_ks_count = non_ks_count.saturating_add(1);
        }
        cluster_ids.push(cid);
        cluster_cx.push(cx);
        cluster_cy.push(cy);
        cluster_radii.push(radius);
        cluster_is_keystone.push(ks_only);
    }

    DaoDoTopologyView {
        baseline: map.baseline.clone(),
        map_sha256: map.map_sha256.clone(),
        node_count: len_u32(n),
        edge_count: len_u32(e),
        node_ids,
        node_x,
        node_y,
        node_kinds,
        node_names,
        node_areas,
        node_clusters,
        node_flags,
        edge_from,
        edge_to,
        non_keystone_cluster_count: non_ks_count,
        keystone_cluster_count: ks_count,
        cluster_ids,
        cluster_cx,
        cluster_cy,
        cluster_radii,
        cluster_is_keystone,
    }
}

/// Builds live [`DaoDoView`] backed by `WorldDb` + `DaoDoGraph` + `MasteryIndex` (reusing cached
/// [`DaoWayCatalog`] when supplied).
#[must_use]
pub fn build_dao_do_state(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
    dao_graph: Option<&DaoDoGraph>,
    mastery_idx: Option<&MasteryIndex>,
) -> Option<DaoDoView> {
    build_dao_do_state_cached(
        requested_person_id,
        session,
        db,
        game_data,
        dao_graph,
        mastery_idx,
        None,
    )
}

/// Parameters for [`build_dao_do_state_for_host_seed`] (keeps args `<= 7`, forwards cached
/// graphs and authoritative `host_seed`, `RC505-P2-13`, `RC505-P2-19`).
pub struct DaoStateQuery<'a> {
    pub requested_person_id: Option<&'a str>,
    pub host_seed: u64,
    pub session: &'a SessionState,
    pub db: &'a WorldDb,
    pub game_data: Option<&'a GameData>,
    pub dao_graph: Option<&'a DaoDoGraph>,
    pub mastery_idx: Option<&'a MasteryIndex>,
    pub way_catalog: Option<&'a DaoWayCatalog>,
}

/// Builds live [`DaoDoView`] reusing cached graphs and authoritative `host_seed` (`RC505-P2-19`).
#[must_use]
pub fn build_dao_do_state_for_host_seed(q: &DaoStateQuery<'_>) -> Option<DaoDoView> {
    let DaoStateQuery {
        requested_person_id,
        host_seed,
        session,
        db,
        game_data,
        dao_graph,
        mastery_idx,
        way_catalog,
    } = *q;
    let pid = resolve_person_id(requested_person_id, session, db)?;
    let person = db.people.get(pid)?;
    let open_nodes = extract_open_tree_nodes(person);
    let active_masteries = extract_masteries(person);
    let way_ids = extract_unlocked_ways(person);
    let way_open = extract_way_nodes_open(person);
    let root = extract_root_state(person);

    let start_id = match dao_graph {
        Some(g) => open_nodes
            .iter()
            .copied()
            .find(|&id| g.start_of.contains_key(&id)),
        None => open_nodes.first().copied(),
    };

    let graphs = CompileGraphs {
        dao_graph,
        mastery_idx,
        way_catalog,
        ..CompileGraphs::default()
    };
    let (side_spent, side_trees) = dao_helpers::build_all_side_trees(person, db, game_data, graphs);

    let mut way_spent = 0_u32;
    let mut way_sub_rem = 0_u32;
    let mut unlocked_ways = Vec::new();
    let w_cost = game_data.map_or(2, way_node_cost);
    for wid in &way_ids {
        let opened = way_open.get(wid).cloned().unwrap_or_default();
        let def = game_data.and_then(|gd| gd.dao_ways.get_by_key(wid));
        let start_node = def.map_or(0, |d| d.start_id);
        let non_start = sim_rules::dao::count_unique_non_start(&opened, start_node);
        let raw_way_cost = non_start.saturating_mul(w_cost);
        let sub_bal = sim_rules::dao::way_insight_subsidy_balance(person, wid);
        let sub_spent = sim_rules::dao::way_insight_subsidy_spent(person, wid, raw_way_cost);
        let sub_rem = sub_bal.available.saturating_sub(sub_spent);
        way_spent = way_spent.saturating_add(raw_way_cost.saturating_sub(sub_spent));
        way_sub_rem = way_sub_rem.saturating_add(sub_rem);
        unlocked_ways.push(DaoWaySummaryDto {
            way_id: wid.clone(),
            name: def.map_or_else(|| wid.clone(), |d| d.name.clone()),
            category: def.map_or_else(String::new, |d| d.category.clone()),
            accent: def.map_or_else(|| "#c9a25a".to_owned(), |d| d.accent.clone()),
            open_nodes: opened,
            node_count: def.map_or(0, |d| len_u32(d.nodes.len())),
            free_available: Some(sub_bal.available),
            free_spent: Some(sub_spent),
            free_remaining: Some(sub_rem),
        });
    }

    let open_marks = if start_id.is_some() {
        len_u32(open_nodes.len()).saturating_sub(1)
    } else {
        len_u32(open_nodes.len())
    };
    let unspent = person.tree_points.unwrap_or(0).max(0) as u32;
    let budget = DaoPointBudget::compute(open_marks, side_spent, way_spent, unspent);

    let masteries = build_mastery_slots(&open_nodes, &active_masteries, dao_graph, mastery_idx);
    let chaos_gate_open = match (game_data, dao_graph) {
        (Some(gd), Some(g)) => {
            let meta = VariantMeta::from_game_data(gd);
            g.gate_open(&root, &meta, f64::from(gd.dao_do_tree.chaos_gate_purity))
        }
        _ => false,
    };

    let is_player =
        person.is_player || (!session.player_id.is_empty() && session.player_id == person.id);
    let build_deltas = compute_build_deltas(&open_nodes, &root, game_data, dao_graph);
    let glimpse_offers = if is_player {
        dao_helpers::build_glimpse_offers(
            person,
            host_seed,
            session,
            db,
            game_data,
            mastery_idx,
            way_catalog,
        )
    } else {
        Vec::new()
    };

    let has_pending_glimpse = is_player
        && !sim_story::events::pulse::is_empty_pending_event(&session.pending_way_glimpse);
    let pending_glimpse_way_id = has_pending_glimpse
        .then(|| fixed_way_glimpse_id(&session.pending_way_glimpse))
        .flatten();
    let mut capabilities = sim_rules::dao::person_capabilities(person);
    if let Some(g) = dao_graph {
        for &raw in &open_nodes {
            if let Some(ix) = g.to_dense(raw)
                && let Some(cap) = g.nodes[ix.0 as usize].cap
                && cap > 0
                && !capabilities.contains(&cap)
            {
                capabilities.push(cap);
            }
        }
    }
    capabilities.sort();
    capabilities.dedup();
    let pending_glimpse_rerolls_used = if has_pending_glimpse {
        session
            .pending_way_glimpse
            .get("rerolls_used")
            .and_then(Value::as_u64)
            .map_or(0_u32, |n| n.min(u64::from(u32::MAX)) as u32)
    } else {
        0
    };
    let dao_focus_category = person
        .extras
        .get("dao_focus_category")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| {
            has_pending_glimpse
                .then(|| {
                    session
                        .pending_way_glimpse
                        .get("focus_category")
                        .and_then(Value::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                })
                .flatten()
        });
    let extras = dao_view_extras::compute_dao_view_extras(&dao_view_extras::DaoViewExtrasInput {
        person,
        session,
        db,
        game_data,
        way_catalog,
        active_masteries: &active_masteries,
        has_pending_glimpse,
        pending_rerolls_used: pending_glimpse_rerolls_used,
    });
    Some(DaoDoView {
        person_id: person.id.clone(),
        budget: DaoPointBudgetDto {
            total: budget.points_total,
            open: budget.open_dao_marks,
            side: budget.side_tree_points_spent,
            way: budget.way_points_spent,
            unspent: budget.unspent,
        },
        start_id,
        open_nodes,
        masteries,
        side_trees,
        unlocked_ways,
        glimpse_offers,
        chaos_gate_open,
        build_deltas,
        topology_loaded: game_data.is_some_and(|gd| !gd.dao_do_map.nodes.is_empty()),
        has_pending_glimpse,
        pending_glimpse_way_id,
        is_player,
        capabilities,
        pending_glimpse_rerolls_used,
        dao_focus_category,
        respec_pills: Some(extras.respec_pills),
        realm_index: Some(extras.realm_index),
        realm_label: Some(extras.realm_label),
        mastery_budget: Some(extras.mastery_budget),
        mastery_remaining: Some(extras.mastery_remaining),
        has_fifth_dao_slot: Some(extras.has_fifth_dao_slot),
        avatar_way_id: extras.avatar_way_id,
        is_avatar_glimpse: Some(extras.is_avatar_glimpse),
        max_rerolls: Some(extras.max_rerolls),
        resumed: Some(extras.resumed),
        respec_unit_cost_lt: Some(extras.respec_unit_cost_lt),
        side_tree_respec_cost_lt: Some(extras.side_tree_respec_cost_lt),
        way_respec_mult: Some(extras.way_respec_mult),
        way_respec_cost_lt: Some(extras.way_respec_cost_lt),
        mastery_reallocate_cost_lt: Some(extras.mastery_reallocate_cost_lt),
        free_respec_tokens: Some(extras.free_respec_tokens),
        unspent_dao_points: Some(budget.unspent),
        way_insight_subsidy_remaining: Some(way_sub_rem),
    })
}

/// Builds live [`DaoDoView`] reusing cached `DaoDoGraph`, `MasteryIndex`, and `DaoWayCatalog`.
#[must_use]
pub fn build_dao_do_state_cached(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
    dao_graph: Option<&DaoDoGraph>,
    mastery_idx: Option<&MasteryIndex>,
    way_catalog: Option<&DaoWayCatalog>,
) -> Option<DaoDoView> {
    let host_seed = session.seed.parse::<u64>().unwrap_or(0);
    build_dao_do_state_for_host_seed(&DaoStateQuery {
        requested_person_id,
        host_seed,
        session,
        db,
        game_data,
        dao_graph,
        mastery_idx,
        way_catalog,
    })
}

/// Builds a single 301-Way constellation graph view from `GameData::dao_ways` for the player.
#[must_use]
pub fn build_dao_way_graph(
    way_id: &str,
    session: &SessionState,
    db: &WorldDb,
    gd: &GameData,
    way_catalog: Option<&DaoWayCatalog>,
) -> Option<DaoWayGraphView> {
    build_dao_way_graph_for_person(way_id, None, session, db, gd, way_catalog)
}

fn resolve_way_primary_element(
    def: &DaoWayDef,
    way_catalog: Option<&DaoWayCatalog>,
) -> Option<String> {
    const KNOWN_ELEMENTS: [&str; 12] = [
        "kim", "moc", "thuy", "hoa", "tho", "bang", "loi", "phong", "quang", "am", "huyet",
        "hon_don",
    ];
    if KNOWN_ELEMENTS.contains(&def.id.as_str()) {
        return Some(def.id.clone());
    }
    if let Some(el) = way_catalog
        .and_then(|c| c.way(&def.id))
        .and_then(|wg| wg.req_elems.first())
        .filter(|s| !s.is_empty())
    {
        return Some(el.clone());
    }
    for key in ["element", "elements", "elements_any", "variant", "variants"] {
        match def.req.get(key) {
            Some(DataVal::Str(s)) if !s.trim().is_empty() => return Some(s.trim().to_owned()),
            Some(DataVal::Map(m)) => {
                if let Some(el) = m.keys().next().filter(|s| !s.trim().is_empty()) {
                    return Some(el.trim().to_owned());
                }
            }
            Some(DataVal::List(list)) => {
                if let Some(el) = list
                    .iter()
                    .filter_map(DataVal::as_str)
                    .map(str::trim)
                    .find(|s| !s.is_empty())
                {
                    return Some(el.to_owned());
                }
            }
            _ => {}
        }
    }
    for row in &def.mods {
        for m in row {
            for sc in &m.scope {
                let low = sc.trim().to_ascii_lowercase();
                if KNOWN_ELEMENTS.contains(&low.as_str()) {
                    return Some(low);
                }
            }
        }
    }
    None
}

/// Builds a single 301-Way constellation graph view scoped to `requested_person_id`
/// (ready for `ViewReq::DaoWayGraph.person_id` once `sim-api` exposes it, `RC505-P2-19`).
#[must_use]
pub fn build_dao_way_graph_for_person(
    way_id: &str,
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    gd: &GameData,
    way_catalog: Option<&DaoWayCatalog>,
) -> Option<DaoWayGraphView> {
    let def = gd.dao_ways.get_by_key(way_id)?;
    let person =
        resolve_person_id(requested_person_id, session, db).and_then(|pid| db.people.get(pid));
    let open_nodes = person
        .and_then(|p| extract_way_nodes_open(p).get(way_id).cloned())
        .unwrap_or_default();
    let way_state = person
        .map(|p| way_state_from_person(p, db))
        .unwrap_or_default();
    let stat_scale = way_stat_scale(&way_state, way_id);
    let owned_cat;
    let cat_opt = if let Some(c) = way_catalog {
        Some(c)
    } else if !way_state.way_nodes_open.is_empty() {
        owned_cat = DaoWayCatalog::from_game_data_unchecked(gd);
        Some(&owned_cat)
    } else {
        None
    };

    let nodes = def
        .nodes
        .iter()
        .map(|nd| {
            let mods: Vec<DaoScaledModDto> = nd
                .mod_row
                .and_then(|row| def.mods.get(row as usize))
                .map_or_else(Vec::new, |rows| {
                    rows.iter()
                        .map(|m| DaoScaledModDto {
                            stat: m.stat.clone(),
                            value: m.value * stat_scale,
                            scope: m.scope.clone(),
                        })
                        .collect()
                });
            let mod_summaries = mods
                .iter()
                .map(|m| format!("{}: {:+.2}", m.stat, m.value))
                .collect();
            let kind = match nd.kind_name.as_str() {
                "capstone" => "keystone".to_owned(),
                "" if nd.kind == "K" => "keystone".to_owned(),
                "" => nd.kind.clone(),
                decoded => decoded.to_owned(),
            };
            let label = if !nd.label.trim().is_empty() {
                nd.label.clone()
            } else if let Some(eff) = nd.effect.as_deref().filter(|s| !s.trim().is_empty()) {
                eff.to_owned()
            } else if kind == "start" && !def.name.is_empty() {
                def.name.clone()
            } else if !def.road_name.is_empty() {
                def.road_name.clone()
            } else {
                kind.clone()
            };
            let facet = nd
                .facet
                .and_then(|fi| def.facets.get(fi as usize))
                .map(|f| {
                    if !f.name.trim().is_empty() {
                        f.name.clone()
                    } else {
                        f.id.clone()
                    }
                })
                .unwrap_or_default();
            let effect_def = nd
                .effect
                .as_deref()
                .and_then(|e| super::dao_node_detail::lookup_effect_def(gd, e));
            let effect_rule = effect_def
                .map(|d| d.rule.trim())
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let not_run = effect_def.is_some_and(|d| d.not_run);
            let effect_tier = nd.effect_tier.clone().unwrap_or_default();
            let closes = nd
                .closes
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let art_id = nd
                .art_id
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let shared_minor_source_way = if nd.effect_tier.as_deref() == Some("minor") {
                nd.effect
                    .as_deref()
                    .filter(|s| !s.trim().is_empty())
                    .and_then(|eff| cat_opt.and_then(|c| shared_minor_holder(c, &way_state, eff)))
                    .and_then(|(holder_way, _)| (holder_way != way_id).then_some(holder_way))
            } else {
                None
            };
            DaoWayGraphNodeDto {
                id: nd.local_id,
                x: nd.x,
                y: nd.y,
                kind,
                label,
                effect: nd.effect.clone(),
                mod_summaries,
                open: open_nodes.contains(&nd.local_id),
                facet: Some(facet),
                mods: Some(mods),
                effect_rule,
                effect_tier: Some(effect_tier),
                closes,
                rivals: Some(nd.rivals.clone()),
                art_id,
                not_run: Some(not_run),
                shared_minor_source_way,
            }
        })
        .collect();
    let edges = def
        .edges
        .iter()
        .map(|e| DaoWayGraphEdgeDto {
            from: e.from,
            to: e.to,
        })
        .collect();
    let element = resolve_way_primary_element(def, way_catalog);

    Some(DaoWayGraphView {
        way_id: def.id.clone(),
        name: def.name.clone(),
        title: def.title.clone(),
        category: def.category.clone(),
        summary: def.summary.clone(),
        accent: def.accent.clone(),
        start_id: def.start_id,
        nodes,
        edges,
        open_nodes,
        element,
    })
}

fn build_mastery_slots(
    open_nodes: &[u32],
    active_masteries: &OrdMap<u32, String>,
    dao_graph: Option<&DaoDoGraph>,
    mastery_idx: Option<&MasteryIndex>,
) -> Vec<DaoMasterySlotDto> {
    let mut open_by_cluster: OrdMap<u32, u32> = OrdMap::new();
    if let Some(g) = dao_graph {
        for &raw in open_nodes {
            if let Some(ix) = g.to_dense(raw)
                && let Some(cid) = g.nodes[ix.0 as usize].cluster
                && g.nodes[ix.0 as usize].kind != NodeKind::Keystone
            {
                let prev = open_by_cluster.get(&cid).copied().unwrap_or(0);
                open_by_cluster.insert(cid, prev.saturating_add(1));
            }
        }
    }
    let mut cids: OrdMap<u32, ()> = OrdMap::new();
    for (&cid, _) in active_masteries.iter() {
        cids.insert(cid, ());
    }
    for (&cid, _) in open_by_cluster.iter() {
        cids.insert(cid, ());
    }
    let mut sorted: Vec<u32> = cids.keys().copied().collect();
    sorted.sort();
    sorted
        .into_iter()
        .map(|cid| {
            let unlocked = match (dao_graph, mastery_idx) {
                (Some(g), Some(mi)) => mi.is_cluster_unlocked(g, open_nodes, cid),
                (Some(g), None) => open_nodes.iter().any(|&raw| {
                    g.to_dense(raw).is_some_and(|ix| {
                        let nd = &g.nodes[ix.0 as usize];
                        nd.cluster == Some(cid) && nd.kind == NodeKind::Notable
                    })
                }),
                (None, _) => false,
            };
            DaoMasterySlotDto {
                cluster_id: cid,
                group_id: mastery_idx
                    .and_then(|mi| mi.cluster_group.get(&cid).cloned())
                    .unwrap_or_default(),
                active_mastery_id: active_masteries.get(&cid).cloned(),
                open_nodes_in_cluster: open_by_cluster.get(&cid).copied().unwrap_or(0),
                unlocked,
            }
        })
        .collect()
}

fn compute_build_deltas(
    open_nodes: &[u32],
    root: &sim_rules::dao::RootState,
    game_data: Option<&GameData>,
    dao_graph: Option<&DaoDoGraph>,
) -> Vec<DaoBuildDeltaDto> {
    let Some(g) = dao_graph else {
        return Vec::new();
    };
    let mut sums: OrdMap<String, f64> = OrdMap::new();
    let mut record_mod = |stat: &str, scope: &[String], value: f64| {
        let key = if scope.is_empty() {
            stat.to_owned()
        } else {
            format!("{stat} [{}]", scope.join(","))
        };
        let prev = sums.get(&key).copied().unwrap_or(0.0);
        sums.insert(key, prev + value);
    };
    if let Some(gd) = game_data {
        for m in g.collect_mods(open_nodes, root, gd) {
            record_mod(&m.stat, &m.scope, m.value);
        }
    } else {
        for &raw in open_nodes {
            let Some(ix) = g.to_dense(raw) else {
                continue;
            };
            for m in &g.nodes[ix.0 as usize].mods {
                record_mod(&m.stat, &m.scope, m.value);
            }
        }
    }
    let mut out: Vec<DaoBuildDeltaDto> = sums
        .iter()
        .map(|(stat, &delta)| DaoBuildDeltaDto {
            stat: stat.clone(),
            delta,
        })
        .collect();
    out.sort_by(|a, b| a.stat.cmp(&b.stat));
    out
}
