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
        "cataclysmic_chaos" | "chaotic" => Some("cataclysmic_chaos"),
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

/// Appends a deduplicated Thiên Đạo Journal milestone into `w_observer_state["milestones"]`
/// (`RC16-5B-19`, `IC-W16-M3-INT-03`).
pub(crate) fn unlock_observer_milestone(db: &mut WorldDb, milestone_id: &str) {
    let clean = milestone_id.trim();
    if clean.is_empty() {
        return;
    }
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
    if !list.iter().any(|v| v.as_str() == Some(clean)) {
        list.push(Value::String(clean.to_owned()));
        obs.insert("milestones".to_owned(), Value::Array(list));
    }
}

/// Evaluates seasonal observer milestones (`first_century_watched`, `witnessed_ascension`,
/// `chronicled_artifact`) over newly logged events (`RC16-5B-19`).
pub(super) fn evaluate_observer_milestones_tick(
    db: &mut WorldDb,
    prev_event_max: u32,
    cur_year: i32,
) {
    let start_year = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("start_year"))
        .and_then(Value::as_i64)
        .unwrap_or(1200) as i32;
    if cur_year.saturating_sub(start_year) >= 100 {
        unlock_observer_milestone(db, "first_century_watched");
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
        if matches!(et, "ht_ascended" | "player_ascended")
            || (matches!(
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
        unlock_observer_milestone(db, "witnessed_ascension");
    }
    if saw_artifact {
        unlock_observer_milestone(db, "chronicled_artifact");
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
