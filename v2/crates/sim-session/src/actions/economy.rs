//! Market trading, Pavilion pawn/showcase, barter, auctions, crafting, abode, and beast handlers.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_state::{Holder, MarketKey, MoneyCause};
use sim_world::auctions::{
    auction_bid, auction_enter, auction_leave, auction_pass, cancel_consignment, collect_claim_box,
    consign_auction_item,
};
use sim_world::economy::barter::barter_commit;
use sim_world::economy::market_ops::{bulk_buy, bulk_sell};
use sim_world::economy::pavilion::{buy_showcase, pawn_item_desk};
use sim_world::provinces::cave_abode::{claim_abode, raise_abode};

use crate::actions::{ActionCtx, ack, err, parse_item_id, parse_person_id, parse_place_id};
use crate::views::resolve_person_id;

pub fn market_trade(
    market_id: &str,
    good_id: &str,
    side: &str,
    qty: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let place_id = resolve_market_place(ctx, market_id);
    let Some(place_id) = place_id else {
        return err("no_market", format!("market '{market_id}' not found"));
    };
    let known_good = ctx
        .db
        .markets
        .get(&market_id.to_owned())
        .and_then(|m| m.fields.get(&"classes".to_owned()))
        .and_then(|cs| cs.get(good_id))
        .is_some();
    if !known_good {
        return err("not_for_sale", format!("good '{good_id}' not_for_sale"));
    }
    let out = match side {
        "buy" => bulk_buy(ctx.db, pid, &place_id, good_id, i64::from(qty), 10.0),
        "sell" => bulk_sell(ctx.db, pid, &place_id, good_id, i64::from(qty), 10.0),
        _ => return err("invalid_side", format!("invalid side '{side}'")),
    };
    if out.ok {
        ack(
            "market_trade",
            format!("{side} {qty}x {good_id} ({} LT)", out.total_stones),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn market_buy_showcase(market_id: &str, item_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_in_showcase", "not_in_showcase");
    };
    let Some(place_id) = resolve_market_place(ctx, market_id) else {
        return err("no_market", "no_market");
    };
    let out = buy_showcase(ctx.db, pid, &place_id, iid);
    if out.ok {
        ack(
            "market_buy_showcase",
            format!("bought showcase {item_id} for {} LT", out.total_stones),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn pawn_item(market_id: &str, item_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", "not_owned");
    };
    let Some(place_id) = resolve_market_place(ctx, market_id) else {
        return err("no_market", "no_market");
    };
    let out = pawn_item_desk(ctx.db, pid, &place_id, iid, ctx.year, ctx.season);
    if out.ok {
        ack(
            "pawn_item",
            format!("pawned {item_id} for {} LT", out.total_stones),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn barter_commit_cmd(
    partner_id: &str,
    give_item_ids: &[String],
    take_item_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(npc_id) = parse_person_id(partner_id) else {
        return err("invalid_npc", format!("unknown partner '{partner_id}'"));
    };
    let give: Vec<_> = give_item_ids
        .iter()
        .filter_map(|s| parse_item_id(s))
        .collect();
    let take: Vec<_> = take_item_ids
        .iter()
        .filter_map(|s| parse_item_id(s))
        .collect();
    let out = barter_commit(ctx.db, pid, npc_id, &give, &take, 0, 0);
    if out.ok {
        ack(
            "barter_commit",
            format!(
                "traded {} for {} item(s)",
                out.transferred_to_npc.len(),
                out.transferred_to_player.len()
            ),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_enter_cmd(auction_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let out = auction_enter(ctx.db, pid, auction_id);
    if out.ok {
        ack("auction_enter", format!("entered {auction_id}"))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_bid_cmd(
    auction_id: &str,
    _lot_id: &str,
    bid_lt: f64,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if !bid_lt.is_finite() || bid_lt <= 0.0 {
        return err("invalid_bid", "bid must be positive");
    }
    let out = auction_bid(
        ctx.db,
        pid,
        auction_id,
        bid_lt.floor() as i64,
        ctx.abs_season(),
    );
    if out.ok {
        ack("auction_bid", format!("bid {bid_lt:.0} LT on {auction_id}"))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_pass_cmd(auction_id: &str, _lot_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let out = auction_pass(ctx.db, pid, auction_id, ctx.abs_season());
    if out.ok {
        ack("auction_pass", format!("passed lot on {auction_id}"))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_leave_cmd(auction_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let out = auction_leave(ctx.db, pid, auction_id, ctx.abs_season());
    if out.ok {
        ack("auction_leave", format!("left {auction_id}"))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_consign_cmd(
    auction_id: &str,
    item_id: &str,
    reserve_lt: f64,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("unknown_item", "unknown_item");
    };
    let place_id = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let out = consign_auction_item(
        ctx.db,
        pid,
        &place_id,
        auction_id,
        iid,
        reserve_lt.floor().max(1.0) as i64,
        ctx.abs_season(),
    );
    if out.ok {
        ack(
            "auction_consign",
            format!(
                "consigned {item_id} lot={} fee={}",
                out.lot_id, out.listing_fee
            ),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_cancel_consign_cmd(
    auction_id: &str,
    lot_id: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let out = cancel_consignment(ctx.db, pid, auction_id, lot_id);
    if out.ok {
        ack(
            "auction_cancel_consign",
            format!("cancelled lot {lot_id} on {auction_id}"),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn collect_claim_box_cmd(auction_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let place_id = auction_id
        .and_then(|aid| {
            if aid.starts_with('l') {
                Some(aid.to_owned())
            } else {
                sim_state::parse_prefixed_id::<sim_core::AuctionId>("c", aid)
                    .and_then(|id| ctx.db.auctions.get(id))
                    .map(|a| a.place_id.clone())
            }
        })
        .or_else(|| ctx.db.people.get(pid).and_then(|p| p.location_id.clone()))
        .unwrap_or_default();
    match collect_claim_box(ctx.db, pid, &place_id, &[]) {
        Ok(ids) => ack(
            "collect_claim_box",
            format!("collected {} item(s)", ids.len()),
        ),
        Err(reason) => err(reason, reason),
    }
}

/// Handles core crafting (`craft`, `slot_talisman`, `tier_raise`), abode (`claim_abode`,
/// `raise_abode`, `plant`, `harvest`), and beast (`set_beast_active`) verbs.
pub fn craft_action_cmd(
    action: &str,
    recipe_id: &str,
    qty: u32,
    target_item_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match action {
        "craft" => handle_craft(pid, recipe_id, qty.max(1), ctx),
        "slot_talisman" => handle_slot_talisman(pid, recipe_id, target_item_id, ctx),
        "tier_raise" => handle_tier_raise(pid, target_item_id.unwrap_or(recipe_id), ctx),
        "claim_abode" => {
            if !ctx.session.pending_event.is_null() {
                return err("event_waiting", "event_waiting");
            }
            let place = if recipe_id.starts_with('l') {
                recipe_id.to_owned()
            } else {
                ctx.db
                    .people
                    .get(pid)
                    .and_then(|p| p.location_id.clone())
                    .unwrap_or_default()
            };
            match claim_abode(ctx.db, pid, &place) {
                Ok(fee) => ack(
                    "claim_abode",
                    format!("claimed abode at {place} (fee={fee})"),
                ),
                Err(e) => err("abode_refused", e.to_string()),
            }
        }
        "raise_abode" => {
            let place = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.home_id.clone())
                .unwrap_or_default();
            match raise_abode(ctx.db, pid, &place) {
                Ok(fee) => ack(
                    "raise_abode",
                    format!("raised abode at {place} (fee={fee})"),
                ),
                Err(e) => err("abode_refused", e.to_string()),
            }
        }
        "plant" => handle_plant_herb(pid, recipe_id, ctx),
        "harvest" => handle_harvest_herb(pid, target_item_id.unwrap_or(recipe_id), ctx),
        "set_beast_active" => {
            handle_set_beast_active(pid, target_item_id.unwrap_or(recipe_id), qty > 0, ctx)
        }
        _ => err(
            "unknown_craft_action",
            format!("Unknown craft action '{action}'."),
        ),
    }
}

fn handle_craft(
    pid: sim_core::PersonId,
    recipe_id: &str,
    qty: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let valid_recipe = ctx.game_data.is_some_and(|gd| {
        gd.combat_items.get_by_key(recipe_id).is_some()
            || gd
                .crafting_talismans
                .talismans
                .get_by_key(recipe_id)
                .is_some()
            || gd
                .crafting_diagrams
                .diagrams
                .get_by_key(recipe_id)
                .is_some()
            || gd
                .crafting_formations
                .formations
                .get_by_key(recipe_id)
                .is_some()
    });
    if !valid_recipe {
        return err("unknown_recipe", format!("Unknown recipe '{recipe_id}'."));
    }
    let cost = 25.0 * f64::from(qty);
    let holder: Holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < cost {
        return err("insufficient_stones", "insufficient stones for fuel");
    }
    let _ = ctx
        .db
        .ledger
        .burn(&holder, cost, &MoneyCause::Custom("burn_craft".to_owned()));
    ack("craft", format!("crafted {qty}x {recipe_id}"))
}

fn handle_slot_talisman(
    pid: sim_core::PersonId,
    template_id: &str,
    target_item_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let valid_tpl = !template_id.is_empty()
        && ctx.game_data.is_some_and(|gd| {
            gd.crafting_talismans
                .talismans
                .get_by_key(template_id)
                .is_some()
        });
    if !valid_tpl {
        return err(
            "unknown_talisman",
            format!("unknown talisman template '{template_id}'"),
        );
    }
    if let Some(iid_s) = target_item_id {
        let Some(iid) = parse_item_id(iid_s) else {
            return err("not_owned", format!("talisman '{iid_s}' is not owned"));
        };
        let p_str = pid.to_string();
        if ctx
            .db
            .items
            .get(iid)
            .is_none_or(|it| it.owner_id.as_deref() != Some(p_str.as_str()))
        {
            return err("not_owned", format!("talisman '{iid_s}' is not owned"));
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(
            "slotted_talisman".to_owned(),
            Value::String(template_id.to_owned()),
        );
    }
    ack("slot_talisman", format!("slotted {template_id}"))
}

fn handle_tier_raise(pid: sim_core::PersonId, item_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(iid) = parse_item_id(item_id) else {
        return err(
            "not_owned",
            format!("item '{item_id}' is not an owned artifact"),
        );
    };
    let p_str = pid.to_string();
    let owned_art = ctx.db.items.get(iid).is_some_and(|it| {
        it.owner_id.as_deref() == Some(p_str.as_str()) && it.kind.as_deref() == Some("artifact")
    });
    if !owned_art {
        return err(
            "not_owned",
            format!("item '{item_id}' is not an owned artifact"),
        );
    }
    let cost = 100.0;
    let holder = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&holder) + 1e-9 < cost {
        return err("insufficient_stones", "insufficient stones");
    }
    let _ = ctx
        .db
        .ledger
        .burn(&holder, cost, &MoneyCause::Custom("tier_raise".to_owned()));
    if let Some(it) = ctx.db.items.get_mut(iid) {
        it.tier = Some(it.tier.unwrap_or(1) + 1);
    }
    ack("tier_raise", format!("raised tier of {item_id}"))
}

fn handle_plant_herb(pid: sim_core::PersonId, herb_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let known_herb = !herb_id.is_empty()
        && !herb_id.starts_with("__")
        && ctx
            .game_data
            .is_some_and(|gd| gd.combat_items.get_by_key(herb_id).is_some());
    if !known_herb {
        return err("unknown_herb", format!("Unknown herb '{herb_id}'."));
    }
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut plots = p
        .extras
        .get(&"herb_plots".to_owned())
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    plots.push(json!({
        "herb_id": herb_id,
        "age": 0.0,
        "mature_age": 4.0,
    }));
    p.extras
        .insert("herb_plots".to_owned(), Value::Array(plots));
    ack("plant", format!("planted {herb_id}"))
}

fn handle_harvest_herb(
    pid: sim_core::PersonId,
    plot_idx_str: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let idx: usize = plot_idx_str.parse().unwrap_or(0);
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut plots = p
        .extras
        .get(&"herb_plots".to_owned())
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let Some(plot) = plots.get(idx) else {
        return err("invalid_plot", format!("Plot {idx} is empty."));
    };
    let age = plot.get("age").and_then(Value::as_f64).unwrap_or(0.0);
    let mature = plot
        .get("mature_age")
        .and_then(Value::as_f64)
        .unwrap_or(4.0);
    let herb = plot
        .get("herb_id")
        .and_then(Value::as_str)
        .unwrap_or("herb")
        .to_owned();
    if age < mature {
        return err(
            "not_mature",
            format!("Plot {idx}: {herb} is not mature yet."),
        );
    }
    plots.remove(idx);
    p.extras
        .insert("herb_plots".to_owned(), Value::Array(plots));
    ack("harvest", format!("harvested {herb} from plot {idx}"))
}

fn handle_set_beast_active(
    pid: sim_core::PersonId,
    beast_id: &str,
    active: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(bid) = parse_person_id(beast_id) else {
        return err("not_owned", "not_owned");
    };
    let p_str = pid.to_string();
    let owned = ctx
        .db
        .people
        .get(bid)
        .is_some_and(|b| b.is_beast && b.owner_id.as_deref() == Some(p_str.as_str()));
    if !owned {
        return err("not_owned", "not_owned");
    }
    if let Some(b) = ctx.db.people.get_mut(bid) {
        b.extras
            .insert("active_in_combat".to_owned(), Value::Bool(active));
    }
    ack("set_beast_active", format!("{beast_id}: active={active}"))
}

fn resolve_market_place(ctx: &ActionCtx<'_>, market_id: &str) -> Option<String> {
    if market_id.starts_with('l') && parse_place_id(market_id).is_some() {
        return Some(market_id.to_owned());
    }
    let msid = ctx
        .db
        .markets
        .get(&market_id.to_owned())
        .and_then(|m| m.fields.get(&"sect_id".to_owned()))
        .and_then(Value::as_str)
        .map(str::to_owned)?;
    let sid = msid.parse::<sim_core::SectId>().ok()?;
    let hq = ctx.db.sects.get(sid).and_then(|s| s.hq_place_id.clone());
    let _ = MarketKey(msid);
    hq
}
