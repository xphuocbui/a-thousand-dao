//! Late `S7a_money` stages (Stage 5 market income / upkeep / heads draw / compact dues).

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, SectId};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use crate::provinces::{ProvEconCache, great_projects_sim};

use super::EconomyConfig;
use super::world_economy::trade_mult;
use super::world_money::MoneyRegionIdx;

#[path = "world_money_shares.rs"]
mod shares;
use self::shares::v_own_shares_all;

pub(super) fn run_market_income(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_sects: &[(String, String, Vec<String>)],
    reserve_floors: &OrdMap<String, f64>,
    prov_cache: Option<&ProvEconCache>,
    money_idx: &MoneyRegionIdx<'_>,
) -> f64 {
    let mut total = 0.0;
    let tax_cause = MoneyCause::Moved("market_tax".to_owned());
    let goods_cause = MoneyCause::Moved("goods_sold".to_owned());
    let shares_by_ms = v_own_shares_all(db, market_sects, money_idx);

    for (ms_idx, (mkey, msid, regs)) in market_sects.iter().enumerate() {
        let Ok(sid) = msid.parse::<SectId>() else {
            continue;
        };
        let (active, lv_trade, lv_hold, tax_dial, kind_due) = {
            let Some(s) = db.sects.get(sid) else {
                continue;
            };
            if s.status.as_deref() != Some("active") {
                continue;
            }
            let lv_t = s
                .levels
                .as_ref()
                .and_then(|l| l.get("trade"))
                .and_then(Value::as_i64)
                .unwrap_or(0);
            let lv_h = s
                .levels
                .as_ref()
                .and_then(|l| l.get("holdings"))
                .and_then(Value::as_i64)
                .unwrap_or(0);
            let td = s
                .dials
                .as_ref()
                .and_then(|d| d.get("tax"))
                .and_then(Value::as_f64)
                .unwrap_or(2.0);
            (true, lv_t, lv_h, td, s.kind_due.unwrap_or(0.0))
        };
        if !active {
            continue;
        }
        let pool_holder = Holder::Pool(MarketKey(msid.clone()));
        let floor = reserve_floors.get(msid).copied().unwrap_or(0.0).max(0.0);
        let turnover = db
            .markets
            .get(mkey)
            .and_then(|m| m.fields.get("turnover"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let tax =
            (cfg.money.tf0 + cfg.money.tf_step * tax_dial) * trade_mult(cfg, lv_trade) * turnover;
        if tax > 0.0 {
            for &(share_sid, frac) in &shares_by_ms[ms_idx] {
                let want = tax * frac;
                if want <= 0.0 {
                    continue;
                }
                if let Ok(got) = db.ledger.transfer_above_floor(
                    &pool_holder,
                    &Holder::Sect(share_sid),
                    want,
                    floor,
                    &tax_cause,
                ) {
                    total += got;
                    if got > 0.0
                        && let Some(s) = db.sects.get_mut(share_sid)
                    {
                        s.gross_income = Some(s.gross_income.unwrap_or(0.0) + got);
                    }
                }
            }
        }

        let collect = cfg.supply.s_max * ((lv_hold.max(0) as f64) + 1.0)
            / ((lv_hold.max(0) as f64) + 1.0 + cfg.supply.h_half);
        let mut kind_left = kind_due;
        let mut goods_income = 0.0;
        if let Some(mkt) = db.markets.get(mkey)
            && let Some(cs) = mkt.fields.get("classes").and_then(Value::as_object)
        {
            let regs_obj = mkt.fields.get("regions").and_then(Value::as_object);
            for (cid, cv) in cs {
                let price = cv.get("p").and_then(Value::as_f64).unwrap_or(1.0);
                // Key by exact class ID (never double-count kind across rarity bands!), scaled by region access.
                let reached: f64 = regs
                    .iter()
                    .map(|rid| {
                        let acc = regs_obj
                            .and_then(|obj| obj.get(rid))
                            .and_then(|v| v.get("acc"))
                            .and_then(Value::as_f64)
                            .unwrap_or(1.0);
                        let raw = if let Some(pc) = prov_cache {
                            pc.reg_val_by_class
                                .get(rid)
                                .and_then(|m| m.get(cid).copied())
                                .unwrap_or(0.0)
                        } else {
                            rid.parse::<sim_core::RegionId>()
                                .ok()
                                .and_then(|r_id| db.regions.get(r_id))
                                .and_then(|r| r.production_value.as_ref())
                                .and_then(Value::as_object)
                                .map_or(0.0, |pv| {
                                    pv.iter()
                                        .filter(|(g, _)| {
                                            crate::provinces::provinces_season::classify_good_class_ref(
                                                g,
                                            ) == cid.as_str()
                                        })
                                        .map(|(_, v)| v.as_f64().unwrap_or(0.0))
                                        .sum()
                                })
                        };
                        raw * acc
                    })
                    .sum();
                let coll = collect * reached;
                let own = coll.min(kind_left);
                kind_left -= own;
                goods_income += (coll - own).max(0.0) * price * cfg.money.sell_bulk;
            }
        }
        if let Some(s) = db.sects.get_mut(sid) {
            s.kind_due = Some(kind_left.max(0.0));
        }
        if goods_income > 0.0
            && let Ok(sold) = db.ledger.transfer_above_floor(
                &pool_holder,
                &Holder::Sect(sid),
                goods_income,
                floor,
                &goods_cause,
            )
        {
            total += sold;
            if sold > 0.0
                && let Some(s) = db.sects.get_mut(sid)
            {
                s.gross_income = Some(s.gross_income.unwrap_or(0.0) + sold);
            }
        }
    }
    total
}

/// Track upkeep and vassal tribute (v1 `SectEconomy.season`), after the season's income is in.
pub(super) fn run_sect_season(db: &mut WorldDb, cfg: &EconomyConfig) -> (f64, f64) {
    let eco = crate::sects::economy::sect_economy_config_current();
    crate::sects::economy::season_upkeep_and_tribute(&eco, db, cfg.demand.goods_frac)
        .unwrap_or((0.0, 0.0))
}

/// Upkeep of province buildings and Great Projects (`IC-W14-M2-02`, `RC3A-P0-01`).
///
/// Delegates all active sect province buildings (priorities 0..3, preserving `state == "building"`,
/// pro-rata settlement, `s.works_due`) and Priority-4 sect Great Projects (`pb_full` gated) to the
/// SSOT `sects::works::upkeep_works_with_goods_frac`, then bills non-sect / player own-ground
/// monuments via `great_projects_sim::pay_player_own_ground_upkeep`.
pub(super) fn run_works_upkeep(db: &mut WorldDb, cfg: &EconomyConfig) -> f64 {
    let sect_paid =
        crate::sects::works::upkeep_works_with_goods_frac(db, cfg.demand.goods_frac).unwrap_or(0.0);
    let own_ground_paid = great_projects_sim::pay_player_own_ground_upkeep(db);
    sect_paid + own_ground_paid
}

pub(super) fn run_heads_draw(db: &mut WorldDb, cfg: &EconomyConfig) -> f64 {
    let stip_max = cfg.money.stipend.len().saturating_sub(1);
    let cause = MoneyCause::Moved("heads_draw".to_owned());
    let mut total = 0.0;
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sect_ids {
        let (leader_id, draw_mult) = match db.sects.get(sid) {
            Some(s) if s.status.as_deref() == Some("active") => {
                let lid = s
                    .leader_id
                    .as_deref()
                    .and_then(|l| l.parse::<PersonId>().ok());
                let dm = super::leader_pulls(db, s, cfg.money.inv_frac).0;
                (lid, dm)
            }
            _ => continue,
        };
        let Some(lid) = leader_id else {
            continue;
        };
        let Some(rl) = db.people.get(lid).and_then(|p| {
            (p.alive && !p.is_player && !p.is_beast).then_some(p.realm_index.max(0) as usize)
        }) else {
            continue;
        };
        let due = cfg.money.stipend[rl.min(stip_max)] * draw_mult;
        let actual = due.min(db.ledger.balance(&Holder::Sect(sid)));
        if actual > 0.0
            && let Ok(moved) =
                db.ledger
                    .transfer(&Holder::Sect(sid), &Holder::Npc(lid), actual, &cause)
        {
            total += moved;
            if let Some(s) = db.sects.get_mut(sid) {
                let prev = s.cash_costs.as_ref().and_then(Value::as_f64).unwrap_or(0.0);
                s.cash_costs = Some(json!(prev + moved));
            }
        }
    }
    total
}

pub(super) fn run_compact_dues(db: &mut WorldDb, stip_by_sect: &OrdMap<String, f64>) -> f64 {
    let mut keepers = Vec::new();
    let mut payers = Vec::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") || s.kind.as_deref() != Some("great") {
            continue;
        }
        let doc = s.doctrine.as_ref().and_then(Value::as_str).unwrap_or("");
        if doc == "compact_keeper" {
            keepers.push(sid);
        } else {
            payers.push(sid);
        }
    }
    if keepers.is_empty() || payers.is_empty() {
        return 0.0;
    }
    keepers.sort_by(|a, b| a.cmp_lex(*b));
    payers.sort_by(|a, b| a.cmp_lex(*b));
    let extra = super::sect_econ_extra();
    let rate = extra.compact_dues_rate;
    let res_mult = extra.compact_dues_reserve_mult;
    let cause = MoneyCause::Moved("compact_dues".to_owned());
    let mut total = 0.0;
    for oid in payers {
        let (collapsing, gross) = db.sects.get(oid).map_or((true, 0.0), |s| {
            (
                s.state.as_deref() == Some("collapsing"),
                s.gross_income.unwrap_or(0.0),
            )
        });
        if collapsing || gross <= 0.0 {
            continue;
        }
        let stip = stip_by_sect.get(&oid.to_string()).copied().unwrap_or(0.0);
        let avail = (db.ledger.balance(&Holder::Sect(oid)) - stip * res_mult).max(0.0);
        let due_total = (rate * gross).min(avail);
        if due_total <= 0.0 {
            continue;
        }
        let oid_s = oid.to_string();
        let elig_keepers: Vec<SectId> = keepers
            .iter()
            .copied()
            .filter(|&kid| {
                let kid_s = kid.to_string();
                let rel_ok = db
                    .sects
                    .get(oid)
                    .and_then(|s| s.relation.as_ref())
                    .and_then(|r| r.get(&kid_s))
                    .and_then(Value::as_str);
                let rel_ko = db
                    .sects
                    .get(kid)
                    .and_then(|s| s.relation.as_ref())
                    .and_then(|r| r.get(&oid_s))
                    .and_then(Value::as_str);
                !matches!(rel_ok, Some("war" | "feud")) && !matches!(rel_ko, Some("war" | "feud"))
            })
            .collect();
        if elig_keepers.is_empty() {
            continue;
        }
        let per_k = due_total / (elig_keepers.len() as f64);
        for kid in elig_keepers {
            if let Ok(moved) =
                db.ledger
                    .transfer(&Holder::Sect(oid), &Holder::Sect(kid), per_k, &cause)
            {
                total += moved;
                if let Some(os) = db.sects.get_mut(oid) {
                    let prev = os
                        .cash_costs
                        .as_ref()
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
                    os.cash_costs = Some(json!(prev + moved));
                }
                if let Some(ks) = db.sects.get_mut(kid) {
                    ks.gross_income = Some(ks.gross_income.unwrap_or(0.0) + moved);
                }
            }
        }
    }
    total
}
