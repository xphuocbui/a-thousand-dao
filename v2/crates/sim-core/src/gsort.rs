//! Deterministic sorting wrappers and entity ID comparators.

use std::cmp::Ordering;

use crate::ids::IdKey;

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

/// Stable sort allowing explicit equal elements without asserting uniqueness.
pub fn by_stable<T>(slice: &mut [T], cmp: impl FnMut(&T, &T) -> Ordering) {
    slice.sort_by(cmp);
}

/// Lexicographic comparison on entity ID strings (`"p10" < "p100" < "p2"`).
#[must_use]
pub fn cmp_id_str_lex(a: &str, b: &str) -> Ordering {
    a.cmp(b)
}

/// Splits an entity ID string into its non-digit prefix and trailing digit slice.
fn split_id_prefix_digits(id: &str) -> (&str, &str) {
    let idx = id
        .bytes()
        .position(|b| b.is_ascii_digit())
        .unwrap_or(id.len());
    id.split_at(idx)
}

/// Compares decimal digit strings numerically without overflowing `u64`.
fn cmp_digits_numeric(a: &str, b: &str) -> Ordering {
    if a.is_empty() && b.is_empty() {
        return Ordering::Equal;
    }
    let at = a.trim_start_matches('0');
    let bt = b.trim_start_matches('0');
    let an = if at.is_empty() { "0" } else { at };
    let bn = if bt.is_empty() { "0" } else { bt };
    an.len().cmp(&bn.len()).then_with(|| an.cmp(bn))
}

/// Numeric comparison on entity ID strings (`"p2" < "p10" < "p100"`).
///
/// Matches the oracle rule: compare non-digit prefixes lexicographically first,
/// then compare the numeric suffix value (missing suffix treated as `0`).
#[must_use]
pub fn cmp_id_str_numeric(a: &str, b: &str) -> Ordering {
    let (pa, da) = split_id_prefix_digits(a);
    let (pb, db) = split_id_prefix_digits(b);
    pa.cmp(pb).then_with(|| cmp_digits_numeric(da, db))
}

/// Stable-sorts typed entity IDs in numeric order (`p2 < p10`).
pub fn by_id_numeric<T: IdKey>(slice: &mut [T]) {
    slice.sort_by(|a, b| a.cmp_numeric(*b));
}

/// Stable-sorts typed entity IDs in canonical lexicographic order (`p10 < p2`).
pub fn by_id_lex<T: IdKey>(slice: &mut [T]) {
    slice.sort_by(|a, b| a.cmp_lex(*b));
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn numeric_vs_lex_ordering() {
        let mut num = vec!["p2", "p10", "p100"];
        by_stable(&mut num, |a, b| cmp_id_str_numeric(a, b));
        assert_eq!(num, vec!["p2", "p10", "p100"]);

        let mut lex = vec!["p2", "p10", "p100"];
        by_stable(&mut lex, |a, b| cmp_id_str_lex(a, b));
        assert_eq!(lex, vec!["p10", "p100", "p2"]);
    }
}
