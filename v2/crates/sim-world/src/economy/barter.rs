//! Tier-2 direct NPC barter (*Dĩ Vật Dịch Vật*) routing all stone boot transfers via `MoneyLedger`.
//!
//! Mirrors `src/gameplay/economy/market_barter.gd`.

use std::collections::BTreeMap;

use serde_json::Value;
use sim_core::{ItemId, PersonId, gmath};
use sim_data::{ItemRecord, PersonRecord};
use sim_state::{Holder, MoneyCause, WorldDb};

use super::economy_config;
use super::market_eval::{
    NpcWtpOptions, cargo_capacity, cargo_weight, compute_npc_wtp_with_eval, is_item_unique,
    is_non_fungible, item_weight_unit, npc_cash_max, npc_surplus_ask, split_single_unit,
    v_appraised,
};
use super::outbound::{
    is_destroyed, is_forbidden_manual_here, outbound_block, protected_item_ids_in_db,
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
    let in_use = protected_item_ids_in_db(db, npc);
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

/// Resolves the canonical absolute season for barter appraisal and commit.
///
/// When `w_clock` has `year > 0`, prefers `year * 4 + season_i` (never returning a raw relative
/// `0..=3` `season` field). When `w_clock` is absent, falls back to `host_abs_season.unwrap_or(0)`.
#[must_use]
pub fn current_abs_season(db: &WorldDb, host_abs_season: Option<i64>) -> i64 {
    let fallback = host_abs_season.unwrap_or(0);
    let Some(c) = db.world.w_clock.as_ref() else {
        return fallback;
    };
    let year = c.get("year").and_then(Value::as_i64);
    let season_i = c.get("season_i").and_then(Value::as_i64);
    let season = c.get("season").and_then(Value::as_i64);
    match (year, season_i, season) {
        (Some(y), Some(si), _) if y > 0 => y * 4 + si.clamp(0, 3),
        (Some(_), None, Some(s)) if s >= 4 => s,
        (Some(y), None, Some(s)) if y > 0 => y * 4 + s.clamp(0, 3),
        (Some(y), None, None) if y > 0 => y * 4,
        (_, _, Some(s)) if s >= 4 => s,
        (_, Some(si), _) => si.max(0),
        (_, None, Some(s)) => s.max(0),
        (Some(0), None, None) => 0,
        _ => fallback,
    }
}

/// Optional Stage-2A mirror-duel overrides and host clock fallback for barter appraisal/commit.
#[derive(Debug, Clone, Copy, Default)]
pub struct BarterEvalOptions<'a> {
    pub eval_overrides: Option<&'a BTreeMap<String, (f64, f64)>>,
    pub host_abs_season: Option<i64>,
}

/// Bidirectional spirit-stone boot amounts for [`barter_commit_with_overrides`].
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct BarterBoot {
    pub player_boot: i64,
    pub npc_boot: i64,
}

/// Two-stage Formula F7 `MarketEval` value of `it` to `npc` via shared `compute_npc_wtp_with_eval`
/// (`RC3A-P1-05`, `AC-MK-13a`, `market_eval.gd:1723-1840`).
fn eval_item_for_npc(
    db: &WorldDb,
    npc: &PersonRecord,
    it: &ItemRecord,
    s_abs: i64,
    eval_override: Option<(f64, f64)>,
) -> i64 {
    compute_npc_wtp_with_eval(
        db,
        npc,
        it,
        NpcWtpOptions {
            s_abs,
            is_auction: false,
            consignor_is_house: false,
            v_app_override: None,
            eval_override,
        },
    )
    .v_npc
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
    appraise_barter_with_overrides(
        db,
        player_id,
        npc_id,
        player_items,
        npc_items,
        BarterEvalOptions::default(),
    )
}

/// Pure read-only barter appraisal accepting optional Stage-2A mirror-duel `(g_eval, fit_raw)`
/// overrides and host clock fallback. Never mutates `WorldDb` or `rng`.
#[must_use]
pub fn appraise_barter_with_overrides(
    db: &WorldDb,
    player_id: PersonId,
    npc_id: PersonId,
    player_items: &[ItemId],
    npc_items: &[ItemId],
    opts: BarterEvalOptions<'_>,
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
    let s_abs = current_abs_season(db, opts.host_abs_season);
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
        // Two-stage MarketEval (Stage 1 appraisal + Stage 2 NPC build/fit or mirror-duel override).
        let ov = opts.eval_overrides.and_then(|m| m.get(&it.id).copied());
        v_player_offered =
            v_player_offered.saturating_add(eval_item_for_npc(db, npc, it, s_abs, ov));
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
#[must_use]
pub fn post_barter_capacity(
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
    barter_commit_with_overrides(
        db,
        player_id,
        npc_id,
        player_items,
        npc_items,
        BarterBoot {
            player_boot,
            npc_boot,
        },
        BarterEvalOptions::default(),
    )
}

/// Atomically commits a Tier-2 barter between `player_id` and `npc_id` using optional Stage-2A
/// mirror-duel `(g_eval, fit_raw)` overrides and host clock fallback so appraise and commit never
/// disagree on acceptance.
pub fn barter_commit_with_overrides(
    db: &mut WorldDb,
    player_id: PersonId,
    npc_id: PersonId,
    player_items: &[ItemId],
    npc_items: &[ItemId],
    boot: BarterBoot,
    opts: BarterEvalOptions<'_>,
) -> BarterOutcome {
    let player_boot = boot.player_boot;
    let npc_boot = boot.npc_boot;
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
    let appraisal =
        appraise_barter_with_overrides(db, player_id, npc_id, player_items, npc_items, opts);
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
        arm_leak_if_sect_manual(db, single, &player_key, &npc_key, opts.host_abs_season);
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

/// A sect manual traded outside its owner's territory to a non-member leaves a trail (F16).
fn arm_leak_if_sect_manual(
    db: &mut WorldDb,
    item_id: ItemId,
    seller: &str,
    buyer: &str,
    host_abs_season: Option<i64>,
) {
    let raw_abs = current_abs_season(db, host_abs_season);
    let abs = if raw_abs < 4 {
        host_abs_season.filter(|&h| h >= 4).unwrap_or(raw_abs)
    } else {
        raw_abs
    }
    .max(0);
    let (year, season) = ((abs / 4) as i32, (abs % 4) as u32);
    let buyer_sect = buyer
        .parse::<PersonId>()
        .ok()
        .and_then(|p| db.people.get(p))
        .and_then(|p| p.sect_id.as_deref());
    let Some((owner, name, place)) = db.items.get(item_id).and_then(|it| {
        if it.kind.as_deref() != Some("cong_phap") {
            return None;
        }
        let owner = it.extras.get("sect_owner_id")?.as_str()?.to_owned();
        if owner.is_empty() || buyer_sect == Some(owner.as_str()) {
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
        Some((
            owner,
            it.name.clone().unwrap_or_else(|| it.id.clone()),
            place,
        ))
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

#[cfg(test)]
mod tests {
    use super::*;
    use crate::economy::market_eval::{NpcWtpOptions, compute_npc_wtp, compute_npc_wtp_with_eval};
    use sim_core::IdKey;

    fn make_barter_fixture() -> (WorldDb, PersonId, PersonId, ItemId, ItemId) {
        let mut db = WorldDb::new();
        let pid = PersonId::from_raw(1).expect("pid");
        let nid = PersonId::from_raw(2).expect("nid");
        let mut player = PersonRecord {
            id: pid.to_string(),
            name: "Player".to_owned(),
            alive: true,
            is_player: true,
            location_id: Some("l1".to_owned()),
            realm_index: 2,
            ..PersonRecord::default()
        };
        player.equipped = Some(Value::Array(Vec::new()));
        let npc = PersonRecord {
            id: nid.to_string(),
            name: "Elder".to_owned(),
            alive: true,
            is_player: false,
            location_id: Some("l1".to_owned()),
            realm_index: 2,
            attitude: Some(serde_json::json!(40)),
            ..PersonRecord::default()
        };
        db.upsert_person(pid, player);
        db.upsert_person(nid, npc);
        db.ledger.seed_balance(&Holder::Player, 1000.0);
        db.ledger.seed_balance(&Holder::Npc(nid), 1000.0);

        let p_iid = ItemId::from_raw(10).expect("p_iid");
        let n_iid = ItemId::from_raw(11).expect("n_iid");
        let p_item = ItemRecord {
            id: p_iid.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("artifact".to_owned()),
            name: Some("Azure Sword".to_owned()),
            tier: Some(2),
            grade: Some(3),
            value: Some(200.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        };
        let n_item = ItemRecord {
            id: n_iid.to_string(),
            owner_id: Some(nid.to_string()),
            kind: Some("artifact".to_owned()),
            name: Some("Jade Bell".to_owned()),
            tier: Some(2),
            grade: Some(3),
            value: Some(150.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        };
        db.upsert_item(p_iid, p_item);
        db.upsert_item(n_iid, n_item);
        (db, pid, nid, p_iid, n_iid)
    }

    #[test]
    fn compute_npc_wtp_with_eval_matches_default_and_honors_override() {
        let (db, _pid, nid, p_iid, _n_iid) = make_barter_fixture();
        let npc = db.people.get(nid).expect("npc");
        let item = db.items.get(p_iid).expect("item");

        let baseline = compute_npc_wtp(&db, npc, item, 0, false, false, None);
        let same = compute_npc_wtp_with_eval(&db, npc, item, NpcWtpOptions::default());
        assert_eq!(baseline, same);

        let low = compute_npc_wtp_with_eval(
            &db,
            npc,
            item,
            NpcWtpOptions {
                eval_override: Some((0.0, -1.0)),
                ..NpcWtpOptions::default()
            },
        );
        let high = compute_npc_wtp_with_eval(
            &db,
            npc,
            item,
            NpcWtpOptions {
                eval_override: Some((0.85, 0.75)),
                ..NpcWtpOptions::default()
            },
        );
        assert!(!low.is_upgrade);
        assert!(high.is_upgrade);
        assert!(high.v_npc > low.v_npc);
        assert!(high.wtp_mult <= economy_config().appraisal.barter_bid_cap + 1e-9);
    }

    #[test]
    fn appraise_and_commit_with_overrides_never_disagree() {
        let (mut db, pid, nid, p_iid, n_iid) = make_barter_fixture();
        let mut overrides = BTreeMap::new();
        overrides.insert(p_iid.to_string(), (0.90, 0.80));

        let app_high = appraise_barter_with_overrides(
            &db,
            pid,
            nid,
            &[p_iid],
            &[n_iid],
            BarterEvalOptions {
                eval_overrides: Some(&overrides),
                host_abs_season: None,
            },
        );
        assert!(app_high.ok);
        assert!(app_high.v_player_offered >= app_high.v_npc_ask);

        // With fodder-only override (0.0, -1.0), offered value drops below NPC ask.
        overrides.insert(p_iid.to_string(), (0.0, -1.0));
        let app_low = appraise_barter_with_overrides(
            &db,
            pid,
            nid,
            &[p_iid],
            &[n_iid],
            BarterEvalOptions {
                eval_overrides: Some(&overrides),
                host_abs_season: None,
            },
        );
        assert!(app_low.ok);
        assert!(app_low.v_player_offered < app_low.v_npc_ask);
        let rej = barter_commit_with_overrides(
            &mut db,
            pid,
            nid,
            &[p_iid],
            &[n_iid],
            BarterBoot::default(),
            BarterEvalOptions {
                eval_overrides: Some(&overrides),
                host_abs_season: None,
            },
        );
        assert!(!rej.ok);
        assert_eq!(rej.reason, "insufficient_offer");

        // Switch back to upgrade override -> commit succeeds with zero boot!
        overrides.insert(p_iid.to_string(), (0.90, 0.80));
        let ok = barter_commit_with_overrides(
            &mut db,
            pid,
            nid,
            &[p_iid],
            &[n_iid],
            BarterBoot::default(),
            BarterEvalOptions {
                eval_overrides: Some(&overrides),
                host_abs_season: None,
            },
        );
        assert!(ok.ok, "commit failed: {}", ok.reason);
        assert_eq!(ok.transferred_to_npc, vec![p_iid]);
        assert_eq!(ok.transferred_to_player, vec![n_iid]);
    }

    #[test]
    fn current_abs_season_unifies_year_season_i_and_host_fallback() {
        let mut db = WorldDb::new();
        assert_eq!(current_abs_season(&db, None), 0);
        assert_eq!(current_abs_season(&db, Some(802)), 802);

        let mut clock = sim_core::OrdMap::new();
        clock.insert("year".to_owned(), serde_json::json!(200));
        clock.insert("season".to_owned(), serde_json::json!(2));
        clock.insert("season_i".to_owned(), serde_json::json!(2));
        db.world.w_clock = Some(clock);
        assert_eq!(current_abs_season(&db, Some(5)), 802);
    }

    #[test]
    fn a_maj_1_sect_manual_leak_skips_same_sect_buyer_and_uses_host_clock() {
        let (mut db, pid, nid, _p_iid, n_iid) = make_barter_fixture();
        let l1 = sim_core::PlaceId::from_raw(1).expect("l1");
        db.upsert_place(
            l1,
            sim_data::PlaceRecord {
                id: l1.to_string(),
                name: "Neutral".to_owned(),
                sect_id: Some("s1".to_owned()),
                ..sim_data::PlaceRecord::default()
            },
        );
        let m1 = ItemId::from_raw(20).expect("i20");
        let mut manual = ItemRecord {
            id: m1.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("cong_phap".to_owned()),
            name: Some("Sect Sutra".to_owned()),
            tier: Some(2),
            grade: Some(3),
            value: Some(500.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        };
        manual
            .extras
            .insert("sect_owner_id".to_owned(), serde_json::json!("s99"));
        db.upsert_item(m1, manual.clone());
        if let Some(npc) = db.people.get_mut(nid) {
            npc.sect_id = Some("s99".to_owned());
        }
        let opts = BarterEvalOptions {
            eval_overrides: None,
            host_abs_season: Some(802),
        };
        let same = barter_commit_with_overrides(
            &mut db,
            pid,
            nid,
            &[m1],
            &[n_iid],
            BarterBoot::default(),
            opts,
        );
        assert!(same.ok, "same-sect barter failed: {}", same.reason);
        assert!(db.world.extras.get("w_manual_leaks").is_none());

        let m2 = ItemId::from_raw(21).expect("i21");
        manual.id = m2.to_string();
        db.upsert_item(m2, manual);
        if let Some(npc) = db.people.get_mut(nid) {
            npc.sect_id = Some("s2".to_owned());
        }
        let out = barter_commit_with_overrides(
            &mut db,
            pid,
            nid,
            &[m2],
            &[],
            BarterBoot::default(),
            opts,
        );
        assert!(out.ok, "outsider barter failed: {}", out.reason);
        let leaks = db
            .world
            .extras
            .get("w_manual_leaks")
            .and_then(|r| r.get("leaks"))
            .and_then(Value::as_array)
            .expect("leaks");
        assert_eq!(leaks.len(), 1);
        assert_eq!(leaks[0]["armed_year"], serde_json::json!(200));
        assert_eq!(leaks[0]["armed_season"], serde_json::json!(2));
    }
}
