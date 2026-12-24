//! Exact 6-stage `S7a_money` world currency flow routed strictly through [`sim_state::MoneyLedger`].
//!
//! Stage order matches `src/gameplay/economy/world_money.gd` & `world_money_fast.gd`:
//! 1. Mines (`MoneyCause::Mine`)
//! 2. Stipends (`MoneyCause::Moved("stipend")`, desertion if insolvent)
//! 3. Commons missions (`MoneyCause::Moved("commons_mission")`) & pool reserve floors (`2.06`)
//! 4. Stage 4 baskets & stones (`Moved("basket")` + `MoneyCause::Stones`, honoring paused regions)
//!
//! 4b. Unified craft workshop fuel (`MoneyCause::BurnCraft`, strictly AFTER baskets,
//! locked `alchemy -> artifact -> talisman` order, clamped to `pool_bal - reserve_floor`)
//!
//! 5. Market income (`market_tax` + `goods_sold`), works upkeep, heads draw, compact dues
//! 6. Treasury invest rule: `invest = max(0, Tr - R) * inv_frac` where
//!    `R = (1 + reserve_mult) * (stipends + cash_costs)`.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, SectId, gmath};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use crate::auctions::s_spend_paused_regions;
use crate::provinces::ProvEconCache;

use super::world_economy::{kind_of_class, snapshot_pool_starts, sorted_market_keys};
use super::world_money_late::{
    run_compact_dues, run_heads_draw, run_market_income, run_treasury_rule, run_works_upkeep,
};
use super::{CraftFuelRates, EconomyConfig, craft_fuel_rates};

/// Default soft reserve floor in seasons of commons-mission cover on `pool:<sect_id>`.
pub const DEFAULT_POOL_RESERVE_SEASONS: f64 = 2.06;

/// Breakdown of Stage 4b unified craft workshop fuel burns.
#[derive(Debug, Default, Clone, Copy, PartialEq)]
pub struct WorkshopFuelReport {
    pub alchemy: f64,
    pub artifact: f64,
    pub talisman: f64,
    pub total: f64,
}

/// Complete season money report returned by [`s7a_money`].
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SeasonMoneyReport {
    pub mines: f64,
    pub stipends: f64,
    pub commons_missions: f64,
    pub baskets: f64,
    pub stones_burned: f64,
    pub workshop_fuel: WorkshopFuelReport,
    pub market_income: f64,
    pub works_upkeep: f64,
    pub heads_draw: f64,
    pub compact_dues: f64,
    pub invest: f64,
    /// Exact ordered stage trace (`["mines", "stipends", "commons_missions", "baskets_stones", "workshop_fuel_burn_craft", "market_income", "treasury_invest"]`).
    pub stage_trace: Vec<&'static str>,
}

/// Executes the exact 6-stage `S7a_money` flow through `db.ledger`.
pub fn s7a_money(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    _year: i32,
    _season: u32,
    prov_cache: Option<&ProvEconCache>,
) -> SeasonMoneyReport {
    let mut report = SeasonMoneyReport::default();
    let market_keys = sorted_market_keys(db);
    if market_keys.is_empty() {
        return report;
    }

    // Build dense place -> region_idx -> market_sect_idx lookups once per season.
    let mut region_to_msid: OrdMap<String, String> = OrdMap::new();
    let mut reg_id_to_idx: OrdMap<String, u16> = OrdMap::new();
    let mut reg_idx_to_ms_idx: Vec<u16> = Vec::new();
    let mut reg_idx_to_id: Vec<String> = Vec::new();
    let mut reg_idx_to_rid: Vec<Option<sim_core::RegionId>> = Vec::new();
    for (rid, reg) in db.regions.iter() {
        let r_idx = reg_idx_to_id.len() as u16;
        reg_id_to_idx.insert(reg.id.clone(), r_idx);
        reg_idx_to_id.push(reg.id.clone());
        reg_idx_to_rid.push(Some(rid));
        reg_idx_to_ms_idx.push(u16::MAX);
    }

    let mut market_sects: Vec<(String, String, Vec<String>)> =
        Vec::with_capacity(market_keys.len());
    for mk in &market_keys {
        let Some(m) = db.markets.get(mk) else {
            continue;
        };
        let msid = m
            .fields
            .get(&"sect_id".to_owned())
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if msid.is_empty() {
            continue;
        }
        let ms_idx = market_sects.len() as u16;
        let regs: Vec<String> = match m.fields.get(&"regions".to_owned()) {
            Some(Value::Object(obj)) => obj.keys().cloned().collect(),
            Some(Value::Array(arr)) => arr
                .iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect(),
            _ => Vec::new(),
        };
        for r in &regs {
            region_to_msid.insert(r.clone(), msid.clone());
            if let Some(&r_idx) = reg_id_to_idx.get(r) {
                reg_idx_to_ms_idx[r_idx as usize] = ms_idx;
            }
        }
        market_sects.push((mk.clone(), msid, regs));
    }

    let mut place_to_reg_idx = vec![u16::MAX; db.places.next_id() as usize + 1];
    for (pl_id, pl) in db.places.iter() {
        if let Some(rid_s) = pl.region_id.as_deref()
            && let Some(&r_idx) = reg_id_to_idx.get(&rid_s.to_owned())
        {
            let idx = pl_id.as_u32() as usize;
            if idx < place_to_reg_idx.len() {
                place_to_reg_idx[idx] = r_idx;
            }
        }
    }

    let money_idx = MoneyRegionIdx {
        place_to_reg_idx: &place_to_reg_idx,
        reg_idx_to_ms_idx: &reg_idx_to_ms_idx,
        reg_idx_to_id: &reg_idx_to_id,
        reg_idx_to_rid: &reg_idx_to_rid,
    };

    // Stage 1: Mines (sole faucet).
    report.mines = run_mines(db, cfg, &region_to_msid);
    report.stage_trace.push("mines");

    // Stage 2: Stipends.
    let stip_by_sect = run_stipends(db, cfg);
    report.stipends = stip_by_sect.values().copied().sum();
    report.stage_trace.push("stipends");

    // Precompute eligible living cultivator routing once for Stages 3 & 4.
    let r_cnt = cfg.demand.basket.len().max(1);
    let m_max = cfg.money.mission_scale.len().saturating_sub(1);
    let mut living_routes: Vec<(PersonId, usize, usize, usize)> =
        Vec::with_capacity(db.living().len());
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast {
            continue;
        }
        let Some(pl_id) = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
        else {
            continue;
        };
        let r_idx = money_idx
            .place_to_reg_idx
            .get(pl_id.as_u32() as usize)
            .copied()
            .unwrap_or(u16::MAX);
        if r_idx == u16::MAX {
            continue;
        }
        let ms_idx = money_idx.reg_idx_to_ms_idx[r_idx as usize];
        if ms_idx == u16::MAX {
            continue;
        }
        let rl = p.realm_index.clamp(0, (r_cnt.max(m_max + 1) - 1) as i64) as usize;
        living_routes.push((pid, rl, r_idx as usize, ms_idx as usize));
    }

    // Stage 3: Commons missions.
    let (comm_total, comm_by_sect, comm_pre_by_sect) =
        run_commons_missions(db, cfg, &market_sects, &living_routes);
    report.commons_missions = comm_total;
    report.stage_trace.push("commons_missions");

    // Stage 4: Baskets & stones (strictly BEFORE Stage 4b burn_craft!).
    let (baskets, stones) =
        run_baskets_and_stones(db, cfg, &market_sects, &money_idx, &living_routes);
    report.baskets = baskets;
    report.stones_burned = stones;
    report.stage_trace.push("baskets_stones");

    // Compute & persist pool_reserve_floors (DEFAULT_POOL_RESERVE_SEASONS = 2.06).
    let reserve_floors = compute_and_store_pool_reserve_floors(
        db,
        cfg,
        &market_sects,
        &comm_by_sect,
        &comm_pre_by_sect,
    );

    // Stage 4b: Unified craft workshop fuel (alchemy -> artifact -> talisman, burn_craft).
    report.workshop_fuel =
        run_workshop_fuel(db, cfg, craft_fuel_rates(), &market_sects, &reserve_floors);
    report.stage_trace.push("workshop_fuel_burn_craft");

    // Stage 5: Market income (tax + goods sold) + upkeep + heads draw + compact dues.
    report.market_income = run_market_income(db, cfg, &market_sects, &reserve_floors, prov_cache);
    report.works_upkeep = run_works_upkeep(db);
    report.heads_draw = run_heads_draw(db, cfg);
    report.compact_dues = run_compact_dues(db, &stip_by_sect);
    report.stage_trace.push("market_income");

    // Stage 6: Treasury invest rule: max(0, Tr - R) * inv_frac, R = (1 + reserve_mult) * (stipends + cash_costs).
    report.invest = run_treasury_rule(db, cfg, &stip_by_sect);
    report.stage_trace.push("treasury_invest");

    snapshot_pool_starts(db);
    report
}

fn run_mines(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    region_to_msid: &OrdMap<String, String>,
) -> f64 {
    let mut active_share: OrdMap<SectId, f64> = OrdMap::new();
    let mut sect_income: OrdMap<SectId, f64> = OrdMap::new();
    let one_m_cm0 = 1.0 - cfg.money.cm0;
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sect_ids {
        if let Some(s) = db.sects.get_mut(sid) {
            let auc_fee = s.auction_fee_income.unwrap_or(0.0).max(0.0);
            s.gross_income = Some(auc_fee);
            s.auction_fee_income = Some(0.0);
            s.cash_costs = Some(json!(0.0));
            if s.status.as_deref() == Some("active") {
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

    let mut stash_mint: OrdMap<String, f64> = OrdMap::new();
    let mut pool_mint: OrdMap<String, f64> = OrdMap::new();
    let mut sect_mint: OrdMap<SectId, f64> = OrdMap::new();
    let mut total = 0.0;

    for (_, place) in db.places.iter() {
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
        let ms_opt = place
            .region_id
            .as_deref()
            .and_then(|r| region_to_msid.get(&r.to_owned()).cloned());
        if let Some(ref ms) = ms_opt {
            let lost = out * cfg.money.stash_mine_share;
            add_f64(&mut stash_mint, ms.clone(), lost);
            total += lost;
            out -= lost;
        }
        let holder_sid = place
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<SectId>().ok())
            .filter(|sid| active_share.get(sid).is_some());
        if let Some(h_sid) = holder_sid {
            let share = active_share.get(&h_sid).copied().unwrap_or(cfg.money.cm0);
            let h_amt = out * share;
            add_f64_sect(&mut sect_income, h_sid, h_amt);
            if let Some(ref ms) = ms_opt {
                add_f64_sect(&mut sect_mint, h_sid, h_amt);
                add_f64(&mut pool_mint, ms.clone(), out - h_amt);
                total += out;
            } else {
                add_f64_sect(&mut sect_mint, h_sid, out);
                total += out;
            }
        } else if let Some(ref ms) = ms_opt {
            let st_amt = out * cfg.money.stash_share;
            add_f64(&mut stash_mint, ms.clone(), st_amt);
            add_f64(&mut pool_mint, ms.clone(), out - st_amt);
            total += out;
        }
    }

    for (ms, &amt) in stash_mint.iter() {
        let _ = db.ledger.mint(
            &Holder::Stash(MarketKey(ms.clone())),
            amt,
            &MoneyCause::Mine,
        );
    }
    for (ms, &amt) in pool_mint.iter() {
        let _ = db
            .ledger
            .mint(&Holder::Pool(MarketKey(ms.clone())), amt, &MoneyCause::Mine);
    }
    for (&sid, &amt) in sect_mint.iter() {
        let _ = db.ledger.mint(&Holder::Sect(sid), amt, &MoneyCause::Mine);
        if let Some(s) = db.sects.get_mut(sid) {
            let inc = sect_income.get(&sid).copied().unwrap_or(0.0);
            s.gross_income = Some(s.gross_income.unwrap_or(0.0) + inc);
        }
    }
    total
}

fn run_stipends(db: &mut WorldDb, cfg: &EconomyConfig) -> OrdMap<String, f64> {
    let cash_share = 1.0 - cfg.money.kind_stipend;
    let stip_max = cfg.money.stipend.len().saturating_sub(1);
    let mut by_sect: OrdMap<String, f64> = OrdMap::new();
    let mut deserted_npcs: Vec<PersonId> = Vec::new();
    let cause = MoneyCause::Moved("stipend".to_owned());

    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    let mut members: Vec<(PersonId, i64, bool)> = Vec::with_capacity(128);
    let mut payouts: Vec<(PersonId, f64)> = Vec::with_capacity(128);
    for sid in sect_ids {
        let active = db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref() == Some("active"));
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
            .pay_out_npcs(&Holder::Sect(sid), &payouts, &cause)
            .unwrap_or(0.0);
        by_sect.insert(sid.to_string(), paid);

        if paid + 1e-6 < due {
            // Insolvent sect triggers desertion of lowest-realm non-cast members.
            let mut lk: Vec<PersonId> = members
                .iter()
                .filter_map(|&(pid, rl, is_cast)| (rl == 0 && !is_cast).then_some(pid))
                .collect();
            lk.sort_by(|a, b| a.cmp_lex(*b));
            let drop_n = gmath::floori(0.10 * (lk.len() as f64)).max(0) as usize;
            deserted_npcs.extend(lk.into_iter().take(drop_n));
        }
    }

    for pid in deserted_npcs {
        let _ = db.set_person_sect(pid, None);
        if let Some(p) = db.people.get_mut(pid) {
            p.sect_rank = None;
            p.extras.insert("deserted".to_owned(), Value::Bool(true));
        }
    }

    db.ledger.set_stipends_by_sect(by_sect.clone());
    by_sect
}

struct MoneyRegionIdx<'a> {
    place_to_reg_idx: &'a [u16],
    reg_idx_to_ms_idx: &'a [u16],
    reg_idx_to_id: &'a [String],
    reg_idx_to_rid: &'a [Option<sim_core::RegionId>],
}

fn run_commons_missions(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_sects: &[(String, String, Vec<String>)],
    living_routes: &[(PersonId, usize, usize, usize)],
) -> (f64, OrdMap<String, f64>, OrdMap<String, f64>) {
    let mid_band = if cfg.money.pool_band.len() >= 2 {
        (cfg.money.pool_band[0] + cfg.money.pool_band[1]) * 0.5
    } else {
        4.0
    }
    .max(1.0);
    let m_base = cfg.money.mission_base;
    let m_max = cfg.money.mission_scale.len().saturating_sub(1);
    let mut takers_by_ms: Vec<Vec<(PersonId, f64)>> = vec![Vec::new(); market_sects.len()];

    for &(pid, rl, _r_idx, ms_idx) in living_routes {
        let rl_idx = rl.min(m_max);
        let pay = m_base * cfg.money.mission_scale[rl_idx];
        takers_by_ms[ms_idx].push((pid, pay));
    }

    let cause = MoneyCause::Moved("commons_mission".to_owned());
    let mut total = 0.0;
    let mut comm_by_sect = OrdMap::new();
    let mut comm_pre_by_sect = OrdMap::new();
    let mut scaled_buf: Vec<(PersonId, f64)> = Vec::with_capacity(256);

    for (ms_idx, (mkey, msid, _)) in market_sects.iter().enumerate() {
        let takers = &takers_by_ms[ms_idx];
        if takers.is_empty() {
            continue;
        }
        let want: f64 = takers.iter().map(|(_, amt)| *amt).sum();
        if want <= 0.0 {
            continue;
        }
        let pool_holder = Holder::Pool(MarketKey(msid.clone()));
        let pool_bal = db.ledger.balance(&pool_holder);
        let pool_start = db
            .markets
            .get(mkey)
            .and_then(|m| m.fields.get(&"pool_start_of_season".to_owned()))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let pool_pre = pool_bal.max(pool_start);
        if pool_pre > 0.0 {
            let pre_est = (pool_pre / mid_band).min(want);
            add_f64(&mut comm_pre_by_sect, msid.clone(), pre_est);
        }
        let budget = (pool_bal / mid_band).max(0.0);
        let factor = (budget / want.max(1e-9)).min(1.0);
        if factor <= 0.0 {
            continue;
        }
        scaled_buf.clear();
        scaled_buf.extend(takers.iter().map(|&(pid, amt)| (pid, amt * factor)));
        let paid = db
            .ledger
            .pay_out_npcs(&pool_holder, &scaled_buf, &cause)
            .unwrap_or(0.0);
        total += paid;
        if paid > 0.0 {
            add_f64(&mut comm_by_sect, msid.clone(), paid);
        }
    }
    (total, comm_by_sect, comm_pre_by_sect)
}

fn run_baskets_and_stones(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_sects: &[(String, String, Vec<String>)],
    idx: &MoneyRegionIdx<'_>,
    living_routes: &[(PersonId, usize, usize, usize)],
) -> (f64, f64) {
    let r_cnt = cfg.demand.basket.len().max(1);
    let paused_regions = s_spend_paused_regions(db);
    let mut paused_by_ridx = vec![false; idx.reg_idx_to_id.len()];
    let mut reg_basket_costs: Vec<Vec<f64>> = Vec::with_capacity(idx.reg_idx_to_id.len());
    for (ri, r_str) in idx.reg_idx_to_id.iter().enumerate() {
        if !paused_regions.is_empty() && paused_regions.get(r_str).is_some() {
            paused_by_ridx[ri] = true;
        }
        let pi = idx.reg_idx_to_rid[ri]
            .and_then(|rid| db.regions.get(rid))
            .and_then(|reg| reg.price_index.as_ref())
            .and_then(Value::as_object);
        let mut costs = Vec::with_capacity(r_cnt);
        for rl in 0..r_cnt {
            let base = cfg.demand.basket[rl];
            let mut sum = 0.0;
            for (k, &w) in cfg.classes.bmix.iter() {
                let p_k = pi
                    .and_then(|m| m.get(k))
                    .and_then(Value::as_f64)
                    .unwrap_or(1.0);
                sum += base * w * p_k;
            }
            costs.push(sum);
        }
        reg_basket_costs.push(costs);
    }

    let n_ms = market_sects.len();
    let mut fill_sum: Vec<Vec<f64>> = vec![vec![0.0; r_cnt]; n_ms];
    let mut fill_cnt: Vec<Vec<usize>> = vec![vec![0usize; r_cnt]; n_ms];
    let mut turn_by_ms: Vec<f64> = vec![0.0; n_ms];
    let pool_holders: Vec<Holder> = market_sects
        .iter()
        .map(|(_, msid, _)| Holder::Pool(MarketKey(msid.clone())))
        .collect();

    let mut total_baskets = 0.0;
    let mut total_stones = 0.0;
    let basket_cause = MoneyCause::Moved("basket".to_owned());

    for &(pid, rl_raw, r_idx, ms_idx) in living_routes {
        let rl = rl_raw.min(r_cnt - 1);
        let cost = reg_basket_costs[r_idx]
            .get(rl)
            .copied()
            .unwrap_or(cfg.demand.basket[rl]);
        let res_floor = cfg.money.reserve_by_realm.get(rl).copied().unwrap_or(0.0);
        let rate_ref = cfg.money.npc_rate_ref.get(rl).copied().unwrap_or(1.0);
        let spt = cfg.money.spt.get(rl).copied().unwrap_or(1.0);
        let cap_lt = cfg.money.absorb_cap * rate_ref * spt;
        let eff_s_spend = if rl >= 2 && paused_by_ridx[r_idx] {
            0.0
        } else {
            cfg.money.s_spend
        };

        let holder = Holder::Npc(pid);
        let purse = db.ledger.balance(&holder);
        let excess = (purse - res_floor).max(0.0);
        let spend = cost.min(excess);
        let paid = spend.min(purse);
        let fill = if cost <= 0.0 {
            1.0
        } else {
            (paid / cost).min(1.0)
        };
        if paid > 0.0
            && let Ok(moved) =
                db.ledger
                    .transfer(&holder, &pool_holders[ms_idx], paid, &basket_cause)
        {
            total_baskets += moved;
            turn_by_ms[ms_idx] += moved;
        }

        let rem = db.ledger.balance(&holder);
        let burned_want = (eff_s_spend * (excess - spend).max(0.0))
            .min(cap_lt)
            .min(rem);
        let burned = if burned_want > 0.0 {
            db.ledger
                .burn(&holder, burned_want, &MoneyCause::Stones)
                .unwrap_or(0.0)
        } else {
            0.0
        };
        total_stones += burned;

        let prov_val = cfg.provision.prov_max * fill;
        let stone_boost = if rate_ref <= 0.0 || spt <= 0.0 {
            0.0
        } else {
            burned / spt / rate_ref
        };
        if let Some(p_mut) = db.people.get_mut(pid) {
            p_mut.prov = Some(prov_val);
            p_mut.stone_boost = Some(stone_boost);
        }
        fill_sum[ms_idx][rl] += fill;
        fill_cnt[ms_idx][rl] += 1;
    }

    for (ms_idx, (mkey, _, _)) in market_sects.iter().enumerate() {
        let fills: Vec<f64> = (0..r_cnt)
            .map(|rl| {
                let n = fill_cnt[ms_idx][rl];
                if n == 0 {
                    1.0
                } else {
                    fill_sum[ms_idx][rl] / (n as f64)
                }
            })
            .collect();
        let turn_m = turn_by_ms[ms_idx];
        if let Some(m) = db.markets.get_mut(mkey) {
            let turn_player = m
                .fields
                .get(&"turnover_player".to_owned())
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            m.fields.insert("fill".to_owned(), json!(fills));
            m.fields
                .insert("turnover".to_owned(), json!(turn_player + turn_m));
            m.fields.insert("turnover_player".to_owned(), json!(0.0));
        }
    }

    (total_baskets, total_stones)
}

fn compute_and_store_pool_reserve_floors(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_sects: &[(String, String, Vec<String>)],
    comm_by_sect: &OrdMap<String, f64>,
    comm_pre_by_sect: &OrdMap<String, f64>,
) -> OrdMap<String, f64> {
    let mult = cfg
        .money
        .pool_reserve_seasons
        .unwrap_or(DEFAULT_POOL_RESERVE_SEASONS)
        .max(0.0);
    let mut out = OrdMap::new();
    for (mkey, msid, _) in market_sects {
        let comm_actual = comm_by_sect.get(msid).copied().unwrap_or(0.0).max(0.0);
        let comm_pre = comm_pre_by_sect.get(msid).copied().unwrap_or(0.0).max(0.0);
        let prev_paid = db
            .markets
            .get(mkey)
            .and_then(|m| m.fields.get(&"last_comm_paid".to_owned()))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        let floor_val = mult * comm_actual.max(comm_pre).max(prev_paid);
        db.ledger
            .set_pool_reserve_floor(MarketKey(msid.clone()), floor_val);
        if let Some(m) = db.markets.get_mut(mkey) {
            m.fields
                .insert("last_comm_paid".to_owned(), json!(comm_actual));
            m.fields
                .insert("pool_reserve_floor".to_owned(), json!(floor_val));
        }
        if floor_val > 0.0 {
            out.insert(msid.clone(), floor_val);
        }
    }
    out
}

/// Stage 4b unified craft workshop fuel (`alchemy -> artifact -> talisman`), strictly using `MoneyCause::BurnCraft`.
pub fn run_workshop_fuel(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    rates: CraftFuelRates,
    market_sects: &[(String, String, Vec<String>)],
    reserve_floors: &OrdMap<String, f64>,
) -> WorkshopFuelReport {
    let wf = &cfg.money.workshop_fuel;
    let alch_rate = rates.alchemy_fuel_frac.max(0.0) * wf.alchemy_mult.max(0.0);
    let art_rate = rates.artifact_base_fuel_rate.max(0.0) * wf.artifact_mult.max(0.0);
    let tal_rate = rates.talisman_ink_frac.max(0.0) * wf.talisman_mult.max(0.0);
    if alch_rate <= 0.0 && art_rate <= 0.0 && tal_rate <= 0.0 {
        return WorkshopFuelReport::default();
    }

    let alch_floor = wf.alchemy_ps_floor.max(1e-6);
    let art_floor = wf.artifact_ps_floor.max(1e-6);
    let tal_floor = wf.talisman_ps_floor.max(1e-6);
    let ps_base = cfg.crafted.ps;

    let mut ordered = market_sects.to_vec();
    ordered.sort_by(|a, b| a.0.cmp(&b.0));

    let mut tot_a = 0.0;
    let mut tot_r = 0.0;
    let mut tot_t = 0.0;

    for (mkey, msid, _) in ordered {
        let Some(crafted) = db
            .markets
            .get(&mkey)
            .and_then(|m| m.fields.get(&"crafted".to_owned()))
            .and_then(Value::as_object)
        else {
            continue;
        };
        let mut cids: Vec<&String> = crafted.keys().collect();
        cids.sort();
        let (mut d_a, mut d_r, mut d_t) = (0.0, 0.0, 0.0);
        for cid in cids {
            let Some(cd) = crafted.get(cid).and_then(Value::as_object) else {
                continue;
            };
            let out_v = cd
                .get("out")
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .max(0.0);
            if out_v <= 0.0 {
                continue;
            }
            let ps_at = cd.get("ps_at").and_then(Value::as_f64).unwrap_or(ps_base);
            let kind = cd
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or_else(|| kind_of_class(cid));
            match kind {
                "pill" if alch_rate > 0.0 => d_a += alch_rate * (out_v / ps_at.max(alch_floor)),
                "artifact" if art_rate > 0.0 => d_r += art_rate * (out_v / ps_at.max(art_floor)),
                "talisman" if tal_rate > 0.0 => d_t += tal_rate * (out_v / ps_at.max(tal_floor)),
                _ => {}
            }
        }
        if d_a <= 0.0 && d_r <= 0.0 && d_t <= 0.0 {
            continue;
        }
        let pool_holder = Holder::Pool(MarketKey(msid.clone()));
        let floor = reserve_floors.get(&msid).copied().unwrap_or(0.0).max(0.0);

        // Locked order: alchemy -> artifact -> talisman.
        for (want, acc) in [(d_a, &mut tot_a), (d_r, &mut tot_r), (d_t, &mut tot_t)] {
            if want <= 0.0 {
                continue;
            }
            let spendable = (db.ledger.balance(&pool_holder).max(0.0) - floor).max(0.0);
            let clamped = want.min(spendable);
            if clamped > 0.0
                && let Ok(burned) = db
                    .ledger
                    .burn(&pool_holder, clamped, &MoneyCause::BurnCraft)
            {
                *acc += burned;
            }
        }
    }

    WorkshopFuelReport {
        alchemy: tot_a,
        artifact: tot_r,
        talisman: tot_t,
        total: tot_a + tot_r + tot_t,
    }
}

fn add_f64(map: &mut OrdMap<String, f64>, key: String, delta: f64) {
    let prev = map.get(&key).copied().unwrap_or(0.0);
    map.insert(key, prev + delta);
}

fn add_f64_sect(map: &mut OrdMap<SectId, f64>, key: SectId, delta: f64) {
    let prev = map.get(&key).copied().unwrap_or(0.0);
    map.insert(key, prev + delta);
}
