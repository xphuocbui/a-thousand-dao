//! Sect development tracks (Formula F1/F2/F19), upkeep, and vassal tribute via `MoneyLedger`.
//!
//! Mirrors `src/gameplay/sects/sect_economy.gd`.

use std::sync::OnceLock;

use serde_json::{Map, Value};
use sim_core::{OrdMap, SectId, SimResult, gmath};
use sim_data::{DataVal, GameData, SectRecord};
use sim_state::{Holder, MoneyCause, WorldDb};

/// Canonical development track names matching `SectEconomy.TRACKS`.
pub const SECT_TRACKS: [&str; 4] = ["holdings", "institutions", "military", "trade"];

/// Economy tuning matching `sects_members.json:economy`.
#[derive(Debug, Clone)]
pub struct SectEconomyConfig {
    pub growth_g: f64,
    pub c0: [f64; 4],
    pub vassal_weight: f64,
    pub upkeep_rate: f64,
    pub tribute_frac: f64,
    pub mix_military_base: f64,
    pub mix_military_step: f64,
    pub mix_military_min: f64,
    pub mix_military_max: f64,
}

impl Default for SectEconomyConfig {
    fn default() -> Self {
        Self {
            growth_g: 1.4,
            c0: [2000.0, 2500.0, 2000.0, 1500.0],
            vassal_weight: 0.5,
            upkeep_rate: 0.01,
            tribute_frac: 0.15,
            mix_military_base: 0.3,
            mix_military_step: 0.1,
            mix_military_min: 0.1,
            mix_military_max: 0.5,
        }
    }
}

static SECT_ECO_CACHE: OnceLock<SectEconomyConfig> = OnceLock::new();

impl SectEconomyConfig {
    /// Loads sect economy tuning directly from `gd.sects_members.config["economy"]`.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self::default();
        let Some(eco) = gd.sects_members.config.get("economy") else {
            return cfg;
        };
        if let Some(g) = eco.get("g").and_then(DataVal::as_f64) {
            cfg.growth_g = g.max(1.01);
        }
        if let Some(c0_map) = eco.get("c0") {
            for (idx, tr) in SECT_TRACKS.iter().enumerate() {
                if let Some(v) = c0_map.get(tr).and_then(DataVal::as_f64) {
                    cfg.c0[idx] = v.max(1.0);
                }
            }
        }
        if let Some(wv) = eco.get("w_v").and_then(DataVal::as_f64) {
            cfg.vassal_weight = wv.clamp(0.0, 1.0);
        }
        if let Some(u) = eco.get("u").and_then(DataVal::as_f64) {
            cfg.upkeep_rate = u.max(0.0);
        }
        if let Some(v) = eco.get("mix_military_base").and_then(DataVal::as_f64) {
            cfg.mix_military_base = v;
        }
        if let Some(v) = eco.get("mix_military_step").and_then(DataVal::as_f64) {
            cfg.mix_military_step = v;
        }
        if let Some(v) = eco.get("mix_military_min").and_then(DataVal::as_f64) {
            cfg.mix_military_min = v;
        }
        if let Some(v) = eco.get("mix_military_max").and_then(DataVal::as_f64) {
            cfg.mix_military_max = v;
        }
        cfg
    }

    fn c0_of(&self, track: &str) -> f64 {
        match track {
            "holdings" => self.c0[0],
            "institutions" => self.c0[1],
            "military" => self.c0[2],
            "trade" => self.c0[3],
            _ => self.c0[0],
        }
    }
}

/// Seeds the cached [`SectEconomyConfig`] from loaded [`GameData`].
pub fn init_sect_economy_from_gd(gd: &GameData) {
    if gd.sects_members.config.contains_key("economy") {
        let _ = SECT_ECO_CACHE.set(SectEconomyConfig::from_game_data(gd));
    }
}

/// Returns the cached [`SectEconomyConfig`] (falling back to JSON-aligned defaults).
#[must_use]
pub fn sect_economy_config() -> &'static SectEconomyConfig {
    static FB: OnceLock<SectEconomyConfig> = OnceLock::new();
    SECT_ECO_CACHE
        .get()
        .unwrap_or_else(|| FB.get_or_init(SectEconomyConfig::default))
}

/// F1: cost of level `level` of `track`.
#[must_use]
pub fn level_cost(cfg: &SectEconomyConfig, track: &str, level: i32) -> f64 {
    cfg.c0_of(track) * gmath::pow(cfg.growth_g, f64::from(level - 1))
}

/// F1: cumulative invested stones to reach `level`.
#[must_use]
pub fn total_cost(cfg: &SectEconomyConfig, track: &str, level: f64) -> f64 {
    cfg.c0_of(track) * (gmath::pow(cfg.growth_g, level) - 1.0) / (cfg.growth_g - 1.0).max(1e-9)
}

/// F1 inverse: real level bought by `invested`.
#[must_use]
pub fn level_of(cfg: &SectEconomyConfig, track: &str, invested: f64) -> f64 {
    let inner = 1.0 + (cfg.growth_g - 1.0) * invested.max(0.0) / cfg.c0_of(track).max(1e-9);
    gmath::log(inner.max(1e-9)) / gmath::log(cfg.growth_g.max(1.000_001))
}

/// Reads `invested[track]` from a [`SectRecord`].
#[must_use]
pub fn invested_of(sect: &SectRecord, track: &str) -> f64 {
    sect.invested
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get(track))
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
}

/// Reads `levels[track]` from a [`SectRecord`].
#[must_use]
pub fn level_field_of(sect: &SectRecord, track: &str) -> i32 {
    sect.levels
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|m| m.get(track))
        .and_then(Value::as_i64)
        .unwrap_or(0) as i32
}

/// F1: effective track level (for great sects, includes `w_v` of active vassals' investment).
#[must_use]
pub fn effective_level(cfg: &SectEconomyConfig, db: &WorldDb, sect_id: SectId, track: &str) -> f64 {
    let Some(sect) = db.sects.get(sect_id) else {
        return 0.0;
    };
    let own = invested_of(sect, track);
    if sect.kind.as_deref() != Some("great") {
        return level_of(cfg, track, own);
    }
    let sid_s = sect_id.to_string();
    let mut vass = 0.0;
    for (_, s) in db.sects.iter() {
        if s.lord_id.as_deref() == Some(sid_s.as_str()) && s.status.as_deref() == Some("active") {
            vass += invested_of(s, track);
        }
    }
    level_of(cfg, track, own + cfg.vassal_weight * vass)
}

/// F1/F2: free level `ceil(effective_level / 2)` for all 4 tracks.
#[must_use]
pub fn free_levels_all(
    cfg: &SectEconomyConfig,
    db: &WorldDb,
    sect_id: SectId,
) -> OrdMap<String, i32> {
    let mut out = OrdMap::new();
    for tr in SECT_TRACKS {
        let eff = effective_level(cfg, db, sect_id, tr);
        let free = (eff * 0.5 - 1e-9).ceil().max(0.0) as i32;
        out.insert(tr.to_owned(), free);
    }
    out
}

/// Batch free levels across every active sect in one `O(S)` pass.
#[must_use]
pub fn free_levels_by_sect(
    cfg: &SectEconomyConfig,
    db: &WorldDb,
) -> OrdMap<SectId, OrdMap<String, i32>> {
    let mut vass_by_lord: OrdMap<String, [f64; 4]> = OrdMap::new();
    for (_, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") {
            continue;
        }
        if let Some(lid) = s.lord_id.as_deref().filter(|l| !l.is_empty()) {
            let acc = if let Some(v) = vass_by_lord.get_mut(&lid.to_owned()) {
                v
            } else {
                vass_by_lord.insert(lid.to_owned(), [0.0; 4]);
                if let Some(v) = vass_by_lord.get_mut(&lid.to_owned()) {
                    v
                } else {
                    continue;
                }
            };
            for (i, tr) in SECT_TRACKS.iter().enumerate() {
                acc[i] += invested_of(s, tr);
            }
        }
    }
    let mut out = OrdMap::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") {
            continue;
        }
        let is_great = s.kind.as_deref() == Some("great");
        let vass = vass_by_lord
            .get(&sid.to_string())
            .copied()
            .unwrap_or([0.0; 4]);
        let mut tr_map = OrdMap::new();
        for (i, tr) in SECT_TRACKS.iter().enumerate() {
            let t = if is_great {
                level_of(cfg, tr, invested_of(s, tr) + cfg.vassal_weight * vass[i])
            } else {
                f64::from(level_field_of(s, tr))
            };
            let free = (t * 0.5 - 1e-9).ceil().max(0.0) as i32;
            tr_map.insert((*tr).to_owned(), free);
        }
        out.insert(sid, tr_map);
    }
    out
}

/// F1: seasonal upkeep across all 4 tracks (`u * C`).
#[must_use]
pub fn upkeep(cfg: &SectEconomyConfig, sect: &SectRecord) -> f64 {
    SECT_TRACKS
        .iter()
        .map(|tr| cfg.upkeep_rate * invested_of(sect, tr))
        .sum()
}

/// Initializes each sect's `invested` and `spend` from its authored `levels`.
pub fn seed_investment(cfg: &SectEconomyConfig, db: &mut WorldDb) {
    let sids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sids {
        let Some(sect) = db.sects.get_mut(sid) else {
            continue;
        };
        let mut inv = Map::new();
        let mut sp = Map::new();
        for tr in SECT_TRACKS {
            let lv = f64::from(level_field_of(sect, tr));
            let c_val = total_cost(cfg, tr, lv);
            inv.insert(tr.to_owned(), Value::from(c_val));
            sp.insert(tr.to_owned(), Value::from(cfg.upkeep_rate * c_val));
        }
        sect.invested = Some(Value::Object(inv));
        sect.spend = Some(Value::Object(sp));
    }
}

/// F19: selects the track a sect's seasonal investment goes to.
#[must_use]
pub fn invest_track(cfg: &SectEconomyConfig, sect: &SectRecord) -> &'static str {
    if let Some(Value::Object(trouble)) = sect.track_trouble.as_ref() {
        for tr in SECT_TRACKS {
            if trouble.get(tr).and_then(Value::as_i64).unwrap_or(0) > 0 {
                return tr;
            }
        }
    }
    let total: f64 = SECT_TRACKS.iter().map(|tr| invested_of(sect, tr)).sum();
    if total <= 0.0 {
        return "holdings";
    }
    let war = sect
        .dials
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|d| d.get("war_readiness"))
        .and_then(Value::as_i64)
        .unwrap_or(2) as f64;
    let mil_target = (cfg.mix_military_base + cfg.mix_military_step * (war - 2.0))
        .clamp(cfg.mix_military_min, cfg.mix_military_max);
    let mil_share = invested_of(sect, "military") / total;
    if mil_share < mil_target {
        return "military";
    }
    let mut best = "holdings";
    let mut best_val = f64::MAX;
    for tr in ["holdings", "institutions", "trade"] {
        let v = invested_of(sect, tr);
        if v < best_val {
            best_val = v;
            best = tr;
        }
    }
    best
}

/// Charges seasonal track upkeep (burned via `MoneyLedger`) and vassal-to-lord tribute transfers.
pub fn season_upkeep_and_tribute(
    cfg: &SectEconomyConfig,
    db: &mut WorldDb,
) -> SimResult<(f64, f64)> {
    let active: Vec<(SectId, f64, Option<SectId>)> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .map(|(sid, s)| {
            let up = upkeep(cfg, s);
            let lord = s.lord_id.as_deref().and_then(|l| l.parse::<SectId>().ok());
            (sid, up, lord)
        })
        .collect();
    let mut burned_total = 0.0;
    let mut tribute_total = 0.0;
    for (sid, up, lord_opt) in active {
        if up > 0.0 {
            let bal = db.ledger.balance(&Holder::Sect(sid));
            let pay = up.min(bal);
            if pay > 0.0 {
                burned_total += db
                    .ledger
                    .burn(&Holder::Sect(sid), pay, &MoneyCause::Upkeep)?;
            }
        }
        if let Some(lord_id) = lord_opt
            && db
                .sects
                .get(lord_id)
                .is_some_and(|l| l.status.as_deref() == Some("active"))
        {
            let bal = db.ledger.balance(&Holder::Sect(sid));
            let trib = (bal * cfg.tribute_frac).max(0.0);
            if trib > 0.0 {
                tribute_total += db.ledger.transfer(
                    &Holder::Sect(sid),
                    &Holder::Sect(lord_id),
                    trib,
                    &MoneyCause::Moved("tribute".to_owned()),
                )?;
            }
        }
    }
    Ok((burned_total, tribute_total))
}
