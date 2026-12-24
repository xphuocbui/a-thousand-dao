//! Stateful NPC interaction verbs and `S8_interaction` seasonal housekeeping.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, PersonId};
use sim_data::EventRecord;
use sim_rules::interaction_rules::{shares_kin_relation, shares_su_do_relation};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::{
    memories::record_memory,
    tick_ctx::{NewsEntry, TickCtx},
};

use crate::data_cache::enqueue_story_tie_op;
use crate::interaction::dialogue_voice::{DialogueLine, npc_attitude_band, select_greeting_line};

/// Default cooldown in seasons for calling a sworn sibling's aid.
const SWORN_HELP_COOLDOWN_SEASONS: i64 = 12;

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

/// Runs `S8_interaction` seasonal housekeeping: prunes expired visits and writes off loans
/// touching deceased actors (matching `64b8fa496` Ruling #3).
pub fn tick_s8_interaction(db: &mut WorldDb, ctx: &mut TickCtx) -> S8InteractionResult {
    let mut res = S8InteractionResult::default();

    // 1. Prune expired active visits on living people.
    let living: Vec<PersonId> = db.living().to_vec();
    for pid in living {
        let Some(person) = db.people.get_mut(pid) else {
            continue;
        };
        if let Some(visits) = person.active_visits.as_mut().and_then(Value::as_array_mut) {
            let before = visits.len();
            visits.retain(|v| {
                let until = v.get("until_season").and_then(Value::as_i64).unwrap_or(-1);
                until >= ctx.abs_season
            });
            res.expired_visits += before.saturating_sub(visits.len());
        }
    }

    // 2. Write off open or overdue loans when either party died (zero fake money minted/burned).
    let mut writeoff_indices: Vec<(usize, String, String)> = Vec::new();
    if let Some(items) = db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
    {
        for (idx, loan) in items.iter().enumerate() {
            let Some(obj) = loan.as_object() else {
                continue;
            };
            let status = obj.get("status").and_then(Value::as_str).unwrap_or("open");
            if status != "open" && status != "overdue" {
                continue;
            }
            let debtor = obj.get("debtor_id").and_then(Value::as_str).unwrap_or("");
            let lender = obj.get("lender_id").and_then(Value::as_str).unwrap_or("");
            if !is_alive_str(db, debtor) || !is_alive_str(db, lender) {
                writeoff_indices.push((idx, debtor.to_owned(), lender.to_owned()));
            }
        }
    }
    let mut writeoff_events: Vec<(String, String)> = Vec::new();
    if !writeoff_indices.is_empty()
        && let Some(items) = db
            .world
            .extras
            .get_mut("w_loans")
            .and_then(|m| m.get_mut("items"))
            .and_then(Value::as_array_mut)
    {
        for (idx, debtor, lender) in writeoff_indices {
            if let Some(obj) = items.get_mut(idx).and_then(Value::as_object_mut) {
                obj.insert("status".to_owned(), Value::String("written_off".to_owned()));
                res.loans_written_off += 1;
                writeoff_events.push((debtor, lender));
            }
        }
    }

    for (debtor, lender) in writeoff_events {
        let d_name = debtor
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
            .map_or_else(|| debtor.clone(), |p| p.name.clone());
        let l_name = lender
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
            .map_or_else(|| lender.clone(), |p| p.name.clone());
        let (text_vi, text_en) =
            sim_rules::text::ProseComposer::compose_loan_writeoff(&d_name, &l_name, ctx.year);
        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let mut tp = sim_core::OrdMap::new();
            tp.insert("vi".to_owned(), Value::String(text_vi));
            tp.insert("en".to_owned(), Value::String(text_en.clone()));
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("loan_writeoff".to_owned()),
                    text: text_en.clone(),
                    text_params: Some(tp),
                    people: vec![Value::String(debtor.clone()), Value::String(lender.clone())],
                    ..EventRecord::default()
                },
            );
            res.event_ids.push(eid);
            ctx.news.push(NewsEntry {
                category: "interaction".to_owned(),
                text_markup: text_en,
                entity_ids: vec![debtor, lender],
            });
        }
    }

    res
}

/// Executes an [`InteractionVerb`] between `actor_id` and `npc_id`, keeping all currency
/// transfers inside `MoneyLedger` and delegating tie/memory mutations to `sim_world`.
pub fn interact_npc(
    db: &mut WorldDb,
    actor_id: PersonId,
    npc_id: PersonId,
    verb: &InteractionVerb,
    year: i32,
    season: u32,
    abs_season: i64,
) -> InteractionOutcome {
    if actor_id == npc_id {
        return refuse("self_interaction");
    }
    let (Some(actor), Some(npc)) = (db.people.get(actor_id), db.people.get(npc_id)) else {
        return refuse("person_not_found");
    };
    if !actor.alive || !npc.alive {
        return refuse("actor_dead");
    }
    let actor_realm = actor.realm_index;
    let cur_att = read_attitude(npc.attitude.as_ref());
    let npc_str = npc_id.to_string();
    let actor_str = actor_id.to_string();

    let active_locale = db
        .world
        .extras
        .get("w_locale")
        .and_then(|m| m.get("code"))
        .and_then(Value::as_str)
        .unwrap_or("en")
        .to_owned();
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
                        locale: &active_locale,
                    },
                );
            }
            let dl = select_greeting_line(&npc_str, npc, actor_realm, cur_att + 2);
            (2, 0.0, Some(dl), None)
        }
        InteractionVerb::Greet => {
            let dl = select_greeting_line(&npc_str, npc, actor_realm, cur_att);
            (2, 0.0, Some(dl), None)
        }
        InteractionVerb::Chat => {
            let bonus = if npc.last_talk_season == Some(abs_season) {
                0
            } else {
                4
            };
            let dl = select_greeting_line(&npc_str, npc, actor_realm, cur_att + bonus);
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
            let dl = select_greeting_line(&npc_str, npc, actor_realm, cur_att);
            (1, 0.0, Some(dl), None)
        }
        InteractionVerb::ProposeSwornBond => {
            let band = npc_attitude_band(cur_att);
            if band != "friendly" && band != "close" {
                return refuse("attitude_too_low");
            }
            if shares_su_do_relation(&actor_str, actor, &npc_str, npc, false, None, None) {
                return refuse("su_do_exclusion");
            }
            (8, 0.0, None, Some("pin_ket_nghia"))
        }
        InteractionVerb::RequestSpar => (3, 0.0, None, None),
        InteractionVerb::InspectRelation => {
            let is_kin = shares_kin_relation(&actor_str, actor, &npc_str, npc, false, &[], &[]);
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
        npc_mut.met_player = Some(
            npc_mut.met_player.unwrap_or(false)
                || actor_id == db.ledger.player_id().unwrap_or(actor_id),
        );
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

/// Moves `spouse_id` to co-reside at `actor_id`'s abode/location if they share a `dao_lu`/spouse bond.
pub fn co_reside_dao_lu(
    db: &mut WorldDb,
    actor_id: PersonId,
    spouse_id: PersonId,
    year: i32,
    season: u32,
) -> InteractionOutcome {
    let (Some(actor), Some(spouse)) = (db.people.get(actor_id), db.people.get(spouse_id)) else {
        return refuse("person_not_found");
    };
    if !actor.alive || !spouse.alive {
        return refuse("actor_dead");
    }
    let actor_str = actor_id.to_string();
    let spouse_str = spouse_id.to_string();
    let linked_spouse = actor.spouse_id.as_deref() == Some(spouse_str.as_str())
        || spouse.spouse_id.as_deref() == Some(actor_str.as_str());
    let has_dao_lu_tie = db
        .tie_by_pair(actor_id, spouse_id)
        .and_then(|tid| db.ties.get(tid))
        .and_then(|t| t.pin.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|pin| pin.contains_key("dao_lu"));
    if !linked_spouse && !has_dao_lu_tie {
        return refuse("not_dao_lu");
    }
    let att = read_attitude(spouse.attitude.as_ref());
    let target_loc = actor
        .location_id
        .as_deref()
        .and_then(|s| s.strip_prefix('l'))
        .and_then(|digits| digits.parse::<u32>().ok())
        .and_then(sim_core::PlaceId::from_u32);
    let (actor_name, spouse_name) = (actor.name.clone(), spouse.name.clone());
    let next_att = (att + 5).clamp(-100, 100);
    if let Some(pl) = target_loc {
        let _ = db.set_person_location(spouse_id, Some(pl));
    }
    if let Some(sp_mut) = db.people.get_mut(spouse_id) {
        sp_mut.attitude = Some(Value::Number(next_att.into()));
        sp_mut
            .extras
            .insert("co_residing".to_owned(), Value::Bool(true));
    }
    let (text_vi, text_en) =
        sim_rules::text::ProseComposer::compose_co_reside(&actor_name, &spouse_name, year);
    let raw_eid = db.alloc_id("events");
    let eid_str = EventId::from_u32(raw_eid).map(|eid| {
        let mut tp = sim_core::OrdMap::new();
        tp.insert("vi".to_owned(), Value::String(text_vi));
        tp.insert("en".to_owned(), Value::String(text_en.clone()));
        db.upsert_event(
            eid,
            EventRecord {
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
                ..EventRecord::default()
            },
        );
        eid.to_string()
    });
    InteractionOutcome {
        ok: true,
        reason: String::new(),
        new_attitude: next_att,
        attitude_delta: 5,
        stones_moved: 0.0,
        line: None,
        event_id: eid_str,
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
    let (Some(actor), Some(sibling)) = (db.people.get(actor_id), db.people.get(sibling_id)) else {
        return refuse("person_not_found");
    };
    if !actor.alive || !sibling.alive {
        return refuse("actor_dead");
    }
    let tie = db
        .tie_by_pair(actor_id, sibling_id)
        .and_then(|tid| db.ties.get(tid));
    let is_sworn = tie
        .and_then(|t| t.pin.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|pin| pin.contains_key("ket_nghia"));
    let has_feud = tie
        .and_then(|t| t.feud.as_ref())
        .and_then(Value::as_object)
        .is_some_and(|f| !f.is_empty());
    if !is_sworn || has_feud {
        return refuse("not_sworn_sibling");
    }
    let cd_key = format!("flag:{actor_id}|sworn_help_cd_{sibling_id}");
    if let Some(rec) = db.event_store.get_flag(&cd_key)
        && rec.expires_season.is_some_and(|exp| exp > abs_season)
    {
        return refuse("sworn_help_on_cooldown");
    }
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
    db.event_store.set_flag(sim_data::EventFlagRecord {
        id: cd_key,
        kind: "flag".to_owned(),
        scope_id: actor_id.to_string(),
        name: format!("sworn_help_cd_{sibling_id}"),
        value: Value::Bool(true),
        expires_season: Some(abs_season + SWORN_HELP_COOLDOWN_SEASONS),
        ..sim_data::EventFlagRecord::default()
    });
    let att = read_attitude(sibling.attitude.as_ref());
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

fn is_alive_str(db: &WorldDb, pid: &str) -> bool {
    pid.parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id))
        .is_some_and(|p| p.alive)
}

fn read_attitude(val: Option<&Value>) -> i64 {
    match val {
        Some(Value::Number(n)) => n.as_i64().unwrap_or(0),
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
