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
    let (is_owned, non_fungible, low_junk, sect_owner, item_name) = {
        let Some(it) = db.items.get(item_id) else {
            return fail_outcome("item_not_found");
        };
        (
            it.owner_id.as_deref() == Some(seller_key.as_str()),
            is_non_fungible(it),
            is_t2_low_grade_junk(it),
            it.extras
                .get(&"sect_owner_id".to_owned())
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned(),
            it.name.clone().unwrap_or_else(|| it.id.clone()),
        )
    };
    if !is_owned {
        return fail_outcome("not_owned");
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
    let place_holder = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.holder.as_ref())
        .and_then(Value::as_str)
        .unwrap_or("");
    let is_forbidden_outside =
        !sect_owner.is_empty() && sect_owner != place_holder && sect_owner != msid;

    let offer = match db.items.get(item_id) {
        Some(it) => pawn_offer_raw(it, is_forbidden_outside),
        None => return fail_outcome("item_not_found"),
    };
    if offer <= 0 {
        return fail_outcome("spent_item");
    }
    let pool_holder = Holder::Pool(MarketKey(msid));
    let pool_bal = db.ledger.balance(&pool_holder);
    let cap = (pool_bal * economy_config().appraisal.pawn_season_pool_frac).max(0.0);
    let payout = (offer as f64).min(cap).floor() as i64;
    if payout <= 0 {
        return fail_outcome("pool_shortfall");
    }

    let seller_holder = if db.ledger.player_id() == Some(seller_id) {
        Holder::Player
    } else {
        Holder::Npc(seller_id)
    };
    if db
        .ledger
        .transfer(
            &pool_holder,
            &seller_holder,
            payout as f64,
            &MoneyCause::Moved("pawn".to_owned()),
        )
        .is_err()
    {
        return fail_outcome("ledger_error");
    }
    let Some(single_id) = split_single_unit(db, item_id) else {
        return fail_outcome("split_failed");
    };
    if let Some(it) = db.items.get_mut(single_id) {
        it.extras.insert(
            "pavilion_source".to_owned(),
            Value::String("pawn".to_owned()),
        );
    }
    let _ = db.set_item_owner(single_id, Some(vault_owner(place_id)));
    record_player_trade(db, &mkey, "pawn", 0.0, 1.0, payout as f64);

    if is_forbidden_outside {
        arm_manual_leak(
            db,
            &ManualLeakSpec {
                sect_owner_id: &sect_owner,
                seller_id: &seller_key,
                buyer_id: &vault_owner(place_id),
                place_id,
                item_id: &single_id.to_string(),
                item_name: &item_name,
                year,
                season,
                channel: "pawn",
            },
        );
    }

    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: payout,
        qty: 1,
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

/// Keyed yearly Showcase expiration pass (marks aged showcase items destroyed after `showcase_hold_years`).
pub fn curate_showcase_yearly(db: &mut WorldDb, year: i32, _game_seed: &str) -> usize {
    let hold_years = 2i64;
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
            .get(&"showcase_year".to_owned())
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
        match rec.get_mut(&"leaks".to_owned()) {
            Some(Value::Array(arr)) => arr.push(entry),
            _ => {
                rec.insert("leaks".to_owned(), Value::Array(vec![entry]));
            }
        }
    }
}

/// Rolls F16 discovery checks for active manual leaks and expires old trails.
pub fn tick_manual_leaks(db: &mut WorldDb, abs_season: i64, game_seed: &str) -> usize {
    let cfg = &economy_config().manual_leak;
    let Some(rec) = db.world.extras.get_mut(&"w_manual_leaks".to_owned()) else {
        return 0;
    };
    let Some(Value::Array(arr)) = rec.get_mut(&"leaks".to_owned()) else {
        return 0;
    };
    let mut kept = Vec::with_capacity(arr.len());
    let mut discovered = 0usize;
    for mut entry in arr.drain(..) {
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
        let item_id = entry.get("item_id").and_then(Value::as_str).unwrap_or("");
        let mut rng = GodotPcg32::from_seed(fnv1a_64_str(&format!(
            "leak:{game_seed}:{item_id}:{abs_season}"
        )));
        let p = (cfg.p0 * cfg.min_dist_factor.max(0.5)).clamp(0.0, 1.0);
        if (rng.randf() as f64) < p {
            if let Some(obj) = entry.as_object_mut() {
                obj.insert("discovered".to_owned(), Value::Bool(true));
            }
            discovered += 1;
        } else {
            kept.push(entry);
        }
    }
    *arr = kept;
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
