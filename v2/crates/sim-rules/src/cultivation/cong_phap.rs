//! Pure cultivation technique (`CongPhap`) slotting, mastery scaling, harmony, and bonuses.

use sim_core::gmath;
use sim_data::{DataVal, GameData, PersonRecord};

use crate::character::linh_can::{LinhCan, element_cycle, variant_parents};

/// Configuration parameters for `CongPhap` formulas (defaults match `items_cong_phap.json`).
#[derive(Debug, Clone, PartialEq)]
pub struct CongPhapConfig {
    /// Comprehension mean (`50.0`).
    pub strength_comp_mean: f64,
    /// Comprehension divisor (`100.0`).
    pub strength_comp_divisor: f64,
    /// Share of comprehension bonus applied to body techniques (`0.5`).
    pub strength_comp_body_share: f64,
    /// Layer depth floor for stat bonuses (`0.5`).
    pub bonus_layer_floor: f64,
    /// Maximum body factor (`2.0`).
    pub body_factor_cap: f64,
    /// Power multiplier with no main technique (`0.5`).
    pub no_tech_power: f64,
    /// Layer depth floor for technique power (`0.5`).
    pub power_layer_floor: f64,
    /// Second main slot speed weight (`0.3`).
    pub second_main_mult: f64,
    /// Harmony neutral factor (`1.0`).
    pub harmony_neutral: f64,
    /// Harmony factor when main generates auxiliary (`1.15`).
    pub harmony_main_generates: f64,
    /// Harmony factor on overcoming clash (`0.8`).
    pub harmony_overcoming: f64,
    /// Tier power multipliers indexed by tier rank (`0..`).
    pub tier_power_mult: Vec<f64>,
    /// Tier speed multipliers indexed by tier rank (`0..`).
    pub tier_speed_mult: Vec<f64>,
    /// Tier max realm index (`0..=4`) indexed by tier rank (`0..`).
    pub tier_max_realm: Vec<i64>,
    /// Technique normalizer (`tech_norm`).
    pub tech_norm: f64,
    /// Layer speed penalty per layer below cap.
    pub layer_speed_penalty: f64,
    /// Minimum layer speed factor.
    pub layer_speed_floor: f64,
    /// Speed multiplier when cultivating beyond a technique's tier max realm.
    pub beyond_realm_mult: f64,
    /// Element-count gains (`1..=5` elements).
    pub count_gain: [f64; 5],
    /// Qi Refining 5-element root gain.
    pub count_gain_qr_5: f64,
}

impl CongPhapConfig {
    /// Builds a [`CongPhapConfig`] from live [`GameData`] (`items_cong_phap.json`).
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let icp = &gd.items_cong_phap;
        if icp.config.is_empty() && icp.tiers.is_empty() {
            return Self::default();
        }
        let d = Self::default();
        let cfg_f = |k: &str, fb: f64| -> f64 {
            icp.config
                .get(&k.to_owned())
                .and_then(DataVal::as_f64)
                .unwrap_or(fb)
        };
        let mut tier_power_mult = Vec::new();
        let mut tier_speed_mult = Vec::new();
        let mut tier_max_realm = Vec::new();
        for t in &icp.tiers {
            tier_power_mult.push(t.get("power_mult").and_then(DataVal::as_f64).unwrap_or(1.0));
            tier_speed_mult.push(t.get("speed_mult").and_then(DataVal::as_f64).unwrap_or(1.0));
            let mr = match t.get("max_realm") {
                Some(DataVal::Int(n)) => *n,
                Some(DataVal::Str(slug)) => gd
                    .realms
                    .iter()
                    .position(|(_, id, _)| id == slug)
                    .map_or(0, |i| i as i64),
                _ => 0,
            };
            tier_max_realm.push(mr);
        }
        if tier_power_mult.is_empty() {
            tier_power_mult = d.tier_power_mult.clone();
            tier_speed_mult = d.tier_speed_mult.clone();
            tier_max_realm = d.tier_max_realm.clone();
        }
        let mut count_gain = d.count_gain;
        if let Some(list) = icp.config.get("count_gain").and_then(DataVal::as_list) {
            for (i, v) in list.iter().take(5).enumerate() {
                if let Some(f) = v.as_f64() {
                    count_gain[i] = f;
                }
            }
        }
        let harmony_neutral = icp
            .harmony
            .get("neutral")
            .copied()
            .unwrap_or(d.harmony_neutral);
        let harmony_main_generates = icp
            .harmony
            .get("main_generates")
            .copied()
            .unwrap_or(d.harmony_main_generates);
        let harmony_overcoming = icp
            .harmony
            .get("overcoming")
            .copied()
            .unwrap_or(d.harmony_overcoming);
        Self {
            strength_comp_mean: cfg_f("strength_comp_mean", d.strength_comp_mean),
            strength_comp_divisor: cfg_f("strength_comp_divisor", d.strength_comp_divisor),
            strength_comp_body_share: cfg_f("strength_comp_body_share", d.strength_comp_body_share),
            bonus_layer_floor: cfg_f("bonus_layer_floor", d.bonus_layer_floor),
            body_factor_cap: cfg_f("body_factor_cap", d.body_factor_cap),
            no_tech_power: cfg_f("no_tech_power", d.no_tech_power),
            power_layer_floor: cfg_f("power_layer_floor", d.power_layer_floor),
            second_main_mult: cfg_f("second_main_mult", d.second_main_mult),
            harmony_neutral,
            harmony_main_generates,
            harmony_overcoming,
            tier_power_mult,
            tier_speed_mult,
            tier_max_realm,
            tech_norm: cfg_f("tech_norm", d.tech_norm),
            layer_speed_penalty: cfg_f("layer_speed_penalty", d.layer_speed_penalty),
            layer_speed_floor: cfg_f("layer_speed_floor", d.layer_speed_floor),
            beyond_realm_mult: cfg_f("beyond_realm_mult", d.beyond_realm_mult),
            count_gain,
            count_gain_qr_5: cfg_f("count_gain_qr_5", d.count_gain_qr_5),
        }
    }
}

impl Default for CongPhapConfig {
    fn default() -> Self {
        Self {
            strength_comp_mean: 50.0,
            strength_comp_divisor: 100.0,
            strength_comp_body_share: 0.5,
            bonus_layer_floor: 0.5,
            body_factor_cap: 2.0,
            no_tech_power: 0.5,
            power_layer_floor: 0.5,
            second_main_mult: 0.3,
            harmony_neutral: 1.0,
            harmony_main_generates: 1.15,
            harmony_overcoming: 0.8,
            tier_power_mult: vec![1.0, 1.25, 1.6, 2.0, 2.5],
            tier_speed_mult: vec![1.0, 1.25, 1.5, 1.85, 2.25],
            tier_max_realm: vec![0, 1, 2, 3, 4],
            tech_norm: 1.0,
            layer_speed_penalty: 0.08,
            layer_speed_floor: 0.4,
            beyond_realm_mult: 0.5,
            count_gain: [1.0, 1.2, 1.4, 1.6, 1.8],
            count_gain_qr_5: 1.0,
        }
    }
}

/// One stat modifier line emitted by a slotted, usable technique.
#[derive(Debug, Clone, PartialEq)]
pub struct CongPhapBonusLine {
    /// Attribution label (`"Công pháp: <name>"`).
    pub source: String,
    /// Stat key slug.
    pub stat: String,
    /// Scaled bonus value.
    pub value: f64,
}

/// Parsed view of one entry in `person.techniques`.
#[derive(Debug, Clone, PartialEq)]
pub struct TechniqueEntryView {
    /// Technique ID key.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Kind (`"main"`, `"body"`, `"secret"`, `"aux"`).
    pub tech_kind: String,
    /// Tier rank (`0..`).
    pub tier: usize,
    /// Current mastered layer (`>= 1`).
    pub layer: i64,
    /// Total layers in this technique (`>= 1`).
    pub layers: i64,
    /// Named element/variant tags.
    pub names: Vec<String>,
    /// True if adapted lineage copy (`-10%` efficiency when bypassing root match).
    pub adapted_copy: bool,
    /// Raw stat bonuses `(stat, value)`.
    pub bonuses: Vec<(String, f64)>,
}

/// Extracts a typed [`TechniqueEntryView`] for `key` from `person.techniques`.
#[must_use]
pub fn technique_entry(person: &PersonRecord, key: &str) -> Option<TechniqueEntryView> {
    let val = person.techniques.get(&key.to_owned())?;
    let def = val.def.as_deref();
    let name = def
        .map(|d| d.name.as_str())
        .filter(|s| !s.is_empty())
        .unwrap_or(key)
        .to_owned();
    let tech_kind = def
        .map(|d| d.tech_kind.as_str())
        .filter(|s| !s.is_empty())
        .unwrap_or("main")
        .to_owned();
    let tier = def.map_or(0, |d| d.tier.max(0) as usize);
    let layer = val.layer.unwrap_or(1).max(1);
    let layers = def.map_or(1, |d| d.layers.max(1));
    let names = def.map(|d| d.names.clone()).unwrap_or_default();
    let adapted_copy = def.is_some_and(|d| d.adapted_copy) || val.adapted_copy.unwrap_or(false);
    let bonuses = def
        .map(|d| {
            d.bonuses
                .iter()
                .filter(|b| !b.stat.is_empty())
                .map(|b| (b.stat.clone(), b.value))
                .collect()
        })
        .unwrap_or_default();
    Some(TechniqueEntryView {
        key: key.to_owned(),
        name,
        tech_kind,
        tier,
        layer,
        layers,
        names,
        adapted_copy,
        bonuses,
    })
}

/// Returns `true` if `entry` is usable by `lc` (neutral, matching root, or `adapted_copy`).
#[must_use]
pub fn usable(lc: &LinhCan, entry: &TechniqueEntryView) -> bool {
    if entry.adapted_copy || entry.names.is_empty() {
        return true;
    }
    entry.names.iter().any(|id| lc.has(id))
}

/// True when `entry` is usable strictly via the `adapted_copy` lineage bypass (`-10%` efficiency).
#[must_use]
pub fn is_adapted_bypass(lc: &LinhCan, entry: &TechniqueEntryView) -> bool {
    entry.adapted_copy && !entry.names.is_empty() && !entry.names.iter().any(|id| lc.has(id))
}

/// Efficiency multiplier (`0.90` on adapted bypass, else `1.0`).
#[must_use]
pub fn efficiency_mult(lc: &LinhCan, entry: &TechniqueEntryView) -> f64 {
    if is_adapted_bypass(lc, entry) {
        0.90
    } else {
        1.0
    }
}

/// Returns the usable main technique entry, if slotted.
#[must_use]
pub fn main_entry(person: &PersonRecord, lc: &LinhCan) -> Option<TechniqueEntryView> {
    let key = person.main_tech.as_deref()?;
    if key.is_empty() {
        return None;
    }
    let entry = technique_entry(person, key)?;
    if usable(lc, &entry) {
        Some(entry)
    } else {
        None
    }
}

/// Returns all slotted technique IDs in canonical order (main, second if main usable, aux).
#[must_use]
pub fn slotted(person: &PersonRecord, lc: &LinhCan) -> Vec<String> {
    let mut out = Vec::new();
    if let Some(m) = person.main_tech.as_deref()
        && !m.is_empty()
    {
        out.push(m.to_owned());
    }
    if let Some(sec) = person.second_tech.as_deref()
        && !sec.is_empty()
        && main_entry(person, lc).is_some()
    {
        out.push(sec.to_owned());
    }
    for aux in &person.aux_tech {
        if !aux.is_empty() {
            out.push(aux.clone());
        }
    }
    out
}

/// Comprehension strength factor (Formulas F).
#[must_use]
pub fn comp_strength(cfg: &CongPhapConfig, comp: f64) -> f64 {
    1.0 + (comp - cfg.strength_comp_mean) / cfg.strength_comp_divisor.max(1e-6)
}

/// Body-technique comprehension strength factor (Formulas F).
#[must_use]
pub fn body_comp_strength(cfg: &CongPhapConfig, comp: f64) -> f64 {
    1.0 + (comp_strength(cfg, comp) - 1.0) * cfg.strength_comp_body_share
}

/// Average effective purity across owned named elements/variants of `entry`.
#[must_use]
pub fn avg_purity(lc: &LinhCan, entry: &TechniqueEntryView) -> f64 {
    if entry.names.is_empty() {
        if entry.tech_kind == "body" {
            return 0.0;
        }
        return lc.strongest_element().map_or(0.0, |el| lc.purity(el));
    }
    let owned: Vec<String> = entry
        .names
        .iter()
        .filter(|id| lc.has(id))
        .cloned()
        .collect();
    if owned.is_empty() {
        if entry.adapted_copy {
            return lc.strongest_element().map_or(0.0, |el| lc.purity(el));
        }
        return 0.0;
    }
    lc.average_purity(&owned)
}

/// Worst elemental harmony multiplier between an auxiliary/secret art and the main technique.
#[must_use]
pub fn harmony(
    gd: &GameData,
    cfg: &CongPhapConfig,
    art_names: &[String],
    main_names: &[String],
) -> f64 {
    let cycle = element_cycle(gd);
    let clen = cycle.len() as i64;
    if clen == 0 {
        return cfg.harmony_neutral;
    }
    let mut worst = f64::INFINITY;
    for a_id in art_names {
        let a_els = harmony_elements(gd, a_id);
        for m_id in main_names {
            let m_els = harmony_elements(gd, m_id);
            for ae in &a_els {
                let Some(ai) = cycle.iter().position(|x| x == ae) else {
                    continue;
                };
                for me in &m_els {
                    let Some(mi) = cycle.iter().position(|x| x == me) else {
                        continue;
                    };
                    let d = gmath::posmod(ai as i64 - mi as i64, clen);
                    let h = if d == 1 {
                        cfg.harmony_main_generates
                    } else if d == 2 || d == 3 {
                        cfg.harmony_overcoming
                    } else {
                        cfg.harmony_neutral
                    };
                    worst = worst.min(h);
                }
            }
        }
    }
    if worst.is_infinite() {
        cfg.harmony_neutral
    } else {
        worst
    }
}

/// Technique power multiplier (Formulas C).
#[must_use]
pub fn tech_power(person: &PersonRecord, lc: &LinhCan, cfg: &CongPhapConfig, comp: f64) -> f64 {
    let Some(me) = main_entry(person, lc) else {
        return cfg.no_tech_power;
    };
    let t_mult = cfg
        .tier_power_mult
        .get(me.tier.min(cfg.tier_power_mult.len().saturating_sub(1)))
        .copied()
        .unwrap_or(1.0);
    let depth = if me.layers <= 1 {
        1.0
    } else {
        ((me.layer - 1) as f64) / ((me.layers - 1) as f64)
    };
    let power = t_mult * (cfg.power_layer_floor + (1.0 - cfg.power_layer_floor) * depth);
    let eff = (power * comp_strength(cfg, comp)).max(cfg.no_tech_power);
    if is_adapted_bypass(lc, &me) {
        (eff * 0.90).max(cfg.no_tech_power)
    } else {
        eff
    }
}

/// Emits all attributed bonus lines from slotted usable techniques (Formulas D).
#[must_use]
pub fn bonus_lines(
    person: &PersonRecord,
    gd: &GameData,
    lc: &LinhCan,
    physique: f64,
    comp: f64,
    cfg: &CongPhapConfig,
) -> Vec<CongPhapBonusLine> {
    let art_strength = comp_strength(cfg, comp);
    let body_strength = body_comp_strength(cfg, comp);
    let main = main_entry(person, lc);
    let main_names: Vec<String> = main.as_ref().map_or_else(Vec::new, |m| m.names.clone());
    let mut out = Vec::new();
    for key in slotted(person, lc) {
        let Some(entry) = technique_entry(person, &key) else {
            continue;
        };
        if !usable(lc, &entry) {
            continue;
        }
        let is_body = entry.tech_kind == "body";
        let depth = if entry.layers <= 1 {
            1.0
        } else {
            ((entry.layer - 1) as f64) / ((entry.layers - 1) as f64)
        };
        let b = cfg.bonus_layer_floor + (1.0 - cfg.bonus_layer_floor) * depth;
        let pur_v = avg_purity(lc, &entry);
        let f = if is_body {
            (0.5 + physique / 100.0).min(cfg.body_factor_cap)
        } else {
            0.5 + pur_v / 100.0
        };
        let h = if entry.tech_kind == "secret" {
            harmony(gd, cfg, &entry.names, &main_names)
        } else {
            1.0
        };
        let eff_m = efficiency_mult(lc, &entry);
        let strength = if is_body { body_strength } else { art_strength };
        let source = format!("Công pháp: {}", entry.name);
        for (stat, val) in &entry.bonuses {
            out.push(CongPhapBonusLine {
                source: source.clone(),
                stat: stat.clone(),
                value: val * b * f * h * strength * eff_m,
            });
        }
    }
    out
}

/// Numeric fast-path emitting `(stat, value)` pairs for slotted usable techniques.
#[must_use]
pub fn add_bonus_mods_numeric(
    person: &PersonRecord,
    gd: &GameData,
    lc: &LinhCan,
    physique: f64,
    comp: f64,
    cfg: &CongPhapConfig,
) -> Vec<(String, f64)> {
    bonus_lines(person, gd, lc, physique, comp, cfg)
        .into_iter()
        .map(|l| (l.stat, l.value))
        .collect()
}

/// Cultivation speed multiplier contributed by the main (and optional second) technique.
#[must_use]
pub fn speed_factor(
    person: &PersonRecord,
    lc: &LinhCan,
    no_cong_phap_mult: f64,
    cfg: &CongPhapConfig,
) -> (f64, String) {
    let best = lc.strongest_element().map_or(0.0, |el| lc.purity(el));
    let crude = no_cong_phap_mult * best.max(1.0) / 100.0;
    let Some(main) = main_entry(person, lc) else {
        return (crude, "No main method (crude)".to_owned());
    };
    let one = tech_one(person, lc, &main, cfg);
    let mut mult = one.max(crude);
    let mut label = if one < crude {
        format!(
            "{} (layer {}/{}) [crude floor]",
            main.name, main.layer, main.layers
        )
    } else {
        format!("{} (layer {}/{})", main.name, main.layer, main.layers)
    };
    if let Some(sec_key) = person.second_tech.as_deref()
        && let Some(sec) = technique_entry(person, sec_key)
        && usable(lc, &sec)
    {
        mult += cfg.second_main_mult * tech_one(person, lc, &sec, cfg);
        label.push_str(&format!(" + {}", sec.name));
    }
    (mult, label)
}

fn tech_one(
    person: &PersonRecord,
    lc: &LinhCan,
    entry: &TechniqueEntryView,
    cfg: &CongPhapConfig,
) -> f64 {
    let r = person.realm_index + 1;
    let max_r = cfg
        .tier_max_realm
        .get(entry.tier.min(cfg.tier_max_realm.len().saturating_sub(1)))
        .copied()
        .unwrap_or(0)
        + 1;
    let cap = (3 * r).min(entry.layers);
    let d = (cap - entry.layer).max(0);
    let l = (1.0 - cfg.layer_speed_penalty * (d as f64)).max(cfg.layer_speed_floor);
    let par_tier = cfg
        .tier_max_realm
        .iter()
        .position(|&mr| mr >= person.realm_index)
        .unwrap_or(cfg.tier_max_realm.len().saturating_sub(1));
    let par_speed = cfg
        .tier_speed_mult
        .get(par_tier)
        .copied()
        .unwrap_or(1.0)
        .max(1e-6);
    let own_speed = cfg.tier_speed_mult.get(entry.tier).copied().unwrap_or(1.0);
    let (edge, beyond) = if r <= max_r {
        (own_speed / par_speed, 1.0)
    } else {
        (1.0, cfg.beyond_realm_mult)
    };
    let n = lc.base_count().clamp(1, 5);
    let g = if n == 5 && person.realm_index == 0 {
        cfg.count_gain_qr_5
    } else {
        cfg.count_gain[n - 1]
    };
    let match_v = avg_purity(lc, entry) / 100.0;
    cfg.tech_norm / g.max(1e-6) * edge * match_v * l * beyond * efficiency_mult(lc, entry)
}

fn harmony_elements(gd: &GameData, id: &str) -> Vec<String> {
    if gd.character_elements.elements.contains_key(&id.to_owned()) {
        return vec![id.to_owned()];
    }
    let parents = variant_parents(gd, id);
    if !parents.is_empty() {
        return parents;
    }
    for vdef in &gd.character_elements.variants {
        if vdef.get("id").and_then(DataVal::as_str) == Some(id)
            && let Some(reqs) = vdef.get("requires").and_then(DataVal::as_list)
        {
            return reqs
                .iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect();
        }
    }
    vec![id.to_owned()]
}
