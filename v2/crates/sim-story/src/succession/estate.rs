//! Heir estate settlement: items, planted herbs, purse taxation, spirit beasts, and insect colonies.

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId, SimResult};
use sim_data::ItemRecord;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use super::{DEFAULT_ESTATE_TAX_RATE, DEFAULT_HEIRLOOM_MAX, DEFAULT_MISC_ITEM_CAP, heir_purse_cap};

/// Outcome of planning and settling a Continue-mode heir estate.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EstateSettlement {
    pub heirlooms_moved: usize,
    pub misc_moved: usize,
    pub heir_purse_received: f64,
    pub taxed_to_sink: f64,
    pub excluded_count: usize,
    pub switch_error: Option<String>,
}

/// Settles the dead predecessor's purse (50% estate tax + realm purse cap, excess routed cleanly
/// to a conserved active market pool via `MoneyLedger`) and transfers up to `3` heirlooms + `5` misc items.
pub fn settle_heir_estate(
    db: &mut WorldDb,
    old_pid: PersonId,
    new_pid: PersonId,
) -> EstateSettlement {
    let old_str = old_pid.to_string();
    let already_inherited = db.people.get(new_pid).is_some_and(|h| {
        let g = h.abode_grade.unwrap_or(0);
        let from_old =
            h.extras.get("abode_inherited_from").and_then(Value::as_str) == Some(old_str.as_str());
        g > 0 && from_old
    });
    let abode_inherited =
        already_inherited || super::abode::can_inherit_abode(db, old_pid, new_pid);
    settle_heir_estate_ex(db, old_pid, new_pid, abode_inherited)
}

/// Variant of [`settle_heir_estate`] accepting explicit `abode_inherited` state (`RC504-P1-24`).
pub fn settle_heir_estate_ex(
    db: &mut WorldDb,
    old_pid: PersonId,
    new_pid: PersonId,
    abode_inherited: bool,
) -> EstateSettlement {
    match settle_heir_estate_inner(db, old_pid, new_pid, abode_inherited, &[]) {
        Ok(out) => out,
        Err((mut out, err)) => {
            out.switch_error = Some(err.to_string());
            out
        }
    }
}

/// Fallible variant of [`settle_heir_estate_ex`] propagating `try_switch_player` and
/// fractional-remainder ledger errors (`RC16-4B-P0-01`, `IC-W16-M2-03`).
pub fn try_settle_heir_estate_ex(
    db: &mut WorldDb,
    old_pid: PersonId,
    new_pid: PersonId,
    abode_inherited: bool,
) -> SimResult<EstateSettlement> {
    try_settle_heir_estate_with_priorities(db, old_pid, new_pid, abode_inherited, &[])
}

/// Fallible variant of [`try_settle_heir_estate_ex`] prioritizing player-pinned
/// `priority_item_ids` (up to `DEFAULT_HEIRLOOM_MAX`) inside heirloom selection BEFORE
/// uninherited items are marked `lost = true` (`T-022`, `RC-003`, `RC24-018`).
pub fn try_settle_heir_estate_with_priorities(
    db: &mut WorldDb,
    old_pid: PersonId,
    new_pid: PersonId,
    abode_inherited: bool,
    priority_item_ids: &[ItemId],
) -> SimResult<EstateSettlement> {
    settle_heir_estate_inner(db, old_pid, new_pid, abode_inherited, priority_item_ids)
        .map_err(|(_, err)| err)
}

/// Read-only preflight validating predecessor, living non-beast heir, and player-switch readiness
/// before cloning or mutating any estate state (`T-022`, `RC-003`).
fn preflight_heir_settlement(db: &WorldDb, old_pid: PersonId, new_pid: PersonId) -> SimResult<()> {
    if db.people.get(old_pid).is_none() {
        return Err(sim_core::SimError::NotFound {
            kind: "person",
            id: old_pid.to_string(),
        });
    }
    if old_pid == new_pid {
        return Err(sim_core::SimError::Invariant {
            reason: format!(
                "heir '{new_pid}' cannot be the same person as predecessor '{old_pid}'"
            ),
        });
    }
    let heir = db
        .people
        .get(new_pid)
        .ok_or_else(|| sim_core::SimError::NotFound {
            kind: "person",
            id: new_pid.to_string(),
        })?;
    if !heir.alive {
        return Err(sim_core::SimError::Invariant {
            reason: format!("heir '{new_pid}' is not alive"),
        });
    }
    if heir.is_beast {
        return Err(sim_core::SimError::Invariant {
            reason: format!("heir '{new_pid}' is a spirit beast"),
        });
    }
    db.can_switch_player(Some(new_pid))
}

fn settle_heir_estate_inner(
    db: &mut WorldDb,
    old_pid: PersonId,
    new_pid: PersonId,
    abode_inherited: bool,
    priority_item_ids: &[ItemId],
) -> Result<EstateSettlement, (EstateSettlement, sim_core::SimError)> {
    if let Err(err) = preflight_heir_settlement(db, old_pid, new_pid) {
        return Err((EstateSettlement::default(), err));
    }
    let db_snap = db.clone();
    match settle_heir_estate_txn(db, old_pid, new_pid, abode_inherited, priority_item_ids) {
        Ok(out) => Ok(out),
        Err(err) => {
            *db = db_snap;
            Err((EstateSettlement::default(), err))
        }
    }
}

fn settle_heir_estate_txn(
    db: &mut WorldDb,
    old_pid: PersonId,
    new_pid: PersonId,
    abode_inherited: bool,
    priority_item_ids: &[ItemId],
) -> SimResult<EstateSettlement> {
    let mut out = EstateSettlement::default();
    let (heir_realm, heir_loc) = db
        .people
        .get(new_pid)
        .map_or((0, None), |p| (p.realm_index, p.location_id.clone()));
    let old_str = old_pid.to_string();
    let new_str = new_pid.to_string();

    let dead_equipped = equipped_item_ids(db, old_pid);

    // 1. Item partitioning with v1 exclusions (`session_succession.gd:1519-1558`) and 3/5 caps,
    // including global `ascension_ids` / `w_succession_escrow["ascension_heirlooms"]` (`RC15-4B-P3-10`, `RC16-4B-P1-03`).
    let mut item_ids: Vec<ItemId> = db.items_by_owner(&old_str).to_vec();
    let global_asc_ids = super::abode::collect_global_ascension_item_ids(db, &old_str);
    for aid in &global_asc_ids {
        if !item_ids.contains(aid) {
            item_ids.push(*aid);
        }
    }
    let mut dedup_pins: Vec<ItemId> = Vec::new();
    for &pin_id in priority_item_ids {
        if !dedup_pins.contains(&pin_id) {
            dedup_pins.push(pin_id);
        }
    }
    let mut heirlooms: Vec<(u8, usize, i64, i64, String, ItemId)> = Vec::new();
    let mut misc: Vec<(usize, i64, f64, String, ItemId)> = Vec::new();
    for iid in item_ids {
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if it.bound.unwrap_or(false)
            || it.lost.unwrap_or(false)
            || it.consigned.unwrap_or(false)
            || it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
        {
            out.excluded_count += 1;
            continue;
        }
        let kind = it.kind.as_deref().unwrap_or("");
        let is_bt = is_breakthrough_item(it);
        let is_planted = kind == "herb" && super::abode::is_planted_herb(it);
        let tier_too_high =
            matches!(kind, "cong_phap" | "manual") && it.tier.unwrap_or(0) > heir_realm + 1;
        if is_bt || tier_too_high {
            out.excluded_count += 1;
            continue;
        }
        if is_planted {
            if !abode_inherited {
                out.excluded_count += 1;
            }
            continue;
        }
        let is_asc = global_asc_ids.contains(&iid)
            || it
                .extras
                .get("ascension_heirloom")
                .and_then(Value::as_bool)
                .unwrap_or(false);
        let is_named = kind == "artifact"
            && (it.named.as_deref().is_some_and(|s| !s.is_empty())
                || it
                    .extras
                    .get("named_id")
                    .and_then(Value::as_str)
                    .is_some_and(|s| !s.is_empty())
                || it.unique.unwrap_or(false));
        let is_phu = kind == "phu_bao"
            || it.is_phu_bao.unwrap_or(false)
            || it
                .tags
                .as_ref()
                .and_then(Value::as_array)
                .is_some_and(|arr| arr.iter().any(|t| t.as_str() == Some("phu_bao")));
        let is_eq = dead_equipped.iter().any(|e| e == &it.id);
        let pin_pos = dedup_pins.iter().position(|&id| id == iid);
        let natural_priority = if is_asc {
            4
        } else if is_named {
            3
        } else if is_phu {
            2
        } else if is_eq {
            1
        } else {
            0
        };
        let tier = it.tier.unwrap_or(0);
        let rarity = it.rarity.unwrap_or(1);
        let val = it.value.unwrap_or(0.0);
        if let Some(pidx) = pin_pos {
            heirlooms.push((5, pidx, tier, rarity, it.id.clone(), iid));
        } else if natural_priority > 0 {
            heirlooms.push((
                natural_priority,
                usize::MAX,
                tier,
                rarity,
                it.id.clone(),
                iid,
            ));
        } else {
            misc.push((usize::MAX, rarity, val, it.id.clone(), iid));
        }
    }
    heirlooms.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| a.1.cmp(&b.1))
            .then_with(|| b.2.cmp(&a.2))
            .then_with(|| b.3.cmp(&a.3))
            .then_with(|| a.4.cmp(&b.4))
    });
    // Overflow pinned items beyond `DEFAULT_HEIRLOOM_MAX` stay eligible for misc slots in pin order.
    let mut moved_ids: Vec<ItemId> = Vec::new();
    for (idx, (prio, pidx, _, rarity, id_str, iid)) in heirlooms.into_iter().enumerate() {
        if idx < DEFAULT_HEIRLOOM_MAX {
            if db.set_item_owner(iid, Some(new_str.clone())).is_ok() {
                out.heirlooms_moved += 1;
                moved_ids.push(iid);
            }
        } else if prio == 5 {
            let val = db.items.get(iid).and_then(|it| it.value).unwrap_or(0.0);
            misc.push((pidx, rarity, val, id_str, iid));
        }
    }
    misc.sort_by(|a, b| {
        a.0.cmp(&b.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| b.2.total_cmp(&a.2))
            .then_with(|| a.3.cmp(&b.3))
    });
    for (_, _, _, _, iid) in misc.into_iter().take(DEFAULT_MISC_ITEM_CAP) {
        if db.set_item_owner(iid, Some(new_str.clone())).is_ok() {
            out.misc_moved += 1;
            moved_ids.push(iid);
        }
    }
    // Clear one-shot global ascension escrow keys so Gen 3+ cannot steal sold/gifted heirlooms (`RC16-4B-P1-03`).
    super::abode::clear_ascension_escrow(db);

    // Dispose non-inherited predecessor items (`RC04-P0-11`, `RC15-4B-P2-11`, `RC15-4B-P2-19`, `RC16-4B-P1-01`, `RC16-4B-P2-10`):
    // NEVER mark `consigned`, `bound`, or pre-existing `destroyed_year` items `lost = true`;
    // un-inherited breakthrough items (including planted breakthrough herbs) ARE disposed on predecessor death,
    // and non-bound disposed items move to `death_place_id` (or `None`) without stamping `destroyed_year`.
    let heir_eq = equipped_item_ids(db, new_pid);
    let max_plots = if abode_inherited {
        super::abode::heir_plot_cap(db, new_pid, &heir_eq)
    } else {
        0
    };
    let mut used_plots: Vec<i64> = Vec::new();
    let mut non_numeric_planted = 0_usize;
    if max_plots > 0 {
        for &hiid in db.items_by_owner(&new_str) {
            if let Some(hit) = db.items.get(hiid)
                && hit.kind.as_deref() == Some("herb")
                && super::abode::is_planted_herb(hit)
            {
                if let Some(p) = super::abode::planted_plot_index(hit) {
                    if p < max_plots as i64 && !used_plots.contains(&p) {
                        used_plots.push(p);
                    }
                } else {
                    non_numeric_planted += 1;
                }
            }
        }
        // Reserve one free slot per non-numeric planted plot so inherited herbs never collide (`RC4B-P3-09`).
        for _ in 0..non_numeric_planted {
            if let Some(slot) = (0..max_plots as i64).find(|p| !used_plots.contains(p)) {
                used_plots.push(slot);
            } else {
                break;
            }
        }
    }
    let remaining_items: Vec<ItemId> = db.items_by_owner(&old_str).to_vec();
    let death_place_id: Option<String> = db
        .people
        .get(old_pid)
        .and_then(|p| p.location_id.as_deref())
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    for iid in remaining_items {
        if moved_ids.contains(&iid) {
            continue;
        }
        let Some(it_snap) = db.items.get(iid).cloned() else {
            continue;
        };
        if it_snap.lost.unwrap_or(false)
            || it_snap.consigned.unwrap_or(false)
            || it_snap.bound.unwrap_or(false)
            || it_snap
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
        {
            continue;
        }
        if it_snap.kind.as_deref() == Some("herb")
            && super::abode::is_planted_herb(&it_snap)
            && !is_breakthrough_item(&it_snap)
            && abode_inherited
        {
            if used_plots.len() < max_plots {
                let next_plot = (0..max_plots as i64)
                    .find(|p| !used_plots.contains(p))
                    .unwrap_or(0);
                if db.set_item_owner(iid, Some(new_str.clone())).is_ok() {
                    if let Some(it) = db.items.get_mut(iid) {
                        it.plot = Some(json!(next_plot));
                    }
                    used_plots.push(next_plot);
                    continue;
                }
            } else {
                out.excluded_count += 1;
            }
        }
        let _ = db.set_item_owner(iid, death_place_id.clone());
        if let Some(it) = db.items.get_mut(iid) {
            it.lost = Some(true);
            it.lost_since = None;
            it.extras
                .insert("lost_reason".to_owned(), json!("predecessor_death"));
        }
    }

    // 2. Estate tax (50%) + realm purse cap: excess circulates to an active market pool when
    // available, or burns cleanly via `MoneyCause::Custom("estate_tax")` (zero phantom Stash —
    // `T-022`, `RC-003`, `linh-thach-money-only.md`).
    let old_loc = db
        .people
        .get(old_pid)
        .and_then(|p| p.location_id.as_deref())
        .map(str::to_owned);
    let old_sink_mk: Option<MarketKey> =
        crate::quests::stage_items::resolve_active_market_fallback(db, old_loc.as_deref())
            .map(MarketKey);
    let old_holder = if db.ledger.player_id() == Some(old_pid) {
        Holder::Player
    } else {
        Holder::Npc(old_pid)
    };
    let heir_holder = if db.ledger.player_id() == Some(new_pid) {
        Holder::Player
    } else {
        Holder::Npc(new_pid)
    };
    if old_holder == Holder::Player {
        let frac_cause = if old_sink_mk.is_some() {
            MoneyCause::Moved("estate_frac_settle".to_owned())
        } else {
            MoneyCause::Custom("estate_frac_settle".to_owned())
        };
        let frac = db
            .ledger
            .settle_player_fractional_remainder(old_sink_mk.as_ref(), &frac_cause)?;
        out.taxed_to_sink += frac;
    }
    let purse_dead = db.ledger.balance(&old_holder).max(0.0);
    if purse_dead > 0.0 {
        let after_tax = (purse_dead * (1.0 - DEFAULT_ESTATE_TAX_RATE))
            .floor()
            .max(0.0);
        let cap = heir_purse_cap(heir_realm);
        let heir_share = after_tax.min(cap).min(purse_dead);
        let tax_excess = (purse_dead - heir_share).max(0.0);
        if heir_share > 0.0 {
            out.heir_purse_received = db.ledger.transfer(
                &old_holder,
                &heir_holder,
                heir_share,
                &MoneyCause::Moved("estate_inheritance".to_owned()),
            )?;
        }
        if tax_excess > 0.0 {
            out.taxed_to_sink += match old_sink_mk.as_ref() {
                Some(mk) => db.ledger.transfer(
                    &old_holder,
                    &Holder::Pool(mk.clone()),
                    tax_excess,
                    &MoneyCause::Moved("estate_tax".to_owned()),
                )?,
                None => db.ledger.burn(
                    &old_holder,
                    tax_excess,
                    &MoneyCause::Custom("estate_tax".to_owned()),
                )?,
            };
        }
    }

    // 3. Mark predecessor as `prior_player`, settle stale reattune flags, clear equipped slots,
    // capture beasts and insect colonies (`RC504-P1-23`, `RC15-4B-P1-09`, `RC15-4B-P3-10`).
    for _ in 0..8 {
        if super::abode::settle_abode_reattune(db, old_pid) {
            break;
        }
        let still = db.people.get(old_pid).is_some_and(|p| {
            p.extras
                .get("abode_reattune_needed")
                .and_then(Value::as_bool)
                .unwrap_or(false)
                || p.extras
                    .get("abode_reattune_seasons")
                    .and_then(Value::as_i64)
                    .unwrap_or(0)
                    > 0
        });
        if !still {
            break;
        }
    }
    let mut prev_beast_ids: Vec<PersonId> = Vec::new();
    let (prev_beasts_raw, prev_colonies_raw) = db
        .people
        .get_mut(old_pid)
        .map(|old| {
            old.equipped = None;
            old.equip_slots = None;
            old.extras.insert("prior_player".to_owned(), json!(true));
            (std::mem::take(&mut old.beasts), old.insect_colonies.take())
        })
        .unwrap_or_default();
    for raw_val in prev_beasts_raw {
        if let Some(raw_id) = raw_val.as_str()
            && let Ok(bid) = raw_id.parse::<PersonId>()
            && !prev_beast_ids.contains(&bid)
        {
            prev_beast_ids.push(bid);
        }
    }
    // Union with any living owned spirit beasts whose `owner_id == old_pid` (`RC6-04-P2-20`).
    for (pid, p) in db.people.iter() {
        if p.alive
            && p.is_beast
            && p.owner_id.as_deref() == Some(old_str.as_str())
            && !prev_beast_ids.contains(&pid)
        {
            prev_beast_ids.push(pid);
        }
    }
    let held_natal_beast_id = db
        .people
        .get(old_pid)
        .and_then(|p| p.extras.get("natal_beast_id").and_then(Value::as_str))
        .unwrap_or("")
        .to_owned();

    // 4. Switch active player via `db.try_switch_player` (`RC504-P1-23`, `RC16-4B-P0-01`, `IC-W16-M2-03`),
    // then settle any fractional NPC remainder on the promoted `Holder::Player` and sweep dead dust.
    db.try_switch_player(Some(new_pid))?;
    let heir_sink_mk: Option<MarketKey> =
        crate::quests::stage_items::resolve_active_market_fallback(db, heir_loc.as_deref())
            .map(MarketKey)
            .or_else(|| old_sink_mk.clone());
    let promote_cause = if heir_sink_mk.is_some() {
        MoneyCause::Moved("heir_promote_frac_settle".to_owned())
    } else {
        MoneyCause::Custom("heir_promote_frac_settle".to_owned())
    };
    db.ledger
        .settle_player_fractional_remainder(heir_sink_mk.as_ref(), &promote_cause)?;
    if old_pid != new_pid {
        let dead_rem = db.ledger.balance(&Holder::Npc(old_pid));
        if dead_rem > 0.0 {
            out.taxed_to_sink += match old_sink_mk.as_ref() {
                Some(mk) => db.ledger.transfer(
                    &Holder::Npc(old_pid),
                    &Holder::Pool(mk.clone()),
                    dead_rem,
                    &MoneyCause::Moved("estate_tax_dust".to_owned()),
                )?,
                None => db.ledger.burn(
                    &Holder::Npc(old_pid),
                    dead_rem,
                    &MoneyCause::Custom("estate_tax".to_owned()),
                )?,
            };
        }
    }

    // 5. Reset per-life typed progression fields on the heir and transfer eligible beasts (`session_succession.gd:1737-1806`).
    let max_inherit_realm = (heir_realm + 1).clamp(0, 4);
    let mut existing_heir_beasts: Vec<String> = Vec::new();
    let prev_heir_beasts = db
        .people
        .get_mut(new_pid)
        .map(|h| std::mem::take(&mut h.beasts))
        .unwrap_or_default();
    for raw_val in prev_heir_beasts {
        let Some(raw_id) = raw_val.as_str() else {
            continue;
        };
        let Ok(bid) = raw_id.parse::<PersonId>() else {
            continue;
        };
        if db
            .people
            .get(bid)
            .is_some_and(|b| b.alive && b.owner_id.as_deref() == Some(new_str.as_str()))
            && !existing_heir_beasts.iter().any(|s| s == raw_id)
        {
            existing_heir_beasts.push(raw_id.to_owned());
        }
    }
    let total_slots = super::abode::heir_beast_slots_cap(db, new_pid, &heir_eq);
    let free_slots = total_slots.saturating_sub(existing_heir_beasts.len());
    let mut eligible_beasts: Vec<(bool, i64, i64, f64, String, PersonId)> = Vec::new();
    let mut release_beasts: Vec<PersonId> = Vec::new();
    for bid in prev_beast_ids {
        let Some(b) = db.people.get(bid) else {
            continue;
        };
        if !b.alive || !b.is_beast {
            continue;
        }
        let raw_id = bid.to_string();
        if b.realm_index <= max_inherit_realm {
            let is_nat = (!held_natal_beast_id.is_empty() && raw_id == held_natal_beast_id)
                || b.is_natal.unwrap_or(false);
            eligible_beasts.push((
                is_nat,
                b.realm_index,
                b.stage,
                b.bond_years.unwrap_or(0.0),
                raw_id,
                bid,
            ));
        } else {
            release_beasts.push(bid);
        }
    }
    eligible_beasts.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| b.2.cmp(&a.2))
            .then_with(|| b.3.total_cmp(&a.3))
            .then_with(|| a.4.cmp(&b.4))
    });
    let heir_place_id = heir_loc
        .as_deref()
        .and_then(crate::data_cache::parse_place_id_any);
    let mut relocate_beasts: Vec<PersonId> = Vec::new();
    for (idx, (_, _, _, _, bid_str, bid)) in eligible_beasts.into_iter().enumerate() {
        if idx < free_slots {
            if let Some(b) = db.people.get_mut(bid) {
                b.owner_id = Some(new_str.clone());
                b.is_natal = Some(false);
                b.bond_years = Some(0.0);
                b.loyalty = Some(60.0);
                b.active_in_combat = Some(true);
            }
            relocate_beasts.push(bid);
            if !existing_heir_beasts.contains(&bid_str) {
                existing_heir_beasts.push(bid_str);
            }
        } else {
            release_beasts.push(bid);
        }
    }
    // Relocate inherited beasts exclusively via `db.set_person_location` so `by_place`/`by_province` stay consistent (`RC6-04-P0-08`).
    for bid in relocate_beasts {
        let _ = db.set_person_location(bid, heir_place_id);
    }
    for bid in release_beasts {
        if let Some(b) = db.people.get_mut(bid) {
            b.owner_id = None;
            b.is_natal = Some(false);
            b.bond_years = Some(0.0);
        }
    }
    if let Some(heir) = db.people.get_mut(new_pid) {
        heir.breakthrough_ages = None;
        heir.hoa_than_root_tier = None;
        heir.player_milestones = None;
        heir.beasts = existing_heir_beasts
            .into_iter()
            .map(Value::String)
            .collect();
        heir.extras
            .insert("start_realm_this_life".to_owned(), json!(heir_realm));
    }
    super::abode::scrub_succession_extras(db, old_pid, new_pid);

    // 6. Inherit eligible & over-realm heirloom spirit insect colonies (`RC15-4B-P1-09`).
    super::abode::inherit_insect_colonies(db, new_pid, prev_colonies_raw, max_inherit_realm);

    Ok(out)
}

fn equipped_item_ids(db: &WorldDb, pid: PersonId) -> Vec<String> {
    let Some(p) = db.people.get(pid) else {
        return Vec::new();
    };
    let mut out = Vec::new();
    match p.equipped.as_ref() {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(s) = v.as_str() {
                    out.push(s.to_owned());
                }
            }
        }
        Some(Value::Object(map)) => {
            for v in map.values() {
                if let Some(s) = v.as_str() {
                    out.push(s.to_owned());
                }
            }
        }
        _ => {}
    }
    // Include items equipped exclusively in `p.equip_slots` (`RC6-04-P1-35`).
    if let Some(slots) = p.equip_slots.as_ref() {
        for v in slots.values() {
            if !v.is_empty() && !out.iter().any(|e| e == v) {
                out.push(v.clone());
            }
        }
    }
    out
}

fn item_template_key(it: &ItemRecord) -> &str {
    it.template_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| it.template.as_ref().and_then(Value::as_str))
        .unwrap_or("")
}

fn is_breakthrough_item(it: &ItemRecord) -> bool {
    let kind = it.kind.as_deref().unwrap_or("");
    let tpl = item_template_key(it);
    if kind == "herb" {
        let cached = crate::data_cache::story_data();
        let main_herbs = crate::story_facts::breakthrough_main_herbs(&cached.facts.rules);
        return !tpl.is_empty() && main_herbs.iter().any(|h| h == tpl);
    }
    if !matches!(kind, "pill" | "talisman") {
        return false;
    }
    if matches!(
        tpl,
        "truc_co_dan" | "ngung_nguyen_dan" | "hoa_anh_dan" | "hoa_than_dan" | "pha_canh"
    ) || tpl.contains("breakthrough")
        || tpl.contains("truc_co")
        || tpl.contains("ket_dan")
        || tpl.contains("ngung_nguyen")
        || tpl.contains("hoa_anh")
        || tpl.contains("hoa_than")
        || tpl.contains("pha_canh")
    {
        return true;
    }
    if kind == "pill" {
        if it
            .effects
            .as_ref()
            .and_then(|v| v.get("type"))
            .and_then(Value::as_str)
            == Some("breakthrough")
            || it
                .extras
                .get("effect")
                .and_then(|v| v.get("type"))
                .and_then(Value::as_str)
                == Some("breakthrough")
        {
            return true;
        }
        if !tpl.is_empty()
            && let Some(cached) = crate::data_cache::get_cached_story_data()
            && let Some(rec) = cached.facts.rules.items_recipes.recipes.get_by_key(tpl)
            && rec.effect.get("type").and_then(sim_data::DataVal::as_str) == Some("breakthrough")
        {
            return true;
        }
    }
    if kind == "talisman"
        && !tpl.is_empty()
        && let Some(cached) = crate::data_cache::get_cached_story_data()
        && let Some(td) = cached
            .facts
            .rules
            .crafting_talismans
            .talismans
            .get_by_key(tpl)
        && td.use_kind == "breakthrough"
    {
        return true;
    }
    false
}
