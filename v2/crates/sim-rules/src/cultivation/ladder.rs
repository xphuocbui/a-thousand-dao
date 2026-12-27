//! Pure 5-realm cultivation ladder (`levels 1..=110`, stages, costs, points, bottlenecks).

use sim_core::gmath;
use sim_data::{DataVal, GameData, PersonRecord};

/// Great Perfection stage index (`3`).
pub const GREAT_PERFECTION: i64 = 3;

const DEFAULT_BANDS: [[i64; 2]; 5] = [[1, 10], [11, 40], [41, 80], [81, 100], [101, 110]];
const DEFAULT_CLIMB_TOTALS: [f64; 5] = [1025.0, 5600.0, 42000.0, 276000.0, 1850000.0];
const DEFAULT_CLIMB_GROWTH: [f64; 5] = [6.0, 3.0, 3.0, 3.0, 3.0];
const DEFAULT_BAR_COSTS: [f64; 5] = [230.0, 2360.0, 14096.0, 65821.0, 0.0];
const DEFAULT_GREAT_BONUS: [i64; 4] = [30, 40, 61, 100];
const DEFAULT_SMALL_BONUS: [[i64; 3]; 5] = [
    [13, 13, 14],
    [3, 3, 3],
    [5, 5, 6],
    [20, 20, 20],
    [33, 33, 33],
];
const DEFAULT_RATING_ANCHORS: [f64; 5] = [1000.0, 21800.952, 43644.938, 65668.123, 87764.517];
const DEFAULT_POWER_BASES: [f64; 5] = [100.0, 1000.0, 10_000.0, 100_000.0, 1_000_000.0];

/// Returns the inclusive `[lo, hi]` level band for `realm_idx`.
#[must_use]
pub fn band(gd: &GameData, realm_idx: i64) -> [i64; 2] {
    let idx = realm_idx.max(0) as usize;
    if let Some((_, _, r)) = gd.realms.iter().nth(idx) {
        return [i64::from(r.levels[0]), i64::from(r.levels[1])];
    }
    DEFAULT_BANDS[idx.min(DEFAULT_BANDS.len() - 1)]
}

/// Number of realms (`5` in live data).
#[must_use]
pub fn realm_count(gd: &GameData) -> usize {
    if gd.realms.is_empty() {
        DEFAULT_BANDS.len()
    } else {
        gd.realms.len()
    }
}

/// Configured level cap (`110` in live data).
#[must_use]
pub fn level_cap(gd: &GameData) -> i64 {
    ladder_i64(gd, "level_cap", 110).max(1)
}

/// Clamps `level` into `1..=level_cap`.
#[must_use]
pub fn clamp_level(gd: &GameData, level: i64) -> i64 {
    level.clamp(1, level_cap(gd))
}

/// Realm index (`0..=4`) containing `level`.
#[must_use]
pub fn realm_of_level(gd: &GameData, level: i64) -> i64 {
    let l = clamp_level(gd, level);
    let count = realm_count(gd);
    for i in 0..count {
        let b = band(gd, i as i64);
        if l <= b[1] {
            return i as i64;
        }
    }
    (count.saturating_sub(1)) as i64
}

/// First levels of middle, late, and great perfection stages within `realm_idx`.
#[must_use]
pub fn stage_starts(gd: &GameData, realm_idx: i64) -> [i64; 3] {
    let b = band(gd, realm_idx);
    let n = b[1] - b[0] + 1;
    [b[0] + n / 3, b[0] + (2 * n) / 3, b[1]]
}

/// Stage index (`0..=3`) for `level`.
#[must_use]
pub fn stage_of_level(gd: &GameData, level: i64) -> i64 {
    let starts = stage_starts(gd, realm_of_level(gd, level));
    let mut stage = 0_i64;
    for s in starts {
        if level >= s {
            stage += 1;
        }
    }
    stage
}

/// First level belonging to `(realm_idx, stage)`.
#[must_use]
pub fn stage_first_level(gd: &GameData, realm_idx: i64, stage: i64) -> i64 {
    if stage <= 0 {
        return band(gd, realm_idx)[0];
    }
    let starts = stage_starts(gd, realm_idx);
    starts[(stage.min(GREAT_PERFECTION) - 1) as usize]
}

/// Stage combat multiplier `(1 + stage_power_step)^stage`.
#[must_use]
pub fn stage_mult(gd: &GameData, stage: i64) -> f64 {
    let step = ladder_f64(gd, "stage_power_step", 0.37);
    let exp = stage.clamp(0, GREAT_PERFECTION) as f64;
    gmath::pow(1.0 + step, exp)
}

/// Qi Refining layer of `level`, or `0` outside Qi Refining.
#[must_use]
pub fn layer_of_level(gd: &GameData, level: i64) -> i64 {
    if realm_of_level(gd, level) == 0 {
        level
    } else {
        0
    }
}

/// Cultivation base needed to advance from `level` to `level + 1` (Formulas A).
#[must_use]
pub fn level_cost(gd: &GameData, level: i64) -> f64 {
    let r_idx = realm_of_level(gd, level);
    let b = band(gd, r_idx);
    let m = b[1] - b[0];
    let base_cost = realm_climb_total(gd, r_idx);
    if m <= 1 {
        return base_cost;
    }
    let growth = realm_climb_growth(gd, r_idx);
    if growth <= 0.0 || gmath::is_zero_approx(growth - 1.0) {
        return base_cost / (m as f64);
    }
    let ratio = gmath::pow(growth, 1.0 / ((m - 1) as f64));
    if gmath::is_zero_approx(ratio - 1.0) {
        return base_cost / (m as f64);
    }
    let c0 = base_cost * (ratio - 1.0) / (gmath::pow(ratio, m as f64) - 1.0);
    c0 * gmath::pow(ratio, (level - b[0]) as f64)
}

/// Bottleneck bar cost for `realm_idx`, or `0.0` at the highest realm.
#[must_use]
pub fn bar_cost(gd: &GameData, realm_idx: i64) -> f64 {
    let idx = realm_idx.max(0) as usize;
    if idx >= realm_count(gd).saturating_sub(1) {
        return 0.0;
    }
    if let Some((_, _, r)) = gd.realms.iter().nth(idx)
        && let Some(bar) = r.bottleneck_bar
    {
        return bar;
    }
    DEFAULT_BAR_COSTS.get(idx).copied().unwrap_or(0.0)
}

/// Total cultivation base required across `(realm_idx, stage)`.
#[must_use]
pub fn stage_total_cost(gd: &GameData, realm_idx: i64, stage: i64) -> f64 {
    if stage >= GREAT_PERFECTION {
        return bar_cost(gd, realm_idx);
    }
    let from = stage_first_level(gd, realm_idx, stage);
    let to = stage_first_level(gd, realm_idx, stage + 1);
    let mut total = 0.0;
    for l in from..to {
        total += level_cost(gd, l);
    }
    total
}

/// Cost of the next level, or the bottleneck bar at great perfection (`0.0` when capped).
#[must_use]
pub fn next_threshold(gd: &GameData, realm_index: i64, level: i64) -> f64 {
    if level >= level_cap(gd) {
        return 0.0;
    }
    let hi = band(gd, realm_index)[1];
    if level >= hi {
        bar_cost(gd, realm_index)
    } else {
        level_cost(gd, level)
    }
}

/// True when `person` has reached the level cap (`110`).
#[must_use]
pub fn is_capped(person: &PersonRecord, gd: &GameData) -> bool {
    person.level >= level_cap(gd)
}

/// True when at great perfection of a realm that has a next realm.
#[must_use]
pub fn at_great_perfection(person: &PersonRecord, gd: &GameData) -> bool {
    let hi = band(gd, person.realm_index)[1];
    person.level >= hi && (person.realm_index.max(0) as usize) < realm_count(gd).saturating_sub(1)
}

/// True when the bottleneck bar is filled and a great breakthrough may be attempted.
#[must_use]
pub fn at_bottleneck(person: &PersonRecord, gd: &GameData) -> bool {
    at_great_perfection(person, gd) && person.tu_vi >= bar_cost(gd, person.realm_index) - 1e-6
}

/// Total Dao Do points earned by reaching `level` (excluding event grants).
#[must_use]
pub fn points_total(gd: &GameData, level: i64) -> i64 {
    let pts_birth = ladder_i64(gd, "pts_birth", 2);
    let mut total = pts_birth + level - 1;
    let count = realm_count(gd);
    let great_cfg = ladder_list(gd, "great_breakthrough_bonus");
    let small_cfg = ladder_list(gd, "small_breakthrough_bonus");

    for i in 0..count {
        if i > 0 && level >= band(gd, i as i64)[0] {
            let bonus = match great_cfg {
                Some(arr) => arr.get(i - 1).and_then(DataVal::as_i64).unwrap_or(0),
                None => DEFAULT_GREAT_BONUS.get(i - 1).copied().unwrap_or(0),
            };
            total += bonus;
        }
        let starts = stage_starts(gd, i as i64);
        for (s, start_lv) in starts.iter().enumerate() {
            if level >= *start_lv {
                let bonus = match small_cfg {
                    Some(rows) => rows
                        .get(i)
                        .and_then(DataVal::as_list)
                        .and_then(|row| row.get(s))
                        .and_then(DataVal::as_i64)
                        .unwrap_or(0),
                    None => DEFAULT_SMALL_BONUS
                        .get(i)
                        .and_then(|row| row.get(s))
                        .copied()
                        .unwrap_or(0),
                };
                total += bonus;
            }
        }
    }
    total
}

fn realm_climb_total(gd: &GameData, realm_idx: i64) -> f64 {
    let idx = realm_idx.max(0) as usize;
    if let Some((_, _, r)) = gd.realms.iter().nth(idx)
        && r.climb_total > 0.0
    {
        return r.climb_total;
    }
    DEFAULT_CLIMB_TOTALS
        .get(idx.min(DEFAULT_CLIMB_TOTALS.len() - 1))
        .copied()
        .unwrap_or(1025.0)
}

fn realm_climb_growth(gd: &GameData, realm_idx: i64) -> f64 {
    let idx = realm_idx.max(0) as usize;
    if let Some((_, _, r)) = gd.realms.iter().nth(idx)
        && r.climb_growth > 0.0
    {
        return r.climb_growth;
    }
    DEFAULT_CLIMB_GROWTH
        .get(idx.min(DEFAULT_CLIMB_GROWTH.len() - 1))
        .copied()
        .unwrap_or(3.0)
}

fn ladder_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.cultivation_realms_meta
        .sections
        .get("ladder")
        .and_then(|s| s.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

fn ladder_i64(gd: &GameData, key: &str, default: i64) -> i64 {
    gd.cultivation_realms_meta
        .sections
        .get("ladder")
        .and_then(|s| s.get(key))
        .and_then(DataVal::as_i64)
        .unwrap_or(default)
}

fn ladder_list<'a>(gd: &'a GameData, key: &str) -> Option<&'a [DataVal]> {
    gd.cultivation_realms_meta
        .sections
        .get("ladder")
        .and_then(|s| s.get(key))
        .and_then(DataVal::as_list)
}

fn round_3sf(x: f64) -> f64 {
    if x <= 0.0 || !x.is_finite() {
        return 0.0;
    }
    let e = gmath::floori(gmath::ln(x) / gmath::ln(10.0));
    let scale = gmath::pow(10.0, (e - 2) as f64);
    gmath::roundf(x / scale) * scale
}

/// Converts raw Elo (`base + offset`) into v1's displayed log-linear power number (`>= 1`,
/// rounded to 3 significant figures), matching `RatingLadder.power_number` (`rating_ladder.gd:225-247`).
/// Uses `gd.combat_rankings.anchors` and `gd.realms[*].power_base` with live defaults when empty.
#[must_use]
pub fn rating_power_number(gd: &GameData, rating: f64) -> i64 {
    if !rating.is_finite() {
        return 1;
    }
    let anchors: &[f64] = if gd.combat_rankings.anchors.len() >= 2 {
        &gd.combat_rankings.anchors
    } else {
        &DEFAULT_RATING_ANCHORS
    };
    let n = anchors.len();
    let realm_bases: Vec<f64> = gd.realms.iter().map(|(_, _, r)| r.power_base).collect();
    let power_bases: &[f64] = if realm_bases.len() >= n
        && realm_bases
            .iter()
            .take(n)
            .all(|&b| b.is_finite() && b > 0.0)
    {
        &realm_bases
    } else {
        &DEFAULT_POWER_BASES
    };
    if power_bases.len() < n {
        return 1;
    }
    let mut rs = 0_usize;
    for r in (0..=(n - 2)).rev() {
        if anchors[r] <= rating {
            rs = r;
            break;
        }
    }
    let denom = anchors[rs + 1] - anchors[rs];
    if !denom.is_finite() || gmath::is_zero_approx(denom) {
        return 1;
    }
    let exp = ((rating - anchors[rs]) / denom).clamp(-30.0, 12.0);
    let raw = power_bases[rs] * gmath::pow(10.0, exp);
    gmath::roundf(round_3sf(raw)).max(1.0) as i64
}
