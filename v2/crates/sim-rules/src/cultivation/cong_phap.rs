//! Pure cultivation technique (`CongPhap`) slotting, mastery scaling, harmony, and bonuses.

use sim_core::gmath;
use sim_data::{DataVal, GameData, PersonRecord};

use crate::character::linh_can::{LinhCan, element_cycle};

/// Configuration parameters for `CongPhap` formulas (defaults match `items_cong_phap.json`).
#[derive(Debug, Clone, PartialEq)]
pub struct CongPhapConfig {
    /// Comprehension at which a technique runs at full strength.
    pub strength_comp_mean: f64,
    /// Comprehension divisor of technique strength.
    pub strength_comp_divisor: f64,
    /// Share of comprehension bonus applied to body techniques.
    pub strength_comp_body_share: f64,
    /// Layer depth floor for stat bonuses.
    pub bonus_layer_floor: f64,
    /// Maximum body factor.
    pub body_factor_cap: f64,
    /// Power multiplier with no main technique.
    pub no_tech_power: f64,
    /// Layer depth floor for technique power.
    pub power_layer_floor: f64,
    /// Second main slot speed weight.
    pub second_main_mult: f64,
    /// Harmony neutral factor.
    pub harmony_neutral: f64,
    /// Harmony factor when main generates auxiliary.
    pub harmony_main_generates: f64,
    /// Harmony factor on overcoming clash.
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
    /// Mastery gained per cultivation season before comprehension.
    pub mastery_base: f64,
    /// Comprehension divisor of the mastery gain.
    pub mastery_comp_divisor: f64,
    /// Mastery share gained in a season spent on something else.
    pub mastery_idle_frac: f64,
    /// Mastery share gained by the second main slot.
    pub second_main_mastery: f64,
    /// Mastery cost of each realm's three layers together.
    pub trio_cost: [f64; 5],
    /// Share of a trio's cost taken by its first, second, and third layer.
    pub layer_weights: [f64; 3],
    /// Cost multiplier for layers below the current realm.
    pub catchup_mult: f64,
    /// Layer cost multipliers indexed by tier rank (`0..`).
    pub tier_layer_cost_mult: Vec<f64>,
    /// Auxiliary slot count.
    pub aux_slots: usize,
    /// Dao Do capability that opens the second main slot.
    pub second_main_capability: u32,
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
        let cfg_f =
            |k: &str, fb: f64| -> f64 { icp.config.get(k).and_then(DataVal::as_f64).unwrap_or(fb) };
        let mut tier_power_mult = Vec::new();
        let mut tier_speed_mult = Vec::new();
        let mut tier_max_realm = Vec::new();
        let mut tier_layer_cost_mult = Vec::new();
        for (tier_idx, t) in icp.tiers.iter().enumerate() {
            tier_power_mult.push(t.get("power_mult").and_then(DataVal::as_f64).unwrap_or(1.0));
            tier_speed_mult.push(t.get("speed_mult").and_then(DataVal::as_f64).unwrap_or(1.0));
            tier_layer_cost_mult.push(
                t.get("layer_cost_mult")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(1.0),
            );
            let fallback_mr = d.tier_max_realm.get(tier_idx).copied().unwrap_or(0);
            let mr = match t.get("max_realm") {
                Some(DataVal::Int(n)) => *n,
                Some(DataVal::Str(slug)) => gd
                    .realms
                    .iter()
                    .position(|(_, id, _)| id == slug)
                    .map_or(fallback_mr, |i| i as i64),
                _ => fallback_mr,
            };
            tier_max_realm.push(mr);
        }
        if tier_power_mult.is_empty() {
            tier_power_mult = d.tier_power_mult.clone();
            tier_speed_mult = d.tier_speed_mult.clone();
            tier_max_realm = d.tier_max_realm.clone();
            tier_layer_cost_mult = d.tier_layer_cost_mult.clone();
        }
        let mut count_gain = d.count_gain;
        fill_from_list(&mut count_gain, icp.config.get("count_gain"));
        let mut trio_cost = d.trio_cost;
        fill_from_list(&mut trio_cost, icp.config.get("trio_cost"));
        let mut layer_weights = d.layer_weights;
        fill_from_list(&mut layer_weights, icp.config.get("layer_weights"));
        let cfg_i =
            |k: &str, fb: i64| -> i64 { icp.config.get(k).and_then(DataVal::as_i64).unwrap_or(fb) };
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
            mastery_base: cfg_f("mastery_base", d.mastery_base),
            mastery_comp_divisor: cfg_f("mastery_comp_divisor", d.mastery_comp_divisor),
            mastery_idle_frac: cfg_f("mastery_idle_frac", d.mastery_idle_frac),
            second_main_mastery: cfg_f("second_main_mastery", d.second_main_mastery),
            trio_cost,
            layer_weights,
            catchup_mult: cfg_f("catchup_mult", d.catchup_mult),
            tier_layer_cost_mult,
            aux_slots: cfg_i("aux_slots", d.aux_slots as i64).max(0) as usize,
            second_main_capability: u32::try_from(cfg_i(
                "second_main_capability",
                i64::from(d.second_main_capability),
            ))
            .unwrap_or(d.second_main_capability),
        }
    }
}

/// Overwrites leading entries of `out` with the numeric entries of a config list.
fn fill_from_list(out: &mut [f64], list: Option<&DataVal>) {
    for (slot, v) in out
        .iter_mut()
        .zip(list.and_then(DataVal::as_list).unwrap_or_default())
    {
        if let Some(f) = v.as_f64() {
            *slot = f;
        }
    }
}

impl Default for CongPhapConfig {
    /// The shipped `items_cong_phap.json` values, used when no data file is loaded.
    fn default() -> Self {
        Self {
            strength_comp_mean: 45.0,
            strength_comp_divisor: 200.0,
            strength_comp_body_share: 0.5,
            bonus_layer_floor: 0.3,
            body_factor_cap: 1.5,
            no_tech_power: 0.5,
            power_layer_floor: 0.6,
            second_main_mult: 0.5,
            harmony_neutral: 1.0,
            harmony_main_generates: 1.15,
            harmony_overcoming: 0.6,
            tier_power_mult: vec![1.0, 1.3, 1.7, 2.2],
            tier_speed_mult: vec![1.0, 1.15, 1.3, 1.45],
            tier_max_realm: vec![1, 2, 3, 4],
            tech_norm: 2.0,
            layer_speed_penalty: 0.06,
            layer_speed_floor: 0.7,
            beyond_realm_mult: 0.25,
            count_gain: [1.0, 1.22, 1.33, 1.41, 1.46],
            count_gain_qr_5: 1.27,
            mastery_base: 1.0,
            mastery_comp_divisor: 100.0,
            mastery_idle_frac: 0.5,
            second_main_mastery: 1.0,
            trio_cost: [60.0, 84.0, 118.0, 165.0, 231.0],
            layer_weights: [0.25, 0.33, 0.42],
            catchup_mult: 0.25,
            tier_layer_cost_mult: vec![1.0, 1.2, 1.4, 1.6],
            aux_slots: 2,
            second_main_capability: 6,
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
///
/// Fails closed (`None`) when `val.def` is absent (`IC-W15-M1-02`); callers accepting
/// unhydrated template keys must use [`technique_entry_with_gd`].
#[must_use]
pub fn technique_entry(person: &PersonRecord, key: &str) -> Option<TechniqueEntryView> {
    let val = person.techniques.get(key)?;
    let def = val.def.as_deref()?;
    let name = if def.name.is_empty() {
        key.to_owned()
    } else {
        def.name.clone()
    };
    let tech_kind = if def.tech_kind.is_empty() {
        "main".to_owned()
    } else {
        def.tech_kind.clone()
    };
    let tier = def.tier.max(0) as usize;
    let layer = val.layer.or(val.level).unwrap_or(1).max(1);
    let layers = def.layers.max(1);
    let names = def.names.clone();
    let adapted_copy = def.adapted_copy || val.adapted_copy.unwrap_or(false);
    let bonuses = def
        .bonuses
        .iter()
        .filter(|b| !b.stat.is_empty())
        .map(|b| (b.stat.clone(), b.value))
        .collect();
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

/// Like [`technique_entry`], falling back to `gd.items_cong_phap.templates` when `val.def` is `None`.
#[must_use]
pub fn technique_entry_with_gd(
    person: &PersonRecord,
    key: &str,
    gd: &GameData,
) -> Option<TechniqueEntryView> {
    let val = person.techniques.get(key)?;
    if val.def.is_some() {
        return technique_entry(person, key);
    }
    let tpl = val
        .id
        .as_deref()
        .filter(|s| !s.is_empty())
        .and_then(|id| gd.items_cong_phap.templates.get_by_key(id))
        .or_else(|| gd.items_cong_phap.templates.get_by_key(key))?;
    let layer = val.layer.or(val.level).unwrap_or(1).max(1);
    let layers = match &tpl.layers {
        DataVal::List(list) => (list.len() as i64).max(1),
        other => other.as_i64().unwrap_or(1).max(1),
    };
    let names = tpl
        .names
        .as_list()
        .map(|list| {
            list.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let bonuses = tpl
        .bonuses
        .iter()
        .filter_map(|b| {
            let stat = b.get("stat").and_then(DataVal::as_str)?;
            let value = b.get("value").and_then(DataVal::as_f64)?;
            (!stat.is_empty()).then(|| (stat.to_owned(), value))
        })
        .collect();
    Some(TechniqueEntryView {
        key: key.to_owned(),
        name: if tpl.name.is_empty() {
            key.to_owned()
        } else {
            tpl.name.clone()
        },
        tech_kind: if tpl.tech_kind.is_empty() {
            "main".to_owned()
        } else {
            tpl.tech_kind.clone()
        },
        tier: tpl.tier as usize,
        layer,
        layers,
        names,
        adapted_copy: val.adapted_copy.unwrap_or(false),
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

/// Like [`main_entry`], falling back to `gd.items_cong_phap.templates` when `val.def` is `None`.
#[must_use]
pub fn main_entry_with_gd(
    person: &PersonRecord,
    lc: &LinhCan,
    gd: &GameData,
) -> Option<TechniqueEntryView> {
    let key = person.main_tech.as_deref()?;
    if key.is_empty() {
        return None;
    }
    let entry = technique_entry_with_gd(person, key, gd)?;
    if usable(lc, &entry) {
        Some(entry)
    } else {
        None
    }
}

/// Returns all slotted technique IDs in canonical order (main, second if Cap #6 held and main usable, aux).
#[must_use]
pub fn slotted(person: &PersonRecord, lc: &LinhCan) -> Vec<String> {
    slotted_with_cap(person, lc, 6, None)
}

/// Like [`slotted`], checking `cfg.second_main_capability` for the second main slot.
#[must_use]
pub fn slotted_with_cfg(person: &PersonRecord, lc: &LinhCan, cfg: &CongPhapConfig) -> Vec<String> {
    slotted_with_cap(person, lc, cfg.second_main_capability, None)
}

/// Like [`slotted_with_cfg`], resolving unhydrated `main_tech` via `gd.items_cong_phap.templates`.
#[must_use]
pub fn slotted_with_gd(
    person: &PersonRecord,
    lc: &LinhCan,
    cfg: &CongPhapConfig,
    gd: &GameData,
) -> Vec<String> {
    slotted_with_cap(person, lc, cfg.second_main_capability, Some(gd))
}

/// Returns `true` when `person.main_tech` refers to a valid slotted main technique.
///
/// With `gd = Some(g)`, validates full template/def resolution and root usability via
/// [`main_entry_with_gd`]. With `gd = None`, preserves canonical v2 unhydrated template-backed
/// records (`rec.def.is_none()`) while rejecting missing keys or unusable hydrated records.
pub(super) fn has_valid_main_tech(
    person: &PersonRecord,
    lc: &LinhCan,
    gd: Option<&GameData>,
) -> bool {
    let Some(main_key) = person.main_tech.as_deref().filter(|k| !k.is_empty()) else {
        return false;
    };
    match gd {
        Some(g) => main_entry_with_gd(person, lc, g).is_some(),
        None => match person.techniques.get(main_key) {
            None => false,
            Some(rec) if rec.def.is_none() => true,
            Some(_) => main_entry(person, lc).is_some(),
        },
    }
}

fn slotted_with_cap(
    person: &PersonRecord,
    lc: &LinhCan,
    second_cap: u32,
    gd: Option<&GameData>,
) -> Vec<String> {
    let mut out = Vec::new();
    if let Some(m) = person.main_tech.as_deref()
        && !m.is_empty()
    {
        out.push(m.to_owned());
    }
    let has_main = has_valid_main_tech(person, lc, gd);
    if let Some(sec) = person.second_tech.as_deref()
        && !sec.is_empty()
        && has_main
        && crate::dao::person_capabilities(person).contains(&second_cap)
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
    tech_power_of_main(main_entry(person, lc).as_ref(), lc, cfg, comp)
}

/// Like [`tech_power`], falling back to `gd.items_cong_phap.templates` when `val.def` is `None`.
#[must_use]
pub fn tech_power_with_gd(
    person: &PersonRecord,
    lc: &LinhCan,
    cfg: &CongPhapConfig,
    comp: f64,
    gd: &GameData,
) -> f64 {
    tech_power_of_main(main_entry_with_gd(person, lc, gd).as_ref(), lc, cfg, comp)
}

fn tech_power_of_main(
    main: Option<&TechniqueEntryView>,
    lc: &LinhCan,
    cfg: &CongPhapConfig,
    comp: f64,
) -> f64 {
    let Some(me) = main else {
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
    if is_adapted_bypass(lc, me) {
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
    let main = main_entry_with_gd(person, lc, gd);
    let main_names: Vec<String> = main.as_ref().map_or_else(Vec::new, |m| m.names.clone());
    let mut out = Vec::new();
    for key in slotted_with_gd(person, lc, cfg, gd) {
        let Some(entry) = technique_entry_with_gd(person, &key, gd) else {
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
pub use super::cong_phap_progress::{speed_factor, speed_factor_with_gd};

/// Base elements `id` counts as for harmony: itself, or a derived variant's `requires`.
///
/// Innate variants (`phong`, ...) require nothing and so are neutral to every element, even
/// though they have `variant_parents` (v1 `cong_phap.gd:368-371`).
fn harmony_elements(gd: &GameData, id: &str) -> Vec<String> {
    if gd.character_elements.elements.contains_key(id) || element_cycle(gd).contains(&id) {
        return vec![id.to_owned()];
    }
    gd.character_elements
        .variants
        .iter()
        .find(|v| v.get("id").and_then(DataVal::as_str) == Some(id))
        .and_then(|v| v.get("requires"))
        .and_then(DataVal::as_list)
        .map(|reqs| {
            reqs.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}
