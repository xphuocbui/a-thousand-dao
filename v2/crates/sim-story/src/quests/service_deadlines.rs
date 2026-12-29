//! Quest abandonment, orphaning reconciliation (`if_target_lost`), deadline expiry, and
//! issuer relationship penalty helpers extracted from `quests::service`.

use serde_json::{Value, json};
use sim_core::{PersonId, SectId};
use sim_data::QuestRecord;
use sim_state::{Holder, MarketKey, WorldDb};

use crate::quests::service::{
    DEFAULT_FAIL_REL_FLOOR, QuestActionOutcome, QuestDeadlineReport, fail_rel_penalty,
    is_active_status, refuse, rule_i64,
};
use crate::quests::service_offers::{board_holder_sect, dead_offerer_estate_avail};

/// Summary of quest orphaning and lost-target reconciliation (`RC4B-P1-04`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct QuestOrphanReport {
    /// Active quests transitioned to `"orphaned"`.
    pub orphaned_ids: Vec<String>,
    /// Active or orphaned quests dropped penalty-free (`status = "dropped"`).
    pub dropped_ids: Vec<String>,
    /// Active quests whose current stage was auto-skipped via `if_target_lost == "skip"`.
    pub skipped_stage_ids: Vec<String>,
    /// Direct `"offered"` quests withdrawn because issuer/sect/place/target was lost.
    pub withdrawn_ids: Vec<String>,
}

/// Records a per-issuer/template re-offer cooldown in `w_quest_meta` (`RC504-P1-28`, `RC6-04-P1-20`).
/// Skips empty `issuer_id` (board quests) so one board never writes a global `cd::<tpl_id>` ban.
pub(super) fn record_reoffer_cooldown(
    db: &mut WorldDb,
    issuer_id: &str,
    tpl_id: &str,
    abs_season: i64,
    cooldown_seasons: i64,
) {
    if issuer_id.is_empty() || tpl_id.is_empty() || cooldown_seasons <= 0 {
        return;
    }
    let mut meta = db
        .world
        .extras
        .get("w_quest_meta")
        .cloned()
        .unwrap_or_default();
    meta.insert(
        format!("cd:{issuer_id}:{tpl_id}"),
        json!(abs_season + cooldown_seasons),
    );
    db.world.extras.insert("w_quest_meta".to_owned(), meta);
}

/// Abandons an active quest or declines a direct `"offered"` quest owned by `actor_id`.
/// - `"offered"` -> `"declined"` + 8-season issuer cooldown, zero attitude penalty (`RC4B-P2-04`).
/// - `"orphaned"` -> `"dropped"` penalty-free with `reoffer_cooldown_dropped` (`8`).
/// - `"active"` -> `"abandoned"` with `reoffer_cooldown_failed` (`16`) + failure attitude penalty.
pub fn abandon_quest(db: &mut WorldDb, actor_id: PersonId, quest_id: &str) -> QuestActionOutcome {
    let actor_str = actor_id.to_string();
    let (rec_snap, issuer_id, source, tpl_id, next_status, was_offered, was_orphaned) = {
        let Some(rec) = db.quests.get_mut(&quest_id.to_owned()) else {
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
        let was_offered = status == "offered";
        if !was_offered && !is_active_status(status) {
            return refuse("quest_not_active", quest_id);
        }
        let was_orphaned = status == "orphaned";
        let next_status = if was_offered {
            "declined"
        } else if was_orphaned {
            "dropped"
        } else {
            "abandoned"
        };
        rec.fields
            .insert("status".to_owned(), Value::String(next_status.to_owned()));
        (
            rec.clone(),
            rec.fields
                .get("issuer_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned(),
            rec.fields
                .get("source")
                .and_then(Value::as_str)
                .unwrap_or("person")
                .to_owned(),
            rec.fields
                .get("template_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned(),
            next_status,
            was_offered,
            was_orphaned,
        )
    };
    let abs_season = crate::story_facts::abs_season_of_db(db);
    let cur_stage = rec_snap
        .fields
        .get("stage")
        .and_then(Value::as_u64)
        .unwrap_or(0);
    if !was_offered && !was_orphaned && cur_stage > 0 {
        let _ = crate::quests::service_outcomes::apply_quest_outcomes(
            db,
            actor_id,
            &rec_snap,
            "abandoned",
            abs_season,
        );
    }
    if source != "board" {
        let cd = if !was_offered && !was_orphaned {
            rule_i64("reoffer_cooldown_failed", 16)
        } else {
            rule_i64("reoffer_cooldown_default", 8)
        };
        record_reoffer_cooldown(db, &issuer_id, &tpl_id, abs_season, cd);
        if !was_offered && !was_orphaned {
            apply_quest_failure_penalty(db, &issuer_id, fail_rel_penalty(false));
        }
    }
    QuestActionOutcome {
        ok: true,
        quest_id: quest_id.to_owned(),
        status: next_status.to_owned(),
        ..QuestActionOutcome::default()
    }
}

fn sect_is_active(db: &WorldDb, sect_id: &str) -> bool {
    if sect_id.is_empty() {
        return false;
    }
    sect_id
        .parse::<SectId>()
        .ok()
        .and_then(|sid| db.sects.get(sid))
        .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
}

pub(super) fn person_is_alive(db: &WorldDb, person_id: &str) -> bool {
    if person_id.is_empty() {
        return false;
    }
    person_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.alive)
}

fn place_exists(db: &WorldDb, place_id: &str) -> bool {
    if place_id.is_empty() {
        return true;
    }
    crate::data_cache::parse_place_id_any(place_id).is_some_and(|pid| db.places.get(pid).is_some())
}

pub(super) fn stage_effective_target(rec: &QuestRecord, st: &Value) -> String {
    let st_t = st
        .get("target_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim();
    if !st_t.is_empty() {
        return st_t.to_owned();
    }
    if st.get("kind").and_then(Value::as_str) == Some("defeat") {
        return rec
            .fields
            .get("target_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .trim()
            .to_owned();
    }
    String::new()
}

fn entity_is_lost(db: &WorldDb, entity_id: &str) -> bool {
    if entity_id.is_empty() {
        return false;
    }
    if entity_id.starts_with('s') && entity_id.parse::<SectId>().is_ok() {
        return !sect_is_active(db, entity_id);
    }
    !person_is_alive(db, entity_id)
}

fn stage_if_target_lost(st: &Value) -> &str {
    st.get("if_target_lost")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or("orphan")
}

fn orphan_has_solvent_payer(db: &WorldDb, rec: &QuestRecord) -> bool {
    let source = rec
        .fields
        .get("source")
        .and_then(Value::as_str)
        .unwrap_or("person");
    // AC-QS-54 (`RC15-4B-P0-02`): town Pool/Stash fallback is STRICTLY restricted to `source == "board"`.
    if source == "board" {
        if db.markets.is_empty() {
            return true;
        }
        if let Some(sid) = board_holder_sect(db, rec)
            && db
                .sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
            && db.ledger.balance(&Holder::Sect(sid)) >= 1.0
        {
            return true;
        }
        if let Some(pl) = rec.fields.get("place_id").and_then(Value::as_str)
            && let Some(mk_s) = crate::quests::stages::resolve_market_sect_for_place(db, pl)
        {
            let mk = MarketKey(mk_s);
            let floor = db.ledger.pool_reserve_floor(&mk);
            if db.ledger.balance(&Holder::Pool(mk.clone())) > floor + 1e-6
                || db.ledger.balance(&Holder::Stash(mk)) >= 1.0
            {
                return true;
            }
        }
        return false;
    }
    if let Some(iss_s) = rec
        .fields
        .get("issuer_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        && let Ok(ipid) = iss_s.parse::<PersonId>()
        && let Some(iss) = db.people.get(ipid)
    {
        if iss.alive {
            if db.markets.is_empty() || db.ledger.balance(&Holder::Npc(ipid)) >= 1.0 {
                return true;
            }
        } else if dead_offerer_estate_avail(db, ipid) >= 1.0 {
            return true;
        }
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
        && (db.markets.is_empty() || db.ledger.balance(&Holder::Sect(sid)) >= 1.0)
    {
        return true;
    }
    false
}

/// Reconciles active/orphaned/offered quests against dead issuers, collapsed sects, missing
/// places, and dead stage targets honoring `if_target_lost` (`"skip"`, `"drop"`, `"orphan"`)
/// (`quest_service.gd:929-986, 1916-2010`, `RC4B-P1-04`).
pub fn reconcile_quest_orphaning(db: &mut WorldDb, abs_season: i64) -> QuestOrphanReport {
    let mut report = QuestOrphanReport::default();
    let qids: Vec<String> = db.quests.keys().cloned().collect();
    for qid in qids {
        let Some(rec) = db.quests.get(&qid).cloned() else {
            continue;
        };
        let status = rec
            .fields
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("");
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
        let sect_id = rec
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        let q_place = rec
            .fields
            .get("place_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        let q_target = rec
            .fields
            .get("target_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        let stages = rec
            .fields
            .get("stages")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();

        if status == "offered" {
            let issuer_dead =
                source != "board" && !issuer_id.is_empty() && !person_is_alive(db, issuer_id);
            let sect_dead = source == "sect" && !sect_id.is_empty() && !sect_is_active(db, sect_id);
            let place_dead = !place_exists(db, q_place)
                || stages.iter().any(|st| {
                    let sp = st.get("place_id").and_then(Value::as_str).unwrap_or("");
                    !place_exists(db, sp)
                });
            let target_dead = (!q_target.is_empty() && entity_is_lost(db, q_target))
                || stages.iter().any(|st| {
                    let st_t = stage_effective_target(&rec, st);
                    !st_t.is_empty()
                        && entity_is_lost(db, &st_t)
                        && stage_if_target_lost(st) != "skip"
                });
            if issuer_dead || sect_dead || place_dead || target_dead {
                if let Some(qmut) = db.quests.get_mut(&qid) {
                    qmut.fields
                        .insert("status".to_owned(), Value::String("withdrawn".to_owned()));
                }
                report.withdrawn_ids.push(qid);
            }
            continue;
        }
        if !is_active_status(status) {
            continue;
        }

        let total = rec
            .fields
            .get("total_stages")
            .and_then(Value::as_u64)
            .unwrap_or(1)
            .max(1) as usize;
        let mut cur = rec.fields.get("stage").and_then(Value::as_u64).unwrap_or(0) as usize;
        let mut skipped_any = false;
        let mut skipped_stages: Vec<Value> = rec
            .fields
            .get("skipped_stages")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();

        // 1. Auto-skip any current non-final stages whose target died and `if_target_lost == "skip"` (Rule 5, `RC15-4B-P0-02`).
        while cur + 1 < stages.len() && cur + 1 < total {
            let st = &stages[cur];
            let tgt = stage_effective_target(&rec, st);
            if !tgt.is_empty() && entity_is_lost(db, &tgt) && stage_if_target_lost(st) == "skip" {
                let idx_val = json!(cur);
                if !skipped_stages.contains(&idx_val) {
                    skipped_stages.push(idx_val);
                }
                cur += 1;
                skipped_any = true;
            } else {
                break;
            }
        }
        if skipped_any {
            if let Some(qmut) = db.quests.get_mut(&qid) {
                qmut.fields.insert("stage".to_owned(), json!(cur));
                qmut.fields.insert(
                    "skipped_stages".to_owned(),
                    Value::Array(skipped_stages.clone()),
                );
                if let Some(next_title) = stages
                    .get(cur)
                    .and_then(|v| v.get("title"))
                    .and_then(Value::as_str)
                    .filter(|s| !s.trim().is_empty())
                {
                    qmut.fields
                        .insert("objective".to_owned(), Value::String(next_title.to_owned()));
                }
            }
            report.skipped_stage_ids.push(qid.clone());
        }

        // 2. Check current stage place/target loss: AC-QS-94 (`RC15-4B-P0-02`) immediately drops on
        // current-stage target loss (whenever not auto-skipped above), never softlocking via orphan.
        let mut should_drop = false;
        let mut should_orphan = false;
        if cur < stages.len() {
            let cur_st = &stages[cur];
            let cur_place = cur_st.get("place_id").and_then(Value::as_str).unwrap_or("");
            if !place_exists(db, cur_place) {
                should_drop = true;
            }
            let cur_tgt = stage_effective_target(&rec, cur_st);
            if !cur_tgt.is_empty() && entity_is_lost(db, &cur_tgt) {
                should_drop = true;
            }
        } else if !place_exists(db, q_place) {
            should_drop = true;
        }
        if should_drop {
            if let Some(qmut) = db.quests.get_mut(&qid) {
                qmut.fields
                    .insert("status".to_owned(), Value::String("dropped".to_owned()));
            }
            report.dropped_ids.push(qid);
            continue;
        }

        // 3. Already-orphaned quests still verify payer solvency.
        if status == "orphaned" {
            if !orphan_has_solvent_payer(db, &rec) {
                if let Some(qmut) = db.quests.get_mut(&qid) {
                    qmut.fields
                        .insert("status".to_owned(), Value::String("dropped".to_owned()));
                }
                report.dropped_ids.push(qid);
            }
            continue;
        }

        // 4. Check issuer death / collapsed sect (non-board).
        if source != "board" {
            if !issuer_id.is_empty() && !person_is_alive(db, issuer_id) {
                should_orphan = true;
            }
            if (source == "sect" || issuer_id.is_empty())
                && !sect_id.is_empty()
                && !sect_is_active(db, sect_id)
            {
                should_orphan = true;
            }
        }
        // 5. Check later stages (`j > cur`) for lost place or lost target.
        for later_st in stages.iter().skip(cur + 1) {
            let lp = later_st
                .get("place_id")
                .and_then(Value::as_str)
                .unwrap_or("");
            if !place_exists(db, lp) {
                should_orphan = true;
            }
            let lt = stage_effective_target(&rec, later_st);
            if !lt.is_empty() && entity_is_lost(db, &lt) {
                match stage_if_target_lost(later_st) {
                    "drop" => {
                        should_drop = true;
                        break;
                    }
                    "orphan" => should_orphan = true,
                    _ => {}
                }
            }
        }

        if should_drop {
            if let Some(qmut) = db.quests.get_mut(&qid) {
                qmut.fields
                    .insert("status".to_owned(), Value::String("dropped".to_owned()));
            }
            report.dropped_ids.push(qid);
        } else if should_orphan {
            if orphan_has_solvent_payer(db, &rec) {
                if let Some(qmut) = db.quests.get_mut(&qid) {
                    qmut.fields
                        .insert("status".to_owned(), Value::String("orphaned".to_owned()));
                    qmut.fields
                        .insert("orphaned_season".to_owned(), json!(abs_season));
                }
                report.orphaned_ids.push(qid);
            } else {
                if let Some(qmut) = db.quests.get_mut(&qid) {
                    qmut.fields
                        .insert("status".to_owned(), Value::String("dropped".to_owned()));
                }
                report.dropped_ids.push(qid);
            }
        }
    }
    report
}

/// Runs season-end `reach`/`craft` auto-advances and `defeat_hold` (`RC15-4B-P1-07`), reconciles
/// lost issuers/targets/sects (`RC15-4B-P0-02`), then expires overdue active/offered quests.
pub fn check_quest_deadlines(db: &mut WorldDb, abs_season: i64) -> QuestDeadlineReport {
    crate::quests::stage_events::run_season_end_stage_checks(db, abs_season);
    let _ = reconcile_quest_orphaning(db, abs_season);
    let mut report = QuestDeadlineReport::default();
    let mut lapsed_issuers = Vec::new();
    let mut lapsed_outcomes: Vec<(PersonId, QuestRecord)> = Vec::new();
    let mut cooldowns: Vec<(String, String)> = Vec::new();
    let offer_seasons = rule_i64("offer_seasons", 4).max(1);
    for (qid, rec) in db.quests.iter_mut() {
        let status = rec
            .fields
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("");
        if status == "offered" {
            let offer_exp = rec
                .fields
                .get("offer_expires_season")
                .and_then(Value::as_i64)
                .or_else(|| {
                    rec.fields
                        .get("offered_season")
                        .and_then(Value::as_i64)
                        .map(|s| s + offer_seasons)
                })
                .or_else(|| rec.fields.get("deadline_season").and_then(Value::as_i64))
                .unwrap_or(i64::MAX);
            if offer_exp <= abs_season {
                rec.fields
                    .insert("status".to_owned(), Value::String("expired".to_owned()));
                report.expired_ids.push(qid.clone());
            }
            continue;
        }
        if !is_active_status(status) {
            continue;
        }
        let deadline = rec
            .fields
            .get("deadline_season")
            .and_then(Value::as_i64)
            .unwrap_or(i64::MAX);
        if abs_season >= deadline {
            let was_orphaned = status == "orphaned";
            let next_status = if was_orphaned { "dropped" } else { "expired" };
            rec.fields
                .insert("status".to_owned(), Value::String(next_status.to_owned()));
            report.expired_ids.push(qid.clone());
            let source = rec
                .fields
                .get("source")
                .and_then(Value::as_str)
                .unwrap_or("person");
            let iss = rec
                .fields
                .get("issuer_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            let tpl = rec
                .fields
                .get("template_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            if source != "board" && !iss.is_empty() && !tpl.is_empty() {
                cooldowns.push((iss.clone(), tpl));
            }
            if source != "board" && !was_orphaned && !iss.is_empty() {
                lapsed_issuers.push(iss);
            }
            if !was_orphaned
                && let Some(pid) = rec
                    .fields
                    .get("player_id")
                    .and_then(Value::as_str)
                    .and_then(|s| s.parse::<PersonId>().ok())
            {
                lapsed_outcomes.push((pid, rec.clone()));
            }
        }
    }
    // `RC15-4B-P2-04`: lapsed/expired/dropped quests strictly apply `reoffer_cooldown_default` (`8`).
    let default_cd = rule_i64("reoffer_cooldown_default", 8);
    for (iss, tpl) in cooldowns {
        record_reoffer_cooldown(db, &iss, &tpl, abs_season, default_cd);
    }
    let pen = fail_rel_penalty(true);
    for iss in lapsed_issuers {
        apply_quest_failure_penalty(db, &iss, pen);
    }
    for (pid, rec) in lapsed_outcomes {
        let _ = crate::quests::service_outcomes::apply_quest_outcomes(
            db, pid, &rec, "lapsed", abs_season,
        );
    }
    report
}

pub(super) fn apply_quest_failure_penalty(db: &mut WorldDb, issuer_id: &str, delta: i64) {
    if delta == 0 || issuer_id.is_empty() {
        return;
    }
    let floor = rule_i64("fail_relationship_floor", DEFAULT_FAIL_REL_FLOOR);
    if let Ok(pid) = issuer_id.parse::<PersonId>()
        && let Some(npc) = db.people.get_mut(pid)
    {
        let cur = crate::events::conditions_custom::attitude_of(npc);
        let next = if delta < 0 {
            (cur + delta).max(floor.min(cur)).clamp(-100, 100)
        } else {
            (cur + delta).clamp(-100, 100)
        };
        npc.attitude = Some(Value::Number(next.into()));
    }
}

/// Rule 10 proportional orphan payout: `floor(orphan_reward_share * unpaid * s_cur / s_rem)` (`quest_rules.gd:616-622`, `RC15-4B-P0-02`).
#[must_use]
pub(crate) fn compute_orphan_payout(unpaid: f64, s_cur: i64, s_rem: i64) -> f64 {
    if unpaid <= 0.0 {
        return 0.0;
    }
    let share = crate::quests::rewards::rule_f64("orphan_reward_share", 0.50).clamp(0.0, 1.0);
    let s_eff = s_cur.max(1) as f64;
    let s_tot = s_rem.max(s_cur.max(1)) as f64;
    (share * unpaid * s_eff / s_tot + 1e-6).floor().max(0.0)
}

/// Routes any quest `tu_vi` gain strictly through `sim_rules::cultivation::rules::tu_vi_step_plan` (`RC15-4B-P1-05`).
pub(crate) fn apply_quest_tu_vi(db: &mut WorldDb, actor_id: PersonId, amount: f64) -> f64 {
    if !amount.is_finite() || amount <= 0.0 {
        return 0.0;
    }
    let cached = crate::data_cache::story_data();
    let rules = &cached.facts.rules;
    let plan = {
        let Some(p) = db.people.get(actor_id) else {
            return 0.0;
        };
        sim_rules::cultivation::rules::tu_vi_step_plan(p, rules, amount)
    };
    if let Some(p) = db.people.get_mut(actor_id) {
        p.level = plan.level;
        p.stage = plan.stage;
        p.tu_vi = plan.tu_vi;
        p.level_peak = p.level_peak.max(plan.level);
        if plan.tree_points_gained > 0 {
            p.tree_points = Some(p.tree_points.unwrap_or(0) + plan.tree_points_gained);
        }
        if plan.at_bottleneck {
            p.extras
                .insert("at_bottleneck".to_owned(), Value::Bool(true));
        } else {
            p.extras.shift_remove("at_bottleneck");
        }
    }
    db.mark_hook_dirty(actor_id);
    (amount - plan.wasted).max(0.0)
}

/// Shifts active `w_wars` warscore on completion of a `qt_p3_war_*` quest (`RC15-4B-P1-06`).
pub(crate) fn apply_war_quest_warscore(
    db: &mut WorldDb,
    actor_id: PersonId,
    rec: &QuestRecord,
) -> Option<Value> {
    let sid = rec
        .fields
        .get("sect_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| db.people.get(actor_id).and_then(|p| p.sect_id.clone()))?;
    if sid.is_empty() {
        return None;
    }
    let tier = rec
        .fields
        .get("kind")
        .or_else(|| rec.fields.get("tier"))
        .and_then(Value::as_str)
        .unwrap_or("ordinary")
        .trim()
        .to_ascii_lowercase();
    let shift = rec
        .fields
        .get("warscore_shift")
        .and_then(Value::as_i64)
        .filter(|&v| v > 0)
        .unwrap_or_else(|| crate::quests::generator_helpers::war_quest_shift_for_tier(&tier));
    let want_war_id = rec
        .fields
        .get("war_id")
        .and_then(Value::as_str)
        .or_else(|| {
            let d = rec.fields.get("source_fact")?.get("data")?;
            d.get("war_id").or_else(|| d.get("war"))?.as_str()
        })
        .unwrap_or("")
        .trim()
        .to_owned();
    let want_opp =
        crate::quests::generator_helpers::resolve_outcome_sect(db, rec, "adversary_sect")
            .map(|s| s.to_string())
            .filter(|s| s != &sid)
            .unwrap_or_default();
    let wars = db.world.w_wars.as_mut()?.get_mut("wars")?.as_array_mut()?;
    for raw_w in wars.iter_mut() {
        let Some(wd) = raw_w.as_object_mut() else {
            continue;
        };
        if wd.get("ended").and_then(Value::as_bool) == Some(true)
            || wd
                .get("status")
                .and_then(Value::as_str)
                .is_some_and(|st| st != "active")
        {
            continue;
        }
        let wa = wd.get("a").and_then(Value::as_str).unwrap_or("").to_owned();
        let wdef = wd.get("d").and_then(Value::as_str).unwrap_or("").to_owned();
        if wa != sid && wdef != sid {
            continue;
        }
        let opp = if wa == sid { &wdef } else { &wa };
        if (!want_war_id.is_empty() && wd.get("id").and_then(Value::as_str) != Some(&want_war_id))
            || (!want_opp.is_empty() && opp != &want_opp)
        {
            continue;
        }
        let is_att = wa == sid;
        let thr = wd
            .get("goal_threshold")
            .and_then(Value::as_i64)
            .or_else(|| wd.get("goal")?.get("threshold")?.as_i64())
            .or_else(|| wd.get("threshold").and_then(Value::as_i64))
            .unwrap_or(30)
            .max(1);
        let old_raw = wd
            .get("ws")
            .or_else(|| wd.get("warscore"))
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let old_rel = if is_att { old_raw } else { -old_raw };
        let new_rel = (old_rel + shift).clamp(-thr, thr);
        let new_raw = if is_att { new_rel } else { -new_rel };
        wd.insert("ws".to_owned(), json!(new_raw));
        if wd.contains_key("warscore") {
            wd.insert("warscore".to_owned(), json!(new_raw));
        }
        let wid = wd
            .get("id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        return Some(json!({
            "role": "offerer_sect",
            "effect": "warscore",
            "war_id": wid,
            "target_id": sid,
            "shift": new_rel - old_rel,
            "warscore": new_rel,
            "raw_ws": new_raw
        }));
    }
    None
}
