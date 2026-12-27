//! Condition environments, Dao Companion eligibility, and turning templates into live events.

use serde_json::Value;
use sim_core::{OrdMap, PersonId};
use sim_data::{PersonRecord, PlaceRecord};
use sim_state::WorldDb;

use crate::data_cache::story_data;
use crate::events::conditions::{Condition, ConditionEnv, evaluate_condition, render_text};
use crate::events::stories::{
    EventChoice, EventTemplate, LiveEvent, StoryStage, StoryTemplate, template_offers_dao_lu,
};
use crate::story_facts::json_i64;

/// Marital statuses permanently barred from Dao Companion (`dao_lu`) oath offers.
const DAO_LU_MARITAL_BLOCKS: &[&str] = &["married", "vowed_widow", "vowed", "solitary"];

/// Returns `true` when both `root` and `other` remain eligible for a Dao Companion oath.
#[must_use]
pub fn is_dao_lu_eligible_for_template(root: &PersonRecord, other: &PersonRecord) -> bool {
    root.id != other.id && [root, other].iter().all(|r| may_take_dao_lu(r))
}

/// Returns `true` when `rec` alone is free to swear a Dao Companion oath.
/// `romance_open == Some(true)` is an opt-in override for celibate sects and `CLOSED_HIGH_RANKS`
/// (v1 `world_builder.gd:1708` sets `romance_open = false` on normal NPCs!).
#[must_use]
pub fn may_take_dao_lu(rec: &PersonRecord) -> bool {
    rec.alive
        && !rec.is_beast
        && rec.age >= 18.0
        && rec.spouse_id.as_deref().is_none_or(str::is_empty)
        && !rec.marital_status.as_deref().is_some_and(|ms| {
            DAO_LU_MARITAL_BLOCKS
                .iter()
                .any(|b| b.eq_ignore_ascii_case(ms.trim()))
        })
        && !crate::story_facts::person_has_any_trait(
            rec,
            &[
                "vowed",
                "vowed_widow",
                "solitary",
                "celibate_strict",
                "celibate_elders",
            ],
        )
}

/// Full DB-backed `dao_lu` check enforcing age 18+, celibate sect policies / `CLOSED_HIGH_RANKS`
/// (unless `romance_open == Some(true)`), living `dao_lu` ties, pending `w_tie_queue` pins,
/// `past_spouses`, kin, `su_do`, `ket_nghia`, feuds, and enmity.
#[must_use]
pub fn can_pair_dao_lu_db(db: &WorldDb, root: &PersonRecord, other: &PersonRecord) -> bool {
    can_pair_dao_lu_ex(db, root, other, false)
}

/// Returns `true` when `p` is blocked from taking a Dao Companion by rank (`CLOSED_HIGH_RANKS`,
/// NPC-only) or sect celibacy vows (`RC16-4A-P2-10` / `interaction_rules.gd:790,899`).
#[must_use]
pub(crate) fn is_root_dao_lu_rank_or_vow_blocked(db: &WorldDb, p: &PersonRecord) -> bool {
    if p.is_player {
        p.romance_open != Some(true) && crate::cast_life::marriages::is_celibate_blocked(db, p)
    } else {
        crate::cast_life::marriages::is_high_rank_or_celibate_blocked(db, p)
    }
}

/// Extended `dao_lu` check matching v1 `interaction_rules.gd:960-1015`.
/// When `allow_already_spouses` is `true` (story stages), an existing identical living spouse pair
/// passes idempotently. When `require_attainable` is checked by callers (non-story events),
/// realm parity and `sect_restricted` (`+10` attitude) apply.
#[must_use]
pub fn can_pair_dao_lu_ex(
    db: &WorldDb,
    root: &PersonRecord,
    other: &PersonRecord,
    allow_already_spouses: bool,
) -> bool {
    can_pair_dao_lu_with_vow(db, root, other, allow_already_spouses, false)
}

/// Variant of [`can_pair_dao_lu_ex`] supporting authored `allow_vow_break` overrides on
/// vow/celibacy guards while keeping all liveness, single-status, kin, `su_do`, mourning, and
/// hostility invariants strictly enforced (`RC16-4A-P0-01`).
#[must_use]
pub(crate) fn can_pair_dao_lu_with_vow(
    db: &WorldDb,
    root: &PersonRecord,
    other: &PersonRecord,
    allow_already_spouses: bool,
    allow_vow_break: bool,
) -> bool {
    let (Ok(a), Ok(b)) = (root.id.parse::<PersonId>(), other.id.parse::<PersonId>()) else {
        return false;
    };
    if a == b || !root.alive || !other.alive || root.is_beast || other.is_beast {
        return false;
    }
    let tie = db.tie_by_pair(a, b).and_then(|tid| db.ties.get(tid));
    let pin_has = |k: &str| {
        tie.and_then(|t| t.pin.as_ref())
            .and_then(Value::as_object)
            .is_some_and(|pin| {
                pin.get(k)
                    .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
            })
    };
    let a_children = crate::cast_life::marriages::children_of(db, a);
    let b_children = crate::cast_life::marriages::children_of(db, b);
    let is_kin = sim_rules::interaction_rules::shares_kin_relation(
        &root.id,
        root,
        &other.id,
        other,
        pin_has("kin"),
        &a_children,
        &b_children,
    );
    let a_master = crate::cast_life::marriages::master_id_str(db, a);
    let b_master = crate::cast_life::marriages::master_id_str(db, b);
    let is_sd = sim_rules::interaction_rules::shares_su_do_relation(
        &root.id,
        root,
        &other.id,
        other,
        pin_has("su_do"),
        a_master,
        b_master,
    );
    if is_kin || is_sd {
        return false;
    }
    let abs_now = crate::story_facts::abs_season_of_db(db);
    if crate::story_facts::is_in_mourning(root, abs_now)
        || crate::story_facts::is_in_mourning(other, abs_now)
    {
        return false;
    }
    let already_spouses = (pin_has("dao_lu")
        || (root.spouse_id.as_deref() == Some(other.id.as_str())
            && other.spouse_id.as_deref() == Some(root.id.as_str())))
        && root.age >= 18.0
        && other.age >= 18.0;
    if already_spouses && allow_already_spouses {
        return true;
    }
    if allow_vow_break {
        for r in [root, other] {
            if !r.alive
                || r.is_beast
                || r.age < 18.0
                || r.spouse_id.as_deref().is_some_and(|s| !s.is_empty())
                || r.marital_status
                    .as_deref()
                    .is_some_and(|ms| ms.trim().eq_ignore_ascii_case("married"))
            {
                return false;
            }
        }
    } else if !is_dao_lu_eligible_for_template(root, other) {
        return false;
    }
    let cached = crate::data_cache::story_data();
    // Apply elderly-visage and CLOSED_HIGH_RANKS guards strictly to non-player participants
    // (player still obeys sect celibacy vows; `RC4A-P1-08` / `interaction_rules.gd:790,899`).
    if (!root.is_player && crate::story_facts::is_elderly_visage(&cached.facts, root))
        || (!other.is_player && crate::story_facts::is_elderly_visage(&cached.facts, other))
    {
        return false;
    }
    if (!allow_vow_break
        && (is_root_dao_lu_rank_or_vow_blocked(db, root)
            || is_root_dao_lu_rank_or_vow_blocked(db, other)))
        || crate::cast_life::marriages::has_living_dao_lu_tie(db, a)
        || crate::cast_life::marriages::has_living_dao_lu_tie(db, b)
        || crate::cast_life::marriages::has_pending_dao_lu_or_ket_nghia(db, a, b)
    {
        return false;
    }
    if crate::data_cache::has_past_tie_with(root, &other.id)
        || crate::data_cache::has_past_tie_with(other, &root.id)
    {
        return false;
    }
    if pin_has("ket_nghia") || pin_has("dao_lu") {
        return false;
    }
    if let Some(t) = tie {
        if t.feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|f| !f.is_empty())
        {
            return false;
        }
        let ties_cfg = sim_world::ties::ties_ops::TiesConfig::default();
        if t.soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str)
            == Some("enmity")
            && sim_world::ties::ties_ops::soft_level(&ties_cfg, t, abs_now) > 0
        {
            return false;
        }
    }
    true
}

/// Checks non-story `OfferDaoLu` attainable gates (`realm_parity`, base `attitude >= 60`,
/// and `sect_restricted` `+10` attitude bonus; `RC4A-P1-08` / `interaction_rules.gd:924`).
#[must_use]
pub fn dao_lu_attainable_ok(db: &WorldDb, root: &PersonRecord, other: &PersonRecord) -> bool {
    let romance_open = other.romance_open.unwrap_or(false);
    if (other.realm_index >= 2 || other.age >= 150.0)
        && (root.realm_index - other.realm_index).abs() > 1
        && !(romance_open && root.realm_index >= 2 && other.realm_index >= 2)
    {
        return false;
    }
    let sect_policy = |p: &PersonRecord| {
        p.parsed_sect_id()
            .and_then(|sid| db.sects.get(sid))
            .and_then(|s| s.marriage_policy.as_ref().and_then(Value::as_str))
            .unwrap_or("open")
            .trim()
            .to_ascii_lowercase()
    };
    let restricted_bonus =
        if sect_policy(root) == "sect_restricted" || sect_policy(other) == "sect_restricted" {
            crate::data_cache::get_cached_story_data()
                .and_then(|c| {
                    c.npc_interactions
                        .knobs
                        .get("sect_restricted_dao_lu_attitude_bonus")
                        .and_then(sim_data::DataVal::as_i64)
                })
                .unwrap_or(10)
        } else {
            0
        };
    let att = crate::events::conditions_custom::attitude_of(other);
    att >= 60 + restricted_bonus
}

/// Looks a person up by their string ID (`"p12"`).
#[must_use]
pub fn person_by_str<'a>(db: &'a WorldDb, id: &str) -> Option<&'a PersonRecord> {
    id.parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
}

/// Looks a place up by canonical `"l<N>"` or legacy `"pl<N>"` ID.
#[must_use]
pub fn place_by_str<'a>(db: &'a WorldDb, id: &str) -> Option<&'a PlaceRecord> {
    crate::data_cache::parse_place_id_any(id).and_then(|pl| db.places.get(pl))
}

/// Builds a [`ConditionEnv`] referencing `root_id`, optional `other_id`, and `story_instance_id`.
#[must_use]
pub fn build_env<'a>(
    db: &'a WorldDb,
    root_id: &str,
    other_id: &str,
    story_instance_id: Option<&str>,
    year: i32,
    season: u32,
    abs_season: i64,
) -> ConditionEnv<'a> {
    let root_pid = root_id.parse::<PersonId>().ok();
    let root = root_pid.and_then(|id| db.people.get(id));
    let other = person_by_str(db, other_id);
    let edge = crate::events::gates::edge_state(db, root);
    ConditionEnv {
        root_id: root_id.to_owned(),
        root,
        other_id: (!other_id.is_empty()).then(|| other_id.to_owned()),
        other,
        story_instance_id: story_instance_id.map(str::to_owned),
        root_stones: root_pid.map_or(0.0, |id| db.ledger.person_balance(id)),
        year,
        season,
        abs_season,
        attitude: other
            .map(crate::events::conditions_custom::attitude_of)
            .unwrap_or(0),
        vars: OrdMap::new(),
        place_id: root.and_then(|p| p.location_id.clone()).unwrap_or_default(),
        npc: None,
        edge: edge.on,
        co_duyen_left: edge.co_duyen_left,
        data: Some(story_data()),
    }
}

/// Returns `true` when both `root_id` and `other_id` satisfy Dao Companion eligibility.
#[must_use]
pub fn can_pair_dao_lu(db: &WorldDb, root_id: &str, other_id: &str) -> bool {
    match (person_by_str(db, root_id), person_by_str(db, other_id)) {
        (Some(r), Some(o)) => can_pair_dao_lu_db(db, r, o),
        _ => false,
    }
}

/// Finds a stage inside `st_def` by stage ID.
#[must_use]
pub fn find_stage<'a>(st_def: &'a StoryTemplate, stage_id: &str) -> Option<&'a StoryStage> {
    st_def.stages.iter().find(|s| s.id == stage_id)
}

/// Inputs for [`materialize_event_with_vars`].
pub(crate) struct MaterializeReq<'a> {
    pub(crate) root_id: &'a str,
    pub(crate) npc_id: &'a str,
    pub(crate) story_instance_id: &'a str,
    pub(crate) source: &'a str,
    pub(crate) story_stage: &'a str,
}

/// Materializes an [`EventTemplate`] into a [`LiveEvent`] with rendered substitution strings.
#[must_use]
pub fn materialize_event(
    db: &WorldDb,
    tpl: &EventTemplate,
    root_id: &str,
    npc_id: &str,
    story_instance_id: &str,
    source: &str,
    story_stage: &str,
) -> LiveEvent {
    materialize_event_with_vars(
        db,
        tpl,
        &MaterializeReq {
            root_id,
            npc_id,
            story_instance_id,
            source,
            story_stage,
        },
        None,
    )
}

/// Variant of [`materialize_event`] accepting in-memory initial story variables (used by
/// dry-run stage-0 preflight before `start_story` seeds `var:*` flags; `RC15-4A-P3-03`).
#[must_use]
pub(crate) fn materialize_event_with_vars(
    db: &WorldDb,
    tpl: &EventTemplate,
    req: &MaterializeReq<'_>,
    extra_vars: Option<&OrdMap<String, i64>>,
) -> LiveEvent {
    let MaterializeReq {
        root_id,
        npc_id,
        story_instance_id,
        source,
        story_stage,
    } = *req;
    let root = person_by_str(db, root_id);
    let place_id = root.and_then(|p| p.location_id.clone()).unwrap_or_default();
    let sect_id = root.and_then(|p| p.sect_id.clone()).unwrap_or_default();
    let (need_npc_history, need_other_history) = template_history_flags(tpl);
    let subs = build_subs(
        db,
        root,
        npc_id,
        story_instance_id,
        &place_id,
        (need_npc_history, need_other_history),
    );
    let story_anchor_id = (!story_instance_id.is_empty())
        .then(|| db.event_store.stories.get(story_instance_id))
        .flatten()
        .and_then(|s| s.scopes.get("other"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let other_for_env = if !story_anchor_id.is_empty() {
        story_anchor_id.as_str()
    } else {
        npc_id
    };
    let abs_season = crate::story_facts::abs_season_of_db(db);
    let year = abs_season.div_euclid(crate::story_facts::SEASONS_PER_YEAR);
    let season = abs_season.rem_euclid(crate::story_facts::SEASONS_PER_YEAR);
    let mut env = build_env(
        db,
        root_id,
        other_for_env,
        (!story_instance_id.is_empty()).then_some(story_instance_id),
        year as i32,
        season.max(0) as u32,
        abs_season,
    );
    env.npc = person_by_str(db, npc_id);
    if let Some(vars) = extra_vars {
        for (k, &v) in vars.iter() {
            env.vars.insert(k.clone(), v);
        }
    }
    let root_realm = root.map_or(0, |p| p.realm_index);
    let mut choices = Vec::with_capacity(tpl.choices.len());
    for (idx, mut ch) in tpl.choices.iter().cloned().enumerate() {
        if ch.id.is_empty() {
            ch.id = format!("choice_{idx}");
        }
        ch.label = render_text(&ch.label, &subs);
        if !matches!(ch.show_conditions, Condition::Always)
            && !evaluate_condition(&ch.show_conditions, &env, db)
        {
            if !ch.visible_when_locked || source == "npc" {
                continue;
            }
            ch.locked = true;
        }
        // Compute upfront stone cost for negative `budget_frac` in `always` effects using
        // `linh_thach_loss_max` (v1 cap is 0.5x `linh_thach_max`) and deterministic `[lo, hi]` roll.
        if ch.stone_cost <= 0.0 {
            let mut cost_idx = None;
            for (ei, eff) in ch.always.iter().enumerate() {
                if let crate::events::stories::EventEffect::Custom {
                    effect_type,
                    payload,
                } = eff
                    && effect_type == "linh_thach_budget"
                {
                    let lo = payload.get("lo").and_then(Value::as_f64).unwrap_or(0.0);
                    let hi = payload.get("hi").and_then(Value::as_f64).unwrap_or(lo);
                    // Only hoist strictly negative ranges into upfront `stone_cost`; mixed-sign
                    // and zero-spanning ranges must resolve dynamically in `effects_apply`.
                    if lo < 0.0 && hi <= 0.0 {
                        let abs_lo = (-hi).max(0.0);
                        let abs_hi = (-lo).max(abs_lo);
                        let roll = f64::from(
                            sim_core::GodotPcg32::keyed_str(&format!(
                                "ev_cost:{tpl_id}:{root_id}:{abs_season}:{idx}",
                                tpl_id = tpl.id,
                            ))
                            .randf(),
                        );
                        let frac = abs_lo + roll * (abs_hi - abs_lo);
                        let lt_max = crate::data_cache::realm_budget_value(
                            &story_data().events_budgets,
                            root_realm,
                            "linh_thach_max",
                        );
                        let loss_cap = crate::data_cache::realm_budget_value(
                            &story_data().events_budgets,
                            root_realm,
                            "linh_thach_loss_max",
                        );
                        let c_kv =
                            crate::story_facts::fortune_ceiling_mult(&story_data().facts, root);
                        let scaled = (lt_max * c_kv * frac).round();
                        ch.stone_cost = if frac > 0.0 {
                            scaled.clamp(1.0, loss_cap.max(1.0))
                        } else {
                            0.0
                        };
                        ch.stone_cost_source = payload
                            .get("source")
                            .and_then(Value::as_str)
                            .unwrap_or("event_cost")
                            .to_owned();
                        ch.stone_cost_sect = payload
                            .get("sect")
                            .and_then(Value::as_str)
                            .unwrap_or("")
                            .to_owned();
                        cost_idx = Some(ei);
                        break;
                    }
                }
            }
            if let Some(ci) = cost_idx {
                ch.always.remove(ci);
            }
        }
        choices.push(ch);
    }
    // Never softlock player modals when visible choices are all locked or exceed stones (`P0-2`).
    // Off-screen NPCs (`source == "npc"`) skip all-locked events cleanly in `pulse_hooks`/`validator`
    // instead of synthesizing a modal `free_exit` (v1 `event_validator.gd:113-132`).
    let unlocked_any = choices.iter().any(|c| !c.locked);
    if !choices.is_empty()
        && ((source != "npc" && !unlocked_any)
            || (unlocked_any
                && choices
                    .iter()
                    .filter(|c| !c.locked)
                    .all(|c| c.stone_cost > env.root_stones + 1e-9)))
    {
        let (exit_label, exit_text) = {
            let eb = &story_data().events_budgets;
            let fe = eb.config.get("free_exit_choice");
            (
                fe.and_then(|v| v.get("label"))
                    .and_then(sim_data::DataVal::as_str)
                    .unwrap_or("Lặng lẽ rời đi")
                    .to_owned(),
                fe.and_then(|v| v.get("text"))
                    .and_then(sim_data::DataVal::as_str)
                    .unwrap_or("Ngươi không có gì để đổi, đành quay lưng rời đi.")
                    .to_owned(),
            )
        };
        choices.push(EventChoice {
            id: format!("choice_{}", choices.len()),
            label: exit_label,
            orig_idx: tpl.choices.len(),
            tags: vec![crate::events::l10n_overlay::FREE_EXIT_TAG.to_owned()],
            on_success: crate::events::stories::ChoiceOutcome {
                text: exit_text,
                effects: Vec::new(),
            },
            ..EventChoice::default()
        });
    }
    LiveEvent {
        template_id: tpl.id.clone(),
        source: source.to_owned(),
        source_domain: tpl.source_domain.clone(),
        root_id: root_id.to_owned(),
        npc_id: npc_id.to_owned(),
        story_anchor_id,
        place_id,
        sect_id,
        story_instance_id: story_instance_id.to_owned(),
        chain_id: (!story_instance_id.is_empty())
            .then(|| {
                db.event_store
                    .stories
                    .get(story_instance_id)
                    .map(|s| s.chain_id.clone())
            })
            .flatten()
            .unwrap_or_default(),
        story_id: tpl.story_id.clone(),
        story_stage: story_stage.to_owned(),
        title: render_text(&tpl.title, &subs),
        text: render_text(&tpl.text, &subs),
        log: render_text(&tpl.log, &subs),
        hook: if source == "hook" {
            story_stage.to_owned()
        } else {
            String::new()
        },
        offers_dao_lu: template_offers_dao_lu(tpl),
        subs,
        situation: tpl.gates.situation.clone(),
        newsworthy: tpl.gates.newsworthy,
        mercy_choice: tpl.gates.mercy_choice,
        choices,
    }
}

fn template_history_flags(tpl: &EventTemplate) -> (bool, bool) {
    let mut need_npc = false;
    let mut need_other = false;
    let mut scan = |s: &str| {
        if !need_npc && s.contains("{npc_history}") {
            need_npc = true;
        }
        if !need_other && s.contains("{other_history}") {
            need_other = true;
        }
    };
    scan(&tpl.title);
    scan(&tpl.text);
    scan(&tpl.log);
    for ch in &tpl.choices {
        scan(&ch.label);
        scan(&ch.on_success.text);
        scan(&ch.on_failure.text);
        scan(&ch.success_empty_text);
        scan(&ch.failure_empty_text);
    }
    (need_npc, need_other)
}

/// Every placeholder authored event prose may use (v1 `EventTemplateSource._build_subs`).
fn build_subs(
    db: &WorldDb,
    root: Option<&PersonRecord>,
    npc_id: &str,
    story_instance_id: &str,
    place_id: &str,
    need_history: (bool, bool),
) -> OrdMap<String, String> {
    let data = story_data();
    let npc = person_by_str(db, npc_id);
    let story = db.event_store.stories.get(story_instance_id);
    // `{other}` is the story's anchor even when a stage binds a different `{npc}`.
    let anchor = story
        .and_then(|s| s.scopes.get("other"))
        .and_then(Value::as_str)
        .and_then(|id| person_by_str(db, id));
    let other = anchor.or(npc);
    let name = |p: Option<&PersonRecord>| p.map_or_else(String::new, |r| r.name.clone());
    let realm = |p: Option<&PersonRecord>| {
        p.map_or_else(String::new, |r| data.facts.realm_name(r.realm_index))
    };
    let place = place_by_str(db, place_id);
    let region = place
        .and_then(|p| p.region_id.as_deref())
        .and_then(|rid| db.regions.iter().find(|(_, r)| r.id == rid))
        .map_or_else(String::new, |(_, r)| r.name.clone());
    let sect = root
        .and_then(PersonRecord::parsed_sect_id)
        .and_then(|sid| db.sects.get(sid))
        .map_or_else(String::new, |s| s.name.clone());
    let (npc_hist_vi, npc_hist_en, npc_hist_zh) = if need_history.0 {
        history_lines(db, npc, &data.l10n_overlays)
    } else {
        (String::new(), String::new(), String::new())
    };
    let (other_hist_vi, other_hist_en, other_hist_zh) = if need_history.1 {
        history_lines(db, other, &data.l10n_overlays)
    } else {
        (String::new(), String::new(), String::new())
    };
    let mut subs = OrdMap::new();
    for (key, val) in [
        ("root", name(root)),
        ("player", name(root)),
        ("npc", name(npc)),
        ("other", name(other)),
        ("place", place.map_or_else(String::new, |p| p.name.clone())),
        ("region", region),
        ("sect", sect),
        (
            "story_name",
            story.map_or_else(String::new, |s| s.name.clone()),
        ),
        ("root_realm", realm(root)),
        ("npc_realm", realm(npc)),
        ("other_realm", realm(other)),
        ("npc_history", npc_hist_vi),
        ("other_history", other_hist_vi),
    ] {
        subs.insert(key.to_owned(), val);
    }
    for (key, val) in [
        ("npc_history_en", npc_hist_en),
        ("npc_history_zh", npc_hist_zh),
        ("other_history_en", other_hist_en),
        ("other_history_zh", other_hist_zh),
    ] {
        if !val.is_empty() {
            subs.insert(key.to_owned(), val);
        }
    }
    if let Some(vars) = story.and_then(|s| s.variables.as_object()) {
        for (k, v) in vars {
            let live_val = db
                .event_store
                .get_flag(&format!("var:{story_instance_id}|{k}"))
                .and_then(|r| json_i64(&r.value))
                .or_else(|| v.get("init").and_then(json_i64))
                .or_else(|| json_i64(v));
            let shown = match live_val {
                Some(n) => n.to_string(),
                None => v.as_str().unwrap_or("0").to_owned(),
            };
            subs.insert(format!("var:{k}"), shown);
        }
    }
    subs
}

fn history_lines(
    db: &WorldDb,
    person: Option<&PersonRecord>,
    store: &sim_data::Tier2L10nStore,
) -> (String, String, String) {
    let Some(p) = person else {
        return (String::new(), String::new(), String::new());
    };
    let picked = db
        .events
        .iter()
        .filter(|(_, e)| {
            !crate::events::l10n_chronicle::is_hidden_chronicle(db, e)
                && (!e.text.trim().is_empty()
                    || e.text_params.is_some()
                    || e.data.as_ref().and_then(|d| d.get("l10n_id")).is_some())
                && e.people.iter().any(|x| x.as_str() == Some(p.id.as_str()))
        })
        .last();
    let Some((_, ev)) = picked else {
        return (
            "sống ẩn dật".to_owned(),
            "lived in seclusion".to_owned(),
            "隐居修行".to_owned(),
        );
    };
    let clean = |s: &str| s.trim().trim_end_matches(['.', '。']).to_owned();
    let base = clean(&ev.text);
    let vi = crate::events::l10n_chronicle::resolve_event_l10n_text(ev, store, "vi")
        .map(|s| clean(&s))
        .filter(|s| !s.is_empty())
        .unwrap_or(base);
    let en = crate::events::l10n_chronicle::resolve_event_l10n_text(ev, store, "en")
        .map(|s| clean(&s))
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| vi.clone());
    let zh = crate::events::l10n_chronicle::resolve_event_l10n_text(ev, store, "zh_CN")
        .map(|s| clean(&s))
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| en.clone());
    (vi, en, zh)
}

/// Counts player event slots already spent by `root_id` during `(year, season)`.
#[must_use]
pub fn count_season_events(db: &WorldDb, root_id: &str, year: i32, season: u32) -> usize {
    db.events
        .iter()
        .filter(|(_, ev)| {
            ev.year == i64::from(year)
                && ev.season == i64::from(season)
                && ev.event_type.as_deref() == Some("story")
                && ev.people.first().and_then(Value::as_str) == Some(root_id)
        })
        .count()
}
