//! Spring event pruning, watch-retained snapshot, Summer expired event-state cleanup,
//! and Winter settled/cancelled auction pruning.
//!
//! Mirrors `world_ticker_pruning.gd` and `world_ticker.gd:1728-1770`.

use serde_json::{Value, json};
use sim_core::{AuctionId, EventId, OrdMap, PersonId};
use sim_state::WorldDb;

use crate::auctions::CLAIM_OWNER_PREFIX;

const FAST_PRUNE_AGENCY_EVENTS: &[&str] = &[
    "npc_agency",
    "arc_seeded",
    "arc_stage",
    "arc_stage_advance",
    "arc_duel",
    "arc_climax",
    "arc_resolved",
    "arc_aborted",
    "arc_fallback",
    "arc_fallback_resolved",
    "coloc_duel",
    "npc_agency_death",
    "tie_formed",
    "tie_end",
    "npc_event",
    "province_blight",
    "province_raid",
    "province_beast_tide",
    "sect_works",
    "tick_item_decay",
    "milestone_intent",
    "milestone_outcome",
    "trait_shift",
    "lineage_founded",
];

const EXPIRED_FOLLOWUP_GRACE_SEASONS: i64 = 40;

fn is_truthy_json(v: Option<&Value>) -> bool {
    match v {
        Some(Value::Bool(b)) => *b,
        Some(Value::Number(n)) => n.as_f64().is_some_and(|f| f != 0.0),
        Some(Value::String(s)) => !s.is_empty(),
        Some(Value::Array(a)) => !a.is_empty(),
        Some(Value::Object(m)) => !m.is_empty(),
        _ => false,
    }
}

fn is_protected_history_event(ev: &sim_data::EventRecord, ev_type: &str, is_agency: bool) -> bool {
    // Protect chronicle/biography/divine/secret records and non-agency pre-1200 authored history.
    if matches!(
        ev_type,
        "chronicle" | "hidden" | "biography" | "divine_intervention"
    ) || (!is_agency && ev.year < 1200)
    {
        return true;
    }
    let Some(data) = ev.data.as_ref().and_then(Value::as_object) else {
        return false;
    };
    if is_truthy_json(data.get("chronicle"))
        || is_truthy_json(data.get("authored"))
        || is_truthy_json(data.get("secret"))
        || is_truthy_json(data.get("biography"))
        || is_truthy_json(data.get("divine"))
    {
        return true;
    }
    if is_agency {
        is_truthy_json(data.get("tier")) || is_truthy_json(data.get("id"))
    } else {
        data.contains_key("tier") || data.contains_key("id")
    }
}

/// Spring S11 pass: prunes aged non-news events (and routine agency events past `npc_agency_keep_years`),
/// while NEVER pruning authored, pre-1200, chronicle, secret, biography, or divine events.
pub fn prune_old_events(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    keep_years: i64,
    npc_agency_keep_years: i64,
) -> usize {
    let cur_y = i64::from(year);
    let pid_str = player_id.map(|p| p.to_string()).unwrap_or_default();
    let eff_agency = npc_agency_keep_years.max(1);
    let mut to_remove: Vec<EventId> = Vec::new();
    for (eid, ev) in db.events.iter() {
        let ev_type = ev.event_type.as_deref().unwrap_or("");
        let involves_player = !pid_str.is_empty()
            && ev
                .people
                .iter()
                .any(|v| v.as_str() == Some(pid_str.as_str()));
        if involves_player {
            continue;
        }
        let is_agency = FAST_PRUNE_AGENCY_EVENTS.contains(&ev_type);
        if is_protected_history_event(ev, ev_type, is_agency) {
            continue;
        }
        let age = cur_y - ev.year;
        let is_news = ev.news == Some(true);
        if (is_agency && age > eff_agency) || (!is_news && age > keep_years) {
            to_remove.push(eid);
        }
    }
    let count = to_remove.len();
    for eid in to_remove {
        let _ = db.remove_event(eid);
    }
    count
}

/// Records the Spring S11 watch-retained snapshot metadata inside `db.world.extras["w_s11_watch_retained"]`.
pub fn record_s11_watch_retained(
    db: &mut WorldDb,
    year: i32,
    _player_id: Option<PersonId>,
    news_keep_years: i64,
    agency_keep_years: i64,
    retain_full_years: i64,
) {
    let mut map = OrdMap::new();
    map.insert(
        "id".to_owned(),
        Value::String("w_s11_watch_retained".to_owned()),
    );
    map.insert("year".to_owned(), json!(i64::from(year)));
    map.insert("news_keep_years".to_owned(), json!(news_keep_years));
    map.insert("agency_keep_years".to_owned(), json!(agency_keep_years));
    map.insert("retain_full_years".to_owned(), json!(retain_full_years));
    map.insert("events_count".to_owned(), json!(db.events.len() as i64));
    db.world
        .extras
        .insert("w_s11_watch_retained".to_owned(), map);
}

/// Summer S11 cleanup for expired/dead-root `event_followups`, expired/dead-NPC `event_flags`,
/// and dead-NPC `standing` rows.
pub fn prune_expired_event_state(
    db: &mut WorldDb,
    abs_season: i64,
    player_id: Option<PersonId>,
) -> usize {
    let mut pruned = 0usize;
    let player_str = player_id.map(|p| p.to_string()).unwrap_or_default();

    // 1. Expired event flags via EventStore helper.
    pruned += db.event_store.expire_flags(abs_season);

    // 2. Dead-NPC scoped event flags.
    let dead_flags: Vec<String> = db
        .event_store
        .flags
        .iter()
        .filter_map(|(k, rec)| {
            let sc = rec.scope_id.trim();
            if sc.is_empty() || sc == "world" || sc == player_str {
                return None;
            }
            let pid = sc.parse::<PersonId>().ok()?;
            let dead = db.people.get(pid).is_none_or(|p| !p.alive && !p.is_player);
            dead.then(|| k.clone())
        })
        .collect();
    for k in dead_flags {
        let _ = db.event_store.remove_flag(&k);
        pruned += 1;
    }

    // 3. Expired / dead-root event follow-ups.
    let stale_fu: Vec<String> = db
        .event_store
        .followups
        .iter()
        .filter_map(|(k, fu)| {
            let root = fu.root_id.trim();
            if !root.is_empty() && root == player_str {
                return None;
            }
            let dead_root = if !root.is_empty() {
                root.parse::<PersonId>()
                    .ok()
                    .is_some_and(|pid| db.people.get(pid).is_none_or(|p| !p.alive && !p.is_player))
            } else {
                false
            };
            let overdue =
                fu.due_season >= 0 && abs_season > fu.due_season + EXPIRED_FOLLOWUP_GRACE_SEASONS;
            (dead_root || overdue).then(|| k.clone())
        })
        .collect();
    for k in stale_fu {
        let _ = db.event_store.remove_followup(&k);
        pruned += 1;
    }

    // 4. Dead-NPC standing rows.
    let dead_standing: Vec<String> = db
        .standing
        .iter()
        .filter_map(|(k, row)| {
            let p_str = row.person.trim();
            if p_str.is_empty() || p_str == player_str {
                return None;
            }
            let dead = p_str
                .parse::<PersonId>()
                .ok()
                .is_none_or(|pid| db.people.get(pid).is_none_or(|p| !p.alive && !p.is_player));
            dead.then(|| k.clone())
        })
        .collect();
    for k in dead_standing {
        db.standing.shift_remove(&k);
        pruned += 1;
    }

    pruned
}

/// Winter S11 pass: prunes settled/cancelled auctions older than `retention_seasons`,
/// protecting auctions referenced by any active Claim Box.
pub fn prune_old_auctions(db: &mut WorldDb, abs_season: i64, retention_seasons: i64) -> usize {
    if db.auctions.is_empty() {
        return 0;
    }
    let retention = retention_seasons.max(0);
    let mut claim_places: OrdMap<String, ()> = OrdMap::new();
    let mut claim_items: OrdMap<String, ()> = OrdMap::new();
    for (_, it) in db.items.iter() {
        let Some(owner) = it.owner_id.as_deref() else {
            continue;
        };
        if let Some(rest) = owner.strip_prefix(CLAIM_OWNER_PREFIX)
            && let Some(colon) = rest.rfind(':')
        {
            claim_places.insert(rest[..colon].to_owned(), ());
            claim_items.insert(it.id.clone(), ());
        }
    }

    let mut to_remove: Vec<AuctionId> = Vec::new();
    for (aid, auc) in db.auctions.iter() {
        if auc.status != "settled" && auc.status != "cancelled" {
            continue;
        }
        let ref_s = auc.settled_season.unwrap_or(auc.fire_season);
        if ref_s < 0 || abs_season <= ref_s + retention {
            continue;
        }
        if claim_places.get(&auc.place_id).is_some() {
            continue;
        }
        let has_claimed_lot = auc.lots.iter().any(|l| {
            l.get("item_id")
                .and_then(Value::as_str)
                .is_some_and(|iid| claim_items.get(&iid.to_owned()).is_some())
        });
        if !has_claimed_lot {
            to_remove.push(aid);
        }
    }

    let count = to_remove.len();
    for aid in to_remove {
        let _ = db.remove_auction(aid);
    }
    count
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn authored_and_pre_1200_history_never_pruned() {
        let mut db = WorldDb::new();
        let e1 = EventId::from_u32(1).unwrap_or_else(|| unreachable!());
        let e2 = EventId::from_u32(2).unwrap_or_else(|| unreachable!());
        let e3 = EventId::from_u32(3).unwrap_or_else(|| unreachable!());
        db.upsert_event(
            e1,
            sim_data::EventRecord {
                id: "e1".to_owned(),
                year: 950,
                event_type: Some("history".to_owned()),
                news: Some(false),
                data: Some(json!({"authored": true})),
                ..sim_data::EventRecord::default()
            },
        );
        db.upsert_event(
            e2,
            sim_data::EventRecord {
                id: "e2".to_owned(),
                year: 1180,
                event_type: Some("founding".to_owned()),
                news: Some(false),
                ..sim_data::EventRecord::default()
            },
        );
        db.upsert_event(
            e3,
            sim_data::EventRecord {
                id: "e3".to_owned(),
                year: 1200,
                event_type: Some("npc_agency".to_owned()),
                news: Some(false),
                ..sim_data::EventRecord::default()
            },
        );
        let pruned = prune_old_events(&mut db, 1240, None, 10, 5);
        assert_eq!(pruned, 1);
        assert!(db.events.get(e1).is_some());
        assert!(db.events.get(e2).is_some());
        assert!(db.events.get(e3).is_none());
    }
}
