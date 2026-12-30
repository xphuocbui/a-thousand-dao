//! Great breakthrough attempts: conditions, failure penalties, qi deviation, realm entry, and the
//! #22/#23 capability odds (v1 `cultivation_rules.gd:199-732`).

use sim_core::{Breakdown, GodotPcg32, gmath};
use sim_data::{DataVal, GameData, PersonRecord};

use super::ladder;
use super::rules::{
    OVERFLOW_MITIGATION_K, breakthrough_extras_breakdown, bt_f64, failure_insight,
    failure_insight_cap_pp, overflow_backlash_mitigation,
};
use crate::character::rules::{add_tam_ma, effective_talent, vitality_floor};
use crate::character::stat_sheet::StatSheet;
use crate::dao::capability_param_f64;

/// Death cause recorded when qi deviation kills the cultivator.
pub const DEATH_CAUSE_QI_DEVIATION: &str = "Tẩu hỏa nhập ma khi đột phá";

/// Capability #22: a desperate attempt at raised odds.
const CAP_DESPERATE: u32 = 22;
/// Capability #23: a second roll paid for with lifespan.
const CAP_RETRY: u32 = 23;

/// Whether the realm condition of the next great breakthrough holds.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BreakthroughCondition {
    /// True when there is no condition or it is met.
    pub met: bool,
    /// Condition type slug (`"density_min"`, `"tam_ma_max"`, `"insight"`), empty when none.
    pub kind: String,
    /// Player-facing state of the condition, empty when none.
    pub text: String,
}

/// Protector (hộ pháp) shielding on a failed attempt, as remaining-loss multipliers.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct ProtectorMitigation {
    /// Fraction of the `tu_vi` loss that still lands (`0..=1`).
    pub tu_vi_loss_mult: f64,
    /// Fraction of the `tam_ma` gain that still lands (`0..=1`).
    pub tam_ma_gain_mult: f64,
}

impl ProtectorMitigation {
    /// Builds the multipliers from the fractions a protector absorbs.
    #[must_use]
    pub fn from_reductions(tu_vi_loss_reduction: f64, tam_ma_gain_reduction: f64) -> Self {
        Self {
            tu_vi_loss_mult: gmath::clamp_f64(1.0 - tu_vi_loss_reduction, 0.0, 1.0),
            tam_ma_gain_mult: gmath::clamp_f64(1.0 - tam_ma_gain_reduction, 0.0, 1.0),
        }
    }
}

/// How an attempt is made and what softens its failure.
#[derive(Debug, Clone, PartialEq)]
pub struct AttemptOptions {
    /// True for a pill attempt, false for a bare one.
    pub is_pill: bool,
    /// Leaves a success for the caller to finish with [`enter_next_realm`] (tribulation first).
    pub defer_advance: bool,
    /// Pill quality rank, used for the overflow mitigation of a failed pill attempt.
    pub pill_rank: i64,
    /// Explicit `q_extras` overflow (percentage points); `None` derives it from the pill attempt.
    pub overflow_pp: Option<f64>,
    /// Breakthrough pavilion (Tĩnh Thất) `q_extras` bonus in percentage points.
    pub tinh_that_pp: f64,
    /// Breakthrough pavilion backlash multiplier (`1.0` when no pavilion is active).
    pub pavilion_backlash_mult: f64,
    /// Protector shielding, if one stands guard.
    pub protector: Option<ProtectorMitigation>,
}

impl Default for AttemptOptions {
    fn default() -> Self {
        Self {
            is_pill: false,
            defer_advance: false,
            pill_rank: -1,
            overflow_pp: None,
            tinh_that_pp: 0.0,
            pavilion_backlash_mult: 1.0,
            protector: None,
        }
    }
}

/// Result of [`resolve_attempt`].
#[derive(Debug, Default, Clone, PartialEq)]
pub struct AttemptOutcome {
    /// The roll beat the chance.
    pub success: bool,
    /// Success awaiting [`enter_next_realm`] (`defer_advance`).
    pub deferred: bool,
    /// Chance rolled against.
    pub chance: f64,
    /// The roll.
    pub roll: f64,
    /// Qi deviation struck after the failure.
    pub backlash: bool,
    /// Qi deviation chance rolled against (`0..=1`).
    pub backlash_chance: f64,
    /// Qi deviation killed the cultivator; the caller must end the life.
    pub died: bool,
    /// Cultivation base lost.
    pub tu_vi_lost: f64,
    /// Heart demon gained.
    pub tam_ma_gained: f64,
    /// Dao Do points earned on success.
    pub points: i64,
    /// `q_extras` overflow above its ceiling (percentage points).
    pub overflow_pp: f64,
    /// Share of the penalties removed by the overflow.
    pub backlash_mitigation_frac: f64,
    /// A protector shielded this failure.
    pub protector_mitigation_applied: bool,
    /// `tu_vi` loss the protector absorbed.
    pub protector_tu_vi_saved: f64,
    /// `tam_ma` gain the protector absorbed.
    pub protector_tam_ma_saved: f64,
}

fn next_entry_requirement(gd: &GameData, realm_index: i64) -> Option<&DataVal> {
    let next = usize::try_from(realm_index).ok()? + 1;
    gd.realms
        .iter()
        .nth(next)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
}

/// Checks the realm condition of the next great breakthrough at the place's qi `density`.
#[must_use]
pub fn breakthrough_condition(
    person: &PersonRecord,
    gd: &GameData,
    density: f64,
) -> BreakthroughCondition {
    let cond = next_entry_requirement(gd, person.realm_index).and_then(|r| r.get("condition"));
    let kind = cond
        .and_then(|c| c.get("type"))
        .and_then(DataVal::as_str)
        .unwrap_or_default();
    let value = cond
        .and_then(|c| c.get("value"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0);
    let (met, text) = match kind {
        "density_min" => (
            density >= value - 1e-6,
            format!("spiritual qi {density:.2}, needs {value:.2}"),
        ),
        "tam_ma_max" => (
            person.tam_ma <= value,
            format!("heart demon {:.2}, at most {value:.0}", person.tam_ma),
        ),
        "insight" => {
            let held = person.has_insight.unwrap_or(false);
            let state = if held { "held" } else { "not gained" };
            (held, format!("breakthrough insight {state}"))
        }
        _ => (true, String::new()),
    };
    BreakthroughCondition {
        met,
        kind: kind.to_owned(),
        text,
    }
}

/// Qi deviation chance in percent (Formulas E): `tam_ma - dao_tam / divisor`, scaled by
/// `qi_deviation_pct` and the breakthrough pavilion.
#[must_use]
pub fn backlash_chance(
    person: &PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    pavilion_backlash_mult: f64,
) -> Breakdown {
    let divisor = bt_f64(gd, "tam_ma_backlash_divisor", 2.0).max(1e-6);
    let mut b = Breakdown::new("qi_deviation_chance");
    b.base("tam_ma", person.tam_ma);
    b.add(
        "dao_tam",
        -effective_talent(gd, person, sheet, "dao_tam") / divisor,
    );
    b.clamp_to(0.0, 100.0, "qi_deviation_range", "range");
    b.mul(
        "qi_deviation_pct",
        (1.0 + sheet.total("qi_deviation_pct") / 100.0).max(0.0),
    );
    if pavilion_backlash_mult < 1.0 {
        b.mul("tinh_that", pavilion_backlash_mult);
    }
    b.clamp_to(0.0, 100.0, "qi_deviation_range", "range");
    b
}

/// `S_guard` (Formulas H): the lower bound on crossing this realm from the pill attempts already
/// logged plus `held_pills` more at chance `q_held`.
#[must_use]
pub fn guard_success(person: &PersonRecord, gd: &GameData, held_pills: i64, q_held: f64) -> f64 {
    let mut fail = 1.0;
    for q in &person.attempt_log {
        fail *= 1.0 - DataVal::from_json(q).as_f64().unwrap_or(0.0);
    }
    for _ in 0..held_pills.max(0) {
        fail *= 1.0 - q_held;
    }
    let s_max = gd
        .cultivation_realms_meta
        .sections
        .get("guard")
        .and_then(|g| g.get("s_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.95);
    (1.0 - fail).min(s_max)
}

/// Capability #22's chance for an attempt at `q`, before the talisman bonus `tau` (Dao Do E2).
#[must_use]
pub fn q_desperate(gd: &GameData, q: f64, tau: f64, s_guard: f64) -> f64 {
    if s_guard >= 1.0 {
        return q;
    }
    let delta_desp = capability_param_f64(gd, CAP_DESPERATE, "delta_desp", 0.15);
    let delta_max = capability_param_f64(gd, CAP_DESPERATE, "delta_max", 0.10);
    let q_max = bt_f64(gd, "chance_max", 0.95);
    let by_attempt = (2.0 * q).min(q + delta_desp);
    let by_guard = (q_max - tau).min(q + delta_max * (1.0 - q - tau) / (1.0 - s_guard));
    by_attempt.min(by_guard)
}

/// Capability #23's extra roll, at most `q` (Dao Do E2, updated for escalating cracking `T-025`).
///
/// `insight` is the step's current failure insight; `gate` is the heavenly suppression factor.
#[must_use]
pub fn q_retry(gd: &GameData, q: f64, insight: f64, s_guard: f64, gate: f64) -> f64 {
    if s_guard >= 1.0 {
        return 0.0;
    }
    let cap = failure_insight_cap_pp(gd) / 100.0;
    let iota = if insight >= cap - 1e-12 {
        0.0
    } else {
        let mut n = 0_i64;
        while n < 64 && failure_insight(gd, n + 1) <= insight + 1e-12 {
            n += 1;
        }
        let step =
            (failure_insight(gd, n + 1) - insight.max(0.0)).clamp(0.0, (cap - insight).max(0.0));
        gate * step
    };
    let delta_max = capability_param_f64(gd, CAP_RETRY, "delta_max", 0.10);
    if delta_max - iota <= 1e-12 {
        return 0.0;
    }
    q.min((delta_max - iota) / (1.0 - s_guard)).max(0.0)
}

/// Capability #23's cost in lifespan years: its flat years or its share of the realm lifespan.
#[must_use]
pub fn burn_cost(person: &PersonRecord, gd: &GameData) -> f64 {
    const DEFAULT_LIFESPANS: [f64; 5] = [120.0, 200.0, 500.0, 1000.0, 2000.0];
    let years = capability_param_f64(gd, CAP_RETRY, "burn_years", 10.0);
    let frac = capability_param_f64(gd, CAP_RETRY, "burn_frac", 0.05);
    let idx = person.realm_index.max(0) as usize;
    let lifespan = if !gd.realms.is_empty() {
        let clamped = idx.min(gd.realms.len() - 1);
        gd.realms
            .iter()
            .nth(clamped)
            .map_or(DEFAULT_LIFESPANS[idx.min(4)], |(_, _, r)| {
                f64::from(r.lifespan)
            })
    } else {
        DEFAULT_LIFESPANS[idx.min(4)]
    };
    years.max(frac * lifespan)
}

/// Drops one stage: level to that stage's first level (the realm's first at stage 0), empty bar.
pub fn lose_stage(person: &mut PersonRecord, gd: &GameData) {
    person.stage = (person.stage - 1).max(0);
    person.level = ladder::stage_first_level(gd, person.realm_index, person.stage);
    person.tu_vi = 0.0;
}

/// True if a bare attempt may still be made in this realm step.
#[must_use]
pub fn bare_attempt_left(person: &PersonRecord, gd: &GameData) -> bool {
    let cap = gd
        .cultivation_realms_meta
        .sections
        .get("ladder")
        .and_then(|s| s.get("bare_attempt_cap"))
        .and_then(DataVal::as_i64)
        .unwrap_or(3);
    person.bare_attempts < cap
}

/// Enters the next realm's early stage: first level, empty bar, full vitality, points for the new
/// peak, and cleared step state. Returns the Dao Do points earned.
pub fn enter_next_realm(person: &mut PersonRecord, gd: &GameData) -> i64 {
    person.realm_index += 1;
    person.tu_vi = 0.0;
    person.vitality = 1.0;
    person.level = ladder::band(gd, person.realm_index)[0];
    person.stage = ladder::stage_of_level(gd, person.level);
    let mut points = 0;
    if person.level > person.level_peak {
        points =
            ladder::points_total(gd, person.level) - ladder::points_total(gd, person.level_peak);
        person.level_peak = person.level;
        person.tree_points = Some(person.tree_points.unwrap_or(0) + points);
    }
    person.bare_attempts = 0;
    person.failed_pills = 0;
    person.talisman_used = Some(false);
    person.attempt_log.clear();
    person.cap_used = None;
    person.sun_dao_tam_realm_gained = None;
    person.bt_fate = None;
    person.extras.shift_remove("bt_fate");
    // T-036: grant 1 free respec token per major realm breakthrough.
    let _ = crate::dao::grant_free_respec_tokens(person, 1);
    points
}

/// Rolls a great breakthrough at `chance` and applies its result to `person`.
///
/// RNG order matches v1: the success roll first, then (on failure only) the qi deviation roll. A
/// lethal deviation sets [`AttemptOutcome::died`] but leaves `person.alive` to the caller, because
/// the world database mirrors living status in its own index.
pub fn resolve_attempt(
    person: &mut PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    rng: &mut GodotPcg32,
    chance: f64,
    opts: &AttemptOptions,
) -> AttemptOutcome {
    let roll = f64::from(rng.randf());
    let mut out = AttemptOutcome {
        chance,
        roll,
        ..AttemptOutcome::default()
    };
    if opts.is_pill {
        person.attempt_log.push(chance.into());
    } else {
        person.bare_attempts += 1;
    }
    if roll < chance {
        out.success = true;
        if opts.defer_advance {
            out.deferred = true;
        } else {
            out.points = enter_next_realm(person, gd);
        }
        return out;
    }
    if opts.is_pill {
        person.failed_pills += 1;
        match opts.overflow_pp.filter(|o| *o >= 0.0) {
            Some(ov) => {
                let k = bt_f64(gd, "overflow_mitigation_k", OVERFLOW_MITIGATION_K);
                out.overflow_pp = ov;
                out.backlash_mitigation_frac = overflow_backlash_mitigation(ov, k);
            }
            None => {
                let rank = opts.pill_rank.max(0);
                let eb = breakthrough_extras_breakdown(person, gd, sheet, rank, opts.tinh_that_pp);
                out.overflow_pp = eb.overflow_pp;
                out.backlash_mitigation_frac = eb.backlash_mitigation_frac;
            }
        }
    }
    apply_failure(person, gd, sheet, opts, &mut out);

    let p_back = backlash_chance(person, gd, sheet, opts.pavilion_backlash_mult).total / 100.0;
    out.backlash_chance = p_back;
    out.backlash = p_back > 0.0 && (p_back >= 1.0 || f64::from(rng.randf()) < p_back);
    if out.backlash {
        if person.tam_ma >= bt_f64(gd, "backlash_death_tam_ma_threshold", 90.0) {
            out.died = true;
        } else {
            person.vitality = vitality_floor(gd);
        }
    }
    out
}

/// Applies the cultivation base, heart demon, and vitality losses of a failed attempt.
fn apply_failure(
    person: &mut PersonRecord,
    gd: &GameData,
    sheet: &StatSheet,
    opts: &AttemptOptions,
    out: &mut AttemptOutcome,
) {
    let overflow_mult = 1.0 - out.backlash_mitigation_frac;
    let shield = opts.protector.unwrap_or(ProtectorMitigation {
        tu_vi_loss_mult: 1.0,
        tam_ma_gain_mult: 1.0,
    });
    let safe = sheet.has_flag("safe_failure");
    let full_lost = if safe {
        0.0
    } else {
        person.tu_vi * bt_f64(gd, "failure_tu_vi_loss_pct", 0.3) * overflow_mult
    };
    out.tu_vi_lost = full_lost * shield.tu_vi_loss_mult;
    person.tu_vi = (person.tu_vi - out.tu_vi_lost).max(0.0);

    let safe_mult = if safe { safe_failure_mult(gd) } else { 1.0 };
    let raw_gain = bt_f64(gd, "failure_tam_ma_gain", 15.0)
        * safe_mult
        * opts.pavilion_backlash_mult
        * overflow_mult;
    out.tam_ma_gained = add_tam_ma(person, gd, sheet, raw_gain * shield.tam_ma_gain_mult);
    if opts.protector.is_some() {
        let unmit_gained = crate::character::rules::resisted_tam_ma(gd, sheet, raw_gain);
        out.protector_mitigation_applied = true;
        out.protector_tu_vi_saved = (full_lost - out.tu_vi_lost).max(0.0);
        out.protector_tam_ma_saved = (unmit_gained - out.tam_ma_gained).max(0.0);
    }
    let vitality_loss = bt_f64(gd, "failure_khi_huyet_loss_frac", 0.4);
    person.vitality = (person.vitality - vitality_loss).max(vitality_floor(gd));
}

fn safe_failure_mult(gd: &GameData) -> f64 {
    gd.character_edges
        .sections
        .get("player")
        .and_then(|p| p.get("safe_failure_tam_ma_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5)
        .max(0.0)
}
