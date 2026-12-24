//! Dynamic Age scoring, hysteresis, Great Power composite scores, and coalition friction.

use serde_json::Value;
use sim_core::{OrdMap, SectId, fnv1a_32_str, gmath};
use sim_state::WorldDb;

use super::{ARCHETYPE_IDS, CoalitionTerms, DynamicAgesConfig, EraScoreInput};

/// Pure lookup for the active Dynamic Age's bounded modifier (`[0.80, 1.20]`).
#[must_use]
pub fn active_era_modifier(db: &WorldDb, key: &str, cfg: &DynamicAgesConfig) -> f64 {
    let era_id = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("active_era_id"))
        .and_then(Value::as_str)
        .unwrap_or("great_compact");
    let raw = match (era_id, key) {
        ("warring_sects", "war_mult") | ("demon_tide", "war_mult") => 1.15,
        ("warring_sects", "weariness_mult") => 0.80,
        ("immortal_ascendance", "bt_mult") | ("golden_trade", "trade_mult") => 1.20,
        ("immortal_ascendance", "qi_mult" | "cult_mult") => 1.15,
        ("demon_tide", "crisis_mult") => 1.20,
        ("waning_qi", "bt_mult") => 0.82,
        ("waning_qi", "qi_mult") => 0.80,
        ("waning_qi", "cult_mult") => 0.85,
        ("great_compact", "war_mult" | "crisis_mult") => 0.85,
        ("great_compact", "weariness_mult" | "peace_mult") => 1.15,
        _ => 1.0,
    };
    let cap = gmath::clamp_f64(cfg.era_modifier_cap, 0.05, 0.20);
    gmath::clamp_f64(raw, 1.0 - cap, 1.0 + cap)
}

/// Formula A Dynamic Age archetype scorer (6 archetypes, deterministic FNV-1a tie-break).
#[must_use]
pub fn evaluate_era_scores(
    input: &EraScoreInput,
    prev_closed_era: &str,
    cfg: &DynamicAgesConfig,
) -> OrdMap<String, f64> {
    let cl = gmath::clamp_f64;
    let rep_pen = cl(cfg.era_repeat_penalty, 0.30, 1.0);
    let aw = input.active_wars as f64;
    let ht = input.living_ht as f64;
    let gt_damp = if input.cur_era_id == "great_compact" {
        0.62
    } else {
        1.0
    };
    let base_scores = [
        (
            "warring_sects",
            cl(
                aw / 2.2
                    + 0.45 * cl(input.deaths_viol_4s as f64 / 35.0, 0.0, 1.3)
                    + 0.25 * cl(input.recent_wars_5y as f64 / 3.0, 0.0, 1.1)
                    + if input.hegemony_ratio > cfg.hegemony_ratio_threshold.min(1.28) {
                        0.25
                    } else {
                        0.0
                    },
                0.0,
                1.65,
            ),
        ),
        (
            "immortal_ascendance",
            cl(
                (ht / 4.6) * 0.36
                    + (input.living_na as f64 / 56.0) * 0.26
                    + cl(input.high_bt_4s as f64 / 3.0, 0.0, 1.25) * 0.42
                    + cl(input.qi_tide_surge, 0.0, 0.35),
                0.0,
                1.65,
            ),
        ),
        (
            "golden_trade",
            cl(
                (cl(
                    input.gdp_turnover.max(0.0) / cfg.gdp_baseline.max(1.0),
                    0.0,
                    1.40,
                ) * 0.55
                    + cl(
                        input.auction_vol.max(0.0) / cfg.auc_baseline.max(1.0),
                        0.0,
                        1.40,
                    ) * 0.36
                    + (1.0 - aw.min(3.0) / 3.0) * 0.28)
                    * gt_damp,
                0.0,
                1.45,
            ),
        ),
        (
            "demon_tide",
            cl(
                (input.active_crises as f64).min(2.0) * 0.28
                    + (input.collapsing_sects as f64).min(2.0) * 0.16
                    + (input.recent_ruins_10y as f64).min(3.0) * 0.09
                    + cl(input.demon_war_share, 0.0, 1.0) * 0.34,
                0.0,
                1.65,
            ),
        ),
        (
            "waning_qi",
            cl(
                (1.0 - input.avg_qi_ratio.max(0.0)).max(0.0) * 1.65
                    + (input.avg_price_idx.max(0.0) - 1.02).max(0.0) * 2.6
                    + ((4.0 - ht) / 4.0).max(0.0) * 0.44
                    + if ht <= 3.0 { 0.22 } else { 0.0 }
                    + cl(input.total_ruins as f64 / 9.0, 0.0, 0.55)
                    + cl(input.qi_tide_ebb, 0.0, 0.65),
                0.0,
                1.65,
            ),
        ),
        (
            "great_compact",
            cl(
                (1.0 - aw.min(3.0) / 3.0) * 0.48
                    + cl(input.pact_count as f64 / 5.5, 0.0, 1.0) * 0.40
                    + cl((input.commons_min_cover - 2.0) / 3.0, 0.0, 1.0) * 0.28,
                0.0,
                1.65,
            ),
        ),
    ];
    let mut out = OrdMap::new();
    for (aid, base) in base_scores {
        let fine_h = fnv1a_32_str(&format!(
            "era_seed_fine:{}:{}:{aid}",
            input.world_seed, input.epoch_bucket
        )) % 1000;
        let jitter = ((fine_h as f64) / 999.0 - 0.5) * 0.12;
        let mult = if !prev_closed_era.is_empty() && aid == prev_closed_era {
            rep_pen
        } else {
            1.0
        };
        out.insert(aid.to_owned(), cl(base + jitter, 0.0, 1.75) * mult);
    }
    let _ = ARCHETYPE_IDS;
    out
}

/// Formula A hysteresis margin at era age `age_years`.
#[must_use]
pub fn era_transition_margin(age_years: i32, cfg: &DynamicAgesConfig) -> f64 {
    let soft_y = cfg.era_soft_min_years;
    let max_y = cfg.era_max_years.max(soft_y + 1);
    let t = gmath::clamp_f64(
        f64::from(age_years - soft_y) / f64::from(max_y - soft_y),
        0.0,
        1.0,
    );
    cfg.era_margin_hi - (cfg.era_margin_hi - cfg.era_margin_lo) * t
}

/// Formula B composite power score for a sect, reading treasury strictly from `MoneyLedger`.
#[must_use]
pub fn compute_power_score(db: &WorldDb, sect_id: SectId) -> (f64, usize) {
    let sect_str = sect_id.to_string();
    let regs = db
        .regions
        .iter()
        .filter(|(_, r)| r.holder.as_ref().and_then(Value::as_str) == Some(sect_str.as_str()))
        .count();
    compute_power_score_with_regs(db, sect_id, regs)
}

pub(super) fn compute_power_score_with_regs(
    db: &WorldDb,
    sect_id: SectId,
    regs: usize,
) -> (f64, usize) {
    const P_R: [f64; 5] = [1.0, 8.0, 60.0, 400.0, 3000.0];
    let mut realms = 0.0;
    let mut members = 0usize;
    for &pid in db.by_sect(sect_id) {
        if let Some(p) = db.people.get(pid)
            && p.alive
            && !p.is_beast
        {
            realms += P_R[p.realm_index.clamp(0, 4) as usize];
            members += 1;
        }
    }
    let treasury = db.ledger.sect_treasury(sect_id).max(0.0);
    let t_s = 100.0 * gmath::ln(1.0 + treasury / 10_000.0);
    let pacts = db
        .sects
        .get(sect_id)
        .and_then(|s| s.relation.as_ref())
        .and_then(Value::as_object)
        .map_or(0, |m| {
            m.values().filter(|v| v.as_str() == Some("pact")).count()
        });
    let raw = realms + 2.0 * t_s + 1.6 * (350.0 * regs as f64) + 1.25 * (80.0 * pacts as f64);
    (gmath::snappedf(raw, 0.01), members)
}

/// Formula C coalition friction terms from ranked `#1` and `#2` power scores (`#1 > 1.5x #2`).
#[must_use]
pub fn compute_coalition_friction(
    score_1: f64,
    score_2: f64,
    cfg: &DynamicAgesConfig,
) -> CoalitionTerms {
    let rho = score_1 / score_2.max(1.0);
    if rho <= cfg.hegemony_ratio_threshold {
        return CoalitionTerms {
            active: false,
            rho,
            coalition_friction: 0.0,
            coalition_pact_bonus: 0.0,
        };
    }
    let cf = (gmath::roundf(cfg.coalition_friction_slope * (rho - cfg.hegemony_ratio_threshold))
        as i64)
        .min(cfg.coalition_friction_cap)
        .max(0) as f64;
    CoalitionTerms {
        active: cf > 0.0 || cfg.coalition_pact_bonus > 0.0,
        rho,
        coalition_friction: cf,
        coalition_pact_bonus: cfg.coalition_pact_bonus.max(0.0),
    }
}
