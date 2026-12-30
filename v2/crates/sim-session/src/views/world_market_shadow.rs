//! Black-market Shadow Desk resolution, canonical FoW route ETA context, & actor-synced
//! Formula G buy-quote helpers extracted from `world_market.rs` (`<= 780` LOC, `RC5C-P0-03`,
//! `IC-03`, `W21b`, `RC-W5AR4-02`, `RC-W5AR4-03`).

use std::collections::BTreeMap;

use serde_json::Value;
use sim_api::view_world::MarketClaimBoxItemDto;
use sim_api::{AuctionSummaryDto, MarketShadowLotDto};
use sim_core::{IdKey, OrdMap, PersonId, PlaceId, gmath};
use sim_data::{DataVal, GameData, MarketRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};
use sim_world::economy::goods::SPIRIT_STONE_ORE;
use sim_world::economy::market_ops::market_unit_price_for;

use super::super::super::{is_place_visible, len_u32, place_name, resolve_person_id, sect_name};

/// Canonical FoW-gated, realm-flight-speed & travel-talisman route ETA resolver (`RC-W5AR4-02`).
///
/// Reuses `map_snapshot::build_all_place_tiles`, `filter_visible_place_tiles`,
/// `map_outliner::compute_route_distances`, and `ticker::turn_verbs` flight/talisman params
/// with per-source Dijkstra caching across `AuctionDetail`, `MarketDetail`, and `EconomyDetail`.
pub(crate) struct RouteEtaCtx<'a> {
    db: &'a WorldDb,
    all_tiles: OrdMap<u32, [i32; 2]>,
    visible_tiles: OrdMap<u32, [i32; 2]>,
    speed_ratio: f64,
    eff_sp: f64,
    talisman_boost: Option<(f64, f64)>,
    dists_by_src: BTreeMap<String, BTreeMap<u32, f64>>,
}

impl<'a> RouteEtaCtx<'a> {
    pub(crate) fn new(
        session: &SessionState,
        db: &'a WorldDb,
        gd: Option<&GameData>,
        is_observer: bool,
    ) -> Self {
        let all_tiles = crate::views::map_snapshot::build_all_place_tiles(db, gd);
        let visible_tiles = crate::views::map_snapshot::filter_visible_place_tiles(
            &all_tiles,
            session,
            db,
            is_observer,
        );
        let player_pid = (!is_observer)
            .then(|| resolve_person_id(None, session, db).or_else(|| db.ledger.player_id()))
            .flatten();
        let realm_idx = player_pid
            .and_then(|pid| db.people.get(pid))
            .map_or(0, |p| p.realm_index.max(0) as usize);
        let (road_sp, eff_sp, _, _, _) =
            crate::ticker::turn_verbs::travel_speed_params(gd, realm_idx);
        let speed_ratio = if realm_idx >= 1 {
            (road_sp / eff_sp).clamp(0.05, 1.0)
        } else {
            1.0
        };
        let talisman_boost = player_pid
            .and_then(|pid| crate::ticker::turn_verbs::armed_travel_talisman_boost(db, gd, pid));
        Self {
            db,
            all_tiles,
            visible_tiles,
            speed_ratio,
            eff_sp,
            talisman_boost,
            dists_by_src: BTreeMap::new(),
        }
    }

    pub(crate) fn eta_seasons(
        &mut self,
        from_place: Option<&str>,
        to_place: Option<&str>,
    ) -> Option<f64> {
        let from_str = from_place.map(str::trim).filter(|s| !s.is_empty())?;
        let to_str = to_place.map(str::trim).filter(|s| !s.is_empty())?;
        let tid = parse_prefixed_id::<PlaceId>("l", to_str)?;
        // Strictly refuse fogged/hidden destinations absent from `visible_tiles` (`RC-W5AR4-02`).
        let to_tile = self.visible_tiles.get(&tid.get()).copied()?;
        if from_str == to_str {
            return Some(0.0);
        }
        let dists = self
            .dists_by_src
            .entry(from_str.to_owned())
            .or_insert_with(|| {
                crate::views::map_snapshot::compute_route_distances(
                    self.db,
                    Some(from_str),
                    &self.visible_tiles,
                )
            });
        let raw_opt = dists
            .get(&tid.get())
            .copied()
            .filter(|c| c.is_finite())
            .map(|cost| {
                if self.speed_ratio < 1.0 {
                    cost * self.speed_ratio
                } else {
                    cost
                }
            });
        let mut raw = match raw_opt {
            Some(v) => v,
            None => {
                let fid = parse_prefixed_id::<PlaceId>("l", from_str)?;
                let from_tile = self.all_tiles.get(&fid.get()).copied()?;
                if from_tile == to_tile {
                    return Some(0.0);
                }
                let dx = f64::from(from_tile[0] - to_tile[0]);
                let dy = f64::from(from_tile[1] - to_tile[1]);
                (dx * dx + dy * dy).sqrt() / self.eff_sp.max(10.0)
            }
        };
        if let Some((spd_pct, max_s)) = self.talisman_boost {
            raw = crate::ticker::turn_verbs::compress_travel_talisman(raw, spd_pct, max_s);
        }
        Some(((raw * 10.0).round() / 10.0).max(0.1))
    }
}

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
    pub(super) player_pid: Option<PersonId>,
    pub(super) gd: Option<&'a GameData>,
}

/// Computes the exact per-unit buy price in Linh Thach matching `market_ops::bulk_buy` 1:1
/// across both raw and crafted buckets (`T-042`).
pub(super) fn quote_market_buy_unit_lt(
    ctx: &MarketBuyQuoteCtx<'_>,
    _bucket: &str,
    good_id: &str,
    fallback_raw: f64,
) -> f64 {
    let unit = ctx
        .place_id
        .and_then(|pl| market_unit_price_for(ctx.db, ctx.player_pid, pl, good_id, true))
        .unwrap_or(fallback_raw);
    gmath::ceili(unit - 1e-6).max(1) as f64
}

/// Builds FoW-gated sorted [`AuctionSummaryDto`] rows with live `sealed_screen`, `is_grand_venue`,
/// and canonical route-graph `route_eta_seasons` (`T-041`, `RC-W5AR4-02`, `RC-W5AR4-03`).
pub(super) fn collect_market_auctions(
    session: &SessionState,
    db: &WorldDb,
    is_observer: bool,
    eta_ctx: &mut RouteEtaCtx<'_>,
    player_loc: Option<&str>,
) -> Vec<AuctionSummaryDto> {
    let mut auctions: Vec<AuctionSummaryDto> = db
        .auctions
        .iter()
        .filter_map(|(_, a)| {
            let place_rec =
                parse_prefixed_id::<PlaceId>("l", &a.place_id).and_then(|lid| db.places.get(lid));
            if place_rec.is_some_and(|p| !is_place_visible(p, Some(session), db, is_observer)) {
                return None;
            }
            let gv = place_rec.and_then(sim_world::auctions::grand_venue_for_place);
            let is_grand_venue = a.grand_venue_id >= 0 || gv.is_some();
            let sealed_screen = a.sealed_screen || gv.is_some_and(|(_, _, s)| s);
            let route_eta_seasons = eta_ctx.eta_seasons(player_loc, Some(a.place_id.as_str()));
            Some(AuctionSummaryDto {
                auction_id: a.id.clone(),
                place_id: a.place_id.clone(),
                place_name: a.place_name.clone(),
                status: a.status.clone(),
                fire_season: a.fire_season as i32,
                lot_count: len_u32(a.lots.len()),
                is_great_seat: a.is_great_seat,
                sealed_screen: Some(sealed_screen),
                route_eta_seasons,
                is_grand_venue: Some(is_grand_venue),
            })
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
    auctions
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

pub(super) fn default_market_id(db: &WorldDb) -> Option<String> {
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

pub(super) fn resolve_market_display_name(
    mk_rec: Option<&MarketRecord>,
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

/// Extracts sorted region IDs from a `MarketRecord::fields["regions"]` entry, handling both
/// the live-save object shape (`{"r6": {...}, ...}`) and test array shape (`["r13"]`).
pub(super) fn market_region_ids(mk_rec: Option<&MarketRecord>) -> Vec<&str> {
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
