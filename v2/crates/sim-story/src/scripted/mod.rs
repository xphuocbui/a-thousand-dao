//! Scripted living-world historical beats (`S8_scripted`).
//!
//! Evaluates ALL `256` timed cast/world milestones from `world_scripted_events.json`
//! deterministically, tracks fired and skipped outcomes in `db.world.extras["w_scripted_events"]`,
//! and coordinates actor reservations through [`ActorClaims`].

mod extra_mutations;
mod mutations;

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, SectId};
use sim_data::{EventRecord, GameData};
use sim_state::{MoneyCause, WorldDb};
use sim_world::{
    sects::apply_sect_event_effect,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

pub use mutations::convert_scripted_events;
use mutations::{ScriptedMutCtx, apply_branch_mutations_ctx};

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
    /// Chronicle text key or English/primary markup line.
    pub text: String,
    /// Vietnamese headline text when sourced from `world_scripted_events.json`.
    #[serde(default)]
    pub text_vi: String,
    /// English headline text when sourced from `world_scripted_events.json`.
    #[serde(default)]
    pub text_en: String,
    /// All required world-scope flags (beyond `required_world_flag`).
    #[serde(default)]
    pub required_flags_all: Vec<String>,
    /// All forbidden world-scope flags (beyond `forbidden_world_flag`).
    #[serde(default)]
    pub forbidden_flags_all: Vec<String>,
    /// Optional sect key/ID receiving a treasury/loyalty delta.
    pub sect_id: Option<String>,
    /// Optional sect treasury delta routed through `MoneyLedger`.
    pub sect_treasury_delta: f64,
    /// Optional sect loyalty delta.
    pub sect_loyalty_delta: f64,
    /// World flags to set on commit.
    pub set_world_flags: Vec<String>,
    /// Full JSON mutation map from `world_scripted_events.json`.
    #[serde(default)]
    pub mutations: OrdMap<String, Value>,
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

/// Executes `S8_scripted` directly from `gd.scripted_events` (`256` events).
pub fn tick_s8_scripted_from_gd(
    db: &mut WorldDb,
    gd: &GameData,
    rng: &mut GodotPcg32,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8ScriptedResult {
    let converted = convert_scripted_events(gd);
    tick_s8_scripted(db, &converted, rng, claims, ctx)
}

/// Executes `S8_scripted` for the current tick context.
///
/// Backward-compatible contract: when `defs` is empty (`&[]`), automatically executes all
/// `256` authored events from the cached `GameData` snapshot populated by
/// `TemplateLibrary::from_game_data`.
pub fn tick_s8_scripted(
    db: &mut WorldDb,
    defs: &[ScriptedEventDef],
    _rng: &mut GodotPcg32,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8ScriptedResult {
    let cached;
    let active_defs: &[ScriptedEventDef] = if defs.is_empty() {
        cached = crate::data_cache::get_cached_story_data();
        match cached.as_deref() {
            Some(c) => &c.scripted_events,
            None => &[],
        }
    } else {
        defs
    };
    let mut res = S8ScriptedResult::default();
    if active_defs.is_empty() {
        return res;
    }

    let mut fired = read_fired_map(db);
    let mut dirty = false;

    for def in active_defs {
        if def.id.is_empty() || fired.contains_key(&def.id) {
            continue;
        }
        if def.year != ctx.year || def.season != ctx.season {
            continue;
        }
        let claim_ref = format!("scripted:{}", def.id);
        let actors = match resolve_required_actors(
            db,
            &def.required_cast,
            claims,
            &claim_ref,
            ctx.abs_season,
        ) {
            ActorResolution::Ready(list) => list,
            ActorResolution::Busy => {
                // Retry next season instead of permanently discarding when an actor is claimed (C04 P1-27).
                continue;
            }
            ActorResolution::MissingOrDead => {
                fired.insert(def.id.clone(), OUTCOME_SKIPPED_DEAD.to_owned());
                res.skipped.push(def.id.clone());
                dirty = true;
                continue;
            }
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

        apply_branch_mutations_ctx(
            db,
            &ScriptedMutCtx {
                actors: &actors,
                sect_key: branch.sect_id.as_deref(),
                ev_id: &def.id,
                year: ctx.year,
                season: ctx.season,
                abs_season: ctx.abs_season,
            },
            &branch.mutations,
        );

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
            let text = if !branch.text_en.is_empty() {
                branch.text_en.clone()
            } else if !branch.text.is_empty() {
                branch.text.clone()
            } else if !branch.text_vi.is_empty() {
                branch.text_vi.clone()
            } else {
                format!("scripted:{}:{}", def.id, branch.branch_id)
            };
            let mut text_params = OrdMap::new();
            if !branch.text_vi.is_empty() {
                text_params.insert("vi".to_owned(), Value::String(branch.text_vi.clone()));
            }
            if !branch.text_en.is_empty() {
                text_params.insert("en".to_owned(), Value::String(branch.text_en.clone()));
            }
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("scripted".to_owned()),
                    kind: Some(def.id.clone()),
                    text: text.clone(),
                    text_params: (!text_params.is_empty()).then_some(text_params),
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

enum ActorResolution {
    Ready(Vec<PersonId>),
    Busy,
    MissingOrDead,
}

fn resolve_required_actors(
    db: &WorldDb,
    required: &[String],
    claims: &mut ActorClaims,
    owner: &str,
    abs_season: i64,
) -> ActorResolution {
    let mut actors = Vec::with_capacity(required.len());
    let mut any_busy = false;
    for key in required {
        let Some(found) = (if let Ok(pid) = key.parse::<PersonId>() {
            db.people.get(pid).filter(|p| p.alive).map(|_| pid)
        } else {
            db.living().iter().copied().find(|&pid| {
                db.people
                    .get(pid)
                    .is_some_and(|p| p.alive && p.cast_key.as_deref() == Some(key.as_str()))
            })
        }) else {
            return ActorResolution::MissingOrDead;
        };
        if claims.is_claimed(found, Some(owner)) {
            any_busy = true;
        } else {
            actors.push(found);
        }
    }
    if any_busy {
        return ActorResolution::Busy;
    }
    for &pid in &actors {
        let _ = claims.try_claim(pid, owner, abs_season + 1);
    }
    ActorResolution::Ready(actors)
}

fn branch_matches(db: &WorldDb, branch: &ScriptedBranch, abs_season: i64) -> bool {
    if let Some(req) = branch.required_world_flag.as_deref()
        && !crate::events::conditions::has_flag_active(db, "world", req, abs_season)
    {
        return false;
    }
    for req in &branch.required_flags_all {
        if !crate::events::conditions::has_flag_active(db, "world", req, abs_season) {
            return false;
        }
    }
    if let Some(forb) = branch.forbidden_world_flag.as_deref()
        && crate::events::conditions::has_flag_active(db, "world", forb, abs_season)
    {
        return false;
    }
    for forb in &branch.forbidden_flags_all {
        if crate::events::conditions::has_flag_active(db, "world", forb, abs_season) {
            return false;
        }
    }
    true
}

fn read_fired_map(db: &WorldDb) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    let Some(state) = db.world.extras.get(&WORLD_STATE_KEY.to_owned()) else {
        return out;
    };
    let Some(obj) = state.get("fired").and_then(Value::as_object) else {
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
