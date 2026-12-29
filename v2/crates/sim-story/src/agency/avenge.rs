//! Grounded vengeance targeting and resolution for `avenge_fallen_kin` milestones (`T-071`).
//!
//! Gates `avenge_fallen_kin` strictly on true recorded `slain_kin` / `slain_mentor` memories
//! (or `late_dao_lu.killer_id`) with a living, unavenged `killer_id`, and resolves the milestone
//! directly against that true killer using local FNV-1a keyed RNG (zero `session.rng` draws).

use serde_json::{Value, json};
use sim_core::{GodotPcg32, PersonId};
use sim_data::PersonRecord;
use sim_state::WorldDb;
use sim_world::{
    demographics::{DeathRequest, npc_death_deferred},
    memories::{MemoryInput, normalize_memory_kind, record_memory, record_structured_memory},
    tick_ctx::TickCtx,
};

/// Verified living vengeance target derived from recorded slain-kin / slain-mentor memories.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AvengeTarget {
    /// Living killer who slew the actor's kin or mentor.
    pub killer_id: PersonId,
    /// Slain kin or mentor ID, when recorded.
    pub victim_id: Option<PersonId>,
    /// Canonical motive memory kind (`"slain_kin"` or `"slain_mentor"`).
    pub motive_kind: &'static str,
}

/// Outcome of resolving an active `avenge_fallen_kin` milestone against its pinned killer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AvengeResolution {
    /// The avenger defeated the true killer (and slew them when non-player and decisive).
    Avenged {
        killer_id: PersonId,
        victim_id: Option<PersonId>,
        killer_slain: bool,
    },
    /// The avenger confronted the true killer but was repelled.
    Failed {
        killer_id: PersonId,
        victim_id: Option<PersonId>,
    },
    /// The pinned killer was already dead or gone before the milestone finished.
    TargetGone,
}

fn parse_pid(raw: Option<&str>) -> Option<PersonId> {
    raw.map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<PersonId>().ok())
}

fn effective_power(p: &PersonRecord) -> f64 {
    let base = p.power.filter(|w| *w > 0.0).unwrap_or_else(|| {
        80.0 * sim_core::gmath::pow(2.4, p.realm_index.clamp(0, 4) as f64)
            * (1.0 + (p.stage.clamp(0, 3) as f64) * 0.14)
    });
    base * (0.6 + 0.4 * p.vitality.clamp(0.25, 1.0))
}

fn is_valid_living_killer(db: &WorldDb, avenger: PersonId, killer: PersonId) -> bool {
    killer != avenger
        && db.ledger.player_id() != Some(killer)
        && db
            .people
            .get(killer)
            .is_some_and(|p| p.alive && !p.is_beast && !p.is_player)
}

/// Finds the newest living, unavenged `killer_id` from `pid`'s `slain_kin` / `slain_mentor`
/// memories (falling back to `late_dao_lu.killer_id`). Returns `None` when no true slain-kin
/// or slain-mentor grievance with a living killer exists.
#[must_use]
pub fn find_avenge_target(db: &WorldDb, pid: PersonId) -> Option<AvengeTarget> {
    let person = db.people.get(pid)?;
    let mut avenged_killers: Vec<PersonId> = Vec::new();
    for entry in &person.memories {
        let mk = entry
            .get("kind")
            .or_else(|| entry.get("tag"))
            .and_then(Value::as_str)
            .map(normalize_memory_kind)
            .unwrap_or("");
        if mk == "avenged_kin"
            && let Some(kid) = parse_pid(
                entry
                    .get("killer_id")
                    .or_else(|| entry.get("counterpart"))
                    .and_then(Value::as_str),
            )
            && !avenged_killers.contains(&kid)
        {
            avenged_killers.push(kid);
        }
    }

    for entry in person.memories.iter().rev() {
        let mk = entry
            .get("kind")
            .or_else(|| entry.get("tag"))
            .and_then(Value::as_str)
            .map(normalize_memory_kind)
            .unwrap_or("");
        let motive_kind = match mk {
            "slain_kin" => "slain_kin",
            "slain_mentor" => "slain_mentor",
            _ => continue,
        };
        if entry.get("avenged").and_then(Value::as_bool) == Some(true) {
            continue;
        }
        let Some(killer_id) = parse_pid(entry.get("killer_id").and_then(Value::as_str)) else {
            continue;
        };
        if avenged_killers.contains(&killer_id) || !is_valid_living_killer(db, pid, killer_id) {
            continue;
        }
        let victim_id = parse_pid(
            entry
                .get("victim_id")
                .or_else(|| entry.get("counterpart"))
                .and_then(Value::as_str),
        );
        return Some(AvengeTarget {
            killer_id,
            victim_id,
            motive_kind,
        });
    }

    if let Some(ldl) = person.late_dao_lu.as_ref().and_then(Value::as_object)
        && ldl.get("avenged").and_then(Value::as_bool) != Some(true)
        && let Some(killer_id) = parse_pid(ldl.get("killer_id").and_then(Value::as_str))
        && !avenged_killers.contains(&killer_id)
        && is_valid_living_killer(db, pid, killer_id)
    {
        let victim_id = parse_pid(ldl.get("id").and_then(Value::as_str));
        return Some(AvengeTarget {
            killer_id,
            victim_id,
            motive_kind: "slain_kin",
        });
    }

    None
}

/// Resolves an active `avenge_fallen_kin` milestone strictly against `target_killer`, updating
/// memories (`duel_win` / `avenged_kin` / `duel_defeat`) and settling killer defeat cleanly.
pub fn resolve_avenge_milestone(
    db: &mut WorldDb,
    pid: PersonId,
    target_killer: Option<PersonId>,
    victim_id: Option<PersonId>,
    ctx: &TickCtx,
) -> AvengeResolution {
    let fallback = find_avenge_target(db, pid);
    let Some(killer_id) = target_killer.or_else(|| fallback.as_ref().map(|t| t.killer_id)) else {
        return AvengeResolution::TargetGone;
    };
    let eff_victim = victim_id.or_else(|| fallback.and_then(|t| t.victim_id));
    if !is_valid_living_killer(db, pid, killer_id) {
        return AvengeResolution::TargetGone;
    }
    let (p_actor, p_killer, killer_is_player) = {
        let Some(actor) = db.people.get(pid) else {
            return AvengeResolution::TargetGone;
        };
        let Some(killer) = db.people.get(killer_id) else {
            return AvengeResolution::TargetGone;
        };
        (
            effective_power(actor),
            effective_power(killer),
            killer.is_player,
        )
    };
    let win_prob = (p_actor / (p_actor + p_killer).max(1e-6)).clamp(0.15, 0.85);
    let mut lrng = GodotPcg32::keyed(
        ctx.seed,
        &format!("avenge_res:{pid}:{killer_id}:{}", ctx.abs_season),
    );
    let killer_s = killer_id.to_string();
    let pid_s = pid.to_string();

    if f64::from(lrng.randf()) < win_prob {
        if let Some(actor) = db.people.get_mut(pid) {
            for entry in &mut actor.memories {
                let mk = entry
                    .get("kind")
                    .or_else(|| entry.get("tag"))
                    .and_then(Value::as_str)
                    .map(normalize_memory_kind)
                    .unwrap_or("");
                if matches!(mk, "slain_kin" | "slain_mentor")
                    && entry.get("killer_id").and_then(Value::as_str) == Some(killer_s.as_str())
                    && let Some(obj) = entry.as_object_mut()
                {
                    obj.insert("avenged".to_owned(), Value::Bool(true));
                }
            }
            if let Some(ldl) = actor.late_dao_lu.as_mut().and_then(Value::as_object_mut)
                && ldl.get("killer_id").and_then(Value::as_str) == Some(killer_s.as_str())
            {
                ldl.insert("avenged".to_owned(), Value::Bool(true));
            }
        }
        let mut killer_slain = false;
        if !killer_is_player && (p_actor >= p_killer * 0.8 || f64::from(lrng.randf()) < 0.65) {
            killer_slain = npc_death_deferred(
                db,
                &DeathRequest {
                    person_id: killer_id,
                    year: ctx.year,
                    season: ctx.season,
                    cause: "avenged_kin",
                    cause_key: "duel",
                    killer: Some(pid),
                    heir: None,
                    next_player_id: None,
                },
            )
            .is_ok();
        }
        record_memory(
            db,
            pid,
            json!({
                "yr": ctx.year,
                "s": ctx.season,
                "kind": "duel_win",
                "tag": "duel_win",
                "milestone": "avenge_fallen_kin",
                "other_id": killer_s,
                "killer_id": killer_s,
                "victim_id": eff_victim.map(|v| v.to_string()).unwrap_or_default(),
                "lethal": killer_slain,
            }),
        );
        record_structured_memory(
            db,
            pid,
            MemoryInput {
                kind: "avenged_kin",
                event_id: "",
                text_key: "mem.avenged_kin",
                counterpart: Some(killer_id),
                year: ctx.year,
                season: ctx.season,
            },
        );
        if !killer_slain {
            record_memory(
                db,
                killer_id,
                json!({
                    "yr": ctx.year,
                    "s": ctx.season,
                    "kind": "duel_defeat",
                    "tag": "duel_defeat",
                    "other_id": pid_s,
                    "lethal": false,
                }),
            );
        }
        AvengeResolution::Avenged {
            killer_id,
            victim_id: eff_victim,
            killer_slain,
        }
    } else {
        record_memory(
            db,
            pid,
            json!({
                "yr": ctx.year,
                "s": ctx.season,
                "kind": "duel_defeat",
                "tag": "duel_defeat",
                "milestone": "avenge_fallen_kin",
                "other_id": killer_s,
                "lethal": false,
            }),
        );
        record_memory(
            db,
            killer_id,
            json!({
                "yr": ctx.year,
                "s": ctx.season,
                "kind": "duel_win",
                "tag": "duel_win",
                "other_id": pid_s,
                "lethal": false,
            }),
        );
        AvengeResolution::Failed {
            killer_id,
            victim_id: eff_victim,
        }
    }
}
