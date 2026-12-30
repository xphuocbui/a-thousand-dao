//! Pure alchemy (`luyen dan`) formulas, failure-divider odds, fuel quoting, and [`CraftPlan`].

use sim_core::{Breakdown, OrdMap, gmath};
use sim_data::{DataVal, GameData, RecipeDef};

use super::herbs::{
    HerbDef, HerbEquivParams, herb_defs_from_gd, herb_equiv_params_from_gd, value_at,
};
use super::{ConsumedItem, CraftPlan, OutputItemSpec};

/// Recipe tuning constants matching `items_recipes.json`.
#[derive(Debug, Clone, PartialEq)]
pub struct AlchemyConfig {
    /// Skill bonus per Dan Dao level.
    pub skill_success_per_level: f64,
    /// Fire purity bonus per purity point.
    pub alchemy_success_per_purity: f64,
    /// Comprehension bonus per point.
    pub ngo_tinh_success_per_point: f64,
    /// Minimum success percentage (`5.0`).
    pub min_success: f64,
    /// Maximum success percentage (`95.0`).
    pub max_success: f64,
    /// Default scalar fuel fraction when tier table is empty.
    pub fuel_frac: f64,
    /// Tier-scaled fuel fractions (`[0.05, 0.05, 0.10, 0.15, 0.20, 0.20]`).
    pub fuel_frac_by_tier: Vec<f64>,
    /// Potency thresholds for pill quality grades.
    pub quality_grade_thresholds: Vec<f64>,
    /// Critical extra yield chance per effective `khi_van` point.
    pub khi_van_crit_per_point: f64,
    /// Extra pills yielded on crit.
    pub crit_extra_yield: u32,
}

impl Default for AlchemyConfig {
    fn default() -> Self {
        Self {
            skill_success_per_level: 6.0,
            alchemy_success_per_purity: 0.25,
            ngo_tinh_success_per_point: 0.1,
            min_success: 5.0,
            max_success: 95.0,
            fuel_frac: 0.05,
            fuel_frac_by_tier: vec![0.05, 0.05, 0.10, 0.15, 0.20, 0.20],
            quality_grade_thresholds: vec![0.0, 1.5, 2.5, 4.0],
            khi_van_crit_per_point: 0.15,
            crit_extra_yield: 1,
        }
    }
}

/// Ingredient requirement for an alchemy recipe.
#[derive(Debug, Clone, PartialEq)]
pub enum RecipeIngredient {
    /// Strict named herb (makes recipe a breakthrough pill with `0` fuel).
    MainHerb {
        /// Required herb template ID.
        herb_id: String,
        /// Minimum age in years.
        min_age: f64,
        /// Required count.
        qty: u32,
    },
    /// Element potency sum fulfilled by any matching herb (basic herbs before multi-element).
    ElementValue {
        /// Element slug.
        element: String,
        /// Required Formula B value sum.
        value: f64,
    },
}

/// Pure recipe descriptor.
#[derive(Debug, Clone, PartialEq)]
pub struct AlchemyRecipe {
    /// Recipe ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Difficulty (`0..=100`).
    pub difficulty: f64,
    /// Minimum Dan Dao level (`skill + 1 >= min_level`).
    pub min_level: i64,
    /// Reference price used for fuel calculation.
    pub price: f64,
    /// Recipe tier (`1..=5`).
    pub tier: u32,
    /// Base pill yield.
    pub base_yield: u32,
    /// Required ingredients.
    pub ingredients: Vec<RecipeIngredient>,
}

/// Great Project `dan_lo` Master Kiln quote inputs.
#[derive(Debug, Default, Clone, Copy, PartialEq)]
pub struct KilnTerms {
    /// True when the seat kiln is active.
    pub active: bool,
    /// Per-use fee in linh thach.
    pub fee: i64,
    /// Fuel multiplier (`<= 1.0`, floor `0.70`).
    pub fuel_mult_gp: f64,
    /// Seat craft divider bonus added to `alchemy_success`.
    pub craft_divider_pts: f64,
    /// Potency bonus applied on kiln crafts.
    pub alchemy_rho_bonus: f64,
}

/// Result of quoting one alchemy attempt.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct AlchemyQuote {
    /// True when `purse >= fuel + fee`.
    pub ok: bool,
    /// Fuel cost in linh thach.
    pub fuel: i64,
    /// Charged kiln fee (`0` when kiln inactive).
    pub gp_fee: i64,
    /// Combined stone cost (`fuel + gp_fee`).
    pub total_lt: i64,
    /// Whether the Great Project kiln is engaged.
    pub use_gp_kiln: bool,
    /// Remaining purse after paying `total_lt`.
    pub remaining_lt: i64,
}

/// Returns `true` when `recipe` is a breakthrough pill (contains a strict `MainHerb` entry).
#[must_use]
pub fn is_breakthrough(recipe: &AlchemyRecipe) -> bool {
    recipe
        .ingredients
        .iter()
        .any(|ing| matches!(ing, RecipeIngredient::MainHerb { .. }))
}

/// Bundled inputs for [`success_chance`].
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct AlchemyOddsInput {
    /// Recipe difficulty (`0..=100`).
    pub difficulty: f64,
    /// Current Dan Dao skill level.
    pub skill_level: i64,
    /// Fire root purity.
    pub hoa_purity: f64,
    /// Effective comprehension (`ngo_tinh`).
    pub ngo_tinh: f64,
    /// Sheet `alchemy_success` modifier total.
    pub alchemy_success_stat: f64,
    /// Great Project `dan_lo` seat craft divider bonus.
    pub seat_craft_divider_pts: f64,
}

/// Failure-divider alchemy success odds [`Breakdown`] (Alchemy F1).
#[must_use]
pub fn success_chance(cfg: &AlchemyConfig, gd: &GameData, input: AlchemyOddsInput) -> Breakdown {
    let AlchemyOddsInput {
        difficulty,
        skill_level,
        hoa_purity,
        ngo_tinh,
        alchemy_success_stat,
        seat_craft_divider_pts,
    } = input;
    let fx_per_pur = gd
        .character_elements
        .element_effects
        .get("alchemy_success_per_purity")
        .copied()
        .unwrap_or(cfg.alchemy_success_per_purity);
    let fin_nonneg = |v: f64| if v.is_finite() { v.max(0.0) } else { 0.0 };
    let diff = if difficulty.is_finite() {
        difficulty
    } else {
        50.0
    };
    let mut b = Breakdown::new("alchemy_success_pct");
    b.base("difficulty", 100.0 - diff);
    b.add(
        "dan_dao_level",
        (skill_level.max(0) as f64) * cfg.skill_success_per_level,
    );
    b.add("hoa_purity", fin_nonneg(hoa_purity) * fx_per_pur);
    b.add(
        "ngo_tinh",
        fin_nonneg(ngo_tinh) * cfg.ngo_tinh_success_per_point,
    );
    let stat_pts = if alchemy_success_stat.is_finite() {
        alchemy_success_stat
    } else {
        0.0
    };
    let div_pts = fin_nonneg(seat_craft_divider_pts);
    let alch = (stat_pts + div_pts).max(0.0);
    if alch.is_finite() && alch > 0.0 {
        let fail = (100.0 - b.total).max(0.0);
        if fail.is_finite() {
            b.add(
                "alchemy_success_divider",
                fail - fail / (1.0 + alch / 100.0),
            );
        }
    }
    b.clamp_to(cfg.min_success, cfg.max_success, "alchemy_clamp", "range");
    b
}

/// Tier-scaled fuel fraction for `recipe`.
#[must_use]
pub fn fuel_frac_for_recipe(cfg: &AlchemyConfig, recipe: &AlchemyRecipe) -> f64 {
    if cfg.fuel_frac_by_tier.is_empty() {
        return cfg.fuel_frac.max(0.0);
    }
    let idx = (recipe.tier.saturating_sub(1) as usize).min(cfg.fuel_frac_by_tier.len() - 1);
    cfg.fuel_frac_by_tier[idx].max(0.0)
}

/// Brew fuel in linh thach (`0` for breakthrough pills; minimum `1` when kiln multiplier applies).
#[must_use]
pub fn fuel_cost(cfg: &AlchemyConfig, recipe: &AlchemyRecipe, kiln_fuel_mult: f64) -> i64 {
    if is_breakthrough(recipe) {
        return 0;
    }
    let frac = fuel_frac_for_recipe(cfg, recipe);
    let base_f = gmath::ceili(frac * recipe.price - 1e-6);
    if base_f <= 0 {
        return 0;
    }
    if kiln_fuel_mult > 0.0 && kiln_fuel_mult < 1.0 {
        gmath::ceili((base_f as f64) * kiln_fuel_mult - 1e-6).max(1)
    } else {
        base_f
    }
}

/// Quotes one craft attempt, falling back to non-kiln crafting when `gp_fee > 0`
/// and `purse_lt < fuel_with_gp + gp_fee` (matching `alchemy.gd:281-285`, Rule 6).
#[must_use]
pub fn quote_attempt(
    cfg: &AlchemyConfig,
    recipe: &AlchemyRecipe,
    purse_lt: i64,
    kiln: KilnTerms,
) -> AlchemyQuote {
    let gp_fee = if kiln.active { kiln.fee.max(0) } else { 0 };
    let fuel_gp = fuel_cost(
        cfg,
        recipe,
        if kiln.active { kiln.fuel_mult_gp } else { 1.0 },
    );
    let use_gp_kiln = kiln.active && (gp_fee <= 0 || purse_lt >= fuel_gp.saturating_add(gp_fee));
    let fuel = if !use_gp_kiln && gp_fee > 0 {
        fuel_cost(cfg, recipe, 1.0)
    } else {
        fuel_gp
    };
    let eff_fee = if use_gp_kiln { gp_fee } else { 0 };
    let total_lt = fuel.saturating_add(eff_fee);
    AlchemyQuote {
        ok: purse_lt >= total_lt,
        fuel,
        gp_fee: eff_fee,
        total_lt,
        use_gp_kiln,
        remaining_lt: purse_lt.saturating_sub(total_lt),
    }
}

/// Quotes a sequential batch of recipes against a simulated purse before committing any resources.
#[must_use]
pub fn quote_batch(
    cfg: &AlchemyConfig,
    recipes: &[AlchemyRecipe],
    purse_lt: i64,
    kiln: KilnTerms,
) -> (bool, i64, Vec<AlchemyQuote>) {
    let mut remaining = purse_lt;
    let mut total_lt = 0_i64;
    let mut quotes = Vec::with_capacity(recipes.len());
    for recipe in recipes {
        let q = quote_attempt(cfg, recipe, remaining, kiln);
        total_lt = total_lt.saturating_add(q.total_lt);
        let ok = q.ok;
        remaining = q.remaining_lt;
        quotes.push(q);
        if !ok {
            return (false, total_lt, quotes);
        }
    }
    (true, total_lt, quotes)
}

/// Bundled inputs for [`plan_craft`].
#[derive(Debug, Clone)]
pub struct AlchemyCraftInput<'a> {
    /// Recipe being planned.
    pub recipe: &'a AlchemyRecipe,
    /// Herb definition table used to price Formula B requirements.
    pub herb_defs: &'a OrdMap<String, HerbDef>,
    /// Herb Formula B curve parameters.
    pub equiv_params: HerbEquivParams,
    /// Current Dan Dao skill level.
    pub skill_level: i64,
    /// Fire root purity.
    pub hoa_purity: f64,
    /// Effective comprehension (`ngo_tinh`).
    pub ngo_tinh: f64,
    /// Sheet `alchemy_success` modifier total.
    pub alchemy_success_stat: f64,
    /// Sheet `alchemy_yield` integer bonus.
    pub alchemy_yield_bonus: u32,
    /// Available stone balance in purse.
    pub purse_lt: i64,
    /// Great Project `dan_lo` Master Kiln state.
    pub kiln: KilnTerms,
}

/// Plans one alchemy brew using pure herb Formula B pricing without mutating any state.
#[must_use]
pub fn plan_craft(cfg: &AlchemyConfig, gd: &GameData, input: &AlchemyCraftInput<'_>) -> CraftPlan {
    let recipe = input.recipe;
    let herb_defs = input.herb_defs;
    let equiv_params = input.equiv_params;
    let skill_level = input.skill_level;
    let hoa_purity = input.hoa_purity;
    let ngo_tinh = input.ngo_tinh;
    let alchemy_success_stat = input.alchemy_success_stat;
    let alchemy_yield_bonus = input.alchemy_yield_bonus;
    let purse_lt = input.purse_lt;
    let kiln = input.kiln;
    let q = quote_attempt(cfg, recipe, purse_lt, kiln);
    // Standing Layer-1 `dan_lo` seat bonus applies whenever `s_eff > 0` and access passes,
    // intentionally not gated on `use_gp_kiln` / fee payment (`alchemy.gd:74-78`,
    // `great_projects_perks.gd:1050-1116`, `RC17-2A-01`). Only `fee_lt`, `fuel_mult_gp`,
    // and `alchemy_rho_bonus` are gated on `use_gp_kiln`.
    let seat_craft_divider_pts = if kiln.craft_divider_pts.is_finite() {
        kiln.craft_divider_pts.max(0.0)
    } else {
        0.0
    };
    let chance_bd = success_chance(
        cfg,
        gd,
        AlchemyOddsInput {
            difficulty: recipe.difficulty,
            skill_level,
            hoa_purity,
            ngo_tinh,
            alchemy_success_stat,
            seat_craft_divider_pts,
        },
    );
    if skill_level + 1 < recipe.min_level {
        return CraftPlan::refused(
            "skill_too_low",
            format!(
                "{} needs Dan Dao level {} (have {})",
                recipe.name, recipe.min_level, skill_level
            ),
            q.fuel,
            q.gp_fee,
            q.use_gp_kiln,
            chance_bd,
        );
    }

    if !q.ok {
        return CraftPlan::refused(
            "insufficient_fuel",
            format!(
                "needs {} linh thach (fuel {} + fee {}, have {})",
                q.total_lt, q.fuel, q.gp_fee, purse_lt
            ),
            q.fuel,
            q.gp_fee,
            q.use_gp_kiln,
            chance_bd,
        );
    }

    let mut need_tot = 0.0;
    for ing in &recipe.ingredients {
        match ing {
            RecipeIngredient::MainHerb {
                herb_id,
                min_age,
                qty,
            } => {
                let Some(hdef) = herb_defs.get(herb_id) else {
                    return CraftPlan::refused(
                        "unknown_herb",
                        format!("unknown main herb '{herb_id}' for recipe '{}'", recipe.id),
                        0,
                        0,
                        false,
                        chance_bd,
                    );
                };
                need_tot += (*qty as f64) * value_at(hdef, *min_age, equiv_params);
            }
            RecipeIngredient::ElementValue { value, .. } => {
                need_tot += *value;
            }
        }
    }

    let mut meta = OrdMap::new();
    meta.insert("need_value".to_owned(), format!("{need_tot:.4}"));
    if q.use_gp_kiln && kiln.alchemy_rho_bonus.is_finite() && kiln.alchemy_rho_bonus > 0.0 {
        meta.insert(
            "alchemy_rho_bonus".to_owned(),
            format!("{:.4}", kiln.alchemy_rho_bonus),
        );
    }
    let output = OutputItemSpec {
        kind: "pill".to_owned(),
        template_id: recipe.id.clone(),
        tier: recipe.tier.saturating_sub(1).min(5),
        grade: 0,
        qty: recipe.base_yield.saturating_add(alchemy_yield_bonus),
        element: String::new(),
        meta,
    };
    CraftPlan::approved(
        q.fuel,
        q.gp_fee,
        q.use_gp_kiln,
        Vec::<ConsumedItem>::new(),
        output,
        chance_bd,
    )
}

/// Extracts [`AlchemyConfig`] from `gd.items_recipes.alchemy`.
#[must_use]
pub fn alchemy_config_from_gd(gd: &GameData) -> AlchemyConfig {
    let mut cfg = AlchemyConfig::default();
    let al = &gd.items_recipes.alchemy;
    let f = |k: &str, d: f64| al.get(&k.to_owned()).and_then(DataVal::as_f64).unwrap_or(d);
    cfg.skill_success_per_level = f("skill_success_per_level", cfg.skill_success_per_level);
    cfg.alchemy_success_per_purity =
        f("alchemy_success_per_purity", cfg.alchemy_success_per_purity);
    cfg.ngo_tinh_success_per_point =
        f("ngo_tinh_success_per_point", cfg.ngo_tinh_success_per_point);
    cfg.min_success = f("min_success", cfg.min_success);
    cfg.max_success = f("max_success", cfg.max_success);
    cfg.fuel_frac = f("fuel_frac", cfg.fuel_frac);
    cfg.khi_van_crit_per_point = f("khi_van_crit_per_point", cfg.khi_van_crit_per_point);
    if let Some(v) = al.get("crit_extra_yield").and_then(DataVal::as_i64) {
        cfg.crit_extra_yield = v.max(0) as u32;
    }
    if let Some(list) = al.get("fuel_frac_by_tier").and_then(DataVal::as_list) {
        let vals: Vec<f64> = list.iter().filter_map(DataVal::as_f64).collect();
        if !vals.is_empty() {
            cfg.fuel_frac_by_tier = vals;
        }
    }
    if let Some(list) = al
        .get("quality_grade_thresholds")
        .and_then(DataVal::as_list)
    {
        let vals: Vec<f64> = list.iter().filter_map(DataVal::as_f64).collect();
        if !vals.is_empty() {
            cfg.quality_grade_thresholds = vals;
        }
    }
    cfg
}

/// Computes recipe tier (`1..=6`): one plus the `items_rarity.pill_band_edges` strictly below `price`
/// (`craft_economy.gd` `tier_of`).
#[must_use]
pub fn tier_from_price(gd: Option<&GameData>, price: f64) -> u32 {
    let default_edges = [20.0, 150.0, 1500.0, 8000.0, 60000.0];
    let gd_edges: Option<Vec<f64>> = gd
        .map(|d| {
            d.items_rarity
                .pill_band_edges
                .iter()
                .map(|&n| f64::from(n))
                .collect()
        })
        .filter(|v: &Vec<f64>| !v.is_empty());
    let edges: &[f64] = gd_edges.as_deref().unwrap_or(&default_edges);
    1 + edges.iter().filter(|&&edge| edge < price).count() as u32
}

/// Converts a `sim_data::RecipeDef` into a pure [`AlchemyRecipe`] using `gd` `pill_band_edges`.
#[must_use]
pub fn convert_recipe_def_gd(gd: &GameData, r: &RecipeDef) -> AlchemyRecipe {
    let mut rec = convert_recipe_def(r);
    rec.tier = tier_from_price(Some(gd), r.price);
    rec
}

/// Converts a `sim_data::RecipeDef` into a pure [`AlchemyRecipe`] using fallback pill-band edges.
///
/// Prefer [`convert_recipe_def_gd`] whenever a [`GameData`] is available so `items_rarity.pill_band_edges`
/// from live JSON governs recipe tiering.
#[must_use]
pub fn convert_recipe_def(r: &RecipeDef) -> AlchemyRecipe {
    let mut ingredients = Vec::with_capacity(r.ingredients.len());
    for ing in &r.ingredients {
        if let Some(herb_id) = ing.extra.get("herb").and_then(DataVal::as_str) {
            let min_age = ing
                .extra
                .get("min_age")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0);
            let qty = ing
                .extra
                .get("qty")
                .and_then(DataVal::as_i64)
                .unwrap_or(1)
                .max(1) as u32;
            ingredients.push(RecipeIngredient::MainHerb {
                herb_id: herb_id.to_owned(),
                min_age,
                qty,
            });
        } else {
            ingredients.push(RecipeIngredient::ElementValue {
                element: ing.element.clone(),
                value: ing.value,
            });
        }
    }
    let tier = tier_from_price(None, r.price);
    AlchemyRecipe {
        id: r.id.clone(),
        name: r.name.clone(),
        difficulty: r.difficulty,
        min_level: i64::from(r.min_level),
        price: r.price,
        tier,
        base_yield: r.yield_count.max(1),
        ingredients,
    }
}

/// Looks up one [`AlchemyRecipe`] by ID from `gd.items_recipes`.
#[must_use]
pub fn recipe_from_gd(gd: &GameData, recipe_id: &str) -> Option<AlchemyRecipe> {
    gd.items_recipes
        .recipes
        .get_by_key(recipe_id)
        .map(|r| convert_recipe_def_gd(gd, r))
}

/// Returns all authored alchemy recipes from `gd.items_recipes`.
#[must_use]
pub fn all_recipes_from_gd(gd: &GameData) -> Vec<AlchemyRecipe> {
    gd.items_recipes
        .recipes
        .iter()
        .map(|(_, _, r)| convert_recipe_def_gd(gd, r))
        .collect()
}

/// Computes alchemy success odds [`Breakdown`] for `recipe_id` directly from `GameData`.
#[must_use]
pub fn recipe_odds_gd(
    gd: &GameData,
    recipe_id: &str,
    skill_level: i64,
    hoa_purity: f64,
    ngo_tinh: f64,
    alchemy_success_stat: f64,
    seat_craft_divider_pts: f64,
) -> Option<Breakdown> {
    let recipe = recipe_from_gd(gd, recipe_id)?;
    let cfg = alchemy_config_from_gd(gd);
    Some(success_chance(
        &cfg,
        gd,
        AlchemyOddsInput {
            difficulty: recipe.difficulty,
            skill_level,
            hoa_purity,
            ngo_tinh,
            alchemy_success_stat,
            seat_craft_divider_pts,
        },
    ))
}

/// Computes brew fuel in linh thach for `recipe_id` directly from `GameData`.
#[must_use]
pub fn recipe_fuel_gd(gd: &GameData, recipe_id: &str, kiln_fuel_mult: f64) -> Option<i64> {
    let recipe = recipe_from_gd(gd, recipe_id)?;
    let cfg = alchemy_config_from_gd(gd);
    Some(fuel_cost(&cfg, &recipe, kiln_fuel_mult))
}

/// Returns the parsed ingredient requirements for `recipe_id` directly from `GameData`.
#[must_use]
pub fn recipe_ingredients_gd(gd: &GameData, recipe_id: &str) -> Option<Vec<RecipeIngredient>> {
    recipe_from_gd(gd, recipe_id).map(|r| r.ingredients)
}

/// Bundled inputs for [`plan_craft_gd`].
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct AlchemyCraftGdInput<'a> {
    /// Recipe ID in `gd.items_recipes`.
    pub recipe_id: &'a str,
    /// Current Dan Dao skill level.
    pub skill_level: i64,
    /// Fire root purity.
    pub hoa_purity: f64,
    /// Effective comprehension (`ngo_tinh`).
    pub ngo_tinh: f64,
    /// Sheet `alchemy_success` modifier total.
    pub alchemy_success_stat: f64,
    /// Sheet `alchemy_yield` integer bonus.
    pub alchemy_yield_bonus: u32,
    /// Available stone balance in purse.
    pub purse_lt: i64,
    /// Great Project `dan_lo` Master Kiln state.
    pub kiln: KilnTerms,
}

/// Plans one alchemy brew directly from `gd.items_recipes` and `gd.items_herbs`.
#[must_use]
pub fn plan_craft_gd(gd: &GameData, input: &AlchemyCraftGdInput<'_>) -> CraftPlan {
    let Some(recipe) = recipe_from_gd(gd, input.recipe_id) else {
        return CraftPlan::refused(
            "unknown_recipe",
            format!("unknown recipe '{}'", input.recipe_id),
            0,
            0,
            false,
            Breakdown::new("alchemy_success_pct"),
        );
    };
    let cfg = alchemy_config_from_gd(gd);
    let herb_defs = herb_defs_from_gd(gd);
    let equiv_params = herb_equiv_params_from_gd(gd);
    plan_craft(
        &cfg,
        gd,
        &AlchemyCraftInput {
            recipe: &recipe,
            herb_defs: &herb_defs,
            equiv_params,
            skill_level: input.skill_level,
            hoa_purity: input.hoa_purity,
            ngo_tinh: input.ngo_tinh,
            alchemy_success_stat: input.alchemy_success_stat,
            alchemy_yield_bonus: input.alchemy_yield_bonus,
            purse_lt: input.purse_lt,
            kiln: input.kiln,
        },
    )
}
