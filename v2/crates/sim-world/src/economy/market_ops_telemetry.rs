//! Player trade telemetry, region trade memory (`m.regions[rid].trades`), and market-place lookup.
//!
//! Extracted from `market_ops_quote.rs` to keep every module well below the 780 LOC cap.

use serde_json::{Value, json};
use sim_core::PlaceId;
use sim_state::{WorldDb, parse_prefixed_id};

use crate::economy::world_economy::market_of_region;

pub(super) fn record_sold_good(
    db: &mut WorldDb,
    mkey: &str,
    class_id: &str,
    template_id: &str,
    value: f64,
) {
    if class_id.is_empty() || template_id.is_empty() || value <= 0.0 {
        return;
    }
    let Some(m) = db.markets.get_mut(&mkey.to_owned()) else {
        return;
    };
    let mut root = m
        .fields
        .get("player")
        .filter(|v| v.is_object())
        .cloned()
        .unwrap_or_else(|| json!({}));
    if !root["sold_g"].is_object() {
        root["sold_g"] = json!({});
    }
    if !root["sold_g"][class_id].is_object() {
        root["sold_g"][class_id] = json!({});
    }
    let prev = root["sold_g"][class_id][template_id]
        .as_f64()
        .unwrap_or(0.0);
    root["sold_g"][class_id][template_id] = json!(prev + value);
    m.fields.insert("player".to_owned(), root);
}

pub(super) fn record_place_region_trade(
    db: &mut WorldDb,
    mkey: &str,
    place_id: &str,
    class_id: &str,
    buy_qty: f64,
    sell_qty: f64,
) {
    if class_id.is_empty() || (buy_qty <= 0.0 && sell_qty <= 0.0) {
        return;
    }
    let Some(region_id) = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.region_id.clone())
    else {
        return;
    };
    record_region_trades_only(db, mkey, &region_id, class_id, buy_qty, sell_qty);
}

fn record_region_trades_only(
    db: &mut WorldDb,
    mkey: &str,
    region_id: &str,
    class_id: &str,
    buy_qty: f64,
    sell_qty: f64,
) {
    let Some(m) = db.markets.get_mut(&mkey.to_owned()) else {
        return;
    };
    if let Some(Value::Array(arr)) = m.fields.get("regions").cloned() {
        let mut obj = serde_json::Map::new();
        for v in arr {
            if let Some(rs) = v.as_str() {
                obj.insert(rs.to_owned(), json!({"acc": 1.0}));
            }
        }
        m.fields.insert("regions".to_owned(), Value::Object(obj));
    }
    let Some(rm) = m
        .fields
        .get_mut("regions")
        .and_then(Value::as_object_mut)
        .and_then(|r| r.get_mut(region_id))
        .and_then(Value::as_object_mut)
    else {
        return;
    };
    if !matches!(rm.get("trades"), Some(Value::Object(_))) {
        rm.insert("trades".to_owned(), json!({}));
    }
    if let Some(trades) = rm.get_mut("trades").and_then(Value::as_object_mut) {
        let entry = trades
            .entry(class_id.to_owned())
            .or_insert_with(|| json!({"buy": 0.0, "sell": 0.0}));
        if !entry.is_object() {
            *entry = json!({"buy": 0.0, "sell": 0.0});
        }
        if let Some(tobj) = entry.as_object_mut() {
            if buy_qty > 0.0 {
                let prev = tobj.get("buy").and_then(Value::as_f64).unwrap_or(0.0);
                tobj.insert("buy".to_owned(), json!(prev + buy_qty));
            }
            if sell_qty > 0.0 {
                let prev = tobj.get("sell").and_then(Value::as_f64).unwrap_or(0.0);
                tobj.insert("sell".to_owned(), json!(prev + sell_qty));
            }
        }
    }
}

/// Records player trade volume for `region_id`, updating both `m.player` and `m.regions[region_id].trades`
/// (`RC6-03-P1-04`, mirroring `world_economy.gd:2924-2950`).
pub fn record_region_player_trade(
    db: &mut WorldDb,
    region_id: &str,
    class_id: &str,
    buy_qty: f64,
    sell_qty: f64,
    stones: f64,
) {
    let mkey = market_of_region(db, region_id);
    if mkey.is_empty() {
        return;
    }
    record_player_trade(db, &mkey, class_id, buy_qty, sell_qty, stones);
    record_region_trades_only(db, &mkey, region_id, class_id, buy_qty, sell_qty);
}

/// Records player buy/sell volume (in base value) and stone turnover on market record `mkey`.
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
    if stones > 0.0 {
        let prev_tp = m
            .fields
            .get("turnover_player")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        m.fields
            .insert("turnover_player".to_owned(), json!(prev_tp + stones));
    }

    let mut pl_obj = m
        .fields
        .get("player")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    if buy_qty > 0.0 && !class_id.is_empty() {
        let mut buy_map = pl_obj
            .get("buy")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let prev = buy_map.get(class_id).and_then(Value::as_f64).unwrap_or(0.0);
        buy_map.insert(class_id.to_owned(), json!(prev + buy_qty));
        pl_obj.insert("buy".to_owned(), Value::Object(buy_map));
    }
    if sell_qty > 0.0 && !class_id.is_empty() {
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
