//! Evaluators for authored condition types that have no dedicated [`Condition`] variant
//! (port of the `match` arms in `event_conditions.gd`).

use serde_json::Value;
use sim_core::PersonId;
use sim_data::{PersonRecord, PlaceRecord, SectRecord};
use sim_state::WorldDb;

use crate::events::conditions::{ConditionEnv, has_flag_active, read_var, scope_id};
use crate::events::materialize::{person_by_str, place_by_str};
use crate::story_facts::{json_has_text, json_i64, person_has_trait};

fn text<'a>(payload: &'a Value, keys: &[&str]) -> &'a str {
    keys.iter()
        .find_map(|k| payload.get(*k).and_then(Value::as_str))
        .unwrap_or("")
}

fn int(payload: &Value, keys: &[&str], default: i64) -> i64 {
    keys.iter()
        .find_map(|k| payload.get(*k).and_then(json_i64))
        .unwrap_or(default)
}

/// Reads the expected truth value of a boolean condition (`value`, default `true`).
fn wanted(payload: &Value) -> bool {
    payload
        .get("value")
        .and_then(Value::as_bool)
        .unwrap_or(true)
}

/// True when `cur` equals the string `value`, or is contained in the list `value`.
/// `"any"` matches everything.
fn matches_text(want: Option<&Value>, cur: &str) -> bool {
    let norm = |s: &str| s.trim().to_lowercase().replace(' ', "_");
    let cur = norm(cur);
    let hit = |s: &str| s == "any" || (!cur.is_empty() && norm(s) == cur);
    match want {
        Some(Value::String(s)) => hit(s),
        Some(Value::Array(a)) => a.iter().filter_map(Value::as_str).any(hit),
        _ => false,
    }
}

/// Finds a person (alive or dead) by authored cast key.
#[must_use]
pub fn person_by_cast_key<'a>(db: &'a WorldDb, cast_key: &str) -> Option<&'a PersonRecord> {
    if cast_key.is_empty() {
        return None;
    }
    db.people
        .iter()
        .map(|(_, p)| p)
        .find(|p| p.cast_key.as_deref() == Some(cast_key))
}

fn person_in<'a>(
    payload: &Value,
    env: &ConditionEnv<'a>,
    db: &'a WorldDb,
    default: &str,
) -> Option<&'a PersonRecord> {
    let ck = text(payload, &["cast_key"]);
    if !ck.is_empty() {
        return person_by_cast_key(db, ck);
    }
    match payload
        .get("scope")
        .and_then(Value::as_str)
        .unwrap_or(default)
    {
        "root" | "player" => env.root,
        "npc" => env.npc.or(env.other),
        "other" => env.other,
        id => person_by_str(db, id),
    }
}

fn sect_in<'a>(payload: &Value, env: &ConditionEnv<'a>, db: &'a WorldDb) -> Option<&'a SectRecord> {
    let person = match payload.get("scope").and_then(Value::as_str) {
        None | Some("sect" | "root" | "player" | "") => env.root,
        Some("other") => env.other,
        Some("npc") => env.npc.or(env.other),
        Some(id) => {
            return id
                .parse::<sim_core::SectId>()
                .ok()
                .and_then(|sid| db.sects.get(sid));
        }
    };
    person
        .and_then(PersonRecord::parsed_sect_id)
        .and_then(|sid| db.sects.get(sid))
}

fn place_in<'a>(env: &ConditionEnv<'a>, db: &'a WorldDb) -> Option<&'a PlaceRecord> {
    if env.place_id.is_empty() {
        env.root
            .and_then(|p| p.location_id.as_deref())
            .and_then(|l| place_by_str(db, l))
    } else {
        place_by_str(db, &env.place_id)
    }
}

/// Biome slug recorded on `place`, or `""` when the world carries none.
#[must_use]
pub fn place_biome(place: &PlaceRecord) -> &str {
    place
        .extras
        .get("biome")
        .and_then(Value::as_str)
        .or_else(|| {
            [&place.territory, &place.site, &place.qi]
                .into_iter()
                .flatten()
                .find_map(|v| {
                    v.get("biome")
                        .or_else(|| v.get("part_biome"))
                        .and_then(Value::as_str)
                })
        })
        .unwrap_or("")
}

/// Holder sect ID of `place` (`""` when unowned).
#[must_use]
pub fn place_holder(place: &PlaceRecord) -> &str {
    place
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .or(place.sect_id.as_deref())
        .unwrap_or("")
}

/// Current attitude of `p` toward the player, reading both the number and `{value}` shapes.
#[must_use]
pub fn attitude_of(p: &PersonRecord) -> i64 {
    p.attitude
        .as_ref()
        .and_then(|a| json_i64(a).or_else(|| a.get("value").and_then(json_i64)))
        .unwrap_or(0)
}

/// Evaluates an authored condition; unknown types fail closed (v1 `event_conditions.gd:99`).
#[must_use]
pub fn eval_custom_condition(
    cond_type: &str,
    payload: &Value,
    env: &ConditionEnv<'_>,
    db: &WorldDb,
) -> bool {
    match cond_type {
        "realm_min" | "realm_max" | "stage_min" | "stage_max" | "age_min" | "age_max"
        | "lifespan_left_min" | "lifespan_left_max" | "tam_ma_min" => {
            eval_person_number(cond_type, payload, env, db)
        }
        "year_min" => i64::from(env.year) >= int(payload, &["value"], 0),
        "year_max" => i64::from(env.year) <= int(payload, &["value"], i64::MAX),
        "season_of_year" => match payload.get("value").or_else(|| payload.get("season")) {
            Some(Value::Array(a)) => a
                .iter()
                .filter_map(json_i64)
                .any(|s| s == i64::from(env.season)),
            Some(v) => json_i64(v).is_none_or(|s| s == i64::from(env.season)),
            None => true,
        },
        "has_sect" | "sect_id" | "sect_rank" | "sect_rank_min" | "sect_alignment"
        | "sect_at_war" => eval_sect(cond_type, payload, env, db),
        "place_kind" | "place_type" | "biome" | "travel_mode" | "danger_min" | "danger_max"
        | "place_owner" | "region_id" | "place_known" => eval_place(cond_type, payload, env, db),
        "has_item" | "has_item_tag" | "needs_breakthrough_herb" => {
            eval_items(cond_type, payload, env, db)
        }
        "linh_thach_min" => {
            let need = int(payload, &["value", "amount"], 0) as f64;
            let bal = match payload
                .get("scope")
                .and_then(Value::as_str)
                .unwrap_or("root")
            {
                "" | "root" | "player" => env.root_stones,
                "sect" => sect_in(payload, env, db)
                    .and_then(|s| s.id.parse::<sim_core::SectId>().ok())
                    .map_or(0.0, |sid| db.ledger.balance(&sim_state::Holder::Sect(sid))),
                _ => {
                    let raw_sc = payload.get("scope").and_then(Value::as_str).unwrap_or("");
                    if let Ok(sid) = raw_sc.parse::<sim_core::SectId>() {
                        db.ledger.balance(&sim_state::Holder::Sect(sid))
                    } else if let Some(p) = person_in(payload, env, db, "root")
                        && let Ok(pid) = p.id.parse::<PersonId>()
                    {
                        db.ledger.person_balance(pid)
                    } else {
                        0.0
                    }
                }
            };
            bal + 1e-9 >= need
        }
        "origin" => {
            let want = payload
                .get("values")
                .or_else(|| payload.get("value"))
                .or_else(|| payload.get("origin"));
            person_in(payload, env, db, "root")
                .and_then(|p| p.origin.as_deref())
                .is_some_and(|o| matches_text(want, o))
        }
        "has_trait" => {
            let want = text(payload, &["trait", "value"]);
            person_in(payload, env, db, "root").is_some_and(|p| person_has_trait(p, want))
        }
        "has_flag" => {
            let flag = text(payload, &["flag"]);
            let sid = scope_id(env, payload.get("scope").and_then(Value::as_str));
            has_flag_active(db, &sid, flag, env.abs_season) == wanted(payload)
        }
        "var_cmp" => {
            let rhs = int(payload, &["value"], 0);
            let lhs = read_var(
                db,
                env,
                text(payload, &["var"]),
                payload.get("scope").and_then(Value::as_str),
            );
            match text(payload, &["op"]) {
                ">" => lhs > rhs,
                "<=" => lhs <= rhs,
                "<" => lhs < rhs,
                "==" | "=" => lhs == rhs,
                "!=" => lhs != rhs,
                _ => lhs >= rhs,
            }
        }
        "has_insight" => {
            person_in(payload, env, db, "root").is_some_and(|p| p.has_insight.unwrap_or(false))
                == wanted(payload)
        }
        "talisman_used" => {
            person_in(payload, env, db, "root").is_some_and(|p| p.talisman_used.unwrap_or(false))
                == wanted(payload)
        }
        "has_edge" => env.edge == wanted(payload),
        "co_duyen_left" => env.co_duyen_left >= int(payload, &["value"], 1),
        "at_bottleneck" => {
            let actual = person_in(payload, env, db, "root").is_some_and(|p| at_bottleneck(p, env));
            actual == wanted(payload)
        }
        "person_alive" => {
            person_in(payload, env, db, "other").is_some_and(|p| p.alive) == wanted(payload)
        }
        "attitude_min" => person_in(payload, env, db, "other")
            .is_some_and(|p| attitude_of(p) >= int(payload, &["value"], 0)),
        "attitude_max" => person_in(payload, env, db, "other")
            .is_some_and(|p| attitude_of(p) <= int(payload, &["value"], 0)),
        "cast_key" => env
            .other
            .and_then(|p| p.cast_key.as_deref())
            .is_some_and(|k| matches_text(payload.get("value"), k)),
        "tie_kind" => eval_tie_kind(payload, env, db),
        "event_logged_within" => eval_event_logged(payload, env, db),
        "story_stage" => {
            let want = text(payload, &["stage", "value"]);
            let story_id = text(payload, &["story_id"]);
            db.event_store.active_stories().iter().any(|s| {
                s.root_id == env.root_id
                    && s.stage == want
                    && (if story_id.is_empty() {
                        env.story_instance_id.as_deref() == Some(s.id.as_str())
                    } else {
                        s.story_id == story_id
                    })
            })
        }
        "has_event_hook" => {
            let hook = text(payload, &["hook", "value"]);
            person_in(payload, env, db, "root").is_some_and(|p| {
                env.data
                    .as_ref()
                    .is_some_and(|d| d.facts.opens_hook(p, hook))
            })
        }
        "has_want" => {
            let has = person_in(payload, env, db, "root").is_some_and(|p| {
                json_has_text(p.wants.as_ref())
                    || env.data.as_ref().is_some_and(|d| {
                        p.cast_key
                            .as_ref()
                            .is_some_and(|k| d.facts.cast_wants.contains_key(k))
                    })
            });
            has == wanted(payload)
        }
        "has_secret" => {
            let has = person_in(payload, env, db, "other").is_some_and(|p| {
                json_has_text(p.secret.as_ref())
                    || json_has_text(p.secrets.as_ref())
                    || env.data.as_ref().is_some_and(|d| {
                        p.cast_key
                            .as_ref()
                            .is_some_and(|k| d.facts.cast_secrets.contains_key(k))
                    })
            });
            has == wanted(payload)
        }
        "chronicle_hidden" => {
            chronicle_hidden(db, text(payload, &["chronicle_id", "value"])) == Some(wanted(payload))
        }
        "npc_has_scripted_dao" => {
            let has = person_in(payload, env, db, "other").is_some_and(|p| {
                env.data
                    .as_ref()
                    .is_some_and(|d| d.facts.scripted_way(p).is_some())
            });
            has == wanted(payload)
        }
        "player_has_way" => env
            .root
            .is_some_and(|p| p.is_player && player_has_way(payload, p, env)),
        "player_can_glimpse_way" => {
            let can = env.root.is_some_and(|p| {
                p.is_player
                    && env.data.as_ref().is_some_and(|d| {
                        d.facts.can_glimpse_way(
                            p,
                            text(payload, &["way_id", "way"]),
                            text(payload, &["category"]),
                        )
                    })
            });
            can == wanted(payload)
        }
        _ => false,
    }
}

/// Bottleneck test honouring the installed realm ladder.
#[must_use]
pub fn at_bottleneck(p: &PersonRecord, env: &ConditionEnv<'_>) -> bool {
    match env.data.as_ref() {
        Some(d) => d.facts.at_bottleneck(p),
        None => p.extras.get("at_bottleneck").and_then(Value::as_bool) == Some(true),
    }
}

/// `Some(true)` when chronicle `cid` exists and is still hidden, `None` when it does not exist.
#[must_use]
pub fn chronicle_hidden(db: &WorldDb, cid: &str) -> Option<bool> {
    if cid.is_empty() {
        return None;
    }
    db.events.iter().map(|(_, e)| e).find_map(|e| {
        let data = e.data.as_ref()?;
        (data.get("id").and_then(Value::as_str) == Some(cid))
            .then(|| crate::events::l10n_chronicle::is_hidden_chronicle(db, e))
    })
}

fn eval_person_number(
    cond_type: &str,
    payload: &Value,
    env: &ConditionEnv<'_>,
    db: &WorldDb,
) -> bool {
    let Some(p) = person_in(payload, env, db, "root") else {
        return false;
    };
    let raw = payload
        .get("value")
        .or_else(|| payload.get("realm"))
        .or_else(|| payload.get("stage"))
        .cloned()
        .unwrap_or(Value::Null);
    let need = raw.as_f64().unwrap_or(0.0);
    let realm = env
        .data
        .as_ref()
        .and_then(|d| d.facts.realm_index_of(&raw))
        .or_else(|| json_i64(&raw));
    let left = || {
        env.data
            .as_ref()
            .map_or(f64::MAX, |d| d.facts.lifespan_left(p))
    };
    match cond_type {
        "realm_min" => p.realm_index >= realm.unwrap_or(0),
        "realm_max" => p.realm_index <= realm.unwrap_or(i64::MAX),
        "stage_min" => p.stage as f64 >= need,
        "stage_max" => p.stage as f64 <= need,
        "age_min" => p.age >= need,
        "age_max" => p.age <= need,
        "lifespan_left_min" => left() >= need,
        "lifespan_left_max" => left() <= need,
        _ => p.tam_ma >= need,
    }
}

fn eval_sect(cond_type: &str, payload: &Value, env: &ConditionEnv<'_>, db: &WorldDb) -> bool {
    let person = || person_in(payload, env, db, "root");
    match cond_type {
        "has_sect" => {
            person().is_some_and(|p| p.sect_id.as_deref().is_some_and(|s| !s.is_empty()))
                == wanted(payload)
        }
        "sect_id" => {
            let want = text(payload, &["value", "sect", "id"]);
            match person()
                .and_then(PersonRecord::parsed_sect_id)
                .and_then(|sid| db.sects.get(sid))
            {
                Some(s) => !want.is_empty() && (s.id == want || s.key == want),
                None => want.is_empty(),
            }
        }
        "sect_rank" => {
            let rank = person().and_then(|p| p.sect_rank.as_deref()).unwrap_or("");
            matches_text(payload.get("value"), rank)
        }
        "sect_rank_min" => {
            let need = match payload.get("value") {
                Some(Value::String(s)) => i64::from(sim_world::sects::members::rank_order(s)),
                Some(v) => match json_i64(v).unwrap_or(0) {
                    // v1 authored numeric `sect_rank_min` maps 0=ngoai_mon(1), 1=noi_mon(2), 2=truong_lao(6), 3=tong_chu(9).
                    0 => 1,
                    1 => 2,
                    2 => 6,
                    _ => 9,
                },
                None => 0,
            };
            person()
                .filter(|p| p.sect_id.as_deref().is_some_and(|s| !s.is_empty()))
                .and_then(|p| p.sect_rank.as_deref())
                .is_some_and(|r| i64::from(sim_world::sects::members::rank_order(r)) >= need)
        }
        "sect_alignment" => sect_in(payload, env, db)
            .and_then(|s| s.alignment.as_deref())
            .is_some_and(|a| {
                matches_text(payload.get("value").or_else(|| payload.get("alignment")), a)
            }),
        _ => {
            let at_war = sect_in(payload, env, db).is_some_and(|s| sect_at_war(db, &s.id));
            at_war == wanted(payload)
        }
    }
}

/// True when `sect_id` fights any open war (`RC16-4A-P2-08`: checks `status == "active"`,
/// alternate keys `a`/`d`/`attacker`/`defender`/`b`, and both `Array` & `Object` `s.wars`).
#[must_use]
pub fn sect_at_war(db: &WorldDb, sect_id: &str) -> bool {
    if sect_id.is_empty() {
        return false;
    }
    let sides = |w: &Value| {
        if w.get("status").and_then(Value::as_str).unwrap_or("active") != "active" {
            return false;
        }
        ["a", "d", "attacker", "defender", "b"]
            .iter()
            .any(|k| w.get(*k).and_then(Value::as_str) == Some(sect_id))
    };
    let in_world_wars = match db.world.w_wars.as_ref().and_then(|m| m.get("wars")) {
        Some(Value::Array(wars)) => wars.iter().any(sides),
        Some(Value::Object(wars)) => wars.values().any(sides),
        _ => false,
    };
    if in_world_wars {
        return true;
    }
    if let Ok(sid) = sect_id.parse::<sim_core::SectId>()
        && let Some(s) = db.sects.get(sid)
    {
        match s.wars.as_ref() {
            Some(Value::Array(a)) if !a.is_empty() => return true,
            Some(Value::Object(m)) if !m.is_empty() => return true,
            _ => {}
        }
        if s.relation
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| m.values().any(|v| v.as_str() == Some("war")))
        {
            return true;
        }
    }
    false
}

fn eval_place(cond_type: &str, payload: &Value, env: &ConditionEnv<'_>, db: &WorldDb) -> bool {
    let place = place_in(env, db);
    let want = payload.get("value").or_else(|| payload.get("kind"));
    match cond_type {
        "travel_mode" => {
            let mode = env
                .root
                .and_then(|p| p.extras.get("travel_mode"))
                .and_then(Value::as_str)
                .unwrap_or("");
            matches_text(want, mode)
        }
        "biome" => matches_text(want, place.map_or("", place_biome)),
        "place_kind" => matches_text(
            want,
            place
                .and_then(|p| p.kind.as_deref().or(p.place_type.as_deref()))
                .unwrap_or(""),
        ),
        "place_type" => matches_text(
            want,
            place.and_then(|p| p.place_type.as_deref()).unwrap_or(""),
        ),
        "danger_min" => {
            place.and_then(|p| p.danger).unwrap_or(1.0) >= int(payload, &["value"], 0) as f64
        }
        "danger_max" => {
            place.and_then(|p| p.danger).unwrap_or(1.0) <= int(payload, &["value"], 99) as f64
        }
        "place_owner" => {
            let want = text(payload, &["value", "sect"]);
            let holder = place.map_or("", place_holder);
            if matches!(want, "" | "none") {
                return holder.is_empty();
            }
            holder == want
                || holder
                    .parse::<sim_core::SectId>()
                    .ok()
                    .and_then(|sid| db.sects.get(sid))
                    .is_some_and(|s| s.key == want)
        }
        "region_id" => {
            let want = match payload.get("value").or_else(|| payload.get("region_id")) {
                Some(Value::String(s)) => s.clone(),
                Some(v) => v.to_string(),
                None => return true,
            };
            let Some(pl) = place else {
                return false;
            };
            if pl.region_id.as_deref() == Some(want.as_str()) {
                return true;
            }
            let reg_num = pl
                .region_id
                .as_deref()
                .and_then(|rid| db.regions.iter().find(|(_, r)| r.id == rid))
                .and_then(|(_, r)| r.continent_id)
                .or_else(|| {
                    pl.region_id
                        .as_deref()
                        .and_then(|rid| rid.strip_prefix('r'))
                        .and_then(|d| d.parse::<i64>().ok())
                });
            reg_num.is_some_and(|c| c.to_string() == want)
        }
        _ => place.is_some_and(|p| !p.hidden.unwrap_or(false)) == wanted(payload),
    }
}

fn eval_items(cond_type: &str, payload: &Value, env: &ConditionEnv<'_>, db: &WorldDb) -> bool {
    let Some(p) = person_in(payload, env, db, "root") else {
        return false;
    };
    let mut held = db
        .items_by_owner(&p.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| !it.lost.unwrap_or(false) && it.qty.unwrap_or(1.0) > 0.0);
    let want = text(payload, &["value", "tag", "item"]);
    match cond_type {
        "has_item" => held.any(|it| {
            let template = it.template.as_ref().and_then(Value::as_str);
            it.id == want
                || it.kind.as_deref() == Some(want)
                || it.template_id.as_deref() == Some(want)
                || it.named.as_deref() == Some(want)
                || template == Some(want)
                || [
                    "herb", "material", "recipe", "named_id", "talisman", "treasure",
                ]
                .iter()
                .any(|k| it.extras.get(*k).and_then(Value::as_str) == Some(want))
        }),
        "has_item_tag" => held.any(|it| {
            it.kind.as_deref() == Some(want)
                || it
                    .tags
                    .as_ref()
                    .and_then(Value::as_array)
                    .is_some_and(|a| a.iter().any(|v| v.as_str() == Some(want)))
        }),
        _ => {
            drop(held);
            let needs = env
                .data
                .as_ref()
                .is_some_and(|d| missing_breakthrough_herb(&d.facts, db, p).is_some());
            needs == wanted(payload)
        }
    }
}

/// Re-exported breakthrough-herb checker (`conditions_items::missing_breakthrough_herb`).
pub use crate::events::conditions_items::missing_breakthrough_herb;

fn eval_tie_kind(payload: &Value, env: &ConditionEnv<'_>, db: &WorldDb) -> bool {
    let want = text(payload, &["value", "kind"]);
    let ck = text(payload, &["cast_key"]);
    let other = if ck.is_empty() {
        env.other
    } else {
        person_by_cast_key(db, ck)
    };
    let (Some(rp), Some(op)) = (env.root, other) else {
        return false;
    };
    let (Ok(a), Ok(b)) = (rp.id.parse::<PersonId>(), op.id.parse::<PersonId>()) else {
        return false;
    };
    let cfg = sim_world::ties::ties_ops::TiesConfig::default();
    db.tie_by_pair(a, b)
        .and_then(|tid| db.ties.get(tid))
        .is_some_and(|t| {
            let pin_hit = t.pin.as_ref().is_some_and(|p| {
                p.get(want)
                    .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
                    || p.get("kind").and_then(Value::as_str) == Some(want)
            });
            let soft_hit = t
                .soft
                .as_ref()
                .and_then(|s| s.get("kind"))
                .and_then(Value::as_str)
                == Some(want)
                && sim_world::ties::ties_ops::soft_level(&cfg, t, env.abs_season) > 0;
            let debt_hit =
                want == "debt" && sim_world::ties::ties_ops::debt_s(&cfg, t, env.abs_season) > 0;
            let feud_hit = matches!(want, "feud" | "blood_feud")
                && t.feud.as_ref().is_some_and(|f| match f {
                    Value::Object(m) => m
                        .values()
                        .any(|v| !matches!(v, Value::Bool(false) | Value::Null)),
                    Value::Bool(b) => *b,
                    _ => false,
                });
            let favour_hit = want == "favour"
                && match t.favour.as_ref() {
                    Some(Value::String(s)) => !s.is_empty(),
                    Some(Value::Object(m)) => !m.is_empty(),
                    _ => false,
                };
            let extra_hit = t.extras.get("kind").and_then(Value::as_str) == Some(want);
            pin_hit || soft_hit || debt_hit || feud_hit || favour_hit || extra_hit
        })
}

fn eval_event_logged(payload: &Value, env: &ConditionEnv<'_>, db: &WorldDb) -> bool {
    let kind = text(payload, &["event_kind", "value"]);
    let window = int(payload, &["seasons"], 4);
    let scope = text(payload, &["scope"]);
    let place_scope_id = if scope == "place" {
        if !env.place_id.is_empty() {
            env.place_id.as_str()
        } else {
            env.root
                .and_then(|p| p.location_id.as_deref())
                .unwrap_or("")
        }
    } else {
        ""
    };
    let scope_id = match scope {
        "" | "root" | "player" => env.root_id.as_str(),
        "world" => "world",
        "other" => env.other_id.as_deref().unwrap_or(""),
        "npc" => env.npc.or(env.other).map_or("", |p| p.id.as_str()),
        "place" => place_scope_id,
        s => s,
    };
    if scope != "world" && scope_id.is_empty() {
        return false;
    }
    db.events.iter().any(|(_, e)| {
        let delta = env.abs_season - (e.year * crate::story_facts::SEASONS_PER_YEAR + e.season);
        let scope_ok = if scope == "world" {
            true
        } else if scope == "place" {
            e.places.iter().any(|v| v.as_str() == Some(scope_id))
        } else {
            e.people.iter().any(|v| v.as_str() == Some(scope_id))
        };
        (0..=window).contains(&delta)
            && scope_ok
            && (e.event_type.as_deref() == Some(kind)
                || e.data
                    .as_ref()
                    .and_then(|d| d.get("template_id"))
                    .and_then(Value::as_str)
                    == Some(kind))
    })
}

fn player_has_way(payload: &Value, p: &PersonRecord, env: &ConditionEnv<'_>) -> bool {
    crate::events::conditions_items::eval_player_has_way(payload, p, env)
}
