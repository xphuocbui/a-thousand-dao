//! Pure spirit herb (`linh thao`) Formula B aging/value rules and plot planners.

use sim_core::{Breakdown, OrdMap, gmath};
use sim_data::{DataVal, GameData};

use super::{ConsumedItem, CraftPlan, OutputItemSpec};

/// Herb Formula B curve parameters matching `items_herbs.json`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct HerbEquivParams {
    /// Post-maturity linear slope `s` (`0.1`).
    pub s: f64,
    /// Exponential knee in mature-year multiples `x_k` (`3.0`).
    pub x_k: f64,
    /// Doubling interval in mature-year multiples `d` (`0.45`).
    pub d: f64,
    /// Optional absolute year knee `K_y`.
    pub k_y: f64,
    /// Optional absolute doubling years `D_y`.
    pub d_y: f64,
}

impl Default for HerbEquivParams {
    fn default() -> Self {
        Self {
            s: 0.1,
            x_k: 3.0,
            d: 0.45,
            k_y: 30.0,
            d_y: 10.0,
        }
    }
}

/// Pure herb catalog definition.
#[derive(Debug, Clone, PartialEq)]
pub struct HerbDef {
    /// Herb template ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Associated elements (length `<= 1` means basic herb).
    pub elements: Vec<String>,
    /// Rarity tier (`1..=5`).
    pub rarity: i64,
    /// Base value at maturity (`E = 1.0`).
    pub base_value: f64,
    /// Years required to reach maturity.
    pub mature_years: f64,
    /// Seed purchase price in linh thach.
    pub seed_price: i64,
}

/// Returns `true` when `herb` is one of the five single-element basic herbs.
#[must_use]
pub fn is_basic_herb(herb: &HerbDef) -> bool {
    herb.elements.len() <= 1
}

/// Item Database Formula B equivalent factor `E(age)`.
///
/// Mirrors `item_factory.gd:333-344`:
/// - `x <= 1.0`: `x`
/// - `x <= xk`: `1 + s * (x - 1)`
/// - `x > xk`: `(1 + s * (xk - 1)) * 2^((x - xk) / d)`
#[must_use]
pub fn equivalents_at(herb: &HerbDef, age: f64, params: HerbEquivParams) -> f64 {
    if age.is_nan() || age <= 0.0 {
        return 0.0;
    }
    let fin_nonneg = |v: f64| if v.is_finite() { v.max(0.0) } else { 0.0 };
    let mature = if herb.mature_years.is_finite() {
        herb.mature_years.max(1e-6)
    } else {
        1.0
    };
    let s = fin_nonneg(params.s);
    let xk = fin_nonneg(params.x_k)
        .max(fin_nonneg(params.k_y / mature))
        .max(1.0);
    let d = fin_nonneg(params.d)
        .max(fin_nonneg(params.d_y / mature))
        .max(1e-6);
    let x = age / mature;
    let out = if x <= 1.0 {
        x
    } else if x <= xk {
        1.0 + s * (x - 1.0)
    } else {
        let exp = ((x - xk) / d).min(1000.0);
        (1.0 + s * (xk - 1.0)) * gmath::pow(2.0, exp)
    };
    if out.is_finite() {
        gmath::norm_zero(out.max(0.0))
    } else if out.is_infinite() && out.is_sign_positive() {
        f64::MAX
    } else {
        0.0
    }
}

/// Item Database Formula B herb value at `age`: `base_value * E(age)`.
#[must_use]
pub fn value_at(herb: &HerbDef, age: f64, params: HerbEquivParams) -> f64 {
    let base = if herb.base_value.is_finite() {
        herb.base_value.max(1.0)
    } else {
        1.0
    };
    let val = base * equivalents_at(herb, age, params);
    if val.is_finite() { val } else { f64::MAX }
}

/// Returns `true` if `herb` seeds may be bought at `realm_index`
/// (returns `false` when `seed_rarity_by_realm` is empty, matching `herb_field.gd:63`; otherwise
/// all basic herbs are allowed at every realm and multi-element herbs are gated by `seed_rarity_by_realm`).
#[must_use]
pub fn is_seed_allowed_at_realm(
    herb: &HerbDef,
    realm_index: i64,
    seed_rarity_by_realm: &[i64],
) -> bool {
    if seed_rarity_by_realm.is_empty() {
        return false;
    }
    if is_basic_herb(herb) {
        return true;
    }
    let idx = realm_index.clamp(0, (seed_rarity_by_realm.len() - 1) as i64) as usize;
    herb.rarity <= seed_rarity_by_realm[idx]
}

/// Years required for a planted herb at `current_age` to reach `target_age` (`f64::INFINITY` if stalled).
///
/// Callers with an active Great Project Spirit Garden (`gp_age_mult`) fold that multiplier into
/// `growth_mult` before calling `years_until` (`herb_field.gd`).
#[must_use]
pub fn years_until(current_age: f64, target_age: f64, growth_mult: f64, fit_growth: f64) -> f64 {
    if current_age.is_nan() || target_age.is_nan() {
        return 0.0;
    }
    let rem = target_age - current_age;
    if rem.is_nan() || rem <= 0.0 {
        return 0.0;
    }
    let fin_nonneg = |v: f64| if v.is_finite() { v.max(0.0) } else { 0.0 };
    let eff = fin_nonneg(growth_mult) * fin_nonneg(fit_growth);
    if eff <= 0.0 {
        return f64::INFINITY;
    }
    let out = rem / eff;
    if out.is_nan() {
        f64::INFINITY
    } else {
        gmath::norm_zero(out)
    }
}

/// Pure plan for buying and planting one herb seed into a free plot.
#[must_use]
pub fn plan_plant_seed(
    herb: &HerbDef,
    realm_index: i64,
    seed_rarity_by_realm: &[i64],
    free_plot: Option<usize>,
    plantable: bool,
    purse_lt: i64,
) -> CraftPlan {
    let mut bd = Breakdown::new("plant_seed");
    bd.base("seed_price", herb.seed_price as f64);
    if !is_seed_allowed_at_realm(herb, realm_index, seed_rarity_by_realm) {
        return CraftPlan::refused(
            "seed_too_rare",
            format!(
                "{} seeds are too rare to buy at realm {realm_index}",
                herb.name
            ),
            0,
            0,
            false,
            bd,
        );
    }
    let Some(plot_idx) = free_plot else {
        return CraftPlan::refused(
            "no_free_plot",
            "no free herb plot available",
            0,
            0,
            false,
            bd,
        );
    };
    if !plantable {
        return CraftPlan::refused(
            "unsuitable_climate",
            format!("{} cannot grow at this abode", herb.name),
            0,
            0,
            false,
            bd,
        );
    }
    let price = herb.seed_price.max(0);
    if purse_lt < price {
        return CraftPlan::refused(
            "insufficient_stones",
            format!("seed costs {price} linh thach (have {purse_lt})"),
            0,
            price,
            false,
            bd,
        );
    }
    let mut meta = OrdMap::new();
    meta.insert("plot".to_owned(), plot_idx.to_string());
    let output = OutputItemSpec {
        kind: "herb".to_owned(),
        template_id: herb.id.clone(),
        tier: 0,
        grade: 0,
        qty: 1,
        element: herb.elements.first().cloned().unwrap_or_default(),
        meta,
    };
    // `CraftPlan.fee_lt` carries the seed purchase price in Linh Thach (`fuel_lt` stays `0`).
    CraftPlan::approved(0, price, false, Vec::<ConsumedItem>::new(), output, bd)
}

/// Extracts Formula B [`HerbEquivParams`] from `gd.items_herbs.equivalent`.
#[must_use]
pub fn herb_equiv_params_from_gd(gd: &GameData) -> HerbEquivParams {
    let eq = &gd.items_herbs.equivalent;
    let f = |k: &str, d: f64| eq.get(&k.to_owned()).and_then(DataVal::as_f64).unwrap_or(d);
    HerbEquivParams {
        s: f("s", 0.1),
        x_k: f("x_k", 3.0),
        d: f("d", 0.45),
        k_y: f("K_y", 0.0),
        d_y: f("D_y", 0.0),
    }
}

/// Converts all `gd.items_herbs.herbs` definitions into pure [`HerbDef`] records.
#[must_use]
pub fn herb_defs_from_gd(gd: &GameData) -> OrdMap<String, HerbDef> {
    let mut out = OrdMap::new();
    for (_, key, h) in gd.items_herbs.herbs.iter() {
        let elements = if !h.elements.is_empty() {
            h.elements.clone()
        } else if h.element.is_empty() {
            Vec::new()
        } else {
            vec![h.element.clone()]
        };
        out.insert(
            key.to_owned(),
            HerbDef {
                id: h.id.clone(),
                name: h.name.clone(),
                elements,
                rarity: i64::from(h.rarity),
                base_value: h.base_value,
                mature_years: h.mature_years,
                seed_price: gmath::roundf(h.seed_price) as i64,
            },
        );
    }
    out
}

/// Looks up one herb definition from `gd.items_herbs`.
#[must_use]
pub fn herb_def_from_gd(gd: &GameData, herb_id: &str) -> Option<HerbDef> {
    let h = gd.items_herbs.herbs.get_by_key(herb_id)?;
    let elements = if !h.elements.is_empty() {
        h.elements.clone()
    } else if h.element.is_empty() {
        Vec::new()
    } else {
        vec![h.element.clone()]
    };
    Some(HerbDef {
        id: h.id.clone(),
        name: h.name.clone(),
        elements,
        rarity: i64::from(h.rarity),
        base_value: h.base_value,
        mature_years: h.mature_years,
        seed_price: gmath::roundf(h.seed_price) as i64,
    })
}

/// Computes Formula B value for `herb_id` at `age` directly from `GameData`.
#[must_use]
pub fn herb_value_gd(gd: &GameData, herb_id: &str, age: f64) -> Option<f64> {
    let def = herb_def_from_gd(gd, herb_id)?;
    Some(value_at(&def, age, herb_equiv_params_from_gd(gd)))
}

/// Advances herb plot age over `seasons` scaled by `(1 / seasons_per_year) * growth_mult * fit_growth`.
#[must_use]
pub fn herb_growth_years(
    gd: &GameData,
    _herb_id: &str,
    seasons: f64,
    growth_mult: f64,
    fit_growth: f64,
) -> f64 {
    let seasons_per_year = gd
        .cultivation_realms_meta
        .sections
        .get("cultivation")
        .and_then(|s| s.get("seasons_per_year"))
        .and_then(DataVal::as_f64)
        .filter(|&v| v.is_finite() && v > 0.0)
        .unwrap_or(4.0);
    let fin_nonneg = |v: f64| if v.is_finite() { v.max(0.0) } else { 0.0 };
    let out =
        (fin_nonneg(seasons) / seasons_per_year) * fin_nonneg(growth_mult) * fin_nonneg(fit_growth);
    if out.is_finite() {
        gmath::norm_zero(out)
    } else {
        f64::MAX
    }
}

/// Plans planting a seed looked up directly from `gd.items_herbs` and `gd.session_actions`.
#[must_use]
pub fn plan_plant_seed_gd(
    gd: &GameData,
    herb_id: &str,
    realm_index: i64,
    free_plot: Option<usize>,
    plantable: bool,
    purse_lt: i64,
) -> CraftPlan {
    let Some(herb) = herb_def_from_gd(gd, herb_id) else {
        return CraftPlan::refused(
            "unknown_herb",
            format!("unknown herb '{herb_id}'"),
            0,
            0,
            false,
            Breakdown::new("plant_seed"),
        );
    };
    let seed_rarities: Vec<i64> = gd
        .session_actions
        .sections
        .get("field")
        .and_then(|field| field.get("seed_rarity_by_realm"))
        .and_then(DataVal::as_list)
        .map(|l| l.iter().filter_map(DataVal::as_i64).collect())
        .unwrap_or_else(|| vec![3, 4, 5, 6, 6]);
    plan_plant_seed(
        &herb,
        realm_index,
        &seed_rarities,
        free_plot,
        plantable,
        purse_lt,
    )
}
