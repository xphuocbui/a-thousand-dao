//! Dao Lu co-residence, sworn sibling help, great projects, and succession split from `story.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::PersonId;
use sim_state::WorldDb;
use sim_story::interaction::service::{call_sworn_sibling_help, co_reside_dao_lu, separate_dao_lu};
use sim_story::succession::{
    heir_karma_cost, inherit_abode, is_eligible_heir, list_eligible_heirs,
    try_settle_heir_estate_with_priorities,
};
use sim_world::auctions::cleanup_for_detach;
use sim_world::provinces::great_projects::{contribute_project, start_refinement_order};

use crate::actions::{
    ActionCtx, ack, err, item_template_id, parse_item_id, parse_person_id, push_story_event,
};
use crate::views::resolve_person_id;

use super::story_life_baselines::{
    capture_heir_achievement_baselines, clear_stale_session_heir_baselines,
    inherit_lineage_great_project_patronage, materialize_heir_natal_tenure,
    reset_knowledge_for_succession,
};
use super::story_rebirth::{
    SucceedLifeOpts, abode_reattune_fee_lt, apply_reattune_full_grade, execute_rebirth_succession,
    handle_gp_access_action, release_declined_abode,
};

pub fn co_reside_dao_lu_cmd(target_id: &str, enable: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(spouse_id) = parse_person_id(target_id) else {
        return err("not_dao_lu", "not_dao_lu");
    };
    if !enable {
        // IC-06 [CONTRACT-SYNC]: Delegate separation to canonical `sim_story::interaction::service::separate_dao_lu`
        // so `co_residing_with`, legacy `co_residing`, and `spouse.home_id` are all cleared cleanly.
        let out = separate_dao_lu(ctx.db, pid, spouse_id);
        return if out.ok {
            ack("co_reside_dao_lu", format!("separated from {target_id}"))
        } else {
            err(&out.reason, out.reason.clone())
        };
    }
    let out = co_reside_dao_lu(ctx.db, pid, spouse_id, ctx.year, ctx.season);
    if out.ok {
        ack("co_reside_dao_lu", format!("co-residing with {target_id}"))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn call_sworn_sibling_help_cmd(
    target_id: &str,
    _reason: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sib_id) = parse_person_id(target_id) else {
        return err("not_ket_nghia", "not_ket_nghia");
    };
    let sib_realm = ctx.db.people.get(sib_id).map_or(0, |p| p.realm_index);
    let realm_aid_cap = sim_story::interaction::sworn_help_realm_stipend(ctx.game_data, sib_realm);
    let out = call_sworn_sibling_help(ctx.db, pid, sib_id, ctx.abs_season(), realm_aid_cap);
    if out.ok {
        let msg = if out.stones_moved > 0.0 {
            format!("called {target_id} (+{:.0} LT)", out.stones_moved)
        } else {
            format!("called {target_id}")
        };
        ack("call_sworn_sibling_help", msg)
    } else {
        let code = if out.reason == "not_sworn_sibling" {
            "not_ket_nghia"
        } else {
            &out.reason
        };
        err(code, code)
    }
}

fn non_empty_opt_eq(a: Option<&str>, b: Option<&str>) -> bool {
    a.filter(|s| !s.is_empty())
        .is_some_and(|x| b.filter(|s| !s.is_empty()) == Some(x))
}

pub fn great_project_action_cmd(
    project_id: &str,
    action: &str,
    amount_lt: f64,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if ctx.db.great_projects.get(&project_id.to_owned()).is_none() {
        return err("missing_place", "missing_place");
    }
    let (verb, name_arg) = match action.split_once(':') {
        Some((v, rest)) => (v.trim(), Some(rest.trim())),
        None => (action.trim(), None),
    };
    match verb {
        "pledge" | "fund" | "repair" => {
            if !amount_lt.is_finite() || amount_lt <= 0.0 {
                return err("invalid_amount", "amount must be positive");
            }
            // RC5A-P2-12: Require co-location, ownership, or sponsoring sect affiliation.
            let can_contribute = ctx
                .db
                .great_projects
                .get(&project_id.to_owned())
                .is_some_and(|rec| {
                    ctx.db.people.get(pid).is_some_and(|p| {
                        let pid_s = pid.to_string();
                        p.location_id.as_deref() == Some(rec.place_id.as_str())
                            || p.home_id.as_deref() == Some(rec.place_id.as_str())
                            || rec.owner_player_id.as_deref() == Some(pid_s.as_str())
                            || non_empty_opt_eq(
                                p.sect_id.as_deref(),
                                rec.founder_sect_id.as_deref(),
                            )
                    })
                });
            if !can_contribute {
                return err(
                    "not_at_project",
                    "Travel to the project site or belong to its sponsoring sect to contribute.",
                );
            }
            if verb == "repair"
                && ctx
                    .db
                    .great_projects
                    .get(&project_id.to_owned())
                    .is_some_and(|r| {
                        r.damaged_stage == 0
                            && r.work_phase != "repair"
                            && r.standing_state == "intact"
                    })
            {
                return err("not_damaged", "This great project does not need repair.");
            }
            let holder = ctx.holder_of(pid);
            if ctx.db.ledger.balance(&holder) + 1e-9 < amount_lt {
                return err("insufficient_stones", "insufficient stones");
            }
            match contribute_project(ctx.db, project_id, pid, amount_lt) {
                Ok(added) => ack(
                    "great_project_action",
                    format!("{verb} {project_id}: +{added:.0} LT"),
                ),
                Err(e) => err("project_error", e.to_string()),
            }
        }
        "refine" => match start_refinement_order(ctx.db, project_id, pid) {
            Ok(cost) => ack(
                "great_project_action",
                format!("refine {project_id}: opened refinement order ({cost:.0} LT)"),
            ),
            Err(e) => err("project_error", e.to_string()),
        },
        "name" => {
            let allowed = ctx
                .db
                .great_projects
                .get(&project_id.to_owned())
                .is_some_and(|rec| {
                    ctx.db.people.get(pid).is_some_and(|p| {
                        p.home_id.as_deref() == Some(rec.place_id.as_str())
                            || (non_empty_opt_eq(
                                rec.founder_sect_id.as_deref(),
                                p.sect_id.as_deref(),
                            ) && matches!(
                                p.sect_rank.as_deref(),
                                Some("tong_chu" | "truong_lao")
                            ))
                    })
                });
            if !allowed {
                return err(
                    "forbidden",
                    "Only the founder or owning sect elder may rename this project.",
                );
            }
            let pending_name = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.extras.get("pending_project_name"))
                .and_then(Value::as_str)
                .map(str::to_owned);
            let chosen_name: String = name_arg
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or(pending_name)
                .unwrap_or_else(|| format!("Monument {project_id}"))
                .chars()
                .take(60)
                .collect();
            if let Some(rec) = ctx.db.great_projects.get_mut(&project_id.to_owned()) {
                rec.custom_name_en = Some(chosen_name.clone());
                rec.custom_name_vi = Some(chosen_name.clone());
                rec.extras
                    .insert("custom_name".to_owned(), Value::String(chosen_name.clone()));
            }
            push_story_event(
                ctx,
                "great_project_named",
                None,
                format!("Great Project {project_id} named '{chosen_name}'."),
                false,
                vec![Value::String(pid.to_string())],
                vec![Value::String(project_id.to_owned())],
            );
            ack(
                "great_project_action",
                format!("named {project_id} -> '{chosen_name}'"),
            )
        }
        "toggle_public_access"
        | "public_access"
        | "toggle_pass"
        | "toggle_personal_pass"
        | "toggle_access"
        | "toggle_great_project_access" => {
            handle_gp_access_action(project_id, verb, name_arg, amount_lt, pid, ctx)
        }
        _ => err("invalid_work_mode", "invalid_work_mode"),
    }
}

pub fn succeed_life_cmd(heir_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    succeed_life_cmd_full(
        &SucceedLifeOpts {
            heir_id,
            ..SucceedLifeOpts::default()
        },
        ctx,
    )
}

pub fn succeed_life_cmd_ex(
    heir_id: Option<&str>,
    inherit_abode_opt: Option<bool>,
    reattune_abode_opt: Option<bool>,
    priority_item_ids: Option<&[String]>,
    extra_perks: Option<u32>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    succeed_life_cmd_full(
        &SucceedLifeOpts {
            heir_id,
            inherit_abode: inherit_abode_opt,
            reattune_abode: reattune_abode_opt,
            priority_item_ids,
            extra_perks,
            ..SucceedLifeOpts::default()
        },
        ctx,
    )
}

pub fn succeed_life_cmd_full(opts: &SucceedLifeOpts<'_>, ctx: &mut ActionCtx<'_>) -> Reply {
    let heir_id = opts.heir_id;
    let inherit_abode_opt = opts.inherit_abode;
    let reattune_abode_opt = opts.reattune_abode;
    let priority_item_ids = opts.priority_item_ids;
    let extra_perks = opts.extra_perks;
    let deferred_pid =
        crate::actions::observer::deferred_continue_succession_pid(ctx.session, ctx.db);
    let is_deferred_watch_continue = deferred_pid.is_some() && *ctx.observer_mode;
    if !is_deferred_watch_continue {
        if !ctx.session.life_over {
            return err("life_not_over", "Succession is only available after death.");
        }
        if ctx.session.playthrough_mode != "continue"
            || ctx.session.playthrough_status != "succession"
        {
            return err(
                "continue_not_enabled",
                "Heir succession requires continue mode in succession status.",
            );
        }
    }
    let Some(old_pid) = deferred_pid.or_else(|| parse_person_id(&ctx.session.player_id)) else {
        return err("no_player", "No predecessor player record.");
    };
    if heir_id.map(str::trim).is_none_or(str::is_empty) && opts.has_rebirth_request() {
        return execute_rebirth_succession(old_pid, opts, ctx);
    }
    let known_killer =
        crate::ticker::helpers_state::resolve_known_killer(ctx.session, ctx.db.people.get(old_pid));
    let next_pid = match heir_id.filter(|s| !s.is_empty()) {
        Some(raw) => {
            let Some(cid) = parse_person_id(raw) else {
                return err("ineligible_heir", "Invalid heir ID.");
            };
            if !is_eligible_heir(ctx.db, old_pid, cid, known_killer) {
                return err(
                    "ineligible_heir",
                    format!("'{raw}' is not an eligible heir."),
                );
            }
            cid
        }
        None => match list_eligible_heirs(ctx.db, old_pid, known_killer)
            .into_iter()
            .next()
        {
            Some(cid) => cid,
            None => return err("no_heir", "No eligible living heir available."),
        },
    };
    let heir_realm = ctx.db.people.get(next_pid).map_or(0, |p| p.realm_index);
    let extra_perk_cnt = extra_perks.unwrap_or(0).min(10);
    let karma_cost = heir_karma_cost(heir_realm) + i64::from(extra_perk_cnt);
    if ctx.session.karma < karma_cost {
        return err(
            "insufficient_karma",
            format!("Need {karma_cost} Karma (have {}).", ctx.session.karma),
        );
    }
    let snap = (ctx.db.clone(), ctx.session.clone(), *ctx.observer_mode);
    ctx.session.karma -= karma_cost;

    let _ = crate::actions::refining::cancel_sealing_job_inner(ctx.db, old_pid);
    let _ = cleanup_for_detach(ctx.db, old_pid);
    let want_abode = inherit_abode_opt.unwrap_or(true);
    let orig_abode_grade = ctx
        .db
        .people
        .get(old_pid)
        .and_then(|p| p.abode_grade)
        .unwrap_or(0);
    let mut inherited_abode_grade = if want_abode {
        inherit_abode(ctx.db, old_pid, next_pid)
    } else {
        release_declined_abode(ctx.db, old_pid);
        0
    };
    let mut parsed_priority_ids: Vec<sim_core::ItemId> = Vec::new();
    if let Some(p_ids) = priority_item_ids {
        for raw_iid in p_ids {
            if let Some(iid) = parse_item_id(raw_iid)
                && !parsed_priority_ids.contains(&iid)
            {
                parsed_priority_ids.push(iid);
            }
        }
    }
    let settlement = match try_settle_heir_estate_with_priorities(
        ctx.db,
        old_pid,
        next_pid,
        inherited_abode_grade > 0,
        &parsed_priority_ids,
    ) {
        Ok(s) => s,
        Err(e) => {
            (*ctx.db, *ctx.session, *ctx.observer_mode) = snap;
            return err("succession_error", e.to_string());
        }
    };
    let mut abode_reattuned = false;
    if reattune_abode_opt == Some(true) && inherited_abode_grade > 0 {
        let target_grade = orig_abode_grade.max(inherited_abode_grade);
        let fee = abode_reattune_fee_lt(target_grade);
        if let Ok(full_grade) = apply_reattune_full_grade(ctx.db, next_pid, target_grade, fee) {
            inherited_abode_grade = full_grade;
            abode_reattuned = true;
        }
    }
    inherit_lineage_great_project_patronage(ctx.db, old_pid, next_pid);
    materialize_heir_natal_tenure(ctx.db, next_pid, ctx.abs_season());
    // RC16-5A-04 (`IC-W16-M3-INT-04`): release promoted heir's active NPC arcs & ActorClaims.
    if let Some(claims) = ctx.claims.as_deref_mut() {
        crate::ticker::helpers_cycles::release_possessed_npc_arcs(
            ctx.db,
            claims,
            ctx.year,
            ctx.season,
            next_pid,
            ctx.game_data,
        );
    } else {
        let mut local_claims = sim_world::ActorClaims::default();
        crate::ticker::helpers_cycles::release_possessed_npc_arcs(
            ctx.db,
            &mut local_claims,
            ctx.year,
            ctx.season,
            next_pid,
            ctx.game_data,
        );
    }
    let (prev_realm, prev_name, prev_age, prev_cause, prev_origin, prev_birth_mode) =
        ctx.db.people.get(old_pid).map_or(
            (
                0,
                String::new(),
                0.0,
                String::new(),
                "wanderer".to_owned(),
                "thien_dinh".to_owned(),
            ),
            |p| {
                (
                    p.realm_index,
                    p.name.clone(),
                    p.age,
                    p.death_cause.clone().unwrap_or_default(),
                    p.origin
                        .as_deref()
                        .or_else(|| p.extras.get("origin").and_then(Value::as_str))
                        .unwrap_or("wanderer")
                        .to_owned(),
                    p.birth_mode
                        .as_deref()
                        .filter(|s| !s.is_empty())
                        .unwrap_or("thien_dinh")
                        .to_owned(),
                )
            },
        );
    ctx.session.past_ties.push(json!({
        "kind": "lineage", "from_id": old_pid.to_string(), "from_name": prev_name,
        "to_id": next_pid.to_string(), "year": ctx.year,
        "name": prev_name, "realm": prev_realm, "age": prev_age,
        "death_cause": prev_cause, "origin": prev_origin,
    }));
    // Flush predecessor's per-life secrets into account Codex BEFORE switching `player_id` and
    // zeroing `k_new_this_life` (including Watch-Then-Rebirth `T-101`, `RC-W6AR6-08`).
    crate::codex_discovery::record_codex_knowledge_secrets_for_predecessor(
        ctx.session,
        ctx.db,
        old_pid,
    );
    *ctx.observer_mode = false;
    ctx.session.playthrough_mode = "continue".to_owned();
    ctx.session.playthrough_status = "active".to_owned();
    ctx.session.player_id = next_pid.to_string();
    crate::actions::observer::clear_deferred_continue_succession(ctx.db);
    if ctx.db.world.w_observer_state.is_some() {
        crate::lifecycle::sync_observer_session_mode(ctx.db, ctx.session, false);
    }
    ctx.session.start_realm_this_life = heir_realm;
    ctx.session.life_over = false;
    ctx.session.is_heir_life = true;
    // Reset per-life Karma/discovery counters & ADR-0007 life-scoped frontend state (`RC16-5A-04`).
    ctx.session.k_new_this_life = 0;
    ctx.session.recognition_used = 0;
    ctx.session.co_duyen_used.clear();
    ctx.session.season_time_used = 0.0;
    ctx.session.frontend.focus_baselines.clear();
    ctx.session.frontend.once_per_bottleneck = false;
    ctx.session.frontend.once_per_lifespan = false;
    let can_write_codex = !ctx.session.cheated
        && prev_birth_mode == "thien_dinh"
        && !crate::ticker::helpers_state::is_sandbox_authorized(ctx.session, ctx.db);
    reset_knowledge_for_succession(
        ctx.db,
        ctx.session,
        ctx.game_data,
        old_pid,
        next_pid,
        can_write_codex,
    );
    let heir_stage = ctx.db.people.get(next_pid).map_or(0, |p| p.stage.max(0));
    if let Some(np) = ctx.db.people.get_mut(next_pid) {
        np.season_time_used = Some(0.0);
        // Clear inherited travel/NPC agent state (`RC16-5A-04`).
        np.extras.shift_remove("travel_job");
        if let Some(ag) = np.agent.as_mut().and_then(Value::as_object_mut) {
            ag.remove("travel");
            ag.insert(
                "state".to_owned(),
                Value::String("IDLE_CULTIVATING".to_owned()),
            );
        }
        // Mirror v1 `session_succession.gd:824-828`: inherit birth mode & reset per-life achievement state.
        np.birth_mode = Some(prev_birth_mode.clone());
        np.ever_joined_sect = Some(np.sect_id.as_deref().is_some_and(|s| !s.is_empty()));
        np.breakthrough_ages = None;
        np.hoa_than_root_tier = None;
        np.player_milestones = None;
        if abode_reattuned {
            np.abode_unpaid = Some(0);
            np.extras
                .insert("abode_reattuned".to_owned(), Value::Bool(true));
        }
        if extra_perk_cnt > 0 {
            np.extras
                .insert("extra_perk_picks".to_owned(), json!(extra_perk_cnt));
        }
    }
    crate::codex_discovery::record_codex_player_variants(ctx.session, ctx.db);
    ctx.session.epitaph.clear();
    ctx.session.last_death.clear();
    ctx.session.pending_event = Value::Null;
    ctx.session.pending_meta = Value::Null;
    ctx.session.pending_tribulation_reward = Value::Null;
    ctx.session.pending_mercy = Value::Null;
    ctx.session.pending_perk_offer.clear();
    ctx.session.pending_perk_context.clear();
    ctx.session.pending_way_glimpse = Value::Null;
    // Roll successor destiny perk offer matching v1 `session_succession.gd:832` (deduped, `RC5A-P3-02`).
    if let Some(gd) = ctx.game_data
        && let Some(list) = gd
            .character_edges
            .sections
            .get("perks")
            .and_then(sim_data::DataVal::as_list)
    {
        let owned_perks: std::collections::BTreeSet<String> = ctx
            .db
            .people
            .get(next_pid)
            .map(|p| {
                p.perks
                    .iter()
                    .filter_map(|v| {
                        v.as_str()
                            .or_else(|| v.get("id").and_then(Value::as_str))
                            .map(str::to_owned)
                    })
                    .collect()
            })
            .unwrap_or_default();
        let mut seen_pool = std::collections::BTreeSet::new();
        let all_perks: Vec<String> = list
            .iter()
            .filter_map(|entry| entry.get("id").and_then(sim_data::DataVal::as_str))
            .filter(|id| !owned_perks.contains(*id) && seen_pool.insert((*id).to_owned()))
            .map(str::to_owned)
            .collect();
        let offer_cnt = 1 + extra_perk_cnt as usize;
        for idx in 0..offer_cnt {
            let mut pool = all_perks.clone();
            if pool.is_empty() {
                break;
            }
            let mut picks = Vec::new();
            for _ in 0..pool.len().min(3) {
                let r = (ctx.rng.randf() * pool.len() as f32) as usize;
                picks.push(pool.remove(r.min(pool.len() - 1)));
            }
            ctx.session.pending_perk_offer.push(json!({
                "offer_id": format!("heir_{}_{}_{}", ctx.session.continue_generation + 1, next_pid, idx),
                "root_id": next_pid.to_string(),
                "options": picks,
            }));
        }
        if !ctx.session.pending_perk_offer.is_empty() {
            ctx.session.pending_perk_context = "heir_succession".to_owned();
        }
    }
    ctx.db
        .world
        .extras
        .shift_remove(&sim_story::events::PENDING_EVENT_EXTRAS_KEY.to_owned());
    ctx.session.continue_generation = ctx.session.continue_generation.max(1).saturating_add(1);
    // RC5A-P1-22 / T022-P2-01: Track fated Continue-mode generation (`1 -> 2 -> 3`) for
    // `continue_generation` achievement, gated on `!cheated && thien_dinh && !sandbox_authorized`.
    if can_write_codex {
        ctx.session.fated_continue_generation = ctx
            .session
            .fated_continue_generation
            .max(1)
            .saturating_add(1);
    }
    clear_stale_session_heir_baselines(ctx.session);
    for (k, v) in
        capture_heir_achievement_baselines(ctx.db, ctx.game_data, next_pid, inherited_abode_grade)
    {
        ctx.session.heir_baselines.insert(k, v);
    }
    for (k, v) in [
        ("from", json!(old_pid.to_string())),
        ("heir_id", json!(next_pid.to_string())),
        ("start_realm", json!(heir_realm)),
        ("start_stage", json!(heir_stage)),
        ("start_year", json!(ctx.year)),
        ("heirlooms_count", json!(settlement.heirlooms_moved)),
        ("misc_count", json!(settlement.misc_moved)),
        ("taxed_lt", json!(settlement.taxed_to_sink)),
        ("karma_spent", json!(karma_cost)),
    ] {
        ctx.session.heir_baselines.insert(k.to_owned(), v);
    }

    push_story_event(
        ctx,
        "heir_succession",
        None,
        format!(
            "Heir {next_pid} inherited {} heirloom(s), {} misc item(s), {:.0} LT (tax {:.0}), abode grade {inherited_abode_grade}.",
            settlement.heirlooms_moved,
            settlement.misc_moved,
            settlement.heir_purse_received,
            settlement.taxed_to_sink,
        ),
        true,
        vec![Value::String(next_pid.to_string())],
        Vec::new(),
    );
    ack(
        "succeed_life",
        format!(
            "succeeded to {next_pid} (heirlooms={}, misc={}, abode={inherited_abode_grade}, karma_spent={karma_cost})",
            settlement.heirlooms_moved, settlement.misc_moved,
        ),
    )
}

/// Clears exhausted fight-prep talisman slots after 1v1 combat deductions (`RC17-5A-03`).
pub(crate) fn clear_exhausted_duel_prep(db: &mut WorldDb, pid: PersonId) {
    use crate::actions::combat_settle::is_free_stock;
    let p_str = pid.to_string();
    let has_stock = |db: &WorldDb, tok: &str| -> bool {
        if let Some(iid) = parse_item_id(tok) {
            return db
                .items
                .get(iid)
                .is_some_and(|it| is_free_stock(it, &p_str));
        }
        db.items_by_owner(&p_str).iter().any(|&iid| {
            db.items.get(iid).is_some_and(|it| {
                is_free_stock(it, &p_str)
                    && it.kind.as_deref() == Some("talisman")
                    && it.is_phu_bao != Some(true)
                    && item_template_id(it) == tok
            })
        })
    };
    let Some(ps) = db.people.get(pid).cloned() else {
        return;
    };
    let miss = |o: Option<&str>| {
        o.map(str::trim)
            .is_some_and(|s| !s.is_empty() && !has_stock(db, s))
    };
    let miss_v = |v: Option<&Value>| {
        v.is_some_and(|x| super::story_ops::prep_token_str(x).is_none_or(|s| !has_stock(db, s)))
    };
    let df = |d: Option<&sim_data::records_entities::PersonDiagramRecord>| {
        (
            miss(d.and_then(|x| x.offense_talisman.as_deref())),
            miss(d.and_then(|x| x.defense_talisman.as_deref())),
        )
    };
    let flags = [
        df(ps.diagram.as_ref()),
        df(ps.diagram_preset_foreseen.as_ref()),
        df(ps.diagram_preset_ambush.as_ref()),
    ];
    let leg = (
        miss_v(ps.extras.get("offense_prep")),
        miss_v(ps.extras.get("defense_prep")),
    );
    let fp = ps.extras.get("fight_prep");
    let fp_leg = (
        miss_v(fp.and_then(|m| m.get("offense_prep"))),
        miss_v(fp.and_then(|m| m.get("defense_prep"))),
    );
    if let Some(p) = db.people.get_mut(pid) {
        for (slot, (co, cd)) in [
            (&mut p.diagram, flags[0]),
            (&mut p.diagram_preset_foreseen, flags[1]),
            (&mut p.diagram_preset_ambush, flags[2]),
        ] {
            if let Some(d) = slot.as_mut() {
                if co {
                    d.offense_talisman = None;
                }
                if cd {
                    d.defense_talisman = None;
                }
            }
        }
        if leg.0 {
            p.extras.shift_remove("offense_prep");
        }
        if leg.1 {
            p.extras.shift_remove("defense_prep");
        }
        if let Some(fp_m) = p
            .extras
            .get_mut("fight_prep")
            .and_then(Value::as_object_mut)
        {
            if fp_leg.0 {
                fp_m.remove("offense_prep");
            }
            if fp_leg.1 {
                fp_m.remove("defense_prep");
            }
        }
    }
}
