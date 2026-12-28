//! Dao Do v5, Cluster Masteries, Side-Trees, and 301-Way action handlers.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::OrdMap;
use sim_rules::cultivation::ladder;
use sim_rules::dao::mastery::{self, MasteryAllocState};
use sim_rules::dao::side_tree::{
    META_FREE_SPENT, plan_allocate as side_tree_plan_alloc,
    preview_respec as side_tree_preview_respec,
};
use sim_rules::dao::tree::{AllocateRequest, RespecRequest};
use sim_rules::dao::way::{
    GlimpseDrawParams, ManualAffinity, can_glimpse as way_can_glimpse, can_open as way_can_open,
    glimpse_offers_with_manuals, glimpse_slot_key, max_ways as way_max_ways,
    meets_requirement_with_techs as way_meets_requirement_with_techs,
    preview_respec as way_preview_respec,
};
use sim_rules::dao::way_tables::AVATAR_GLIMPSE_KEY;
use sim_rules::dao::{VariantMeta, capability_def, person_capabilities};
use sim_state::{Holder, MoneyCause};

#[path = "dao_helpers.rs"]
mod dao_helpers;
use dao_helpers::{
    consume_respec_pills, encode_way_nodes_open, mark_glimpse_slot_used, resolve_glimpse_slot_key,
};
pub(crate) use dao_helpers::{
    encode_side_tree_ranks, materialize_event_dao_glimpse, parse_side_tree_ranks,
};

use crate::actions::{ActionCtx, ack, err};
use crate::views::dao::{
    apply_road_delta_to_person, build_side_tree_inputs_with_data, build_signals_from_person,
    way_state_from_person,
};
use crate::views::{
    extract_masteries, extract_open_tree_nodes, extract_root_state, resolve_person_id,
};

pub fn choose_start(start_id: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    let open = extract_open_tree_nodes(person);
    if open.len() > 1 {
        return err(
            "already_allocated",
            "Cannot change start node after allocating Dao Do marks; respec first.",
        );
    }
    let Some(g) = ctx.dao_graph else {
        return err(
            "game_data_not_loaded",
            "Dao Do graph requires loaded GameData",
        );
    };
    if !g.start_of.contains_key(&start_id) {
        return err(
            "invalid_start",
            format!("node {start_id} is not a start node"),
        );
    }
    if let Some(gd) = ctx.game_data {
        let root = extract_root_state(person);
        let meta = VariantMeta::from_game_data(gd);
        let allowed = g.starts_for(&root, &meta);
        if !allowed.is_empty() && !allowed.contains(&start_id) {
            return err(
                "invalid_start_for_root",
                format!("start node {start_id} is not permitted by current spiritual root"),
            );
        }
    }
    if let Some(person) = ctx.db.people.get_mut(pid) {
        person.tree_nodes = vec![start_id];
    }
    ack("dao_choose_start", format!("start node {start_id} set"))
}

pub fn allocate_plan(node_ids: &[u32], ctx: &mut ActionCtx<'_>) -> Reply {
    allocate_plan_with_masteries(node_ids, None, ctx)
}

pub fn allocate_plan_with_masteries(
    node_ids: &[u32],
    mastery_picks: Option<&[sim_api::command::DaoMasteryPick]>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let picks = mastery_picks.unwrap_or(&[]);
    if node_ids.is_empty() && picks.is_empty() {
        return err("empty_plan", "No Dao Do nodes or masteries specified.");
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (Some(gd), Some(graph)) = (ctx.game_data, ctx.dao_graph) else {
        return err("game_data_not_loaded", "Dao Do graph requires loaded GameData");
    };
    let Some(person_snap) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let mut open = extract_open_tree_nodes(&person_snap);
    let initial_points = person_snap.tree_points.unwrap_or(0).max(0) as u32;
    let mut points = initial_points;
    let needed = u32::try_from(node_ids.len()).unwrap_or(u32::MAX);
    let realm = person_snap.realm_index.max(0) as u32;
    let mut root = extract_root_state(&person_snap);
    let meta = VariantMeta::from_game_data(gd);
    let mut road_delta: OrdMap<String, f64> = OrdMap::new();
    let mut caps: Vec<u32> = person_capabilities(&person_snap);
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
            if plan.reason_code == "insufficient_points" {
                return err(
                    "insufficient_points",
                    sim_rules::dao::tree::DaoDoGraph::insufficient_points_reason(
                        needed,
                        initial_points,
                    ),
                );
            }
            return err(&plan.reason_code, plan.reason);
        }
        if let Some(c) = plan.cap_granted {
            if !gd.dao_do_capabilities.is_empty() && capability_def(gd, c).is_none() {
                return err("unknown_capability", format!("unknown capability #{c}"));
            }
            if !caps.contains(&c) {
                caps.push(c);
            }
        }
        if !plan.road_grants.is_empty() {
            for (el, &amt) in plan.road_grants.iter() {
                let prev_r = root.road.get(el).copied().unwrap_or(0.0);
                root.road.insert(el.clone(), prev_r + amt);
                let prev_d = road_delta.get(el).copied().unwrap_or(0.0);
                road_delta.insert(el.clone(), prev_d + amt);
            }
            if !root.variants.is_empty() {
                root.recompute_derived(&meta);
            }
        }
        open.push(node_id);
        points = points.saturating_sub(plan.point_cost);
        allocated = allocated.saturating_add(1);
    }

    let mastery_result = if !picks.is_empty() {
        let Some(mi) = ctx.mastery_idx else {
            return err("game_data_not_loaded", "Cluster Mastery index not loaded");
        };
        match dao_helpers::plan_atomic_mastery_picks(&person_snap, &open, gd, graph, mi, picks) {
            Ok(res) => Some(res),
            Err((c, m)) => return err(c, m),
        }
    } else {
        None
    };
    if let Some((_, fee_lt)) = mastery_result.as_ref()
        && *fee_lt > 0
    {
        let holder = ctx.holder_of(pid);
        if let Err(e) = ctx.db.ledger.burn(
            &holder,
            *fee_lt as f64,
            &MoneyCause::Custom("mastery_reallocate".to_owned()),
        ) {
            return err("insufficient_stones", e.to_string());
        }
    }
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    person.tree_nodes = open;
    person.tree_points = Some(i64::from(points));
    if !road_delta.is_empty() {
        apply_road_delta_to_person(person, &road_delta, &meta);
    }
    if !caps.is_empty() {
        person.capabilities = Some(json!(caps));
    }
    if let Some((obj, _)) = mastery_result {
        person.dao_do_masteries = Some(Value::Object(obj));
    }
    ack(
        "dao_allocate_plan",
        format!("allocated {allocated} node(s), {} mastery pick(s)", picks.len()),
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
    if !plan.road_purity_reversals.is_empty() {
        let neg: OrdMap<String, f64> = plan
            .road_purity_reversals
            .iter()
            .map(|(k, &v)| (k.clone(), -v))
            .fold(OrdMap::new(), |mut acc, (k, v)| {
                acc.insert(k, v);
                acc
            });
        let meta = VariantMeta::from_game_data(gd);
        apply_road_delta_to_person(person, &neg, &meta);
    }
    if !plan.caps_removed.is_empty() {
        let next_caps: Vec<u32> = held_caps
            .into_iter()
            .filter(|c| !plan.caps_removed.contains(c))
            .collect();
        person.capabilities = Some(json!(next_caps));
        let second_cap = sim_rules::cultivation::cong_phap::CongPhapConfig::from_game_data(gd)
            .second_main_capability;
        if plan.caps_removed.contains(&second_cap) {
            person.second_tech = None;
        }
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
    let (Some(gd), Some(graph), Some(mi)) = (ctx.game_data, ctx.dao_graph, ctx.mastery_idx) else {
        return err(
            "game_data_not_loaded",
            "Cluster Mastery validation requires loaded GameData, graph, and index",
        );
    };
    let (open, active, realm, peak_lv, bonus_pts) = {
        let Some(person) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        let bonus = person
            .bonus_mastery_points
            .map(|v| v.max(0) as u32)
            .or_else(|| {
                person
                    .extras
                    .get("bonus_mastery_points")
                    .and_then(Value::as_u64)
                    .map(|v| v as u32)
            })
            .unwrap_or(0);
        (
            extract_open_tree_nodes(person),
            extract_masteries(person),
            person.realm_index.max(0) as u32,
            person.level_peak.max(person.level),
            bonus,
        )
    };
    let peak_realm = ladder::realm_of_level(gd, peak_lv).max(0) as u32;
    let points_total = mastery::points_total(peak_realm, bonus_pts, gd);
    let state = MasteryAllocState {
        open_ids: &open,
        active_masteries: &active,
        points_total,
    };
    let plan = mi.plan_allocate_batch(
        graph,
        &state,
        realm,
        gd,
        &[(cluster_id, mastery_id.trim().to_owned())],
    );
    if !plan.ok {
        return err(&plan.reason_code, plan.reason);
    }
    if plan.reallocate_fee_lt > 0 {
        let holder = ctx.holder_of(pid);
        if let Err(e) = ctx.db.ledger.burn(
            &holder,
            plan.reallocate_fee_lt as f64,
            &MoneyCause::Custom("mastery_reallocate".to_owned()),
        ) {
            return err("insufficient_stones", e.to_string());
        }
    }
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut obj = serde_json::Map::new();
    for (&cid, mid) in plan.final_masteries.iter() {
        obj.insert(cid.to_string(), Value::String(mid.clone()));
    }
    person.dao_do_masteries = Some(Value::Object(obj));
    ack(
        "dao_apply_mastery",
        format!("cluster {cluster_id} -> {mastery_id}"),
    )
}

pub fn unallocate_mastery(
    cluster_id: u32,
    pay_with_pill: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (Some(gd), Some(mi)) = (ctx.game_data, ctx.mastery_idx) else {
        return err(
            "game_data_not_loaded",
            "Cluster Mastery unallocation requires loaded GameData and index",
        );
    };
    let (active, realm) = {
        let Some(person) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        (extract_masteries(person), person.realm_index.max(0) as u32)
    };
    let fee_lt = match mi.can_unallocate(&active, realm, gd, cluster_id) {
        Ok(fee) => fee,
        Err((code, msg)) => return err(code, msg),
    };
    if pay_with_pill {
        if let Err(msg) = consume_respec_pills(ctx.db, pid, 1) {
            return err("no_respec_pill", msg);
        }
    } else if fee_lt > 0 {
        let holder = ctx.holder_of(pid);
        if let Err(e) = ctx.db.ledger.burn(
            &holder,
            fee_lt as f64,
            &MoneyCause::Custom("mastery_unallocate".to_owned()),
        ) {
            return err("insufficient_stones", e.to_string());
        }
    }
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let key = cluster_id.to_string();
    if let Some(map) = person
        .dao_do_masteries
        .as_mut()
        .and_then(Value::as_object_mut)
    {
        map.remove(&key);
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
    let (techs, items) = build_side_tree_inputs_with_data(&person, ctx.db, Some(gd));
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
    let (techs, items) = build_side_tree_inputs_with_data(&person, ctx.db, Some(gd));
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
        if !plan.refunds_shared {
            let meta_key = META_FREE_SPENT.to_owned();
            let prev_free = nodes.get(&meta_key).copied().unwrap_or(0);
            if prev_free <= 1 {
                nodes.shift_remove(&meta_key);
            } else {
                nodes.insert(meta_key, prev_free - 1);
            }
        }
        let has_ranks = nodes.iter().any(|(k, &v)| !k.starts_with("__") && v > 0);
        if !has_ranks {
            all_ranks.shift_remove(&plan.tree_id);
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
    if crate::actions::has_pending_value(&ctx.session.pending_way_glimpse) {
        return dao_helpers::reroll_pending_way_glimpse(slot_index, ctx);
    }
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
    let signals = build_signals_from_person(person, ctx.db, Some(gd), ctx.mastery_idx);
    let manuals = ManualAffinity::from_person(person, gd);
    // RC14-5A-46: Thread `dao_focus_category` and `dao_offer_bonus` matching `views/dao_helpers.rs`.
    let focus_category = person
        .extras
        .get("dao_focus_category")
        .and_then(Value::as_str)
        .map(str::trim)
        .unwrap_or("");
    let offer_bonus = person
        .extras
        .get("dao_offer_bonus")
        .and_then(Value::as_u64)
        .map_or(0_u32, |n| n.min(u64::from(u32::MAX)) as u32);
    let offers = glimpse_offers_with_manuals(
        cat,
        &state,
        &signals,
        &manuals,
        gd,
        &GlimpseDrawParams {
            game_seed: &ctx.seed.to_string(),
            offer_bonus,
            focus_category,
        },
    );
    let Some(primary) = offers.get(slot_index as usize).cloned() else {
        return err(
            "invalid_slot_index",
            format!(
                "Glimpse slot {slot_index} is out of bounds (available: {}).",
                offers.len()
            ),
        );
    };
    let slot_key =
        glimpse_slot_key(cat, &state, gd).unwrap_or_else(|| person.realm_index.to_string());
    ctx.session.pending_way_glimpse = json!({
        "slot_index": slot_index,
        "slot_key": slot_key,
        "realm": person.realm_index,
        "offer": offers,
        "offers": offers,
        "rerolls_used": 0,
        "focus_category": focus_category,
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
    let way_key = way_id.trim();
    // R3_C02 P0-01 / v1 GS:10220-10255: decline path prevents soft-lock at 0 tree points or Way cap.
    if way_key.is_empty() || way_key == "decline" {
        if !crate::actions::has_pending_value(&ctx.session.pending_way_glimpse) {
            return err("no_pending_way_glimpse", "No Way Glimpse offer is waiting.");
        }
        let fallback = ctx.db.people.get(pid).map(|p| p.realm_index);
        let sk = resolve_glimpse_slot_key(&ctx.session.pending_way_glimpse, fallback)
            .unwrap_or_else(|| "0".to_owned());
        ctx.session.pending_way_glimpse = Value::Null;
        if let Some(p) = ctx.db.people.get_mut(pid) {
            mark_glimpse_slot_used(p, &sk, AVATAR_GLIMPSE_KEY, None);
        }
        return ack("way_apply", format!("declined Way glimpse (slot {sk})"));
    }
    let (Some(cat), Some(gd)) = (ctx.way_catalog, ctx.game_data) else {
        return err(
            "game_data_not_loaded",
            "Dao Way validation requires GameData",
        );
    };
    let Some(person) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    if !cat.ways.contains_key(&way_key.to_owned()) {
        return err("unknown_way", format!("unknown Dao Way '{way_key}'"));
    }
    let mut state = way_state_from_person(&person, ctx.db);
    let mut consumed_glimpse = false;
    if !state.ways_unlocked.iter().any(|w| w == way_key) {
        let offered = ctx
            .session
            .pending_way_glimpse
            .get("offer")
            .or_else(|| ctx.session.pending_way_glimpse.get("offers"))
            .and_then(Value::as_array)
            .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(way_key)))
            || ctx
                .session
                .pending_way_glimpse
                .get("way_id")
                .and_then(Value::as_str)
                == Some(way_key);
        if !offered {
            return err("not_glimpsed", format!("Way '{way_key}' has not been glimpsed."));
        }
        if state.ways_unlocked.len() >= way_max_ways(cat, &state) {
            return err("max_ways", "Maximum number of Dao Ways already unlocked.");
        }
        if let Some(wg) = cat.way(way_key) {
            let root = extract_root_state(&person);
            let manuals = ManualAffinity::from_person(&person, gd);
            if !way_meets_requirement_with_techs(wg, &root, gd, &manuals.tech_kinds) {
                return err("requirement_not_met", format!("Spiritual root does not meet requirement for Way '{way_key}'."));
            }
        }
        state.ways_unlocked.push(way_key.to_owned());
        consumed_glimpse = true;
    } else if crate::actions::has_pending_value(&ctx.session.pending_way_glimpse) {
        return err("glimpse_waiting", "Resolve your pending Way glimpse first.");
    }
    let start_id = cat.way(way_key).map_or(0, |w| w.start_id);
    let (point_cost, capstones_len, open_node_opt) = if consumed_glimpse && node_id == start_id {
        (0_u32, 0_usize, Some(start_id))
    } else {
        let mut check_state = state.clone();
        if consumed_glimpse {
            let k = way_key.to_owned();
            let mut open_list = check_state.way_nodes_open.get(&k).cloned().unwrap_or_default();
            if !open_list.contains(&start_id) { open_list.push(start_id); }
            check_state.way_nodes_open.insert(k, open_list);
        }
        let plan = match way_can_open(cat, &check_state, gd, way_key, &[node_id]) {
            Ok(pl) => pl,
            Err((code, msg)) => return err(code, msg),
        };
        (plan.point_cost, plan.capstones_bought.len(), Some(node_id))
    };
    let mut open_map = state.way_nodes_open;
    let key = way_key.to_owned();
    let entry = open_map.get(&key).cloned().unwrap_or_default();
    let mut list = entry;
    if consumed_glimpse && !list.contains(&start_id) {
        list.push(start_id);
    }
    if let Some(nid) = open_node_opt
        && !list.contains(&nid)
    {
        list.push(nid);
    }
    open_map.insert(key, list);
    let encoded_open = encode_way_nodes_open(&open_map);
    if consumed_glimpse {
        let fallback = ctx.db.people.get(pid).map(|p| p.realm_index);
        let sk = resolve_glimpse_slot_key(&ctx.session.pending_way_glimpse, fallback);
        ctx.session.pending_way_glimpse = Value::Null;
        if let Some(p) = ctx.db.people.get_mut(pid)
            && let Some(slot_k) = sk
        {
            mark_glimpse_slot_used(p, &slot_k, AVATAR_GLIMPSE_KEY, Some(way_key));
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.ways_unlocked = Some(json!(state.ways_unlocked));
        p.way_nodes_open = Some(encoded_open);
        p.tree_points = Some(i64::from(state.tree_points.saturating_sub(point_cost)));
    }
    ack(
        "way_apply",
        format!("opened {way_key}:{node_id} (cost={point_cost}, capstones={capstones_len})"),
    )
}

pub fn way_unallocate(way_id: &str, node_id: u32, pay_with_pill: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (Some(cat), Some(gd)) = (ctx.way_catalog, ctx.game_data) else {
        return err("not_glimpsed", format!("Way '{way_id}' has not been glimpsed."));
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
        let cause = MoneyCause::Custom("way_respec".to_owned());
        if let Err(e) = ctx.db.ledger.burn(&holder, plan.cost_lt as f64, &cause) {
            return err("insufficient_stones", e.to_string());
        }
    }
    let mut open_map = state.way_nodes_open;
    if let Some(list) = open_map.get_mut(&way_id.to_owned()) {
        list.retain(|&id| id != node_id);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.way_nodes_open = Some(encode_way_nodes_open(&open_map));
        p.tree_points = Some(p.tree_points.unwrap_or(0) + i64::from(plan.refunded_points));
    }
    ack("way_unallocate", format!("refunded {way_id}:{node_id} (+{} pts)", plan.refunded_points))
}
