//! Sect works: F2 free levels, best-value building investment, and upkeep (`MoneyLedger`).
//!
//! Mirrors `src/gameplay/sects/sect_works.gd`.

use serde_json::{Value, json};
use sim_core::{IdKey, OrdMap, ProvinceId, SectId, SimError, SimResult, gmath};
use sim_data::GameData;
use sim_state::{Holder, MoneyCause, WorldDb};

use super::works_eval::{
    SectWorksKnobs, WorkCandidate, collect_work_candidates, matches_pinned_work, place_work_order,
};
use crate::bilingual::{BilingualEvent, log_bilingual};
use crate::economy::economy_config;
use crate::provinces::buildings::{
    building_config, building_upkeep_for_sites, province_site_values, provinces_by_payer,
};
use crate::provinces::great_projects::paying_sect;
use crate::provinces::great_projects_sim::project_upkeep;
use crate::sects::economy::{
    SECT_TRACKS, SectEconomyConfig, effective_level, ensure_seeded, invested_of, level_cost,
    level_field_of, level_of, set_entry,
};

fn d3_group_priority(group: &str) -> u8 {
    match group {
        "production" => 0,
        "logistics" => 1,
        "society" => 2,
        "cultivation" => 3,
        _ => 4,
    }
}

fn goods_and_cash_shares() -> (f64, f64) {
    let gf = economy_config().demand.goods_frac.clamp(0.0, 0.99);
    (gf, (1.0 - gf).max(0.01))
}

/// Result of a sect works action or seasonal build pass.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SectWorkResult {
    pub spent: f64,
    pub track: String,
    pub new_level: i32,
}

/// Alias matching cross-lane contract `IC-M2-09`.
pub type WorkBuildOutcome = SectWorkResult;

/// Seasonal context for [`build_best_with_gd`].
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct WorkBuildCtx {
    pub year: i32,
    pub season: u32,
    pub member_count: usize,
}

/// F2: highest layer-2 work level built without surcharge (`ceil(T_holdings / 2)`).
#[must_use]
pub fn work_max(cfg: &SectEconomyConfig, db: &WorldDb, sect_id: SectId) -> i32 {
    free_level(cfg, db, sect_id, "holdings")
}

/// F2: free level of `track` (`ceil(effective_level / 2)` for great sects; integer level for minor).
#[must_use]
pub fn free_level(cfg: &SectEconomyConfig, db: &WorldDb, sect_id: SectId, track: &str) -> i32 {
    let Some(sect) = db.sects.get(sect_id) else {
        return 0;
    };
    let t = if sect.kind.as_deref() == Some("great") {
        effective_level(cfg, db, sect_id, track)
    } else {
        f64::from(level_field_of(sect, track))
    };
    (t * 0.5 - 1e-9).ceil().max(0.0) as i32
}

/// Builds up to `builds_per_season` best-value province works from `gd`/`map_works.json` knobs
/// (`RC6-03-P0-04`, `IC-M2-09`), booking `"building"` + `left` & `kind_due`, charging `repair_frac`
/// on ruins, honoring `pinned_work_key`, `save_seasons_max` (`8`), and `save_payback_max` (`80`),
/// and investing remaining cash on valid Formula F1 `SECT_TRACKS` without bogus `"auto"` writes.
pub fn build_best_with_gd(
    cfg: &SectEconomyConfig,
    gd: Option<&GameData>,
    db: &mut WorldDb,
    sect_id: SectId,
    track: &str,
    budget: f64,
    ctx: WorkBuildCtx,
) -> SimResult<WorkBuildOutcome> {
    let WorkBuildCtx {
        year,
        season,
        member_count,
    } = ctx;
    let Some((saved, prev_spent, cur_lv, pinned_key, sect_name)) = db.sects.get(sect_id).map(|s| {
        if s.status.as_deref() != Some("active") {
            return (f64::NAN, 0.0, 0, String::new(), String::new());
        }
        (
            s.works_saving
                .as_ref()
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .max(0.0),
            s.works_spent
                .as_ref()
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
                .max(0.0),
            if SECT_TRACKS.contains(&track) {
                level_field_of(s, track)
            } else {
                0
            },
            s.extras
                .get("pinned_work_key")
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim()
                .to_owned(),
            s.name.clone(),
        )
    }) else {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    };
    if saved.is_nan() {
        return Err(SimError::Invariant {
            reason: format!("sect {sect_id} is not active"),
        });
    }
    let (gf, cs) = goods_and_cash_shares();
    let avail = db.ledger.balance(&Holder::Sect(sect_id)).max(0.0);
    let raw_budget = budget.max(0.0);
    let eff_budget = (raw_budget + saved).min(avail);
    if eff_budget <= 0.0 {
        return Ok(SectWorkResult {
            spent: 0.0,
            track: track.to_owned(),
            new_level: cur_lv,
        });
    }

    let knobs = SectWorksKnobs::resolve(gd);
    let is_specific_bld = knobs.kinds.contains_key(track);
    let try_buildings = track == "auto" || track == "holdings" || is_specific_bld;
    let mut cash_spent_buildings = 0.0;
    let mut goods_due_buildings = 0.0;
    let mut last_built_kind = String::new();
    let mut last_built_lv = cur_lv;
    let mut saved_this_season = false;

    if try_buildings
        && let Some(provs) = provinces_by_payer(db).get(&sect_id).cloned()
        && !provs.is_empty()
    {
        let only_kind = is_specific_bld.then_some(track);
        let all_cands =
            collect_work_candidates(cfg, &knobs, db, sect_id, &provs, only_kind, member_count);
        let ordered: Vec<WorkCandidate> = if !pinned_key.is_empty() {
            let mut pin_c: Vec<WorkCandidate> = Vec::new();
            let mut oth_c: Vec<WorkCandidate> = Vec::new();
            for c in all_cands {
                if matches_pinned_work(&c, &pinned_key) {
                    pin_c.push(c);
                } else {
                    oth_c.push(c);
                }
            }
            if let Some(top_pin) = pin_c.first() {
                let pin_cash = (top_pin.cost * cs).max(1e-6);
                if pin_cash > eff_budget && pin_cash <= raw_budget * knobs.save_seasons_max.max(1.0)
                {
                    let add_save = raw_budget.min((pin_cash - saved).max(0.0)).min(avail);
                    let next_saved = (saved + add_save).min(avail).min(pin_cash);
                    if let Some(s) = db.sects.get_mut(sect_id) {
                        s.works_saving = Some(Value::from(next_saved));
                    }
                    saved_this_season = true;
                }
            } else if let Some(best_fb) = oth_c.first() {
                let best_cash = (best_fb.cost * cs).max(1e-6);
                let payback = best_fb.cost / best_fb.value.max(1e-9);
                if best_cash > eff_budget
                    && best_cash <= raw_budget * knobs.save_seasons_max
                    && payback <= knobs.save_payback_max
                {
                    let add_save = raw_budget.min((best_cash - saved).max(0.0)).min(avail);
                    let next_saved = (saved + add_save).min(avail).min(best_cash);
                    if let Some(s) = db.sects.get_mut(sect_id) {
                        s.works_saving = Some(Value::from(next_saved));
                    }
                    saved_this_season = true;
                }
            }
            pin_c.extend(oth_c);
            pin_c
        } else {
            if let Some(best) = all_cands.first() {
                let best_cash = (best.cost * cs).max(1e-6);
                let payback = best.cost / best.value.max(1e-9);
                if best_cash > eff_budget
                    && best_cash <= raw_budget * knobs.save_seasons_max
                    && payback <= knobs.save_payback_max
                {
                    let add_save = raw_budget.min((best_cash - saved).max(0.0)).min(avail);
                    let next_saved = (saved + add_save).min(avail).min(best_cash);
                    if let Some(s) = db.sects.get_mut(sect_id) {
                        s.works_saving = Some(Value::from(next_saved));
                    }
                    saved_this_season = true;
                }
            }
            all_cands
        };

        if saved_this_season {
            // `IC-W15-M2-08` (`RC15-3B-P2-04`): signal building-saving reservation unambiguously
            // even when `works_saving` has already reached `avail`.
            return Ok(SectWorkResult {
                spent: 0.0,
                track: "saving".to_owned(),
                new_level: ordered
                    .first()
                    .map_or(cur_lv, |c| (c.level - 1).max(0) as i32),
            });
        }

        let mut built_count = 0_usize;
        let mut built_keys: OrdMap<(ProvinceId, String), bool> = OrdMap::new();
        for cand in &ordered {
            if built_count >= knobs.builds_per_season {
                break;
            }
            if built_keys.contains_key(&(cand.province_id, cand.kind.clone())) {
                continue;
            }
            let cash_need = (cand.cost * cs).max(1e-6);
            let cur_avail = db.ledger.balance(&Holder::Sect(sect_id)).max(0.0);
            if cash_spent_buildings + cash_need > eff_budget + 1e-9 || cur_avail + 1e-9 < cash_need
            {
                continue;
            }
            let burned = db
                .ledger
                .burn(&Holder::Sect(sect_id), cash_need, &MoneyCause::Works)?;
            if burned + 1e-9 < cash_need {
                break;
            }
            place_work_order(db, cand);
            built_keys.insert((cand.province_id, cand.kind.clone()), true);
            cash_spent_buildings += burned;
            goods_due_buildings += cand.cost * gf;
            built_count += 1;
            last_built_kind = cand.kind.clone();
            last_built_lv = cand.level as i32;
            if knobs.log_builds && year > 0 {
                let prov_name = db
                    .provinces
                    .get(cand.province_id)
                    .map_or_else(|| cand.province_str.clone(), |p| p.name.clone());
                let _ = log_bilingual(
                    db,
                    BilingualEvent {
                        year: i64::from(year),
                        season: i64::from(season),
                        event_type: "sect_works".to_owned(),
                        en: format!(
                            "{sect_name} ordered {} level {} in {prov_name}.",
                            cand.kind, cand.level
                        ),
                        vi: format!(
                            "{sect_name} xây {} cấp {} tại {prov_name}.",
                            cand.name_vi, cand.level
                        ),
                        people: vec![sect_id.to_string()],
                        ..BilingualEvent::default()
                    },
                );
            }
        }
    }

    if cash_spent_buildings > 0.0 {
        let used_saved = saved.min(cash_spent_buildings);
        let next_saved = (saved - used_saved).max(0.0);
        if let Some(s) = db.sects.get_mut(sect_id) {
            s.works_saving = Some(Value::from(next_saved));
            s.works_spent = Some(Value::from(prev_spent + cash_spent_buildings));
            s.kind_due = Some(s.kind_due.unwrap_or(0.0) + goods_due_buildings);
        }
        return Ok(SectWorkResult {
            spent: (cash_spent_buildings - used_saved).max(0.0),
            track: last_built_kind,
            new_level: last_built_lv,
        });
    }

    // Formula F1 track investment fallback ONLY for canonical `SECT_TRACKS` (never bogus `"auto"`).
    // Do NOT divert track fallback into building `works_saving` (`RC15-3B-P2-04`): unspent
    // budget flows directly into incremental `credit_track` up to the next step cost.
    if !SECT_TRACKS.contains(&track) {
        return Ok(SectWorkResult {
            spent: 0.0,
            track: track.to_owned(),
            new_level: cur_lv,
        });
    }
    let next_lv = cur_lv + 1;
    let total_step_val = level_cost(cfg, track, next_lv);
    let step_cash = total_step_val * cs;
    let cur_avail = db.ledger.balance(&Holder::Sect(sect_id)).max(0.0);
    let spend = step_cash.min(raw_budget).min(cur_avail);
    if spend <= 0.0 {
        return Ok(SectWorkResult {
            spent: 0.0,
            track: track.to_owned(),
            new_level: cur_lv,
        });
    }
    let burned = db
        .ledger
        .burn(&Holder::Sect(sect_id), spend, &MoneyCause::Works)?;
    let goods_share = if gf > 0.0 { burned * gf / cs } else { 0.0 };
    let new_level = credit_track(cfg, db, sect_id, track, burned + goods_share);
    if let Some(s) = db.sects.get_mut(sect_id) {
        s.works_spent = Some(Value::from(prev_spent + burned));
        s.kind_due = Some(s.kind_due.unwrap_or(0.0) + goods_share);
    }
    Ok(SectWorkResult {
        spent: burned,
        track: track.to_owned(),
        new_level,
    })
}

/// Backward-compatible 5-arg [`build_best`] delegating to [`build_best_with_gd`] with `gd = None`.
pub fn build_best(
    cfg: &SectEconomyConfig,
    db: &mut WorldDb,
    sect_id: SectId,
    track: &str,
    budget: f64,
) -> SimResult<SectWorkResult> {
    let sid_s = sect_id.to_string();
    let member_count = db
        .people
        .iter()
        .filter(|(_, p)| p.alive && !p.is_beast && p.sect_id.as_deref() == Some(sid_s.as_str()))
        .count();
    build_best_with_gd(
        cfg,
        None,
        db,
        sect_id,
        track,
        budget,
        WorkBuildCtx {
            year: 0,
            season: 0,
            member_count,
        },
    )
}

/// Adds `value` (stones and goods already paid for) to `invested[track]` and `spend[track]`,
/// returning the exact level reached from cumulative investment.
pub fn credit_track(
    cfg: &SectEconomyConfig,
    db: &mut WorldDb,
    sect_id: SectId,
    track: &str,
    value: f64,
) -> i32 {
    if !SECT_TRACKS.contains(&track) {
        return 0;
    }
    let Some(sect) = db.sects.get_mut(sect_id) else {
        return 0;
    };
    ensure_seeded(cfg, sect);
    let add = value.max(0.0);
    let next_inv = invested_of(sect, track) + add;
    let prev_spend = sect
        .spend
        .as_ref()
        .and_then(|m| m.get(track))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let level = gmath::floori(level_of(cfg, track, next_inv) + 1e-9) as i32;
    set_entry(&mut sect.invested, track, Value::from(next_inv));
    set_entry(&mut sect.levels, track, Value::from(level));
    set_entry(&mut sect.spend, track, Value::from(prev_spend + add));
    level
}

#[derive(Debug, Clone)]
enum BuildingLocator {
    ObjectKey(String),
    ArrayIdx(usize),
}

struct UpkeepBillRow {
    prio: u8,
    kind: String,
    pid: ProvinceId,
    sort_key: String,
    loc: BuildingLocator,
    upkeep: f64,
}

fn apply_building_upkeep_result(
    db: &mut WorldDb,
    pid: ProvinceId,
    loc: &BuildingLocator,
    paid: bool,
    ruin_seasons: i64,
) {
    let Some(prov) = db.provinces.get_mut(pid) else {
        return;
    };
    let obj_opt = match (loc, prov.buildings.as_mut()) {
        (BuildingLocator::ObjectKey(k), Some(Value::Object(m))) => {
            m.get_mut(k).and_then(Value::as_object_mut)
        }
        (BuildingLocator::ArrayIdx(idx), Some(Value::Array(arr))) => {
            arr.get_mut(*idx).and_then(Value::as_object_mut)
        }
        _ => None,
    };
    let Some(b) = obj_opt else {
        return;
    };
    if paid {
        b.insert("unpaid".to_owned(), Value::from(0));
        b.insert("ruined".to_owned(), Value::Bool(false));
        b.insert("state".to_owned(), Value::String("active".to_owned()));
    } else {
        let next_unp = b.get("unpaid").and_then(Value::as_i64).unwrap_or(0) + 1;
        b.insert("unpaid".to_owned(), Value::from(next_unp));
        if next_unp >= ruin_seasons {
            b.insert("ruined".to_owned(), Value::Bool(true));
            b.insert("state".to_owned(), Value::String("ruined".to_owned()));
        } else {
            b.insert("state".to_owned(), Value::String("unpaid".to_owned()));
        }
    }
}

/// Applies seasonal works upkeep (`RC6-03-P1-19`, `IC-W14-M2-02`):
/// 1. Live province buildings (priorities 0..3) settled via pro-rata ratio `pb_paid / pb_cash`
///    matching `sect_works.gd:960-1040` + `province_buildings.gd:1098-1120`.
/// 2. Priority-4 Upkept Great Projects (ascending `continent_id`, all-or-nothing per monument,
///    `MoneyCause::BurnGreatProject`, `pending_upkeep = 1 / -1`).
pub fn upkeep_works(_cfg: &SectEconomyConfig, db: &mut WorldDb) -> SimResult<f64> {
    let (goods_frac, _) = goods_and_cash_shares();
    upkeep_works_with_goods_frac(db, goods_frac)
}

/// Applies seasonal works upkeep using an explicit `goods_frac` (`IC-W14-M2-02`).
pub fn upkeep_works_with_goods_frac(db: &mut WorldDb, raw_goods_frac: f64) -> SimResult<f64> {
    let bcfg = building_config();
    let ruin_seasons = bcfg.ruin_seasons.max(1);
    let goods_frac = raw_goods_frac.clamp(0.0, 0.99);
    let cs = (1.0 - goods_frac).max(0.01);
    let by_payer = provinces_by_payer(db);
    let mut gp_by_sect: OrdMap<SectId, Vec<(i64, String, f64)>> = OrdMap::new();
    for (k, rec) in db.great_projects.iter() {
        let due = project_upkeep(rec);
        if due <= 0.0 {
            continue;
        }
        if let Some(sid) = paying_sect(db, rec) {
            if let Some(list) = gp_by_sect.get_mut(&sid) {
                list.push((rec.continent_id, k.clone(), due));
            } else {
                gp_by_sect.insert(sid, vec![(rec.continent_id, k.clone(), due)]);
            }
        }
    }
    for (_, list) in gp_by_sect.iter_mut() {
        list.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp(&b.1)));
    }
    let active_sects: Vec<SectId> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .map(|(sid, _)| sid)
        .collect();

    let mut total = 0.0;
    for sid in active_sects {
        let mut rows: Vec<UpkeepBillRow> = Vec::new();
        if let Some(provs) = by_payer.get(&sid) {
            for &pid in provs {
                let Some(prov) = db.provinces.get(pid) else {
                    continue;
                };
                let site_vals = province_site_values(db, prov);
                match prov.buildings.as_ref() {
                    Some(Value::Object(map)) => {
                        for (map_key, bval) in map {
                            let st = bval.get("state").and_then(Value::as_str).unwrap_or("");
                            if matches!(st, "cancelled" | "ruined" | "building")
                                || bval.get("ruined").and_then(Value::as_bool).unwrap_or(false)
                            {
                                continue;
                            }
                            let bkind = bval
                                .get("kind")
                                .and_then(Value::as_str)
                                .filter(|s| !s.is_empty())
                                .unwrap_or(map_key.as_str())
                                .to_owned();
                            let Some(def) = bcfg.kinds.get(&bkind) else {
                                continue;
                            };
                            if !def.live {
                                continue;
                            }
                            let lv = bval.get("level").and_then(Value::as_i64).unwrap_or(0);
                            let up = building_upkeep_for_sites(&bkind, lv, &site_vals);
                            if up > 0.0 {
                                rows.push(UpkeepBillRow {
                                    prio: d3_group_priority(&def.group),
                                    kind: bkind,
                                    pid,
                                    sort_key: map_key.clone(),
                                    loc: BuildingLocator::ObjectKey(map_key.clone()),
                                    upkeep: up,
                                });
                            }
                        }
                    }
                    Some(Value::Array(arr)) => {
                        for (idx, bval) in arr.iter().enumerate() {
                            let st = bval.get("state").and_then(Value::as_str).unwrap_or("");
                            if matches!(st, "cancelled" | "ruined" | "building")
                                || bval.get("ruined").and_then(Value::as_bool).unwrap_or(false)
                            {
                                continue;
                            }
                            let bkind = bval
                                .get("kind")
                                .and_then(Value::as_str)
                                .unwrap_or("")
                                .to_owned();
                            let Some(def) = bcfg.kinds.get(&bkind) else {
                                continue;
                            };
                            if !def.live {
                                continue;
                            }
                            let lv = bval.get("level").and_then(Value::as_i64).unwrap_or(0);
                            let up = building_upkeep_for_sites(&bkind, lv, &site_vals);
                            if up > 0.0 {
                                let sort_key = bval
                                    .get("id")
                                    .and_then(Value::as_str)
                                    .map_or_else(|| format!("#{idx:04}"), str::to_owned);
                                rows.push(UpkeepBillRow {
                                    prio: d3_group_priority(&def.group),
                                    kind: bkind,
                                    pid,
                                    sort_key,
                                    loc: BuildingLocator::ArrayIdx(idx),
                                    upkeep: up,
                                });
                            }
                        }
                    }
                    _ => {}
                }
            }
        }
        rows.sort_by(|a, b| {
            a.prio
                .cmp(&b.prio)
                .then_with(|| a.kind.cmp(&b.kind))
                .then_with(|| a.pid.get().cmp(&b.pid.get()))
                .then_with(|| a.sort_key.cmp(&b.sort_key))
        });

        let pb_due: f64 = rows.iter().map(|r| r.upkeep).sum();
        let gp_rows = gp_by_sect.get(&sid).cloned().unwrap_or_default();
        let gp_due: f64 = gp_rows.iter().map(|(_, _, d)| *d).sum();
        let total_due = pb_due + gp_due;
        if let Some(s) = db.sects.get_mut(sid) {
            s.works_due = Some(Value::from(total_due));
        }
        if total_due <= 0.0 {
            continue;
        }
        let holder = Holder::Sect(sid);
        let pb_cash = pb_due * cs;
        let pb_avail = db.ledger.balance(&holder).max(0.0);
        let pb_pay = pb_cash.min(pb_avail).max(0.0);
        let pb_paid = if pb_pay > 0.0 {
            db.ledger.burn(&holder, pb_pay, &MoneyCause::WorksUpkeep)?
        } else {
            0.0
        };
        let pb_full = pb_due <= 0.0 || pb_paid + 1e-6 >= pb_cash;
        if pb_due > 0.0 {
            let frac = (pb_paid / pb_cash.max(1e-9)).clamp(0.0, 1.0);
            let mut left = frac * pb_due + 1e-6;
            for row in &rows {
                if left >= row.upkeep {
                    left -= row.upkeep;
                    apply_building_upkeep_result(db, row.pid, &row.loc, true, ruin_seasons);
                } else {
                    left = 0.0;
                    apply_building_upkeep_result(db, row.pid, &row.loc, false, ruin_seasons);
                }
            }
        }

        let mut gp_paid = 0.0;
        let mut gp_kind_due = 0.0;
        for (_, gp_key, gp_bill) in &gp_rows {
            let gp_cash_i = gmath::floor(*gp_bill * cs + 0.5);
            let gp_goods_i = (*gp_bill - gp_cash_i).max(0.0);
            gp_kind_due += gp_goods_i;
            let rem_avail = db.ledger.balance(&holder).max(0.0);
            if pb_full && rem_avail + 1e-9 >= gp_cash_i {
                let b = if gp_cash_i > 0.0 {
                    db.ledger
                        .burn(&holder, gp_cash_i, &MoneyCause::BurnGreatProject)?
                } else {
                    0.0
                };
                gp_paid += b;
                if let Some(rec) = db.great_projects.get_mut(gp_key) {
                    rec.pending_upkeep = Some(json!(1));
                }
            } else if let Some(rec) = db.great_projects.get_mut(gp_key) {
                rec.pending_upkeep = Some(json!(-1));
            }
        }
        total += pb_paid + gp_paid;
        if let Some(s) = db.sects.get_mut(sid) {
            let prev_cash = s.cash_costs.as_ref().and_then(Value::as_f64).unwrap_or(0.0);
            s.cash_costs = Some(Value::from(prev_cash + pb_paid + gp_paid));
            s.kind_due = Some(s.kind_due.unwrap_or(0.0) + pb_due * goods_frac + gp_kind_due);
        }
    }
    Ok(total)
}

/// Direct player/NPC work action delegating to [`build_best`].
pub fn apply_work_action(
    cfg: &SectEconomyConfig,
    db: &mut WorldDb,
    sect_id: SectId,
    track: &str,
    amount: f64,
) -> SimResult<SectWorkResult> {
    build_best(cfg, db, sect_id, track, amount)
}
