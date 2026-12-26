//! Story scope resolution, initial variable seeding, and end-log rendering helpers
//! extracted from `events::engine` to keep `engine.rs` well under 780 LOC.

use serde_json::{Map, Value};
use sim_core::{OrdMap, PersonId};
use sim_data::EventFlagRecord;
use sim_state::WorldDb;

use crate::events::conditions::render_text;
use crate::events::conditions_custom::person_by_cast_key;
use crate::events::stories::StoryTemplate;

/// Resolves `st_def.scope_specs` for any scope absent from `overrides`
/// (v1 `event_engine.gd:2739-2773 _resolve_story_scopes`).
pub(super) fn resolve_story_scopes(
    db: &WorldDb,
    st_def: Option<&StoryTemplate>,
    overrides: &OrdMap<String, String>,
    root_id: &str,
) -> Map<String, Value> {
    let mut out = Map::new();
    for (k, v) in overrides.iter() {
        out.insert(k.clone(), Value::String(v.clone()));
    }
    let Some(def) = st_def else {
        return out;
    };
    let root_rec = root_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid));
    for (sk, spec) in def.scope_specs.iter() {
        if out.contains_key(sk) {
            continue;
        }
        let Some(obj) = spec.as_object() else {
            if let Some(s) = spec.as_str() {
                out.insert(sk.clone(), Value::String(s.to_owned()));
            }
            continue;
        };
        let mode = obj.get("mode").and_then(Value::as_str).unwrap_or("");
        let resolved: Option<String> = match mode {
            "cast_key" => obj
                .get("key")
                .and_then(Value::as_str)
                .and_then(|ck| person_by_cast_key(db, ck))
                .map(|p| p.id.clone()),
            "named_key" => obj.get("key").and_then(Value::as_str).and_then(|skey| {
                db.sects
                    .iter()
                    .find(|(_, s)| s.key == skey || s.id == skey)
                    .map(|(_, s)| s.id.clone())
            }),
            "named_continent_id" => obj.get("id").and_then(Value::as_i64).and_then(|cid| {
                db.places
                    .iter()
                    .find(|(_, pl)| pl.continent_id == Some(cid))
                    .map(|(_, pl)| pl.id.clone())
            }),
            "current" => root_rec.and_then(|p| p.location_id.clone()),
            "root_sect" => root_rec.and_then(|p| p.sect_id.clone()),
            _ => None,
        };
        if let Some(val) = resolved.filter(|s| !s.is_empty()) {
            out.insert(sk.clone(), Value::String(val));
        }
    }
    out
}

/// Reads an integer field from either an object spec (`{ "init": 2 }`) or a plain numeric value
/// (`2` / `2.0`, matching v1 Godot JSON exports).
pub(super) fn read_spec_int(spec: &Value, field: &str, default: i64) -> i64 {
    spec.get(field)
        .and_then(crate::story_facts::json_i64)
        .or_else(|| {
            if field == "init" {
                crate::story_facts::json_i64(spec)
            } else {
                None
            }
        })
        .unwrap_or(default)
}

/// Copies `st_def.variables` definitions onto `EventStoryRecord.variables` and seeds
/// initial `init` values (clamped to `[min, max]`) into `db.event_store`.
pub(super) fn seed_story_vars(
    db: &mut WorldDb,
    st_def: Option<&StoryTemplate>,
    inst_id: &str,
) -> Value {
    let mut vars_map = Map::new();
    let Some(def) = st_def else {
        return Value::Object(vars_map);
    };
    for (vk, spec) in def.variables.iter() {
        vars_map.insert(vk.clone(), spec.clone());
        let init_raw = read_spec_int(spec, "init", 0);
        let mn = read_spec_int(spec, "min", i64::MIN / 4);
        let mx = read_spec_int(spec, "max", i64::MAX / 4).max(mn);
        let clamped = init_raw.clamp(mn, mx);
        db.event_store.set_flag(EventFlagRecord {
            id: format!("var:{inst_id}|{vk}"),
            kind: "var".to_owned(),
            scope_id: inst_id.to_owned(),
            name: vk.clone(),
            value: Value::Number(clamped.into()),
            expires_season: Some(-1),
            lo: Some(mn),
            hi: Some(mx),
            ..EventFlagRecord::default()
        });
    }
    Value::Object(vars_map)
}

/// Reads `(init, min, max)` bounds for a story/scoped variable without mutating its spec object.
pub(super) fn read_var_bounds(
    db: &WorldDb,
    scope: &str,
    name: &str,
    fallback_min: i64,
    fallback_max: i64,
) -> (i64, i64, i64) {
    if let Some(srec) = db.event_store.stories.get(scope)
        && let Some(spec) = srec.variables.get(name)
    {
        if let Some(obj) = spec.as_object() {
            let init = obj
                .get("init")
                .and_then(crate::story_facts::json_i64)
                .unwrap_or(0);
            let mn = obj
                .get("min")
                .and_then(crate::story_facts::json_i64)
                .unwrap_or(fallback_min);
            let mx = obj
                .get("max")
                .and_then(crate::story_facts::json_i64)
                .unwrap_or(fallback_max)
                .max(mn);
            return (init, mn, mx);
        }
        if let Some(init) = crate::story_facts::json_i64(spec) {
            return (init, fallback_min, fallback_max.max(fallback_min));
        }
    }
    if let Some(flag) = db.event_store.get_flag(&format!("var:{scope}|{name}")) {
        let mn = flag.lo.unwrap_or(fallback_min);
        let mx = flag.hi.unwrap_or(fallback_max).max(mn);
        let init = crate::story_facts::json_i64(&flag.value).unwrap_or(0);
        return (init, mn, mx);
    }
    (0, fallback_min, fallback_max.max(fallback_min))
}

/// Renders the authored completion/failure/timeout log for `status` when present.
pub(super) fn render_story_end_log(
    db: &WorldDb,
    st_def: Option<&StoryTemplate>,
    story_name: &str,
    root_id: &str,
    status: &str,
) -> String {
    let Some(raw) = st_def.and_then(|d| d.end_logs.get(status)) else {
        return format!("{story_name} ({status})");
    };
    let mut subs = OrdMap::new();
    subs.insert("story_name".to_owned(), story_name.to_owned());
    if let Some(root_name) = root_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .map(|p| p.name.clone())
    {
        subs.insert("root".to_owned(), root_name.clone());
        subs.insert("player".to_owned(), root_name);
    }
    let rendered = render_text(raw, &subs);
    if rendered.trim().is_empty() {
        format!("{story_name} ({status})")
    } else {
        rendered
    }
}

/// Returns `true` when `tpl.gates.npc` explicitly asks to bind a counterpart NPC.
pub(super) fn has_explicit_npc_spec(tpl: &crate::events::stories::EventTemplate) -> bool {
    !matches!(tpl.gates.npc.mode.as_str(), "" | "none")
}
