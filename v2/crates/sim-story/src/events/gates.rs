//! Authored event gates, effective weights, and per-actor cooldown bookkeeping shared by player
//! pulses, gameplay hooks and off-screen NPC rolls (v1 `EventTemplateSource.eligible_weight`).

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::OrdMap;
use sim_data::{EventMetaRecord, PersonRecord};
use sim_rules::cultivation::co_duyen_limit;
use sim_state::WorldDb;

use crate::data_cache::story_data;
use crate::events::conditions::{Condition, ConditionEnv, evaluate_condition, has_flag_active};
use crate::events::conditions_custom::{at_bottleneck, person_by_cast_key};
use crate::events::materialize::{
    can_pair_dao_lu_db, may_take_dao_lu, person_by_str, place_by_str,
};
use crate::events::stories::{EventTemplate, template_offers_dao_lu};
use crate::story_facts::json_i64;

/// Milestone marking a cultivator who already stood at the pinnacle of the ladder.
const PINNACLE_MILESTONE: &str = "hoa_than_pinnacle_110";
/// Canonical `event_store.meta` pacing row shared with v1 import and 3B pruning (`IC-W14-M2-07`).
const PACING_META: &str = "pacing";
/// Legacy `event_store.meta` row kept read-only for backward compatibility with older v2 saves.
const SEASON_COUNT_META: &str = "season_event_counts";

/// How an event binds its counterpart (`npc` in the event JSON).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct NpcSpec {
    /// `""`/`"none"`, `"bound"`, `"new"`, `"beast"`, `"existing_sect"`, `"sect_mate"`,
    /// `"existing_any"`, `"known"`, `"past_tie"` or `"cast_key"`.
    pub mode: String,
    /// Archetype of a newly created person.
    pub archetype: String,
    /// Realm offset of a newly created person relative to the root.
    pub realm_offset: i64,
    /// Cast key for mode `"cast_key"`.
    pub cast_key: String,
    /// Authored name of a newly created person.
    pub name: String,
    /// Authored gender of a newly created person.
    pub gender: String,
}

/// Conditional weight multiplier.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct WeightMod {
    /// Condition that must hold.
    pub conditions: Condition,
    /// Factor applied when it does.
    pub factor: f64,
}

/// Authored requirements of an [`EventTemplate`] beyond its condition tree.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct EventGates {
    /// Hook slug the template listens to (`""` for pulses and follow-ups).
    pub hook: String,
    /// Combat situation (`"foreseen"` / `"ambush"`).
    pub situation: String,
    /// True when a resolved NPC event is world news.
    pub newsworthy: bool,
    /// Allowed place kinds (`"any"` matches all); wins over `place_types`.
    pub place_kinds: Vec<String>,
    /// Allowed place types.
    pub place_types: Vec<String>,
    /// Behaviour tags (`"co_duyen"`, `"combat"`, ...).
    pub tags: Vec<String>,
    /// Cast keys an `on_talk` scene belongs to.
    pub cast_keys: Vec<String>,
    /// Counterpart binding.
    pub npc: NpcSpec,
    /// Conditional weight factors.
    pub weight_mods: Vec<WeightMod>,
    /// Needs sect membership.
    pub requires_sect: bool,
    /// Needs the protagonist edge with a fortuitous encounter left.
    pub requires_edge: bool,
    /// Needs a filled bottleneck.
    pub requires_bottleneck: bool,
    /// Needs the top of the level ladder.
    pub requires_capped: bool,
    /// Needs at least this much heart demon.
    pub requires_tam_ma: f64,
    /// Needs a living tie from an earlier life.
    pub requires_past_ties: bool,
    /// Only after deserting, or leaving a sect that became hostile.
    pub requires_deserted_or_hostile: bool,
    /// Flags the bound NPC must carry.
    pub requires_npc_flags: Vec<String>,
    /// Secret realm the event belongs to.
    pub secret_realm_name: String,
    /// Secret realm phase the event belongs to.
    pub secret_realm_phase: String,
    /// Secret realm slot the event belongs to.
    pub secret_realm_slot: String,
    /// True when victory opens a mercy prompt whatever the check says.
    pub mercy_choice: bool,
}

/// Protagonist edge state of a person.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct EdgeState {
    /// True when the person carries the protagonist edge.
    pub on: bool,
    /// Fortuitous encounters left in the current realm.
    pub co_duyen_left: i64,
}

/// Reads the protagonist edge of `person` and the fortuitous encounters it still allows.
#[must_use]
pub fn edge_state(_db: &WorldDb, person: Option<&PersonRecord>) -> EdgeState {
    let Some(p) = person.filter(|p| p.has_edge.unwrap_or(false)) else {
        return EdgeState::default();
    };
    let left = p
        .extras
        .get("co_duyen_left")
        .and_then(json_i64)
        .unwrap_or_else(|| {
            let used = p
                .extras
                .get("co_duyen_used")
                .and_then(|m| m.get(p.realm_index.to_string()))
                .and_then(json_i64)
                .unwrap_or(0);
            co_duyen_limit(&story_data().facts.rules, p.realm_index) - used
        });
    EdgeState {
        on: true,
        co_duyen_left: left.max(0),
    }
}

/// Living people `person` remembers from an earlier life (`extras["past_ties"]`).
#[must_use]
pub fn living_past_ties(db: &WorldDb, person: &PersonRecord) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    let raw = person.extras.get("past_ties").and_then(Value::as_array);
    for entry in raw.into_iter().flatten() {
        let id = entry
            .as_str()
            .or_else(|| entry.get("id").and_then(Value::as_str))
            .unwrap_or("");
        let fits = person_by_str(db, id).is_some_and(|p| p.alive && !p.is_player && !p.is_beast);
        if fits && !out.iter().any(|x| x == id) {
            out.push(id.to_owned());
        }
    }
    out
}

fn has_prefixed_flag_active(
    db: &WorldDb,
    scope: &str,
    prefix: &str,
    name: &str,
    abs_season: i64,
) -> bool {
    let mut key = String::with_capacity(6 + scope.len() + prefix.len() + name.len());
    key.push_str("flag:");
    key.push_str(scope);
    key.push('|');
    key.push_str(prefix);
    key.push_str(name);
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
        Value::Bool(b) => *b,
        Value::Number(n) => n.as_i64().is_some_and(|i| i != 0),
        Value::Null => false,
        Value::String(s) => !s.is_empty(),
        _ => true,
    }
}

fn pacing_truthy(v: &Value) -> bool {
    match v {
        Value::Bool(b) => *b,
        Value::Number(n) => n.as_i64().is_some_and(|i| i != 0),
        Value::Null => false,
        Value::String(s) => !s.is_empty(),
        _ => true,
    }
}

/// Returns `true` when `event_id` has already fired once-per-world in canonical `meta["pacing"]`
/// or legacy `flag:world|ev_once_*`.
#[must_use]
pub(crate) fn is_fired_world(db: &WorldDb, event_id: &str, abs_season: i64) -> bool {
    if let Some(pacing) = db.event_store.meta.get(PACING_META) {
        if pacing
            .fields
            .get("fired_world")
            .and_then(|m| m.get(event_id))
            .is_some_and(pacing_truthy)
        {
            return true;
        }
        let world_life_key = format!("world|{event_id}");
        if pacing
            .fields
            .get("fired_life")
            .and_then(|m| m.get(&world_life_key))
            .is_some_and(pacing_truthy)
        {
            return true;
        }
    }
    has_prefixed_flag_active(db, "world", "ev_once_", event_id, abs_season)
}

/// True when `tpl` may fire again for `root_id` under its cooldown and once-only limits.
/// Reads canonical `db.event_store.meta["pacing"]` (`IC-W14-M2-07`) with legacy read fallback.
#[must_use]
pub fn pacing_allows(db: &WorldDb, tpl: &EventTemplate, root_id: &str, abs_season: i64) -> bool {
    if tpl.once_per_world && is_fired_world(db, &tpl.id, abs_season) {
        return false;
    }
    let pair_key = format!("{root_id}|{}", tpl.id);
    if let Some(pacing) = db.event_store.meta.get(PACING_META) {
        if tpl.once_per_life
            && pacing
                .fields
                .get("fired_life")
                .and_then(|m| m.get(&pair_key))
                .is_some_and(pacing_truthy)
        {
            return false;
        }
        if tpl.cooldown_seasons > 0
            && let Some(last_s) = pacing
                .fields
                .get("last_fired")
                .and_then(|m| m.get(&pair_key))
                .and_then(json_i64)
            && abs_season - last_s < tpl.cooldown_seasons
        {
            return false;
        }
    }
    !(tpl.once_per_life && has_prefixed_flag_active(db, root_id, "ev_life_", &tpl.id, abs_season)
        || tpl.cooldown_seasons > 0
            && has_prefixed_flag_active(db, root_id, "ev_cd_", &tpl.id, abs_season))
}

fn set_pacing_entry(db: &mut WorldDb, field: &str, key: String, val: Value) {
    if !db.event_store.meta.contains_key(PACING_META) {
        let mut fields = OrdMap::new();
        fields.insert(
            "last_fired".to_owned(),
            Value::Object(serde_json::Map::new()),
        );
        fields.insert(
            "fired_life".to_owned(),
            Value::Object(serde_json::Map::new()),
        );
        fields.insert(
            "fired_world".to_owned(),
            Value::Object(serde_json::Map::new()),
        );
        fields.insert(
            "season_counts".to_owned(),
            Value::Object(serde_json::Map::new()),
        );
        db.event_store.meta.insert(
            PACING_META.to_owned(),
            EventMetaRecord {
                id: PACING_META.to_owned(),
                fields,
            },
        );
    }
    if let Some(rec) = db.event_store.meta.get_mut(PACING_META) {
        if !matches!(rec.fields.get(field), Some(Value::Object(_))) {
            rec.fields
                .insert(field.to_owned(), Value::Object(serde_json::Map::new()));
        }
        if let Some(Value::Object(map)) = rec.fields.get_mut(field) {
            map.insert(key, val);
        }
    }
}

/// Records that `tpl` fired for `root_id` strictly into canonical `db.event_store.meta["pacing"]`
/// (`IC-W14-M2-07`, zero new `flag:*|ev_*` rows).
pub fn mark_template_fired(db: &mut WorldDb, tpl: &EventTemplate, root_id: &str, abs_season: i64) {
    let pair_key = format!("{root_id}|{}", tpl.id);
    if tpl.once_per_world {
        set_pacing_entry(db, "fired_world", tpl.id.clone(), Value::Bool(true));
    }
    if tpl.once_per_life {
        set_pacing_entry(db, "fired_life", pair_key.clone(), Value::Bool(true));
    }
    set_pacing_entry(db, "last_fired", pair_key, json!(abs_season));
}

/// Consumes one `co_duyen` fortuitous encounter slot (called on grant, never on draw).
pub fn spend_co_duyen(db: &mut WorldDb, root_id: &str) {
    let Some(p) = root_id.parse().ok().and_then(|pid| db.people.get_mut(pid)) else {
        return;
    };
    if let Some(left) = p.extras.get("co_duyen_left").and_then(json_i64) {
        p.extras
            .insert("co_duyen_left".to_owned(), json!((left - 1).max(0)));
    }
    let key = p.realm_index.to_string();
    let mut used = p
        .extras
        .get("co_duyen_used")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    let n = used.get(&key).and_then(json_i64).unwrap_or(0);
    used.insert(key, json!(n + 1));
    p.extras
        .insert("co_duyen_used".to_owned(), Value::Object(used));
}

fn is_player_root(db: &WorldDb, root_id: &str) -> bool {
    root_id
        .parse::<sim_core::PersonId>()
        .ok()
        .is_some_and(|pid| {
            db.ledger.player_id() == Some(pid) || db.people.get(pid).is_some_and(|p| p.is_player)
        })
}

/// Player events already delivered to `root_id` in `abs_season` (reads actor-scoped
/// `meta["pacing"]["season_counts"]["{root_id}|{abs_season}"]`, falling back to legacy unscoped
/// `season_counts["{abs_season}"]` only when no actor-scoped keys exist for `abs_season`).
#[must_use]
pub fn season_event_count(db: &WorldDb, root_id: &str, abs_season: i64) -> usize {
    let season_key = abs_season.to_string();
    let scoped_key = format!("{root_id}|{abs_season}");
    let scoped_suffix = format!("|{abs_season}");
    let canonical = db
        .event_store
        .meta
        .get(PACING_META)
        .and_then(|m| m.fields.get("season_counts"))
        .and_then(Value::as_object)
        .map_or(0, |sc| {
            let has_scoped = sc.keys().any(|k| k.ends_with(&scoped_suffix));
            if has_scoped {
                sc.get(&scoped_key)
                    .and_then(json_i64)
                    .map_or(0, |n| n.max(0) as usize)
            } else if is_player_root(db, root_id) {
                sc.get(&season_key)
                    .and_then(json_i64)
                    .map_or(0, |n| n.max(0) as usize)
            } else {
                0
            }
        });
    let legacy = db
        .event_store
        .meta
        .get(SEASON_COUNT_META)
        .and_then(|m| m.fields.get(root_id))
        .filter(|v| v.get("season").and_then(json_i64) == Some(abs_season))
        .and_then(|v| v.get("count").and_then(json_i64))
        .map_or(0, |n| n.max(0) as usize);
    canonical.max(legacy)
}

/// Spends one player event slot of `abs_season` into actor-scoped
/// `meta["pacing"]["season_counts"]["{root_id}|{abs_season}"]` (strictly ignored for non-player
/// NPCs; keeps legacy `"{abs_season}"` mirror as the non-regressing sum across actors).
pub fn note_season_event(db: &mut WorldDb, root_id: &str, abs_season: i64) {
    if !is_player_root(db, root_id) {
        return;
    }
    let count = season_event_count(db, root_id, abs_season) + 1;
    let scoped_key = format!("{root_id}|{abs_season}");
    set_pacing_entry(db, "season_counts", scoped_key, json!(count));
    let scoped_suffix = format!("|{abs_season}");
    let total: i64 = db
        .event_store
        .meta
        .get(PACING_META)
        .and_then(|m| m.fields.get("season_counts"))
        .and_then(Value::as_object)
        .map_or(count as i64, |sc| {
            sc.iter()
                .filter(|(k, _)| k.ends_with(&scoped_suffix))
                .filter_map(|(_, v)| json_i64(v))
                .map(|n| n.max(0))
                .sum::<i64>()
                .max(count as i64)
        });
    set_pacing_entry(db, "season_counts", abs_season.to_string(), json!(total));
}

/// Highest realm `tpl` asks of its root, across `requires_realm_min` and its conditions.
#[must_use]
pub fn template_realm_min(tpl: &EventTemplate) -> i64 {
    tpl.requires_realm_min
        .max(crate::events::conditions::scan_cond_realm_min(
            &tpl.conditions,
            false,
        ))
}

/// Pulse relevance of a template asking for realm `req` to an actor of realm `actor`
/// (v1 `EventTemplateSource.realm_relevance_mult`).
#[must_use]
pub fn realm_relevance_mult(req: i64, actor: i64) -> f64 {
    match (actor, actor - req) {
        (i64::MIN..=0, _) => 1.0,
        (1, _) => {
            if req >= 1 {
                1.4
            } else {
                1.0
            }
        }
        (_, i64::MIN..=0) => 2.5,
        (_, 1) => 1.5,
        (_, 2) => 0.55,
        _ => 0.25,
    }
}

fn place_fits(db: &WorldDb, tpl: &EventTemplate, env: &ConditionEnv<'_>) -> bool {
    let g = &tpl.gates;
    let allowed = if g.place_kinds.is_empty() {
        &g.place_types
    } else {
        &g.place_kinds
    };
    if allowed.is_empty() || allowed.iter().any(|a| a == "any") {
        return true;
    }
    let place = place_by_str(db, &env.place_id);
    [
        place.and_then(|p| p.kind.as_deref()),
        place.and_then(|p| p.place_type.as_deref()),
    ]
    .into_iter()
    .flatten()
    .any(|k| !k.is_empty() && allowed.iter().any(|a| a == k))
}

fn dao_lu_fits(db: &WorldDb, tpl: &EventTemplate, env: &ConditionEnv<'_>) -> bool {
    if !template_offers_dao_lu(tpl) {
        return true;
    }
    let Some(root) = env.root else {
        return false;
    };
    let other = env.other.or_else(|| match tpl.gates.npc.mode.as_str() {
        "cast_key" => person_by_cast_key(db, &tpl.gates.npc.cast_key),
        _ => None,
    });
    match other {
        Some(o) => can_pair_dao_lu_db(db, root, o),
        None => {
            !matches!(tpl.gates.npc.mode.as_str(), "bound" | "cast_key")
                && may_take_dao_lu(root)
                && !crate::events::materialize::is_root_dao_lu_rank_or_vow_blocked(db, root)
                && root
                    .id
                    .parse::<sim_core::PersonId>()
                    .ok()
                    .is_none_or(|pid| !crate::cast_life::marriages::has_living_dao_lu_tie(db, pid))
        }
    }
}

/// True when the bound NPC carries every flag in `requires_npc_flags`.
fn npc_flags_fit(db: &WorldDb, tpl: &EventTemplate, env: &ConditionEnv<'_>) -> bool {
    let need = &tpl.gates.requires_npc_flags;
    if need.is_empty() {
        return true;
    }
    env.other.is_some_and(|o| {
        need.iter().all(|f| {
            has_flag_active(db, &o.id, f, env.abs_season)
                || o.interaction_flags
                    .as_ref()
                    .and_then(|m| m.get(f))
                    .is_some_and(|v| !matches!(v, Value::Null | Value::Bool(false)))
        })
    })
}

/// Optional hook payload forwarded by `raise_hook` / `raise_hook_with_engine` so
/// `secret_realm_*` and `on_leave_sect` gates inspect the live event payload rather than
/// stale world flags (matching `event_engine.gd:1730-1751`).
#[derive(Debug, Default, Clone, Copy)]
pub struct HookGatePayload<'a> {
    /// Hook slug currently firing (`""` when not raised by a hook).
    pub hook_id: &'a str,
    /// Incoming secret realm name, if any.
    pub secret_realm_name: &'a str,
    /// Incoming secret realm phase, if any.
    pub secret_realm_phase: &'a str,
    /// Incoming secret realm slot, if any.
    pub secret_realm_slot: &'a str,
    /// Whether the current `on_leave_sect` payload is a desertion or hostile departure.
    pub hostile_leave: Option<bool>,
}

/// Effective weight of `tpl` for the actor in `env`, or `0.0` when any gate, pacing limit or
/// condition refuses it (v1 `EventTemplateSource.eligible_weight`).
#[must_use]
pub fn eligible_weight(db: &WorldDb, tpl: &EventTemplate, env: &ConditionEnv<'_>) -> f64 {
    eligible_weight_with_payload(db, tpl, env, None)
}

/// Variant of [`eligible_weight`] receiving the live [`HookGatePayload`] for hook-triggered gates.
#[must_use]
pub fn eligible_weight_with_payload(
    db: &WorldDb,
    tpl: &EventTemplate,
    env: &ConditionEnv<'_>,
    hook_payload: Option<&HookGatePayload<'_>>,
) -> f64 {
    let Some(root) = env.root else {
        return 0.0;
    };
    let g = &tpl.gates;
    let capped = || {
        env.data.as_ref().is_some_and(|d| d.facts.is_capped(root))
            || root
                .player_milestones
                .as_ref()
                .and_then(|m| m.get(PINNACLE_MILESTONE))
                .and_then(Value::as_bool)
                == Some(true)
    };
    let past_ties = || {
        root.extras
            .get("recognition_left")
            .and_then(json_i64)
            .unwrap_or(0)
            > 0
            && !living_past_ties(db, root).is_empty()
    };
    let deserted_or_hostile = || {
        if let Some(hp) = hook_payload
            && hp.hook_id == "on_leave_sect"
            && let Some(hostile) = hp.hostile_leave
        {
            return hostile;
        }
        let deserted = root.deserted == Some(true)
            || root
                .extras
                .get("deserted_sect")
                .and_then(Value::as_bool)
                .unwrap_or(false)
            || has_flag_active(db, &root.id, "sect_leave_hostile", env.abs_season)
            || has_flag_active(db, &root.id, "deserted_sect", env.abs_season);
        let hostile_former = crate::story_facts::former_sect_of(root)
            .and_then(|s| s.parse::<sim_core::SectId>().ok())
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| {
                s.attitude
                    .as_ref()
                    .and_then(|a| a.get(&root.id))
                    .and_then(Value::as_f64)
                    .is_some_and(|v| v < 0.0)
            });
        deserted || hostile_former
    };
    let secret_realm_ok = || {
        let g_name = g.secret_realm_name.as_str();
        let g_phase = g.secret_realm_phase.as_str();
        let g_slot = g.secret_realm_slot.as_str();
        if g_name.is_empty() && g_phase.is_empty() && g_slot.is_empty() {
            return true;
        }
        if let Some(hp) = hook_payload
            && (!hp.secret_realm_phase.is_empty()
                || !hp.secret_realm_name.is_empty()
                || !hp.secret_realm_slot.is_empty())
        {
            let phase_ok = g_phase.is_empty() || g_phase == hp.secret_realm_phase;
            let name_ok = g_name.is_empty() || g_name == hp.secret_realm_name;
            let slot_ok = g_slot.is_empty() || g_slot == hp.secret_realm_slot;
            return phase_ok && name_ok && slot_ok;
        }
        let sr_open = |k: &str, v: &str| {
            v.is_empty()
                || has_flag_active(
                    db,
                    "world",
                    &format!("secret_realm_{k}_{v}"),
                    env.abs_season,
                )
                || env
                    .root
                    .and_then(|p| p.extras.get(&format!("secret_realm_{k}")))
                    .and_then(Value::as_str)
                    == Some(v)
        };
        sr_open("name", g_name) && sr_open("phase", g_phase) && sr_open("slot", g_slot)
    };
    let cast_keys_ok = || {
        g.cast_keys.is_empty()
            || env.other.is_some_and(|o| {
                o.cast_key
                    .as_deref()
                    .is_some_and(|ck| g.cast_keys.iter().any(|k| k == ck))
            })
    };
    let open = tpl.weight > 0.0
        && tpl.requires_realm_min <= root.realm_index
        && !(g.requires_sect && root.sect_id.as_deref().is_none_or(str::is_empty))
        && !(g.requires_edge && !(env.edge && env.co_duyen_left > 0))
        && g.requires_tam_ma <= root.tam_ma
        && !(g.requires_bottleneck && !at_bottleneck(root, env))
        && !(g.requires_capped && !capped())
        && !(g.requires_deserted_or_hostile && !deserted_or_hostile())
        && secret_realm_ok()
        && cast_keys_ok()
        && pacing_allows(db, tpl, &root.id, env.abs_season)
        && place_fits(db, tpl, env)
        && !(g.requires_past_ties && !past_ties())
        && npc_flags_fit(db, tpl, env)
        && dao_lu_fits(db, tpl, env)
        && evaluate_condition(&tpl.conditions, env, db);
    if !open {
        return 0.0;
    }
    let mut w = tpl.weight;
    if !g.weight_mods.is_empty() {
        for m in &g.weight_mods {
            if evaluate_condition(&m.conditions, env, db) {
                if m.factor <= 0.0 {
                    return 0.0;
                }
                w *= m.factor;
            }
        }
        let (lo, hi) = env.data.as_ref().map_or((0.1, 10.0), |d| {
            (
                d.facts.budget_number("weights", "f_lo", 0.1),
                d.facts.budget_number("weights", "f_hi", 10.0),
            )
        });
        w = w.clamp(tpl.weight * lo, tpl.weight * hi);
    }
    if g.hook.is_empty() && matches!(tpl.kind.as_str(), "pulse" | "") {
        // Player pulses use `EventEngine::pulse_realm_weight_multiplier` (3.0x) exclusively;
        // NPC pulses apply `realm_relevance_mult` (`event_engine.gd:1676`, `event_template_source.gd:733`).
        if !root.is_player {
            w *= realm_relevance_mult(template_realm_min(tpl), root.realm_index);
        }
        if g.tags.iter().any(|t| t == "co_duyen") {
            let cd_pct = root
                .extras
                .get("co_duyen_pct")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            w *= (1.0 + cd_pct / 100.0).max(0.0);
        }
    }
    w.max(0.0)
}

/// Weighted pick among `weights` using `roll` in `[0, 1)`; `None` when nothing is eligible.
#[must_use]
pub fn weighted_index(weights: &[f64], roll: f64) -> Option<usize> {
    let total: f64 = weights.iter().sum();
    if total <= 0.0 {
        return None;
    }
    let target = roll * total;
    let mut acc = 0.0;
    let mut last = None;
    for (i, w) in weights.iter().enumerate() {
        if *w <= 0.0 {
            continue;
        }
        acc += w;
        last = Some(i);
        if target < acc {
            return last;
        }
    }
    last
}
