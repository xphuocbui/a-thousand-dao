//! Tier-2 direct NPC barter (*Dĩ Vật Dịch Vật*) routing all stone boot transfers via `MoneyLedger`.
//!
//! Mirrors `src/gameplay/economy/market_barter.gd`.

use serde_json::Value;
use sim_core::{ItemId, PersonId, gmath};
use sim_data::{ItemRecord, PersonRecord};
use sim_state::{Holder, MoneyCause, WorldDb};

use super::economy_config;
use super::market_eval::{
    cargo_capacity, cargo_weight, compute_npc_wtp, is_item_unique, is_non_fungible,
    item_weight_unit, npc_cash_max, npc_surplus_ask, split_single_unit, v_appraised,
};
use super::outbound::{
    is_destroyed, is_forbidden_manual_here, outbound_block, protected_item_ids,
    release_outbound_refs, validate_outbound_item,
};
use super::pavilion::{ManualLeakSpec, arm_manual_leak, transfer_or_merge_received};

const WARM_MIN_ATTITUDE: i64 = 10;
const FRIENDLY_MIN_ATTITUDE: i64 = 30;

/// Single offered or locked NPC barter catalog entry.
#[derive(Debug, Clone, PartialEq)]
pub struct BarterCatalogEntry {
    pub item_id: ItemId,
    pub v_appraised: i64,
    pub v_ask: i64,
    pub locked: bool,
}

/// Result of a pure-peek barter appraisal.
#[derive(Debug, Clone, PartialEq)]
pub struct BarterAppraisal {
    pub ok: bool,
    pub reason: String,
    pub v_player_offered: i64,
    pub v_npc_ask: i64,
    pub v_npc_received: i64,
    pub npc_boot_max: i64,
}

/// Result of committing a barter transaction.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BarterOutcome {
    pub ok: bool,
    pub reason: String,
    pub player_boot_paid: i64,
    pub npc_boot_paid: i64,
    pub transferred_to_npc: Vec<ItemId>,
    pub transferred_to_player: Vec<ItemId>,
}

/// Oracle SSOT (`IC-W14-M2-03`, `market_barter.gd:37,129`, `query_market.gd:1752`):
/// reads `npc.attitude` directly, accepting both JSON integers and floats.
#[must_use]
pub fn barter_partner_attitude(npc: &PersonRecord) -> i64 {
    npc.attitude
        .as_ref()
        .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
        .unwrap_or(0)
}

/// Pure-peek catalog of an NPC's unequipped Tier-2 barter surplus.
#[must_use]
pub fn npc_barter_items(db: &WorldDb, npc_id: PersonId) -> Vec<BarterCatalogEntry> {
    let Some(npc) = db.people.get(npc_id) else {
        return Vec::new();
    };
    let att = barter_partner_attitude(npc);
    let in_use = protected_item_ids(npc);
    let owner_key = npc_id.to_string();
    let mut out = Vec::new();
    for &iid in db.items_by_owner(&owner_key) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if outbound_block(db, it, &in_use, "", false, false).is_some()
            || npc.natal_item_id.as_deref() == Some(it.id.as_str())
            || !is_non_fungible(it)
        {
            continue;
        }
        let is_named_or_unique =
            is_item_unique(it) || it.named.as_deref().is_some_and(|s| !s.is_empty());
        let need_att = if is_named_or_unique {
            FRIENDLY_MIN_ATTITUDE
        } else {
            WARM_MIN_ATTITUDE
        };
        out.push(BarterCatalogEntry {
            item_id: iid,
            v_appraised: v_appraised(it),
            v_ask: npc_surplus_ask(it),
            locked: att < need_att,
        });
    }
    out
}

fn current_abs_season(db: &WorldDb) -> i64 {
    db.world.w_clock.as_ref().map_or(0, |c| {
        let season = c.get("season").and_then(Value::as_i64);
        let season_i = c.get("season_i").and_then(Value::as_i64);
        let year = c.get("year").and_then(Value::as_i64);
        match (season, season_i, year) {
            (Some(s), _, _) if s >= 4 => s,
            (Some(_), Some(si), Some(y)) if y > 0 => y * 4 + si.clamp(0, 3),
            (Some(s), None, Some(y)) => y * 4 + s.clamp(0, 3),
            (None, Some(si), Some(y)) => y * 4 + si.clamp(0, 3),
            (Some(s), _, None) => s.max(0),
            (None, Some(si), None) => si.max(0),
            _ => 0,
        }
    })
}

/// Two-stage Formula F7 `MarketEval` value of `it` to `npc` via shared `compute_npc_wtp`
/// (`RC3A-P1-05`, `AC-MK-13a`, `market_eval.gd:1723-1840`).
fn eval_item_for_npc(db: &WorldDb, npc: &PersonRecord, it: &ItemRecord, s_abs: i64) -> i64 {
    compute_npc_wtp(db, npc, it, s_abs, false, false, None).v_npc
}

/// Pure read-only barter appraisal (never mutates `WorldDb` or `rng`).
#[must_use]
pub fn appraise_barter(
    db: &WorldDb,
    player_id: PersonId,
    npc_id: PersonId,
    player_items: &[ItemId],
    npc_items: &[ItemId],
) -> BarterAppraisal {
    let fail = |reason: &str| BarterAppraisal {
        ok: false,
        reason: reason.to_owned(),
        v_player_offered: 0,
        v_npc_ask: 0,
        v_npc_received: 0,
        npc_boot_max: 0,
    };
    let (Some(player), Some(npc)) = (db.people.get(player_id), db.people.get(npc_id)) else {
        return fail("invalid_actor");
    };
    if !npc.alive || npc.is_beast || npc.is_player {
        return fail("invalid_npc");
    }
    if player_id == npc_id || !player.alive {
        return fail("invalid_actor");
    }
    if player.location_id != npc.location_id {
        return fail("not_colocated");
    }
    if has_duplicate(player_items) || has_duplicate(npc_items) {
        return fail("duplicate_item");
    }
    if player_items.is_empty() && npc_items.is_empty() {
        return fail("empty_offer");
    }
    let att = barter_partner_attitude(npc);
    if att < WARM_MIN_ATTITUDE {
        return fail("attitude_too_low");
    }
    let catalog = npc_barter_items(db, npc_id);
    let mut v_npc_ask = 0i64;
    for &iid in npc_items {
        let Some(entry) = catalog.iter().find(|e| e.item_id == iid) else {
            return fail("npc_item_unavailable");
        };
        if entry.locked {
            return fail("attitude_too_low_unique");
        }
        v_npc_ask = v_npc_ask.saturating_add(entry.v_ask);
    }
    let mut v_player_offered = 0i64;
    let s_abs = current_abs_season(db);
    let place_id = player.location_id.as_deref().unwrap_or("");
    for &iid in player_items {
        let Some(it) = db.items.get(iid) else {
            return fail("player_item_missing");
        };
        if let Err(reason) = validate_outbound_item(db, player_id, place_id, iid, false) {
            return fail(reason.as_str());
        }
        if it.shelf_protected == Some(true) {
            return fail("npc_trade_banned");
        }
        if is_forbidden_manual_here(db, it, place_id) {
            return fail("forbidden_sect_manual");
        }
        if !is_non_fungible(it) {
            return fail("not_tier2");
        }
        // Two-stage MarketEval (Stage 1 appraisal + Stage 2 NPC build/fit).
        v_player_offered = v_player_offered.saturating_add(eval_item_for_npc(db, npc, it, s_abs));
    }
    let v_npc_received = v_player_offered;
    let boot_frac = economy_config().appraisal.barter_boot_cap_frac;
    let npc_boot_max =
        npc_cash_max(db, npc).min(gmath::floori((v_npc_received as f64) * boot_frac));
    BarterAppraisal {
        ok: true,
        reason: String::new(),
        v_player_offered,
        v_npc_ask,
        v_npc_received,
        npc_boot_max,
    }
}

/// Computes carry capacity after removing `outgoing` single units and adding `incoming` items.
fn post_barter_capacity(
    db: &WorldDb,
    player_id: PersonId,
    outgoing: &[ItemId],
    incoming: &[ItemId],
) -> i64 {
    let app = &economy_config().appraisal;
    let cap_of = |it: &ItemRecord| -> i64 {
        if let Some(cap) = it.capacity.as_ref().and_then(Value::as_i64) {
            cap
        } else {
            let r = (it.rarity.unwrap_or(1).max(1) - 1) as usize;
            app.storage_capacity_by_rarity.get(r).copied().unwrap_or(0)
        }
    };
    let owner_key = player_id.to_string();
    let mut best = 0i64;
    for &iid in db.items_by_owner(&owner_key) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if is_destroyed(it) || it.kind.as_deref() != Some("storage") {
            continue;
        }
        let qty = gmath::floori(it.qty.unwrap_or(1.0)).max(1);
        if outgoing.contains(&iid) && qty <= 1 {
            continue;
        }
        best = best.max(cap_of(it));
    }
    for &iid in incoming {
        if let Some(it) = db.items.get(iid)
            && !is_destroyed(it)
            && it.kind.as_deref() == Some("storage")
        {
            best = best.max(cap_of(it));
        }
    }
    app.base_cargo_capacity.max(best)
}

/// Atomically commits a Tier-2 barter between `player_id` and `npc_id`.
pub fn barter_commit(
    db: &mut WorldDb,
    player_id: PersonId,
    npc_id: PersonId,
    player_items: &[ItemId],
    npc_items: &[ItemId],
    player_boot: i64,
    npc_boot: i64,
) -> BarterOutcome {
    let fail = |reason: &str| BarterOutcome {
        ok: false,
        reason: reason.to_owned(),
        player_boot_paid: 0,
        npc_boot_paid: 0,
        transferred_to_npc: Vec::new(),
        transferred_to_player: Vec::new(),
    };
    if player_boot < 0 || npc_boot < 0 || (player_boot > 0 && npc_boot > 0) {
        return fail("invalid_boot");
    }
    let appraisal = appraise_barter(db, player_id, npc_id, player_items, npc_items);
    if !appraisal.ok {
        return fail(&appraisal.reason);
    }
    if npc_boot > appraisal.npc_boot_max {
        return fail("npc_boot_exceeds_cap");
    }
    if i128::from(appraisal.v_player_offered) + i128::from(player_boot)
        < i128::from(appraisal.v_npc_ask) + i128::from(npc_boot)
    {
        return fail("insufficient_offer");
    }
    let outgoing_wt: i64 = player_items
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .map(item_weight_unit)
        .sum();
    let incoming_wt: i64 = npc_items
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .map(item_weight_unit)
        .sum();
    let cur_cap = cargo_capacity(db, player_id);
    let post_cap = post_barter_capacity(db, player_id, player_items, npc_items);
    let post_wt = cargo_weight(db, player_id)
        .saturating_add(incoming_wt)
        .saturating_sub(outgoing_wt);
    if post_wt > post_cap && !(incoming_wt == 0 && post_cap >= cur_cap) {
        return fail("cargo_full");
    }
    let p_holder = if db.ledger.player_id() == Some(player_id) {
        Holder::Player
    } else {
        Holder::Npc(player_id)
    };
    let n_holder = Holder::Npc(npc_id);
    if player_boot > 0 && db.ledger.balance(&p_holder) < (player_boot as f64) {
        return fail("insufficient_stones");
    }
    if npc_boot > 0 && db.ledger.balance(&n_holder) < (npc_boot as f64) {
        return fail("npc_insufficient_stones");
    }
    let mut splits: Vec<(ItemId, ItemId)> = Vec::new();
    let mut to_npc: Vec<(ItemId, bool)> = Vec::with_capacity(player_items.len());
    for &iid in player_items {
        let Some(single) = split_single_unit(db, iid) else {
            rollback_splits(db, &splits);
            return fail("split_failed");
        };
        let was_split = single != iid;
        if was_split {
            splits.push((iid, single));
        }
        to_npc.push((single, was_split));
    }
    let mut to_player = Vec::with_capacity(npc_items.len());
    for &iid in npc_items {
        let Some(single) = split_single_unit(db, iid) else {
            rollback_splits(db, &splits);
            return fail("split_failed");
        };
        if single != iid {
            splits.push((iid, single));
        }
        to_player.push(single);
    }

    let cause = MoneyCause::Moved("barter".to_owned());
    let mut p_paid = 0i64;
    let mut n_paid = 0i64;
    if player_boot > 0 {
        if db
            .ledger
            .transfer(&p_holder, &n_holder, player_boot as f64, &cause)
            .is_err()
        {
            rollback_splits(db, &splits);
            return fail("ledger_error");
        }
        p_paid = player_boot;
    } else if npc_boot > 0 {
        if db
            .ledger
            .transfer(&n_holder, &p_holder, npc_boot as f64, &cause)
            .is_err()
        {
            rollback_splits(db, &splits);
            return fail("ledger_error");
        }
        n_paid = npc_boot;
    }

    let npc_key = npc_id.to_string();
    let player_key = player_id.to_string();
    let mut live_to_npc = Vec::with_capacity(to_npc.len());
    for &(single, was_split) in &to_npc {
        arm_leak_if_sect_manual(db, single, &player_key, &npc_key);
        if !was_split {
            release_outbound_refs(db, player_id, single);
            super::outbound::refund_departed_item_tree(db, player_id, single);
        }
        let live_id = transfer_or_merge_received(db, npc_id, single);
        crate::auctions::pool_visitors::maybe_auto_equip_npc_item(db, npc_id, live_id);
        live_to_npc.push(live_id);
    }
    let mut live_to_player = Vec::with_capacity(to_player.len());
    for &single in &to_player {
        mark_market_bought_if_manual(db.items.get_mut(single));
        live_to_player.push(transfer_or_merge_received(db, player_id, single));
    }

    BarterOutcome {
        ok: true,
        reason: String::new(),
        player_boot_paid: p_paid,
        npc_boot_paid: n_paid,
        transferred_to_npc: live_to_npc,
        transferred_to_player: live_to_player,
    }
}

fn rollback_splits(db: &mut WorldDb, splits: &[(ItemId, ItemId)]) {
    for &(orig_id, split_id) in splits.iter().rev() {
        let _ = db.remove_item(split_id);
        if let Some(orig) = db.items.get_mut(orig_id) {
            orig.qty = Some(orig.qty.unwrap_or(0.0) + 1.0);
        }
    }
}

fn has_duplicate(ids: &[ItemId]) -> bool {
    ids.iter().enumerate().any(|(i, id)| ids[..i].contains(id))
}

/// A sect manual traded outside its owner's territory leaves a trail back to the seller (F16).
fn arm_leak_if_sect_manual(db: &mut WorldDb, item_id: ItemId, seller: &str, buyer: &str) {
    let clock = |k: &str| {
        db.world
            .w_clock
            .as_ref()
            .and_then(|c| c.get(k))
            .and_then(Value::as_i64)
            .unwrap_or(0)
    };
    let (year, season) = (clock("year") as i32, clock("season_i").max(0) as u32);
    let Some((owner, name, place)) = db.items.get(item_id).and_then(|it| {
        let owner = it.extras.get("sect_owner_id")?.as_str()?.to_owned();
        if owner.is_empty() {
            return None;
        }
        let place = seller
            .parse::<PersonId>()
            .ok()
            .and_then(|p| db.people.get(p))?
            .location_id
            .clone()?;
        // Match v1 `market_barter.gd:188,213`: leak fires iff outside owner's territory.
        if is_forbidden_manual_here(db, it, &place) {
            return None;
        }
        let name = it.name.clone().unwrap_or_else(|| it.id.clone());
        Some((owner, name, place))
    }) else {
        return;
    };
    arm_manual_leak(
        db,
        &ManualLeakSpec {
            sect_owner_id: &owner,
            seller_id: seller,
            buyer_id: buyer,
            place_id: &place,
            item_id: &item_id.to_string(),
            item_name: &name,
            year,
            season,
            channel: "barter",
        },
    );
}

fn mark_market_bought_if_manual(item: Option<&mut ItemRecord>) {
    if let Some(it) = item
        && it.kind.as_deref() == Some("cong_phap")
    {
        it.market_bought = Some(true);
    }
}
