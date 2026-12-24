//! Tier-2 non-fungible item classification, Option A appraisal (`V_appraised`),
//! atomic `qty == 1` stack splitting, and carry-capacity calculations.
//!
//! Mirrors `src/gameplay/economy/market_appraisal.gd` & `market_eval.gd`.

use serde_json::Value;
use sim_core::{ItemId, PersonId, gmath};
use sim_data::{ItemRecord, PersonRecord};
use sim_state::WorldDb;

use crate::provinces::item_rarity_of;

use super::economy_config;

/// True iff `item` belongs to one of the 10 Tier-2 non-fungible treasure channels.
#[must_use]
pub fn is_non_fungible(item: &ItemRecord) -> bool {
    let kind = item.kind.as_deref().unwrap_or("");
    match kind {
        "artifact" => {
            item.tier.unwrap_or(0) >= 2
                || item.grade.unwrap_or(0) >= 3
                || item.named.as_deref().is_some_and(|s| !s.is_empty())
                || item.unique == Some(true)
        }
        "talisman" => item.is_phu_bao == Some(true),
        "cong_phap" => {
            item.tier.unwrap_or(0) >= 2
                || item.origin.as_ref().and_then(Value::as_str) == Some("authored")
                || item
                    .extras
                    .get(&"sect_owner_id".to_owned())
                    .and_then(Value::as_str)
                    .is_some_and(|s| !s.is_empty())
        }
        "diagram_manual" | "artifact_blueprint" => item.grade.unwrap_or(0) >= 2,
        "talisman_pattern" => item.is_phu_bao_pattern == Some(true) || item_rarity_of(item) >= 4,
        "storage" | "beast_egg" => item.rarity.unwrap_or(1) >= 3,
        "insect_brood" => item.tier.unwrap_or(0) >= 1,
        "pill" => item
            .extras
            .get(&"max_uses".to_owned())
            .and_then(Value::as_i64)
            .is_some_and(|m| m > 0),
        "treasure" => item_rarity_of(item) >= 3,
        _ => false,
    }
}

/// True iff `item` is low-grade Tier-2 gear rejected by Auction House & Showcase.
#[must_use]
pub fn is_t2_low_grade_junk(item: &ItemRecord) -> bool {
    let sc = &economy_config().showcase;
    item.kind.as_deref() == Some("artifact")
        && item.tier.unwrap_or(0) == sc.t2_junk_tier
        && item.grade.unwrap_or(0) <= sc.t2_junk_max_grade
        && item.named.as_deref().is_none_or(str::is_empty)
        && item.unique != Some(true)
}

/// Reference appraisal value (`V_appraised`, Option A, per single unit `qty == 1`).
///
/// Returns `0` only for spent `is_phu_bao` (`charges <= 0`), and `>= 1` otherwise.
#[must_use]
pub fn v_appraised(item: &ItemRecord) -> i64 {
    if item.is_phu_bao == Some(true) && item.charges.unwrap_or(0.0) <= 0.0 {
        return 0;
    }
    let app = &economy_config().appraisal;
    let kind = item.kind.as_deref().unwrap_or("");
    let base = item.v_q0.or(item.value).unwrap_or(1.0).max(1.0);
    match kind {
        "artifact" => {
            let class_idx = if item.unique == Some(true) {
                2usize
            } else if item.named.as_deref().is_some_and(|s| !s.is_empty()) {
                1usize
            } else {
                0usize
            };
            let class_mult = app.tier2_class_mult.get(class_idx).copied().unwrap_or(1.0);
            let set_mult = if item
                .extras
                .get(&"set_id".to_owned())
                .and_then(Value::as_str)
                .is_some_and(|s| !s.is_empty())
            {
                1.0 + app.set_piece_bonus
            } else {
                1.0
            };
            let raw = item.value.unwrap_or(base) * class_mult * set_mult;
            gmath::floori(raw + 0.5).max(1)
        }
        "diagram_manual" => {
            let g = item.grade.unwrap_or(0).max(0) as usize;
            let tbl_v = app
                .diagram_manual_base_value
                .get(g)
                .copied()
                .unwrap_or(base);
            gmath::floori(item.value.unwrap_or(tbl_v).max(1.0) + 0.5).max(1)
        }
        "storage" => {
            let r = (item.rarity.unwrap_or(1).max(1) - 1) as usize;
            let tbl_v = app
                .storage_base_value_by_rarity
                .get(r)
                .copied()
                .unwrap_or(base);
            gmath::floori(item.value.unwrap_or(tbl_v).max(1.0) + 0.5).max(1)
        }
        _ => gmath::floori(base + 0.5).max(1),
    }
}

/// Uncapped Pavilion Pawn offer (`pawn_offer_raw`).
#[must_use]
pub fn pawn_offer_raw(item: &ItemRecord, is_forbidden_outside: bool) -> i64 {
    let v = v_appraised(item);
    if v <= 0 {
        return 0;
    }
    let app = &economy_config().appraisal;
    let shelf_origin = item
        .extras
        .get(&"shelf_origin".to_owned())
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let mut rate = app.pawn_rate;
    if is_forbidden_outside && !shelf_origin && item.market_bought != Some(true) {
        rate *= app.pawn_forbidden_mult;
    }
    gmath::floori((v as f64) * rate).max(1)
}

/// Arbitrage-proof Showcase buy price (`max(1, ceil(V_appraised * showcase_markup - 1e-6))`).
#[must_use]
pub fn showcase_buy_price(item: &ItemRecord) -> i64 {
    let v = v_appraised(item);
    if v <= 0 {
        return 1;
    }
    gmath::ceili((v as f64) * economy_config().appraisal.showcase_markup - 1e-6).max(1)
}

/// NPC surplus asking price (`max(1, ceil(V_appraised * ask_mult - 1e-6))`).
#[must_use]
pub fn npc_surplus_ask(item: &ItemRecord) -> i64 {
    let v = v_appraised(item);
    let ask_mult = economy_config().appraisal.ask_mult;
    gmath::ceili((v as f64) * ask_mult - 1e-6).max(1)
}

/// Reserve spirit-stone array indexed by realm (`economy.json:money.reserve_by_realm`).
#[must_use]
pub fn reserve_by_realm() -> &'static [f64] {
    economy_config().money.reserve_by_realm.as_slice()
}

/// Spendable cash above realm reserve for an NPC.
#[must_use]
pub fn npc_cash_max(db: &WorldDb, npc: &PersonRecord) -> i64 {
    let Some(pid) = npc.parsed_id() else {
        return 0;
    };
    let bal = db.ledger.person_balance(pid);
    let reserves = reserve_by_realm();
    let idx = (npc.realm_index.max(0) as usize).min(reserves.len().saturating_sub(1));
    let reserve = reserves.get(idx).copied().unwrap_or(0.0);
    gmath::floori((bal - reserve).max(0.0)).max(0)
}

/// Atomically splits one unit (`qty == 1`) from `item_id` when `qty > 1`.
///
/// Returns the original `ItemId` if `qty <= 1`, or the newly allocated single-unit `ItemId`.
pub fn split_single_unit(db: &mut WorldDb, item_id: ItemId) -> Option<ItemId> {
    let cur_qty = db.items.get(item_id)?.qty.unwrap_or(1.0);
    if cur_qty <= 1.0 {
        return Some(item_id);
    }
    let cloned = {
        let orig = db.items.get_mut(item_id)?;
        orig.qty = Some((cur_qty - 1.0).max(1.0));
        let mut single = orig.clone();
        single.qty = Some(1.0);
        single
    };
    let raw = db.alloc_id("items");
    let new_id = ItemId::from_u32(raw)?;
    let mut rec = cloned;
    rec.id = new_id.to_string();
    db.upsert_item(new_id, rec);
    Some(new_id)
}

/// Unit carry weight for an item.
#[must_use]
pub fn item_weight_unit(item: &ItemRecord) -> i64 {
    match item.kind.as_deref().unwrap_or("") {
        "storage" => 0,
        "artifact" => 2,
        "herb" | "pill" | "talisman" => 1,
        _ => 1,
    }
}

/// Total carried item weight for `person_id`.
#[must_use]
pub fn cargo_weight(db: &WorldDb, person_id: PersonId) -> i64 {
    let owner_key = person_id.to_string();
    db.items_by_owner(&owner_key)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| {
            it.extras
                .get(&"destroyed_year".to_owned())
                .is_none_or(Value::is_null)
        })
        .map(|it| item_weight_unit(it) * (gmath::floori(it.qty.unwrap_or(1.0)).max(1)))
        .sum()
}

/// Total carry capacity for `person_id` (base + owned storage rings).
#[must_use]
pub fn cargo_capacity(db: &WorldDb, person_id: PersonId) -> i64 {
    let app = &economy_config().appraisal;
    let owner_key = person_id.to_string();
    let bonus: i64 = db
        .items_by_owner(&owner_key)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| it.kind.as_deref() == Some("storage"))
        .map(|it| {
            if let Some(cap) = it.capacity.as_ref().and_then(Value::as_i64) {
                cap
            } else {
                let r = (it.rarity.unwrap_or(1).max(1) - 1) as usize;
                app.storage_capacity_by_rarity.get(r).copied().unwrap_or(0)
            }
        })
        .sum();
    app.base_cargo_capacity + bonus
}
