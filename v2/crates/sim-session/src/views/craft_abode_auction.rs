//! Live `AuctionDetailView` builders split from `views/craft_abode.rs` (`<= 780` LOC, `IC-02`).

use serde_json::Value;
use sim_api::{AuctionDetailView, AuctionLotDto, AuctionSessionDto};
use sim_core::{OrdMap, PlaceId};
use sim_data::GameData;
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

use super::super::world::world_market::world_market_shadow::RouteEtaCtx;
use super::super::{is_place_visible, json_f64, json_str, len_u32, place_name};

/// Builds live [`AuctionDetailView`] selecting the default active/announced auction.
#[must_use]
pub fn build_auction_detail(session: &SessionState, db: &WorldDb) -> AuctionDetailView {
    build_auction_detail_for(None, session, db)
}

/// Builds live [`AuctionDetailView`] honoring `requested_auction_id`, live bids, 1-based `lot_id`,
/// joined item metadata, per-player claim box (`claim:<place>:<player>`), and player escrow (`S13-01`).
#[must_use]
pub fn build_auction_detail_for(
    requested_auction_id: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> AuctionDetailView {
    let empty: OrdMap<String, String> = OrdMap::new();
    build_auction_detail_for_watched(requested_auction_id, &empty, session, db)
}

/// Builds live [`AuctionDetailView`] honoring `requested_auction_id`, host `watched_targets`,
/// real `player_entered` gating (`IC-02`, `RC5C-P0-01`), live bids, 1-based `lot_id`,
/// joined item metadata, per-player claim box, and escrow.
#[must_use]
pub fn build_auction_detail_for_watched(
    requested_auction_id: Option<&str>,
    watched_targets: &OrdMap<String, String>,
    session: &SessionState,
    db: &WorldDb,
) -> AuctionDetailView {
    build_auction_detail_for_host(
        requested_auction_id,
        watched_targets,
        session,
        db,
        None,
        session.player_id.is_empty(),
    )
}

/// Host entrypoint for [`AuctionDetailView`] enforcing Mortal FoW on auctions and reusing
/// canonical flight-speed/talisman route ETAs (`RC-W5AR4-02`, `RC-W5AR4-03`).
#[must_use]
pub fn build_auction_detail_for_host(
    requested_auction_id: Option<&str>,
    watched_targets: &OrdMap<String, String>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    is_observer: bool,
) -> AuctionDetailView {
    let player_id = session.player_id.as_str();
    let auc_visible = |place_id: &str| -> bool {
        parse_prefixed_id::<PlaceId>("l", place_id)
            .and_then(|lid| db.places.get(lid))
            .is_none_or(|p| is_place_visible(p, Some(session), db, is_observer))
    };
    let req_id = requested_auction_id
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let selected_id = req_id
        .filter(|rid| {
            db.auctions
                .iter()
                .any(|(_, a)| a.id == *rid && auc_visible(&a.place_id))
        })
        .or_else(|| {
            db.auctions
                .iter()
                .filter(|(_, a)| auc_visible(&a.place_id))
                .find(|(_, a)| matches!(a.status.as_str(), "open" | "live"))
                .or_else(|| {
                    db.auctions
                        .iter()
                        .filter(|(_, a)| auc_visible(&a.place_id))
                        .find(|(_, a)| a.status == "announced")
                })
                .or_else(|| db.auctions.iter().find(|(_, a)| auc_visible(&a.place_id)))
                .map(|(_, a)| a.id.as_str())
        })
        .map(str::to_owned);

    let mut auctions = Vec::new();
    let mut lots = Vec::new();
    let mut reserved_fee_lt = 0.0_f64;
    let mut selected_player_entered = false;
    let mut selected_sealed_screen = false;
    let mut selected_route_eta: Option<f64> = None;
    let mut selected_specialties: Vec<String> = Vec::new();
    let mut selected_live_log: Vec<String> = Vec::new();
    let mut consign_count = 0_u32;
    let mut consign_max_lots = 3_u32;
    let player_rec_opt = player_id
        .parse::<sim_core::PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid));
    let watched_lots_extra = player_rec_opt.and_then(|p| p.extras.get("watched_auction_lots"));
    let player_loc = player_rec_opt
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let player_loc_opt = (!player_loc.is_empty()).then_some(player_loc.as_str());
    let mut eta_ctx = RouteEtaCtx::new(session, db, gd, is_observer);

    for (_, auc) in db.auctions.iter() {
        if !auc_visible(&auc.place_id) {
            continue;
        }
        let is_selected = selected_id.as_deref() == Some(auc.id.as_str());
        let spec_cats: Vec<String> = auc
            .specialty_categories
            .iter()
            .filter_map(|v| {
                v.as_str()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            })
            .collect();
        let live_obj = auc.live_state.as_ref().and_then(Value::as_object);
        let auc_live_log: Vec<String> = live_obj
            .and_then(|m| m.get("log"))
            .and_then(Value::as_array)
            .map(|arr| {
                arr.iter()
                    .filter_map(|entry| {
                        entry.as_str().map(str::to_owned).or_else(|| {
                            entry
                                .get("text")
                                .or_else(|| entry.get("msg"))
                                .and_then(Value::as_str)
                                .map(str::to_owned)
                        })
                    })
                    .collect()
            })
            .unwrap_or_default();
        let live_active_flag = live_obj
            .and_then(|m| m.get("active"))
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let in_entrants = !player_id.is_empty()
            && auc
                .extras
                .get("entrants")
                .and_then(Value::as_array)
                .is_some_and(|arr| arr.iter().any(|e| e.as_str() == Some(player_id)));
        let extras_entered =
            auc.extras.get("player_entered").and_then(Value::as_bool) == Some(true);
        let place_rec =
            parse_prefixed_id::<PlaceId>("l", &auc.place_id).and_then(|lid| db.places.get(lid));
        let gv_meta = place_rec.and_then(sim_world::auctions::grand_venue_for_place);
        let eff_sealed_screen = auc.sealed_screen || gv_meta.as_ref().is_some_and(|(_, _, s)| *s);
        let is_grand_venue = auc.grand_venue_id >= 0 || gv_meta.is_some();
        let route_eta_seasons = eta_ctx.eta_seasons(player_loc_opt, Some(auc.place_id.as_str()));
        let player_entered =
            auc.status == "open" && (live_active_flag || in_entrants || extras_entered);
        if is_selected {
            selected_player_entered = player_entered;
            selected_sealed_screen = eff_sealed_screen;
            selected_route_eta = route_eta_seasons;
            selected_specialties = spec_cats.clone();
            selected_live_log = auc_live_log.clone();
            if let Some(mx) = auc.extras.get("consign_max_lots").and_then(Value::as_u64) {
                consign_max_lots = mx.max(1) as u32;
            }
        }
        let live_lot_idx = live_obj
            .and_then(|m| m.get("lot_idx"))
            .and_then(Value::as_u64)
            .unwrap_or(0) as usize;
        let live_bid = live_obj
            .and_then(|m| m.get("current_bid"))
            .and_then(Value::as_f64);
        let live_leader = live_obj
            .and_then(|m| m.get("leader_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let live_spite = live_obj
            .and_then(|m| m.get("spite_bid"))
            .and_then(Value::as_bool)
            .unwrap_or(false);

        for (idx, lv) in auc.lots.iter().enumerate() {
            let consignor = json_str(Some(lv), "consignor_id");
            let is_mine = !player_id.is_empty() && consignor.as_deref() == Some(player_id);
            let raw_status = json_str(Some(lv), "status").unwrap_or_else(|| "pending".to_owned());
            if is_mine
                && raw_status == "pending"
                && lv
                    .get("escrow_held")
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
            {
                reserved_fee_lt += json_f64(
                    Some(lv),
                    "reserved_listing_fee",
                    json_f64(Some(lv), "listing_fee", 0.0),
                );
            }
            if !is_selected {
                continue;
            }
            if is_mine && !matches!(raw_status.as_str(), "cancelled" | "withdrawn") {
                consign_count = consign_count.saturating_add(1);
            }
            let item_id = json_str(Some(lv), "item_id");
            let linked_item = item_id
                .as_deref()
                .and_then(|s| s.parse::<sim_core::ItemId>().ok())
                .and_then(|iid| db.items.get(iid));
            // Gate `"live"` strictly on `status == "open" && player_entered && idx == current_lot_idx` (`IC-02`).
            let is_live_lot = auc.status == "open"
                && player_entered
                && idx == live_lot_idx
                && raw_status == "pending";
            let lot_id = json_str(Some(lv), "lot_id")
                .or_else(|| json_str(Some(lv), "id"))
                .unwrap_or_else(|| format!("lot_{}", idx + 1));
            let hammer_val = lv
                .get("hammer")
                .and_then(Value::as_f64)
                .filter(|h| *h > 0.0);
            let hammer = hammer_val.unwrap_or(0.0);
            let status = if is_live_lot {
                "live".to_owned()
            } else if raw_status == "pending" && hammer > 0.0 {
                "sold".to_owned()
            } else {
                raw_status
            };
            let lot_star_key = format!("{}:{lot_id}", auc.id);
            let watched = watched_targets.contains_key(&auc.id)
                || watched_targets.contains_key(&lot_id)
                || watched_lots_extra.is_some_and(|val| match val {
                    Value::Array(arr) => arr
                        .iter()
                        .any(|v| v.as_str() == Some(&lot_star_key) || v.as_str() == Some(&lot_id)),
                    Value::Object(map) => map
                        .get(&lot_star_key)
                        .or_else(|| map.get(&lot_id))
                        .and_then(Value::as_bool)
                        .unwrap_or(false),
                    _ => false,
                })
                || lv.get("watched").and_then(Value::as_bool).unwrap_or(false);
            let winner_id = json_str(Some(lv), "winner_id");
            let leader_id = if is_live_lot {
                live_leader
                    .clone()
                    .or_else(|| json_str(Some(lv), "leader_id"))
            } else {
                winner_id
                    .clone()
                    .or_else(|| json_str(Some(lv), "leader_id"))
            };
            let leader_name = leader_id
                .as_deref()
                .and_then(|s| s.parse::<sim_core::PersonId>().ok())
                .and_then(|pid| db.people.get(pid))
                .map(|p| p.name.clone());
            let lot_log: Vec<String> = lv
                .get("log")
                .or_else(|| lv.get("live_log"))
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .filter_map(|e| {
                            e.as_str().map(str::to_owned).or_else(|| {
                                e.get("text").and_then(Value::as_str).map(str::to_owned)
                            })
                        })
                        .collect()
                })
                .unwrap_or_else(|| {
                    if is_live_lot {
                        auc_live_log.clone()
                    } else {
                        Vec::new()
                    }
                });
            let spite_bid = lv
                .get("spite_bid")
                .and_then(Value::as_bool)
                .unwrap_or(is_live_lot && live_spite);
            let fee_eff = lv
                .get("fee_eff")
                .or_else(|| lv.get("fee"))
                .and_then(Value::as_f64);
            let seller_net = lv.get("seller_net").and_then(Value::as_f64);
            let listing_fee = lv
                .get("listing_fee")
                .or_else(|| lv.get("reserved_listing_fee"))
                .and_then(Value::as_f64);
            let delivery = json_str(Some(lv), "delivery");
            let element = json_str(Some(lv), "element").or_else(|| {
                linked_item
                    .and_then(|it| it.element.clone())
                    .filter(|s| !s.is_empty())
            });
            let rarity = lv
                .get("rarity")
                .and_then(Value::as_i64)
                .or_else(|| linked_item.and_then(|it| it.rarity))
                .unwrap_or(0) as i32;
            let grade = lv
                .get("grade")
                .and_then(Value::as_i64)
                .or_else(|| linked_item.and_then(|it| it.grade))
                .unwrap_or(0) as i32;
            lots.push(AuctionLotDto {
                lot_id,
                name: json_str(Some(lv), "name")
                    .or_else(|| {
                        linked_item
                            .and_then(|it| it.name.clone())
                            .filter(|s| !s.is_empty())
                    })
                    .unwrap_or_else(|| format!("Lot #{}", idx + 1)),
                category: json_str(Some(lv), "category")
                    .or_else(|| {
                        linked_item
                            .and_then(|it| it.kind.clone())
                            .filter(|s| !s.is_empty())
                    })
                    .unwrap_or_else(|| "artifact".to_owned()),
                reserve_lt: json_f64(Some(lv), "reserve_lt", json_f64(Some(lv), "reserve", 0.0)),
                current_bid_lt: if is_live_lot {
                    live_bid.unwrap_or_else(|| json_f64(Some(lv), "current_bid", 0.0))
                } else if hammer > 0.0 {
                    hammer
                } else {
                    json_f64(Some(lv), "current_bid", 0.0)
                },
                leader_id,
                leader_name,
                watched,
                is_player_consigned: is_mine,
                item_id,
                status,
                live_log: lot_log,
                spite_bid,
                hammer: hammer_val,
                fee_eff,
                seller_net,
                listing_fee,
                delivery,
                winner_id,
                element,
                rarity,
                grade,
            });
        }
        auctions.push(AuctionSessionDto {
            auction_id: auc.id.clone(),
            place_id: auc.place_id.clone(),
            place_name: if auc.place_name.is_empty() {
                place_name(db, Some(&auc.place_id)).unwrap_or_else(|| auc.place_id.clone())
            } else {
                auc.place_name.clone()
            },
            status: auc.status.clone(),
            year: auc.year as i32,
            season: auc.season.max(0) as u32,
            is_great_seat: auc.is_great_seat,
            open_lots: len_u32(
                auc.lots
                    .iter()
                    .filter(|l| {
                        !matches!(
                            l.get("status").and_then(Value::as_str),
                            Some("sold" | "unsold" | "cancelled")
                        )
                    })
                    .count(),
            ),
            sealed_screen: eff_sealed_screen,
            specialty_categories: spec_cats,
            watched: watched_targets.contains_key(&auc.id),
            route_eta_seasons,
            is_grand_venue: Some(is_grand_venue),
        });
    }

    // RC17-5C-06 (`IC-W17-M3-05`): sort active/open auctions first, then announced, then settled,
    // matching `views/world_market.rs`.
    let auc_status_rank = |st: &str| match st {
        "open" | "live" => 0_u8,
        "announced" => 1_u8,
        _ => 2_u8,
    };
    auctions.sort_by(|a, b| {
        auc_status_rank(&a.status)
            .cmp(&auc_status_rank(&b.status))
            .then_with(|| a.year.cmp(&b.year))
            .then_with(|| a.season.cmp(&b.season))
            .then_with(|| a.auction_id.cmp(&b.auction_id))
    });

    // IC-W16-M3-INT-04 & RC16-5C-09: delegate claim-box eligibility to `actions::economy::is_item_claimable_at`,
    // excluding lost/destroyed items and filtering legacy `claim:<pid>` by `claim_place_id` / `place_id`.
    let (mut claim_box_count, mut claim_box_here_count) = (0_u32, 0_u32);
    let mut claim_places: std::collections::BTreeSet<String> = std::collections::BTreeSet::new();
    if !player_id.is_empty() {
        let exact = format!("claim:{player_id}");
        let suffix = format!(":{player_id}");
        for (_, it) in db.items.iter() {
            if !super::super::is_item_not_lost_or_destroyed(it) {
                continue;
            }
            let Some(ow) = it.owner_id.as_deref() else {
                continue;
            };
            let venue = if ow == exact {
                it.extras
                    .get("claim_place_id")
                    .or_else(|| it.extras.get("place_id"))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            } else if let Some(loc) = ow
                .strip_prefix("claim:")
                .and_then(|rest| rest.strip_suffix(suffix.as_str()))
            {
                Some(loc).filter(|s| !s.is_empty())
            } else {
                continue;
            };
            claim_box_count = claim_box_count.saturating_add(1);
            if crate::actions::economy::is_item_claimable_at(it, player_id, &player_loc) {
                claim_box_here_count = claim_box_here_count.saturating_add(1);
            }
            if let Some(loc) = venue {
                claim_places.insert(loc.to_owned());
            }
        }
    }
    let session_watched = selected_id
        .as_deref()
        .is_some_and(|sid| watched_targets.contains_key(sid));
    let claim_box_place_ids: Vec<String> = claim_places.into_iter().collect();
    let claim_box_place_names: Vec<String> = claim_box_place_ids
        .iter()
        .map(|loc| place_name(db, Some(loc)).unwrap_or_else(|| loc.clone()))
        .collect();
    AuctionDetailView {
        active_auction_id: selected_id,
        auctions,
        lots,
        claim_box_count,
        reserved_fee_lt,
        player_balance: db.ledger.balance(&Holder::Player),
        player_entered: selected_player_entered,
        claim_box_here_count,
        claim_box_place_ids,
        session_watched,
        claim_box_place_names,
        sealed_screen: selected_sealed_screen,
        specialty_categories: selected_specialties,
        live_log: selected_live_log,
        consign_count,
        consign_max_lots,
        route_eta_seasons: selected_route_eta,
    }
}
