//! `CongPhap` progression: layer costs, seasonal mastery, slotting, and unlocked abilities
//! (v1 `cong_phap.gd:213-242, 638-725`).

use sim_data::records_entities::PersonTechRecord;
use sim_data::{DataVal, GameData, PersonRecord};

use super::cong_phap::{
    CongPhapConfig, TechniqueEntryView, avg_purity, efficiency_mult, main_entry,
    main_entry_with_gd, slotted_with_cfg, slotted_with_gd, technique_entry,
    technique_entry_with_gd, usable,
};
use crate::character::linh_can::LinhCan;
use crate::dao::person_capabilities;

/// A slot a technique can be placed into (`main`, `second`, or `aux[index]`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TechSlot {
    /// Main cultivation method.
    Main,
    /// Second main slot (needs `second_main_capability`, #6).
    Second,
    /// Auxiliary slot by index (`0..aux_slots`).
    Aux(usize),
}

impl TechSlot {
    /// Parses the wire slot name (`"main"`, `"second"`, `"aux"`).
    #[must_use]
    pub fn parse(slot: &str, index: usize) -> Option<Self> {
        match slot {
            "main" => Some(Self::Main),
            "second" => Some(Self::Second),
            "aux" => Some(Self::Aux(index)),
            _ => None,
        }
    }
}

/// Reason a technique could not be slotted.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SlotRefusal {
    /// Stable refusal code.
    pub code: &'static str,
    /// Player-facing sentence.
    pub message: String,
}

impl SlotRefusal {
    fn new(code: &'static str, message: String) -> Self {
        Self { code, message }
    }
}

/// One technique that gained at least one layer during [`season_tick`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LayerAdvance {
    /// Technique key in `person.techniques`.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Layer now held.
    pub layer: i64,
    /// Layers gained this season.
    pub gained: i64,
}

impl LayerAdvance {
    /// Season-report line (`"<name> reaches layer <n>"`).
    #[must_use]
    pub fn text(&self) -> String {
        format!("{} reaches layer {}", self.name, self.layer)
    }
}

/// One combat ability unlocked by a slotted technique's current layer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct UnlockedAbility {
    /// Combat ability ID.
    pub ability_id: String,
    /// Display name of the technique granting it.
    pub technique: String,
}

/// Cultivation realm (`1..=5`) that layer `k` belongs to (three layers per realm).
fn layer_realm(k: i64) -> i64 {
    (k + 2) / 3
}

/// Mastery cost of layer `k` (`1..`) of a tier-`tier` technique at `realm_index` (Formulas B).
#[must_use]
pub fn layer_cost(cfg: &CongPhapConfig, tier: i64, k: i64, realm_index: i64) -> f64 {
    let k = k.max(1);
    let lr = layer_realm(k);
    let trio_idx = ((lr - 1) as usize).min(cfg.trio_cost.len() - 1);
    let weight = cfg.layer_weights[((k - 1) % 3) as usize];
    let tier_idx = (tier.max(0) as usize).min(cfg.tier_layer_cost_mult.len().saturating_sub(1));
    let tier_mult = cfg
        .tier_layer_cost_mult
        .get(tier_idx)
        .copied()
        .unwrap_or(1.0);
    let cost = cfg.trio_cost[trio_idx] * weight * tier_mult;
    if lr < realm_index + 1 {
        cost * cfg.catchup_mult
    } else {
        cost
    }
}

/// True if layer `k` needs a higher realm than `realm_index` (rule 5).
#[must_use]
pub fn gated(realm_index: i64, k: i64) -> bool {
    layer_realm(k) > realm_index + 1
}

/// One season's mastery gain (Formulas B). `cultivating` is true in a cultivation season.
#[must_use]
pub fn mastery_gain(cfg: &CongPhapConfig, comp: f64, cultivating: bool, slot_frac: f64) -> f64 {
    let act = if cultivating {
        1.0
    } else {
        cfg.mastery_idle_frac
    };
    cfg.mastery_base * (1.0 + comp / cfg.mastery_comp_divisor.max(1e-6)) * act * slot_frac
}

/// Adds `gain` to one entry's stored mastery and masters every affordable, ungated layer.
///
/// Returns the layers gained. Entries with no hydrated definition are left untouched.
pub fn add_mastery(
    cfg: &CongPhapConfig,
    entry: &mut PersonTechRecord,
    realm_index: i64,
    gain: f64,
) -> i64 {
    let Some((layers, tier)) = entry.def.as_deref().map(|d| (d.layers.max(1), d.tier)) else {
        return 0;
    };
    add_mastery_inner(cfg, entry, layers, tier, realm_index, gain)
}

/// Like [`add_mastery`], falling back to `gd.items_cong_phap.templates` when `entry.def` is `None`.
pub fn add_mastery_with_gd(
    cfg: &CongPhapConfig,
    key: &str,
    entry: &mut PersonTechRecord,
    realm_index: i64,
    gain: f64,
    gd: &GameData,
) -> i64 {
    let Some((layers, tier)) = entry
        .def
        .as_deref()
        .map(|d| (d.layers.max(1), d.tier))
        .or_else(|| {
            let tpl = gd.items_cong_phap.templates.get_by_key(key)?;
            let layers = match &tpl.layers {
                DataVal::List(list) => (list.len() as i64).max(1),
                other => other.as_i64().unwrap_or(1).max(1),
            };
            Some((layers, i64::from(tpl.tier)))
        })
    else {
        return 0;
    };
    add_mastery_inner(cfg, entry, layers, tier, realm_index, gain)
}

fn add_mastery_inner(
    cfg: &CongPhapConfig,
    entry: &mut PersonTechRecord,
    layers: i64,
    tier: i64,
    realm_index: i64,
    gain: f64,
) -> i64 {
    let mut layer = entry.layer.or(entry.level).unwrap_or(1).max(1);
    let mut mastery = entry.mastery.unwrap_or(0.0) + gain;
    let mut gained = 0;
    while layer < layers {
        let next = layer + 1;
        let cost = layer_cost(cfg, tier, next, realm_index);
        if gated(realm_index, next) {
            mastery = mastery.min(cost);
            break;
        }
        if mastery + 1e-6 < cost {
            break;
        }
        mastery = (mastery - cost).max(0.0);
        layer = next;
        gained += 1;
    }
    entry.layer = Some(layer);
    entry.mastery = Some(if layer >= layers { 0.0 } else { mastery });
    gained
}

/// One season of mastery for every slotted technique, plus the main method's seal-season count.
///
/// Empties slots whose technique `person` can no longer use. `study_mult` is the Great Projects
/// study bonus (`1.0` when none applies); `comp` is effective comprehension (`ngo_tinh`).
pub fn season_tick(
    person: &mut PersonRecord,
    cfg: &CongPhapConfig,
    comp: f64,
    cultivating: bool,
    study_mult: f64,
) -> Vec<LayerAdvance> {
    season_tick_inner(person, cfg, comp, cultivating, study_mult, None)
}

/// Like [`season_tick`], falling back to `gd.items_cong_phap.templates` when `entry.def` is `None`.
pub fn season_tick_with_gd(
    person: &mut PersonRecord,
    cfg: &CongPhapConfig,
    comp: f64,
    cultivating: bool,
    study_mult: f64,
    gd: &GameData,
) -> Vec<LayerAdvance> {
    season_tick_inner(person, cfg, comp, cultivating, study_mult, Some(gd))
}

fn season_tick_inner(
    person: &mut PersonRecord,
    cfg: &CongPhapConfig,
    comp: f64,
    cultivating: bool,
    study_mult: f64,
    gd: Option<&GameData>,
) -> Vec<LayerAdvance> {
    let lc = LinhCan::from_person(person);
    let has_main = |p: &PersonRecord| p.main_tech.as_deref().is_some_and(|k| !k.is_empty());
    let main_ok = gd.map_or_else(
        || main_entry(person, &lc).is_some(),
        |g| main_entry_with_gd(person, &lc, g).is_some(),
    );
    if has_main(person) && !main_ok {
        person.main_tech = None;
    }
    for i in 0..person.aux_tech.len() {
        let aux_key = &person.aux_tech[i];
        let unusable = gd
            .map_or_else(
                || technique_entry(person, aux_key),
                |g| technique_entry_with_gd(person, aux_key, g),
            )
            .is_some_and(|e| !usable(&lc, &e));
        if unusable {
            person.aux_tech[i].clear();
        }
    }
    let mut advanced = Vec::new();
    let slots = gd.map_or_else(
        || slotted_with_cfg(person, &lc, cfg),
        |g| slotted_with_gd(person, &lc, cfg, g),
    );
    for key in slots {
        let frac = if person.second_tech.as_deref() == Some(key.as_str()) {
            cfg.second_main_mastery
        } else {
            1.0
        };
        let gain = mastery_gain(cfg, comp, cultivating, frac) * study_mult;
        let realm = person.realm_index;
        let Some(entry) = person.techniques.get_mut(&key) else {
            continue;
        };
        let gained = match gd {
            Some(g) => add_mastery_with_gd(cfg, &key, entry, realm, gain, g),
            None => add_mastery(cfg, entry, realm, gain),
        };
        if gained > 0 {
            let name = entry
                .def
                .as_deref()
                .map(|d| d.name.clone())
                .filter(|s| !s.is_empty())
                .or_else(|| {
                    gd.and_then(|g| g.items_cong_phap.templates.get_by_key(&key))
                        .map(|t| t.name.clone())
                        .filter(|s| !s.is_empty())
                })
                .unwrap_or_else(|| key.clone());
            advanced.push(LayerAdvance {
                name,
                layer: entry.layer.unwrap_or(1),
                key,
                gained,
            });
        }
    }
    let main_after = gd.map_or_else(
        || main_entry(person, &lc),
        |g| main_entry_with_gd(person, &lc, g),
    );
    if cultivating
        && let Some(main) = main_after
        && let Some(entry) = person.techniques.get_mut(&main.key)
        && (gd.is_some() || entry.def.is_some())
    {
        entry.seal_seasons = Some(entry.seal_seasons.unwrap_or(0) + 1);
    }
    advanced
}

/// Abilities unlocked now by slotted techniques (rule 13), in slot order.
#[must_use]
pub fn unlocked_abilities(person: &PersonRecord) -> Vec<UnlockedAbility> {
    unlocked_abilities_with_cfg(person, &CongPhapConfig::default(), None)
}

/// Like [`unlocked_abilities`], enforcing `cfg.second_main_capability` and optionally hydrating
/// `entry.def == None` from `gd.items_cong_phap.templates`.
#[must_use]
pub fn unlocked_abilities_with_cfg(
    person: &PersonRecord,
    cfg: &CongPhapConfig,
    gd: Option<&GameData>,
) -> Vec<UnlockedAbility> {
    let lc = LinhCan::from_person(person);
    let keys = match gd {
        Some(g) => slotted_with_gd(person, &lc, cfg, g),
        None => slotted_with_cfg(person, &lc, cfg),
    };
    let mut out = Vec::new();
    for key in keys {
        let Some(entry) = person.techniques.get(&key) else {
            continue;
        };
        let layer = entry.layer.or(entry.level).unwrap_or(1).max(1) as f64;
        if let Some(def) = entry.def.as_deref() {
            let technique = if def.name.is_empty() {
                key.clone()
            } else {
                def.name.clone()
            };
            out.extend(
                def.abilities
                    .iter()
                    .filter(|a| layer >= a.unlock_layer)
                    .map(|a| UnlockedAbility {
                        ability_id: a.ability_id.clone(),
                        technique: technique.clone(),
                    }),
            );
        } else if let Some(tpl) = gd.and_then(|g| g.items_cong_phap.templates.get_by_key(&key)) {
            let technique = if tpl.name.is_empty() {
                key.clone()
            } else {
                tpl.name.clone()
            };
            for ab in &tpl.abilities {
                let Some(ab_id) = ab
                    .get("ability_id")
                    .or_else(|| ab.get("id"))
                    .and_then(DataVal::as_str)
                    .or_else(|| ab.as_str())
                    .filter(|s| !s.is_empty())
                else {
                    continue;
                };
                let unlock_layer = ab
                    .get("unlock_layer")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(1.0);
                if layer >= unlock_layer {
                    out.push(UnlockedAbility {
                        ability_id: ab_id.to_owned(),
                        technique: technique.clone(),
                    });
                }
            }
        }
    }
    out
}

/// Like [`unlocked_abilities`], enforcing Cap #6 via `cfg` and falling back to
/// `gd.items_cong_phap.templates` when `entry.def` is `None`.
#[must_use]
pub fn unlocked_abilities_with_gd(
    person: &PersonRecord,
    cfg: &CongPhapConfig,
    gd: &GameData,
) -> Vec<UnlockedAbility> {
    unlocked_abilities_with_cfg(person, cfg, Some(gd))
}

/// Puts a known technique into `slot`, or empties that slot when `key` is `""` (rules 6-8).
///
/// # Errors
/// Returns a [`SlotRefusal`] and leaves `person` unchanged when the technique is unknown, the
/// root cannot use it, its kind does not fit, it is already slotted, or the slot is not held.
pub fn set_slot(
    person: &mut PersonRecord,
    gd: &GameData,
    slot: TechSlot,
    key: &str,
) -> Result<(), SlotRefusal> {
    let cfg = CongPhapConfig::from_game_data(gd);
    let lc = LinhCan::from_person(person);
    let mut moving_up = false;
    if !key.is_empty() {
        let Some(entry) = technique_entry_with_gd(person, key, gd) else {
            return Err(SlotRefusal::new(
                "unknown_technique",
                "You do not know that technique.".to_owned(),
            ));
        };
        if !usable(&lc, &entry) {
            return Err(SlotRefusal::new(
                "root_mismatch",
                format!("Your root lacks what {} names.", entry.name),
            ));
        }
        if matches!(slot, TechSlot::Aux(_)) == (entry.tech_kind == "main") {
            return Err(SlotRefusal::new(
                "wrong_kind",
                format!("{} does not fit that slot.", entry.name),
            ));
        }
        let in_main = person.main_tech.as_deref() == Some(key);
        let in_second = person.second_tech.as_deref() == Some(key);
        moving_up =
            slot == TechSlot::Main && in_second && main_entry_with_gd(person, &lc, gd).is_none();
        let held = in_main || in_second || person.aux_tech.iter().any(|a| a == key);
        let in_place = match slot {
            TechSlot::Main => in_main,
            TechSlot::Second => in_second,
            TechSlot::Aux(i) => person.aux_tech.get(i).is_some_and(|a| a == key),
        };
        if held && !in_place && !moving_up {
            return Err(SlotRefusal::new(
                "already_slotted",
                format!("{} is already in a slot.", entry.name),
            ));
        }
    }
    let value = (!key.is_empty()).then(|| key.to_owned());
    match slot {
        TechSlot::Main => {
            person.main_tech = value;
            if moving_up {
                person.second_tech = None;
            }
        }
        TechSlot::Second => {
            if !key.is_empty() && !person_capabilities(person).contains(&cfg.second_main_capability)
            {
                return Err(SlotRefusal::new(
                    "no_second_main",
                    "You have no second main slot.".to_owned(),
                ));
            }
            person.second_tech = value;
        }
        TechSlot::Aux(i) => {
            let slots = cfg.aux_slots.max(person.aux_tech.len());
            if i >= slots {
                return Err(SlotRefusal::new(
                    "no_aux_slot",
                    format!("There are {slots} auxiliary slots."),
                ));
            }
            person.aux_tech.resize(slots, String::new());
            person.aux_tech[i] = value.unwrap_or_default();
        }
    }
    Ok(())
}

/// Cultivation speed multiplier contributed by the main (and optional second) technique.
#[must_use]
pub fn speed_factor(
    person: &PersonRecord,
    lc: &LinhCan,
    no_cong_phap_mult: f64,
    cfg: &CongPhapConfig,
) -> (f64, String) {
    speed_factor_inner(person, lc, no_cong_phap_mult, cfg, None)
}

/// Like [`speed_factor`], falling back to `gd.items_cong_phap.templates` when `val.def` is `None`.
#[must_use]
pub fn speed_factor_with_gd(
    person: &PersonRecord,
    lc: &LinhCan,
    no_cong_phap_mult: f64,
    cfg: &CongPhapConfig,
    gd: &GameData,
) -> (f64, String) {
    speed_factor_inner(person, lc, no_cong_phap_mult, cfg, Some(gd))
}

fn speed_factor_inner(
    person: &PersonRecord,
    lc: &LinhCan,
    no_cong_phap_mult: f64,
    cfg: &CongPhapConfig,
    gd: Option<&GameData>,
) -> (f64, String) {
    let best = lc.strongest_element().map_or(0.0, |el| lc.purity(el));
    let crude = no_cong_phap_mult * best.max(1.0) / 100.0;
    let main_opt = gd.map_or_else(
        || main_entry(person, lc),
        |g| main_entry_with_gd(person, lc, g),
    );
    let Some(main) = main_opt else {
        return (crude, "No main method (crude)".to_owned());
    };
    let one = tech_one(person, lc, &main, cfg);
    let mut mult = one.max(crude);
    let mut label = format!("{} (layer {}/{})", main.name, main.layer, main.layers);
    if person.realm_index > tier_max_realm(cfg, main.tier) {
        label.push_str(" [beyond its realm]");
    }
    if one < crude {
        label.push_str(" [crude floor]");
    }
    if let Some(sec_key) = person.second_tech.as_deref()
        && !sec_key.is_empty()
        && person_capabilities(person).contains(&cfg.second_main_capability)
        && let Some(sec) = gd.map_or_else(
            || technique_entry(person, sec_key),
            |g| technique_entry_with_gd(person, sec_key, g),
        )
        && usable(lc, &sec)
    {
        mult += cfg.second_main_mult * tech_one(person, lc, &sec, cfg);
        label.push_str(&format!(" + {}", sec.name));
    }
    (mult, label)
}

fn tier_max_realm(cfg: &CongPhapConfig, tier: usize) -> i64 {
    cfg.tier_max_realm
        .get(tier.min(cfg.tier_max_realm.len().saturating_sub(1)))
        .copied()
        .unwrap_or(0)
}

fn tech_one(
    person: &PersonRecord,
    lc: &LinhCan,
    entry: &TechniqueEntryView,
    cfg: &CongPhapConfig,
) -> f64 {
    let r = person.realm_index + 1;
    let max_r = tier_max_realm(cfg, entry.tier) + 1;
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
    let own_speed = cfg
        .tier_speed_mult
        .get(entry.tier.min(cfg.tier_speed_mult.len().saturating_sub(1)))
        .copied()
        .unwrap_or(1.0);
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
