//! Regional bulk market trading operations routing all currency mutations through `MoneyLedger`.
//!
//! Mirrors `src/gameplay/economy/market.gd`.

#[path = "market_ops_quote.rs"]
mod quote;
#[path = "market_ops_telemetry.rs"]
mod telemetry;

use self::quote::{
    ShopUnitPriceReq, consume_sold_item, effective_shop_unit_price, grant_bought_items,
    make_bought_item, quote_sell_lots, record_sold_at,
};
pub(super) use self::quote::{lookup_market_price, place_demand, sold_at};
pub(crate) use self::telemetry::market_for_place;
use self::telemetry::{record_place_region_trade, record_sold_good};
pub use self::telemetry::{record_player_trade, record_region_player_trade};

use serde_json::Value;
use sim_core::{ItemId, PersonId, PlaceId, gmath};
use sim_data::ItemRecord;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use super::economy_config;
use super::goods::{
    SPIRIT_STONE_ORE, goods_catalogue, is_crafted_class, item_class_key, item_template,
};
use super::market_eval::{
    cargo_capacity, cargo_weight, is_non_fungible, item_base_value, item_weight_unit,
};
use super::outbound::{outbound_block, protected_item_ids_in_db, validate_outbound_item};
use super::world_economy::kind_of_class;

/// Market field holding workshop (crafted) classes.
const CRAFTED: &str = "crafted";
/// Market field holding raw classes.
const CLASSES: &str = "classes";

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

/// Checks whether a cultivator of `sect_id` may trade at `place_id` (embargo / war / closed venue check).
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
    if place.extras.get("closed").and_then(Value::as_bool) == Some(true)
        || place.extras.get("destroyed").and_then(Value::as_bool) == Some(true)
        || place
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
    {
        return MarketTradeOutcome::fail("market_closed");
    }
    let mut check_sids: Vec<String> = Vec::with_capacity(3);
    let mut push_sid = |s: &str| {
        if !s.is_empty() && !check_sids.iter().any(|x| x == s) {
            check_sids.push(s.to_owned());
        }
    };
    if let Some(h) = place.holder.as_ref().and_then(Value::as_str) {
        push_sid(h);
    }
    if let Some(ps) = place.sect_id.as_deref() {
        push_sid(ps);
    }
    if let Some((_, msid)) = market_for_place(db, place_id) {
        push_sid(&msid);
    }
    for sid_s in &check_sids {
        let Ok(h_sid) = sid_s.parse::<sim_core::SectId>() else {
            continue;
        };
        let Some(sect) = db.sects.get(h_sid) else {
            continue;
        };
        if sect.status.as_deref() != Some("active") {
            return MarketTradeOutcome::fail("market_closed");
        }
    }
    for sid_s in &check_sids {
        let Ok(h_sid) = sid_s.parse::<sim_core::SectId>() else {
            continue;
        };
        let Some(sect) = db.sects.get(h_sid) else {
            continue;
        };
        if let Some(vis) = visitor_sect
            && !vis.is_empty()
            && vis != sid_s.as_str()
            && super::world_economy_flows::sects_at_war(db, sid_s, vis)
        {
            return MarketTradeOutcome::fail("at_war");
        }
        let open = sect
            .dials
            .as_ref()
            .and_then(|d| d.get("openness"))
            .and_then(Value::as_i64)
            .unwrap_or(2);
        if open <= 0 && visitor_sect != Some(sid_s.as_str()) {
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

/// A resolved purchase: which stock bucket is debited, at what price index and base value.
struct BuyTarget {
    class_id: String,
    bucket: &'static str,
    price_index: f64,
    stock: f64,
    unit_value: f64,
    template_id: String,
}

/// Buys `qty` units of a class (`"herb1"`, `"pill1"`) or a named good (`"ngung_khi_thao"`) from
/// the regional market pool: debits real market stock, transfers stones via `MoneyLedger`, and
/// grants the real item(s) to `buyer_id`.
pub fn bulk_buy(
    db: &mut WorldDb,
    buyer_id: PersonId,
    place_id: &str,
    good_id: &str,
    qty: i64,
    unit_base_value: f64,
) -> MarketTradeOutcome {
    if qty <= 0 {
        return MarketTradeOutcome::fail("invalid_qty");
    }
    if good_id.is_empty() {
        return MarketTradeOutcome::fail("invalid_good");
    }
    let Some((alive, buyer_loc, visitor_sect)) = db.people.get(buyer_id).map(|p| {
        (
            p.alive,
            p.location_id.as_deref().unwrap_or(""),
            p.sect_id.clone(),
        )
    }) else {
        return MarketTradeOutcome::fail("no_player");
    };
    if !alive {
        return MarketTradeOutcome::fail("dead");
    }
    if buyer_loc != place_id {
        return MarketTradeOutcome::fail("wrong_place");
    }
    let access = market_access_check(db, place_id, visitor_sect.as_deref());
    if !access.ok {
        return access;
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return MarketTradeOutcome::fail("no_market");
    };
    let Some(t) = resolve_buy_target(db, &mkey, good_id, unit_base_value) else {
        return MarketTradeOutcome::fail("not_for_sale");
    };
    let traded_value = (qty as f64) * t.unit_value;
    if t.stock + 1e-6 < traded_value {
        return MarketTradeOutcome::fail("out_of_stock");
    }
    // Enforce per-good seasonal pool cap on BOTH named and class-level raw buys (`RC6-03-P3-04`).
    let track_pool_buy = t.bucket == CLASSES && t.template_id != SPIRIT_STONE_ORE;
    if track_pool_buy
        && let Some(m) = db.markets.get(&mkey)
        && let Some(pool_obj) = m
            .fields
            .get(CLASSES)
            .and_then(|c| c.get(&t.class_id))
            .and_then(|cv| cv.get("pool"))
            .and_then(Value::as_object)
        && !pool_obj.is_empty()
    {
        let pool_avail = pool_obj
            .get(&t.template_id)
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let already = m
            .fields
            .get("player")
            .and_then(|p| p.get("bought_g"))
            .and_then(|b| b.get(&t.class_id))
            .and_then(|c| c.get(&t.template_id))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if already + traded_value > pool_avail + 1e-6 {
            return MarketTradeOutcome::fail("pool_exhausted");
        }
    }
    let template = make_bought_item(&mkey, &t);
    let weight = item_weight_unit(&template).saturating_mul(qty);
    // Allow purchasing 0-weight storage rings even while over-encumbered.
    if weight > 0
        && cargo_weight(db, buyer_id).saturating_add(weight) > cargo_capacity(db, buyer_id)
    {
        return MarketTradeOutcome::fail("cargo_full");
    }
    let unit = if t.template_id == SPIRIT_STONE_ORE {
        economy_config().shop.linh_thach_khoang_buy
    } else {
        effective_shop_unit_price(
            db,
            &ShopUnitPriceReq {
                actor_id: Some(buyer_id),
                place_id,
                mkey: &mkey,
                class_id: &t.class_id,
                bucket: t.bucket,
                p_idx: t.price_index,
                unit_value: t.unit_value,
                template_id: &t.template_id,
                buy: true,
            },
        )
    };
    // Match v1 `market.gd:1857`: per-unit ceil prevents sub-1 LT bulk-buy / micro-sell arbitrage.
    let unit_cost = gmath::ceili(unit - 1e-6).max(1);
    let cost = unit_cost.saturating_mul(qty);
    let payer = person_holder(db, buyer_id);
    if db.ledger.balance(&payer) < (cost as f64) {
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
    if track_pool_buy && let Some(m) = db.markets.get_mut(&mkey) {
        let mut root = m
            .fields
            .get("player")
            .filter(|v| v.is_object())
            .cloned()
            .unwrap_or_else(|| serde_json::json!({}));
        if !root["bought_g"][&t.class_id].is_object() {
            if !root["bought_g"].is_object() {
                root["bought_g"] = serde_json::json!({});
            }
            root["bought_g"][&t.class_id] = serde_json::json!({});
        }
        let prev = root["bought_g"][&t.class_id][&t.template_id]
            .as_f64()
            .unwrap_or(0.0);
        root["bought_g"][&t.class_id][&t.template_id] = serde_json::json!(prev + traded_value);
        m.fields.insert("player".to_owned(), root);
    }
    grant_bought_items(db, buyer_id, template, qty);
    record_player_trade(db, &mkey, &t.class_id, traded_value, 0.0, cost as f64);
    record_place_region_trade(db, &mkey, place_id, &t.class_id, traded_value, 0.0);
    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: cost,
        qty,
    }
}

/// Sells `qty` units of an owned item ID (`"i42"`), a named good (`"ngung_khi_thao"`), or a class
/// (`"herb1"`), verifying real ownership, consuming the sold units, honoring
/// `pool_reserve_floor`, and returning the units to market stock.
pub fn bulk_sell(
    db: &mut WorldDb,
    seller_id: PersonId,
    place_id: &str,
    good_id: &str,
    qty: i64,
    unit_base_value: f64,
) -> MarketTradeOutcome {
    if qty <= 0 {
        return MarketTradeOutcome::fail("invalid_qty");
    }
    if good_id.is_empty() {
        return MarketTradeOutcome::fail("invalid_good");
    }
    let Some((alive, seller_loc, visitor_sect)) = db.people.get(seller_id).map(|p| {
        (
            p.alive,
            p.location_id.as_deref().unwrap_or(""),
            p.sect_id.clone(),
        )
    }) else {
        return MarketTradeOutcome::fail("no_player");
    };
    if !alive {
        return MarketTradeOutcome::fail("dead");
    }
    if seller_loc != place_id {
        return MarketTradeOutcome::fail("wrong_place");
    }
    let access = market_access_check(db, place_id, visitor_sect.as_deref());
    if !access.ok {
        return access;
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return MarketTradeOutcome::fail("no_market");
    };
    let lots = match resolve_sell_lots(
        db,
        seller_id,
        place_id,
        good_id,
        qty as f64,
        unit_base_value,
    ) {
        Ok(v) => v,
        Err(reason) => return MarketTradeOutcome::fail(&reason),
    };
    let quote = quote_sell_lots(db, Some(seller_id), place_id, &mkey, &lots);
    let payout = gmath::floori(quote + 1e-6);
    if payout <= 0 {
        return MarketTradeOutcome::fail("below_min_payout");
    }
    let pool_key = MarketKey(msid);
    let pool_holder = Holder::Pool(pool_key.clone());
    let floor = db.ledger.pool_reserve_floor(&pool_key).max(0.0);
    let pool_bal = db.ledger.balance(&pool_holder);
    let seller = person_holder(db, seller_id);
    let is_player_seller =
        matches!(seller, Holder::Player) || db.ledger.player_id() == Some(seller_id);
    // Exact deliverable capacity check with ZERO slack so player floor-boundary transfers never dupe.
    let head = (pool_bal - floor).max(0.0);
    let can_pay = if is_player_seller {
        gmath::floori(head) >= payout
    } else {
        head >= (payout as f64)
    };
    if !can_pay {
        return MarketTradeOutcome::fail("pool_shortfall");
    }
    let moved = match db.ledger.transfer(
        &pool_holder,
        &seller,
        payout as f64,
        &MoneyCause::Moved("market_sell".to_owned()),
    ) {
        Ok(m) if (m - (payout as f64)).abs() <= 1e-6 => m,
        _ => return MarketTradeOutcome::fail("pool_shortfall"),
    };
    // Remove sold units strictly after exact payout succeeds.
    for lot in &lots {
        consume_sold_item(db, seller_id, lot.item_id, lot.take);
        if lot.class_id.is_empty() {
            continue;
        }
        let (bucket, _) = lookup_market_price(db, &mkey, &lot.class_id);
        let value = lot.take * lot.unit_value;
        record_player_trade(db, &mkey, &lot.class_id, 0.0, value, 0.0);
        record_place_region_trade(db, &mkey, place_id, &lot.class_id, 0.0, value);
        if bucket == CLASSES && !lot.template_id.is_empty() && lot.template_id != SPIRIT_STONE_ORE {
            record_sold_good(db, &mkey, &lot.class_id, &lot.template_id, value);
        }
        record_sold_at(db, &mkey, place_id, &lot.class_id, value);
    }
    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: gmath::floori(moved + 1e-6),
        qty,
    }
}

/// True when `good_id` (class, named good, or item ID) can be bought at `place_id`'s market now
/// or sold there by its owner.
#[must_use]
pub fn is_tradeable_good(db: &WorldDb, place_id: &str, good_id: &str) -> bool {
    let Some((mkey, _)) = market_for_place(db, place_id) else {
        return false;
    };
    good_id == SPIRIT_STONE_ORE
        || good_id
            .parse::<ItemId>()
            .is_ok_and(|iid| db.items.get(iid).is_some())
        || resolve_buy_target(db, &mkey, good_id, 0.0).is_some()
        || is_crafted_class(good_id)
        || goods_catalogue().is_some_and(|c| c.good(good_id).is_some())
}

/// Undiscounted price of one unit of `good_id` at `place_id` (`buy`: what a visitor pays, else
/// what the market pays before slippage). `None` when the market does not trade it.
#[must_use]
pub fn market_unit_price(db: &WorldDb, place_id: &str, good_id: &str, buy: bool) -> Option<f64> {
    let (mkey, _) = market_for_place(db, place_id)?;
    let t = resolve_buy_target(db, &mkey, good_id, 0.0)?;
    if t.template_id == SPIRIT_STONE_ORE {
        return Some(if buy {
            economy_config().shop.linh_thach_khoang_buy
        } else {
            economy_config().shop.linh_thach_khoang_sell
        });
    }
    Some(effective_shop_unit_price(
        db,
        &ShopUnitPriceReq {
            actor_id: None,
            place_id,
            mkey: &mkey,
            class_id: &t.class_id,
            bucket: t.bucket,
            p_idx: t.price_index,
            unit_value: t.unit_value,
            template_id: &t.template_id,
            buy,
        },
    ))
}

/// What `seller_id` would be paid for `qty` units of `good_id` at `place_id`, slippage included.
pub fn market_sell_quote(
    db: &WorldDb,
    seller_id: PersonId,
    place_id: &str,
    good_id: &str,
    qty: i64,
) -> Result<i64, String> {
    if qty <= 0 {
        return Err("invalid_qty".to_owned());
    }
    let (mkey, _) = market_for_place(db, place_id).ok_or("no_market")?;
    let lots = resolve_sell_lots(db, seller_id, place_id, good_id, qty as f64, 0.0)?;
    let payout = gmath::floori(quote_sell_lots(db, Some(seller_id), place_id, &mkey, &lots) + 1e-6);
    if payout <= 0 {
        return Err("below_min_payout".to_owned());
    }
    Ok(payout)
}

fn person_holder(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}

fn place_kind(db: &WorldDb, place_id: &str) -> String {
    parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.kind.clone())
        .unwrap_or_else(|| "market".to_owned())
}

/// Base shop spread times settlement margin (Formula G).
fn shop_mult(db: &WorldDb, place_id: &str, bucket: &str, buy: bool) -> f64 {
    let shop = &economy_config().shop;
    let crafted = bucket == CRAFTED;
    let kind = place_kind(db, place_id);
    let (spread, margin, fallback) = match (buy, crafted) {
        (true, true) => (shop.bm_fin, &shop.mg_buy, 1.05),
        (true, false) => (shop.bm_raw, &shop.mg_buy, 1.05),
        (false, true) => (shop.sr_fin, &shop.mg_sell, 0.95),
        (false, false) => (shop.sr_raw, &shop.mg_sell, 0.95),
    };
    spread * margin.get(&kind).copied().unwrap_or(fallback)
}

fn class_entry<'a>(
    db: &'a WorldDb,
    mkey: &str,
    class_id: &str,
) -> Option<(&'static str, &'a serde_json::Map<String, Value>)> {
    let m = db.markets.get(&mkey.to_owned())?;
    let order: [&'static str; 2] = if is_crafted_class(class_id) {
        [CRAFTED, CLASSES]
    } else {
        [CLASSES, CRAFTED]
    };
    order.into_iter().find_map(|bucket| {
        let e = m
            .fields
            .get(&bucket.to_owned())?
            .get(class_id)?
            .as_object()?;
        Some((bucket, e))
    })
}

/// Live retail stock for one market entry in `bucket` (`"classes"` or `"crafted"`),
/// implementing `IC-W19-MARKET-STOCK`.
///
/// Legacy un-normalized v1 fixtures (`stock` present, `supply_last` absent) use carried warehouse
/// `stock`; crafted entries additionally include seasonal workshop output (`out`, or `supply_last`
/// fallback on normalized records).
#[must_use]
pub fn live_entry_stock(bucket: &str, e: &serde_json::Map<String, Value>) -> f64 {
    let is_legacy_v1 = e.contains_key("stock") && !e.contains_key("supply_last");
    let carried = if is_legacy_v1 {
        e.get("stock").and_then(Value::as_f64).unwrap_or(0.0)
    } else {
        e.get("s")
            .or_else(|| e.get("stock"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
    }
    .max(0.0);
    if bucket != CRAFTED {
        return carried;
    }
    let workshop_out = e
        .get("out")
        .and_then(Value::as_f64)
        .or_else(|| {
            (!is_legacy_v1)
                .then(|| e.get("supply_last").and_then(Value::as_f64))
                .flatten()
        })
        .unwrap_or(0.0)
        .max(0.0);
    carried + workshop_out
}

fn resolve_buy_target(
    db: &WorldDb,
    mkey: &str,
    good_id: &str,
    fallback_value: f64,
) -> Option<BuyTarget> {
    if good_id == SPIRIT_STONE_ORE {
        let shop = &economy_config().shop;
        return Some(BuyTarget {
            class_id: String::new(),
            bucket: CLASSES,
            price_index: 1.0,
            stock: f64::INFINITY,
            unit_value: shop.linh_thach_khoang_buy,
            template_id: SPIRIT_STONE_ORE.to_owned(),
        });
    }
    let live_stock_of = |class_id: &str, raw_s: f64| -> f64 {
        let pl = db
            .markets
            .get(&mkey.to_owned())
            .and_then(|m| m.fields.get("player"));
        let p_buy = pl
            .and_then(|p| p.get("buy"))
            .and_then(|b| b.get(class_id))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let p_sell = pl
            .and_then(|p| p.get("sell"))
            .and_then(|s| s.get(class_id))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        (raw_s - p_buy + p_sell).max(0.0)
    };
    let num = |e: &serde_json::Map<String, Value>, k: &str| e.get(k).and_then(Value::as_f64);
    if let Some((bucket, e)) = class_entry(db, mkey, good_id) {
        let good = goods_catalogue().and_then(|c| c.class_good(good_id));
        if let Some(g) = good {
            if goods_catalogue().is_some_and(|c| c.is_breakthrough_main_herb(&g.template_id)) {
                return None;
            }
            if g.item_kind == "artifact" && (g.tier >= 2 || g.grade >= 3) {
                return None;
            }
        }
        let is_artifact_cls = kind_of_class(good_id) == "artifact"
            || e.get("kind").and_then(Value::as_str) == Some("artifact");
        if is_artifact_cls && good.is_none() {
            return None;
        }
        let unit_value = match good
            .map(|g| g.unit_value)
            .or_else(|| {
                (!is_artifact_cls)
                    .then(|| num(e, "v_ref").filter(|&v| v > 0.0))
                    .flatten()
            })
            .or_else(|| {
                (!is_crafted_class(good_id) && fallback_value > 0.0).then_some(fallback_value)
            }) {
            Some(v) => v,
            None if is_crafted_class(good_id) => return None,
            None => 10.0,
        };
        let raw_s = live_entry_stock(bucket, e);
        return Some(BuyTarget {
            class_id: good_id.to_owned(),
            bucket,
            price_index: num(e, "p").unwrap_or(1.0),
            stock: live_stock_of(good_id, raw_s),
            unit_value,
            template_id: good.map_or_else(|| good_id.to_owned(), |g| g.template_id.clone()),
        });
    }
    if goods_catalogue().is_some_and(|c| c.is_breakthrough_main_herb(good_id)) {
        return None;
    }
    let good = goods_catalogue()?.good(good_id)?;
    if goods_catalogue().is_some_and(|c| c.is_breakthrough_main_herb(&good.template_id)) {
        return None;
    }
    if good.item_kind == "artifact" && (good.tier >= 2 || good.grade >= 3) {
        return None;
    }
    let (bucket, e) = class_entry(db, mkey, &good.class_id)?;
    let raw_s = live_entry_stock(bucket, e);
    Some(BuyTarget {
        class_id: good.class_id.clone(),
        bucket,
        price_index: num(e, "p").unwrap_or(1.0),
        stock: live_stock_of(&good.class_id, raw_s),
        unit_value: good.unit_value,
        template_id: good.template_id.clone(),
    })
}

/// One owned stack taking part in a sale.
struct SellLot {
    item_id: ItemId,
    take: f64,
    class_id: String,
    template_id: String,
    unit_value: f64,
    fixed_price: Option<f64>,
    origin_market: Option<String>,
}

fn sell_lot(iid: ItemId, it: &ItemRecord, take: f64, fallback_value: f64) -> SellLot {
    let tpl = item_template(it);
    let cat_val = goods_catalogue()
        .and_then(|c| c.good(tpl))
        .map(|g| g.unit_value);
    let unit_value = item_base_value(it)
        .or(cat_val)
        .filter(|&v| v > 0.0)
        .unwrap_or(fallback_value.max(0.01));
    let fixed_price =
        (tpl == SPIRIT_STONE_ORE).then_some(economy_config().shop.linh_thach_khoang_sell);
    SellLot {
        item_id: iid,
        take,
        class_id: item_class_key(it),
        template_id: tpl.to_owned(),
        unit_value,
        fixed_price,
        origin_market: it.origin_market.clone(),
    }
}

fn resolve_sell_lots(
    db: &WorldDb,
    seller_id: PersonId,
    place_id: &str,
    good_id: &str,
    want_qty: f64,
    fallback_value: f64,
) -> Result<Vec<SellLot>, String> {
    if good_id.is_empty() {
        return Err("invalid_good".to_owned());
    }
    if let Ok(iid) = good_id.parse::<ItemId>() {
        validate_outbound_item(db, seller_id, place_id, iid, true)?;
        let it = db.items.get(iid).ok_or("not_owned")?;
        if is_non_fungible(it) {
            return Err("tier2_use_pavilion".to_owned());
        }
        if it.qty.unwrap_or(1.0).max(0.0) + 1e-6 < want_qty {
            return Err("insufficient_qty".to_owned());
        }
        return Ok(vec![sell_lot(iid, it, want_qty, fallback_value)]);
    }

    let (protected, is_player) = db
        .people
        .get(seller_id)
        .map(|p| (protected_item_ids_in_db(db, p), p.is_player))
        .unwrap_or_default();
    let mut rem = want_qty;
    let mut takes = Vec::new();
    let mut blocked: Option<&'static str> = None;
    for &iid in db.items_by_owner(&seller_id.to_string()) {
        if rem <= 1e-6 {
            break;
        }
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if item_template(it) != good_id && item_class_key(it) != good_id {
            continue;
        }
        if is_non_fungible(it) {
            blocked = blocked.or(Some("tier2_use_pavilion"));
            continue;
        }
        if let Some(reason) = outbound_block(db, it, &protected, place_id, true, is_player) {
            blocked = blocked.or(Some(reason));
            continue;
        }
        let have = it.qty.unwrap_or(1.0).max(0.0);
        if have <= 0.0 {
            continue;
        }
        let take = have.min(rem);
        takes.push(sell_lot(iid, it, take, fallback_value));
        rem -= take;
    }
    if rem > 1e-6 || takes.is_empty() {
        return Err(blocked.unwrap_or("not_owned").to_owned());
    }
    Ok(takes)
}

#[cfg(test)]
#[path = "market_ops_tests.rs"]
mod tests;
