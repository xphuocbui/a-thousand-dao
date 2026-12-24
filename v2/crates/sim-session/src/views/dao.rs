//! Live `DaoDoState`, `DaoDoTopology` (8,066 / 8,933), and `DaoWayGraph` (301-Way) builders.

use serde_json::Value;
use sim_api::{
    DaoBuildDeltaDto, DaoDoTopologyView, DaoDoView, DaoMasterySlotDto, DaoPointBudgetDto,
    DaoSideTreeDto, DaoSideTreeNodeDto, DaoWayGraphEdgeDto, DaoWayGraphNodeDto, DaoWayGraphView,
    DaoWayOfferDto, DaoWaySummaryDto,
};
use sim_core::{OrdMap, gmath};
use sim_data::{GameData, PersonRecord};
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::side_tree::{
    ItemEntryView, TechEntryView, resolve_item_template_id, resolve_tech_template_id,
};
use sim_rules::dao::tree::{DaoDoGraph, NODE_FLAG_GATED, NODE_FLAG_HAS_CAP, NodeKind};
use sim_rules::dao::way::{
    BuildSignals, DaoWayCatalog, WayCharState, glimpse_offers as way_glimpse_offers,
    node_cost as way_node_cost,
};
use sim_rules::dao::way_tables::{art_tag_category, item_base_signal, mastery_group_signal};
use sim_rules::dao::{DaoPointBudget, VariantMeta};
use sim_state::{SessionState, WorldDb};

use super::{
    equipped_slot_map, extract_masteries, extract_open_tree_nodes, extract_root_state,
    extract_unlocked_ways, extract_way_nodes_open, len_u32, resolve_person_id,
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
    let (tech_views, item_views) = build_side_tree_inputs(person, db);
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
            let is_item = tree_id.starts_with("item:");
            let source_id = tree_id.split(':').nth(1).unwrap_or(tree_id.as_str());
            let resolved_tpl_id = game_data.and_then(|gd| {
                if is_item {
                    item_views
                        .iter()
                        .find(|it| it.id == source_id)
                        .and_then(|it| resolve_item_template_id(gd, it))
                } else {
                    tech_views
                        .iter()
                        .find(|t| t.key == source_id || t.tech_id == source_id)
                        .and_then(|t| resolve_tech_template_id(gd, t))
                }
            });
            let tpl = resolved_tpl_id
                .and_then(|tid| {
                    game_data.and_then(|gd| gd.dao_do_side_trees.templates.get(&tid.to_owned()))
                })
                .or_else(|| {
                    game_data
                        .and_then(|gd| gd.dao_do_side_trees.templates.get(&source_id.to_owned()))
                });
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
                kind: if is_item {
                    "item".to_owned()
                } else {
                    "technique".to_owned()
                },
                template_id: tpl.map_or_else(
                    || resolved_tpl_id.unwrap_or(source_id).to_owned(),
                    |t| t.id.clone(),
                ),
                title: tpl.map_or_else(|| tree_id.clone(), |t| t.title.clone()),
                points_spent: total_ranks,
                free_spent,
                nodes,
            });
        }
    }

    let mut way_spent = 0_u32;
    let mut unlocked_ways = Vec::new();
    let w_cost = game_data.map_or(2, way_node_cost);
    for wid in &way_ids {
        let opened = way_open.get(wid).cloned().unwrap_or_default();
        let def = game_data.and_then(|gd| gd.dao_ways.get_by_key(wid));
        let start_node = def.map_or(0, |d| d.start_id);
        let non_start = opened.iter().filter(|&&id| id != start_node).count() as u32;
        way_spent = way_spent.saturating_add(non_start.saturating_mul(w_cost));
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

    let build_deltas = compute_build_deltas(&open_nodes, &root, game_data, dao_graph);
    let glimpse_offers = build_glimpse_offers(person, session, db, game_data, mastery_idx);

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
    root: &sim_rules::dao::RootState,
    game_data: Option<&GameData>,
    dao_graph: Option<&DaoDoGraph>,
) -> Vec<DaoBuildDeltaDto> {
    let Some(g) = dao_graph else {
        return Vec::new();
    };
    let mut sums: OrdMap<String, f64> = OrdMap::new();
    if let Some(gd) = game_data {
        for m in g.collect_mods(open_nodes, root, gd) {
            let prev = sums.get(&m.stat).copied().unwrap_or(0.0);
            sums.insert(m.stat, prev + m.value);
        }
    } else {
        for &raw in open_nodes {
            let Some(ix) = g.to_dense(raw) else {
                continue;
            };
            for m in &g.nodes[ix.0 as usize].mods {
                let prev = sums.get(&m.stat).copied().unwrap_or(0.0);
                sums.insert(m.stat.clone(), prev + m.value);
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
    out.truncate(24);
    out
}

fn build_glimpse_offers(
    person: &PersonRecord,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    mastery_idx: Option<&MasteryIndex>,
) -> Vec<DaoWayOfferDto> {
    let Some(data) = gd else {
        return Vec::new();
    };
    let offer_ids: Vec<String> = if let Some(arr) = session
        .pending_way_glimpse
        .get("offers")
        .and_then(Value::as_array)
        && !arr.is_empty()
    {
        arr.iter()
            .filter_map(Value::as_str)
            .map(str::to_owned)
            .collect()
    } else {
        let cat = DaoWayCatalog::from_game_data_unchecked(data);
        let state = way_state_from_person(person, db);
        let signals = build_signals_from_person(person, db, Some(data), mastery_idx);
        way_glimpse_offers(
            &cat,
            &state,
            &signals,
            data,
            &session.seed.to_string(),
            0,
            "",
        )
    };
    let mut offers = Vec::new();
    for (idx, wid) in offer_ids.into_iter().enumerate() {
        let Some(def) = data.dao_ways.get_by_key(&wid) else {
            continue;
        };
        let source = match idx {
            0 => "dynamic_affinity",
            1 => "root_affinity",
            2 => "sect_signature",
            _ => "wildcard",
        };
        offers.push(DaoWayOfferDto {
            slot_index: len_u32(idx),
            way_id: def.id.clone(),
            name: def.name.clone(),
            category: def.category.clone(),
            source: source.to_owned(),
            summary: def.summary.clone(),
        });
    }
    offers
}

/// Shared builder converting a character's techniques and owned items into side-tree inputs.
#[must_use]
pub(crate) fn build_side_tree_inputs(
    person: &PersonRecord,
    db: &WorldDb,
) -> (Vec<TechEntryView>, Vec<ItemEntryView>) {
    let techs = person
        .techniques
        .iter()
        .map(|(k, entry)| {
            let def = entry.def.as_deref();
            TechEntryView {
                key: k.clone(),
                tech_id: def.map_or_else(|| k.clone(), |d| d.tech_id.clone()),
                tech_kind: def.map_or_else(String::new, |d| d.tech_kind.clone()),
                name: def.map_or_else(|| k.clone(), |d| d.name.clone()),
                layer: entry.layer.unwrap_or(entry.level.unwrap_or(1)).max(0) as u32,
                names: def.map_or_else(Vec::new, |d| d.names.clone()),
                side_tree_template: None,
            }
        })
        .collect();
    let items = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .map(|it| ItemEntryView {
            id: it.id.clone(),
            name: it.name.clone().unwrap_or_default(),
            kind: it.kind.clone().unwrap_or_default(),
            named: it.named.clone(),
            base: it.base.clone().unwrap_or_default(),
            family: it.family_id.clone().unwrap_or_default(),
            grade: it.grade.unwrap_or(0).max(0) as u32,
            side_tree_template: None,
            destroyed: it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null()),
            owner_id: it.owner_id.clone().unwrap_or_default(),
            consignor_id: it.consignor_id.clone(),
        })
        .collect();
    (techs, items)
}

/// Shared builder constructing [`WayCharState`] (including persisted `avatar_way_id`).
#[must_use]
pub(crate) fn way_state_from_person(person: &PersonRecord, db: &WorldDb) -> WayCharState {
    let sect_key = person
        .sect_id
        .as_deref()
        .and_then(|s| s.parse::<sim_core::SectId>().ok())
        .and_then(|sid| db.sects.get(sid))
        .map(|s| s.key.clone())
        .unwrap_or_default();
    let mut glimpses = OrdMap::new();
    for (k, v) in person.extras.iter() {
        if let Some(sk) = k.strip_prefix("way_glimpse_used:")
            && v.as_bool() == Some(true)
        {
            glimpses.insert(sk.to_owned(), true);
        }
    }
    let avatar_way_id = person
        .extras
        .get("avatar_way_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    WayCharState {
        id: person.id.clone(),
        realm_index: person.realm_index.max(0) as u32,
        sect_key,
        ways_unlocked: extract_unlocked_ways(person),
        way_nodes_open: extract_way_nodes_open(person),
        way_glimpses_used: glimpses,
        avatar_way_id,
        tree_points: person.tree_points.unwrap_or(0).max(0) as u32,
        root: extract_root_state(person),
    }
}

/// Shared builder populating 301-Way dynamic glimpse affinity signals from roots, items,
/// active Cluster Masteries, and slotted technique/art tags.
#[must_use]
pub(crate) fn build_signals_from_person(
    person: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
    mastery_idx: Option<&MasteryIndex>,
) -> BuildSignals {
    let mut sig = BuildSignals::default();
    let bump = |map: &mut OrdMap<String, f64>, k: &str, v: f64| {
        if !k.is_empty() && v != 0.0 {
            let key = k.to_owned();
            let prev = map.get(&key).copied().unwrap_or(0.0);
            map.insert(key, prev + v);
        }
    };
    let root = extract_root_state(person);
    for (el, val) in root.elements.iter().chain(root.variants.iter()) {
        bump(&mut sig.elems, el, (*val / 50.0).max(0.2));
    }
    let eq = equipped_slot_map(person);
    for item_id in eq.values() {
        let Some(iid) = item_id.parse::<sim_core::ItemId>().ok() else {
            continue;
        };
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
        {
            continue;
        }
        if let Some(base) = it.base.as_deref()
            && let Some((scope, cat)) = item_base_signal(base)
        {
            bump(&mut sig.scopes, scope, 1.0);
            bump(&mut sig.tags, scope, 1.0);
            bump(&mut sig.categories, cat, 1.0);
        }
        if let Some(el) = it.element.as_deref() {
            bump(&mut sig.elems, el, 0.5);
        }
    }
    let active_masteries = extract_masteries(person);
    if let Some(mi) = mastery_idx {
        for (&cid, _) in active_masteries.iter() {
            if let Some(gid) = mi.cluster_group(cid)
                && let Some(ms) = mastery_group_signal(gid)
            {
                bump(&mut sig.categories, ms.category, 1.5);
                for st in ms.stats {
                    bump(&mut sig.stats, st, 1.0);
                }
                for sc in ms.scopes {
                    bump(&mut sig.scopes, sc, 1.0);
                    bump(&mut sig.tags, sc, 1.0);
                }
            }
        }
    }
    if let Some(data) = gd {
        let mut slotted_tids: Vec<&str> = Vec::new();
        if let Some(m) = person.main_tech.as_deref()
            && !m.is_empty()
        {
            slotted_tids.push(m);
        }
        if let Some(s) = person.second_tech.as_deref()
            && !s.is_empty()
        {
            slotted_tids.push(s);
        }
        for a in &person.aux_tech {
            if !a.is_empty() {
                slotted_tids.push(a.as_str());
            }
        }
        for key in slotted_tids {
            let Some(te) = person.techniques.get(&key.to_owned()) else {
                continue;
            };
            let Some(def) = te.def.as_deref() else {
                continue;
            };
            for el in &def.names {
                bump(&mut sig.elems, el, 0.4);
            }
            for ab in &def.abilities {
                if let Some(adef) = data.combat_arts.get_by_key(&ab.ability_id) {
                    for tag in &adef.tags {
                        bump(&mut sig.tags, tag, 0.6);
                        if let Some(cat) = art_tag_category(tag) {
                            bump(&mut sig.categories, cat, 0.6);
                        }
                    }
                }
            }
        }
    }
    sig
}

/// Applies road-purity deltas (positive grant or negative reversal) to `person.linh_can["road"]`,
/// erases entries `< 1e-6`, and recomputes derived variant purities when variants exist.
pub(crate) fn apply_road_delta_to_person(
    person: &mut PersonRecord,
    deltas: &OrdMap<String, f64>,
    meta: &VariantMeta,
) {
    if deltas.is_empty() {
        return;
    }
    let mut root = extract_root_state(person);
    for (el, &d) in deltas.iter() {
        let next = root.road.get(el).copied().unwrap_or(0.0) + d;
        if next < 1e-6 {
            root.road.shift_remove(el);
        } else {
            root.road.insert(el.clone(), next);
        }
    }
    if !root.variants.is_empty() {
        root.recompute_derived(meta);
    }
    let slot = person
        .linh_can
        .get_or_insert_with(|| serde_json::json!({ "elements": {}, "variants": {}, "road": {} }));
    if let Some(obj) = slot.as_object_mut() {
        let mut road_obj = serde_json::Map::new();
        for (k, &v) in root.road.iter() {
            if v >= 1e-6 {
                road_obj.insert(k.clone(), serde_json::json!(v));
            }
        }
        obj.insert("road".to_owned(), Value::Object(road_obj));
    }
}
