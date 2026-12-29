//! Narrative upset / coalition duel win-probability smoothing (`T-089`, `RC-W3R1-04`, `RC-W3R1-05`).
//!
//! Smooths the extreme `65x–80x` Deity-vs-Nascent-Soul power cliff for upset and coalition arcs
//! in log-space (overflow-safe, `NaN`/`Inf`-guarded) without altering standard `resolve_duel_combat`
//! or same-realm / non-bypass `formula_f_elo_win_chance` behavior.

use sim_core::{GodotPcg32, PersonId, gmath};
use sim_state::WorldDb;

use super::{DuelConfig, DuelResult, formula_f_elo_win_chance, resolve_duel_combat};

const LN_12: f64 = 2.484_906_649_788_000_4;

/// Core log-space narrative duel probability curve (overflow-safe and `NaN`/`Inf`-guarded).
pub(super) fn narrative_duel_win_chance_from_log_ratio(
    log_ratio: f64,
    coalition_size: usize,
    is_upset_arc: bool,
    bypass_caps: bool,
) -> f64 {
    if log_ratio.is_nan() {
        return 0.5;
    }
    if log_ratio == f64::INFINITY {
        return 0.98;
    }
    if log_ratio == f64::NEG_INFINITY {
        return 0.02;
    }
    let coal = coalition_size.max(1);
    let coal_mult = if coal > 1 {
        1.0 + 0.65 * gmath::pow((coal - 1) as f64, 0.8)
    } else {
        1.0
    };
    let eff_lr = log_ratio + gmath::ln(coal_mult);
    if !eff_lr.is_finite() {
        return if eff_lr.is_sign_positive() {
            0.98
        } else {
            0.02
        };
    }
    let abs_lr = eff_lr.abs().min(1e6);
    let compressed = if abs_lr > LN_12 {
        12.0 * (1.0 + (abs_lr - LN_12))
    } else {
        gmath::exp(abs_lr)
    };
    let exp = if is_upset_arc { 0.85 } else { 1.0 } - if bypass_caps { 0.07 } else { 0.0 };
    let shaped = gmath::pow(compressed, exp);
    let raw = if eff_lr >= 0.0 {
        shaped / (1.0 + shaped)
    } else {
        1.0 / (1.0 + shaped)
    };
    raw.clamp(0.02, 0.98)
}

/// Computes win probability for `attacker` against `defender` in narrative/upset/coalition duels.
///
/// - For straight 1v1 non-upset fights with ratio `<= 12x`, returns exact `atk / (atk + def)`.
/// - Above `12x` (including `65x–80x` Deity-vs-Nascent-Soul gaps), applies smooth C0-continuous
///   log-space compression so extreme disparities remain forbidding yet navigable.
/// - `coalition_size > 1` applies uncapped sublinear coordination leverage (`scale-without-caps.md`).
/// - Explicit `NaN`/`±Inf` guards prevent overflow or NaN propagation even at `1e308`.
#[must_use]
pub fn narrative_duel_win_chance(
    attacker_power: f64,
    defender_power: f64,
    coalition_size: usize,
    is_upset_arc: bool,
    bypass_caps: bool,
) -> f64 {
    if attacker_power.is_nan() || defender_power.is_nan() {
        return 0.5;
    }
    match (attacker_power.is_infinite(), defender_power.is_infinite()) {
        (true, true) => {
            if attacker_power.is_sign_positive() && defender_power.is_sign_negative() {
                return 0.98;
            }
            if attacker_power.is_sign_negative() && defender_power.is_sign_positive() {
                return 0.02;
            }
            return 0.5;
        }
        (true, false) if attacker_power.is_sign_positive() => return 0.98,
        (false, true) if defender_power.is_sign_positive() => return 0.02,
        _ => {}
    }
    let log_ratio = gmath::ln(attacker_power.max(1.0)) - gmath::ln(defender_power.max(1.0));
    narrative_duel_win_chance_from_log_ratio(log_ratio, coalition_size, is_upset_arc, bypass_caps)
}

/// Inputs for [`resolve_s5_noncombat_duel`], extracted from `duels.rs` to keep it well under 780 LOC.
pub(super) struct NonCombatDuelCtx<'a> {
    pub a: PersonId,
    pub b: PersonId,
    pub ea_opt: Option<f64>,
    pub eb_opt: Option<f64>,
    pub pow_a: f64,
    pub pow_b: f64,
    pub duel_seed: u64,
    pub cfg: &'a DuelConfig,
}

fn vitality_adjusted_elo(db: &WorldDb, pid: PersonId, elo: f64, cfg: &DuelConfig) -> (f64, f64) {
    let floor_v = cfg.injured_power_floor.max(1e-6);
    let raw = db.people.get(pid).map_or(1.0, |p| p.vitality);
    let eff = if raw <= 0.0
        && db
            .people
            .get(pid)
            .is_none_or(|p| p.injured_seasons.unwrap_or(0) <= 0)
    {
        1.0
    } else {
        raw
    };
    let kv = db
        .people
        .get(pid)
        .and_then(|p| p.thien_phu.as_ref())
        .map_or(50.0, |tp| tp.khi_van);
    let roll = elo + cfg.health_elo * gmath::ln(eff.max(floor_v)) / std::f64::consts::LN_10;
    (roll, kv)
}

/// Resolves non-compiled S5 world duels while honoring `db_bypass_caps(db)` on cross-realm
/// rated AND unrated matchups (`RC-W3R1-04`), keeping standard and same-realm duels bit-identical.
pub(super) fn resolve_s5_noncombat_duel(
    db: &WorldDb,
    ctx: &NonCombatDuelCtx<'_>,
    rng: &mut GodotPcg32,
) -> DuelResult {
    let bypass = crate::demographics::s2_people::db_bypass_caps(db);
    let cross_realm = (db.people.get(ctx.a).map_or(0, |p| p.realm_index)
        - db.people.get(ctx.b).map_or(0, |p| p.realm_index))
    .abs()
        >= 1;

    if let (Some(ea), Some(eb)) = (ctx.ea_opt, ctx.eb_opt) {
        let chance = if bypass && cross_realm {
            let (roll_a, kv_a) = vitality_adjusted_elo(db, ctx.a, ea, ctx.cfg);
            let (roll_b, kv_b) = vitality_adjusted_elo(db, ctx.b, eb, ctx.cfg);
            let log_ratio = ((roll_a - roll_b) / 400.0) * std::f64::consts::LN_10;
            let base = narrative_duel_win_chance_from_log_ratio(log_ratio, 1, true, true);
            let kv_delta = (kv_a - kv_b) * ctx.cfg.khi_van_per_point;
            (base + kv_delta).clamp(ctx.cfg.min_win_chance, ctx.cfg.max_win_chance)
        } else {
            formula_f_elo_win_chance(db, ctx.a, ctx.b, ea, eb, ctx.cfg)
        };
        let roll = f64::from(rng.randf());
        DuelResult {
            a_won: roll < chance,
            chance,
            roll,
            elo_gap: (ea - eb).abs(),
        }
    } else if bypass && cross_realm {
        let chance = narrative_duel_win_chance(ctx.pow_a, ctx.pow_b, 1, true, true);
        let roll = f64::from(rng.randf());
        DuelResult {
            a_won: roll < chance,
            chance,
            roll,
            elo_gap: (ctx.pow_a - ctx.pow_b).abs(),
        }
    } else {
        resolve_duel_combat(None, None, None, ctx.pow_a, ctx.pow_b, ctx.duel_seed, rng)
    }
}
