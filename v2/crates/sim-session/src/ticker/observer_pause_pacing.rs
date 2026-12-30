//! Story-preset auto-pause pacing & rolling-window derivation split from
//! `ticker/observer_pause.rs` (`<= 780` LOC, `RC-W4R4-08`).

use std::collections::BTreeMap;

use sim_core::EventId;
use sim_data::EventRecord;
use sim_state::{AutoPauseState, WorldDb};

use super::{RawMatch, TRIGS, WatchedSets, match_single_event};

pub(super) fn filter_story_matches(
    matches: Vec<RawMatch>,
    w_count: usize,
    abs_s: i64,
    last_pause_s: i64,
    last_trig_s: &BTreeMap<&'static str, i64>,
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
    let in_d =
        d_s > 0 && last_pause_s >= 0 && abs_s >= last_pause_s && (abs_s - last_pause_s) >= d_s;
    if in_d {
        (min_g, d_g) = (min_g.min(dm), d_g.min(2));
    }
    let eff_glob = if in_d { glob_g.min(dg) } else { glob_g };
    let within =
        |prev: i64, gap: i64| gap > 0 && prev >= 0 && abs_s >= prev && (abs_s - prev) < gap;
    matches
        .into_iter()
        .filter(|m| {
            let tk = m.trigger_key;
            if matches!(m.trig_idx, 13..=15) {
                return true;
            }
            if m.trig_idx == 0 {
                return !within(last_pause_s, eff_glob)
                    && !last_trig_s.get(tk).is_some_and(|&ld| within(ld, d_g));
            }
            if within(last_pause_s, min_g.max(eff_glob)) {
                return false;
            }
            let pg = TRIGS[m.trig_idx].2[tid];
            let eff_pg = if in_d && pg > 0 { pg.min(dt) } else { pg };
            !last_trig_s.get(tk).is_some_and(|&lt| within(lt, eff_pg))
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
) -> (i64, BTreeMap<&'static str, i64>) {
    let obs = db.world.w_observer_state.as_ref();
    let explicit = obs
        .and_then(|o| o.get("last_auto_pause_season")?.as_i64())
        .unwrap_or(-1);
    let (mut last_pause, mut last_trig) = (-1_i64, BTreeMap::new());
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
        let kept = filter_story_matches(raw, w_count, s_abs, last_pause, &last_trig);
        if !kept.is_empty() {
            last_pause = s_abs;
            for km in kept {
                last_trig.insert(km.trigger_key, s_abs);
            }
        }
    }
    (last_pause.max(explicit), last_trig)
}
