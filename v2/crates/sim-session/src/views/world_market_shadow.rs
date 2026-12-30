//! Black-market Shadow Desk resolution & actor-synced Formula G buy-quote helpers extracted from
//! `world_market.rs` (`<= 780` LOC, `RC5C-P0-03`, `IC-03`, `W21b`).

use serde_json::Value;
use sim_api::MarketShadowLotDto;
use sim_api::view_world::MarketClaimBoxItemDto;
use sim_core::{PersonId, PlaceId, gmath};
use sim_data::{DataVal, GameData, MarketRecord};
use sim_state::{WorldDb, parse_prefixed_id};
use sim_world::economy::economy_config;
use sim_world::economy::goods::SPIRIT_STONE_ORE;
use sim_world::economy::market_ops::market_unit_price;
use sim_world::provinces::great_projects::{
    STANDING_INTACT, h_red, max_stages_for_kind, paying_sect, project_kind_def,
};

/// Returns `true` when a market pool entry is never buyable via `market_ops::bulk_buy`
/// (spirit-stone ore currency or breakthrough main herbs; `P1-S1`, `market_ops.rs:627-633`).
pub(super) fn is_unbuyable_pool_good(gid: &str) -> bool {
    if gid == SPIRIT_STONE_ORE {
        return true;
    }
    sim_world::economy::goods::goods_catalogue().is_some_and(|c| {
        c.is_breakthrough_main_herb(gid)
            || c.good(gid)
                .is_some_and(|g| c.is_breakthrough_main_herb(&g.template_id))
    })
}

/// Parameters for actor-synced Formula G buy quoting (`quote_market_buy_unit_lt`).
pub(super) struct MarketBuyQuoteCtx<'a> {
    pub(super) db: &'a WorldDb,
    pub(super) place_id: Option<&'a str>,
    pub(super) market_id: &'a str,
    pub(super) player_pid: Option<PersonId>,
    pub(super) gd: Option<&'a GameData>,
}

/// Computes the exact per-unit buy price in Linh Thach matching `market_ops::bulk_buy` 1:1
/// (Formula G + L1 + scarcity + Presence `mi_luc` + standing + `buy_price_pct` + VIP Broker
/// `thuong_hoi_quan` + `ceili(unit - 1e-6).max(1)`).
pub(super) fn quote_market_buy_unit_lt(
    ctx: &MarketBuyQuoteCtx<'_>,
    bucket: &str,
    good_id: &str,
    fallback_raw: f64,
) -> f64 {
    let raw_unmod = ctx
        .place_id
        .and_then(|pl| market_unit_price(ctx.db, pl, good_id, true))
        .unwrap_or(fallback_raw);
    let unit = if bucket == "crafted"
        && good_id != SPIRIT_STONE_ORE
        && let Some(pid) = ctx.player_pid
        && let Some(pl) = ctx.place_id
    {
        let mult = crafted_actor_buy_mult(ctx.db, pid, pl, ctx.market_id, ctx.gd);
        raw_unmod * mult
    } else {
        raw_unmod
    };
    gmath::ceili(unit - 1e-6).max(1) as f64
}

fn crafted_actor_buy_mult(
    db: &WorldDb,
    pid: PersonId,
    place_id: &str,
    mkey: &str,
    gd: Option<&GameData>,
) -> f64 {
    let sh = &economy_config().shop;
    let Some(p) = db.people.get(pid) else {
        return 1.0;
    };
    let mi_luc = p.thien_phu.as_ref().map_or(50.0, |tp| tp.mi_luc);
    let ch = gmath::clamp_f64((mi_luc - 50.0) * sh.ch_step, -sh.ch_max, sh.ch_max);
    let msid = db
        .markets
        .get(&mkey.to_owned())
        .and_then(|m| m.fields.get("sect_id"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let st = if msid.is_empty() {
        0.0
    } else {
        let key = format!("{msid}:{pid}");
        db.standing
            .get(&key)
            .map_or(0.0, |s| s.standing.clamp(-100.0, 100.0))
    };
    let b_pct = p
        .extras
        .get("buy_price_pct")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let m_buy = if b_pct < 0.0 {
        let x = -b_pct / 100.0;
        1.0 - sh.buy_discount_asym * x / (x + sh.buy_discount_half).max(1e-9)
    } else {
        1.0 + b_pct / 100.0
    };
    let stp = 1.0 - sh.st_buy_step * st;
    let bm_base = vip_broker_bm_eff(db, pid, place_id, gd).unwrap_or(sh.bm_fin);
    let eff = (bm_base * (1.0 - ch) * stp * m_buy).max(sh.bm_fin * sh.f_buy_floor);
    eff / sh.bm_fin.max(1e-9)
}

fn sects_at_war_simple(db: &WorldDb, a: &str, b: &str) -> bool {
    if a.is_empty() || b.is_empty() || a == b {
        return false;
    }
    let rel_war = |s1: &str, s2: &str| {
        s1.parse::<sim_core::SectId>()
            .ok()
            .and_then(|id| db.sects.get(id))
            .and_then(|s| s.relation.as_ref()?.get(s2))
            .and_then(Value::as_str)
            == Some("war")
    };
    rel_war(a, b) || rel_war(b, a)
}

fn vip_broker_bm_eff(
    db: &WorldDb,
    pid: PersonId,
    place_id: &str,
    gd: Option<&GameData>,
) -> Option<f64> {
    let gp = db.great_projects.get(&place_id.to_owned())?;
    let max_stages = gd.map_or(3, |d| max_stages_for_kind(d, &gp.kind));
    if gp.kind != "thuong_hoi_quan" || gp.standing_state != STANDING_INTACT || gp.stage < max_stages
    {
        return None;
    }
    let p = db.people.get(pid)?;
    let is_vip = if let Some(owner_p) = gp.owner_player_id.as_deref().filter(|s| !s.is_empty()) {
        owner_p == p.id
    } else if let Some(h_sid) = paying_sect(db, gp) {
        let holder_s = h_sid.to_string();
        let sect = db.sects.get(h_sid)?;
        let o_dial = sect
            .dials
            .as_ref()
            .and_then(|d| d.get("openness"))
            .and_then(Value::as_i64)
            .unwrap_or(2);
        let st_key = format!("{holder_s}:{pid}");
        let standing = db
            .standing
            .get(&st_key)
            .map_or(0.0, |s| s.standing.clamp(-100.0, 100.0));
        let at_war = p
            .sect_id
            .as_deref()
            .is_some_and(|ps| sects_at_war_simple(db, ps, &holder_s));
        if standing <= -30.0 || at_war {
            false
        } else {
            let lord_id = sect.lord_id.as_deref().unwrap_or("");
            let is_member_or_lord = p.sect_id.as_deref().is_some_and(|ps| {
                !ps.is_empty() && (ps == holder_s || (!lord_id.is_empty() && ps == lord_id))
            });
            let is_patron = gp
                .patron_ids
                .as_ref()
                .or_else(|| gp.extras.get("patron_ids"))
                .and_then(Value::as_object)
                .and_then(|m| m.get(&p.id))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let has_pass = p
                .gp_access_toggles
                .as_ref()
                .or_else(|| p.extras.get("gp_access_toggles"))
                .and_then(Value::as_object)
                .is_some_and(|m| m.contains_key(place_id));
            if is_member_or_lord || is_patron {
                true
            } else if o_dial <= 0 {
                false
            } else {
                standing >= 75.0 || has_pass
            }
        }
    } else {
        true
    };
    if !is_vip {
        return None;
    }
    let perk = gd
        .and_then(|d| project_kind_def(d, &gp.kind))
        .map(|k| &k.perk);
    let perk_num = |k: &str, fb: f64| {
        perk.and_then(|dv| dv.get(k))
            .and_then(DataVal::as_f64)
            .unwrap_or(fb)
    };
    let bm_floor = perk_num("bm_floor", 1.30);
    let bm_base = perk_num("bm_base", economy_config().shop.bm_fin);
    let bm_c = perk_num("bm_c", 0.25);
    let r_eff = (1 + gp.refinement.max(0)) as f64;
    Some(bm_floor + (bm_base - bm_floor) * h_red(r_eff, bm_c))
}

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

/// Collects per-item claim box entries at `claim_place` for `player_id` via `WorldDb` owner index (`T-147`).
pub(super) fn collect_claim_box_items(
    db: &WorldDb,
    player_id: &str,
    claim_place: &str,
) -> Vec<MarketClaimBoxItemDto> {
    if player_id.is_empty() || claim_place.is_empty() {
        return Vec::new();
    }
    let local_bucket = format!("claim:{claim_place}:{player_id}");
    let legacy_bucket = format!("claim:{player_id}");
    let mut matched_ids: Vec<sim_core::ItemId> = db
        .items_by_owner(&local_bucket)
        .iter()
        .chain(db.items_by_owner(&legacy_bucket).iter())
        .copied()
        .collect();
    if matched_ids.len() > 1 {
        matched_ids.sort_by_key(|&iid| db.items.order_slot(iid).unwrap_or(u32::MAX));
        matched_ids.dedup();
    }
    let mut out = Vec::with_capacity(matched_ids.len());
    for iid in matched_ids {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if !crate::actions::economy::is_item_claimable_at(it, player_id, claim_place) {
            continue;
        }
        out.push(MarketClaimBoxItemDto {
            item_id: it.id.clone(),
            name: it.name.clone().unwrap_or_else(|| it.id.clone()),
            kind: it.kind.clone().unwrap_or_else(|| "misc".to_owned()),
            qty: it.qty.unwrap_or(1.0).max(1.0).floor() as u32,
            auction_id: it
                .extras
                .get("auction_id")
                .and_then(Value::as_str)
                .map(str::to_owned),
            place_id: Some(claim_place.to_owned()),
            weight_unit: sim_world::economy::market_eval::item_weight_unit(it) as i32,
        });
    }
    out
}

/// Extracts chronic-shortage good IDs and war-severed trade links count from `mk_rec`.
pub(super) fn extract_market_disruptions(
    mk_rec: Option<&MarketRecord>,
    prices: &[sim_api::MarketPriceDto],
) -> (Vec<String>, u32) {
    let mut shortages = Vec::new();
    if let Some(arr) = mk_rec
        .and_then(|r| {
            r.fields
                .get("chronic_shortages")
                .or_else(|| r.fields.get("chronic_shortage"))
        })
        .and_then(Value::as_array)
    {
        for v in arr {
            if let Some(s) = v.as_str().filter(|s| !s.is_empty()) {
                shortages.push(s.to_owned());
            }
        }
    }
    for p in prices {
        if p.chronic_shortage && !shortages.iter().any(|s| s == &p.good_id) {
            shortages.push(p.good_id.clone());
        }
    }
    let war_links = mk_rec
        .and_then(|r| r.fields.get("war_severed_links"))
        .map(|v| {
            v.as_u64()
                .map(|n| n as u32)
                .or_else(|| v.as_array().map(|a| a.len() as u32))
                .unwrap_or(0)
        })
        .unwrap_or(0);
    (shortages, war_links)
}

/// Counts player's active auction consignments and reads max consignment slots from config.
pub(super) fn count_player_consignments(
    db: &WorldDb,
    player_id: &str,
    gd: Option<&GameData>,
) -> (u32, u32) {
    let max_lots = gd
        .and_then(|d| d.economy.sections.get("auctions"))
        .and_then(|a| a.get("consign_max_lots"))
        .and_then(DataVal::as_i64)
        .unwrap_or(3)
        .max(1) as u32;
    if player_id.is_empty() {
        return (0, max_lots);
    }
    let count = db
        .auctions
        .iter()
        .flat_map(|(_, a)| a.lots.iter())
        .filter(|lv| {
            lv.get("consignor_id").and_then(Value::as_str) == Some(player_id)
                && matches!(
                    lv.get("status")
                        .and_then(Value::as_str)
                        .unwrap_or("pending"),
                    "pending" | "live" | "open"
                )
        })
        .count() as u32;
    (count, max_lots)
}

/// Extracts showcase item metadata `(rarity, element, affixes, granted_arts, set_id)`.
pub(super) fn extract_showcase_item_meta(
    it: &sim_data::ItemRecord,
) -> (
    i32,
    Option<String>,
    Vec<String>,
    Vec<String>,
    Option<String>,
) {
    let rarity = it.rarity.or(it.grade).unwrap_or(0) as i32;
    let element = it.element.clone().filter(|s| !s.is_empty());
    let affixes = match it.affixes.as_ref() {
        Some(Value::Array(arr)) => arr
            .iter()
            .filter_map(|v| {
                v.as_str()
                    .or_else(|| {
                        v.get("stat")
                            .or_else(|| v.get("id"))
                            .and_then(Value::as_str)
                    })
                    .map(str::to_owned)
            })
            .collect(),
        Some(Value::Object(m)) => m.keys().cloned().collect(),
        _ => Vec::new(),
    };
    let granted_arts = match it.arts.as_ref() {
        Some(Value::Array(arr)) => arr
            .iter()
            .filter_map(|v| v.as_str().map(str::to_owned))
            .collect(),
        Some(Value::String(s)) if !s.is_empty() => vec![s.clone()],
        _ => Vec::new(),
    };
    let set_id = it
        .extras
        .get("set_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    (rarity, element, affixes, granted_arts, set_id)
}
