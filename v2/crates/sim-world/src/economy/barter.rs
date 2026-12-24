//! Tier-2 direct NPC barter (*Dĩ Vật Dịch Vật*) routing all stone boot transfers via `MoneyLedger`.
//!
//! Mirrors `src/gameplay/economy/market_barter.gd`.

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId, gmath};
use sim_data::ItemRecord;
use sim_state::{Holder, MoneyCause, WorldDb};

use super::economy_config;
use super::market_eval::{
    is_non_fungible, npc_cash_max, npc_surplus_ask, split_single_unit, v_appraised,
};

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

/// Pure-peek catalog of an NPC's unequipped Tier-2 barter surplus.
#[must_use]
pub fn npc_barter_items(db: &WorldDb, npc_id: PersonId) -> Vec<BarterCatalogEntry> {
    let Some(npc) = db.people.get(npc_id) else {
        return Vec::new();
    };
    let att = npc.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0);
    let equipped_ids: Vec<String> = npc
        .equipped
        .as_ref()
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let owner_key = npc_id.to_string();
    let mut out = Vec::new();
    for &iid in db.items_by_owner(&owner_key) {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if equipped_ids.contains(&it.id)
            || it.bound == Some(true)
            || it.reserved == Some(true)
            || it.consigned == Some(true)
            || (it.is_phu_bao == Some(true) && it.charges.unwrap_or(0.0) <= 0.0)
            || !is_non_fungible(it)
        {
            continue;
        }
        let is_named_or_unique =
            it.unique == Some(true) || it.named.as_deref().is_some_and(|s| !s.is_empty());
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
    if player.location_id != npc.location_id {
        return fail("not_colocated");
    }
    let att = npc.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0);
    if att < WARM_MIN_ATTITUDE {
        return fail("attitude_too_low");
    }
    let catalog = npc_barter_items(db, npc_id);
    let mut v_npc_ask = 0i64;
    let mut v_npc_received = 0i64;
    for &iid in npc_items {
        let Some(entry) = catalog.iter().find(|e| e.item_id == iid) else {
            return fail("npc_item_unavailable");
        };
        if entry.locked {
            return fail("attitude_too_low_unique");
        }
        v_npc_ask += entry.v_ask;
        v_npc_received += entry.v_appraised;
    }
    let mut v_player_offered = 0i64;
    let player_key = player_id.to_string();
    for &iid in player_items {
        let Some(it) = db.items.get(iid) else {
            return fail("player_item_missing");
        };
        if it.owner_id.as_deref() != Some(player_key.as_str()) {
            return fail("not_owned");
        }
        if !is_non_fungible(it) {
            return fail("not_tier2");
        }
        v_player_offered += v_appraised(it);
    }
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
    if appraisal.v_player_offered + player_boot < appraisal.v_npc_ask + npc_boot {
        return fail("insufficient_offer");
    }
    let p_holder = if db.ledger.player_id() == Some(player_id) {
        Holder::Player
    } else {
        Holder::Npc(player_id)
    };
    let n_holder = Holder::Npc(npc_id);
    if player_boot > 0 && db.ledger.balance(&p_holder) + 1e-9 < (player_boot as f64) {
        return fail("insufficient_stones");
    }
    if npc_boot > 0 && db.ledger.balance(&n_holder) + 1e-9 < (npc_boot as f64) {
        return fail("npc_insufficient_stones");
    }
    // Pre-split single units strictly BEFORE transferring boot stones so failures never leave partial state.
    let mut to_npc = Vec::with_capacity(player_items.len());
    for &iid in player_items {
        let Some(single) = split_single_unit(db, iid) else {
            return fail("split_failed");
        };
        to_npc.push(single);
    }
    let mut to_player = Vec::with_capacity(npc_items.len());
    for &iid in npc_items {
        let Some(single) = split_single_unit(db, iid) else {
            return fail("split_failed");
        };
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
            return fail("ledger_error");
        }
        p_paid = player_boot;
    } else if npc_boot > 0 {
        if db
            .ledger
            .transfer(&n_holder, &p_holder, npc_boot as f64, &cause)
            .is_err()
        {
            return fail("ledger_error");
        }
        n_paid = npc_boot;
    }

    let npc_key = npc_id.to_string();
    let player_key = player_id.to_string();
    for &single in &to_npc {
        mark_market_bought_if_manual(db.items.get_mut(single));
        let _ = db.set_item_owner(single, Some(npc_key.clone()));
    }
    for &single in &to_player {
        mark_market_bought_if_manual(db.items.get_mut(single));
        let _ = db.set_item_owner(single, Some(player_key.clone()));
    }

    if let Some(npc) = db.people.get_mut(npc_id) {
        let cur_att = npc.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0);
        npc.attitude = Some(json!(cur_att + 1));
    }

    BarterOutcome {
        ok: true,
        reason: String::new(),
        player_boot_paid: p_paid,
        npc_boot_paid: n_paid,
        transferred_to_npc: to_npc,
        transferred_to_player: to_player,
    }
}

fn mark_market_bought_if_manual(item: Option<&mut ItemRecord>) {
    if let Some(it) = item
        && it.kind.as_deref() == Some("cong_phap")
    {
        it.market_bought = Some(true);
    }
}
