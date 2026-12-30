//! Target-ID parsing, focus-rollover matching, adversary filtering, and pre-loop validation
//! split from `turn_leads.rs` / `turn_leads_exec.rs` (`RC-W6AR2-05`, `RC-W6AR2-06`).

use serde_json::Value;
use sim_api::{ExploreLeadDto, MissionContractDto};
use sim_core::{IdKey, PersonId, PlaceId};
use sim_data::PersonRecord;
use sim_state::{WorldDb, parse_prefixed_id};

use super::{
    EXTRA_GUARDED_CACHE_COOLDOWNS, build_local_explore_leads, build_local_mission_contracts_inner,
};
use crate::SimHost;

/// Returns `true` when `place_id`'s `guarded_cache` is still on cooldown at `abs_s` (`RC-W6AR2-05`).
#[must_use]
pub(crate) fn is_guarded_cache_on_cooldown(
    player: &PersonRecord,
    place_id: &str,
    abs_s: i64,
) -> bool {
    player
        .extras
        .get(EXTRA_GUARDED_CACHE_COOLDOWNS)
        .and_then(Value::as_object)
        .and_then(|m| m.get(place_id))
        .and_then(Value::as_i64)
        .is_some_and(|next_s| next_s > abs_s)
}

fn is_close_ally_of_player(
    db: &WorldDb,
    player_pid: PersonId,
    player: &PersonRecord,
    cand_pid: PersonId,
    cand_id: &str,
) -> bool {
    if player.spouse_id.as_deref() == Some(cand_id) || player.master_id.as_deref() == Some(cand_id)
    {
        return true;
    }
    let p_str = player_pid.to_string();
    db.ties_by_person(player_pid).iter().any(|&tid| {
        let Some(tie) = db.ties.get(tid) else {
            return false;
        };
        let other = if tie.a == p_str {
            tie.b.as_str()
        } else if tie.b == p_str {
            tie.a.as_str()
        } else {
            return false;
        };
        if other != cand_id && other.parse::<PersonId>().ok() != Some(cand_pid) {
            return false;
        }
        tie.pin
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|pin| {
                ["dao_lu", "ket_nghia", "su_do", "kin", "companion"]
                    .iter()
                    .any(|k| {
                        pin.get(*k)
                            .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
                    })
            })
    })
}

/// Finds nearby living NPC adversaries; when `hostile == true`, excludes same-sect members and
/// close allies (`dao_lu`, `ket_nghia`, `su_do`, `kin`, `companion`, `spouse_id`, `master_id`).
#[must_use]
pub(super) fn find_local_adversaries(
    db: &WorldDb,
    player_pid: PersonId,
    player: &PersonRecord,
    place_id: &str,
    region_id: Option<&str>,
    hostile: bool,
    limit: usize,
) -> Vec<PersonId> {
    let player_sect = player.sect_id.as_deref().filter(|s| !s.trim().is_empty());
    let mut cands: Vec<(u8, u64, u32, PersonId)> = Vec::new();
    for &pid in db.living() {
        if pid == player_pid {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast || p.is_player {
            continue;
        }
        if hostile
            && (player_sect.is_some_and(|s| p.sect_id.as_deref() == Some(s))
                || is_close_ally_of_player(db, player_pid, player, pid, &p.id))
        {
            continue;
        }
        let r_gap = (p.realm_index - player.realm_index).unsigned_abs();
        if r_gap > 1 {
            continue;
        }
        let p_loc = p.location_id.as_deref().unwrap_or("");
        let dist_tier = if !place_id.is_empty() && p_loc == place_id {
            0_u8
        } else if let Some(rid) = region_id
            && parse_prefixed_id::<PlaceId>("l", p_loc)
                .and_then(|lid| db.places.get(lid))
                .and_then(|pl| pl.region_id.as_deref())
                == Some(rid)
        {
            1_u8
        } else {
            2_u8
        };
        cands.push((dist_tier, r_gap, pid.get(), pid));
    }
    cands.sort_by_key(|t| (t.0, t.1, t.2));
    cands.into_iter().take(limit).map(|t| t.3).collect()
}

/// Parses `"lead:<place_id>:<abs_season>:<slot>"` into `(place_id, abs_season, slot)` (`RC-W6AR2-06`).
#[must_use]
pub(crate) fn parse_explore_lead_id(raw: &str) -> Option<(&str, i64, usize)> {
    let mut parts = raw.trim().split(':');
    if parts.next() != Some("lead") {
        return None;
    }
    let place = parts.next().filter(|s| !s.is_empty())?;
    let abs_s = parts.next()?.parse::<i64>().ok()?;
    let slot = parts.next()?.parse::<usize>().ok()?;
    parts.next().is_none().then_some((place, abs_s, slot))
}

/// Parses `"contract:<place_id>:<abs_season>:<slot>"` into `(place_id, abs_season, slot)` (`RC-W6AR2-06`).
#[must_use]
pub(crate) fn parse_contract_id(raw: &str) -> Option<(&str, i64, usize)> {
    let mut parts = raw.trim().split(':');
    if parts.next() != Some("contract") {
        return None;
    }
    let place = parts.next().filter(|s| !s.is_empty())?;
    let abs_s = parts.next()?.parse::<i64>().ok()?;
    let slot = parts.next()?.parse::<usize>().ok()?;
    parts.next().is_none().then_some((place, abs_s, slot))
}

pub(super) fn match_lead_for_target(
    host: &SimHost,
    pid: PersonId,
    raw: &str,
    allow_prev_season: bool,
) -> Result<ExploreLeadDto, (&'static str, String)> {
    let cur_loc = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    let Some((place, lead_abs, slot)) = parse_explore_lead_id(raw) else {
        return Err(("invalid_lead", format!("Unknown exploration lead '{raw}'.")));
    };
    if place != cur_loc {
        return Err((
            "not_at_place",
            "Travel to that location before exploring it.".to_owned(),
        ));
    }
    let cur_abs = i64::from(host.year) * 4 + i64::from(host.season);
    let leads = build_local_explore_leads(
        &host.db,
        host.game_data.as_deref(),
        pid,
        host.year,
        host.season,
    );
    if lead_abs == cur_abs
        && let Some(hit) = leads.iter().find(|l| l.lead_id == raw)
    {
        return Ok(hit.clone());
    }
    if allow_prev_season && lead_abs == cur_abs - 1 {
        let suffix = format!(":{slot}");
        if let Some(hit) = leads.iter().find(|l| l.lead_id.ends_with(&suffix)) {
            return Ok(hit.clone());
        }
    }
    Err((
        "invalid_lead",
        format!("Exploration lead '{raw}' is no longer available."),
    ))
}

pub(super) fn match_contract_for_target(
    host: &SimHost,
    pid: PersonId,
    raw: &str,
    allow_prev_season: bool,
    ignore_cap: bool,
) -> Result<MissionContractDto, (&'static str, String)> {
    let cur_loc = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    let Some((place, c_abs, slot)) = parse_contract_id(raw) else {
        return Err((
            "invalid_contract",
            format!("Unknown mission contract '{raw}'."),
        ));
    };
    if place != cur_loc {
        return Err((
            "not_at_place",
            "Travel to that location before accepting its contract.".to_owned(),
        ));
    }
    let cur_abs = i64::from(host.year) * 4 + i64::from(host.season);
    let contracts = build_local_mission_contracts_inner(
        &host.db,
        host.game_data.as_deref(),
        pid,
        host.year,
        host.season,
        ignore_cap,
    );
    if c_abs == cur_abs
        && let Some(hit) = contracts.iter().find(|c| c.contract_id == raw)
    {
        return Ok(hit.clone());
    }
    if allow_prev_season && c_abs == cur_abs - 1 {
        let suffix = format!(":{slot}");
        if let Some(hit) = contracts.iter().find(|c| c.contract_id.ends_with(&suffix)) {
            return Ok(hit.clone());
        }
    }
    Err((
        "invalid_contract",
        format!("Mission contract '{raw}' is no longer available."),
    ))
}

/// Validates an `Explore` `target_id` before rollover / before the step loop (`RC-W6AR2-06`).
pub(crate) fn validate_explore_target(
    host: &SimHost,
    pid: PersonId,
    target_id: Option<&str>,
    allow_prev_season: bool,
) -> Result<(), (&'static str, String)> {
    let Some(t) = target_id.map(str::trim).filter(|s| !s.is_empty()) else {
        return Ok(());
    };
    if t.starts_with("lead:") {
        let _ = match_lead_for_target(host, pid, t, allow_prev_season)?;
        return Ok(());
    }
    let cur_loc = host
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    if t != cur_loc {
        return Err((
            "not_at_place",
            "Travel to that location before exploring it.".to_owned(),
        ));
    }
    Ok(())
}

/// Validates a `Mission` `target_id` before rollover / before the step loop (`RC-W6AR2-06`).
pub(crate) fn validate_mission_target(
    host: &SimHost,
    pid: PersonId,
    target_id: Option<&str>,
    allow_prev_season: bool,
    ignore_cap: bool,
) -> Result<(), (&'static str, String)> {
    let Some(t) = target_id.map(str::trim).filter(|s| !s.is_empty()) else {
        return Ok(());
    };
    let _ = match_contract_for_target(host, pid, t, allow_prev_season, ignore_cap)?;
    Ok(())
}

pub(super) fn mission_cap_and_count(host: &SimHost, pid: PersonId) -> (i64, i64) {
    let max_per_year = host
        .game_data
        .as_deref()
        .and_then(|gd| {
            gd.session_actions
                .sections
                .get("mission")?
                .get("max_per_year")?
                .as_i64()
        })
        .unwrap_or(4)
        .max(1);
    let cur_cnt = host.db.people.get(pid).map_or(0, |p| {
        let yr = p
            .extras
            .get("mission_year")
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        if yr == i64::from(host.year) {
            p.extras
                .get("mission_count_year")
                .and_then(Value::as_i64)
                .unwrap_or(0)
        } else {
            0
        }
    });
    (cur_cnt, max_per_year)
}
