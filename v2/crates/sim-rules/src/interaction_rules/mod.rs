//! Pure social interaction formulas hoisted out of `sim-story` (unties legacy DAG knot #3).

use sim_core::gmath;
use sim_data::PersonRecord;

/// Default attitude band thresholds matching `dialogue_voice.gd` & `npc_interactions.json`.
pub const DEFAULT_ATTITUDE_BANDS: &[(i64, &str)] = &[
    (-100, "hostile"),
    (-29, "cold"),
    (-9, "neutral"),
    (10, "warm"),
    (30, "friendly"),
    (60, "close"),
];

/// Canonical ordering of attitude bands from most hostile (`0`) to closest (`5`).
const BAND_ORDER: &[&str] = &["hostile", "cold", "neutral", "warm", "friendly", "close"];

/// Result of [`haggle_prices`].
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct HagglePrices {
    /// Final buy price charged to buyer (strictly `> sell`).
    pub buy: i64,
    /// Final sell price paid to seller (strictly `< buy`).
    pub sell: i64,
}

/// Maps integer `attitude` to its band name using custom thresholds or [`DEFAULT_ATTITUDE_BANDS`].
#[must_use]
pub fn attitude_band<'a>(attitude: i64, custom_bands: Option<&'a [(i64, &'a str)]>) -> &'a str {
    let bands = custom_bands.unwrap_or(DEFAULT_ATTITUDE_BANDS);
    if bands.is_empty() {
        return "neutral";
    }
    let mut chosen = bands[0].1;
    for &(threshold, label) in bands {
        if attitude >= threshold {
            chosen = label;
        }
    }
    chosen
}

/// Numeric rank (`0..=5`) for an attitude band label, or `None` when `band` is unknown.
#[must_use]
pub fn try_band_rank(band: &str) -> Option<usize> {
    BAND_ORDER.iter().position(|&b| b == band)
}

/// Numeric rank (`0..=5`) for an attitude band label (defaults to `2` for legacy callers;
/// prefer [`try_band_rank`] so unknown bands are rejected).
#[deprecated(
    note = "use try_band_rank so unknown attitude bands are not silently defaulted to neutral"
)]
#[must_use]
pub fn band_rank(band: &str) -> usize {
    try_band_rank(band).unwrap_or(2)
}

/// Multiplier and clamping options for [`haggle_prices`].
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct HaggleOptions {
    /// Buy price multiplier when haggled (default `0.90`).
    pub buy_mult: f64,
    /// Sell price multiplier when haggled (default `1.05`).
    pub sell_mult: f64,
    /// Floor clamp on buy price (`<= 1` disables).
    pub min_buy_floor: i64,
    /// Ceiling clamp on sell price (`< 1` disables).
    pub max_sell_ceil: i64,
    /// When `true`, skips haggle multipliers completely (raw goods / `linh_thach_khoang`).
    pub exempt: bool,
}

impl Default for HaggleOptions {
    fn default() -> Self {
        Self {
            buy_mult: 0.90,
            sell_mult: 1.05,
            min_buy_floor: 1,
            max_sell_ceil: -1,
            exempt: false,
        }
    }
}

/// Pure haggle price computation with strict no-arbitrage clamp (`buy > sell`).
///
/// Mirrors `interaction_rules.gd:398-427`:
/// - When `opts.exempt` is `true`, returns `(max(1, base_buy), max(1, base_sell))` untouched.
/// - When `haggled` is `true`, applies `ceil(base_buy * buy_mult - 1e-6)` and
///   `floor(base_sell * sell_mult + 1e-6)` clamped by `min_buy_floor` / `max_sell_ceil`.
/// - Always guarantees `buy > sell` (never permits buy-low sell-high arbitrage).
#[must_use]
pub fn haggle_prices(
    base_buy: i64,
    base_sell: i64,
    haggled: bool,
    opts: HaggleOptions,
) -> HagglePrices {
    let mut buy = base_buy.max(1);
    let mut sell = base_sell.max(1);
    if opts.exempt {
        return HagglePrices { buy, sell };
    }
    if haggled {
        buy = gmath::ceili((base_buy as f64) * opts.buy_mult - 1e-6).max(1);
        sell = gmath::floori((base_sell as f64) * opts.sell_mult + 1e-6).max(1);
        if opts.min_buy_floor > 1 {
            buy = buy.max(opts.min_buy_floor);
        }
        if opts.max_sell_ceil >= 1 {
            sell = sell.min(opts.max_sell_ceil);
        }
    }
    if sell >= buy {
        sell = (buy - 1).max(1);
        if sell >= buy {
            buy = sell + 1;
        }
    }
    HagglePrices { buy, sell }
}

/// Returns `true` when `a` and `b` share a kin tie or parent/child relationship.
#[must_use]
pub fn shares_kin_relation(
    a_id: &str,
    a_rec: &PersonRecord,
    b_id: &str,
    b_rec: &PersonRecord,
    has_kin_pin: bool,
    a_children: &[String],
    b_children: &[String],
) -> bool {
    if a_id.is_empty() || b_id.is_empty() || a_id == b_id {
        return false;
    }
    if has_kin_pin {
        return true;
    }
    if a_children.iter().any(|c| c == b_id) || b_children.iter().any(|c| c == a_id) {
        return true;
    }
    a_rec.parent_id.as_deref() == Some(b_id)
        || b_rec.parent_id.as_deref() == Some(a_id)
        || a_rec.co_parent_id.as_deref() == Some(b_id)
        || b_rec.co_parent_id.as_deref() == Some(a_id)
}

/// Returns `true` when `a` and `b` share a `su_do` (master-disciple) relationship in either direction.
#[must_use]
pub fn shares_su_do_relation(
    a_id: &str,
    a_rec: &PersonRecord,
    b_id: &str,
    b_rec: &PersonRecord,
    has_su_do_pin: bool,
    a_master: Option<&str>,
    b_master: Option<&str>,
) -> bool {
    if a_id.is_empty() || b_id.is_empty() || a_id == b_id {
        return false;
    }
    if has_su_do_pin {
        return true;
    }
    if a_master == Some(b_id) || b_master == Some(a_id) {
        return true;
    }
    a_rec.master_id.as_deref() == Some(b_id) || b_rec.master_id.as_deref() == Some(a_id)
}

/// Classifies an item into `"treasure"`, `"better"`, or `"common"` relative to `median_rarity`.
#[must_use]
pub fn trade_item_tier(kind: &str, rarity: i64, median_rarity: f64) -> &'static str {
    if kind == "treasure" || rarity >= 5 {
        "treasure"
    } else if (rarity as f64) > median_rarity {
        "better"
    } else {
        "common"
    }
}

/// Returns `true` when `current_band` unlocks trading items of `required_band`.
#[must_use]
pub fn can_trade_item(current_band: &str, required_band: &str) -> bool {
    matches!(
        (try_band_rank(current_band), try_band_rank(required_band)),
        (Some(rank), Some(req)) if rank >= 2 && rank >= req
    )
}
