//! Stage 6 treasury investment rule (`run_treasury_rule`) and `settle_death`.
//!
//! Extracted from `world_money_late.rs` to keep every module well below the 780 LOC cap.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, SectId};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use crate::provinces::{great_projects, great_projects_sim};
use crate::sects::works::WorkBuildCtx;

use super::EconomyConfig;

pub(super) fn run_treasury_rule(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    stip_by_sect: &OrdMap<String, f64>,
    when: (i32, u32),
) -> f64 {
    let sect_eco = crate::sects::economy::sect_economy_config_current();
    let by_payer = crate::provinces::provinces_by_payer(db);
    let mut total = 0.0;
    let miss_cause = MoneyCause::Moved("treasury_mission".to_owned());
    let m_base = cfg.money.mission_base;
    let m_max = cfg.money.mission_scale.len().saturating_sub(1);
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();

    for sid in sect_ids {
        let (cash_costs, inv_frac, first_track) = match db.sects.get(sid) {
            Some(s) if s.status.as_deref() == Some("active") => (
                s.cash_costs.as_ref().and_then(Value::as_f64).unwrap_or(0.0),
                super::leader_pulls(db, s, cfg.money.inv_frac).1,
                super::leader_first_track(db, s),
            ),
            _ => continue,
        };
        let tr_bal = db.ledger.balance(&Holder::Sect(sid));
        let stip_s = stip_by_sect.get(&sid.to_string()).copied().unwrap_or(0.0);
        // Formula H: R = (1 + reserve_mult) * (stipends + cash_costs)
        let reserve_v = (1.0 + cfg.money.reserve_mult) * (stip_s + cash_costs);
        if tr_bal <= reserve_v {
            continue;
        }
        let inv_v = (tr_bal - reserve_v) * inv_frac;
        if inv_v <= 0.0 {
            continue;
        }
        let miss_v = inv_v * cfg.money.inv_miss;
        let track_v = inv_v - miss_v;
        let track_cash_v = track_v * (1.0 - cfg.demand.goods_frac);

        let members: Vec<(PersonId, f64)> = db
            .by_sect(sid)
            .iter()
            .filter_map(|&pid| {
                let p = db.people.get(pid)?;
                if !p.alive || p.is_player || p.is_beast {
                    return None;
                }
                let rl = (p.realm_index.max(0) as usize).min(m_max);
                Some((pid, m_base * cfg.money.mission_scale[rl]))
            })
            .collect();
        let member_count = members.len();
        let want: f64 = members.iter().map(|(_, a)| *a).sum();
        let paid_miss = if want > 0.0 && miss_v > 0.0 {
            let f = (miss_v / want.max(1e-9)).min(1.0);
            let scaled: Vec<(PersonId, f64)> =
                members.into_iter().map(|(pid, a)| (pid, a * f)).collect();
            db.ledger
                .pay_out_npcs(&Holder::Sect(sid), &scaled, &miss_cause)
                .unwrap_or(0.0)
        } else {
            0.0
        };

        let avail_after = db.ledger.balance(&Holder::Sect(sid));
        let cash_burn = track_cash_v.min(avail_after).max(0.0);
        let goods_frac = cfg.demand.goods_frac;
        // Goods follow the cash that is really there (`RC6-03-P3-08`).
        let funded_track = track_v.min(cash_burn / (1.0 - goods_frac).max(1e-9));
        great_projects_sim::open_sect_project(db, sid, tr_bal, reserve_v, funded_track, when);
        let gp_plan =
            great_projects::plan_sect_allocation(db, sid, funded_track, cash_burn, goods_frac);
        let mut burned_total = 0.0;
        let mut gp_burned = 0.0;
        let mut gp_goods = 0.0;
        if gp_plan.gp_cash > 0.0
            && let Ok(b) = db.ledger.burn(
                &Holder::Sect(sid),
                gp_plan.gp_cash,
                &MoneyCause::BurnGreatProject,
            )
        {
            // Credit the cash and its goods share (`npc_alloc`), scaled by what really burned.
            let gp_value = gp_plan.npc_alloc * (b / gp_plan.gp_cash);
            gp_goods = (gp_value - b).max(0.0);
            great_projects::credit_sect_allocation(db, sid, gp_value);
            gp_burned = b;
            burned_total += b;
        }
        let mut works_goods = 0.0;
        let works_burn = (cash_burn - gp_burned).max(0.0);
        if works_burn > 0.0 {
            if let Some(s) = db.sects.get_mut(sid) {
                crate::sects::economy::ensure_seeded(&sect_eco, s);
            }
            let target_track = db.sects.get(sid).map_or("holdings", |s| {
                crate::sects::economy::invest_track_with_first(&sect_eco, s, &first_track)
            });
            let mut rem_burn = works_burn;
            let mut saved_for_work = false;
            let owns_provs = by_payer.get(&sid).is_some_and(|v| !v.is_empty());
            if target_track == "holdings" && owns_provs {
                let saved_before = db
                    .sects
                    .get(sid)
                    .and_then(|s| s.works_saving.as_ref())
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0)
                    .max(0.0);
                if let Ok(res) = crate::sects::works::build_best_with_gd(
                    &sect_eco,
                    None,
                    db,
                    sid,
                    "holdings",
                    works_burn,
                    WorkBuildCtx {
                        year: when.0,
                        season: when.1,
                        member_count,
                    },
                ) {
                    let saved_after = db
                        .sects
                        .get(sid)
                        .and_then(|s| s.works_saving.as_ref())
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0);
                    // `RC15-3A-P2-04` / `IC-W15-M2-08`: include drawn-down `used_saved` in
                    // `burned_total` and honor explicit `res.track == "saving"`.
                    let used_saved = (saved_before - saved_after).max(0.0);
                    burned_total += res.spent + used_saved;
                    rem_burn = (works_burn - res.spent).max(0.0);
                    if res.track == "saving"
                        || (res.spent <= 0.0 && saved_after > saved_before + 1e-9)
                    {
                        saved_for_work = true;
                    }
                }
            }
            if !saved_for_work && rem_burn > 0.0 {
                let pay = rem_burn.min(db.ledger.balance(&Holder::Sect(sid))).max(0.0);
                if pay > 0.0
                    && let Ok(b) = db.ledger.burn(&Holder::Sect(sid), pay, &MoneyCause::Works)
                {
                    burned_total += b;
                    works_goods = if goods_frac > 0.0 {
                        b * goods_frac / (1.0 - goods_frac).max(1e-9)
                    } else {
                        0.0
                    };
                    crate::sects::works::credit_track(
                        &sect_eco,
                        db,
                        sid,
                        target_track,
                        b + works_goods,
                    );
                }
            }
        }
        let total_goods = gp_goods + works_goods;
        if total_goods > 0.0
            && let Some(s) = db.sects.get_mut(sid)
        {
            s.kind_due = Some(s.kind_due.unwrap_or(0.0) + total_goods);
        }
        total += paid_miss + burned_total;
    }

    total
}

/// Settles a dead NPC's purse (heir -> active sect treasury -> lost_frac burn + stash transfer).
pub fn settle_death(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    dead_id: PersonId,
    heir_id: Option<PersonId>,
    defer_ht_estate: bool,
) -> f64 {
    let who = if db.ledger.player_id() == Some(dead_id) {
        Holder::Player
    } else {
        Holder::Npc(dead_id)
    };
    let purse = db.ledger.balance(&who);
    if purse <= 0.0 {
        return 0.0;
    }
    let cause = MoneyCause::Moved("inheritance".to_owned());
    let mut moved_total = 0.0;
    if let Some(hid) = heir_id
        && db.people.get(hid).is_some_and(|p| p.alive)
    {
        let heir_holder = if db.ledger.player_id() == Some(hid) {
            Holder::Player
        } else {
            Holder::Npc(hid)
        };
        if let Ok(moved) = db.ledger.transfer(&who, &heir_holder, purse, &cause) {
            moved_total += moved;
            // Match v1 `world_money.gd:1931-1934` (`FP-02` preserved): fractional player-inheritance
            // dust falls through so dead NPC purses never strand remainder stones (`dead_non_player_lt_nz == 0`).
            if db.ledger.balance(&who) <= 1e-12 {
                return moved_total;
            }
        }
    }
    let rem = db.ledger.balance(&who);
    if rem <= 0.0 {
        return moved_total;
    }
    let (sect_opt, is_beast, realm_idx, loc_opt) =
        db.people.get(dead_id).map_or((None, false, 0, None), |p| {
            (
                p.parsed_sect_id(),
                p.is_beast,
                p.realm_index,
                p.location_id.clone(),
            )
        });
    if let Some(sid) = sect_opt
        && db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref() == Some("active"))
    {
        return moved_total
            + db.ledger
                .transfer(&who, &Holder::Sect(sid), rem, &cause)
                .unwrap_or(0.0);
    }
    if defer_ht_estate && !is_beast && realm_idx >= 4 {
        if let Some(dead) = db.people.get_mut(dead_id) {
            dead.extras
                .insert("_ht_heirless_estate".to_owned(), json!(rem));
        }
        return moved_total;
    }
    let heirless = MoneyCause::Custom("heirless".to_owned());
    let mut settled_rem = 0.0;
    if let Ok(b) = db.ledger.burn(&who, rem * cfg.money.lost_frac, &heirless) {
        settled_rem += b;
    }
    let left = db.ledger.balance(&who);
    if left <= 0.0 {
        return moved_total + settled_rem;
    }
    // `RC15-3A-P1-07`: filter empty/unknown market `sect_id`, track actual settled stones, and
    // burn any stray remainder so `dead_non_player_lt_nz == 0` is guaranteed.
    let msid = loc_opt
        .as_deref()
        .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        .and_then(|pl| db.places.get(pl))
        .and_then(|pl| pl.region_id.as_deref())
        .map(|rid| super::world_economy::market_of_region(db, rid))
        .and_then(|mk| {
            db.markets
                .get(&mk)
                .and_then(|m| m.fields.get("sect_id"))
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty() && db.markets.contains_key(&format!("mk:{s}")))
                .map(str::to_owned)
        });
    if let Some(ms) = msid
        && let Ok(t) = db
            .ledger
            .transfer(&who, &Holder::Stash(MarketKey(ms)), left, &heirless)
    {
        settled_rem += t;
    }
    let stray = db.ledger.balance(&who);
    if stray > 0.0
        && let Ok(b) = db.ledger.burn(&who, stray, &heirless)
    {
        settled_rem += b;
    }
    moved_total + settled_rem
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::economy::economy_config;

    #[test]
    fn fractional_player_inheritance_does_not_strand_dust() {
        let mut db = WorldDb::new();
        let dead = PersonId::from_u32(1).unwrap_or_else(|| unreachable!());
        let player = PersonId::from_u32(2).unwrap_or_else(|| unreachable!());
        db.upsert_person(
            dead,
            sim_data::PersonRecord {
                id: "p1".to_owned(),
                alive: false,
                ..sim_data::PersonRecord::default()
            },
        );
        db.upsert_person(
            player,
            sim_data::PersonRecord {
                id: "p2".to_owned(),
                alive: true,
                is_player: true,
                ..sim_data::PersonRecord::default()
            },
        );
        db.ledger.set_player_id_raw(Some(player));
        db.ledger.seed_balance(&Holder::Npc(dead), 10.75);
        db.ledger.seed_balance(&Holder::Player, 0.0);
        let people_order = vec![dead, player];
        db.ledger.begin_season(&people_order, &[]);
        let _ = settle_death(&mut db, economy_config(), dead, Some(player), false);
        assert!((db.ledger.balance(&Holder::Player) - 10.0).abs() < 1e-9);
        assert!(db.ledger.balance(&Holder::Npc(dead)).abs() < 1e-9);
        assert!(db.ledger.ledger_gap(&people_order, &[]).abs() < 1e-9);
    }
}
