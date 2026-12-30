//! Early `S7a_money` stages (Stage 1 Mines and Stage 2 Stipends & desertion).
//!
//! Extracted from `world_money.rs` to keep every module well below the 780 LOC cap.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, SectId, SimResult, gmath};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use super::EconomyConfig;
use super::world_money::{DesertionPrior, MoneyRegionIdx};

pub(super) fn run_mines(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_sects: &[(String, String, Vec<String>)],
    money_idx: &MoneyRegionIdx<'_>,
) -> SimResult<f64> {
    let mut active_share: OrdMap<SectId, f64> = OrdMap::new();
    let mut sect_income: OrdMap<SectId, f64> = OrdMap::new();
    let one_m_cm0 = 1.0 - cfg.money.cm0;
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sect_ids {
        if let Some(s) = db.sects.get_mut(sid) {
            let auc_fee = s.auction_fee_income.unwrap_or(0.0).max(0.0);
            s.gross_income = Some(auc_fee);
            s.auction_fee_income = Some(0.0);
            let war_cost = s
                .extras
                .shift_remove("war_cost_season")
                .and_then(|v| v.as_f64())
                .unwrap_or(0.0)
                .max(0.0);
            s.cash_costs = Some(json!(war_cost));
            if crate::sects::is_sect_active(s) {
                let h_lv = s
                    .levels
                    .as_ref()
                    .and_then(|l| l.get("holdings"))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0)
                    .max(0.0);
                let share = cfg.money.cm0
                    + one_m_cm0
                        * (cfg.supply.s_max * (h_lv + 1.0) / (h_lv + 1.0 + cfg.supply.h_half));
                active_share.insert(sid, share);
            }
        }
    }

    let mut stash_mint: Vec<f64> = vec![0.0; market_sects.len()];
    let mut pool_mint: Vec<f64> = vec![0.0; market_sects.len()];
    let mut sect_mint: OrdMap<SectId, f64> = OrdMap::new();
    let mut total = 0.0;

    for (pl_id, place) in db.places.iter() {
        let Some(site) = place.site.as_ref().and_then(Value::as_object) else {
            continue;
        };
        if site.get("kind").and_then(Value::as_str) != Some("linh_thach") {
            continue;
        }
        let mut out = site
            .get("last_output")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if out <= 0.0 {
            continue;
        }
        let r_idx = money_idx
            .place_to_reg_idx
            .get(pl_id.as_u32() as usize)
            .copied()
            .unwrap_or(u16::MAX);
        let ms_idx = if r_idx != u16::MAX {
            money_idx.reg_idx_to_ms_idx[r_idx as usize]
        } else {
            u16::MAX
        };
        if ms_idx != u16::MAX {
            let lost = out * cfg.money.stash_mine_share;
            stash_mint[ms_idx as usize] += lost;
            total += lost;
            out -= lost;
        }
        let holder_sid = place
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .and_then(|s| sim_state::parse_prefixed_id::<SectId>("s", s))
            .filter(|sid| active_share.get(sid).is_some());
        if let Some(h_sid) = holder_sid {
            let share = active_share.get(&h_sid).copied().unwrap_or(cfg.money.cm0);
            let h_amt = out * share;
            add_f64_sect(&mut sect_income, h_sid, h_amt);
            if ms_idx != u16::MAX {
                add_f64_sect(&mut sect_mint, h_sid, h_amt);
                pool_mint[ms_idx as usize] += out - h_amt;
                total += out;
            } else {
                add_f64_sect(&mut sect_mint, h_sid, out);
                total += out;
            }
        } else if ms_idx != u16::MAX {
            let st_amt = out * cfg.money.stash_share;
            stash_mint[ms_idx as usize] += st_amt;
            pool_mint[ms_idx as usize] += out - st_amt;
            total += out;
        }
    }

    for (ms_idx, (_, msid, _)) in market_sects.iter().enumerate() {
        let sm = stash_mint[ms_idx];
        if sm > 0.0 {
            db.ledger.mint(
                &Holder::Stash(MarketKey(msid.clone())),
                sm,
                &MoneyCause::Mine,
            )?;
        }
        let pm = pool_mint[ms_idx];
        if pm > 0.0 {
            db.ledger.mint(
                &Holder::Pool(MarketKey(msid.clone())),
                pm,
                &MoneyCause::Mine,
            )?;
        }
    }
    for (&sid, &amt) in sect_mint.iter() {
        db.ledger.mint(&Holder::Sect(sid), amt, &MoneyCause::Mine)?;
        if let Some(s) = db.sects.get_mut(sid) {
            let inc = sect_income.get(&sid).copied().unwrap_or(0.0);
            s.gross_income = Some(s.gross_income.unwrap_or(0.0) + inc);
        }
    }
    Ok(total)
}

pub(super) fn run_stipends(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    desertion_priors: &mut Vec<DesertionPrior>,
) -> SimResult<OrdMap<String, f64>> {
    let cash_share = 1.0 - cfg.money.kind_stipend;
    let stip_max = cfg.money.stipend.len().saturating_sub(1);
    let desert_share = crate::sects::economy::sect_economy_config_current()
        .desert_share
        .clamp(0.0, 1.0);
    let mut by_sect: OrdMap<String, f64> = OrdMap::new();
    let mut deserted_npcs: Vec<PersonId> = Vec::new();
    let cause = MoneyCause::Moved("stipend".to_owned());

    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    let mut members: Vec<(PersonId, i64, bool)> = Vec::with_capacity(128);
    let mut payouts: Vec<(PersonId, f64)> = Vec::with_capacity(128);
    for sid in sect_ids {
        let (active, leader_id) = db.sects.get(sid).map_or((false, None), |s| {
            (
                crate::sects::is_sect_active(s),
                s.leader_id
                    .as_deref()
                    .and_then(crate::demographics::s2_people::fast_parse_person_id),
            )
        });
        if !active {
            continue;
        }
        members.clear();
        payouts.clear();
        let mut due = 0.0_f64;
        for &pid in db.by_sect(sid) {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            if !p.alive || p.is_player || p.is_beast {
                continue;
            }
            let is_cast = p.cast_key.as_deref().is_some_and(|s| !s.is_empty());
            let idx = (p.realm_index.max(0) as usize).min(stip_max);
            let amt = cfg.money.stipend[idx] * cash_share;
            members.push((pid, p.realm_index, is_cast));
            payouts.push((pid, amt));
            due += amt;
        }
        if members.is_empty() {
            continue;
        }
        let paid = db
            .ledger
            .pay_out_npcs(&Holder::Sect(sid), &payouts, &cause)?;
        by_sect.insert(sid.to_string(), paid);

        if paid + 1e-6 < due {
            // Insolvent sect triggers desertion of lowest-realm non-cast, non-leader members (`RC6-03-P2-01`).
            let mut lk: Vec<PersonId> = members
                .iter()
                .filter_map(|&(pid, rl, is_cast)| {
                    (rl == 0 && !is_cast && Some(pid) != leader_id).then_some(pid)
                })
                .collect();
            lk.sort_by(|a, b| a.cmp_lex(*b));
            let drop_n = gmath::floori(desert_share * (lk.len() as f64)).max(0) as usize;
            deserted_npcs.extend(lk.into_iter().take(drop_n));
        }
    }

    for pid in deserted_npcs {
        let old_sid = db.people.get(pid).and_then(|p| p.parsed_sect_id());
        if let Some(p) = db.people.get(pid) {
            desertion_priors.push(DesertionPrior {
                pid,
                prev_sect: old_sid,
                prev_rank: p.sect_rank.clone(),
                prev_deserted: p.deserted,
                prev_last_sect_id: p.last_sect_id.clone(),
                prev_last_sect_rank: p.last_sect_rank.clone(),
                prev_authored_rank: p.authored_rank.clone(),
            });
        }
        if let Some(sid) = old_sid {
            let _ = crate::sects::members::detach_member(db, sid, pid, None, false);
        } else {
            let _ = db.set_person_sect(pid, None);
        }
        if let Some(p) = db.people.get_mut(pid) {
            p.sect_rank = None;
            p.deserted = Some(true);
        }
    }

    db.ledger.set_stipends_by_sect(by_sect.clone());
    Ok(by_sect)
}

fn add_f64_sect(map: &mut OrdMap<SectId, f64>, key: SectId, delta: f64) {
    let prev = map.get(&key).copied().unwrap_or(0.0);
    map.insert(key, prev + delta);
}
