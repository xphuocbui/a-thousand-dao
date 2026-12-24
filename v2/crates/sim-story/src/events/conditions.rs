//! Event and story condition evaluator and template text substitution.

use serde::{Deserialize, Serialize};
use sim_core::OrdMap;
use sim_data::PersonRecord;
use sim_state::WorldDb;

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
        Condition::VarGte { name, value } => read_var(db, env, name) >= *value,
        Condition::VarLte { name, value } => read_var(db, env, name) <= *value,
        Condition::VarEq { name, value } => read_var(db, env, name) == *value,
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

fn eval_custom_condition(
    cond_type: &str,
    payload: &serde_json::Value,
    env: &ConditionEnv<'_>,
    db: &WorldDb,
) -> bool {
    match cond_type {
        "stage_min" => {
            let need = payload
                .get("value")
                .or_else(|| payload.get("stage"))
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(0);
            env.root.is_some_and(|p| p.stage >= need)
        }
        "year_min" => {
            let need = payload
                .get("value")
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(0);
            i64::from(env.year) >= need
        }
        "year_max" => {
            let cap = payload
                .get("value")
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(i64::MAX);
            i64::from(env.year) <= cap
        }
        "season_of_year" => {
            let want = payload
                .get("value")
                .or_else(|| payload.get("season"))
                .and_then(serde_json::Value::as_u64);
            want.is_none_or(|s| u64::from(env.season) == s)
        }
        "sect_rank_min" => {
            let need = match payload.get("value") {
                Some(serde_json::Value::Number(n)) => n.as_u64().unwrap_or(0),
                Some(serde_json::Value::String(s)) => {
                    u64::from(sim_world::sects::members::rank_order(s))
                }
                _ => 0,
            };
            env.root
                .and_then(|p| p.sect_rank.as_deref())
                .is_some_and(|r| u64::from(sim_world::sects::members::rank_order(r)) >= need)
        }
        "sect_alignment" => {
            let want = payload
                .get("value")
                .or_else(|| payload.get("alignment"))
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            env.root
                .and_then(PersonRecord::parsed_sect_id)
                .and_then(|sid| db.sects.get(sid))
                .and_then(|s| s.alignment.as_deref())
                .is_some_and(|a| a.eq_ignore_ascii_case(want))
        }
        "sect_at_war" => {
            let Some(sid) = env.root.and_then(PersonRecord::parsed_sect_id) else {
                return false;
            };
            let s_str = sid.to_string();
            db.world
                .w_wars
                .as_ref()
                .and_then(|m| m.get("wars"))
                .and_then(serde_json::Value::as_array)
                .is_some_and(|wars| {
                    wars.iter().any(|w| {
                        w.get("a").and_then(serde_json::Value::as_str) == Some(s_str.as_str())
                            || w.get("d").and_then(serde_json::Value::as_str)
                                == Some(s_str.as_str())
                    })
                })
        }
        "has_insight" => env.root.is_some_and(|p| p.has_insight.unwrap_or(false)),
        "origin" => {
            let want = payload
                .get("value")
                .or_else(|| payload.get("origin"))
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            env.root
                .and_then(|p| p.origin.as_deref())
                .is_some_and(|o| o == want)
        }
        "place_kind" => {
            let want = payload
                .get("value")
                .or_else(|| payload.get("kind"))
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            env.root
                .and_then(|p| p.location_id.as_deref())
                .and_then(|lid| sim_state::parse_prefixed_id("l", lid))
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.kind.as_deref())
                .is_some_and(|k| k == want || want == "any")
        }
        "region_id" => {
            let want = payload
                .get("value")
                .or_else(|| payload.get("region_id"))
                .and_then(serde_json::Value::as_i64);
            let cur = env
                .root
                .and_then(|p| p.location_id.as_deref())
                .and_then(|lid| sim_state::parse_prefixed_id("l", lid))
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.as_deref());
            want.is_none_or(|w| cur == Some(format!("r{w}").as_str()))
        }
        "var_cmp" => {
            let name = payload
                .get("var")
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            let op = payload
                .get("op")
                .and_then(serde_json::Value::as_str)
                .unwrap_or(">=");
            let rhs = payload
                .get("value")
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(0);
            let lhs = read_var(db, env, name);
            match op {
                ">=" => lhs >= rhs,
                ">" => lhs > rhs,
                "<=" => lhs <= rhs,
                "<" => lhs < rhs,
                "==" | "=" => lhs == rhs,
                "!=" => lhs != rhs,
                _ => lhs >= rhs,
            }
        }
        "tie_kind" => {
            let want = payload
                .get("kind")
                .or_else(|| payload.get("value"))
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            let (Some(rp), Some(op)) = (env.root, env.other) else {
                return false;
            };
            let (Ok(a), Ok(b)) = (
                rp.id.parse::<sim_core::PersonId>(),
                op.id.parse::<sim_core::PersonId>(),
            ) else {
                return false;
            };
            db.tie_by_pair(a, b)
                .and_then(|tid| db.ties.get(tid))
                .is_some_and(|t| {
                    t.pin
                        .as_ref()
                        .and_then(serde_json::Value::as_object)
                        .is_some_and(|m| m.contains_key(want))
                })
        }
        "has_item_tag" => {
            let tag = payload
                .get("tag")
                .or_else(|| payload.get("value"))
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            db.items_by_owner(&env.root_id).iter().any(|&iid| {
                db.items.get(iid).is_some_and(|it| {
                    it.tags
                        .as_ref()
                        .and_then(serde_json::Value::as_array)
                        .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(tag)))
                })
            })
        }
        "player_has_way" => {
            let way_id = payload
                .get("way_id")
                .or_else(|| payload.get("way"))
                .or_else(|| payload.get("value"))
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            let category = payload
                .get("category")
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            env.root
                .is_some_and(|p| person_has_way(p, way_id, category))
        }
        "person_alive" => {
            let expected = payload
                .get("value")
                .and_then(serde_json::Value::as_bool)
                .unwrap_or(true);
            let cast_key = payload
                .get("cast_key")
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            let alive = if !cast_key.is_empty() {
                db.living().iter().any(|&pid| {
                    db.people
                        .get(pid)
                        .is_some_and(|p| p.alive && p.cast_key.as_deref() == Some(cast_key))
                })
            } else {
                env.other.is_some_and(|p| p.alive)
            };
            alive == expected
        }
        "attitude_min" | "attitude_max" => {
            let threshold = payload
                .get("value")
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(0);
            let cast_key = payload
                .get("cast_key")
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            let actual = if !cast_key.is_empty() {
                db.living().iter().find_map(|&pid| {
                    let p = db.people.get(pid)?;
                    (p.cast_key.as_deref() == Some(cast_key)).then(|| {
                        p.attitude
                            .as_ref()
                            .and_then(serde_json::Value::as_i64)
                            .unwrap_or(0)
                    })
                })
            } else {
                env.other.map(|p| {
                    p.attitude
                        .as_ref()
                        .and_then(serde_json::Value::as_i64)
                        .unwrap_or(env.attitude)
                })
            };
            match (cond_type, actual) {
                ("attitude_min", Some(a)) => a >= threshold,
                ("attitude_max", Some(a)) => a <= threshold,
                _ => false,
            }
        }
        "player_can_glimpse_way" => {
            let way_id = payload
                .get("way_id")
                .or_else(|| payload.get("way"))
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            let category = payload
                .get("category")
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            env.root.is_some_and(|p| {
                p.alive
                    && !person_has_way(p, way_id, category)
                    && (p.realm_index >= 0 || p.has_insight.unwrap_or(false))
            })
        }
        "has_event_hook" => {
            let hook = payload
                .get("hook")
                .or_else(|| payload.get("value"))
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            if hook.is_empty() {
                return false;
            }
            let normalized = hook.strip_prefix("event:").unwrap_or(hook);
            let person =
                if payload.get("scope").and_then(serde_json::Value::as_str) == Some("other") {
                    env.other
                } else {
                    env.root
                };
            person.is_some_and(|p| {
                p.tags
                    .iter()
                    .any(|t| t.as_str().is_some_and(|s| s == hook || s == normalized))
                    || p.traits
                        .iter()
                        .any(|t| t.as_str().is_some_and(|s| s == hook || s == normalized))
                    || p.memories.iter().any(|m| {
                        m.get("kind").and_then(serde_json::Value::as_str) == Some(normalized)
                            || m.get("tag").and_then(serde_json::Value::as_str) == Some(normalized)
                    })
                    || has_flag_active(db, &p.id, normalized, env.abs_season)
            })
        }
        "npc_has_scripted_dao" => {
            let target = if payload.get("scope").and_then(serde_json::Value::as_str) == Some("root")
            {
                env.root
            } else {
                env.other
            };
            target.is_some_and(|p| {
                p.cast_key.as_deref().is_some_and(|s| !s.is_empty())
                    || p.ways_unlocked.as_ref().is_some_and(|v| match v {
                        serde_json::Value::Object(m) => !m.is_empty(),
                        serde_json::Value::Array(a) => !a.is_empty(),
                        _ => false,
                    })
                    || p.extras.contains_key("scripted_dao")
            })
        }
        "place_owner" => {
            let want = payload
                .get("value")
                .or_else(|| payload.get("sect"))
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            if want.is_empty() {
                return false;
            }
            let holder = env
                .root
                .and_then(|p| p.location_id.as_deref())
                .and_then(|lid| sim_state::parse_prefixed_id("l", lid))
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.holder.as_ref().and_then(serde_json::Value::as_str));
            match holder {
                Some(h) if h == want => true,
                Some(h) => h
                    .parse::<sim_core::SectId>()
                    .ok()
                    .and_then(|sid| db.sects.get(sid))
                    .is_some_and(|s| s.key == want || s.id == want),
                None => false,
            }
        }
        "biome" => {
            let cur_biome = env
                .root
                .and_then(|p| p.location_id.as_deref())
                .and_then(|lid| sim_state::parse_prefixed_id("l", lid))
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| {
                    pl.extras
                        .get("biome")
                        .and_then(serde_json::Value::as_str)
                        .or_else(|| {
                            pl.territory
                                .as_ref()
                                .and_then(|t| t.get("biome"))
                                .and_then(serde_json::Value::as_str)
                        })
                })
                .unwrap_or("");
            if cur_biome.is_empty() {
                return false;
            }
            match payload.get("value") {
                Some(serde_json::Value::String(s)) => {
                    s == "any" || s.eq_ignore_ascii_case(cur_biome)
                }
                Some(serde_json::Value::Array(arr)) => arr.iter().any(|v| {
                    v.as_str()
                        .is_some_and(|s| s == "any" || s.eq_ignore_ascii_case(cur_biome))
                }),
                _ => false,
            }
        }
        "travel_mode" => {
            let cur_mode = env
                .root
                .and_then(|p| {
                    p.extras
                        .get("travel_mode")
                        .and_then(serde_json::Value::as_str)
                        .or_else(|| {
                            p.agent
                                .as_ref()
                                .and_then(|a| a.get("travel"))
                                .map(|_| "road")
                        })
                })
                .unwrap_or("wilderness");
            match payload.get("value") {
                Some(serde_json::Value::String(s)) => {
                    s == "any" || s.eq_ignore_ascii_case(cur_mode)
                }
                Some(serde_json::Value::Array(arr)) => arr.iter().any(|v| {
                    v.as_str()
                        .is_some_and(|s| s == "any" || s.eq_ignore_ascii_case(cur_mode))
                }),
                _ => false,
            }
        }
        "at_bottleneck" => {
            let want = payload
                .get("value")
                .and_then(serde_json::Value::as_bool)
                .unwrap_or(true);
            let actual = env.root.is_some_and(person_at_bottleneck);
            actual == want
        }
        "tam_ma_min" => {
            let need = payload
                .get("value")
                .and_then(serde_json::Value::as_f64)
                .unwrap_or(0.0);
            env.root.is_some_and(|p| p.tam_ma >= need)
        }
        "has_want" => {
            let want = payload
                .get("value")
                .and_then(serde_json::Value::as_bool)
                .unwrap_or(true);
            let target =
                if payload.get("scope").and_then(serde_json::Value::as_str) == Some("other") {
                    env.other
                } else {
                    env.root
                };
            let has = target.is_some_and(|p| {
                p.extras.contains_key("want")
                    || p.agent
                        .as_ref()
                        .and_then(|a| a.get("ambitions"))
                        .and_then(serde_json::Value::as_array)
                        .is_some_and(|arr| !arr.is_empty())
            });
            has == want
        }
        "has_secret" => {
            let want = payload
                .get("value")
                .and_then(serde_json::Value::as_bool)
                .unwrap_or(true);
            let target =
                if payload.get("scope").and_then(serde_json::Value::as_str) == Some("other") {
                    env.other
                } else {
                    env.root
                };
            let has = target.is_some_and(|p| {
                p.extras
                    .get("has_secret")
                    .and_then(serde_json::Value::as_bool)
                    .unwrap_or(false)
                    || p.extras.contains_key("secret")
            });
            has == want
        }
        "needs_breakthrough_herb" => {
            let want = payload
                .get("value")
                .and_then(serde_json::Value::as_bool)
                .unwrap_or(true);
            let at_bn = env.root.is_some_and(person_at_bottleneck);
            let has_bt_herb = db.items_by_owner(&env.root_id).iter().any(|&iid| {
                db.items.get(iid).is_some_and(|it| {
                    it.kind.as_deref() == Some("herb")
                        && it.tier.unwrap_or(0) >= env.root.map_or(0, |p| p.realm_index + 1)
                })
            });
            (at_bn && !has_bt_herb) == want
        }
        "chronicle_hidden" => {
            let cid = payload
                .get("chronicle_id")
                .and_then(serde_json::Value::as_str)
                .unwrap_or("");
            !has_flag_active(
                db,
                "world",
                &format!("chronicle_uncovered_{cid}"),
                env.abs_season,
            )
        }
        // Fail closed on unrecognized condition types (matches v1 event_conditions.gd:99).
        _ => false,
    }
}

fn person_at_bottleneck(p: &PersonRecord) -> bool {
    p.extras
        .get("at_bottleneck")
        .and_then(serde_json::Value::as_bool)
        .unwrap_or(false)
        || p.stage >= 3
        || p.level >= (p.realm_index + 1) * 3
}

fn person_has_way(p: &PersonRecord, way_id: &str, category: &str) -> bool {
    let matches_key = |k: &str| -> bool {
        if !way_id.is_empty() {
            return k == way_id;
        }
        if !category.is_empty() {
            return k.contains(category) || k == category;
        }
        !k.is_empty()
    };
    p.ways_unlocked.as_ref().is_some_and(|v| match v {
        serde_json::Value::Object(m) => m.iter().any(|(k, val)| {
            !matches!(
                val,
                serde_json::Value::Bool(false) | serde_json::Value::Null
            ) && matches_key(k)
        }),
        serde_json::Value::Array(a) => a.iter().any(|x| x.as_str().is_some_and(matches_key)),
        _ => false,
    })
}

/// Scans `cond` for the minimum required realm index (`0` if unconstrained), ignoring `any` branches.
///
/// Mirrors `EventEngine._scan_cond_realm_min` used by `pulse_realm_weight_multiplier`.
#[must_use]
pub fn scan_cond_realm_min(cond: &Condition, in_any: bool) -> i64 {
    match cond {
        Condition::All { items } => items
            .iter()
            .map(|c| scan_cond_realm_min(c, in_any))
            .max()
            .unwrap_or(0),
        Condition::Any { items } => items
            .iter()
            .map(|c| scan_cond_realm_min(c, true))
            .min()
            .unwrap_or(0),
        Condition::MinRealm { value } if !in_any => (*value).max(0),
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

/// Returns `true` when `flag` is active (unexpired) in `scope` (or root/story/world when `None`).
#[must_use]
pub fn has_flag_active(db: &WorldDb, scope: &str, flag: &str, abs_season: i64) -> bool {
    let key = format!("flag:{scope}|{flag}");
    let Some(rec) = db.event_store.get_flag(&key) else {
        return false;
    };
    if let Some(exp) = rec.expires_season
        && exp >= 0
        && exp <= abs_season
    {
        return false;
    }
    match &rec.value {
        serde_json::Value::Bool(b) => *b,
        serde_json::Value::Number(n) => n.as_i64().is_some_and(|i| i != 0),
        serde_json::Value::Null => false,
        serde_json::Value::String(s) => !s.is_empty(),
        _ => true,
    }
}

fn has_flag_scoped(db: &WorldDb, env: &ConditionEnv<'_>, flag: &str, scope: Option<&str>) -> bool {
    if let Some(sc) = scope {
        return has_flag_active(db, sc, flag, env.abs_season);
    }
    if has_flag_active(db, &env.root_id, flag, env.abs_season) {
        return true;
    }
    if let Some(sid) = env.story_instance_id.as_deref()
        && has_flag_active(db, sid, flag, env.abs_season)
    {
        return true;
    }
    has_flag_active(db, "world", flag, env.abs_season)
}

fn read_var(db: &WorldDb, env: &ConditionEnv<'_>, name: &str) -> i64 {
    if let Some(&v) = env.vars.get(&name.to_owned()) {
        return v;
    }
    if let Some(sid) = env.story_instance_id.as_deref()
        && let Some(rec) = db.event_store.get_flag(&format!("var:{sid}|{name}"))
        && let Some(i) = rec.value.as_i64()
    {
        return i;
    }
    if let Some(rec) = db
        .event_store
        .get_flag(&format!("var:{}|{name}", env.root_id))
        && let Some(i) = rec.value.as_i64()
    {
        return i;
    }
    0
}

fn person_has_trait(person: &PersonRecord, trait_id: &str) -> bool {
    if person
        .traits
        .iter()
        .any(|v| v.as_str().is_some_and(|s| s == trait_id))
    {
        return true;
    }
    person.npc_traits.as_ref().is_some_and(|nt| {
        nt.personality.iter().any(|s| s == trait_id)
            || nt.fate.iter().any(|s| s == trait_id)
            || nt.path.iter().any(|s| s == trait_id)
            || nt.health.iter().any(|s| s == trait_id)
            || nt.calling.as_deref() == Some(trait_id)
            || nt.upbringing.as_deref() == Some(trait_id)
            || nt.lifestyle.as_deref() == Some(trait_id)
            || nt.gained.iter().any(|g| g.id == trait_id)
            || nt.talent.iter().any(|t| t.id == trait_id)
            || nt.coping.as_ref().is_some_and(|c| c.id == trait_id)
    })
}
