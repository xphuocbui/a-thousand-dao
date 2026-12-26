//! Cross-platform deterministic math backed by pure-Rust `libm`.
//!
//! Avoids platform-specific `f64`/`f32` libm calls so native and `wasm32`
//! builds produce bit-identical results.

/// Godot's `CMP_EPSILON` threshold (`0.00001`).
pub const CMP_EPSILON: f64 = 0.00001;
/// Godot's `CMP_EPSILON` threshold in `f32` precision (`0.00001`).
pub const CMP_EPSILON_F32: f32 = 0.00001;

/// Raises `base` to `exp` using `libm::pow`.
#[must_use]
pub fn pow(base: f64, exp: f64) -> f64 {
    libm::pow(base, exp)
}

/// Exponential using `libm::exp`.
#[must_use]
pub fn exp(x: f64) -> f64 {
    libm::exp(x)
}

/// Base-2 exponential using `libm::exp2`.
#[must_use]
pub fn exp2(x: f64) -> f64 {
    libm::exp2(x)
}

/// Natural logarithm using `libm::log`.
#[must_use]
pub fn ln(x: f64) -> f64 {
    libm::log(x)
}

/// Alias for [`ln`] matching GDScript's `log(x)`.
#[must_use]
pub fn log(x: f64) -> f64 {
    libm::log(x)
}

/// Base-2 logarithm using `libm::log2`.
#[must_use]
pub fn log2(x: f64) -> f64 {
    libm::log2(x)
}

/// Base-10 logarithm using `libm::log10`.
#[must_use]
pub fn log10(x: f64) -> f64 {
    libm::log10(x)
}

/// Sine using `libm::sin`.
#[must_use]
pub fn sin(x: f64) -> f64 {
    libm::sin(x)
}

/// Cosine using `libm::cos`.
#[must_use]
pub fn cos(x: f64) -> f64 {
    libm::cos(x)
}

/// Tangent using `libm::tan`.
#[must_use]
pub fn tan(x: f64) -> f64 {
    libm::tan(x)
}

/// Two-argument arctangent using `libm::atan2`.
#[must_use]
pub fn atan2(y: f64, x: f64) -> f64 {
    libm::atan2(y, x)
}

/// Hyperbolic tangent using `libm::tanh`.
#[must_use]
pub fn tanh(x: f64) -> f64 {
    libm::tanh(x)
}

/// Square root using `libm::sqrt`.
#[must_use]
pub fn sqrt(x: f64) -> f64 {
    libm::sqrt(x)
}

/// Scales an `f32` significand by `2^exp` using `libm::ldexpf`.
#[must_use]
pub fn ldexpf(x: f32, exp: i32) -> f32 {
    libm::ldexpf(x, exp)
}

/// Single-precision cosine using `libm::cosf`.
#[must_use]
pub fn cosf(x: f32) -> f32 {
    libm::cosf(x)
}

/// Single-precision natural logarithm using `libm::logf`.
#[must_use]
pub fn logf(x: f32) -> f32 {
    libm::logf(x)
}

/// Single-precision square root using `libm::sqrtf`.
#[must_use]
pub fn sqrtf(x: f32) -> f32 {
    libm::sqrtf(x)
}

/// Floor using `libm::floor`.
#[must_use]
pub fn floor(x: f64) -> f64 {
    libm::floor(x)
}

/// Ceiling using `libm::ceil`.
#[must_use]
pub fn ceil(x: f64) -> f64 {
    libm::ceil(x)
}

/// Rounds half away from zero using `libm::round`, matching Godot's `roundf`.
#[must_use]
pub fn round(x: f64) -> f64 {
    libm::round(x)
}

/// Rounds half away from zero using `libm::round`, matching Godot's `roundf`.
#[must_use]
pub fn roundf(x: f64) -> f64 {
    libm::round(x)
}

/// Truncates `x` toward zero to `i64`, matching GDScript `int(x)`.
#[must_use]
pub fn to_int(x: f64) -> i64 {
    x as i64
}

/// Floor to integer, matching Godot's `floori`.
#[must_use]
pub fn floori(x: f64) -> i64 {
    libm::floor(x) as i64
}

/// Ceiling to integer, matching Godot's `ceili`.
#[must_use]
pub fn ceili(x: f64) -> i64 {
    libm::ceil(x) as i64
}

/// Converts seconds to whole milliseconds: `floor(sec * 1000.0 + 0.5)`.
///
/// Matches `CombatConstants.ms(sec)` verbatim.
#[must_use]
pub fn ms(sec: f64) -> i64 {
    floori(sec * 1000.0 + 0.5)
}

/// Positive integer modulo matching GDScript's `posmod(a, b)`.
///
/// Returns `0` when `y == 0` to stay panic-free (`i64::MIN % -1` is also `0`).
#[must_use]
pub fn posmod(x: i64, y: i64) -> i64 {
    let mut value = x.checked_rem(y).unwrap_or(0);
    if (value < 0 && y > 0) || (value > 0 && y < 0) {
        value += y;
    }
    value
}

/// Positive floating-point modulo matching GDScript's `fposmod(x, y)`.
#[must_use]
pub fn fposmod(x: f64, y: f64) -> f64 {
    if y == 0.0 {
        return f64::NAN;
    }
    let mut value = libm::fmod(x, y);
    if (value < 0.0 && y > 0.0) || (value > 0.0 && y < 0.0) {
        value += y;
    }
    norm_zero(value)
}

/// Snaps `x` to the nearest multiple of `step`, matching Godot's `snappedf`.
#[must_use]
pub fn snappedf(x: f64, step: f64) -> f64 {
    if step != 0.0 {
        libm::floor(x / step + 0.5) * step
    } else {
        x
    }
}

/// Returns `true` when `|x| < CMP_EPSILON`, matching Godot's `is_zero_approx`.
#[must_use]
pub fn is_zero_approx(x: f64) -> bool {
    x.abs() < CMP_EPSILON
}

/// Normalizes `-0.0` to `+0.0`.
#[must_use]
pub fn norm_zero(x: f64) -> f64 {
    if x == 0.0 { 0.0 } else { x }
}

/// Clamps `x` to `[min(lo, hi), max(lo, hi)]` without panicking if bounds are unordered.
#[must_use]
pub fn clamp_f64(x: f64, lo: f64, hi: f64) -> f64 {
    let (lo, hi) = if lo > hi { (hi, lo) } else { (lo, hi) };
    if x < lo {
        lo
    } else if x > hi {
        hi
    } else {
        x
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn posmod_never_panics_and_follows_divisor_sign() {
        assert_eq!(posmod(i64::MIN, -1), 0);
        assert_eq!(posmod(7, 0), 0);
        assert_eq!(posmod(-1, 4), 3);
        assert_eq!(posmod(1, -4), -3);
        assert_eq!(posmod(i64::MIN, i64::MAX), i64::MAX - 1);
    }
}
