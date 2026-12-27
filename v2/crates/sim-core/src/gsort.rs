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

/// Splits an entity ID string into its non-digit prefix, first digit run, and remainder.
fn split_id_parts(id: &str) -> (&str, &str, &str) {
    let start = id.find(|c: char| c.is_ascii_digit()).unwrap_or(id.len());
    let (prefix, tail) = id.split_at(start);
    let end = tail
        .find(|c: char| !c.is_ascii_digit())
        .unwrap_or(tail.len());
    let (digits, rest) = tail.split_at(end);
    (prefix, digits, rest)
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
/// then compare the numeric value (missing digits treated as `0`). Anything after the
/// digits only breaks ties, compared the same way (`"p9_sub1" < "p9_sub10" < "p10"`).
#[must_use]
pub fn cmp_id_str_numeric(a: &str, b: &str) -> Ordering {
    let (orig_a, orig_b) = (a, b);
    let (mut a, mut b) = (a, b);
    loop {
        let (prefix_a, digits_a, rest_a) = split_id_parts(a);
        let (prefix_b, digits_b, rest_b) = split_id_parts(b);
        let ord = prefix_a
            .cmp(prefix_b)
            .then_with(|| cmp_digits_numeric(digits_a, digits_b));
        if ord != Ordering::Equal {
            return ord;
        }
        if rest_a.is_empty() && rest_b.is_empty() {
            return orig_a.cmp(orig_b);
        }
        (a, b) = (rest_a, rest_b);
    }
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

    #[test]
    fn numeric_ordering_uses_suffix_only_as_tiebreak() {
        let mut ids = vec!["p10", "p9_sub10", "p9", "p9_sub2", "p9_sub1"];
        by_total(&mut ids, |a, b| cmp_id_str_numeric(a, b));
        assert_eq!(ids, vec!["p9", "p9_sub1", "p9_sub2", "p9_sub10", "p10"]);

        // Raw-string tiebreaker guarantees a strict total order for zero-padded or bare forms.
        assert_eq!(cmp_id_str_numeric("p", "p0"), Ordering::Less);
        assert_eq!(cmp_id_str_numeric("p02", "p2"), Ordering::Less);
        let mut equiv = vec!["p2", "p0", "p02", "p"];
        by_total(&mut equiv, |a, b| cmp_id_str_numeric(a, b));
        assert_eq!(equiv, vec!["p", "p0", "p02", "p2"]);
    }
}
