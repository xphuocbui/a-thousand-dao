//! Stateful NPC interaction verbs and `S8_interaction` seasonal housekeeping.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, PersonId};
use sim_rules::interaction_rules::{shares_kin_relation, shares_su_do_relation};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::{memories::record_memory, ties::families::children_of};

use crate::cast_life::marriages::master_id_of;
use crate::data_cache::enqueue_story_tie_op;
use crate::interaction::dialogue_voice::{
    DialogueLine, npc_attitude_band, select_greeting_line_ex,
};

/// Default cooldown in seasons for calling a sworn sibling's aid (`ties.gd:1691`, `RC15-4B-P1-03`).
const SWORN_HELP_COOLDOWN_SEASONS: i64 = 4;

/// Player/actor interaction verb dispatched via `Command::InteractNpc`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "verb", rename_all = "snake_case")]
pub enum InteractionVerb {
    /// Greet the target NPC.
    Greet,
    /// Converse to build rapport.
    Chat,
    /// Gift spirit stones strictly through `MoneyLedger`.
    GiftStones { amount: f64 },
    /// Ask local rumors or news.
    AskNews,
    /// Propose a sworn-sibling oath (`ket_nghia`).
    ProposeSwornBond,
    /// Request a friendly spar marker (non-lethal).
    RequestSpar,
    /// Check kin/su-do relation status.
    InspectRelation,
    /// Any of the `36` authored verbs in `npc_interactions.json` (incl. `dao_lu`).
    Named {
        verb_id: String,
        #[serde(default)]
        param: Option<String>,
    },
}

/// Outcome returned by [`interact_npc`], [`co_reside_dao_lu`], or [`call_sworn_sibling_help`].
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct InteractionOutcome {
    /// True when the interaction executed cleanly.
    pub ok: bool,
    /// Refusal code when `ok == false`.
    pub reason: String,
    /// Resulting attitude value.
    pub new_attitude: i64,
    /// Attitude delta applied.
    pub attitude_delta: i64,
    /// Spirit stones transferred via `MoneyLedger`.
    pub stones_moved: f64,
    /// Optional dialogue response key.
    pub line: Option<DialogueLine>,
    /// Emitted chronicle event ID, if any.
    pub event_id: Option<String>,
}

/// Result summary for `S8_interaction`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8InteractionResult {
    /// Number of expired visit records pruned.
    pub expired_visits: usize,
    /// Number of open/overdue loans written off because the debtor or lender died.
    pub loans_written_off: usize,
    /// Chronicle events logged during housekeeping.
    pub event_ids: Vec<EventId>,
}

pub use crate::interaction::season_tick::tick_s8_interaction;

/// Executes an [`InteractionVerb`] between `actor_id` and `npc_id`, deriving locale from
/// `db.world.extras["w_locale"]` (falling back to `"en"`). Prefer [`interact_npc_with_locale`]
/// when the caller holds an active session locale (`RC504-P3-13`).
pub fn interact_npc(
    db: &mut WorldDb,
    actor_id: PersonId,
    npc_id: PersonId,
    verb: &InteractionVerb,
    year: i32,
    season: u32,
    abs_season: i64,
) -> InteractionOutcome {
    let active_locale = db
        .world
        .extras
        .get("w_locale")
        .and_then(|m| m.get("code"))
        .and_then(Value::as_str)
        .unwrap_or("en")
        .to_owned();
    interact_npc_with_locale(
        db,
        actor_id,
        npc_id,
        verb,
        &crate::interaction::verbs::InteractMeta {
            param: None,
            year,
            season,
            abs_season,
            locale: &active_locale,
        },
    )
}

/// Locale-explicit variant of [`interact_npc`] (`RC504-P3-13`).
pub fn interact_npc_with_locale(
    db: &mut WorldDb,
    actor_id: PersonId,
    npc_id: PersonId,
    verb: &InteractionVerb,
    meta: &crate::interaction::verbs::InteractMeta<'_>,
) -> InteractionOutcome {
    let year = meta.year;
    let season = meta.season;
    let abs_season = meta.abs_season;
    let locale = meta.locale;
    if actor_id == npc_id {
        return refuse("self_interaction");
    }
    let (Some(actor), Some(npc)) = (db.people.get(actor_id), db.people.get(npc_id)) else {
        return refuse("person_not_found");
    };
    if !actor.alive || !npc.alive {
        return refuse("actor_dead");
    }
    if actor.is_beast || npc.is_beast {
        return refuse("target_is_beast");
    }
    let a_loc = actor.location_id.as_deref().unwrap_or("");
    let n_loc = npc.location_id.as_deref().unwrap_or("");
    // Reject empty `location_id` interactions (`RC6-04-P2-22`).
    if a_loc.is_empty() || n_loc.is_empty() || a_loc != n_loc {
        return refuse("not_same_place");
    }
    let actor_realm = actor.realm_index;
    let actor_name = actor.name.clone();
    let cur_att = read_attitude(npc.attitude.as_ref());
    let npc_str = npc_id.to_string();
    let actor_str = actor_id.to_string();

    let active_locale = if locale.is_empty() { "en" } else { locale };
    // Route typed `InteractionVerb` variants through `exec_verb_from_data` when `npc_interactions` is cached (`RC6-04-P2-22`).
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && !cached.npc_interactions.verbs.is_empty()
    {
        let mapped: Option<(String, Option<String>)> = match verb {
            InteractionVerb::Named { verb_id, param } => Some((verb_id.clone(), param.clone())),
            InteractionVerb::Greet => Some(("greet".to_owned(), None)),
            InteractionVerb::Chat => Some(("chat".to_owned(), None)),
            InteractionVerb::GiftStones { amount } => {
                if !amount.is_finite() || *amount <= 0.0 {
                    return refuse("invalid_amount");
                }
                Some(("gift".to_owned(), Some(amount.to_string())))
            }
            InteractionVerb::AskNews => Some(("news".to_owned(), None)),
            InteractionVerb::ProposeSwornBond => Some(("brotherhood".to_owned(), None)),
            InteractionVerb::RequestSpar => Some(("spar".to_owned(), None)),
            InteractionVerb::InspectRelation => Some(("about".to_owned(), None)),
        };
        if let Some((vid, vparam)) = mapped {
            return crate::interaction::verbs::exec_verb_from_data(
                &mut crate::interaction::verbs::VerbExecReq {
                    db,
                    interactions: &cached.npc_interactions,
                    dialogue: &cached.npc_dialogue_lines,
                    actor_id,
                    npc_id,
                    verb_id: &vid,
                    param: vparam.as_deref().or(meta.param),
                    year,
                    season,
                    abs_season,
                    locale: active_locale,
                },
            );
        }
    }
    let (delta, moved, line, tie_op) = match verb {
        InteractionVerb::Named { verb_id, param } => {
            if let Some(cached) = crate::data_cache::get_cached_story_data()
                && !cached.npc_interactions.verbs.is_empty()
            {
                return crate::interaction::verbs::exec_verb_from_data(
                    &mut crate::interaction::verbs::VerbExecReq {
                        db,
                        interactions: &cached.npc_interactions,
                        dialogue: &cached.npc_dialogue_lines,
                        actor_id,
                        npc_id,
                        verb_id,
                        param: param.as_deref(),
                        year,
                        season,
                        abs_season,
                        locale: active_locale,
                    },
                );
            }
            return refuse("interactions_unavailable");
        }
        InteractionVerb::Greet => {
            let dl = select_greeting_line_ex(
                db,
                &npc_str,
                npc,
                &actor_name,
                actor_realm,
                cur_att,
                active_locale,
            );
            (2, 0.0, Some(dl), None)
        }
        InteractionVerb::Chat => {
            let bonus = if npc.last_talk_season == Some(abs_season) {
                0
            } else {
                4
            };
            let dl = select_greeting_line_ex(
                db,
                &npc_str,
                npc,
                &actor_name,
                actor_realm,
                cur_att + bonus,
                active_locale,
            );
            (bonus, 0.0, Some(dl), None)
        }
        InteractionVerb::GiftStones { amount } => {
            if !amount.is_finite() || *amount <= 0.0 {
                return refuse("invalid_amount");
            }
            let from = holder_for(db, actor_id);
            let to = holder_for(db, npc_id);
            if db.ledger.balance(&from) + 1e-9 < *amount {
                return refuse("insufficient_stones");
            }
            let cause = MoneyCause::Moved("npc_gift".to_owned());
            let Ok(paid) = db.ledger.transfer(&from, &to, *amount, &cause) else {
                return refuse("transfer_failed");
            };
            let gain = ((paid / 25.0).round() as i64).clamp(1, 20);
            (gain, paid, None, None)
        }
        InteractionVerb::AskNews => {
            let dl = select_greeting_line_ex(
                db,
                &npc_str,
                npc,
                &actor_name,
                actor_realm,
                cur_att,
                active_locale,
            );
            (1, 0.0, Some(dl), None)
        }
        InteractionVerb::ProposeSwornBond => {
            let band = npc_attitude_band(cur_att);
            if band != "friendly" && band != "close" {
                return refuse("attitude_too_low");
            }
            let a_kids: Vec<String> = children_of(db, actor_id)
                .into_iter()
                .map(|k| k.to_string())
                .collect();
            let b_kids: Vec<String> = children_of(db, npc_id)
                .into_iter()
                .map(|k| k.to_string())
                .collect();
            let am = master_id_of(db, actor_id);
            let bm = master_id_of(db, npc_id);
            if actor.spouse_id.as_deref() == Some(npc_str.as_str())
                || npc.spouse_id.as_deref() == Some(actor_str.as_str())
                || sim_world::ties::ties_ops::has_pin(db, actor_id, npc_id, "dao_lu")
            {
                return refuse("dao_lu_exclusion");
            }
            if shares_kin_relation(
                &actor_str,
                actor,
                &npc_str,
                npc,
                sim_world::ties::ties_ops::has_pin(db, actor_id, npc_id, "kin"),
                &a_kids,
                &b_kids,
            ) {
                return refuse("kin_exclusion");
            }
            if shares_su_do_relation(
                &actor_str,
                actor,
                &npc_str,
                npc,
                sim_world::ties::ties_ops::has_pin(db, actor_id, npc_id, "su_do"),
                am.as_deref(),
                bm.as_deref(),
            ) {
                return refuse("su_do_exclusion");
            }
            (8, 0.0, None, Some("pin_ket_nghia"))
        }
        InteractionVerb::RequestSpar => {
            db.event_store.set_flag(sim_data::EventFlagRecord {
                id: format!("flag:{actor_id}|pending_spar_{npc_id}"),
                kind: "flag".to_owned(),
                scope_id: actor_str.clone(),
                name: format!("pending_spar_{npc_id}"),
                value: Value::Bool(true),
                expires_season: Some(abs_season + 1),
                ..sim_data::EventFlagRecord::default()
            });
            (3, 0.0, None, None)
        }
        InteractionVerb::InspectRelation => {
            let a_kids: Vec<String> = children_of(db, actor_id)
                .into_iter()
                .map(|k| k.to_string())
                .collect();
            let b_kids: Vec<String> = children_of(db, npc_id)
                .into_iter()
                .map(|k| k.to_string())
                .collect();
            let is_kin = shares_kin_relation(
                &actor_str,
                actor,
                &npc_str,
                npc,
                sim_world::ties::ties_ops::has_pin(db, actor_id, npc_id, "kin"),
                &a_kids,
                &b_kids,
            );
            let dl = DialogueLine {
                line_key: if is_kin { "kin" } else { "relation" }.to_owned(),
                band: npc_attitude_band(cur_att).to_owned(),
                speaker_id: npc_str.clone(),
                text: if is_kin {
                    format!("{} shares a blood or clan bond with you.", npc.name)
                } else {
                    format!(
                        "{} regards you as {}.",
                        npc.name,
                        npc_attitude_band(cur_att)
                    )
                },
                text_vi: if is_kin {
                    format!("{} có mối duyên thân tộc với bạn.", npc.name)
                } else {
                    format!(
                        "{} đối với bạn ở mức {}.",
                        npc.name,
                        npc_attitude_band(cur_att)
                    )
                },
                text_en: if is_kin {
                    format!("{} shares a blood or clan bond with you.", npc.name)
                } else {
                    format!(
                        "{} regards you as {}.",
                        npc.name,
                        npc_attitude_band(cur_att)
                    )
                },
            };
            (0, 0.0, Some(dl), None)
        }
    };

    let new_att = (cur_att + delta).clamp(-100, 100);
    if let Some(npc_mut) = db.people.get_mut(npc_id) {
        npc_mut.attitude = Some(Value::Number(new_att.into()));
        npc_mut.last_talk_season = Some(abs_season);
        if db.ledger.player_id() == Some(actor_id) {
            npc_mut.met_player = Some(true);
        }
    }
    if let Some(op) = tie_op {
        enqueue_story_tie_op(db, op, actor_id, npc_id, 0, abs_season, "interaction");
    }
    record_memory(
        db,
        npc_id,
        json!({
            "yr": year,
            "s": season,
            "kind": "interaction",
            "tag": "interaction",
            "other_id": actor_str,
            "att_delta": delta,
        }),
    );

    InteractionOutcome {
        ok: true,
        reason: String::new(),
        new_attitude: new_att,
        attitude_delta: delta,
        stones_moved: moved,
        line,
        event_id: None,
    }
}

/// Returns `true` when `pin` holds a truthy (non-`false`, non-`null`) entry for `key`
/// (`RC4B-P2-10`).
#[must_use]
pub(crate) fn has_active_pin_key(pin: &serde_json::Map<String, Value>, key: &str) -> bool {
    pin.get(key)
        .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
}

fn has_active_pin(db: &WorldDb, a: PersonId, b: PersonId, key: &str) -> bool {
    db.tie_by_pair(a, b)
        .and_then(|tid| db.ties.get(tid))
        .and_then(|t| t.pin.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|pin| has_active_pin_key(pin, key))
}

/// Moves `spouse_id` to co-reside at `actor_id`'s abode (`actor.home_id`, fallback
/// `actor.location_id`) if they share a `dao_lu`/spouse bond, syncing `spouse.home_id` and
/// writing canonical `extras["co_residing_with"]` + legacy `extras["co_residing"]` (`IC-M2-03`,
/// `RC6-04-P0-09`, `RC4B-P2-01`).
/// Grants `+5` attitude strictly on the transition from not co-residing to co-residing.
pub fn co_reside_dao_lu(
    db: &mut WorldDb,
    actor_id: PersonId,
    spouse_id: PersonId,
    year: i32,
    season: u32,
) -> InteractionOutcome {
    if actor_id == spouse_id {
        return refuse("self_interaction");
    }
    let (Some(actor), Some(spouse)) = (db.people.get(actor_id), db.people.get(spouse_id)) else {
        return refuse("person_not_found");
    };
    if !actor.alive || !spouse.alive {
        return refuse("actor_dead");
    }
    if actor.is_beast || spouse.is_beast {
        return refuse("target_is_beast");
    }
    let actor_str = actor_id.to_string();
    let spouse_str = spouse_id.to_string();
    let linked_spouse = actor.spouse_id.as_deref() == Some(spouse_str.as_str())
        || spouse.spouse_id.as_deref() == Some(actor_str.as_str());
    let has_dao_lu_tie = has_active_pin(db, actor_id, spouse_id, "dao_lu");
    if !linked_spouse && !has_dao_lu_tie {
        return refuse("not_dao_lu");
    }
    let Some(target_loc_str) = actor
        .home_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| actor.location_id.as_deref().filter(|s| !s.is_empty()))
        .map(str::to_owned)
    else {
        return refuse("missing_location");
    };
    let Some(target_loc) = crate::data_cache::parse_place_id_any(&target_loc_str) else {
        return refuse("missing_location");
    };
    if !db.places.contains_key(target_loc) {
        return refuse("missing_location");
    }
    let already_co = spouse
        .extras
        .get("co_residing_with")
        .and_then(Value::as_str)
        == Some(actor_str.as_str())
        && spouse.location_id.as_deref() == Some(target_loc_str.as_str())
        && spouse.home_id.as_deref() == Some(target_loc_str.as_str());
    let att = read_attitude(spouse.attitude.as_ref());
    let (actor_name, spouse_name) = (actor.name.clone(), spouse.name.clone());
    let att_gain = if already_co { 0 } else { 5 };
    let next_att = (att + att_gain).clamp(-100, 100);
    let _ = db.set_person_location(spouse_id, Some(target_loc));
    if let Some(sp_mut) = db.people.get_mut(spouse_id) {
        sp_mut.attitude = Some(Value::Number(next_att.into()));
        sp_mut.home_id = Some(target_loc_str);
        sp_mut.extras.insert(
            "co_residing_with".to_owned(),
            Value::String(actor_str.clone()),
        );
        sp_mut
            .extras
            .insert("co_residing".to_owned(), Value::Bool(true));
        if let Some(agent_obj) = sp_mut.agent.as_mut().and_then(Value::as_object_mut) {
            agent_obj.remove("travel");
        }
    }
    db.mark_hook_dirty(actor_id);
    db.mark_hook_dirty(spouse_id);
    let (text_vi, text_en) =
        sim_rules::text::ProseComposer::compose_co_reside(&actor_name, &spouse_name, year);
    let raw_eid = db.alloc_id("events");
    let eid_str = sim_core::EventId::from_u32(raw_eid).map(|eid| {
        let mut tp = sim_core::OrdMap::new();
        tp.insert("vi".to_owned(), Value::String(text_vi));
        tp.insert("en".to_owned(), Value::String(text_en.clone()));
        db.upsert_event(
            eid,
            sim_data::EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("co_reside_dao_lu".to_owned()),
                text: text_en,
                text_params: Some(tp),
                people: vec![
                    Value::String(actor_str.clone()),
                    Value::String(spouse_str.clone()),
                ],
                ..sim_data::EventRecord::default()
            },
        );
        eid.to_string()
    });
    InteractionOutcome {
        ok: true,
        reason: String::new(),
        new_attitude: next_att,
        attitude_delta: att_gain,
        stones_moved: 0.0,
        line: None,
        event_id: eid_str,
    }
}

/// Ends Dao Companion co-residing between `actor_id` and `spouse_id`, requiring a verified
/// bilateral link to `actor_id`, clearing co-residence flags on BOTH endpoints, detaching only
/// shared `home_id`, and marking hooks dirty on both endpoints (`IC-W14-M2-06`, `RC4B-P0-02`).
pub fn separate_dao_lu(
    db: &mut WorldDb,
    actor_id: PersonId,
    spouse_id: PersonId,
) -> InteractionOutcome {
    if actor_id == spouse_id {
        return refuse("self_interaction");
    }
    let (Some(actor), Some(spouse)) = (db.people.get(actor_id), db.people.get(spouse_id)) else {
        return refuse("person_not_found");
    };
    let actor_str = actor_id.to_string();
    let spouse_str = spouse_id.to_string();
    let actor_co_with_spouse =
        actor.extras.get("co_residing_with").and_then(Value::as_str) == Some(spouse_str.as_str());
    let spouse_co_with_actor = spouse
        .extras
        .get("co_residing_with")
        .and_then(Value::as_str)
        == Some(actor_str.as_str());
    let linked = actor.spouse_id.as_deref() == Some(spouse_str.as_str())
        || spouse.spouse_id.as_deref() == Some(actor_str.as_str())
        || has_active_pin(db, actor_id, spouse_id, "dao_lu")
        || spouse_co_with_actor
        || actor_co_with_spouse;
    if !linked {
        return refuse("not_dao_lu");
    }
    let actor_home_id = actor
        .home_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let actor_loc_id = actor
        .location_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let spouse_home_id = spouse
        .home_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let shared_home = actor_home_id.is_some() && actor_home_id == spouse_home_id;
    // Preserve independent shared homes when neither spouse co-resided (`RC15-4B-P1-14`).
    let clear_actor_home = actor_co_with_spouse && shared_home;
    let clear_spouse_home = spouse_co_with_actor
        && (shared_home || actor_home_id.is_none() || spouse_home_id == actor_loc_id);
    let att = read_attitude(spouse.attitude.as_ref());
    if let Some(sp_mut) = db.people.get_mut(spouse_id) {
        sp_mut.extras.shift_remove("co_residing_with");
        sp_mut.extras.shift_remove("co_residing");
        if clear_spouse_home {
            sp_mut.home_id = None;
        }
    }
    if let Some(ac_mut) = db.people.get_mut(actor_id) {
        ac_mut.extras.shift_remove("co_residing_with");
        ac_mut.extras.shift_remove("co_residing");
        if clear_actor_home {
            ac_mut.home_id = None;
        }
    }
    db.mark_hook_dirty(actor_id);
    db.mark_hook_dirty(spouse_id);
    InteractionOutcome {
        ok: true,
        reason: String::new(),
        new_attitude: att,
        attitude_delta: 0,
        stones_moved: 0.0,
        line: None,
        event_id: None,
    }
}

/// Calls upon a sworn sibling (`ket_nghia`) for aid, enforcing cooldown and bond verification.
pub fn call_sworn_sibling_help(
    db: &mut WorldDb,
    actor_id: PersonId,
    sibling_id: PersonId,
    abs_season: i64,
    stipend_aid: f64,
) -> InteractionOutcome {
    if actor_id == sibling_id {
        return refuse("self_interaction");
    }
    let (Some(actor), Some(sibling)) = (db.people.get(actor_id), db.people.get(sibling_id)) else {
        return refuse("person_not_found");
    };
    if !actor.alive || !sibling.alive {
        return refuse("actor_dead");
    }
    if actor.is_beast || sibling.is_beast {
        return refuse("target_is_beast");
    }
    let actor_str = actor_id.to_string();
    let tie = db
        .tie_by_pair(actor_id, sibling_id)
        .and_then(|tid| db.ties.get(tid));
    let is_sworn = tie
        .and_then(|t| t.pin.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|pin| has_active_pin_key(pin, "ket_nghia"));
    let has_feud = tie
        .and_then(|t| t.feud.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|f| !f.is_empty());
    if !is_sworn || has_feud {
        return refuse("not_sworn_sibling");
    }
    // Enforce `tie.favour` owed gate before cooldown (`ties.gd:1682-1729`, `RC15-4B-P1-03`).
    let favour_owed = tie.is_some_and(|t| {
        t.favour.as_ref().and_then(Value::as_str) == Some(actor_str.as_str())
            || t.pin
                .as_ref()
                .and_then(Value::as_object)
                .and_then(|pin| pin.get("favour"))
                .and_then(Value::as_str)
                == Some(actor_str.as_str())
            || t.extras.get("favour").and_then(Value::as_str) == Some(actor_str.as_str())
    });
    if favour_owed {
        return refuse("favour_owed");
    }
    let cd_key = format!("flag:{actor_id}|sworn_help_cd_{sibling_id}");
    if let Some(rec) = db.event_store.get_flag(&cd_key)
        && rec.expires_season.is_some_and(|exp| exp > abs_season)
    {
        return refuse("sworn_help_on_cooldown");
    }
    let att = read_attitude(sibling.attitude.as_ref());
    let mut moved = 0.0;
    if stipend_aid.is_finite() && stipend_aid > 0.0 {
        let from = holder_for(db, sibling_id);
        let to = holder_for(db, actor_id);
        let avail = db.ledger.balance(&from);
        let amt = stipend_aid.min((avail * 0.25).floor().max(0.0));
        if amt > 0.0
            && let Ok(paid) =
                db.ledger
                    .transfer(&from, &to, amt, &MoneyCause::Moved("sworn_help".to_owned()))
        {
            moved = paid;
        }
    }
    // Stamp `favour = actor_str` on `tie.favour` & `tie.pin["favour"]` (`RC15-4B-P1-03`).
    if let Some(tid) = db.tie_by_pair(actor_id, sibling_id)
        && let Some(tmut) = db.ties.get_mut(tid)
    {
        tmut.favour = Some(Value::String(actor_str.clone()));
        let mut pin = tmut
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        pin.insert("favour".to_owned(), Value::String(actor_str.clone()));
        tmut.pin = Some(Value::Object(pin));
    }
    let help_cd = crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.facts
                .rules
                .npc_relationships
                .config
                .get("help_cooldown_seasons")
                .and_then(sim_data::DataVal::as_i64)
        })
        .unwrap_or(SWORN_HELP_COOLDOWN_SEASONS)
        .max(1);
    db.event_store.set_flag(sim_data::EventFlagRecord {
        id: cd_key,
        kind: "flag".to_owned(),
        scope_id: actor_str,
        name: format!("sworn_help_cd_{sibling_id}"),
        value: Value::Bool(true),
        expires_season: Some(abs_season + help_cd),
        ..sim_data::EventFlagRecord::default()
    });
    InteractionOutcome {
        ok: true,
        reason: String::new(),
        new_attitude: att,
        attitude_delta: 0,
        stones_moved: moved,
        line: None,
        event_id: None,
    }
}

fn refuse(reason: &str) -> InteractionOutcome {
    InteractionOutcome {
        ok: false,
        reason: reason.to_owned(),
        ..InteractionOutcome::default()
    }
}

pub(super) fn is_alive_str(db: &WorldDb, pid: &str) -> bool {
    pid.parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .is_some_and(|p| p.alive)
}

pub(super) fn read_attitude(val: Option<&Value>) -> i64 {
    match val {
        Some(Value::Number(n)) => n
            .as_i64()
            .or_else(|| n.as_f64().map(|f| f.round() as i64))
            .unwrap_or(0),
        Some(Value::Object(m)) => m
            .get("value")
            .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f.round() as i64)))
            .unwrap_or(0),
        _ => 0,
    }
}

fn holder_for(db: &WorldDb, pid: PersonId) -> Holder {
    if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}
