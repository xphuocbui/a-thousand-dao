//! Retreat auto-wake evaluation (all 6 granular keys + `on_known_death` wake) and seasonal
//! known-NPC death detection for `"on_known_death"` hook delivery (`T-057`, `RC-031`, `RC24-006`).

use std::collections::BTreeMap;

use serde_json::Value;
use sim_core::{IdKey, OrdMap, PersonId, PlaceId};
use sim_state::{WorldDb, parse_prefixed_id};
use sim_story::events::EventEngine;
use sim_world::TickCtx;

use crate::SimHost;

use super::turn_verbs::player_has_ripe_herb;

/// All six canonical granular retreat wake preference keys.
pub(crate) const RETREAT_WAKE_KEYS: [&str; 6] = [
    "quest_deadline",
    "watched_auction",
    "upkeep_shortfall",
    "heart_demon",
    "open_secret_realm",
    "ripe_herb",
];

/// Per-season transient signals passed from `execute_season` into `check_granular_retreat_wake`.
#[derive(Debug, Clone, Copy, Default)]
pub(crate) struct RetreatWakeSignals {
    pub(crate) prev_tam_ma: f64,
    pub(crate) prev_vitality: f64,
    pub(crate) prev_injured_seasons: i64,
    pub(crate) prev_injured_this_season: bool,
    pub(crate) hit_pinnacle: bool,
    pub(crate) known_death_occurred: bool,
    pub(crate) upkeep_shortfall: bool,
}

/// Resolves the effective master `wake_on_event` preference, honoring v1 granular-only saves where
/// `"wake_on_event"` is absent and one or more granular wake keys exist (`RC-W2C-07`).
#[must_use]
pub(crate) fn resolve_retreat_wake_master(prefs: &OrdMap<String, bool>) -> bool {
    prefs.get("wake_on_event").copied().unwrap_or_else(|| {
        if RETREAT_WAKE_KEYS.iter().any(|k| prefs.contains_key(*k)) {
            RETREAT_WAKE_KEYS
                .iter()
                .any(|k| prefs.get(*k).copied().unwrap_or(false))
        } else {
            true
        }
    })
}

/// Snapshots living non-beast NPCs known to `player_id` (pinned ties, any tie, direct family/master
/// links, or `met_player == true`), sorted deterministically with pinned close ties first.
#[must_use]
pub(super) fn snapshot_known_living_npcs(
    db: &WorldDb,
    player_id: PersonId,
) -> Vec<(PersonId, bool)> {
    let mut known: BTreeMap<u32, (PersonId, bool)> = BTreeMap::new();
    let mut mark = |other: PersonId, pinned: bool| {
        if other == player_id {
            return;
        }
        if !db.people.get(other).is_some_and(|p| p.alive && !p.is_beast) {
            return;
        }
        known
            .entry(other.get())
            .and_modify(|entry| entry.1 |= pinned)
            .or_insert((other, pinned));
    };

    if let Some(player) = db.people.get(player_id) {
        for raw in [
            player.spouse_id.as_deref(),
            player.master_id.as_deref(),
            player.parent_id.as_deref(),
            player.co_parent_id.as_deref(),
        ]
        .into_iter()
        .flatten()
        {
            if let Ok(oid) = raw.parse::<PersonId>() {
                mark(oid, true);
            }
        }
    }

    for &tid in db.ties_by_person(player_id) {
        let Some(t) = db.ties.get(tid) else {
            continue;
        };
        let other_s = if t.a.parse::<PersonId>().ok() == Some(player_id) {
            t.b.as_str()
        } else if t.b.parse::<PersonId>().ok() == Some(player_id) {
            t.a.as_str()
        } else {
            continue;
        };
        let is_pinned = sim_world::ties::is_pinned(t);
        if let Ok(oid) = other_s.parse::<PersonId>() {
            mark(oid, is_pinned);
        }
    }

    for &pid in db.living() {
        if pid != player_id
            && db
                .people
                .get(pid)
                .is_some_and(|p| p.alive && !p.is_beast && p.met_player == Some(true))
        {
            mark(pid, false);
        }
    }

    let mut out: Vec<(PersonId, bool)> = known.into_values().collect();
    out.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp_numeric(b.0)));
    out
}

/// Detects known NPCs who transitioned `alive: true -> false` during the current season and fires
/// `"on_known_death"` hooks for a living `player_id` (capped by `events_hooks.json`
/// `max_per_season` and skipped when silenced during `closed_door`, `RC-W2C-06`).
pub(super) fn fire_known_death_hooks(
    db: &mut WorldDb,
    engine: Option<&mut EventEngine>,
    player_id: PersonId,
    known_before: &[(PersonId, bool)],
    suppress_hook: bool,
    ctx: &TickCtx,
) -> Vec<PersonId> {
    if known_before.is_empty() || !db.people.get(player_id).is_some_and(|p| p.alive) {
        return Vec::new();
    }
    let newly_dead: Vec<PersonId> = known_before
        .iter()
        .filter_map(|&(other_pid, _)| {
            db.people
                .get(other_pid)
                .is_some_and(|p| !p.alive)
                .then_some(other_pid)
        })
        .collect();
    if newly_dead.is_empty() || suppress_hook {
        return newly_dead;
    }
    if let Some(ee) = engine {
        let cap_raw = sim_story::data_cache::story_data()
            .facts
            .hook_chance("on_known_death")
            .max_per_season;
        let max_per_season = if cap_raw > 0 { cap_raw } else { 2 };
        let cap_key = format!(
            "flag:{player_id}|hook_cnt_on_known_death_{}",
            ctx.abs_season
        );
        let already_used = db
            .event_store
            .get_flag(&cap_key)
            .and_then(|r| r.value.as_i64())
            .unwrap_or(0)
            .max(0);
        let remaining = (max_per_season - already_used).max(0) as usize;
        for &dead_pid in newly_dead.iter().take(remaining) {
            let _ = sim_story::events::pulse::drain_player_hooks(
                db,
                ee,
                player_id,
                "on_known_death",
                &dead_pid.to_string(),
                ctx,
            );
        }
    }
    newly_dead
}

/// Snapshots `(abode_grade, abode_unpaid)` before `run_world_ticker_steps` so `S6_abode`
/// shortfalls (increased `abode_unpaid` or decreased `abode_grade`) are captured cleanly.
#[must_use]
pub(super) fn snapshot_abode_state(db: &WorldDb, pid: PersonId) -> (i64, i64) {
    db.people.get(pid).map_or((0, 0), |p| {
        (p.abode_grade.unwrap_or(0), p.abode_unpaid.unwrap_or(0))
    })
}

/// True when `S6_abode` increased `abode_unpaid` or downgraded `abode_grade` (`RC-W2C-08`).
#[must_use]
pub(super) fn abode_grade_shortfall(db: &WorldDb, pid: PersonId, pre: (i64, i64)) -> bool {
    let post = snapshot_abode_state(db, pid);
    post.1 > pre.1 || (pre.0 > 0 && post.0 < pre.0)
}

/// Inputs for [`finalize_mortal_season_events`].
pub(super) struct FinalizeMortalEventsArgs<'a> {
    pub(super) player_id: Option<PersonId>,
    pub(super) observer_only: bool,
    pub(super) died: bool,
    pub(super) mode: &'a str,
    pub(super) known_before: &'a [(PersonId, bool)],
    pub(super) ctx: &'a TickCtx,
}

/// Runs post-reconciliation `"on_known_death"` hook delivery and pending-event mirroring strictly
/// for a still-living mortal player; clears stale pending events when the player died (`RC-W2C-06`).
pub(super) fn finalize_mortal_season_events(
    db: &mut WorldDb,
    session: &mut sim_state::SessionState,
    engine: Option<&mut EventEngine>,
    args: FinalizeMortalEventsArgs<'_>,
) -> Vec<PersonId> {
    if args.observer_only {
        return Vec::new();
    }
    let Some(pid) = args.player_id else {
        return Vec::new();
    };
    let alive_now = !args.died && !session.life_over && db.people.get(pid).is_some_and(|p| p.alive);
    if !alive_now {
        sim_story::events::pulse::clear_pending_event(db);
        session.pending_event = Value::Null;
        return Vec::new();
    }
    let silence_cd =
        args.mode == "closed_door" && !resolve_retreat_wake_master(&session.retreat_wake_prefs);
    let known_deaths =
        fire_known_death_hooks(db, engine, pid, args.known_before, silence_cd, args.ctx);
    if sim_story::events::pulse::is_empty_pending_event(&session.pending_event) {
        session.pending_event = Value::Null;
        if let Some(ev) = sim_story::events::pulse::deliver_pending_event(db) {
            session.pending_event = ev;
        }
    }
    known_deaths
}

fn has_unpaid_home_abode_work(db: &WorldDb, pid: PersonId, pid_s: &str) -> bool {
    let Some(person) = db.people.get(pid) else {
        return false;
    };
    let Some(home_id) = person.home_id.as_deref() else {
        return false;
    };
    let Some(lid) = parse_prefixed_id::<PlaceId>("l", home_id) else {
        return false;
    };
    let Some(qi) = db.places.get(lid).and_then(|pl| pl.qi.as_ref()) else {
        return false;
    };
    qi.get("layer1")
        .and_then(|l1| l1.get(pid_s))
        .and_then(Value::as_object)
        .is_some_and(|works| {
            let dormant_extra = person.extras.get("dormant_works");
            works.iter().any(|(wid, entry)| {
                if entry.get("left").and_then(Value::as_bool) == Some(true) {
                    return false;
                }
                if sim_world::provinces::abode_land::is_layer1_work_dormant(
                    Some(qi),
                    pid_s,
                    dormant_extra,
                    wid,
                ) {
                    return false;
                }
                entry.get("unpaid").and_then(Value::as_i64).unwrap_or(0) > 0
            })
        })
}

fn is_low_lifespan_warning(host: &SimHost, pid: PersonId) -> bool {
    let Some(p) = host.db.people.get(pid) else {
        return false;
    };
    let max_life = match host.game_data.as_deref() {
        Some(gd) => {
            let graphs = super::runtime::runtime_graphs(&host.ticker_rt);
            let sheet =
                crate::views::fight::fight_compile::build_full_sheet(p, &host.db, gd, graphs);
            sim_rules::character::rules::lifespan_max(p, gd, &sheet)
                .total
                .max(0.0)
        }
        None => 120.0,
    };
    if max_life <= 0.0 || !max_life.is_finite() {
        return false;
    }
    let remaining = (max_life - p.age).max(0.0);
    remaining <= 5.0 || (remaining / max_life) <= 0.10
}

fn is_critical_health_or_injury(
    host: &SimHost,
    pid: PersonId,
    signals: RetreatWakeSignals,
) -> bool {
    let Some(p) = host.db.people.get(pid) else {
        return false;
    };
    let cur_inj = p.injured_seasons.unwrap_or(0);
    let cur_inj_flag = p.injured_this_season == Some(true);
    p.vitality <= 0.35
        || cur_inj > signals.prev_injured_seasons
        || (cur_inj_flag && (!signals.prev_injured_this_season || p.vitality <= 0.50))
        || (signals.prev_vitality > 0.0
            && p.vitality + 1e-6 < signals.prev_vitality
            && p.vitality <= 0.70)
}

fn is_at_breakthrough_bottleneck(host: &SimHost, pid: PersonId, hit_pinnacle: bool) -> bool {
    if hit_pinnacle {
        return true;
    }
    let (Some(gd), Some(p)) = (host.game_data.as_deref(), host.db.people.get(pid)) else {
        return false;
    };
    sim_rules::cultivation::ladder::at_bottleneck(p, gd)
}

/// Returns `true` when `target_id` is one of the canonical open-mode Cultivate sentinels (`T-058`).
#[must_use]
pub(crate) fn is_open_cultivate_sentinel(target_id: Option<&str>) -> bool {
    target_id.is_some_and(|t| {
        matches!(
            t.trim(),
            "until_something_matters" | "until_event" | "until_wake" | "open"
        )
    })
}

/// Evaluates all wake stops for multi-season `Cultivate` ("Cultivate Until Something Matters",
/// `T-058`), `ClosedDoor`, and `RetreatUntilRipe`, returning the canonical stop-reason slug when
/// the loop should halt (`"breakthrough_bottleneck"`, `"critical_health"`, `"low_lifespan"`,
/// `"known_death"`, `"quest_deadline"`, `"heart_demon"`, `"watched_auction"`,
/// `"upkeep_shortfall"`, `"open_secret_realm"`, or `"ripe_herb"`).
pub(crate) fn evaluate_wake_stop_reason(
    host: &SimHost,
    pid: PersonId,
    verb: sim_api::TurnVerb,
    target_id: Option<&str>,
    signals: RetreatWakeSignals,
) -> Option<&'static str> {
    let is_cultivate = matches!(verb, sim_api::TurnVerb::Cultivate);
    let is_open_sentinel = is_cultivate && is_open_cultivate_sentinel(target_id);
    let prefs = &host.session.retreat_wake_prefs;
    let master = resolve_retreat_wake_master(prefs);
    let enabled = |k: &str| prefs.get(k).copied().unwrap_or(master);
    let cur_abs = i64::from(host.year) * 4 + i64::from(host.season);
    let pid_s = pid.to_string();

    // T-058 core safety & progression stops: strictly scoped to `TurnVerb::Cultivate` so
    // `RetreatUntilRipe` and `ClosedDoor` never abort early at bottleneck or while healing.
    if is_cultivate && is_at_breakthrough_bottleneck(host, pid, signals.hit_pinnacle) {
        return Some("breakthrough_bottleneck");
    }
    if is_cultivate && is_critical_health_or_injury(host, pid, signals) {
        return Some("critical_health");
    }
    if is_cultivate && is_low_lifespan_warning(host, pid) {
        return Some("low_lifespan");
    }

    if signals.known_death_occurred && (is_cultivate || master) {
        return Some("known_death");
    }

    if enabled("quest_deadline")
        && host.db.quests.values().any(|q| {
            let st = q.fields.get("status").and_then(Value::as_str).unwrap_or("");
            let owned = q
                .fields
                .get("person_id")
                .or_else(|| q.fields.get("player_id"))
                .and_then(Value::as_str)
                .is_none_or(|o| o.is_empty() || o == pid_s);
            let dl = q
                .fields
                .get("deadline_season")
                .or_else(|| q.fields.get("deadline"))
                .and_then(Value::as_i64);
            owned
                && matches!(st, "active" | "accepted" | "open")
                && dl.is_some_and(|d| d >= cur_abs && d - cur_abs <= 2)
        })
    {
        return Some("quest_deadline");
    }
    if enabled("heart_demon") {
        let hd_thresh = host
            .game_data
            .as_deref()
            .and_then(|gd| {
                gd.session_actions
                    .sections
                    .get("closed_door")?
                    .get("heart_demon_wake_threshold")?
                    .as_f64()
            })
            .unwrap_or(40.0);
        if host.db.people.get(pid).is_some_and(|p| {
            p.tam_ma >= hd_thresh
                && (signals.prev_tam_ma < hd_thresh || p.tam_ma > signals.prev_tam_ma)
        }) {
            return Some("heart_demon");
        }
    }
    if enabled("watched_auction") {
        let watched_lots = host
            .db
            .people
            .get(pid)
            .and_then(|p| p.extras.get("watched_auction_lots"));
        let open_watched = host.db.auctions.values().any(|a| {
            if !matches!(a.status.as_str(), "open" | "live") {
                return false;
            }
            if host.watched_targets.contains_key(&a.id) {
                return true;
            }
            let pfx = format!("{}:", a.id);
            match watched_lots {
                Some(Value::Array(arr)) => arr
                    .iter()
                    .filter_map(Value::as_str)
                    .any(|s| s.starts_with(&pfx)),
                Some(Value::Object(map)) => map
                    .iter()
                    .any(|(k, v)| k.starts_with(&pfx) && v.as_bool() == Some(true)),
                _ => false,
            }
        });
        if open_watched {
            return Some("watched_auction");
        }
    }
    if enabled("upkeep_shortfall")
        && (signals.upkeep_shortfall
            || host
                .db
                .people
                .get(pid)
                .is_some_and(|p| p.abode_unpaid.unwrap_or(0) > 0)
            || has_unpaid_home_abode_work(&host.db, pid, &pid_s))
    {
        return Some("upkeep_shortfall");
    }
    if enabled("open_secret_realm")
        && host.db.places.values().any(|pl| {
            let sr_open_flag =
                pl.extras.get("secret_realm_open").and_then(Value::as_bool) == Some(true);
            let is_sr = matches!(
                pl.kind.as_deref().or(pl.place_type.as_deref()),
                Some("secret_realm" | "bi_canh" | "secret")
            ) || pl.extras.get("secret_realm").and_then(Value::as_bool) == Some(true)
                || sr_open_flag;
            let is_open = sr_open_flag
                || pl.extras.get("open").and_then(Value::as_bool) == Some(true)
                || pl
                    .extras
                    .get("open_until")
                    .and_then(Value::as_i64)
                    .is_some_and(|u| u >= cur_abs);
            is_sr
                && is_open
                && crate::views::is_place_visible(
                    pl,
                    Some(&host.session),
                    &host.db,
                    host.observer_mode,
                )
        })
    {
        return Some("open_secret_realm");
    }
    let ripe_enabled = if is_open_sentinel {
        prefs.get("ripe_herb").copied().unwrap_or(true)
    } else {
        enabled("ripe_herb")
    };
    let suppress_ripe_for_auto_batch = matches!(
        verb,
        sim_api::TurnVerb::ClosedDoor | sim_api::TurnVerb::RetreatUntilRipe
    )
        && crate::actions::abode_beasts::auto_harvest_replant_enabled(
            &host.session,
            host.db.people.get(pid),
        );
    if ripe_enabled
        && !suppress_ripe_for_auto_batch
        && player_has_ripe_herb(
            host,
            matches!(verb, sim_api::TurnVerb::RetreatUntilRipe)
                .then_some(target_id)
                .flatten(),
        )
    {
        return Some("ripe_herb");
    }
    None
}

/// Evaluates all retreat / cultivate auto-wake triggers (`T-057`, `T-058`).
#[cfg(test)]
pub(crate) fn check_granular_retreat_wake(
    host: &SimHost,
    pid: PersonId,
    verb: sim_api::TurnVerb,
    target_id: Option<&str>,
    signals: RetreatWakeSignals,
) -> bool {
    evaluate_wake_stop_reason(host, pid, verb, target_id, signals).is_some()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::error::Error;
    use std::num::NonZeroU32;
    use std::path::PathBuf;
    use std::sync::Arc;

    use serde_json::json;
    use sim_data::{FsAssetSource, GameData, PersonRecord, PlaceRecord, RegionRecord};

    #[test]
    fn heart_demon_wake_uses_session_actions_threshold_40() -> Result<(), Box<dyn Error>> {
        let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let src = FsAssetSource::new(manifest_dir.join("../../../assets/data"), None);
        let gd = Arc::new(GameData::load(&src)?);
        let mut host = SimHost::new(1);
        host.attach_game_data(gd);
        let nz = NonZeroU32::MIN;
        let reg: RegionRecord = serde_json::from_str(r#"{"id":"r1","continent_id":1}"#)?;
        host.db_mut()
            .regions
            .insert_with_id(sim_core::RegionId::new(nz), reg);
        let pl: PlaceRecord =
            serde_json::from_str(r#"{"id":"l1","region_id":"r1","kind":"town"}"#)?;
        host.db_mut().places.insert_with_id(PlaceId::new(nz), pl);
        let pid = PersonId::new(nz);
        let p: PersonRecord = serde_json::from_str(
            r#"{"id":"p1","name":"An","alive":true,"is_player":true,"location_id":"l1","home_id":"l1","tam_ma":41.0}"#,
        )?;
        host.db_mut().upsert_person(pid, p);
        host.session_mut().player_id = "p1".to_owned();
        host.session_mut()
            .retreat_wake_prefs
            .insert("wake_on_event".to_owned(), false);
        host.session_mut()
            .retreat_wake_prefs
            .insert("heart_demon".to_owned(), true);

        // Crossing 40.0 threshold (39.0 -> 41.0) MUST wake even though 41.0 < old hardcoded 60.0.
        assert!(check_granular_retreat_wake(
            &host,
            pid,
            sim_api::TurnVerb::ClosedDoor,
            None,
            RetreatWakeSignals {
                prev_tam_ma: 39.0,
                ..Default::default()
            },
        ));
        // Decaying while already above threshold (42.0 -> 41.0) does NOT wake.
        assert!(!check_granular_retreat_wake(
            &host,
            pid,
            sim_api::TurnVerb::ClosedDoor,
            None,
            RetreatWakeSignals {
                prev_tam_ma: 42.0,
                ..Default::default()
            },
        ));
        // Below 40.0 (35.0 -> 39.5) does NOT wake.
        host.db_mut().people.get_mut(pid).ok_or("p1")?.tam_ma = 39.5;
        assert!(!check_granular_retreat_wake(
            &host,
            pid,
            sim_api::TurnVerb::ClosedDoor,
            None,
            RetreatWakeSignals {
                prev_tam_ma: 35.0,
                ..Default::default()
            },
        ));
        // Active Layer-1 home abode work unpaid triggers `upkeep_shortfall`, while dormant/left does not.
        host.session_mut()
            .retreat_wake_prefs
            .insert("heart_demon".to_owned(), false);
        host.session_mut()
            .retreat_wake_prefs
            .insert("upkeep_shortfall".to_owned(), true);
        host.db_mut()
            .places
            .get_mut(PlaceId::new(nz))
            .ok_or("l1")?
            .qi = Some(json!({
            "layer1": { "p1": { "spirit_spring": { "level": 1, "unpaid": 1 } } }
        }));
        assert!(check_granular_retreat_wake(
            &host,
            pid,
            sim_api::TurnVerb::ClosedDoor,
            None,
            RetreatWakeSignals {
                prev_tam_ma: 39.5,
                ..Default::default()
            },
        ));
        host.db_mut()
            .places
            .get_mut(PlaceId::new(nz))
            .ok_or("l1")?
            .qi = Some(json!({
            "residences": { "p1": { "dormant": ["w:spirit_spring"] } },
            "layer1": { "p1": { "spirit_spring": { "level": 1, "unpaid": 1 } } }
        }));
        assert!(
            !check_granular_retreat_wake(
                &host,
                pid,
                sim_api::TurnVerb::ClosedDoor,
                None,
                RetreatWakeSignals {
                    prev_tam_ma: 39.5,
                    ..Default::default()
                },
            ),
            "dormant work with frozen unpaid must NOT wake upkeep_shortfall"
        );
        // Transient `signals.upkeep_shortfall == true` (formation fade / lease lapse / work fade) wakes.
        assert!(check_granular_retreat_wake(
            &host,
            pid,
            sim_api::TurnVerb::ClosedDoor,
            None,
            RetreatWakeSignals {
                prev_tam_ma: 39.5,
                upkeep_shortfall: true,
                ..Default::default()
            },
        ));
        Ok(())
    }
}
