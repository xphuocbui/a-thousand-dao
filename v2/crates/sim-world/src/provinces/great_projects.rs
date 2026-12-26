//! Great Projects helpers used by `WorldMoney` (Stage 6 allocation), `MapChange`, `CaveAbode`, and Lane 3C.
//!
//! Mirrors `src/gameplay/world/great_projects.gd` and `assets/data/great_projects.json`.

#[path = "great_projects_ops.rs"]
mod ops;

pub use self::ops::{
    ProvinceFlowMaps, contribute_project, on_holder_changed, pay_player_own_ground_upkeep,
    province_flow_maps, try_insert_project, upkeep_player_ground,
};
pub(crate) use self::ops::{bill_single_non_sect_gp, log_project_event};
pub use super::great_projects_plan::{
    ProjectAllocPlan, check_gp_access, compute_gp_use_fee, credit_sect_allocation, funding_need,
    is_gp_complete_active, paying_sect, plan_sect_allocation, province_shock_mult,
};
pub(crate) use super::great_projects_plan::{add_funds, rec_owner_player_id};

use std::sync::OnceLock;

use serde::Deserialize;
use sim_core::{OrdMap, PlaceId, gmath};
use sim_data::{DataVal, GameData, GreatProjectKindDef, GreatProjectRecord};
use sim_state::{WorldDb, parse_prefixed_id};

/// Standing state constant for an intact great project.
pub const STANDING_INTACT: &str = "intact";
/// Standing state constant for a damaged great project.
pub const STANDING_DAMAGED: &str = "damaged";
/// Standing state while the seasonal upkeep is not paid.
pub const STANDING_UNPAID: &str = "unpaid";
/// Standing state of a foundation with no finished stage.
pub const STANDING_UNBUILT: &str = "unbuilt";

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
    /// Refinement cost growth past the last stage.
    #[serde(default = "default_g_refine")]
    pub g_refine: f64,
    /// Cost multiplier per stage above the holder's free level.
    #[serde(default = "default_surcharge")]
    pub track_surcharge: f64,
    /// Seasonal upkeep as a share of the stones already built in.
    #[serde(default = "default_u_gp")]
    pub u_gp: f64,
    /// Unpaid seasons before a stage is lost.
    #[serde(default = "default_ruin_seasons")]
    pub ruin_seasons: i64,
    /// Repair cost as a share of the damaged stage's cost.
    #[serde(default = "default_repair_frac")]
    pub repair_frac: f64,
    /// Treasury over reserve a sect needs before it opens a new order.
    #[serde(default = "default_start_mult")]
    pub start_treasury_mult: f64,
    /// Longest refinement a sect opens, in seasons of its budget.
    #[serde(default = "default_refine_seasons")]
    pub refine_max_seasons: f64,
    /// Longest foundation a sect opens, in seasons of its budget.
    #[serde(default = "default_found_seasons")]
    pub found_max_seasons: f64,
    /// Free level on land nobody holds.
    #[serde(default = "default_wild_free_level")]
    pub wild_free_level: i64,
    /// Offset added to player abode grade for own-ground monument free level (`abode_grade + 2`).
    #[serde(default = "default_abode_free_level_offset")]
    pub abode_free_level_offset: i64,
    /// Formula F5 realm fee scales `[1, 5, 30, 150, 750]`.
    #[serde(default = "default_realm_fee_scale")]
    pub realm_fee_scale: Vec<f64>,
    /// Formula F5 openness fee multipliers `[0.0, 2.0, 1.5, 1.2, 1.0]`.
    #[serde(default = "default_openness_fee_mult")]
    pub openness_fee_mult: Vec<f64>,
    /// Formula F5 friendly standing discount threshold (`40`).
    #[serde(default = "default_friendly_standing")]
    pub friendly_standing: f64,
    /// Formula F5 honored free-access standing threshold (`75`).
    #[serde(default = "default_honored_standing")]
    pub honored_standing: f64,
    /// Formula F5 hostile access-refusal standing threshold (`-30`).
    #[serde(default = "default_hostile_threshold")]
    pub hostile_threshold: f64,
    /// Formula F5 friendly standing fee multiplier (`0.5`).
    #[serde(default = "default_standing_discount_friendly")]
    pub standing_discount_friendly: f64,
    /// Formula F5 linear standing fee slope below friendly (`0.002`).
    #[serde(default = "default_standing_slope")]
    pub standing_slope: f64,
    /// Base setback probabilities per cause (`beast_tide`, `conquest`, `war_raid`).
    #[serde(default = "default_p_base")]
    pub p_base: sim_core::OrdMap<String, f64>,
    /// Warding-wall setback dampening slope.
    #[serde(default = "default_wall_setback_k")]
    pub wall_setback_k: f64,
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

const fn default_g_refine() -> f64 {
    2.5
}

const fn default_surcharge() -> f64 {
    2.0
}

const fn default_u_gp() -> f64 {
    0.005
}

const fn default_ruin_seasons() -> i64 {
    4
}

const fn default_repair_frac() -> f64 {
    0.5
}

const fn default_start_mult() -> f64 {
    1.25
}

const fn default_refine_seasons() -> f64 {
    40.0
}

const fn default_found_seasons() -> f64 {
    24.0
}

const fn default_wild_free_level() -> i64 {
    3
}

const fn default_abode_free_level_offset() -> i64 {
    2
}

fn default_realm_fee_scale() -> Vec<f64> {
    vec![1.0, 5.0, 30.0, 150.0, 750.0]
}

fn default_openness_fee_mult() -> Vec<f64> {
    vec![0.0, 2.0, 1.5, 1.2, 1.0]
}

const fn default_friendly_standing() -> f64 {
    40.0
}

const fn default_honored_standing() -> f64 {
    75.0
}

const fn default_hostile_threshold() -> f64 {
    -30.0
}

const fn default_standing_discount_friendly() -> f64 {
    0.5
}

const fn default_standing_slope() -> f64 {
    0.002
}

fn default_p_base() -> sim_core::OrdMap<String, f64> {
    let mut m = sim_core::OrdMap::new();
    m.insert("beast_tide".to_owned(), 0.25);
    m.insert("conquest".to_owned(), 0.40);
    m.insert("war_raid".to_owned(), 0.08);
    m
}

const fn default_wall_setback_k() -> f64 {
    0.20
}

/// Per-kind numbers the season step needs without [`GameData`].
#[derive(Debug, Clone)]
pub(crate) struct KindSpec {
    pub max_stages: i64,
    pub c0: f64,
    pub g_stage: f64,
    pub seas0: i64,
    pub upkept: bool,
    pub fee_base: f64,
    pub name_en: String,
    pub name_vi: String,
    pub eligibility: Option<DataVal>,
    pub per_stage: OrdMap<String, f64>,
    pub perk: Option<DataVal>,
}

static GP_CFG_CACHE: OnceLock<GreatProjectConfig> = OnceLock::new();
static GP_KIND_CACHE: OnceLock<sim_core::OrdMap<String, KindSpec>> = OnceLock::new();
static MAX_GRADE_CACHE: OnceLock<sim_core::OrdMap<String, i64>> = OnceLock::new();

fn default_great_project_config() -> GreatProjectConfig {
    GreatProjectConfig {
        constants: GreatProjectConstants {
            scar_c: 0.40,
            base_max_grade: 3,
            sect_alloc_cap_frac: default_sect_alloc_cap(),
            g_stage: default_g_stage(),
            g_refine: default_g_refine(),
            track_surcharge: default_surcharge(),
            u_gp: default_u_gp(),
            ruin_seasons: default_ruin_seasons(),
            repair_frac: default_repair_frac(),
            start_treasury_mult: default_start_mult(),
            refine_max_seasons: default_refine_seasons(),
            found_max_seasons: default_found_seasons(),
            wild_free_level: default_wild_free_level(),
            abode_free_level_offset: default_abode_free_level_offset(),
            realm_fee_scale: default_realm_fee_scale(),
            openness_fee_mult: default_openness_fee_mult(),
            friendly_standing: default_friendly_standing(),
            honored_standing: default_honored_standing(),
            hostile_threshold: default_hostile_threshold(),
            standing_discount_friendly: default_standing_discount_friendly(),
            standing_slope: default_standing_slope(),
            p_base: default_p_base(),
            wall_setback_k: default_wall_setback_k(),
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
    let num = |key: &str, fallback: f64| {
        gd.great_projects
            .constants
            .get(key)
            .and_then(DataVal::as_f64)
            .unwrap_or(fallback)
    };
    let mut p_base = default_p_base();
    if let Some(DataVal::Map(pb)) = gd.great_projects.constants.get("p_base") {
        for (k, v) in pb.iter() {
            if let Some(f) = v.as_f64() {
                p_base.insert(k.clone(), f);
            }
        }
    }
    let num_list = |key: &str, fallback: Vec<f64>| {
        if let Some(DataVal::List(items)) = gd.great_projects.constants.get(key) {
            let parsed: Vec<f64> = items.iter().filter_map(DataVal::as_f64).collect();
            if !parsed.is_empty() {
                return parsed;
            }
        }
        fallback
    };
    GreatProjectConfig {
        constants: GreatProjectConstants {
            scar_c,
            base_max_grade,
            sect_alloc_cap_frac,
            g_stage,
            g_refine: num("g_refine", default_g_refine()),
            track_surcharge: num("track_surcharge", default_surcharge()),
            u_gp: num("u_gp", default_u_gp()),
            ruin_seasons: num("ruin_seasons", default_ruin_seasons() as f64) as i64,
            repair_frac: num("repair_frac", default_repair_frac()),
            start_treasury_mult: num("gp_start_treasury_mult", default_start_mult()),
            refine_max_seasons: num("gp_npc_refine_max_seasons", default_refine_seasons()),
            found_max_seasons: num("gp_npc_found_max_seasons", default_found_seasons()),
            wild_free_level: num("wild_free_level", default_wild_free_level() as f64) as i64,
            abode_free_level_offset: num(
                "abode_free_level_offset",
                default_abode_free_level_offset() as f64,
            ) as i64,
            realm_fee_scale: num_list("realm_fee_scale", default_realm_fee_scale()),
            openness_fee_mult: num_list("openness_fee_mult", default_openness_fee_mult()),
            friendly_standing: num("friendly_standing", default_friendly_standing()),
            honored_standing: num("honored_standing", default_honored_standing()),
            hostile_threshold: num("hostile_threshold", default_hostile_threshold()),
            standing_discount_friendly: num(
                "standing_discount_friendly",
                default_standing_discount_friendly(),
            ),
            standing_slope: num("standing_slope", default_standing_slope()),
            p_base,
            wall_setback_k: num("wall_setback_k", default_wall_setback_k()),
        },
    }
}

/// Seeds cached [`GreatProjectConfig`], settlement `max_grade` table, and per-kind stage specs
/// from loaded [`GameData`].
pub fn init_great_project_config_from_gd(gd: &GameData) {
    if !gd.great_projects.constants.is_empty() {
        let _ = GP_CFG_CACHE.set(great_project_config_from_gd(gd));
    }
    if let Some(DataVal::Map(mg)) = gd.map_works.config.get("max_grade") {
        let mut map = sim_core::OrdMap::new();
        for (k, v) in mg.iter() {
            if let Some(g) = v.as_i64() {
                map.insert(k.clone(), g);
            }
        }
        if !map.is_empty() {
            let _ = MAX_GRADE_CACHE.set(map);
        }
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
            let text = |key: &str| {
                def.fields
                    .get(key)
                    .and_then(DataVal::as_str)
                    .unwrap_or(k)
                    .to_owned()
            };
            let mut per_stage = sim_core::OrdMap::new();
            if let Some(DataVal::Map(ps)) = def.fields.get("per_stage") {
                for (pk, pv) in ps.iter() {
                    if let Some(f) = pv.as_f64() {
                        per_stage.insert(pk.clone(), f);
                    }
                }
            }
            let perk = match &def.perk {
                DataVal::Map(m) if !m.is_empty() => Some(def.perk.clone()),
                _ => None,
            };
            kc.insert(
                k.to_owned(),
                KindSpec {
                    max_stages: max_s,
                    c0,
                    g_stage: g_s,
                    seas0: def
                        .fields
                        .get("seas0")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(2),
                    upkept: def
                        .fields
                        .get("upkept")
                        .and_then(DataVal::as_bool)
                        .unwrap_or(false),
                    fee_base: def
                        .fields
                        .get("fee_base")
                        .and_then(DataVal::as_f64)
                        .unwrap_or(0.0),
                    name_en: text("name_en"),
                    name_vi: text("name_vi"),
                    eligibility: def.fields.get("eligibility").cloned(),
                    per_stage,
                    perk,
                },
            );
        }
        let _ = GP_KIND_CACHE.set(kc);
    }
}

pub(crate) fn cached_kind_spec_ref(kind: &str) -> Option<&'static KindSpec> {
    GP_KIND_CACHE.get().and_then(|m| m.get(kind))
}

pub(crate) fn default_kind_stages_upkept_fee(kind: &str) -> (i64, bool, f64) {
    match kind {
        "tu_linh_dai_tran" => (5, true, 15.0),
        "linh_mach_cu" => (3, false, 0.0),
        "linh_dien" => (3, false, 15.0),
        "thien_the" => (4, false, 0.0),
        "thuong_hoi_quan" => (4, true, 20.0),
        "hai_de" => (4, false, 0.0),
        "ho_thanh_dai_tran" => (4, true, 0.0),
        "tang_kinh_cac" => (3, false, 25.0),
        "dan_lo" => (3, true, 20.0),
        "tinh_that" => (2, false, 30.0),
        _ => (5, false, 0.0),
    }
}

pub(crate) fn cached_kind_spec(kind: &str) -> KindSpec {
    cached_kind_spec_ref(kind).cloned().unwrap_or_else(|| {
        let (max_stages, upkept, fee_base) = default_kind_stages_upkept_fee(kind);
        KindSpec {
            max_stages,
            c0: 15_000.0,
            g_stage: great_project_config().constants.g_stage,
            seas0: 2,
            upkept,
            fee_base,
            name_en: kind.to_owned(),
            name_vi: kind.to_owned(),
            eligibility: None,
            per_stage: sim_core::OrdMap::new(),
            perk: None,
        }
    })
}

/// Kinds loaded from `great_projects.json`, in authored order.
pub(crate) fn cached_kinds() -> Vec<(String, KindSpec)> {
    GP_KIND_CACHE.get().map_or_else(Vec::new, |m| {
        m.iter().map(|(k, v)| (k.clone(), v.clone())).collect()
    })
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
        let province_id = parse_prefixed_id::<PlaceId>("l", place_id)
            .and_then(|pl| db.places.get(pl))
            .and_then(|p| p.province_id.clone())
            .unwrap_or_default();
        let rec = GreatProjectRecord {
            id: place_id.clone(),
            place_id: place_id.clone(),
            province_id,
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

/// Effective stage matching v1 `great_projects_catalog.gd:1068-1075`:
/// `0` when unbuilt/unpaid/`stage <= 0`, `stage - 1` when damaged, else `stage`.
#[must_use]
pub fn effective_stage(rec: &GreatProjectRecord) -> i64 {
    if rec.standing_state == STANDING_UNBUILT
        || rec.standing_state == STANDING_UNPAID
        || rec.stage <= 0
    {
        0
    } else if rec.standing_state == STANDING_DAMAGED {
        (rec.stage - 1).max(0)
    } else {
        rec.stage
    }
}

/// Battle-scar density multiplier at `place_id` (applies `tinh_that` reduction).
#[must_use]
pub fn scar_mult(db: &WorldDb, place_id: &str, scar_c: f64) -> f64 {
    let Some(rec) = db.great_projects.get(place_id) else {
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

/// Effective residence max grade at `place_id`, honoring `map_works.json:max_grade` and
/// `tinh_that` Sanctuary lift (`+1`/`+2`, capped at `5`).
#[must_use]
pub fn effective_max_grade(db: &WorldDb, place_id: &str) -> i64 {
    let base = great_project_config().constants.base_max_grade;
    let place_base = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.kind.as_deref())
        .map_or(base, |k| {
            if let Some(&g) = MAX_GRADE_CACHE.get().and_then(|m| m.get(k)) {
                return g;
            }
            match k {
                "village" => 2,
                "town" | "sect_hall" => 3,
                "market" | "city" => 4,
                "great_seat" | "minor_seat" => 5,
                _ => base,
            }
        });
    let Some(rec) = db.great_projects.get(place_id) else {
        return place_base.clamp(1, 5);
    };
    if rec.kind != "tinh_that" {
        return place_base.clamp(1, 5);
    }
    let lift = match effective_stage(rec) {
        s if s >= 2 => 2,
        s if s >= 1 => 1,
        _ => 0,
    };
    (place_base + lift).clamp(1, 5)
}

#[cfg(test)]
#[path = "great_projects_tests.rs"]
mod tests;
