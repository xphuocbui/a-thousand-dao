//! Structured Way capstone `closes` stat penalties and life/loadout restrictions (`T-007`).

use sim_data::{DataVal, GameData};

use crate::dao::base_effect_name;
use crate::dao::way::{DaoWayCatalog, WayCharState, held_effects};

/// Aggregated life, progression, equipment, and combat loadout restrictions derived from
/// all held effects' structured `closes` entries in `combat_effects.json`.
#[derive(Debug, Clone, PartialEq)]
pub struct WayCloseRestrictions {
    /// Forbids joining a sect (`Alone under Heaven`, `Bound by Nothing`, `Founder of a School`).
    pub never_join_sect: bool,
    /// Effect name that triggered `never_join_sect`, if any.
    pub never_join_sect_source: Option<String>,
    /// Minimum floor below which `tam_ma` cannot fall (`Never Forgive` -> `50.0`).
    pub heart_demon_floor: f64,
    /// Effect name that triggered `heart_demon_floor`, if any.
    pub heart_demon_floor_source: Option<String>,
    /// Disables seasonal natural `tam_ma` decay (`Embrace the Demon`, `Mad Sage`).
    pub heart_demon_no_decay: bool,
    /// Disables meditating away `tam_ma` (`Mad Sage`).
    pub heart_demon_no_meditate: bool,
    /// Effect name that triggered `heart_demon_no_meditate`, if any.
    pub heart_demon_no_meditate_source: Option<String>,
    /// Forbids trading with righteous sects (`Embrace the Demon`).
    pub no_righteous_sect_trade: bool,
    /// Effect name that triggered `no_righteous_sect_trade`, if any.
    pub no_righteous_sect_trade_source: Option<String>,
    /// Forbids forming personal bonds / adopting disciples (`The Highest Forget Feeling`).
    pub no_bonds: bool,
    /// Effect name that triggered `no_bonds`, if any.
    pub no_bonds_source: Option<String>,
    /// Forbids attaching combat companions (`Alone under Heaven`, `The Highest Forget Feeling`, `There Are Three of You`).
    pub no_companions: bool,
    /// Forbids laying ground formations (`A Formation within the Body`, `The Sky Is Your Array`).
    pub no_ground_formations: bool,
    /// Optional cap on total unlocked Dao Ways (`Return to Simplicity` -> `Some(2)`).
    pub max_ways: Option<usize>,
    /// Multiplier applied to all Dao Way stat lines (`The Hidden Dragon` -> `0.85`).
    pub dao_stat_scale: f64,
    /// Forbids equipping any artifact (`Flesh Made Saint`).
    pub no_artifact_equip: bool,
    /// Forbids equipping a weapon artifact (`Body Is the Sword`, `Empty Hand`).
    pub no_weapon_equip: bool,
    /// Allows at most one equipped artifact of any role with no armour (`Blade and Shadow`).
    pub single_artifact_no_armour: bool,
    /// Optional cap on spirit beasts (`Spirit Garden` -> `Some(1)`).
    pub max_beasts: Option<usize>,
    /// Additional artifact thần thức burden percentage (`Heaven and Earth in a Sleeve` -> `40.0`, `Mind Bow` -> `50.0`).
    pub artifact_burden_pct: f64,
}

impl Default for WayCloseRestrictions {
    fn default() -> Self {
        Self {
            never_join_sect: false,
            never_join_sect_source: None,
            heart_demon_floor: 0.0,
            heart_demon_floor_source: None,
            heart_demon_no_decay: false,
            heart_demon_no_meditate: false,
            heart_demon_no_meditate_source: None,
            no_righteous_sect_trade: false,
            no_righteous_sect_trade_source: None,
            no_bonds: false,
            no_bonds_source: None,
            no_companions: false,
            no_ground_formations: false,
            max_ways: None,
            dao_stat_scale: 1.0,
            no_artifact_equip: false,
            no_weapon_equip: false,
            single_artifact_no_armour: false,
            max_beasts: None,
            artifact_burden_pct: 0.0,
        }
    }
}

/// Structured `life_rules` keys enforced directly by `WayCloseRestrictions` / `DaoWayCatalog`.
/// Any other key in `combat_effects.json[*].closes.life_rules` is documented narrative/event
/// metadata (e.g. `no_deceit_choices`, `must_answer_help`, `rivals_grudge_mult`, `fortune_mult`,
/// `heart_demon_defeat_mult`) or already implemented via `records[]` / `closes.stat_mods`.
pub const ENFORCED_LIFE_RULE_KEYS: &[&str] = &[
    "never_join_sect",
    "heart_demon_floor",
    "heart_demon_no_decay",
    "heart_demon_no_meditate",
    "no_righteous_sect_trade",
    "no_bonds",
    "no_companions",
    "no_ground_formations",
    "max_ways",
    "dao_stat_scale",
    "no_artifact_equip",
    "no_weapon_equip",
    "single_artifact_no_armour",
    "max_beasts",
    "artifact_burden_pct",
];

/// Aggregates structured `closes` life/loadout restrictions from all `held_effects`.
#[must_use]
pub fn collect_way_close_restrictions(
    gd: &GameData,
    held_effects_list: &[String],
) -> WayCloseRestrictions {
    let mut out = WayCloseRestrictions::default();
    for raw in held_effects_list {
        let base = base_effect_name(raw);
        let Some(eff) = gd.combat_effects.get_by_key(base) else {
            continue;
        };
        let Some(closes) = eff.closes.as_ref() else {
            continue;
        };
        let lr = &closes.life_rules;
        let flag = |k: &str| lr.get(k).and_then(DataVal::as_bool).unwrap_or(false);
        let num = |k: &str| lr.get(k).and_then(DataVal::as_f64);

        if flag("never_join_sect") && !out.never_join_sect {
            out.never_join_sect = true;
            out.never_join_sect_source = Some(base.to_owned());
        }
        if let Some(floor) = num("heart_demon_floor")
            && floor > out.heart_demon_floor
        {
            out.heart_demon_floor = floor;
            out.heart_demon_floor_source = Some(base.to_owned());
        }
        if flag("heart_demon_no_decay") {
            out.heart_demon_no_decay = true;
        }
        if flag("heart_demon_no_meditate") && !out.heart_demon_no_meditate {
            out.heart_demon_no_meditate = true;
            out.heart_demon_no_meditate_source = Some(base.to_owned());
        }
        if flag("no_righteous_sect_trade") && !out.no_righteous_sect_trade {
            out.no_righteous_sect_trade = true;
            out.no_righteous_sect_trade_source = Some(base.to_owned());
        }
        if flag("no_bonds") && !out.no_bonds {
            out.no_bonds = true;
            out.no_bonds_source = Some(base.to_owned());
        }
        if flag("no_companions")
            || closes
                .combat_rules
                .get("no_companions")
                .and_then(DataVal::as_bool)
                .unwrap_or(false)
        {
            out.no_companions = true;
        }
        if flag("no_ground_formations")
            || closes
                .combat_rules
                .get("no_ground_formations")
                .and_then(DataVal::as_bool)
                .unwrap_or(false)
        {
            out.no_ground_formations = true;
        }
        if let Some(mw) = lr.get("max_ways").and_then(DataVal::as_i64)
            && mw > 0
        {
            let cap = mw as usize;
            out.max_ways = Some(out.max_ways.map_or(cap, |cur| cur.min(cap)));
        }
        if let Some(scale) = num("dao_stat_scale")
            && scale.is_finite()
            && scale > 0.0
        {
            out.dao_stat_scale = out.dao_stat_scale.min(scale);
        }
        if flag("no_artifact_equip") {
            out.no_artifact_equip = true;
        }
        if flag("no_weapon_equip") {
            out.no_weapon_equip = true;
        }
        if flag("single_artifact_no_armour") {
            out.single_artifact_no_armour = true;
        }
        if let Some(mb) = lr.get("max_beasts").and_then(DataVal::as_i64)
            && mb >= 0
        {
            let cap = mb as usize;
            out.max_beasts = Some(out.max_beasts.map_or(cap, |cur| cur.min(cap)));
        }
        if let Some(ab) = num("artifact_burden_pct")
            && ab.is_finite()
            && ab > 0.0
        {
            out.artifact_burden_pct += ab;
        }
    }
    out
}

/// Extracts data-driven `(max_ways, dao_stat_scale)` lookup maps from `gd.combat_effects`
/// for [`DaoWayCatalog`] (`RC-W6AR1-10`), avoiding hardcoded effect names in `way.rs`.
#[must_use]
pub fn parse_catalog_close_rules(
    gd: &GameData,
) -> (
    sim_core::OrdMap<String, usize>,
    sim_core::OrdMap<String, f64>,
) {
    let mut max_ways_map = sim_core::OrdMap::new();
    let mut stat_scale_map = sim_core::OrdMap::new();
    for (_, name, eff) in gd.combat_effects.iter() {
        let Some(cl) = eff.closes.as_ref() else {
            continue;
        };
        if let Some(mw) = cl.life_rules.get("max_ways").and_then(DataVal::as_i64)
            && mw > 0
        {
            max_ways_map.insert(name.to_owned(), mw as usize);
        }
        if let Some(sc) = cl
            .life_rules
            .get("dao_stat_scale")
            .and_then(DataVal::as_f64)
            && sc.is_finite()
            && sc > 0.0
        {
            stat_scale_map.insert(name.to_owned(), sc);
        }
    }
    (max_ways_map, stat_scale_map)
}

/// Convenience helper resolving [`WayCloseRestrictions`] directly from a [`WayCharState`].
#[must_use]
pub fn way_close_restrictions_for_state(
    gd: &GameData,
    catalog: &DaoWayCatalog,
    state: &WayCharState,
) -> WayCloseRestrictions {
    let effs = held_effects(catalog, state);
    collect_way_close_restrictions(gd, &effs)
}

/// Resolves [`WayCloseRestrictions`] from [`GameData`] without requiring a prebuilt [`DaoWayCatalog`].
#[must_use]
pub fn way_close_restrictions_for_game_data(
    gd: &GameData,
    state: &WayCharState,
) -> WayCloseRestrictions {
    let mut effs: Vec<String> = Vec::new();
    for (wid, open_ids) in state.way_nodes_open.iter() {
        let Some(def) = gd.dao_ways.get_by_key(wid) else {
            continue;
        };
        for &nid in open_ids {
            if let Some(eff) = def
                .nodes
                .get(nid as usize)
                .and_then(|nd| nd.effect.as_deref())
                .filter(|s| !s.is_empty())
                && !effs.iter().any(|e| e == eff)
            {
                effs.push(eff.to_owned());
            }
        }
    }
    collect_way_close_restrictions(gd, &effs)
}

/// Clamps a candidate reduced `tam_ma` against any active `heart_demon_floor`.
#[must_use]
pub fn apply_heart_demon_floor(candidate_tam_ma: f64, floor: f64) -> f64 {
    let min_val = if floor.is_finite() && floor > 0.0 {
        floor
    } else {
        0.0
    };
    candidate_tam_ma.max(min_val)
}

/// Returns `true` when `alignment` identifies a righteous sect (`chinh` / `chinh_dao` / `righteous`).
#[must_use]
pub fn is_righteous_sect_alignment(alignment: Option<&str>) -> bool {
    let Some(raw) = alignment else {
        return false;
    };
    matches!(
        raw.trim().to_ascii_lowercase().as_str(),
        "chinh" | "chinh_dao" | "righteous"
    )
}
