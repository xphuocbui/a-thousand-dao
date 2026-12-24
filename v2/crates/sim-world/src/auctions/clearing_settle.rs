//! Single-lot settlement kernel with strict per-lot `release_fee` ordering
//! and Mutation Bug #5 (`64b8fa496`) reserve re-check after sect support clamp.

use serde_json::{Value, json};
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, SectId, gmath};
use sim_state::{FeeLotKey, Holder, MarketKey, MoneyCause, WorldDb};

use crate::economy::{
    ManualLeakSpec, arm_manual_leak, cargo_capacity, cargo_weight, economy_config,
    item_weight_unit, market_id,
};

use super::bidding::Finalist;
use super::clear_consigned_flags;
use super::clearing::LotSettlement;
use super::pool::{active_holder_and_market_sect, claim_owner, refund_person_deposit};

/// Shared context for settling a single auction lot.
pub struct LotSettleCtx<'a> {
    pub s_abs: i64,
    pub sect_budgets_rem: &'a mut OrdMap<String, i64>,
    pub player_id: Option<PersonId>,
    pub player_present: bool,
}

/// Settles lot `lot_idx` of `aid` with strict per-lot `release_fee` ordering and reserve re-check.
pub fn settle_lot(
    db: &mut WorldDb,
    aid: AuctionId,
    lot_idx: usize,
    winner_info: Option<&Finalist>,
    mut hammer: i64,
    ctx: &mut LotSettleCtx<'_>,
) -> LotSettlement {
    let s_abs = ctx.s_abs;
    let sect_budgets_rem = &mut *ctx.sect_budgets_rem;
    let player_id = ctx.player_id;
    let player_present = ctx.player_present;
    let mut trace = Vec::with_capacity(3);
    let (
        auc_id_s,
        place_id,
        lot_id,
        item_id_s,
        consignor_s,
        reserve,
        listing_fee,
        reserved_fee,
        escrow_held,
    ) = match db.auctions.get(aid) {
        Some(a) => {
            let lot = a.lots.get(lot_idx).cloned().unwrap_or(Value::Null);
            (
                a.id.clone(),
                a.place_id.clone(),
                lot.get("lot_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                lot.get("item_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                lot.get("consignor_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                lot.get("reserve")
                    .and_then(Value::as_i64)
                    .unwrap_or(1)
                    .max(1),
                lot.get("listing_fee")
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    .max(0),
                lot.get("reserved_listing_fee")
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    .max(0),
                lot.get("escrow_held")
                    .and_then(Value::as_bool)
                    .unwrap_or(false),
            )
        }
        None => {
            return LotSettlement {
                lot_id: String::new(),
                item_id: String::new(),
                status: "missing".to_owned(),
                hammer: 0,
                fee_eff: 0,
                seller_net: 0,
                p_part: 0,
                s_part: 0,
                legs: [0; 4],
                winner_id: String::new(),
                delivery: "none".to_owned(),
                trace,
            };
        }
    };

    let consignor_pid = consignor_s.parse::<PersonId>().ok();
    let is_player_consignor = player_id.is_some() && consignor_pid == player_id;

    // Step 1: Per-lot escrow release strictly inside lot i's settlement, BEFORE sold/unsold transfer!
    if reserved_fee > 0 {
        if escrow_held {
            let fk = FeeLotKey(format!("{auc_id_s}:{lot_id}"));
            if db.ledger.release_fee(&fk).is_err() {
                trace.push("release_fee_failed");
            } else {
                trace.push("release_fee");
            }
        } else if let Some(cpid) = consignor_pid {
            let _ = refund_person_deposit(db, cpid, reserved_fee);
            trace.push("release_fee");
        }
        if let Some(auc) = db.auctions.get_mut(aid)
            && let Some(obj) = auc.lots.get_mut(lot_idx).and_then(Value::as_object_mut)
        {
            obj.insert("reserved_listing_fee".to_owned(), json!(0));
            obj.insert("escrow_held".to_owned(), json!(false));
        }
    }

    let (holder_id, market_sect_id) = active_holder_and_market_sect(db, &place_id);
    let fee_target = if !holder_id.is_empty() {
        holder_id.parse::<SectId>().ok().map(Holder::Sect)
    } else if !market_sect_id.is_empty() {
        Some(Holder::Pool(MarketKey(market_sect_id.clone())))
    } else {
        None
    };
    let house_target = if !market_sect_id.is_empty() {
        Some(Holder::Pool(MarketKey(market_sect_id.clone())))
    } else if !holder_id.is_empty() {
        holder_id.parse::<SectId>().ok().map(Holder::Sect)
    } else {
        None
    };

    let mut winner_id = String::new();
    let mut is_player_winner = false;
    let mut winner_holder: Option<Holder> = None;
    let mut winner_sect_id = String::new();
    let mut winner_sect_holder: Option<Holder> = None;
    let mut p_part = 0i64;
    let mut s_part = 0i64;

    if let Some(w) = winner_info
        && !w.npc_id.is_empty()
        && hammer > 0
    {
        winner_id = w.npc_id.clone();
        let w_pid = winner_id.parse::<PersonId>().ok();
        is_player_winner = player_id.is_some() && w_pid == player_id;
        // NEVER fall back to Holder::Player on unparseable winner IDs!
        let w_holder_opt = if is_player_winner {
            Some(Holder::Player)
        } else {
            w_pid.map(Holder::Npc)
        };
        if let Some(w_holder) = w_holder_opt {
            let avail_winner = gmath::floori(db.ledger.balance(&w_holder).max(0.0));
            let declared_cash = if is_player_winner {
                hammer
            } else {
                hammer.min(w.cash_max.max(0))
            };
            p_part = hammer.min(declared_cash).min(avail_winner);
            s_part = hammer - p_part;

            if s_part > 0 {
                winner_sect_id = if is_player_winner {
                    String::new()
                } else {
                    w.sect_id.clone()
                };
                winner_sect_holder = winner_sect_id.parse::<SectId>().ok().map(Holder::Sect);
                let mut sect_avail = winner_sect_holder
                    .as_ref()
                    .map_or(0, |h| gmath::floori(db.ledger.balance(h).max(0.0)));
                if let Some(&rem_b) = sect_budgets_rem.get(&winner_sect_id) {
                    sect_avail = sect_avail.min(rem_b.max(0));
                }
                if sect_avail < s_part {
                    s_part = sect_avail;
                    // Recompute hammer after clamping sect support (Mutation Bug #5 re-check below!).
                    hammer = p_part + s_part;
                }
            }
            winner_holder = Some(w_holder);
        } else {
            winner_id.clear();
            hammer = 0;
        }
    }

    // Step 2: Re-check reserve floor at settle (Mutation Bug #5, commit 64b8fa496).
    if winner_id.is_empty() || hammer <= 0 || hammer < reserve {
        trace.push("unsold_transfer");
        if is_player_consignor && listing_fee > 0 {
            let moved = pay_holder_to(
                db,
                Some(&Holder::Player),
                fee_target.as_ref(),
                listing_fee,
                "auction_listing_fee",
            );
            credit_sect_fee(db, fee_target.as_ref(), &holder_id, moved);
        }
        let delivery = handle_unsold_item(
            db,
            &place_id,
            &item_id_s,
            &consignor_s,
            is_player_consignor,
            player_present,
            player_id,
        );
        let res = LotSettlement {
            lot_id,
            item_id: item_id_s,
            status: "unsold".to_owned(),
            hammer: 0,
            fee_eff: if is_player_consignor { listing_fee } else { 0 },
            seller_net: 0,
            p_part: 0,
            s_part: 0,
            legs: [0; 4],
            winner_id: String::new(),
            delivery,
            trace,
        };
        record_lot_result(db, aid, lot_idx, &res);
        return res;
    }

    // Step 3: Exact 4-leg sold settlement (Formula F8).
    trace.push("sold_transfer");
    let house_fee_rate = economy_config().auction.house_fee;
    let mut fee_eff = 0i64;
    let mut seller_net = 0i64;
    let legs: [i64; 4];

    if consignor_s.is_empty() {
        let m1 = pay_holder_to(
            db,
            winner_holder.as_ref(),
            house_target.as_ref(),
            p_part,
            "auction_house_buy",
        ) as i64;
        let m2 = if s_part > 0 {
            pay_holder_to(
                db,
                winner_sect_holder.as_ref(),
                house_target.as_ref(),
                s_part,
                "auction_house_sect_support",
            ) as i64
        } else {
            0
        };
        if is_player_winner && !market_sect_id.is_empty() {
            let mk = market_id(&market_sect_id);
            if let Some(m) = db.markets.get_mut(&mk) {
                let prev = m
                    .fields
                    .get("turnover_player")
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                m.fields.insert(
                    "turnover_player".to_owned(),
                    json!(prev + ((m1 + m2) as f64)),
                );
            }
        }
        hammer = m1 + m2;
        p_part = m1;
        s_part = m2;
        legs = [m1, m2, 0, 0];
    } else {
        let eff_listing = if is_player_consignor { listing_fee } else { 0 };
        fee_eff = hammer.min(eff_listing.max(gmath::floori((hammer as f64) * house_fee_rate)));
        let want_net = hammer - fee_eff;
        let seller_holder = if is_player_consignor {
            Some(Holder::Player)
        } else {
            consignor_pid.map(Holder::Npc)
        };
        let leg_1 = p_part.min(want_net);
        let leg_2 = want_net - leg_1;
        let leg_3 = p_part - leg_1;
        let leg_4 = s_part - leg_2;
        let m1 = pay_holder_to(
            db,
            winner_holder.as_ref(),
            seller_holder.as_ref(),
            leg_1,
            "auction_sale",
        ) as i64;
        let m2 = pay_holder_to(
            db,
            winner_sect_holder.as_ref(),
            seller_holder.as_ref(),
            leg_2,
            "auction_sale_sect",
        ) as i64;
        let m3 = pay_holder_to(
            db,
            winner_holder.as_ref(),
            fee_target.as_ref(),
            leg_3,
            "auction_fee",
        );
        let m4 = pay_holder_to(
            db,
            winner_sect_holder.as_ref(),
            fee_target.as_ref(),
            leg_4,
            "auction_fee_sect",
        );
        credit_sect_fee(db, fee_target.as_ref(), &holder_id, m3 + m4);
        let m3_i = m3 as i64;
        let m4_i = m4 as i64;
        seller_net = m1 + m2;
        fee_eff = m3_i + m4_i;
        p_part = m1 + m3_i;
        s_part = m2 + m4_i;
        hammer = p_part + s_part;
        legs = [m1, m2, m3_i, m4_i];
    }

    if s_part > 0 && !winner_sect_id.is_empty() {
        let prev = sect_budgets_rem.get(&winner_sect_id).copied().unwrap_or(0);
        sect_budgets_rem.insert(winner_sect_id, (prev - s_part).max(0));
    }

    let delivery = handle_sold_item(
        db,
        &SoldItemCtx {
            place_id: &place_id,
            item_id_s: &item_id_s,
            consignor_s: &consignor_s,
            winner_id: &winner_id,
            holder_id: &holder_id,
            market_sect_id: &market_sect_id,
            s_abs,
            is_player_winner,
            player_id,
        },
    );
    let res = LotSettlement {
        lot_id,
        item_id: item_id_s,
        status: "sold".to_owned(),
        hammer,
        fee_eff,
        seller_net,
        p_part,
        s_part,
        legs,
        winner_id,
        delivery,
        trace,
    };
    record_lot_result(db, aid, lot_idx, &res);
    res
}

fn pay_holder_to(
    db: &mut WorldDb,
    from: Option<&Holder>,
    to: Option<&Holder>,
    amount: i64,
    cause: &str,
) -> f64 {
    if amount <= 0 {
        return 0.0;
    }
    let Some(f) = from else {
        return 0.0;
    };
    match to {
        None => db
            .ledger
            .burn(
                f,
                amount as f64,
                &MoneyCause::Custom("auction_fee_lost".to_owned()),
            )
            .unwrap_or(0.0),
        Some(t) if f == t => 0.0,
        Some(t) => db
            .ledger
            .transfer(f, t, amount as f64, &MoneyCause::Moved(cause.to_owned()))
            .unwrap_or(0.0),
    }
}

fn credit_sect_fee(db: &mut WorldDb, fee_target: Option<&Holder>, holder_id: &str, amt: f64) {
    if amt <= 0.0 {
        return;
    }
    if matches!(fee_target, Some(Holder::Sect(_)))
        && let Ok(sid) = holder_id.parse::<SectId>()
        && let Some(s) = db.sects.get_mut(sid)
    {
        s.auction_fee_income = Some(s.auction_fee_income.unwrap_or(0.0) + amt);
    }
}

fn handle_unsold_item(
    db: &mut WorldDb,
    place_id: &str,
    item_id_s: &str,
    consignor_s: &str,
    is_player_consignor: bool,
    player_present: bool,
    player_id: Option<PersonId>,
) -> String {
    let Ok(iid) = item_id_s.parse::<ItemId>() else {
        return "removed".to_owned();
    };
    if db.items.get(iid).is_none() {
        return "removed".to_owned();
    }
    clear_consigned_flags(db, iid);
    if consignor_s.is_empty() {
        let is_pawn = db
            .items
            .get(iid)
            .and_then(|it| it.extras.get("pavilion_source"))
            .and_then(Value::as_str)
            .is_some_and(|s| s == "pawn" || s == "pawned");
        if is_pawn {
            if let Some(it) = db.items.get_mut(iid) {
                let prev = it
                    .extras
                    .get("auction_unsold_count")
                    .and_then(Value::as_i64)
                    .unwrap_or(0);
                it.extras
                    .insert("auction_unsold_count".to_owned(), json!(prev + 1));
            }
            let _ = db.set_item_owner(iid, Some(crate::economy::vault_owner(place_id)));
            return "vault".to_owned();
        }
        let _ = db.remove_item(iid);
        return "removed".to_owned();
    }
    if is_player_consignor && let Some(pid) = player_id {
        return deliver_to_player(db, pid, place_id, iid, player_present);
    }
    let alive = consignor_s
        .parse::<PersonId>()
        .ok()
        .and_then(|p| db.people.get(p))
        .is_some_and(|p| p.alive);
    if alive {
        let _ = db.set_item_owner(iid, Some(consignor_s.to_owned()));
        "npc_inventory".to_owned()
    } else {
        let _ = db.set_item_owner(iid, Some(place_id.to_owned()));
        if let Some(it) = db.items.get_mut(iid) {
            it.lost = Some(true);
        }
        "lost".to_owned()
    }
}

struct SoldItemCtx<'a> {
    place_id: &'a str,
    item_id_s: &'a str,
    consignor_s: &'a str,
    winner_id: &'a str,
    holder_id: &'a str,
    market_sect_id: &'a str,
    s_abs: i64,
    is_player_winner: bool,
    player_id: Option<PersonId>,
}

fn handle_sold_item(db: &mut WorldDb, ctx: &SoldItemCtx<'_>) -> String {
    let Ok(iid) = ctx.item_id_s.parse::<ItemId>() else {
        return "npc_inventory".to_owned();
    };
    clear_consigned_flags(db, iid);
    let (sect_owner_id, item_name) = match db.items.get_mut(iid) {
        Some(it) => {
            it.auction_bought_s = Some(ctx.s_abs);
            if it.kind.as_deref() == Some("cong_phap") {
                it.market_bought = Some(true);
            }
            if !ctx.market_sect_id.is_empty() {
                it.origin_market = Some(market_id(ctx.market_sect_id));
            }
            (
                it.extras
                    .get("sect_owner_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                it.name.clone().unwrap_or_else(|| it.id.clone()),
            )
        }
        None => return "npc_inventory".to_owned(),
    };
    if !sect_owner_id.is_empty()
        && sect_owner_id != ctx.holder_id
        && sect_owner_id != ctx.market_sect_id
        && !ctx.consignor_s.is_empty()
    {
        arm_manual_leak(
            db,
            &ManualLeakSpec {
                sect_owner_id: &sect_owner_id,
                seller_id: ctx.consignor_s,
                buyer_id: ctx.winner_id,
                place_id: ctx.place_id,
                item_id: ctx.item_id_s,
                item_name: &item_name,
                year: (ctx.s_abs / 4) as i32,
                season: gmath::posmod(ctx.s_abs, 4) as u32,
                channel: "auction",
            },
        );
    }
    if ctx.is_player_winner
        && let Some(pid) = ctx.player_id
    {
        return deliver_to_player(db, pid, ctx.place_id, iid, true);
    }
    let _ = db.set_item_owner(iid, Some(ctx.winner_id.to_owned()));
    "npc_inventory".to_owned()
}

fn deliver_to_player(
    db: &mut WorldDb,
    pid: PersonId,
    place_id: &str,
    iid: ItemId,
    present: bool,
) -> String {
    let wt = db.items.get(iid).map_or(0, |it| {
        item_weight_unit(it) * gmath::floori(it.qty.unwrap_or(1.0)).max(1)
    });
    let fits = present && cargo_weight(db, pid) + wt <= cargo_capacity(db, pid);
    let pid_s = pid.to_string();
    if fits {
        let _ = db.set_item_owner(iid, Some(pid_s));
        "inventory".to_owned()
    } else {
        let _ = db.set_item_owner(iid, Some(claim_owner(place_id, &pid_s)));
        "claim_box".to_owned()
    }
}

fn record_lot_result(db: &mut WorldDb, aid: AuctionId, lot_idx: usize, res: &LotSettlement) {
    if let Some(auc) = db.auctions.get_mut(aid) {
        if let Some(obj) = auc.lots.get_mut(lot_idx).and_then(Value::as_object_mut) {
            obj.insert("status".to_owned(), Value::String(res.status.clone()));
            obj.insert("hammer".to_owned(), json!(res.hammer));
            obj.insert("winner_id".to_owned(), Value::String(res.winner_id.clone()));
            obj.insert("fee_eff".to_owned(), json!(res.fee_eff));
            obj.insert("seller_net".to_owned(), json!(res.seller_net));
            obj.insert("p_part".to_owned(), json!(res.p_part));
            obj.insert("s_part".to_owned(), json!(res.s_part));
            obj.insert("legs".to_owned(), json!(res.legs));
            obj.insert("delivery".to_owned(), Value::String(res.delivery.clone()));
        }
        auc.resolved_lots.push(json!({
            "lot_id": res.lot_id,
            "item_id": res.item_id,
            "status": res.status,
            "hammer": res.hammer,
            "fee_eff": res.fee_eff,
            "seller_net": res.seller_net,
            "legs": res.legs,
            "winner_id": res.winner_id,
            "delivery": res.delivery,
        }));
    }
}
