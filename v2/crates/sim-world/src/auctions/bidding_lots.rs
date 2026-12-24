//! Lot generation (vault carryover + diverse category weights) and live NPC response stepping
//! for `auctions::bidding`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, gmath};
use sim_data::ItemRecord;
use sim_state::WorldDb;

use crate::economy::{economy_config, v_appraised, vault_owner};

use super::bidding::Finalist;
use super::pool::{bid_step, house_reserve_of};

/// Populates vault carryover lots (up to 2, honoring `returning_lot_reserve_mult`) plus diverse
/// house lots matching `economy.json:auction.house_category_weights`.
pub(super) fn populate_auction_lots(
    db: &mut WorldDb,
    place_id: &str,
    auc_id_str: &str,
    owner_key: &str,
    is_great_seat: bool,
    n_lots: usize,
    local_rng: &mut GodotPcg32,
) -> Vec<Value> {
    let cfg = &economy_config().auction;
    let mut lots = Vec::with_capacity(n_lots);

    // (a) Vault carryover (up to 2; returning unsold lots receive reduced retry reserve).
    let vault_key = vault_owner(place_id);
    let vault_items: Vec<ItemId> = db
        .items_by_owner(&vault_key)
        .iter()
        .copied()
        .take(2.min(n_lots))
        .collect();
    let mut seq = 0usize;
    for vit in vault_items {
        let (v_app, unsold_cnt) = match db.items.get(vit) {
            Some(it) => (
                v_appraised(it),
                it.extras
                    .get("auction_unsold_count")
                    .and_then(Value::as_i64)
                    .unwrap_or(0),
            ),
            None => continue,
        };
        let v_res = if unsold_cnt >= 1 {
            gmath::ceili(cfg.returning_lot_reserve_mult * (v_app.max(1) as f64) - 1e-6).max(1)
        } else {
            house_reserve_of(v_app)
        };
        let item_id_str = vit.to_string();
        if let Some(it) = db.items.get_mut(vit) {
            it.consigned = Some(true);
            it.consignor_id = Some(String::new());
            it.consigned_auction_id = Some(auc_id_str.to_owned());
        }
        let _ = db.set_item_owner(vit, Some(owner_key.to_owned()));
        seq += 1;
        lots.push(json!({
            "lot_id": format!("lot_{seq}"),
            "item_id": item_id_str,
            "consignor_id": "",
            "consignor_sect_id": "",
            "source": "vault_carryover",
            "returning_unsold": unsold_cnt >= 1,
            "unsold_count": unsold_cnt,
            "v_appraised": v_app,
            "reserve": v_res,
            "listing_fee": 0,
            "reserved_listing_fee": 0,
            "escrow_held": false,
            "hammer": 0,
            "winner_id": "",
            "status": "pending",
        }));
    }

    // (b) Diverse house lots following `economy.json:auction.house_category_weights`.
    while seq < n_lots {
        let raw_iid = db.alloc_id("items");
        let Some(iid) = ItemId::from_u32(raw_iid) else {
            break;
        };
        seq += 1;
        let roll = local_rng.next_u32() % 100;
        let (kind, name, tier, grade, rarity, v_base, is_phu_bao, charges, capacity) = if roll < 34
        {
            let t = if is_great_seat && (local_rng.next_u32() % 100) < 35 {
                3
            } else {
                2
            };
            let g = 2 + (local_rng.next_u32() % 2) as i64;
            let v = if t >= 3 { 1200 } else { 420 } + (local_rng.next_u32() % 500) as i64;
            (
                "artifact",
                format!("Spirit Artifact #{seq}"),
                t,
                g,
                t + 1,
                v,
                false,
                None,
                None,
            )
        } else if roll < 55 {
            let r = if is_great_seat && (local_rng.next_u32() % 100) < 40 {
                4
            } else {
                3
            };
            let (cap, v) = if r >= 4 { (2500, 6000) } else { (1000, 1200) };
            (
                "storage",
                format!("Spatial Ring #{seq}"),
                2,
                2,
                r,
                v,
                false,
                None,
                Some(json!(cap)),
            )
        } else if roll < 66 {
            let g = 2 + (local_rng.next_u32() % 2) as i64;
            let v = if g >= 3 { 6000 } else { 1200 };
            (
                "diagram_manual",
                format!("Array Manual #{seq}"),
                g,
                g,
                g + 1,
                v,
                false,
                None,
                None,
            )
        } else if roll < 76 {
            let v = 600 + (local_rng.next_u32() % 900) as i64;
            (
                "talisman",
                format!("Ancient Phu Bao #{seq}"),
                3,
                3,
                4,
                v,
                true,
                Some(3.0),
                None,
            )
        } else if roll < 83 {
            let g = 2 + (local_rng.next_u32() % 2) as i64;
            let v = 500 + (local_rng.next_u32() % 700) as i64;
            (
                "artifact_blueprint",
                format!("Refining Blueprint #{seq}"),
                g,
                g,
                g + 1,
                v,
                false,
                None,
                None,
            )
        } else if roll < 88 {
            (
                "insect_brood",
                format!("Spirit Insect Brood #{seq}"),
                1,
                2,
                3,
                450,
                false,
                None,
                None,
            )
        } else if roll < 93 {
            (
                "talisman_pattern",
                format!("Talisman Pattern #{seq}"),
                2,
                2,
                4,
                850,
                false,
                None,
                None,
            )
        } else if roll < 97 {
            (
                "treasure",
                format!("Heavenly Treasure #{seq}"),
                2,
                2,
                4,
                1000,
                false,
                None,
                None,
            )
        } else {
            (
                "beast_egg",
                format!("Spirit Beast Egg #{seq}"),
                1,
                2,
                3,
                900,
                false,
                None,
                None,
            )
        };
        let v_app = v_base.max(100);
        let item_id_str = iid.to_string();
        db.upsert_item(
            iid,
            ItemRecord {
                id: item_id_str.clone(),
                owner_id: Some(owner_key.to_owned()),
                kind: Some(kind.to_owned()),
                name: Some(name),
                tier: Some(tier),
                grade: Some(grade),
                rarity: Some(rarity),
                value: Some(v_app as f64),
                v_q0: Some(v_app as f64),
                qty: Some(1.0),
                is_phu_bao: is_phu_bao.then_some(true),
                charges,
                capacity,
                ..ItemRecord::default()
            },
        );
        lots.push(json!({
            "lot_id": format!("lot_{seq}"),
            "item_id": item_id_str,
            "consignor_id": "",
            "consignor_sect_id": "",
            "source": "house",
            "v_appraised": v_app,
            "reserve": house_reserve_of(v_app),
            "listing_fee": 0,
            "reserved_listing_fee": 0,
            "escrow_held": false,
            "hammer": 0,
            "winner_id": "",
            "status": "pending",
        }));
    }
    lots
}

/// Steps one deterministic NPC counter-bid response honoring feud spite bid caps.
pub(super) fn step_one_npc_response(
    db: &WorldDb,
    bidders: &mut [Finalist],
    lot: &Value,
    reserve: i64,
    leader_id: &str,
    current_bid: i64,
) -> Option<(String, i64, bool)> {
    let spite_cap = economy_config().auction.feud_spite_bid_cap;
    let v_app = lot
        .get("v_appraised")
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(1);
    let leader_is_player = leader_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.is_player);
    let min_raise = current_bid
        + if leader_id.is_empty() {
            0
        } else {
            bid_step(current_bid)
        };
    let mut best_bid = -1_i64;
    let mut best_id = String::new();
    let mut best_spite = false;
    for b in bidders.iter() {
        if b.npc_id.is_empty() || b.npc_id == leader_id || b.passed {
            continue;
        }
        let eff_limit = if leader_is_player && npc_has_feud_with(db, &b.npc_id, leader_id) {
            let spite_val = gmath::floori((v_app as f64) * spite_cap).max(1);
            b.wtp_eff.max(spite_val.min(b.cash_max.max(0)))
        } else {
            b.wtp_eff
        };
        let proposed = if leader_id.is_empty() {
            if eff_limit >= reserve { reserve } else { -1 }
        } else if eff_limit >= min_raise {
            min_raise
        } else if eff_limit > current_bid {
            eff_limit
        } else {
            -1
        };
        if proposed >= 0
            && (proposed > best_bid
                || (proposed == best_bid && (best_id.is_empty() || b.npc_id < best_id)))
        {
            best_bid = proposed;
            best_id = b.npc_id.clone();
            best_spite = proposed > b.wtp_eff;
        }
    }
    if best_bid < 0 {
        None
    } else {
        Some((best_id, best_bid, best_spite))
    }
}

fn npc_has_feud_with(db: &WorldDb, npc_id: &str, target_id: &str) -> bool {
    let (Ok(np), Ok(_tp)) = (npc_id.parse::<PersonId>(), target_id.parse::<PersonId>()) else {
        return false;
    };
    for &tid in db.ties_by_person(np) {
        if let Some(rec) = db.ties.get(tid)
            && ((rec.a == npc_id && rec.b == target_id) || (rec.b == npc_id && rec.a == target_id))
            && rec
                .feud
                .as_ref()
                .and_then(Value::as_object)
                .is_some_and(|f| f.contains_key(npc_id))
        {
            return true;
        }
    }
    false
}

pub(super) fn read_budgets_from_ls(ls: &serde_json::Map<String, Value>) -> OrdMap<String, i64> {
    let mut out = OrdMap::new();
    if let Some(map) = ls.get("sect_budgets_rem").and_then(Value::as_object) {
        for (k, v) in map {
            if let Some(n) = v.as_i64() {
                out.insert(k.clone(), n);
            }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::super::bidding::{
        auction_bid, auction_enter, auction_proxy_bid, create_announced_auction,
    };
    use super::*;
    use sim_core::{AuctionId, PlaceId, RegionId, SectId};
    use sim_data::{MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord};
    use sim_state::{Holder, MarketKey};

    #[test]
    fn english_counter_bid_proxy_min_raise_and_next_lot_bidders() {
        let mut db = WorldDb::new();
        let r1: RegionId = "r1".parse().unwrap_or_else(|_| unreachable!());
        let s1: SectId = "s1".parse().unwrap_or_else(|_| unreachable!());
        let l1 = PlaceId::from_u32(1).unwrap_or_else(|| unreachable!());
        let p1 = PersonId::from_u32(1).unwrap_or_else(|| unreachable!());
        let p2 = PersonId::from_u32(2).unwrap_or_else(|| unreachable!());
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
        db.upsert_person(
            p2,
            PersonRecord {
                id: "p2".to_owned(),
                alive: true,
                is_player: false,
                realm_index: 2,
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        let mut mf = OrdMap::new();
        mf.insert("id".to_owned(), json!("mk:s1"));
        mf.insert("sect_id".to_owned(), json!("s1"));
        mf.insert("regions".to_owned(), json!(["r1"]));
        db.markets.insert(
            "mk:s1".to_owned(),
            MarketRecord {
                id: "mk:s1".to_owned(),
                fields: mf,
            },
        );
        db.ledger.set_player_id_raw(Some(p1));
        db.ledger.seed_balance(&Holder::Player, 50_000.0);
        db.ledger.seed_balance(&Holder::Npc(p2), 20_000.0);
        db.ledger
            .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 10_000.0);
        db.next_ids.insert("items".to_owned(), 10);
        db.next_ids.insert("auctions".to_owned(), 10);

        let auc_id = create_announced_auction(&mut db, "l1", 10, 14, 4, 11).unwrap_or_default();
        assert!(!auc_id.is_empty());
        let aid: AuctionId =
            sim_state::parse_prefixed_id("c", &auc_id).unwrap_or_else(|| unreachable!());
        let (reserve0, v_app0) = {
            let auc = db.auctions.get_mut(aid);
            assert!(auc.is_some());
            if let Some(a) = auc {
                a.status = "open".to_owned();
                if let Some(obj) = a.lots[0].as_object_mut() {
                    obj.insert("v_appraised".to_owned(), json!(600));
                    obj.insert("reserve".to_owned(), json!(500));
                }
                if a.lots.len() > 1
                    && let Some(obj) = a.lots[1].as_object_mut()
                {
                    obj.insert("consignor_id".to_owned(), json!("p2"));
                }
                (500_i64, 600_i64)
            } else {
                (500_i64, 600_i64)
            }
        };
        let _ = v_app0;

        assert!(auction_enter(&mut db, p1, &auc_id).ok);
        // 1st bid at reserve MUST trigger NPC counter-bid rather than settling immediately!
        let r1_bid = auction_bid(&mut db, p1, &auc_id, reserve0, 14);
        assert!(r1_bid.ok);
        assert!(!r1_bid.lot_settled);
        assert_eq!(r1_bid.leader_id, "p2");
        assert!(r1_bid.current_bid > reserve0);

        // Proxy bid of 20,000 must win by min-raise above p2's WTP cap (~810), NOT 20,000!
        let prx = auction_proxy_bid(&mut db, p1, &auc_id, 20_000, 14);
        assert!(prx.ok);
        assert!(prx.lot_settled);
        assert!(prx.current_bid < 2_000, "paid {}", prx.current_bid);

        // Lot 1 consigned by p2 MUST exclude p2 when `advance_live_lot` recomputes bidders!
        let lot1_bidders = db
            .auctions
            .get(aid)
            .and_then(|a| a.live_state.as_ref())
            .and_then(|ls| ls.get("bidders"))
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        assert!(
            lot1_bidders
                .iter()
                .all(|b| b.get("npc_id").and_then(Value::as_str) != Some("p2"))
        );
    }
}
