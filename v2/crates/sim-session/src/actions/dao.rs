//! Dao Do v5, Cluster Masteries, Side-Trees, and 301-Way action handlers.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_rules::dao::tree::{AllocateRequest, RespecRequest};
use sim_state::{Holder, MoneyCause};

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
    let mut caps: Vec<u32> = Vec::new();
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
        open.push(node_id);
        points = points.saturating_sub(plan.point_cost);
        if let Some(c) = plan.cap_granted {
            caps.push(c);
        }
        allocated = allocated.saturating_add(1);
    }

    person.tree_nodes = open;
    person.tree_points = Some(i64::from(points));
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
    let (open, active_masteries, realm, prev_points) = {
        let Some(person) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        (
            extract_open_tree_nodes(person),
            extract_masteries(person),
            person.realm_index.max(0) as u32,
            person.tree_points.unwrap_or(0).max(0) as u32,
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
    if !pay_with_pill && plan.cost_lt > 0 {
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
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let pts = person.tree_points.unwrap_or(0);
    if pts <= 0 {
        return err("no_points", "no unspent Dao Do points");
    }
    let root = person.side_tree_ranks.get_or_insert_with(|| json!({}));
    if let Some(map) = root.as_object_mut() {
        let entry = map.entry(tree_id.to_owned()).or_insert_with(|| json!({}));
        if let Some(nodes) = entry.as_object_mut() {
            let cur = nodes.get(node_id).and_then(Value::as_u64).unwrap_or(0);
            nodes.insert(node_id.to_owned(), json!(cur + 1));
        }
    }
    person.tree_points = Some(pts - 1);
    ack("side_tree_apply", format!("{tree_id}:{node_id} +1"))
}

pub fn side_tree_unallocate(
    tree_id: &str,
    node_id: &str,
    _pay_with_pill: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut refunded = false;
    if let Some(Value::Object(map)) = person.side_tree_ranks.as_mut()
        && let Some(Value::Object(nodes)) = map.get_mut(tree_id)
    {
        let cur = nodes.get(node_id).and_then(Value::as_u64).unwrap_or(0);
        if cur > 0 {
            if cur == 1 {
                nodes.remove(node_id);
            } else {
                nodes.insert(node_id.to_owned(), json!(cur - 1));
            }
            refunded = true;
        }
    }
    if !refunded {
        return err(
            "not_allocated",
            format!("Side tree '{tree_id}' node '{node_id}' is not allocated."),
        );
    }
    person.tree_points = Some(person.tree_points.unwrap_or(0) + 1);
    ack("side_tree_unallocate", format!("{tree_id}:{node_id} -1"))
}

pub fn way_glimpse(slot_index: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(cat) = ctx.way_catalog else {
        return err("glimpse_unavailable", "glimpse_unavailable");
    };
    let Some(person) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    if person.realm_index < 1 {
        return err("glimpse_unavailable", "glimpse_unavailable");
    }
    let unlocked = extract_unlocked_ways(person);
    let candidate = cat
        .ways
        .keys()
        .find(|w| !unlocked.contains(*w))
        .or_else(|| cat.ways.keys().next())
        .cloned();
    let Some(way_id) = candidate else {
        return err("glimpse_unavailable", "glimpse_unavailable");
    };
    ctx.session.pending_way_glimpse = json!({
        "slot_index": slot_index,
        "way_id": way_id,
    });
    ack(
        "way_glimpse",
        format!("glimpse slot {slot_index}: {way_id}"),
    )
}

pub fn way_apply(way_id: &str, node_id: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if let Some(cat) = ctx.way_catalog
        && !cat.ways.contains_key(&way_id.to_owned())
    {
        return err("unknown_way", format!("unknown Dao Way '{way_id}'"));
    }
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let pts = person.tree_points.unwrap_or(0);
    if pts <= 0 {
        return err("no_points", "no unspent Dao Do points");
    }
    let mut unlocked = extract_unlocked_ways(person);
    if !unlocked.iter().any(|w| w == way_id) {
        unlocked.push(way_id.to_owned());
        person.ways_unlocked = Some(json!(unlocked));
    }
    let mut open_map = extract_way_nodes_open(person);
    let key = way_id.to_owned();
    if let Some(list) = open_map.get_mut(&key) {
        if list.contains(&node_id) {
            return err("already_open", format!("{way_id}:{node_id} already open"));
        }
        list.push(node_id);
    } else {
        open_map.insert(key, vec![node_id]);
    }
    let mut obj = serde_json::Map::new();
    for (k, v) in open_map.iter() {
        obj.insert(k.clone(), json!(v));
    }
    person.way_nodes_open = Some(Value::Object(obj));
    person.tree_points = Some(pts - 1);
    ack("way_apply", format!("opened {way_id}:{node_id}"))
}

pub fn way_unallocate(
    way_id: &str,
    node_id: u32,
    _pay_with_pill: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut open_map = extract_way_nodes_open(person);
    let Some(list) = open_map.get_mut(&way_id.to_owned()) else {
        return err(
            "not_glimpsed",
            format!("Way '{way_id}' has not been glimpsed."),
        );
    };
    let before = list.len();
    list.retain(|&id| id != node_id);
    if list.len() == before {
        return err("not_allocated", format!("{way_id}:{node_id} not open"));
    }
    let mut obj = serde_json::Map::new();
    for (k, v) in open_map.iter() {
        obj.insert(k.clone(), json!(v));
    }
    person.way_nodes_open = Some(Value::Object(obj));
    person.tree_points = Some(person.tree_points.unwrap_or(0) + 1);
    ack("way_unallocate", format!("refunded {way_id}:{node_id}"))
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
