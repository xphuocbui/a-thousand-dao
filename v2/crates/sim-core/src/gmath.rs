//! Cross-platform deterministic math backed by pure-Rust `libm`.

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

/// Natural logarithm using `libm::log`.
#[must_use]
pub fn ln(x: f64) -> f64 {
    libm::log(x)
}
