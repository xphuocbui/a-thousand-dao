//! Player and sect diplomacy actions (`propose_truce`, `rally_war_banner`, `send_pact_envoy`).
//!
//! Extracted from `sects/wars.rs` to stay well under the 780-LOC cap (`RC03-P2-06`).

use serde_json::Value;
use sim_core::{PersonId, SectId, gmath};
use sim_data::{DataVal, GameData};
use sim_state::{Holder, MoneyCause, WorldDb};

use super::wars_log::{log_war_truce, shift_attitude};
use super::wars_state::{has_active_war, is_sect_at_war, set_relation_pair, shift_warscore};
use crate::sects::members::{change_standing, standing_key};

/// Player/sect diplomacy action kind.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DiplomacyAction {
    ProposeTruce,
    RallyWarBanner,
    SendPactEnvoy,
}

#[derive(Debug, Clone)]
struct DiploParams {
    cooldown_seasons: i64,
    stone_cost: f64,
    contrib_cost: f64,
    attitude_gain: f64,
    grudge_relief: f64,
    rank_bonus_elder: f64,
    rank_bonus_head: f64,
    contrib_gain: f64,
    standing_gain: f64,
    warscore_base: i64,
    warscore_elder_bonus: i64,
    warscore_head_bonus: i64,
    attitude_head_bonus: f64,
    pact_line: f64,
}

fn canonical_ladder_rank(rank: &str) -> &str {
    match rank.trim() {
        "thai_thuong" | "retired_head" | "khach_khanh" => "truong_lao",
        "chan_truyen" | "chap_su" => "noi_mon",
        "tap_dich" => "ngoai_mon",
        other => other,
    }
}

fn realm_mult(pd: Option<&DataVal>, key: &str, realm_idx: i64, default_arr: &[f64]) -> f64 {
    if let Some(DataVal::List(list)) = pd.and_then(|v| v.get(key))
        && !list.is_empty()
    {
        let idx = realm_idx.clamp(0, (list.len() - 1) as i64) as usize;
        if let Some(f) = list[idx].as_f64() {
            return f;
        }
    }
    let idx = realm_idx.clamp(0, (default_arr.len() - 1) as i64) as usize;
    default_arr[idx]
}

fn load_diplo_params(
    gd: Option<&GameData>,
    action: DiplomacyAction,
    realm_idx: i64,
    rank: &str,
) -> DiploParams {
    let pol = gd.and_then(|g| g.sects_members.config.get("politics"));
    let pd = pol.and_then(|p| p.get("player_diplomacy"));
    let pact_line = pol
        .and_then(|p| p.get("pact_line"))
        .and_then(DataVal::as_f64)
        .unwrap_or(40.0);
    let stone_mult = realm_mult(
        pd,
        "realm_stone_mult",
        realm_idx,
        &[1.0, 1.5, 3.0, 6.0, 12.0],
    );
    let contrib_mult = realm_mult(
        pd,
        "realm_contrib_mult",
        realm_idx,
        &[1.0, 1.0, 1.0, 1.5, 2.0],
    );
    let canon = canonical_ladder_rank(rank);
    let rank_mult = pd
        .and_then(|v| v.get("rank_stone_mult"))
        .and_then(|m| m.get(canon))
        .and_then(DataVal::as_f64)
        .unwrap_or(if canon == "truong_lao" { 1.25 } else { 1.0 });
    let sec_key = match action {
        DiplomacyAction::ProposeTruce => "truce",
        DiplomacyAction::RallyWarBanner => "rally",
        DiplomacyAction::SendPactEnvoy => "envoy",
    };
    let sec = pd.and_then(|v| v.get(sec_key));
    let f_of = |k: &str, d: f64| {
        sec.and_then(|s| s.get(k))
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let i_of = |k: &str, d: i64| {
        sec.and_then(|s| s.get(k))
            .and_then(DataVal::as_i64)
            .unwrap_or(d)
    };
    let (def_lt, def_cp) = match action {
        DiplomacyAction::ProposeTruce => (300.0, 200.0),
        DiplomacyAction::RallyWarBanner => (120.0, 0.0),
        DiplomacyAction::SendPactEnvoy => (200.0, 150.0),
    };
    let base_lt = f_of("stone_cost", def_lt);
    let base_cp = f_of("contrib_cost", def_cp);
    DiploParams {
        cooldown_seasons: i_of("cooldown_seasons", 4).max(1),
        stone_cost: if base_lt > 0.0 {
            gmath::round(base_lt * stone_mult * rank_mult)
        } else {
            0.0
        },
        contrib_cost: if base_cp > 0.0 {
            gmath::round(base_cp * contrib_mult)
        } else {
            0.0
        },
        attitude_gain: match action {
            DiplomacyAction::SendPactEnvoy => f_of("attitude_base", 12.0),
            _ => f_of("attitude_gain", 8.0),
        },
        grudge_relief: match action {
            DiplomacyAction::SendPactEnvoy => f_of("grudge_relief", 5.0),
            _ => f_of("grudge_relief", 10.0),
        },
        rank_bonus_elder: f_of("rank_bonus_elder", 8.0),
        rank_bonus_head: f_of("rank_bonus_head", 15.0),
        contrib_gain: f_of("contrib_gain", 40.0),
        standing_gain: f_of("standing_gain", 4.0),
        warscore_base: i_of("warscore_base", 6),
        warscore_elder_bonus: i_of("warscore_elder_bonus", 2),
        warscore_head_bonus: i_of("warscore_head_bonus", 4),
        attitude_head_bonus: f_of("attitude_head_bonus", 4.0),
        pact_line,
    }
}

fn truce_willing(
    db: &WorldDb,
    actor: SectId,
    target: SectId,
    rank: &str,
    standing_val: f64,
    params: &DiploParams,
) -> bool {
    let actor_s = actor.to_string();
    let target_s = target.to_string();
    let war_opt = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter().find_map(|v| {
                let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
                let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
                if (wa == actor_s && wd == target_s) || (wa == target_s && wd == actor_s) {
                    let is_att = wa == actor_s;
                    let raw_ws = v
                        .get("warscore")
                        .or_else(|| v.get("ws"))
                        .and_then(Value::as_i64)
                        .unwrap_or(0);
                    let thr = v
                        .get("goal_threshold")
                        .or_else(|| v.get("threshold"))
                        .and_then(Value::as_i64)
                        .or_else(|| {
                            v.get("goal")
                                .and_then(Value::as_object)
                                .and_then(|g| g.get("threshold"))
                                .and_then(Value::as_i64)
                        })
                        .unwrap_or(30)
                        .max(1);
                    let opp_w = if is_att {
                        v.get("w_d").and_then(Value::as_f64).unwrap_or(0.0)
                    } else {
                        v.get("w_a").and_then(Value::as_f64).unwrap_or(0.0)
                    };
                    Some((if is_att { raw_ws } else { -raw_ws }, thr, opp_w))
                } else {
                    None
                }
            })
        });
    let Some((rel_ws, thr, opp_w)) = war_opt else {
        return false;
    };
    let opp_att = db
        .sects
        .get(target)
        .and_then(|s| s.attitude.as_ref()?.get(&actor_s)?.as_f64())
        .unwrap_or(0.0);
    // Oracle `sect_politics.gd:6415`: callers are elder+ (`truong_lao` / `tong_chu`).
    let canon = canonical_ladder_rank(rank);
    let rank_bonus = if canon == "tong_chu" {
        params.rank_bonus_head
    } else {
        params.rank_bonus_elder
    };
    let st_bonus = (standing_val * 0.2).clamp(0.0, 20.0);
    let score = (rel_ws as f64) + opp_w * 0.6 + opp_att * 0.25 + rank_bonus + st_bonus;
    let min_ws = -gmath::floori((thr as f64) * 0.35);
    rel_ws >= min_ws && score >= -10.0
}

struct DiploExecCtx<'a> {
    actor: SectId,
    target: SectId,
    player_id: Option<PersonId>,
    rank: &'a str,
    standing_val: f64,
    action: DiplomacyAction,
    params: &'a DiploParams,
    abs_season: Option<i64>,
}

fn execute_diplo_inner(db: &mut WorldDb, ctx: DiploExecCtx<'_>) -> bool {
    let DiploExecCtx {
        actor,
        target,
        player_id,
        rank,
        standing_val,
        action,
        params,
        abs_season,
    } = ctx;
    let canon = canonical_ladder_rank(rank);
    match action {
        DiplomacyAction::ProposeTruce => {
            if !has_active_war(db, actor, target) {
                return false;
            }
            if !truce_willing(db, actor, target, rank, standing_val, params) {
                return false;
            }
            let abs = abs_season
                .or_else(|| crate::rating_bg_compile::ephemeral_key::resolve_db_abs_season(db))
                .unwrap_or(0);
            let (yr, sn) = (abs.div_euclid(4) as i32, abs.rem_euclid(4) as u32);
            crate::sects::wars_ledger::close_and_archive_war(
                db,
                (actor, target),
                None,
                None,
                "truce",
                (yr, sn),
            );
            set_relation_pair(db, actor, target, "truce");
            log_war_truce(db, actor, target, yr, sn);
            // Rank bonus applies strictly inside `_truce_willingness`, never attitude shift.
            shift_attitude(db, actor, target, params.attitude_gain);
            shift_attitude(db, target, actor, params.attitude_gain);
            relieve_grudge(db, actor, target, params.grudge_relief);
            relieve_grudge(db, target, actor, params.grudge_relief);
            true
        }
        DiplomacyAction::RallyWarBanner => {
            if !has_active_war(db, actor, target) {
                return false;
            }
            let delta = match canon {
                "tong_chu" => params.warscore_base + params.warscore_head_bonus,
                "truong_lao" => params.warscore_base + params.warscore_elder_bonus,
                _ => params.warscore_base,
            };
            if !shift_warscore(db, actor, target, delta) {
                return false;
            }
            if let Some(pid) = player_id {
                let _ = change_standing(db, actor, pid, params.standing_gain, params.contrib_gain);
            }
            true
        }
        DiplomacyAction::SendPactEnvoy => {
            // `sect_politics.gd:7093` (`RC3B-P1-07`): block envoy if actor is at war with ANY sect.
            if is_sect_at_war(db, actor) {
                return false;
            }
            let target_s = target.to_string();
            let cur_rel = db
                .sects
                .get(actor)
                .and_then(|s| s.relation.as_ref()?.get(&target_s)?.as_str())
                .unwrap_or("peace")
                .to_owned();
            if cur_rel == "pact" {
                return false;
            }
            let bonus = if canon == "tong_chu" {
                params.attitude_head_bonus
            } else {
                0.0
            };
            shift_attitude(db, actor, target, params.attitude_gain + bonus);
            shift_attitude(db, target, actor, params.attitude_gain + bonus);
            relieve_grudge(db, actor, target, params.grudge_relief);
            relieve_grudge(db, target, actor, params.grudge_relief);
            let actor_s = actor.to_string();
            let ab = db
                .sects
                .get(actor)
                .and_then(|s| s.attitude.as_ref()?.get(&target_s)?.as_f64())
                .unwrap_or(0.0);
            let ba = db
                .sects
                .get(target)
                .and_then(|s| s.attitude.as_ref()?.get(&actor_s)?.as_f64())
                .unwrap_or(0.0);
            // `sect_politics.gd:7185` (`RC3B-P1-07`): only seal pact from `"peace"` and clear `truce`.
            if cur_rel == "peace" && ab >= params.pact_line && ba >= params.pact_line {
                set_relation_pair(db, actor, target, "pact");
            }
            true
        }
    }
}

/// Executes a diplomacy action (`truce`, `rally`, `envoy`) on `(actor, target)`, honoring
/// `sects_members.json:politics.player_diplomacy` war-state, standing, willingness, and pact rules.
/// Note: resource debiting is performed by `sim-session` (`diplomacy_cmd`) or
/// [`diplomacy_action_gated_with_gd`] so callers are never double-charged.
/// Applies a diplomacy action (`ProposeTruce`, `RallyWarBanner`, `SendPactEnvoy`) with default tuning.
pub fn diplomacy_action(
    db: &mut WorldDb,
    actor: SectId,
    target: SectId,
    action: DiplomacyAction,
) -> bool {
    diplomacy_action_with_gd(db, None, actor, target, action)
}

/// Applies a diplomacy action using `gd` thresholds when supplied (`RC6-03-P1-22`).
pub fn diplomacy_action_with_gd(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    actor: SectId,
    target: SectId,
    action: DiplomacyAction,
) -> bool {
    if actor == target {
        return false;
    }
    let actor_active = db
        .sects
        .get(actor)
        .is_some_and(|s| s.status.as_deref() == Some("active"));
    let target_active = db
        .sects
        .get(target)
        .is_some_and(|s| s.status.as_deref() == Some("active"));
    if !actor_active || !target_active {
        return false;
    }
    let actor_s = actor.to_string();
    let player_id = db.ledger.player_id().filter(|&pid| {
        db.people
            .get(pid)
            .is_some_and(|p| p.alive && p.sect_id.as_deref() == Some(actor_s.as_str()))
    });
    let (rank, realm_idx) = player_id
        .and_then(|pid| db.people.get(pid))
        .map_or((String::new(), 0), |p| {
            (p.sect_rank.clone().unwrap_or_default(), p.realm_index)
        });
    let st_val = player_id
        .and_then(|pid| db.standing.get(&standing_key(actor, pid)))
        .map_or(0.0, |r| r.standing);
    let params = load_diplo_params(gd, action, realm_idx, &rank);
    execute_diplo_inner(
        db,
        DiploExecCtx {
            actor,
            target,
            player_id,
            rank: &rank,
            standing_val: st_val,
            action,
            params: &params,
            abs_season: None,
        },
    )
}

/// Executes a player diplomacy action enforcing full `player_diplomacy` gates with default config.
pub fn diplomacy_action_gated(
    db: &mut WorldDb,
    actor: SectId,
    target: SectId,
    player_id: PersonId,
    action: DiplomacyAction,
    abs_season: i64,
) -> bool {
    diplomacy_action_gated_with_gd(db, None, actor, target, player_id, action, abs_season)
}

/// Executes a player diplomacy action reading realm/rank cost multipliers and tuning from `gd`,
/// verifying `_truce_willingness` and transferring stones strictly to `Holder::Sect(target)`
/// (or `Holder::Sect(actor)` for `RallyWarBanner`) before mutating war/relation state.
pub fn diplomacy_action_gated_with_gd(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    actor: SectId,
    target: SectId,
    player_id: PersonId,
    action: DiplomacyAction,
    abs_season: i64,
) -> bool {
    if actor == target {
        return false;
    }
    let actor_active = db
        .sects
        .get(actor)
        .is_some_and(|s| s.status.as_deref() == Some("active"));
    let target_active = db
        .sects
        .get(target)
        .is_some_and(|s| s.status.as_deref() == Some("active"));
    if !actor_active || !target_active {
        return false;
    }
    let actor_s = actor.to_string();
    let Some((rank, realm_idx)) = db.people.get(player_id).and_then(|p| {
        (p.alive && !p.is_beast && p.sect_id.as_deref() == Some(actor_s.as_str()))
            .then(|| (p.sect_rank.clone().unwrap_or_default(), p.realm_index))
    }) else {
        return false;
    };
    let canon = canonical_ladder_rank(&rank);
    let (cd_key, action_id, rank_ok) = match action {
        DiplomacyAction::ProposeTruce => (
            "last_diplo_truce_season",
            "truce",
            matches!(canon, "truong_lao" | "tong_chu"),
        ),
        DiplomacyAction::RallyWarBanner => (
            "last_diplo_rally_season",
            "rally",
            matches!(canon, "noi_mon" | "truong_lao" | "tong_chu"),
        ),
        DiplomacyAction::SendPactEnvoy => (
            "last_diplo_envoy_season",
            "envoy",
            matches!(canon, "truong_lao" | "tong_chu"),
        ),
    };
    if !rank_ok {
        return false;
    }
    let params = load_diplo_params(gd, action, realm_idx, &rank);
    let skey = standing_key(actor, player_id);
    let (st, cp, expelled) = db.standing.get(&skey).map_or((0.0, 0.0, false), |r| {
        (
            r.standing,
            r.contribution,
            r.extras
                .get("expelled_from_sect")
                .and_then(Value::as_bool)
                .unwrap_or(false),
        )
    });
    if expelled || st <= -30.0 || cp + 1e-9 < params.contrib_cost {
        return false;
    }
    let on_cd = db.sects.get(actor).is_some_and(|s| {
        let v1_unlock = s
            .extras
            .get("player_diplo_cd")
            .and_then(Value::as_object)
            .and_then(|m| m.get(action_id))
            .and_then(Value::as_i64)
            .unwrap_or(-999);
        let legacy_last = s.extras.get(cd_key).and_then(Value::as_i64).unwrap_or(-999);
        v1_unlock > abs_season || abs_season - legacy_last < params.cooldown_seasons
    });
    if on_cd {
        return false;
    }
    // Pre-validate action preconditions (including `_truce_willingness` and `already_pact`).
    let target_s = target.to_string();
    match action {
        DiplomacyAction::ProposeTruce => {
            if !has_active_war(db, actor, target)
                || !truce_willing(db, actor, target, &rank, st, &params)
            {
                return false;
            }
        }
        DiplomacyAction::RallyWarBanner => {
            if !has_active_war(db, actor, target) {
                return false;
            }
        }
        DiplomacyAction::SendPactEnvoy => {
            let already_pact = db
                .sects
                .get(actor)
                .and_then(|s| s.relation.as_ref()?.get(&target_s)?.as_str())
                == Some("pact");
            if is_sect_at_war(db, actor) || already_pact {
                return false;
            }
        }
    }
    let payer = if db.ledger.player_id() == Some(player_id) {
        Holder::Player
    } else {
        Holder::Npc(player_id)
    };
    let bal = db.ledger.balance(&payer);
    if bal + 1e-9 < params.stone_cost {
        return false;
    }
    let recipient = match action {
        DiplomacyAction::ProposeTruce | DiplomacyAction::SendPactEnvoy => Holder::Sect(target),
        DiplomacyAction::RallyWarBanner => Holder::Sect(actor),
    };
    let mut paid_stones = 0.0;
    if params.stone_cost > 0.0 {
        let charge = params.stone_cost.min(bal).max(0.0);
        let Ok(moved) = db.ledger.transfer(
            &payer,
            &recipient,
            charge,
            &MoneyCause::Moved("sect_diplomacy".to_owned()),
        ) else {
            return false;
        };
        if moved + 1e-6 < params.stone_cost {
            if moved > 0.0 {
                let _ = db.ledger.transfer(
                    &recipient,
                    &payer,
                    moved,
                    &MoneyCause::Moved("sect_diplomacy_refund".to_owned()),
                );
            }
            return false;
        }
        paid_stones = moved;
    }
    let mut deducted_contrib = 0.0;
    if params.contrib_cost > 0.0
        && let Some(rec) = db.standing.get_mut(&skey)
    {
        let next_cp = (rec.contribution - params.contrib_cost).max(0.0);
        deducted_contrib = (rec.contribution - next_cp).max(0.0);
        rec.contribution = next_cp;
    }
    if !execute_diplo_inner(
        db,
        DiploExecCtx {
            actor,
            target,
            player_id: Some(player_id),
            rank: &rank,
            standing_val: st,
            action,
            params: &params,
            abs_season: Some(abs_season),
        },
    ) {
        // Atomic rollback on inner failure (`RC6-03-P1-22`): restore stones and contribution.
        if paid_stones > 0.0 {
            let _ = db.ledger.transfer(
                &recipient,
                &payer,
                paid_stones,
                &MoneyCause::Moved("sect_diplomacy_refund".to_owned()),
            );
        }
        if deducted_contrib > 0.0
            && let Some(rec) = db.standing.get_mut(&skey)
        {
            rec.contribution += deducted_contrib;
        }
        return false;
    }
    if let Some(s) = db.sects.get_mut(actor) {
        s.extras.insert(cd_key.to_owned(), Value::from(abs_season));
        let mut pcd = match s.extras.shift_remove("player_diplo_cd") {
            Some(Value::Object(m)) => m,
            _ => serde_json::Map::new(),
        };
        pcd.insert(
            action_id.to_owned(),
            Value::from(abs_season + params.cooldown_seasons),
        );
        s.extras
            .insert("player_diplo_cd".to_owned(), Value::Object(pcd));
    }
    true
}

fn relieve_grudge(db: &mut WorldDb, a: SectId, b: SectId, relief: f64) {
    if relief <= 0.0 {
        return;
    }
    let bs = b.to_string();
    if let Some(sa) = db.sects.get_mut(a)
        && let Some(Value::Object(gr)) = sa.grudge.as_mut()
        && let Some(cur) = gr.get(&bs).and_then(Value::as_f64)
    {
        gr.insert(bs, Value::from(0.0_f64.min(cur + relief)));
    }
}
