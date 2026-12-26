//! Event and story condition evaluator and template text substitution.

use std::sync::Arc;

use serde::{Deserialize, Serialize};
use sim_core::OrdMap;
use sim_data::PersonRecord;
use sim_state::WorldDb;

use crate::data_cache::CachedStoryData;
use crate::events::conditions_custom::eval_custom_condition;
use crate::story_facts::{json_i64, person_has_trait};

/// Evaluation environment bound to a root cultivator, optional counterpart, and story instance.
#[derive(Debug, Default, Clone)]
pub struct ConditionEnv<'a> {
    /// Root actor ID (`"p1"`).
    pub root_id: String,
    /// Root actor record when present in `WorldDb`.
    pub root: Option<&'a PersonRecord>,
    /// Counterpart NPC ID (`"other"` scope) when bound.
    pub other_id: Option<String>,
    /// Counterpart NPC record when bound.
    pub other: Option<&'a PersonRecord>,
    /// Optional active story instance ID for story-scoped flags/variables.
    pub story_instance_id: Option<String>,
    /// Root actor's current spirit stones read strictly from `MoneyLedger`.
    pub root_stones: f64,
    /// Current year.
    pub year: i32,
    /// Current season index (`0..=3`).
    pub season: u32,
    /// Current absolute season (`year * 4 + season`).
    pub abs_season: i64,
    /// Optional attitude of `other` toward `root`.
    pub attitude: i64,
    /// Optional dynamic variables map overlaid on top of `EventStore`.
    pub vars: OrdMap<String, i64>,
    /// Place the event happens at (`""` falls back to the root's location).
    pub place_id: String,
    /// NPC bound by the event itself when it differs from the story anchor in `other`.
    pub npc: Option<&'a PersonRecord>,
    /// True when the root carries the protagonist edge.
    pub edge: bool,
    /// Fortuitous encounters (`co duyen`) left in the root's realm.
    pub co_duyen_left: i64,
    /// Rule facts (realm ladder, traits, Ways) backing authored conditions.
    pub data: Option<Arc<CachedStoryData>>,
}

/// Recursive boolean condition tree mirroring `event_conditions.gd`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum Condition {
    /// Always true.
    #[default]
    Always,
    /// Logical AND over child conditions.
    All { items: Vec<Condition> },
    /// Logical OR over child conditions.
    Any { items: Vec<Condition> },
    /// Logical negation of a child condition.
    Not { item: Box<Condition> },
    /// Root actor realm index `>= value`.
    MinRealm { value: i64 },
    /// Root actor realm index `<= value`.
    MaxRealm { value: i64 },
    /// Flag must be set in root, story, or world scope (unexpired).
    HasFlag { flag: String, scope: Option<String> },
    /// Flag must not be set in root, story, or world scope (unexpired).
    MissingFlag { flag: String, scope: Option<String> },
    /// Variable value `>= value`.
    VarGte { name: String, value: i64 },
    /// Variable value `<= value`.
    VarLte { name: String, value: i64 },
    /// Variable value `== value`.
    VarEq { name: String, value: i64 },
    /// Root belongs to a sect (or a specific `sect_id` when given).
    HasSect { sect_id: Option<String> },
    /// Root has no sect membership.
    NoSect,
    /// Root is currently located at `place_id`.
    AtPlace { place_id: String },
    /// Root holds at least `amount` spirit stones in `MoneyLedger`.
    MinStones { amount: f64 },
    /// Root age `>= min` / `<= max`.
    AgeRange { min: Option<f64>, max: Option<f64> },
    /// Bound `other` NPC must be alive.
    OtherAlive,
    /// Root must hold `trait_id` in `traits` or `npc_traits`.
    HasTrait { trait_id: String },
    /// Root must hold `tag` in `tags`.
    HasTag { tag: String },
    /// Root's attitude with counterpart `>= value`.
    MinAttitude { value: i64 },
    /// Root must be the active player character.
    IsPlayer,
    /// Root must not be the active player character.
    IsNpc,
    /// Extended condition parsed from authored `events_stories` / `events_hooks` / `events_templates`.
    Custom {
        cond_type: String,
        payload: serde_json::Value,
    },
}

/// Evaluates `cond` deterministically against `env` and read-only `db`.
#[must_use]
pub fn evaluate_condition(cond: &Condition, env: &ConditionEnv<'_>, db: &WorldDb) -> bool {
    match cond {
        Condition::Always => true,
        Condition::All { items } => items.iter().all(|c| evaluate_condition(c, env, db)),
        Condition::Any { items } => items.iter().any(|c| evaluate_condition(c, env, db)),
        Condition::Not { item } => !evaluate_condition(item, env, db),
        Condition::MinRealm { value } => env.root.is_some_and(|p| p.realm_index >= *value),
        Condition::MaxRealm { value } => env.root.is_some_and(|p| p.realm_index <= *value),
        Condition::HasFlag { flag, scope } => has_flag_scoped(db, env, flag, scope.as_deref()),
        Condition::MissingFlag { flag, scope } => !has_flag_scoped(db, env, flag, scope.as_deref()),
        Condition::VarGte { name, value } => read_var(db, env, name, None) >= *value,
        Condition::VarLte { name, value } => read_var(db, env, name, None) <= *value,
        Condition::VarEq { name, value } => read_var(db, env, name, None) == *value,
        Condition::HasSect { sect_id } => env.root.is_some_and(|p| match sect_id.as_deref() {
            Some(target) => p.sect_id.as_deref() == Some(target),
            None => p.sect_id.as_deref().is_some_and(|s| !s.is_empty()),
        }),
        Condition::NoSect => env
            .root
            .is_none_or(|p| p.sect_id.as_deref().is_none_or(str::is_empty)),
        Condition::AtPlace { place_id } => env
            .root
            .is_some_and(|p| p.location_id.as_deref() == Some(place_id.as_str())),
        Condition::MinStones { amount } => env.root_stones + 1e-9 >= *amount,
        Condition::AgeRange { min, max } => env
            .root
            .is_some_and(|p| min.is_none_or(|lo| p.age >= lo) && max.is_none_or(|hi| p.age <= hi)),
        Condition::OtherAlive => env.other.is_some_and(|p| p.alive),
        Condition::HasTrait { trait_id } => env.root.is_some_and(|p| person_has_trait(p, trait_id)),
        Condition::HasTag { tag } => env.root.is_some_and(|p| {
            p.tags
                .iter()
                .any(|v| v.as_str().is_some_and(|s| s == tag.as_str()))
        }),
        Condition::MinAttitude { value } => env.attitude >= *value,
        Condition::IsPlayer => env.root.is_some_and(|p| p.is_player),
        Condition::IsNpc => env.root.is_some_and(|p| !p.is_player),
        Condition::Custom { cond_type, payload } => {
            eval_custom_condition(cond_type, payload, env, db)
        }
    }
}

/// Scans `cond` for the minimum required realm index (`0` if unconstrained).
///
/// Mirrors `EventEngine._scan_cond_realm_min` (`event_engine.gd:447-463`): `All` takes `max`
/// across children, `Any` takes `min` across branches, and `Custom("realm_min")` is inspected.
#[must_use]
pub fn scan_cond_realm_min(cond: &Condition, _in_any: bool) -> i64 {
    match cond {
        Condition::All { items } => items
            .iter()
            .map(|c| scan_cond_realm_min(c, false))
            .max()
            .unwrap_or(0),
        Condition::Any { items } => items
            .iter()
            .map(|c| scan_cond_realm_min(c, true))
            .min()
            .unwrap_or(0),
        Condition::MinRealm { value } => (*value).max(0),
        Condition::Custom { cond_type, payload } if cond_type == "realm_min" => payload
            .get("value")
            .or_else(|| payload.get("realm"))
            .and_then(|v| {
                json_i64(v).or_else(|| v.as_str().map(crate::data_cache::realm_slug_to_index))
            })
            .unwrap_or(0)
            .max(0),
        _ => 0,
    }
}

/// Substitutes `{key}` placeholders in `template` using `subs`.
#[must_use]
pub fn render_text(template: &str, subs: &OrdMap<String, String>) -> String {
    let mut out = String::with_capacity(template.len());
    let mut rest = template;
    while let Some(open) = rest.find('{') {
        out.push_str(&rest[..open]);
        let after_open = &rest[open + 1..];
        if let Some(close) = after_open.find('}') {
            let key = &after_open[..close];
            if let Some(val) = subs.get(&key.to_owned()) {
                out.push_str(val);
            } else {
                out.push('{');
                out.push_str(key);
                out.push('}');
            }
            rest = &after_open[close + 1..];
        } else {
            out.push_str(&rest[open..]);
            return out;
        }
    }
    out.push_str(rest);
    out
}

fn flag_value_truthy(v: &serde_json::Value) -> bool {
    match v {
        serde_json::Value::Bool(b) => *b,
        serde_json::Value::Number(n) => {
            n.as_i64().is_some_and(|i| i != 0) || n.as_f64().is_some_and(|f| f != 0.0)
        }
        serde_json::Value::Null => false,
        serde_json::Value::String(s) => !s.is_empty(),
        _ => true,
    }
}

/// Returns `true` when `flag` is active (unexpired) in `scope` (or person `flags`/`interaction_flags`).
#[must_use]
pub fn has_flag_active(db: &WorldDb, scope: &str, flag: &str, abs_season: i64) -> bool {
    let key = format!("flag:{scope}|{flag}");
    if let Some(rec) = db.event_store.get_flag(&key) {
        if let Some(exp) = rec.expires_season
            && exp >= 0
            && exp <= abs_season
        {
            return false;
        }
        return flag_value_truthy(&rec.value);
    }
    // Mirror v1 `event_store.gd:136-143`: person-scoped flags fall back to `people.flags` /
    // `people.interaction_flags` (e.g. `spared_by`).
    if let Ok(pid) = scope.parse::<sim_core::PersonId>()
        && let Some(p) = db.people.get(pid)
    {
        if let Some(v) = p.interaction_flags.as_ref().and_then(|m| m.get(flag))
            && flag_value_truthy(v)
        {
            return true;
        }
        if let Some(v) = p.extras.get("flags").and_then(|m| m.get(flag))
            && flag_value_truthy(v)
        {
            return true;
        }
    }
    false
}

/// Resolves an authored scope name to the ID its flags and variables are stored under
/// (v1 `EventConditions._scope_id`; `None` means root).
#[must_use]
pub fn scope_id(env: &ConditionEnv<'_>, scope: Option<&str>) -> String {
    let person = |p: Option<&PersonRecord>| p.map_or_else(String::new, |r| r.id.clone());
    match scope.unwrap_or("root") {
        "" | "root" | "player" => env.root_id.clone(),
        "world" => "world".to_owned(),
        "story" => env.story_instance_id.clone().unwrap_or_default(),
        "other" => env.other_id.clone().unwrap_or_default(),
        "npc" => env.npc.map_or_else(|| person(env.other), |p| p.id.clone()),
        "place" if env.place_id.is_empty() => env
            .root
            .and_then(|p| p.location_id.clone())
            .unwrap_or_default(),
        "place" => env.place_id.clone(),
        "sect" => env.root.and_then(|p| p.sect_id.clone()).unwrap_or_default(),
        raw => raw.to_owned(),
    }
}

fn has_flag_scoped(db: &WorldDb, env: &ConditionEnv<'_>, flag: &str, scope: Option<&str>) -> bool {
    if scope.is_some() {
        return has_flag_active(db, &scope_id(env, scope), flag, env.abs_season);
    }
    has_flag_active(db, &env.root_id, flag, env.abs_season)
        || env
            .story_instance_id
            .as_deref()
            .is_some_and(|sid| has_flag_active(db, sid, flag, env.abs_season))
        || has_flag_active(db, "world", flag, env.abs_season)
}

/// Reads a scoped integer variable, falling back to the story's authored initial value.
#[must_use]
pub fn read_var(db: &WorldDb, env: &ConditionEnv<'_>, name: &str, scope: Option<&str>) -> i64 {
    if let Some(&v) = env.vars.get(name) {
        return v;
    }
    let stored = |sid: &str| {
        db.event_store
            .get_flag(&format!("var:{sid}|{name}"))
            .and_then(|rec| json_i64(&rec.value))
    };
    let initial = |sid: &str| {
        db.event_store
            .stories
            .get(sid)
            .and_then(|s| s.variables.get(name))
            .and_then(|v| json_i64(v).or_else(|| v.get("init").and_then(json_i64)))
    };
    if scope.is_some() {
        let sid = scope_id(env, scope);
        return stored(&sid).or_else(|| initial(&sid)).unwrap_or(0);
    }
    env.story_instance_id
        .as_deref()
        .and_then(|sid| stored(sid).or_else(|| initial(sid)))
        .or_else(|| stored(&env.root_id))
        .unwrap_or(0)
}
