//! Scripted living-world historical beats (`S8_scripted`).
//!
//! Evaluates timed cast/world milestones deterministically, tracks fired and skipped
//! outcomes in `db.world.extras["w_scripted_events"]`, and coordinates actor reservations
//! through [`ActorClaims`].

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, SectId};
use sim_data::EventRecord;
use sim_state::{MoneyCause, WorldDb};
use sim_world::{
    sects::apply_sect_event_effect,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

/// Canonical `ActorClaims` owner tag matching `ScriptedWorldEvents.CLAIM_OWNER`.
pub const CLAIM_OWNER: &str = "scripted";
/// World table extras key tracking fired/skipped scripted event outcomes.
pub const WORLD_STATE_KEY: &str = "w_scripted_events";
/// Outcome marker when a required cast actor is absent or deceased.
pub const OUTCOME_SKIPPED_DEAD: &str = "skipped_dead";
/// Outcome marker when no authored branch matches current world flags.
pub const OUTCOME_SKIPPED_NO_BRANCH: &str = "skipped_no_branch";

/// Single authored branch inside a [`ScriptedEventDef`].
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct ScriptedBranch {
    /// Branch identifier (`"default"`).
    pub branch_id: String,
    /// Optional world-scope flag that must be set for this branch to match.
    pub required_world_flag: Option<String>,
    /// Optional world-scope flag that blocks this branch.
    pub forbidden_world_flag: Option<String>,
    /// Chronicle text key or markup line.
    pub text: String,
    /// Optional sect key/ID receiving a treasury/loyalty delta.
    pub sect_id: Option<String>,
    /// Optional sect treasury delta routed through `MoneyLedger`.
    pub sect_treasury_delta: f64,
    /// Optional sect loyalty delta.
    pub sect_loyalty_delta: f64,
    /// World flags to set on commit.
    pub set_world_flags: Vec<String>,
}

/// Authored timed living-world event definition (`world_scripted_events.json`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct ScriptedEventDef {
    /// Unique event identifier.
    pub id: String,
    /// Scheduled year.
    pub year: i32,
    /// Scheduled season (`0..=3`).
    pub season: u32,
    /// Required living cast keys or person IDs.
    pub required_cast: Vec<String>,
    /// Ordered candidate branches (first matching wins).
    pub branches: Vec<ScriptedBranch>,
}

/// Result summary for `S8_scripted`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8ScriptedResult {
    /// Event IDs logged into `db.events`.
    pub event_ids: Vec<EventId>,
    /// Scripted IDs newly marked fired.
    pub fired: Vec<String>,
    /// Scripted IDs marked skipped (`skipped_dead` or `skipped_no_branch`).
    pub skipped: Vec<String>,
}

/// Executes `S8_scripted` for the current tick context.
pub fn tick_s8_scripted(
    db: &mut WorldDb,
    defs: &[ScriptedEventDef],
    _rng: &mut GodotPcg32,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8ScriptedResult {
    let mut res = S8ScriptedResult::default();
    if defs.is_empty() {
        return res;
    }

    let mut fired = read_fired_map(db);
    let mut dirty = false;

    for def in defs {
        if def.id.is_empty() || fired.contains_key(&def.id) {
            continue;
        }
        if def.year != ctx.year || def.season != ctx.season {
            continue;
        }
        let claim_ref = format!("scripted:{}", def.id);
        let Some(actors) =
            resolve_required_actors(db, &def.required_cast, claims, &claim_ref, ctx.abs_season)
        else {
            fired.insert(def.id.clone(), OUTCOME_SKIPPED_DEAD.to_owned());
            res.skipped.push(def.id.clone());
            dirty = true;
            continue;
        };

        let Some(branch) = def
            .branches
            .iter()
            .find(|b| branch_matches(db, b, ctx.abs_season))
        else {
            for pid in &actors {
                claims.release(*pid, Some(&claim_ref));
            }
            fired.insert(def.id.clone(), OUTCOME_SKIPPED_NO_BRANCH.to_owned());
            res.skipped.push(def.id.clone());
            dirty = true;
            continue;
        };

        if let Some(sect_s) = branch.sect_id.as_deref()
            && let Ok(sid) = sect_s.parse::<SectId>()
            && (branch.sect_treasury_delta != 0.0 || branch.sect_loyalty_delta != 0.0)
        {
            let _ = apply_sect_event_effect(
                db,
                sid,
                branch.sect_treasury_delta,
                branch.sect_loyalty_delta,
                &MoneyCause::Custom("scripted_event".to_owned()),
            );
        }

        for flag in &branch.set_world_flags {
            db.event_store.set_flag(sim_data::EventFlagRecord {
                id: format!("flag:world|{flag}"),
                kind: "flag".to_owned(),
                scope_id: "world".to_owned(),
                name: flag.clone(),
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..sim_data::EventFlagRecord::default()
            });
        }

        let people_vals: Vec<Value> = actors
            .iter()
            .map(|p| Value::String(p.to_string()))
            .collect();
        let entity_ids: Vec<String> = actors.iter().map(ToString::to_string).collect();
        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let text = if branch.text.is_empty() {
                format!("scripted:{}:{}", def.id, branch.branch_id)
            } else {
                branch.text.clone()
            };
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("scripted".to_owned()),
                    kind: Some(def.id.clone()),
                    text: text.clone(),
                    news: Some(true),
                    people: people_vals,
                    data: Some(json!({
                        "scripted_id": def.id,
                        "branch_id": branch.branch_id,
                    })),
                    ..EventRecord::default()
                },
            );
            res.event_ids.push(eid);
            ctx.news.push(NewsEntry {
                category: "scripted".to_owned(),
                text_markup: text,
                entity_ids,
            });
        }

        for pid in &actors {
            claims.release(*pid, Some(&claim_ref));
        }
        let branch_label = if branch.branch_id.is_empty() {
            "default".to_owned()
        } else {
            branch.branch_id.clone()
        };
        fired.insert(def.id.clone(), branch_label);
        res.fired.push(def.id.clone());
        dirty = true;
    }

    if dirty {
        write_fired_map(db, &fired);
    }
    res
}

fn resolve_required_actors(
    db: &WorldDb,
    required: &[String],
    claims: &mut ActorClaims,
    owner: &str,
    abs_season: i64,
) -> Option<Vec<PersonId>> {
    let mut actors = Vec::with_capacity(required.len());
    for key in required {
        let found = if let Ok(pid) = key.parse::<PersonId>() {
            db.people.get(pid).filter(|p| p.alive).map(|_| pid)
        } else {
            db.living().iter().copied().find(|&pid| {
                db.people
                    .get(pid)
                    .is_some_and(|p| p.alive && p.cast_key.as_deref() == Some(key.as_str()))
            })
        }?;
        if claims.is_claimed(found, Some(owner)) {
            return None;
        }
        actors.push(found);
    }
    for &pid in &actors {
        let _ = claims.try_claim(pid, owner, abs_season + 1);
    }
    Some(actors)
}

fn branch_matches(db: &WorldDb, branch: &ScriptedBranch, abs_season: i64) -> bool {
    if let Some(req) = branch.required_world_flag.as_deref()
        && !crate::events::conditions::has_flag_active(db, "world", req, abs_season)
    {
        return false;
    }
    if let Some(forb) = branch.forbidden_world_flag.as_deref()
        && crate::events::conditions::has_flag_active(db, "world", forb, abs_season)
    {
        return false;
    }
    true
}

fn read_fired_map(db: &WorldDb) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    let Some(state) = db.world.extras.get(&WORLD_STATE_KEY.to_owned()) else {
        return out;
    };
    let Some(obj) = state.get(&"fired".to_owned()).and_then(Value::as_object) else {
        return out;
    };
    for (k, v) in obj {
        if let Some(s) = v.as_str() {
            out.insert(k.clone(), s.to_owned());
        }
    }
    out
}

fn write_fired_map(db: &mut WorldDb, fired: &OrdMap<String, String>) {
    let mut obj = serde_json::Map::new();
    for (k, v) in fired.iter() {
        obj.insert(k.clone(), Value::String(v.clone()));
    }
    let mut rec = OrdMap::new();
    rec.insert("id".to_owned(), Value::String(WORLD_STATE_KEY.to_owned()));
    rec.insert("fired".to_owned(), Value::Object(obj));
    db.world.extras.insert(WORLD_STATE_KEY.to_owned(), rec);
}
