//! Pure spirit beast (`linh thu`) and spirit insect colony (`linh trung`) stat providers.

use sim_core::OrdMap;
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

/// Selects the single highest-bonus living, hatched, loyal `"mount"` beast (non-stacking).
#[must_use]
pub fn mount_mod(
    gd: &GameData,
    owner_realm: i64,
    beasts: &[BeastRecordView],
) -> Option<(String, f64)> {
    let default_by_realm = mount_bonus_by_realm(gd);
    let mut best: Option<(String, f64)> = None;
    for b in beasts {
        if !b.alive || !b.hatched || !b.tags.iter().any(|t| t == "mount") {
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
        match &best {
            None => best = Some((b.name.clone(), bonus)),
            Some((_, prev)) if bonus > *prev => best = Some((b.name.clone(), bonus)),
            Some((prev_name, prev)) if bonus == *prev && b.id < *prev_name => {
                best = Some((b.name.clone(), bonus));
            }
            _ => {}
        }
    }
    best
}

/// Returns active living, hatched, loyal combat companions ordered by ID.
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
                && b.hatched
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
        "dormancy_grace_seasons",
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

/// Advances a spirit beast's `tu_vi` and normalizes stage promotions (`0..=max_stage`).
#[must_use]
pub fn advance_tu_vi(gd: &GameData, beast: &BeastRecordView, gain: f64) -> BeastTuViResult {
    let max_stage = cfg_f64(&gd.creatures_linh_thu.config, "max_stage", 3.0) as i64;
    let stage_req = cfg_f64(&gd.creatures_linh_thu.config, "stage_req", 100.0).max(1.0);
    let mut stage = beast.stage.clamp(0, max_stage);
    let mut tv = (beast.tu_vi + gain.max(0.0)).max(0.0);
    let mut gained = 0_i64;
    while stage < max_stage && tv >= stage_req {
        tv -= stage_req;
        stage += 1;
        gained += 1;
    }
    if stage >= max_stage {
        stage = max_stage;
        tv = tv.min(stage_req);
    }
    BeastTuViResult {
        stage,
        tu_vi: tv,
        stages_gained: gained,
        at_cap: stage >= max_stage,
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
    Some(ColonyRecordView {
        id: id.to_owned(),
        species_id: map
            .get("species_id")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned(),
        realm_index: map
            .get("realm_index")
            .and_then(DataVal::as_i64)
            .unwrap_or(0),
        population: map
            .get("population")
            .and_then(DataVal::as_i64)
            .unwrap_or(0)
            .max(0) as u32,
        active: map
            .get("active")
            .and_then(DataVal::as_bool)
            .unwrap_or(false),
        dormant: map
            .get("dormant")
            .and_then(DataVal::as_bool)
            .unwrap_or(false),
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
            .get(&key.to_owned())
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
    cfg.get(&key.to_owned())
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}
