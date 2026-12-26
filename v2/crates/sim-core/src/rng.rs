//! Godot-compatible PCG32 pseudo-random number generator and FNV-1a stream keys.
//!
//! Matches Godot 4.7.1's `RandomNumberGenerator` / `RandomPCG` (`pcg32.hpp`
//! fixed `(DEFAULT_INC << 1) | 1`, `randi`, `randf`, `randi_range`,
//! `randf_range`, `randfn`) and ADR-0002's 32-bit FNV-1a keyed streams.

use crate::gmath;

/// Fixed odd increment matching Godot's `PCG_DEFAULT_INC_64`.
const DEFAULT_INC: u64 = 1_442_695_040_888_963_407;
/// Standard PCG64 multiplier.
const MULTIPLIER: u64 = 6_364_136_223_846_793_005;
/// `TAU` cast to `f32`, matching Godot's `(float)Math::TAU` in `RandomPCG::randfn`.
const TAU_F32: f32 = std::f64::consts::TAU as f32;

/// 32-bit FNV-1a offset basis matching `RngUtils.stable_hash`.
pub const FNV1A_32_OFFSET_BASIS: u32 = 0x811c_9dc5;
/// 32-bit FNV-1a prime matching `RngUtils.stable_hash`.
pub const FNV1A_32_PRIME: u32 = 0x0100_0193;

/// 64-bit FNV-1a offset basis for extended deterministic stream keys.
pub const FNV1A_64_OFFSET_BASIS: u64 = 0xcbf2_9ce4_8422_2325;
/// 64-bit FNV-1a prime for extended deterministic stream keys.
pub const FNV1A_64_PRIME: u64 = 0x0000_0100_0000_01b3;

/// Computes the 32-bit FNV-1a hash of raw bytes.
#[must_use]
pub const fn fnv1a_32(bytes: &[u8]) -> u32 {
    fnv1a_32_continue(FNV1A_32_OFFSET_BASIS, bytes)
}

/// Continues an existing 32-bit FNV-1a hash state with additional bytes.
#[must_use]
pub const fn fnv1a_32_continue(mut hash: u32, bytes: &[u8]) -> u32 {
    let mut i = 0;
    while i < bytes.len() {
        hash ^= bytes[i] as u32;
        hash = hash.wrapping_mul(FNV1A_32_PRIME);
        i += 1;
    }
    hash
}

/// Computes the 32-bit FNV-1a hash of a UTF-8 string slice.
#[must_use]
pub const fn fnv1a_32_str(s: &str) -> u32 {
    fnv1a_32(s.as_bytes())
}

/// Computes the 64-bit FNV-1a hash of raw bytes.
#[must_use]
pub const fn fnv1a_64(bytes: &[u8]) -> u64 {
    fnv1a_64_continue(FNV1A_64_OFFSET_BASIS, bytes)
}

/// Continues an existing 64-bit FNV-1a hash state with additional bytes.
#[must_use]
pub const fn fnv1a_64_continue(mut hash: u64, bytes: &[u8]) -> u64 {
    let mut i = 0;
    while i < bytes.len() {
        hash ^= bytes[i] as u64;
        hash = hash.wrapping_mul(FNV1A_64_PRIME);
        i += 1;
    }
    hash
}

/// Computes the 64-bit FNV-1a hash of a UTF-8 string slice.
#[must_use]
pub const fn fnv1a_64_str(s: &str) -> u64 {
    fnv1a_64(s.as_bytes())
}

/// Deterministic PCG32 generator with explicit serialized state.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct GodotPcg32 {
    state: u64,
    inc: u64,
}

impl GodotPcg32 {
    /// Initializes a stream using Godot's default increment sequence.
    #[must_use]
    pub fn from_seed(seed: u64) -> Self {
        let mut rng = Self {
            state: 0,
            inc: (DEFAULT_INC << 1) | 1,
        };
        let _ = rng.next_u32();
        rng.state = rng.state.wrapping_add(seed);
        let _ = rng.next_u32();
        rng
    }

    /// Restores a generator from raw `(state, inc)` registers.
    #[must_use]
    pub const fn from_raw(state: u64, inc: u64) -> Self {
        Self {
            state,
            inc: inc | 1,
        }
    }

    /// Current internal 64-bit state register.
    #[must_use]
    pub const fn state(self) -> u64 {
        self.state
    }

    /// Current odd increment register.
    #[must_use]
    pub const fn inc(self) -> u64 {
        self.inc
    }

    /// Advances the generator and returns the next 32-bit output word.
    pub fn next_u32(&mut self) -> u32 {
        let oldstate = self.state;
        self.state = oldstate.wrapping_mul(MULTIPLIER).wrapping_add(self.inc);
        let xorshifted = (((oldstate >> 18) ^ oldstate) >> 27) as u32;
        let rot = (oldstate >> 59) as u32;
        xorshifted.rotate_right(rot)
    }

    /// Returns the next unsigned 32-bit integer, matching Godot's `randi()`.
    pub fn randi(&mut self) -> u32 {
        self.next_u32()
    }

    /// Returns a uniformly distributed `u32` in `0..bounds`, matching `RandomPCG::rand`.
    ///
    /// Returns `0` when `bounds == 0`.
    pub fn rand_bounded(&mut self, bounds: u32) -> u32 {
        if bounds == 0 {
            return 0;
        }
        let threshold = bounds.wrapping_neg() % bounds;
        loop {
            let r = self.next_u32();
            if r >= threshold {
                return r % bounds;
            }
        }
    }

    /// Returns a uniformly distributed integer in the inclusive range `[from, to]`.
    ///
    /// Matches Godot's `RandomNumberGenerator.randi_range(from, to)`.
    pub fn randi_range(&mut self, from: i32, to: i32) -> i32 {
        if from == to {
            return from;
        }
        let (lo, hi) = if from < to { (from, to) } else { (to, from) };
        let span = i64::from(hi) - i64::from(lo) + 1;
        if span >= (1_i64 << 32) {
            return self.next_u32() as i32;
        }
        let offset = self.rand_bounded(span as u32);
        lo.wrapping_add(offset as i32)
    }

    /// Returns a float in `[0.0, 1.0]` (inclusive), bit-identical to Godot's `RandomPCG::randf()`.
    ///
    /// Draws `proto_exp_offset` first (returning `0.0` immediately on zero), then draws
    /// the significand word with top and bottom bits forced to `1`. For the 64 largest odd
    /// significands (`0xFFFF_FF81..=0xFFFF_FFFF`) with `leading_zeros() == 0`, IEEE-754
    /// single-precision rounding yields `1.0_f32`, so callers must not assume `< 1.0`
    /// without clamping.
    pub fn randf(&mut self) -> f32 {
        let proto_exp_offset = self.next_u32();
        if proto_exp_offset == 0 {
            return 0.0;
        }
        let sig = self.next_u32() | 0x8000_0001;
        let exp = -32 - (proto_exp_offset.leading_zeros() as i32);
        gmath::ldexpf(sig as f32, exp)
    }

    /// Returns a float in `[from, to]`, matching Godot's `RandomPCG::random(float, float)`.
    pub fn randf_range(&mut self, from: f32, to: f32) -> f32 {
        self.randf() * (to - from) + from
    }

    /// Returns a normally distributed sample using Box-Muller, matching Godot's `RandomPCG::randfn`.
    pub fn randfn(&mut self, mean: f32, deviation: f32) -> f32 {
        let mut temp = self.randf();
        if temp < gmath::CMP_EPSILON_F32 {
            temp += gmath::CMP_EPSILON_F32;
        }
        let u2 = self.randf();
        let cosine = gmath::cosf(TAU_F32 * u2);
        let radius = gmath::sqrt(-2.0 * f64::from(gmath::logf(temp)));
        (f64::from(mean) + f64::from(deviation) * (f64::from(cosine) * radius)) as f32
    }

    /// Returns a 32-bit FNV-1a keyed stream derived from `base_seed` and `key`.
    #[must_use]
    pub fn keyed(base_seed: u64, key: &str) -> Self {
        Self::from_seed(base_seed ^ u64::from(fnv1a_32_str(key)))
    }

    /// Returns a stream seeded solely from `fnv1a_32_str(key)`, matching `RngUtils.keyed_rng`.
    #[must_use]
    pub fn keyed_str(key: &str) -> Self {
        Self::from_seed(u64::from(fnv1a_32_str(key)))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn same_seed_is_deterministic() {
        let mut a = GodotPcg32::from_seed(42);
        let mut b = GodotPcg32::from_seed(42);
        for _ in 0..64 {
            assert_eq!(a.next_u32(), b.next_u32());
        }
        assert_eq!(a.state(), b.state());
    }

    #[test]
    fn fnv1a_matches_empty_basis() {
        assert_eq!(fnv1a_32_str(""), FNV1A_32_OFFSET_BASIS);
        assert_eq!(fnv1a_64_str(""), FNV1A_64_OFFSET_BASIS);
    }

    #[test]
    fn randi_range_handles_degenerate_and_swapped_bounds() {
        let mut a = GodotPcg32::from_seed(7);
        assert_eq!(a.randi_range(5, 5), 5);
        let mut b = GodotPcg32::from_seed(7);
        assert_eq!(a.randi_range(10, -10), b.randi_range(-10, 10));
    }
}
