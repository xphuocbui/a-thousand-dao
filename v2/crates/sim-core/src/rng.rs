//! Godot-compatible PCG32 pseudo-random number generator skeleton.
//!
//! Wave 1 locks golden vectors (10k draws + post-call `state`) against Godot's
//! `pcg32.hpp` implementation.

/// Fixed odd increment matching Godot's `PCG_DEFAULT_INC_64`.
const DEFAULT_INC: u64 = 1_442_695_040_888_963_407;
/// Standard PCG64 multiplier.
const MULTIPLIER: u64 = 6_364_136_223_846_793_005;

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

    /// Returns a 32-bit FNV-1a keyed stream derived from `base_seed` and `key`.
    #[must_use]
    pub fn keyed(base_seed: u64, key: &str) -> Self {
        let mut hash: u32 = 0x811c_9dc5;
        for byte in key.as_bytes() {
            hash ^= u32::from(*byte);
            hash = hash.wrapping_mul(0x0100_0193);
        }
        Self::from_seed(base_seed ^ u64::from(hash))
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
}
