//! Helper loaders and market-class normalization extracted from `goods.rs` (`<= 780` LOC).

use serde_json::Value;
use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, MarketRecord};

use super::goods::{CuratedPools, class_unit_value, goods_catalogue, is_crafted_class};
use super::world_economy::kind_of_class;

/// Baseline combat & catalog metadata for one artifact base from `items_artifacts.json`.
#[derive(Debug, Clone, PartialEq)]
pub struct ArtifactBaseMeta {
    /// Base attack value before tier/grade scaling.
    pub attack: f64,
    /// Base defense value before tier/grade scaling.
    pub defense: f64,
    /// Authored damage type (`"Physical"`, `"Force"`, `"Lightning"`, ...).
    pub damage_type: String,
    /// Authored base weight (`>= 1`).
    pub weight: i64,
}

/// Rolled baseline combat stats for a common bulk-bought artifact (`item_factory.gd:400-445`).
#[derive(Debug, Clone, PartialEq)]
pub struct ArtifactCombatStats {
    /// Scaled attack (`base.attack * grade.power_mult * tier.power_scale`).
    pub attack: f64,
    /// Scaled defense (`base.defense * grade.power_mult * tier.power_scale`).
    pub defense: f64,
    /// Authored damage type.
    pub damage_type: String,
    /// Authored base weight.
    pub weight: i64,
}

/// Metadata for one artifact affix loaded from `items_artifacts.json`.
#[derive(Debug, Clone)]
pub(super) struct ArtifactAffixMeta {
    pub(super) id: String,
    pub(super) word: String,
    pub(super) stat: String,
    pub(super) min: f64,
    pub(super) max: f64,
    pub(super) weight: f64,
    pub(super) element_bound: bool,
    pub(super) exclude_roles: Vec<String>,
    pub(super) scope: Vec<String>,
}

/// Lookup table of artifact base stats, affixes, and masterwork art pools from `GameData`.
#[derive(Debug, Default, Clone)]
pub(super) struct ArtifactMetaTable {
    bases: OrdMap<String, ArtifactBaseMeta>,
    pub(super) base_roles: OrdMap<String, Vec<String>>,
    tier_power_scales: Vec<f64>,
    grade_power_mults: Vec<f64>,
    pub(super) grade_affix_counts: Vec<usize>,
    pub(super) affix_tier_scale: Vec<f64>,
    pub(super) element_chance: f64,
    pub(super) element_cycle: Vec<String>,
    pub(super) affixes: Vec<ArtifactAffixMeta>,
    pub(super) elem_to_engine: OrdMap<String, String>,
    pub(super) authored_arts: Vec<(String, String, Vec<String>)>,
    pub(super) common_arts: Vec<(String, String, Vec<String>)>,
}

fn str_list(dv: Option<&DataVal>) -> Vec<String> {
    dv.and_then(DataVal::as_list)
        .map(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

impl ArtifactMetaTable {
    pub(super) fn from_game_data(gd: &GameData) -> Self {
        let mut bases = OrdMap::new();
        let mut base_roles = OrdMap::new();
        for b in &gd.items_artifacts.bases {
            let Some(id) = b.get("id").and_then(DataVal::as_str) else {
                continue;
            };
            bases.insert(
                id.to_owned(),
                ArtifactBaseMeta {
                    attack: b.get("attack").and_then(DataVal::as_f64).unwrap_or(0.0),
                    defense: b.get("defense").and_then(DataVal::as_f64).unwrap_or(0.0),
                    damage_type: b
                        .get("damage_type")
                        .and_then(DataVal::as_str)
                        .filter(|s| !s.is_empty())
                        .unwrap_or("Physical")
                        .to_owned(),
                    weight: b
                        .get("weight")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(1)
                        .max(1),
                },
            );
            base_roles.insert(id.to_owned(), str_list(b.get("roles")));
        }
        let tier_power_scales = gd
            .items_artifacts
            .tiers
            .iter()
            .map(|r| {
                r.get("power_scale")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(1.0)
            })
            .collect();
        let grade_power_mults = gd
            .items_artifacts
            .grades
            .iter()
            .map(|r| r.get("power_mult").and_then(DataVal::as_f64).unwrap_or(1.0))
            .collect();
        let grade_affix_counts = gd
            .items_artifacts
            .grades
            .iter()
            .enumerate()
            .map(|(i, r)| {
                r.get("affixes")
                    .and_then(DataVal::as_i64)
                    .map_or(i.min(4), |n| n.max(0) as usize)
            })
            .collect();
        let element_cycle = if gd.character_elements.cycle.is_empty() {
            ["moc", "hoa", "tho", "kim", "thuy"]
                .iter()
                .map(|s| (*s).to_owned())
                .collect()
        } else {
            gd.character_elements.cycle.clone()
        };
        let affixes = gd
            .items_artifacts
            .affixes
            .iter()
            .map(|a| {
                let txt = |k: &str| a.get(k).and_then(DataVal::as_str).unwrap_or("").to_owned();
                let min = a.get("min").and_then(DataVal::as_f64).unwrap_or(0.0);
                ArtifactAffixMeta {
                    id: txt("id"),
                    word: txt("word"),
                    stat: txt("stat"),
                    min,
                    max: a.get("max").and_then(DataVal::as_f64).unwrap_or(min),
                    weight: a.get("weight").and_then(DataVal::as_f64).unwrap_or(1.0),
                    element_bound: a
                        .get("element_bound")
                        .and_then(DataVal::as_bool)
                        .unwrap_or(false),
                    exclude_roles: str_list(a.get("exclude_roles")),
                    scope: str_list(a.get("scope")),
                }
            })
            .collect();
        let mut authored_arts = Vec::new();
        let mut common_arts = Vec::new();
        for (_, k, art) in gd.combat_arts.iter() {
            match art.fields.get("source").and_then(DataVal::as_str) {
                Some("part_authored") => {
                    authored_arts.push((k.to_owned(), art.element.clone(), art.tags.clone()))
                }
                Some("part_common") => {
                    common_arts.push((k.to_owned(), art.element.clone(), art.tags.clone()))
                }
                _ => {}
            }
        }
        authored_arts.sort_by(|a, b| a.0.cmp(&b.0));
        common_arts.sort_by(|a, b| a.0.cmp(&b.0));
        Self {
            bases,
            base_roles,
            tier_power_scales,
            grade_power_mults,
            grade_affix_counts,
            affix_tier_scale: gd.items_artifacts.affix_tier_scale.clone(),
            element_chance: if gd.items_artifacts.element_chance > 0.0 {
                gd.items_artifacts.element_chance
            } else {
                0.6
            },
            element_cycle,
            affixes,
            elem_to_engine: gd.combat_engine.elem_type.clone(),
            authored_arts,
            common_arts,
        }
    }

    pub(super) fn combat_stats(
        &self,
        base_id: &str,
        tier: i64,
        grade: i64,
    ) -> Option<ArtifactCombatStats> {
        let meta = self.bases.get(base_id)?;
        let t_scale = self
            .tier_power_scales
            .get(tier.max(0) as usize)
            .copied()
            .unwrap_or(1.0);
        let g_mult = self
            .grade_power_mults
            .get(grade.max(0) as usize)
            .copied()
            .unwrap_or(1.0);
        let scale = t_scale * g_mult;
        Some(ArtifactCombatStats {
            attack: meta.attack * scale,
            defense: meta.defense * scale,
            damage_type: meta.damage_type.clone(),
            weight: meta.weight,
        })
    }

    pub(super) fn masterwork_art_pool(
        &self,
        base_id: &str,
        elem: &str,
        grade: usize,
    ) -> Vec<String> {
        if grade < 3 || (self.authored_arts.is_empty() && self.common_arts.is_empty()) {
            return Vec::new();
        }
        let eng = self.elem_to_engine.get(elem).map_or(elem, String::as_str);
        let build_pool = |by_el: bool| -> Vec<(&str, &[String])> {
            let mut p = collect_art_refs(&self.authored_arts, eng, by_el);
            if grade == 3 {
                p.extend(collect_art_refs(&self.common_arts, eng, by_el));
                p.sort_by(|a, b| a.0.cmp(b.0));
                p.dedup_by(|a, b| a.0 == b.0);
            }
            p
        };
        let elem_pool = build_pool(true);
        let want = masterwork_base_tags(base_id);
        let filter_tags = |src: &[(&str, &[String])]| -> Vec<String> {
            src.iter()
                .filter(|(_, tags)| {
                    want.iter()
                        .any(|w| tags.iter().any(|t| t.eq_ignore_ascii_case(w)))
                })
                .map(|(id, _)| (*id).to_owned())
                .collect()
        };
        if !want.is_empty() {
            let matched = filter_tags(&elem_pool);
            if !matched.is_empty() {
                return matched;
            }
            let cross = filter_tags(&build_pool(false));
            if !cross.is_empty() {
                return cross;
            }
        }
        elem_pool.into_iter().map(|(id, _)| id.to_owned()).collect()
    }
}

fn collect_art_refs<'a>(
    src: &'a [(String, String, Vec<String>)],
    eng: &str,
    by_el: bool,
) -> Vec<(&'a str, &'a [String])> {
    let mut out: Vec<(&'a str, &'a [String])> = src
        .iter()
        .filter(|(_, el, _)| !by_el || eng.is_empty() || el.is_empty() || el == eng)
        .map(|(id, _, tags)| (id.as_str(), tags.as_slice()))
        .collect();
    if out.is_empty() && by_el && !eng.is_empty() {
        out = src
            .iter()
            .map(|(id, _, tags)| (id.as_str(), tags.as_slice()))
            .collect();
    }
    out
}

fn masterwork_base_tags(base_id: &str) -> &'static [&'static str] {
    match base_id {
        "phi_kiem" => &["sword"],
        "thuong" => &["spear", "pierce"],
        "mao" => &["spear", "pierce", "harpoon"],
        "cung" => &["bow", "pierce"],
        "con" => &["staff"],
        "sao_do" => &["staff", "pole", "wave"],
        "phu" => &["heavy", "saber", "sabre"],
        "bua_ren" => &["heavy", "hammer", "slam", "quench"],
        "keo_cat" => &["sword", "cut", "saber", "sabre"],
        "cham" | "tien_tieu" => &["needle", "pierce", "quick"],
        "lac_thiet" => &["heavy", "strike", "fire"],
        "an" => &["seal", "heavy"],
        "but_long" => &["seal", "talisman"],
        "ban_tinh" => &["formation", "coin", "control"],
        "ky" => &["formation", "field"],
        "co" => &["formation", "song", "bell"],
        "cam" => &["song", "echo"],
        "chuong_rong" => &["bell", "song", "soul"],
        "phien" => &["fan", "wind", "quick"],
        "quat_so" => &["fan", "wind", "seal"],
        "chuong" => &["bell", "ward"],
        "thuan" => &["ward", "body", "stance"],
        "giap" => &["ward", "body", "mantle"],
        "dao_bao" => &["ward", "body", "mantle", "cleanse"],
        "ho_lo" => &["heal", "pill", "cleanse", "buff"],
        "kinh" => &["ward", "soul", "light", "quang"],
        "huong_lo" => &["soul", "smoke", "heal", "cleanse"],
        "dang" => &["soul", "fire", "light", "ward"],
        "loi_truong" => &["lightning", "thunder", "bolt"],
        "nhan" => &["buff", "ward", "quick"],
        "ngoc_boi" => &["ward", "cleanse", "heal", "buff"],
        _ => &[],
    }
}

/// Computes median macro `v_ref` per canonical `artifact2..6` (`t_idx + 2`) across all tiers ×
/// grades × bases (`IC-W18-M2-01`, `RC19-3A-04`), excluding phantom `artifact1`.
pub(super) fn build_macro_artifact_vref(
    gd: &GameData,
    tiers: &[f64],
    grades: &[f64],
) -> OrdMap<String, f64> {
    let mut grouped: OrdMap<String, Vec<(f64, String)>> = OrdMap::new();
    for (t_idx, t_mult) in tiers.iter().enumerate() {
        let cid = format!("artifact{}", t_idx + 2);
        for g_mult in grades {
            for b in &gd.items_artifacts.bases {
                let Some(id) = b.get("id").and_then(DataVal::as_str) else {
                    continue;
                };
                let base = b.get("base_value").and_then(DataVal::as_f64).unwrap_or(1.0);
                let value = (base * t_mult * g_mult).max(1.0);
                match grouped.get_mut(&cid) {
                    Some(v) => v.push((value, id.to_owned())),
                    None => {
                        grouped.insert(cid.clone(), vec![(value, id.to_owned())]);
                    }
                }
            }
        }
    }
    let mut out = OrdMap::new();
    for (cid, rows) in grouped.iter_mut() {
        if rows.is_empty() {
            continue;
        }
        rows.sort_by(|a, b| a.0.total_cmp(&b.0).then_with(|| a.1.cmp(&b.1)));
        let mid = (rows.len() - 1) / 2;
        out.insert(cid.clone(), rows[mid].0);
    }
    out
}

/// Computes per-crafted-class recipe value-add ratio `mu = sum(out) / sum(in)` matching oracle
/// `craft_economy.gd:350-455` (`RC19-3A-05`).
pub(super) fn build_crafted_mu(gd: &GameData, band_edges: &[i32]) -> OrdMap<String, f64> {
    let mut out: OrdMap<String, f64> = OrdMap::new();
    // 1. Pills: share-weighted harmonic mean equals `sum(out_r) / sum(in_r)`.
    let herb_defs = sim_rules::crafting::herbs::herb_defs_from_gd(gd);
    let herb_params = sim_rules::crafting::herbs::herb_equiv_params_from_gd(gd);
    let mut pill_totals: OrdMap<String, (f64, f64)> = OrdMap::new();
    for (_, _, r) in gd.items_recipes.recipes.iter() {
        let tier = 1 + band_edges
            .iter()
            .filter(|&&e| f64::from(e) < r.price)
            .count() as i64;
        let cid = format!("pill{tier}");
        let r_out = r.price.max(1.0) * f64::from(r.yield_count.max(1));
        let mut r_in = 0.0_f64;
        for ing in &r.ingredients {
            if let Some(hid) = ing
                .extra
                .get("herb")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
            {
                let qty = ing
                    .extra
                    .get("qty")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(1.0);
                let min_age = ing
                    .extra
                    .get("min_age")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(1.0);
                let hv = herb_defs.get(hid).map_or(1.0, |h| {
                    sim_rules::crafting::herbs::value_at(h, min_age, herb_params)
                });
                r_in += qty * hv;
            } else {
                r_in += ing.value.max(0.0);
            }
        }
        let (po, pi) = pill_totals.get(&cid).copied().unwrap_or((0.0, 0.0));
        pill_totals.insert(cid, (po + r_out, pi + r_in));
    }
    for (cid, &(o, i)) in pill_totals.iter() {
        if o > 0.0 && i > 0.0 {
            out.insert(cid.clone(), o / i);
        }
    }
    // 2. Talismans: `ref_batch_base * talisman_value_scale[ti] / V_mat_talisman[ti]`.
    let v_mat_t = f64_list(gd.crafting_talismans.config.get("V_mat_talisman"));
    let val_sc_t = f64_list(gd.crafting_talismans.config.get("talisman_value_scale"));
    if !v_mat_t.is_empty() && !val_sc_t.is_empty() {
        let mut ref_batch = 0.0_f64;
        for (_, _, td) in gd.crafting_talismans.talismans.iter() {
            let mode = td
                .fields
                .get("tier_mode")
                .and_then(DataVal::as_str)
                .unwrap_or("scaled");
            if mode == "scaled" {
                let bv = td
                    .fields
                    .get("base_value")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0);
                let yb = td
                    .fields
                    .get("yield_base")
                    .or_else(|| td.fields.get("yield"))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0);
                if bv > 0.0 && yb > 0.0 {
                    ref_batch = bv * yb;
                    break;
                }
            }
        }
        if ref_batch <= 0.0 {
            ref_batch = 24.0;
        }
        for ti in 0..4.min(v_mat_t.len()).min(val_sc_t.len()) {
            let in_v = v_mat_t[ti].max(1.0);
            out.insert(
                format!("talisman{}", ti + 1),
                ref_batch * val_sc_t[ti] / in_v,
            );
        }
    }
    // 3. Artifacts (`artifact2..6`): `base_mean * (gv / gw) * tiers[ti].value_scale / v_mat[ti]`.
    let v_mat_r = f64_list(gd.crafting_refining.config.get("v_mat"));
    if !v_mat_r.is_empty() && !gd.items_artifacts.bases.is_empty() {
        let base_mean = gd
            .items_artifacts
            .bases
            .iter()
            .map(|b| b.get("base_value").and_then(DataVal::as_f64).unwrap_or(1.0))
            .sum::<f64>()
            / (gd.items_artifacts.bases.len() as f64);
        let (gw, gv) = gd
            .items_artifacts
            .grades
            .iter()
            .fold((0.0, 0.0), |(w, v), g| {
                let wt = g.get("weight").and_then(DataVal::as_f64).unwrap_or(1.0);
                let vm = g.get("value_mult").and_then(DataVal::as_f64).unwrap_or(1.0);
                (w + wt, v + wt * vm)
            });
        let g_factor = gv / gw.max(1e-9);
        for (ti, &in_v) in v_mat_r.iter().enumerate() {
            let t_sc = gd
                .items_artifacts
                .tiers
                .get(ti)
                .and_then(|t| t.get("value_scale"))
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0);
            let out_v = base_mean * g_factor * t_sc;
            out.insert(format!("artifact{}", ti + 2), out_v / in_v.max(1e-9));
        }
    }
    out
}

/// Authored Phù Bảo pricing and charge parameters loaded from `crafting_talismans.json`.
#[derive(Debug, Clone)]
pub struct PhuBaoCuratedCfg {
    /// Base value per tier scale unit (`crafting_talismans.json:phu_bao.base_value`, default `60`).
    pub base_value: f64,
    /// Full charge count (`crafting_talismans.json:phu_bao.charges`, default `3`).
    pub charges: f64,
    /// Default loot/curated L4 sealing points (`crafting_talismans.json:phu_bao.default_loot_l4_pts`).
    pub default_loot_l4_pts: i64,
    /// Tier value scale array (`crafting_talismans.json:talisman_value_scale`).
    pub talisman_value_scale: Vec<f64>,
    /// Authored Phù Bảo pattern prices for T2/T3/T4 (`crafting_talismans.json:phu_bao_pattern_values`).
    pub phu_bao_pattern_values: Vec<f64>,
    /// Authored regular talisman pattern prices by rarity (`2..=5`).
    pub pattern_base_values_by_rarity: Vec<f64>,
}

impl Default for PhuBaoCuratedCfg {
    fn default() -> Self {
        Self {
            base_value: 60.0,
            charges: 3.0,
            default_loot_l4_pts: 15,
            talisman_value_scale: vec![1.0, 6.0, 35.0, 200.0, 1200.0],
            phu_bao_pattern_values: vec![2_400.0, 6_000.0, 12_000.0],
            pattern_base_values_by_rarity: vec![150.0, 600.0, 2_400.0, 9_000.0],
        }
    }
}

impl CuratedPools {
    /// Returns the authored 1-indexed base value for a spirit beast egg of `rarity` (`1..=5`).
    #[must_use]
    pub fn egg_value_for_rarity(&self, rarity: i64) -> f64 {
        const FALLBACK: [f64; 5] = [120.0, 450.0, 2200.0, 12_000.0, 45_000.0];
        let vals: &[f64] = if self.egg_value_by_rarity.is_empty() {
            &FALLBACK
        } else {
            &self.egg_value_by_rarity
        };
        let idx = (rarity.max(1) as usize)
            .saturating_sub(1)
            .min(vals.len() - 1);
        vals[idx]
    }

    /// Returns the authored 0-indexed base value for a spirit insect brood of `tier` (`0..=4`).
    #[must_use]
    pub fn brood_value_for_tier(&self, tier: i64) -> f64 {
        const FALLBACK: [f64; 5] = [120.0, 500.0, 2600.0, 15_000.0, 60_000.0];
        let vals: &[f64] = if self.brood_value_by_tier.is_empty() {
            &FALLBACK
        } else {
            &self.brood_value_by_tier
        };
        let idx = (tier.max(0) as usize).min(vals.len() - 1);
        vals[idx]
    }

    /// Returns the authored full-charge Phù Bảo value for `tier` (`item_factory.gd:2102`:
    /// `round(base_value * scale[tier]) * max_charges`, yielding `6,300 LT` T2 / `36,000 LT` T3).
    #[must_use]
    pub fn phu_bao_value(&self, tier: i64) -> f64 {
        let cfg = &self.phu_bao_config;
        let idx = (tier.max(0) as usize).min(cfg.talisman_value_scale.len().saturating_sub(1));
        let scale = cfg
            .talisman_value_scale
            .get(idx)
            .copied()
            .unwrap_or(if tier >= 3 { 200.0 } else { 35.0 });
        let max_c = cfg.charges.max(1.0);
        (gmath::floori(cfg.base_value * scale + 0.5).max(1) as f64) * max_c
    }

    /// Returns the authored talisman pattern value from `phu_bao_pattern_values` (`2,400 / 6,000 / 12,000`)
    /// or `pattern_base_values_by_rarity` (`150 / 600 / 2,400 / 9,000`).
    #[must_use]
    pub fn phu_bao_pattern_value(&self, tier_hint: i64, rarity: i64, is_pb: bool) -> f64 {
        let cfg = &self.phu_bao_config;
        if is_pb {
            let idx = (tier_hint - 2).max(0) as usize;
            cfg.phu_bao_pattern_values
                .get(idx)
                .or_else(|| cfg.phu_bao_pattern_values.last())
                .copied()
                .unwrap_or(2_400.0)
        } else {
            let idx = (rarity - 2).max(0) as usize;
            cfg.pattern_base_values_by_rarity
                .get(idx)
                .or_else(|| cfg.pattern_base_values_by_rarity.last())
                .copied()
                .unwrap_or(600.0)
        }
    }
}

fn canonical_five_element(raw: &str) -> Option<&'static str> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "kim" | "metal" => Some("kim"),
        "moc" | "wood" => Some("moc"),
        "thuy" | "water" => Some("thuy"),
        "hoa" | "fire" => Some("hoa"),
        "tho" | "earth" => Some("tho"),
        _ => None,
    }
}

/// Loads top-level `crafting_talismans.json:phu_bao` config, pattern price tables, and
/// 5-element eligible sealed combat arts from `gd.combat_arts` (`RC17-3A-02`).
pub(super) fn load_phu_bao_pools(curated: &mut CuratedPools, gd: &GameData) {
    let mut pb_cfg = PhuBaoCuratedCfg::default();
    let cfg_map = &gd.crafting_talismans.config;
    if let Some(DataVal::Map(pb)) = cfg_map.get("phu_bao") {
        if let Some(bv) = pb.get("base_value").and_then(DataVal::as_f64)
            && bv > 0.0
        {
            pb_cfg.base_value = bv;
        }
        if let Some(ch) = pb.get("charges").and_then(DataVal::as_f64)
            && ch >= 1.0
        {
            pb_cfg.charges = ch;
        }
        if let Some(l4) = pb.get("default_loot_l4_pts").and_then(DataVal::as_i64)
            && l4 >= 0
        {
            pb_cfg.default_loot_l4_pts = l4;
        }
    }
    let scales = f64_list(cfg_map.get("talisman_value_scale"));
    if !scales.is_empty() {
        pb_cfg.talisman_value_scale = scales;
    }
    let pb_pat_vals = f64_list(cfg_map.get("phu_bao_pattern_values"));
    if !pb_pat_vals.is_empty() {
        pb_cfg.phu_bao_pattern_values = pb_pat_vals;
    }
    let pat_rar_vals = f64_list(cfg_map.get("pattern_base_values_by_rarity"));
    if !pat_rar_vals.is_empty() {
        pb_cfg.pattern_base_values_by_rarity = pat_rar_vals;
    }
    if curated.phu_bao_templates.is_empty() && cfg_map.contains_key("phu_bao") {
        curated.phu_bao_templates.push((
            "phu_bao".to_owned(),
            "Phù Bảo".to_owned(),
            pb_cfg.base_value,
            pb_cfg.charges,
        ));
    }
    curated.phu_bao_config = pb_cfg;

    let mut seal_arts: Vec<(String, String, String)> = Vec::new();
    for (_, _, art) in gd.combat_arts.iter() {
        if art.id.is_empty() {
            continue;
        }
        let Some(elem) = canonical_five_element(&art.element) else {
            continue;
        };
        let display = if art.name.is_empty() {
            art.id.clone()
        } else {
            art.name.clone()
        };
        seal_arts.push((art.id.clone(), display, elem.to_owned()));
    }
    seal_arts.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.2.cmp(&b.2)));
    curated.phu_bao_seal_arts = seal_arts;
}

pub(super) fn load_creature_pool(
    cfg: &OrdMap<String, DataVal>,
    keys: &[&str],
    level_key: &str,
    default_level: i64,
    values: &[f64],
    default_value: f64,
    one_based_index: bool,
) -> Vec<(String, String, i64, f64)> {
    for k in keys {
        let Some(DataVal::Map(m)) = cfg.get(&(*k).to_owned()) else {
            continue;
        };
        let mut out = Vec::with_capacity(m.len());
        for (sp, dv) in m.iter() {
            let name = dv
                .get("name")
                .and_then(DataVal::as_str)
                .unwrap_or(sp)
                .to_owned();
            let lv = dv
                .get(level_key)
                .and_then(DataVal::as_i64)
                .unwrap_or(default_level)
                .max(i64::from(one_based_index));
            let idx = if one_based_index {
                (lv as usize).saturating_sub(1)
            } else {
                lv.max(0) as usize
            };
            let val = values
                .get(idx)
                .copied()
                .or_else(|| values.last().copied())
                .unwrap_or(default_value);
            out.push((sp.clone(), name, lv, val));
        }
        if !out.is_empty() {
            return out;
        }
    }
    Vec::new()
}

/// Loads creature pools and Phù Bảo pools, then sorts all curated pools deterministically.
pub(super) fn finalize_curated_pools(curated: &mut CuratedPools, gd: &GameData) {
    let egg_vals = f64_list(gd.creatures_linh_thu.config.get("egg_value_by_rarity"));
    curated.egg_value_by_rarity = egg_vals.clone();
    curated.beast_eggs = load_creature_pool(
        &gd.creatures_linh_thu.config,
        &["beast_families", "species", "beasts", "catalogue"],
        "rarity",
        3,
        &egg_vals,
        2200.0,
        true,
    );
    let brood_vals = f64_list(gd.creatures_linh_trung.config.get("brood_value_by_tier"));
    curated.brood_value_by_tier = brood_vals.clone();
    curated.insect_broods = load_creature_pool(
        &gd.creatures_linh_trung.config,
        &["species", "insects", "colonies", "catalogue"],
        "tier",
        1,
        &brood_vals,
        500.0,
        false,
    );
    load_phu_bao_pools(curated, gd);
    curated.artifact_bases.sort_by(|a, b| a.0.cmp(&b.0));
    curated.diagram_manuals.sort_by(|a, b| a.0.cmp(&b.0));
    curated.blueprints.sort_by(|a, b| a.0.cmp(&b.0));
    curated.talisman_patterns.sort_by(|a, b| a.0.cmp(&b.0));
    curated.phu_bao_templates.sort_by(|a, b| a.0.cmp(&b.0));
    curated.permanent_pills.sort_by(|a, b| a.0.cmp(&b.0));
    curated.beast_eggs.sort_by(|a, b| a.0.cmp(&b.0));
    curated.insect_broods.sort_by(|a, b| a.0.cmp(&b.0));
    curated.treasures.sort_by(|a, b| a.0.cmp(&b.0));
}

pub(super) fn f64_list(dv: Option<&DataVal>) -> Vec<f64> {
    match dv {
        Some(DataVal::List(items)) => items.iter().filter_map(DataVal::as_f64).collect(),
        _ => Vec::new(),
    }
}

/// Removes crafted classes from `markets["classes"]` (their only home is `markets["crafted"]`)
/// and adds any raw class the catalogue sells that the seed left out.
pub(super) fn normalize_market_classes(m: &mut MarketRecord) -> bool {
    let Some(classes) = m.fields.get_mut("classes").and_then(Value::as_object_mut) else {
        return false;
    };
    let shadows: Vec<String> = classes
        .keys()
        .filter(|c| is_crafted_class(c))
        .cloned()
        .collect();
    for c in &shadows {
        classes.remove(c);
    }
    let mut grew = false;
    if let Some(cat) = goods_catalogue() {
        for cid in cat.raw_classes() {
            if !classes.contains_key(&cid) {
                let kind = kind_of_class(&cid);
                classes.insert(
                    cid,
                    serde_json::json!({"kind": kind, "p": 1.0, "s": 0.0, "bs": 0.0, "d_scale": 1.0}),
                );
                grew = true;
            }
        }
    }
    for (cid, cv) in classes.iter_mut() {
        if let (Some(v), Some(obj)) = (class_unit_value(cid), cv.as_object_mut()) {
            obj.insert("v_ref".to_owned(), serde_json::json!(v));
        }
    }
    grew
}
