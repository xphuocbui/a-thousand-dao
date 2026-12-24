//! Dao Do v5, Cluster Masteries, Side-Trees, and 301-Way action handlers.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{OrdMap, PersonId};
use sim_data::PersonRecord;
use sim_rules::dao::side_tree::{
    ItemEntryView, TechEntryView, plan_allocate as side_tree_plan_alloc,
    preview_respec as side_tree_preview_respec,
};
use sim_rules::dao::tree::{AllocateRequest, DaoDoGraph, RespecRequest};
use sim_rules::dao::way::{
    BuildSignals, WayCharState, can_glimpse as way_can_glimpse, can_open as way_can_open,
    glimpse_offers as way_glimpse_offers, glimpse_slot_key, preview_respec as way_preview_respec,
};
use sim_rules::dao::{RESPEC_PILL_ID, capability_def, person_capabilities};
use sim_state::{Holder, MoneyCause, WorldDb};

use crate::actions::{ActionCtx, ack, err};
use crate::views::{
    extract_masteries, extract_open_tree_nodes, extract_root_state, extract_unlocked_ways,
    extract_way_nodes_open, resolve_person_id,
};

pub fn choose_start(start_id: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if let Some(g) = ctx.dao_graph
        && !g.start_of.contains_key(&start_id)
    {
        return err(
            "invalid_start",
            format!("node {start_id} is not a start node"),
        );
    }
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut open = extract_open_tree_nodes(person);
    if !open.contains(&start_id) {
        if open.len() <= 1 {
            person.tree_nodes = vec![start_id];
        } else {
            open.insert(0, start_id);
            person.tree_nodes = open;
        }
    }
    ack("dao_choose_start", format!("start node {start_id} set"))
}

pub fn allocate_plan(node_ids: &[u32], ctx: &mut ActionCtx<'_>) -> Reply {
    if node_ids.is_empty() {
        return err("empty_plan", "No Dao Do nodes specified.");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (Some(gd), Some(graph)) = (ctx.game_data, ctx.dao_graph) else {
        return err(
            "game_data_not_loaded",
            "Dao Do graph requires loaded GameData",
        );
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut open = extract_open_tree_nodes(person);
    let mut points = person.tree_points.unwrap_or(0).max(0) as u32;
    let realm = person.realm_index.max(0) as u32;
    let root = extract_root_state(person);
    let mut caps: Vec<u32> = person_capabilities(person);
    let mut allocated = 0_u32;

    for &node_id in node_ids {
        let req = AllocateRequest {
            open_ids: &open,
            tree_points: points,
            realm_index: realm,
            held_caps: &caps,
            root: &root,
            node_id,
        };
        let plan = graph.plan_allocate(&req, gd);
        if !plan.ok {
            return err(&plan.reason_code, plan.reason);
        }
        if let Some(c) = plan.cap_granted {
            if !gd.dao_do_capabilities.is_empty() && capability_def(gd, c).is_none() {
                return err("unknown_capability", format!("unknown capability #{c}"));
            }
            if let Some(conflict) = DaoDoGraph::rival_cap_conflict(c, &caps) {
                return err(
                    "rival_capability",
                    format!("capability #{c} conflicts with held capability #{conflict}"),
                );
            }
            if !caps.contains(&c) {
                caps.push(c);
            }
        }
        open.push(node_id);
        points = points.saturating_sub(plan.point_cost);
        allocated = allocated.saturating_add(1);
    }

    person.tree_nodes = open;
    person.tree_points = Some(i64::from(points));
    if !caps.is_empty() {
        person.capabilities = Some(json!(caps));
    }
    ack(
        "dao_allocate_plan",
        format!("allocated {allocated} node(s)"),
    )
}

pub fn respec_subtree(root_node_id: u32, pay_with_pill: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (Some(gd), Some(graph)) = (ctx.game_data, ctx.dao_graph) else {
        return err(
            "game_data_not_loaded",
            "Dao Do respec requires loaded GameData",
        );
    };
    let (open, active_masteries, realm, prev_points, held_caps) = {
        let Some(person) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        (
            extract_open_tree_nodes(person),
            extract_masteries(person),
            person.realm_index.max(0) as u32,
            person.tree_points.unwrap_or(0).max(0) as u32,
            person_capabilities(person),
        )
    };
    let req = RespecRequest {
        open_ids: &open,
        active_masteries: &active_masteries,
        realm_index: realm,
        root_node_id,
        gd: Some(gd),
        unallocate_orphaned_masteries: true,
        mastery_idx: ctx.mastery_idx,
    };
    let plan = graph.preview_respec_subtree(&req);
    if !plan.ok {
        return err(&plan.reason_code, plan.reason);
    }
    if pay_with_pill {
        let need = plan.pill_cost.max(1);
        if let Err(msg) = consume_respec_pills(ctx.db, pid, need) {
            return err("no_respec_pill", msg);
        }
    } else if plan.cost_lt > 0 {
        let holder: Holder = ctx.holder_of(pid);
        if let Err(e) = ctx.db.ledger.burn(
            &holder,
            plan.cost_lt as f64,
            &MoneyCause::Custom("dao_respec".to_owned()),
        ) {
            return err("insufficient_stones", e.to_string());
        }
    }
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let remaining: Vec<u32> = open
        .into_iter()
        .filter(|id| !plan.nodes_to_remove.contains(id))
        .collect();
    person.tree_nodes = remaining;
    person.tree_points = Some(i64::from(prev_points.saturating_add(plan.refunded_points)));
    if !plan.caps_removed.is_empty() {
        let next_caps: Vec<u32> = held_caps
            .into_iter()
            .filter(|c| !plan.caps_removed.contains(c))
            .collect();
        person.capabilities = Some(json!(next_caps));
    }
    if !plan.orphaned_mastery_clusters.is_empty()
        && let Some(Value::Object(map)) = person.dao_do_masteries.as_mut()
    {
        for cid in &plan.orphaned_mastery_clusters {
            map.remove(&cid.to_string());
        }
    }
    ack(
        "dao_respec_subtree",
        format!("refunded {} point(s)", plan.refunded_points),
    )
}

pub fn apply_mastery(cluster_id: u32, mastery_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if mastery_id.trim().is_empty() {
        return err("empty_mastery", "No Cluster Mastery picks specified.");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if let Some(mi) = ctx.mastery_idx
        && !mi.options_by_id.contains_key(&mastery_id.to_owned())
    {
        return err("unknown_mastery", format!("unknown mastery '{mastery_id}'"));
    }
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let slot = person.dao_do_masteries.get_or_insert_with(|| json!({}));
    if let Some(map) = slot.as_object_mut() {
        map.insert(cluster_id.to_string(), Value::String(mastery_id.to_owned()));
    }
    ack(
        "dao_apply_mastery",
        format!("cluster {cluster_id} -> {mastery_id}"),
    )
}

pub fn unallocate_mastery(cluster_id: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let key = cluster_id.to_string();
    let removed = person
        .dao_do_masteries
        .as_mut()
        .and_then(Value::as_object_mut)
        .and_then(|map| map.remove(&key))
        .is_some();
    if !removed {
        return err(
            "mastery_not_allocated",
            format!("No allocated Cluster Mastery found for '{cluster_id}'."),
        );
    }
    ack(
        "dao_unallocate_mastery",
        format!("cleared cluster {cluster_id}"),
    )
}

pub fn side_tree_apply(tree_id: &str, node_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if tree_id.trim().is_empty()
        || node_id.trim().is_empty()
        || tree_id.starts_with("__")
        || node_id.starts_with("__")
    {
        return err("no_side_tree_alloc", "No side-tree allocations specified.");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(gd) = ctx.game_data else {
        return err(
            "game_data_not_loaded",
            "side-tree validation requires GameData",
        );
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let (techs, items) = build_side_tree_inputs(&person, ctx.db);
    let mut all_ranks = parse_side_tree_ranks(&person);
    let pts = person.tree_points.unwrap_or(0).max(0) as u32;
    let plan = match side_tree_plan_alloc(
        gd,
        &techs,
        &items,
        &all_ranks,
        pts,
        tree_id,
        &[node_id.to_owned()],
    ) {
        Ok(pl) => pl,
        Err(msg) => return err("side_tree_invalid", msg),
    };
    all_ranks.insert(plan.tree_id.clone(), plan.final_ranks);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.side_tree_ranks = Some(encode_side_tree_ranks(&all_ranks));
        p.tree_points = Some(i64::from(pts.saturating_sub(plan.shared_cost)));
    }
    ack(
        "side_tree_apply",
        format!(
            "{tree_id}:{node_id} +1 (shared={}, free={})",
            plan.shared_cost, plan.free_used
        ),
    )
}

pub fn side_tree_unallocate(
    tree_id: &str,
    node_id: &str,
    pay_with_pill: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(gd) = ctx.game_data else {
        return err("game_data_not_loaded", "side-tree respec requires GameData");
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let (techs, items) = build_side_tree_inputs(&person, ctx.db);
    let mut all_ranks = parse_side_tree_ranks(&person);
    let realm = person.realm_index.max(0) as u32;
    let plan =
        match side_tree_preview_respec(gd, &techs, &items, &all_ranks, realm, tree_id, node_id) {
            Ok(pl) => pl,
            Err(msg) => return err("not_allocated", msg),
        };
    if plan.refunds_shared {
        if pay_with_pill {
            if let Err(msg) = consume_respec_pills(ctx.db, pid, 1) {
                return err("no_respec_pill", msg);
            }
        } else if plan.cost_lt > 0 {
            let holder = ctx.holder_of(pid);
            if let Err(e) = ctx.db.ledger.burn(
                &holder,
                plan.cost_lt as f64,
                &MoneyCause::Custom("side_tree_respec".to_owned()),
            ) {
                return err("insufficient_stones", e.to_string());
            }
        }
    }
    if let Some(nodes) = all_ranks.get_mut(&plan.tree_id) {
        if plan.next_rank == 0 {
            nodes.shift_remove(&plan.node_id);
        } else {
            nodes.insert(plan.node_id.clone(), plan.next_rank);
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.side_tree_ranks = Some(encode_side_tree_ranks(&all_ranks));
        if plan.refunds_shared {
            p.tree_points = Some(p.tree_points.unwrap_or(0) + 1);
        }
    }
    ack("side_tree_unallocate", format!("{tree_id}:{node_id} -1"))
}

pub fn way_glimpse(slot_index: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (Some(cat), Some(gd)) = (ctx.way_catalog, ctx.game_data) else {
        return err("glimpse_unavailable", "glimpse_unavailable");
    };
    let Some(person) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    let state = way_state_from_person(person, ctx.db);
    if !way_can_glimpse(cat, &state, gd) {
        return err("glimpse_unavailable", "glimpse_unavailable");
    }
    let signals = build_signals_from_person(person);
    let offers = way_glimpse_offers(cat, &state, &signals, gd, &ctx.seed.to_string(), 0, "");
    let Some(primary) = offers.first().cloned() else {
        return err("glimpse_unavailable", "glimpse_unavailable");
    };
    let slot_key = glimpse_slot_key(cat, &state, gd).unwrap_or_else(|| slot_index.to_string());
    ctx.session.pending_way_glimpse = json!({
        "slot_index": slot_index,
        "slot_key": slot_key,
        "way_id": primary,
        "offers": offers,
    });
    ack(
        "way_glimpse",
        format!(
            "glimpse slot {slot_index}: {primary} (offers: {})",
            offers.len()
        ),
    )
}

pub fn way_apply(way_id: &str, node_id: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (Some(cat), Some(gd)) = (ctx.way_catalog, ctx.game_data) else {
        return err(
            "game_data_not_loaded",
            "Dao Way validation requires GameData",
        );
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    if !cat.ways.contains_key(&way_id.to_owned()) {
        return err("unknown_way", format!("unknown Dao Way '{way_id}'"));
    }
    let mut state = way_state_from_person(&person, ctx.db);
    let mut consumed_glimpse = false;
    if !state.ways_unlocked.iter().any(|w| w == way_id) {
        let offered = ctx
            .session
            .pending_way_glimpse
            .get("offers")
            .and_then(Value::as_array)
            .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(way_id)))
            || ctx
                .session
                .pending_way_glimpse
                .get("way_id")
                .and_then(Value::as_str)
                == Some(way_id);
        if !offered {
            return err(
                "not_glimpsed",
                format!("Way '{way_id}' has not been glimpsed."),
            );
        }
        state.ways_unlocked.push(way_id.to_owned());
        consumed_glimpse = true;
    }
    let plan = match way_can_open(cat, &state, gd, way_id, &[node_id]) {
        Ok(pl) => pl,
        Err((code, msg)) => return err(code, msg),
    };
    // Enforce rival node exclusions declared on the target DaoNodeDef.
    if let Some(wg) = cat.way(way_id)
        && let Some(nd) = wg.nodes.get(node_id as usize)
    {
        for rival in &nd.rivals {
            if let Some((r_way, r_id_s)) = rival.split_once(':')
                && let Ok(r_nid) = r_id_s.parse::<u32>()
                && state
                    .way_nodes_open
                    .get(&r_way.to_owned())
                    .is_some_and(|list| list.contains(&r_nid))
            {
                return err(
                    "rival_node",
                    format!("Node #{node_id} conflicts with rival node {rival}."),
                );
            }
        }
    }
    let mut open_map = state.way_nodes_open;
    let key = way_id.to_owned();
    if let Some(list) = open_map.get_mut(&key) {
        list.push(node_id);
    } else {
        open_map.insert(key, vec![node_id]);
    }
    let mut obj = serde_json::Map::new();
    for (k, v) in open_map.iter() {
        obj.insert(k.clone(), json!(v));
    }
    if consumed_glimpse {
        let sk = ctx
            .session
            .pending_way_glimpse
            .get("slot_key")
            .and_then(Value::as_str)
            .map(str::to_owned);
        ctx.session.pending_way_glimpse = Value::Null;
        if let Some(p) = ctx.db.people.get_mut(pid)
            && let Some(slot_k) = sk
        {
            p.extras
                .insert(format!("way_glimpse_used:{slot_k}"), Value::Bool(true));
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.ways_unlocked = Some(json!(state.ways_unlocked));
        p.way_nodes_open = Some(Value::Object(obj));
        p.tree_points = Some(i64::from(state.tree_points.saturating_sub(plan.point_cost)));
    }
    ack(
        "way_apply",
        format!(
            "opened {way_id}:{node_id} (cost={}, capstones={})",
            plan.point_cost,
            plan.capstones_bought.len()
        ),
    )
}

pub fn way_unallocate(
    way_id: &str,
    node_id: u32,
    pay_with_pill: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (Some(cat), Some(gd)) = (ctx.way_catalog, ctx.game_data) else {
        return err(
            "not_glimpsed",
            format!("Way '{way_id}' has not been glimpsed."),
        );
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let state = way_state_from_person(&person, ctx.db);
    let plan = match way_preview_respec(cat, &state, gd, way_id, node_id) {
        Ok(pl) => pl,
        Err((code, msg)) => return err(code, msg),
    };
    if pay_with_pill {
        if let Err(msg) = consume_respec_pills(ctx.db, pid, 1) {
            return err("no_respec_pill", msg);
        }
    } else if plan.cost_lt > 0 {
        let holder = ctx.holder_of(pid);
        if let Err(e) = ctx.db.ledger.burn(
            &holder,
            plan.cost_lt as f64,
            &MoneyCause::Custom("way_respec".to_owned()),
        ) {
            return err("insufficient_stones", e.to_string());
        }
    }
    let mut open_map = state.way_nodes_open;
    if let Some(list) = open_map.get_mut(&way_id.to_owned()) {
        list.retain(|&id| id != node_id);
    }
    let mut obj = serde_json::Map::new();
    for (k, v) in open_map.iter() {
        obj.insert(k.clone(), json!(v));
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.way_nodes_open = Some(Value::Object(obj));
        p.tree_points = Some(p.tree_points.unwrap_or(0) + i64::from(plan.refunded_points));
    }
    ack(
        "way_unallocate",
        format!(
            "refunded {way_id}:{node_id} (+{} pts)",
            plan.refunded_points
        ),
    )
}

fn consume_respec_pills(db: &mut WorldDb, pid: PersonId, needed: u32) -> Result<(), String> {
    let p_str = pid.to_string();
    let mut stacks: Vec<(sim_core::ItemId, f64)> = db
        .items_by_owner(&p_str)
        .iter()
        .copied()
        .filter_map(|iid| {
            let it = db.items.get(iid)?;
            if it.reserved.unwrap_or(false) || it.consigned.unwrap_or(false) {
                return None;
            }
            let tpl = it
                .template_id
                .as_deref()
                .filter(|s| !s.is_empty())
                .or_else(|| it.template.as_ref().and_then(Value::as_str))
                .unwrap_or("");
            if it.kind.as_deref() == Some("pill") && tpl == RESPEC_PILL_ID {
                Some((iid, it.qty.unwrap_or(1.0).max(0.0)))
            } else {
                None
            }
        })
        .collect();
    let avail: f64 = stacks.iter().map(|(_, q)| *q).sum();
    if avail + 1e-9 < f64::from(needed) {
        return Err(format!(
            "Requires {needed} {RESPEC_PILL_ID} pill(s); you hold {avail:.0}."
        ));
    }
    let mut rem = f64::from(needed);
    for (iid, qty) in stacks.drain(..) {
        if rem <= 1e-9 {
            break;
        }
        if qty <= rem + 1e-9 {
            let _ = db.remove_item(iid);
            rem -= qty;
        } else if let Some(it) = db.items.get_mut(iid) {
            it.qty = Some(qty - rem);
            rem = 0.0;
        }
    }
    Ok(())
}

fn build_side_tree_inputs(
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
            destroyed: false,
            owner_id: it.owner_id.clone().unwrap_or_default(),
            consignor_id: it.consignor_id.clone(),
        })
        .collect();
    (techs, items)
}

fn parse_side_tree_ranks(person: &PersonRecord) -> OrdMap<String, OrdMap<String, u32>> {
    let mut out = OrdMap::new();
    let Some(obj) = person.side_tree_ranks.as_ref().and_then(Value::as_object) else {
        return out;
    };
    for (tid, nv) in obj {
        let Some(nodes) = nv.as_object() else {
            continue;
        };
        let mut inner = OrdMap::new();
        for (nid, rv) in nodes {
            if let Some(rk) = rv.as_u64() {
                inner.insert(nid.clone(), rk as u32);
            }
        }
        out.insert(tid.clone(), inner);
    }
    out
}

fn encode_side_tree_ranks(ranks: &OrdMap<String, OrdMap<String, u32>>) -> Value {
    let mut outer = serde_json::Map::new();
    for (tid, nodes) in ranks.iter() {
        let mut inner = serde_json::Map::new();
        for (nid, &rk) in nodes.iter() {
            inner.insert(nid.clone(), json!(rk));
        }
        outer.insert(tid.clone(), Value::Object(inner));
    }
    Value::Object(outer)
}

fn way_state_from_person(person: &PersonRecord, db: &WorldDb) -> WayCharState {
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
    WayCharState {
        id: person.id.clone(),
        realm_index: person.realm_index.max(0) as u32,
        sect_key,
        ways_unlocked: extract_unlocked_ways(person),
        way_nodes_open: extract_way_nodes_open(person),
        way_glimpses_used: glimpses,
        avatar_way_id: None,
        tree_points: person.tree_points.unwrap_or(0).max(0) as u32,
        root: extract_root_state(person),
    }
}

fn build_signals_from_person(person: &PersonRecord) -> BuildSignals {
    let mut sig = BuildSignals::default();
    let root = extract_root_state(person);
    for (el, val) in root.elements.iter().chain(root.variants.iter()) {
        sig.elems.insert(el.clone(), (*val / 50.0).max(0.2));
    }
    sig
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_core::{GodotPcg32, IdKey, PersonId};
    use sim_data::PersonRecord;
    use sim_state::{SessionState, WorldDb};

    #[test]
    fn choose_start_replaces_single_existing_start_node() {
        let mut db = WorldDb::default();
        let pid = PersonId::from_raw(1).expect("nonzero person id");
        let person = PersonRecord {
            id: pid.to_string(),
            is_player: true,
            tree_nodes: vec![69],
            ..PersonRecord::default()
        };
        db.people.insert(pid, person);

        let mut session = SessionState {
            player_id: pid.to_string(),
            ..SessionState::default()
        };
        let mut rng = GodotPcg32::from_seed(1);
        let mut observer_mode = false;
        let mut storyteller_preset = String::new();
        let mut storyteller_overrides = std::collections::BTreeMap::new();
        let mut watched_targets = sim_core::OrdMap::new();
        let mut pinned_replays = Vec::new();
        let mut active_diagram_preset = String::new();
        let mut ctx = ActionCtx {
            year: 1200,
            season: 0,
            seed: 1,
            locale: "en",
            rng: &mut rng,
            session: &mut session,
            db: &mut db,
            game_data: None,
            dao_graph: None,
            mastery_idx: None,
            way_catalog: None,
            observer_mode: &mut observer_mode,
            storyteller_preset: &mut storyteller_preset,
            storyteller_overrides: &mut storyteller_overrides,
            watched_targets: &mut watched_targets,
            pinned_replays: &mut pinned_replays,
            active_diagram_preset: &mut active_diagram_preset,
        };

        let reply = choose_start(42, &mut ctx);
        assert!(matches!(reply, Reply::ActionAck { .. }));
        assert_eq!(
            ctx.db.people.get(pid).expect("player present").tree_nodes,
            vec![42]
        );

        // With multiple allocated nodes, existing entries remain preserved.
        ctx.db
            .people
            .get_mut(pid)
            .expect("player present")
            .tree_nodes = vec![42, 704];
        let _ = choose_start(77, &mut ctx);
        assert_eq!(
            ctx.db.people.get(pid).expect("player present").tree_nodes,
            vec![77, 42, 704]
        );
    }
}
