//! Pure cultivation rate, breakthrough odds (`Breakdown`), soft-knee extras, and pill toxicity.

use sim_core::{Breakdown, gmath};
use sim_data::{DataVal, GameData, PersonRecord};

use super::cong_phap::{self, CongPhapConfig};
use super::ladder;
use crate::character::linh_can::LinhCan;
use crate::character::rules::effective_talent;
use crate::character::stat_sheet::StatSheet;

/// Default diminishing-returns knee fraction (`0.6`).
pub const EXTRAS_SOFT_KNEE_FRAC: f64 = 0.6;
/// Default overflow backlash mitigation knee (`10.0` pp).
pub const OVERFLOW_MITIGATION_K: f64 = 10.0;

const DEFAULT_BASE_CHANCES: [f64; 4] = [0.004, 0.0037, 0.0037, 0.003];
const DEFAULT_PILL_CHANCES: [f64; 4] = [0.032, 0.037, 0.016, 0.018];
const DEFAULT_GATE_FACTORS: [f64; 4] = [1.0, 1.0, 0.32, 0.2];
const DEFAULT_BASE_RATES: [f64; 5] = [10.0, 25.0, 60.0, 150.0, 400.0];

/// Detailed breakdown of breakthrough `q_extras` and overflow backlash mitigation.
#[derive(Debug, Clone, PartialEq)]
pub struct BreakthroughExtras {
    /// True when attempting with a pill (`pill_rank >= 0`).
    pub is_pill: bool,
    /// Soft-knee anchor ceiling (percentage points).
    pub ceiling_pp: f64,
    /// Soft-knee onset (`knee_frac * ceiling_pp`).
    pub soft_knee_pp: f64,
    /// Raw pill quality bonus (pp).
    pub pill_pp: f64,
    /// Comprehension bonus (pp).
    pub ngo_tinh_pp: f64,
    /// Dao heart bonus (pp).
    pub dao_tam_pp: f64,
    /// Curved Dao Do tree breakthrough share (pp).
    pub tree_pp: f64,
    /// Perk + other breakthrough share (pp).
    pub other_pp: f64,
    /// Pre-curve sum of extras (pp).
    pub raw_extras_pp: f64,
    /// Post-curve effective extras (pp).
    pub effective_extras_pp: f64,
    /// Overflow above `ceiling_pp` (pp).
    pub overflow_pp: f64,
    /// Backlash mitigation fraction (`overflow / (overflow + k)`).
    pub backlash_mitigation_frac: f64,
}

/// Pure result of advancing a character's `tu_vi` by `amount` (no mutation).
#[derive(Debug, Clone, PartialEq)]
pub struct TuViStepPlan {
    /// New level after climbing.
    pub level: i64,
    /// New stage (`0..=3`).
    pub stage: i64,
    /// Remaining `tu_vi` (clamped at bottleneck bar).
    pub tu_vi: f64,
    /// Levels climbed.
    pub levels_gained: i64,
    /// Dao Do points earned from new peak levels.
    pub tree_points_gained: i64,
    /// Wasted `tu_vi` past cap or bottleneck bar.
    pub wasted: f64,
    /// True if now sitting at a full bottleneck bar.
    pub at_bottleneck: bool,
    /// True if now at level cap.
    pub capped: bool,
}

/// Seasonal cultivation rate [`Breakdown`] (Realms Formulas I).
#[must_use]
pub fn cultivation_rate(
    person: &PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    density: f64,
    closed_door: bool,
    land_match_mult: f64,
    cp_cfg: &CongPhapConfig,
) -> Breakdown {
    let lc = LinhCan::from_person(person);
    let mut b = Breakdown::new("tu_vi_per_season");
    b.base("realm_base_rate", realm_base_rate(gd, person.realm_index));
    b.mul("root_curve", curve_factor(person, &lc, gd));
    let no_cp = cult_f64(gd, "no_cong_phap_mult", 0.3);
    let (cp_mult, cp_label) = cong_phap::speed_factor_with_gd(person, &lc, no_cp, cp_cfg, gd);
    b.mul(cp_label, cp_mult);
    let ngo = effective_talent(gd, person, sheet, "ngo_tinh");
    let ngo_div = cult_f64(gd, "ngo_tinh_divisor", 200.0).max(1e-6);
    b.mul("ngo_tinh", 1.0 + ngo / ngo_div);
    let eff_density =
        (density + sheet.total("density_bonus") + sheet.total("home_array_density")).max(0.1);
    b.mul("linh_khi_density", eff_density);
    b.mul("land_match", land_match_mult.max(0.0));
    if !sheet.has_flag("dan_doc_no_penalty") && person.dan_doc > 0.0 {
        let dd_div = cult_f64(gd, "dan_doc_divisor", 200.0).max(1e-6);
        b.mul("dan_doc", (1.0 - person.dan_doc / dd_div).max(0.0));
    }
    if closed_door {
        b.mul("closed_door", cult_f64(gd, "closed_door_efficiency", 1.2));
    }
    let speed_pct = sheet.total("cultivation_speed_pct")
        + sheet.total("cultivation_speed_per_element_pct") * (lc.base_count() as f64);
    b.add_pct("cultivation_speed_pct", speed_pct);
    b.floor_to(0.0, "min_rate");
    b
}

/// Smooth C^1 soft-knee log curve for breakthrough `q_extras` (percentage points).
#[must_use]
pub fn soft_knee_extras_pp(raw_pp: f64, ceiling_pp: f64, knee_frac: f64) -> f64 {
    if raw_pp.is_nan() || ceiling_pp.is_nan() || knee_frac.is_nan() || ceiling_pp <= 0.0 {
        return 0.0;
    }
    let eff_frac = if knee_frac > 0.0 {
        knee_frac
    } else {
        EXTRAS_SOFT_KNEE_FRAC
    };
    let knee = eff_frac * ceiling_pp;
    if knee <= 0.0 {
        return 0.0;
    }
    if raw_pp <= knee {
        raw_pp
    } else {
        knee + knee * gmath::ln(1.0 + (raw_pp - knee) / knee)
    }
}

/// Smooth uncapped diminishing-returns backlash mitigation fraction (`overflow / (overflow + k)`).
#[must_use]
pub fn overflow_backlash_mitigation(overflow_pp: f64, k: f64) -> f64 {
    if overflow_pp.is_nan() || k.is_nan() {
        return 0.0;
    }
    let ov = overflow_pp.max(0.0);
    if ov <= 0.0 {
        return 0.0;
    }
    let eff_k = if k > 0.0 { k } else { OVERFLOW_MITIGATION_K };
    ov / (ov + eff_k)
}

/// Persistent escalating bottleneck cracking (`failure_insight`) fraction accumulated after
/// `failed_pills` serious pill attempts (`T-025`).
///
/// Each serious failure `k >= 0` cracks the bottleneck by
/// `failure_insight_pp + k * failure_insight_escalation_pp` percentage points, summed over
/// `0..failed_pills` and bounded by `failure_insight_cap`.
#[must_use]
pub fn failure_insight(gd: &GameData, failed_pills: i64) -> f64 {
    let n = failed_pills.max(0) as f64;
    if n <= 0.0 {
        return 0.0;
    }
    let per = bt_f64(gd, "failure_insight_pp", 3.0).max(0.0);
    let esc = bt_opt_f64(gd, "failure_insight_escalation_pp")
        .unwrap_or_else(|| {
            if gd
                .cultivation_realms_meta
                .sections
                .contains_key("breakthrough")
            {
                0.0
            } else {
                2.0
            }
        })
        .max(0.0);
    let cap = bt_f64(gd, "failure_insight_cap", 36.0).max(0.0);
    let raw_pp = n * per + esc * n * (n - 1.0) * 0.5;
    raw_pp.min(cap) / 100.0
}

/// Marginal bottleneck cracking bonus (percentage points, pre-suppression) earned if the next
/// serious pill attempt fails (`T-025`).
#[must_use]
pub fn failure_insight_next_step_pp(gd: &GameData, failed_pills: i64) -> f64 {
    let n = failed_pills.max(0);
    ((failure_insight(gd, n + 1) - failure_insight(gd, n)) * 100.0).max(0.0)
}

/// Maximum persistent bottleneck cracking ceiling in percentage points (`T-025`).
#[must_use]
pub fn failure_insight_cap_pp(gd: &GameData) -> f64 {
    bt_f64(gd, "failure_insight_cap", 36.0).max(0.0)
}

/// Heavenly suppression factor for attempting the next great breakthrough from `realm_index`.
#[must_use]
pub fn gate_factor(gd: &GameData, realm_index: i64) -> f64 {
    if realm_index < 0 || (realm_index as usize) >= ladder::realm_count(gd).saturating_sub(1) {
        return 1.0;
    }
    let next_idx = (realm_index + 1) as usize;
    if let Some((_, _, next_r)) = gd.realms.iter().nth(next_idx)
        && let Some(gf) = next_r
            .entry_requirement
            .as_ref()
            .and_then(|er| er.get("gate_factor"))
            .and_then(DataVal::as_f64)
    {
        return gf;
    }
    DEFAULT_GATE_FACTORS
        .get(realm_index as usize)
        .copied()
        .unwrap_or(1.0)
}

/// Structured breakthrough extras telemetry for pill attempts (`pill_rank >= 0`).
#[must_use]
pub fn breakthrough_extras_breakdown(
    person: &PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    pill_rank: i64,
    tinh_that_pp: f64,
) -> BreakthroughExtras {
    let ceiling_pp = bt_f64(gd, "q_extras_ceiling_pp", 10.0);
    let knee_frac = bt_f64(gd, "q_extras_soft_knee_frac", EXTRAS_SOFT_KNEE_FRAC);
    let mit_k = bt_f64(gd, "overflow_mitigation_k", OVERFLOW_MITIGATION_K);
    let soft_knee_pp = if ceiling_pp > 0.0 {
        knee_frac * ceiling_pp
    } else {
        0.0
    };
    if pill_rank < 0
        || (person.realm_index.max(0) as usize) >= ladder::realm_count(gd).saturating_sub(1)
        || (!gd.realms.is_empty() && next_entry_requirement(gd, person.realm_index).is_none())
    {
        return BreakthroughExtras {
            is_pill: false,
            ceiling_pp,
            soft_knee_pp,
            pill_pp: 0.0,
            ngo_tinh_pp: 0.0,
            dao_tam_pp: 0.0,
            tree_pp: 0.0,
            other_pp: 0.0,
            raw_extras_pp: 0.0,
            effective_extras_pp: 0.0,
            overflow_pp: 0.0,
            backlash_mitigation_frac: 0.0,
        };
    }
    let ngo = effective_talent(gd, person, sheet, "ngo_tinh");
    let dao = effective_talent(gd, person, sheet, "dao_tam");
    let pill_pp = (pill_rank as f64) * bt_f64(gd, "pill_quality_bonus_per_grade", 0.015) * 100.0;
    let ngo_tinh_pp = ngo * bt_f64(gd, "ngo_tinh_bonus_per_point", 0.0005) * 100.0;
    let dao_tam_pp = dao * bt_f64(gd, "dao_tam_bonus_per_point", 0.00025) * 100.0;
    let tree_pp = sheet.tree_breakthrough();
    // God Mode blessed bloodline grants up to +3 pp (`0.0..=0.03`) curved with `other_pp` (IC-W14-M1-05).
    let bloodline_bt_pp = person
        .extras
        .get("blessed_bloodline")
        .and_then(|v| v.get("bt_bonus"))
        .and_then(|v| v.as_f64())
        .filter(|v| v.is_finite())
        .unwrap_or(0.0)
        .clamp(0.0, 0.03)
        * 100.0;
    // Destiny perks (`perk_breakthrough`) are added uncurved after the soft-knee step.
    let other_pp = sheet.other_breakthrough() + tinh_that_pp + bloodline_bt_pp;
    let raw_extras_pp = pill_pp + ngo_tinh_pp + dao_tam_pp + tree_pp + other_pp;
    let effective_extras_pp = soft_knee_extras_pp(raw_extras_pp, ceiling_pp, knee_frac);
    let overflow_pp = (raw_extras_pp - ceiling_pp).max(0.0);
    let backlash_mitigation_frac = overflow_backlash_mitigation(overflow_pp, mit_k);
    BreakthroughExtras {
        is_pill: true,
        ceiling_pp,
        soft_knee_pp,
        pill_pp,
        ngo_tinh_pp,
        dao_tam_pp,
        tree_pp,
        other_pp,
        raw_extras_pp,
        effective_extras_pp,
        overflow_pp,
        backlash_mitigation_frac,
    }
}

/// Reads the `pha_canh` breakthrough talisman bonus (`utility_spec.tau` or `value / 100.0`,
/// default `0.05` on an empty talisman table, `0.0` when a loaded table lacks a breakthrough talisman).
#[must_use]
pub fn breakthrough_talisman_bonus(gd: &GameData) -> f64 {
    if gd.crafting_talismans.talismans.is_empty() {
        return 0.05;
    }
    gd.crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| t.use_kind == "breakthrough" || t.id == "pha_canh")
        .and_then(|(_, _, t)| {
            t.fields
                .get("utility_spec")
                .and_then(|u| u.get("tau"))
                .and_then(DataVal::as_f64)
                .or_else(|| {
                    t.fields
                        .get("value")
                        .and_then(DataVal::as_f64)
                        .map(|v| v / 100.0)
                })
        })
        .unwrap_or(0.0)
}

/// Great breakthrough probability [`Breakdown`] (`chance_min..=chance_max`, Formulas C).
#[must_use]
pub fn breakthrough_chance(
    person: &PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    pill_rank: i64,
    talisman: bool,
    tinh_that_pp: f64,
) -> Breakdown {
    let mut b = Breakdown::new("breakthrough_chance");
    let max_r = ladder::realm_count(gd).saturating_sub(1) as i64;
    if person.realm_index >= max_r {
        b.base("no_bottleneck", 1.0);
        return b;
    }
    let idx = person.realm_index.max(0) as usize;
    let next_er = next_entry_requirement(gd, person.realm_index);
    if !gd.realms.is_empty() && next_er.is_none() {
        b.base("no_bottleneck", 1.0);
        return b;
    }
    let gf = gate_factor(gd, person.realm_index);
    if pill_rank < 0 {
        let base_c = next_er
            .and_then(|er| er.get("base_chance"))
            .and_then(DataVal::as_f64)
            .or_else(|| DEFAULT_BASE_CHANCES.get(idx).copied())
            .unwrap_or(0.003);
        b.base("bare_attempt", base_c);
        if (gf - 1.0).abs() > 1e-9 {
            b.mul("heavenly_suppression", gf);
        }
        return b;
    }

    let pill_c = next_er
        .and_then(|er| er.get("pill_chance"))
        .and_then(DataVal::as_f64)
        .or_else(|| DEFAULT_PILL_CHANCES.get(idx).copied())
        .unwrap_or(0.0225);
    b.base("pill_attempt", pill_c);
    let extras = breakthrough_extras_breakdown(person, gd, sheet, pill_rank, tinh_that_pp);
    if extras.effective_extras_pp != 0.0 {
        b.add("q_extras_soft_knee", extras.effective_extras_pp / 100.0);
    }
    let perk_sources = sheet.perk_breakthrough_sources();
    if !perk_sources.is_empty() {
        for (src, val) in perk_sources {
            b.add(src, val / 100.0);
        }
    } else {
        let perk_pp = sheet.perk_breakthrough();
        if perk_pp != 0.0 {
            b.add("perk_breakthrough", perk_pp / 100.0);
        }
    }
    let fail_ins = failure_insight(gd, person.failed_pills);
    if fail_ins > 0.0 {
        b.add("failure_insight", fail_ins);
    }
    if talisman {
        b.add("talisman_bonus", breakthrough_talisman_bonus(gd));
    }
    if (gf - 1.0).abs() > 1e-9 {
        b.mul("heavenly_suppression", gf);
    }
    let min_c = bt_f64(gd, "chance_min", 0.01);
    let max_c = bt_f64(gd, "chance_max", 0.95);
    b.clamp_to(min_c, max_c, "breakthrough_clamp", "range");
    b
}

/// Pure pill toxicity delta after applying `dan_doc_resist_pct` clamping.
#[must_use]
pub fn pill_toxicity(gd: &GameData, base_dan_doc: f64, dan_doc_resist_pct: f64) -> f64 {
    if base_dan_doc <= 0.0 {
        return base_dan_doc;
    }
    let lo = gd
        .character_attributes
        .sections
        .get("derived")
        .and_then(|d| d.get("resist_factor_min"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.1);
    let hi = gd
        .character_attributes
        .sections
        .get("derived")
        .and_then(|d| d.get("resist_factor_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or(2.0);
    base_dan_doc * gmath::clamp_f64(1.0 - dan_doc_resist_pct / 100.0, lo, hi)
}

/// Pure `tu_vi` progression step planning without mutating `person`.
#[must_use]
pub fn tu_vi_step_plan(person: &PersonRecord, gd: &GameData, amount: f64) -> TuViStepPlan {
    let cap = ladder::level_cap(gd);
    if person.level >= cap {
        return TuViStepPlan {
            level: person.level,
            stage: person.stage,
            tu_vi: person.tu_vi,
            levels_gained: 0,
            tree_points_gained: 0,
            wasted: amount.max(0.0),
            at_bottleneck: false,
            capped: true,
        };
    }
    let mut level = person.level;
    let mut level_peak = person.level_peak;
    let mut tu_vi = person.tu_vi + amount.max(0.0);
    let mut wasted = 0.0;
    let mut levels_gained = 0_i64;
    let mut tree_points_gained = 0_i64;
    let hi = ladder::band(gd, person.realm_index)[1];
    let has_next_realm =
        (person.realm_index.max(0) as usize) < ladder::realm_count(gd).saturating_sub(1);

    loop {
        if level >= hi {
            if has_next_realm {
                let bar = ladder::bar_cost(gd, person.realm_index);
                if tu_vi > bar {
                    wasted = tu_vi - bar;
                    tu_vi = bar;
                }
            } else {
                wasted = tu_vi;
                tu_vi = 0.0;
            }
            break;
        }
        let cost = ladder::level_cost(gd, level);
        if tu_vi < cost {
            break;
        }
        tu_vi -= cost;
        level += 1;
        levels_gained += 1;
        if level > level_peak {
            tree_points_gained +=
                ladder::points_total(gd, level) - ladder::points_total(gd, level_peak);
            level_peak = level;
        }
    }

    let stage = ladder::stage_of_level(gd, level);
    let at_bottleneck =
        level >= hi && has_next_realm && tu_vi >= ladder::bar_cost(gd, person.realm_index) - 1e-6;
    TuViStepPlan {
        level,
        stage,
        tu_vi,
        levels_gained,
        tree_points_gained,
        wasted,
        at_bottleneck,
        capped: level >= cap,
    }
}

fn next_entry_requirement(gd: &GameData, realm_index: i64) -> Option<&DataVal> {
    let idx = realm_index.max(0) as usize;
    gd.realms
        .iter()
        .nth(idx + 1)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
}

fn curve_factor(person: &PersonRecord, lc: &LinhCan, gd: &GameData) -> f64 {
    let n_eff = lc.n_eff(gd).clamp(1, 5);
    let default_groups = [
        ["lk_early", "lk_mid", "lk_late", "lk_late"],
        ["tc_so", "tc_trung", "tc_hau", "tc_dvm"],
        ["kd_so", "kd_trung", "kd_hau", "kd_dvm"],
        ["na", "na", "na", "na"],
        ["ht", "ht", "ht", "ht"],
    ];
    let r_idx = (person.realm_index.max(0) as usize).min(4);
    let s_idx = (person.stage.max(0) as usize).min(3);
    let group_from_gd = gd
        .realms
        .iter()
        .nth(r_idx)
        .and_then(|(_, _, r)| r.stage_curve_groups.get(s_idx))
        .map(String::as_str)
        .filter(|s| !s.is_empty())
        .or_else(|| {
            gd.cultivation_realms_meta
                .sections
                .get("cultivation")
                .and_then(|s| s.get("stage_curve_groups"))
                .and_then(DataVal::as_list)
                .and_then(|rows| rows.get(r_idx))
                .and_then(DataVal::as_list)
                .and_then(|row| row.get(s_idx))
                .and_then(DataVal::as_str)
        });
    let group = group_from_gd.unwrap_or(default_groups[r_idx][s_idx]);
    gd.character_attributes
        .sections
        .get("element_count_curve")
        .and_then(|c| c.get(&n_eff.to_string()))
        .and_then(|row| row.get(group))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0)
}

fn realm_base_rate(gd: &GameData, realm_index: i64) -> f64 {
    let idx = realm_index.max(0) as usize;
    if let Some((_, _, r)) = gd.realms.iter().nth(idx) {
        return r.base_rate;
    }
    DEFAULT_BASE_RATES[idx.min(DEFAULT_BASE_RATES.len() - 1)]
}

pub(super) fn bt_opt_f64(gd: &GameData, key: &str) -> Option<f64> {
    gd.cultivation_realms_meta
        .sections
        .get("breakthrough")
        .and_then(|s| s.get(key))
        .and_then(DataVal::as_f64)
}

pub(super) fn bt_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    bt_opt_f64(gd, key).unwrap_or(default)
}

fn cult_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.cultivation_realms_meta
        .sections
        .get("cultivation")
        .and_then(|s| s.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}
