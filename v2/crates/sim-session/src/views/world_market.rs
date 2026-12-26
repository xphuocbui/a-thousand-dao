//! Live regional `MarketView` and Treasure Pavilion Showcase builders extracted from `world.rs`
//! (`R3_N13 P0-5, P1-4`, `R3_N20 P0-3, P1-1`).

#[path = "world_market_shadow.rs"]
mod world_market_shadow;

use serde_json::Value;
use sim_api::{AuctionSummaryDto, MarketPriceDto, MarketShowcaseLotDto, MarketView};
use sim_core::{OrdMap, PlaceId, SectId};
use sim_data::{DataVal, GameData};
use sim_state::{Holder, MarketKey, SessionState, WorldDb, parse_prefixed_id};
use sim_world::economy::market_eval::{cargo_capacity, cargo_weight, showcase_buy_price};
use sim_world::economy::market_ops::market_unit_price;
use sim_world::economy::pavilion::showcase_owner;
use sim_world::economy::world_economy::market_of_region;

use self::world_market_shadow::resolve_shadow_desk;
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

    let display_name = resolve_market_display_name(
        mk_rec,
        sid_str.as_deref(),
        hub_place_id.as_deref(),
        db,
        locale,
    );
    let prices = collect_market_prices(mk_rec, hub_place_id.as_deref(), db, gd, locale);
    let showcase_lots = collect_showcase_lots(mk_rec, hub_place_id.as_deref(), db, locale);

    let auctions: Vec<AuctionSummaryDto> = db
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

    let is_local_market = player_loc
        .as_deref()
        .is_some_and(|pl| market_of_place_id(pl).as_deref() == Some(market_id.as_str()));
    let player_pid = resolve_person_id(None, session, db);
    let player_rec = player_pid.and_then(|pid| db.people.get(pid));
    let active_place_id = hub_place_id
        .as_deref()
        .or_else(|| player_rec.and_then(|p| p.location_id.as_deref()));

    let (cargo_wt, cargo_cap) = player_pid.map_or((0.0, 0.0), |pid| {
        (cargo_weight(db, pid) as f64, cargo_capacity(db, pid) as f64)
    });

    let claim_box_count = player_rec.map_or(0, |p| {
        let mut seen_claims: OrdMap<String, ()> = OrdMap::new();
        let mut count_owner = |owner_key: &str| {
            for &iid in db.items_by_owner(owner_key) {
                if let Some(it) = db.items.get(iid)
                    && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                {
                    seen_claims.insert(it.id.clone(), ());
                }
            }
        };
        count_owner(&format!("claim:{}", p.id));
        if let Some(pl) = active_place_id {
            count_owner(&format!("claim:{pl}:{}", p.id));
        }
        len_u32(seen_claims.len())
    });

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
            if let Some(rid) = mk_rec
                .and_then(|r| r.fields.get("regions"))
                .and_then(Value::as_array)
                .and_then(|arr| arr.first())
                .and_then(Value::as_str)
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
    price_place_id: Option<&str>,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> Vec<MarketPriceDto> {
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
            });
        }
        return prices;
    }

    let bought_g_map = rec
        .fields
        .get("player")
        .and_then(|p| p.get("bought_g"))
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
            // Read canonical `"s"` BEFORE legacy `"stock"` (`RC05-P1-52`).
            let class_stock = obj
                .get("s")
                .or_else(|| obj.get("stock"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let quote_unit = |gid: &str, base_lt: f64| -> f64 {
                let raw = price_place_id
                    .and_then(|pl| market_unit_price(db, pl, gid, true))
                    .unwrap_or(base_lt * p_idx);
                ((raw) * 100.0).round() / 100.0
            };
            if let Some(pool) = obj.get("pool").and_then(Value::as_object)
                && !pool.is_empty()
            {
                let class_bought = bought_g_map
                    .and_then(|b| b.get(cid))
                    .and_then(Value::as_object);
                for (gid, qty_val) in pool {
                    let qty = qty_val.as_f64().unwrap_or(0.0);
                    // Emit per-good pool quantity instead of inflating to aggregate class stock (`RC05-P1-52`).
                    if qty <= 0.0 || gid == "linh_thach_khoang" {
                        continue;
                    }
                    let (base_lt, name) = lookup_good_meta(gid, cid, gd, locale);
                    let stock = qty.max(0.0);
                    let bought_g = class_bought
                        .and_then(|cb| cb.get(gid))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0);
                    prices.push(MarketPriceDto {
                        good_id: gid.clone(),
                        name,
                        price_lt: quote_unit(gid, base_lt),
                        price_index: p_idx,
                        stock,
                        max_buy_qty: units_from_lt(stock - bought_g, base_lt),
                        base_value_lt: base_lt,
                    });
                }
            } else {
                let (base_lt, _) = lookup_good_meta(cid, cid, gd, locale);
                let stock = class_stock.max(0.0);
                prices.push(MarketPriceDto {
                    good_id: cid.clone(),
                    name: market_class_label(cid, locale),
                    price_lt: quote_unit(cid, base_lt),
                    price_index: p_idx,
                    stock,
                    max_buy_qty: units_from_lt(stock, base_lt),
                    base_value_lt: base_lt,
                });
            }
        }
    }
    prices.sort_by(|a, b| a.good_id.cmp(&b.good_id));
    prices
}

fn collect_showcase_lots(
    mk_rec: Option<&sim_data::MarketRecord>,
    hub_place_id: Option<&str>,
    db: &WorldDb,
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
    if let Some(regions) = mk_rec
        .and_then(|r| r.fields.get("regions"))
        .and_then(Value::as_array)
    {
        // RC15-5C-36: scan `db.places` once against the region set instead of `O(R * P)`.
        let region_set: std::collections::BTreeSet<&str> =
            regions.iter().filter_map(Value::as_str).collect();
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

    let mut seen = Vec::<String>::new();
    let mut lots = Vec::new();
    for (owner_key, host_place) in owner_keys {
        let host_name = place_name(db, Some(&host_place));
        for &iid in db.items_by_owner(&owner_key) {
            let Some(it) = db.items.get(iid) else {
                continue;
            };
            if !is_item_not_lost_or_destroyed(it) {
                continue;
            }
            if seen.iter().any(|k| k == &it.id) {
                continue;
            }
            seen.push(it.id.clone());
            let kind = it
                .kind
                .clone()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| {
                    if it.par_key.is_some() {
                        "cong_phap".to_owned()
                    } else {
                        "treasure".to_owned()
                    }
                });
            let name = it
                .name
                .clone()
                .filter(|s| !s.is_empty())
                .or_else(|| {
                    it.tier_name
                        .as_deref()
                        .filter(|s| !s.is_empty())
                        .map(|tn| format!("{tn} · {}", kind_label(&kind, locale)))
                })
                .or_else(|| super::item_template_id(it).map(str::to_owned))
                .unwrap_or_else(|| kind_label(&kind, locale).to_owned());
            let grade = it.grade.or(it.tier).unwrap_or(1).max(0) as i32;
            let price_lt = showcase_buy_price(it) as f64;
            lots.push(MarketShowcaseLotDto {
                item_id: it.id.clone(),
                name,
                kind,
                grade,
                price_lt,
                place_id: Some(host_place.clone()),
                place_name: host_name.clone(),
            });
            if lots.len() >= 32 {
                return lots;
            }
        }
    }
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

fn lookup_good_meta(gid: &str, cid: &str, gd: Option<&GameData>, locale: &str) -> (f64, String) {
    if let Some(data) = gd {
        if let Some(h) = data.items_herbs.herbs.get_by_key(gid) {
            let name = localized_glossary_name(data, gid, locale).unwrap_or_else(|| h.name.clone());
            return (h.base_value.max(1.0), name);
        }
        if let Some(m) = data.items_materials.get_by_key(gid) {
            let name = localized_glossary_name(data, gid, locale).unwrap_or_else(|| m.name.clone());
            return (m.base_value.max(1.0), name);
        }
        if let Some(r) = data.items_recipes.recipes.get_by_key(gid) {
            let name = localized_glossary_name(data, gid, locale).unwrap_or_else(|| r.name.clone());
            return (r.price.max(1.0), name);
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
                localized_glossary_name(data, gid, locale).unwrap_or_else(|| t.name_en.clone())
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
            let fallback = base
                .get("name")
                .and_then(DataVal::as_str)
                .unwrap_or(gid)
                .to_owned();
            let name = localized_glossary_name(data, gid, locale).unwrap_or(fallback);
            return (bv.max(1.0), name);
        }
    }
    (
        market_class_base_value(cid),
        market_class_label(gid, locale),
    )
}
