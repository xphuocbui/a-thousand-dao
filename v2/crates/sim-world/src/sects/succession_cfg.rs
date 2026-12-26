//! Data-driven sect succession tuning and ladder rank normalization.

use std::sync::Mutex;

use sim_data::{DataVal, GameData};

use crate::demographics::AdmissionConfig;

const SUCCESSION_MIN_REALM_GREAT: i64 = 3;
const SUCCESSION_MIN_REALM_MINOR: i64 = 2;
const SUCCESSION_MIN_STANDING: f64 = 60.0;
const SUCCESSION_MIN_CONTRIB: f64 = 1500.0;
const SUCCESSION_TRIAL_COST: f64 = 1500.0;
const SUCCESSION_LOSS_CD_SEASONS: i64 = 6;
const SUCCESSION_FAIL_CONTRIB_SHARE: f64 = 0.5;
const SUCCESSION_FAIL_STANDING_PENALTY: f64 = -10.0;
const SUCCESSION_OPPORTUNITY_SEASONS: i64 = 4;
const SUCCESSION_HEREDITARY_KIN_BONUS: i64 = 1;

/// Data-driven succession gate constants matching `sects_members.json:succession`.
#[derive(Debug, Clone)]
pub struct SuccessionConfig {
    pub min_realm_great: i64,
    pub min_realm_minor: i64,
    pub min_standing: f64,
    pub min_contribution: f64,
    pub trial_cost: f64,
    pub loss_cd_seasons: i64,
    pub fail_contribution_share: f64,
    pub fail_standing_penalty: f64,
    pub opportunity_seasons: i64,
    pub hereditary_kin_bonus: i64,
    pub admission: AdmissionConfig,
}

impl Default for SuccessionConfig {
    fn default() -> Self {
        Self {
            min_realm_great: SUCCESSION_MIN_REALM_GREAT,
            min_realm_minor: SUCCESSION_MIN_REALM_MINOR,
            min_standing: SUCCESSION_MIN_STANDING,
            min_contribution: SUCCESSION_MIN_CONTRIB,
            trial_cost: SUCCESSION_TRIAL_COST,
            loss_cd_seasons: SUCCESSION_LOSS_CD_SEASONS,
            fail_contribution_share: SUCCESSION_FAIL_CONTRIB_SHARE,
            fail_standing_penalty: SUCCESSION_FAIL_STANDING_PENALTY,
            opportunity_seasons: SUCCESSION_OPPORTUNITY_SEASONS,
            hereditary_kin_bonus: SUCCESSION_HEREDITARY_KIN_BONUS,
            admission: AdmissionConfig::default(),
        }
    }
}

impl SuccessionConfig {
    /// Loads succession tuning from `gd.sects_members.config["succession"]`, `"politics"`,
    /// and `"admission"` (`RC6-03-P1-17`, matching `inheritance.gd:221-226` & `sect_members.gd:1270-1273`).
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self {
            admission: AdmissionConfig::from_game_data(gd),
            ..Self::default()
        };
        let pol_kin_bonus = gd
            .sects_members
            .config
            .get("politics")
            .and_then(|p| p.get("hereditary_clan_kin_realm_bonus"))
            .and_then(DataVal::as_i64);
        if let Some(v) = pol_kin_bonus {
            cfg.hereditary_kin_bonus = v;
        }
        let Some(sec) = gd.sects_members.config.get("succession") else {
            return cfg;
        };
        if let Some(v) = sec.get("min_realm_great").and_then(DataVal::as_i64) {
            cfg.min_realm_great = v;
        }
        if let Some(v) = sec.get("min_realm_minor").and_then(DataVal::as_i64) {
            cfg.min_realm_minor = v;
        }
        if let Some(v) = sec.get("min_standing").and_then(DataVal::as_f64) {
            cfg.min_standing = v;
        }
        if let Some(v) = sec.get("min_contribution").and_then(DataVal::as_f64) {
            cfg.min_contribution = v;
        }
        if let Some(v) = sec.get("trial_contribution_cost").and_then(DataVal::as_f64) {
            cfg.trial_cost = v.max(0.0);
        }
        if let Some(v) = sec.get("opportunity_seasons").and_then(DataVal::as_i64) {
            cfg.opportunity_seasons = v.max(1);
        }
        if pol_kin_bonus.is_none()
            && let Some(v) = sec
                .get("hereditary_clan_kin_realm_bonus")
                .and_then(DataVal::as_i64)
        {
            cfg.hereditary_kin_bonus = v;
        }
        if let Some(v) = sec
            .get("fail_cooldown_seasons")
            .or_else(|| sec.get("loss_cooldown_seasons"))
            .and_then(DataVal::as_i64)
        {
            cfg.loss_cd_seasons = v.max(1);
        }
        if let Some(v) = sec.get("fail_contribution_share").and_then(DataVal::as_f64) {
            cfg.fail_contribution_share = v.clamp(0.0, 1.0);
        }
        if let Some(v) = sec.get("fail_standing_penalty").and_then(DataVal::as_f64) {
            cfg.fail_standing_penalty = if v > 0.0 { -v } else { v };
        }
        cfg
    }
}

static SUCCESSION_CFG_LATEST: Mutex<Option<(usize, SuccessionConfig)>> = Mutex::new(None);

/// Seeds cached [`SuccessionConfig`] from loaded [`GameData`] (keyed by `gd` identity, `RC15-3B-P3-05`).
pub fn init_succession_config_from_gd(gd: &GameData) {
    let key = std::ptr::from_ref(gd) as usize;
    let cfg = SuccessionConfig::from_game_data(gd);
    if let Ok(mut guard) = SUCCESSION_CFG_LATEST.lock() {
        *guard = Some((key, cfg));
    }
}

pub(super) fn current_cfg() -> SuccessionConfig {
    if let Ok(guard) = SUCCESSION_CFG_LATEST.lock()
        && let Some((_, ref cfg)) = *guard
    {
        return cfg.clone();
    }
    SuccessionConfig::default()
}

/// Normalizes elder/disciple title variants to canonical player-ladder ranks.
#[must_use]
pub fn canonical_ladder_rank(rank: &str) -> &str {
    match rank.trim() {
        "thai_thuong" | "retired_head" | "khach_khanh" => "truong_lao",
        "chan_truyen" | "chap_su" => "noi_mon",
        "tap_dich" => "ngoai_mon",
        other => other,
    }
}

pub(super) fn abs_season_of(year: i32, season: u32) -> i64 {
    i64::from(year) * 4 + i64::from(season)
}
