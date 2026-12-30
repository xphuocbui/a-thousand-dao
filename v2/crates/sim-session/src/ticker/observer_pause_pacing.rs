//! Story-preset auto-pause pacing, per-speed real-time spacing metadata, active-story follow-up
//! cooldown bypass, reliable 2-star VIP pausing, Run Until caps (`40 / 120 / 400`), and top-5
//! headline drama ranking (`T-080`, `<= 780` LOC, `RC-W4R4-08`).

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;
use sim_api::{ObserverPausePacingMetaDto, ObserverRunUntilStateDto, ObserverSpeedPacingDto};
use sim_core::EventId;
use sim_data::EventRecord;
use sim_state::{AutoPauseState, WorldDb};

#[path = "observer_pause_dramas.rs"]
mod dramas;
pub(super) use self::dramas::evaluate_run_until_event;
pub(crate) use self::dramas::rank_headline_dramas;

use super::{RawMatch, TRIGS, WatchedSets, match_single_event, obj_str};

/// Follow-up window in seasons within which active-story beats bypass story pacing cooldowns.
pub(crate) const FOLLOWUP_BYPASS_WINDOW_SEASONS: i64 = 8;
/// Minimum star level treated as reliable VIP auto-pause (`★★`).
pub(crate) const VIP_STAR_THRESHOLD: u8 = 2;
/// Selectable Run Until safety cap options in seasons (`T-080`).
pub(crate) const RUN_UNTIL_CAP_OPTIONS: [u32; 3] = [40, 120, 400];
/// Maximum headline dramas highlighted from all active arcs (`T-080`).
pub(crate) const MAX_HEADLINE_DRAMAS: usize = 5;

fn parse_star(v: &Value) -> Option<(String, i64)> {
    if let Some(s) = v.as_str().filter(|s| !s.is_empty()) {
        return Some((s.to_owned(), 2));
    }
    let pid = obj_str(v, "pid|person_id|id|target_id")?.to_owned();
    let st = v
        .get("star_level")
        .or_else(|| v.get("star"))
        .and_then(Value::as_i64);
    Some((pid, st.unwrap_or(2)))
}

fn push_ids_set(v: Option<&Value>, out: &mut BTreeSet<String>) {
    match v {
        Some(Value::Array(a)) => out.extend(
            a.iter()
                .filter_map(|x| x.as_str().or_else(|| obj_str(x, "id|target_id|pid")))
                .filter(|s| !s.is_empty())
                .map(str::to_owned),
        ),
        Some(Value::Object(m)) => out.extend(m.keys().filter(|k| !k.is_empty()).cloned()),
        _ => {}
    }
}

pub(super) fn collect_watched_sets(db: &WorldDb) -> WatchedSets {
    let mut s = WatchedSets {
        npc_stars: BTreeMap::new(),
        memorial_stars: BTreeMap::new(),
        sects: BTreeSet::new(),
        arcs: BTreeSet::new(),
        all_stars: BTreeMap::new(),
    };
    let Some(obs) = db.world.w_observer_state.as_ref() else {
        return s;
    };
    if let Some(Value::Object(wt)) = obs.get("watched_targets") {
        for (id, kv) in wt.iter().filter(|(k, _)| !k.is_empty()) {
            match kv.as_str().unwrap_or("") {
                "sect" => {
                    s.sects.insert(id.clone());
                }
                "arc" => {
                    s.arcs.insert(id.clone());
                }
                "" if id.starts_with('s') => {
                    s.sects.insert(id.clone());
                }
                "" if id.starts_with("arc") => {
                    s.arcs.insert(id.clone());
                }
                "person" | "npc" => {
                    s.npc_stars.entry(id.clone()).or_insert(2);
                }
                "" if id.starts_with('p') => {
                    s.npc_stars.entry(id.clone()).or_insert(2);
                }
                _ => {}
            }
        }
    }
    match obs.get("watchlist_npcs") {
        Some(Value::Array(a)) => {
            for item in a {
                if let Some((pid, st)) = parse_star(item) {
                    if item.is_object() {
                        s.npc_stars.insert(pid, st);
                    } else {
                        s.npc_stars.entry(pid).or_insert(st);
                    }
                }
            }
        }
        Some(Value::Object(m)) => {
            s.npc_stars.extend(
                m.iter()
                    .filter(|(k, _)| !k.is_empty())
                    .map(|(k, v)| (k.clone(), v.as_i64().unwrap_or(2))),
            );
        }
        _ => {}
    }
    if let Some(Value::Array(mems)) = obs.get("memorials") {
        s.memorial_stars.extend(mems.iter().filter_map(parse_star));
    }
    push_ids_set(obs.get("watchlist_sects"), &mut s.sects);
    push_ids_set(obs.get("watchlist_arcs"), &mut s.arcs);
    if let Some(Value::Object(stars)) = obs.get("watchlist_stars") {
        for (k, v) in stars.iter().filter(|(k, _)| !k.is_empty()) {
            if let Some(st) = v.as_i64() {
                s.all_stars.insert(k.clone(), st);
                if k.starts_with('p') {
                    s.npc_stars.insert(k.clone(), st);
                }
                if s.memorial_stars.contains_key(k) {
                    s.memorial_stars.insert(k.clone(), st);
                }
            }
        }
    }
    s
}

pub(super) fn target_star(w: &WatchedSets, id: &str) -> i64 {
    w.all_stars.get(id).copied().unwrap_or(2)
}

/// Canonical per-speed real-time minimum pause spacing in milliseconds (`T-080`).
#[must_use]
pub(crate) fn min_realtime_gap_ms_for_speed(speed: &str) -> u32 {
    match speed.trim() {
        "10x" => 10_000,
        "4x" => 8_000,
        _ => 6_000,
    }
}

/// Canonical per-speed base tick interval in milliseconds matching `observer_mode.json`.
#[must_use]
pub(crate) fn base_interval_ms_for_speed(speed: &str) -> u32 {
    match speed.trim() {
        "10x" => 0,
        "4x" => 300,
        _ => 1_200,
    }
}

/// Strictly validates a user-requested Run Until safety cap (`40`, `120`, or `400`).
#[must_use]
pub(crate) fn validate_run_until_cap(cap: u32) -> Option<u32> {
    RUN_UNTIL_CAP_OPTIONS.contains(&cap).then_some(cap)
}

/// Normalizes a persisted Run Until safety cap into one of `40 | 120 | 400`.
#[must_use]
pub(crate) fn normalize_run_until_cap(cap: u32) -> u32 {
    if cap >= 260 {
        400
    } else if cap >= 80 {
        120
    } else {
        40
    }
}

/// Normalizes a Run Until event scope (`"watched_and_top"`, `"watched_only"`, `"world"`).
#[must_use]
pub(crate) fn normalize_run_until_scope(raw: &str) -> &'static str {
    match raw.trim().to_ascii_lowercase().as_str() {
        "watched_only" | "watched" => "watched_only",
        "world" | "all" => "world",
        _ => "watched_and_top",
    }
}

/// Reads active Run Until configuration & progress from `w_observer_state["run_until"]`.
#[must_use]
pub(crate) fn read_run_until_state(db: &WorldDb, cur_abs_season: i64) -> ObserverRunUntilStateDto {
    let ru = db
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("run_until"))
        .and_then(Value::as_object);
    let active = ru
        .and_then(|m| m.get("active"))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let predicate = ru
        .and_then(|m| m.get("predicate"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let cap_seasons = ru
        .and_then(|m| m.get("cap_seasons"))
        .and_then(Value::as_u64)
        .map_or(40, |v| normalize_run_until_cap(v.min(1000) as u32));
    let scope = ru
        .and_then(|m| m.get("scope"))
        .and_then(Value::as_str)
        .map_or("watched_and_top", normalize_run_until_scope)
        .to_owned();
    let start_abs = ru
        .and_then(|m| m.get("start_abs_season"))
        .and_then(Value::as_i64)
        .unwrap_or(cur_abs_season);
    let elapsed = if active {
        (cur_abs_season - start_abs).max(0).min(i64::from(u32::MAX)) as u32
    } else {
        0
    };
    let remaining = if active {
        cap_seasons.saturating_sub(elapsed)
    } else {
        cap_seasons
    };
    ObserverRunUntilStateDto {
        active,
        predicate: if active { predicate } else { None },
        cap_seasons,
        scope,
        start_abs_season: start_abs.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32,
        elapsed_seasons: elapsed,
        remaining_seasons: remaining,
    }
}

/// Builds per-speed real-time auto-pause spacing & Run Until cap metadata for `ObserverDashboardView`.
#[must_use]
pub(crate) fn build_pause_pacing_meta(
    db: &WorldDb,
    active_speed: &str,
    cur_abs_season: i64,
) -> ObserverPausePacingMetaDto {
    let norm_speed = match active_speed.trim() {
        "4x" => "4x",
        "10x" => "10x",
        _ => "1x",
    };
    let ru = read_run_until_state(db, cur_abs_season);
    let speed_spacing = ["1x", "4x", "10x"]
        .into_iter()
        .map(|sp| ObserverSpeedPacingDto {
            speed: sp.to_owned(),
            min_pause_gap_ms: min_realtime_gap_ms_for_speed(sp),
            base_interval_ms: base_interval_ms_for_speed(sp),
        })
        .collect();
    ObserverPausePacingMetaDto {
        active_speed: norm_speed.to_owned(),
        active_min_gap_ms: min_realtime_gap_ms_for_speed(norm_speed),
        speed_spacing,
        followup_bypass_window_seasons: FOLLOWUP_BYPASS_WINDOW_SEASONS as u32,
        vip_star_threshold: VIP_STAR_THRESHOLD,
        run_until_cap_options: RUN_UNTIL_CAP_OPTIONS.to_vec(),
        active_run_until_cap: ru.cap_seasons,
        run_until_scope: ru.scope,
    }
}

/// Rolling-window pacing history derived purely from prior events & explicit observer state.
pub(super) struct StoryPacingHistory {
    pub(super) last_pause_s: i64,
    pub(super) last_trig_s: BTreeMap<&'static str, i64>,
    pub(super) recent_entities: BTreeMap<String, i64>,
    pub(super) recent_arcs: BTreeMap<String, i64>,
}

fn is_active_story_followup(m: &RawMatch, abs_s: i64, hist: &StoryPacingHistory) -> bool {
    let within_win = |prev_s: i64| {
        prev_s >= 0 && abs_s > prev_s && (abs_s - prev_s) <= FOLLOWUP_BYPASS_WINDOW_SEASONS
    };
    if let Some(ref eid) = m.entity_id
        && hist
            .recent_entities
            .get(eid)
            .copied()
            .is_some_and(within_win)
    {
        return true;
    }
    if let Some(ref aid) = m.arc_id
        && hist.recent_arcs.get(aid).copied().is_some_and(within_win)
    {
        return true;
    }
    false
}

pub(super) fn filter_story_matches(
    matches: Vec<RawMatch>,
    w_count: usize,
    abs_s: i64,
    hist: &StoryPacingHistory,
) -> Vec<RawMatch> {
    if matches.is_empty() {
        return matches;
    }
    const TIERS: [(i64, i64, i64, i64, i64, i64, i64); 3] = [
        (4, 0, 0, 68, 4, 4, 12),
        (14, 12, 10, 16, 2, 2, 4),
        (6, 5, 4, 0, 4, 4, 12),
    ];
    let tid = usize::from(w_count > 1) + usize::from(w_count > 8);
    let (mut min_g, glob_g, mut d_g, d_s, dm, dg, dt) = TIERS[tid];
    let lp = hist.last_pause_s;
    let in_d = d_s > 0 && lp >= 0 && abs_s >= lp && (abs_s - lp) >= d_s;
    if in_d {
        (min_g, d_g) = (min_g.min(dm), d_g.min(2));
    }
    let eff_glob = if in_d { glob_g.min(dg) } else { glob_g };
    let within =
        |prev: i64, gap: i64| gap > 0 && prev >= 0 && abs_s >= prev && (abs_s - prev) < gap;
    matches
        .into_iter()
        .filter_map(|mut m| {
            let tk = m.trigger_key;
            // Era shifts & Run Until always pause cleanly.
            if matches!(m.trig_idx, 13..=15) {
                return Some(m);
            }
            // T-080: Active-story follow-up cooldown bypass for ongoing watched narratives.
            if is_active_story_followup(&m, abs_s, hist) {
                m.followup_bypass = true;
                return Some(m);
            }
            // T-080: Reliable 2-star VIP pausing — death of a 2-star VIP never drops silently.
            if m.trig_idx == 0 {
                if m.vip_star >= VIP_STAR_THRESHOLD {
                    return Some(m);
                }
                let ok = !within(lp, eff_glob)
                    && !hist.last_trig_s.get(tk).is_some_and(|&ld| within(ld, d_g));
                return ok.then_some(m);
            }
            // T-080: 2-star VIP high-impact beats (duel, war, succession, betrayal, arc climax)
            // bypass the global inter-pause gap `min_g` while still honoring their authored
            // per-trigger cooldown `eff_pg` (or `eff_glob.max(2)` when `pg == 0`) so large
            // watchlists remain inside the oracle `[12, 28]` per-50y pacing band.
            if m.vip_star >= VIP_STAR_THRESHOLD && matches!(m.trig_idx, 1 | 3 | 4 | 5 | 7) {
                let pg = TRIGS[m.trig_idx].2[tid];
                let eff_pg = if in_d && pg > 0 { pg.min(dt) } else { pg };
                let floor = if eff_pg > 0 { eff_pg } else { eff_glob.max(2) };
                let ok = !hist
                    .last_trig_s
                    .get(tk)
                    .is_some_and(|&lt| within(lt, floor));
                return ok.then_some(m);
            }
            if within(lp, min_g.max(eff_glob)) {
                return None;
            }
            let pg = TRIGS[m.trig_idx].2[tid];
            let eff_pg = if in_d && pg > 0 { pg.min(dt) } else { pg };
            let ok = !hist
                .last_trig_s
                .get(tk)
                .is_some_and(|&lt| within(lt, eff_pg));
            ok.then_some(m)
        })
        .collect()
}

pub(super) fn derive_story_pacing(
    db: &WorldDb,
    ap: &AutoPauseState,
    w: &WatchedSets,
    w_count: usize,
    prev_event_max: u32,
    cur_abs: i64,
) -> StoryPacingHistory {
    let obs = db.world.w_observer_state.as_ref();
    let explicit = obs
        .and_then(|o| o.get("last_auto_pause_season")?.as_i64())
        .unwrap_or(-1);
    let mut hist = StoryPacingHistory {
        last_pause_s: -1,
        last_trig_s: BTreeMap::new(),
        recent_entities: BTreeMap::new(),
        recent_arcs: BTreeMap::new(),
    };
    let win_start = (cur_abs - 80).max(0);
    let mut by_season: BTreeMap<i64, Vec<&EventRecord>> = BTreeMap::new();
    for rid in (1..prev_event_max).rev() {
        let Some(ev) = EventId::from_u32(rid).and_then(|eid| db.events.get(eid)) else {
            continue;
        };
        let ev_abs = ev.year * 4 + ev.season;
        if ev_abs < win_start {
            break;
        }
        if ev_abs < cur_abs {
            by_season.entry(ev_abs).or_default().push(ev);
        }
    }
    for (s_abs, mut evs) in by_season {
        evs.reverse();
        let raw: Vec<RawMatch> = evs
            .into_iter()
            .filter_map(|e| match_single_event(db, ap, w, e, true))
            .collect();
        let kept = filter_story_matches(raw, w_count, s_abs, &hist);
        if !kept.is_empty() {
            hist.last_pause_s = s_abs;
            for km in kept {
                hist.last_trig_s.insert(km.trigger_key, s_abs);
                if let Some(eid) = km.entity_id {
                    hist.recent_entities.insert(eid, s_abs);
                }
                if let Some(aid) = km.arc_id {
                    hist.recent_arcs.insert(aid, s_abs);
                }
            }
        }
    }
    hist.last_pause_s = hist.last_pause_s.max(explicit);
    if explicit >= 0
        && let Some(o) = obs
    {
        if let Some(eid) = o
            .get("last_auto_pause_entity_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            hist.recent_entities
                .entry(eid.to_owned())
                .and_modify(|s| *s = (*s).max(explicit))
                .or_insert(explicit);
        }
        if let Some(aid) = o
            .get("last_auto_pause_arc_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            hist.recent_arcs
                .entry(aid.to_owned())
                .and_modify(|s| *s = (*s).max(explicit))
                .or_insert(explicit);
        }
    }
    hist
}
