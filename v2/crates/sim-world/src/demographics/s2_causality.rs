//! S8.3 <-> S2 causality modifiers (`breakthrough_catalyst`, `dao_injury`) (`T-073`).
//!
//! Deterministically persisted on `PersonRecord::extras` (`OrdMap<String, Value>`, zero `HashMap`),
//! hashed into `sim_hash`, decayed each season in `S2_people`, and fed by S8.3 delves, secret-realm
//! arrivals, NPC auction wins, and non-lethal agency/arc duel defeats.

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_data::PersonRecord;
use sim_state::WorldDb;

/// Canonical `PersonRecord::extras` key storing active S8.3->S2 breakthrough catalyst modifier (`T-073`).
pub const EXTRA_BREAKTHROUGH_CATALYST: &str = "breakthrough_catalyst";
/// Canonical `PersonRecord::extras` key storing active S8.3->S2 Dao injury modifier (`T-073`).
pub const EXTRA_DAO_INJURY: &str = "dao_injury";
/// Canonical `PersonRecord::extras` key tracking the last realm where a catalyst cleared failed `bt_fate`.
pub const EXTRA_BT_CATALYST_REROLL_REALM: &str = "bt_catalyst_reroll_realm";

/// Visible, deterministically persisted S2 breakthrough catalyst fed by S8.3 delves/auctions/victories (`T-073`).
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct S2CatalystMod {
    /// Additive breakthrough step bonus (`0.0..=0.25`).
    pub bonus: f64,
    /// Additive seasonal cultivation speed bonus in percentage points (`0.0..=25.0`).
    pub cult_pct: f64,
    /// Remaining duration in seasons (`0` when absent/expired).
    pub seasons_left: i64,
}

/// Visible, deterministically persisted S2 Dao injury modifier fed by S8.3 non-lethal defeats (`T-073`).
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct S2DaoInjuryMod {
    /// Severity scalar (`0.0..=0.60`) suppressing breakthrough & cultivation speed.
    pub severity: f64,
    /// Remaining duration in seasons (`0` when absent/expired).
    pub seasons_left: i64,
}

/// Reads an active [`S2CatalystMod`] from `p.extras["breakthrough_catalyst"]` (`T-073`).
#[must_use]
pub fn read_breakthrough_catalyst(p: &PersonRecord) -> S2CatalystMod {
    let Some(val) = p.extras.get(EXTRA_BREAKTHROUGH_CATALYST) else {
        return S2CatalystMod::default();
    };
    if let Some(num) = val.as_f64() {
        if !num.is_finite() || num <= 0.0 {
            return S2CatalystMod::default();
        }
        return S2CatalystMod {
            bonus: num.clamp(0.0, 0.25),
            cult_pct: (num * 100.0).clamp(0.0, 25.0),
            seasons_left: 1,
        };
    }
    let Some(obj) = val.as_object() else {
        return S2CatalystMod::default();
    };
    let seasons_left = obj.get("seasons_left").and_then(Value::as_i64).unwrap_or(1);
    if seasons_left <= 0 {
        return S2CatalystMod::default();
    }
    let bonus = obj
        .get("bonus")
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(0.0)
        .clamp(0.0, 0.25);
    let cult_pct = obj
        .get("cult_pct")
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(0.0)
        .clamp(0.0, 25.0);
    if bonus <= 0.0 && cult_pct <= 0.0 {
        return S2CatalystMod::default();
    }
    S2CatalystMod {
        bonus,
        cult_pct,
        seasons_left,
    }
}

/// Reads an active [`S2DaoInjuryMod`] from `p.extras["dao_injury"]` (`T-073`).
#[must_use]
pub fn read_dao_injury(p: &PersonRecord) -> S2DaoInjuryMod {
    let Some(val) = p.extras.get(EXTRA_DAO_INJURY) else {
        return S2DaoInjuryMod::default();
    };
    if let Some(num) = val.as_f64() {
        if !num.is_finite() || num <= 0.0 {
            return S2DaoInjuryMod::default();
        }
        return S2DaoInjuryMod {
            severity: num.clamp(0.0, 0.60),
            seasons_left: 1,
        };
    }
    let Some(obj) = val.as_object() else {
        return S2DaoInjuryMod::default();
    };
    let seasons_left = obj.get("seasons_left").and_then(Value::as_i64).unwrap_or(1);
    if seasons_left <= 0 {
        return S2DaoInjuryMod::default();
    }
    let severity = obj
        .get("severity")
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(0.0)
        .clamp(0.0, 0.60);
    if severity <= 0.0 {
        return S2DaoInjuryMod::default();
    }
    S2DaoInjuryMod {
        severity,
        seasons_left,
    }
}

/// Grants or refreshes a visible `breakthrough_catalyst` S2 modifier on a living NPC (`T-073`).
///
/// Clears a stalled non-authored `bt_fate.ok == Some(false)` so an acquired delve/auction
/// catalyst can genuinely crack a bottleneck on the next S2 tick.
pub fn grant_breakthrough_catalyst(
    db: &mut WorldDb,
    pid: PersonId,
    bonus: f64,
    cult_pct: f64,
    seasons: i64,
    source: &str,
) -> bool {
    let Some(p) = db.people.get_mut(pid) else {
        return false;
    };
    if !p.alive || p.is_beast || p.is_player {
        return false;
    }
    let prev = read_breakthrough_catalyst(p);
    let next_bonus = prev
        .bonus
        .max(if bonus.is_finite() { bonus } else { 0.05 })
        .clamp(0.01, 0.25);
    let next_cult = prev
        .cult_pct
        .max(if cult_pct.is_finite() { cult_pct } else { 0.0 })
        .clamp(0.0, 25.0);
    let next_seasons = prev.seasons_left.max(seasons).clamp(1, 24);
    let src = if source.trim().is_empty() {
        "agency"
    } else {
        source.trim()
    };
    p.extras.insert(
        EXTRA_BREAKTHROUGH_CATALYST.to_owned(),
        json!({
            "bonus": sim_core::gmath::snappedf(next_bonus, 0.001),
            "cult_pct": sim_core::gmath::snappedf(next_cult, 0.01),
            "seasons_left": next_seasons,
            "source": src,
        }),
    );
    let already_rerolled = p
        .extras
        .get(EXTRA_BT_CATALYST_REROLL_REALM)
        .and_then(Value::as_i64)
        == Some(p.realm_index);
    if !already_rerolled
        && p.bt_fate
            .as_ref()
            .is_some_and(|f| f.ok == Some(false) && f.authored != Some(true))
    {
        p.bt_fate = None;
        p.extras.insert(
            EXTRA_BT_CATALYST_REROLL_REALM.to_owned(),
            json!(p.realm_index),
        );
    }
    true
}

/// Inflicts or worsens a visible `dao_injury` S2 modifier on a surviving defeated NPC (`T-073`).
pub fn inflict_dao_injury(
    db: &mut WorldDb,
    pid: PersonId,
    severity: f64,
    seasons: i64,
    source: &str,
) -> bool {
    let Some(p) = db.people.get_mut(pid) else {
        return false;
    };
    if !p.alive || p.is_beast || p.is_player {
        return false;
    }
    let prev = read_dao_injury(p);
    let clean_sev = if severity.is_finite() {
        severity.clamp(0.05, 0.60)
    } else {
        0.20
    };
    let next_sev = if prev.severity > 0.0 {
        (prev.severity + clean_sev * 0.5).clamp(0.05, 0.60)
    } else {
        clean_sev
    };
    let next_seasons = prev.seasons_left.max(seasons).clamp(1, 20);
    let src = if source.trim().is_empty() {
        "duel_defeat"
    } else {
        source.trim()
    };
    p.extras.insert(
        EXTRA_DAO_INJURY.to_owned(),
        json!({
            "severity": sim_core::gmath::snappedf(next_sev, 0.001),
            "seasons_left": next_seasons,
            "source": src,
        }),
    );
    let inj_s = p.injured_seasons.unwrap_or(0).max(next_seasons.min(8));
    p.injured_seasons = Some(inj_s);
    true
}

/// Returns `(stage_mult, fated_bt_mult)` derived from `breakthrough_catalyst` and `dao_injury` (`T-073`).
/// Returns `(1.0, 1.0)` identically when neither modifier is active.
#[must_use]
pub fn s2_causality_stage_and_bt_mults(p: &PersonRecord) -> (f64, f64) {
    let cat = read_breakthrough_catalyst(p);
    let inj = read_dao_injury(p);
    if cat.bonus <= 0.0 && cat.cult_pct <= 0.0 && inj.severity <= 0.0 {
        return (1.0, 1.0);
    }
    let stage_mult = (1.0 - 0.55 * inj.severity).clamp(0.45, 1.0);
    let bt_mult = ((1.0 + cat.bonus * 2.5) * (1.0 - 0.75 * inj.severity)).clamp(0.25, 1.75);
    (stage_mult, bt_mult)
}

/// Consumes an active `breakthrough_catalyst` after a successful realm breakthrough (`T-073`).
pub fn clear_breakthrough_catalyst(p: &mut PersonRecord) {
    p.extras.shift_remove(EXTRA_BREAKTHROUGH_CATALYST);
}

/// Decays `seasons_left` on `breakthrough_catalyst`, `dao_injury`, and `injured_seasons` (`T-073`).
pub fn tick_s2_causality_modifiers(p: &mut PersonRecord) {
    for key in [EXTRA_BREAKTHROUGH_CATALYST, EXTRA_DAO_INJURY] {
        let should_remove = match p.extras.get_mut(key) {
            Some(Value::Object(map)) => {
                let left = map.get("seasons_left").and_then(Value::as_i64).unwrap_or(1) - 1;
                if left <= 0 {
                    true
                } else {
                    map.insert("seasons_left".to_owned(), Value::from(left));
                    false
                }
            }
            Some(_) => true,
            None => false,
        };
        if should_remove {
            p.extras.shift_remove(key);
        }
    }
    if let Some(n) = p.injured_seasons
        && n > 0
    {
        p.injured_seasons = (n > 1).then_some(n - 1);
    }
}
