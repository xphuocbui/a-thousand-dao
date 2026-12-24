//! *Vạn Bảo Lâu* Treasure Pavilion desk: instant Tier-2 Pawn, Showcase buy, curation, and F16 manual leaks.
//!
//! Mirrors `src/gameplay/economy/market_pavilion.gd`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, fnv1a_64_str};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use super::economy_config;
use super::market_eval::{
    cargo_capacity, cargo_weight, is_non_fungible, is_t2_low_grade_junk, item_weight_unit,
    pawn_offer_raw, showcase_buy_price, split_single_unit,
};
use super::market_ops::{MarketTradeOutcome, market_for_place, record_player_trade};

/// Owner prefix for a settlement's Showcase pedestals.
pub const SHOWCASE_PREFIX: &str = "showcase:";
/// Owner prefix for a settlement's FIFO regional Pavilion vault.
pub const VAULT_PREFIX: &str = "vault:";

/// Returns `"showcase:<place_id>"`.
#[must_use]
pub fn showcase_owner(place_id: &str) -> String {
    format!("{SHOWCASE_PREFIX}{place_id}")
}

/// Returns `"vault:<place_id>"`.
#[must_use]
pub fn vault_owner(place_id: &str) -> String {
    format!("{VAULT_PREFIX}{place_id}")
}

/// Pawns one unit (`qty == 1` split) of `item_id` at the Treasure Pavilion, paying via `MoneyLedger`.
pub fn pawn_item_desk(
    db: &mut WorldDb,
    seller_id: PersonId,
    place_id: &str,
    item_id: ItemId,
    year: i32,
    season: u32,
) -> MarketTradeOutcome {
    let seller_key = seller_id.to_string();
    let (is_owned, is_bound, is_blocked, non_fungible, low_junk, is_phu_bao, sect_owner, item_name) = {
        let Some(it) = db.items.get(item_id) else {
            return fail_outcome("item_not_found");
        };
        (
            it.owner_id.as_deref() == Some(seller_key.as_str()),
            it.bound == Some(true),
            it.reserved == Some(true)
                || it.consigned == Some(true)
                || it
                    .extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null()),
            is_non_fungible(it),
            is_t2_low_grade_junk(it),
            it.is_phu_bao == Some(true),
            it.extras
                .get("sect_owner_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned(),
            it.name.clone().unwrap_or_else(|| it.id.clone()),
        )
    };
    if !is_owned {
        return fail_outcome("not_owned");
    }
    if is_bound || is_blocked {
        return fail_outcome("cannot_pawn");
    }
    if !non_fungible {
        return fail_outcome("not_tier2");
    }
    if low_junk {
        return fail_outcome("t2_low_grade_junk");
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return fail_outcome("no_market");
    };
    let (place_holder, place_kind) = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .map(|p| {
            (
                p.holder
                    .as_ref()
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                p.kind.as_deref().unwrap_or("").to_owned(),
            )
        })
        .unwrap_or_default();
    let is_forbidden_outside =
        !sect_owner.is_empty() && sect_owner != place_holder && sect_owner != msid;

    let cfg = economy_config();
    let offer_base = match db.items.get(item_id) {
        Some(it) => pawn_offer_raw(it, is_forbidden_outside),
        None => return fail_outcome("item_not_found"),
    };
    let offer = if is_phu_bao && offer_base > 0 {
        ((offer_base as f64) * cfg.shop.phu_bao_collector_ratio).floor() as i64
    } else {
        offer_base
    };
    if offer <= 0 {
        return fail_outcome("spent_item");
    }
    let pool_key = MarketKey(msid);
    let pool_holder = Holder::Pool(pool_key.clone());
    let pool_bal = db.ledger.balance(&pool_holder);
    let floor = db.ledger.pool_reserve_floor(&pool_key).max(0.0);
    let cap = (pool_bal * cfg.appraisal.pawn_season_pool_frac).max(0.0);
    let spendable = (pool_bal - floor).max(0.0);
    let payout = (offer as f64).min(cap).min(spendable).floor() as i64;
    if payout <= 0 {
        return fail_outcome("pool_shortfall");
    }

    // Split strictly BEFORE transferring payout so failed splits never leak spirit stones!
    let Some(single_id) = split_single_unit(db, item_id) else {
        return fail_outcome("split_failed");
    };
    let was_split = single_id != item_id;
    let seller_holder = if db.ledger.player_id() == Some(seller_id) {
        Holder::Player
    } else {
        Holder::Npc(seller_id)
    };
    let moved = match db.ledger.transfer_above_floor(
        &pool_holder,
        &seller_holder,
        payout as f64,
        floor,
        &MoneyCause::Moved("pawn".to_owned()),
    ) {
        Ok(m) if m > 0.0 => m.floor() as i64,
        _ => return fail_outcome("pool_shortfall"),
    };
    if !was_split
        && let Some(seller) = db.people.get_mut(seller_id)
        && seller.natal_item_id.as_deref() == Some(single_id.to_string().as_str())
    {
        seller.natal_item_id = None;
    }

    if is_forbidden_outside {
        // Forbidden outside manuals NEVER enter Showcase/Vault: route to black_market/destroyed + leak.
        let _ = db.set_item_owner(single_id, None);
        if let Some(it) = db.items.get_mut(single_id) {
            it.extras
                .insert("destroyed_year".to_owned(), json!(i64::from(year)));
            it.extras.insert(
                "pavilion_source".to_owned(),
                Value::String("black_market".to_owned()),
            );
        }
        arm_manual_leak(
            db,
            &ManualLeakSpec {
                sect_owner_id: &sect_owner,
                seller_id: &seller_key,
                buyer_id: "",
                place_id,
                item_id: &single_id.to_string(),
                item_name: &item_name,
                year,
                season,
                channel: "pawn",
            },
        );
    } else {
        let max_slots = max_showcase_slots(&place_kind);
        let sc_owner = showcase_owner(place_id);
        let sc_count = db.items_by_owner(&sc_owner).len();
        if let Some(it) = db.items.get_mut(single_id) {
            it.extras.insert(
                "pavilion_source".to_owned(),
                Value::String("pawned".to_owned()),
            );
            it.extras
                .insert("pawned_year".to_owned(), json!(i64::from(year)));
            if max_slots > 0 && sc_count < max_slots {
                it.extras
                    .insert("showcase_year".to_owned(), json!(i64::from(year)));
            }
        }
        let dest = if max_slots > 0 && sc_count < max_slots {
            sc_owner
        } else {
            vault_owner(place_id)
        };
        let _ = db.set_item_owner(single_id, Some(dest));
    }
    record_player_trade(db, &mkey, "pawn", 0.0, 1.0, moved as f64);

    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: moved,
        qty: 1,
    }
}

fn max_showcase_slots(place_kind: &str) -> usize {
    match place_kind {
        "great_seat" => 4,
        "city" => 2,
        _ => 0,
    }
}

/// Buys a curated Showcase lot into `buyer_id`'s inventory (100% paid to `pool:<market_sect>`).
pub fn buy_showcase(
    db: &mut WorldDb,
    buyer_id: PersonId,
    place_id: &str,
    item_id: ItemId,
) -> MarketTradeOutcome {
    let sc_owner = showcase_owner(place_id);
    let (valid, price, wt, is_manual) = match db.items.get(item_id) {
        Some(it) if it.owner_id.as_deref() == Some(sc_owner.as_str()) => (
            true,
            showcase_buy_price(it),
            item_weight_unit(it),
            it.kind.as_deref() == Some("cong_phap"),
        ),
        _ => (false, 0, 0, false),
    };
    if !valid {
        return fail_outcome("item_not_in_showcase");
    }
    if cargo_weight(db, buyer_id) + wt > cargo_capacity(db, buyer_id) {
        return fail_outcome("cargo_full");
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return fail_outcome("no_market");
    };
    let buyer_holder = if db.ledger.player_id() == Some(buyer_id) {
        Holder::Player
    } else {
        Holder::Npc(buyer_id)
    };
    if db.ledger.balance(&buyer_holder) + 1e-9 < (price as f64) {
        return fail_outcome("insufficient_stones");
    }
    if db
        .ledger
        .transfer(
            &buyer_holder,
            &Holder::Pool(MarketKey(msid)),
            price as f64,
            &MoneyCause::Moved("showcase_buy".to_owned()),
        )
        .is_err()
    {
        return fail_outcome("ledger_error");
    }
    if let Some(it) = db.items.get_mut(item_id) {
        it.origin_market = Some(mkey.clone());
        if is_manual {
            it.market_bought = Some(true);
        }
    }
    let _ = db.set_item_owner(item_id, Some(buyer_id.to_string()));
    record_player_trade(db, &mkey, "showcase", 1.0, 0.0, price as f64);
    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: price,
        qty: 1,
    }
}

/// Keyed yearly Showcase expiration & pedestal replenishment pass.
pub fn curate_showcase_yearly(db: &mut WorldDb, year: i32, game_seed: &str) -> usize {
    let hold_years = economy_config().appraisal.showcase_hold_years.max(1);
    let cur_y = i64::from(year);
    let mut expired = Vec::new();
    for (id, it) in db.items.iter() {
        let Some(owner) = it.owner_id.as_deref() else {
            continue;
        };
        if !owner.starts_with(SHOWCASE_PREFIX) {
            continue;
        }
        let placed = it
            .extras
            .get("showcase_year")
            .and_then(Value::as_i64)
            .unwrap_or(cur_y);
        if cur_y - placed >= hold_years {
            expired.push(id);
        }
    }
    let count = expired.len();
    for id in expired {
        if let Some(it) = db.items.get_mut(id) {
            it.extras.insert("destroyed_year".to_owned(), json!(cur_y));
        }
        let _ = db.set_item_owner(id, None);
    }

    // Replenish open Showcase pedestals at `city` and `great_seat` markets deterministically.
    let venues: Vec<(String, String)> = db
        .places
        .iter()
        .filter(|(_, p)| {
            p.market == Some(true) && matches!(p.kind.as_deref(), Some("city") | Some("great_seat"))
        })
        .map(|(_, p)| (p.id.clone(), p.kind.clone().unwrap_or_default()))
        .collect();
    for (pid_s, pkind) in venues {
        let max_slots = max_showcase_slots(&pkind);
        let sc_owner = showcase_owner(&pid_s);
        let have = db.items_by_owner(&sc_owner).len();
        if have >= max_slots {
            continue;
        }
        let mut rng = GodotPcg32::from_seed(fnv1a_64_str(&format!(
            "showcase:{game_seed}:{pid_s}:{year}"
        )));
        let want = if pkind == "great_seat" {
            1 + (rng.next_u32() as usize % max_slots)
        } else {
            rng.next_u32() as usize % (max_slots + 1)
        };
        let to_add = want.saturating_sub(have);
        for seq in 0..to_add {
            let Some(new_id) = ItemId::from_u32(db.alloc_id("items")) else {
                break;
            };
            let roll = rng.next_u32() % 100;
            let (kind, name, val, tier, rarity) = if roll < 40 {
                let t = if pkind == "great_seat" && (rng.next_u32() % 100) < 45 {
                    3
                } else {
                    2
                };
                let v = if t >= 3 { 1200.0 } else { 420.0 };
                ("artifact", format!("Curated Relic #{seq}"), v, t, t + 1)
            } else if roll < 55 {
                ("storage", format!("Storage Ring #{seq}"), 1200.0, 2, 3)
            } else if roll < 70 {
                (
                    "diagram_manual",
                    format!("Array Manual #{seq}"),
                    1200.0,
                    2,
                    3,
                )
            } else if roll < 85 {
                (
                    "talisman_pattern",
                    format!("Talisman Pattern #{seq}"),
                    900.0,
                    2,
                    4,
                )
            } else {
                ("beast_egg", format!("Spirit Beast Egg #{seq}"), 800.0, 1, 3)
            };
            let mut extras = OrdMap::new();
            extras.insert("showcase_year".to_owned(), json!(cur_y));
            extras.insert(
                "pavilion_source".to_owned(),
                Value::String("showcase".to_owned()),
            );
            db.upsert_item(
                new_id,
                sim_data::ItemRecord {
                    id: new_id.to_string(),
                    owner_id: Some(sc_owner.clone()),
                    kind: Some(kind.to_owned()),
                    name: Some(name),
                    tier: Some(tier),
                    grade: Some(2),
                    rarity: Some(rarity),
                    value: Some(val),
                    v_q0: Some(val),
                    qty: Some(1.0),
                    extras,
                    ..sim_data::ItemRecord::default()
                },
            );
        }
    }
    count
}

/// Parameters describing an F16 outside-territory forbidden manual leak event.
#[derive(Debug, Clone, Copy)]
pub struct ManualLeakSpec<'a> {
    pub sect_owner_id: &'a str,
    pub seller_id: &'a str,
    pub buyer_id: &'a str,
    pub place_id: &'a str,
    pub item_id: &'a str,
    pub item_name: &'a str,
    pub year: i32,
    pub season: u32,
    pub channel: &'a str,
}

/// Arms an F16 outside-territory forbidden manual leak record inside `db.world.extras["w_manual_leaks"]`.
pub fn arm_manual_leak(db: &mut WorldDb, spec: &ManualLeakSpec<'_>) {
    let abs_s = i64::from(spec.year) * 4 + i64::from(spec.season);
    let trail = economy_config().manual_leak.trail_seasons;
    let entry = json!({
        "sect_owner_id": spec.sect_owner_id,
        "seller_id": spec.seller_id,
        "buyer_id": spec.buyer_id,
        "place_id": spec.place_id,
        "item_id": spec.item_id,
        "item_name": spec.item_name,
        "armed_season": abs_s,
        "expires_season": abs_s + trail,
        "channel": spec.channel,
        "discovered": false,
    });
    let key = "w_manual_leaks".to_owned();
    if db.world.extras.get(&key).is_none() {
        db.world.extras.insert(key.clone(), OrdMap::new());
    }
    if let Some(rec) = db.world.extras.get_mut(&key) {
        rec.insert("id".to_owned(), Value::String(key));
        match rec.get_mut("leaks") {
            Some(Value::Array(arr)) => arr.push(entry),
            _ => {
                rec.insert("leaks".to_owned(), Value::Array(vec![entry]));
            }
        }
    }
}

/// Rolls F16 discovery checks for active manual leaks (honoring `military_step` & distance to HQ),
/// applying `-40` sect standing on discovery and expiring old trails.
pub fn tick_manual_leaks(db: &mut WorldDb, abs_season: i64, game_seed: &str) -> usize {
    let cfg = &economy_config().manual_leak;
    let raw_leaks: Vec<Value> = db
        .world
        .extras
        .get("w_manual_leaks")
        .and_then(|r| r.get("leaks"))
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if raw_leaks.is_empty() {
        return 0;
    }
    let mut kept = Vec::with_capacity(raw_leaks.len());
    let mut penalties: Vec<(sim_core::SectId, PersonId)> = Vec::new();
    let mut discovered = 0usize;
    for mut entry in raw_leaks {
        let exp = entry
            .get("expires_season")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        if abs_season > exp
            || entry
                .get("discovered")
                .and_then(Value::as_bool)
                .unwrap_or(false)
        {
            continue;
        }
        let item_id = entry
            .get("item_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let sect_s = entry
            .get("sect_owner_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let place_s = entry
            .get("place_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let seller_s = entry
            .get("seller_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let (mil_lv, hq_tile) = sect_s
            .parse::<sim_core::SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .map(|s| {
                let m = s
                    .levels
                    .as_ref()
                    .and_then(|l| l.get("military"))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                let tile = s
                    .hq_place_id
                    .as_deref()
                    .and_then(|hp| parse_prefixed_id::<PlaceId>("l", hp))
                    .and_then(|pl| db.places.get(pl))
                    .and_then(|p| p.tile.as_ref())
                    .and_then(Value::as_array)
                    .and_then(|a| Some((a.first()?.as_f64()?, a.get(1)?.as_f64()?)));
                (m, tile)
            })
            .unwrap_or((0.0, None));
        let pl_tile = parse_prefixed_id::<PlaceId>("l", &place_s)
            .and_then(|pl| db.places.get(pl))
            .and_then(|p| p.tile.as_ref())
            .and_then(Value::as_array)
            .and_then(|a| Some((a.first()?.as_f64()?, a.get(1)?.as_f64()?)));
        let dist_factor = match (hq_tile, pl_tile) {
            (Some((x1, y1)), Some((x2, y2))) => {
                let dist = f64::hypot(x1 - x2, y1 - y2);
                (1.0 - dist / cfg.d_reach.max(1.0)).max(cfg.min_dist_factor)
            }
            _ => cfg.min_dist_factor.max(0.5),
        };
        let p = (cfg.p0 * (1.0 + cfg.military_step * mil_lv) * dist_factor).clamp(0.0, 1.0);
        let mut rng = GodotPcg32::from_seed(fnv1a_64_str(&format!(
            "leak:{game_seed}:{item_id}:{abs_season}"
        )));
        if (rng.randf() as f64) < p {
            if let Some(obj) = entry.as_object_mut() {
                obj.insert("discovered".to_owned(), Value::Bool(true));
            }
            if let (Ok(sid), Ok(pid)) = (
                sect_s.parse::<sim_core::SectId>(),
                seller_s.parse::<PersonId>(),
            ) {
                penalties.push((sid, pid));
            }
            discovered += 1;
        } else {
            kept.push(entry);
        }
    }
    if let Some(rec) = db.world.extras.get_mut("w_manual_leaks") {
        rec.insert("leaks".to_owned(), Value::Array(kept));
    }
    for (sid, pid) in penalties {
        let _ = crate::sects::members::change_standing(db, sid, pid, -40.0, 0.0);
    }
    discovered
}

fn fail_outcome(reason: &str) -> MarketTradeOutcome {
    MarketTradeOutcome {
        ok: false,
        reason: reason.to_owned(),
        total_stones: 0,
        qty: 0,
    }
}
