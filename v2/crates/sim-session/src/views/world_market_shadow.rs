//! Black-market Shadow Desk resolution extracted from `world_market.rs` (`<= 780` LOC, `RC5C-P0-03`, `IC-03`).

use serde_json::Value;
use sim_api::MarketShadowLotDto;
use sim_core::PlaceId;
use sim_data::{DataVal, GameData, MarketRecord};
use sim_state::{WorldDb, parse_prefixed_id};

pub(super) fn resolve_shadow_desk(
    mk_rec: Option<&MarketRecord>,
    active_place_id: Option<&str>,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> (bool, f64, Vec<MarketShadowLotDto>) {
    let bm_sec = gd.and_then(|d| d.economy.sections.get("black_markets"));
    let place_rec = active_place_id
        .and_then(|pl| parse_prefixed_id::<PlaceId>("l", pl))
        .and_then(|lid| db.places.get(lid));
    let place_num = place_rec.and_then(|pl| pl.continent_id).or_else(|| {
        active_place_id.and_then(|s| s.strip_prefix('l').unwrap_or(s).parse::<i64>().ok())
    });
    let matched_hub = bm_sec
        .and_then(|s| s.get("hubs"))
        .and_then(DataVal::as_list)
        .and_then(|hubs| {
            let num = place_num?;
            hubs.iter().find(|h| {
                h.get("place_id")
                    .and_then(DataVal::as_i64)
                    .is_some_and(|hid| hid == num)
            })
        });
    let has_shadow_desk = matched_hub.is_some()
        || place_rec.is_some_and(|pl| {
            pl.kind.as_deref() == Some("black_market")
                || pl.extras.get("black_market_hub").and_then(Value::as_bool) == Some(true)
        })
        || mk_rec
            .and_then(|r| r.fields.get("shadow_desk"))
            .and_then(Value::as_bool)
            == Some(true);

    if !has_shadow_desk {
        return (false, 0.0, Vec::new());
    }

    let default_mult = bm_sec
        .and_then(|s| {
            s.get("fence_mult")
                .or_else(|| s.get("default_fence_buyback_mult"))
        })
        .and_then(DataVal::as_f64)
        .unwrap_or(0.70);
    let shadow_fence_mult = matched_hub
        .and_then(|h| {
            h.get("fence_buyback_mult")
                .or_else(|| h.get("fence_mult"))
                .and_then(DataVal::as_f64)
        })
        .or_else(|| {
            mk_rec
                .and_then(|r| r.fields.get("shadow_fence_mult"))
                .and_then(Value::as_f64)
                .filter(|&v| v > 0.0)
        })
        .unwrap_or(default_mult);
    let default_risk = matched_hub
        .and_then(|h| h.get("scandal_risk").and_then(DataVal::as_f64))
        .or_else(|| {
            bm_sec
                .and_then(|s| s.get("scandal_risk_base"))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(0.15);

    let shadow_lots: Vec<MarketShadowLotDto> = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("shadow_lots"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|lot| {
                    if lot.get("sold").and_then(Value::as_bool) == Some(true) {
                        return None;
                    }
                    let lot_place = lot
                        .get("place_id")
                        .and_then(Value::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty());
                    if let (Some(lp), Some(ap)) = (lot_place, active_place_id)
                        && lp != ap
                    {
                        return None;
                    }
                    let lot_id = lot
                        .get("id")
                        .or_else(|| lot.get("lot_id"))
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())?
                        .to_owned();
                    let item_id = lot
                        .get("item_id")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned);
                    let name = lot
                        .get("name")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .unwrap_or(&lot_id)
                        .to_owned();
                    let kind = lot
                        .get("kind")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .unwrap_or("treasure")
                        .to_owned();
                    let grade = lot
                        .get("grade")
                        .or_else(|| lot.get("tier"))
                        .and_then(Value::as_i64)
                        .unwrap_or(1)
                        .max(0) as i32;
                    let price_lt = lot
                        .get("price")
                        .or_else(|| lot.get("price_lt"))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0);
                    let heat_risk = lot
                        .get("heat_risk")
                        .or_else(|| lot.get("scandal_risk"))
                        .and_then(Value::as_f64)
                        .unwrap_or(default_risk)
                        .clamp(0.0, 1.0);
                    Some(MarketShadowLotDto {
                        lot_id,
                        item_id,
                        name,
                        kind,
                        grade,
                        price_lt,
                        heat_risk,
                    })
                })
                .collect()
        })
        .unwrap_or_default();

    (true, shadow_fence_mult, shadow_lots)
}
