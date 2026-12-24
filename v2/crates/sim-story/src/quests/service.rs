//! Quest lifecycle service: accept, stage advance, deliver, abandon, deadline checks.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::PersonId;
use sim_data::QuestRecord;
use sim_state::{Holder, MoneyCause, WorldDb};

use crate::quests::board::take_from_board;
use crate::quests::generator::{QuestOffer, offer_to_fields};

/// Maximum concurrently accepted quests for a single actor.
const MAX_ACTIVE_QUESTS: usize = 6;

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
            q.fields
                .get(&"player_id".to_owned())
                .and_then(Value::as_str)
                == Some(actor_str.as_str())
                && is_active_status(
                    q.fields
                        .get(&"status".to_owned())
                        .and_then(Value::as_str)
                        .unwrap_or(""),
                )
        })
        .count();
    if active_count >= MAX_ACTIVE_QUESTS {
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

/// Advances an accepted quest owned by `actor_id` by one stage (capped at `total_stages`).
pub fn advance_quest_stage(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
) -> QuestActionOutcome {
    let actor_str = actor_id.to_string();
    let Some(rec) = db.quests.get_mut(&quest_id.to_owned()) else {
        return refuse("quest_not_found", quest_id);
    };
    if rec
        .fields
        .get(&"player_id".to_owned())
        .and_then(Value::as_str)
        != Some(actor_str.as_str())
    {
        return refuse("not_quest_owner", quest_id);
    }
    let status = rec
        .fields
        .get(&"status".to_owned())
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    if !is_active_status(&status) {
        return refuse("quest_not_active", quest_id);
    }
    let cur = rec
        .fields
        .get(&"stage".to_owned())
        .and_then(Value::as_u64)
        .unwrap_or(0) as u32;
    let total = rec
        .fields
        .get(&"total_stages".to_owned())
        .and_then(Value::as_u64)
        .unwrap_or(1) as u32;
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
    if rec
        .fields
        .get(&"player_id".to_owned())
        .and_then(Value::as_str)
        != Some(actor_str.as_str())
    {
        return refuse("not_quest_owner", quest_id);
    }
    let status = rec
        .fields
        .get(&"status".to_owned())
        .and_then(Value::as_str)
        .unwrap_or("");
    if !is_active_status(status) {
        return refuse("quest_not_active", quest_id);
    }
    let deadline = rec
        .fields
        .get(&"deadline_season".to_owned())
        .and_then(Value::as_i64)
        .unwrap_or(i64::MAX);
    if abs_season > deadline {
        if let Some(q) = db.quests.get_mut(&quest_id.to_owned()) {
            q.fields
                .insert("status".to_owned(), Value::String("expired".to_owned()));
        }
        return refuse("quest_expired", quest_id);
    }
    let stage = rec
        .fields
        .get(&"stage".to_owned())
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let total = rec
        .fields
        .get(&"total_stages".to_owned())
        .and_then(Value::as_u64)
        .unwrap_or(1)
        .max(1);
    if stage < total {
        return refuse("quest_incomplete", quest_id);
    }

    let reward_stones = rec
        .fields
        .get(&"reward_stones".to_owned())
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let reward_tu_vi = rec
        .fields
        .get(&"reward_tu_vi".to_owned())
        .and_then(Value::as_f64)
        .unwrap_or(0.0);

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

/// Abandons an active quest owned by `actor_id`.
pub fn abandon_quest(db: &mut WorldDb, actor_id: PersonId, quest_id: &str) -> QuestActionOutcome {
    let actor_str = actor_id.to_string();
    let Some(rec) = db.quests.get_mut(&quest_id.to_owned()) else {
        return refuse("quest_not_found", quest_id);
    };
    if rec
        .fields
        .get(&"player_id".to_owned())
        .and_then(Value::as_str)
        != Some(actor_str.as_str())
    {
        return refuse("not_quest_owner", quest_id);
    }
    rec.fields
        .insert("status".to_owned(), Value::String("abandoned".to_owned()));
    QuestActionOutcome {
        ok: true,
        quest_id: quest_id.to_owned(),
        status: "abandoned".to_owned(),
        ..QuestActionOutcome::default()
    }
}

/// Scans all active quests and transitions overdue quests (`abs_season > deadline_season`) to `"expired"`.
pub fn check_quest_deadlines(db: &mut WorldDb, abs_season: i64) -> QuestDeadlineReport {
    let mut report = QuestDeadlineReport::default();
    for (qid, rec) in db.quests.iter_mut() {
        let status = rec
            .fields
            .get(&"status".to_owned())
            .and_then(Value::as_str)
            .unwrap_or("");
        if !is_active_status(status) {
            continue;
        }
        let deadline = rec
            .fields
            .get(&"deadline_season".to_owned())
            .and_then(Value::as_i64)
            .unwrap_or(i64::MAX);
        if abs_season > deadline {
            rec.fields
                .insert("status".to_owned(), Value::String("expired".to_owned()));
            report.expired_ids.push(qid.clone());
        }
    }
    report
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
