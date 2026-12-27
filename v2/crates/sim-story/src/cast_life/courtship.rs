//! Courtship stage gating, branch evaluation, mutation execution, and living cast lookup
//! helpers for `cast_life::arrivals` (mirrors v1 `cast_life_engine.gd:880-1085`).

use serde_json::{Value, json};
use sim_core::{EventId, OrdMap, PersonId};
use sim_state::WorldDb;
use sim_world::{
    tick_ctx::{ActorClaims, TickCtx},
    ties::ties_ops::{TiesConfig, soft_s},
};

use crate::cast_life::arrivals::{
    CLAIM_OWNER, CourtshipArcDef, CourtshipStageRuntime, is_player_courting_ex,
};
pub(super) use crate::cast_life::courtship_ops::read_str_list;
use crate::cast_life::courtship_ops::{
    CourtshipLogSpec, apply_courtship_leave_sect, apply_courtship_ties, apply_flag_list,
    apply_sect_att_delta, find_living_by_key_or_id, log_courtship_event, read_val_str_list,
};
use crate::cast_life::marriages::{are_sects_at_war, can_pair_marry_ex};
use crate::data_cache::{StoryTieOpts, enqueue_story_tie_op_opts};
use crate::events::conditions::has_flag_active;
use crate::events::validator::{
    is_actor_claimed_synced, release_actor_claim_synced, try_claim_actor_synced,
};

/// Advances eligible authored NPC-to-NPC courtship arcs deterministically (no invented RNG gate).
pub(super) fn tick_courtships(
    db: &mut WorldDb,
    courtships: &[CourtshipArcDef],
    cast_index: &OrdMap<String, Vec<PersonId>>,
    max_court: usize,
    state: &mut OrdMap<String, Value>,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> (Vec<String>, Vec<EventId>, bool) {
    let mut advanced_ids = Vec::new();
    let mut event_ids = Vec::new();
    let court_map = state.get("courtships").and_then(Value::as_object);
    let mut pending_court: Vec<(String, Value)> = Vec::new();
    let mut dirty = false;

    for arc in courtships {
        if ctx.year < arc.start_year {
            continue;
        }
        let prev = court_map.and_then(|m| m.get(&arc.id));
        let outcome_prev = prev
            .and_then(|v| v.get("outcome"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let done_prev = prev
            .and_then(|v| v.get("done"))
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let stage = prev
            .and_then(|v| v.get("stage"))
            .and_then(Value::as_u64)
            .unwrap_or(0) as u32;
        let last_season = prev
            .and_then(|v| v.get("last_season"))
            .and_then(Value::as_i64)
            .unwrap_or(-999_999);
        if done_prev || !outcome_prev.is_empty() || stage >= arc.total_stages.max(1) {
            continue;
        }
        let claim_ref = format!("{CLAIM_OWNER}:courtship:{}", arc.id);
        let (Some(pa), Some(pb)) = (
            find_living_by_key_or_id(db, cast_index, &arc.actor_a),
            find_living_by_key_or_id(db, cast_index, &arc.actor_b),
        ) else {
            if stage > 0 {
                release_pair(db, claims, &claim_ref, &arc.actor_a, &arc.actor_b);
            }
            continue;
        };
        if pa == pb {
            continue;
        }
        // Run stale-claim cleanup for interrupted `stage > 0` arcs BEFORE `max_court` cap (`RC4A-P1-09`).
        if !can_pair_marry_ex(db, pa, pb, ctx.player_id, true) {
            if stage > 0 {
                release_actor_claim_synced(db, claims, pa, Some(&claim_ref));
                release_actor_claim_synced(db, claims, pb, Some(&claim_ref));
            }
            continue;
        }
        if is_player_courting_ex(
            db,
            pa,
            ctx.player_id,
            &arc.protected_romance_flags,
            ctx.abs_season,
        ) || is_player_courting_ex(
            db,
            pb,
            ctx.player_id,
            &arc.protected_romance_flags,
            ctx.abs_season,
        ) {
            if stage > 0 {
                release_actor_claim_synced(db, claims, pa, Some(&claim_ref));
                release_actor_claim_synced(db, claims, pb, Some(&claim_ref));
            }
            continue;
        }
        if advanced_ids.len() >= max_court {
            continue;
        }
        if is_actor_claimed_synced(db, claims, pa, Some(&claim_ref), ctx.abs_season)
            || is_actor_claimed_synced(db, claims, pb, Some(&claim_ref), ctx.abs_season)
        {
            continue;
        }
        let Some(st_def) = arc.stages.get(stage as usize) else {
            continue;
        };
        if !stage_gates_pass(db, st_def, stage, last_season, pa, pb, ctx) {
            continue;
        }

        let resolve_sect_slug = |raw: &str| -> String {
            if raw.is_empty() {
                return String::new();
            }
            if raw.parse::<sim_core::SectId>().is_ok() {
                return raw.to_owned();
            }
            db.sects
                .iter()
                .find(|(_, s)| s.key == raw || s.id == raw)
                .map_or_else(|| raw.to_owned(), |(id, _)| id.to_string())
        };
        let origin_a = prev
            .and_then(|v| v.get("origin_sect_a"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(resolve_sect_slug)
            .or_else(|| {
                db.people.get(pa).and_then(|p| {
                    p.sect_id
                        .clone()
                        .filter(|s| !s.is_empty())
                        .or_else(|| crate::story_facts::former_sect_of(p).map(str::to_owned))
                })
            })
            .or_else(|| (!arc.sect_a.is_empty()).then(|| resolve_sect_slug(&arc.sect_a)))
            .unwrap_or_default();
        let origin_b = prev
            .and_then(|v| v.get("origin_sect_b"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(resolve_sect_slug)
            .or_else(|| {
                db.people.get(pb).and_then(|p| {
                    p.sect_id
                        .clone()
                        .filter(|s| !s.is_empty())
                        .or_else(|| crate::story_facts::former_sect_of(p).map(str::to_owned))
                })
            })
            .or_else(|| (!arc.sect_b.is_empty()).then(|| resolve_sect_slug(&arc.sect_b)))
            .unwrap_or_default();
        let live_sa = db
            .people
            .get(pa)
            .and_then(|p| p.sect_id.clone())
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| origin_a.clone());
        let live_sb = db
            .people
            .get(pb)
            .and_then(|p| p.sect_id.clone())
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| origin_b.clone());
        let at_war = are_sects_at_war(db, &live_sa, &live_sb);
        let branch = match select_courtship_branch(db, &st_def.branches, at_war, ctx.abs_season) {
            BranchPick::Matched(br) => br,
            BranchPick::Empty | BranchPick::Blocked => continue,
        };

        let next_stage = stage + 1;
        let branch_id = branch
            .get("branch_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map_or_else(|| format!("stage_{next_stage}"), str::to_owned);
        let mut outcome = branch
            .get("outcome")
            .and_then(Value::as_str)
            .unwrap_or("")
            .trim()
            .to_owned();
        let grant_dao_lu = branch
            .get("grant_dao_lu")
            .and_then(Value::as_bool)
            .unwrap_or(outcome == "dao_lu");
        let is_parted = outcome == "parted";
        let is_terminal =
            grant_dao_lu || !outcome.is_empty() || next_stage >= arc.total_stages.max(1);

        if !is_terminal {
            let next_def = arc.stages.get(next_stage as usize);
            let next_wait = next_def
                .and_then(|ns| ns.min_seasons_since_prev)
                .unwrap_or(0)
                .max(0);
            let year_wait = next_def
                .and_then(|ns| ns.min_year)
                .map_or(0, |my| (my - ctx.year).max(0) * 4);
            let until = ctx.abs_season + i64::from(next_wait.max(year_wait.min(24)).max(4) + 2);
            if !try_claim_actor_synced(
                db,
                claims,
                pa,
                CLAIM_OWNER,
                &claim_ref,
                until,
                ctx.abs_season,
            ) || !try_claim_actor_synced(
                db,
                claims,
                pb,
                CLAIM_OWNER,
                &claim_ref,
                until,
                ctx.abs_season,
            ) {
                release_actor_claim_synced(db, claims, pa, Some(&claim_ref));
                release_actor_claim_synced(db, claims, pb, Some(&claim_ref));
                continue;
            }
        }

        if grant_dao_lu {
            let allow_vow_break = branch
                .get("allow_vow_break")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            if !can_pair_marry_ex(db, pa, pb, ctx.player_id, allow_vow_break) {
                if stage > 0 {
                    release_actor_claim_synced(db, claims, pa, Some(&claim_ref));
                    release_actor_claim_synced(db, claims, pb, Some(&claim_ref));
                }
                continue;
            }
            crate::story_facts::set_synchronous_dao_lu(db, pa, pb);
            // Delegate `"dao_lu_bond"` memory creation solely to `S8b` `ties_pin.rs`.
            enqueue_story_tie_op_opts(
                db,
                "pinned",
                pa,
                pb,
                StoryTieOpts {
                    strength: 0,
                    abs_season: ctx.abs_season,
                    cause_kind: "courtship_dao_lu",
                    allow_taboo: false,
                    authored: true,
                    allow_vow_break,
                    deed: false,
                },
            );
            if outcome.is_empty() {
                outcome = "dao_lu".to_owned();
            }
        }

        apply_courtship_ties(db, pa, pb, ctx.player_id, branch, ctx.abs_season, is_parted);
        apply_courtship_leave_sect(db, pa, pb, cast_index, branch, ctx.year, ctx.season);
        if let Some(sr_delta) = branch.get("sect_relations_delta").and_then(Value::as_f64)
            && sr_delta.abs() > 1e-6
            && !live_sa.is_empty()
            && !live_sb.is_empty()
            && live_sa != live_sb
        {
            apply_sect_att_delta(db, &live_sa, &live_sb, sr_delta);
        }
        apply_flag_list(db, &st_def.set_world_flags, true);
        apply_flag_list(db, &read_val_str_list(branch.get("set_world_flags")), true);
        apply_flag_list(db, &st_def.clear_world_flags, false);
        apply_flag_list(
            db,
            &read_val_str_list(branch.get("clear_world_flags")),
            false,
        );

        if let Some(eid) = log_courtship_event(
            db,
            ctx,
            &CourtshipLogSpec {
                arc_id: &arc.id,
                stage: next_stage,
                branch_id: &branch_id,
                branch,
                pa,
                pb,
                sa: &live_sa,
                sb: &live_sb,
                grant_dao_lu,
                outcome: &outcome,
            },
        ) {
            event_ids.push(eid);
        }

        let mut next_prog = serde_json::Map::new();
        next_prog.insert("stage".to_owned(), json!(next_stage));
        next_prog.insert("last_season".to_owned(), json!(ctx.abs_season));
        next_prog.insert("outcome".to_owned(), json!(outcome));
        if is_terminal {
            next_prog.insert("done".to_owned(), Value::Bool(true));
        }
        if !origin_a.is_empty() {
            next_prog.insert("origin_sect_a".to_owned(), json!(origin_a));
        }
        if !origin_b.is_empty() {
            next_prog.insert("origin_sect_b".to_owned(), json!(origin_b));
        }
        pending_court.push((arc.id.clone(), Value::Object(next_prog)));
        if is_terminal {
            release_actor_claim_synced(db, claims, pa, Some(&claim_ref));
            release_actor_claim_synced(db, claims, pb, Some(&claim_ref));
        }
        advanced_ids.push(arc.id.clone());
        dirty = true;
    }

    if dirty {
        if !matches!(state.get("courtships"), Some(Value::Object(_))) {
            state.insert(
                "courtships".to_owned(),
                Value::Object(serde_json::Map::new()),
            );
        }
        if let Some(Value::Object(cm)) = state.get_mut("courtships") {
            for (k, v) in pending_court {
                cm.insert(k, v);
            }
        }
    }
    (advanced_ids, event_ids, dirty)
}

fn release_pair(db: &mut WorldDb, claims: &mut ActorClaims, claim_ref: &str, a: &str, b: &str) {
    let mut pids = Vec::new();
    for raw in [a, b] {
        if let Ok(pid) = raw.parse::<PersonId>() {
            pids.push(pid);
        } else if let Some(pid) = db
            .people
            .iter()
            .find(|(_, p)| p.cast_key.as_deref() == Some(raw))
            .map(|(id, _)| id)
        {
            pids.push(pid);
        }
    }
    for pid in pids {
        release_actor_claim_synced(db, claims, pid, Some(claim_ref));
    }
}

fn stage_gates_pass(
    db: &WorldDb,
    st_def: &CourtshipStageRuntime,
    stage: u32,
    last_season: i64,
    pa: PersonId,
    pb: PersonId,
    ctx: &TickCtx,
) -> bool {
    if let Some(my) = st_def.min_year
        && ctx.year < my
    {
        return false;
    }
    if let Some(max_y) = st_def.max_year
        && max_y > 0
        && ctx.year > max_y
    {
        return false;
    }
    if stage > 0
        && let Some(wait) = st_def.min_seasons_since_prev
        && ctx.abs_season - last_season < i64::from(wait)
    {
        return false;
    }
    if let Some(min_fr) = st_def.min_friend
        && min_fr > 0
    {
        let cfg = TiesConfig::default();
        let fr_pts = db
            .tie_by_pair(pa, pb)
            .and_then(|tid| db.ties.get(tid))
            .filter(|t| {
                t.soft
                    .as_ref()
                    .and_then(|s| s.get("kind"))
                    .and_then(Value::as_str)
                    == Some("friend")
            })
            .map_or(0, |t| soft_s(&cfg, t, pa, ctx.abs_season) / 100);
        if fr_pts < i64::from(min_fr) {
            return false;
        }
    }
    if st_def
        .requires_flags
        .iter()
        .any(|f| !has_flag_active(db, "world", f, ctx.abs_season))
    {
        return false;
    }
    if !st_def.requires_any_flags.is_empty()
        && !st_def
            .requires_any_flags
            .iter()
            .any(|f| has_flag_active(db, "world", f, ctx.abs_season))
    {
        return false;
    }
    if st_def
        .forbidden_flags
        .iter()
        .any(|f| has_flag_active(db, "world", f, ctx.abs_season))
    {
        return false;
    }
    true
}

enum BranchPick<'a> {
    Matched(&'a Value),
    Empty,
    Blocked,
}

fn select_courtship_branch<'a>(
    db: &WorldDb,
    branches: &'a [Value],
    at_war: bool,
    abs_season: i64,
) -> BranchPick<'a> {
    if branches.is_empty() {
        return BranchPick::Empty;
    }
    for br in branches {
        match br.get("requires_sect_war") {
            Some(Value::Bool(true)) if !at_war => continue,
            Some(Value::String(s)) => {
                let norm = s.trim().to_ascii_lowercase();
                if (norm == "peace" && at_war) || (norm == "war" && !at_war) {
                    continue;
                }
            }
            _ => {}
        }
        let req_flags = read_val_str_list(br.get("requires_flags"));
        if req_flags
            .iter()
            .any(|f| !has_flag_active(db, "world", f, abs_season))
        {
            continue;
        }
        let forb_flags = read_val_str_list(br.get("forbidden_flags"));
        if forb_flags
            .iter()
            .any(|f| has_flag_active(db, "world", f, abs_season))
        {
            continue;
        }
        return BranchPick::Matched(br);
    }
    BranchPick::Blocked
}
