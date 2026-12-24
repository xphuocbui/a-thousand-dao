//! Great Projects helpers used by `WorldMoney` (Stage 6 allocation), `MapChange`, `CaveAbode`, and Lane 3C.
//!
//! Mirrors `src/gameplay/world/great_projects.gd` and `assets/data/great_projects.json`.

use std::sync::OnceLock;

use serde::Deserialize;
use sim_core::{PersonId, PlaceId, SectId, SimError, SimResult, gmath};
use sim_data::GreatProjectRecord;
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

/// Standing state constant for an intact great project.
pub const STANDING_INTACT: &str = "intact";
/// Standing state constant for a damaged great project.
pub const STANDING_DAMAGED: &str = "damaged";

/// Subset of `assets/data/great_projects.json` constants.
#[derive(Debug, Clone, Deserialize)]
pub struct GreatProjectConfig {
    pub constants: GreatProjectConstants,
}

#[derive(Debug, Clone, Deserialize)]
pub struct GreatProjectConstants {
    #[serde(default = "default_scar_c")]
    pub scar_c: f64,
    #[serde(default = "default_base_max_grade")]
    pub base_max_grade: i64,
    #[serde(default = "default_sect_alloc_cap")]
    pub sect_alloc_cap_frac: f64,
}

const fn default_scar_c() -> f64 {
    0.40
}

const fn default_base_max_grade() -> i64 {
    3
}

const fn default_sect_alloc_cap() -> f64 {
    0.50
}

/// Returns cached `great_projects.json` constants parsed via `include_str!`.
#[must_use]
pub fn great_project_config() -> &'static GreatProjectConfig {
    static CFG: OnceLock<GreatProjectConfig> = OnceLock::new();
    CFG.get_or_init(|| {
        let raw = include_str!("../../../../../assets/data/great_projects.json");
        serde_json::from_str(raw).unwrap_or(GreatProjectConfig {
            constants: GreatProjectConstants {
                scar_c: 0.40,
                base_max_grade: 3,
                sect_alloc_cap_frac: 0.50,
            },
        })
    })
}

/// Reduction curve `H_red(E, c) = 1 / (1 + c * E)` for battle-scar density loss mitigation.
#[must_use]
pub fn h_red(effective_energy: f64, scar_c: f64) -> f64 {
    1.0 / (1.0 + scar_c.max(0.0) * effective_energy.max(0.0))
}

/// Effective stage accounting for damage (`stage - damaged_stage`, floored at `0`).
#[must_use]
pub fn effective_stage(rec: &GreatProjectRecord) -> i64 {
    (rec.stage - rec.damaged_stage).max(0)
}

/// Battle-scar density multiplier at `place_id` (applies `tinh_that` reduction).
#[must_use]
pub fn scar_mult(db: &WorldDb, place_id: &str, scar_c: f64) -> f64 {
    let Some(rec) = db.great_projects.get(&place_id.to_owned()) else {
        return 1.0;
    };
    if rec.kind != "tinh_that" {
        return 1.0;
    }
    let s_eff = effective_stage(rec);
    if s_eff <= 0 {
        return 1.0;
    }
    let r_eff = if rec.standing_state == STANDING_INTACT && s_eff >= 2 {
        rec.refinement.max(0)
    } else {
        0
    };
    h_red((s_eff as f64) + gmath::ln(1.0 + (r_eff as f64)), scar_c)
}

/// Effective residence max grade at `place_id`, honoring `tinh_that` Sanctuary lift (`+1`/`+2`, capped at `5`).
#[must_use]
pub fn effective_max_grade(db: &WorldDb, place_id: &str) -> i64 {
    let base = great_project_config().constants.base_max_grade;
    let place_base = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.kind.as_deref())
        .map_or(base, |k| match k {
            "great_seat" | "city" => 5,
            "minor_seat" | "town" | "market" | "sect_hall" => 4,
            _ => base,
        });
    let Some(rec) = db.great_projects.get(&place_id.to_owned()) else {
        return place_base.clamp(1, 5);
    };
    if rec.kind != "tinh_that" {
        return place_base.clamp(1, 5);
    }
    let lift = match effective_stage(rec) {
        s if s >= 3 => 2,
        s if s >= 1 => 1,
        _ => 0,
    };
    (place_base + lift).clamp(1, 5)
}

/// Output of Stage-6 sect great-project allocation planning.
#[derive(Debug, Default, Clone, Copy, PartialEq)]
pub struct ProjectAllocPlan {
    /// Total investment track diverted to great projects (`npc_alloc`).
    pub npc_alloc: f64,
    /// Cash share burned under `MoneyCause::BurnGreatProject`.
    pub gp_cash: f64,
}

/// Plans Stage-6 great-project allocation for `sect_id`, bounded by `track_budget` and `cash_burned`.
#[must_use]
pub fn plan_sect_allocation(
    db: &WorldDb,
    sect_id: SectId,
    track_budget: f64,
    cash_burned: f64,
    goods_frac: f64,
) -> ProjectAllocPlan {
    if track_budget <= 0.0 || cash_burned <= 0.0 || db.great_projects.is_empty() {
        return ProjectAllocPlan::default();
    }
    let sid_s = sect_id.to_string();
    let cap_frac = great_project_config().constants.sect_alloc_cap_frac;
    let mut need = 0.0;
    for (_, rec) in db.great_projects.iter() {
        if rec.founder_sect_id.as_deref() == Some(sid_s.as_str())
            && rec.work_phase != "completed"
            && rec.target_cost > 0.0
        {
            need += (rec.target_cost - rec.pool_lt).max(0.0);
        }
    }
    if need <= 0.0 {
        return ProjectAllocPlan::default();
    }
    let npc_alloc = need.min(track_budget * cap_frac);
    let gp_cash = (npc_alloc * (1.0 - goods_frac)).min(cash_burned).max(0.0);
    ProjectAllocPlan { npc_alloc, gp_cash }
}

/// Updates project founder/standing state when a place or region changes holder.
pub fn on_holder_changed(
    db: &mut WorldDb,
    target_id: &str,
    _old_holder: &str,
    new_holder: &str,
    is_conquest: bool,
) {
    let keys: Vec<String> = db.great_projects.keys().cloned().collect();
    for key in keys {
        if let Some(rec) = db.great_projects.get_mut(&key)
            && (rec.place_id == target_id || rec.id == target_id)
        {
            rec.founder_sect_id = if new_holder.is_empty() {
                None
            } else {
                Some(new_holder.to_owned())
            };
            if is_conquest && rec.stage > 0 {
                rec.damaged_stage = (rec.damaged_stage + 1).min(rec.stage);
                if rec.damaged_stage > 0 {
                    rec.standing_state = STANDING_DAMAGED.to_owned();
                }
            }
        }
    }
}

/// Player or sect contribution toward a great project (burns via `MoneyLedger` and credits `pool_lt`).
pub fn contribute_project(
    db: &mut WorldDb,
    project_id: &str,
    contributor: PersonId,
    amount: f64,
) -> SimResult<f64> {
    if !amount.is_finite() || amount <= 0.0 {
        return Ok(0.0);
    }
    if db.great_projects.get(&project_id.to_owned()).is_none() {
        return Err(SimError::NotFound {
            kind: "great_project",
            id: project_id.to_owned(),
        });
    }
    let holder = if db.ledger.player_id() == Some(contributor) {
        Holder::Player
    } else {
        Holder::Npc(contributor)
    };
    let burned = db
        .ledger
        .burn(&holder, amount, &MoneyCause::BurnGreatProject)?;
    if let Some(rec) = db.great_projects.get_mut(&project_id.to_owned()) {
        rec.pool_lt += burned;
        if rec.target_cost > 0.0 && rec.pool_lt >= rec.target_cost && rec.work_phase != "completed"
        {
            rec.stage += 1;
            rec.pool_lt -= rec.target_cost;
            rec.standing_state = STANDING_INTACT.to_owned();
        }
    }
    Ok(burned)
}
