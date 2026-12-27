//! Authored quest `outcomes` (`wealth`, `standing`, `injury`, `rank`, `death`) and
//! `qt_p3_war_*` warscore shift execution (`RC15-4B-P1-06`).

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::{DataVal, QuestRecord};
use sim_state::WorldDb;
use sim_world::demographics::{DeathRequest, npc_death};
use sim_world::sects::members::change_standing;

use crate::quests::generator_helpers::{
    apply_npc_injury, apply_npc_rank_step, apply_npc_wealth_conserved, outcome_tie_targets,
    resolve_outcome_sect, resolve_role_person, resolve_wealth_amount,
};
use crate::quests::rewards::rule_f64;
use crate::quests::service_deadlines::apply_war_quest_warscore;

/// Resolved outcome entry copied from `quest_templates.json` onto runtime quests (`RC15-4B-P1-06`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct QuestOutcomeEntry {
    /// Trigger ending (`"completed"` or `"failed"`).
    pub on: String,
    /// Target role (`"offerer"`, `"adversary"`, `"offerer_ties"`, `"adversary_ties"`, `"offerer_sect"`, `"adversary_sect"`).
    pub role: String,
    /// Effect kind (`"wealth"`, `"standing"`, `"injury"`, `"rank"`, `"death"`).
    pub effect: String,
    /// Optional fixed numeric amount.
    #[serde(default)]
    pub amount: Option<f64>,
    /// Optional proportional share of Formula A budget `B`.
    #[serde(default)]
    pub amount_share: Option<f64>,
    /// Pre-resolved integer amount `floor(amount_share * B)` when authored with `amount_share`.
    #[serde(default)]
    pub resolved_amount: Option<i64>,
}

/// Returns `true` when `rec.fields["outcomes"]` contains a `"completed"` `"standing"` outcome for
/// `"offerer_sect"` so `deliver_quest` avoids double-applying scalar `reward_standing`.
#[must_use]
pub(crate) fn has_completed_offerer_standing_outcome(rec: &QuestRecord) -> bool {
    rec.fields
        .get("outcomes")
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|oc| {
                oc.get("on").and_then(Value::as_str) == Some("completed")
                    && oc.get("effect").and_then(Value::as_str) == Some("standing")
                    && matches!(
                        oc.get("role").and_then(Value::as_str),
                        Some("offerer_sect" | "player" | "")
                    )
            })
        })
}

/// Executes all authored `outcomes` matching `ending` plus `qt_p3_war_*` warscore shifts (`RC15-4B-P1-06`).
pub(crate) fn apply_quest_outcomes(
    db: &mut WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
    ending: &str,
    abs_season: i64,
) -> Vec<Value> {
    let mut applied = Vec::new();
    let match_on = match ending {
        "completed" | "orphaned_completed" => "completed",
        "failed" | "lapsed" | "expired" | "abandoned" => "failed",
        _ => return applied,
    };
    let b_val = rec
        .fields
        .get("budget_b")
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
        .max(0.0);
    let wealth_cap =
        (rule_f64("world_wealth_share", 0.50).clamp(0.0, 1.0) * b_val + 1e-6).floor() as i64;
    let inj_max = rule_f64("world_injury_max", 0.40).clamp(0.0, 1.0);
    let stand_max = rule_f64("world_standing_max", 10.0).max(0.0);
    let tie_share = crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get("tie_share")
                .and_then(DataVal::as_map)?
                .get("master")?
                .as_f64()
        })
        .unwrap_or(0.50);
    let outcomes = rec
        .fields
        .get("outcomes")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    for oc in &outcomes {
        if oc.get("on").and_then(Value::as_str) != Some(match_on) {
            continue;
        }
        let role = oc.get("role").and_then(Value::as_str).unwrap_or("");
        let eff = oc.get("effect").and_then(Value::as_str).unwrap_or("");
        match eff {
            "wealth" => {
                let raw_amt = resolve_wealth_amount(oc, b_val, wealth_cap);
                if raw_amt == 0 {
                    continue;
                }
                if matches!(role, "offerer" | "adversary") {
                    if let Some(pid) = resolve_role_person(rec, role) {
                        let moved = apply_npc_wealth_conserved(db, rec, pid, actor_id, raw_amt);
                        if moved.abs() > 1e-6 {
                            applied.push(json!({"role": role, "effect": "wealth", "target_id": pid.to_string(), "amount": moved.round() as i64}));
                        }
                    }
                } else if matches!(role, "offerer_ties" | "adversary_ties")
                    && let Some(root) = resolve_role_person(
                        rec,
                        if role == "offerer_ties" {
                            "offerer"
                        } else {
                            "adversary"
                        },
                    )
                {
                    let ties = outcome_tie_targets(db, root, actor_id);
                    let per = if ties.is_empty() {
                        0
                    } else if raw_amt >= 0 {
                        raw_amt / ties.len() as i64
                    } else {
                        -((-raw_amt) / ties.len() as i64)
                    };
                    if per != 0 {
                        for tid in ties {
                            let moved = apply_npc_wealth_conserved(db, rec, tid, actor_id, per);
                            if moved.abs() > 1e-6 {
                                applied.push(json!({"role": role, "effect": "wealth", "target_id": tid.to_string(), "amount": moved.round() as i64}));
                            }
                        }
                    }
                }
            }
            "standing" => {
                if let Some(sid) = resolve_outcome_sect(db, rec, role)
                    && db
                        .sects
                        .get(sid)
                        .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
                {
                    let amt = oc
                        .get("amount")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .clamp(-stand_max, stand_max);
                    if amt.abs() > 1e-6 {
                        let _ = change_standing(db, sid, actor_id, amt, 0.0);
                        applied.push(json!({"role": role, "effect": "standing", "target_id": sid.to_string(), "amount": amt}));
                    }
                }
            }
            "injury" => {
                let inj = oc
                    .get("amount")
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0)
                    .clamp(0.0, inj_max);
                if inj <= 1e-6 {
                    continue;
                }
                if matches!(role, "offerer" | "adversary") {
                    if let Some(pid) = resolve_role_person(rec, role) {
                        let loss = apply_npc_injury(db, pid, actor_id, inj, 0.05);
                        if loss > 1e-6 {
                            applied.push(json!({"role": role, "effect": "injury", "target_id": pid.to_string(), "amount": loss}));
                        }
                    }
                } else if matches!(role, "offerer_ties" | "adversary_ties")
                    && let Some(root) = resolve_role_person(
                        rec,
                        if role == "offerer_ties" {
                            "offerer"
                        } else {
                            "adversary"
                        },
                    )
                {
                    for tid in outcome_tie_targets(db, root, actor_id) {
                        let loss = apply_npc_injury(db, tid, actor_id, inj * tie_share, 0.05);
                        if loss > 1e-6 {
                            applied.push(json!({"role": role, "effect": "injury", "target_id": tid.to_string(), "amount": loss}));
                        }
                    }
                }
            }
            "rank" if matches!(role, "offerer" | "adversary") => {
                if let Some(pid) = resolve_role_person(rec, role) {
                    let promo = (match_on == "completed" && role == "offerer")
                        || (match_on == "failed" && role == "adversary");
                    if let Some((from, to)) = apply_npc_rank_step(db, pid, actor_id, promo) {
                        applied.push(json!({"role": role, "effect": "rank", "target_id": pid.to_string(), "from": from, "to": to}));
                    }
                }
            }
            "death" if matches!(role, "adversary" | "offerer") => {
                if role == "adversary"
                    && db
                        .quests
                        .get(&rec.id)
                        .unwrap_or(rec)
                        .fields
                        .get("adversary_killed_at_knockout")
                        .and_then(Value::as_bool)
                        == Some(true)
                {
                    continue;
                }
                if let Some(pid) = resolve_role_person(rec, role)
                    && pid != actor_id
                    && db.people.get(pid).is_some_and(|p| p.alive && !p.is_player)
                {
                    let req = DeathRequest {
                        person_id: pid,
                        year: (abs_season / 4) as i32,
                        season: abs_season.rem_euclid(4) as u32,
                        cause: "Quest outcome death",
                        cause_key: "quest_outcome",
                        killer: (role == "adversary").then_some(actor_id),
                        heir: None,
                        next_player_id: None,
                    };
                    if npc_death(db, &req).is_ok() {
                        applied.push(
                            json!({"role": role, "effect": "death", "target_id": pid.to_string()}),
                        );
                    }
                }
            }
            _ => {}
        }
    }
    let tpl_id = rec
        .fields
        .get("template_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    if match_on == "completed"
        && tpl_id.starts_with("qt_p3_war_")
        && let Some(ws) = apply_war_quest_warscore(db, actor_id, rec)
    {
        applied.push(ws);
    }
    applied
}

/// Executes authored adversary `"death"` outcomes immediately at `"defeat"` stage knockout
/// (Rule 17, `quest_service.gd:883-903`, `RC16-4B-P2-05`) and marks `adversary_killed_at_knockout`
/// so final `deliver_quest` never re-runs the kill.
pub(crate) fn apply_adversary_death_at_knockout(
    db: &mut WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
    abs_season: i64,
) -> bool {
    if db
        .quests
        .get(&rec.id)
        .unwrap_or(rec)
        .fields
        .get("adversary_killed_at_knockout")
        .and_then(Value::as_bool)
        == Some(true)
    {
        return false;
    }
    let has_adv_death = rec
        .fields
        .get("outcomes")
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|oc| {
                oc.get("on").and_then(Value::as_str) == Some("completed")
                    && oc.get("role").and_then(Value::as_str) == Some("adversary")
                    && oc.get("effect").and_then(Value::as_str) == Some("death")
            })
        });
    if !has_adv_death {
        return false;
    }
    let Some(pid) = resolve_role_person(rec, "adversary") else {
        return false;
    };
    if pid == actor_id || !db.people.get(pid).is_some_and(|p| p.alive && !p.is_player) {
        return false;
    }
    let req = DeathRequest {
        person_id: pid,
        year: (abs_season / 4) as i32,
        season: abs_season.rem_euclid(4) as u32,
        cause: "Quest outcome death",
        cause_key: "quest_outcome",
        killer: Some(actor_id),
        heir: None,
        next_player_id: None,
    };
    if npc_death(db, &req).is_ok() {
        if let Some(q) = db.quests.get_mut(&rec.id) {
            q.fields
                .insert("adversary_killed_at_knockout".to_owned(), Value::Bool(true));
        }
        return true;
    }
    false
}
