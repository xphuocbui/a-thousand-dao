//! Quest lifecycle service: accept, stage advance, deliver, abandon, deadline checks.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, PersonId, SectId};
use sim_data::{GameData, ItemRecord, QuestRecord};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::{memories::record_memory, sects::members::change_standing};

use crate::quests::board::take_from_board;
use crate::quests::generator::{
    QuestOffer, QuestOfferParams, generate_offer, offer_to_fields, templates_from_game_data,
};

/// Maximum concurrently accepted quests for a single actor (`quest_rules.json: active_cap = 3`).
const DEFAULT_MAX_ACTIVE_QUESTS: usize = 3;
/// Default attitude penalty on failed/abandoned quest (`quest_rules.json`).
const DEFAULT_FAIL_REL_FAILED: i64 = -15;
/// Default attitude penalty on lapsed/expired quest (`quest_rules.json`).
const DEFAULT_FAIL_REL_LAPSED: i64 = -8;

fn active_quest_cap() -> usize {
    crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get("active_cap")
                .and_then(sim_data::DataVal::as_i64)
        })
        .and_then(|v| usize::try_from(v.max(1)).ok())
        .unwrap_or(DEFAULT_MAX_ACTIVE_QUESTS)
}

fn fail_rel_penalty(lapsed: bool) -> i64 {
    let key = if lapsed {
        "fail_relationship_lapsed"
    } else {
        "fail_relationship_failed"
    };
    crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get(&key.to_owned())
                .and_then(sim_data::DataVal::as_i64)
        })
        .unwrap_or(if lapsed {
            DEFAULT_FAIL_REL_LAPSED
        } else {
            DEFAULT_FAIL_REL_FAILED
        })
}

/// Quest mutation command mirroring `Command::QuestAction`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "action", rename_all = "snake_case")]
pub enum QuestAction {
    /// Accept a posted quest offer from `place_id`.
    Accept { place_id: String, quest_id: String },
    /// Advance an active quest by one stage.
    AdvanceStage { quest_id: String },
    /// Deliver a completed quest and claim ledger-booked rewards.
    Deliver { quest_id: String },
    /// Abandon an active quest.
    Abandon { quest_id: String },
}

/// Outcome returned by quest lifecycle transitions.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct QuestActionOutcome {
    /// True when the action succeeded.
    pub ok: bool,
    /// Refusal code when `ok == false`.
    pub reason: String,
    /// Affected quest ID.
    pub quest_id: String,
    /// Current stage after transition.
    pub stage: u32,
    /// New quest state string (`"accepted"`, `"completed"`, `"abandoned"`, `"expired"`).
    pub status: String,
    /// Spirit stones paid strictly via `MoneyLedger`.
    pub stones_paid: f64,
    /// Cultivation XP granted.
    pub tu_vi_gained: f64,
}

/// Summary of seasonal quest deadline enforcement.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct QuestDeadlineReport {
    /// Quest IDs expired on this season pass.
    pub expired_ids: Vec<String>,
}

/// Dispatches a [`QuestAction`] for `actor_id`.
pub fn execute_quest_action(
    db: &mut WorldDb,
    actor_id: PersonId,
    action: &QuestAction,
    abs_season: i64,
) -> QuestActionOutcome {
    match action {
        QuestAction::Accept { place_id, quest_id } => {
            let Some(offer) = take_from_board(db, place_id, quest_id) else {
                return refuse("quest_not_found", quest_id);
            };
            accept_quest(db, actor_id, &offer, abs_season)
        }
        QuestAction::AdvanceStage { quest_id } => advance_quest_stage(db, actor_id, quest_id),
        QuestAction::Deliver { quest_id } => deliver_quest(db, actor_id, quest_id, abs_season),
        QuestAction::Abandon { quest_id } => abandon_quest(db, actor_id, quest_id),
    }
}

/// Requests a commission directly from a co-located NPC using `gd.quest_templates` (`225`).
pub fn ask_work(
    db: &mut WorldDb,
    gd: &GameData,
    actor_id: PersonId,
    npc_id: PersonId,
    seed: u64,
    abs_season: i64,
) -> Option<QuestOffer> {
    let (actor_loc, actor_realm) = {
        let p = db.people.get(actor_id)?;
        if !p.alive {
            return None;
        }
        (p.location_id.clone().unwrap_or_default(), p.realm_index)
    };
    let (npc_loc, npc_sect) = {
        let n = db.people.get(npc_id)?;
        if !n.alive {
            return None;
        }
        (
            n.location_id.clone().unwrap_or_default(),
            n.sect_id.clone().unwrap_or_default(),
        )
    };
    if actor_loc != npc_loc {
        return None;
    }
    let templates = templates_from_game_data(gd);
    let offer_idx = db.quests.len() as i64;
    let source = if npc_sect.is_empty() {
        "person"
    } else {
        "sect"
    };
    let offer = generate_offer(
        db,
        &QuestOfferParams {
            templates: &templates,
            source,
            place_id: &actor_loc,
            issuer_id: &npc_id.to_string(),
            sect_id: &npc_sect,
            applicant_realm: actor_realm,
            seed,
            abs_season,
            offer_idx,
            exclude_template_ids: &[],
        },
    )?;
    // Return the generated offer for player confirmation instead of auto-accepting (H05 P1-4).
    Some(offer)
}

/// Accepts `offer` for `actor_id`, enforcing active-quest caps and deadline checks.
pub fn accept_quest(
    db: &mut WorldDb,
    actor_id: PersonId,
    offer: &QuestOffer,
    abs_season: i64,
) -> QuestActionOutcome {
    let actor_str = actor_id.to_string();
    if offer.deadline_season <= abs_season {
        return refuse("quest_expired", &offer.id);
    }
    let active_count = db
        .quests
        .values()
        .filter(|q| {
            q.fields.get("player_id").and_then(Value::as_str) == Some(actor_str.as_str())
                && is_active_status(q.fields.get("status").and_then(Value::as_str).unwrap_or(""))
        })
        .count();
    if active_count >= active_quest_cap() {
        return refuse("quest_cap_full", &offer.id);
    }

    let mut fields = offer_to_fields(offer);
    fields.insert("player_id".to_owned(), Value::String(actor_str));
    fields.insert("status".to_owned(), Value::String("accepted".to_owned()));
    fields.insert("stage".to_owned(), Value::Number(0.into()));
    fields.insert(
        "accepted_season".to_owned(),
        Value::Number(abs_season.into()),
    );
    db.quests.insert(
        offer.id.clone(),
        QuestRecord {
            id: offer.id.clone(),
            fields,
        },
    );
    QuestActionOutcome {
        ok: true,
        quest_id: offer.id.clone(),
        stage: 0,
        status: "accepted".to_owned(),
        ..QuestActionOutcome::default()
    }
}

/// Advances an accepted quest owned by `actor_id` by one stage ONLY when the current stage's
/// objective is genuinely satisfied (preventing zero-work auto-completion — C04 P0-5 / H05 P1-4).
pub fn advance_quest_stage(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
) -> QuestActionOutcome {
    let actor_str = actor_id.to_string();
    let Some(rec_snap) = db.quests.get(&quest_id.to_owned()).cloned() else {
        return refuse("quest_not_found", quest_id);
    };
    if rec_snap.fields.get("player_id").and_then(Value::as_str) != Some(actor_str.as_str()) {
        return refuse("not_quest_owner", quest_id);
    }
    let status = rec_snap
        .fields
        .get("status")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    if !is_active_status(&status) {
        return refuse("quest_not_active", quest_id);
    }
    let cur = rec_snap
        .fields
        .get("stage")
        .and_then(Value::as_u64)
        .unwrap_or(0) as u32;
    let total = rec_snap
        .fields
        .get("total_stages")
        .and_then(Value::as_u64)
        .unwrap_or(1) as u32;
    if cur >= total {
        return refuse("quest_already_complete", quest_id);
    }
    if !stage_objective_met(db, actor_id, &rec_snap, cur) {
        return refuse("objective_not_met", quest_id);
    }
    let Some(rec) = db.quests.get_mut(&quest_id.to_owned()) else {
        return refuse("quest_not_found", quest_id);
    };
    let next = (cur + 1).min(total.max(1));
    rec.fields
        .insert("stage".to_owned(), Value::Number(u64::from(next).into()));
    QuestActionOutcome {
        ok: true,
        quest_id: quest_id.to_owned(),
        stage: next,
        status,
        ..QuestActionOutcome::default()
    }
}

fn stage_objective_met(
    db: &WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
    stage_idx: u32,
) -> bool {
    let stage_kind = rec
        .fields
        .get("stage_kinds")
        .and_then(Value::as_array)
        .and_then(|arr| arr.get(stage_idx as usize))
        .and_then(Value::as_str)
        .unwrap_or("");
    let stage_flag = format!("flag:{actor_id}|quest_stage_{}_{}", rec.id, stage_idx);
    if db.event_store.get_flag(&stage_flag).is_some() {
        return true;
    }
    let Some(actor) = db.people.get(actor_id) else {
        return false;
    };
    let actor_loc = actor.location_id.as_deref().unwrap_or("");
    let quest_place = rec
        .fields
        .get("place_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    match stage_kind {
        "defeat" => {
            let tid = rec
                .fields
                .get("target_id")
                .and_then(Value::as_str)
                .unwrap_or("");
            !tid.is_empty()
                && tid
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|id| db.people.get(id))
                    .is_some_and(|p| !p.alive)
        }
        "visit" => !quest_place.is_empty() && actor_loc == quest_place,
        "deliver" => {
            let at_place = !quest_place.is_empty() && actor_loc == quest_place;
            let has_item = !db.items_by_owner(&actor.id).is_empty();
            at_place && has_item
        }
        "reach" => {
            actor.realm_index
                >= rec
                    .fields
                    .get("target_realm")
                    .and_then(Value::as_i64)
                    .unwrap_or(actor.realm_index + 1)
        }
        "craft" => db.items_by_owner(&actor.id).iter().any(|&iid| {
            db.items.get(iid).is_some_and(|it| {
                matches!(it.kind.as_deref(), Some("pill" | "artifact" | "talisman"))
            })
        }),
        // `event`, `mission`, or unauthored stages require the stage completion hook flag.
        _ => false,
    }
}

/// Records real stage progress from gameplay hooks (`visit`, `defeat`, `deliver`, `event`, `mission`).
pub fn mark_quest_stage_progress(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
    stage_idx: u32,
) {
    let id = format!("flag:{actor_id}|quest_stage_{quest_id}_{stage_idx}");
    db.event_store.set_flag(sim_data::EventFlagRecord {
        id,
        kind: "flag".to_owned(),
        scope_id: actor_id.to_string(),
        name: format!("quest_stage_{quest_id}_{stage_idx}"),
        value: Value::Bool(true),
        expires_season: Some(-1),
        ..sim_data::EventFlagRecord::default()
    });
}

/// Delivers a quest whose `stage >= total_stages` and pays rewards strictly via `MoneyLedger`.
pub fn deliver_quest(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
    abs_season: i64,
) -> QuestActionOutcome {
    let actor_str = actor_id.to_string();
    let Some(rec) = db.quests.get(&quest_id.to_owned()).cloned() else {
        return refuse("quest_not_found", quest_id);
    };
    if rec.fields.get("player_id").and_then(Value::as_str) != Some(actor_str.as_str()) {
        return refuse("not_quest_owner", quest_id);
    }
    let status = rec
        .fields
        .get("status")
        .and_then(Value::as_str)
        .unwrap_or("");
    if !is_active_status(status) {
        return refuse("quest_not_active", quest_id);
    }
    let deadline = rec
        .fields
        .get("deadline_season")
        .and_then(Value::as_i64)
        .unwrap_or(i64::MAX);
    if abs_season > deadline {
        if let Some(q) = db.quests.get_mut(&quest_id.to_owned()) {
            q.fields
                .insert("status".to_owned(), Value::String("expired".to_owned()));
        }
        return refuse("quest_expired", quest_id);
    }
    let stage = rec.fields.get("stage").and_then(Value::as_u64).unwrap_or(0);
    let total = rec
        .fields
        .get("total_stages")
        .and_then(Value::as_u64)
        .unwrap_or(1)
        .max(1);
    if stage < total {
        return refuse("quest_incomplete", quest_id);
    }

    let reward_stones = rec
        .fields
        .get("reward_stones")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let reward_tu_vi = rec
        .fields
        .get("reward_tu_vi")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);

    let reward_standing = rec
        .fields
        .get("reward_standing")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let has_rare_reward = rec
        .fields
        .get("has_rare_reward")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let quest_sect = rec
        .fields
        .get("sect_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let title = rec
        .fields
        .get("title")
        .and_then(Value::as_str)
        .unwrap_or(quest_id)
        .to_owned();

    let holder = if db.ledger.player_id() == Some(actor_id) {
        Holder::Player
    } else {
        Holder::Npc(actor_id)
    };
    let mut paid = 0.0;
    if reward_stones > 0.0
        && let Ok(m) = db.ledger.mint(
            &holder,
            reward_stones,
            &MoneyCause::Custom("quest_reward".to_owned()),
        )
    {
        paid = m;
    }
    if reward_tu_vi > 0.0
        && let Some(p) = db.people.get_mut(actor_id)
    {
        p.tu_vi += reward_tu_vi;
    }
    if reward_standing > 0.0 {
        let sid = quest_sect
            .parse::<SectId>()
            .ok()
            .or_else(|| db.people.get(actor_id).and_then(|p| p.parsed_sect_id()));
        if let Some(s) = sid {
            let _ = change_standing(db, s, actor_id, reward_standing, 0.0);
        }
    }
    if has_rare_reward && let Some(iid) = ItemId::from_raw(db.alloc_id("items")) {
        let realm = db.people.get(actor_id).map_or(0, |p| p.realm_index);
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(actor_id.to_string()),
                kind: Some("treasure".to_owned()),
                name: Some(format!("Quest Reward: {title}")),
                rarity: Some((realm + 2).clamp(1, 5)),
                tier: Some((realm + 1).clamp(1, 5)),
                qty: Some(1.0),
                value: Some(180.0 * (1.0 + realm.max(0) as f64)),
                ..ItemRecord::default()
            },
        );
    }
    record_memory(
        db,
        actor_id,
        json!({
            "kind": "quest_completed",
            "quest_id": quest_id,
            "title": title,
            "season": abs_season,
        }),
    );
    if let Some(q) = db.quests.get_mut(&quest_id.to_owned()) {
        q.fields
            .insert("status".to_owned(), Value::String("completed".to_owned()));
        q.fields.insert(
            "completed_season".to_owned(),
            Value::Number(abs_season.into()),
        );
    }
    QuestActionOutcome {
        ok: true,
        quest_id: quest_id.to_owned(),
        stage: stage as u32,
        status: "completed".to_owned(),
        stones_paid: paid,
        tu_vi_gained: reward_tu_vi,
        reason: String::new(),
    }
}

/// Abandons an active quest owned by `actor_id` and applies the `failed` relationship penalty.
pub fn abandon_quest(db: &mut WorldDb, actor_id: PersonId, quest_id: &str) -> QuestActionOutcome {
    let actor_str = actor_id.to_string();
    let issuer_id = {
        let Some(rec) = db.quests.get_mut(&quest_id.to_owned()) else {
            return refuse("quest_not_found", quest_id);
        };
        if rec.fields.get("player_id").and_then(Value::as_str) != Some(actor_str.as_str()) {
            return refuse("not_quest_owner", quest_id);
        }
        rec.fields
            .insert("status".to_owned(), Value::String("abandoned".to_owned()));
        rec.fields
            .get("issuer_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned()
    };
    apply_quest_failure_penalty(db, &issuer_id, fail_rel_penalty(false));
    QuestActionOutcome {
        ok: true,
        quest_id: quest_id.to_owned(),
        status: "abandoned".to_owned(),
        ..QuestActionOutcome::default()
    }
}

/// Scans all active quests, expires overdue quests (`abs_season > deadline_season`), and applies
/// lapsed relationship penalties from `quest_rules.json`.
pub fn check_quest_deadlines(db: &mut WorldDb, abs_season: i64) -> QuestDeadlineReport {
    let mut report = QuestDeadlineReport::default();
    let mut lapsed_issuers = Vec::new();
    for (qid, rec) in db.quests.iter_mut() {
        let status = rec
            .fields
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("");
        if !is_active_status(status) {
            continue;
        }
        let deadline = rec
            .fields
            .get("deadline_season")
            .and_then(Value::as_i64)
            .unwrap_or(i64::MAX);
        if abs_season > deadline {
            rec.fields
                .insert("status".to_owned(), Value::String("expired".to_owned()));
            report.expired_ids.push(qid.clone());
            if let Some(iss) = rec
                .fields
                .get("issuer_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                lapsed_issuers.push(iss.to_owned());
            }
        }
    }
    let pen = fail_rel_penalty(true);
    for iss in lapsed_issuers {
        apply_quest_failure_penalty(db, &iss, pen);
    }
    report
}

fn apply_quest_failure_penalty(db: &mut WorldDb, issuer_id: &str, delta: i64) {
    if delta == 0 || issuer_id.is_empty() {
        return;
    }
    if let Ok(pid) = issuer_id.parse::<PersonId>()
        && let Some(npc) = db.people.get_mut(pid)
    {
        let cur = npc.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0);
        npc.attitude = Some(Value::Number((cur + delta).clamp(-100, 100).into()));
    }
}

fn is_active_status(status: &str) -> bool {
    matches!(status, "active" | "accepted" | "open" | "orphaned")
}

fn refuse(reason: &str, quest_id: &str) -> QuestActionOutcome {
    QuestActionOutcome {
        ok: false,
        reason: reason.to_owned(),
        quest_id: quest_id.to_owned(),
        ..QuestActionOutcome::default()
    }
}
