//! `T-080` Observer Run Until command handlers, post-tick housekeeping, and refill view projection
//! split from `actions/observer_refill.rs` (`<= 780` LOC hard cap).

use std::collections::BTreeSet;

use serde_json::{Value, json};
use sim_api::{ObserverRefillCandidateDto, ObserverWatchlistRefillDto, Reply};
use sim_core::{OrdMap, PersonId};
use sim_state::WorldDb;

use crate::actions::{ActionCtx, ack, err};
use crate::ticker::observer_pause::pacing::{normalize_run_until_scope, validate_run_until_cap};
use crate::views::Lang;

use super::{
    auto_refill_fallen_watched_tick, collect_refill_candidates, format_refill_candidate_reason,
    format_refill_explanation,
};

/// Builds localized [`ObserverWatchlistRefillDto`] entries for `ObserverDashboardView` (`T-080`),
/// merging persisted auto-refill notices with live heir/rival suggestions for fallen watched NPCs.
#[must_use]
pub(crate) fn collect_watchlist_refill_views(
    db: &WorldDb,
    obs_state: Option<&OrdMap<String, Value>>,
    merged_watched: &OrdMap<String, String>,
    lang: Lang,
) -> Vec<ObserverWatchlistRefillDto> {
    let dismissed: BTreeSet<String> = obs_state
        .and_then(|o| o.get("dismissed_refills"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let watched_set: BTreeSet<String> = merged_watched.keys().cloned().collect();
    let mut out = Vec::new();
    let mut seen_fallen = BTreeSet::new();

    if let Some(arr) = obs_state
        .and_then(|o| o.get("watchlist_refill_notices"))
        .and_then(Value::as_array)
    {
        for entry in arr.iter().rev() {
            let Some(fid) = entry
                .get("fallen_person_id")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
            else {
                continue;
            };
            if dismissed.contains(fid) || !seen_fallen.insert(fid.to_owned()) {
                continue;
            }
            let fname = entry
                .get("fallen_person_name")
                .and_then(Value::as_str)
                .map(str::to_owned)
                .or_else(|| {
                    fid.parse::<PersonId>()
                        .ok()
                        .and_then(|p| db.people.get(p))
                        .map(crate::views::display_person_name)
                })
                .unwrap_or_else(|| fid.to_owned());
            let death_year = entry
                .get("death_year")
                .and_then(Value::as_i64)
                .map(|y| y as i32);
            let auto_applied = entry
                .get("auto_applied")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let mut replacement_id = entry
                .get("replacement_id")
                .and_then(Value::as_str)
                .map(str::to_owned);
            let mut replacement_name = entry
                .get("replacement_name")
                .and_then(Value::as_str)
                .map(str::to_owned);
            let mut replacement_kind = entry
                .get("replacement_kind")
                .and_then(Value::as_str)
                .map(str::to_owned);
            let mut suggestions: Vec<ObserverRefillCandidateDto> = entry
                .get("suggestions")
                .and_then(Value::as_array)
                .map(|sarr| {
                    sarr.iter()
                        .filter_map(|v| {
                            let pid_s = v.get("person_id")?.as_str()?;
                            let pid = pid_s.parse::<PersonId>().ok()?;
                            let p = db.people.get(pid)?;
                            if !p.alive
                                || p.is_beast
                                || p.extras.get("ascended").and_then(Value::as_bool) == Some(true)
                            {
                                return None;
                            }
                            let rk = v.get("relation_kind")?.as_str()?;
                            Some(ObserverRefillCandidateDto {
                                person_id: pid_s.to_owned(),
                                name: crate::views::display_person_name(p),
                                relation_kind: rk.to_owned(),
                                realm_index: p.realm_index.clamp(0, 4) as i32,
                                reason: format_refill_candidate_reason(rk, &fname, lang),
                            })
                        })
                        .collect()
                })
                .unwrap_or_default();
            if suggestions.is_empty()
                && let Ok(fpid) = fid.parse::<PersonId>()
            {
                suggestions = collect_refill_candidates(db, fpid, &watched_set, lang);
            }
            if !auto_applied {
                let first = suggestions.first();
                replacement_id = first.map(|c| c.person_id.clone());
                replacement_name = first.map(|c| c.name.clone());
                replacement_kind = first.map(|c| c.relation_kind.clone());
            } else if let Some(ref rid) = replacement_id
                && let Ok(rpid) = rid.parse::<PersonId>()
                && let Some(rp) = db.people.get(rpid)
            {
                replacement_name = Some(crate::views::display_person_name(rp));
            }
            let chosen_for_expl = if auto_applied {
                replacement_id
                    .as_deref()
                    .and_then(|rid| suggestions.iter().find(|c| c.person_id == rid))
                    .or_else(|| suggestions.first())
            } else {
                suggestions.first()
            };
            let alt_for_expl = suggestions
                .iter()
                .find(|c| chosen_for_expl.is_none_or(|ch| ch.person_id != c.person_id));
            let explanation = format_refill_explanation(
                &fname,
                death_year,
                chosen_for_expl,
                auto_applied,
                alt_for_expl,
                lang,
            );
            out.push(ObserverWatchlistRefillDto {
                fallen_person_id: fid.to_owned(),
                fallen_person_name: fname,
                death_year,
                auto_applied,
                replacement_id,
                replacement_name,
                replacement_kind,
                explanation,
                suggestions,
            });
        }
    }

    for (tid, kind) in merged_watched.iter() {
        if kind != "person" || dismissed.contains(tid) || seen_fallen.contains(tid) {
            continue;
        }
        let Ok(fpid) = tid.parse::<PersonId>() else {
            continue;
        };
        let Some(p) = db.people.get(fpid) else {
            continue;
        };
        if p.alive || p.is_beast {
            continue;
        }
        seen_fallen.insert(tid.clone());
        let fname = crate::views::display_person_name(p);
        let death_year = p.death_year.map(|y| y as i32);
        let suggestions = collect_refill_candidates(db, fpid, &watched_set, lang);
        let chosen = suggestions.first();
        let explanation =
            format_refill_explanation(&fname, death_year, chosen, false, suggestions.get(1), lang);
        out.push(ObserverWatchlistRefillDto {
            fallen_person_id: tid.clone(),
            fallen_person_name: fname,
            death_year,
            auto_applied: false,
            replacement_id: chosen.map(|c| c.person_id.clone()),
            replacement_name: chosen.map(|c| c.name.clone()),
            replacement_kind: chosen.map(|c| c.relation_kind.clone()),
            explanation,
            suggestions,
        });
    }
    out.truncate(12);
    out
}

/// Runs post-pause observer housekeeping on `observer_only` ticks: disarms an active Run Until
/// when `run_until_target_reached` fires, and auto-refills newly fallen watched cultivators.
pub(crate) fn finish_observer_tick(
    db: &mut WorldDb,
    gd: Option<&sim_data::GameData>,
    cur_year: i32,
    pause_events: &[sim_api::ObserverPauseEventDto],
) {
    if pause_events
        .iter()
        .any(|e| e.trigger_key == "run_until_target_reached")
        && let Some(obs) = db.world.w_observer_state.as_mut()
        && let Some(Value::Object(ru)) = obs.get_mut("run_until")
    {
        ru.insert("active".to_owned(), Value::Bool(false));
    }
    auto_refill_fallen_watched_tick(db, gd, cur_year);
}

/// Handles Observer Run Until (`set_run_until`, `set_run_until_cap`, `clear_run_until`) and
/// `dismiss_watchlist_refill` via `Command::WorldMiscOp` (`T-080`).
pub(crate) fn handle_observer_pacing_misc_op(
    op: &str,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let abs_s = ctx.abs_season();
    let obs = ctx
        .db
        .world
        .w_observer_state
        .get_or_insert_with(OrdMap::new);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );

    match op.trim() {
        "clear_run_until" => {
            let mut ru = obs
                .get("run_until")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            ru.insert("active".to_owned(), Value::Bool(false));
            ru.remove("predicate");
            obs.insert("run_until".to_owned(), Value::Object(ru));
            crate::ticker::helpers::bump_state_revision(ctx.db);
            ack("clear_run_until", "Run Until cleared.".to_owned())
        }
        "set_run_until_cap" => {
            let cap_raw = aux_id
                .or(target_id)
                .and_then(|s| s.trim().parse::<u32>().ok())
                .unwrap_or(0);
            let Some(cap) = validate_run_until_cap(cap_raw) else {
                return err(
                    "invalid_run_until_cap",
                    "Run Until cap must be 40, 120, or 400 seasons.",
                );
            };
            let mut ru = obs
                .get("run_until")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            let existing_scope = ru.get("scope").and_then(Value::as_str);
            let scope = target_id
                .map(str::trim)
                .filter(|s| !s.is_empty() && s.parse::<u32>().is_err())
                .or(existing_scope)
                .map_or("watched_and_top", normalize_run_until_scope)
                .to_owned();
            ru.insert("cap_seasons".to_owned(), json!(cap));
            ru.insert("scope".to_owned(), Value::String(scope.clone()));
            obs.insert("run_until".to_owned(), Value::Object(ru));
            crate::ticker::helpers::bump_state_revision(ctx.db);
            ack(
                "set_run_until_cap",
                format!("Run Until cap set to {cap} seasons (scope={scope})."),
            )
        }
        "set_run_until" => {
            if flag == Some(false) {
                let mut ru = obs
                    .get("run_until")
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                ru.insert("active".to_owned(), Value::Bool(false));
                obs.insert("run_until".to_owned(), Value::Object(ru));
                crate::ticker::helpers::bump_state_revision(ctx.db);
                return ack("set_run_until", "Run Until disarmed.".to_owned());
            }
            let pred = target_id
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .unwrap_or("next_watched_event");
            let (cap_opt, scope_opt) = match aux_id.map(str::trim).filter(|s| !s.is_empty()) {
                Some(raw) => match raw.split_once(':') {
                    Some((c, sc)) => (c.trim().parse::<u32>().ok(), Some(sc.trim())),
                    None => (raw.parse::<u32>().ok(), None),
                },
                None => (None, None),
            };
            let existing_cap = obs
                .get("run_until")
                .and_then(|v| v.get("cap_seasons"))
                .and_then(Value::as_u64)
                .map(|v| v as u32);
            let cap = match cap_opt {
                Some(c) => match validate_run_until_cap(c) {
                    Some(valid) => valid,
                    None => {
                        return err(
                            "invalid_run_until_cap",
                            format!("Invalid Run Until cap '{c}'; expected 40, 120, or 400."),
                        );
                    }
                },
                None => existing_cap.and_then(validate_run_until_cap).unwrap_or(40),
            };
            let existing_scope = obs
                .get("run_until")
                .and_then(|v| v.get("scope"))
                .and_then(Value::as_str);
            let scope = scope_opt
                .or(existing_scope)
                .map_or("watched_and_top", normalize_run_until_scope);
            obs.insert(
                "run_until".to_owned(),
                json!({
                    "active": true,
                    "predicate": pred,
                    "cap_seasons": cap,
                    "scope": scope,
                    "start_abs_season": abs_s,
                }),
            );
            crate::ticker::helpers::bump_state_revision(ctx.db);
            ack(
                "set_run_until",
                format!("Run Until armed: {pred} (cap={cap}, scope={scope})."),
            )
        }
        "dismiss_watchlist_refill" => {
            let fid = target_id.map(str::trim).unwrap_or("");
            if fid.is_empty() {
                return err("invalid_target", "fallen_person_id required.");
            }
            let mut dis = obs
                .get("dismissed_refills")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            if !dis.iter().any(|v| v.as_str() == Some(fid)) {
                dis.push(Value::String(fid.to_owned()));
            }
            obs.insert("dismissed_refills".to_owned(), Value::Array(dis));
            crate::ticker::helpers::bump_state_revision(ctx.db);
            ack(
                "dismiss_watchlist_refill",
                format!("dismissed refill for {fid}"),
            )
        }
        other => err("unknown_world_misc_op", format!("Unknown op '{other}'.")),
    }
}
