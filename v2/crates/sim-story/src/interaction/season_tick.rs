//! Seasonal interaction housekeeping (`S8_interaction`) extracted from `interaction::service`
//! to keep `service.rs` well under `780` LOC (`RC504-P1-32`, `RC504-P2-27`, `RC504-P2-29`,
//! `RC6-04-P0-06`, `RC6-04-P1-25`, `RC6-04-P3-15`).

use serde_json::{Value, json};
use sim_core::{EventId, PersonId};
use sim_data::{DataVal, EventRecord, PersonRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::{NewsEntry, TickCtx};

use crate::interaction::service::{S8InteractionResult, is_alive_str, read_attitude};
use crate::interaction::verb_loans::{cancel_loan_followups, refresh_lender_loan_flags};

/// Runs `S8_interaction` seasonal housekeeping: prunes expired visits, buffs, and temporary
/// `interaction_flags`; resets per-season `heart_demon_used` and `season_time_used`; writes off
/// loans touching deceased actors (cancelling pending `loan_collection` followups and refreshing
/// player-scoped lender flags without bogus `"repay"` ops); and processes both player and
/// NPC-to-NPC overdue loans without corrupting player-facing attitude/flags.
pub fn tick_s8_interaction(db: &mut WorldDb, ctx: &mut TickCtx) -> S8InteractionResult {
    let mut res = S8InteractionResult::default();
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
        // Reset per-season interaction counters (`interaction_service.gd:2462-2463`, `RC504-P1-32`).
        if person
            .heart_demon_used
            .as_ref()
            .and_then(Value::as_f64)
            .is_some_and(|v| v > 0.0)
        {
            person.heart_demon_used = Some(json!(0.0));
        }
        if person.season_time_used.is_some_and(|v| v > 0.0) {
            person.season_time_used = Some(0.0);
        }
        // Prune expired temporary `interaction_flags` entries (`RC504-P2-29`).
        if let Some(flags) = person
            .interaction_flags
            .as_mut()
            .and_then(Value::as_object_mut)
        {
            let abs = ctx.abs_season;
            flags.retain(|k, v| {
                if k == "clan_invoked" {
                    return v.as_i64().is_none_or(|exp| exp < 0 || exp > abs);
                }
                if let Some(obj) = v.as_object()
                    && let Some(exp) = obj.get("expires_season").and_then(Value::as_i64)
                {
                    return exp < 0 || exp > abs;
                }
                true
            });
            if flags.is_empty() {
                person.interaction_flags = None;
            }
        }
        // Migrate any legacy `extras["active_buffs"]` into typed `person.interaction_buffs` and prune expired (RC04-P0-06).
        let legacy = person
            .extras
            .shift_remove("active_buffs")
            .and_then(|v| v.as_array().cloned());
        if legacy.is_some() || person.interaction_buffs.is_some() {
            let mut buffs = person
                .interaction_buffs
                .as_ref()
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            if let Some(leg) = legacy {
                buffs.extend(leg);
            }
            buffs.retain(|b| {
                let exp = b
                    .get("expires_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(-1);
                exp < 0 || exp > ctx.abs_season
            });
            person.interaction_buffs = (!buffs.is_empty()).then_some(Value::Array(buffs));
        }
    }

    let mut writeoff_indices: Vec<(usize, String, String, String)> = Vec::new();
    let mut overdue_indices: Vec<(usize, String, String, String, f64, bool)> = Vec::new();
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
            let debtor = obj
                .get("debtor_id")
                .or_else(|| obj.get("borrower_id"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let lender = obj.get("lender_id").and_then(Value::as_str).unwrap_or("");
            let lid = obj
                .get("id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            if !is_alive_str(db, debtor) || !is_alive_str(db, lender) {
                writeoff_indices.push((idx, debtor.to_owned(), lender.to_owned(), lid));
            } else if status == "open"
                && obj
                    .get("due_season")
                    .and_then(Value::as_i64)
                    .is_some_and(|due| ctx.abs_season >= due)
            {
                let amt = obj.get("amount").and_then(Value::as_f64).unwrap_or(0.0);
                let fu_done = obj
                    .get("follow_up_scheduled")
                    .and_then(Value::as_bool)
                    .unwrap_or(false);
                overdue_indices.push((
                    idx,
                    debtor.to_owned(),
                    lender.to_owned(),
                    lid,
                    amt,
                    fu_done,
                ));
            }
        }
    }
    let overdue_pen = crate::data_cache::get_cached_story_data()
        .and_then(|c| {
            c.npc_interactions
                .knobs
                .get("loan_overdue")
                .and_then(sim_data::DataVal::as_i64)
        })
        .unwrap_or(30)
        .abs();
    let mut writeoff_events: Vec<(String, String, String)> = Vec::new();
    if (!writeoff_indices.is_empty() || !overdue_indices.is_empty())
        && let Some(items) = db
            .world
            .extras
            .get_mut("w_loans")
            .and_then(|m| m.get_mut("items"))
            .and_then(Value::as_array_mut)
    {
        for (idx, debtor, lender, lid) in writeoff_indices {
            if let Some(obj) = items.get_mut(idx).and_then(Value::as_object_mut) {
                obj.insert("status".to_owned(), Value::String("written_off".to_owned()));
                res.loans_written_off += 1;
                writeoff_events.push((debtor, lender, lid));
            }
        }
        for (idx, _, _, _, _, _) in &overdue_indices {
            if let Some(obj) = items.get_mut(*idx).and_then(Value::as_object_mut) {
                obj.insert("status".to_owned(), Value::String("overdue".to_owned()));
                obj.insert("follow_up_scheduled".to_owned(), Value::Bool(true));
            }
        }
    }
    let player_id_str = ctx
        .player_id
        .or_else(|| db.ledger.player_id())
        .map(|p| p.to_string());
    for (_, debtor, lender, loan_id, amt, fu_done) in overdue_indices {
        let debtor_is_player = player_id_str.as_deref() == Some(debtor.as_str())
            || debtor
                .parse::<PersonId>()
                .ok()
                .and_then(|dp| db.people.get(dp))
                .is_some_and(|p| p.is_player);
        // Apply player-facing `lender.attitude` penalty and player-scoped `owes_loan*` flags
        // STRICTLY when the debtor is the active player (`RC6-04-P0-06`).
        if debtor_is_player {
            if let Ok(lid) = lender.parse::<PersonId>() {
                if let Some(p) = db.people.get_mut(lid) {
                    let cur = read_attitude(p.attitude.as_ref());
                    p.attitude = Some(Value::Number((cur - overdue_pen).clamp(-100, 100).into()));
                }
                refresh_lender_loan_flags(db, lid);
            }
            crate::interaction::verb_loans::emit_overdue_loan_followup_and_event(
                db,
                crate::interaction::verb_loans::OverdueLoanEvent {
                    debtor,
                    lender,
                    loan_id,
                    amt,
                    fu_done,
                },
                ctx,
                &mut res.event_ids,
            );
        } else if let (Ok(dp), Ok(lp)) = (debtor.parse::<PersonId>(), lender.parse::<PersonId>()) {
            // NPC-to-NPC overdue loan: pair-scoped `soft_enmity` only, never player attitude/flags (`RC6-04-P0-06`).
            crate::data_cache::enqueue_story_tie_op(
                db,
                "soft_enmity",
                lp,
                dp,
                overdue_pen.min(30),
                ctx.abs_season,
                "loan_overdue",
            );
            crate::interaction::verb_loans::emit_overdue_loan_followup_and_event(
                db,
                crate::interaction::verb_loans::OverdueLoanEvent {
                    debtor,
                    lender,
                    loan_id,
                    amt,
                    fu_done,
                },
                ctx,
                &mut res.event_ids,
            );
        }
    }

    for (debtor, lender, loan_id) in writeoff_events {
        // Cancel pending `loan_collection` follow-ups (`RC6-04-P1-25`) and refresh player-scoped
        // lender flags (`RC6-04-P0-06`); omit misleading `"repay"` tie op on death write-off (`RC6-04-P3-15`).
        cancel_loan_followups(db, &loan_id, &debtor, &lender);
        if let Ok(lp) = lender.parse::<PersonId>() {
            refresh_lender_loan_flags(db, lp);
        }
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

    // Spring (`season == 0`) yearly attitude drift toward baseline computed opinion (`RC4B-P2-17`).
    if ctx.season == 0
        && let Some(pid) = ctx.player_id.or_else(|| db.ledger.player_id()).or_else(|| {
            db.living()
                .iter()
                .copied()
                .find(|&id| db.people.get(id).is_some_and(|p| p.is_player))
        })
    {
        let _ = yearly_attitude_drift(db, pid, ctx.abs_season);
    }

    res
}

/// Computes `npc`'s baseline opinion of `target` in `-100.0..=100.0`, porting oracle
/// `NpcTraits.opinion` (`npc_traits.gd:1645-1725`, `RC4B-P2-17`).
#[must_use]
pub fn compute_npc_opinion(
    db: &WorldDb,
    npc: &PersonRecord,
    target: &PersonRecord,
    abs_season: i64,
) -> f64 {
    let cached = crate::data_cache::get_cached_story_data();
    let op_cfg = cached
        .as_deref()
        .and_then(|c| c.facts.rules.traits_meta.config.get("opinion"));
    let cfg_f = |key: &str, def: f64| {
        op_cfg
            .and_then(|m| m.get(key))
            .and_then(DataVal::as_f64)
            .unwrap_or(def)
    };
    let s_w = cfg_f("s", 10.0);
    let o_w = cfg_f("o", 10.0);
    let like_w = cfg_f("like", 5.0);
    let dislike_w = cfg_f("dislike", 10.0);
    let sect_same_w = cfg_f("sect_same", 10.0);
    let sect_k_w = cfg_f("sect_k", 0.2);
    let tie_master_w = op_cfg
        .and_then(|m| m.get("tie"))
        .and_then(|t| t.get("master"))
        .and_then(DataVal::as_f64)
        .unwrap_or(30.0);
    let tie_own_head_w = op_cfg
        .and_then(|m| m.get("tie"))
        .and_then(|t| t.get("own_head"))
        .and_then(DataVal::as_f64)
        .unwrap_or(15.0);

    let extract_pers = |p: &PersonRecord| -> Vec<String> {
        if let Some(nt) = p.npc_traits.as_ref()
            && !nt.personality.is_empty()
        {
            return nt.personality.clone();
        }
        p.traits
            .iter()
            .filter_map(|v| v.as_str().map(str::to_owned))
            .filter(|tid| {
                cached
                    .as_deref()
                    .and_then(|c| c.facts.rules.traits.get_by_key(tid))
                    .is_none_or(|td| td.category == "personality")
            })
            .collect()
    };
    let pa = extract_pers(npc);
    let pb = extract_pers(target);
    let mut n_sh = pa.iter().filter(|x| pb.contains(x)).count() as f64;
    let cal_a = npc
        .npc_traits
        .as_ref()
        .and_then(|nt| nt.calling.as_deref())
        .unwrap_or("");
    let cal_b = target
        .npc_traits
        .as_ref()
        .and_then(|nt| nt.calling.as_deref())
        .unwrap_or("");
    if !cal_a.is_empty() && cal_a == cal_b {
        n_sh += 1.0;
    }

    let mut n_op = 0.0_f64;
    if let Some(ref c) = cached {
        let traits_tbl = &c.facts.rules.traits;
        for x in &pa {
            let sx = traits_tbl
                .get_by_key(x)
                .and_then(|t| t.fields.get("set"))
                .and_then(DataVal::as_i64);
            for y in &pb {
                if x == y || (x == "callous" && y == "cruel") || (x == "cruel" && y == "callous") {
                    continue;
                }
                let sy = traits_tbl
                    .get_by_key(y)
                    .and_then(|t| t.fields.get("set"))
                    .and_then(DataVal::as_i64);
                if sx.is_some() && sx == sy {
                    n_op += 1.0;
                }
            }
        }
        let ga: Vec<&str> = npc
            .npc_traits
            .as_ref()
            .map(|nt| nt.gained.iter().map(|g| g.id.as_str()).collect())
            .unwrap_or_default();
        let gb: Vec<&str> = target
            .npc_traits
            .as_ref()
            .map(|nt| nt.gained.iter().map(|g| g.id.as_str()).collect())
            .unwrap_or_default();
        for x in &ga {
            if let Some(td) = traits_tbl.get_by_key(x) {
                for y in &gb {
                    if td.opposed.iter().any(|o| o == y) {
                        n_op += 1.0;
                    }
                }
            }
        }
    }

    let mut op = s_w * n_sh - o_w * n_op;
    let held_a = crate::story_facts::held_trait_ids(npc);
    let held_b = crate::story_facts::held_trait_ids(target);

    if let Some(ref c) = cached {
        let traits_tbl = &c.facts.rules.traits;
        let b_matches_target = |raw_target: &str| {
            let norm = raw_target.trim().to_ascii_lowercase();
            let norm_slug = norm.replace(' ', "_");
            held_b.iter().any(|bid| {
                bid.eq_ignore_ascii_case(&norm)
                    || bid.eq_ignore_ascii_case(&norm_slug)
                    || traits_tbl
                        .get_by_key(bid)
                        .is_some_and(|td| td.name.trim().eq_ignore_ascii_case(&norm))
            })
        };
        // v2 likes/dislikes term (`opinion_lk`, matching oracle `by_name` lookup).
        for tid in &held_a {
            let Some(td) = traits_tbl.get_by_key(tid) else {
                continue;
            };
            for lk in &td.likes {
                if b_matches_target(lk) {
                    op += like_w;
                }
            }
            for dlk in &td.dislikes {
                if b_matches_target(dlk) {
                    op -= dislike_w;
                }
            }
        }
    }

    let sa = npc.parsed_sect_id().and_then(|sid| db.sects.get(sid));
    let sb = target.parsed_sect_id().and_then(|sid| db.sects.get(sid));
    let al_a = sa.and_then(|s| s.alignment.as_deref()).unwrap_or("");
    let al_b = sb.and_then(|s| s.alignment.as_deref()).unwrap_or("");
    let opposite = (al_a == "chinh" && al_b == "ma") || (al_a == "ma" && al_b == "chinh");
    let rival = sa.zip(sb).is_some_and(|(a_s, b_s)| {
        a_s.relation
            .as_ref()
            .and_then(|r| r.get(&b_s.id))
            .and_then(Value::as_str)
            .is_some_and(|rel| matches!(rel, "feud" | "war"))
    });

    if let Some(ref c) = cached {
        let traits_tbl = &c.facts.rules.traits;
        for tid in &held_b {
            if let Some(td) = traits_tbl.get_by_key(tid) {
                op += td
                    .regard
                    .get("bias_all")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0);
                if let Some(bd) = td.regard.get("bias_dir").and_then(DataVal::as_f64)
                    && td
                        .regard
                        .get("toward")
                        .and_then(DataVal::as_str)
                        .is_some_and(|tw| tw.contains("righteous"))
                    && al_a == "chinh"
                {
                    op += bd;
                }
            }
        }
        for tid in &held_a {
            if let Some(td) = traits_tbl.get_by_key(tid)
                && let Some(bd) = td.regard.get("bias_dir").and_then(DataVal::as_f64)
            {
                let tw = td
                    .regard
                    .get("toward")
                    .and_then(DataVal::as_str)
                    .unwrap_or("");
                if (tw.contains("rival") && rival) || (tw.contains("opposite") && opposite) {
                    op += bd;
                }
            }
        }
    }

    let mut target_regard = 0.0_f64;
    if let Some(ref c) = cached
        && let Some(nt) = npc.npc_traits.as_ref()
    {
        for g in &nt.gained {
            if !g.target.is_empty()
                && g.target == target.id
                && let Some(td) = c.facts.rules.traits.get_by_key(&g.id)
            {
                target_regard += td
                    .regard
                    .get("target")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0);
            }
        }
    }

    let ties_enabled = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("ties_enabled"))
        .and_then(Value::as_bool)
        .unwrap_or(true);
    if ties_enabled
        && let (Ok(aid), Ok(bid)) = (npc.id.parse::<PersonId>(), target.id.parse::<PersonId>())
    {
        let tcfg = sim_world::ties::TiesConfig::default();
        let tv = sim_world::ties::tie_value(&tcfg, db, aid, bid, abs_season);
        let en = sim_world::ties::enmity_value(&tcfg, db, aid, bid, abs_season);
        if target_regard < 0.0 {
            op += tv - en + target_regard.min(en);
        } else {
            op += tv + target_regard;
        }
        target_regard = 0.0;
    } else if npc.master_id.as_deref() == Some(target.id.as_str())
        || target.master_id.as_deref() == Some(npc.id.as_str())
    {
        op += tie_master_w;
    }

    if let Some(sb_rec) = sb
        && sb_rec.leader_id.as_deref() == Some(target.id.as_str())
        && npc.sect_id.as_deref() == Some(sb_rec.id.as_str())
    {
        op += tie_own_head_w;
    }
    if let (Some(sa_rec), Some(sb_rec)) = (sa, sb) {
        if sa_rec.id == sb_rec.id {
            op += sect_same_w;
        } else if !npc.is_player && !target.is_player {
            let s_att = sa_rec
                .attitude
                .as_ref()
                .and_then(|a| a.get(&sb_rec.id))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            op += sect_k_w * s_att;
        }
    }
    op += target_regard;
    op.clamp(-100.0, 100.0)
}

/// Computes Formula F3 first-meeting initial attitude `att0` (`npc_traits.gd:1734-1748`, `RC15-4B-P1-10`):
/// `clamp(round(opinion(npc, actor) + k_st * standing), hostile_threshold + 1, att0_max)`.
#[must_use]
pub(crate) fn compute_first_meeting_att0(
    db: &WorldDb,
    npc: &PersonRecord,
    actor: &PersonRecord,
    abs_season: i64,
) -> i64 {
    let cached = crate::data_cache::get_cached_story_data();
    let op_cfg = cached
        .as_deref()
        .and_then(|c| c.facts.rules.traits_meta.config.get("opinion"));
    let k_st = op_cfg
        .and_then(|m| m.get("k_st"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let att0_max = op_cfg
        .and_then(|m| m.get("att0_max"))
        .and_then(DataVal::as_i64)
        .unwrap_or(30);
    let hostile_threshold = cached
        .as_deref()
        .and_then(|c| c.npc_interactions.knobs.get("hostile_threshold"))
        .and_then(DataVal::as_i64)
        .unwrap_or(-30);
    let standing = npc
        .parsed_sect_id()
        .zip(actor.id.parse::<PersonId>().ok())
        .map_or(0.0, |(sid, aid)| {
            let key = sim_world::sects::members::standing_key(sid, aid);
            db.standing.get(&key).map_or(0.0, |r| r.standing)
        });
    let op = compute_npc_opinion(db, npc, actor, abs_season);
    let raw = sim_core::gmath::roundf(op + k_st * standing) as i64;
    raw.clamp(hostile_threshold + 1, att0_max)
}

/// Formula B yearly drift: moves every met living non-player, non-beast NPC's attitude by
/// `±yearly_drift_step` (`±1`) toward their baseline computed opinion of `player_id`, clamped to
/// `-100..=100` (oracle `interaction_service.gd:2635-2645`, `RC4B-P2-17`).
pub fn yearly_attitude_drift(db: &mut WorldDb, player_id: PersonId, abs_season: i64) -> usize {
    let Some(player_snap) = db.people.get(player_id).cloned() else {
        return 0;
    };
    let cached = crate::data_cache::get_cached_story_data();
    let k_i64 = |key: &str, def: i64| {
        cached
            .as_deref()
            .and_then(|c| c.npc_interactions.knobs.get(key))
            .and_then(DataVal::as_i64)
            .unwrap_or(def)
    };
    let step = k_i64("yearly_drift_step", 1).max(1);
    let lo = k_i64("relationship_min", -100);
    let hi = k_i64("relationship_max", 100);

    let targets: Vec<(PersonId, i64)> = db
        .living()
        .iter()
        .copied()
        .filter_map(|pid| {
            if pid == player_id {
                return None;
            }
            let npc = db.people.get(pid)?;
            if npc.is_player || npc.is_beast || npc.met_player != Some(true) {
                return None;
            }
            let cur = read_attitude(npc.attitude.as_ref());
            let opinion = compute_npc_opinion(db, npc, &player_snap, abs_season);
            let goal = sim_core::gmath::roundf(opinion) as i64;
            let diff = goal - cur;
            let next = if diff == 0 {
                cur.clamp(lo, hi)
            } else {
                (cur + step.min(diff.abs()) * diff.signum()).clamp(lo, hi)
            };
            (next != cur).then_some((pid, next))
        })
        .collect();
    let count = targets.len();
    for (pid, next) in targets {
        if let Some(p) = db.people.get_mut(pid) {
            p.attitude = Some(Value::Number(next.into()));
        }
    }
    count
}
