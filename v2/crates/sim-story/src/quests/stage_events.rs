//! Quest `"event"` stage activation (`trigger_stage_event`) and event-resolution hooks
//! extracted from `quests::stages` (`RC6-04-P0-04`, `IC-M2-06`).

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, OrdMap, PersonId};
use sim_data::{EventRecord, QuestRecord};
use sim_state::WorldDb;
use sim_world::memories::record_memory;

use crate::events::stories::{ChoiceOutcome, EventChoice, LiveEvent};
use crate::quests::rewards::{grant_stage_reward_item, stage_seasons_val};
use crate::quests::service::{QuestActionOutcome, advance_quest_stage, is_active_status, rule_i64};
use crate::quests::service_deadlines::{
    compute_orphan_payout, person_is_alive, stage_effective_target,
};
use crate::quests::service_offers::pay_quest_reward_conserved;
use crate::quests::service_outcomes::apply_quest_outcomes;
use crate::quests::stages::{
    active_quests_for, find_matching_item, mark_quest_stage_progress, stage_kind_at, stage_meta_at,
    stage_objective_met, stage_place_at, stage_target_at,
};

/// Outcome of triggering an active `"event"` quest stage (`IC-M2-06`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct QuestStageEventOutcome {
    /// True when the event stage was triggered cleanly.
    pub ok: bool,
    /// Current quest status (`"active"`, `"orphaned"`, ...).
    pub status: String,
    /// Current zero-based quest stage index.
    pub stage: usize,
    /// Refusal reason when `ok == false`.
    pub reason: String,
    /// `LiveEvent`-compatible JSON payload stamped with top-level `"quest_id"`, mirrored to
    /// `db.world.extras["pending_event"]`.
    pub pending_event: Option<Value>,
}

fn refuse_stage_event(reason: &str, status: &str, stage: usize) -> QuestStageEventOutcome {
    QuestStageEventOutcome {
        ok: false,
        status: status.to_owned(),
        stage,
        reason: reason.to_owned(),
        pending_event: None,
    }
}

/// Activates an active `"event"` quest stage (`quest_service.gd:745-780`, `RC6-04-P0-04`),
/// validating actor liveness, ownership, active status, deadline, stage kind, and co-location,
/// then synthesizing a `LiveEvent`-compatible JSON payload stamped with top-level `"quest_id"`
/// and mirroring it into `db.world.extras["pending_event"]`.
pub fn trigger_stage_event(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: &str,
    abs_season: i64,
) -> QuestStageEventOutcome {
    // Refuse upfront when an unresolved event is already pending (`RC4B-P1-09`, `IC-W14-M2-01`).
    if crate::events::pulse::has_pending_event_in_world(db) {
        let (st, cur) = db
            .quests
            .get(&quest_id.to_owned())
            .map_or(("", 0usize), |q| {
                (
                    q.fields.get("status").and_then(Value::as_str).unwrap_or(""),
                    q.fields.get("stage").and_then(Value::as_u64).unwrap_or(0) as usize,
                )
            });
        return refuse_stage_event("event_waiting", st, cur);
    }
    let Some(actor) = db.people.get(actor_id) else {
        return refuse_stage_event("actor_not_found", "", 0);
    };
    if !actor.alive {
        return refuse_stage_event("actor_dead", "", 0);
    }
    let actor_loc = actor.location_id.clone().unwrap_or_default();
    let actor_str = actor_id.to_string();
    let Some(rec) = db.quests.get(&quest_id.to_owned()).cloned() else {
        return refuse_stage_event("quest_not_found", "", 0);
    };
    if rec.fields.get("player_id").and_then(Value::as_str) != Some(actor_str.as_str()) {
        return refuse_stage_event("not_quest_owner", "", 0);
    }
    let status = rec
        .fields
        .get("status")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let cur_u32 = rec.fields.get("stage").and_then(Value::as_u64).unwrap_or(0) as u32;
    let cur = cur_u32 as usize;
    if !is_active_status(&status) {
        return refuse_stage_event("quest_not_active", &status, cur);
    }
    let eff_season = if abs_season < 0 {
        crate::story_facts::abs_season_of_db(db)
    } else {
        abs_season
    };
    let deadline = rec
        .fields
        .get("deadline_season")
        .and_then(Value::as_i64)
        .unwrap_or(i64::MAX);
    if eff_season >= deadline {
        return refuse_stage_event("quest_expired", &status, cur);
    }
    let total = rec
        .fields
        .get("total_stages")
        .and_then(Value::as_u64)
        .unwrap_or(1) as u32;
    if cur_u32 >= total {
        return refuse_stage_event("quest_already_complete", &status, cur);
    }
    if stage_kind_at(&rec, cur_u32) != "event" {
        return refuse_stage_event("stage_not_event", &status, cur);
    }
    let req_place = stage_place_at(&rec, cur_u32);
    if !req_place.is_empty() && actor_loc != req_place {
        return refuse_stage_event("wrong_place", &status, cur);
    }

    let st = stage_meta_at(&rec, cur_u32);
    let stage_ev_id = st
        .and_then(|s| s.get("event_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| format!("qev_{quest_id}_{cur}"));
    let quest_title = rec
        .fields
        .get("title")
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty())
        .unwrap_or(quest_id);
    let stage_title = st
        .and_then(|s| s.get("title"))
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty())
        .unwrap_or(quest_title)
        .to_owned();
    let stage_text = st
        .and_then(|s| s.get("text"))
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty())
        .or_else(|| {
            rec.fields
                .get("objective")
                .and_then(Value::as_str)
                .filter(|s| !s.trim().is_empty())
        })
        .unwrap_or(&stage_title)
        .to_owned();
    let npc_id = {
        let st_tgt = stage_target_at(&rec, cur_u32);
        if !st_tgt.is_empty() {
            st_tgt
        } else {
            rec.fields
                .get("issuer_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned()
        }
    };
    let sect_id = rec
        .fields
        .get("sect_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let place_id = if !req_place.is_empty() {
        req_place
    } else {
        actor_loc
    };

    // Materialize authored template from cached `TemplateLibrary` when `stage.event_id` resolves;
    // keep the synthetic `"Proceed"` stub strictly as fallback (`RC15-4B-P3-05`, ADR-0007).
    let authored_ev_id = st
        .and_then(|s| s.get("event_id"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty());
    let live = if let Some(ev_key) = authored_ev_id
        && let Some(lib) = crate::data_cache::get_cached_template_library()
        && let Some(tpl) = lib.get_event(ev_key)
    {
        let mut mat = crate::events::materialize::materialize_event(
            db, tpl, &actor_str, &npc_id, "", "quest", "",
        );
        mat.source = "quest".to_owned();
        if mat.source_domain.is_empty() {
            mat.source_domain = "quests".to_owned();
        }
        if mat.place_id.is_empty() {
            mat.place_id = place_id.clone();
        }
        if mat.sect_id.is_empty() {
            mat.sect_id = sect_id;
        }
        mat
    } else {
        LiveEvent {
            template_id: stage_ev_id.clone(),
            source: "quest".to_owned(),
            source_domain: "quests".to_owned(),
            root_id: actor_str,
            npc_id,
            place_id: place_id.clone(),
            sect_id,
            title: stage_title,
            text: stage_text.clone(),
            choices: vec![EventChoice {
                id: "choice_0".to_owned(),
                label: "Proceed".to_owned(),
                orig_idx: 0,
                on_success: ChoiceOutcome {
                    text: stage_text,
                    effects: Vec::new(),
                },
                ..EventChoice::default()
            }],
            ..LiveEvent::default()
        }
    };

    let mut payload = serde_json::to_value(&live).unwrap_or_else(|_| json!({}));
    if let Some(obj) = payload.as_object_mut() {
        obj.insert(
            "id".to_owned(),
            Value::String(format!("qev_{quest_id}_{cur}")),
        );
        obj.insert("quest_id".to_owned(), Value::String(quest_id.to_owned()));
        obj.insert("stage".to_owned(), json!(cur));
        obj.insert("stage_idx".to_owned(), json!(cur));
        crate::quests::l10n_overlay::stamp_quest_event_subs(db, &rec, obj);
        if let Some(Value::Array(arr)) = obj.get_mut("choices") {
            for (idx, item) in arr.iter_mut().enumerate() {
                if let Some(ch) = item.as_object_mut() {
                    let cid = ch
                        .get("id")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map_or_else(|| format!("choice_{idx}"), str::to_owned);
                    ch.insert("id".to_owned(), Value::String(cid));
                    let locked = ch.get("locked").and_then(Value::as_bool).unwrap_or(false);
                    ch.insert("disabled".to_owned(), Value::Bool(locked));
                }
            }
        }
    }

    // Mirror to `db.world.extras["pending_event"]` matching `events::pulse::store_pending_event`.
    let mut pending_map = OrdMap::new();
    pending_map.insert("event".to_owned(), payload.clone());
    if let Some(obj) = payload.as_object() {
        for (k, v) in obj {
            pending_map.insert(k.clone(), v.clone());
        }
    }
    db.world
        .extras
        .insert("pending_event".to_owned(), pending_map);

    QuestStageEventOutcome {
        ok: true,
        status,
        stage: cur,
        reason: String::new(),
        pending_event: Some(payload),
    }
}

/// Event-resolution hook (3-arg cross-crate signature kept): refuses `None` wildcard advancement
/// against explicit `event_id`/`event_tag` stages (`RC04-P1-28`).
pub fn on_event_resolved(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_id: Option<&str>,
) -> Vec<String> {
    on_event_resolved_with_story(db, actor_id, quest_id, None)
}

/// Extended event-resolution hook matching `quest_id` OR `event_template_id` against active `"event"` stages.
pub fn on_event_resolved_with_story(
    db: &mut WorldDb,
    actor_id: PersonId,
    quest_or_event_id: Option<&str>,
    event_template_id: Option<&str>,
) -> Vec<String> {
    if quest_or_event_id.is_none() && event_template_id.is_none() {
        return Vec::new();
    }
    let actor_loc = db
        .people
        .get(actor_id)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("")
        .to_owned();
    let mut advanced = Vec::new();
    for (qid, cur, kind, q_place, _, _) in active_quests_for(db, actor_id) {
        if kind != "event" {
            continue;
        }
        if !q_place.is_empty() && actor_loc != q_place {
            continue;
        }
        let (stage_ev_id, stage_ev_tag) = db
            .quests
            .get(&qid)
            .and_then(|r| stage_meta_at(r, cur))
            .map(|s| {
                (
                    s.get("event_id").and_then(Value::as_str).unwrap_or(""),
                    s.get("event_tag").and_then(Value::as_str).unwrap_or(""),
                )
            })
            .unwrap_or(("", ""));
        let synth_id = format!("qev_{qid}_{cur}");
        let ev_hit = |want: &str| {
            want == synth_id
                || (!stage_ev_id.is_empty() && stage_ev_id == want)
                || (!stage_ev_tag.is_empty() && stage_ev_tag == want)
        };
        let matches = if let Some(tpl) = event_template_id {
            quest_or_event_id.is_some_and(|want| want == qid) || ev_hit(tpl)
        } else {
            quest_or_event_id.is_some_and(|want| want == qid || ev_hit(want))
        };
        if matches {
            mark_quest_stage_progress(db, actor_id, &qid, cur);
            if advance_quest_stage(db, actor_id, &qid).ok {
                advanced.push(qid);
            }
        }
    }
    advanced
}

fn person_fight_power_f(db: &WorldDb, pid: PersonId) -> f64 {
    const REALM_BASE_F: [f64; 5] = [10.0, 60.0, 350.0, 2_200.0, 14_000.0];
    let Some(p) = db.people.get(pid) else {
        return 1.0;
    };
    if let Some(pow) = p.power.filter(|v| v.is_finite() && *v > 0.0) {
        return pow;
    }
    let base = REALM_BASE_F[p.realm_index.clamp(0, 4) as usize];
    let prog = 1.0 + 0.15 * (p.stage.max(0) as f64) + 0.02 * (p.level.max(0) as f64);
    let vit = p.vitality.clamp(0.1, 1.0);
    (base * prog * vit).max(1.0)
}

fn tier_fight_ratio_max(tier: &str) -> f64 {
    let default = match tier {
        "errand" => 0.20,
        "ordinary" => 0.35,
        "major" => 0.60,
        "legendary" => 0.80,
        _ => 0.35,
    };
    crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.quest_rules
                .config
                .get("tiers")
                .and_then(sim_data::DataVal::as_map)
                .and_then(|m| m.get(tier))
                .and_then(sim_data::DataVal::as_map)
                .and_then(|m| m.get("fight_ratio_max"))
                .and_then(sim_data::DataVal::as_f64)
        })
        .unwrap_or(default)
}

/// Season-end auto-advance (`reach`/`craft`) and Formula B `evaluate_defeat_hold` deadline
/// extensions up to `stage_hold` (`4`) (`quest_service.gd:1029-1075`, `RC15-4B-P1-07`, `RC16-4B-P1-06`).
pub(crate) fn run_season_end_stage_checks(db: &mut WorldDb, abs_season: i64) {
    let max_hold = rule_i64("stage_hold", 4).max(0);
    let active_qids: Vec<(String, PersonId)> = db
        .quests
        .iter()
        .filter_map(|(qid, rec)| {
            let status = rec
                .fields
                .get("status")
                .and_then(Value::as_str)
                .unwrap_or("");
            if !is_active_status(status) {
                return None;
            }
            let pid = rec
                .fields
                .get("player_id")
                .and_then(Value::as_str)
                .and_then(|s| s.parse::<PersonId>().ok())?;
            Some((qid.clone(), pid))
        })
        .collect();
    for (qid, pid) in active_qids {
        let Some(rec) = db.quests.get(&qid).cloned() else {
            continue;
        };
        let status = rec
            .fields
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("");
        let cur = rec.fields.get("stage").and_then(Value::as_u64).unwrap_or(0) as u32;
        let total = rec
            .fields
            .get("total_stages")
            .and_then(Value::as_u64)
            .unwrap_or(1)
            .max(1) as u32;
        if cur >= total {
            continue;
        }
        let kind = stage_kind_at(&rec, cur);
        if kind == "reach" && stage_objective_met(db, pid, &rec, cur) {
            let _ = advance_quest_stage(db, pid, &qid);
            continue;
        }
        if kind == "craft" && find_matching_item(db, pid, &rec, cur, true, None).is_some() {
            let _ = advance_quest_stage(db, pid, &qid);
            continue;
        }
        let deadline = rec
            .fields
            .get("deadline_season")
            .and_then(Value::as_i64)
            .unwrap_or(i64::MAX);
        if kind == "defeat" && status != "orphaned" && max_hold > 0 {
            let tgt = stage_meta_at(&rec, cur)
                .map(|s| stage_effective_target(&rec, s))
                .unwrap_or_else(|| {
                    rec.fields
                        .get("target_id")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_owned()
                });
            let cur_key = cur.to_string();
            let already_opened = rec
                .fields
                .get("defeat_opened")
                .and_then(|m| m.get(&cur_key))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let holds_used = rec
                .fields
                .get("defeat_holds")
                .and_then(|m| m.get(&cur_key))
                .and_then(Value::as_i64)
                .or_else(|| rec.fields.get("defeat_holds_used").and_then(Value::as_i64))
                .unwrap_or(0);
            if !already_opened && !tgt.is_empty() && person_is_alive(db, &tgt) {
                let tier = rec
                    .fields
                    .get("kind")
                    .or_else(|| rec.fields.get("tier"))
                    .and_then(Value::as_str)
                    .unwrap_or("ordinary");
                let max_ratio = tier_fight_ratio_max(tier);
                let f_player = person_fight_power_f(db, pid);
                let f_opp = tgt
                    .parse::<PersonId>()
                    .ok()
                    .map_or(1.0, |tid| person_fight_power_f(db, tid));
                let ratio = f_opp / f_player.max(1.0);
                if ratio > max_ratio + 1e-9 && holds_used < max_hold {
                    if let Some(qmut) = db.quests.get_mut(&qid) {
                        let mut holds = qmut
                            .fields
                            .get("defeat_holds")
                            .and_then(Value::as_object)
                            .cloned()
                            .unwrap_or_default();
                        holds.insert(cur_key, json!(holds_used + 1));
                        qmut.fields
                            .insert("defeat_holds".to_owned(), Value::Object(holds));
                        qmut.fields
                            .insert("defeat_holds_used".to_owned(), json!(holds_used + 1));
                        qmut.fields.insert(
                            "deadline_season".to_owned(),
                            json!(deadline.max(abs_season) + 1),
                        );
                    }
                } else if ratio <= max_ratio + 1e-9
                    && let Some(qmut) = db.quests.get_mut(&qid)
                {
                    let mut opened = qmut
                        .fields
                        .get("defeat_opened")
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    opened.insert(cur_key, Value::Bool(true));
                    qmut.fields
                        .insert("defeat_opened".to_owned(), Value::Object(opened));
                }
            }
        }
    }
}

/// Unified Rule 10 unpaid orphan payout helper shared by `deliver_quest` and
/// `finish_orphaned_quest_at_stage` (`RC16-4B-P1-05`): excludes both `paid_stages` and
/// `skipped_stages` on a consistent budget base.
pub(crate) fn compute_unpaid_orphan_payout(
    db: &WorldDb,
    rec: &QuestRecord,
    cur_stage: Option<u32>,
) -> f64 {
    let live = db.quests.get(&rec.id).unwrap_or(rec);
    let stages = live
        .fields
        .get("stages")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let stage_pays: Vec<f64> = live
        .fields
        .get("stage_pays")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_f64).collect())
        .unwrap_or_default();
    let parse_idx_list = |key: &str| -> Vec<usize> {
        live.fields
            .get(key)
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .filter_map(Value::as_u64)
                    .map(|u| u as usize)
                    .collect()
            })
            .unwrap_or_default()
    };
    let paid = parse_idx_list("paid_stages");
    let skipped = parse_idx_list("skipped_stages");
    let total = live
        .fields
        .get("total_stages")
        .and_then(Value::as_u64)
        .map(|u| u as usize)
        .unwrap_or_else(|| stages.len().max(stage_pays.len()))
        .max(1);
    let start_idx = cur_stage.map_or(0, |c| c as usize);
    let has_pos_pays = stage_pays.iter().any(|&p| p > 0.0);
    let unpaid = if has_pos_pays {
        let len = stage_pays.len().max(stages.len()).max(total);
        let mut sum = 0.0;
        for i in start_idx..len {
            if paid.contains(&i) || skipped.contains(&i) {
                continue;
            }
            if let Some(&p) = stage_pays.get(i) {
                sum += p.max(0.0);
            }
        }
        sum
    } else {
        let reward_stones = live
            .fields
            .get("reward_stones")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        let total_unskipped = (0..total).filter(|i| !skipped.contains(i)).count().max(1);
        let rem_unpaid = (start_idx..total)
            .filter(|i| !paid.contains(i) && !skipped.contains(i))
            .count();
        reward_stones * (rem_unpaid as f64) / (total_unskipped as f64)
    };
    if unpaid <= 0.0 {
        return 0.0;
    }
    if let Some(cur) = cur_stage {
        let cur_idx = cur as usize;
        if cur_idx < stages.len() {
            let mut s_rem = 0_i64;
            for (i, st) in stages.iter().enumerate().skip(cur_idx) {
                if paid.contains(&i) || skipped.contains(&i) {
                    continue;
                }
                s_rem += stage_seasons_val(st);
            }
            return compute_orphan_payout(unpaid, stage_seasons_val(&stages[cur_idx]), s_rem);
        }
        return compute_orphan_payout(unpaid, 1, (total as i64 - i64::from(cur)).max(1));
    }
    compute_orphan_payout(unpaid, 1, 1)
}

/// Completes an `"orphaned"` quest at its current stage with Rule 10 proportional payout (`RC15-4B-P0-02`).
pub(crate) fn finish_orphaned_quest_at_stage(
    db: &mut WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
    cur: u32,
    abs_season: i64,
) -> QuestActionOutcome {
    let amount = compute_unpaid_orphan_payout(db, rec, Some(cur));
    let paid = pay_quest_reward_conserved(db, actor_id, rec, amount);
    let _ = apply_quest_outcomes(db, actor_id, rec, "orphaned_completed", abs_season);
    let source = rec
        .fields
        .get("source")
        .and_then(Value::as_str)
        .unwrap_or("person");
    let issuer_id = rec
        .fields
        .get("issuer_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    let tpl_id = rec
        .fields
        .get("template_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    if source != "board" && !issuer_id.is_empty() && !tpl_id.is_empty() {
        let cd_def = rule_i64("reoffer_cooldown_default", 8);
        crate::quests::service_deadlines::record_reoffer_cooldown(
            db, issuer_id, tpl_id, abs_season, cd_def,
        );
    }
    let title = rec
        .fields
        .get("title")
        .and_then(Value::as_str)
        .unwrap_or(&rec.id)
        .to_owned();
    let quest_kind = rec.fields.get("kind").and_then(Value::as_str).unwrap_or("");
    record_memory(
        db,
        actor_id,
        json!({"kind": "quest_completed", "quest_id": rec.id, "title": title, "season": abs_season, "orphaned": true}),
    );
    if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
        let tp = crate::quests::l10n_overlay::quest_completed_text_params(db, rec, &title, true);
        let text_en = tp.get("en").and_then(Value::as_str).map_or_else(
            || format!("Completed orphaned quest: {title}"),
            str::to_owned,
        );
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: abs_season / 4,
                season: abs_season.rem_euclid(4),
                event_type: Some("quest_orphaned_completed".to_owned()),
                kind: Some(quest_kind.to_owned()),
                text: text_en,
                text_params: Some(tp),
                people: vec![Value::String(actor_id.to_string())],
                data: Some(json!({"quest_id": rec.id, "stones_paid": paid, "ending": "orphaned_completed"})),
                ..EventRecord::default()
            },
        );
    }
    if let Some(q) = db.quests.get_mut(&rec.id) {
        q.fields
            .insert("status".to_owned(), Value::String("completed".to_owned()));
        q.fields.insert(
            "ending".to_owned(),
            Value::String("orphaned_completed".to_owned()),
        );
        q.fields.insert(
            "completed_season".to_owned(),
            Value::Number(abs_season.into()),
        );
    }
    QuestActionOutcome {
        ok: true,
        quest_id: rec.id.clone(),
        stage: cur + 1,
        status: "completed".to_owned(),
        stones_paid: paid,
        tu_vi_gained: 0.0,
        reason: String::new(),
    }
}

/// Pays stage `stage_idx`'s Formula A cash + item share once, skipping auto-skipped stages (`RC15-4B-P1-05`, `RC16-4B-P1-05`).
pub(crate) fn pay_stage_rewards(
    db: &mut WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
    stage_idx: u32,
) -> f64 {
    let already_paid_or_skipped = db.quests.get(&rec.id).is_some_and(|q| {
        let has_idx = |key: &str| {
            q.fields
                .get(key)
                .and_then(Value::as_array)
                .is_some_and(|arr| arr.iter().any(|v| v.as_u64() == Some(u64::from(stage_idx))))
        };
        has_idx("paid_stages") || has_idx("skipped_stages")
    });
    if already_paid_or_skipped {
        return 0.0;
    }
    let rewards = rec
        .fields
        .get("stages")
        .and_then(Value::as_array)
        .and_then(|arr| arr.get(stage_idx as usize))
        .and_then(|st| st.get("rewards"))
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if rewards.is_empty() {
        return 0.0;
    }
    let quest_realm = rec
        .fields
        .get("realm_index")
        .and_then(Value::as_i64)
        .or_else(|| db.people.get(actor_id).map(|p| p.realm_index))
        .unwrap_or(0);
    let mut paid_cash = 0.0;
    for eff in &rewards {
        let etype = eff.get("type").and_then(Value::as_str).unwrap_or("");
        match etype {
            "linh_thach" => {
                let amt = eff.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
                if amt > 0.0 {
                    paid_cash += pay_quest_reward_conserved(db, actor_id, rec, amt);
                }
            }
            "material" | "artifact" | "herb" | "pill" | "talisman" | "treasure" | "cong_phap" => {
                let val = eff
                    .get("value")
                    .or_else(|| eff.get("price"))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                if val > 0.0 {
                    let _ = grant_stage_reward_item(
                        db,
                        actor_id,
                        &rec.id,
                        stage_idx,
                        etype,
                        val,
                        quest_realm,
                    );
                }
            }
            _ => {}
        }
    }
    if let Some(q) = db.quests.get_mut(&rec.id) {
        let mut paid_stages = q
            .fields
            .get("paid_stages")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        paid_stages.push(json!(stage_idx));
        q.fields
            .insert("paid_stages".to_owned(), Value::Array(paid_stages));
    }
    paid_cash
}
