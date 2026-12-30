//! Live regional `MarketView` and Treasure Pavilion Showcase builders extracted from `world.rs`
//! (`R3_N13 P0-5, P1-4`, `R3_N20 P0-3, P1-1`).

#[path = "world_market_shadow.rs"]
mod world_market_shadow;

use serde_json::Value;
use sim_api::{AuctionSummaryDto, MarketPriceDto, MarketShowcaseLotDto, MarketView};
use sim_core::{PlaceId, SectId};
use sim_data::{DataVal, GameData};
use sim_state::{Holder, MarketKey, SessionState, WorldDb, parse_prefixed_id};
use sim_world::economy::market_eval::{cargo_capacity, cargo_weight, showcase_buy_price};
use sim_world::economy::market_ops::live_entry_stock;
use sim_world::economy::pavilion::showcase_owner;
use sim_world::economy::world_economy::market_of_region;

use self::world_market_shadow::{
    MarketBuyQuoteCtx, collect_claim_box_items, count_player_consignments,
    extract_market_disruptions, extract_showcase_item_meta, is_unbuyable_pool_good,
    quote_market_buy_unit_lt, resolve_shadow_desk,
};
use super::super::{
    is_item_not_lost_or_destroyed, len_u32, place_name, resolve_person_id, sect_name,
};

/// Legacy signature delegating to [`build_market_detail_for`] with empty session and no `GameData`.
#[must_use]
pub fn build_market_detail(requested_market_id: Option<&str>, db: &WorldDb) -> MarketView {
    let empty_session = SessionState::default();
    build_market_detail_for(requested_market_id, &empty_session, db, None)
}

/// Builds a live regional [`MarketView`] defaulting to the player's current market town,
/// accepting `l*` place IDs, listing both `classes` and `crafted`, pricing via Formula G
/// `market_unit_price`, and reading Treasure Pavilion `showcase:<place_id>` lots.
#[must_use]
pub fn build_market_detail_for(
    requested_market_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> MarketView {
    build_market_detail_for_locale(requested_market_id, session, db, gd, "en")
}

/// Builds a localized live regional [`MarketView`] (`"en"`, `"vi"`, `"zh_CN"`), honoring
/// canonical `"s"` stock before `"stock"`, per-good pool quantities, and typed `par_key`.
#[must_use]
pub fn build_market_detail_for_locale(
    requested_market_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> MarketView {
    let req_trimmed = requested_market_id.map(str::trim).filter(|s| !s.is_empty());
    let req_place = req_trimmed
        .filter(|s| parse_prefixed_id::<PlaceId>("l", s).is_some())
        .filter(|s| {
            parse_prefixed_id::<PlaceId>("l", s).is_some_and(|id| db.places.get(id).is_some())
        });

    let player_loc = resolve_person_id(None, session, db)
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.location_id.clone())
        .filter(|loc| {
            parse_prefixed_id::<PlaceId>("l", loc)
                .and_then(|id| db.places.get(id))
                .is_some_and(|pl| pl.market == Some(true))
        });

    let market_of_place_id = |place_id: &str| -> Option<String> {
        let lid = parse_prefixed_id::<PlaceId>("l", place_id)?;
        let rid = db.places.get(lid)?.region_id.as_deref()?;
        let mk = market_of_region(db, rid);
        (!mk.is_empty() && db.markets.contains_key(&mk)).then_some(mk)
    };

    let (market_id, preferred_place_id) = if let Some(pl) = req_place {
        let mk = market_of_place_id(pl)
            .or_else(|| default_market_id(db))
            .unwrap_or_else(|| "mk:default".to_owned());
        (mk, Some(pl.to_owned()))
    } else if let Some(req) = req_trimmed.filter(|s| db.markets.contains_key(*s)) {
        (
            req.to_owned(),
            player_loc
                .as_deref()
                .filter(|pl| market_of_place_id(pl).as_deref() == Some(req))
                .map(str::to_owned),
        )
    } else if let Some(pl) = player_loc.clone() {
        let mk = market_of_place_id(&pl)
            .or_else(|| default_market_id(db))
            .unwrap_or_else(|| "mk:default".to_owned());
        (mk, Some(pl))
    } else {
        (
            default_market_id(db).unwrap_or_else(|| "mk:default".to_owned()),
            None,
        )
    };

    let mk_rec = db.markets.get(&market_id);
    let sid_str = mk_rec
        .and_then(|r| r.fields.get("sect_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| market_id.strip_prefix("mk:").map(str::to_owned));
    let hub_place_id = preferred_place_id
        .or_else(|| {
            mk_rec
                .and_then(|r| r.fields.get("hub_place_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        })
        .or_else(|| {
            sid_str
                .as_deref()
                .and_then(|s| s.parse::<SectId>().ok())
                .and_then(|sid| db.sects.get(sid))
                .and_then(|s| s.hq_place_id.clone())
        });

    let player_pid = resolve_person_id(None, session, db);
    let display_name = resolve_market_display_name(
        mk_rec,
        sid_str.as_deref(),
        hub_place_id.as_deref(),
        db,
        locale,
    );
    let quote_ctx = MarketBuyQuoteCtx {
        db,
        place_id: hub_place_id.as_deref(),
        market_id: &market_id,
        player_pid,
        gd,
    };
    let prices = collect_market_prices(mk_rec, &quote_ctx, locale);
    let showcase_lots = collect_showcase_lots(mk_rec, hub_place_id.as_deref(), db, gd, locale);

    // RC16-5C-09: sort auctions by status priority (`open`/`live` -> `announced` -> settled/other)
    // then `fire_season` ascending so active auctions are never buried past index 18.
    let mut auctions: Vec<AuctionSummaryDto> = db
        .auctions
        .iter()
        .map(|(_, a)| AuctionSummaryDto {
            auction_id: a.id.clone(),
            place_id: a.place_id.clone(),
            place_name: a.place_name.clone(),
            status: a.status.clone(),
            fire_season: a.fire_season as i32,
            lot_count: len_u32(a.lots.len()),
            is_great_seat: a.is_great_seat,
        })
        .collect();
    let auc_status_prio = |st: &str| match st {
        "open" | "live" => 0_u8,
        "announced" => 1_u8,
        _ => 2_u8,
    };
    auctions.sort_by(|a, b| {
        auc_status_prio(&a.status)
            .cmp(&auc_status_prio(&b.status))
            .then_with(|| a.fire_season.cmp(&b.fire_season))
            .then_with(|| a.auction_id.cmp(&b.auction_id))
    });

    let is_local_market = player_loc
        .as_deref()
        .is_some_and(|pl| market_of_place_id(pl).as_deref() == Some(market_id.as_str()));
    let player_rec = player_pid.and_then(|pid| db.people.get(pid));
    let active_place_id = hub_place_id
        .as_deref()
        .or_else(|| player_rec.and_then(|p| p.location_id.as_deref()));
    let is_exact_place = player_loc
        .as_deref()
        .is_some_and(|pl| active_place_id == Some(pl));

    let (cargo_wt, cargo_cap) = player_pid.map_or((0.0, 0.0), |pid| {
        (cargo_weight(db, pid) as f64, cargo_capacity(db, pid) as f64)
    });

    let claim_place = active_place_id.unwrap_or("");
    let claim_box_items = player_rec
        .map(|p| collect_claim_box_items(db, &p.id, claim_place))
        .unwrap_or_default();
    let claim_box_count = len_u32(claim_box_items.len());
    let (chronic_shortage, war_severed_links) = extract_market_disruptions(mk_rec, &prices);
    let (consign_count, consign_max_lots) =
        count_player_consignments(db, player_rec.map_or("", |p| p.id.as_str()), gd);

    let (has_shadow_desk, shadow_fence_mult, shadow_lots) =
        resolve_shadow_desk(mk_rec, active_place_id, db, gd);

    let pool_key = MarketKey(
        sid_str
            .as_deref()
            .unwrap_or_else(|| market_id.trim_start_matches("mk:"))
            .to_owned(),
    );
    MarketView {
        name: display_name,
        pool_balance_lt: db.ledger.balance(&Holder::Pool(pool_key.clone())),
        stash_balance_lt: db.ledger.balance(&Holder::Stash(pool_key)),
        market_id,
        prices,
        showcase_lots,
        auctions,
        player_balance_lt: db.ledger.balance(&Holder::Player),
        is_local_market,
        cargo_weight: cargo_wt,
        cargo_capacity: cargo_cap,
        claim_box_count,
        has_shadow_desk,
        shadow_fence_mult,
        shadow_lots,
        is_exact_place,
        claim_box_items,
        chronic_shortage,
        war_severed_links,
        consign_count,
        consign_max_lots,
    }
}

fn default_market_id(db: &WorldDb) -> Option<String> {
    db.markets
        .keys()
        .find(|k| k.as_str() == "mk:s1")
        .cloned()
        .or_else(|| {
            db.markets
                .iter()
                .find(|(k, r)| {
                    k.starts_with("mk:s")
                        && r.fields
                            .get("classes")
                            .and_then(Value::as_object)
                            .is_some_and(|c| !c.is_empty())
                })
                .map(|(k, _)| k.clone())
        })
        .or_else(|| db.markets.keys().find(|k| k.starts_with("mk:")).cloned())
}

fn resolve_market_display_name(
    mk_rec: Option<&sim_data::MarketRecord>,
    sid_str: Option<&str>,
    hub_place_id: Option<&str>,
    db: &WorldDb,
    locale: &str,
) -> String {
    if let Some(explicit) = mk_rec
        .and_then(|r| r.fields.get("name"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty() && !s.starts_with("mk:"))
    {
        return explicit.to_owned();
    }
    let sect_mkt_lbl = if locale.starts_with("vi") {
        "Chợ Tông Môn"
    } else if locale.starts_with("zh") {
        "宗门坊市"
    } else {
        "Sect Market"
    };
    let town_mkt_lbl = if locale.starts_with("vi") {
        "Phường Thị"
    } else if locale.starts_with("zh") {
        "坊市"
    } else {
        "Market"
    };
    let s_name = sect_name(db, sid_str);
    let p_name = place_name(db, hub_place_id);
    match (s_name, p_name) {
        (Some(sn), Some(pn)) if pn != sn => format!("{sn} · {pn}"),
        (Some(sn), _) => format!("{sn} · {sect_mkt_lbl}"),
        (None, Some(pn)) => format!("{pn} · {town_mkt_lbl}"),
        (None, None) => {
            if let Some(rid) = market_region_ids(mk_rec)
                .into_iter()
                .next()
                .and_then(|rs| rs.parse().ok())
                .and_then(|rid| db.regions.get(rid))
            {
                return format!("{} · {town_mkt_lbl}", rid.name);
            }
            if locale.starts_with("vi") {
                "Phường Thị Trung Tâm".to_owned()
            } else if locale.starts_with("zh") {
                "中央坊市".to_owned()
            } else {
                "Central Market".to_owned()
            }
        }
    }
}

fn collect_market_prices(
    mk_rec: Option<&sim_data::MarketRecord>,
    qctx: &MarketBuyQuoteCtx<'_>,
    locale: &str,
) -> Vec<MarketPriceDto> {
    let gd = qctx.gd;
    let mut prices = Vec::new();
    let Some(rec) = mk_rec else {
        return prices;
    };
    let units_from_lt = |avail_lt: f64, base_lt: f64| -> u32 {
        (avail_lt.max(0.0) / base_lt.max(1e-9))
            .floor()
            .min(u32::MAX as f64) as u32
    };
    if let Some(price_map) = rec
        .fields
        .get("prices")
        .or_else(|| rec.fields.get("price_index"))
        .and_then(Value::as_object)
    {
        let stock_map = rec.fields.get("stock").and_then(Value::as_object);
        for (gid, v) in price_map {
            let p_lt = v.as_f64().unwrap_or(1.0);
            let (base_lt, name) = lookup_good_meta(gid, "", gd, locale);
            let stock = stock_map
                .and_then(|s| s.get(gid))
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .max(0.0);
            prices.push(MarketPriceDto {
                good_id: gid.clone(),
                name,
                price_lt: p_lt,
                price_index: p_lt,
                stock,
                max_buy_qty: units_from_lt(stock, base_lt),
                base_value_lt: base_lt,
                chronic_shortage: p_lt >= 1.5 && stock <= 0.0,
            });
        }
        return prices;
    }

    let player_obj = rec.fields.get("player").and_then(Value::as_object);
    let bought_g_map = player_obj
        .and_then(|p| p.get("bought_g"))
        .and_then(Value::as_object);
    let player_buy_map = player_obj
        .and_then(|p| p.get("buy"))
        .and_then(Value::as_object);
    let player_sell_map = player_obj
        .and_then(|p| p.get("sell"))
        .and_then(Value::as_object);

    for bucket in ["classes", "crafted"] {
        let Some(classes) = rec.fields.get(bucket).and_then(Value::as_object) else {
            continue;
        };
        for (cid, cv) in classes {
            let Some(obj) = cv.as_object() else {
                continue;
            };
            let p_idx = obj.get("p").and_then(Value::as_f64).unwrap_or(1.0);
            // RC19-5C-02 (`IC-W19-MARKET-STOCK`): delegate 1:1 to `market_ops::live_entry_stock`.
            let class_stock = live_entry_stock(bucket, obj);
            let p_buy = player_buy_map
                .and_then(|m| m.get(cid))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let p_sell = player_sell_map
                .and_then(|m| m.get(cid))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let live_class_stock = (class_stock - p_buy + p_sell).max(0.0);
            let quote_unit = |gid: &str, base_lt: f64| -> f64 {
                quote_market_buy_unit_lt(qctx, bucket, gid, base_lt * p_idx)
            };
            if let Some(pool) = obj.get("pool").and_then(Value::as_object)
                && !pool.is_empty()
            {
                let class_bought = bought_g_map
                    .and_then(|b| b.get(cid))
                    .and_then(Value::as_object);
                for (gid, qty_val) in pool {
                    let qty = qty_val.as_f64().unwrap_or(0.0);
                    // Emit per-good pool quantity; skip currency ore & breakthrough main herbs (`RC05-P1-52`, `P1-S1`).
                    if qty <= 0.0 || is_unbuyable_pool_good(gid) {
                        continue;
                    }
                    let (base_lt, name) = lookup_good_meta(gid, cid, gd, locale);
                    let stock = qty.max(0.0);
                    let bought_g = class_bought
                        .and_then(|cb| cb.get(gid))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0);
                    let avail_lt = (stock - bought_g).max(0.0).min(live_class_stock);
                    prices.push(MarketPriceDto {
                        good_id: gid.clone(),
                        name,
                        price_lt: quote_unit(gid, base_lt),
                        price_index: p_idx,
                        stock: avail_lt,
                        max_buy_qty: units_from_lt(avail_lt, base_lt),
                        base_value_lt: base_lt,
                        chronic_shortage: p_idx >= 1.5 && avail_lt <= 0.0,
                    });
                }
            } else {
                // RC17-5C-03 + RC18-5C-07 (`IC-W18-M2-01`): align crafted-class `base_value_lt` &
                // `max_buy_qty` with `goods_catalogue().class_good(cid)` and keep bulk artifact
                // shelves strictly Tier-1 common gear (`tier <= 1 && grade <= 2`).
                let cat = sim_world::economy::goods::goods_catalogue();
                let base_lt = if let Some(spec) = cat.and_then(|c| c.class_good(cid)) {
                    if bucket == "crafted"
                        && spec.item_kind == "artifact"
                        && (spec.tier >= 2 || spec.grade >= 3)
                    {
                        continue;
                    }
                    spec.unit_value.max(1.0)
                } else if bucket == "crafted" && cat.is_some() {
                    continue;
                } else {
                    lookup_good_meta(cid, cid, gd, locale).0
                };
                prices.push(MarketPriceDto {
                    good_id: cid.clone(),
                    name: market_class_label(cid, locale),
                    price_lt: quote_unit(cid, base_lt),
                    price_index: p_idx,
                    stock: live_class_stock,
                    max_buy_qty: units_from_lt(live_class_stock, base_lt),
                    base_value_lt: base_lt,
                    chronic_shortage: p_idx >= 1.5 && live_class_stock <= 0.0,
                });
            }
        }
    }
    prices.sort_by(|a, b| a.good_id.cmp(&b.good_id));
    prices
}

/// Extracts sorted region IDs from a `MarketRecord::fields["regions"]` entry, handling both
/// the live-save object shape (`{"r6": {...}, ...}`) and test array shape (`["r13"]`).
fn market_region_ids(mk_rec: Option<&sim_data::MarketRecord>) -> Vec<&str> {
    let Some(val) = mk_rec.and_then(|r| r.fields.get("regions")) else {
        return Vec::new();
    };
    let mut set = std::collections::BTreeSet::new();
    match val {
        Value::Array(arr) => {
            for item in arr {
                if let Some(s) = item.as_str().filter(|s| !s.is_empty()) {
                    set.insert(s);
                }
            }
        }
        Value::Object(map) => {
            for k in map.keys() {
                if !k.is_empty() {
                    set.insert(k.as_str());
                }
            }
        }
        _ => {}
    }
    set.into_iter().collect()
}

fn resolve_showcase_lot_name(
    it: &sim_data::ItemRecord,
    kind: &str,
    gd: Option<&GameData>,
    locale: &str,
) -> String {
    if let Some(n) = it.name.as_deref().filter(|s| !s.is_empty()) {
        return n.to_owned();
    }
    if let Some(data) = gd {
        if let Some(named_k) = it.named.as_deref().filter(|s| !s.is_empty())
            && let Some(ni) = data.named_items.get_by_key(named_k)
        {
            return ni.name.clone();
        }
        if let Some(tid) = it.tech_id.as_deref().filter(|s| !s.is_empty())
            && let Some(cp) = data.items_cong_phap.templates.get_by_key(tid)
        {
            return cp.name.clone();
        }
        if let Some(tpl) = super::item_template_id(it) {
            let (_, resolved) = lookup_good_meta(tpl, kind, Some(data), locale);
            if !resolved.is_empty() {
                return resolved;
            }
        }
    }
    it.tier_name
        .as_deref()
        .filter(|s| !s.is_empty())
        .map(|tn| format!("{tn} · {}", kind_label(kind, locale)))
        .or_else(|| super::item_template_id(it).map(str::to_owned))
        .unwrap_or_else(|| kind_label(kind, locale).to_owned())
}

fn collect_showcase_lots(
    mk_rec: Option<&sim_data::MarketRecord>,
    hub_place_id: Option<&str>,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> Vec<MarketShowcaseLotDto> {
    // (owner key, hosting place id) pairs (`IC-W15-M4-03`).
    let mut owner_keys: Vec<(String, String)> = Vec::new();
    let push_key = |dst: &mut Vec<(String, String)>, place: &str| {
        let k = showcase_owner(place);
        if !dst.iter().any(|(x, _)| x == &k) {
            dst.push((k, place.to_owned()));
        }
    };
    if let Some(hub) = hub_place_id {
        push_key(&mut owner_keys, hub);
    }
    let reg_ids = market_region_ids(mk_rec);
    if !reg_ids.is_empty() {
        // RC15-5C-36: scan `db.places` once against the region set instead of `O(R * P)`.
        let region_set: std::collections::BTreeSet<&str> = reg_ids.into_iter().collect();
        for (_, pl) in db.places.iter() {
            if pl.market == Some(true)
                && pl
                    .region_id
                    .as_deref()
                    .is_some_and(|r| region_set.contains(r))
            {
                push_key(&mut owner_keys, &pl.id);
            }
        }
    }

    let mut seen = std::collections::BTreeSet::<String>::new();
    let mut lots = Vec::new();
    for (owner_key, host_place) in owner_keys {
        let host_name = place_name(db, Some(&host_place));
        for &iid in db.items_by_owner(&owner_key) {
            let Some(it) = db.items.get(iid) else {
                continue;
            };
            if !is_item_not_lost_or_destroyed(it) || !seen.insert(it.id.clone()) {
                continue;
            }
            let kind = it
                .kind
                .clone()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| {
                    if it.par_key.is_some() || it.tech_id.is_some() {
                        "cong_phap".to_owned()
                    } else {
                        "treasure".to_owned()
                    }
                });
            let name = resolve_showcase_lot_name(it, &kind, gd, locale);
            let grade = it.grade.or(it.tier).unwrap_or(1).max(0) as i32;
            let price_lt = showcase_buy_price(it) as f64;
            let (rarity, element, affixes, granted_arts, set_id) = extract_showcase_item_meta(it);
            lots.push(MarketShowcaseLotDto {
                item_id: it.id.clone(),
                name,
                kind,
                grade,
                price_lt,
                place_id: Some(host_place.clone()),
                place_name: host_name.clone(),
                rarity,
                element,
                affixes,
                granted_arts,
                set_id,
            });
            if lots.len() >= 32 {
                break;
            }
        }
        if lots.len() >= 32 {
            break;
        }
    }
    lots.sort_by(|a, b| {
        let a_hub = hub_place_id.is_some_and(|h| a.place_id.as_deref() == Some(h));
        let b_hub = hub_place_id.is_some_and(|h| b.place_id.as_deref() == Some(h));
        b_hub
            .cmp(&a_hub)
            .then_with(|| b.grade.cmp(&a.grade))
            .then_with(|| b.price_lt.total_cmp(&a.price_lt))
            .then_with(|| a.item_id.cmp(&b.item_id))
    });
    lots
}

fn kind_label(kind: &str, locale: &str) -> &'static str {
    if locale.starts_with("vi") {
        match kind {
            "cong_phap" => "Công Pháp",
            "herb" => "Linh Thảo",
            "material" => "Nguyên Liệu",
            "pill" => "Đan Dược",
            "talisman" => "Phù Lục",
            "artifact" => "Pháp Bảo",
            "storage" => "Trữ Vật",
            _ => "Kỳ Vật",
        }
    } else if locale.starts_with("zh") {
        match kind {
            "cong_phap" => "功法",
            "herb" => "灵草",
            "material" => "材料",
            "pill" => "丹药",
            "talisman" => "符箓",
            "artifact" => "法宝",
            "storage" => "储物",
            _ => "奇物",
        }
    } else {
        match kind {
            "cong_phap" => "Technique Manual",
            "herb" => "Spirit Herb",
            "material" => "Material",
            "pill" => "Pill",
            "talisman" => "Talisman",
            "artifact" => "Artifact",
            "storage" => "Storage",
            _ => "Curio",
        }
    }
}

/// Splits a market class identifier into `(base_key, trailing_tier_digits)` safely (`RC505-P3-10`).
fn split_class_tier(cid: &str) -> (&str, &str) {
    let split_at = cid.rfind(|c: char| !c.is_ascii_digit()).map_or(0, |idx| {
        idx + cid[idx..].chars().next().map_or(1, char::len_utf8)
    });
    let (base, digits) = cid.split_at(split_at);
    (base.trim_end_matches('_'), digits)
}

fn market_class_label(cid: &str, locale: &str) -> String {
    let (key, tier) = split_class_tier(cid);
    let base = if locale.starts_with("vi") {
        match key {
            "herb" => "Linh Thảo",
            "ore" => "Linh Khoáng",
            "beast" => "Yêu Tài",
            "special" => "Kỳ Vật",
            "pill" => "Đan Dược",
            "talisman" => "Phù Lục",
            "artifact" => "Pháp Bảo",
            _ => return cid.replace('_', " "),
        }
    } else if locale.starts_with("zh") {
        match key {
            "herb" => "灵草",
            "ore" => "灵矿",
            "beast" => "妖材",
            "special" => "奇物",
            "pill" => "丹药",
            "talisman" => "符箓",
            "artifact" => "法宝",
            _ => return cid.replace('_', " "),
        }
    } else {
        match key {
            "herb" => "Herbs",
            "ore" => "Spirit Ore",
            "beast" => "Beast Parts",
            "special" => "Curios",
            "pill" => "Pills",
            "talisman" => "Talismans",
            "artifact" => "Artifacts",
            _ => return cid.replace('_', " "),
        }
    };
    if tier.is_empty() {
        base.to_owned()
    } else if locale.starts_with("vi") {
        format!("{base} (Bậc {tier})")
    } else if locale.starts_with("zh") {
        format!("{base} ({tier}阶)")
    } else {
        format!("{base} (Tier {tier})")
    }
}

fn market_class_base_value(cid: &str) -> f64 {
    let (key, tier_str) = split_class_tier(cid);
    let tier: f64 = tier_str.parse::<f64>().unwrap_or(1.0).max(1.0);
    let base = match key {
        "herb" => 10.0,
        "ore" => 25.0,
        "beast" => 20.0,
        "special" => 60.0,
        "pill" => 40.0,
        "talisman" => 30.0,
        "artifact" => 120.0,
        _ => 15.0,
    };
    base * tier * tier
}

fn localized_glossary_name(data: &GameData, gid: &str, locale: &str) -> Option<String> {
    let g = data.glossary.get_by_key(gid)?;
    let s = if locale.starts_with("vi") && !g.vi.is_empty() {
        &g.vi
    } else if locale.starts_with("zh") && !g.zh_cn.is_empty() {
        &g.zh_cn
    } else if !g.en.is_empty() {
        &g.en
    } else {
        return None;
    };
    Some(s.clone())
}

pub(crate) fn lookup_good_meta(
    gid: &str,
    cid: &str,
    gd: Option<&GameData>,
    locale: &str,
) -> (f64, String) {
    if let Some(data) = gd {
        let loc =
            |fb: &str| localized_glossary_name(data, gid, locale).unwrap_or_else(|| fb.to_owned());
        if let Some(h) = data.items_herbs.herbs.get_by_key(gid) {
            return (h.base_value.max(1.0), loc(&h.name));
        }
        if let Some(m) = data.items_materials.get_by_key(gid) {
            return (m.base_value.max(1.0), loc(&m.name));
        }
        if let Some(r) = data.items_recipes.recipes.get_by_key(gid) {
            return (r.price.max(1.0), loc(&r.name));
        }
        if let Some(t) = data.crafting_talismans.talismans.get_by_key(gid) {
            let bv = t
                .fields
                .get("base_value")
                .and_then(DataVal::as_f64)
                .unwrap_or(10.0);
            let name = if locale.starts_with("vi") || t.name_en.is_empty() {
                t.name.clone()
            } else {
                loc(&t.name_en)
            };
            return (bv.max(1.0), name);
        }
        if let Some(base) = data
            .items_artifacts
            .bases
            .iter()
            .find(|b| b.get("id").and_then(DataVal::as_str) == Some(gid))
        {
            let bv = base
                .get("base_value")
                .or_else(|| base.get("value"))
                .and_then(DataVal::as_f64)
                .unwrap_or(100.0);
            let fb = base.get("name").and_then(DataVal::as_str).unwrap_or(gid);
            return (bv.max(1.0), loc(fb));
        }
    }
    (
        market_class_base_value(cid),
        market_class_label(gid, locale),
    )
}
