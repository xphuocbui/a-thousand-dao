//! Quest lifecycle service: accept, stage advance, deliver, abandon, deadline checks.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, PersonId, SectId};
use sim_data::{EventRecord, QuestRecord};
use sim_state::WorldDb;
use sim_world::{memories::record_memory, sects::members::change_standing};

use crate::quests::board::{peek_board_offer, take_from_board};
use crate::quests::generator::{QuestOffer, offer_to_fields};
use crate::quests::service_deadlines::apply_quest_tu_vi;
pub use crate::quests::service_deadlines::{
    QuestOrphanReport, abandon_quest, check_quest_deadlines, reconcile_quest_orphaning,
};
use crate::quests::service_offers::pay_quest_reward_conserved;
pub use crate::quests::service_offers::{accept_quest, ask_work};
use crate::quests::service_outcomes::{
    apply_adversary_death_at_knockout, apply_quest_outcomes, has_completed_offerer_standing_outcome,
};
use crate::quests::stage_events::{
    compute_unpaid_orphan_payout, finish_orphaned_quest_at_stage, pay_stage_rewards,
};
use crate::quests::stages::{
    consume_deliver_requirement, find_matching_item, stage_kind_at, stage_objective_met,
};
pub use crate::quests::stages::{
    mark_quest_stage_progress, on_arrive_place, on_defeat_npc, on_event_resolved,
    on_formation_crafted, on_greet_npc, on_item_crafted, on_mission_tick, submit_deliver,
};

/// Maximum concurrently accepted quests for a single actor (`quest_rules.json: active_cap = 3`).
const DEFAULT_MAX_ACTIVE_QUESTS: usize = 3;
/// Default attitude penalty on failed/abandoned quest (`quest_rules.json`).
const DEFAULT_FAIL_REL_FAILED: i64 = -15;
/// Default attitude penalty on lapsed/expired quest (`quest_rules.json`).
const DEFAULT_FAIL_REL_LAPSED: i64 = -8;
/// Floor preventing failed/lapsed quests from pushing NPCs into hostile (`quest_rules.json`).
pub(super) const DEFAULT_FAIL_REL_FLOOR: i64 = -29;

pub(super) fn rule_i64(key: &str, default: i64) -> i64 {
    crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get(&key.to_owned())
                .and_then(sim_data::DataVal::as_i64)
        })
        .unwrap_or(default)
}

pub(super) fn active_quest_cap() -> usize {
    usize::try_from(rule_i64("active_cap", DEFAULT_MAX_ACTIVE_QUESTS as i64).max(1))
        .unwrap_or(DEFAULT_MAX_ACTIVE_QUESTS)
}

pub(super) fn fail_rel_penalty(lapsed: bool) -> i64 {
    if lapsed {
        rule_i64("fail_relationship_lapsed", DEFAULT_FAIL_REL_LAPSED)
    } else {
        rule_i64("fail_relationship_failed", DEFAULT_FAIL_REL_FAILED)
    }
}

/// Allocates a monotonic quest offer sequence number persisted on `w_quest_seq`.
pub(crate) fn next_offer_seq(db: &mut WorldDb) -> i64 {
    let key = "w_quest_seq".to_owned();
    let mut rec = db.world.extras.get(&key).cloned().unwrap_or_default();
    let next = rec.get("seq").and_then(Value::as_i64).unwrap_or(0) + 1;
    rec.insert("id".to_owned(), Value::String(key.clone()));
    rec.insert("seq".to_owned(), json!(next));
    db.world.extras.insert(key, rec);
    next
}

/// Persists a generated direct person/sect offer into `db.quests` with `status: "offered"`
/// and `offer_expires_season = abs_season + offer_seasons` (`RC4B-P2-04`).
pub(crate) fn store_offered_quest(
    db: &mut WorldDb,
    actor_id: PersonId,
    offer: &QuestOffer,
    abs_season: i64,
) {
    let mut fields = offer_to_fields(offer);
    let offer_seasons = rule_i64("offer_seasons", 4).max(1);
    fields.insert("player_id".to_owned(), Value::String(actor_id.to_string()));
    fields.insert("status".to_owned(), Value::String("offered".to_owned()));
    fields.insert("stage".to_owned(), Value::Number(0.into()));
    fields.insert(
        "offered_season".to_owned(),
        Value::Number(abs_season.into()),
    );
    fields.insert(
        "offer_expires_season".to_owned(),
        Value::Number((abs_season + offer_seasons).into()),
    );
    db.quests.insert(
        offer.id.clone(),
        QuestRecord {
            id: offer.id.clone(),
            fields,
        },
    );
}

/// Quest mutation command mirroring `Command::QuestAction`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "action", rename_all = "snake_case")]
pub enum QuestAction {
    /// Accept a posted quest offer from `place_id` (or a direct `"offered"` record in `db.quests`).
    Accept { place_id: String, quest_id: String },
    /// Advance an active quest by one stage.
    AdvanceStage { quest_id: String },
    /// Deliver a completed quest and claim conserved rewards.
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
    /// New quest state string (`"active"`, `"completed"`, `"abandoned"`, `"expired"`, `"dropped"`).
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
            if let Some(out) = crate::quests::service_offers::accept_direct_offered_quest(
                db, actor_id, quest_id, abs_season,
            ) {
                return out;
            }
            let Some(offer) = peek_board_offer(db, place_id, quest_id) else {
                return refuse("quest_not_found", quest_id);
            };
            let out = accept_quest(db, actor_id, &offer, abs_season);
            if out.ok {
                let _ = take_from_board(db, place_id, quest_id);
            }
            out
        }
        QuestAction::AdvanceStage { quest_id } => advance_quest_stage(db, actor_id, quest_id),
        QuestAction::Deliver { quest_id } => deliver_quest(db, actor_id, quest_id, abs_season),
        QuestAction::Abandon { quest_id } => abandon_quest(db, actor_id, quest_id),
    }
}

pub(super) fn count_active_quests(db: &WorldDb, actor_str: &str) -> usize {
    db.quests
        .values()
        .filter(|q| {
            q.fields.get("player_id").and_then(Value::as_str) == Some(actor_str)
                && is_active_status(q.fields.get("status").and_then(Value::as_str).unwrap_or(""))
        })
        .count()
}

/// Advances an accepted quest owned by `actor_id` by one stage ONLY when the current stage's
/// objective is genuinely satisfied.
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
    let abs_season = crate::story_facts::abs_season_of_db(db);
    let deadline = rec_snap
        .fields
        .get("deadline_season")
        .and_then(Value::as_i64)
        .unwrap_or(i64::MAX);
    if abs_season >= deadline {
        return refuse("quest_expired", quest_id);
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
    let st_kind = stage_kind_at(&rec_snap, cur);
    if st_kind == "deliver"
        && let Some(err) = consume_deliver_requirement(db, actor_id, &rec_snap, cur, None)
    {
        return refuse(err, quest_id);
    }
    let stage_flag = format!("flag:{actor_id}|quest_stage_{quest_id}_{cur}");
    if st_kind == "craft"
        && db.event_store.get_flag(&stage_flag).is_none()
        && let Some(iid) = find_matching_item(db, actor_id, &rec_snap, cur, true, None)
        && let Some(it) = db.items.get_mut(iid)
    {
        it.extras.insert(
            "quest_craft_claimed_by".to_owned(),
            Value::String(quest_id.to_owned()),
        );
    }
    let Some(rec) = db.quests.get_mut(&quest_id.to_owned()) else {
        return refuse("quest_not_found", quest_id);
    };
    let next = (cur + 1).min(total.max(1));
    rec.fields
        .insert("stage".to_owned(), Value::Number(u64::from(next).into()));
    if let Some(next_title) = rec
        .fields
        .get("stages")
        .and_then(Value::as_array)
        .and_then(|arr| arr.get(next as usize))
        .and_then(|v| v.get("title"))
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty())
        .map(str::to_owned)
    {
        rec.fields
            .insert("objective".to_owned(), Value::String(next_title));
    }
    // Rule 17 (`RC16-4B-P2-05`): execute authored adversary `"death"` immediately at defeat knockout.
    if st_kind == "defeat" {
        let _ = apply_adversary_death_at_knockout(db, actor_id, &rec_snap, abs_season);
    }
    // Rule 10 (`RC15-4B-P0-02`): finishing the current stage of an `"orphaned"` quest completes it
    // immediately with proportional payout `floor(orphan_reward_share * unpaid * s_cur / s_rem)`.
    if status == "orphaned" {
        return finish_orphaned_quest_at_stage(db, actor_id, &rec_snap, cur, abs_season);
    }
    // Non-final stage pays its Formula A cash + `"material"` item share immediately (`RC15-4B-P1-05`).
    let stage_cash = if next < total {
        pay_stage_rewards(db, actor_id, &rec_snap, cur)
    } else {
        0.0
    };
    QuestActionOutcome {
        ok: true,
        quest_id: quest_id.to_owned(),
        stage: next,
        status,
        stones_paid: stage_cash,
        ..QuestActionOutcome::default()
    }
}

/// Delivers a quest whose `stage >= total_stages` and pays conserved rewards via `MoneyLedger`.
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
    let was_orphaned = status == "orphaned";
    let deadline = rec
        .fields
        .get("deadline_season")
        .and_then(Value::as_i64)
        .unwrap_or(i64::MAX);
    if abs_season >= deadline {
        let next_status = if was_orphaned { "dropped" } else { "expired" };
        if let Some(q) = db.quests.get_mut(&quest_id.to_owned()) {
            q.fields
                .insert("status".to_owned(), Value::String(next_status.to_owned()));
        }
        let src = rec
            .fields
            .get("source")
            .and_then(Value::as_str)
            .unwrap_or("person");
        let iss = rec
            .fields
            .get("issuer_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        let tpl = rec
            .fields
            .get("template_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        if src != "board" && !iss.is_empty() {
            let cd = rule_i64("reoffer_cooldown_default", 8);
            crate::quests::service_deadlines::record_reoffer_cooldown(db, iss, tpl, abs_season, cd);
            if !was_orphaned {
                crate::quests::service_deadlines::apply_quest_failure_penalty(
                    db,
                    iss,
                    fail_rel_penalty(true),
                );
            }
        }
        if !was_orphaned {
            let _ = apply_quest_outcomes(db, actor_id, &rec, "lapsed", abs_season);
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
        // Rule 10 (`RC15-4B-P0-02`): orphaned quest whose current stage is met completes at current stage.
        if was_orphaned && stage_objective_met(db, actor_id, &rec, stage as u32) {
            return advance_quest_stage(db, actor_id, quest_id);
        }
        return refuse("quest_incomplete", quest_id);
    }
    let req_place = rec
        .fields
        .get("place_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    let actor_loc = db
        .people
        .get(actor_id)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    if !req_place.is_empty() && actor_loc != req_place {
        return refuse("wrong_place", quest_id);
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
    let rare_reward = rec.fields.get("rare_reward").filter(|v| !v.is_null());
    let has_rare_reward = rare_reward.is_some()
        || rec
            .fields
            .get("has_rare_reward")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    let quest_kind = rec.fields.get("kind").and_then(Value::as_str).unwrap_or("");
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

    let is_defense_bounty = rec
        .fields
        .get("evergreen_defense_quest")
        .and_then(Value::as_bool)
        .unwrap_or(false)
        || rec.fields.get("template_id").and_then(Value::as_str)
            == Some("evergreen_beast_tide_defense");
    let crisis_reg = rec
        .fields
        .get("crisis_region_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let tpl_id = rec
        .fields
        .get("template_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let fact_id = rec
        .fields
        .get("fact_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let issuer_id = rec
        .fields
        .get("issuer_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let target_id = rec
        .fields
        .get("target_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    // Orphaned turn-in caps cash at `orphan_reward_share` (`0.50`) and suppresses rare/lasting gains (`RC4B-P1-04`, `RC15-4B-P0-02`).
    let has_stage_rewards = !was_orphaned
        && rec
            .fields
            .get("stages")
            .and_then(Value::as_array)
            .is_some_and(|arr| {
                arr.iter().any(|st| {
                    st.get("rewards")
                        .and_then(Value::as_array)
                        .is_some_and(|r| !r.is_empty())
                })
            });
    let paid = if was_orphaned {
        let effective_stones = compute_unpaid_orphan_payout(db, &rec, None);
        pay_quest_reward_conserved(db, actor_id, &rec, effective_stones)
    } else if has_stage_rewards {
        let mut total_paid = 0.0;
        for idx in 0..(total as u32) {
            total_paid += pay_stage_rewards(db, actor_id, &rec, idx);
        }
        total_paid
    } else {
        pay_quest_reward_conserved(db, actor_id, &rec, reward_stones)
    };
    let effective_tu_vi = if was_orphaned {
        0.0
    } else {
        apply_quest_tu_vi(db, actor_id, reward_tu_vi)
    };
    let effective_standing = if was_orphaned || has_completed_offerer_standing_outcome(&rec) {
        0.0
    } else {
        reward_standing
    };
    let _ = apply_quest_outcomes(
        db,
        actor_id,
        &rec,
        if was_orphaned {
            "orphaned_completed"
        } else {
            "completed"
        },
        abs_season,
    );
    let standing_bonus = if is_defense_bounty && effective_standing <= 0.0 && !was_orphaned {
        6.0
    } else {
        0.0
    };
    let contrib_bonus = if is_defense_bounty && !was_orphaned {
        35.0
    } else {
        0.0
    };
    if effective_standing + standing_bonus > 0.0 || contrib_bonus > 0.0 {
        let sid = quest_sect
            .parse::<SectId>()
            .ok()
            .or_else(|| db.people.get(actor_id).and_then(|p| p.parsed_sect_id()));
        if let Some(s) = sid {
            let _ = change_standing(
                db,
                s,
                actor_id,
                effective_standing + standing_bonus,
                contrib_bonus,
            );
        }
    }
    if is_defense_bounty && !crisis_reg.is_empty() {
        crate::evergreen::record_defense_bounty_completed(db, &crisis_reg, abs_season);
    }
    if let Some(p) = db.people.get_mut(actor_id) {
        let merit_gain = if is_defense_bounty { 25.0 } else { 15.0 };
        let cur = p
            .extras
            .get("merit")
            .and_then(Value::as_f64)
            .filter(|v| v.is_finite() && *v >= 0.0)
            .unwrap_or(0.0);
        p.extras.insert("merit".to_owned(), json!(cur + merit_gain));
        let life = p
            .extras
            .get("merit_lifetime")
            .and_then(Value::as_f64)
            .filter(|v| v.is_finite() && *v >= 0.0)
            .unwrap_or(0.0)
            .max(cur);
        p.extras
            .insert("merit_lifetime".to_owned(), json!(life + merit_gain));
    }
    let quest_source = rec
        .fields
        .get("source")
        .and_then(Value::as_str)
        .unwrap_or("person");
    let has_defeat_stage = rec
        .fields
        .get("stage_kinds")
        .and_then(Value::as_array)
        .is_some_and(|arr| arr.iter().any(|s| s.as_str() == Some("defeat")));
    let is_board_no_attitude = quest_source == "board"
        || rec.fields.get("offer_kind").and_then(Value::as_str) == Some("board")
        || rec.fields.get("board_no_attitude").and_then(Value::as_bool) == Some(true);
    if !was_orphaned
        && !is_board_no_attitude
        && !issuer_id.is_empty()
        && let Ok(ipid) = issuer_id.parse::<PersonId>()
        && let Some(npc) = db.people.get_mut(ipid)
        && npc.alive
    {
        let cur = crate::events::conditions_custom::attitude_of(npc);
        let gain = match quest_kind {
            "legendary" => 20,
            "major" => 14,
            "ordinary" => 8,
            _ => 5,
        };
        npc.attitude = Some(Value::Number((cur + gain).clamp(-100, 100).into()));
    }
    if !was_orphaned
        && quest_source != "board"
        && has_defeat_stage
        && !target_id.is_empty()
        && target_id != issuer_id
        && let Ok(tpid) = target_id.parse::<PersonId>()
        && let Some(tgt) = db.people.get_mut(tpid)
        && tgt.alive
    {
        let cur = crate::events::conditions_custom::attitude_of(tgt);
        tgt.attitude = Some(Value::Number((cur - 10).clamp(-100, 100).into()));
    }
    // Persist `<tpl_id>|<fact_id>` on board OR `w_quest_meta["spent_facts"]` for non-board (`RC504-P1-28`, `RC15-4B-P2-14`).
    if !tpl_id.is_empty() && !fact_id.is_empty() {
        let pair_key = format!("{tpl_id}|{fact_id}");
        if quest_source == "board" {
            if !req_place.is_empty()
                && let Some(board) = db.quest_boards.get_mut(&req_place.to_owned())
            {
                if !board.spent_pairs.is_object() {
                    board.spent_pairs = Value::Object(serde_json::Map::new());
                }
                if let Some(m) = board.spent_pairs.as_object_mut() {
                    m.insert(pair_key, Value::Bool(true));
                }
            }
        } else {
            let mut meta = db
                .world
                .extras
                .get("w_quest_meta")
                .cloned()
                .unwrap_or_default();
            let mut spent = meta
                .get("spent_facts")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            let inserted = spent.insert(pair_key.clone(), Value::Bool(true)).is_none();
            meta.insert("spent_facts".to_owned(), Value::Object(spent));
            if inserted {
                let mut order = meta
                    .get("spent_facts_order")
                    .and_then(Value::as_array)
                    .cloned()
                    .unwrap_or_default();
                order.push(Value::String(pair_key));
                meta.insert("spent_facts_order".to_owned(), Value::Array(order));
            }
            db.world.extras.insert("w_quest_meta".to_owned(), meta);
        }
    }
    // Skip global `cd::<tpl_id>` on board quests so one board never locks out all boards (`RC6-04-P1-20`).
    if quest_source != "board" && !issuer_id.is_empty() && !tpl_id.is_empty() {
        let cd_default = rule_i64("reoffer_cooldown_default", 8);
        crate::quests::service_deadlines::record_reoffer_cooldown(
            db, &issuer_id, &tpl_id, abs_season, cd_default,
        );
    }
    if has_rare_reward && !was_orphaned {
        crate::quests::rewards::grant_rare_quest_reward(
            db,
            actor_id,
            quest_id,
            quest_kind,
            &title,
            rare_reward,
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
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        let tp = crate::quests::l10n_overlay::quest_completed_text_params(db, &rec, &title, false);
        let text_en = tp
            .get("en")
            .and_then(Value::as_str)
            .map_or_else(|| format!("Completed quest: {title}"), str::to_owned);
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: abs_season / 4,
                season: abs_season.rem_euclid(4),
                event_type: Some("quest_completed".to_owned()),
                kind: Some(quest_kind.to_owned()),
                text: text_en,
                text_params: Some(tp),
                people: vec![Value::String(actor_str)],
                data: Some(json!({ "quest_id": quest_id, "stones_paid": paid })),
                ..EventRecord::default()
            },
        );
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
        tu_vi_gained: effective_tu_vi,
        reason: String::new(),
    }
}

pub(super) fn is_active_status(status: &str) -> bool {
    matches!(status, "active" | "accepted" | "open" | "orphaned")
}

pub(super) fn refuse(reason: &str, quest_id: &str) -> QuestActionOutcome {
    QuestActionOutcome {
        ok: false,
        reason: reason.to_owned(),
        quest_id: quest_id.to_owned(),
        ..QuestActionOutcome::default()
    }
}
