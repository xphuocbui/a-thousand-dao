//! Late `S7a_money` stages (Stage 5 market income / upkeep / heads draw / compact dues,
//! Stage 6 treasury invest rule) and `settle_death`.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, SectId};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use crate::provinces::{ProvEconCache, great_projects};

use super::EconomyConfig;
use super::world_economy::{kind_of_class, trade_mult};

pub(super) fn run_market_income(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_sects: &[(String, String, Vec<String>)],
    reserve_floors: &OrdMap<String, f64>,
    prov_cache: Option<&ProvEconCache>,
) -> f64 {
    let mut total = 0.0;
    let tax_cause = MoneyCause::Moved("market_tax".to_owned());
    let goods_cause = MoneyCause::Moved("goods_sold".to_owned());

    for (mkey, msid, regs) in market_sects {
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
        if tax > 0.0
            && let Ok(got) = db.ledger.transfer_above_floor(
                &pool_holder,
                &Holder::Sect(sid),
                tax,
                floor,
                &tax_cause,
            )
        {
            total += got;
            if got > 0.0
                && let Some(s) = db.sects.get_mut(sid)
            {
                s.gross_income = Some(s.gross_income.unwrap_or(0.0) + got);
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
                let _ = kind_of_class(cid);
                // Key by exact class ID (never double-count kind across rarity bands!), scaled by region access.
                let reached: f64 = regs
                    .iter()
                    .map(|rid| {
                        let acc = regs_obj
                            .and_then(|obj| obj.get(rid))
                            .and_then(|v| v.get("acc"))
                            .and_then(Value::as_f64)
                            .unwrap_or(1.0);
                        let raw = prov_cache
                            .and_then(|pc| pc.reg_val_by_class.get(rid))
                            .and_then(|m| m.get(cid).copied())
                            .unwrap_or(0.0);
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

pub(super) fn run_works_upkeep(db: &mut WorldDb) -> f64 {
    let by_payer = crate::provinces::provinces_by_payer(db);
    let mut total = 0.0;
    for (&sid, provs) in by_payer.iter() {
        let mut upkeep = 0.0;
        for &pid in provs {
            if let Some(prov) = db.provinces.get(pid)
                && let Some(blds) = prov.buildings.as_ref().and_then(Value::as_object)
            {
                for (bkind, bval) in blds {
                    if bval.get("ruined").and_then(Value::as_bool).unwrap_or(false) {
                        continue;
                    }
                    let lv = bval.get("level").and_then(Value::as_i64).unwrap_or(0);
                    upkeep += crate::provinces::building_upkeep(bkind, lv);
                }
            }
        }
        if upkeep <= 0.0 {
            continue;
        }
        let holder = Holder::Sect(sid);
        let actual = upkeep.min(db.ledger.balance(&holder));
        if actual > 0.0
            && let Ok(burned) = db.ledger.burn(&holder, actual, &MoneyCause::WorksUpkeep)
        {
            total += burned;
            if let Some(s) = db.sects.get_mut(sid) {
                let prev = s.cash_costs.as_ref().and_then(Value::as_f64).unwrap_or(0.0);
                s.cash_costs = Some(json!(prev + burned));
            }
        }
    }
    total
}

pub(super) fn run_heads_draw(db: &mut WorldDb, cfg: &EconomyConfig) -> f64 {
    let stip_max = cfg.money.stipend.len().saturating_sub(1);
    let cause = MoneyCause::Moved("heads_draw".to_owned());
    let mut total = 0.0;
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sect_ids {
        let leader_id = db.sects.get(sid).and_then(|s| {
            if s.status.as_deref() != Some("active") {
                return None;
            }
            s.leader_id.as_deref()?.parse::<PersonId>().ok()
        });
        let Some(lid) = leader_id else {
            continue;
        };
        let Some(rl) = db
            .people
            .get(lid)
            .and_then(|p| (p.alive && !p.is_player).then_some(p.realm_index.max(0) as usize))
        else {
            continue;
        };
        let due = cfg.money.stipend[rl.min(stip_max)];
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
    // Match `sects_members.json:politics.compact_keeper.compact_dues_rate` (`0.025`).
    let rate = 0.025;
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
        let avail = (db.ledger.balance(&Holder::Sect(oid)) - stip).max(0.0);
        let due_total = (rate * gross).min(avail);
        if due_total <= 0.0 {
            continue;
        }
        let per_k = due_total / (keepers.len() as f64);
        for &kid in &keepers {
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

pub(super) fn run_treasury_rule(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    stip_by_sect: &OrdMap<String, f64>,
) -> f64 {
    let mut total = 0.0;
    let miss_cause = MoneyCause::Moved("treasury_mission".to_owned());
    let m_base = cfg.money.mission_base;
    let m_max = cfg.money.mission_scale.len().saturating_sub(1);
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();

    for sid in sect_ids {
        let (active, cash_costs) = match db.sects.get(sid) {
            Some(s) if s.status.as_deref() == Some("active") => (
                true,
                s.cash_costs.as_ref().and_then(Value::as_f64).unwrap_or(0.0),
            ),
            _ => continue,
        };
        if !active {
            continue;
        }
        let tr_bal = db.ledger.balance(&Holder::Sect(sid));
        let stip_s = stip_by_sect.get(&sid.to_string()).copied().unwrap_or(0.0);
        // Formula H: R = (1 + reserve_mult) * (stipends + cash_costs)
        let reserve_v = (1.0 + cfg.money.reserve_mult) * (stip_s + cash_costs);
        if tr_bal <= reserve_v {
            continue;
        }
        let inv_v = (tr_bal - reserve_v) * cfg.money.inv_frac;
        if inv_v <= 0.0 {
            continue;
        }
        let miss_v = inv_v * cfg.money.inv_miss;
        let track_v = inv_v - miss_v;
        let track_cash_v = track_v * (1.0 - cfg.demand.goods_frac);
        let track_kind_v = track_v - track_cash_v;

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
        let gp_plan = great_projects::plan_sect_allocation(
            db,
            sid,
            track_v,
            cash_burn,
            cfg.demand.goods_frac,
        );
        let mut burned_total = 0.0;
        if gp_plan.gp_cash > 0.0
            && let Ok(b) = db.ledger.burn(
                &Holder::Sect(sid),
                gp_plan.gp_cash,
                &MoneyCause::BurnGreatProject,
            )
        {
            // Credit allocated cash directly to the target project(s)' `pool_lt` (never burn into void!).
            great_projects::credit_sect_allocation(db, sid, b);
            burned_total += b;
        }
        let works_burn = (cash_burn - gp_plan.gp_cash).max(0.0);
        if works_burn > 0.0 {
            let sect_eco = crate::sects::economy::sect_economy_config();
            let target_track = db.sects.get(sid).map_or("holdings", |s| {
                crate::sects::economy::invest_track(sect_eco, s)
            });
            if let Ok(wr) =
                crate::sects::works::build_best(sect_eco, db, sid, target_track, works_burn)
            {
                burned_total += wr.spent;
            }
        }
        if let Some(s) = db.sects.get_mut(sid) {
            s.kind_due = Some(s.kind_due.unwrap_or(0.0) + track_kind_v);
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
    if let Some(hid) = heir_id
        && db.people.get(hid).is_some_and(|p| p.alive)
    {
        let heir_holder = if db.ledger.player_id() == Some(hid) {
            Holder::Player
        } else {
            Holder::Npc(hid)
        };
        if let Ok(moved) = db.ledger.transfer(&who, &heir_holder, purse, &cause) {
            return moved;
        }
    }
    let rem = db.ledger.balance(&who);
    if rem <= 0.0 {
        return 0.0;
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
        return db
            .ledger
            .transfer(&who, &Holder::Sect(sid), rem, &cause)
            .unwrap_or(0.0);
    }
    if defer_ht_estate && !is_beast && realm_idx >= 4 {
        if let Some(dead) = db.people.get_mut(dead_id) {
            dead.extras
                .insert("_ht_heirless_estate".to_owned(), json!(rem));
        }
        return 0.0;
    }
    let heirless = MoneyCause::Custom("heirless".to_owned());
    let _ = db.ledger.burn(&who, rem * cfg.money.lost_frac, &heirless);
    let left = db.ledger.balance(&who);
    if left <= 0.0 {
        return rem;
    }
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
                .map(str::to_owned)
        });
    if let Some(ms) = msid {
        let _ = db
            .ledger
            .transfer(&who, &Holder::Stash(MarketKey(ms)), left, &heirless);
    } else {
        let _ = db.ledger.burn(&who, left, &heirless);
    }
    rem
}
