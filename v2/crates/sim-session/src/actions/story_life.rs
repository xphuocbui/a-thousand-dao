//! Dao Lu co-residence, sworn sibling help, great projects, and succession split from `story.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_story::interaction::service::{call_sworn_sibling_help, co_reside_dao_lu, separate_dao_lu};
use sim_story::succession::{
    heir_karma_cost, inherit_abode, is_eligible_heir, list_eligible_heirs,
    try_settle_heir_estate_ex,
};
use sim_world::auctions::cleanup_for_detach;
use sim_world::provinces::great_projects::{contribute_project, start_refinement_order};

use crate::actions::{ActionCtx, ack, err, parse_person_id, push_story_event};
use crate::views::resolve_person_id;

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
    let out = call_sworn_sibling_help(ctx.db, pid, sib_id, ctx.abs_season(), 50.0);
    if out.ok {
        ack("call_sworn_sibling_help", format!("called {target_id}"))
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
    if !ctx.session.life_over {
        return err("life_not_over", "Succession is only available after death.");
    }
    if ctx.session.playthrough_mode != "continue" || ctx.session.playthrough_status != "succession"
    {
        return err(
            "continue_not_enabled",
            "Heir succession requires continue mode in succession status.",
        );
    }
    let Some(old_pid) = parse_person_id(&ctx.session.player_id) else {
        return err("no_player", "No predecessor player record.");
    };
    if heir_id.map(str::trim).is_none_or(str::is_empty) && opts.has_rebirth_request() {
        return execute_rebirth_succession(old_pid, opts, ctx);
    }
    let known_killer = ctx
        .db
        .people
        .get(old_pid)
        .and_then(|p| p.extras.get("last_death_killer"))
        .and_then(Value::as_str)
        .and_then(parse_person_id);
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
    let settlement = match try_settle_heir_estate_ex(ctx.db, old_pid, next_pid, inherited_abode_grade > 0) {
        Ok(s) => s,
        Err(e) => {
            ctx.session.karma += karma_cost;
            return err("succession_error", e.to_string());
        }
    };
    if reattune_abode_opt == Some(true) && inherited_abode_grade > 0 {
        let target_grade = orig_abode_grade.max(inherited_abode_grade);
        let fee = abode_reattune_fee_lt(target_grade);
        if let Ok(full_grade) = apply_reattune_full_grade(ctx.db, next_pid, target_grade, fee) {
            inherited_abode_grade = full_grade;
        }
    }
    if let Some(p_ids) = priority_item_ids.filter(|v| !v.is_empty()) {
        let old_s = old_pid.to_string();
        let next_s = next_pid.to_string();
        for raw_iid in p_ids {
            if let Some(iid) = crate::actions::parse_item_id(raw_iid)
                && ctx.db.items.get(iid).is_some_and(|it| {
                    it.owner_id.as_deref() == Some(old_s.as_str())
                        && it.lost != Some(true)
                        && it.extras.get("destroyed_year").is_none_or(Value::is_null)
                })
            {
                let _ = ctx.db.set_item_owner(iid, Some(next_s.clone()));
            }
        }
    }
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
    *ctx.observer_mode = false;
    ctx.session.playthrough_mode = "continue".to_owned();
    ctx.session.playthrough_status = "active".to_owned();
    ctx.session.player_id = next_pid.to_string();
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
    for k in ["places", "known", "found", "seen", "crossed", "clues"] {
        ctx.session.knowledge.shift_remove(&k.to_owned());
    }
    let heir_loc = ctx
        .db
        .people
        .get(next_pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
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
        if reattune_abode_opt == Some(true) && inherited_abode_grade > 0 {
            np.abode_unpaid = Some(0);
            np.extras.insert("abode_reattuned".to_owned(), Value::Bool(true));
        }
        if extra_perk_cnt > 0 {
            np.extras.insert("extra_perk_picks".to_owned(), json!(extra_perk_cnt));
        }
    }
    if !heir_loc.is_empty() {
        crate::ticker::helpers::mark_person_visited_and_known(
            ctx.db,
            ctx.session,
            next_pid,
            &heir_loc,
        );
    }
    ctx.session.epitaph.clear();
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
    // RC5A-P1-22: Track fated Continue-mode generation (`1 -> 2 -> 3`) for `continue_generation` achievement.
    if !ctx.session.cheated && prev_birth_mode == "thien_dinh" {
        ctx.session.fated_continue_generation = ctx
            .session
            .fated_continue_generation
            .max(1)
            .saturating_add(1);
    }
    let stale_keys: Vec<String> = ctx
        .session
        .heir_baselines
        .keys()
        .filter(|k| !k.starts_with("__divine_"))
        .cloned()
        .collect();
    for k in stale_keys {
        ctx.session.heir_baselines.shift_remove(&k);
    }
    for (k, v) in
        capture_heir_achievement_baselines(ctx.db, ctx.game_data, next_pid, inherited_abode_grade)
    {
        ctx.session.heir_baselines.insert(k, v);
    }
    for (k, v) in [
        ("from", json!(old_pid.to_string())),
        ("heir_id", json!(next_pid.to_string())),
        ("start_realm", json!(heir_realm)),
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

const CANONICAL_HEIR_SKILLS: [&str; 6] = [
    "dan_dao",
    "luyen_khi",
    "phu_luc",
    "tran_phap",
    "linh_thuc",
    "ngu_thu",
];

/// Captures the flat pre-life Continue-heir achievement baseline snapshot matching
/// v1 `game_session.gd:13765-13811` and `views/lifecycle_achievements.rs`.
fn capture_heir_achievement_baselines(
    db: &sim_state::WorldDb,
    gd: Option<&sim_data::GameData>,
    heir_pid: sim_core::PersonId,
    inherited_abode_grade: i64,
) -> Vec<(String, Value)> {
    let Some(p) = db.people.get(heir_pid) else {
        return Vec::new();
    };
    let mut out = Vec::with_capacity(16);
    for sk in CANONICAL_HEIR_SKILLS {
        let lv = p
            .skills
            .as_ref()
            .and_then(|m| m.get(sk))
            .map_or(0_i64, |e| e.level);
        out.push((format!("skill:{sk}"), json!(lv)));
    }
    if let Some(skills) = p.skills.as_ref() {
        for (sk, entry) in skills.iter() {
            if !CANONICAL_HEIR_SKILLS.contains(&sk.as_str()) {
                out.push((format!("skill:{sk}"), json!(entry.level)));
            }
        }
    }

    let mut lv_max = 0_i64;
    if let Some(obj) = p.formations.as_ref().and_then(Value::as_object) {
        for v in obj.values() {
            let lv = v
                .as_i64()
                .or_else(|| v.get("level").and_then(Value::as_i64))
                .unwrap_or(0);
            lv_max = lv_max.max(lv);
        }
    }
    for d in &p.known_diagrams {
        if let Some(lv) = d.get("level").and_then(Value::as_i64) {
            lv_max = lv_max.max(lv);
        }
    }
    out.push(("max_formation_level".to_owned(), json!(lv_max)));

    let owned_beasts = db
        .living()
        .iter()
        .filter(|&&id| {
            db.people
                .get(id)
                .is_some_and(|b| b.is_beast && b.owner_id.as_deref() == Some(p.id.as_str()))
        })
        .count();
    out.push(("beasts".to_owned(), json!(owned_beasts)));

    let colonies = p
        .insect_colonies
        .as_ref()
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    out.push(("insect_colonies".to_owned(), json!(colonies)));

    let variants = crate::views::extract_root_state(p).variants.len();
    out.push(("variants".to_owned(), json!(variants)));
    out.push(("age".to_owned(), json!(p.age.max(0.0))));

    let unique_nodes: std::collections::BTreeSet<u32> = p.tree_nodes.iter().copied().collect();
    out.push(("dao_do_nodes".to_owned(), json!(unique_nodes.len())));

    let ks_count = gd.map_or(0_usize, |d| {
        let ks_ids: std::collections::BTreeSet<u32> = d
            .dao_do_map
            .nodes
            .iter()
            .filter(|nd| nd.kind == "keystone")
            .map(|nd| nd.id)
            .collect();
        unique_nodes
            .iter()
            .filter(|nid| ks_ids.contains(nid))
            .count()
    });
    out.push(("dao_do_keystones".to_owned(), json!(ks_count)));

    let place_owned_grade = p
        .home_id
        .as_deref()
        .and_then(|hid| sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", hid))
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref())
        .and_then(|q| q.get("abode"))
        .and_then(Value::as_object)
        .filter(|ab| ab.get("owner").and_then(Value::as_str) == Some(p.id.as_str()))
        .and_then(|ab| ab.get("grade"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let abode_grade = p
        .abode_grade
        .unwrap_or(0)
        .max(place_owned_grade)
        .max(inherited_abode_grade);
    out.push(("abode_grade".to_owned(), json!(abode_grade)));

    let vd_rank = gd.map_or(0_i64, |d| compute_heir_van_dinh_rank(db, d, p));
    out.push(("van_dinh_rank".to_owned(), json!(vd_rank)));
    out
}

fn compute_heir_van_dinh_rank(
    db: &sim_state::WorldDb,
    gd: &sim_data::GameData,
    p: &sim_data::PersonRecord,
) -> i64 {
    let max_r = gd.realms.len().saturating_sub(1) as i64;
    let top_realms: Vec<i64> = gd
        .combat_rankings
        .config
        .get("top_realms")
        .and_then(sim_data::DataVal::as_list)
        .map(|l| l.iter().filter_map(sim_data::DataVal::as_i64).collect())
        .filter(|v: &Vec<i64>| !v.is_empty())
        .unwrap_or_else(|| vec![max_r]);
    if !p.alive || p.is_beast || !top_realms.contains(&p.realm_index) {
        return 0;
    }
    let Some(me_rec) = db.ratings.get(&p.id) else {
        return 0;
    };
    if me_rec.state.as_deref() != Some("rated") {
        return 0;
    }
    let Some(my_rating) = me_rec.base.map(|b| b + me_rec.offset.unwrap_or(0.0)) else {
        return 0;
    };
    let my_n = me_rec.n.unwrap_or(0);
    let my_age = p.age;
    let my_num = p.parsed_id();
    let mut rank = 1_i64;
    for &id in db.living() {
        let Some(o) = db.people.get(id) else {
            continue;
        };
        if !o.alive || o.is_beast || o.is_player || o.id == p.id {
            continue;
        }
        if !top_realms.contains(&o.realm_index) {
            continue;
        }
        let Some(orec) = db.ratings.get(&o.id) else {
            continue;
        };
        if orec.state.as_deref() != Some("rated") {
            continue;
        }
        let Some(other_rating) = orec.base.map(|b| b + orec.offset.unwrap_or(0.0)) else {
            continue;
        };
        let other_n = orec.n.unwrap_or(0);
        let beats_me = if (other_rating - my_rating).abs() > f64::EPSILON {
            other_rating > my_rating
        } else if other_n != my_n {
            other_n > my_n
        } else if (o.age - my_age).abs() > f64::EPSILON {
            o.age > my_age
        } else if let Some(mn) = my_num {
            id.cmp_numeric(mn) == std::cmp::Ordering::Less
        } else {
            o.id < p.id
        };
        if beats_me {
            rank += 1;
        }
    }
    rank
}

pub(crate) use super::story_rebirth::clear_exhausted_duel_prep;
