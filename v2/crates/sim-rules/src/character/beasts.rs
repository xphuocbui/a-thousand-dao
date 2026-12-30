//! Pure spirit beast (`linh thu`) and spirit insect colony (`linh trung`) stat providers.

use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, PersonRecord};

/// Lightweight immutable view of one owned spirit beast for pure stat/companion rules.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct BeastRecordView {
    /// Beast person/entity ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Species or family slug.
    pub family_id: String,
    /// Living status.
    pub alive: bool,
    /// Hatched flag (eggs cannot mount or deploy).
    pub hatched: bool,
    /// Active combat deployment flag.
    pub active_in_combat: bool,
    /// Cultivation realm index (`0..=4`).
    pub realm_index: i64,
    /// Stage inside realm (`0..=3`).
    pub stage: i64,
    /// Current beast `tu_vi`.
    pub tu_vi: f64,
    /// Loyalty rating (`0..=100`).
    pub loyalty: f64,
    /// Behavioral tags (`"mount"`, `"combat"`, etc.).
    pub tags: Vec<String>,
    /// Optional explicit mount travel speed percentage bonus.
    pub mount_bonus_pct: Option<f64>,
}

/// Lightweight view of one owned spirit insect colony (`linh trung`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ColonyRecordView {
    /// Colony identifier.
    pub id: String,
    /// Species slug.
    pub species_id: String,
    /// Realm tier (`0..=4`).
    pub realm_index: i64,
    /// Colony population count.
    pub population: u32,
    /// Active/deployed flag.
    pub active: bool,
    /// Dormant flag.
    pub dormant: bool,
    /// Seasons spent dormant.
    pub dormant_seasons: u32,
    /// Stat bonuses contributed while active.
    pub stat_bonuses: OrdMap<String, f64>,
}

/// Result of advancing a beast's `tu_vi`.
#[derive(Debug, Clone, PartialEq)]
pub struct BeastTuViResult {
    /// Updated stage (`0..=max_stage`).
    pub stage: i64,
    /// Remaining `tu_vi` inside the stage.
    pub tu_vi: f64,
    /// Number of stage promotions earned.
    pub stages_gained: i64,
    /// Whether the beast reached `max_stage`.
    pub at_cap: bool,
    /// New level from `ladder::stage_first_level` when `stage` changed (`None` otherwise).
    pub new_level: Option<i64>,
    /// True when a hatched juvenile beast newly unlocked the `"mount"` tag on this update.
    pub mount_unlocked: bool,
}

/// Minimum loyalty required for a beast to deploy in combat or grant mount travel speed.
#[must_use]
pub fn loyalty_min_for(gd: &GameData, owner_realm: i64, beast: &BeastRecordView) -> i64 {
    let loy = gd
        .creatures_linh_thu
        .config
        .get("loyalty")
        .and_then(DataVal::as_map);
    let min_deploy = loy
        .and_then(|m| m.get("min_deploy"))
        .and_then(DataVal::as_f64)
        .unwrap_or_else(|| cfg_f64(&gd.creatures_linh_thu.config, "loyalty_min_base", 30.0));
    let min_cross = loy
        .and_then(|m| m.get("min_deploy_cross_realm"))
        .and_then(DataVal::as_f64)
        .unwrap_or(60.0);
    if beast.realm_index > owner_realm {
        min_cross as i64
    } else {
        min_deploy as i64
    }
}

/// Selects the single highest-bonus living, loyal `"mount"` beast (non-stacking).
///
/// For injury filtering without breaking `BeastRecordView` literal constructors outside `sim-rules`,
/// prefer [`mount_mod_with_injuries`].
#[must_use]
pub fn mount_mod(
    gd: &GameData,
    owner_realm: i64,
    beasts: &[BeastRecordView],
) -> Option<(String, f64)> {
    mount_mod_with_injuries(gd, owner_realm, beasts, &OrdMap::new())
}

/// Selects the single highest-bonus living, loyal, uninjured `"mount"` beast
/// (`injured_seasons > 0` grants no travel speed bonus, matching `beast_keeper.gd:1353-1354`;
/// worldgen beasts may carry `hatched: false` because living records are never eggs).
#[must_use]
pub fn mount_mod_with_injuries(
    gd: &GameData,
    owner_realm: i64,
    beasts: &[BeastRecordView],
    injured_seasons: &OrdMap<String, i64>,
) -> Option<(String, f64)> {
    let default_by_realm = mount_bonus_by_realm(gd);
    let mut best: Option<(&BeastRecordView, f64)> = None;
    for b in beasts {
        if !b.alive || !b.tags.iter().any(|t| t == "mount") {
            continue;
        }
        if injured_seasons.get(&b.id).copied().unwrap_or(0) > 0 {
            continue;
        }
        if (b.loyalty as i64) < loyalty_min_for(gd, owner_realm, b) {
            continue;
        }
        let bonus = b.mount_bonus_pct.unwrap_or_else(|| {
            let idx = b
                .realm_index
                .clamp(0, (default_by_realm.len().saturating_sub(1)) as i64)
                as usize;
            default_by_realm.get(idx).copied().unwrap_or(0.0)
        });
        if bonus <= 0.0 {
            continue;
        }
        // Equal bonuses fall to the higher realm, then stage, then the lowest id, whatever the slice order.
        let wins = best.is_none_or(|(cur, cur_bonus)| {
            bonus > cur_bonus
                || (bonus == cur_bonus
                    && (b.realm_index, b.stage, &cur.id) > (cur.realm_index, cur.stage, &b.id))
        });
        if wins {
            best = Some((b, bonus));
        }
    }
    best.map(|(b, bonus)| (b.name.clone(), bonus))
}

/// Returns active living, loyal combat companions ordered by ID.
#[must_use]
pub fn active_companions<'a>(
    gd: &GameData,
    owner_realm: i64,
    beasts: &'a [BeastRecordView],
) -> Vec<&'a BeastRecordView> {
    let mut out: Vec<&'a BeastRecordView> = beasts
        .iter()
        .filter(|b| {
            b.alive
                && b.active_in_combat
                && (b.loyalty as i64) >= loyalty_min_for(gd, owner_realm, b)
        })
        .collect();
    out.sort_by(|a, b| a.id.cmp(&b.id));
    out
}

/// Maximum spirit beast companion slots (`max_beasts_base + bonus_beast_slots`, min `1`).
#[must_use]
pub fn slot_cap(gd: &GameData, bonus_beast_slots: i64) -> i64 {
    let base = cfg_f64(&gd.creatures_linh_thu.config, "max_beasts_base", 1.0) as i64;
    (base + bonus_beast_slots).max(1)
}

/// Maximum active spirit insect colony slots (`colony_slots_base + pen_bonus + bonus_slots`, min `1`).
#[must_use]
pub fn colony_slot_cap(gd: &GameData, has_active_pen: bool, bonus_slots: i64) -> i64 {
    let base = cfg_f64(&gd.creatures_linh_trung.config, "colony_slots_base", 1.0) as i64;
    let pen_bonus = i64::from(has_active_pen);
    (base + pen_bonus + bonus_slots).max(1)
}

/// Inputs of [`beast_slots_total`].
#[derive(Debug, Default, Clone, Copy, PartialEq)]
pub struct BeastSlotInput {
    /// Effective soul strength (`than_hon`).
    pub than_hon_eff: f64,
    /// Sheet `beast_slots` total.
    pub beast_slots_stat: f64,
    /// Whether Capability #16 (Vạn Thú Đồng Tâm) is held.
    pub has_cap16: bool,
    /// Whether the Spirit Garden keystone is allocated (one beast only).
    pub has_spirit_garden: bool,
}

/// Structural spirit beast slot ceiling with every source (`beast_keeper.gd` `capacity_breakdown`).
#[must_use]
pub fn beast_slots_total(gd: &GameData, input: &BeastSlotInput) -> i64 {
    let cfg = &gd.creatures_linh_thu.config;
    let base = cfg_f64(cfg, "max_beasts_base", 1.0) as i64;
    let step = cfg_f64(cfg, "than_hon_per_extra_beast", 40.0).max(1.0);
    let mut total = base
        + gmath::floori(input.than_hon_eff / step).max(0)
        + gmath::floori(input.beast_slots_stat).max(0);
    if input.has_cap16 {
        total += crate::dao::capability_param_f64(gd, 16, "extra_beasts", 2.0) as i64;
    }
    if input.has_spirit_garden {
        total = total.min(1);
    }
    total.max(1)
}

/// Structural spirit beast slot ceiling honoring any structured `closes.life_rules.max_beasts` cap (`RC-W6AR1-06`).
#[must_use]
pub fn beast_slots_total_with_closes(
    gd: &GameData,
    input: &BeastSlotInput,
    max_beasts_override: Option<usize>,
) -> i64 {
    let mut total = beast_slots_total(gd, input);
    if let Some(cap) = max_beasts_override {
        total = total.min((cap as i64).max(1));
    }
    total.max(1)
}

/// Structural insect colony slot ceiling with every source (`insect_colony_keeper.gd`
/// `colony_slots_breakdown`): base, Ngự thú levels, an active pen and Capability #16.
#[must_use]
pub fn colony_slots_total(
    gd: &GameData,
    ngu_thu_level: i64,
    has_active_pen: bool,
    has_cap16: bool,
) -> i64 {
    let cfg = &gd.creatures_linh_trung.config;
    let per_levels = (cfg_f64(cfg, "colony_slots_per_skill_levels", 3.0) as i64).max(1);
    let mut bonus = ngu_thu_level.max(0) / per_levels;
    if has_cap16 {
        bonus += crate::dao::capability_param_f64(gd, 16, "extra_colony_slots", 1.0) as i64;
    }
    colony_slot_cap(gd, has_active_pen, bonus)
}

/// Returns `true` when dormant insect colonies are still inside grace window (`<= 8` seasons)
/// or protected by an active Spirit Beast Pen.
#[must_use]
pub fn colony_dormancy_protected(
    gd: &GameData,
    has_active_pen: bool,
    dormant_seasons: u32,
) -> bool {
    if has_active_pen {
        return true;
    }
    let grace = cfg_f64(
        &gd.creatures_linh_trung.config,
        "dormant_grace_seasons",
        8.0,
    ) as u32;
    dormant_seasons <= grace
}

/// Aggregates flat stat bonuses from active non-dormant insect colonies in deterministic order.
#[must_use]
pub fn insect_colony_mods(colonies: &[ColonyRecordView]) -> Vec<(String, String, f64)> {
    let mut sorted: Vec<&ColonyRecordView> = colonies
        .iter()
        .filter(|col| col.active && !col.dormant && col.population > 0)
        .collect();
    sorted.sort_by(|a, b| a.id.cmp(&b.id));
    let mut out = Vec::new();
    for col in sorted {
        for (stat, val) in col.stat_bonuses.iter() {
            if *val != 0.0 {
                out.push((format!("Colony: {}", col.id), stat.clone(), *val));
            }
        }
    }
    out
}

/// Infers the canonical beast `family_id` from `tags` via `creatures_linh_thu.json`'s
/// `family_inference_order` and per-family `match_tags` (`companion_rules.gd:204-215`).
#[must_use]
pub fn infer_family(gd: &GameData, tags: &[String]) -> Option<String> {
    let fams = gd
        .creatures_linh_thu
        .config
        .get("beast_families")
        .and_then(DataVal::as_map)?;
    let order_owned: Vec<String>;
    let order: Vec<&str> = if let Some(list) = gd
        .creatures_linh_thu
        .config
        .get("family_inference_order")
        .and_then(DataVal::as_list)
        .filter(|l| !l.is_empty())
    {
        order_owned = list
            .iter()
            .filter_map(DataVal::as_str)
            .map(str::to_owned)
            .collect();
        order_owned.iter().map(String::as_str).collect()
    } else {
        fams.keys().map(String::as_str).collect()
    };
    for fid in order {
        let Some(fdef) = fams.get(fid) else {
            continue;
        };
        let Some(match_tags) = fdef.get("match_tags").and_then(DataVal::as_list) else {
            continue;
        };
        if match_tags
            .iter()
            .filter_map(DataVal::as_str)
            .any(|mt| tags.iter().any(|t| t == mt))
        {
            return Some(fid.to_owned());
        }
    }
    None
}

/// Advances a spirit beast's `tu_vi` and normalizes stage promotions (`0..=max_stage`),
/// computing `new_level` and juvenile `mount_unlocked` matching `beast_keeper.gd:124-171`.
#[must_use]
pub fn advance_tu_vi(gd: &GameData, beast: &BeastRecordView, gain: f64) -> BeastTuViResult {
    let max_stage = cfg_f64(&gd.creatures_linh_thu.config, "max_stage", 3.0) as i64;
    let stage_req = cfg_f64(&gd.creatures_linh_thu.config, "stage_req", 100.0).max(1.0);
    let prev_stage = beast.stage.clamp(0, max_stage);
    let mut stage = prev_stage;
    let mut tv = (beast.tu_vi + gain.max(0.0)).max(0.0);
    let mut gained = 0_i64;
    while stage < max_stage && tv >= stage_req {
        tv -= stage_req;
        stage += 1;
        gained += 1;
    }
    if stage >= max_stage {
        stage = max_stage;
        tv = 0.0;
    }
    let new_level = (stage != prev_stage)
        .then(|| crate::cultivation::ladder::stage_first_level(gd, beast.realm_index, stage));
    let inferred_fam;
    let fam_id = if !beast.family_id.is_empty() {
        beast.family_id.as_str()
    } else {
        inferred_fam = infer_family(gd, &beast.tags);
        inferred_fam.as_deref().unwrap_or("")
    };
    let mount_unlocked = beast.hatched
        && !beast.tags.iter().any(|t| t == "mount")
        && !fam_id.is_empty()
        && gd
            .creatures_linh_thu
            .config
            .get("beast_families")
            .and_then(|fams| fams.get(fam_id))
            .is_some_and(|fdef| {
                if !fdef
                    .get("mount_eligible")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false)
                {
                    return false;
                }
                let Some(unlock) = fdef.get("mount_unlock").and_then(DataVal::as_map) else {
                    return false;
                };
                let min_r = unlock
                    .get("min_realm")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0);
                let min_s = unlock
                    .get("min_stage")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0);
                beast.realm_index >= min_r && stage >= min_s
            });
    BeastTuViResult {
        stage,
        tu_vi: tv,
        stages_gained: gained,
        at_cap: stage >= max_stage,
        new_level,
        mount_unlocked,
    }
}

/// Parses owned spirit insect colonies stored inside [`PersonRecord::insect_colonies`].
#[must_use]
pub fn parse_insect_colonies(person: &PersonRecord) -> Vec<ColonyRecordView> {
    let Some(raw) = &person.insect_colonies else {
        return Vec::new();
    };
    let val = DataVal::from_json(raw);
    let mut out = Vec::new();
    match val {
        DataVal::List(items) => {
            for item in items {
                if let Some(c) = parse_one_colony(&item, None) {
                    out.push(c);
                }
            }
        }
        DataVal::Map(map) => {
            for (k, v) in map.iter() {
                if let Some(c) = parse_one_colony(v, Some(k.as_str())) {
                    out.push(c);
                }
            }
        }
        _ => {}
    }
    out.sort_by(|a, b| a.id.cmp(&b.id));
    out
}

fn parse_one_colony(val: &DataVal, fallback_id: Option<&str>) -> Option<ColonyRecordView> {
    let map = val.as_map()?;
    let id = map.get("id").and_then(DataVal::as_str).or(fallback_id)?;
    let mut stat_bonuses = OrdMap::new();
    if let Some(bonuses) = map.get("stat_bonuses").and_then(DataVal::as_map) {
        for (sk, sv) in bonuses.iter() {
            if let Some(f) = sv.as_f64() {
                stat_bonuses.insert(sk.clone(), f);
            }
        }
    }
    let int = |live: &str, legacy: &str| {
        map.get(live)
            .or_else(|| map.get(legacy))
            .and_then(DataVal::as_i64)
    };
    let flag = |key: &str| map.get(key).and_then(DataVal::as_bool);
    // Live colonies carry `mode` (`breed`, `maintain`, `dormant`; anything else means `maintain`).
    // Records written before that carry `active`/`dormant` flags.
    let (active, dormant) = match map.get("mode").and_then(DataVal::as_str) {
        Some(mode) => (mode != "dormant", mode == "dormant"),
        None if map.contains_key("active") || map.contains_key("dormant") => (
            flag("active").unwrap_or(false),
            flag("dormant").unwrap_or(false),
        ),
        None => (true, false),
    };
    Some(ColonyRecordView {
        id: id.to_owned(),
        species_id: map
            .get("species_id")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned(),
        realm_index: int("tier", "realm_index").unwrap_or(0).max(0),
        population: int("count", "population")
            .unwrap_or(1)
            .clamp(0, i64::from(u32::MAX)) as u32,
        active,
        dormant,
        dormant_seasons: map
            .get("dormant_seasons")
            .and_then(DataVal::as_i64)
            .unwrap_or(0)
            .max(0) as u32,
        stat_bonuses,
    })
}

fn mount_bonus_by_realm(gd: &GameData) -> Vec<f64> {
    for key in ["mount_travel_speed_pct", "mount_travel_speed_pct_by_realm"] {
        if let Some(list) = gd
            .creatures_linh_thu
            .config
            .get(key)
            .and_then(DataVal::as_list)
        {
            let parsed: Vec<f64> = list.iter().filter_map(DataVal::as_f64).collect();
            if !parsed.is_empty() {
                return parsed;
            }
        }
    }
    vec![15.0, 25.0, 35.0, 45.0, 55.0]
}

fn cfg_f64(cfg: &OrdMap<String, DataVal>, key: &str, default: f64) -> f64 {
    cfg.get(key).and_then(DataVal::as_f64).unwrap_or(default)
}
