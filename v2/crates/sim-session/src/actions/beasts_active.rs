//! Natal contract and combat-active toggles for owned spirit beasts (`RC14-5A-06`, `RC15-5A-17`).

use serde_json::Value;
use serde_json::json;
use sim_api::Reply;
use sim_core::PersonId;
use sim_data::DataVal;

use crate::actions::{ActionCtx, ack, check_season_budget, commit_season_budget, err};

use super::beasts_colonies::require_owned_beast;

/// Applies Blood-Soul Contract severance penalties (`RC14-5A-06`, `beast_keeper.gd`).
pub(super) fn apply_natal_severance(
    owner: &mut sim_data::PersonRecord,
    gd: Option<&sim_data::GameData>,
    violent: bool,
) -> (f64, f64) {
    let (peace_tm, viol_tm, viol_tv_frac) = gd.map_or((5.0, 15.0, 0.1), |g| {
        let cfg = &g.creatures_linh_thu.config;
        (
            cfg.get("natal_peaceful_tam_ma")
                .and_then(DataVal::as_f64)
                .unwrap_or(5.0),
            cfg.get("natal_violent_tam_ma")
                .and_then(DataVal::as_f64)
                .unwrap_or(15.0),
            cfg.get("natal_violent_tu_vi_loss_frac")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.1),
        )
    });
    if violent {
        let tv_loss = (owner.tu_vi * viol_tv_frac.clamp(0.0, 0.5)).max(0.0);
        owner.tam_ma = (owner.tam_ma + viol_tm).max(0.0);
        owner.tu_vi = (owner.tu_vi - tv_loss).max(0.0);
        (viol_tm, tv_loss)
    } else {
        owner.tam_ma = (owner.tam_ma + peace_tm).max(0.0);
        (peace_tm, 0.0)
    }
}

/// Activates or benches an owned beast (`RC15-5A-17`, `game_session.gd:6426-6480`): Cap #17 benches
/// every other companion on activation; otherwise only one higher-realm beast may be active.
pub(crate) fn set_beast_active_checked(
    pid: PersonId,
    id: &str,
    op: &str,
    active: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let bid = match require_owned_beast(ctx, pid, id, "not_owned") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    let Some((owner_realm, has_cap17, others)) = ctx.db.people.get(pid).map(|p| {
        let others: Vec<PersonId> = p
            .beasts
            .iter()
            .filter_map(|v| v.as_str()?.parse::<PersonId>().ok())
            .filter(|&b| b != bid)
            .collect();
        (
            p.realm_index,
            sim_rules::dao::person_capabilities(p).contains(&17),
            others,
        )
    }) else {
        return err("no_player", "character missing");
    };
    let mut benched = 0_usize;
    if active && has_cap17 {
        for oid in others {
            if let Some(b) = ctx.db.people.get_mut(oid)
                && b.alive
                && b.active_in_combat.unwrap_or(true)
            {
                b.active_in_combat = Some(false);
                benched += 1;
            }
        }
        if let Some(cols) = ctx
            .db
            .people
            .get_mut(pid)
            .and_then(|p| p.insect_colonies.as_mut())
            .and_then(Value::as_array_mut)
        {
            for c in cols.iter_mut().filter_map(Value::as_object_mut) {
                if c.get("deploy_count").and_then(Value::as_i64).unwrap_or(0) > 0 {
                    c.insert("deploy_count".to_owned(), json!(0));
                    benched += 1;
                }
            }
        }
    } else if active {
        let above = |b: PersonId| {
            ctx.db
                .people
                .get(b)
                .is_some_and(|r| r.alive && r.realm_index > owner_realm)
        };
        let other_active = others.iter().any(|&o| {
            above(o)
                && ctx
                    .db
                    .people
                    .get(o)
                    .is_some_and(|r| r.active_in_combat.unwrap_or(true))
        });
        if above(bid) && other_active {
            return err(
                "cross_realm_beast_cap_reached",
                "Only one cross-realm (+1) Spirit Beast may be active in combat at once.",
            );
        }
    }
    if let Some(b) = ctx.db.people.get_mut(bid) {
        b.active_in_combat = Some(active);
    }
    ack(
        op,
        format!("{id}: active={active} (auto-benched {benched})"),
    )
}

pub(super) fn set_beast_flag(
    pid: PersonId,
    id: &str,
    op: &str,
    natal: bool,
    val: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if natal {
        let bid = match require_owned_beast(ctx, pid, id, "not_owned") {
            Ok(b) => b,
            Err(r) => return *r,
        };
        let (was_natal, loyalty) = ctx.db.people.get(bid).map_or((false, 0.0), |b| {
            (b.is_natal == Some(true), b.loyalty.unwrap_or(0.0))
        });
        if val {
            if was_natal {
                return err(
                    "already_natal",
                    "That Spirit Beast is already your Natal Beast.",
                );
            }
            let has_other_natal = ctx.db.people.get(pid).is_some_and(|p| {
                p.beasts
                    .iter()
                    .filter_map(|v| v.as_str().and_then(|s| s.parse::<PersonId>().ok()))
                    .filter(|&b| b != bid)
                    .any(|b| {
                        ctx.db
                            .people
                            .get(b)
                            .is_some_and(|br| br.alive && br.is_natal == Some(true))
                    })
            });
            if has_other_natal {
                return err(
                    "natal_slot_occupied",
                    "You already have an active Natal Spirit Beast.",
                );
            }
            let min_loy = ctx
                .game_data
                .and_then(|gd| gd.creatures_linh_thu.config.get("loyalty"))
                .and_then(|l| l.get("natal_bind_min"))
                .and_then(DataVal::as_f64)
                .unwrap_or(70.0);
            if loyalty + 1e-9 < min_loy {
                return err(
                    "loyalty_too_low",
                    format!("Requires loyalty >= {min_loy:.0} to forge a Blood-Soul Contract."),
                );
            }
        } else if !was_natal {
            return err("not_natal", "That Spirit Beast is not your Natal Beast.");
        }
        let next_season = match check_season_budget(ctx, pid, 1.0) {
            Ok(s) => s,
            Err(r) => return *r,
        };
        if let Some(b) = ctx.db.people.get_mut(bid) {
            b.is_natal = Some(val);
            b.bond_years = Some(0.0);
            b.extras.shift_remove("natal_bond_years");
        }
        if !val && let Some(owner) = ctx.db.people.get_mut(pid) {
            apply_natal_severance(owner, ctx.game_data, false);
        }
        commit_season_budget(ctx, pid, next_season);
        return ack(op, format!("{op}={val}"));
    }
    set_beast_active_checked(pid, id, op, val, ctx)
}
