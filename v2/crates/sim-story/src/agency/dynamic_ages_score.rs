//! Dynamic Age scoring, hysteresis, Great Power composite scores, and coalition friction.

use serde_json::Value;
use sim_core::{OrdMap, SectId, fnv1a_32_str, gmath};
use sim_state::WorldDb;

use super::{CoalitionTerms, DynamicAgesConfig, EraScoreInput};

/// Pure lookup for the active Dynamic Age's bounded modifier (`[0.80, 1.20]`).
/// Reads `cfg.era_modifiers` loaded from `dynamic_ages.json`, falling back to all 38 canonical
/// non-1.0 entries verbatim (`RC04-P1-35`).
#[must_use]
pub fn active_era_modifier(db: &WorldDb, key: &str, cfg: &DynamicAgesConfig) -> f64 {
    let era_id = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("active_era_id"))
        .and_then(Value::as_str)
        .unwrap_or("great_compact");
    let raw = cfg
        .era_modifiers
        .get(era_id)
        .and_then(|m| m.get(key))
        .copied()
        .unwrap_or_else(|| default_era_modifier(era_id, key));
    let cap = gmath::clamp_f64(cfg.era_modifier_cap, 0.05, 0.20);
    gmath::clamp_f64(raw, 1.0 - cap, 1.0 + cap)
}

fn default_era_modifier(era_id: &str, key: &str) -> f64 {
    match (era_id, key) {
        // warring_sects (6 non-1.0)
        ("warring_sects", "war_mult") => 1.15,
        ("warring_sects", "weariness_mult") => 0.80,
        ("warring_sects", "trade_mult") => 0.85,
        ("warring_sects", "crisis_mult") => 1.10,
        ("warring_sects", "peace_mult") => 0.85,
        ("warring_sects", "arc_martial_mult") => 1.20,
        // immortal_ascendance (4 non-1.0)
        ("immortal_ascendance", "bt_mult") => 1.20,
        ("immortal_ascendance", "qi_mult") => 1.15,
        ("immortal_ascendance", "cult_mult") => 1.15,
        ("immortal_ascendance", "secret_realm_mult") => 1.20,
        // golden_trade (6 non-1.0)
        ("golden_trade", "war_mult") => 0.85,
        ("golden_trade", "weariness_mult") => 1.05,
        ("golden_trade", "trade_mult") => 1.20,
        ("golden_trade", "crisis_mult") => 0.90,
        ("golden_trade", "peace_mult") => 1.10,
        ("golden_trade", "auction_mult") => 1.20,
        // demon_tide (7 non-1.0)
        ("demon_tide", "war_mult") => 1.15,
        ("demon_tide", "weariness_mult") => 0.90,
        ("demon_tide", "trade_mult") => 0.85,
        ("demon_tide", "qi_mult") => 0.90,
        ("demon_tide", "crisis_mult") => 1.20,
        ("demon_tide", "peace_mult") => 0.85,
        ("demon_tide", "hazard_mult") => 1.20,
        // waning_qi (9 non-1.0)
        ("waning_qi", "war_mult") => 1.05,
        ("waning_qi", "weariness_mult") => 1.05,
        ("waning_qi", "trade_mult") => 0.85,
        ("waning_qi", "bt_mult") => 0.82,
        ("waning_qi", "qi_mult") => 0.80,
        ("waning_qi", "crisis_mult") => 1.10,
        ("waning_qi", "cult_mult") => 0.85,
        ("waning_qi", "peace_mult") => 0.95,
        ("waning_qi", "ruin_pilgrimage_mult") => 1.20,
        // great_compact (6 non-1.0)
        ("great_compact", "war_mult") => 0.85,
        ("great_compact", "weariness_mult") => 1.15,
        ("great_compact", "trade_mult") => 1.10,
        ("great_compact", "crisis_mult") => 0.85,
        ("great_compact", "peace_mult") => 1.15,
        ("great_compact", "great_project_mult") => 1.20,
        _ => 1.0,
    }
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
    let st_war = input
        .storyteller_steering
        .get("war_mult")
        .copied()
        .unwrap_or(1.0);
    let st_crisis = input
        .storyteller_steering
        .get("crisis_freq_mult")
        .copied()
        .unwrap_or(1.0);
    let st_qi = input
        .storyteller_steering
        .get("qi_mult")
        .copied()
        .unwrap_or(1.0);
    let st_bt = input
        .storyteller_steering
        .get("breakthrough_mult")
        .copied()
        .unwrap_or(1.0);
    let preset_non_std = input
        .storyteller_steering
        .get("preset_is_non_standard")
        .copied()
        .unwrap_or(0.0)
        > 0.5;
    let is_standard_st = !preset_non_std
        && (st_war - 1.0).abs() <= 1e-6
        && (st_crisis - 1.0).abs() <= 1e-6
        && (st_qi - 1.0).abs() <= 1e-6
        && (st_bt - 1.0).abs() <= 1e-6;
    // Oracle `dynamic_ages_engine.gd:778-782` (`RC4B-P3-08`): `0.62` on standard 1.0x vs `0.78`
    // on non-standard Storyteller presets.
    let gt_damp = if input.cur_era_id == "great_compact" {
        if is_standard_st { 0.62 } else { 0.78 }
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
    const NON_INIT: [&str; 5] = [
        "warring_sects",
        "immortal_ascendance",
        "golden_trade",
        "demon_tide",
        "waning_qi",
    ];
    let exiting_compact = input.cur_era_id == "great_compact";
    let primary_idx = (fnv1a_32_str(&format!(
        "era_seed_primary:{}:{}",
        input.world_seed, input.epoch_bucket
    )) as usize)
        % NON_INIT.len();
    let sec_off = 1
        + (fnv1a_32_str(&format!(
            "era_seed_secondary:{}:{}",
            input.world_seed, input.epoch_bucket
        )) as usize)
            % (NON_INIT.len() - 1);
    let secondary_idx = (primary_idx + sec_off) % NON_INIT.len();
    let primary_aid = NON_INIT[primary_idx];
    let secondary_aid = NON_INIT[secondary_idx];
    let pri_bonus = if exiting_compact {
        if is_standard_st { 0.34 } else { 0.28 }
    } else {
        0.18
    };
    let mut raw_idx: OrdMap<String, f64> = OrdMap::new();
    for (aid, base) in base_scores {
        let fine_h = fnv1a_32_str(&format!(
            "era_seed_fine:{}:{}:{aid}",
            input.world_seed, input.epoch_bucket
        )) % 1000;
        let jitter = ((fine_h as f64) / 999.0 - 0.5) * 0.12;
        let seed_bonus = if aid == primary_aid {
            pri_bonus
        } else if aid == secondary_aid {
            0.12
        } else {
            0.0
        };
        raw_idx.insert(aid.to_owned(), cl(base + seed_bonus + jitter, 0.0, 1.75));
    }
    // Port Storyteller preset steering (`dynamic_ages_engine.gd:812-870`, `RC504-P1-20`).
    if !is_standard_st {
        let is_cataclysmic_st = st_crisis >= 1.85 || st_war >= 1.75;
        let is_turbulent_st = !is_cataclysmic_st && (st_war >= 1.25 || st_crisis >= 1.25);
        let is_peaceful_st =
            !is_cataclysmic_st && !is_turbulent_st && st_war <= 0.75 && st_crisis <= 0.75;
        let adj = |m: &mut OrdMap<String, f64>, k: &str, v: f64| {
            m.insert(k.to_owned(), cl(v, 0.0, 1.75));
        };
        let get = |m: &OrdMap<String, f64>, k: &str| m.get(k).copied().unwrap_or(0.0);
        let ws = get(&raw_idx, "warring_sects");
        adj(
            &mut raw_idx,
            "warring_sects",
            ws * (if is_cataclysmic_st {
                0.95
            } else {
                0.45 + 0.55 * st_war
            }) + (st_war - 1.0).max(0.0) * (if is_turbulent_st { 0.85 } else { 0.36 })
                - (1.0 - st_war).max(0.0) * 0.45,
        );
        let dt = get(&raw_idx, "demon_tide");
        adj(
            &mut raw_idx,
            "demon_tide",
            dt * (if is_cataclysmic_st {
                1.0
            } else {
                0.40 + 0.60 * st_crisis
            }) + (if is_cataclysmic_st {
                0.26
            } else {
                (st_crisis - 1.0).max(0.0) * 0.28
            }) - (1.0 - st_crisis).max(0.0) * 0.48,
        );
        let gt = get(&raw_idx, "golden_trade");
        adj(
            &mut raw_idx,
            "golden_trade",
            gt * (if is_peaceful_st {
                0.95
            } else {
                1.0 + 0.55 * (1.0 - st_war)
            }) + (if is_peaceful_st {
                0.28
            } else {
                (1.0 - st_war).max(0.0) * 0.45
            }) + (if is_peaceful_st {
                0.12
            } else {
                (1.0 - st_crisis).max(0.0) * 0.24
            }) - (st_war - 1.0).max(0.0) * 0.45,
        );
        let ia = get(&raw_idx, "immortal_ascendance");
        adj(
            &mut raw_idx,
            "immortal_ascendance",
            ia * (0.65 + 0.20 * st_qi + 0.15 * st_bt)
                + ((st_qi - 1.0) + (st_bt - 1.0)) * 0.42
                + (if is_peaceful_st {
                    0.28
                } else {
                    (1.0 - st_war).max(0.0) * 0.36
                })
                - (st_crisis - 1.0).max(0.0) * (if is_cataclysmic_st { 0.14 } else { 0.32 }),
        );
        let gc = get(&raw_idx, "great_compact");
        adj(
            &mut raw_idx,
            "great_compact",
            gc * (1.0 + 0.30 * (1.0 - st_war) + 0.20 * (1.0 - st_crisis))
                + (1.0 - st_war).max(0.0) * 0.26
                + (1.0 - st_crisis).max(0.0) * 0.16
                - (st_war - 1.0).max(0.0) * 0.45,
        );
        let mut wqi = get(&raw_idx, "waning_qi");
        if is_peaceful_st {
            wqi = wqi.max(0.42);
        } else if is_cataclysmic_st {
            wqi = wqi.max(0.58) + 0.22;
        } else if st_qi >= 1.10 && input.avg_qi_ratio >= 0.90 {
            wqi = (wqi - input.qi_tide_ebb * 0.45 - 0.15).max(0.0);
        }
        adj(
            &mut raw_idx,
            "waning_qi",
            wqi * (if is_peaceful_st {
                1.0
            } else {
                1.0 + 0.40 * (1.0 - st_qi)
            }) + (if is_peaceful_st {
                0.08
            } else {
                (1.0 - st_qi).max(0.0) * 0.42
            }) - (if is_peaceful_st || is_cataclysmic_st {
                0.0
            } else {
                (st_qi - 1.0).max(0.0) * 0.45
            }),
        );
        apply_preset_era_variance(
            &mut raw_idx,
            is_peaceful_st,
            is_cataclysmic_st,
            input.world_seed,
            input.epoch_bucket,
            &input.cur_era_id,
            exiting_compact,
        );
    }
    let mut out = OrdMap::new();
    for aid in super::ARCHETYPE_IDS {
        let val = raw_idx.get(aid).copied().unwrap_or(0.0);
        let steer = input.storyteller_steering.get(aid).copied().unwrap_or(1.0);
        let mult = if !prev_closed_era.is_empty() && aid == prev_closed_era {
            rep_pen
        } else {
            1.0
        };
        out.insert(aid.to_owned(), cl(val * steer, 0.0, 1.75) * mult);
    }
    out
}

/// Deterministic jittered soft-minimum era duration (`dynamic_ages_engine.gd:676-681`, `RC504-P3-14`).
#[must_use]
pub fn effective_soft_min_years(
    seed: u64,
    start_year: i32,
    era_id: &str,
    cfg: &DynamicAgesConfig,
) -> i32 {
    let min_y = cfg.era_min_years;
    let soft_y = cfg.era_soft_min_years;
    let max_y = cfg.era_max_years.max(soft_y + 1);
    let j_lo = cfg.era_soft_jitter_min.min(cfg.era_soft_jitter_max);
    let j_hi = cfg.era_soft_jitter_max.max(j_lo);
    let span = (j_hi - j_lo + 1).max(1) as u32;
    let h = (fnv1a_32_str(&format!("era_dur_jitter:{seed}:{start_year}:{era_id}")) % span) as i32;
    (soft_y + j_lo + h).clamp(min_y, (max_y - 10).max(min_y))
}

/// Formula A hysteresis margin at era age `age_years` using an explicit `soft_y`.
#[must_use]
pub fn era_transition_margin_for(age_years: i32, soft_y: i32, cfg: &DynamicAgesConfig) -> f64 {
    let max_y = cfg.era_max_years.max(soft_y + 1);
    let t = gmath::clamp_f64(
        f64::from(age_years - soft_y) / f64::from(max_y - soft_y),
        0.0,
        1.0,
    );
    cfg.era_margin_hi - (cfg.era_margin_hi - cfg.era_margin_lo) * t
}

/// Formula A hysteresis margin at era age `age_years`.
#[must_use]
pub fn era_transition_margin(age_years: i32, cfg: &DynamicAgesConfig) -> f64 {
    era_transition_margin_for(age_years, cfg.era_soft_min_years, cfg)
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
    compute_power_score_with_regs(db, sect_id, regs, db.world.w_world_ledgers.as_ref())
}

pub(super) fn compute_power_score_with_regs(
    db: &WorldDb,
    sect_id: SectId,
    regs: usize,
    ledgers: Option<&OrdMap<String, Value>>,
) -> (f64, usize) {
    const P_R: [f64; 5] = [1.0, 8.0, 60.0, 400.0, 3000.0];
    let sect_str = sect_id.to_string();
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
    // Add `0.25 * loyal_vassal_realms` (`RC04-P1-35`).
    let mut vassal_realms = 0.0;
    for (vid, vs) in db.sects.iter() {
        if vid != sect_id
            && vs.status.as_deref().unwrap_or("active") == "active"
            && vs.lord_id.as_deref() == Some(sect_str.as_str())
            && vs.loyalty_state.as_ref().and_then(Value::as_str) == Some("loyal")
        {
            for &pid in db.by_sect(vid) {
                if let Some(p) = db.people.get(pid)
                    && p.alive
                    && !p.is_beast
                {
                    vassal_realms += P_R[p.realm_index.clamp(0, 4) as usize];
                }
            }
        }
    }
    realms += 0.25 * vassal_realms;
    let treasury = db.ledger.sect_treasury(sect_id).max(0.0);
    let t_s = 100.0 * gmath::ln(1.0 + treasury / 10_000.0);
    let sect_opt = db.sects.get(sect_id);
    let pacts = sect_opt
        .and_then(|s| s.relation.as_ref())
        .and_then(Value::as_object)
        .map_or(0, |m| {
            m.values().filter(|v| v.as_str() == Some("pact")).count()
        });
    let active_sites = db
        .places
        .iter()
        .filter(|(_, pl)| {
            pl.hidden != Some(true)
                && pl
                    .site
                    .as_ref()
                    .and_then(Value::as_object)
                    .is_some_and(|m| !m.is_empty())
                && pl.holder.as_ref().and_then(Value::as_str) == Some(sect_str.as_str())
                && pl
                    .extras
                    .get("status")
                    .and_then(Value::as_str)
                    .is_none_or(|s| s != "ruin" && s != "ruined")
        })
        .count() as f64;
    let completed_gp = db
        .great_projects
        .values()
        .filter(|gp| {
            sim_world::provinces::great_projects::paying_sect(db, gp) == Some(sect_id)
                && sim_world::provinces::is_gp_complete_active(gp)
        })
        .count() as f64;
    let track_sum = sect_opt
        .and_then(|s| s.levels.as_ref())
        .and_then(Value::as_object)
        .filter(|m| !m.is_empty())
        .map(|m| m.values().filter_map(Value::as_f64).sum::<f64>())
        .unwrap_or_else(|| {
            sect_opt
                .and_then(|s| s.extras.get("track_sum"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
        });
    let war_wins = super::metrics::count_recent_war_wins_20y(db, &sect_str, ledgers)
        .unwrap_or_else(|| {
            sect_opt
                .and_then(|s| s.extras.get("war_wins"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
        });
    let dyn_renown = super::metrics::sum_lineage_renown_for_sect(db, &sect_str, ledgers)
        .unwrap_or_else(|| {
            sect_opt
                .and_then(|s| s.extras.get("renown"))
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
        });
    let territory = 350.0 * regs as f64 + 45.0 * active_sites + 180.0 * completed_gp;
    let prestige = 80.0 * pacts as f64 + 30.0 * track_sum + 50.0 * war_wins + 0.5 * dyn_renown;
    let raw = realms + 2.0 * t_s + 1.6 * territory + 1.25 * prestige;
    (gmath::snappedf(raw, 0.01), members)
}

/// Formula C coalition friction terms from ranked `#1` and `#2` power scores (`#1 > 1.5x #2`).
#[must_use]
pub fn compute_coalition_friction(
    score_1: f64,
    score_2: f64,
    cfg: &DynamicAgesConfig,
) -> CoalitionTerms {
    compute_coalition_friction_ex(score_1, score_2, 0.0, 0, cfg)
}

/// Extended Formula C adding `hegemon_overextension` extra friction, region-share scaling,
/// and `1.25x` pact bonus matching `dynamic_ages_engine.gd:1049-1071` (`RC4B-P2-22`).
#[must_use]
pub fn compute_coalition_friction_ex(
    score_1: f64,
    score_2: f64,
    r1_region_share: f64,
    overext_tenure_years: i64,
    cfg: &DynamicAgesConfig,
) -> CoalitionTerms {
    compute_coalition_friction_with_war_mult(
        score_1,
        score_2,
        r1_region_share,
        overext_tenure_years,
        1.0,
        cfg,
    )
}

/// Inputs for [`compute_coalition_friction_full`] keeping `overext_ten` and `r1_ten` distinct
/// (`RC16-4B-P2-17`, oracle `dynamic_ages_engine.gd:1058-1071`).
pub(super) struct CoalitionInput {
    pub score_1: f64,
    pub score_2: f64,
    pub r1_region_share: f64,
    pub overext_ten: i64,
    pub r1_ten: i64,
    pub st_war: f64,
}

/// Full Formula C including turbulent/cataclysmic `st_war > 1.3 && rho > 1.25` anti-monopoly
/// coalition boost (`dynamic_ages_engine.gd:1077-1084`, `RC15-4B-P3-08`).
#[must_use]
pub fn compute_coalition_friction_with_war_mult(
    score_1: f64,
    score_2: f64,
    r1_region_share: f64,
    overext_tenure_years: i64,
    st_war: f64,
    cfg: &DynamicAgesConfig,
) -> CoalitionTerms {
    compute_coalition_friction_full(
        &CoalitionInput {
            score_1,
            score_2,
            r1_region_share,
            overext_ten: overext_tenure_years,
            r1_ten: overext_tenure_years,
            st_war,
        },
        cfg,
    )
}

/// Exact oracle Formula C keeping `overext_ten` and `r1_ten` separate (`RC16-4B-P2-17`):
/// `r1_ten >= thr` can activate `overextended` alongside `r1_region_share > share_thr`, while
/// `ten_mult` scales strictly from `overext_ten`.
#[must_use]
pub(super) fn compute_coalition_friction_full(
    input: &CoalitionInput,
    cfg: &DynamicAgesConfig,
) -> CoalitionTerms {
    let rho = input.score_1 / input.score_2.max(1.0);
    let base_active = rho > cfg.hegemony_ratio_threshold;
    let mut cf = if base_active {
        (gmath::roundf(cfg.coalition_friction_slope * (rho - cfg.hegemony_ratio_threshold)) as i64)
            .min(cfg.coalition_friction_cap)
            .max(0) as f64
    } else {
        0.0
    };
    let base_pact_b = cfg.coalition_pact_bonus.max(0.0);
    let mut pact_val = if base_active { base_pact_b } else { 0.0 };
    let overext_ten = input.overext_ten.max(0);
    let r1_ten = input.r1_ten.max(0);
    let overextended = rho >= cfg.hegemon_overext_ratio
        || (input.r1_region_share > cfg.hegemon_overext_region_share
            && cfg.hegemon_overext_tenure_years > 0
            && (overext_ten >= cfg.hegemon_overext_tenure_years
                || r1_ten >= cfg.hegemon_overext_tenure_years));
    let cap_oe = cfg
        .hegemon_overext_friction_cap
        .max(cfg.coalition_friction_cap) as f64;
    if overextended {
        let thr = cfg.hegemon_overext_tenure_years.max(1) as f64;
        let ten_mult = if overext_ten >= cfg.hegemon_overext_tenure_years {
            1.25
        } else {
            1.0 + gmath::clamp_f64(overext_ten as f64 / thr, 0.0, 1.0) * 0.25
        };
        let share_excess = (input.r1_region_share - cfg.hegemon_overext_region_share).max(0.0);
        let extra = (cfg.hegemon_overext_extra_friction.max(0.0) + share_excess * 40.0) * ten_mult;
        cf = (cf + extra).min(cap_oe);
        pact_val = pact_val.max(base_pact_b) * 1.25;
    }
    let turbulent_boost = input.st_war.is_finite() && input.st_war > 1.3 && rho > 1.25;
    if turbulent_boost {
        let boost = 1.0 + gmath::clamp_f64((input.st_war - 1.3) * 1.25, 0.0, 0.90);
        let base_cf = cf.max(gmath::roundf(cfg.coalition_friction_slope * (rho - 1.25)));
        cf = (base_cf * boost).max(12.0).min(cap_oe);
        pact_val = pact_val.max(base_pact_b * 1.40);
    }
    let active = (base_active && (cf > 0.0 || pact_val > 0.0)) || overextended || turbulent_boost;
    if !active {
        return CoalitionTerms {
            active: false,
            overextended: false,
            rho,
            coalition_friction: 0.0,
            coalition_pact_bonus: 0.0,
        };
    }
    CoalitionTerms {
        active,
        overextended,
        rho,
        coalition_friction: cf,
        coalition_pact_bonus: pact_val,
    }
}

fn apply_preset_era_variance(
    raw_idx: &mut OrdMap<String, f64>,
    is_peaceful_st: bool,
    is_cataclysmic_st: bool,
    world_seed: u64,
    epoch_p: i64,
    cur_era_in: &str,
    exiting_compact: bool,
) {
    let pool: &[&str] = if is_peaceful_st {
        &["golden_trade", "immortal_ascendance", "waning_qi"]
    } else if is_cataclysmic_st {
        &[
            "demon_tide",
            "warring_sects",
            "waning_qi",
            "immortal_ascendance",
        ]
    } else {
        return;
    };
    let h_key = format!("era_preset_pri:{world_seed}:{epoch_p}:{cur_era_in}");
    let p_pick = pool[(fnv1a_32_str(&h_key) as usize) % pool.len()];
    let p_boost = if is_cataclysmic_st {
        if exiting_compact { 0.58 } else { 0.52 }
    } else if exiting_compact {
        0.42
    } else {
        0.38
    };
    let prev = raw_idx.get(p_pick).copied().unwrap_or(0.0);
    raw_idx.insert(
        p_pick.to_owned(),
        gmath::clamp_f64(prev + p_boost, 0.0, 2.25),
    );
    let jit_span = if is_cataclysmic_st { 0.40 } else { 0.24 };
    for &cand_p in pool {
        let cj_key = format!("era_preset_jit:{world_seed}:{epoch_p}:{cur_era_in}:{cand_p}");
        let cj = fnv1a_32_str(&cj_key) % 1000;
        let cur = raw_idx.get(cand_p).copied().unwrap_or(0.0);
        let next = cur + (f64::from(cj) / 999.0 - 0.5) * jit_span;
        raw_idx.insert(cand_p.to_owned(), gmath::clamp_f64(next, 0.0, 2.25));
    }
}

/// Mirror v1 `dynamic_ages_engine.gd:3392-3425`: minimum market pool cover (`pool_bal / comm`),
/// falling back to `pool_reserve_floor / 2.06` when `last_comm_paid` is unset (`S10-P1-6`).
#[must_use]
pub fn compute_commons_min_cover(db: &WorldDb) -> f64 {
    let mut min_cov = f64::INFINITY;
    for (mk_id, m) in db.markets.iter() {
        if !mk_id.starts_with("mk:")
            || mk_id == "mk_links"
            || m.fields.get("detached").and_then(Value::as_bool) == Some(true)
        {
            continue;
        }
        let Some(sid_str) = m
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        else {
            continue;
        };
        let bal = db
            .ledger
            .balance(&sim_state::Holder::Pool(sim_state::MarketKey(
                sid_str.to_owned(),
            )))
            .max(0.0);
        let mut comm = m
            .fields
            .get("last_comm_paid")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if comm <= 1e-6 {
            let fl = m
                .fields
                .get("pool_reserve_floor")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            if fl > 1e-6 {
                comm = fl / 2.06;
            }
        }
        if comm > 1e-6 {
            min_cov = min_cov.min(bal / comm);
        }
    }
    if min_cov.is_finite() {
        min_cov.clamp(0.0, 10.0)
    } else {
        2.0
    }
}
