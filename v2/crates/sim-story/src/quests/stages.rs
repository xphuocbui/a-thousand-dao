//! Quest stage objective evaluation, item consumption, and gameplay completion hooks.

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId, SectId};
use sim_data::{ItemRecord, QuestRecord};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use crate::quests::service::{QuestActionOutcome, advance_quest_stage, is_active_status, refuse};
pub use crate::quests::stage_events::{
    QuestStageEventOutcome, on_event_resolved, on_event_resolved_with_story, trigger_stage_event,
};
pub(super) use crate::quests::stage_items::resolve_market_sect_for_place;
use crate::quests::stage_items::{deliver_linh_thach_cost, is_item_protected_or_bound};

pub(super) fn stage_meta_at(rec: &QuestRecord, stage_idx: u32) -> Option<&Value> {
    rec.fields
        .get("stages")
        .and_then(Value::as_array)
        .and_then(|arr| arr.get(stage_idx as usize))
}

pub(super) fn stage_kind_at(rec: &QuestRecord, stage_idx: u32) -> String {
    stage_meta_at(rec, stage_idx)
        .and_then(|v| v.get("kind"))
        .and_then(Value::as_str)
        .or_else(|| {
            rec.fields
                .get("stage_kinds")
                .and_then(Value::as_array)
                .and_then(|arr| arr.get(stage_idx as usize))
                .and_then(Value::as_str)
        })
        .unwrap_or("")
        .to_owned()
}

pub(super) fn stage_place_at(rec: &QuestRecord, stage_idx: u32) -> String {
    stage_meta_at(rec, stage_idx)
        .and_then(|v| v.get("place_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or_else(|| rec.fields.get("place_id").and_then(Value::as_str))
        .unwrap_or("")
        .to_owned()
}

pub(super) fn stage_target_at(rec: &QuestRecord, stage_idx: u32) -> String {
    stage_meta_at(rec, stage_idx)
        .and_then(|v| v.get("target_id"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned()
}

fn item_matches_stage(
    actor: Option<&sim_data::PersonRecord>,
    it: &ItemRecord,
    actor_str: &str,
    item_class: &str,
    quality_min: u32,
    accepted_season: i64,
    require_crafted_after_accept: bool,
) -> bool {
    if is_item_protected_or_bound(actor, it, true) {
        return false;
    }
    if !item_class.is_empty()
        && item_class != "linh_thach"
        && it.kind.as_deref() != Some(item_class)
    {
        return false;
    }
    let q = it
        .quality
        .as_ref()
        .and_then(Value::as_i64)
        .or(it.grade)
        .unwrap_or(0)
        .max(0) as u32;
    if q < quality_min {
        return false;
    }
    if require_crafted_after_accept {
        if it.extras.contains_key("quest_craft_claimed_by") {
            return false;
        }
        // Strictly require `crafted_season >= accepted_season` (reject pre-existing items with missing stamp).
        let Some(cs) = it.extras.get("crafted_season").and_then(Value::as_i64) else {
            return false;
        };
        if cs < accepted_season {
            return false;
        }
        if let Some(cb) = it.extras.get("crafted_by").and_then(Value::as_str)
            && !cb.is_empty()
            && cb != actor_str
        {
            return false;
        }
    }
    true
}

pub(super) fn find_matching_item(
    db: &WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
    stage_idx: u32,
    require_crafted_after_accept: bool,
    explicit_item: Option<&str>,
) -> Option<ItemId> {
    let st = stage_meta_at(rec, stage_idx);
    let item_class = st
        .and_then(|v| v.get("item_class"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let quality_min = st
        .and_then(|v| v.get("quality_min"))
        .and_then(Value::as_u64)
        .unwrap_or(0) as u32;
    let accepted_season = rec
        .fields
        .get("accepted_season")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let fallback_class = if require_crafted_after_accept && item_class.is_empty() {
        ""
    } else {
        item_class
    };
    let actor_str = actor_id.to_string();
    let actor_rec = db.people.get(actor_id);
    for &iid in db.items_by_owner(&actor_str) {
        if let Some(want) = explicit_item
            && iid.to_string() != want
        {
            continue;
        }
        let Some(it) = db.items.get(iid) else {
            continue;
        };
        if require_crafted_after_accept
            && fallback_class.is_empty()
            && !matches!(it.kind.as_deref(), Some("pill" | "artifact" | "talisman"))
        {
            continue;
        }
        if item_matches_stage(
            actor_rec,
            it,
            &actor_str,
            fallback_class,
            quality_min,
            accepted_season,
            require_crafted_after_accept,
        ) {
            return Some(iid);
        }
    }
    None
}

fn deliver_recipient_holder(db: &WorldDb, rec: &QuestRecord, stage_idx: u32) -> Option<Holder> {
    // Prefer living stage `target_id` over `issuer_id` (`RC6-04-P2-17`).
    let st_target = stage_target_at(rec, stage_idx);
    if !st_target.is_empty()
        && let Ok(pid) = st_target.parse::<PersonId>()
        && db.people.get(pid).is_some_and(|p| p.alive)
    {
        return Some(Holder::Npc(pid));
    }
    if let Some(iss_s) = rec
        .fields
        .get("issuer_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        && let Ok(pid) = iss_s.parse::<PersonId>()
        && db.people.get(pid).is_some_and(|p| p.alive)
    {
        return Some(Holder::Npc(pid));
    }
    if let Some(sec_s) = rec
        .fields
        .get("sect_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        && let Ok(sid) = sec_s.parse::<SectId>()
        && db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
    {
        return Some(Holder::Sect(sid));
    }
    let place_id = rec
        .fields
        .get("place_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    resolve_market_sect_for_place(db, place_id).map(|mk| Holder::Pool(MarketKey(mk)))
}

pub(super) fn consume_deliver_requirement(
    db: &mut WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
    stage_idx: u32,
    explicit_item: Option<&str>,
) -> Option<&'static str> {
    let stage_flag = format!("flag:{actor_id}|quest_stage_{}_{}", rec.id, stage_idx);
    if db.event_store.get_flag(&stage_flag).is_some() {
        return None;
    }
    let st = stage_meta_at(rec, stage_idx);
    let item_class = st
        .and_then(|v| v.get("item_class"))
        .and_then(Value::as_str)
        .unwrap_or("");
    if item_class == "linh_thach" {
        let cost = deliver_linh_thach_cost(db, rec, st);
        let holder = if db.ledger.player_id() == Some(actor_id) {
            Holder::Player
        } else {
            Holder::Npc(actor_id)
        };
        if db.ledger.balance(&holder) + 1e-9 < cost {
            return Some("insufficient_stones");
        }
        // Conserve delivered stones via living stage target -> issuer -> sect -> resolved market pool; burn explicitly if none (`RC04-P1-26`, `RC6-04-P2-17`).
        let cause = MoneyCause::Moved("quest_deliver".to_owned());
        if let Some(to) = deliver_recipient_holder(db, rec, stage_idx) {
            if to != holder {
                let Ok(paid) = db.ledger.transfer(&holder, &to, cost, &cause) else {
                    return Some("transfer_failed");
                };
                if paid + 1e-9 < cost {
                    return Some("insufficient_stones");
                }
            }
        } else if db
            .ledger
            .burn(
                &holder,
                cost,
                &MoneyCause::Custom("quest_deliver".to_owned()),
            )
            .is_err()
        {
            return Some("transfer_failed");
        }
        return None;
    }
    let Some(iid) = find_matching_item(db, actor_id, rec, stage_idx, false, explicit_item) else {
        return Some("objective_not_met");
    };
    let st_target = stage_target_at(rec, stage_idx);
    let recipient = (!st_target.is_empty())
        .then_some(st_target.as_str())
        .filter(|s| {
            s.parse::<PersonId>()
                .ok()
                .and_then(|pid| db.people.get(pid))
                .is_some_and(|p| p.alive)
        })
        .or_else(|| {
            rec.fields
                .get("issuer_id")
                .and_then(Value::as_str)
                .filter(|s| {
                    !s.is_empty()
                        && s.parse::<PersonId>()
                            .ok()
                            .and_then(|pid| db.people.get(pid))
                            .is_some_and(|p| p.alive)
                })
        })
        .map(str::to_owned);
    let qty = db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0);
    if qty > 1.0 + 1e-6 {
        if let Some(rec_owner) = recipient {
            // Allocate & validate ItemId BEFORE decrementing `it.qty` (`RC04-P3-02`, `RC504-P0-14`).
            let Some(new_iid) = ItemId::from_u32(db.alloc_id("items")) else {
                return Some("item_alloc_failed");
            };
            if let Some(mut unit) = db.items.get(iid).cloned() {
                if let Some(it) = db.items.get_mut(iid) {
                    it.qty = Some(qty - 1.0);
                }
                unit.id = new_iid.to_string();
                unit.owner_id = Some(rec_owner);
                unit.qty = Some(1.0);
                db.upsert_item(new_iid, unit);
            }
        } else if let Some(it) = db.items.get_mut(iid) {
            it.qty = Some(qty - 1.0);
        }
        return None;
    }
    if let Some(rec_owner) = recipient {
        let _ = db.set_item_owner(iid, Some(rec_owner));
    } else {
        // Delete consumed items for board quests / dead issuers so no orphan unowned rows linger.
        let _ = db.remove_item(iid);
    }
    None
}

pub(super) fn stage_objective_met(
    db: &WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
    stage_idx: u32,
) -> bool {
    let stage_kind = stage_kind_at(rec, stage_idx);
    let stage_flag = format!("flag:{actor_id}|quest_stage_{}_{}", rec.id, stage_idx);
    if db.event_store.get_flag(&stage_flag).is_some() {
        return true;
    }
    let Some(actor) = db.people.get(actor_id) else {
        return false;
    };
    let actor_loc = actor.location_id.as_deref().unwrap_or("");
    let quest_place = stage_place_at(rec, stage_idx);
    let stage_target = stage_target_at(rec, stage_idx);
    match stage_kind.as_str() {
        // Require explicit combat progress flag (`on_defeat_npc`); natural death never completes defeat (`RC04-P1-24`).
        "defeat" => false,
        // NPC-visit stages require `on_greet_npc` flag; pure place-visit passes on co-location.
        "visit" => stage_target.is_empty() && !quest_place.is_empty() && actor_loc == quest_place,
        "deliver" => {
            let at_place = quest_place.is_empty() || actor_loc == quest_place;
            if !at_place {
                return false;
            }
            let st = stage_meta_at(rec, stage_idx);
            if st.and_then(|v| v.get("item_class")).and_then(Value::as_str) == Some("linh_thach") {
                let cost = deliver_linh_thach_cost(db, rec, st);
                let holder = if db.ledger.player_id() == Some(actor_id) {
                    Holder::Player
                } else {
                    Holder::Npc(actor_id)
                };
                return db.ledger.balance(&holder) + 1e-9 >= cost;
            }
            find_matching_item(db, actor_id, rec, stage_idx, false, None).is_some()
        }
        "reach" => crate::quests::stage_items::is_reach_stage_met(
            actor,
            rec,
            stage_meta_at(rec, stage_idx),
        ),
        "craft" => find_matching_item(db, actor_id, rec, stage_idx, true, None).is_some(),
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

pub(super) fn active_quests_for(
    db: &WorldDb,
    actor_id: PersonId,
) -> Vec<(String, u32, String, String, String, String)> {
    let actor_str = actor_id.to_string();
    let abs_season = crate::story_facts::abs_season_of_db(db);
    db.quests
        .iter()
        .filter_map(|(qid, rec)| {
            if rec.fields.get("player_id").and_then(Value::as_str) != Some(actor_str.as_str()) {
                return None;
            }
            let status = rec
                .fields
                .get("status")
                .and_then(Value::as_str)
                .unwrap_or("");
            if !is_active_status(status) {
                return None;
            }
            // Enforce `abs_season < deadline_season` before hook advancement (`RC4B-P3-02`).
            let deadline = rec
                .fields
                .get("deadline_season")
                .and_then(Value::as_i64)
                .unwrap_or(i64::MAX);
            if abs_season >= deadline {
                return None;
            }
            let cur = rec.fields.get("stage").and_then(Value::as_u64).unwrap_or(0) as u32;
            let kind = stage_kind_at(rec, cur);
            let place = stage_place_at(rec, cur);
            let st_target = stage_target_at(rec, cur);
            let q_target = rec
                .fields
                .get("target_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            Some((qid.clone(), cur, kind, place, st_target, q_target))
        })
        .collect()
}

/// Arrival hook (v1 `on_arrive_place`): advances matching active `"visit"` stages at `place_id`.
/// Checks stage-level `target_id` so bounty `["visit", "defeat"]` stage 0 clears on arrival!
pub fn on_arrive_place(db: &mut WorldDb, actor_id: PersonId, place_id: &str) -> Vec<String> {
    let mut advanced = Vec::new();
    for (qid, cur, kind, q_place, st_target, _) in active_quests_for(db, actor_id) {
        if kind == "visit" && st_target.is_empty() && (q_place.is_empty() || q_place == place_id) {
            mark_quest_stage_progress(db, actor_id, &qid, cur);
            if advance_quest_stage(db, actor_id, &qid).ok {
                advanced.push(qid);
            }
        }
    }
    advanced
}

/// Greeting hook (v1 `on_greet_npc`): advances active `"visit"` stages targeting `npc_id`
/// strictly matching stage-level `st_target` (never falling back to quest-level `q_target`, `RC4B-P2-05`).
pub fn on_greet_npc(db: &mut WorldDb, actor_id: PersonId, npc_id: PersonId) -> Vec<String> {
    let n_str = npc_id.to_string();
    let mut advanced = Vec::new();
    for (qid, cur, kind, _, st_target, _) in active_quests_for(db, actor_id) {
        if kind == "visit" && !st_target.is_empty() && st_target == n_str {
            mark_quest_stage_progress(db, actor_id, &qid, cur);
            if advance_quest_stage(db, actor_id, &qid).ok {
                advanced.push(qid);
            }
        }
    }
    advanced
}

/// Combat-win hook: advances active `"defeat"` stages targeting `npc_id`.
pub fn on_defeat_npc(db: &mut WorldDb, actor_id: PersonId, npc_id: PersonId) -> Vec<String> {
    let n_str = npc_id.to_string();
    let mut advanced = Vec::new();
    for (qid, cur, kind, _, st_target, q_target) in active_quests_for(db, actor_id) {
        let want = if !st_target.is_empty() {
            st_target
        } else {
            q_target
        };
        if kind == "defeat" && want == n_str {
            mark_quest_stage_progress(db, actor_id, &qid, cur);
            if advance_quest_stage(db, actor_id, &qid).ok {
                advanced.push(qid);
            }
        }
    }
    advanced
}

/// Explicit item hand-in for a `"deliver"` stage (`v1 submit_deliver`).
/// Validates owner, active status, and location BEFORE consuming items or transferring stones!
pub fn submit_deliver(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
    item_id: Option<&str>,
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
    if status == "completed" {
        return refuse("quest_already_complete", quest_id);
    }
    if !is_active_status(status) {
        return refuse("quest_not_active", quest_id);
    }
    let abs_season = crate::story_facts::abs_season_of_db(db);
    let deadline = rec
        .fields
        .get("deadline_season")
        .and_then(Value::as_i64)
        .unwrap_or(i64::MAX);
    if abs_season >= deadline {
        return refuse("quest_expired", quest_id);
    }
    let cur = rec.fields.get("stage").and_then(Value::as_u64).unwrap_or(0) as u32;
    let total = rec
        .fields
        .get("total_stages")
        .and_then(Value::as_u64)
        .unwrap_or(1) as u32;
    // Return `"stage_not_deliver"` when `cur >= total` so `story_ops.rs` falls through to `QuestAction::Deliver` (`RC4B-P0-01`).
    if cur >= total || stage_kind_at(&rec, cur) != "deliver" {
        return refuse("stage_not_deliver", quest_id);
    }
    let req_place = stage_place_at(&rec, cur);
    let actor_loc = db
        .people
        .get(actor_id)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    if !req_place.is_empty() && actor_loc != req_place {
        return refuse("wrong_place", quest_id);
    }
    if let Some(err) = consume_deliver_requirement(db, actor_id, &rec, cur, item_id) {
        return refuse(err, quest_id);
    }
    mark_quest_stage_progress(db, actor_id, quest_id, cur);
    advance_quest_stage(db, actor_id, quest_id)
}

/// Stamps crafting provenance (verifying ownership) and advances matching `"craft"` stages.
pub fn on_item_crafted(
    db: &mut WorldDb,
    actor_id: PersonId,
    item_id: ItemId,
    abs_season: i64,
) -> Vec<String> {
    let actor_str = actor_id.to_string();
    let owned = db
        .items
        .get(item_id)
        .is_some_and(|it| it.owner_id.as_deref() == Some(actor_str.as_str()));
    if !owned {
        return Vec::new();
    }
    let eff_season = if abs_season < 0 {
        crate::story_facts::abs_season_of_db(db)
    } else {
        abs_season
    };
    if let Some(it) = db.items.get_mut(item_id) {
        it.extras.insert(
            "crafted_season".to_owned(),
            Value::Number(eff_season.into()),
        );
        it.extras
            .insert("crafted_by".to_owned(), Value::String(actor_str));
    }
    let item_str = item_id.to_string();
    let mut advanced = Vec::new();
    for (qid, cur, kind, _, _, _) in active_quests_for(db, actor_id) {
        if kind != "craft" {
            continue;
        }
        // Reject overdue craft quests before claiming `quest_craft_claimed_by` (`RC4B-P3-02`).
        let deadline = db
            .quests
            .get(&qid)
            .and_then(|rec| rec.fields.get("deadline_season"))
            .and_then(Value::as_i64)
            .unwrap_or(i64::MAX);
        if eff_season >= deadline {
            continue;
        }
        let matches = db.quests.get(&qid).is_some_and(|rec| {
            find_matching_item(db, actor_id, rec, cur, true, Some(&item_str)).is_some()
        });
        if matches {
            mark_quest_stage_progress(db, actor_id, &qid, cur);
            if advance_quest_stage(db, actor_id, &qid).ok {
                // Stamp claim only after stage advance succeeds (`RC04-P1-25`, `RC04-P3-07`).
                if let Some(it) = db.items.get_mut(item_id) {
                    it.extras.insert(
                        "quest_craft_claimed_by".to_owned(),
                        Value::String(qid.clone()),
                    );
                }
                advanced.push(qid);
            }
        }
    }
    advanced
}

/// Advances active, non-overdue `"craft"` quest stages whose `item_class == "formation"`
/// when `actor_id` completes an abode formation build or combat formation diagram raise
/// (`RC17-4B-03`, `IC-W17-M2-06`). Returns the list of advanced quest IDs.
pub fn on_formation_crafted(db: &mut WorldDb, actor_id: PersonId, abs_season: i64) -> Vec<String> {
    if db.people.get(actor_id).is_some_and(|p| !p.alive) {
        return Vec::new();
    }
    let eff_season = if abs_season < 0 {
        crate::story_facts::abs_season_of_db(db)
    } else {
        abs_season
    };
    let mut advanced = Vec::new();
    for (qid, cur, kind, _, _, _) in active_quests_for(db, actor_id) {
        if kind != "craft" {
            continue;
        }
        let deadline = db
            .quests
            .get(&qid)
            .and_then(|rec| rec.fields.get("deadline_season"))
            .and_then(Value::as_i64)
            .unwrap_or(i64::MAX);
        if eff_season >= deadline {
            continue;
        }
        let is_formation = db.quests.get(&qid).is_some_and(|rec| {
            stage_meta_at(rec, cur)
                .and_then(|v| v.get("item_class"))
                .and_then(Value::as_str)
                == Some("formation")
        });
        if is_formation {
            mark_quest_stage_progress(db, actor_id, &qid, cur);
            if advance_quest_stage(db, actor_id, &qid).ok {
                advanced.push(qid);
            }
        }
    }
    advanced
}

/// Runs one tick of a `"mission"` stage deriving `abs_season` from `w_clock` (3-arg cross-crate wrapper).
pub fn on_mission_tick(db: &mut WorldDb, actor_id: PersonId, quest_id: &str) -> QuestActionOutcome {
    let abs_season = crate::story_facts::abs_season_of_db(db);
    on_mission_tick_at(db, actor_id, quest_id, abs_season)
}

/// Runs one tick of a `"mission"` stage enforcing `last_mission_season < abs_season` (`RC04-P1-28`, `RC6-04-P1-17`).
pub fn on_mission_tick_at(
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
    let abs_season = if abs_season < 0 {
        crate::story_facts::abs_season_of_db(db)
    } else {
        abs_season
    };
    let deadline = rec
        .fields
        .get("deadline_season")
        .and_then(Value::as_i64)
        .unwrap_or(i64::MAX);
    if abs_season >= deadline {
        return refuse("quest_expired", quest_id);
    }
    let cur = rec.fields.get("stage").and_then(Value::as_u64).unwrap_or(0) as u32;
    if stage_kind_at(&rec, cur) != "mission" {
        return refuse("stage_not_mission", quest_id);
    }
    let last_ms = stage_meta_at(&rec, cur)
        .and_then(|v| v.get("last_mission_season"))
        .and_then(Value::as_i64)
        .unwrap_or(-999_999);
    if last_ms >= abs_season {
        return refuse("mission_already_worked_this_season", quest_id);
    }
    let presence = stage_meta_at(&rec, cur)
        .and_then(|v| v.get("presence"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let req_place = stage_place_at(&rec, cur);
    let actor_loc = db
        .people
        .get(actor_id)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    if presence == "field" && !req_place.is_empty() && actor_loc != req_place {
        return refuse("wrong_place", quest_id);
    }
    let seasons_needed = stage_meta_at(&rec, cur)
        .and_then(|v| v.get("seasons"))
        .and_then(Value::as_u64)
        .unwrap_or(1)
        .max(1);
    let prev_done = stage_meta_at(&rec, cur)
        .and_then(|v| v.get("seasons_done"))
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let next_done = prev_done + 1;
    if let Some(qmut) = db.quests.get_mut(&quest_id.to_owned())
        && let Some(Value::Array(arr)) = qmut.fields.get_mut("stages")
        && let Some(st_obj) = arr.get_mut(cur as usize).and_then(Value::as_object_mut)
    {
        st_obj.insert("seasons_done".to_owned(), json!(next_done));
        st_obj.insert("last_mission_season".to_owned(), json!(abs_season));
    }
    if next_done < seasons_needed {
        return QuestActionOutcome {
            ok: true,
            quest_id: quest_id.to_owned(),
            stage: cur,
            status: status.to_owned(),
            ..QuestActionOutcome::default()
        };
    }
    mark_quest_stage_progress(db, actor_id, quest_id, cur);
    advance_quest_stage(db, actor_id, quest_id)
}
