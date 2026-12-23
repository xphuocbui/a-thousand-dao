//! Deterministic sorting wrappers ensuring explicit tie handling.

use std::cmp::Ordering;

/// Stable sort asserting no adjacent ties remain in debug builds.
pub fn by_total<T>(slice: &mut [T], mut cmp: impl FnMut(&T, &T) -> Ordering) {
    slice.sort_by(|a, b| cmp(a, b));
    debug_assert!(
        slice
            .windows(2)
            .all(|w| cmp(&w[0], &w[1]) != Ordering::Equal),
        "gsort::by_total detected an unresolved tie"
    );
}
