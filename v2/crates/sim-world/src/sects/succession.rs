//! Sect leadership succession, head challenges, and succession claims.

use serde_json::json;
use sim_core::{EventId, PersonId, SectId, SimError, SimResult};
use sim_data::EventRecord;
use sim_state::WorldDb;

use crate::sects::members::{SectActionResult, rank_order, sync_rank_transition};

/// Selects the strongest eligible living member of `sect_id` as successor.
#[must_use]
pub fn pick_successor(
    db: &WorldDb,
    sect_id: SectId,
    exclude: Option<PersonId>,
) -> Option<PersonId> {
    let mut cands: Vec<(u8, i64, f64, PersonId)> = Vec::new();
    for &pid in db.by_sect(sect_id) {
        if Some(pid) == exclude {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast {
            continue;
        }
        let rk = rank_order(p.sect_rank.as_deref().unwrap_or("ngoai_mon"));
        cands.push((rk, p.realm_index, p.power.unwrap_or(0.0), pid));
    }
    cands.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then(b.1.cmp(&a.1))
            .then(b.2.total_cmp(&a.2))
            .then_with(|| a.3.cmp_numeric(b.3))
    });
    cands.first().map(|c| c.3)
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
    let rec = EventRecord {
        id: eid.to_string(),
        year: i64::from(year),
        season: i64::from(season),
        event_type: Some("sect_succession".to_owned()),
        kind: Some(cause.to_owned()),
        text: format!("Succession in {sect_id}: {cause}"),
        news: Some(true),
        people,
        data: Some(json!({
            "sect_id": sect_id.to_string(),
            "old_leader": old_leader.map(|p| p.to_string()).unwrap_or_default(),
            "new_leader": new_leader.map(|p| p.to_string()).unwrap_or_default(),
            "cause": cause,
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
    let Some(old_leader) = db.sects.get(sect_id).map(|s| {
        s.leader_id
            .as_deref()
            .and_then(|l| l.parse::<PersonId>().ok())
    }) else {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    };
    let chosen = new_leader.or_else(|| pick_successor(db, sect_id, old_leader));
    if let Some(old) = old_leader
        && Some(old) != chosen
        && db.people.get(old).is_some_and(|p| p.alive)
    {
        let _ = sync_rank_transition(db, old, Some(sect_id), Some("retired_head"));
    }
    if let Some(next) = chosen {
        sync_rank_transition(db, next, Some(sect_id), Some("tong_chu"))?;
    }
    if let Some(sect) = db.sects.get_mut(sect_id) {
        sect.leader_id = chosen.map(|p| p.to_string());
    }
    let _ = record_sect_succession_change(db, sect_id, old_leader, chosen, cause, year, season);
    Ok(chosen)
}

/// Challenges the sitting sect head; challenger takes the seat if strictly stronger.
pub fn challenge_sect_head(
    db: &mut WorldDb,
    sect_id: SectId,
    challenger: PersonId,
    year: i32,
    season: u32,
) -> SimResult<SectActionResult> {
    let Some(sect) = db.sects.get(sect_id) else {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    };
    let head_opt = sect
        .leader_id
        .as_deref()
        .and_then(|h| h.parse::<PersonId>().ok());
    let Some(head) = head_opt else {
        let _ = force_succession(db, sect_id, Some(challenger), "claim_vacant", year, season)?;
        return Ok(SectActionResult::ok("claimed_vacant"));
    };
    if head == challenger {
        return Ok(SectActionResult::ok("already_head"));
    }
    let c_pow = db
        .people
        .get(challenger)
        .and_then(|p| p.power)
        .unwrap_or(0.0);
    let h_pow = db.people.get(head).and_then(|p| p.power).unwrap_or(0.0);
    if c_pow > h_pow {
        let _ = force_succession(db, sect_id, Some(challenger), "challenge", year, season)?;
        Ok(SectActionResult::ok("won_seat"))
    } else {
        Ok(SectActionResult::ok("lost_challenge"))
    }
}

/// Claims a vacant sect head seat (refuses if a living head currently occupies it).
pub fn claim_sect_succession(
    db: &mut WorldDb,
    sect_id: SectId,
    claimant: PersonId,
    year: i32,
    season: u32,
) -> SimResult<SectActionResult> {
    let head_alive = db
        .sects
        .get(sect_id)
        .and_then(|s| s.leader_id.as_deref())
        .and_then(|h| h.parse::<PersonId>().ok())
        .is_some_and(|hid| db.people.get(hid).is_some_and(|p| p.alive));
    if head_alive {
        return Ok(SectActionResult::ok("seat_occupied"));
    }
    let _ = force_succession(
        db,
        sect_id,
        Some(claimant),
        "succession_claim",
        year,
        season,
    )?;
    Ok(SectActionResult::ok("claimed"))
}
