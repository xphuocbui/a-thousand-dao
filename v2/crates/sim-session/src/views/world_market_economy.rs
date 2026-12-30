//! Authoritative server-side Economy market summaries, cross-market good aggregation,
//! and realized arbitrage route solver (`T-042`, `RC-W5AR4-02`, `RC-W5AR4-03`, `RC-W5AR4-04`).

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::{
    EconomyArbitrageRouteDto, EconomyDetailView, EconomyGoodSummaryDto, EconomyMarketSummaryDto,
    EconomyRegionalGoodQuoteDto, EconomySpreadDto, MarketView, SectTreasuryRowDto,
};
use sim_core::{Breakdown, PersonId, PlaceId, SectId, gmath};
use sim_data::{GameData, MarketRecord};
use sim_state::{Holder, MarketKey, SessionState, WorldDb, parse_prefixed_id};
use sim_world::economy::goods::goods_catalogue;
use sim_world::economy::market_eval::{cargo_capacity, cargo_weight};
use sim_world::economy::market_ops::{
    SellBatchSimReq, import_tariff, market_access_check, simulate_sell_batch_payouts,
};

use super::super::super::{is_place_visible, len_u32, resolve_person_id, sect_name};
use super::world_market_shadow::RouteEtaCtx;
use super::{MarketPlaceViewReq, build_market_detail_for_place};

fn first_market_region_id(rec: &MarketRecord) -> Option<String> {
    rec.fields
        .get("region_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| match rec.fields.get("regions") {
            Some(Value::Array(arr)) => arr
                .first()
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned),
            Some(Value::Object(m)) => m.keys().min().cloned(),
            _ => None,
        })
}

fn is_market_visible(db: &WorldDb, mk_id: &str, session: &SessionState, is_observer: bool) -> bool {
    resolve_market_hub_place_id(db, mk_id)
        .and_then(|pl| parse_prefixed_id::<PlaceId>("l", &pl))
        .and_then(|lid| db.places.get(lid))
        .is_none_or(|p| is_place_visible(p, Some(session), db, is_observer))
}

/// Builds live [`EconomyDetailView`] with uncapped regional price spreads, active sect treasuries,
/// Formula H conservation, and server-aggregated markets + arbitrage routes (`IC-05`, `T-042`).
#[must_use]
pub(crate) fn build_economy_detail_for_host(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
    is_observer: bool,
) -> EconomyDetailView {
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    let total_money_m = db.ledger.total_m(&people_order, &sect_order);
    let player_balance = db.ledger.balance(&Holder::Player);
    let ledger_gap = db.ledger.ledger_gap(&people_order, &sect_order);

    let spreads: Vec<EconomySpreadDto> = db
        .markets
        .iter()
        .filter(|(k, _)| k.starts_with("mk:s") && is_market_visible(db, k, session, is_observer))
        .map(|(mk, rec)| {
            let sid = mk.strip_prefix("mk:").unwrap_or(mk);
            let label = sect_name(db, Some(sid)).unwrap_or_else(|| mk.clone());
            let region_id = first_market_region_id(rec).unwrap_or_default();
            let price_index = rec
                .fields
                .get("price_index")
                .and_then(Value::as_f64)
                .or_else(|| {
                    let classes = rec.fields.get("classes")?.as_object()?;
                    let (sum, cnt) = classes.values().fold((0.0_f64, 0_usize), |(s, n), cv| {
                        cv.get("p")
                            .and_then(Value::as_f64)
                            .map_or((s, n), |p| (s + p, n + 1))
                    });
                    (cnt > 0).then(|| sum / (cnt as f64))
                })
                .unwrap_or(1.0);
            EconomySpreadDto {
                market_id: mk.clone(),
                region_id,
                label,
                price_index,
                pool_balance_lt: db.ledger.balance(&Holder::Pool(MarketKey(sid.to_owned()))),
            }
        })
        .collect();

    let mut sect_treasuries: Vec<SectTreasuryRowDto> = db
        .sects
        .iter()
        .filter(|(_, s)| {
            let st = s
                .status
                .as_deref()
                .or(s.state.as_deref())
                .unwrap_or("active");
            st == "active"
        })
        .map(|(sid, s)| {
            let member_count = len_u32(
                db.by_sect(sid)
                    .iter()
                    .filter(|&&pid| db.people.get(pid).is_some_and(|p| p.alive))
                    .count(),
            );
            SectTreasuryRowDto {
                sect_id: s.id.clone(),
                name: s.name.clone(),
                treasury_lt: db.ledger.balance(&Holder::Sect(sid)),
                member_count,
            }
        })
        .collect();
    sect_treasuries.sort_by(|a, b| {
        b.treasury_lt
            .total_cmp(&a.treasury_lt)
            .then_with(|| a.sect_id.cmp(&b.sect_id))
    });

    let mut conservation = Breakdown::new("economy.ledger_conservation");
    conservation.base("economy.non_player_m", total_money_m);
    conservation.add("economy.player_purse", player_balance);
    conservation.add("economy.formula_h_gap", ledger_gap);

    let open_tournament_id = db.world.w_world_ledgers.as_ref().and_then(|l| {
        let meta = l.get("open_tournament_meta");
        let settled = meta.is_some_and(|m| {
            m.get("status").and_then(Value::as_str) == Some("settled")
                || m.get("player_challenged").and_then(Value::as_bool) == Some(true)
        });
        let is_open = !settled
            && (l
                .get("open_tournament")
                .or_else(|| l.get("open_tournament_open"))
                .and_then(Value::as_bool)
                .unwrap_or(false)
                || meta
                    .and_then(|m| m.get("status"))
                    .and_then(Value::as_str)
                    .is_some_and(|st| matches!(st, "open" | "announced" | "active")));
        if !is_open {
            return None;
        }
        l.get("open_tournament_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                l.get("open_tournament_meta")
                    .and_then(|m| m.get("tournament_id").or_else(|| m.get("id")))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            })
            .or_else(|| {
                l.get("open_tournament_place_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            })
            .map(str::to_owned)
            .or_else(|| Some("open_tournament".to_owned()))
    });

    let player_pid = (!is_observer)
        .then(|| resolve_person_id(None, session, db).or_else(|| db.ledger.player_id()))
        .flatten();
    let observer_mode = is_observer;
    let player_market_id = player_pid
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.location_id.as_deref())
        .and_then(|loc| parse_prefixed_id::<PlaceId>("l", loc))
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| {
            let sid = pl
                .holder
                .as_ref()
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .or_else(|| pl.sect_id.as_deref().filter(|s| !s.is_empty()))
                .or_else(|| {
                    pl.region_id
                        .as_deref()
                        .and_then(|rid| rid.parse().ok())
                        .and_then(|rid| db.regions.get(rid))
                        .and_then(|r| r.holder.as_ref())
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                })?;
            let mk = format!("mk:{sid}");
            db.markets.contains_key(&mk).then_some(mk)
        });
    let active_auctions_count = len_u32(
        db.auctions
            .iter()
            .filter(|(_, a)| {
                matches!(a.status.as_str(), "open" | "live" | "announced")
                    && parse_prefixed_id::<PlaceId>("l", &a.place_id)
                        .and_then(|lid| db.places.get(lid))
                        .is_none_or(|p| is_place_visible(p, Some(session), db, is_observer))
            })
            .count(),
    );
    let great_wonders_count = len_u32(db.great_projects.len());
    let agg = build_economy_aggregation(
        session,
        db,
        gd,
        locale,
        is_observer,
        player_market_id.as_deref(),
    );

    EconomyDetailView {
        total_money_m,
        player_balance,
        ledger_gap,
        market_count: len_u32(spreads.len()),
        sect_treasury_count: len_u32(sect_treasuries.len()),
        spreads,
        conservation,
        sect_treasuries,
        open_tournament_id,
        player_market_id,
        observer_mode,
        active_auctions_count,
        great_wonders_count,
        annual_series: crate::views::observer_god::extract_annual_series(db),
        market_summaries: Some(agg.market_summaries),
        aggregated_goods: Some(agg.aggregated_goods),
        arbitrage_routes: Some(agg.arbitrage_routes),
        player_cargo_free_wt: agg.player_cargo_free_wt,
        player_market_name: agg.player_market_name,
    }
}

/// Output bundle for server-aggregated Economy market summaries and arbitrage routes (`T-042`).
pub(crate) struct EconomyAggregation {
    pub market_summaries: Vec<EconomyMarketSummaryDto>,
    pub aggregated_goods: Vec<EconomyGoodSummaryDto>,
    pub arbitrage_routes: Vec<EconomyArbitrageRouteDto>,
    pub player_cargo_free_wt: Option<f64>,
    pub player_market_name: Option<String>,
}

fn resolve_market_hub_place_id(db: &WorldDb, mk_id: &str) -> Option<String> {
    let rec = db.markets.get(mk_id)?;
    for key in ["hub_place_id", "primary_market_place_id"] {
        if let Some(pid) = rec
            .fields
            .get(key)
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            && parse_prefixed_id::<PlaceId>("l", pid)
                .is_some_and(|lid| db.places.get(lid).is_some())
        {
            return Some(pid.to_owned());
        }
    }
    let sid_s = rec
        .fields
        .get("sect_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or_else(|| mk_id.strip_prefix("mk:"))?;
    if let Ok(sid) = sid_s.parse::<sim_core::SectId>()
        && let Some(hq) = db.sects.get(sid).and_then(|s| s.hq_place_id.clone())
        && !hq.is_empty()
    {
        return Some(hq);
    }
    None
}

fn resolve_good_unit_weight(good_id: &str) -> f64 {
    if let Some(cat) = goods_catalogue()
        && let Some(spec) = cat.good(good_id).or_else(|| cat.class_good(good_id))
    {
        if spec.item_kind == "storage" {
            return 0.0;
        }
        if spec.item_kind == "artifact"
            && let Some(st) = cat.artifact_combat_stats(&spec.template_id, spec.tier, spec.grade)
        {
            return (st.weight.max(1) as f64).round();
        }
    }
    1.0
}

struct MarketSnapEntry {
    market_id: String,
    hub_place_id: Option<String>,
    pool_spendable_lt: f64,
    view: MarketView,
}

/// Aggregates all visible active `mk:s*` markets and computes authoritative realized arbitrage
/// routes (`T-042`, `RC-W5AR4-02`, `RC-W5AR4-03`, `RC-W5AR4-04`).
#[must_use]
pub(crate) fn build_economy_aggregation(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
    is_observer: bool,
    player_market_id: Option<&str>,
) -> EconomyAggregation {
    let player_pid = (!is_observer)
        .then(|| resolve_person_id(None, session, db).or_else(|| db.ledger.player_id()))
        .flatten();
    let player_rec = player_pid.and_then(|pid| db.people.get(pid));
    let player_loc = player_rec.and_then(|p| p.location_id.as_deref());
    let visitor_sect = player_rec.and_then(|p| p.sect_id.as_deref());
    let player_balance = db.ledger.balance(&Holder::Player).max(0.0);
    let player_cargo_free_wt = player_pid.map(|pid| {
        let cap = cargo_capacity(db, pid).max(0) as f64;
        let cur = cargo_weight(db, pid).max(0) as f64;
        (cap - cur).max(0.0)
    });

    let mut mk_keys: Vec<String> = db
        .markets
        .keys()
        .filter(|k| k.starts_with("mk:s") && is_market_visible(db, k, session, is_observer))
        .cloned()
        .collect();
    mk_keys.sort();

    let mut eta_ctx = RouteEtaCtx::new(session, db, gd, is_observer);
    let mut snaps: Vec<MarketSnapEntry> = Vec::with_capacity(mk_keys.len());
    let mut market_summaries: Vec<EconomyMarketSummaryDto> = Vec::with_capacity(mk_keys.len());
    let mut player_market_name: Option<String> = None;

    for mk_id in mk_keys {
        let hub_place_id = resolve_market_hub_place_id(db, &mk_id);
        let view = build_market_detail_for_place(
            session,
            db,
            &MarketPlaceViewReq {
                market_id: &mk_id,
                hub_place_id: hub_place_id.as_deref(),
                gd,
                locale,
                is_observer,
                include_auctions: false,
            },
        );
        if player_market_id == Some(mk_id.as_str()) {
            player_market_name = Some(view.name.clone());
        }
        let sid = mk_id.strip_prefix("mk:").unwrap_or(&mk_id);
        let pool_key = MarketKey(sid.to_owned());
        let pool_bal = db.ledger.balance(&Holder::Pool(pool_key.clone())).max(0.0);
        let floor = db.ledger.pool_reserve_floor(&pool_key).max(0.0);
        let pool_spendable_lt = (pool_bal - floor).max(0.0);
        let region_id = db.markets.get(&mk_id).and_then(first_market_region_id);
        let price_index = db
            .markets
            .get(&mk_id)
            .and_then(|rec| {
                rec.fields
                    .get("price_index")
                    .and_then(Value::as_f64)
                    .or_else(|| {
                        let classes = rec.fields.get("classes")?.as_object()?;
                        let (sum, cnt) = classes.values().fold((0.0_f64, 0_usize), |(s, n), cv| {
                            cv.get("p")
                                .and_then(Value::as_f64)
                                .map_or((s, n), |p| (s + p, n + 1))
                        });
                        (cnt > 0).then(|| sum / (cnt as f64))
                    })
            })
            .unwrap_or(1.0);
        let route_eta_seasons = eta_ctx.eta_seasons(player_loc, hub_place_id.as_deref());
        market_summaries.push(EconomyMarketSummaryDto {
            market_id: mk_id.clone(),
            name: view.name.clone(),
            region_id: region_id.clone(),
            hub_place_id: hub_place_id.clone(),
            price_index,
            pool_balance_lt: pool_bal,
            pool_spendable_lt,
            listed_goods_count: len_u32(view.prices.len()),
            showcase_count: len_u32(view.showcase_lots.len()),
            chronic_shortages: view.chronic_shortage.clone(),
            war_severed_links: view.war_severed_links,
            route_eta_seasons,
        });
        snaps.push(MarketSnapEntry {
            market_id: mk_id,
            hub_place_id,
            pool_spendable_lt,
            view,
        });
    }

    let mut grouped: BTreeMap<String, (String, f64, u32, Vec<EconomyRegionalGoodQuoteDto>)> =
        BTreeMap::new();
    let mut snap_by_mk: BTreeMap<&str, &MarketSnapEntry> = BTreeMap::new();
    for s in &snaps {
        snap_by_mk.insert(s.market_id.as_str(), s);
        for p in &s.view.prices {
            let entry = grouped
                .entry(p.good_id.clone())
                .or_insert_with(|| (p.name.clone(), p.base_value_lt, 0, Vec::new()));
            if entry.1 <= 0.0 && p.base_value_lt > 0.0 {
                entry.1 = p.base_value_lt;
            }
            entry.2 = entry.2.saturating_add(p.max_buy_qty);
            entry.3.push(EconomyRegionalGoodQuoteDto {
                market_id: s.market_id.clone(),
                market_label: s.view.name.clone(),
                place_id: s.hub_place_id.clone(),
                price_lt: p.price_lt,
                price_index: p.price_index,
                stock: p.stock,
                max_buy_qty: p.max_buy_qty,
                base_value_lt: p.base_value_lt,
            });
        }
    }

    let mut aggregated_goods: Vec<EconomyGoodSummaryDto> = Vec::with_capacity(grouped.len());
    for (good_id, (name, base_value_lt, max_buy_qty, mut rows)) in grouped {
        if rows.is_empty() {
            continue;
        }
        rows.sort_by(|a, b| {
            a.price_lt
                .total_cmp(&b.price_lt)
                .then_with(|| a.market_id.cmp(&b.market_id))
        });
        let cnt = rows.len() as f64;
        let (mut sp, mut si, mut ss) = (0.0_f64, 0.0_f64, 0.0_f64);
        let (mut min_p, mut max_p) = (f64::INFINITY, f64::NEG_INFINITY);
        let (mut min_i, mut max_i) = (f64::INFINITY, f64::NEG_INFINITY);
        for r in &rows {
            sp += r.price_lt;
            si += r.price_index;
            ss += r.stock;
            min_p = min_p.min(r.price_lt);
            max_p = max_p.max(r.price_lt);
            min_i = min_i.min(r.price_index);
            max_i = max_i.max(r.price_index);
        }
        aggregated_goods.push(EconomyGoodSummaryDto {
            good_id,
            name,
            base_value_lt,
            avg_price_lt: sp / cnt,
            min_price_lt: min_p,
            max_price_lt: max_p,
            avg_price_index: si / cnt,
            min_price_index: min_i,
            max_price_index: max_i,
            total_stock: ss,
            max_buy_qty,
            market_count: len_u32(rows.len()),
            regional_quotes: rows,
        });
    }

    let arbitrage_routes = compute_authoritative_arbitrage_routes(
        &ArbitrageSolveCtx {
            db,
            player_pid,
            visitor_sect,
            player_balance,
            cargo_free_wt: player_cargo_free_wt.unwrap_or(30.0),
            aggregated_goods: &aggregated_goods,
            snap_by_mk: &snap_by_mk,
        },
        &mut eta_ctx,
    );

    EconomyAggregation {
        market_summaries,
        aggregated_goods,
        arbitrage_routes,
        player_cargo_free_wt,
        player_market_name,
    }
}

struct ArbitrageSolveCtx<'a> {
    db: &'a WorldDb,
    player_pid: Option<PersonId>,
    visitor_sect: Option<&'a str>,
    player_balance: f64,
    cargo_free_wt: f64,
    aggregated_goods: &'a [EconomyGoodSummaryDto],
    snap_by_mk: &'a BTreeMap<&'a str, &'a MarketSnapEntry>,
}

fn compute_authoritative_arbitrage_routes(
    ctx: &ArbitrageSolveCtx<'_>,
    eta_ctx: &mut RouteEtaCtx<'_>,
) -> Vec<EconomyArbitrageRouteDto> {
    let db = ctx.db;
    let player_pid = ctx.player_pid;
    let visitor_sect = ctx.visitor_sect;
    let player_balance = ctx.player_balance;
    let cargo_free_wt = ctx.cargo_free_wt;
    let mut executable: Vec<EconomyArbitrageRouteDto> = Vec::new();
    let mut hypothetical: Vec<EconomyArbitrageRouteDto> = Vec::new();

    for agg in ctx.aggregated_goods {
        if agg.regional_quotes.len() < 2 {
            continue;
        }
        let unit_wt = resolve_good_unit_weight(&agg.good_id);
        let cargo_qty = if unit_wt <= 0.0 {
            u32::MAX
        } else {
            (cargo_free_wt / unit_wt).floor().max(0.0) as u32
        };

        let mut best_route: Option<EconomyArbitrageRouteDto> = None;
        for origin in &agg.regional_quotes {
            if origin.stock <= 0.0 || origin.max_buy_qty == 0 || origin.price_lt <= 0.0 {
                continue;
            }
            let Some(orig_pl) = origin.place_id.as_deref() else {
                continue;
            };
            if !market_access_check(db, orig_pl, visitor_sect).ok {
                continue;
            }
            let buy_unit_i64 = gmath::ceili(origin.price_lt - 1e-6).max(1);
            let stock_cap = origin.max_buy_qty.clamp(1, 20);
            let wallet_qty = (player_balance / (buy_unit_i64 as f64)).floor().max(0.0) as u32;

            for dest in agg.regional_quotes.iter().rev() {
                if dest.market_id == origin.market_id {
                    continue;
                }
                let Some(dest_pl) = dest.place_id.as_deref() else {
                    continue;
                };
                let dest_access = market_access_check(db, dest_pl, visitor_sect);
                let tar_opt = import_tariff(db, &dest.market_id);
                let access_blocker = if !dest_access.ok {
                    Some(dest_access.reason.clone())
                } else if tar_opt.is_none() {
                    Some("embargoed".to_owned())
                } else {
                    None
                };
                let tar = tar_opt.unwrap_or(0.12).clamp(0.0, 0.99);
                let Some(cum_payouts) = simulate_sell_batch_payouts(
                    db,
                    &SellBatchSimReq {
                        seller_id: player_pid,
                        place_id: dest_pl,
                        good_id: &agg.good_id,
                        origin_market: Some(&origin.market_id),
                        max_qty: stock_cap,
                        tariff_override: Some(tar),
                    },
                ) else {
                    continue;
                };
                let Some(&first_payout) = cum_payouts.first() else {
                    continue;
                };
                if first_payout <= buy_unit_i64 {
                    continue;
                }
                let mut profit_qty = 1_u32;
                let mut prev = first_payout;
                for &cum in cum_payouts.iter().skip(1) {
                    if cum - prev <= buy_unit_i64 {
                        break;
                    }
                    profit_qty += 1;
                    prev = cum;
                }
                let dest_spendable = ctx
                    .snap_by_mk
                    .get(dest.market_id.as_str())
                    .map_or(0.0, |s| s.pool_spendable_lt);
                let dest_spendable_i64 = gmath::floori(dest_spendable.max(0.0));
                let pool_qty = cum_payouts[..profit_qty as usize]
                    .iter()
                    .take_while(|&&cum| cum <= dest_spendable_i64)
                    .count() as u32;

                let blocker = if let Some(b) = access_blocker {
                    Some(b)
                } else if wallet_qty == 0 {
                    Some("wallet_blocked".to_owned())
                } else if cargo_qty == 0 {
                    Some("cargo_full".to_owned())
                } else if pool_qty == 0 {
                    Some("low_pool".to_owned())
                } else {
                    None
                };
                let is_exec = blocker.is_none();
                let max_qty = if is_exec {
                    profit_qty
                        .min(wallet_qty)
                        .min(cargo_qty)
                        .min(pool_qty)
                        .max(1)
                } else {
                    profit_qty
                };
                let batch_payout = cum_payouts[max_qty as usize - 1];
                let total_net = (batch_payout - buy_unit_i64 * i64::from(max_qty)) as f64;
                if total_net <= 0.0 {
                    continue;
                }
                let travel_seasons = eta_ctx
                    .eta_seasons(Some(orig_pl), Some(dest_pl))
                    .unwrap_or(1.0)
                    .max(0.1);
                let unit_net = (first_payout - buy_unit_i64) as f64;
                let net_per_season = total_net / travel_seasons;
                let candidate = EconomyArbitrageRouteDto {
                    id: format!("{}:{}->{}", agg.good_id, origin.market_id, dest.market_id),
                    good_id: agg.good_id.clone(),
                    good_name: agg.name.clone(),
                    origin_market_id: origin.market_id.clone(),
                    origin_label: origin.market_label.clone(),
                    origin_place_id: origin.place_id.clone(),
                    dest_market_id: dest.market_id.clone(),
                    dest_label: dest.market_label.clone(),
                    dest_place_id: dest.place_id.clone(),
                    buy_unit_lt: buy_unit_i64 as f64,
                    sell_unit_lt: first_payout as f64,
                    tariff_pct: (tar * 1000.0).round() / 10.0,
                    travel_seasons,
                    unit_net_profit_lt: unit_net,
                    max_qty,
                    wallet_capped: is_exec && wallet_qty < profit_qty.min(cargo_qty),
                    total_net_profit_lt: total_net,
                    net_profit_per_season_lt: net_per_season,
                    blocker,
                    executable: is_exec,
                };
                let better = best_route.as_ref().is_none_or(|cur| {
                    (candidate.executable, candidate.net_profit_per_season_lt)
                        > (cur.executable, cur.net_profit_per_season_lt)
                });
                if better {
                    best_route = Some(candidate);
                }
            }
        }
        if let Some(rt) = best_route {
            if rt.executable {
                executable.push(rt);
            } else {
                hypothetical.push(rt);
            }
        }
    }

    let sort_routes = |v: &mut Vec<EconomyArbitrageRouteDto>| {
        v.sort_by(|a, b| {
            b.net_profit_per_season_lt
                .total_cmp(&a.net_profit_per_season_lt)
                .then_with(|| a.id.cmp(&b.id))
        });
    };
    sort_routes(&mut executable);
    sort_routes(&mut hypothetical);
    executable.truncate(24);
    hypothetical.truncate(16);
    executable.extend(hypothetical);
    executable
}
