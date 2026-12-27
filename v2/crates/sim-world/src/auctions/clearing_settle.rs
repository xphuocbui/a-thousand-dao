//! Single-lot settlement kernel with strict per-lot `release_fee` ordering,
//! escrow-failure abort guard (`RC03-P0-07`), self-subsidy `m4 = 0` (`RC03-P1-11`),
//! and Mutation Bug #5 (`64b8fa496`) reserve re-check after sect support clamp.

use serde_json::{Value, json};
use sim_core::{AuctionId, OrdMap, PersonId, SectId, gmath};
use sim_state::{FeeLotKey, Holder, MarketKey, WorldDb};

use crate::economy::{economy_config, market_id};

use super::bidding::Finalist;
use super::clearing::LotSettlement;
use super::clearing_deliver::{
    SoldItemCtx, credit_sect_fee, handle_sold_item, handle_unsold_item, pay_holder_to,
    record_lot_result,
};
use super::pool::{
    active_holder_and_market_sect, refund_person_deposit_scoped, settle_dead_npc_balance_if_needed,
};

struct UnsoldFeeCtx<'a> {
    escrow_held: bool,
    escrow_still_held: bool,
    legacy_non_escrow_deposit: i64,
    is_player_consignor: bool,
    listing_fee: i64,
    consignor_pid: Option<PersonId>,
    fee_target: Option<&'a Holder>,
    holder_id: &'a str,
    auc_market_sid: &'a str,
    auc_holder_sid: &'a str,
}

/// Forfeits an unsold lot's listing fee cleanly (used on both Step-2 unsold and Step-3 consigned
/// payment rollback, `RC3A-P2-03`).
fn forfeit_unsold_listing_fee(db: &mut WorldDb, c: &UnsoldFeeCtx<'_>) -> i64 {
    if c.escrow_held {
        if c.is_player_consignor && c.listing_fee > 0 && !c.escrow_still_held {
            let moved = pay_holder_to(
                db,
                Some(&Holder::Player),
                c.fee_target,
                c.listing_fee,
                "auction_listing_fee",
            );
            credit_sect_fee(db, c.fee_target, c.holder_id, moved);
            gmath::floori(moved + 1e-6)
        } else {
            0
        }
    } else if c.legacy_non_escrow_deposit > 0 {
        let fee_retained = if c.is_player_consignor {
            c.listing_fee.min(c.legacy_non_escrow_deposit)
        } else {
            0
        };
        let net_refund = c.legacy_non_escrow_deposit - fee_retained;
        if net_refund > 0
            && let Some(cpid) = c.consignor_pid
        {
            let _ = refund_person_deposit_scoped(
                db,
                cpid,
                net_refund,
                c.auc_market_sid,
                c.auc_holder_sid,
            );
            if !c.is_player_consignor {
                settle_dead_npc_balance_if_needed(db, cpid);
            }
        }
        let extra_fee = if c.is_player_consignor {
            c.listing_fee.saturating_sub(fee_retained)
        } else {
            0
        };
        let mut moved_extra = 0i64;
        if extra_fee > 0 {
            let moved = pay_holder_to(
                db,
                Some(&Holder::Player),
                c.fee_target,
                extra_fee,
                "auction_listing_fee",
            );
            credit_sect_fee(db, c.fee_target, c.holder_id, moved);
            moved_extra = gmath::floori(moved + 1e-6);
        }
        fee_retained + moved_extra
    } else if c.is_player_consignor && c.listing_fee > 0 && !c.escrow_still_held {
        let moved = pay_holder_to(
            db,
            Some(&Holder::Player),
            c.fee_target,
            c.listing_fee,
            "auction_listing_fee",
        );
        credit_sect_fee(db, c.fee_target, c.holder_id, moved);
        gmath::floori(moved + 1e-6)
    } else {
        0
    }
}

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
    let player_id = ctx.player_id.or_else(|| db.ledger.player_id());
    let player_present = ctx.player_present;
    let mut trace = Vec::with_capacity(3);
    let (
        auc_id_s,
        place_id,
        lot_id,
        lot_status,
        item_id_s,
        consignor_s,
        consignor_sect_s,
        reserve,
        listing_fee,
        reserved_fee,
        escrow_held,
        auc_market_sid,
        auc_holder_sid,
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
                lot.get("status")
                    .and_then(Value::as_str)
                    .unwrap_or("pending")
                    .to_owned(),
                lot.get("item_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                lot.get("consignor_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                lot.get("consignor_sect_id")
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
                a.market_sect_id.clone(),
                a.holder_sect_id.clone(),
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
    if lot_status != "pending" {
        return LotSettlement {
            lot_id,
            item_id: item_id_s,
            status: lot_status,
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

    let consignor_pid = consignor_s.parse::<PersonId>().ok();
    let is_player_consignor = player_id.is_some() && consignor_pid == player_id;

    // Step 1: Per-lot escrow release strictly BEFORE sold/unsold transfer!
    // Never fall through to debit `Holder::Player` if escrow release failed (`RC03-P0-07`).
    // For legacy non-escrow deposits (`escrow_held == false`), defer refunding until sold/unsold
    // outcome is known so forfeited unsold listing fees are never double-refunded (`RC6-03-P1-10`).
    let mut escrow_still_held = escrow_held && reserved_fee > 0;
    let legacy_non_escrow_deposit = if reserved_fee > 0 && !escrow_held {
        reserved_fee
    } else {
        0
    };
    if reserved_fee > 0 {
        if escrow_held {
            let fk = FeeLotKey(format!("{auc_id_s}:{lot_id}"));
            let Ok(hold) = db.ledger.release_fee(&fk) else {
                trace.push("release_fee_failed");
                return LotSettlement {
                    lot_id,
                    item_id: item_id_s,
                    status: "escrow_release_failed".to_owned(),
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
            };
            if hold.payer != "player"
                && let Some(pid) = hold.payer.parse::<PersonId>().ok().or(consignor_pid)
            {
                settle_dead_npc_balance_if_needed(db, pid);
            }
            trace.push("release_fee");
            escrow_still_held = false;
        } else {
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
        let w_pid = w.npc_id.parse::<PersonId>().ok();
        let is_pw = player_id.is_some() && w_pid == player_id;
        // `RC15-3A-P0-02`: reject dead or beast non-player winners so living sects never pay
        // for and deliver items onto corpses.
        let winner_alive = is_pw
            || w_pid
                .and_then(|pid| db.people.get(pid))
                .is_some_and(|p| p.alive && !p.is_beast);
        let w_holder_opt = if !winner_alive {
            None
        } else if is_pw {
            Some(Holder::Player)
        } else {
            w_pid.map(Holder::Npc)
        };
        if let Some(w_holder) = w_holder_opt {
            winner_id = w.npc_id.clone();
            is_player_winner = is_pw;
            let reserve_floor = if is_player_winner {
                0.0
            } else {
                let reserves = crate::economy::reserve_by_realm();
                let rl = w_pid
                    .and_then(|pid| db.people.get(pid))
                    .map_or(0, |p| p.realm_index.max(0) as usize);
                reserves
                    .get(rl.min(reserves.len().saturating_sub(1)))
                    .copied()
                    .unwrap_or(0.0)
            };
            let avail_winner =
                gmath::floori((db.ledger.balance(&w_holder) - reserve_floor).max(0.0));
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
                let parsed_sid = winner_sect_id.parse::<SectId>().ok();
                winner_sect_holder = parsed_sid.map(Holder::Sect);
                // Reject house-lot self-subsidy by underlying sect ID (`RC15-3A-P2-07` /
                // `RC6-03-P1-09`) even when active markets route `house_target` to `Holder::Pool`.
                let house_self_sub = consignor_s.is_empty()
                    && !winner_sect_id.is_empty()
                    && (winner_sect_id == holder_id
                        || (!market_sect_id.is_empty() && winner_sect_id == market_sect_id)
                        || winner_sect_id == auc_holder_sid
                        || (!auc_market_sid.is_empty() && winner_sect_id == auc_market_sid));
                let sect_ok = !winner_sect_id.is_empty()
                    && winner_sect_id != consignor_sect_s
                    && !house_self_sub
                    && parsed_sid
                        .and_then(|sid| db.sects.get(sid))
                        .is_some_and(|s| {
                            s.status.as_deref() == Some("active")
                                && !matches!(s.state.as_deref(), Some("strained" | "collapsing"))
                        });
                let rem_b = sect_budgets_rem.get(&winner_sect_id).copied().unwrap_or(0);
                let sect_avail = if sect_ok && rem_b > 0 {
                    winner_sect_holder
                        .as_ref()
                        .map_or(0, |h| gmath::floori(db.ledger.balance(h).max(0.0)))
                        .min(rem_b)
                } else {
                    0
                };
                if sect_avail < s_part {
                    s_part = sect_avail;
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
        let charged_fee = forfeit_unsold_listing_fee(
            db,
            &UnsoldFeeCtx {
                escrow_held,
                escrow_still_held,
                legacy_non_escrow_deposit,
                is_player_consignor,
                listing_fee,
                consignor_pid,
                fee_target: fee_target.as_ref(),
                holder_id: &holder_id,
                auc_market_sid: &auc_market_sid,
                auc_holder_sid: &auc_holder_sid,
            },
        );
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
            fee_eff: charged_fee,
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

    // Step 3: Exact 4-leg sold settlement (Formula F8), strictly preflighted BEFORE any
    // transfer or burn so failed settlement never destroys stones (`RC16-3A-P1-08`).
    trace.push("sold_transfer");
    let house_fee_rate = economy_config().auction.house_fee;
    let mut fee_eff = 0i64;
    let mut seller_net = 0i64;
    let legs: [i64; 4];

    let holder_avail = |db_ref: &WorldDb, h: Option<&Holder>| -> i64 {
        h.map_or(0, |h_ref| {
            gmath::floori(db_ref.ledger.balance(h_ref).max(0.0))
        })
    };

    if consignor_s.is_empty() {
        let want_bid = hammer;
        let pre_m1 = if p_part > 0 && winner_holder.is_some() && winner_holder != house_target {
            p_part.min(holder_avail(db, winner_holder.as_ref()))
        } else {
            0
        };
        let pre_m2 =
            if s_part > 0 && winner_sect_holder.is_some() && winner_sect_holder != house_target {
                s_part.min(holder_avail(db, winner_sect_holder.as_ref()))
            } else {
                0
            };
        let pre_total = pre_m1 + pre_m2;
        if pre_total <= 0 || pre_total < reserve || pre_total < want_bid {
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
                fee_eff: 0,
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
        let m1 = gmath::floori(
            pay_holder_to(
                db,
                winner_holder.as_ref(),
                house_target.as_ref(),
                p_part,
                "auction_house_buy",
            ) + 1e-6,
        );
        let m2 = if s_part > 0 {
            gmath::floori(
                pay_holder_to(
                    db,
                    winner_sect_holder.as_ref(),
                    house_target.as_ref(),
                    s_part,
                    "auction_house_sect_support",
                ) + 1e-6,
            )
        } else {
            0
        };
        let total_moved = m1 + m2;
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
                    json!(prev + (total_moved as f64)),
                );
            }
        }
        hammer = total_moved;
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
        // Self-subsidy (`winner_sect == fee_target`) moves 0 stones and MUST NOT inflate `auction_fee_income` (`RC03-P1-11`).
        let is_fee_self_sub =
            leg_4 > 0 && winner_sect_holder.is_some() && winner_sect_holder == fee_target;
        let avail_w = holder_avail(db, winner_holder.as_ref());
        let avail_s = holder_avail(db, winner_sect_holder.as_ref());
        let pre_m1 = if leg_1 > 0
            && winner_holder.is_some()
            && seller_holder.is_some()
            && winner_holder != seller_holder
        {
            leg_1.min(avail_w)
        } else {
            0
        };
        let pre_m2 = if leg_2 > 0
            && winner_sect_holder.is_some()
            && seller_holder.is_some()
            && winner_sect_holder != seller_holder
        {
            leg_2.min(avail_s)
        } else {
            0
        };
        let pre_m3 = if leg_3 > 0 && winner_holder.is_some() && winner_holder != fee_target {
            leg_3.min((avail_w - pre_m1).max(0))
        } else {
            0
        };
        let pre_m4 = if is_fee_self_sub {
            leg_4
        } else if leg_4 > 0 && winner_sect_holder.is_some() && winner_sect_holder != fee_target {
            leg_4.min((avail_s - pre_m2).max(0))
        } else {
            0
        };
        let pre_settled = pre_m1 + pre_m2 + pre_m3 + pre_m4;
        if (pre_m1 + pre_m2) < want_net
            || pre_settled < reserve
            || (pre_m1 + pre_m2 == 0 && want_net > 0)
        {
            // Buyer payment failure (`RC16-3A-P1-08`): perform ZERO burns and refund/release
            // the innocent consignor's listing fee (`fee_eff = 0`) instead of forfeiting.
            if legacy_non_escrow_deposit > 0
                && let Some(cpid) = consignor_pid
            {
                let _ = refund_person_deposit_scoped(
                    db,
                    cpid,
                    legacy_non_escrow_deposit,
                    &auc_market_sid,
                    &auc_holder_sid,
                );
                if !is_player_consignor {
                    settle_dead_npc_balance_if_needed(db, cpid);
                }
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
                fee_eff: 0,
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
        let m1 = gmath::floori(
            pay_holder_to(
                db,
                winner_holder.as_ref(),
                seller_holder.as_ref(),
                leg_1,
                "auction_sale",
            ) + 1e-6,
        );
        let m2 = gmath::floori(
            pay_holder_to(
                db,
                winner_sect_holder.as_ref(),
                seller_holder.as_ref(),
                leg_2,
                "auction_sale_sect",
            ) + 1e-6,
        );
        let m3 = pay_holder_to(
            db,
            winner_holder.as_ref(),
            fee_target.as_ref(),
            leg_3,
            "auction_fee",
        );
        let m4 = if is_fee_self_sub {
            0.0
        } else {
            pay_holder_to(
                db,
                winner_sect_holder.as_ref(),
                fee_target.as_ref(),
                leg_4,
                "auction_fee_sect",
            )
        };
        let m3_i = gmath::floori(m3 + 1e-6);
        let m4_i = gmath::floori(m4 + 1e-6);
        let eff_m4 = if is_fee_self_sub { leg_4 } else { m4_i };
        credit_sect_fee(db, fee_target.as_ref(), &holder_id, m3 + m4);
        // `RC15-3A-P0-02`: sweep dead non-player consignor proceeds immediately so
        // `dead_non_player_lt_nz == 0` stays invariant even on direct `settle_lot` calls.
        if !is_player_consignor && let Some(cpid) = consignor_pid {
            settle_dead_npc_balance_if_needed(db, cpid);
        }
        // `RC15-3A-P1-03`: keep `eff_m4 = leg_4` for accounting & `sect_budgets_rem` while
        // `credit_sect_fee` receives only actual moved `m3 + m4`.
        seller_net = m1 + m2;
        fee_eff = m3_i + eff_m4;
        p_part = m1 + m3_i;
        s_part = m2 + eff_m4;
        hammer = p_part + s_part;
        legs = [m1, m2, m3_i, eff_m4];
    }

    // Payment legs committed: refund legacy non-escrow deposit in full (`RC3A-P2-03`).
    if legacy_non_escrow_deposit > 0
        && let Some(cpid) = consignor_pid
    {
        let _ = refund_person_deposit_scoped(
            db,
            cpid,
            legacy_non_escrow_deposit,
            &auc_market_sid,
            &auc_holder_sid,
        );
        if !is_player_consignor {
            settle_dead_npc_balance_if_needed(db, cpid);
        }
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
            market_sect_id: &market_sect_id,
            s_abs,
            is_player_winner,
            player_id,
            player_present,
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
