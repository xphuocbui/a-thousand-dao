//! Scripted living-world historical beats (`S8_scripted`).
//!
//! Evaluates ALL `256` timed cast/world milestones from `world_scripted_events.json`
//! deterministically, tracks fired and skipped outcomes in typed `db.world.w_scripted_events`,
//! and coordinates actor reservations through [`ActorClaims`].

mod actors;
mod extra_mutations;
mod mutations;
mod world_ops;

use actors::{ActorResolution, branch_marriages_eligible, resolve_required_actors};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap};
use sim_data::{EventRecord, GameData};
use sim_state::{MoneyCause, WorldDb};
use sim_world::{
    sects::apply_sect_event_effect,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

pub use extra_mutations::{
    apply_market_shock_scoped, apply_market_shock_val, apply_pairwise_sect_change_ex,
};
pub use mutations::convert_scripted_events;
use mutations::{ScriptedMutCtx, apply_branch_mutations_ctx};
pub(crate) use world_ops::grant_or_upgrade_tech as grant_or_upgrade_tech_pub;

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
    /// Optional Vietnamese/English chronicle body lines.
    #[serde(default)]
    pub chronicle_vi: String,
    #[serde(default)]
    pub chronicle_en: String,
    /// Authored chronicle subject keys (`chronicle.people`, `RC4A-P2-15`).
    #[serde(default)]
    pub chronicle_people: Vec<String>,
    /// Authored chronicle sect keys (`chronicle.sects`, `RC4A-P2-15`).
    #[serde(default)]
    pub chronicle_sects: Vec<String>,
    /// Authored chronicle place (`chronicle.place`, `RC4A-P2-15`).
    #[serde(default)]
    pub chronicle_place: Option<Value>,
    /// Optional pact-only fallback rule when a royal marriage is blocked.
    #[serde(default)]
    pub pact_fallback: Option<Value>,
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
    /// Primary cast key (kept even when `requires_alive` omits it).
    #[serde(default)]
    pub cast_key: String,
    /// Required living cast keys or person IDs.
    pub required_cast: Vec<String>,
    /// Fallback actor roles tried in order when a required actor is dead/missing (`R2-02 P1-3`).
    #[serde(default)]
    pub fallback_actors: Vec<String>,
    /// Optional sect key/ID owning this event (for fallback actor lookup).
    #[serde(default)]
    pub sect: String,
    /// Optional legacy headline overrides when a fallback actor stands in for a deceased cast member.
    #[serde(default)]
    pub legacy_title_vi: String,
    #[serde(default)]
    pub legacy_title_en: String,
    /// Optional legacy summary body overrides when a fallback actor stands in for a deceased cast member.
    #[serde(default)]
    pub legacy_summary_vi: String,
    #[serde(default)]
    pub legacy_summary_en: String,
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
    if gd.templates_released {
        return tick_s8_scripted(db, &[], rng, claims, ctx);
    }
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
        let due_season =
            i64::from(def.year) * crate::story_facts::SEASONS_PER_YEAR + i64::from(def.season);
        if ctx.abs_season < due_season {
            continue;
        }
        let claim_ref = format!("scripted:{}", def.id);
        let (actors, actor_map, is_legacy, orig_actor_name, fb_actor_name) =
            match resolve_required_actors(db, def, claims, &claim_ref, ctx.abs_season) {
                ActorResolution::Ready(list, map, leg, orig_n, fb_n) => {
                    (list, map, leg, orig_n, fb_n)
                }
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

        // Port v1 `_branch_marriages_eligible` (`scripted_world_events.gd:670-687`): defer
        // marriage-blocked branches so eligible sibling branches win first, falling back to
        // the first deferred branch (allowing diplomatic pact fallback).
        let mut deferred_blocked: Option<&ScriptedBranch> = None;
        let mut chosen_branch: Option<&ScriptedBranch> = None;
        for b in &def.branches {
            if !branch_matches(db, b, ctx.abs_season) {
                continue;
            }
            let has_marriage = b.mutations.contains_key("royal_marriage")
                || b.mutations
                    .get("ties_add")
                    .and_then(Value::as_array)
                    .is_some_and(|arr| {
                        arr.iter().any(|t| {
                            t.get("kind")
                                .and_then(Value::as_str)
                                .map(|k| k.strip_prefix("pin_").unwrap_or(k))
                                == Some("dao_lu")
                        })
                    });
            if has_marriage {
                if branch_marriages_eligible(db, b, &actor_map, claims, &claim_ref, ctx.abs_season)
                {
                    chosen_branch = Some(b);
                    break;
                }
                if deferred_blocked.is_none() {
                    deferred_blocked = Some(b);
                }
                continue;
            }
            chosen_branch = Some(b);
            break;
        }
        let branch_pre_blocked = chosen_branch.is_none() && deferred_blocked.is_some();
        let Some(branch) = chosen_branch.or(deferred_blocked) else {
            fired.insert(def.id.clone(), OUTCOME_SKIPPED_NO_BRANCH.to_owned());
            res.skipped.push(def.id.clone());
            dirty = true;
            continue;
        };

        let pact_fallback_obj = branch.pact_fallback.as_ref().and_then(Value::as_object);
        let pact_fallback_disabled =
            branch.pact_fallback.as_ref().and_then(Value::as_bool) == Some(false);
        let base_label = if branch.branch_id.is_empty() {
            "default".to_owned()
        } else {
            branch.branch_id.clone()
        };

        // Pre-check marriage eligibility BEFORE applying treasury/loyalty/clear_world_flags (`RC15-4A-P2-03`):
        // if pre-blocked and no diplomatic pact fallback is possible, skip cleanly with zero mutations;
        // if pact fallback IS possible, execute sibling branch mutations while suppressing only wedding ties
        // and normal `set_world_flags`.
        let (marriage_blocked, pact_fallback_only) = if branch_pre_blocked {
            let pacts_possible = !pact_fallback_disabled
                && world_ops::count_royal_marriage_pacts(db, &actor_map, &branch.mutations) > 0;
            if !pacts_possible {
                fired.insert(def.id.clone(), format!("{base_label}:marriage_blocked"));
                res.fired.push(def.id.clone());
                dirty = true;
                continue;
            }
            if let Some(sect_s) = branch.sect_id.as_deref()
                && let Some(sid) = mutations::find_sect_by_key(db, sect_s)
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
            let _ = apply_branch_mutations_ctx(
                db,
                &ScriptedMutCtx {
                    actors: &actors,
                    actor_map: &actor_map,
                    sect_key: branch.sect_id.as_deref(),
                    ev_id: &def.id,
                    year: ctx.year,
                    season: ctx.season,
                    abs_season: ctx.abs_season,
                    claim_ref: &claim_ref,
                    skip_wedding_ties: true,
                },
                claims,
                &branch.mutations,
            );
            if let Some(pf_flags) = pact_fallback_obj
                .and_then(|pf| pf.get("set_world_flags"))
                .and_then(Value::as_array)
            {
                for wf in pf_flags.iter().filter_map(Value::as_str) {
                    db.event_store.set_flag(sim_data::EventFlagRecord {
                        id: format!("flag:world|{wf}"),
                        kind: "flag".to_owned(),
                        scope_id: "world".to_owned(),
                        name: wf.to_owned(),
                        value: Value::Bool(true),
                        expires_season: Some(-1),
                        ..sim_data::EventFlagRecord::default()
                    });
                }
            }
            (true, true)
        } else {
            if let Some(sect_s) = branch.sect_id.as_deref()
                && let Some(sid) = mutations::find_sect_by_key(db, sect_s)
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
            let rm_out = apply_branch_mutations_ctx(
                db,
                &ScriptedMutCtx {
                    actors: &actors,
                    actor_map: &actor_map,
                    sect_key: branch.sect_id.as_deref(),
                    ev_id: &def.id,
                    year: ctx.year,
                    season: ctx.season,
                    abs_season: ctx.abs_season,
                    claim_ref: &claim_ref,
                    skip_wedding_ties: false,
                },
                claims,
                &branch.mutations,
            );
            if !rm_out.blocked {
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
                (false, false)
            } else if rm_out.diplomatic_pacts > 0 && !pact_fallback_disabled {
                if let Some(pf_flags) = pact_fallback_obj
                    .and_then(|pf| pf.get("set_world_flags"))
                    .and_then(Value::as_array)
                {
                    for wf in pf_flags.iter().filter_map(Value::as_str) {
                        db.event_store.set_flag(sim_data::EventFlagRecord {
                            id: format!("flag:world|{wf}"),
                            kind: "flag".to_owned(),
                            scope_id: "world".to_owned(),
                            name: wf.to_owned(),
                            value: Value::Bool(true),
                            expires_season: Some(-1),
                            ..sim_data::EventFlagRecord::default()
                        });
                    }
                }
                (true, true)
            } else {
                fired.insert(def.id.clone(), format!("{base_label}:marriage_blocked"));
                res.fired.push(def.id.clone());
                dirty = true;
                continue;
            }
        };

        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let (pf_en, pf_vi, pf_body_en, pf_body_vi) = if pact_fallback_only {
                if let Some(pf) = pact_fallback_obj {
                    (
                        pf.get("headline_en")
                            .and_then(Value::as_str)
                            .unwrap_or("Diplomatic Alliance Pact Signed Without Dynastic Wedding"),
                        pf.get("headline_vi")
                            .and_then(Value::as_str)
                            .unwrap_or("Minh Ước Ngoại Giao Thay Cho Hôn Lễ"),
                        pf.get("text_en").and_then(Value::as_str).unwrap_or(
                            "The two sects concluded a formal diplomatic pact and truce directly after the proposed dynastic marriage could not proceed.",
                        ),
                        pf.get("text_vi").and_then(Value::as_str).unwrap_or(
                            "Hai tông môn ký kết minh ước đình chiến và hòa hảo trực tiếp sau khi hôn ước dự định không thể cử hành.",
                        ),
                    )
                } else {
                    (
                        "Diplomatic Alliance Pact Signed Without Dynastic Wedding",
                        "Minh Ước Ngoại Giao Thay Cho Hôn Lễ",
                        "The two sects concluded a formal diplomatic pact and truce directly after the proposed dynastic marriage could not proceed.",
                        "Hai tông môn ký kết minh ước đình chiến và hòa hảo trực tiếp sau khi hôn ước dự định không thể cử hành.",
                    )
                }
            } else {
                ("", "", "", "")
            };
            let sub_legacy = |raw: &str| {
                if !is_legacy {
                    return raw.to_owned();
                }
                raw.replace("{fallback_actor}", &fb_actor_name)
                    .replace("{original_actor}", &orig_actor_name)
            };
            let head_en_raw = if !pf_en.is_empty() {
                pf_en
            } else if is_legacy && !def.legacy_title_en.is_empty() {
                &def.legacy_title_en
            } else {
                &branch.text_en
            };
            let head_vi_raw = if !pf_vi.is_empty() {
                pf_vi
            } else if is_legacy && !def.legacy_title_vi.is_empty() {
                &def.legacy_title_vi
            } else {
                &branch.text_vi
            };
            let head_en = sub_legacy(head_en_raw);
            let head_vi = sub_legacy(head_vi_raw);
            let text = if !head_en.is_empty() {
                head_en.clone()
            } else if !branch.text.is_empty() {
                sub_legacy(&branch.text)
            } else if !head_vi.is_empty() {
                head_vi.clone()
            } else {
                format!("scripted:{}:{}", def.id, branch.branch_id)
            };
            let mut text_params = OrdMap::new();
            if !head_vi.is_empty() {
                text_params.insert("vi".to_owned(), Value::String(head_vi.clone()));
            }
            if !head_en.is_empty() {
                text_params.insert("en".to_owned(), Value::String(head_en.clone()));
            }
            let body_vi_raw = if !pf_body_vi.is_empty() {
                pf_body_vi
            } else if is_legacy && !def.legacy_summary_vi.is_empty() {
                &def.legacy_summary_vi
            } else {
                &branch.chronicle_vi
            };
            let body_en_raw = if !pf_body_en.is_empty() {
                pf_body_en
            } else if is_legacy && !def.legacy_summary_en.is_empty() {
                &def.legacy_summary_en
            } else {
                &branch.chronicle_en
            };
            let body_vi = sub_legacy(body_vi_raw);
            let body_en = sub_legacy(body_en_raw);
            if !body_vi.is_empty() {
                text_params.insert("body_vi".to_owned(), Value::String(body_vi.clone()));
            }
            if !body_en.is_empty() {
                text_params.insert("body_en".to_owned(), Value::String(body_en.clone()));
            }
            // Port v1 `_person_named_in_chronicle` (`RC4A-P2-15` / `scripted_world_events.gd:1934-2019`):
            // attach actors ONLY when named in chronicle prose, plus authored sect IDs and place.
            let prose_en = if !body_en.is_empty() {
                body_en.as_str()
            } else if !head_en.is_empty() {
                head_en.as_str()
            } else {
                text.as_str()
            };
            let prose_vi = if !body_vi.is_empty() {
                body_vi.as_str()
            } else {
                head_vi.as_str()
            };
            let mut people_vals: Vec<Value> = Vec::new();
            let mut entity_ids: Vec<String> = Vec::new();
            let mut push_ref = |s: String| {
                if !s.is_empty() && !entity_ids.iter().any(|x| x == &s) {
                    people_vals.push(Value::String(s.clone()));
                    entity_ids.push(s);
                }
            };
            if !pact_fallback_only {
                for ck in &branch.chronicle_people {
                    if let Some(pid) = actor_map
                        .get(ck)
                        .copied()
                        .or_else(|| mutations::find_person_by_key(db, ck))
                        && person_named_in_chronicle(db, pid, prose_en, prose_vi)
                    {
                        push_ref(pid.to_string());
                    }
                }
                for &pid in &actors {
                    if person_named_in_chronicle(db, pid, prose_en, prose_vi) {
                        push_ref(pid.to_string());
                    }
                }
            }
            for sk in &branch.chronicle_sects {
                if let Some(sid) = mutations::find_sect_by_key(db, sk) {
                    push_ref(sid.to_string());
                }
            }
            if !def.sect.is_empty()
                && let Some(sid) = mutations::find_sect_by_key(db, &def.sect)
            {
                push_ref(sid.to_string());
            }
            let mut places_vals: Vec<Value> = Vec::new();
            if let Some(pl_val) = branch.chronicle_place.as_ref() {
                let pl_id = pl_val
                    .as_i64()
                    .and_then(|cid| world_ops::resolve_place_by_cid(db, cid))
                    .or_else(|| {
                        pl_val
                            .as_str()
                            .and_then(crate::data_cache::parse_place_id_any)
                            .and_then(|id| db.places.get(id))
                            .map(|p| p.id.clone())
                    });
                if let Some(pl) = pl_id {
                    places_vals.push(Value::String(pl));
                }
            }
            if places_vals.is_empty()
                && !pact_fallback_only
                && let Some(loc) = actors
                    .first()
                    .and_then(|&pid| db.people.get(pid))
                    .and_then(|p| p.location_id.clone())
                    .filter(|s| !s.is_empty())
            {
                places_vals.push(Value::String(loc));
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
                    places: places_vals,
                    data: Some(json!({
                        "scripted_id": def.id,
                        "branch_id": if pact_fallback_only { format!("{base_label}:pact_only") } else { branch.branch_id.clone() },
                        "marriage_blocked": marriage_blocked,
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

        // Mirror v1 `scripted_world_events.gd:187-210` (`RC4A-P3-08`): default `claim_span = 0`;
        // skip claiming when `claim_span <= 0 && w_npc_arcs.is_none()`, else claim through
        // `abs_season + claim_span`.
        let claim_span = branch
            .mutations
            .get("claim_seasons")
            .or_else(|| branch.mutations.get("claim_span"))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .max(0);
        if claim_span > 0 || db.world.w_npc_arcs.is_some() {
            let claim_until = ctx.abs_season + claim_span;
            persist_scripted_claims(db, claims, &actors, &claim_ref, claim_until, ctx.abs_season);
        }
        let mut branch_label = if pact_fallback_only {
            format!("{base_label}:pact_only")
        } else {
            base_label
        };
        if is_legacy {
            branch_label.push_str(":legacy");
        }
        fired.insert(def.id.clone(), branch_label);
        res.fired.push(def.id.clone());
        dirty = true;
    }

    if dirty {
        write_fired_map(db, &fired);
    }
    res
}

fn person_named_in_chronicle(
    db: &WorldDb,
    pid: sim_core::PersonId,
    text_en: &str,
    text_vi: &str,
) -> bool {
    let Some(p) = db.people.get(pid) else {
        return false;
    };
    let pname = p.name.trim();
    if pname.len() < 2 {
        return false;
    }
    let name_en = p
        .extras
        .get("name_en")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| s.len() >= 2);
    let has_in = |txt: &str| {
        txt.is_empty() || txt.contains(pname) || name_en.is_some_and(|ne| txt.contains(ne))
    };
    has_in(text_en) && has_in(text_vi)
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
    let state = db
        .world
        .w_scripted_events
        .as_ref()
        .or_else(|| db.world.extras.get(&WORLD_STATE_KEY.to_owned()));
    let Some(state) = state else {
        return out;
    };
    let Some(obj) = state.get("fired").and_then(Value::as_object) else {
        return out;
    };
    for (k, v) in obj {
        if let Some(s) = v.as_str() {
            out.insert(k.clone(), s.to_owned());
        } else if v.as_bool() == Some(true) {
            out.insert(k.clone(), "fired".to_owned());
        }
    }
    out
}

fn write_fired_map(db: &mut WorldDb, fired: &OrdMap<String, String>) {
    let mut obj = serde_json::Map::new();
    for (k, v) in fired.iter() {
        obj.insert(k.clone(), Value::String(v.clone()));
    }
    let mut rec = db
        .world
        .w_scripted_events
        .clone()
        .or_else(|| db.world.extras.get(&WORLD_STATE_KEY.to_owned()).cloned())
        .unwrap_or_default();
    rec.insert("id".to_owned(), Value::String(WORLD_STATE_KEY.to_owned()));
    rec.insert("fired".to_owned(), Value::Object(obj));
    db.world.w_scripted_events = Some(rec);
    db.world.extras.shift_remove(WORLD_STATE_KEY);
}

fn persist_scripted_claims(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    actors: &[sim_core::PersonId],
    claim_ref: &str,
    until_season: i64,
    abs_season: i64,
) {
    for &pid in actors {
        let _ = crate::events::validator::try_claim_actor_synced(
            db,
            claims,
            pid,
            CLAIM_OWNER,
            claim_ref,
            until_season,
            abs_season,
        );
    }
}
