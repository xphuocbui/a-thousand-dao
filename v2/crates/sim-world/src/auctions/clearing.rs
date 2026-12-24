//! Auction season tick (`S7b_auctions`), pre-tick auto-resolve (`S0_auctions`),
//! and auction-wide NPC-only resolution.

use serde_json::{Value, json};
use sim_core::{AuctionId, PersonId};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::economy::economy_config;

use super::bidding::{clear_npc_only, create_announced_auction, select_lot_finalists_from_pool};
use super::cancel_auction;
pub use super::clearing_settle::{LotSettleCtx, settle_lot};
use super::pool::{
    AuctionNewsSpec, auction_has_player_lot, build_region_bidder_pool_for,
    build_region_market_sect_map, effective_stagger_mod, init_sect_auction_budgets,
    is_scheduled_season, is_venue_closed, is_venue_closed_fast, log_auction_news,
    sweep_dead_npc_lots,
};

/// Result of settling a single lot.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LotSettlement {
    pub lot_id: String,
    pub item_id: String,
    pub status: String,
    pub hammer: i64,
    pub fee_eff: i64,
    pub seller_net: i64,
    pub p_part: i64,
    pub s_part: i64,
    pub legs: [i64; 4],
    pub winner_id: String,
    pub delivery: String,
    /// Ordered trace proving `release_fee` executed strictly before `sold_transfer`/`unsold_transfer`.
    pub trace: Vec<&'static str>,
}

/// Summary of resolving an entire auction.
#[derive(Debug, Default, Clone)]
pub struct AuctionResolveReport {
    pub auction_id: String,
    pub settled_lots: Vec<LotSettlement>,
}

/// Summary emitted by `tick_world_season` (`S7b_auctions`).
#[derive(Debug, Default, Clone)]
pub struct AuctionTickReport {
    pub cancelled: usize,
    pub announced: usize,
    pub opened: usize,
    pub settled_headless: usize,
    pub skipped_player_open: usize,
}

/// Executes `S7b_auctions`: cancels fallen/dead lots, announces staggered auctions (`announce_lead = 4`),
/// and transitions `"announced"` -> `"open"`. **Never auto-resolves player-involved open auctions.**
pub fn tick_world_season(
    db: &mut WorldDb,
    year: i32,
    season: u32,
    game_seed: u64,
    player_id: Option<PersonId>,
    auction_mult: f64,
) -> AuctionTickReport {
    let mut report = AuctionTickReport::default();
    if db.markets.is_empty() {
        return report;
    }
    let cfg = &economy_config().auction;
    let stagger_mod = effective_stagger_mod(auction_mult);
    let announce_lead = cfg.auction_announce_seasons.max(1);
    let s_abs = i64::from(year) * 4 + i64::from(season);

    let active_ids: Vec<AuctionId> = db
        .auctions
        .iter()
        .filter(|(_, a)| a.status == "announced" || a.status == "open")
        .map(|(id, _)| id)
        .collect();
    let mut surviving = Vec::new();
    for aid in active_ids {
        let Some((auc_id_s, place_id, place_name, fire_s)) = db.auctions.get(aid).map(|a| {
            (
                a.id.clone(),
                a.place_id.clone(),
                a.place_name.clone(),
                a.fire_season,
            )
        }) else {
            continue;
        };
        if is_venue_closed(db, &place_id) {
            let _ = cancel_auction(db, &auc_id_s, "sect_fallen");
            log_auction_news(
                db,
                &AuctionNewsSpec {
                    year,
                    season,
                    ev_type: "auction_cancelled",
                    auc_id: &auc_id_s,
                    place_id: &place_id,
                    place_name: &place_name,
                    fire_season: fire_s,
                    text: &format!(
                        "The scheduled Auction at {place_name} was cancelled after its holding sect fell."
                    ),
                },
            );
            report.cancelled += 1;
        } else {
            let _ = sweep_dead_npc_lots(db, aid);
            surviving.push(aid);
        }
    }

    let target_fire = s_abs + announce_lead;
    let region_market_sects = build_region_market_sect_map(db);
    let venue_places: Vec<String> = db
        .places
        .iter()
        .filter(|(_, p)| {
            matches!(
                p.kind.as_deref(),
                Some("great_seat") | Some("city") | Some("market")
            ) && p.market == Some(true)
                && is_scheduled_season(&p.id, target_fire, stagger_mod)
                && !is_venue_closed_fast(db, p, &region_market_sects)
        })
        .map(|(_, p)| p.id.clone())
        .collect();
    for pid_s in venue_places {
        let exists = db.auctions.iter().any(|(_, a)| {
            a.place_id == pid_s
                && a.fire_season == target_fire
                && (a.status == "announced" || a.status == "open")
        });
        if exists {
            continue;
        }
        if let Some(auc_id) = create_announced_auction(db, &pid_s, s_abs, target_fire, 4, game_seed)
        {
            let (pname, n_lots) = parse_prefixed_id::<AuctionId>("c", &auc_id)
                .and_then(|aid| db.auctions.get(aid))
                .map_or_else(
                    || (pid_s.clone(), 0),
                    |a| (a.place_name.clone(), a.lots.len()),
                );
            log_auction_news(
                db,
                &AuctionNewsSpec {
                    year,
                    season,
                    ev_type: "auction_announced",
                    auc_id: &auc_id,
                    place_id: &pid_s,
                    place_name: &pname,
                    fire_season: target_fire,
                    text: &format!(
                        "{pname} announced a Periodic Auction opening in {announce_lead} seasons ({n_lots} lots)."
                    ),
                },
            );
            report.announced += 1;
        }
    }

    let mut to_open: Vec<(AuctionId, String)> = surviving
        .into_iter()
        .filter_map(|aid| {
            let a = db.auctions.get(aid)?;
            (a.status == "announced" && a.fire_season == s_abs).then(|| (aid, a.id.clone()))
        })
        .collect();
    to_open.sort_by(|a, b| a.1.cmp(&b.1));

    for (aid, auc_id_s) in to_open {
        let (has_player_lot, place_id, place_name, fire_s) = {
            let Some(auc) = db.auctions.get_mut(aid) else {
                continue;
            };
            auc.status = "open".to_owned();
            (
                auction_has_player_lot(auc, player_id),
                auc.place_id.clone(),
                auc.place_name.clone(),
                auc.fire_season,
            )
        };
        report.opened += 1;

        if player_id.is_none() && !has_player_lot {
            let resolved = resolve_auction_npc_only(db, aid, s_abs, None, false);
            let sold_n = resolved
                .settled_lots
                .iter()
                .filter(|s| s.status == "sold")
                .count();
            let total_h: i64 = resolved.settled_lots.iter().map(|s| s.hammer).sum();
            log_auction_news(
                db,
                &AuctionNewsSpec {
                    year,
                    season,
                    ev_type: "auction_settled",
                    auc_id: &auc_id_s,
                    place_id: &place_id,
                    place_name: &place_name,
                    fire_season: fire_s,
                    text: &format!(
                        "The Periodic Auction at {place_name} concluded ({sold_n}/{} lots sold, {total_h} spirit stones).",
                        resolved.settled_lots.len()
                    ),
                },
            );
            report.settled_headless += 1;
        } else {
            if player_id.is_some() {
                report.skipped_player_open += 1;
            }
            log_auction_news(
                db,
                &AuctionNewsSpec {
                    year,
                    season,
                    ev_type: "auction_opened",
                    auc_id: &auc_id_s,
                    place_id: &place_id,
                    place_name: &place_name,
                    fire_season: fire_s,
                    text: &format!("The Periodic Auction at {place_name} is now open this season."),
                },
            );
        }
    }

    report
}

/// Executes `S0_auctions`: auto-resolves every still-`"open"` auction with `fire_season <= s_abs`
/// strictly BEFORE `season += 1` and `WorldTicker::tick`.
pub fn auto_resolve_open_auctions(
    db: &mut WorldDb,
    player_id: Option<PersonId>,
    s_abs: i64,
) -> Vec<AuctionResolveReport> {
    if db.markets.is_empty() {
        return Vec::new();
    }
    let mut open_aucs: Vec<(AuctionId, String, String)> = db
        .auctions
        .iter()
        .filter(|(_, a)| a.status == "open" && a.fire_season <= s_abs)
        .map(|(id, a)| (id, a.id.clone(), a.place_id.clone()))
        .collect();
    open_aucs.sort_by(|a, b| a.1.cmp(&b.1));

    let mut out = Vec::with_capacity(open_aucs.len());
    for (aid, auc_id_s, place_id) in open_aucs {
        if is_venue_closed(db, &place_id) {
            let _ = cancel_auction(db, &auc_id_s, "sect_fallen");
            continue;
        }
        out.push(resolve_auction_npc_only(db, aid, s_abs, player_id, false));
    }
    out
}

/// Resolves all remaining pending lots sequentially using per-lot escrow release and clearing.
pub fn resolve_auction_npc_only(
    db: &mut WorldDb,
    aid: AuctionId,
    s_abs: i64,
    player_id: Option<PersonId>,
    player_present: bool,
) -> AuctionResolveReport {
    let _ = sweep_dead_npc_lots(db, aid);
    let (auc_id_s, region_id, is_gs, n_lots) = match db.auctions.get(aid) {
        Some(a) => (
            a.id.clone(),
            a.region_id.clone(),
            a.is_great_seat,
            a.lots.len(),
        ),
        None => return AuctionResolveReport::default(),
    };
    let mut budgets = init_sect_auction_budgets(db, is_gs);
    let region_pool = build_region_bidder_pool_for(db, &region_id);
    let mut settled = Vec::new();

    for idx in 0..n_lots {
        let (pending, reserve, finalists) = match db.auctions.get(aid) {
            Some(auc) => {
                let Some(lot) = auc.lots.get(idx) else {
                    continue;
                };
                if lot
                    .get("status")
                    .and_then(Value::as_str)
                    .unwrap_or("pending")
                    != "pending"
                {
                    continue;
                }
                let res = lot
                    .get("reserve")
                    .and_then(Value::as_i64)
                    .unwrap_or(1)
                    .max(1);
                let fins = select_lot_finalists_from_pool(db, lot, &region_pool, &budgets);
                (true, res, fins)
            }
            None => (false, 1, Vec::new()),
        };
        if !pending {
            continue;
        }
        let (winner, hammer) = clear_npc_only(&finalists, reserve);
        settled.push(settle_lot(
            db,
            aid,
            idx,
            winner.as_ref(),
            hammer,
            &mut LotSettleCtx {
                s_abs,
                sect_budgets_rem: &mut budgets,
                player_id,
                player_present,
            },
        ));
    }

    if let Some(auc) = db.auctions.get_mut(aid) {
        auc.status = "settled".to_owned();
        auc.settled_season = Some(s_abs);
        let b_json: serde_json::Map<String, Value> = budgets
            .iter()
            .map(|(k, &v)| (k.clone(), json!(v)))
            .collect();
        auc.live_state = Some(json!({
            "active": false,
            "sect_budgets_rem": Value::Object(b_json),
        }));
    }

    AuctionResolveReport {
        auction_id: auc_id_s,
        settled_lots: settled,
    }
}
