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

/// Executes 1-time `way_reroll_glimpse` on an active `pending_way_glimpse` (`RC14-5A-46`).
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
    let used = ctx
        .session
        .pending_way_glimpse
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
    let mut state = way_state_from_person(person, ctx.db);
    let prev_offer: Vec<String> = ctx
        .session
        .pending_way_glimpse
        .get("offer")
        .or_else(|| ctx.session.pending_way_glimpse.get("offers"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    for wid in &prev_offer {
        if !state.ways_unlocked.contains(wid) {
            state.ways_unlocked.push(wid.clone());
        }
    }
    let fcat = person
        .extras
        .get("dao_focus_category")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            ctx.session
                .pending_way_glimpse
                .get("focus_category")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("")
        .to_owned();
    let offer_bonus = person
        .extras
        .get("dao_offer_bonus")
        .and_then(Value::as_u64)
        .map_or(0_u32, |n| n.min(u64::from(u32::MAX)) as u32);
    let signals = build_signals_from_person(person, ctx.db, Some(gd), ctx.mastery_idx);
    let manuals = ManualAffinity::from_person(person, gd);
    let reroll_seed = format!("{}:reroll:{}", ctx.seed, used + 1);
    let offers = glimpse_offers_with_manuals(
        cat,
        &state,
        &signals,
        &manuals,
        gd,
        &GlimpseDrawParams {
            game_seed: &reroll_seed,
            offer_bonus,
            focus_category: &fcat,
        },
    );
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
        obj.insert("way_id".to_owned(), Value::String(primary.clone()));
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
