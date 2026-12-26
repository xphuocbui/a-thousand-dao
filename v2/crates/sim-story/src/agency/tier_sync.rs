//! Agent tier soft-demotion and travel state-sync helpers extracted from `agency::mod`
//! to keep `agency/mod.rs` well under `780` LOC (`RC504-P2-22`, `RC504-P3-18`).

use serde_json::{Map, Value, json};
use sim_data::PersonRecord;

use crate::agency::ambition::GOAL_CULTIVATE_DILIGENTLY;
use crate::agency::tier_cadence::{STATE_IDLE, STATE_PURSUING_LOCAL, STATE_TRAVELING};

/// Prunes expired `goal_cooldowns` entries (`exp <= abs_season`) and removes empty maps
/// (`RC15-4B-P2-09`).
pub(super) fn prune_expired_goal_cooldowns(p: &mut PersonRecord, abs_season: i64) {
    let Some(ag) = p.agent.as_mut().and_then(Value::as_object_mut) else {
        return;
    };
    let remove_map = if let Some(Value::Object(cds)) = ag.get_mut("goal_cooldowns") {
        cds.retain(|_, v| v.as_i64().is_some_and(|exp| exp > abs_season));
        cds.is_empty()
    } else {
        false
    };
    if remove_map {
        ag.remove("goal_cooldowns");
    }
}

/// Resets a Tier-2 cultivating agent back to `STATE_IDLE` and clears stale `ambitions`
/// when metadata (e.g. active cooldowns) prevents dropping `p.agent` (`RC15-4B-P2-09`).
pub(super) fn reset_idle_agent_state(p: &mut PersonRecord) {
    let Some(ag) = p.agent.as_mut().and_then(Value::as_object_mut) else {
        return;
    };
    ag.insert("state".to_owned(), Value::String(STATE_IDLE.to_owned()));
    ag.remove("ambitions");
}

/// Soft-demotes `sticky_tier` by one step toward `floor_tier`, refreshes
/// `last_notable_season = abs_season` so the agent cannot collapse 2 tiers in 2 seasons,
/// and returns the post-demotion effective tier (`RC504-P2-22`, `RC4B-P2-08`).
pub(super) fn apply_soft_demotion(p: &mut PersonRecord, floor_tier: i32, abs_season: i64) -> i32 {
    let floor_c = floor_tier.clamp(0, 2);
    let Some(ag) = p.agent.as_mut().and_then(Value::as_object_mut) else {
        return floor_c;
    };
    let cur = ag
        .get("sticky_tier")
        .and_then(Value::as_i64)
        .unwrap_or(2)
        .clamp(0, 2) as i32;
    let next = (cur + 1).min(floor_c).min(2);
    ag.insert(
        "sticky_tier".to_owned(),
        Value::Number(i64::from(next).into()),
    );
    ag.insert("tier".to_owned(), Value::Number(i64::from(next).into()));
    ag.insert("last_notable_season".to_owned(), json!(abs_season));
    floor_c.min(next)
}

/// Synchronizes `tier`, `sticky_tier`, `state`, and `ambitions` onto `p.agent`
/// (shared between local and travel branches so travel launches never leave stale metadata).
pub(super) fn sync_agent_metadata(
    agent_obj: &mut Map<String, Value>,
    eff_tier: i32,
    state_str: &str,
    chosen_goal: &str,
    abs_season: i64,
) {
    if agent_obj.get("tier").and_then(Value::as_i64) != Some(i64::from(eff_tier)) {
        agent_obj.insert("tier".to_owned(), Value::Number(i64::from(eff_tier).into()));
    }
    if !agent_obj.contains_key("sticky_tier") {
        agent_obj.insert("sticky_tier".to_owned(), Value::Number(2.into()));
    }
    if agent_obj.get("state").and_then(Value::as_str) != Some(state_str) {
        agent_obj.insert("state".to_owned(), Value::String(state_str.to_owned()));
    }
    let mut reused_amb = false;
    if let Some(Value::Array(arr)) = agent_obj.get_mut("ambitions")
        && arr.len() == 1
        && let Some(entry) = arr[0].as_object_mut()
    {
        reused_amb = true;
        if entry.get("id").and_then(Value::as_str) != Some(chosen_goal) {
            entry.insert("id".to_owned(), Value::String(chosen_goal.to_owned()));
            entry.insert(
                "started_season".to_owned(),
                Value::Number(abs_season.into()),
            );
        }
    }
    if !reused_amb {
        let mut entry = Map::with_capacity(2);
        entry.insert("id".to_owned(), Value::String(chosen_goal.to_owned()));
        entry.insert(
            "started_season".to_owned(),
            Value::Number(abs_season.into()),
        );
        agent_obj.insert(
            "ambitions".to_owned(),
            Value::Array(vec![Value::Object(entry)]),
        );
    }
}

/// Applies the travel launch or local state update to `p.agent`, persisting `goal_cooldowns`
/// when `cooldown_seasons > 0` (`RC6-04-P1-30`), returning `true` when travel started.
pub(super) fn apply_eval_state(
    p: &mut PersonRecord,
    eff_tier: i32,
    chosen_goal: &str,
    cooldown_seasons: i64,
    start_travel: Option<(String, i64)>,
    abs_season: i64,
) -> bool {
    let write_cd = |ag: &mut Map<String, Value>| {
        if cooldown_seasons > 0 && chosen_goal != GOAL_CULTIVATE_DILIGENTLY {
            let cds_val = ag
                .entry("goal_cooldowns".to_owned())
                .or_insert_with(|| Value::Object(Map::new()));
            if let Some(cds) = cds_val.as_object_mut() {
                cds.insert(
                    chosen_goal.to_owned(),
                    Value::Number((abs_season + cooldown_seasons).into()),
                );
            }
        }
    };
    if let Some((dest, eta)) = start_travel {
        if p.alive && !p.is_player && !p.is_beast {
            let origin = p.location_id.clone().unwrap_or_default();
            let ag_val = p.agent.get_or_insert_with(|| Value::Object(Map::new()));
            if let Some(ag) = ag_val.as_object_mut() {
                sync_agent_metadata(ag, eff_tier, STATE_TRAVELING, chosen_goal, abs_season);
                write_cd(ag);
                ag.insert(
                    "travel".to_owned(),
                    json!({
                        "origin": origin,
                        "dest": dest,
                        "goal_id": chosen_goal,
                        "depart_season": abs_season,
                        "arrive_season": abs_season + eta,
                    }),
                );
                return true;
            }
        }
        return false;
    }
    let state_str = if chosen_goal == GOAL_CULTIVATE_DILIGENTLY {
        STATE_IDLE
    } else {
        STATE_PURSUING_LOCAL
    };
    let agent_val = p.agent.get_or_insert_with(|| Value::Object(Map::new()));
    if let Some(agent_obj) = agent_val.as_object_mut() {
        sync_agent_metadata(agent_obj, eff_tier, state_str, chosen_goal, abs_season);
        write_cd(agent_obj);
    }
    false
}
