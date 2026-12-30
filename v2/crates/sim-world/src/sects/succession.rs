//! Sect leadership succession, dissolution, head challenges, and succession claims.

use serde_json::{Value, json};
use sim_core::{EventId, PersonId, SectId, SimError, SimResult};
use sim_data::EventRecord;
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use crate::sects::members::{detach_member, sync_rank_transition};

#[path = "succession_cfg.rs"]
mod cfg;
#[path = "succession_trial.rs"]
mod trial;

pub use cfg::{SuccessionConfig, canonical_ladder_rank, init_succession_config_from_gd};
use cfg::{abs_season_of, current_cfg};
use trial::find_eligible_player_for_opp;
pub use trial::{
    challenge_sect_head, challenge_sect_head_with_cfg, challenge_sect_head_with_cfg_and_duel,
    challenge_sect_head_with_duel, claim_sect_succession, claim_sect_succession_with_cfg,
    pick_successor, pick_successor_with_cfg,
};

fn dissolve_minor_sect(db: &mut WorldDb, sect_id: SectId, year: i32, season: u32) {
    let sid_s = sect_id.to_string();
    let (lord_opt, region_opt) = db
        .sects
        .get(sect_id)
        .map_or((None, None), |s| (s.lord_id.clone(), s.region_id.clone()));
    let active_lord = lord_opt
        .as_deref()
        .and_then(|l| l.parse::<SectId>().ok())
        .filter(|&lid| {
            lid != sect_id && db.sects.get(lid).is_some_and(crate::sects::is_sect_active)
        });
    let dest_sid_s = active_lord.map(|l| l.to_string());

    let opps =
        super::wars_ledger::archive_all_wars_for_sect(db, sect_id, "dissolved", (year, season));
    for opp in opps {
        if let Some(os) = db.sects.get_mut(opp) {
            crate::sects::wars::wars_state_remove_war(os, &sid_s);
            if let Some(Value::Object(rel)) = os.relation.as_mut()
                && rel.get(&sid_s).and_then(Value::as_str) == Some("war")
            {
                rel.insert(sid_s.clone(), Value::String("peace".to_owned()));
            }
        }
    }

    let mut moved_places = Vec::new();
    for (_, pl) in db.places.iter_mut() {
        let mut changed = false;
        if pl.holder.as_ref().and_then(Value::as_str) == Some(sid_s.as_str()) {
            pl.holder = dest_sid_s.clone().map(Value::String);
            changed = true;
        }
        if pl.territory.as_ref().and_then(Value::as_str) == Some(sid_s.as_str()) {
            pl.territory = dest_sid_s.clone().map(Value::String);
        }
        if changed {
            moved_places.push(pl.id.clone());
        }
    }
    let to_sid_s = dest_sid_s.unwrap_or_default();
    for pid_s in moved_places {
        crate::provinces::great_projects::on_holder_changed(db, &pid_s, &sid_s, &to_sid_s, false);
    }
    crate::sects::wars::reattach_fallen_markets(db, &sid_s, &to_sid_s);

    let bal = db.ledger.balance(&Holder::Sect(sect_id)).max(0.0);
    if bal > 0.0 {
        let mut rem = bal;
        if let Some(lid) = active_lord {
            let moved = db
                .ledger
                .transfer(
                    &Holder::Sect(sect_id),
                    &Holder::Sect(lid),
                    rem,
                    &MoneyCause::Moved("sect_dissolved".to_owned()),
                )
                .unwrap_or(0.0);
            rem = (rem - moved).max(0.0);
        }
        if rem > 0.0 {
            // Fix `RC6-03-P1-16`: `region.holder` stores bare `"s1"` (strip optional `"mk:"`, never wipe bare IDs).
            let raw_holder = region_opt
                .as_deref()
                .and_then(|r| r.parse::<sim_core::RegionId>().ok())
                .and_then(|rid| db.regions.get(rid))
                .and_then(|r| r.holder.as_ref()?.as_str())
                .unwrap_or("");
            let reg_holder = raw_holder.strip_prefix("mk:").unwrap_or(raw_holder);
            let mk_s = format!("mk:{reg_holder}");
            if !reg_holder.is_empty() && db.markets.contains_key(&mk_s) {
                let moved = db
                    .ledger
                    .transfer(
                        &Holder::Sect(sect_id),
                        &Holder::Pool(MarketKey(reg_holder.to_owned())),
                        rem,
                        &MoneyCause::Moved("sect_dissolved".to_owned()),
                    )
                    .unwrap_or(0.0);
                rem = (rem - moved).max(0.0);
            }
        }
        if rem > 0.0 {
            let _ = db.ledger.burn(
                &Holder::Sect(sect_id),
                rem,
                &MoneyCause::Custom("sect_dissolved".to_owned()),
            );
        }
    }

    if let Some(sect) = db.sects.get_mut(sect_id) {
        sect.status = Some("fallen".to_owned());
        sect.state = Some("fallen".to_owned());
        sect.leader_id = None;
        sect.wars = Some(Value::Array(Vec::new()));
        sect.fell_year = Some(i64::from(year));
        sect.cause = Some("dissolved".to_owned());
        sect.extras.shift_remove("pending_head_succession");
        sect.extras.shift_remove("regency");
    }
}

/// Logs a structured `sect_succession` event record.
pub fn record_sect_succession_change(
    db: &mut WorldDb,
    sect_id: SectId,
    old_leader: Option<PersonId>,
    new_leader: Option<PersonId>,
    cause: &str,
    year: i32,
    season: u32,
) -> Option<EventId> {
    let raw = db.alloc_id("events");
    let eid = EventId::from_u32(raw)?;
    let mut people = Vec::new();
    if let Some(old) = old_leader {
        people.push(json!(old.to_string()));
    }
    if let Some(new) = new_leader {
        people.push(json!(new.to_string()));
    }
    let sect_name = db
        .sects
        .get(sect_id)
        .map_or_else(|| sect_id.to_string(), |s| s.name.clone());
    let (cause_en, cause_vi) = match cause {
        "leader_death" => ("passing of the former head", "tông chủ cũ qua đời"),
        "leader_vacant_repair" => ("filling a vacant seat", "lấp ghế tông chủ bỏ trống"),
        "challenge" => ("a leadership challenge", "tỉ thí đoạt vị"),
        "claim_vacant" | "succession_claim" => ("claiming a vacant seat", "tiếp quản ghế trống"),
        _ => (cause, cause),
    };
    let en = format!("Succession in {sect_name}: {cause_en}.");
    let vi = format!("{sect_name} đổi tông chủ: {cause_vi}.");
    let rec = EventRecord {
        id: eid.to_string(),
        year: i64::from(year),
        season: i64::from(season),
        event_type: Some("sect_succession".to_owned()),
        kind: Some(cause.to_owned()),
        text_params: Some(crate::bilingual::text_params(&en, &vi)),
        text: en,
        news: Some(true),
        people,
        data: Some(json!({
            "sect_id": sect_id.to_string(),
            "old_leader": old_leader.map(|p| p.to_string()).unwrap_or_default(),
            "new_leader": new_leader.map(|p| p.to_string()).unwrap_or_default(),
            "cause": cause,
            "text_vi": vi,
        })),
        ..EventRecord::default()
    };
    db.upsert_event(eid, rec);
    Some(eid)
}

/// Forces leadership transition on `sect_id` to `new_leader` (or picks best successor if `None`).
pub fn force_succession(
    db: &mut WorldDb,
    sect_id: SectId,
    new_leader: Option<PersonId>,
    cause: &str,
    year: i32,
    season: u32,
) -> SimResult<Option<PersonId>> {
    let cfg = current_cfg();
    force_succession_from_with_cfg(db, sect_id, new_leader, None, cause, (year, season), &cfg)
}

/// Forces leadership transition on `sect_id` preserving explicit `previous_leader` provenance
/// even when `sect.leader_id` was already cleared by [`detach_member`] (`T-066`).
pub fn force_succession_from(
    db: &mut WorldDb,
    sect_id: SectId,
    new_leader: Option<PersonId>,
    previous_leader: Option<PersonId>,
    cause: &str,
    year: i32,
    season: u32,
) -> SimResult<Option<PersonId>> {
    let cfg = current_cfg();
    force_succession_from_with_cfg(
        db,
        sect_id,
        new_leader,
        previous_leader,
        cause,
        (year, season),
        &cfg,
    )
}

/// Forces leadership transition on `sect_id` using an explicit [`SuccessionConfig`],
/// emitting the full oracle `pending_head_succession` schema (`RC6-03-P1-15`).
pub fn force_succession_with_cfg(
    db: &mut WorldDb,
    sect_id: SectId,
    new_leader: Option<PersonId>,
    cause: &str,
    year: i32,
    season: u32,
    cfg: &SuccessionConfig,
) -> SimResult<Option<PersonId>> {
    force_succession_from_with_cfg(db, sect_id, new_leader, None, cause, (year, season), cfg)
}

/// Forces leadership transition on `sect_id` with explicit [`SuccessionConfig`] and optional
/// `previous_leader` provenance (`T-066`, `RC6-03-P1-15`).
pub fn force_succession_from_with_cfg(
    db: &mut WorldDb,
    sect_id: SectId,
    new_leader: Option<PersonId>,
    previous_leader: Option<PersonId>,
    cause: &str,
    when: (i32, u32),
    cfg: &SuccessionConfig,
) -> SimResult<Option<PersonId>> {
    let (year, season) = when;
    let Some((sect_active, sect_leader)) = db.sects.get(sect_id).map(|s| {
        (
            crate::sects::is_sect_active(s),
            s.leader_id
                .as_deref()
                .and_then(|l| l.parse::<PersonId>().ok()),
        )
    }) else {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    };
    let old_leader = previous_leader.or(sect_leader);
    if !sect_active {
        return Err(SimError::Invariant {
            reason: format!("sect {sect_id} is not active"),
        });
    }
    let sid_s = sect_id.to_string();
    if let Some(explicit) = new_leader
        && !db
            .people
            .get(explicit)
            .is_some_and(|p| p.alive && !p.is_beast)
    {
        return Err(SimError::Invariant {
            reason: format!("successor {explicit} is not an eligible living cultivator"),
        });
    }
    let chosen = new_leader.or_else(|| pick_successor_with_cfg(db, sect_id, old_leader, cfg));
    let abs_s = abs_season_of(year, season);
    let elig_player = find_eligible_player_for_opp(db, sect_id, old_leader, cfg);
    if let Some(old) = old_leader
        && Some(old) != chosen
        && db
            .people
            .get(old)
            .is_some_and(|p| p.alive && !p.is_beast && p.sect_id.as_deref() == Some(sid_s.as_str()))
    {
        let old_s = old.to_string();
        let was_interim = cause == "succession_claim"
            || db
                .people
                .get(old)
                .is_some_and(|p| p.authored_rank.as_deref() == Some("interim_head"))
            || db.sects.get(sect_id).is_some_and(|s| {
                s.extras.get("interim_leader").and_then(Value::as_str) == Some(old_s.as_str())
                    || s.extras
                        .get("pending_head_succession")
                        .and_then(|o| o.get("contender_id"))
                        .and_then(Value::as_str)
                        == Some(old_s.as_str())
            });
        let _ = sync_rank_transition(db, old, Some(sect_id), Some("truong_lao"));
        if !was_interim && let Some(op) = db.people.get_mut(old) {
            op.authored_rank = Some("retired_head".to_owned());
        }
    }
    if let Some(next) = chosen {
        let next_s = next.to_string();
        let prev_sect = db.people.get(next).and_then(|p| p.parsed_sect_id());
        let mut vacate_prev: Option<SectId> = None;
        if let Some(prev) = prev_sect
            && prev != sect_id
        {
            let out = detach_member(db, prev, next, Some((sect_id, "tong_chu")), false)?;
            if out.was_leader && out.sect_active {
                vacate_prev = Some(prev);
            }
        } else {
            sync_rank_transition(db, next, Some(sect_id), Some("tong_chu"))?;
            if let Some(sect) = db.sects.get_mut(sect_id)
                && !sect.members.contains(&next_s)
            {
                sect.members.push(next_s);
            }
        }
        if let Some(prev) = vacate_prev {
            let _ = force_succession_from_with_cfg(
                db,
                prev,
                None,
                Some(next),
                "leader_left",
                (year, season),
                cfg,
            );
        }
    }
    if let Some(sect) = db.sects.get_mut(sect_id) {
        sect.leader_id = chosen.map(|p| p.to_string());
    }
    let build_opp = |elig_pid: PersonId| {
        json!({
            "status": "open",
            "sect_id": sid_s,
            "player_id": elig_pid.to_string(),
            "previous_leader_id": old_leader.map(|p| p.to_string()).unwrap_or_default(),
            "contender_id": chosen.map(|p| p.to_string()).unwrap_or_default(),
            "reason": cause,
            "cause": cause,
            "opened_season": abs_s,
            "expires_season": abs_s + cfg.opportunity_seasons,
        })
    };
    if chosen.is_none() {
        let already_regency = db.sects.get(sect_id).is_some_and(|s| {
            s.extras
                .get("regency")
                .and_then(Value::as_bool)
                .unwrap_or(false)
        });
        if old_leader.is_none() && already_regency {
            return Ok(None);
        }
        let living_members = db
            .by_sect(sect_id)
            .iter()
            .filter(|&&pid| db.people.get(pid).is_some_and(|p| p.alive && !p.is_beast))
            .count();
        let is_minor = db
            .sects
            .get(sect_id)
            .is_some_and(|s| s.kind.as_deref() == Some("minor"));
        if is_minor && living_members == 0 {
            dissolve_minor_sect(db, sect_id, year, season);
            let _ =
                record_sect_succession_change(db, sect_id, old_leader, None, cause, year, season);
            return Ok(None);
        }
        if let Some(sect) = db.sects.get_mut(sect_id) {
            sect.extras.insert("regency".to_owned(), Value::Bool(true));
            if let Some(elig_pid) = elig_player {
                sect.extras
                    .insert("pending_head_succession".to_owned(), build_opp(elig_pid));
            } else {
                sect.extras.shift_remove("pending_head_succession");
            }
        }
    } else if let Some(sect) = db.sects.get_mut(sect_id) {
        sect.extras.shift_remove("regency");
        if new_leader.is_none()
            && let Some(elig_pid) = elig_player
            && Some(elig_pid) != chosen
        {
            sect.extras
                .insert("pending_head_succession".to_owned(), build_opp(elig_pid));
        } else {
            sect.extras.shift_remove("pending_head_succession");
        }
    }
    let _ = record_sect_succession_change(db, sect_id, old_leader, chosen, cause, year, season);
    Ok(chosen)
}
