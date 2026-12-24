//! Great Projects helpers used by `WorldMoney` (Stage 6 allocation), `MapChange`, `CaveAbode`, and Lane 3C.
//!
//! Mirrors `src/gameplay/world/great_projects.gd` and `assets/data/great_projects.json`.

use std::sync::OnceLock;

use serde::Deserialize;
use sim_core::{PersonId, PlaceId, SectId, SimError, SimResult, gmath};
use sim_data::{DataVal, GameData, GreatProjectKindDef, GreatProjectRecord};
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
    #[serde(default = "default_g_stage")]
    pub g_stage: f64,
}

const fn default_scar_c() -> f64 {
    0.40
}

const fn default_base_max_grade() -> i64 {
    3
}

const fn default_sect_alloc_cap() -> f64 {
    0.25
}

const fn default_g_stage() -> f64 {
    2.2
}

static GP_CFG_CACHE: OnceLock<GreatProjectConfig> = OnceLock::new();
static GP_KIND_CACHE: OnceLock<sim_core::OrdMap<String, (i64, f64, f64)>> = OnceLock::new();

fn default_great_project_config() -> GreatProjectConfig {
    GreatProjectConfig {
        constants: GreatProjectConstants {
            scar_c: 0.40,
            base_max_grade: 3,
            sect_alloc_cap_frac: default_sect_alloc_cap(),
            g_stage: default_g_stage(),
        },
    }
}

/// Parses [`GreatProjectConfig`] directly from loaded [`GameData`].
#[must_use]
pub fn great_project_config_from_gd(gd: &GameData) -> GreatProjectConfig {
    let scar_c = gd
        .great_projects
        .constants
        .get("scar_c")
        .and_then(DataVal::as_f64)
        .unwrap_or_else(default_scar_c);
    let base_max_grade = gd
        .great_projects
        .constants
        .get("base_max_grade")
        .and_then(DataVal::as_i64)
        .unwrap_or_else(default_base_max_grade);
    let sect_alloc_cap_frac = gd
        .great_projects
        .constants
        .get("gp_invest_share")
        .or_else(|| gd.great_projects.constants.get("sect_alloc_cap_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or_else(default_sect_alloc_cap);
    let g_stage = gd
        .great_projects
        .constants
        .get("g_stage")
        .and_then(DataVal::as_f64)
        .unwrap_or_else(default_g_stage);
    GreatProjectConfig {
        constants: GreatProjectConstants {
            scar_c,
            base_max_grade,
            sect_alloc_cap_frac,
            g_stage,
        },
    }
}

/// Seeds cached [`GreatProjectConfig`] and per-kind stage specs from loaded [`GameData`].
pub fn init_great_project_config_from_gd(gd: &GameData) {
    if !gd.great_projects.constants.is_empty() {
        let _ = GP_CFG_CACHE.set(great_project_config_from_gd(gd));
    }
    if !gd.great_projects.kinds.is_empty() {
        let mut kc = sim_core::OrdMap::new();
        for (_, k, def) in gd.great_projects.kinds.iter() {
            let max_s = (def.stages.len() as i64).max(1);
            let c0 = def
                .fields
                .get("c0")
                .and_then(DataVal::as_f64)
                .unwrap_or(15_000.0);
            let g_s = def
                .fields
                .get("g_stage")
                .and_then(DataVal::as_f64)
                .unwrap_or(default_g_stage());
            kc.insert(k.to_owned(), (max_s, c0, g_s));
        }
        let _ = GP_KIND_CACHE.set(kc);
    }
}

fn cached_kind_spec(kind: &str) -> (i64, f64, f64) {
    GP_KIND_CACHE
        .get()
        .and_then(|m| m.get(&kind.to_owned()).copied())
        .unwrap_or((5, 15_000.0, great_project_config().constants.g_stage))
}

/// Returns cached [`GreatProjectConfig`] seeded via [`init_great_project_config_from_gd`].
#[must_use]
pub fn great_project_config() -> &'static GreatProjectConfig {
    static FALLBACK: OnceLock<GreatProjectConfig> = OnceLock::new();
    GP_CFG_CACHE
        .get()
        .unwrap_or_else(|| FALLBACK.get_or_init(default_great_project_config))
}

/// Looks up a full great-project kind definition (including 2-5 stage specs and perk payload).
#[must_use]
pub fn project_kind_def<'a>(gd: &'a GameData, kind: &str) -> Option<&'a GreatProjectKindDef> {
    gd.great_projects.kinds.get_by_key(kind)
}

/// Returns the maximum stage count authored for `kind` (`2..=5`, default `5`).
#[must_use]
pub fn max_stages_for_kind(gd: &GameData, kind: &str) -> i64 {
    project_kind_def(gd, kind)
        .map(|def| def.stages.len() as i64)
        .filter(|&n| n > 0)
        .unwrap_or(5)
}

/// Computes the LT cost to advance `kind` to `next_stage` (`c0 * g_stage^(next_stage - 1)`).
#[must_use]
pub fn stage_upgrade_cost(gd: &GameData, kind: &str, next_stage: i64) -> f64 {
    let Some(def) = project_kind_def(gd, kind) else {
        return 15_000.0 * gmath::pow(2.2, (next_stage.max(1) - 1) as f64);
    };
    let c0 = def
        .fields
        .get("c0")
        .and_then(DataVal::as_f64)
        .unwrap_or(15_000.0);
    let g_stage = def
        .fields
        .get("g_stage")
        .and_then(DataVal::as_f64)
        .or_else(|| {
            gd.great_projects
                .constants
                .get("g_stage")
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(2.2);
    gmath::round(c0 * gmath::pow(g_stage, (next_stage.max(1) - 1) as f64))
}

/// Evaluates a named `per_stage` multiplier or perk bonus for `rec` from `gd.great_projects`.
#[must_use]
pub fn project_per_stage_bonus(gd: &GameData, rec: &GreatProjectRecord, stat: &str) -> f64 {
    let eff_s = effective_stage(rec);
    if eff_s <= 0 {
        return 0.0;
    }
    let Some(def) = project_kind_def(gd, &rec.kind) else {
        return 0.0;
    };
    def.fields
        .get("per_stage")
        .and_then(|ps| ps.get(stat))
        .and_then(DataVal::as_f64)
        .map_or(0.0, |per| per * (eff_s as f64))
}

/// Returns the authored perk payload value for `field` when `rec` has reached `>= 2` effective stages.
#[must_use]
pub fn project_perk_value(gd: &GameData, rec: &GreatProjectRecord, field: &str) -> Option<f64> {
    if effective_stage(rec) < 2 {
        return None;
    }
    project_kind_def(gd, &rec.kind)?
        .perk
        .get(field)
        .and_then(DataVal::as_f64)
}

/// Returns the authored stage description text (`stages[stage-1].what`) for `kind`.
#[must_use]
pub fn stage_description(gd: &GameData, kind: &str, stage: i64) -> Option<String> {
    let def = project_kind_def(gd, kind)?;
    let idx = stage.max(1) as usize - 1;
    def.stages
        .get(idx)?
        .get("what")
        .and_then(DataVal::as_str)
        .map(str::to_owned)
}

/// Seeds all authored `gd.great_projects.starting_projects` into `db.great_projects`.
pub fn init_starting_projects(
    gd: &GameData,
    db: &mut WorldDb,
    place_by_continent_id: &sim_core::OrdMap<u32, String>,
    sect_by_key: &sim_core::OrdMap<String, sim_core::SectId>,
) -> usize {
    let mut inserted = 0usize;
    for sp in &gd.great_projects.starting_projects {
        let Some(place_id) = place_by_continent_id.get(&sp.continent_id) else {
            continue;
        };
        let founder_sect_id = sect_by_key
            .get(&sp.founder_sect_key)
            .map(|sid| sid.to_string());
        let stage = i64::from(sp.stage.max(1));
        let max_s = max_stages_for_kind(gd, &sp.kind);
        let next_cost = if stage < max_s {
            stage_upgrade_cost(gd, &sp.kind, stage + 1)
        } else {
            0.0
        };
        let mut extras = sim_core::OrdMap::new();
        if !sp.custom_name_en.is_empty() {
            extras.insert(
                "custom_name_en".to_owned(),
                serde_json::Value::String(sp.custom_name_en.clone()),
            );
        }
        if !sp.custom_name_vi.is_empty() {
            extras.insert(
                "custom_name_vi".to_owned(),
                serde_json::Value::String(sp.custom_name_vi.clone()),
            );
        }
        if !sp.lore_en.is_empty() {
            extras.insert(
                "lore_en".to_owned(),
                serde_json::Value::String(sp.lore_en.clone()),
            );
        }
        if !sp.lore_vi.is_empty() {
            extras.insert(
                "lore_vi".to_owned(),
                serde_json::Value::String(sp.lore_vi.clone()),
            );
        }
        if let Some(def) = project_kind_def(gd, &sp.kind) {
            if let Some(fee) = def.fields.get("fee_base").and_then(DataVal::as_f64) {
                extras.insert("use_fee".to_owned(), serde_json::json!(fee.round() as i64));
            }
            if let Some(perk_id) = def.perk.get("id").and_then(DataVal::as_str) {
                extras.insert(
                    "perk_id".to_owned(),
                    serde_json::Value::String(perk_id.to_owned()),
                );
            }
        }
        let rec = GreatProjectRecord {
            id: place_id.clone(),
            place_id: place_id.clone(),
            continent_id: i64::from(sp.continent_id),
            kind: sp.kind.clone(),
            stage,
            damaged_stage: 0,
            refinement: 0,
            standing_state: STANDING_INTACT.to_owned(),
            work_phase: if stage >= max_s {
                "completed".to_owned()
            } else {
                "idle".to_owned()
            },
            founder_sect_id,
            target_cost: next_cost,
            pool_lt: 0.0,
            extras,
            ..GreatProjectRecord::default()
        };
        db.great_projects.insert(place_id.clone(), rec);
        inserted += 1;
    }
    inserted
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

/// Credits Stage-6 sect allocation into the founder sect's non-completed project(s)' `pool_lt`,
/// advancing stage / recomputing `target_cost` / setting `work_phase = "completed"` / clearing `damaged_stage`.
pub fn credit_sect_allocation(db: &mut WorldDb, sect_id: SectId, amount: f64) {
    if !amount.is_finite() || amount <= 0.0 || db.great_projects.is_empty() {
        return;
    }
    let sid_s = sect_id.to_string();
    let mut keys: Vec<String> = db
        .great_projects
        .iter()
        .filter(|(_, rec)| {
            rec.founder_sect_id.as_deref() == Some(sid_s.as_str())
                && rec.work_phase != "completed"
                && rec.target_cost > 0.0
        })
        .map(|(k, _)| k.clone())
        .collect();
    keys.sort();
    let mut rem = amount;
    for key in keys {
        if rem <= 1e-6 {
            break;
        }
        if let Some(rec) = db.great_projects.get_mut(&key) {
            let need = (rec.target_cost - rec.pool_lt).max(0.0);
            let put = rem.min(need.max(rem));
            rec.pool_lt += put;
            rem -= put;
            advance_project_stages(rec);
        }
    }
}

fn advance_project_stages(rec: &mut GreatProjectRecord) {
    let (max_s, c0, g_s) = cached_kind_spec(&rec.kind);
    while rec.work_phase != "completed"
        && rec.target_cost > 0.0
        && rec.pool_lt + 1e-9 >= rec.target_cost
    {
        if rec.stage >= max_s {
            rec.target_cost = 0.0;
            rec.work_phase = "completed".to_owned();
            rec.damaged_stage = 0;
            rec.standing_state = STANDING_INTACT.to_owned();
            break;
        }
        rec.pool_lt = (rec.pool_lt - rec.target_cost).max(0.0);
        rec.stage += 1;
        rec.damaged_stage = 0;
        rec.standing_state = STANDING_INTACT.to_owned();
        if rec.stage >= max_s {
            rec.target_cost = 0.0;
            rec.work_phase = "completed".to_owned();
            break;
        }
        rec.target_cost = gmath::round(c0 * gmath::pow(g_s, rec.stage as f64));
        rec.work_phase = "building".to_owned();
    }
}

/// Updates project work order/conquest state when a place or region changes holder,
/// strictly **preserving `founder_sect_id`**.
pub fn on_holder_changed(
    db: &mut WorldDb,
    target_id: &str,
    _old_holder: &str,
    _new_holder: &str,
    is_conquest: bool,
) {
    let keys: Vec<String> = db.great_projects.keys().cloned().collect();
    for key in keys {
        if let Some(rec) = db.great_projects.get_mut(&key)
            && (rec.place_id == target_id || rec.id == target_id)
        {
            if rec.work_phase != "completed" && rec.work_phase != "idle" {
                let pledged = rec
                    .extras
                    .get("player_pledged_stage")
                    .and_then(serde_json::Value::as_i64)
                    .unwrap_or(0);
                if pledged == 0 {
                    rec.work_phase = "idle".to_owned();
                }
            }
            if is_conquest && rec.stage > 0 {
                rec.damaged_stage = (rec.damaged_stage + 1).min(rec.stage);
                if rec.damaged_stage > 0 {
                    rec.standing_state = STANDING_DAMAGED.to_owned();
                }
            }
        }
    }
}

/// Inserts a new great project at `rec.place_id`, refusing to overwrite any existing project.
pub fn try_insert_project(db: &mut WorldDb, rec: GreatProjectRecord) -> SimResult<()> {
    let key = if rec.place_id.is_empty() {
        rec.id.clone()
    } else {
        rec.place_id.clone()
    };
    if db.great_projects.contains_key(&key) {
        return Err(SimError::Invariant {
            reason: format!("great project already exists at {key}"),
        });
    }
    db.great_projects.insert(key, rec);
    Ok(())
}

/// Player or sect contribution toward a great project (burns via `MoneyLedger` and credits `pool_lt`).
/// Guards against exceeding `max_stages_for_kind` and updates `target_cost` / `completed` / `damaged_stage`.
pub fn contribute_project(
    db: &mut WorldDb,
    project_id: &str,
    contributor: PersonId,
    amount: f64,
) -> SimResult<f64> {
    if !amount.is_finite() || amount <= 0.0 {
        return Ok(0.0);
    }
    let Some(rec_ref) = db.great_projects.get(&project_id.to_owned()) else {
        return Err(SimError::NotFound {
            kind: "great_project",
            id: project_id.to_owned(),
        });
    };
    let (max_s, _, _) = cached_kind_spec(&rec_ref.kind);
    if rec_ref.work_phase == "completed" || rec_ref.stage >= max_s {
        return Err(SimError::Invariant {
            reason: format!("great project {project_id} is already completed"),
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
        advance_project_stages(rec);
    }
    Ok(burned)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn gp_allocation_stage_cap_founder_preservation_and_no_overwrite() {
        let mut db = WorldDb::new();
        let s1 = SectId::from_u32(1).unwrap_or_else(|| unreachable!());
        let p1 = PersonId::from_u32(1).unwrap_or_else(|| unreachable!());
        db.ledger.seed_balance(&Holder::Npc(p1), 200_000.0);
        let rec = GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            kind: "tu_linh_dai_tran".to_owned(),
            stage: 4,
            damaged_stage: 1,
            standing_state: STANDING_DAMAGED.to_owned(),
            work_phase: "building".to_owned(),
            founder_sect_id: Some(s1.to_string()),
            target_cost: 1000.0,
            pool_lt: 0.0,
            ..GreatProjectRecord::default()
        };
        assert!(try_insert_project(&mut db, rec.clone()).is_ok());
        assert!(try_insert_project(&mut db, rec).is_err());

        // Holder change must preserve founder_sect_id.
        on_holder_changed(&mut db, "l1", "s1", "s2", true);
        assert_eq!(
            db.great_projects
                .get("l1")
                .and_then(|r| r.founder_sect_id.as_deref()),
            Some("s1")
        );

        // crediting sect allocation must advance stage 4 -> 5, clear damage, and mark completed.
        credit_sect_allocation(&mut db, s1, 1000.0);
        let after = db.great_projects.get("l1");
        assert_eq!(after.map(|r| r.stage), Some(5));
        assert_eq!(after.map(|r| r.work_phase.as_str()), Some("completed"));
        assert_eq!(after.map(|r| r.damaged_stage), Some(0));
        assert!(contribute_project(&mut db, "l1", p1, 500.0).is_err());
    }
}
