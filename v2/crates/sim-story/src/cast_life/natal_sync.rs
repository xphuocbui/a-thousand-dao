//! Natal treasure bonding pause/season sync (`S8_natal_sync`, zero `session.rng` draws).

use sim_core::{EventId, OrdMap, PersonId};
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

/// Result summary for `S8_natal_sync`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8NatalSyncResult {
    /// Count of qualifying (`realm_index >= 2` with `natal_item_id`) cultivators synchronized.
    pub synced_count: usize,
}

/// Synchronizes `natal_paused` and `natal_seasons` for people touched by `s8_event_ids`.
///
/// Mirrors `world_ticker.gd:1612-1639` with zero `session.rng` draws.
pub fn tick_s8_natal_sync(
    db: &mut WorldDb,
    s8_event_ids: &[EventId],
    ctx: &TickCtx,
) -> S8NatalSyncResult {
    let mut seen = OrdMap::<PersonId, ()>::new();
    for &eid in s8_event_ids {
        let Some(ev) = db.events.get(eid) else {
            continue;
        };
        if ev.event_type.as_deref() == Some("npc_agency") {
            continue;
        }
        for raw_pid in &ev.people {
            if let Some(pid_str) = raw_pid.as_str()
                && let Ok(pid) = pid_str.parse::<PersonId>()
            {
                seen.insert(pid, ());
            }
        }
    }

    let mut synced_count = 0usize;
    for &pid in seen.keys() {
        let Some(person) = db.people.get_mut(pid) else {
            continue;
        };
        if person.realm_index < 2 || person.natal_item_id.as_deref().is_none_or(str::is_empty) {
            continue;
        }
        let injured =
            person.injured_seasons.unwrap_or(0) > 0 || person.injured_this_season.unwrap_or(false);
        person.natal_paused = Some(injured || !person.alive);
        if person.natal_anchor_season.is_none() {
            person.natal_anchor_season = Some(ctx.abs_season);
        }
        if !injured && person.alive {
            person.natal_seasons = Some(person.natal_seasons.unwrap_or(0.0) + 1.0);
        }
        synced_count += 1;
    }

    S8NatalSyncResult { synced_count }
}
