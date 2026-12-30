//! Respec-pill consumption and side-tree rank serialization helpers split from `dao.rs`.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId};
use sim_data::PersonRecord;
use sim_rules::dao::RESPEC_PILL_ID;
use sim_state::WorldDb;

pub(super) fn consume_respec_pills(
    db: &mut WorldDb,
    pid: PersonId,
    needed: u32,
) -> Result<(), String> {
    let p_str = pid.to_string();
    let mut stacks: Vec<(sim_core::ItemId, f64)> = db
        .items_by_owner(&p_str)
        .iter()
        .copied()
        .filter_map(|iid| {
            let it = db.items.get(iid)?;
            if it.reserved.unwrap_or(false)
                || it.consigned.unwrap_or(false)
                || it.lost == Some(true)
                || it
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
            {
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
    // RC5A-P2-07: Deterministic stack drain order by ItemId.
    stacks.sort_by_key(|(iid, _)| iid.as_u32());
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

pub(crate) fn parse_side_tree_ranks(person: &PersonRecord) -> OrdMap<String, OrdMap<String, u32>> {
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

pub(crate) fn encode_side_tree_ranks(ranks: &OrdMap<String, OrdMap<String, u32>>) -> Value {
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

pub(super) fn resolve_glimpse_slot_key(
    pending: &Value,
    fallback_realm: Option<i64>,
) -> Option<String> {
    pending
        .get("slot_key")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| {
            pending
                .get("realm")
                .and_then(Value::as_i64)
                .map(|r| r.to_string())
        })
        .or_else(|| fallback_realm.map(|r| r.to_string()))
}

pub(super) fn mark_glimpse_slot_used(
    p: &mut PersonRecord,
    slot_k: &str,
    avatar_key: &str,
    avatar_way_id: Option<&str>,
) {
    // RC14-5A-15: Only bonus tribulation rewards bypass realm glimpse consumption;
    // Dao slips consume their real realm/avatar slot key cleanly.
    if slot_k == "tribulation_reward" {
        return;
    }
    let used = p.way_glimpses_used.get_or_insert_with(|| json!({}));
    if let Some(m) = used.as_object_mut() {
        m.insert(slot_k.to_owned(), Value::Bool(true));
    }
    p.extras
        .insert(format!("way_glimpse_used:{slot_k}"), Value::Bool(true));
    if slot_k == avatar_key
        && let Some(wid) = avatar_way_id
    {
        p.avatar_way_id = Some(wid.to_owned());
        p.extras.shift_remove("avatar_way_id");
    }
}

fn parse_glimpse_category(val: &Value, person: &PersonRecord) -> String {
    let clean = |s: &str| {
        let t = s.trim();
        (!t.is_empty() && !t.eq_ignore_ascii_case("any")).then(|| t.to_owned())
    };
    val.get("category")
        .and_then(Value::as_str)
        .and_then(clean)
        .or_else(|| {
            val.get("focus_category")
                .and_then(Value::as_str)
                .and_then(clean)
        })
        .or_else(|| {
            person
                .extras
                .get("dao_focus_category")
                .and_then(Value::as_str)
                .and_then(clean)
        })
        .unwrap_or_default()
}

fn parse_preferred_ways(val: &Value) -> Vec<String> {
    val.get("preferred_ways")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

/// Materializes canonical non-empty `offers` / `offer` arrays onto an event-triggered
/// `pending_way_glimpse` when `way_id` / `offers` were deferred (`RC16-5A-29`, `IC-W16-M2-09`).
pub(crate) fn materialize_event_dao_glimpse(
    pid: PersonId,
    glimpse: &mut Value,
    ctx: &crate::actions::ActionCtx<'_>,
) {
    use crate::views::dao::{build_signals_from_person, way_state_from_person};
    use sim_rules::dao::way::{DaoWayCatalog, glimpse_offers_with_manuals};
    use sim_rules::dao::way_glimpse::{GlimpseDrawParams, ManualAffinity};

    let Some(obj) = glimpse.as_object_mut() else {
        return;
    };
    // Strip empty `"way_id": ""` emitted by legacy/v1 payloads.
    if obj
        .get("way_id")
        .and_then(Value::as_str)
        .is_some_and(|s| s.trim().is_empty())
    {
        obj.remove("way_id");
    }
    let existing_offers: Vec<String> = obj
        .get("offers")
        .or_else(|| obj.get("offer"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    if !existing_offers.is_empty() {
        obj.insert("offers".to_owned(), json!(existing_offers));
        obj.insert("offer".to_owned(), json!(existing_offers));
        let is_fixed_existing = obj.get("fixed_offer").and_then(Value::as_bool) == Some(true)
            || obj
                .get("pinned_way_id")
                .and_then(Value::as_str)
                .is_some_and(|s| !s.trim().is_empty())
            || obj.get("slot_key").and_then(Value::as_str) == Some("tribulation_reward")
            || obj
                .get("source_event")
                .and_then(Value::as_str)
                .is_some_and(|s| {
                    s.starts_with("tribulation_reward:")
                        || (s.starts_with("dao_slip:") && existing_offers.len() <= 1)
                });
        if existing_offers.len() > 1 && !is_fixed_existing {
            obj.remove("way_id");
        } else if is_fixed_existing && existing_offers.len() == 1 {
            obj.insert("fixed_offer".to_owned(), Value::Bool(true));
            if !obj.contains_key("way_id") {
                obj.insert(
                    "way_id".to_owned(),
                    Value::String(existing_offers[0].clone()),
                );
            }
        }
        return;
    }
    if let Some(wid) = obj
        .get("way_id")
        .or_else(|| obj.get("pinned_way_id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
    {
        obj.insert("way_id".to_owned(), Value::String(wid.clone()));
        obj.insert("fixed_offer".to_owned(), Value::Bool(true));
        obj.insert("offers".to_owned(), json!([wid]));
        obj.insert("offer".to_owned(), json!([wid]));
        return;
    }
    let (Some(gd), Some(person)) = (ctx.game_data, ctx.db.people.get(pid)) else {
        return;
    };
    let owned_cat;
    let cat = match ctx.way_catalog {
        Some(c) => c,
        None if !gd.dao_ways.is_empty() => {
            owned_cat = DaoWayCatalog::from_game_data_unchecked(gd);
            &owned_cat
        }
        None => return,
    };
    let state = way_state_from_person(person, ctx.db);
    let signals = build_signals_from_person(person, ctx.db, Some(gd), ctx.mastery_idx);
    let manuals = ManualAffinity::from_person(person, gd);
    let fcat = parse_glimpse_category(&Value::Object(obj.clone()), person);
    let ev_bonus = obj
        .get("bonus")
        .or_else(|| obj.get("offer_bonus"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0) as u32;
    let base_bonus = person
        .extras
        .get("dao_offer_bonus")
        .and_then(Value::as_u64)
        .map_or(0_u32, |n| n.min(u64::from(u32::MAX)) as u32);
    let offer_bonus = base_bonus.saturating_add(ev_bonus);
    let preferred = parse_preferred_ways(&Value::Object(obj.clone()));
    let src = obj
        .get("source_event")
        .and_then(Value::as_str)
        .unwrap_or("event");
    let draw_seed = format!("{}:event_glimpse:{src}:{}", ctx.seed, ctx.abs_season());
    let mut offers = glimpse_offers_with_manuals(
        cat,
        &state,
        &signals,
        &manuals,
        gd,
        &GlimpseDrawParams {
            game_seed: &draw_seed,
            offer_bonus,
            focus_category: &fcat,
        },
    );
    // Prioritize eligible `preferred_ways` when authored by the event effect.
    if !preferred.is_empty() {
        let desired_k = offers.len().max(3 + offer_bonus as usize);
        let mut prioritized = Vec::new();
        for pw in &preferred {
            if cat.way(pw).is_some()
                && !state.ways_unlocked.contains(pw)
                && !prioritized.contains(pw)
            {
                prioritized.push(pw.clone());
            }
        }
        for o in offers {
            if prioritized.len() >= desired_k {
                break;
            }
            if !prioritized.contains(&o) {
                prioritized.push(o);
            }
        }
        offers = prioritized;
    }
    if !offers.is_empty() {
        obj.remove("way_id");
        obj.insert("offers".to_owned(), json!(offers));
        obj.insert("offer".to_owned(), json!(offers));
        if !fcat.is_empty() {
            obj.insert("focus_category".to_owned(), Value::String(fcat));
        }
    }
}

/// Executes 1-time `way_reroll_glimpse` on an active `pending_way_glimpse`
/// (`RC14-5A-46`, `RC16-5A-11`, `RC16-5A-29`).
pub(super) fn reroll_pending_way_glimpse(
    slot_index: u32,
    ctx: &mut crate::actions::ActionCtx<'_>,
) -> sim_api::Reply {
    use crate::actions::{ack, err};
    use crate::views::dao::{build_signals_from_person, way_state_from_person};
    use crate::views::resolve_person_id;
    use sim_rules::dao::way::glimpse_offers_with_manuals;
    use sim_rules::dao::way_glimpse::{GlimpseDrawParams, ManualAffinity};

    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let (Some(cat), Some(gd)) = (ctx.way_catalog, ctx.game_data) else {
        return err("glimpse_unavailable", "glimpse_unavailable");
    };
    // RC16-5A-11: Fixed single-Way grants (tribulation rewards, bound dao slips) cannot be rerolled.
    let pending = &ctx.session.pending_way_glimpse;
    let offer_count = pending
        .get("offers")
        .or_else(|| pending.get("offer"))
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    let is_fixed = pending.get("fixed_offer").and_then(Value::as_bool) == Some(true)
        || pending
            .get("pinned_way_id")
            .and_then(Value::as_str)
            .is_some_and(|s| !s.trim().is_empty())
        || pending.get("slot_key").and_then(Value::as_str) == Some("tribulation_reward")
        || pending
            .get("source_event")
            .and_then(Value::as_str)
            .is_some_and(|s| {
                s.starts_with("tribulation_reward:")
                    || (s.starts_with("dao_slip:") && offer_count <= 1)
            });
    if is_fixed {
        return err("reroll_not_allowed", "Fixed Way grants cannot be rerolled.");
    }
    let used = pending
        .get("rerolls_used")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if used >= 1 {
        return err(
            "reroll_exhausted",
            "This Way Glimpse has already been rerolled.",
        );
    }
    let Some(person) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    let orig_state = way_state_from_person(person, ctx.db);
    let mut fresh_state = orig_state.clone();
    let prev_offer: Vec<String> = pending
        .get("offer")
        .or_else(|| pending.get("offers"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    for wid in &prev_offer {
        if !fresh_state.ways_unlocked.contains(wid) {
            fresh_state.ways_unlocked.push(wid.clone());
        }
    }
    let fcat = parse_glimpse_category(pending, person);
    let ev_bonus = pending
        .get("bonus")
        .or_else(|| pending.get("offer_bonus"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0) as u32;
    let base_bonus = person
        .extras
        .get("dao_offer_bonus")
        .and_then(Value::as_u64)
        .map_or(0_u32, |n| n.min(u64::from(u32::MAX)) as u32);
    let offer_bonus = base_bonus.saturating_add(ev_bonus);
    let preferred = parse_preferred_ways(pending);
    let signals = build_signals_from_person(person, ctx.db, Some(gd), ctx.mastery_idx);
    let manuals = ManualAffinity::from_person(person, gd);
    let reroll_seed = format!("{}:reroll:{}", ctx.seed, used + 1);
    let draw_params = GlimpseDrawParams {
        game_seed: &reroll_seed,
        offer_bonus,
        focus_category: &fcat,
    };
    let desired_k = prev_offer.len().max(3 + offer_bonus as usize);
    let mut offers =
        glimpse_offers_with_manuals(cat, &fresh_state, &signals, &manuals, gd, &draw_params);
    // RC16-5A-11 (`dao_way.gd:2488`): when fewer than `k` unoffered Ways remain in the fresh
    // pool, fall back to the full eligible unlocked pool (excluding only truly unlocked Ways).
    if offers.len() < desired_k {
        let full =
            glimpse_offers_with_manuals(cat, &orig_state, &signals, &manuals, gd, &draw_params);
        if full.len() > offers.len() {
            offers = full;
        }
    }
    if !preferred.is_empty() && offers.len() < desired_k {
        for pw in &preferred {
            if offers.len() >= desired_k {
                break;
            }
            if cat.way(pw).is_some()
                && !orig_state.ways_unlocked.contains(pw)
                && !offers.contains(pw)
            {
                offers.push(pw.clone());
            }
        }
    }
    if offers.is_empty() {
        return err(
            "no_alternate_ways",
            "No alternate Dao Ways available to reroll.",
        );
    }
    let primary = offers
        .get(slot_index as usize)
        .or_else(|| offers.first())
        .cloned()
        .unwrap_or_default();
    if let Some(obj) = ctx.session.pending_way_glimpse.as_object_mut() {
        obj.remove("way_id");
        obj.insert("offer".to_owned(), json!(offers));
        obj.insert("offers".to_owned(), json!(offers));
        obj.insert("rerolls_used".to_owned(), json!(used + 1));
        obj.insert("focus_category".to_owned(), Value::String(fcat));
    }
    ack(
        "way_reroll_glimpse",
        format!("rerolled glimpse: {primary} (offers: {})", offers.len()),
    )
}

pub(super) fn encode_way_nodes_open(open_map: &OrdMap<String, Vec<u32>>) -> Value {
    let mut obj = serde_json::Map::new();
    for (k, v) in open_map.iter() {
        obj.insert(k.clone(), json!(v));
    }
    Value::Object(obj)
}

pub(super) type MasteryPlanResult =
    Result<(serde_json::Map<String, Value>, i64), (&'static str, String)>;

pub(super) fn plan_atomic_mastery_picks(
    person: &PersonRecord,
    final_open: &[u32],
    gd: &sim_data::GameData,
    graph: &sim_rules::dao::tree::DaoDoGraph,
    mi: &sim_rules::dao::mastery::MasteryIndex,
    picks: &[sim_api::command::DaoMasteryPick],
) -> MasteryPlanResult {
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
    let active = crate::views::extract_masteries(person);
    let realm = person.realm_index.max(0) as u32;
    let peak_lv = person.level_peak.max(person.level);
    let peak_realm = sim_rules::cultivation::ladder::realm_of_level(gd, peak_lv).max(0) as u32;
    let points_total = sim_rules::dao::mastery::points_total(peak_realm, bonus, gd);
    let state = sim_rules::dao::mastery::MasteryAllocState {
        open_ids: final_open,
        active_masteries: &active,
        points_total,
    };
    let pairs: Vec<(u32, String)> = picks
        .iter()
        .map(|p| (p.cluster_id, p.mastery_id.trim().to_owned()))
        .collect();
    let plan = mi.plan_allocate_batch(graph, &state, realm, gd, &pairs);
    if !plan.ok {
        return Err(("invalid_mastery_plan", plan.reason));
    }
    let mut obj = serde_json::Map::new();
    for (&cid, mid) in plan.final_masteries.iter() {
        obj.insert(cid.to_string(), Value::String(mid.clone()));
    }
    Ok((obj, plan.reallocate_fee_lt))
}

/// Pays a respec/reallocation fee using pill, breakthrough free-respec token, or Linh Thach.
///
/// Qi Refining (`fee_lt == 0`) and zero-cost subsidy refunds never consume pills or tokens.
/// Returns `Ok(true)` iff a breakthrough free-respec token was consumed.
pub(super) fn pay_respec_fee_or_token(
    db: &mut WorldDb,
    pid: PersonId,
    holder: &sim_state::Holder,
    fee_lt: i64,
    pay_with_pill: bool,
    pill_count: u32,
    cause_label: &str,
) -> Result<bool, (&'static str, String)> {
    use sim_state::MoneyCause;
    if fee_lt <= 0 {
        return Ok(false);
    }
    if pay_with_pill {
        consume_respec_pills(db, pid, pill_count.max(1)).map_err(|msg| ("no_respec_pill", msg))?;
        return Ok(false);
    }
    if db
        .people
        .get_mut(pid)
        .is_some_and(sim_rules::dao::consume_free_respec_token)
    {
        return Ok(true);
    }
    db.ledger
        .burn(
            holder,
            fee_lt as f64,
            &MoneyCause::Custom(cause_label.to_owned()),
        )
        .map_err(|e| ("insufficient_stones", e.to_string()))?;
    Ok(false)
}

/// Unallocates one Cluster Mastery slot, honoring Qi Refining free respec, tokens, pills, or LT.
pub fn unallocate_mastery(
    cluster_id: u32,
    pay_with_pill: bool,
    ctx: &mut crate::actions::ActionCtx<'_>,
) -> sim_api::Reply {
    use crate::actions::{ack, err};
    use crate::views::{extract_masteries, resolve_person_id};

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
    let holder = ctx.holder_of(pid);
    let used_token = match pay_respec_fee_or_token(
        ctx.db,
        pid,
        &holder,
        fee_lt,
        pay_with_pill,
        1,
        "mastery_unallocate",
    ) {
        Ok(tok) => tok,
        Err((code, msg)) => return err(code, msg),
    };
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
        if used_token {
            format!("cleared cluster {cluster_id} [free respec token]")
        } else {
            format!("cleared cluster {cluster_id}")
        },
    )
}

/// Unallocates one Dao Way node, honoring Way insight subsidy refunds, Qi Refining free respec,
/// breakthrough free-respec tokens, respec pills, or spirit stones.
pub fn way_unallocate(
    way_id: &str,
    node_id: u32,
    pay_with_pill: bool,
    ctx: &mut crate::actions::ActionCtx<'_>,
) -> sim_api::Reply {
    use crate::actions::{ack, err};
    use crate::views::dao::way_state_from_person;
    use crate::views::resolve_person_id;
    use sim_rules::dao::way::{node_cost as way_node_cost, preview_respec as way_preview_respec};
    use sim_rules::dao::{apply_way_insight_refund, preview_way_insight_refund};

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
    let start_id = cat.way(way_id).map_or(0, |w| w.start_id);
    let non_start_before = state
        .way_nodes_open
        .get(&way_id.to_owned())
        .map_or(0_u32, |list| {
            sim_rules::dao::count_unique_non_start(list, start_id)
        });
    let raw_cost_before = non_start_before.saturating_mul(way_node_cost(gd));
    let (free_refund, shared_refund) =
        preview_way_insight_refund(&person, way_id, plan.refunded_points, raw_cost_before);
    let mut used_token = false;
    if shared_refund > 0 {
        let holder = ctx.holder_of(pid);
        used_token = match pay_respec_fee_or_token(
            ctx.db,
            pid,
            &holder,
            plan.cost_lt,
            pay_with_pill,
            1,
            "way_respec",
        ) {
            Ok(tok) => tok,
            Err((code, msg)) => return err(code, msg),
        };
    }
    let mut open_map = state.way_nodes_open;
    if let Some(list) = open_map.get_mut(&way_id.to_owned()) {
        list.retain(|&id| id != node_id);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.way_nodes_open = Some(encode_way_nodes_open(&open_map));
        if free_refund > 0 {
            apply_way_insight_refund(p, way_id, free_refund);
        }
        if shared_refund > 0 {
            p.tree_points = Some(p.tree_points.unwrap_or(0) + i64::from(shared_refund));
        }
    }
    let note = if used_token {
        " [free respec token]"
    } else if shared_refund == 0 && free_refund > 0 {
        " [way insight subsidy]"
    } else {
        ""
    };
    ack(
        "way_unallocate",
        format!("refunded {way_id}:{node_id} (+{shared_refund} shared, +{free_refund} free){note}"),
    )
}
