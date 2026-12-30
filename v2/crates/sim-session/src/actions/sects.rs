//! Sect membership, promotion, atonement, diplomacy, succession, shop, levers, and disciples.

use sim_api::Reply;
use sim_world::sects::members::{
    adopt_disciple, atone_sect_expulsion_with_gd, disciple_errand_params, is_at_sect_seat_or_hall,
    join_sect_with_cfg, leave_sect, lookup_standing, members_config_for, promote_member,
    promotion_step_from_gd, standing_key,
};
use sim_world::sects::succession::{challenge_sect_head_with_duel, claim_sect_succession};

use crate::actions::{ActionCtx, ack, err, parse_person_id, parse_sect_id};
use crate::views::resolve_person_id;

#[path = "sects_politics.rs"]
mod sects_politics;
#[path = "sects_shop.rs"]
mod sects_shop;
pub(crate) use sects_politics::{
    compute_treasury_copay_lt, pick_sect_starter_companion, player_diplo_costs,
};
pub use sects_politics::{diplomacy_cmd, lever_cmd};
pub(crate) use sects_shop::pavilion_diagram_terms;
pub use sects_shop::{buy_item_cmd, learn_manual_cmd};

pub fn join_sect_cmd(sect_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let restr = crate::actions::dao::ctx_way_close_restrictions(pid, ctx);
    if restr.never_join_sect {
        let src = restr.never_join_sect_source.as_deref().unwrap_or("Way vow");
        return err(
            "way_close_forbidden",
            format!("{src} forbids joining any sect."),
        );
    }
    let Some(sid) = parse_sect_id(sect_id) else {
        return err("unknown_sect", "You cannot join: there is no such sect.");
    };
    let mcfg = members_config_for(ctx.game_data);
    match join_sect_with_cfg(ctx.db, &mcfg, sid, pid, "ngoai_mon") {
        Ok(res) if res.ok => ack("join_sect", format!("joined {sect_id}")),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn leave_sect_cmd(desert: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    if crate::actions::story::has_real_pending_event(&ctx.session.pending_event) {
        return err("event_waiting", crate::actions::guards::EVENT_WAITING_MSG);
    }
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err("not_in_sect", "You belong to no sect.");
    };
    let amicable = !desert;
    match leave_sect(ctx.db, sid, pid, amicable) {
        Ok(res) if res.ok => ack(
            "leave_sect",
            if desert {
                format!("deserted {sid}")
            } else {
                format!("left {sid}")
            },
        ),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn promote_cmd(target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    if let Some(pid_s) = target_id {
        let Some(p_req) = parse_person_id(pid_s) else {
            return err("unknown_person", format!("unknown person '{pid_s}'"));
        };
        let Some(self_pid) = resolve_person_id(None, ctx.session, ctx.db) else {
            return err("no_player", "no active character");
        };
        if p_req != self_pid {
            let same_sect_head = ctx.db.people.get(self_pid).is_some_and(|me| {
                me.sect_rank.as_deref() == Some("tong_chu")
                    && me.parsed_sect_id().is_some()
                    && me.parsed_sect_id()
                        == ctx.db.people.get(p_req).and_then(|t| t.parsed_sect_id())
            });
            if !same_sect_head {
                return err("forbidden", "Only a sect head may promote another member.");
            }
        }
    }
    let Some(pid) = resolve_person_id(target_id, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return err("not_in_sect", "No promotion yet: you belong to no sect.");
    };
    let cur_rank = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.sect_rank.clone())
        .unwrap_or_else(|| "ngoai_mon".to_owned());
    let step = if let Some(gd) = ctx.game_data {
        promotion_step_from_gd(gd, &cur_rank)
    } else {
        // RC5A-P3-02: Align dataless promotion fallback with `promotion_step_from_gd`.
        let (next_rank, min_realm, cost_contrib, min_standing) = match cur_rank.as_str() {
            "tap_dich" | "ngoai_mon" => ("noi_mon", 1, 400.0, 0.0),
            "noi_mon" | "chap_su" | "chan_truyen" => ("truong_lao", 2, 3000.0, 40.0),
            _ => return err("max_rank", "Already at maximum promotable rank."),
        };
        Some(sim_world::sects::members::PromotionStep {
            next_rank: next_rank.to_owned(),
            min_realm,
            cost_contrib,
            min_standing,
        })
    };
    let Some(st) = step else {
        return err("max_rank", "Already at maximum promotable rank.");
    };
    match promote_member(
        ctx.db,
        sid,
        pid,
        &st.next_rank,
        st.min_realm,
        st.cost_contrib,
        st.min_standing,
    ) {
        Ok(res) if res.ok => ack("sect_promote", format!("promoted to {}", st.next_rank)),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn atone_cmd(sect_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sid) = parse_sect_id(sect_id) else {
        return err("not_expelled", "not_expelled");
    };
    let key = standing_key(sid, pid);
    let expelled = ctx
        .db
        .standing
        .get(&key)
        .and_then(|s| s.extras.get("expelled_from_sect"))
        .and_then(serde_json::Value::as_bool)
        .unwrap_or(false);
    if !expelled {
        return err("not_expelled", "not_expelled");
    }
    // RC14-5A-21: Unified seat/branch-hall presence check (`IC-W14-M2-04`).
    if ctx
        .db
        .sects
        .get(sid)
        .is_some_and(|s| s.hq_place_id.is_some())
    {
        let loc = ctx
            .db
            .people
            .get(pid)
            .and_then(|p| p.location_id.as_deref())
            .unwrap_or("");
        if !is_at_sect_seat_or_hall(ctx.db, sid, loc) {
            return err(
                "not_at_sect",
                "You must travel to the sect's headquarters to atone.",
            );
        }
    }
    let (stone_cost, cd_seasons) = {
        let r_idx = ctx
            .db
            .people
            .get(pid)
            .map_or(0_usize, |p| p.realm_index.clamp(0, 4) as usize);
        ctx.game_data
            .and_then(|gd| gd.sects_members.config.get("enforcement"))
            .map_or((500.0 * [1.0, 2.0, 4.0, 8.0, 16.0][r_idx], 8_i64), |enf| {
                let base = enf
                    .get("atonement_stone_cost_base")
                    .and_then(sim_data::DataVal::as_f64)
                    .unwrap_or(500.0);
                let mult = enf
                    .get("atonement_stone_realm_mult")
                    .and_then(sim_data::DataVal::as_list)
                    .and_then(|l| l.get(r_idx.min(l.len().saturating_sub(1))))
                    .and_then(sim_data::DataVal::as_f64)
                    .unwrap_or([1.0, 2.0, 4.0, 8.0, 16.0][r_idx]);
                let cd = enf
                    .get("atonement_cooldown_seasons")
                    .and_then(sim_data::DataVal::as_i64)
                    .unwrap_or(8);
                ((base * mult).round().max(1.0), cd)
            })
    };
    let unlock_s = lookup_standing(ctx.db, sid, pid)
        .and_then(|s| {
            s.extras
                .get("atonement_unlock_season")
                .and_then(serde_json::Value::as_i64)
                .filter(|&v| v > 0)
                .or_else(|| {
                    s.extras
                        .get("expulsion_season")
                        .or_else(|| s.extras.get("expelled_at_season"))
                        .and_then(serde_json::Value::as_i64)
                        .map(|exp_s| exp_s + cd_seasons)
                })
        })
        .unwrap_or(0);
    if unlock_s > 0 && ctx.abs_season() < unlock_s {
        return err(
            "cooldown",
            format!(
                "Atonement locked for {} more season(s).",
                unlock_s - ctx.abs_season()
            ),
        );
    }
    match atone_sect_expulsion_with_gd(ctx.db, ctx.game_data, sid, pid, stone_cost) {
        Ok(res) if res.ok => ack("atone_sect_expulsion", format!("atoned with {sect_id}")),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

fn validate_sect_seat_claim(
    ctx: &ActionCtx<'_>,
    pid: sim_core::PersonId,
    sect_id: Option<&str>,
) -> Result<sim_core::SectId, Box<Reply>> {
    let Some(p) = ctx.db.people.get(pid) else {
        return Err(Box::new(err("no_player", "no active character")));
    };
    if !p.alive || p.is_beast {
        return Err(Box::new(err(
            "invalid_challenger",
            "must be a living cultivator",
        )));
    }
    let Some(own_sid) = p.parsed_sect_id() else {
        return Err(Box::new(err("not_in_sect", "not_in_sect")));
    };
    // R2-07 P0-1 / R3_N11 P1-4: reject bogus or foreign sect IDs immediately.
    if let Some(raw_sid) = sect_id.filter(|s| !s.trim().is_empty()) {
        let Some(req_sid) = parse_sect_id(raw_sid) else {
            return Err(Box::new(err(
                "unknown_sect",
                format!("Unknown sect '{raw_sid}'."),
            )));
        };
        if req_sid != own_sid {
            return Err(Box::new(err(
                "not_your_sect",
                "You may only challenge or claim succession in your own sect.",
            )));
        }
    }
    let Some(sect) = ctx.db.sects.get(own_sid) else {
        return Err(Box::new(err("unknown_sect", "sect missing")));
    };
    if !sim_world::sects::is_sect_active(sect) {
        return Err(Box::new(err(
            "sect_fallen",
            "Cannot claim a fallen or inactive sect.",
        )));
    }
    let rank = p.sect_rank.as_deref().unwrap_or("ngoai_mon");
    if rank == "tong_chu" || sect.leader_id.as_deref() == Some(p.id.as_str()) {
        return Err(Box::new(err(
            "already_head",
            "You are already the Sect Head.",
        )));
    }
    if rank != "truong_lao" {
        return Err(Box::new(err(
            "rank_too_low",
            "Must hold Elder rank to contend for Sect Head.",
        )));
    }
    let min_realm = if sect.kind.as_deref() == Some("great") {
        3
    } else {
        2
    };
    if p.realm_index < min_realm {
        return Err(Box::new(err(
            "realm_too_low",
            format!("Requires realm {min_realm} to contend for Sect Head."),
        )));
    }
    let key = standing_key(own_sid, pid);
    let (st_val, cp_val) = ctx
        .db
        .standing
        .get(&key)
        .map_or((0.0, 0.0), |s| (s.standing, s.contribution));
    if st_val + 1e-9 < 60.0 {
        return Err(Box::new(err(
            "insufficient_standing",
            "Requires standing >= 60.",
        )));
    }
    if cp_val + 1e-9 < 1500.0 {
        return Err(Box::new(err(
            "insufficient_contribution",
            "Requires contribution >= 1500.",
        )));
    }
    Ok(own_sid)
}

pub fn challenge_head_cmd(sect_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let sid = match validate_sect_seat_claim(ctx, pid, sect_id) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let abs_s = ctx.abs_season();
    let last_ch = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("last_head_challenge_season"))
        .and_then(serde_json::Value::as_i64)
        .unwrap_or(-999);
    if abs_s - last_ch < 4 {
        return err(
            "cooldown",
            "You must wait until next year before challenging the Sect Head again.",
        );
    }
    let old_head_pid = ctx
        .db
        .sects
        .get(sid)
        .and_then(|s| s.leader_id.as_deref())
        .and_then(parse_person_id);
    // RC5A-P2-12: Require player to be at the sect HQ or co-located with the Sect Head.
    if let Some(sect) = ctx.db.sects.get(sid)
        && let Some(hq) = sect.hq_place_id.as_deref()
    {
        let my_loc = ctx
            .db
            .people
            .get(pid)
            .and_then(|p| p.location_id.as_deref())
            .unwrap_or("");
        let head_loc = old_head_pid
            .and_then(|hid| ctx.db.people.get(hid))
            .and_then(|h| h.location_id.as_deref());
        if my_loc != hq && head_loc != Some(my_loc) {
            return err(
                "not_at_sect",
                "You must be at your sect's headquarters or face the Sect Head to challenge.",
            );
        }
    }
    // IC-W16-M2-01 / RC16-5A-13: run real `sim-combat` duel for Sect Head challenge + full settle.
    let gd_opt = ctx.game_data;
    let graphs = crate::views::fight::CompileGraphs {
        dao_graph: ctx.dao_graph,
        mastery_idx: ctx.mastery_idx,
        way_catalog: ctx.way_catalog,
        ..crate::views::fight::CompileGraphs::default()
    };
    let world_seed = ctx.seed;
    let mut executed_duel: Option<(
        sim_core::PersonId,
        crate::actions::combat_settle::ExecutedDuel,
    )> = None;
    let challenge_res = challenge_sect_head_with_duel(
        ctx.db,
        sid,
        pid,
        ctx.year,
        ctx.season,
        |w, challenger, head| {
            if let Some(gd) = gd_opt {
                let spec = crate::actions::combat_settle::PlayerDuelSpec {
                    player_pid: challenger,
                    opponent_pid: head,
                    situation: "foreseen",
                    no_heal: false,
                    pure_arena: false,
                    save_meters: true,
                    mark_fight_end_hook: true,
                    seed_tag: "sect_head_duel",
                    ground_tags: &[],
                };
                if let Some(duel) = crate::actions::combat_settle::execute_compiled_duel(
                    w, gd, graphs, world_seed, abs_s, &spec,
                ) {
                    let won = duel.player_won;
                    executed_duel = Some((head, duel));
                    return won;
                }
            }
            let c_pow = w
                .people
                .get(challenger)
                .and_then(|p| p.power)
                .unwrap_or(0.0);
            let h_pow = w.people.get(head).and_then(|p| p.power).unwrap_or(0.0);
            c_pow > h_pow
        },
    );
    if let (Some(gd), Some((head_pid, duel))) = (gd_opt, executed_duel.as_ref()) {
        let spec = crate::actions::combat_settle::PlayerDuelSpec {
            player_pid: pid,
            opponent_pid: *head_pid,
            situation: "foreseen",
            no_heal: false,
            pure_arena: false,
            save_meters: true,
            mark_fight_end_hook: true,
            seed_tag: "sect_head_duel",
            ground_tags: &[],
        };
        crate::actions::combat_settle::settle_executed_duel(
            ctx.db, gd, graphs, world_seed, &spec, duel,
        );
    }
    match challenge_res {
        Ok(res) if res.ok && res.detail != "lost_challenge" && res.detail != "already_head" => {
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.insert(
                    "last_head_challenge_season".to_owned(),
                    serde_json::json!(abs_s),
                );
            }
            if let Some(defeated) = old_head_pid
                && defeated != pid
            {
                let _ = sim_story::quests::stages::on_defeat_npc(ctx.db, pid, defeated);
            }
            ack("challenge_sect_head", res.detail)
        }
        Ok(res) if res.code == "lost_challenge" || res.detail == "lost_challenge" => {
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.insert(
                    "last_head_challenge_season".to_owned(),
                    serde_json::json!(abs_s),
                );
                p.vitality = (p.vitality - 0.15).max(0.1);
            }
            let _ = sim_world::sects::members::change_standing(ctx.db, sid, pid, -5.0, 0.0);
            err("lost_challenge", "Sect Head challenge failed.")
        }
        Ok(res) if res.ok => err(&res.detail, "Sect Head challenge failed."),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn claim_succession_cmd(sect_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let sid = match validate_sect_seat_claim(ctx, pid, sect_id) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    match claim_sect_succession(ctx.db, sid, pid, ctx.year, ctx.season) {
        Ok(res) if res.ok && res.detail != "seat_occupied" => {
            ack("claim_sect_succession", res.detail)
        }
        Ok(res) if res.ok => err("seat_occupied", "The Sect Head seat is already occupied."),
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn adopt_disciple_cmd(person_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let restr = crate::actions::dao::ctx_way_close_restrictions(pid, ctx);
    if restr.no_bonds {
        let src = restr.no_bonds_source.as_deref().unwrap_or("Way vow");
        return err(
            "way_close_forbidden",
            format!("{src} forbids forming master-disciple bonds."),
        );
    }
    let Some(target) = parse_person_id(person_id) else {
        return err("unknown_person", format!("unknown person '{person_id}'"));
    };
    if target == pid {
        return err("invalid_target", "Cannot adopt yourself as a disciple.");
    }
    let Some((t_alive, t_beast, t_loc, t_age, t_sid)) = ctx.db.people.get(target).map(|p| {
        (
            p.alive,
            p.is_beast,
            p.location_id.clone(),
            p.age,
            p.parsed_sect_id(),
        )
    }) else {
        return err("unknown_person", format!("unknown person '{person_id}'"));
    };
    if !t_alive || t_beast {
        return err("invalid_target", "Target must be a living cultivator.");
    }
    let (my_loc, my_age, my_sid) = ctx.db.people.get(pid).map_or((None, 0.0, None), |m| {
        (m.location_id.clone(), m.age, m.parsed_sect_id())
    });
    if my_loc != t_loc {
        return err(
            "not_colocated",
            "Travel to the candidate before adopting them.",
        );
    }
    if t_sid.is_some() && my_sid != t_sid {
        return err(
            "different_sect",
            "Cannot adopt a disciple belonging to another sect.",
        );
    }
    if t_age >= my_age {
        return err("child_too_old", "child_too_old");
    }
    let existing_conflict = ctx
        .db
        .tie_by_pair(pid, target)
        .and_then(|tid| ctx.db.ties.get(tid))
        .and_then(|t| t.pin.as_ref())
        .and_then(serde_json::Value::as_object)
        .is_some_and(|pin| {
            pin.contains_key("dao_lu")
                || pin.contains_key("ket_nghia")
                || pin.contains_key("kin")
                || pin.contains_key("su_do")
        });
    if existing_conflict {
        return err(
            "tie_conflict",
            "Existing bond prevents forming a master-disciple tie.",
        );
    }
    let res = adopt_disciple(ctx.db, pid, target, ctx.abs_season());
    if res.ok {
        if let Some(tid) = ctx.db.tie_by_pair(pid, target)
            && let Some(t) = ctx.db.ties.get_mut(tid)
            && let Some(pin) = t
                .pin
                .get_or_insert_with(|| serde_json::json!({}))
                .as_object_mut()
        {
            pin.insert(
                "su_do".to_owned(),
                serde_json::Value::String(pid.to_string()),
            );
        }
        ack("adopt_disciple", format!("adopted {person_id}"))
    } else {
        err(&res.code, res.detail)
    }
}

/// Elevates an existing living disciple into an adopted legal child-heir
/// (`IC-W16-M1-02`, `RC16-5A-16`, oracle `relationships_window.gd:486, 1149`).
pub fn adopt_disciple_as_child_cmd(person_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let restr = crate::actions::dao::ctx_way_close_restrictions(pid, ctx);
    if restr.no_bonds {
        let src = restr.no_bonds_source.as_deref().unwrap_or("Way vow");
        return err(
            "way_close_forbidden",
            format!("{src} forbids forming family or disciple bonds."),
        );
    }
    let Some(target) = parse_person_id(person_id) else {
        return err("unknown_person", format!("unknown person '{person_id}'"));
    };
    if target == pid {
        return err("invalid_target", "Cannot adopt yourself as a child.");
    }
    let pid_str = pid.to_string();
    let Some((t_alive, t_beast, t_loc, t_parent, t_master)) = ctx.db.people.get(target).map(|p| {
        (
            p.alive,
            p.is_beast,
            p.location_id.clone(),
            p.parent_id.clone(),
            p.master_id.clone(),
        )
    }) else {
        return err("unknown_person", format!("unknown person '{person_id}'"));
    };
    if !t_alive || t_beast {
        return err("invalid_target", "Target must be a living cultivator.");
    }
    let my_loc = ctx.db.people.get(pid).and_then(|m| m.location_id.clone());
    if my_loc != t_loc {
        return err(
            "not_colocated",
            "Travel to your disciple before adopting them as your child.",
        );
    }
    if t_parent.as_deref() == Some(pid_str.as_str()) {
        return err("already_child", "This disciple is already your child.");
    }
    let tie_opt = ctx.db.tie_by_pair(pid, target);
    let pin_obj = tie_opt
        .and_then(|tid| ctx.db.ties.get(tid))
        .and_then(|t| t.pin.as_ref())
        .and_then(serde_json::Value::as_object);
    let is_disciple = t_master.as_deref() == Some(pid_str.as_str())
        || pin_obj.is_some_and(|pin| {
            pin.get("su_do").and_then(serde_json::Value::as_str) == Some(pid_str.as_str())
        });
    if !is_disciple {
        return err(
            "not_disciple",
            "Only your living disciple may be adopted as a child.",
        );
    }
    if pin_obj.is_some_and(|pin| {
        pin.contains_key("dao_lu") || pin.contains_key("ket_nghia") || pin.contains_key("kin")
    }) {
        return err(
            "tie_conflict",
            "An existing bond prevents adopting this disciple as your child.",
        );
    }
    if let Some(t) = ctx.db.people.get_mut(target) {
        t.parent_id = Some(pid_str.clone());
    }
    if let Some(tid) = tie_opt
        && let Some(t) = ctx.db.ties.get_mut(tid)
        && let Some(pin) = t
            .pin
            .get_or_insert_with(|| serde_json::json!({}))
            .as_object_mut()
    {
        pin.insert(
            "kin".to_owned(),
            serde_json::Value::String("parent_child".to_owned()),
        );
    }
    ack(
        "adopt_disciple_as_child",
        format!("adopted disciple {person_id} as child"),
    )
}

pub fn dispatch_errand_cmd(disciple_id: &str, errand_kind: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(did) = parse_person_id(disciple_id) else {
        return err("not_disciple", "not_disciple");
    };
    let pid_str = pid.to_string();
    let is_disciple = ctx
        .db
        .tie_by_pair(pid, did)
        .and_then(|tid| ctx.db.ties.get(tid))
        .and_then(|t| t.pin.as_ref())
        .and_then(serde_json::Value::as_object)
        .is_some_and(|pin| {
            pin.get("su_do").and_then(serde_json::Value::as_str) == Some(pid_str.as_str())
        });
    if !is_disciple {
        return err("not_disciple", "not_disciple");
    }
    let clean_kind = errand_kind.trim();
    if !matches!(
        clean_kind,
        "patrol"
            | "gather"
            | "herb"
            | "alchemy"
            | "mine"
            | "hunt"
            | "escort"
            | "diplomacy"
            | "trade"
            | "train"
            | "errand"
    ) {
        return err(
            "invalid_errand",
            format!("Unknown disciple errand '{clean_kind}'."),
        );
    }
    let Some(d) = ctx.db.people.get(did) else {
        return err("not_disciple", "not_disciple");
    };
    if !d.alive || d.is_beast {
        return err("invalid_disciple", "Disciple must be a living cultivator.");
    }
    if d.extras
        .get("errand_seasons_left")
        .and_then(serde_json::Value::as_i64)
        .unwrap_or(0)
        > 0
    {
        return err("already_on_errand", "Disciple is already on an errand.");
    }
    let d_realm = d.realm_index;
    let (_, _, seasons) = ctx.game_data.map_or((15.0, 8.0, 2), |gd| {
        disciple_errand_params(gd, d_realm, clean_kind)
    });
    if let Some(d) = ctx.db.people.get_mut(did) {
        d.extras.insert(
            "active_errand".to_owned(),
            serde_json::Value::String(clean_kind.to_owned()),
        );
        d.extras.insert(
            "errand_seasons_left".to_owned(),
            serde_json::Value::Number(seasons.into()),
        );
    }
    ack(
        "dispatch_disciple_errand",
        format!("{disciple_id}: {errand_kind}"),
    )
}
