//! Sect works: F2 free levels, best-value building investment, and upkeep (`MoneyLedger`).
//!
//! Mirrors `src/gameplay/sects/sect_works.gd`.

use serde_json::{Map, Value};
use sim_core::{SectId, SimError, SimResult, gmath};
use sim_state::{Holder, MoneyCause, WorldDb};

use crate::sects::economy::{SectEconomyConfig, effective_level, invested_of};

/// Result of a sect works action or seasonal build pass.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SectWorkResult {
    pub spent: f64,
    pub track: String,
    pub new_level: i32,
}

/// F2: highest layer-2 work level built without surcharge (`ceil(T_holdings / 2)`).
#[must_use]
pub fn work_max(cfg: &SectEconomyConfig, db: &WorldDb, sect_id: SectId) -> i32 {
    free_level(cfg, db, sect_id, "holdings")
}

/// F2: free level of `track` (`ceil(effective_level / 2)`).
#[must_use]
pub fn free_level(cfg: &SectEconomyConfig, db: &WorldDb, sect_id: SectId, track: &str) -> i32 {
    let t = effective_level(cfg, db, sect_id, track);
    (t * 0.5 - 1e-9).ceil().max(0.0) as i32
}

/// Invests up to `budget` stones from `sect_id`'s treasury into `track`, updating `invested`/`levels`.
pub fn build_best(
    cfg: &SectEconomyConfig,
    db: &mut WorldDb,
    sect_id: SectId,
    track: &str,
    budget: f64,
) -> SimResult<SectWorkResult> {
    if db.sects.get(sect_id).is_none() {
        return Err(SimError::NotFound {
            kind: "sect",
            id: sect_id.to_string(),
        });
    }
    let avail = db.ledger.balance(&Holder::Sect(sect_id));
    let spend = budget.max(0.0).min(avail);
    if spend <= 0.0 {
        return Ok(SectWorkResult {
            spent: 0.0,
            track: track.to_owned(),
            new_level: 0,
        });
    }
    let burned = db
        .ledger
        .burn(&Holder::Sect(sect_id), spend, &MoneyCause::Works)?;
    let mut new_lv = 0i32;
    if let Some(sect) = db.sects.get_mut(sect_id) {
        let cur = invested_of(sect, track);
        let next_inv = cur + burned;
        let mut inv_map = match sect.invested.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        inv_map.insert(track.to_owned(), Value::from(next_inv));
        sect.invested = Some(Value::Object(inv_map));

        let c0 = match track {
            "holdings" => cfg.c0[0],
            "institutions" => cfg.c0[1],
            "military" => cfg.c0[2],
            "trade" => cfg.c0[3],
            _ => cfg.c0[0],
        };
        let lv = (gmath::log((1.0 + (cfg.growth_g - 1.0) * next_inv / c0.max(1e-9)).max(1e-9))
            / gmath::log(cfg.growth_g.max(1.000_001)))
        .floor()
        .max(0.0) as i32;
        new_lv = lv;
        let mut lv_map = match sect.levels.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        lv_map.insert(track.to_owned(), Value::from(lv));
        sect.levels = Some(Value::Object(lv_map));
    }
    Ok(SectWorkResult {
        spent: burned,
        track: track.to_owned(),
        new_level: new_lv,
    })
}

/// Applies seasonal works upkeep burns across all active sects via `MoneyLedger`.
pub fn upkeep_works(cfg: &SectEconomyConfig, db: &mut WorldDb) -> SimResult<f64> {
    let targets: Vec<(SectId, f64)> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .map(|(sid, s)| {
            let due = s
                .works_due
                .as_ref()
                .and_then(Value::as_f64)
                .unwrap_or_else(|| invested_of(s, "holdings") * cfg.upkeep_rate * 0.25);
            (sid, due)
        })
        .collect();
    let mut total = 0.0;
    for (sid, due) in targets {
        if due <= 0.0 {
            continue;
        }
        let pay = due.min(db.ledger.balance(&Holder::Sect(sid)));
        if pay > 0.0 {
            total += db
                .ledger
                .burn(&Holder::Sect(sid), pay, &MoneyCause::WorksUpkeep)?;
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
