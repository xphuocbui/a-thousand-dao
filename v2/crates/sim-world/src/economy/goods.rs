//! Real trade-goods catalogue: class bands, base prices, and the goods each class sells.
//!
//! Mirrors `src/gameplay/economy/trade_goods.gd` (rule 8a bands), `craft_economy.gd`
//! (`class_of_item`, Formula E tiers), `market.gd:68` shelf exclusions, and
//! `market_appraisal.gd` named-unique / set-membership / permanent-pill lookups.
//! Seeded from [`GameData`] by [`super::init_economy_from_gd`]; nothing here reads files or `rng`.

use std::sync::OnceLock;

use serde_json::Value;
use sim_core::OrdMap;
use sim_data::{DataVal, GameData, ItemRecord};

pub(super) use super::goods_helpers::normalize_market_classes;
pub use super::goods_helpers::{ArtifactBaseMeta, ArtifactCombatStats, PhuBaoCuratedCfg};
use super::goods_helpers::{
    ArtifactMetaTable, build_crafted_mu, build_macro_artifact_vref, f64_list,
    finalize_curated_pools,
};
use super::world_economy::kind_of_class;

/// Unrefined spirit-stone ore: no class, traded at a fixed price everywhere (AC-TG-01b).
pub const SPIRIT_STONE_ORE: &str = "linh_thach_khoang";

/// Value edges between crafted tiers when `items_rarity.json` is not loaded.
const FALLBACK_BAND_EDGES: [i32; 5] = [20, 150, 1_500, 8_000, 60_000];

/// Crafted classes seeded into every market (raw classes come from the catalogue).
pub const CRAFTED_KINDS: [&str; 3] = ["pill", "talisman", "artifact"];

/// One named good a market can sell.
#[derive(Debug, Clone, PartialEq)]
pub struct GoodSpec {
    /// Template ID (herb, material, recipe, talisman, or artifact base).
    pub template_id: String,
    /// Display name.
    pub name: String,
    /// Item kind written on the granted record (`"herb"`, `"material"`, `"pill"`, ...).
    pub item_kind: &'static str,
    /// Market class ID (`"herb1"`, `"ore2"`, `"pill1"`, ...).
    pub class_id: String,
    /// Real base value of one unit in linh thach.
    pub unit_value: f64,
    /// Rarity (`1..=6`).
    pub rarity: i64,
    /// One-based item tier.
    pub tier: i64,
    /// Zero-based artifact grade.
    pub grade: i64,
    /// Element slug (empty when none).
    pub element: String,
    /// Age in years (herbs are sold mature).
    pub age: Option<f64>,
}

/// Curated template metadata used by Pavilion Showcase and Auction House lot generators.
#[derive(Debug, Clone, Default)]
pub struct CuratedPools {
    /// Artifact bases: `(id, name, base_value)`.
    pub artifact_bases: Vec<(String, String, f64)>,
    /// Formation diagram manuals: `(id, name, grade)` (excludes `"truong_xa"`).
    pub diagram_manuals: Vec<(String, String, i64)>,
    /// Craftable/authored named blueprints: `(named_id, name, grade, base_value, is_unique, is_craftable)`.
    pub blueprints: Vec<(String, String, i64, f64, bool, bool)>,
    /// Talisman patterns: `(id, name, tier_hint, is_phu_bao_pattern, pattern_rarity)`.
    pub talisman_patterns: Vec<(String, String, i64, bool, i64)>,
    /// Phù Bảo templates: `(id, name, base_value, max_charges)`.
    pub phu_bao_templates: Vec<(String, String, f64, f64)>,
    /// Authored Phù Bảo pricing, charge, and pattern-value config (`RC17-3A-02`).
    pub phu_bao_config: PhuBaoCuratedCfg,
    /// Eligible 5-element sealed combat arts: `(art_id, art_name, vi_element)` (`RC17-3A-02`).
    pub phu_bao_seal_arts: Vec<(String, String, String)>,
    /// Permanent `max_uses > 0` pills for `"max_uses_pill"` house auction lots: `(id, name, price, max_uses)`.
    pub permanent_pills: Vec<(String, String, f64, i64)>,
    /// Spirit beast egg templates: `(species, name, rarity, value)`.
    pub beast_eggs: Vec<(String, String, i64, f64)>,
    /// Spirit insect brood templates: `(species, name, tier, value)`.
    pub insect_broods: Vec<(String, String, i64, f64)>,
    /// 1-indexed egg base values by rarity (`[rarity - 1]`).
    pub egg_value_by_rarity: Vec<f64>,
    /// 0-indexed brood base values by tier (`[tier]`).
    pub brood_value_by_tier: Vec<f64>,
    /// Treasure templates: `(id, name, rarity, value)` (excludes `"dao_an"` and `"dao_slip"`).
    pub treasures: Vec<(String, String, i64, f64)>,
}

/// Every good a market knows, indexed by template and by class.
#[derive(Debug, Default, Clone)]
pub struct GoodsCatalogue {
    goods: Vec<GoodSpec>,
    by_template: OrdMap<String, usize>,
    by_class: OrdMap<String, Vec<usize>>,
    band_edges: Vec<i32>,
    /// Recipes with `effect.max_uses > 0` (Tier-2 permanent pills).
    permanent_pill_ids: OrdMap<String, bool>,
    /// Recipes with `effect.type == "breakthrough"`.
    breakthrough_pill_ids: OrdMap<String, bool>,
    /// Recipes excluded from bulk shelves (`permanent_pill_ids ∪ breakthrough_pill_ids`).
    non_fungible_pill_ids: OrdMap<String, bool>,
    /// Breakthrough recipe main herbs excluded from random/bulk shelves (`market.gd:173-187`).
    breakthrough_main_herbs: OrdMap<String, bool>,
    /// Authored recipe price lookup for excluded pills.
    pill_prices: OrdMap<String, f64>,
    /// `items_named` IDs that are unique (`unique == true` or `grade + rarity_offset >= unique_rarity_min`).
    named_unique: OrdMap<String, bool>,
    /// `items_sets` membership map (`named_id -> set_id`).
    named_set: OrdMap<String, String>,
    /// `items_artifacts` base values (`base_id -> base_value`).
    artifact_base_values: OrdMap<String, f64>,
    /// `items_artifacts` tier value scales (`tiers[i].value_scale`).
    artifact_tier_scales: Vec<f64>,
    /// `items_artifacts` grade value multipliers (`grades[i].value_mult`).
    artifact_grade_mults: Vec<f64>,
    /// Macro crafted reference unit values (including Tier-2 `artifact4..6`, `IC-W18-M2-01`).
    macro_crafted_vref: OrdMap<String, f64>,
    /// Per-crafted-class recipe value-add ratios `mu = out / in` (`RC19-3A-05`).
    crafted_mu: OrdMap<String, f64>,
    /// Artifact base stats and tier/grade power scaling for Tier-1 bulk-bought gear.
    pub(super) artifact_meta: ArtifactMetaTable,
    /// Curated template pools for Showcase & House Auction lot generation.
    pub curated: CuratedPools,
    /// Cached equipment slot / base-role configuration built from `GameData` (`RC16-3A-P1-12`).
    pub equip_cfg: sim_rules::items::slots::EquipConfig,
}

static GOODS_CACHE: OnceLock<GoodsCatalogue> = OnceLock::new();

/// Rarity band of a raw good (rule 8a): `1-2 -> 1`, `3-4 -> 2`, `5-6 -> 3`.
#[must_use]
pub fn band_of(rarity: u32) -> u32 {
    rarity.clamp(1, 6).div_ceil(2)
}

/// True for classes traded as raw goods (`herb`, `ore`, `beast`, `special`).
#[must_use]
pub fn is_raw_class(class_id: &str) -> bool {
    !class_id.is_empty() && !is_crafted_class(class_id)
}

/// True for workshop classes that live only under `markets["crafted"]`.
#[must_use]
pub fn is_crafted_class(class_id: &str) -> bool {
    CRAFTED_KINDS.contains(&kind_of_class(class_id))
}

/// Formula E tier band (`craft_economy.gd:54`: strict `edge < value`).
fn tier_of_value(edges: &[i32], value: f64) -> i64 {
    1 + edges.iter().filter(|&&e| f64::from(e) < value).count() as i64
}

impl GoodsCatalogue {
    /// Builds the catalogue from loaded game data.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cat = Self {
            band_edges: if gd.items_rarity.pill_band_edges.is_empty() {
                FALLBACK_BAND_EDGES.to_vec()
            } else {
                gd.items_rarity.pill_band_edges.clone()
            },
            equip_cfg: sim_rules::items::slots::EquipConfig::from_game_data(gd),
            ..Self::default()
        };
        for (_, _, h) in gd.items_herbs.herbs.iter() {
            cat.push(GoodSpec {
                template_id: h.id.clone(),
                name: h.name.clone(),
                item_kind: "herb",
                class_id: format!("herb{}", band_of(h.rarity)),
                unit_value: h.base_value.max(1.0),
                rarity: i64::from(h.rarity.max(1)),
                tier: i64::from(band_of(h.rarity)),
                grade: 0,
                element: h.element.clone(),
                age: Some(h.mature_years.max(1.0)),
            });
        }
        let mapped_kind = |id: &str| {
            gd.map_resources
                .config
                .get("resource_kind")
                .and_then(|m| m.get(id))
                .and_then(DataVal::as_str)
                .map(str::to_owned)
        };
        for (_, _, m) in gd.items_materials.iter() {
            if m.id == SPIRIT_STONE_ORE {
                continue;
            }
            let kind = mapped_kind(&m.id).unwrap_or_else(|| m.resource_kind.clone());
            if !matches!(kind.as_str(), "herb" | "ore" | "beast" | "special") {
                continue;
            }
            cat.push(GoodSpec {
                template_id: m.id.clone(),
                name: m.name.clone(),
                item_kind: "material",
                class_id: format!("{kind}{}", band_of(m.rarity)),
                unit_value: m.base_value.max(1.0),
                rarity: i64::from(m.rarity.max(1)),
                tier: i64::from(band_of(m.rarity)),
                grade: 0,
                element: m.element.clone(),
                age: None,
            });
        }
        for (_, _, r) in gd.items_recipes.recipes.iter() {
            cat.pill_prices.insert(r.id.clone(), r.price.max(1.0));
            let is_bt = r.effect.get("type").and_then(DataVal::as_str) == Some("breakthrough");
            let max_uses = r
                .effect
                .get("max_uses")
                .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
                .unwrap_or(0);
            let is_perm = max_uses > 0;
            if is_bt {
                cat.breakthrough_pill_ids.insert(r.id.clone(), true);
                let mut main_herb = String::new();
                let mut most = -1.0_f64;
                for ing in &r.ingredients {
                    let Some(herb) = ing
                        .extra
                        .get("herb")
                        .and_then(DataVal::as_str)
                        .filter(|s| !s.is_empty())
                    else {
                        continue;
                    };
                    let qty = ing
                        .extra
                        .get("qty")
                        .and_then(DataVal::as_f64)
                        .unwrap_or(0.0);
                    let min_age = ing
                        .extra
                        .get("min_age")
                        .and_then(DataVal::as_f64)
                        .unwrap_or(0.0);
                    let years = qty * min_age;
                    if years > most {
                        most = years;
                        main_herb = herb.to_owned();
                    }
                }
                if !main_herb.is_empty() {
                    cat.breakthrough_main_herbs.insert(main_herb, true);
                }
            }
            if is_perm {
                cat.permanent_pill_ids.insert(r.id.clone(), true);
                cat.curated.permanent_pills.push((
                    r.id.clone(),
                    r.name.clone(),
                    r.price.max(1.0),
                    max_uses,
                ));
            }
            // Match v1 `market.gd:68`: exclude breakthrough and permanent `max_uses` pills from bulk shelves.
            if is_bt || is_perm {
                cat.non_fungible_pill_ids.insert(r.id.clone(), true);
                continue;
            }
            let tier = tier_of_value(&cat.band_edges, r.price);
            cat.push(GoodSpec {
                template_id: r.id.clone(),
                name: r.name.clone(),
                item_kind: "pill",
                class_id: format!("pill{tier}"),
                unit_value: r.price.max(1.0),
                rarity: (tier + 1).min(6),
                tier,
                grade: 0,
                element: String::new(),
                age: None,
            });
        }
        cat.push_talismans(gd);
        cat.push_artifacts(gd);
        cat.crafted_mu = build_crafted_mu(gd, &cat.band_edges);
        cat.populate_appraisal_and_curated(gd);
        cat.sort_classes();
        let crafted_keys: Vec<String> = cat
            .by_class
            .keys()
            .filter(|c| is_crafted_class(c))
            .cloned()
            .collect();
        for cid in crafted_keys {
            if !cat.macro_crafted_vref.contains_key(&cid)
                && let Some(g) = cat.class_good(&cid)
            {
                cat.macro_crafted_vref.insert(cid, g.unit_value);
            }
        }
        cat
    }

    fn push(&mut self, spec: GoodSpec) {
        let idx = self.goods.len();
        if !self.by_template.contains_key(&spec.template_id) {
            self.by_template.insert(spec.template_id.clone(), idx);
        }
        match self.by_class.get_mut(&spec.class_id) {
            Some(list) => list.push(idx),
            None => {
                self.by_class.insert(spec.class_id.clone(), vec![idx]);
            }
        }
        self.goods.push(spec);
    }

    fn push_talismans(&mut self, gd: &GameData) {
        let scales: Vec<f64> = f64_list(gd.crafting_talismans.config.get("talisman_value_scale"));
        for (_, _, t) in gd.crafting_talismans.talismans.iter() {
            let field = |k: &str| t.fields.get(&k.to_owned());
            let base = field("base_value").and_then(DataVal::as_f64).unwrap_or(4.0);
            let is_pb = field("is_phu_bao").and_then(DataVal::as_bool) == Some(true);
            let req_pat = field("requires_pattern").and_then(DataVal::as_bool) == Some(true);
            let fixed = field("fixed_tier").and_then(DataVal::as_i64);
            if is_pb {
                let max_c = field("max_charges")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(3.0)
                    .max(1.0);
                self.curated.phu_bao_templates.push((
                    t.id.clone(),
                    t.name.clone(),
                    base.max(600.0),
                    max_c,
                ));
            }
            let shelved = field("market_shelved").and_then(DataVal::as_bool) != Some(false);
            if req_pat && t.id != "pha_canh" && !is_pb && shelved {
                let is_fixed_mode = field("tier_mode").and_then(DataVal::as_str) == Some("fixed")
                    && fixed.is_some();
                let t_hint = if is_fixed_mode {
                    fixed.unwrap_or(1).clamp(0, 4)
                } else {
                    1
                };
                let pat_rar = (t_hint + 1).clamp(2, 5);
                self.curated.talisman_patterns.push((
                    t.id.clone(),
                    t.name.clone(),
                    t_hint,
                    false,
                    pat_rar,
                ));
            }
            if t.id == "pha_canh" || is_pb || req_pat || !shelved {
                continue;
            }
            let tiers: Vec<(i64, f64)> = match fixed {
                Some(f) => vec![(f.clamp(0, 3), base)],
                None if scales.is_empty() => vec![(0, base)],
                None => scales
                    .iter()
                    .take(4)
                    .enumerate()
                    .map(|(i, s)| (i as i64, base * s))
                    .collect(),
            };
            for (t_idx, value) in tiers {
                self.push(GoodSpec {
                    template_id: t.id.clone(),
                    name: t.name.clone(),
                    item_kind: "talisman",
                    class_id: format!("talisman{}", t_idx + 1),
                    unit_value: value.max(1.0),
                    rarity: (t_idx + 1).min(6),
                    tier: t_idx,
                    grade: 0,
                    element: t.element.clone(),
                    age: None,
                });
            }
        }
        // Mirror `market_pavilion.gd:1092-1096`: append Phù Bảo patterns from `phu_bao_pattern_rarities`.
        let pb_rarities: Vec<i64> =
            match gd.crafting_talismans.config.get("phu_bao_pattern_rarities") {
                Some(DataVal::List(items)) if !items.is_empty() => {
                    items.iter().filter_map(DataVal::as_i64).collect()
                }
                _ => vec![4, 5, 6],
            };
        for (pi, rar) in pb_rarities.into_iter().enumerate() {
            let t_hint = 2 + (pi as i64);
            self.curated.talisman_patterns.push((
                format!("phu_bao_t{t_hint}"),
                format!("Phù Bảo Pattern T{t_hint}"),
                t_hint,
                true,
                rar,
            ));
        }
    }

    fn push_artifacts(&mut self, gd: &GameData) {
        let col = |rows: &[DataVal], key: &str| -> Vec<f64> {
            rows.iter()
                .map(|r| r.get(key).and_then(DataVal::as_f64).unwrap_or(1.0))
                .collect()
        };
        let tiers = col(&gd.items_artifacts.tiers, "value_scale");
        let grades = col(&gd.items_artifacts.grades, "value_mult");
        self.artifact_tier_scales.clone_from(&tiers);
        self.artifact_grade_mults.clone_from(&grades);
        self.artifact_meta = ArtifactMetaTable::from_game_data(gd);
        self.macro_crafted_vref = build_macro_artifact_vref(gd, &tiers, &grades);
        for b in &gd.items_artifacts.bases {
            let Some(id) = b.get("id").and_then(DataVal::as_str) else {
                continue;
            };
            let base = b.get("base_value").and_then(DataVal::as_f64).unwrap_or(1.0);
            let name = b.get("name").and_then(DataVal::as_str).unwrap_or(id);
            self.artifact_base_values.insert(id.to_owned(), base);
            self.curated
                .artifact_bases
                .push((id.to_owned(), name.to_owned(), base));
        }
        // Match oracle `market.gd:267-274` & `craft_economy.gd:443`: Tier-1 shelves carry `t_idx 0..2`
        // (`artifact2..3`, never phantom `artifact1`) at `grade <= 2` (`RC19-3A-04`).
        for (t_idx, t_mult) in tiers.iter().enumerate().take(2) {
            let class_id = format!("artifact{}", t_idx + 2);
            for (g_idx, g_mult) in grades.iter().enumerate().take(3) {
                for b in &gd.items_artifacts.bases {
                    let Some(id) = b.get("id").and_then(DataVal::as_str) else {
                        continue;
                    };
                    let base = b.get("base_value").and_then(DataVal::as_f64).unwrap_or(1.0);
                    let value = (base * t_mult * g_mult).max(1.0);
                    self.push(GoodSpec {
                        template_id: id.to_owned(),
                        name: b
                            .get("name")
                            .and_then(DataVal::as_str)
                            .unwrap_or(id)
                            .to_owned(),
                        item_kind: "artifact",
                        class_id: class_id.clone(),
                        unit_value: value,
                        rarity: (g_idx as i64 + 1).min(6),
                        tier: t_idx as i64,
                        grade: g_idx as i64,
                        element: String::new(),
                        age: None,
                    });
                }
            }
        }
    }

    fn populate_appraisal_and_curated(&mut self, gd: &GameData) {
        let rarity_off = gd
            .items_artifacts
            .named
            .get("rarity_offset")
            .and_then(DataVal::as_i64)
            .unwrap_or(1);
        let unique_min = gd
            .items_artifacts
            .named
            .get("unique_rarity_min")
            .and_then(DataVal::as_i64)
            .unwrap_or(5);
        for (_, _, ni) in gd.named_items.iter() {
            let is_u = ni.unique || (i64::from(ni.grade) + rarity_off >= unique_min);
            if is_u {
                self.named_unique.insert(ni.id.clone(), true);
            }
            let is_craftable = !is_u && ni.sources.iter().any(|s| s.as_str() == Some("craft"));
            if ni.grade >= 2 {
                let bval = self
                    .artifact_base_values
                    .get(&ni.base)
                    .copied()
                    .unwrap_or(200.0);
                let gmult = self.artifact_grade_mult(i64::from(ni.grade));
                self.curated.blueprints.push((
                    ni.id.clone(),
                    ni.name.clone(),
                    i64::from(ni.grade),
                    (bval * gmult).max(300.0),
                    is_u,
                    is_craftable,
                ));
            }
        }
        for (_, _, set_def) in gd.items_sets.sets.iter() {
            for piece in &set_def.pieces {
                self.named_set.insert(piece.clone(), set_def.id.clone());
            }
        }
        for (_, _, d) in gd.crafting_diagrams.diagrams.iter() {
            if d.id.is_empty() || d.id == "truong_xa" {
                continue;
            }
            self.curated
                .diagram_manuals
                .push((d.id.clone(), d.name.clone(), i64::from(d.grade)));
        }
        for (_, _, tr) in gd.items_treasures.iter() {
            if tr.id.is_empty() || matches!(tr.id.as_str(), "dao_an" | "dao_slip") {
                continue;
            }
            self.curated.treasures.push((
                tr.id.clone(),
                tr.name.clone(),
                i64::from(tr.rarity.max(1)),
                tr.base_value.max(100.0),
            ));
        }
        finalize_curated_pools(&mut self.curated, gd);
    }

    fn sort_classes(&mut self) {
        let goods = &self.goods;
        for (_, list) in self.by_class.iter_mut() {
            list.sort_by(|&a, &b| {
                goods[a]
                    .unit_value
                    .total_cmp(&goods[b].unit_value)
                    .then_with(|| goods[a].template_id.cmp(&goods[b].template_id))
            });
        }
    }

    /// The good a class-level purchase delivers: the median non-breakthrough good of the class
    /// by value (`RC6-03-P3-04`).
    #[must_use]
    pub fn class_good(&self, class_id: &str) -> Option<&GoodSpec> {
        let list = self.by_class.get(class_id)?;
        let eligible: Vec<usize> = list
            .iter()
            .copied()
            .filter(|&idx| {
                self.goods
                    .get(idx)
                    .is_some_and(|g| !self.is_breakthrough_main_herb(&g.template_id))
            })
            .collect();
        let chosen = if eligible.is_empty() {
            return None;
        } else {
            eligible[(eligible.len() - 1) / 2]
        };
        self.goods.get(chosen)
    }

    /// The good with template `template_id`.
    #[must_use]
    pub fn good(&self, template_id: &str) -> Option<&GoodSpec> {
        self.goods.get(*self.by_template.get(template_id)?)
    }

    /// True iff `template_id` is a permanent `max_uses > 0` pill recipe.
    #[must_use]
    pub fn is_permanent_pill(&self, template_id: &str) -> bool {
        self.permanent_pill_ids
            .get(template_id)
            .copied()
            .unwrap_or(false)
    }

    /// True iff `template_id` is a permanent `max_uses > 0` OR breakthrough pill recipe.
    #[must_use]
    pub fn is_permanent_or_breakthrough_pill(&self, template_id: &str) -> bool {
        self.non_fungible_pill_ids
            .get(template_id)
            .copied()
            .unwrap_or(false)
    }

    /// True iff `template_id` is a breakthrough recipe's main herb (never sold in bulk market shelves).
    #[must_use]
    pub fn is_breakthrough_main_herb(&self, template_id: &str) -> bool {
        self.breakthrough_main_herbs
            .get(template_id)
            .copied()
            .unwrap_or(false)
    }

    /// Authored recipe price for `template_id` (including excluded pills).
    #[must_use]
    pub fn pill_price(&self, template_id: &str) -> Option<f64> {
        self.pill_prices.get(template_id).copied()
    }

    /// True iff `named_id` is unique according to `items_named` / `items_artifacts`.
    #[must_use]
    pub fn is_named_unique(&self, named_id: &str) -> bool {
        self.named_unique.get(named_id).copied().unwrap_or(false)
    }

    /// Set ID owning `named_id`, if any.
    #[must_use]
    pub fn named_set_of(&self, named_id: &str) -> Option<&str> {
        self.named_set.get(named_id).map(String::as_str)
    }

    /// Base value for artifact base `base_id`.
    #[must_use]
    pub fn artifact_base_value(&self, base_id: &str) -> Option<f64> {
        self.artifact_base_values.get(base_id).copied()
    }

    /// Value scale for artifact tier `tier`.
    #[must_use]
    pub fn artifact_tier_scale(&self, tier: i64) -> f64 {
        self.artifact_tier_scales
            .get(tier.max(0) as usize)
            .copied()
            .unwrap_or(1.0)
    }

    /// Value multiplier for artifact grade `grade`.
    #[must_use]
    pub fn artifact_grade_mult(&self, grade: i64) -> f64 {
        self.artifact_grade_mults
            .get(grade.max(0) as usize)
            .copied()
            .unwrap_or(1.0)
    }

    /// Raw class IDs that at least one real good belongs to, sorted.
    #[must_use]
    pub fn raw_classes(&self) -> Vec<String> {
        let mut out: Vec<String> = self
            .by_class
            .keys()
            .filter(|c| is_raw_class(c))
            .cloned()
            .collect();
        out.sort();
        out
    }

    /// Rolled baseline combat stats for artifact `(base_id, tier, grade)`.
    #[must_use]
    pub fn artifact_combat_stats(
        &self,
        base_id: &str,
        tier: i64,
        grade: i64,
    ) -> Option<ArtifactCombatStats> {
        self.artifact_meta.combat_stats(base_id, tier, grade)
    }

    /// Recipe value-add ratio `mu = out / in` for crafted class `class_id` (default `1.0`).
    #[must_use]
    pub fn crafted_mu(&self, class_id: &str) -> f64 {
        self.crafted_mu.get(class_id).copied().unwrap_or(1.0)
    }

    /// Reference unit value for `class_id` (Tier-1 shelf good, else macro crafted `v_ref`).
    #[must_use]
    pub fn class_unit_value(&self, class_id: &str) -> Option<f64> {
        self.class_good(class_id)
            .map(|g| g.unit_value)
            .or_else(|| self.macro_crafted_vref.get(class_id).copied())
    }

    /// Crafted class IDs (`pill*`, `talisman*`, `artifact*`) present in the catalogue, sorted.
    #[must_use]
    pub fn crafted_classes(&self) -> Vec<String> {
        let mut out: Vec<String> = self
            .by_class
            .keys()
            .chain(self.macro_crafted_vref.keys())
            .filter(|c| is_crafted_class(c))
            .cloned()
            .collect();
        out.sort();
        out.dedup();
        out
    }

    /// True when no good is known.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.goods.is_empty()
    }
}

/// Seeds the process-wide goods catalogue.
pub(super) fn init_goods_from_gd(gd: &GameData) {
    let cat = GoodsCatalogue::from_game_data(gd);
    if !cat.is_empty() {
        let _ = GOODS_CACHE.set(cat);
    }
}

/// The catalogue seeded by [`super::init_economy_from_gd`], if any.
#[must_use]
pub fn goods_catalogue() -> Option<&'static GoodsCatalogue> {
    GOODS_CACHE.get()
}

/// Real base value of one unit of `class_id`, when the catalogue knows the class.
#[must_use]
pub fn class_unit_value(class_id: &str) -> Option<f64> {
    goods_catalogue()?.class_unit_value(class_id)
}

/// Template ID of an item (`template_id`, falling back to a string `template`).
#[must_use]
pub fn item_template(it: &ItemRecord) -> &str {
    it.template_id
        .as_deref()
        .or_else(|| it.template.as_ref().and_then(Value::as_str))
        .unwrap_or("")
}

/// Market class an owned item trades in (`""` for goods without a class, which trade at
/// their own value and never touch market stock).
#[must_use]
pub fn item_class_key(it: &ItemRecord) -> String {
    let tpl = item_template(it);
    if tpl == SPIRIT_STONE_ORE || it.is_phu_bao == Some(true) {
        return String::new();
    }
    let kind = it.kind.as_deref().unwrap_or("");
    if kind == "pill" && goods_catalogue().is_some_and(|c| c.is_permanent_or_breakthrough_pill(tpl))
    {
        return String::new();
    }
    if let Some(mc) = it
        .extras
        .get("market_class")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        return mc.to_owned();
    }
    let value = super::market_eval::item_base_value(it).unwrap_or(1.0);
    let edges = goods_catalogue().map_or(&FALLBACK_BAND_EDGES[..], |c| c.band_edges.as_slice());
    match kind {
        "artifact" => format!("artifact{}", tier_of_value(edges, value).max(2)),
        "talisman" => format!("talisman{}", (it.tier.unwrap_or(0) + 1).clamp(1, 4)),
        "pill" => goods_catalogue().and_then(|c| c.good(tpl)).map_or_else(
            || format!("pill{}", tier_of_value(edges, value)),
            |g| g.class_id.clone(),
        ),
        "herb" | "material" | "ore" | "beast" | "special" | "beast_material" => {
            if let Some(g) = goods_catalogue().and_then(|c| c.good(tpl)) {
                return g.class_id.clone();
            }
            if kind == "material" || kind == "beast_material" {
                return crate::provinces::provinces_season::classify_good_class_id(tpl);
            }
            let band = band_of(it.rarity.unwrap_or(1).clamp(1, 6) as u32);
            format!("{kind}{band}")
        }
        _ => String::new(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pill_band_boundary_is_strict_less_than() {
        let edges = FALLBACK_BAND_EDGES;
        assert_eq!(tier_of_value(&edges, 20.0), 1);
        assert_eq!(tier_of_value(&edges, 21.0), 2);
        assert_eq!(tier_of_value(&edges, 150.0), 2);
        assert_eq!(tier_of_value(&edges, 151.0), 3);
    }
}
