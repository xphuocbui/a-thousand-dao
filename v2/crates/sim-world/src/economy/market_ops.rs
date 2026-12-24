//! Regional bulk market trading operations routing all currency mutations through `MoneyLedger`.
//!
//! Mirrors `src/gameplay/economy/market.gd`.

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId, PlaceId, gmath};
use sim_data::ItemRecord;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use super::economy_config;
use super::world_economy::{kind_of_class, market_of_region};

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
    let holder_sid = place.holder.as_ref().and_then(Value::as_str).unwrap_or("");
    if let Some(sid_str) = visitor_sect
        && !sid_str.is_empty()
        && !holder_sid.is_empty()
        && holder_sid != sid_str
        && let Ok(h_sid) = holder_sid.parse::<sim_core::SectId>()
        && let Some(sect) = db.sects.get(h_sid)
    {
        if sect.status.as_deref() != Some("active") {
            return MarketTradeOutcome::fail("venue_closed");
        }
        let at_war = sect
            .relation
            .as_ref()
            .and_then(|r| r.get(sid_str))
            .and_then(Value::as_str)
            == Some("war");
        if at_war {
            return MarketTradeOutcome::fail("at_war");
        }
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

/// Buys `qty` units of bulk class or market item `good_id` from the regional market pool,
/// debiting market stock, transferring stones via `MoneyLedger`, and granting real item(s)
/// to `buyer_id`'s inventory.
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
    let visitor_sect = db.people.get(buyer_id).and_then(|p| p.sect_id.clone());
    let access = market_access_check(db, place_id, visitor_sect.as_deref());
    if !access.ok {
        return access;
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return MarketTradeOutcome::fail("no_market");
    };
    let (class_id, bucket_key, price_idx, avail_stock, eff_unit_val) =
        match resolve_buy_target(db, &mkey, good_id, unit_base_value) {
            Some(v) => v,
            None => return MarketTradeOutcome::fail("not_for_sale"),
        };
    if avail_stock + 1e-6 < (qty as f64) {
        return MarketTradeOutcome::fail("out_of_stock");
    }
    let cfg = economy_config();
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
    let bm = if bucket_key == "crafted" {
        cfg.shop.bm_fin
    } else {
        cfg.shop.bm_raw
    };
    let cost = gmath::ceili((qty as f64) * eff_unit_val * price_idx * bm * mg).max(1);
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
    // Decrement real market stock.
    adjust_market_stock(db, &mkey, &bucket_key, &class_id, -(qty as f64));
    // Grant purchased item(s) to buyer's inventory (stacking into matching bulk stack when possible).
    grant_bought_items(db, buyer_id, &mkey, &class_id, qty as f64, eff_unit_val);
    record_player_trade(db, &mkey, &class_id, qty as f64, 0.0, cost as f64);
    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: cost,
        qty,
    }
}

/// Sells `qty` units of an owned item ID (`"i42"`) OR owned goods matching class ID (`"herb1"`),
/// verifying real ownership, consuming the sold units, honoring `pool_reserve_floor`, and
/// incrementing market stock.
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
    let visitor_sect = db.people.get(seller_id).and_then(|p| p.sect_id.clone());
    let access = market_access_check(db, place_id, visitor_sect.as_deref());
    if !access.ok {
        return access;
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return MarketTradeOutcome::fail("no_market");
    };
    let (class_id, matches, eff_unit_val) =
        match resolve_sell_matches(db, seller_id, good_id, qty as f64, unit_base_value) {
            Ok(v) => v,
            Err(reason) => return MarketTradeOutcome::fail(reason),
        };
    let (bucket_key, price_idx) = lookup_market_price(db, &mkey, &class_id);
    let cfg = economy_config();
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
    let sr = if bucket_key == "crafted" {
        cfg.shop.sr_fin
    } else {
        cfg.shop.sr_raw
    };
    let payout = gmath::floori((qty as f64) * eff_unit_val * price_idx * sr * mg).max(1);
    let pool_key = MarketKey(msid);
    let pool_holder = Holder::Pool(pool_key.clone());
    let floor = db.ledger.pool_reserve_floor(&pool_key).max(0.0);
    let pool_bal = db.ledger.balance(&pool_holder);
    if pool_bal - floor + 1e-9 < (payout as f64) {
        return MarketTradeOutcome::fail("pool_shortfall");
    }
    let seller = if db.ledger.player_id() == Some(seller_id) {
        Holder::Player
    } else {
        Holder::Npc(seller_id)
    };
    let moved = match db.ledger.transfer_above_floor(
        &pool_holder,
        &seller,
        payout as f64,
        floor,
        &MoneyCause::Moved("market_sell".to_owned()),
    ) {
        Ok(m) if m + 1e-6 >= (payout as f64) => m,
        _ => return MarketTradeOutcome::fail("pool_shortfall"),
    };
    // Remove sold units strictly after payout succeeds.
    consume_sold_items(db, &matches);
    adjust_market_stock(db, &mkey, &bucket_key, &class_id, qty as f64);
    record_player_trade(db, &mkey, &class_id, 0.0, qty as f64, moved);
    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: gmath::floori(moved + 1e-6).max(1),
        qty,
    }
}

fn resolve_buy_target(
    db: &WorldDb,
    mkey: &str,
    good_id: &str,
    unit_base_value: f64,
) -> Option<(String, String, f64, f64, f64)> {
    let m = db.markets.get(&mkey.to_owned())?;
    for bucket in ["classes", "crafted"] {
        if let Some(entry) = m
            .fields
            .get(&bucket.to_owned())
            .and_then(|cs| cs.get(good_id))
            .and_then(Value::as_object)
        {
            let p = entry.get("p").and_then(Value::as_f64).unwrap_or(1.0);
            let s = entry.get("s").and_then(Value::as_f64).unwrap_or(0.0);
            let v = if unit_base_value > 0.0 {
                unit_base_value
            } else {
                entry.get("v_ref").and_then(Value::as_f64).unwrap_or(10.0)
            };
            return Some((good_id.to_owned(), bucket.to_owned(), p, s, v));
        }
    }
    if let Ok(iid) = good_id.parse::<ItemId>()
        && let Some(it) = db.items.get(iid)
    {
        let cls = item_class_key(it);
        let (bucket, p) = lookup_market_price(db, mkey, &cls);
        let s = m
            .fields
            .get(&bucket)
            .and_then(|cs| cs.get(&cls))
            .and_then(|c| c.get("s"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let v = if unit_base_value > 0.0 {
            unit_base_value
        } else {
            it.value.or(it.v_q0).unwrap_or(10.0)
        };
        return Some((cls, bucket, p, s, v));
    }
    None
}

type SellMatches = (String, Vec<(ItemId, f64)>, f64);

fn resolve_sell_matches(
    db: &WorldDb,
    seller_id: PersonId,
    good_id: &str,
    want_qty: f64,
    unit_base_value: f64,
) -> Result<SellMatches, &'static str> {
    let seller_key = seller_id.to_string();
    let equipped: Vec<String> = db
        .people
        .get(seller_id)
        .and_then(|p| p.equipped.as_ref())
        .map(|eq| match eq {
            Value::Array(arr) => arr
                .iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect(),
            Value::Object(map) => map
                .values()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect(),
            _ => Vec::new(),
        })
        .unwrap_or_default();

    // Direct ItemId sale (`"i42"`).
    if let Ok(iid) = good_id.parse::<ItemId>() {
        let Some(it) = db.items.get(iid) else {
            return Err("not_owned");
        };
        if it.owner_id.as_deref() != Some(seller_key.as_str()) {
            return Err("not_owned");
        }
        if !is_sellable_item(it, &equipped) {
            return Err("cannot_sell");
        }
        let have = it.qty.unwrap_or(1.0).max(0.0);
        if have + 1e-6 < want_qty {
            return Err("insufficient_qty");
        }
        let cls = item_class_key(it);
        let eff_v = it
            .value
            .or(it.v_q0)
            .filter(|&v| v > 0.0)
            .unwrap_or(unit_base_value.max(1.0));
        return Ok((cls, vec![(iid, want_qty)], eff_v));
    }

    // Class ID or template ID sale (`"herb1"`, `"artifact1"`, ...).
    let mut rem = want_qty;
    let mut takes = Vec::new();
    let mut val_sum = 0.0;
    let mut qty_taken = 0.0;
    for &iid in db.items_by_owner(&seller_key) {
        if rem <= 1e-6 {
            break;
        }
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if !is_sellable_item(it, &equipped) {
            continue;
        }
        let matches_cls = it.extras.get("market_class").and_then(Value::as_str) == Some(good_id)
            || it.template_id.as_deref() == Some(good_id)
            || item_class_key(it) == good_id;
        if !matches_cls {
            continue;
        }
        let have = it.qty.unwrap_or(1.0).max(0.0);
        if have <= 0.0 {
            continue;
        }
        let take = have.min(rem);
        let unit_v = if unit_base_value > 0.0 {
            unit_base_value
        } else {
            it.value.or(it.v_q0).unwrap_or(10.0).max(1.0)
        };
        takes.push((iid, take));
        val_sum += unit_v * take;
        qty_taken += take;
        rem -= take;
    }
    if rem > 1e-6 || takes.is_empty() {
        return Err("not_owned");
    }
    let avg_v = (val_sum / qty_taken.max(1e-6)).max(1.0);
    Ok((good_id.to_owned(), takes, avg_v))
}

fn is_sellable_item(it: &ItemRecord, equipped: &[String]) -> bool {
    it.bound != Some(true)
        && it.reserved != Some(true)
        && it.consigned != Some(true)
        && it.extras.get("destroyed_year").is_none_or(Value::is_null)
        && !equipped.contains(&it.id)
}

fn item_class_key(it: &ItemRecord) -> String {
    if let Some(mc) = it
        .extras
        .get("market_class")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        return mc.to_owned();
    }
    let kind = it.kind.as_deref().unwrap_or("special");
    let band = it.tier.or(it.rarity).unwrap_or(1).clamp(1, 3);
    format!("{kind}{band}")
}

fn lookup_market_price(db: &WorldDb, mkey: &str, class_id: &str) -> (String, f64) {
    if let Some(m) = db.markets.get(&mkey.to_owned()) {
        for bucket in ["classes", "crafted"] {
            if let Some(p) = m
                .fields
                .get(&bucket.to_owned())
                .and_then(|cs| cs.get(class_id))
                .and_then(|c| c.get("p"))
                .and_then(Value::as_f64)
            {
                return (bucket.to_owned(), p);
            }
        }
    }
    let kind = kind_of_class(class_id);
    let bucket = if matches!(kind, "pill" | "talisman" | "artifact") {
        "crafted"
    } else {
        "classes"
    };
    (bucket.to_owned(), 1.0)
}

fn adjust_market_stock(db: &mut WorldDb, mkey: &str, bucket: &str, class_id: &str, delta: f64) {
    if let Some(m) = db.markets.get_mut(&mkey.to_owned())
        && let Some(c_obj) = m
            .fields
            .get_mut(&bucket.to_owned())
            .and_then(Value::as_object_mut)
            .and_then(|b| b.get_mut(class_id))
            .and_then(Value::as_object_mut)
    {
        let cur = c_obj.get("s").and_then(Value::as_f64).unwrap_or(0.0);
        c_obj.insert("s".to_owned(), json!((cur + delta).max(0.0)));
    }
}

fn grant_bought_items(
    db: &mut WorldDb,
    buyer_id: PersonId,
    mkey: &str,
    class_id: &str,
    qty: f64,
    unit_val: f64,
) {
    let buyer_key = buyer_id.to_string();
    let existing = db.items_by_owner(&buyer_key).iter().copied().find(|&iid| {
        db.items.get(iid).is_some_and(|it| {
            it.bound != Some(true)
                && it.reserved != Some(true)
                && it.consigned != Some(true)
                && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && it.extras.get("market_class").and_then(Value::as_str) == Some(class_id)
        })
    });
    if let Some(iid) = existing
        && let Some(it) = db.items.get_mut(iid)
    {
        it.qty = Some(it.qty.unwrap_or(1.0) + qty);
        return;
    }
    let Some(new_id) = ItemId::from_u32(db.alloc_id("items")) else {
        return;
    };
    let kind = kind_of_class(class_id);
    let band = class_id
        .chars()
        .last()
        .and_then(|c| c.to_digit(10))
        .unwrap_or(1) as i64;
    let mut extras = sim_core::OrdMap::new();
    extras.insert(
        "market_class".to_owned(),
        Value::String(class_id.to_owned()),
    );
    db.upsert_item(
        new_id,
        ItemRecord {
            id: new_id.to_string(),
            owner_id: Some(buyer_key),
            kind: Some(kind.to_owned()),
            template_id: Some(class_id.to_owned()),
            name: Some(class_id.to_owned()),
            tier: Some(band),
            rarity: Some(band),
            value: Some(unit_val),
            v_q0: Some(unit_val),
            qty: Some(qty),
            origin_market: Some(mkey.to_owned()),
            market_bought: Some(true),
            extras,
            ..ItemRecord::default()
        },
    );
}

fn consume_sold_items(db: &mut WorldDb, takes: &[(ItemId, f64)]) {
    for &(iid, take) in takes {
        let remove = if let Some(it) = db.items.get_mut(iid) {
            let left = it.qty.unwrap_or(1.0) - take;
            if left <= 1e-6 {
                true
            } else {
                it.qty = Some(left);
                false
            }
        } else {
            false
        };
        if remove {
            let _ = db.remove_item(iid);
        }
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
        .get("turnover_player")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    m.fields
        .insert("turnover_player".to_owned(), json!(prev_tp + stones));

    let mut pl_obj = m
        .fields
        .get("player")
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
        .get("sect_id")?
        .as_str()?
        .to_owned();
    Some((mkey, msid))
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_core::{OrdMap, RegionId, SectId};
    use sim_data::{MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord};

    #[test]
    fn bulk_trade_kills_sell_nothing_exploit_moves_items_stock_and_enforces_floor() {
        let mut db = WorldDb::new();
        let r1: RegionId = "r1".parse().unwrap_or_else(|_| unreachable!());
        let s1: SectId = "s1".parse().unwrap_or_else(|_| unreachable!());
        let l1 = PlaceId::from_u32(1).unwrap_or_else(|| unreachable!());
        let p1 = PersonId::from_u32(1).unwrap_or_else(|| unreachable!());
        db.regions.insert_with_id(
            r1,
            RegionRecord {
                id: "r1".to_owned(),
                holder: Some(json!("s1")),
                ..RegionRecord::default()
            },
        );
        db.places.insert_with_id(
            l1,
            PlaceRecord {
                id: "l1".to_owned(),
                kind: Some("city".to_owned()),
                region_id: Some("r1".to_owned()),
                holder: Some(json!("s1")),
                market: Some(true),
                ..PlaceRecord::default()
            },
        );
        db.upsert_sect(
            s1,
            SectRecord {
                id: "s1".to_owned(),
                status: Some("active".to_owned()),
                ..SectRecord::default()
            },
        );
        db.upsert_person(
            p1,
            PersonRecord {
                id: "p1".to_owned(),
                alive: true,
                is_player: true,
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        let mut mf = OrdMap::new();
        mf.insert("id".to_owned(), json!("mk:s1"));
        mf.insert("sect_id".to_owned(), json!("s1"));
        mf.insert("regions".to_owned(), json!(["r1"]));
        mf.insert(
            "classes".to_owned(),
            json!({"herb1": {"kind": "herb", "p": 1.0, "s": 10.0}}),
        );
        db.markets.insert(
            "mk:s1".to_owned(),
            MarketRecord {
                id: "mk:s1".to_owned(),
                fields: mf,
            },
        );
        db.ledger.set_player_id_raw(Some(p1));
        db.ledger.seed_balance(&Holder::Player, 500.0);
        db.ledger
            .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 100.0);
        db.ledger
            .set_pool_reserve_floor(MarketKey("s1".to_owned()), 95.0);
        db.next_ids.insert("items".to_owned(), 10);

        // Selling with empty inventory MUST fail.
        let exploit = bulk_sell(&mut db, p1, "l1", "herb1", 5, 10.0);
        assert!(!exploit.ok);
        assert_eq!(exploit.reason, "not_owned");

        // Buying grants real items and reduces stock from 10 -> 6.
        let buy = bulk_buy(&mut db, p1, "l1", "herb1", 4, 10.0);
        assert!(buy.ok);
        assert_eq!(db.items_by_owner("p1").len(), 1);
        let stock_after_buy = db
            .markets
            .get("mk:s1")
            .and_then(|m| m.fields.get("classes"))
            .and_then(|cs| cs.get("herb1"))
            .and_then(|c| c.get("s"))
            .and_then(Value::as_f64);
        assert_eq!(stock_after_buy, Some(6.0));

        // Selling above pool_reserve_floor (95) must fail cleanly and keep items.
        db.ledger
            .set_pool_reserve_floor(MarketKey("s1".to_owned()), 140.0);
        let blocked = bulk_sell(&mut db, p1, "l1", "herb1", 2, 10.0);
        assert!(!blocked.ok);
        assert_eq!(blocked.reason, "pool_shortfall");
        assert_eq!(db.items_by_owner("p1").len(), 1);

        // Lowering floor allows sale by item ID and consumes sold quantity.
        db.ledger
            .set_pool_reserve_floor(MarketKey("s1".to_owned()), 0.0);
        let item_id_str = db.items_by_owner("p1")[0].to_string();
        let sell = bulk_sell(&mut db, p1, "l1", &item_id_str, 4, 10.0);
        assert!(sell.ok);
        assert!(db.items_by_owner("p1").is_empty());
    }
}
