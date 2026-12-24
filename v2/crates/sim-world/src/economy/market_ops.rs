//! Regional bulk market trading operations routing all currency mutations through `MoneyLedger`.
//!
//! Mirrors `src/gameplay/economy/market.gd`.

use serde_json::{Value, json};
use sim_core::{PersonId, PlaceId, gmath};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use super::economy_config;
use super::world_economy::market_of_region;

/// Structured outcome of a market trade or access check.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MarketTradeOutcome {
    pub ok: bool,
    pub reason: String,
    pub total_stones: i64,
    pub qty: i64,
}

impl MarketTradeOutcome {
    fn fail(reason: &str) -> Self {
        Self {
            ok: false,
            reason: reason.to_owned(),
            total_stones: 0,
            qty: 0,
        }
    }
}

/// Checks whether a cultivator of `sect_id` may trade at `place_id` (embargo / closed venue check).
pub fn market_access_check(
    db: &WorldDb,
    place_id: &str,
    visitor_sect: Option<&str>,
) -> MarketTradeOutcome {
    let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", place_id) else {
        return MarketTradeOutcome::fail("unknown_place");
    };
    let Some(place) = db.places.get(pl_id) else {
        return MarketTradeOutcome::fail("unknown_place");
    };
    if place.market != Some(true) {
        return MarketTradeOutcome::fail("no_market");
    }
    let holder_sid = place.holder.as_ref().and_then(Value::as_str).unwrap_or("");
    if let Some(sid_str) = visitor_sect
        && !sid_str.is_empty()
        && !holder_sid.is_empty()
        && holder_sid != sid_str
        && let Ok(h_sid) = holder_sid.parse::<sim_core::SectId>()
        && let Some(sect) = db.sects.get(h_sid)
        && sect.status.as_deref() != Some("active")
    {
        return MarketTradeOutcome::fail("venue_closed");
    }
    if let Ok(h_sid) = holder_sid.parse::<sim_core::SectId>()
        && let Some(sect) = db.sects.get(h_sid)
    {
        let open = sect
            .dials
            .as_ref()
            .and_then(|d| d.get("openness"))
            .and_then(Value::as_i64)
            .unwrap_or(2);
        if open == 0 && visitor_sect != Some(holder_sid) {
            return MarketTradeOutcome::fail("embargoed");
        }
    }
    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: 0,
        qty: 0,
    }
}

/// Buys `qty` units of bulk class `class_id` from the regional market pool, charging via `MoneyLedger`.
pub fn bulk_buy(
    db: &mut WorldDb,
    buyer_id: PersonId,
    place_id: &str,
    class_id: &str,
    qty: i64,
    unit_base_value: f64,
) -> MarketTradeOutcome {
    if qty <= 0 {
        return MarketTradeOutcome::fail("invalid_qty");
    }
    let visitor_sect = db.people.get(buyer_id).and_then(|p| p.sect_id.clone());
    let access = market_access_check(db, place_id, visitor_sect.as_deref());
    if !access.ok {
        return access;
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return MarketTradeOutcome::fail("no_market");
    };
    let cfg = economy_config();
    let price_idx = db
        .markets
        .get(&mkey)
        .and_then(|m| m.fields.get(&"classes".to_owned()))
        .and_then(|cs| cs.get(class_id))
        .and_then(|c| c.get("p"))
        .and_then(Value::as_f64)
        .unwrap_or(1.0);
    let place_kind = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.kind.as_deref())
        .unwrap_or("market");
    let mg = cfg
        .shop
        .mg_buy
        .get(&place_kind.to_owned())
        .copied()
        .unwrap_or(1.05);
    let cost =
        gmath::ceili((qty as f64) * unit_base_value * price_idx * cfg.shop.bm_raw * mg).max(1);
    let payer = if db.ledger.player_id() == Some(buyer_id) {
        Holder::Player
    } else {
        Holder::Npc(buyer_id)
    };
    if db.ledger.balance(&payer) + 1e-9 < (cost as f64) {
        return MarketTradeOutcome::fail("insufficient_stones");
    }
    if db
        .ledger
        .transfer(
            &payer,
            &Holder::Pool(MarketKey(msid)),
            cost as f64,
            &MoneyCause::Moved("market_buy".to_owned()),
        )
        .is_err()
    {
        return MarketTradeOutcome::fail("ledger_error");
    }
    record_player_trade(db, &mkey, class_id, qty as f64, 0.0, cost as f64);
    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: cost,
        qty,
    }
}

/// Sells `qty` units of bulk class `class_id` to the regional market pool, paying via `MoneyLedger`.
pub fn bulk_sell(
    db: &mut WorldDb,
    seller_id: PersonId,
    place_id: &str,
    class_id: &str,
    qty: i64,
    unit_base_value: f64,
) -> MarketTradeOutcome {
    if qty <= 0 {
        return MarketTradeOutcome::fail("invalid_qty");
    }
    let visitor_sect = db.people.get(seller_id).and_then(|p| p.sect_id.clone());
    let access = market_access_check(db, place_id, visitor_sect.as_deref());
    if !access.ok {
        return access;
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return MarketTradeOutcome::fail("no_market");
    };
    let cfg = economy_config();
    let price_idx = db
        .markets
        .get(&mkey)
        .and_then(|m| m.fields.get(&"classes".to_owned()))
        .and_then(|cs| cs.get(class_id))
        .and_then(|c| c.get("p"))
        .and_then(Value::as_f64)
        .unwrap_or(1.0);
    let place_kind = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.kind.as_deref())
        .unwrap_or("market");
    let mg = cfg
        .shop
        .mg_sell
        .get(&place_kind.to_owned())
        .copied()
        .unwrap_or(0.95);
    let payout =
        gmath::floori((qty as f64) * unit_base_value * price_idx * cfg.shop.sr_raw * mg).max(1);
    let pool_holder = Holder::Pool(MarketKey(msid));
    if db.ledger.balance(&pool_holder) + 1e-9 < (payout as f64) {
        return MarketTradeOutcome::fail("pool_shortfall");
    }
    let seller = if db.ledger.player_id() == Some(seller_id) {
        Holder::Player
    } else {
        Holder::Npc(seller_id)
    };
    if db
        .ledger
        .transfer(
            &pool_holder,
            &seller,
            payout as f64,
            &MoneyCause::Moved("market_sell".to_owned()),
        )
        .is_err()
    {
        return MarketTradeOutcome::fail("ledger_error");
    }
    record_player_trade(db, &mkey, class_id, 0.0, qty as f64, payout as f64);
    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: payout,
        qty,
    }
}

/// Records player buy/sell volume and turnover on market record `mkey`.
pub fn record_player_trade(
    db: &mut WorldDb,
    mkey: &str,
    class_id: &str,
    buy_qty: f64,
    sell_qty: f64,
    stones: f64,
) {
    let Some(m) = db.markets.get_mut(&mkey.to_owned()) else {
        return;
    };
    let prev_tp = m
        .fields
        .get(&"turnover_player".to_owned())
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    m.fields
        .insert("turnover_player".to_owned(), json!(prev_tp + stones));

    let mut pl_obj = m
        .fields
        .get(&"player".to_owned())
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    if buy_qty > 0.0 {
        let mut buy_map = pl_obj
            .get("buy")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let prev = buy_map.get(class_id).and_then(Value::as_f64).unwrap_or(0.0);
        buy_map.insert(class_id.to_owned(), json!(prev + buy_qty));
        pl_obj.insert("buy".to_owned(), Value::Object(buy_map));
    }
    if sell_qty > 0.0 {
        let mut sell_map = pl_obj
            .get("sell")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let prev = sell_map
            .get(class_id)
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        sell_map.insert(class_id.to_owned(), json!(prev + sell_qty));
        pl_obj.insert("sell".to_owned(), Value::Object(sell_map));
    }
    m.fields.insert("player".to_owned(), Value::Object(pl_obj));
}

pub(crate) fn market_for_place(db: &WorldDb, place_id: &str) -> Option<(String, String)> {
    let pl_id = parse_prefixed_id::<PlaceId>("l", place_id)?;
    let region_id = db.places.get(pl_id)?.region_id.as_deref()?;
    let mkey = market_of_region(db, region_id);
    if mkey.is_empty() {
        return None;
    }
    let msid = db
        .markets
        .get(&mkey)?
        .fields
        .get(&"sect_id".to_owned())?
        .as_str()?
        .to_owned();
    Some((mkey, msid))
}
