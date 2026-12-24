//! Barter tier-1, black-market shadow lots, fencing, and collector payout helpers.

use serde_json::Value;
use sim_api::Reply;
use sim_core::{IdKey, ItemId, PersonId};
use sim_data::{DataVal, ItemRecord};
use sim_state::{Holder, MoneyCause};
use sim_world::economy::market_eval::v_appraised;

use crate::actions::{ActionCtx, ack, err, parse_item_id, parse_person_id, parse_place_id};

pub(super) fn op_barter_tier1(
    pid: PersonId,
    npc_raw: &str,
    qty_opt: Option<f64>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(npc_id) = parse_person_id(npc_raw) else {
        return err("invalid_npc", "invalid_npc");
    };
    let p_loc = ctx.db.people.get(pid).and_then(|p| p.location_id.clone());
    let (n_loc, n_name) = ctx
        .db
        .people
        .get(npc_id)
        .map_or((None, npc_raw.to_owned()), |p| {
            (p.location_id.clone(), p.name.clone())
        });
    if p_loc != n_loc {
        return err("not_colocated", format!("{n_name} is not here."));
    }
    let npc_str = npc_id.to_string();
    let Some(iid) = ctx.db.items_by_owner(&npc_str).iter().copied().find(|&id| {
        ctx.db.items.get(id).is_some_and(|it| {
            it.tier.unwrap_or(1) <= 1
                && it.bound != Some(true)
                && it.reserved != Some(true)
                && it.consigned != Some(true)
        })
    }) else {
        return err(
            "no_barter_stock",
            format!("{n_name} has no tier-1 item to barter."),
        );
    };
    let avail = ctx
        .db
        .items
        .get(iid)
        .and_then(|it| it.qty)
        .unwrap_or(1.0)
        .max(1.0);
    let qty = qty_opt.unwrap_or(1.0).round().clamp(1.0, avail);
    let unit_price = ctx
        .db
        .items
        .get(iid)
        .and_then(|it| it.value)
        .unwrap_or(10.0)
        .max(1.0);
    let total = (qty * unit_price).round();
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) + 1e-9 < total {
        return err("insufficient_stones", "insufficient stones for barter");
    }
    if let Err(e) = ctx.db.ledger.transfer(
        &payer,
        &Holder::Npc(npc_id),
        total,
        &MoneyCause::Moved("barter_tier1".to_owned()),
    ) {
        return err("ledger_error", e.to_string());
    }
    if qty + 1e-6 >= avail {
        let _ = ctx.db.set_item_owner(iid, Some(pid.to_string()));
    } else if let Some(snap) = ctx.db.items.get(iid).cloned() {
        if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(avail - qty);
        }
        grant_simple_item(
            ctx,
            pid,
            SimpleItemSpec {
                tpl: snap.template_id.as_deref().unwrap_or("herb"),
                name: snap.name.as_deref().unwrap_or("Item"),
                kind: snap.kind.as_deref().unwrap_or("herb"),
                qty,
                tier: snap.tier.unwrap_or(1),
                grade: snap.grade.unwrap_or(0),
                value: unit_price,
                extras: sim_core::OrdMap::new(),
            },
        );
    }
    ack(
        "barter_tier1",
        format!("bartered {qty:.0} tier-1 item(s) with {n_name} for {total:.0} LT"),
    )
}

pub(super) fn op_fence_shadow_item(
    pid: PersonId,
    lot_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if !is_at_black_market(ctx, pid) {
        return err("not_black_market", "not_black_market");
    }
    let Some(iid) = lot_id.and_then(parse_item_id) else {
        return err("not_owned", "not_owned");
    };
    let p_str = pid.to_string();
    let Some(snap) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| {
            it.owner_id.as_deref() == Some(p_str.as_str())
                && it.bound != Some(true)
                && it.reserved != Some(true)
                && it.consigned != Some(true)
        })
        .cloned()
    else {
        return err("not_owned", "not_owned");
    };
    let ratio = ctx
        .game_data
        .and_then(|gd| gd.economy.sections.get("black_markets"))
        .and_then(|s| s.get("default_fence_buyback_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.55);
    let payout = ((v_appraised(&snap) as f64) * ratio).max(1.0).round();
    let payee = ctx.holder_of(pid);
    if let Err(r) = pay_from_local_market_pool(ctx, pid, &payee, payout, "fence_shadow_item") {
        return *r;
    }
    let _ = ctx.db.remove_item(iid);
    ack(
        "fence_shadow_item",
        format!("fenced {} for {payout:.0} LT", lot_id.unwrap_or("")),
    )
}

pub(super) fn op_buy_shadow_lot(
    pid: PersonId,
    lot_id: Option<&str>,
    bid_lt: Option<f64>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if !is_at_black_market(ctx, pid) {
        return err("not_black_market", "not_black_market");
    }
    let lot_key = lot_id.unwrap_or("").trim();
    if lot_key.is_empty() {
        return err("lot_not_found", "lot_not_found");
    }
    // Strictly require lot to exist in `w_world_ledgers["shadow_lots"]` — never fabricate unknown lots.
    let Some(lot) = ctx
        .db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("shadow_lots"))
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter()
                .find(|v| v.get("id").and_then(Value::as_str) == Some(lot_key))
        })
        .cloned()
    else {
        return err(
            "lot_not_found",
            format!("Black market lot '{lot_key}' not found."),
        );
    };
    let Some(reserve) = lot
        .get("price")
        .and_then(Value::as_f64)
        .filter(|&p| p > 0.0)
    else {
        return err(
            "invalid_lot",
            format!("Lot '{lot_key}' has no valid reserve price."),
        );
    };
    if let Some(bid) = bid_lt
        && (!bid.is_finite() || bid + 1e-6 < reserve)
    {
        return err(
            "bid_too_low",
            format!("Lot '{lot_key}' requires at least {reserve:.0} LT."),
        );
    }
    let cost = reserve.round();
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) + 1e-9 < cost {
        return err("insufficient_stones", "insufficient stones for shadow lot");
    }
    let lot_item_id = lot.get("item_id").and_then(Value::as_str).unwrap_or("");
    let real_iid = parse_item_id(lot_item_id).filter(|&id| {
        ctx.db.items.get(id).is_some_and(|it| {
            it.owner_id.as_deref() == Some("black_market")
                || it.lost == Some(true)
                || it.owner_id.is_none()
        })
    });
    let named_def = (!lot_item_id.is_empty())
        .then(|| {
            ctx.game_data
                .and_then(|gd| gd.named_items.get_by_key(lot_item_id))
        })
        .flatten();
    if real_iid.is_none() && named_def.is_none() {
        return err(
            "lot_item_missing",
            format!("Backing item for lot '{lot_key}' is unavailable."),
        );
    }
    let _ = ctx.db.ledger.burn(
        &payer,
        cost,
        &MoneyCause::Custom("buy_shadow_lot".to_owned()),
    );
    if let Some(ledgers) = ctx.db.world.w_world_ledgers.as_mut()
        && let Some(Value::Array(arr)) = ledgers.get_mut("shadow_lots")
    {
        arr.retain(|v| v.get("id").and_then(Value::as_str) != Some(lot_key));
    }
    if let Some(iid) = real_iid {
        if let Some(it) = ctx.db.items.get_mut(iid) {
            it.lost = Some(false);
        }
        let _ = ctx.db.set_item_owner(iid, Some(pid.to_string()));
    } else if let Some(n) = named_def {
        let mut extras = sim_core::OrdMap::new();
        extras.insert("shadow_origin".to_owned(), Value::Bool(true));
        grant_simple_item(
            ctx,
            pid,
            SimpleItemSpec {
                tpl: &n.id,
                name: &n.name,
                kind: "artifact",
                qty: 1.0,
                tier: i64::from(n.grade.clamp(1, 5)),
                grade: i64::from(n.grade.max(1)),
                value: cost,
                extras,
            },
        );
    }
    ack(
        "buy_shadow_lot",
        format!("bought shadow lot {lot_key} for {cost:.0} LT"),
    )
}

pub(super) fn op_sell_phu_bao(
    pid: PersonId,
    lot_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = lot_id.unwrap_or("");
    let Some(iid) = parse_item_id(raw) else {
        return err("not_owned", "not_owned");
    };
    let p_str = pid.to_string();
    let Some(snap) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| {
            it.owner_id.as_deref() == Some(p_str.as_str())
                && it.is_phu_bao == Some(true)
                && it.bound != Some(true)
                && it.reserved != Some(true)
        })
        .cloned()
    else {
        return err("not_owned", "not_owned");
    };
    let ratio = ctx
        .game_data
        .and_then(|gd| gd.economy.sections.get("shop"))
        .and_then(|s| s.get("phu_bao_collector_ratio"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.6);
    let payout = ((v_appraised(&snap).max(50) as f64) * ratio)
        .max(1.0)
        .round();
    let payee = ctx.holder_of(pid);
    if let Err(r) = pay_from_local_market_pool(ctx, pid, &payee, payout, "sell_phu_bao_collector") {
        return *r;
    }
    let _ = ctx.db.remove_item(iid);
    ack(
        "sell_phu_bao_collector",
        format!("sold Phù Bảo {raw} for {payout:.0} LT"),
    )
}

fn is_at_black_market(ctx: &ActionCtx<'_>, pid: PersonId) -> bool {
    ctx.db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(parse_place_id)
        .and_then(|lid| ctx.db.places.get(lid))
        .is_some_and(|pl| {
            pl.kind.as_deref() == Some("black_market")
                || pl.extras.get("black_market_hub").and_then(Value::as_bool) == Some(true)
        })
}

pub(super) struct SimpleItemSpec<'a> {
    pub(super) tpl: &'a str,
    pub(super) name: &'a str,
    pub(super) kind: &'a str,
    pub(super) qty: f64,
    pub(super) tier: i64,
    pub(super) grade: i64,
    pub(super) value: f64,
    pub(super) extras: sim_core::OrdMap<String, Value>,
}

pub(super) fn grant_simple_item(ctx: &mut ActionCtx<'_>, pid: PersonId, spec: SimpleItemSpec<'_>) {
    if let Some(iid) = ItemId::from_raw(ctx.db.alloc_id("items")) {
        ctx.db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(spec.tpl.to_owned()),
                name: Some(spec.name.to_owned()),
                kind: Some(spec.kind.to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(spec.qty),
                tier: Some(spec.tier),
                grade: Some(spec.grade),
                value: Some(spec.value),
                extras: spec.extras,
                ..ItemRecord::default()
            },
        );
    }
}

fn pay_from_local_market_pool(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    payee: &Holder,
    amount: f64,
    cause: &str,
) -> Result<(), Box<Reply>> {
    let reg_id = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(parse_place_id)
        .and_then(|l| ctx.db.places.get(l)?.region_id.clone());
    let msid = ctx
        .db
        .markets
        .iter()
        .find(|(_, m)| {
            reg_id.as_deref().is_some_and(|rid| {
                m.fields
                    .get("regions")
                    .and_then(Value::as_array)
                    .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(rid)))
            })
        })
        .or_else(|| ctx.db.markets.iter().find(|(k, _)| k.starts_with("mk:")))
        .and_then(|(k, _)| k.strip_prefix("mk:").map(str::to_owned));
    let Some(m) = msid else {
        return Err(Box::new(err(
            "no_market_pool",
            "No local market pool can cover this payout.",
        )));
    };
    let pool = Holder::Pool(sim_state::MarketKey(m));
    if ctx.db.ledger.balance(&pool) + 1e-9 < amount {
        return Err(Box::new(err(
            "insufficient_market_pool",
            "Local market pool lacks spirit stones to pay you.",
        )));
    }
    ctx.db
        .ledger
        .transfer(&pool, payee, amount, &MoneyCause::Moved(cause.to_owned()))
        .map(|_| ())
        .map_err(|e| Box::new(err("ledger_error", e.to_string())))
}
