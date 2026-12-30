//! Sect diplomatic lever ops (`petition_thien_xu`, `sect_lever_vassal`) and treasury co-pay
//! helpers split from `world_misc_sect.rs` (`<= 780` LOC, `T-066`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::PersonId;
use sim_data::DataVal;
use sim_state::{Holder, MoneyCause};

use super::check_member_standing_ok;
use crate::actions::sects::{compute_treasury_copay_lt, player_diplo_costs};
use crate::actions::{ActionCtx, ack, err, parse_sect_id};

fn require_elder_member(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    rank_err: &str,
) -> Result<(sim_core::SectId, String, i64), Box<Reply>> {
    let Some((sid, rank, realm)) = ctx.db.people.get(pid).and_then(|p| {
        Some((
            p.parsed_sect_id()?,
            p.sect_rank.clone().unwrap_or_default(),
            p.realm_index,
        ))
    }) else {
        return Err(Box::new(err("not_in_sect", "not_in_sect")));
    };
    if !matches!(
        rank.as_str(),
        "tong_chu" | "truong_lao" | "thai_thuong" | "retired_head"
    ) {
        return Err(Box::new(err("insufficient_rank", rank_err)));
    }
    check_member_standing_ok(ctx, sid, pid)?;
    Ok((sid, rank, realm))
}

fn shift_sect_attitude(db: &mut sim_state::WorldDb, sid: sim_core::SectId, key: &str, delta: f64) {
    if let Some(rec) = db.sects.get_mut(sid) {
        let mut att = rec
            .attitude
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let cur = att.get(key).and_then(Value::as_f64).unwrap_or(0.0);
        att.insert(key.to_owned(), json!((cur + delta).clamp(-100.0, 100.0)));
        rec.attitude = Some(Value::Object(att));
    }
}

struct CopayPayReq<'a> {
    pid: PersonId,
    sid: sim_core::SectId,
    recipient_sid: sim_core::SectId,
    actor_rank: &'a str,
    stone_cost: f64,
    use_treasury_copay: bool,
    cause_tag: &'a str,
}

fn pay_sect_lever_with_copay(
    ctx: &mut ActionCtx<'_>,
    req: &CopayPayReq<'_>,
) -> Result<(f64, f64), Box<Reply>> {
    let payer = ctx.holder_of(req.pid);
    let copay_lt = if req.use_treasury_copay && req.stone_cost > 0.0 {
        compute_treasury_copay_lt(ctx, req.sid, req.actor_rank, req.stone_cost)
            .map_err(|(c, m)| Box::new(err(c, m)))?
    } else {
        0.0
    };
    let player_need = (req.stone_cost - copay_lt).max(0.0);
    if ctx.db.ledger.balance(&payer) + 1e-9 < player_need {
        return Err(Box::new(err(
            "insufficient_stones",
            format!("Requires {player_need:.0} LT."),
        )));
    }
    if copay_lt > 0.0 {
        let c = MoneyCause::Moved("sect_treasury_copay".to_owned());
        ctx.db
            .ledger
            .transfer(
                &Holder::Sect(req.sid),
                &Holder::Sect(req.recipient_sid),
                copay_lt,
                &c,
            )
            .map_err(|e| Box::new(err("ledger_error", e.to_string())))?;
    }
    if player_need > 0.0 {
        let c = MoneyCause::Moved(req.cause_tag.to_owned());
        ctx.db
            .ledger
            .transfer(&payer, &Holder::Sect(req.recipient_sid), player_need, &c)
            .map_err(|e| Box::new(err("ledger_error", e.to_string())))?;
    }
    if copay_lt > 0.0
        && let Some(sect) = ctx.db.sects.get_mut(req.sid)
    {
        sect.extras
            .insert("last_treasury_copay_year".to_owned(), json!(ctx.year));
    }
    Ok((player_need, copay_lt))
}

pub(in crate::actions) fn op_petition_thien_xu(
    pid: PersonId,
    aggressor_opt: Option<&str>,
    use_treasury_copay: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (sid, actor_rank, actor_realm) = match require_elder_member(
        ctx,
        pid,
        "Only elders or the sect head may petition Thiên Xu Tông.",
    ) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    if ctx.db.sects.get(sid).is_some_and(|s| s.key == "thien_xu") {
        return err("invalid_petition", "Thiên Xu Tông cannot petition itself.");
    }
    let Some(target_sid) = aggressor_opt
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .and_then(parse_sect_id)
    else {
        return err(
            "no_target",
            "Specify an active Great Sect to petition against.",
        );
    };
    let (t_key, t_active, t_kind, t_br) =
        ctx.db
            .sects
            .get(target_sid)
            .map_or((String::new(), false, String::new(), 0.0), |s| {
                (
                    s.key.clone(),
                    s.status.as_deref().unwrap_or("active") == "active",
                    s.kind.clone().unwrap_or_default(),
                    s.compact_breach
                        .or_else(|| s.extras.get("compact_breach").and_then(Value::as_f64))
                        .unwrap_or(0.0),
                )
            });
    if !t_active || target_sid == sid || t_key == "thien_xu" || t_key.is_empty() {
        return err(
            "invalid_target",
            "Petition target must be another active aggressor sect.",
        );
    }
    if t_kind != "great" {
        return err(
            "not_great_sect",
            "Thiên Xu Tông only enforces the Great Compact against Great Sects.",
        );
    }
    let Some(keeper_sid) = ctx
        .db
        .sects
        .iter()
        .find(|(_, s)| s.key == "thien_xu" && s.status.as_deref().unwrap_or("active") == "active")
        .map(|(id, _)| id)
    else {
        return err(
            "no_compact_keeper",
            "Thiên Xu Tông is not active to hear your petition.",
        );
    };
    let (t_str, k_str) = (target_sid.to_string(), keeper_sid.to_string());
    let at_war = ctx.db.sects.get(keeper_sid).is_some_and(|k| {
        k.relation
            .as_ref()
            .and_then(|r| r.get(&t_str))
            .and_then(Value::as_str)
            == Some("war")
    }) || ctx.db.sects.get(target_sid).is_some_and(|t| {
        t.relation
            .as_ref()
            .and_then(|r| r.get(&k_str))
            .and_then(Value::as_str)
            == Some("war")
    });
    if at_war {
        return err(
            "already_at_war",
            "Thiên Xu Tông is already at war with that sect.",
        );
    }
    if ctx.db.sects.get(keeper_sid).is_some_and(|k| {
        k.truce
            .as_ref()
            .and_then(|m| m.get(&t_str))
            .and_then(Value::as_i64)
            .is_some_and(|rem| rem > 0)
    }) {
        return err(
            "under_truce",
            "Thiên Xu Tông currently holds a truce with that sect.",
        );
    }
    let pc = ctx.game_data.and_then(|gd| {
        gd.sects_members
            .config
            .get("politics")?
            .get("player_diplomacy")?
            .get("levers")?
            .get("petition_thien_xu")
    });
    let min_breach = pc
        .and_then(|c| c.get("min_target_breach"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.5);
    let breach_boost = pc
        .and_then(|c| c.get("breach_boost"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.75);
    let att_pen = pc
        .and_then(|c| c.get("attitude_penalty"))
        .and_then(DataVal::as_f64)
        .unwrap_or(-10.0);
    if t_br + 1e-9 < min_breach {
        return err(
            "insufficient_breach",
            format!("Target compact breach ({t_br:.2}) is below {min_breach:.2}."),
        );
    }
    let costs = player_diplo_costs(ctx.game_data, "petition_thien_xu", actor_realm, &actor_rank);
    let abs_s = ctx.abs_season();
    let last_s = ctx
        .db
        .sects
        .get(sid)
        .and_then(|s| s.extras.get("last_petition_season"))
        .and_then(Value::as_i64)
        .unwrap_or(-999);
    if abs_s - last_s < costs.cooldown_seasons {
        return err(
            "cooldown",
            format!(
                "Must wait {} more season(s) before petitioning again.",
                costs.cooldown_seasons - (abs_s - last_s)
            ),
        );
    }
    let skey = sim_world::sects::members::standing_key(sid, pid);
    let have_cp = ctx.db.standing.get(&skey).map_or(0.0, |s| s.contribution);
    if have_cp + 1e-9 < costs.contrib_cost {
        return err(
            "insufficient_contribution",
            format!(
                "Petitioning Thiên Xu Tông requires {:.0} contribution.",
                costs.contrib_cost
            ),
        );
    }
    if let Err(r) = pay_sect_lever_with_copay(
        ctx,
        &CopayPayReq {
            pid,
            sid,
            recipient_sid: keeper_sid,
            actor_rank: &actor_rank,
            stone_cost: costs.stone_cost,
            use_treasury_copay,
            cause_tag: "petition_thien_xu",
        },
    ) {
        return *r;
    }
    if costs.contrib_cost > 0.0
        && let Some(st) = ctx.db.standing.get_mut(&skey)
    {
        st.contribution = (st.contribution - costs.contrib_cost).max(0.0);
    }
    let new_br = t_br + breach_boost;
    let s_str = sid.to_string();
    if let Some(trec) = ctx.db.sects.get_mut(target_sid) {
        trec.compact_breach = Some(new_br);
        trec.extras.shift_remove("compact_breach");
        trec.extras.insert(
            "compact_petitioned_by".to_owned(),
            Value::String(s_str.clone()),
        );
        trec.extras
            .insert("compact_petition_season".to_owned(), json!(abs_s));
    }
    shift_sect_attitude(ctx.db, target_sid, &s_str, att_pen);
    shift_sect_attitude(ctx.db, keeper_sid, &t_str, att_pen);
    let _ = sim_world::sects::members::change_standing(ctx.db, sid, pid, 2.0, 0.0);
    if let Some(sect) = ctx.db.sects.get_mut(sid) {
        sect.extras
            .insert("last_petition_season".to_owned(), json!(abs_s));
    }
    ack(
        "use_sect_lever_petition_thien_xu",
        format!("petitioned Thiên Xu Tông against {target_sid} (breach {t_br:.2} -> {new_br:.2})"),
    )
}

pub(in crate::actions) fn op_sect_lever_vassal(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    use_treasury_copay: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (sid, actor_rank, actor_realm) =
        match require_elder_member(ctx, pid, "Only elders or the sect head may manage vassals.") {
            Ok(v) => v,
            Err(r) => return *r,
        };
    let Some(v_sid) = target_id.and_then(parse_sect_id) else {
        return err("unknown_sect", "Invalid vassal sect.");
    };
    let s_str = sid.to_string();
    if !ctx.db.sects.get(v_sid).is_some_and(|vs| {
        vs.status.as_deref() == Some("active") && vs.lord_id.as_deref() == Some(s_str.as_str())
    }) {
        return err("not_vassal", "That sect is not a vassal of your sect.");
    }
    let abs_s = ctx.abs_season();
    let action = match aux_id.unwrap_or("reassure").trim() {
        "reassure" | "soothe" => "reassure",
        "demand_tribute" | "press" => "demand_tribute",
        other => {
            return err(
                "invalid_action",
                format!(
                    "Vassal lever must be 'reassure'/'soothe' or 'demand_tribute'/'press' (got '{other}')."
                ),
            );
        }
    };
    let vc = ctx.game_data.and_then(|gd| {
        gd.sects_members
            .config
            .get("politics")?
            .get("player_diplomacy")?
            .get("levers")?
            .get("vassal_decree")
    });
    let soothe_gain = vc
        .and_then(|c| c.get("soothe_loyalty_gain"))
        .and_then(DataVal::as_f64)
        .unwrap_or(15.0);
    let press_loss = vc
        .and_then(|c| c.get("press_loyalty_loss"))
        .and_then(DataVal::as_f64)
        .unwrap_or(15.0);
    let press_frac = vc
        .and_then(|c| c.get("press_tribute_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.15)
        .clamp(0.01, 0.5);
    let press_max = vc
        .and_then(|c| c.get("press_tribute_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or(2500.0)
        .max(0.0);
    let costs = player_diplo_costs(ctx.game_data, "vassal_decree", actor_realm, &actor_rank);
    let cd_key = "last_vassal_decree_season".to_owned();
    let last_v = ctx
        .db
        .sects
        .get(v_sid)
        .and_then(|vs| vs.extras.get(&cd_key))
        .and_then(Value::as_i64)
        .unwrap_or(-999);
    let last_lord = ctx
        .db
        .sects
        .get(sid)
        .and_then(|ls| ls.extras.get(&cd_key))
        .and_then(Value::as_i64)
        .unwrap_or(-999);
    if abs_s - last_v.max(last_lord) < costs.cooldown_seasons {
        return err(
            "cooldown",
            "This vassal lever is on cooldown until next year.",
        );
    }
    let msg = if action == "demand_tribute" {
        let trib = (ctx.db.ledger.balance(&Holder::Sect(v_sid)).max(0.0) * press_frac)
            .min(press_max)
            .floor();
        if trib <= 0.0 {
            return err(
                "empty_treasury",
                "Vassal sect treasury has no spirit stones.",
            );
        }
        let cause = MoneyCause::Moved("vassal_tribute".to_owned());
        if let Err(e) =
            ctx.db
                .ledger
                .transfer(&Holder::Sect(v_sid), &Holder::Sect(sid), trib, &cause)
        {
            return err("ledger_error", e.to_string());
        }
        if let Some(vs) = ctx.db.sects.get_mut(v_sid) {
            vs.loyalty = Some((vs.loyalty.unwrap_or(50.0) - press_loss).clamp(0.0, 100.0));
            vs.extras.insert(cd_key.clone(), json!(abs_s));
        }
        format!("extracted {trib:.0} LT tribute from {v_sid}")
    } else {
        let skey = sim_world::sects::members::standing_key(sid, pid);
        let have_cp = ctx.db.standing.get(&skey).map_or(0.0, |s| s.contribution);
        if have_cp + 1e-9 < costs.contrib_cost {
            return err(
                "insufficient_contribution",
                format!(
                    "Soothing a vassal requires {:.0} contribution (have {have_cp:.0}).",
                    costs.contrib_cost
                ),
            );
        }
        let (player_need, copay_lt) = match pay_sect_lever_with_copay(
            ctx,
            &CopayPayReq {
                pid,
                sid,
                recipient_sid: v_sid,
                actor_rank: &actor_rank,
                stone_cost: costs.stone_cost,
                use_treasury_copay,
                cause_tag: "vassal_decree_soothe",
            },
        ) {
            Ok(v) => v,
            Err(r) => return *r,
        };
        if costs.contrib_cost > 0.0
            && let Some(st) = ctx.db.standing.get_mut(&skey)
        {
            st.contribution = (st.contribution - costs.contrib_cost).max(0.0);
        }
        if let Some(vs) = ctx.db.sects.get_mut(v_sid) {
            vs.loyalty = Some((vs.loyalty.unwrap_or(50.0) + soothe_gain).clamp(0.0, 100.0));
            vs.extras.insert(cd_key.clone(), json!(abs_s));
        }
        format!(
            "reassured {v_sid} (paid {player_need:.0} LT, copay {copay_lt:.0} LT, {:.0} contrib)",
            costs.contrib_cost
        )
    };
    if let Some(ls) = ctx.db.sects.get_mut(sid) {
        ls.extras.insert(cd_key, json!(abs_s));
    }
    ack("use_sect_lever_vassal", msg)
}
