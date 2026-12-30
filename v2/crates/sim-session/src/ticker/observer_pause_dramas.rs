//! Top-5 headline drama ranking and Run Until (`40 / 120 / 400` season cap) predicate evaluator
//! split from `ticker/observer_pause_pacing.rs` (`T-080`, `<= 780` LOC).

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;
use sim_api::{ObserverPauseEventDto, ObserverWatchlistItemDto};
use sim_core::{EventId, PersonId, SectId};
use sim_state::{AutoPauseState, WorldDb};

use super::super::{RawMatch, WatchedSets, collect_ids, d_str, has_et};
use super::{
    MAX_HEADLINE_DRAMAS, VIP_STAR_THRESHOLD, min_realtime_gap_ms_for_speed, read_run_until_state,
};

/// Computes deterministic drama importance score for an active arc (`T-080`).
#[must_use]
pub(crate) fn compute_arc_drama_score(
    db: &WorldDb,
    obs_state: Option<&sim_core::OrdMap<String, Value>>,
    arc_raw: Option<&Value>,
    item: &ObserverWatchlistItemDto,
) -> i32 {
    let mut score: i32 = 0;
    if item.watched == Some(true) {
        score += 1_000;
    }
    let stage = item.stage.unwrap_or(1).clamp(1, 4);
    score += stage * 110;
    if item.climax_imminent == Some(true) || stage >= 3 {
        score += 320;
    }
    if arc_raw
        .and_then(|v| v.get("divine"))
        .and_then(Value::as_bool)
        == Some(true)
    {
        score += 220;
    }
    if matches!(
        item.family.as_deref(),
        Some("blood_vendetta" | "sect_schism" | "relic_scramble" | "mentor_betrayal")
    ) {
        score += 55;
    }
    let stars = obs_state
        .and_then(|m| m.get("watchlist_stars"))
        .and_then(Value::as_object);
    let mut max_realm: i32 = 0;
    let mut lead_bonus: i32 = 0;
    if let Some(pids) = item.participant_ids.as_ref() {
        for pid_s in pids {
            let star = stars
                .and_then(|m| m.get(pid_s))
                .and_then(Value::as_i64)
                .unwrap_or(0);
            if star >= 2 {
                lead_bonus = lead_bonus.max(600);
            } else if star == 1 {
                lead_bonus = lead_bonus.max(250);
            }
            if let Ok(pid) = pid_s.parse::<PersonId>()
                && let Some(p) = db.people.get(pid)
            {
                if p.observer_watched == Some(true) {
                    lead_bonus = lead_bonus.max(600);
                }
                if p.extras.get("divine_touched").and_then(Value::as_bool) == Some(true) {
                    score += 140;
                }
                max_realm = max_realm.max(p.realm_index.clamp(0, 4) as i32);
                if let Some(sid) = p.sect_id.as_deref().and_then(|s| s.parse::<SectId>().ok())
                    && let Some(sect) = db.sects.get(sid)
                {
                    if sect.leader_id.as_deref() == Some(pid_s.as_str()) {
                        score += 100;
                    }
                    if sect.kind.as_deref() == Some("great") {
                        score += 60;
                    }
                }
            }
        }
    }
    score + lead_bonus + max_realm * 80
}

/// Annotates `arcs` with `drama_score`, `headline_rank` (`1..=5`), and `is_headline`, sorts
/// deterministically, and returns the top 3–5 headline dramas (`T-080`).
pub(crate) fn rank_headline_dramas(
    db: &WorldDb,
    obs_state: Option<&sim_core::OrdMap<String, Value>>,
    arcs: &mut [ObserverWatchlistItemDto],
) -> Vec<ObserverWatchlistItemDto> {
    let raw_by_id: BTreeMap<String, &Value> = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| {
            m.get("active")
                .and_then(Value::as_array)
                .filter(|a| !a.is_empty())
                .or_else(|| m.get("arcs").and_then(Value::as_array))
        })
        .map(|arr| {
            arr.iter()
                .filter_map(|v| {
                    let id = v
                        .get("arc_id")
                        .or_else(|| v.get("id"))
                        .and_then(Value::as_str)?
                        .trim();
                    (!id.is_empty()).then(|| (id.to_owned(), v))
                })
                .collect()
        })
        .unwrap_or_default();

    for item in arcs.iter_mut() {
        let score = compute_arc_drama_score(db, obs_state, raw_by_id.get(&item.id).copied(), item);
        item.drama_score = Some(score);
    }
    arcs.sort_by(|a, b| {
        b.drama_score
            .unwrap_or(0)
            .cmp(&a.drama_score.unwrap_or(0))
            .then_with(|| b.watched.unwrap_or(false).cmp(&a.watched.unwrap_or(false)))
            .then_with(|| {
                b.climax_imminent
                    .unwrap_or(false)
                    .cmp(&a.climax_imminent.unwrap_or(false))
            })
            .then_with(|| b.stage.unwrap_or(0).cmp(&a.stage.unwrap_or(0)))
            .then_with(|| a.id.cmp(&b.id))
    });
    let mut headlines = Vec::with_capacity(MAX_HEADLINE_DRAMAS.min(arcs.len()));
    for (idx, item) in arcs.iter_mut().enumerate() {
        if idx < MAX_HEADLINE_DRAMAS {
            item.headline_rank = Some((idx + 1) as u8);
            item.is_headline = Some(true);
            headlines.push(item.clone());
        } else {
            item.headline_rank = None;
            item.is_headline = Some(false);
        }
    }
    headlines
}

/// Returns the set of top-N active arc IDs directly from `WorldDb` for read-only Run Until scoping.
fn top_headline_arc_ids(db: &WorldDb, w: &WatchedSets, limit: usize) -> BTreeSet<String> {
    let obs = db.world.w_observer_state.as_ref();
    let Some(w_arcs) = db.world.w_npc_arcs.as_ref() else {
        return BTreeSet::new();
    };
    let arr = w_arcs
        .get("active")
        .and_then(Value::as_array)
        .filter(|a| !a.is_empty())
        .or_else(|| w_arcs.get("arcs").and_then(Value::as_array));
    let Some(list) = arr else {
        return BTreeSet::new();
    };
    let mut items = Vec::new();
    for (idx, arc) in list.iter().enumerate() {
        if crate::views::map_snapshot::is_arc_closed(arc) {
            continue;
        }
        let id = arc
            .get("arc_id")
            .or_else(|| arc.get("id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| format!("arc_{idx}"));
        let stage = arc
            .get("stage")
            .and_then(Value::as_i64)
            .unwrap_or(1)
            .clamp(1, 4) as i32;
        let state = arc
            .get("state")
            .or_else(|| arc.get("status"))
            .and_then(Value::as_str)
            .unwrap_or("active");
        let climax = stage >= 2
            || arc.get("climax_imminent").and_then(Value::as_bool) == Some(true)
            || state.eq_ignore_ascii_case("CLIMAX");
        let mut pids = Vec::new();
        for rk in ["lead_a", "lead_b"] {
            if let Some(raw) = arc
                .get("roles")
                .and_then(|r| r.get(rk))
                .or_else(|| arc.get(rk))
                && let Some(s) = raw
                    .as_str()
                    .or_else(|| {
                        raw.as_object().and_then(|m| {
                            m.get("pid")
                                .or_else(|| m.get("person_id"))
                                .or_else(|| m.get("id"))
                                .and_then(Value::as_str)
                        })
                    })
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
            {
                pids.push(s.to_owned());
            }
        }
        let fam = arc
            .get("family")
            .or_else(|| arc.get("variant_id"))
            .and_then(Value::as_str)
            .map(str::to_owned);
        let is_watched = w.arcs.contains(&id);
        items.push(ObserverWatchlistItemDto {
            id,
            name: String::new(),
            subtitle: String::new(),
            star_level: 1,
            watched: Some(is_watched),
            family: fam,
            stage: Some(stage),
            climax_imminent: Some(climax),
            place_id: None,
            place_name: None,
            participant_ids: (!pids.is_empty()).then_some(pids),
            death_year: None,
            killer_id: None,
            killer_name: None,
            portrait_path: None,
            headline_rank: None,
            is_headline: None,
            drama_score: None,
        });
    }
    let top = rank_headline_dramas(db, obs, &mut items);
    top.into_iter().take(limit).map(|x| x.id).collect()
}

/// Evaluates an armed Observer `Run Until` predicate & selectable `40 / 120 / 400` season cap
/// scoped to watched / top-5 headline dramas (strictly read-only, `T-080`).
pub(in super::super) fn evaluate_run_until_event(
    db: &WorldDb,
    ap: &AutoPauseState,
    w: &WatchedSets,
    kept_matches: &[RawMatch],
    prev_event_max: u32,
    cur_abs: i64,
    speed: &str,
) -> Option<ObserverPauseEventDto> {
    if !ap.run_until_target_reached {
        return None;
    }
    let ru = read_run_until_state(db, cur_abs);
    if !ru.active {
        return None;
    }
    let pred = ru.predicate.as_deref().unwrap_or("next_watched_event");
    let scope = ru.scope.as_str();
    let top_arcs = if scope == "watched_and_top" {
        top_headline_arc_ids(db, w, MAX_HEADLINE_DRAMAS)
    } else {
        BTreeSet::new()
    };
    let next_max = db.events.next_id();
    let mut matched_reason: Option<String> = None;

    if let Some(target_year_s) = pred.strip_prefix("year_n:") {
        if let Ok(target_y) = target_year_s.trim().parse::<i64>()
            && (cur_abs / 4) >= target_y
        {
            matched_reason = Some(format!("Run Until reached: Year {target_y}"));
        }
    } else if let Some(target_pid) = pred.strip_prefix("npc_breakthrough_or_death:") {
        let tid = target_pid.trim();
        for rid in prev_event_max..next_max {
            let Some(ev) = EventId::from_u32(rid).and_then(|eid| db.events.get(eid)) else {
                continue;
            };
            let et = ev
                .event_type
                .as_deref()
                .or(ev.kind.as_deref())
                .unwrap_or("");
            let relevant = has_et(
                "tick_death|tick_duel_kill|divine_death|tribulation_death|npc_agency_death|npc_death|tick_breakthrough|realm_breakthrough|breakthrough|tribulation_breakthrough",
                et,
            );
            if relevant {
                let ppl = collect_ids(
                    ev,
                    'p',
                    "a|b|winner|loser",
                    "person_id|pid|actor_id|target_id|victim_id|dead|dead_id|winner_id|loser_id",
                    false,
                );
                if ppl.iter().any(|p| p == tid) {
                    matched_reason = Some(format!(
                        "Run Until reached: {tid} breakthrough or death ({et})"
                    ));
                    break;
                }
            }
        }
    } else {
        match pred {
            "next_era" => {
                for rid in prev_event_max..next_max {
                    let Some(ev) = EventId::from_u32(rid).and_then(|eid| db.events.get(eid)) else {
                        continue;
                    };
                    let et = ev
                        .event_type
                        .as_deref()
                        .or(ev.kind.as_deref())
                        .unwrap_or("");
                    if et == "dynamic_era_shift"
                        || matches!(
                            (d_str(ev, "era_id"), d_str(ev, "prev_era_id")),
                            (Some(a), Some(b)) if a.trim() != b.trim()
                        )
                    {
                        matched_reason = Some("Run Until reached: next era shift".to_owned());
                        break;
                    }
                }
            }
            "next_arc_climax" | "next_headline_drama" => {
                for rid in prev_event_max..next_max {
                    let Some(ev) = EventId::from_u32(rid).and_then(|eid| db.events.get(eid)) else {
                        continue;
                    };
                    let et = ev
                        .event_type
                        .as_deref()
                        .or(ev.kind.as_deref())
                        .unwrap_or("");
                    if !has_et("arc_climax|arc_resolved|arc_fallback_resolved", et) {
                        continue;
                    }
                    let aid = d_str(ev, "arc_id")
                        .or_else(|| ev.extras.get("arc_id").and_then(Value::as_str))
                        .unwrap_or("");
                    let in_scope = match scope {
                        "world" => true,
                        "watched_only" => !aid.is_empty() && w.arcs.contains(aid),
                        _ => !aid.is_empty() && (w.arcs.contains(aid) || top_arcs.contains(aid)),
                    };
                    if in_scope {
                        matched_reason = Some(format!(
                            "Run Until reached: headline drama climax ({aid}, scope={scope})"
                        ));
                        break;
                    }
                }
            }
            _ => {
                let hit_watched = if scope == "world" {
                    !kept_matches.is_empty()
                } else {
                    kept_matches.iter().any(|m| {
                        m.vip_star >= VIP_STAR_THRESHOLD
                            || matches!(m.trig_idx, 0 | 1 | 3 | 4 | 5 | 7 | 8 | 9 | 10 | 11)
                    })
                };
                if hit_watched {
                    matched_reason = Some(format!(
                        "Run Until reached: next watched event (scope={scope})"
                    ));
                } else if matches!(scope, "watched_and_top" | "world") {
                    for rid in prev_event_max..next_max {
                        let Some(ev) = EventId::from_u32(rid).and_then(|eid| db.events.get(eid))
                        else {
                            continue;
                        };
                        let et = ev
                            .event_type
                            .as_deref()
                            .or(ev.kind.as_deref())
                            .unwrap_or("");
                        let aid = d_str(ev, "arc_id")
                            .or_else(|| ev.extras.get("arc_id").and_then(Value::as_str))
                            .unwrap_or("");
                        let arc_ok =
                            scope == "world" || (!aid.is_empty() && top_arcs.contains(aid));
                        if arc_ok && has_et("arc_climax|arc_resolved|arc_duel", et) {
                            matched_reason = Some(format!(
                                "Run Until reached: top headline drama event ({aid})"
                            ));
                            break;
                        }
                    }
                }
            }
        }
    }

    let reason = matched_reason.or_else(|| {
        (ru.elapsed_seasons >= ru.cap_seasons).then(|| {
            format!(
                "Run Until paused at {}-season safety cap (scope={scope})",
                ru.cap_seasons
            )
        })
    })?;
    Some(ObserverPauseEventDto {
        id: format!("pause_run_until_{cur_abs}"),
        trigger_key: "run_until_target_reached".to_owned(),
        headline: reason.clone(),
        is_duel: false,
        spoiler_text: None,
        replay_id: None,
        entity_id: None,
        entity_kind: None,
        detail: Some(format!("cap={} seasons · scope={scope}", ru.cap_seasons)),
        category_label: Some("CLOCK".to_owned()),
        linked_duel_id: None,
        actor_portrait_url: None,
        actor_dead: None,
        tile: None,
        run_until_reason: Some(reason),
        followup_bypass: Some(false),
        vip_priority: Some(false),
        min_realtime_gap_ms: Some(min_realtime_gap_ms_for_speed(speed)),
        arc_id: None,
    })
}
