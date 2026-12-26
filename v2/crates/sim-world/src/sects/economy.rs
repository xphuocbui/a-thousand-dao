//! Sect development tracks (Formula F1/F2/F19), upkeep, and vassal tribute via `MoneyLedger`.
//!
//! Mirrors `src/gameplay/sects/sect_economy.gd`.

use std::sync::{Mutex, OnceLock};

use serde_json::{Map, Value};
use sim_core::{OrdMap, SectId, SimResult, fnv1a_64_str, gmath};
use sim_data::{DataVal, GameData, SectRecord};
use sim_state::{Holder, MoneyCause, WorldDb};

pub use super::economy_treasury::{TreasuryStockEntry, treasury_stock_for};

/// Canonical development track names matching `SectEconomy.TRACKS`.
pub const SECT_TRACKS: [&str; 4] = ["holdings", "institutions", "military", "trade"];

/// Economy tuning matching `sects_members.json:economy`.
#[derive(Debug, Clone)]
pub struct SectEconomyConfig {
    pub growth_g: f64,
    pub c0: [f64; 4],
    pub vassal_weight: f64,
    pub upkeep_rate: f64,
    /// Middle-dial tribute rate (`tax = 2`), kept for callers that show one number.
    pub tribute_frac: f64,
    /// Tribute rate at the lord's lowest tax dial.
    pub tribute_floor: f64,
    /// Tribute rate at the lord's highest tax dial.
    pub tribute_ceil: f64,
    /// Seasons of unpaid upkeep before a track loses a level.
    pub unpaid_seasons_to_fall: i64,
    /// Seasons a fallen track stays the sect's first repair.
    pub trouble_seasons: i64,
    pub mix_military_base: f64,
    pub mix_military_step: f64,
    pub mix_military_min: f64,
    pub mix_military_max: f64,
    /// F19 relative weights for non-military tracks `[holdings, institutions, trade]`.
    pub mix_rest: [f64; 3],
    /// F2 seat capacity base for great sects.
    pub cap_base_great: i64,
    /// F2 seat capacity base for minor sects.
    pub cap_base_minor: i64,
    /// F2 seat capacity scale factor `i`.
    pub intake_i: f64,
    /// F17 intake target fill fraction.
    pub intake_target: f64,
    /// F17 recruitment curve by dial `0..=4`.
    pub rec_k: [f64; 5],
    /// Stipend-shortfall desertion share.
    pub desert_share: f64,
    /// F4 tribute payout share by `loyalty_state`.
    pub pay_by_state: OrdMap<String, f64>,
    /// Strained seasons before a sect is treated as collapsing for unpaid upkeep.
    pub collapse_seasons: i64,
    /// Number of seasons kept in `mil_hist` (including the current season).
    pub mil_window: usize,
}

impl Default for SectEconomyConfig {
    fn default() -> Self {
        let mut pay_by_state = OrdMap::new();
        pay_by_state.insert("loyal".to_owned(), 1.0);
        pay_by_state.insert("restless".to_owned(), 1.0);
        pay_by_state.insert("defiant".to_owned(), 0.5);
        pay_by_state.insert("rebelling".to_owned(), 0.0);
        pay_by_state.insert("independent".to_owned(), 0.0);
        Self {
            growth_g: 1.4,
            c0: [2000.0, 2500.0, 2000.0, 1500.0],
            vassal_weight: 0.5,
            upkeep_rate: 0.01,
            tribute_frac: 0.175,
            tribute_floor: 0.05,
            tribute_ceil: 0.3,
            unpaid_seasons_to_fall: 2,
            trouble_seasons: 4,
            mix_military_base: 0.3,
            mix_military_step: 0.1,
            mix_military_min: 0.1,
            mix_military_max: 0.5,
            mix_rest: [0.25, 0.20, 0.25],
            cap_base_great: 160,
            cap_base_minor: 25,
            intake_i: 0.25,
            intake_target: 0.9,
            rec_k: [0.05, 0.08, 0.1, 0.15, 0.2],
            desert_share: 0.05,
            pay_by_state,
            collapse_seasons: 4,
            mil_window: 4,
        }
    }
}

const MAX_SECT_ECO_CACHE: usize = 64;

static SECT_ECO_CACHE: OnceLock<SectEconomyConfig> = OnceLock::new();
static SECT_ECO_LATEST: Mutex<Option<(u64, SectEconomyConfig)>> = Mutex::new(None);
static SECT_ECO_KEYED: Mutex<Option<OrdMap<u64, SectEconomyConfig>>> = Mutex::new(None);

impl SectEconomyConfig {
    /// Loads sect economy tuning directly from `gd.sects_members.config["economy"]`.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self::default();
        if let Some(pol) = gd.sects_members.config.get("politics")
            && let Some(cs) = pol.get("collapse_seasons").and_then(DataVal::as_i64)
        {
            cfg.collapse_seasons = cs.max(1);
        }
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
        if let Some(v) = eco.get("r_floor").and_then(DataVal::as_f64) {
            cfg.tribute_floor = v.clamp(0.0, 1.0);
        }
        if let Some(v) = eco.get("r_ceil").and_then(DataVal::as_f64) {
            cfg.tribute_ceil = v.clamp(cfg.tribute_floor, 1.0);
        }
        cfg.tribute_frac = f64::midpoint(cfg.tribute_floor, cfg.tribute_ceil);
        if let Some(v) = eco.get("unpaid_seasons_to_fall").and_then(DataVal::as_i64) {
            cfg.unpaid_seasons_to_fall = v.max(1);
        }
        if let Some(v) = eco.get("trouble_seasons").and_then(DataVal::as_i64) {
            cfg.trouble_seasons = v.max(0);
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
        if let Some(rest) = eco.get("mix_rest") {
            for (i, tr) in ["holdings", "institutions", "trade"].iter().enumerate() {
                if let Some(v) = rest.get(tr).and_then(DataVal::as_f64) {
                    cfg.mix_rest[i] = v.max(0.0);
                }
            }
        }
        if let Some(cb) = eco.get("cap_base") {
            if let Some(v) = cb.get("great").and_then(DataVal::as_i64) {
                cfg.cap_base_great = v.max(1);
            }
            if let Some(v) = cb.get("minor").and_then(DataVal::as_i64) {
                cfg.cap_base_minor = v.max(1);
            }
        }
        if let Some(v) = eco.get("i").and_then(DataVal::as_f64) {
            cfg.intake_i = v.max(0.0);
        }
        if let Some(v) = eco.get("intake_target").and_then(DataVal::as_f64) {
            cfg.intake_target = v.clamp(0.0, 1.0);
        }
        if let Some(DataVal::List(list)) = eco.get("rec_k") {
            for (idx, item) in list.iter().take(5).enumerate() {
                if let Some(v) = item.as_f64() {
                    cfg.rec_k[idx] = v.clamp(0.0, 1.0);
                }
            }
        }
        if let Some(v) = eco.get("desert_share").and_then(DataVal::as_f64) {
            cfg.desert_share = v.clamp(0.0, 1.0);
        }
        if let Some(DataVal::Map(entries)) = eco.get("pay_by_state") {
            for (k, v) in entries.iter() {
                if let Some(f) = v.as_f64() {
                    cfg.pay_by_state.insert(k.clone(), f.clamp(0.0, 1.0));
                }
            }
        }
        if let Some(mw) = gd
            .economy
            .sections
            .get("demand")
            .and_then(|d| d.get("mil_window"))
            .or_else(|| eco.get("mil_window"))
            .and_then(DataVal::as_i64)
        {
            cfg.mil_window = mw.max(1) as usize;
        }
        cfg
    }

    /// Deterministic 64-bit cache key covering all fields including `pay_by_state` (`RC6-03-P1-18`).
    #[must_use]
    pub fn cache_key(&self) -> u64 {
        let mut pbs: Vec<(&String, f64)> = self.pay_by_state.iter().map(|(k, &v)| (k, v)).collect();
        pbs.sort_by(|a, b| a.0.cmp(b.0));
        let pbs_s: String = pbs
            .iter()
            .map(|(k, v)| format!("{k}={v:.6}"))
            .collect::<Vec<_>>()
            .join(",");
        fnv1a_64_str(&format!(
            "{:.6}|{:?}|{:.6}|{:.6}|{:.6}|{:.6}|{}|{}|{:.4}|{:.4}|{:.4}|{:.4}|{:?}|{}:{}:{:.4}:{:.4}:{:?}:{:.4}:{}:{}|{}",
            self.growth_g,
            self.c0,
            self.vassal_weight,
            self.upkeep_rate,
            self.tribute_floor,
            self.tribute_ceil,
            self.unpaid_seasons_to_fall,
            self.trouble_seasons,
            self.mix_military_base,
            self.mix_military_step,
            self.mix_military_min,
            self.mix_military_max,
            self.mix_rest,
            self.cap_base_great,
            self.cap_base_minor,
            self.intake_i,
            self.intake_target,
            self.rec_k,
            self.desert_share,
            self.collapse_seasons,
            self.mil_window,
            pbs_s,
        ))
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

/// Seeds the keyed [`SectEconomyConfig`] cache (and sibling sect configs) from loaded [`GameData`].
pub fn init_sect_economy_from_gd(gd: &GameData) {
    crate::sects::members::init_members_config_from_gd(gd);
    crate::sects::succession::init_succession_config_from_gd(gd);
    crate::sects::works_eval::init_works_knobs_from_gd(gd);
    crate::sects::politics::init_leader_trait_pulls_from_gd(gd);
    if gd.sects_members.config.contains_key("economy") {
        let cfg = SectEconomyConfig::from_game_data(gd);
        let key = cfg.cache_key();
        if let Ok(mut guard) = SECT_ECO_KEYED.lock() {
            let map = guard.get_or_insert_with(OrdMap::new);
            if map.len() >= MAX_SECT_ECO_CACHE && !map.contains_key(&key) {
                map.clear();
            }
            map.insert(key, cfg.clone());
        }
        if let Ok(mut latest) = SECT_ECO_LATEST.lock() {
            *latest = Some((key, cfg.clone()));
        }
        let _ = SECT_ECO_CACHE.set(cfg);
    }
}

/// Returns the cached [`SectEconomyConfig`] keyed directly from `gd` (never pinned stale).
#[must_use]
pub fn sect_economy_config_for(gd: &GameData) -> SectEconomyConfig {
    let cfg = SectEconomyConfig::from_game_data(gd);
    let key = cfg.cache_key();
    if let Ok(mut guard) = SECT_ECO_KEYED.lock() {
        let map = guard.get_or_insert_with(OrdMap::new);
        if let Some(hit) = map.get(&key) {
            return hit.clone();
        }
        if map.len() >= MAX_SECT_ECO_CACHE {
            map.clear();
        }
        map.insert(key, cfg.clone());
    }
    cfg
}

/// Returns the most recently initialized [`SectEconomyConfig`] (owned clone; avoids stale `OnceLock`).
#[must_use]
pub fn sect_economy_config_current() -> SectEconomyConfig {
    if let Ok(latest) = SECT_ECO_LATEST.lock()
        && let Some((_, ref cfg)) = *latest
    {
        return cfg.clone();
    }
    SectEconomyConfig::default()
}

/// Returns the legacy `&'static` [`SectEconomyConfig`]; prefer [`sect_economy_config_for`] or
/// [`sect_economy_config_current`] which read the keyed/latest `GameData` cache (`RC15-3B-P3-05`).
#[must_use]
pub fn sect_economy_config() -> &'static SectEconomyConfig {
    static FB: OnceLock<SectEconomyConfig> = OnceLock::new();
    SECT_ECO_CACHE
        .get()
        .unwrap_or_else(|| FB.get_or_init(sect_economy_config_current))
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

/// Investment behind `track`: the recorded stones, or what the authored level is worth when the
/// sect was never seeded.
#[must_use]
pub fn invested_or_authored(cfg: &SectEconomyConfig, sect: &SectRecord, track: &str) -> f64 {
    let recorded = sect.invested.as_ref().and_then(|m| m.get(track));
    recorded
        .and_then(Value::as_f64)
        .unwrap_or_else(|| total_cost(cfg, track, f64::from(level_field_of(sect, track))))
}

/// Writes `value` under `key` of an object field, creating the object when missing.
pub(crate) fn set_entry(field: &mut Option<Value>, key: &str, value: Value) {
    if let Some(Value::Object(m)) = field {
        m.insert(key.to_owned(), value);
    } else {
        let mut m = Map::new();
        m.insert(key.to_owned(), value);
        *field = Some(Value::Object(m));
    }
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
    let own = invested_or_authored(cfg, sect, track);
    if sect.kind.as_deref() != Some("great") {
        return level_of(cfg, track, own);
    }
    let sid_s = sect_id.to_string();
    let mut vass = 0.0;
    for (_, s) in db.sects.iter() {
        if s.lord_id.as_deref() == Some(sid_s.as_str()) && s.status.as_deref() == Some("active") {
            vass += invested_or_authored(cfg, s, track);
        }
    }
    level_of(cfg, track, own + cfg.vassal_weight * vass)
}

/// F1/F2: free level `ceil(effective_level / 2)` for all 4 tracks (integer level for minor sects).
#[must_use]
pub fn free_levels_all(
    cfg: &SectEconomyConfig,
    db: &WorldDb,
    sect_id: SectId,
) -> OrdMap<String, i32> {
    let mut out = OrdMap::new();
    let Some(sect) = db.sects.get(sect_id) else {
        return out;
    };
    let is_great = sect.kind.as_deref() == Some("great");
    for tr in SECT_TRACKS {
        let eff = if is_great {
            effective_level(cfg, db, sect_id, tr)
        } else {
            f64::from(level_field_of(sect, tr))
        };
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
                acc[i] += invested_or_authored(cfg, s, tr);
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
                level_of(
                    cfg,
                    tr,
                    invested_or_authored(cfg, s, tr) + cfg.vassal_weight * vass[i],
                )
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
        .map(|tr| cfg.upkeep_rate * invested_or_authored(cfg, sect, tr))
        .sum()
}

/// Fills `invested` and `spend` for every sect from its authored `levels`.
///
/// Idempotent: a track that already has recorded investment is left alone, so it is safe to call
/// at world generation, on load, and again later.
pub fn seed_investment(cfg: &SectEconomyConfig, db: &mut WorldDb) {
    let sids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sids {
        if let Some(sect) = db.sects.get_mut(sid) {
            ensure_seeded(cfg, sect);
        }
    }
}

/// Seeds the missing tracks of one sect. Returns true when anything was filled in.
pub fn ensure_seeded(cfg: &SectEconomyConfig, sect: &mut SectRecord) -> bool {
    let mut changed = false;
    for tr in SECT_TRACKS {
        let recorded = sect.invested.as_ref().and_then(|m| m.get(tr));
        if recorded.and_then(Value::as_f64).is_some() {
            continue;
        }
        let worth = invested_or_authored(cfg, sect, tr);
        set_entry(&mut sect.invested, tr, Value::from(worth));
        set_entry(&mut sect.spend, tr, Value::from(cfg.upkeep_rate * worth));
        changed = true;
    }
    changed
}

/// F19: selects the track a sect's seasonal investment goes to.
#[must_use]
pub fn invest_track(cfg: &SectEconomyConfig, sect: &SectRecord) -> &'static str {
    invest_track_with_first(cfg, sect, "")
}

/// F19: simultaneous-deficit track selector matching `v1:sect_economy.gd:235-287`, with `1e-9`
/// tie tolerance, optional `first_track` tie-break, and lowest next-level marginal cost tie-break.
#[must_use]
pub fn invest_track_with_first(
    cfg: &SectEconomyConfig,
    sect: &SectRecord,
    first_track: &str,
) -> &'static str {
    if let Some(Value::Object(trouble)) = sect.track_trouble.as_ref() {
        for tr in SECT_TRACKS {
            if trouble.get(tr).and_then(Value::as_i64).unwrap_or(0) > 0 {
                return tr;
            }
        }
    }
    let total: f64 = SECT_TRACKS.iter().map(|tr| invested_of(sect, tr)).sum();
    if total <= 0.0 && SECT_TRACKS.contains(&first_track) {
        return match first_track {
            "institutions" => "institutions",
            "military" => "military",
            "trade" => "trade",
            _ => "holdings",
        };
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
    let rest_sum = (cfg.mix_rest[0] + cfg.mix_rest[1] + cfg.mix_rest[2]).max(1e-9);
    let inv_rest = (1.0 - mil_target) / rest_sum;
    let inv_tot = if total > 0.0 { 1.0 / total } else { 0.0 };
    let deficits = [
        inv_rest * cfg.mix_rest[0] - invested_of(sect, "holdings") * inv_tot,
        inv_rest * cfg.mix_rest[1] - invested_of(sect, "institutions") * inv_tot,
        mil_target - invested_of(sect, "military") * inv_tot,
        inv_rest * cfg.mix_rest[2] - invested_of(sect, "trade") * inv_tot,
    ];
    let max_d = deficits.iter().copied().fold(f64::NEG_INFINITY, f64::max);
    let bar = max_d - 1e-9;
    let tied: Vec<&'static str> = SECT_TRACKS
        .iter()
        .copied()
        .enumerate()
        .filter(|(i, _)| deficits[*i] >= bar)
        .map(|(_, tr)| tr)
        .collect();
    if tied.len() == 1 {
        return tied[0];
    }
    if let Some(&ft) = tied.iter().find(|&&tr| tr == first_track) {
        return ft;
    }
    let mut best = tied[0];
    let mut best_cost = f64::INFINITY;
    for tr in tied {
        let lv = gmath::floori(level_of(cfg, tr, invested_of(sect, tr))) as f64;
        let cost = total_cost(cfg, tr, lv + 1.0) - total_cost(cfg, tr, lv);
        if cost < best_cost - 1e-9 {
            best_cost = cost;
            best = tr;
        }
    }
    best
}

/// One season of every active sect (v1 `SectEconomy.season`): track upkeep, half burned in cash and
/// half owed in goods, a lost level after two unpaid seasons, and vassal tribute on gross income.
///
/// Caller contract: `s.cash_costs` must be reset at the start of `S7a_money` (e.g. `world_money.rs`)
/// before stipends and this pass run, because both accumulate into `s.cash_costs` via `add_cash_cost`.
///
/// `goods_frac` is the share of upkeep paid in kind. Returns `(upkeep cash burned, tribute moved)`.
pub fn season_upkeep_and_tribute(
    cfg: &SectEconomyConfig,
    db: &mut WorldDb,
    goods_frac: f64,
) -> SimResult<(f64, f64)> {
    let collapse_seasons = cfg.collapse_seasons;
    let active: Vec<SectId> = db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref() == Some("active"))
        .map(|(sid, _)| sid)
        .collect();
    let mut burned_total = 0.0;
    for &sid in &active {
        let up = {
            let Some(s) = db.sects.get_mut(sid) else {
                continue;
            };
            // Match v1 `sect_economy.gd:332`: seeding happens at worldgen only (`RC6-03-P3-11`).
            if s.invested.as_ref().and_then(Value::as_object).is_none() {
                continue;
            }
            let mil = s
                .spend
                .as_ref()
                .and_then(|m| m.get("military"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            push_mil_history(s, mil, cfg.mil_window.saturating_sub(1));
            for tr in SECT_TRACKS {
                let v = cfg.upkeep_rate * invested_of(s, tr);
                set_entry(&mut s.spend, tr, Value::from(v));
            }
            upkeep(cfg, s)
        };
        let due = up * (1.0 - goods_frac);
        let pay = due.min(db.ledger.balance(&Holder::Sect(sid))).max(0.0);
        let paid = if pay > 0.0 {
            db.ledger
                .burn(&Holder::Sect(sid), pay, &MoneyCause::Upkeep)?
        } else {
            0.0
        };
        burned_total += paid;
        if let Some(s) = db.sects.get_mut(sid) {
            s.kind_due = Some(s.kind_due.unwrap_or(0.0) + up * goods_frac);
            add_cash_cost(s, paid);
            let strained_for = s.strained_for.as_ref().and_then(Value::as_i64).unwrap_or(0);
            let missed = paid + 1e-6 < due
                || s.state.as_deref() == Some("collapsing")
                || strained_for >= collapse_seasons;
            settle_unpaid(cfg, s, missed);
        }
    }
    let mut tribute_total = 0.0;
    for sid in active {
        let Some((lord_id, due)) = tribute_due(cfg, db, sid) else {
            continue;
        };
        let moved = db.ledger.transfer(
            &Holder::Sect(sid),
            &Holder::Sect(lord_id),
            due.min(db.ledger.balance(&Holder::Sect(sid))),
            &MoneyCause::Moved("tribute".to_owned()),
        )?;
        tribute_total += moved;
        if let Some(s) = db.sects.get_mut(sid) {
            add_cash_cost(s, moved);
        }
    }
    Ok((burned_total, tribute_total))
}

/// The lord of `sid` and the tribute due this season (`None` when nothing is owed).
fn tribute_due(cfg: &SectEconomyConfig, db: &WorldDb, sid: SectId) -> Option<(SectId, f64)> {
    let s = db.sects.get(sid)?;
    let lord_id = s.lord_id.as_deref()?.parse::<SectId>().ok()?;
    let lord = db.sects.get(lord_id)?;
    if lord_id == sid || lord.status.as_deref() != Some("active") {
        return None;
    }
    let tax = lord
        .dials
        .as_ref()
        .and_then(|d| d.get("tax"))
        .and_then(Value::as_f64)
        .unwrap_or(2.0)
        .clamp(0.0, 4.0);
    let rate = cfg.tribute_floor + (cfg.tribute_ceil - cfg.tribute_floor) * tax / 4.0;
    let state_key = s
        .loyalty_state
        .as_ref()
        .and_then(Value::as_str)
        .unwrap_or("loyal");
    let pays = cfg
        .pay_by_state
        .get(state_key)
        .copied()
        .unwrap_or(match state_key {
            "defiant" => 0.5,
            "rebelling" | "independent" => 0.0,
            _ => 1.0,
        });
    let due = rate * s.gross_income.unwrap_or(0.0) * pays;
    (due > 1e-9 && db.ledger.balance(&Holder::Sect(sid)) > 0.0).then_some((lord_id, due))
}

fn add_cash_cost(s: &mut SectRecord, amount: f64) {
    let prev = s.cash_costs.as_ref().and_then(Value::as_f64).unwrap_or(0.0);
    s.cash_costs = Some(Value::from(prev + amount));
}

/// Keeps the last `keep_max` seasons of military spending, newest first.
fn push_mil_history(s: &mut SectRecord, mil: f64, keep_max: usize) {
    let mut hist = match s.mil_hist.take() {
        Some(Value::Array(a)) => a,
        _ => Vec::new(),
    };
    hist.insert(0, Value::from(mil));
    hist.truncate(keep_max);
    s.mil_hist = Some(Value::Array(hist));
}

/// Recomputes `levels[tr]` for all four tracks from `invested[tr]` (`sect_economy.gd:417`).
pub(crate) fn refresh_levels(cfg: &SectEconomyConfig, s: &mut SectRecord) {
    for tr in SECT_TRACKS {
        let lv = gmath::floori(level_of(cfg, tr, invested_of(s, tr)) + 1e-9) as i32;
        set_entry(&mut s.levels, tr, Value::from(lv));
    }
}

/// Counts unpaid seasons and drops the most invested track one level when they reach the limit.
fn settle_unpaid(cfg: &SectEconomyConfig, s: &mut SectRecord, missed: bool) {
    for tr in SECT_TRACKS {
        let left = s
            .track_trouble
            .as_ref()
            .and_then(|m| m.get(tr))
            .and_then(Value::as_i64)
            .unwrap_or(0);
        set_entry(&mut s.track_trouble, tr, Value::from((left - 1).max(0)));
    }
    let unpaid = if missed {
        s.unpaid.as_ref().and_then(Value::as_i64).unwrap_or(0) + 1
    } else {
        0
    };
    let mut dropped = false;
    if unpaid < cfg.unpaid_seasons_to_fall {
        s.unpaid = Some(Value::from(unpaid));
    } else {
        s.unpaid = Some(Value::from(0));
        let mut top: Option<(&str, f64, i32)> = None;
        for tr in SECT_TRACKS {
            let inv = invested_of(s, tr);
            let lv = gmath::floori(level_of(cfg, tr, inv) + 1e-9) as i32;
            if lv > 0 && top.is_none_or(|t| inv > t.1) {
                top = Some((tr, inv, lv));
            }
        }
        if let Some((tr, _, lv)) = top {
            let next = lv - 1;
            let worth = total_cost(cfg, tr, f64::from(next));
            set_entry(&mut s.invested, tr, Value::from(worth));
            set_entry(&mut s.track_trouble, tr, Value::from(cfg.trouble_seasons));
            dropped = true;
        }
    }
    if dropped || s.levels.is_none() {
        refresh_levels(cfg, s);
    }
}
