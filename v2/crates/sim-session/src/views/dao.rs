//! Live `DaoDoState`, `DaoDoTopology` (8,066 / 8,933), and `DaoWayGraph` (301-Way) builders.

use serde_json::Value;
use sim_api::{
    DaoBuildDeltaDto, DaoDoTopologyView, DaoDoView, DaoMasterySlotDto, DaoPointBudgetDto,
    DaoSideTreeDto, DaoSideTreeNodeDto, DaoWayGraphEdgeDto, DaoWayGraphNodeDto, DaoWayGraphView,
    DaoWayOfferDto, DaoWaySummaryDto,
};
use sim_core::{OrdMap, gmath};
use sim_data::GameData;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::{DaoDoGraph, NODE_FLAG_GATED, NODE_FLAG_HAS_CAP, NodeKind};
use sim_rules::dao::way::DaoWayCatalog;
use sim_rules::dao::{DaoPointBudget, VariantMeta};
use sim_state::{SessionState, WorldDb};

use super::{
    extract_masteries, extract_open_tree_nodes, extract_root_state, extract_unlocked_ways,
    extract_way_nodes_open, len_u32, resolve_person_id,
};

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

/// Builds live [`DaoDoView`] backed by `WorldDb` + `DaoDoGraph` + `MasteryIndex`.
#[must_use]
pub fn build_dao_do_state(
    requested_person_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    game_data: Option<&GameData>,
    dao_graph: Option<&DaoDoGraph>,
    mastery_idx: Option<&MasteryIndex>,
) -> Option<DaoDoView> {
    let pid = resolve_person_id(requested_person_id, session, db)?;
    let person = db.people.get(pid)?;
    let open_nodes = extract_open_tree_nodes(person);
    let active_masteries = extract_masteries(person);
    let way_ids = extract_unlocked_ways(person);
    let way_open = extract_way_nodes_open(person);
    let root = extract_root_state(person);

    let start_id = dao_graph
        .and_then(|g| {
            open_nodes
                .iter()
                .copied()
                .find(|&id| g.start_of.contains_key(&id))
        })
        .or_else(|| open_nodes.first().copied());

    let mut side_spent = 0_u32;
    let mut side_trees = Vec::new();
    if let Some(obj) = person.side_tree_ranks.as_ref().and_then(Value::as_object) {
        for (tree_id, val) in obj {
            let Some(ranks_obj) = val.as_object() else {
                continue;
            };
            let free_spent = ranks_obj
                .get("__free_spent__")
                .and_then(Value::as_u64)
                .unwrap_or(0) as u32;
            let mut total_ranks = 0_u32;
            for (nk, nv) in ranks_obj {
                if !nk.starts_with("__") {
                    total_ranks = total_ranks.saturating_add(nv.as_u64().unwrap_or(0) as u32);
                }
            }
            let shared = total_ranks.saturating_sub(free_spent);
            side_spent = side_spent.saturating_add(shared);
            let tpl_id = tree_id
                .split(':')
                .nth(1)
                .unwrap_or(tree_id.as_str())
                .to_owned();
            let tpl = game_data.and_then(|gd| gd.dao_do_side_trees.templates.get(&tpl_id));
            let nodes = tpl.map_or_else(Vec::new, |t| {
                t.nodes
                    .iter()
                    .map(|nd| DaoSideTreeNodeDto {
                        id: nd.id.clone(),
                        name: nd.name.clone(),
                        kind: nd.kind.clone(),
                        x: nd.x,
                        y: nd.y,
                        rank: ranks_obj.get(&nd.id).and_then(Value::as_u64).unwrap_or(0) as u32,
                        max_rank: nd.max_rank,
                        parents: nd.parents.clone(),
                        desc: nd.desc.clone(),
                    })
                    .collect()
            });
            side_trees.push(DaoSideTreeDto {
                tree_id: tree_id.clone(),
                kind: if tree_id.starts_with("item:") {
                    "item".to_owned()
                } else {
                    "technique".to_owned()
                },
                template_id: tpl.map_or_else(|| tpl_id.clone(), |t| t.id.clone()),
                title: tpl.map_or_else(|| tree_id.clone(), |t| t.title.clone()),
                points_spent: total_ranks,
                free_spent,
                nodes,
            });
        }
    }

    let mut way_spent = 0_u32;
    let mut unlocked_ways = Vec::new();
    for wid in &way_ids {
        let opened = way_open.get(wid).cloned().unwrap_or_default();
        let def = game_data.and_then(|gd| gd.dao_ways.get_by_key(wid));
        let start_node = def.map_or(0, |d| d.start_id);
        let non_start = opened.iter().filter(|&&id| id != start_node).count() as u32;
        way_spent = way_spent.saturating_add(non_start);
        unlocked_ways.push(DaoWaySummaryDto {
            way_id: wid.clone(),
            name: def.map_or_else(|| wid.clone(), |d| d.name.clone()),
            category: def.map_or_else(String::new, |d| d.category.clone()),
            accent: def.map_or_else(|| "#c9a25a".to_owned(), |d| d.accent.clone()),
            open_nodes: opened,
            node_count: def.map_or(0, |d| len_u32(d.nodes.len())),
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

    let build_deltas = compute_build_deltas(&open_nodes, dao_graph);
    let glimpse_offers = build_glimpse_offers(game_data, &way_ids);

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
    })
}

/// Builds a single 301-Way constellation graph view from `GameData::dao_ways`.
#[must_use]
pub fn build_dao_way_graph(
    way_id: &str,
    session: &SessionState,
    db: &WorldDb,
    gd: &GameData,
    _way_catalog: Option<&DaoWayCatalog>,
) -> Option<DaoWayGraphView> {
    let def = gd.dao_ways.get_by_key(way_id)?;
    let person = resolve_person_id(None, session, db).and_then(|pid| db.people.get(pid));
    let open_nodes = person
        .and_then(|p| extract_way_nodes_open(p).get(&way_id.to_owned()).cloned())
        .unwrap_or_default();

    let nodes = def
        .nodes
        .iter()
        .map(|nd| {
            let mod_summaries = nd
                .mod_row
                .and_then(|row| def.mods.get(row as usize))
                .map_or_else(Vec::new, |mods| {
                    mods.iter()
                        .map(|m| format!("{}: {:+.2}", m.stat, m.value))
                        .collect()
                });
            DaoWayGraphNodeDto {
                id: nd.local_id,
                x: nd.x,
                y: nd.y,
                kind: nd.kind.clone(),
                label: nd.label.clone(),
                effect: nd.effect.clone(),
                mod_summaries,
                open: open_nodes.contains(&nd.local_id),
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
        .map(|cid| DaoMasterySlotDto {
            cluster_id: cid,
            group_id: mastery_idx
                .and_then(|mi| mi.cluster_group.get(&cid).cloned())
                .unwrap_or_default(),
            active_mastery_id: active_masteries.get(&cid).cloned(),
            open_nodes_in_cluster: open_by_cluster.get(&cid).copied().unwrap_or(0),
        })
        .collect()
}

fn compute_build_deltas(
    open_nodes: &[u32],
    dao_graph: Option<&DaoDoGraph>,
) -> Vec<DaoBuildDeltaDto> {
    let Some(g) = dao_graph else {
        return Vec::new();
    };
    let mut sums: OrdMap<String, f64> = OrdMap::new();
    for &raw in open_nodes {
        let Some(ix) = g.to_dense(raw) else {
            continue;
        };
        for m in &g.nodes[ix.0 as usize].mods {
            let prev = sums.get(&m.stat).copied().unwrap_or(0.0);
            sums.insert(m.stat.clone(), prev + m.value);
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
    out.truncate(24);
    out
}

fn build_glimpse_offers(gd: Option<&GameData>, unlocked: &[String]) -> Vec<DaoWayOfferDto> {
    let Some(data) = gd else {
        return Vec::new();
    };
    let mut offers = Vec::new();
    for (_, wid, def) in data.dao_ways.iter() {
        if unlocked.iter().any(|u| u == wid) {
            continue;
        }
        let idx = len_u32(offers.len());
        offers.push(DaoWayOfferDto {
            slot_index: idx,
            way_id: def.id.clone(),
            name: def.name.clone(),
            category: def.category.clone(),
            source: if idx == 0 {
                "sect_signature".to_owned()
            } else {
                "build_affinity".to_owned()
            },
            summary: def.summary.clone(),
        });
        if offers.len() >= 3 {
            break;
        }
    }
    offers
}
