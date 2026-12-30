//! Forced world cycle execution, god-mode player flags, and achievement evaluation.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId};
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb};

/// Normalizes canonical v1 storyteller preset IDs and legacy aliases (`RC05-P0-15`).
pub(crate) fn normalize_storyteller_preset(preset: &str) -> Option<&'static str> {
    match preset.trim().to_ascii_lowercase().as_str() {
        "standard" | "story" | "classic" | "balanced" => Some("standard"),
        "peaceful_dao" | "peaceful" => Some("peaceful_dao"),
        "turbulent_jianghu" | "turbulent" => Some("turbulent_jianghu"),
        "cataclysmic_chaos" | "cataclysmic" | "chaotic" | "chaos" => Some("cataclysmic_chaos"),
        "sandbox" => Some("sandbox"),
        "custom" => Some("custom"),
        _ => None,
    }
}

/// Returns per-dial `[min, max]` bounds from `gd.observer_mode.storyteller_rules.bounds`
/// (fallback to canonical `observer_mode.json` bounds, `RC5B-P1-10`).
pub(crate) fn storyteller_dial_bounds(gd: Option<&GameData>, key: &str) -> (f64, f64) {
    if let Some(arr) = gd
        .and_then(|d| d.observer_mode.storyteller_rules.get("bounds"))
        .and_then(DataVal::as_map)
        .and_then(|b| b.get(key))
        .and_then(DataVal::as_list)
        && arr.len() >= 2
        && let (Some(lo), Some(hi)) = (arr[0].as_f64(), arr[1].as_f64())
        && lo.is_finite()
        && hi.is_finite()
        && lo <= hi
    {
        return (lo, hi);
    }
    match key {
        "arc_tempo_mult" | "crisis_freq_mult" => (0.5, 2.5),
        _ => (0.5, 2.0),
    }
}

/// Builds a canonical `world:w_storyteller_rules` record from `gd.observer_mode.storyteller_rules`
/// with fallback to live `observer_mode.json` values (`RC5B-P1-10`).
pub(crate) fn storyteller_rules_for_preset_with_gd(
    gd: Option<&GameData>,
    preset: &str,
) -> OrdMap<String, Value> {
    let canonical = normalize_storyteller_preset(preset).unwrap_or("standard");
    let (fb_mort, fb_bt, fb_qi, fb_war, fb_arc, fb_crisis, fb_bypass) = match canonical {
        "peaceful_dao" => (0.7, 1.15, 1.15, 0.5, 0.85, 0.5, false),
        "turbulent_jianghu" => (1.25, 1.1, 1.0, 1.45, 1.5, 1.45, false),
        "cataclysmic_chaos" => (1.75, 1.35, 1.3, 2.0, 2.2, 2.4, false),
        "sandbox" => (1.0, 1.0, 1.0, 1.0, 1.0, 1.0, true),
        _ => (1.0, 1.0, 1.0, 1.0, 1.0, 1.0, false),
    };
    let pmap = gd
        .and_then(|d| d.observer_mode.storyteller_rules.get("presets"))
        .and_then(DataVal::as_map)
        .and_then(|ps| ps.get(canonical))
        .and_then(DataVal::as_map);
    let read_f = |k: &str, fb: f64| {
        pmap.and_then(|m| m.get(k))
            .and_then(DataVal::as_f64)
            .filter(|v| v.is_finite())
            .unwrap_or(fb)
    };
    let bypass = pmap
        .and_then(|m| m.get("bypass_caps"))
        .and_then(DataVal::as_bool)
        .unwrap_or(fb_bypass);
    let mut map = OrdMap::new();
    map.insert(
        "id".to_owned(),
        Value::String("w_storyteller_rules".to_owned()),
    );
    map.insert("preset".to_owned(), Value::String(canonical.to_owned()));
    map.insert(
        "mortality_mult".to_owned(),
        json!(read_f("mortality_mult", fb_mort)),
    );
    map.insert(
        "breakthrough_mult".to_owned(),
        json!(read_f("breakthrough_mult", fb_bt)),
    );
    map.insert("qi_mult".to_owned(), json!(read_f("qi_mult", fb_qi)));
    map.insert("war_mult".to_owned(), json!(read_f("war_mult", fb_war)));
    map.insert(
        "arc_tempo_mult".to_owned(),
        json!(read_f("arc_tempo_mult", fb_arc)),
    );
    map.insert(
        "crisis_freq_mult".to_owned(),
        json!(read_f("crisis_freq_mult", fb_crisis)),
    );
    map.insert("bypass_caps".to_owned(), Value::Bool(bypass));
    map
}

pub(super) fn consume_god_mode_player_flags(
    db: &mut WorldDb,
    _session: &mut SessionState,
    pid: PersonId,
    _year: i32,
    _season: u32,
    _abs_s: i64,
) {
    // RC14-5B-11: Never write a broken `lead_b: ""` arc from `forced_arc_family` (`sim-story`
    // `arcs.rs:455` consumes `forced_arc_family` on NPCs cleanly; clear any stray flag on player).
    if let Some(p) = db.people.get_mut(pid) {
        if p.is_player {
            p.extras.shift_remove("forced_arc_family");
        }
        // Clear legacy `tribulation_queued` flag without fabricating a choices-less reward modal.
        p.extras.shift_remove("tribulation_queued");
    }
}

/// Appends a deduplicated Thiên Đạo Journal milestone with explicit unlock calendar metadata
/// (`RC16-5B-19`, `IC-W16-M3-INT-03`, `T-079`). Preserves `w_observer_state["milestones"]` as
/// plain string IDs for save/test compatibility and freezes `unlocked_year` on first unlock so it
/// never ticks forward.
pub(crate) fn unlock_observer_milestone_at(
    db: &mut WorldDb,
    milestone_id: &str,
    year: Option<i32>,
    season: Option<u32>,
    summary: Option<&str>,
) {
    let clean = milestone_id.trim();
    if clean.is_empty() {
        return;
    }
    let resolved_year = year.or_else(|| {
        db.world
            .w_clock
            .as_ref()
            .and_then(|c| c.get("year").or_else(|| c.get("kd_year")))
            .and_then(Value::as_i64)
            .map(|y| y as i32)
    });
    let resolved_season = season.or_else(|| {
        db.world
            .w_clock
            .as_ref()
            .and_then(|c| c.get("season_i").or_else(|| c.get("season")))
            .and_then(Value::as_i64)
            .map(|s| s.rem_euclid(4) as u32)
    });
    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    let mut list = obs
        .get("milestones")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let was_present = list
        .iter()
        .any(|v| v.as_str() == Some(clean) || v.get("id").and_then(Value::as_str) == Some(clean));
    if !was_present {
        list.push(Value::String(clean.to_owned()));
        obs.insert("milestones".to_owned(), Value::Array(list));
    }
    let mut records = obs
        .get("milestone_records")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    let already_stamped = records
        .get(clean)
        .and_then(|v| v.get("unlocked_year"))
        .and_then(Value::as_i64)
        .is_some();
    if !was_present && !already_stamped {
        let mut entry = serde_json::Map::new();
        entry.insert("id".to_owned(), Value::String(clean.to_owned()));
        if let Some(y) = resolved_year {
            entry.insert("unlocked_year".to_owned(), json!(y));
        }
        if let Some(s) = resolved_season {
            entry.insert("unlocked_season".to_owned(), json!(s));
        }
        if let Some(sum) = summary.map(str::trim).filter(|s| !s.is_empty()) {
            entry.insert("summary".to_owned(), Value::String(sum.to_owned()));
        }
        records.insert(clean.to_owned(), Value::Object(entry));
        obs.insert("milestone_records".to_owned(), Value::Object(records));
    }
}

/// Evaluates seasonal observer milestones (`first_century_watched`, `witnessed_ascension`,
/// `chronicled_artifact`) over newly logged events (`RC16-5B-19`, `RC-W4R4-07`).
pub(crate) fn evaluate_observer_milestones_tick(
    db: &mut WorldDb,
    prev_event_max: u32,
    cur_year: i32,
    cur_season: u32,
) {
    let start_year = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("start_year"))
        .and_then(Value::as_i64)
        .unwrap_or(1200) as i32;
    if cur_year.saturating_sub(start_year) >= 100 {
        unlock_observer_milestone_at(
            db,
            "first_century_watched",
            Some(cur_year),
            Some(cur_season),
            None,
        );
    }
    let next_max = db.events.next_id();
    let mut saw_ascension = false;
    let mut saw_artifact = false;
    for raw_eid in prev_event_max..next_max {
        let Some(eid) = sim_core::EventId::from_u32(raw_eid) else {
            continue;
        };
        let Some(ev) = db.events.get(eid) else {
            continue;
        };
        let et = ev
            .event_type
            .as_deref()
            .or(ev.kind.as_deref())
            .unwrap_or("");
        if matches!(
            et,
            "ht_ascended" | "player_ascended" | "tribulation_ascension"
        ) || (matches!(
            et,
            "tick_breakthrough"
                | "realm_breakthrough"
                | "breakthrough"
                | "tribulation_breakthrough"
        ) && ev
            .data
            .as_ref()
            .and_then(|d| {
                d.get("to_realm")
                    .or_else(|| d.get("realm_index"))
                    .or_else(|| d.get("new_realm"))
                    .and_then(Value::as_i64)
            })
            .is_some_and(|r| r >= 4))
        {
            saw_ascension = true;
        }
        if matches!(
            et,
            "artifact_forged"
                | "artifact_claimed"
                | "artifact_looted"
                | "artifact_transferred"
                | "divine_transfer_artifact"
                | "divine_relic_lure"
        ) {
            saw_artifact = true;
        }
        if saw_ascension && saw_artifact {
            break;
        }
    }
    if saw_ascension {
        unlock_observer_milestone_at(
            db,
            "witnessed_ascension",
            Some(cur_year),
            Some(cur_season),
            None,
        );
    }
    if saw_artifact {
        unlock_observer_milestone_at(
            db,
            "chronicled_artifact",
            Some(cur_year),
            Some(cur_season),
            None,
        );
    }
}

/// Delegates seasonal achievement unlocking to the single canonical evaluator in
/// `views::lifecycle::evaluate_and_record_achievements` (`RC16-5B-17`, `IC-W16-M3-INT-04`).
pub(super) fn evaluate_achievements(
    db: &mut WorldDb,
    gd: &GameData,
    session: &SessionState,
    pid: PersonId,
) {
    if crate::lifecycle::is_sandbox_authorized(session, db) {
        return;
    }
    crate::views::lifecycle::evaluate_and_record_achievements(db, gd, session, pid);
}

/// Closes every ACTIVE `w_npc_arcs["active"]` arc involving `target` as `FALLBACK_RESOLVED` with
/// `fallback_reason: "actor_possessed"` (closed history in `"arcs"` is never deleted), bumps the
/// lifetime `closed_total`, releases ONLY claims/pointers belonging to the closed arc, writes
/// `pair_cooldowns` from `npc_emergent_arcs.json:pair_arc_cooldown_seasons` and caps
/// `recent_closed_ids` at 64 (`RC15-5B-04`, `IC-W15-M3-01`).
pub(crate) fn release_possessed_npc_arcs(
    db: &mut WorldDb,
    claims: &mut sim_world::ActorClaims,
    year: i32,
    season: u32,
    target: PersonId,
    gd: Option<&GameData>,
) {
    let spy = i64::from(super::helpers::seasons_per_year(gd)).max(1);
    let cooldown = gd
        .and_then(|d| d.npc_emergent_arcs.config.get("pair_arc_cooldown_seasons"))
        .and_then(DataVal::as_i64)
        .unwrap_or(40);
    let abs_s = i64::from(year) * spy + i64::from(season);
    let target_s = target.to_string();
    let mut closed: Vec<(String, Vec<String>)> = Vec::new();
    let mut pairs: Vec<(String, String)> = Vec::new();
    let mut mirrors: Vec<Value> = Vec::new();
    let Some(map) = db.world.w_npc_arcs.as_mut() else {
        return;
    };
    if let Some(Value::Array(active)) = map.get_mut("active") {
        let mut keep = Vec::with_capacity(active.len());
        for v in active.drain(..) {
            let Some(obj) = v.as_object() else {
                keep.push(v);
                continue;
            };
            let role_vals: Vec<&str> = obj
                .get("roles")
                .and_then(Value::as_object)
                .map(|r| r.values().filter_map(Value::as_str).collect())
                .unwrap_or_default();
            let lead = |key: &str| {
                obj.get(key)
                    .or_else(|| obj.get("roles").and_then(|r| r.get(key)))
                    .and_then(Value::as_str)
                    .unwrap_or("")
            };
            let (la, lb) = (lead("lead_a"), lead("lead_b"));
            if la != target_s && lb != target_s && !role_vals.iter().any(|r| *r == target_s) {
                keep.push(v);
                continue;
            }
            let aid = obj
                .get("arc_id")
                .or_else(|| obj.get("id"))
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            let mut actors: Vec<String> = vec![target_s.clone()];
            for a in [la, lb].into_iter().chain(role_vals) {
                if !a.is_empty() && !actors.iter().any(|x| x == a) {
                    actors.push(a.to_owned());
                }
            }
            if !la.is_empty() && !lb.is_empty() && la != lb {
                let (lo, hi) = if la <= lb { (la, lb) } else { (lb, la) };
                pairs.push((lo.to_owned(), hi.to_owned()));
            }
            let mut mirror = obj.clone();
            mirror.insert("id".to_owned(), Value::String(aid.clone()));
            mirror.insert("arc_id".to_owned(), Value::String(aid.clone()));
            mirror.insert("state".to_owned(), json!("FALLBACK_RESOLVED"));
            mirror.insert("fallback_reason".to_owned(), json!("actor_possessed"));
            mirrors.push(Value::Object(mirror));
            closed.push((aid, actors));
        }
        *active = keep;
    }
    if closed.is_empty() {
        return;
    }
    let mut archive: Vec<Value> = map
        .get("arcs")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    for m in mirrors {
        let mid = m
            .get("arc_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        archive.retain(|a| {
            let id = a
                .get("arc_id")
                .or_else(|| a.get("id"))
                .and_then(Value::as_str);
            id != Some(mid.as_str())
        });
        archive.push(m);
    }
    if archive.len() > 64 {
        archive.drain(0..archive.len() - 64);
    }
    map.insert("arcs".to_owned(), Value::Array(archive));
    let mut to_release: Vec<(String, String)> = Vec::new();
    if let Some(Value::Object(ac)) = map.get_mut("actor_claims") {
        for (aid, actors) in &closed {
            for a in actors {
                let owned = ac
                    .get(a)
                    .and_then(|e| e.get("ref_id"))
                    .and_then(Value::as_str)
                    == Some(aid.as_str());
                if owned || *a == target_s {
                    ac.remove(a);
                    to_release.push((a.clone(), aid.clone()));
                }
            }
        }
    }
    for (aid, actors) in &closed {
        for a in actors {
            if !aid.is_empty() && !to_release.iter().any(|(x, y)| x == a && y == aid) {
                to_release.push((a.clone(), aid.clone()));
            }
        }
    }
    if !pairs.is_empty() {
        let mut cds = map
            .get("pair_cooldowns")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        for (lo, hi) in pairs {
            cds.insert(format!("{lo}|{hi}"), json!(abs_s + cooldown));
        }
        map.insert("pair_cooldowns".to_owned(), Value::Object(cds));
    }
    let mut recent: Vec<Value> = map
        .get("recent_closed_ids")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let mut total = map
        .get("closed_total")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0);
    for (aid, _) in &closed {
        let val = Value::String(aid.clone());
        if !recent.contains(&val) {
            recent.push(val);
            total += 1;
        }
    }
    if recent.len() > 64 {
        recent.drain(0..recent.len() - 64);
    }
    map.insert("recent_closed_ids".to_owned(), Value::Array(recent));
    map.insert("closed_total".to_owned(), json!(total));
    let _ = claims.release(target, None);
    for (a_s, aid) in &to_release {
        if let Ok(apid) = a_s.parse::<PersonId>()
            && apid != target
            && !aid.is_empty()
        {
            let _ = claims.release(apid, Some(aid.as_str()));
        }
    }
    for (aid, actors) in &closed {
        for a_s in actors {
            let Ok(apid) = a_s.parse::<PersonId>() else {
                continue;
            };
            if let Some(p) = db.people.get_mut(apid)
                && let Some(Value::Object(ag)) = p.agent.as_mut()
                && ag.get("arc_id").and_then(Value::as_str) == Some(aid.as_str())
            {
                ag.remove("arc_id");
            }
        }
    }
}

#[cfg(test)]
mod rc_w4r4_07_tests {
    use super::*;
    use sim_data::EventRecord;

    /// Mandatory 1:1 regression test for `RC-W4R4-07`:
    /// 1. `evaluate_observer_milestones_tick` stamps explicit `cur_season` even when `w_clock == None`
    ///    and catches `"tribulation_ascension"` events for `"witnessed_ascension"`.
    /// 2. Legacy unstamped milestones in `w_observer_state["milestones"]` are never retroactively
    ///    stamped with a fabricated later year on repeat trigger.
    #[test]
    fn rc_w4r4_07_tick_milestones_stamp_explicit_season_catch_tribulation_ascension_and_keep_legacy_unstamped()
     {
        let mut db = WorldDb::new();
        db.world.w_clock = None;
        let mut meta = OrdMap::new();
        meta.insert("start_year".to_owned(), json!(1200));
        db.world.w_meta = Some(meta);

        let prev_max = db.events.next_id();
        let eid = sim_core::EventId::from_u32(db.events.next_id()).expect("alloc event id");
        db.events.insert(
            eid,
            EventRecord {
                id: eid.to_string(),
                event_type: Some("tribulation_ascension".to_owned()),
                year: 1305,
                season: 2,
                text: "Immortal ascended.".to_owned(),
                ..EventRecord::default()
            },
        );

        evaluate_observer_milestones_tick(&mut db, prev_max, 1305, 2);
        let obs = db
            .world
            .w_observer_state
            .as_ref()
            .expect("w_observer_state");
        let records = obs
            .get("milestone_records")
            .and_then(Value::as_object)
            .expect("milestone_records");
        for mid in ["first_century_watched", "witnessed_ascension"] {
            let rec = records
                .get(mid)
                .unwrap_or_else(|| panic!("missing stamped milestone '{mid}'"));
            assert_eq!(rec.get("unlocked_year").and_then(Value::as_i64), Some(1305));
            assert_eq!(rec.get("unlocked_season").and_then(Value::as_i64), Some(2));
        }

        // Part B: legacy unstamped milestone in `milestones` must stay unstamped on repeat trigger.
        let mut legacy_obs = OrdMap::new();
        legacy_obs.insert(
            "milestones".to_owned(),
            json!(["first_divine_intervention"]),
        );
        db.world.w_observer_state = Some(legacy_obs);
        unlock_observer_milestone_at(
            &mut db,
            "first_divine_intervention",
            Some(1350),
            Some(3),
            None,
        );
        let obs2 = db.world.w_observer_state.as_ref().expect("legacy obs");
        let has_fabricated = obs2
            .get("milestone_records")
            .and_then(Value::as_object)
            .is_some_and(|m| m.contains_key("first_divine_intervention"));
        assert!(
            !has_fabricated,
            "legacy unstamped milestone must never be retroactively stamped with fabricated year"
        );
        let dash = crate::views::observer_god::build_observer_dashboard(
            &crate::views::observer_god::ObserverDashboardParams {
                year: 1350,
                season: 3,
                observer_mode: true,
                sandbox_enabled: true,
                storyteller_preset: "standard",
                locale: "en",
                watched_targets: &OrdMap::new(),
                pinned_replays: &[],
                db: &db,
            },
        );
        let entry = dash
            .milestone_entries
            .as_ref()
            .and_then(|v| v.iter().find(|e| e.id == "first_divine_intervention"))
            .expect("legacy milestone present in milestone_entries");
        assert_eq!(
            entry.unlocked_year, None,
            "legacy unstamped milestone must project unlocked_year == None"
        );
    }
}
