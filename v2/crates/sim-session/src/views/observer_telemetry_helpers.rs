//! Observer Dashboard telemetry extras (`living_delta`, `climax_arc_count`, `active_auction_count`,
//! `decree_count`, `prior_hosts`, `ripple_log`) split from `observer_legends_helpers.rs`.

use serde_json::Value;
use sim_api::view_observer_god::{ObserverPriorHostDto, ObserverRippleLogEntryDto};
use sim_core::{OrdMap, PersonId, PlaceId, SectId};
use sim_data::GameData;
use sim_state::{WorldDb, parse_prefixed_id};

use crate::views::len_u32;

/// Computes Observer Dashboard telemetry extras (`living_delta`, `climax_arc_count`,
/// `active_auction_count`, `decree_count`, `prior_hosts`, `ripple_log`).
pub(in super::super) struct ObserverTelemetryExtras {
    pub living_delta: i32,
    pub climax_arc_count: u32,
    pub active_auction_count: u32,
    pub decree_count: u32,
    pub prior_hosts: Vec<ObserverPriorHostDto>,
    pub ripple_log: Vec<ObserverRippleLogEntryDto>,
}

#[must_use]
pub(in super::super) fn collect_observer_telemetry(
    db: &WorldDb,
    obs_state: Option<&OrdMap<String, Value>>,
    living_count: u32,
    gd: Option<&GameData>,
    locale: &str,
) -> ObserverTelemetryExtras {
    let living_delta = obs_state
        .and_then(|m| m.get("prev_living_count"))
        .and_then(Value::as_i64)
        .map(|prev| (i64::from(living_count) - prev) as i32)
        .or_else(|| {
            let accum = db.world.w_world_ledgers.as_ref()?.get("annual_accum")?;
            let b = accum.get("births").and_then(Value::as_i64).unwrap_or(0);
            let dn = accum.get("deaths_nat").and_then(Value::as_i64).unwrap_or(0);
            let dv = accum
                .get("deaths_viol")
                .and_then(Value::as_i64)
                .unwrap_or(0);
            Some((b - dn - dv) as i32)
        })
        .unwrap_or(0);

    let climax_arc_count = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| {
            m.get("active")
                .and_then(Value::as_array)
                .filter(|a| !a.is_empty())
                .or_else(|| m.get("arcs").and_then(Value::as_array))
        })
        .map_or(0, |arr| {
            len_u32(
                arr.iter()
                    .filter(|arc| {
                        !crate::views::map_snapshot::is_arc_closed(arc)
                            && (arc.get("stage").and_then(Value::as_i64).unwrap_or(0) >= 2
                                || arc.get("climax_imminent").and_then(Value::as_bool)
                                    == Some(true))
                    })
                    .count(),
            )
        });

    let active_auction_count = len_u32(
        db.auctions
            .iter()
            .filter(|(_, a)| matches!(a.status.as_str(), "announced" | "open" | "live"))
            .count(),
    );

    let mut prior_hosts = Vec::new();
    if let Some(arr) = obs_state
        .and_then(|m| m.get("prior_hosts"))
        .and_then(Value::as_array)
    {
        for h in arr {
            let Some(pid) = h
                .get("person_id")
                .or_else(|| h.get("personId"))
                .or_else(|| h.get("id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            else {
                continue;
            };
            let person = pid
                .parse::<PersonId>()
                .ok()
                .and_then(|id| db.people.get(id));
            let name = h
                .get("name")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| person.map(|p| p.name.clone()))
                .unwrap_or_else(|| pid.to_owned());
            let realm_index = h
                .get("realm_index")
                .or_else(|| h.get("realmIndex"))
                .and_then(Value::as_i64)
                .map(|n| n as i32)
                .or_else(|| person.map(|p| p.realm_index as i32))
                .unwrap_or(0);
            let detached_year = h
                .get("detached_year")
                .or_else(|| h.get("detachedYear"))
                .or_else(|| h.get("year"))
                .and_then(Value::as_i64)
                .map_or(0, |y| y as i32);
            prior_hosts.push(ObserverPriorHostDto {
                person_id: pid.to_owned(),
                name,
                realm_index,
                detached_year,
            });
        }
    }

    let mut ripple_log = Vec::new();
    if let Some(arr) = obs_state
        .and_then(|m| m.get("ripple_log").or_else(|| m.get("interventions")))
        .and_then(Value::as_array)
    {
        for (idx, r) in arr.iter().enumerate() {
            let id = r
                .get("id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .unwrap_or_else(|| format!("ripple_{idx}"));
            let op = r
                .get("op")
                .or_else(|| r.get("kind"))
                .and_then(Value::as_str)
                .unwrap_or("decree")
                .to_owned();
            let raw_summary = r
                .get("summary")
                .or_else(|| r.get("text"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let summary = crate::god_mode::display::scrub_raw_tokens(raw_summary, db, gd, locale);
            ripple_log.push(ObserverRippleLogEntryDto {
                id,
                year: r.get("year").and_then(Value::as_i64).unwrap_or(0) as i32,
                season: r.get("season").and_then(Value::as_u64).unwrap_or(0) as u32,
                op,
                summary,
                target_id: r
                    .get("target_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
                secondary_id: r
                    .get("secondary_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
                place_id: r
                    .get("place_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
                sect_id: r
                    .get("sect_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
            });
        }
    }
    if ripple_log.is_empty() {
        let all_events: Vec<_> = db.events.iter().collect();
        for (_, ev) in all_events.into_iter().rev() {
            let is_div = ev.data.as_ref().is_some_and(|d| {
                d.get("divine").and_then(Value::as_bool) == Some(true)
                    || d.get("cause_ref")
                        .and_then(Value::as_str)
                        .is_some_and(|s| s.starts_with("div:"))
            }) || ev
                .event_type
                .as_deref()
                .is_some_and(|t| t.starts_with("divine_") || t.starts_with("god_"));
            if !is_div {
                continue;
            }
            let target_id = ev.people.first().and_then(Value::as_str).map(str::to_owned);
            let place_id = ev
                .place
                .as_ref()
                .and_then(Value::as_str)
                .filter(|s| parse_prefixed_id::<PlaceId>("l", s).is_some())
                .map(str::to_owned);
            let sect_id = ev
                .data
                .as_ref()
                .and_then(|d| d.get("sect_id"))
                .and_then(Value::as_str)
                .filter(|s| s.parse::<SectId>().is_ok())
                .map(str::to_owned);
            ripple_log.push(ObserverRippleLogEntryDto {
                id: ev.id.clone(),
                year: ev.year as i32,
                season: ev.season.max(0) as u32,
                op: ev
                    .event_type
                    .clone()
                    .or_else(|| ev.kind.clone())
                    .unwrap_or_else(|| "divine_decree".to_owned()),
                summary: crate::god_mode::display::scrub_raw_tokens(&ev.text, db, gd, locale),
                target_id,
                secondary_id: ev.people.get(1).and_then(Value::as_str).map(str::to_owned),
                place_id,
                sect_id,
            });
            if ripple_log.len() >= 64 {
                break;
            }
        }
    }
    let decree_count = obs_state
        .and_then(|m| m.get("decree_count"))
        .and_then(Value::as_u64)
        .map_or_else(
            || len_u32(ripple_log.len()),
            |n| n.min(u64::from(u32::MAX)) as u32,
        );

    ObserverTelemetryExtras {
        living_delta,
        climax_arc_count,
        active_auction_count,
        decree_count,
        prior_hosts,
        ripple_log,
    }
}
