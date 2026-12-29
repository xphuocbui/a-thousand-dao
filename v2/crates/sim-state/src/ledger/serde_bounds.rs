//! Streaming bounded deserializer for [`super::paged::PagedBalances`] in [`super::MoneyLedger`].
//!
//! Accepts both legacy dense `f64` sequences (`[0.0, 100.0, ...]`) and sparse index maps
//! (`{ "1000000": 100.0 }` or integer-keyed maps), enforcing `index <= MAX_TABLE_ID`,
//! zero duplicate map keys, and `O(live_pages)` allocation without preallocating dense arrays.

use std::collections::BTreeSet;

use serde::de::{Deserialize, Deserializer, Error as DeError, MapAccess, SeqAccess, Visitor};
use sim_core::MAX_TABLE_ID;

use super::paged::PagedBalances;

/// Canonical non-negative balance index key parsed from either a MessagePack integer or a
/// canonical base-10 decimal string (`"0"` or `[1-9][0-9]*`, no leading zeros or signs).
struct BalanceIndexKey(usize);

impl<'de> Deserialize<'de> for BalanceIndexKey {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        struct KeyVisitor;

        impl Visitor<'_> for KeyVisitor {
            type Value = BalanceIndexKey;

            fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str("canonical balance index (u32 or base-10 string in 0..=MAX_TABLE_ID)")
            }

            fn visit_u64<E: DeError>(self, v: u64) -> Result<Self::Value, E> {
                if v > u64::from(MAX_TABLE_ID) {
                    return Err(E::custom(format!(
                        "ledger balance index {v} exceeds {MAX_TABLE_ID}"
                    )));
                }
                Ok(BalanceIndexKey(v as usize))
            }

            fn visit_i64<E: DeError>(self, v: i64) -> Result<Self::Value, E> {
                let Ok(u) = u64::try_from(v) else {
                    return Err(E::custom(format!("negative ledger balance index {v}")));
                };
                self.visit_u64(u)
            }

            fn visit_str<E: DeError>(self, s: &str) -> Result<Self::Value, E> {
                let bytes = s.as_bytes();
                if bytes.is_empty() || bytes.len() > 10 {
                    return Err(E::custom(format!("invalid ledger balance key '{s}'")));
                }
                if bytes.len() > 1 && bytes[0] == b'0' {
                    return Err(E::custom(format!(
                        "non-canonical leading-zero ledger balance key '{s}'"
                    )));
                }
                let mut acc: u64 = 0;
                for &b in bytes {
                    let d = b.wrapping_sub(b'0');
                    if d > 9 {
                        return Err(E::custom(format!("invalid ledger balance key '{s}'")));
                    }
                    acc = acc * 10 + u64::from(d);
                }
                self.visit_u64(acc)
            }
        }

        deserializer.deserialize_any(KeyVisitor)
    }
}

/// Deserializes a [`PagedBalances`] from either a legacy dense `f64` sequence or a sparse
/// `{ index: balance }` map while enforcing `index <= MAX_TABLE_ID` without dense allocation.
pub(super) fn deserialize_bounded_balances<'de, D>(
    deserializer: D,
) -> Result<PagedBalances, D::Error>
where
    D: Deserializer<'de>,
{
    struct BoundedBalanceVisitor;

    impl<'de> Visitor<'de> for BoundedBalanceVisitor {
        type Value = PagedBalances;

        fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
            f.write_str("bounded sequence or sparse map of f64 ledger balances")
        }

        fn visit_seq<A>(self, mut seq: A) -> Result<Self::Value, A::Error>
        where
            A: SeqAccess<'de>,
        {
            let max_len = (MAX_TABLE_ID as usize).saturating_add(1);
            let hint = seq.size_hint().unwrap_or(0);
            if hint > max_len {
                return Err(DeError::custom(format!(
                    "ledger balance vector length hint {hint} exceeds {max_len}"
                )));
            }
            let mut out = PagedBalances::new();
            let mut idx: usize = 0;
            while let Some(v) = seq.next_element::<f64>()? {
                if idx >= max_len {
                    return Err(DeError::custom(format!(
                        "ledger balance vector exceeds max length {max_len}"
                    )));
                }
                out.set(idx, v);
                idx += 1;
            }
            Ok(out)
        }

        fn visit_map<A>(self, mut map: A) -> Result<Self::Value, A::Error>
        where
            A: MapAccess<'de>,
        {
            let max_len = (MAX_TABLE_ID as usize).saturating_add(1);
            let hint = map.size_hint().unwrap_or(0);
            if hint > max_len {
                return Err(DeError::custom(format!(
                    "ledger balance map length hint {hint} exceeds {max_len}"
                )));
            }
            let mut out = PagedBalances::new();
            let mut seen_zero: BTreeSet<usize> = BTreeSet::new();
            while let Some((BalanceIndexKey(idx), val)) =
                map.next_entry::<BalanceIndexKey, f64>()?
            {
                if out.get(idx) != 0.0 || seen_zero.contains(&idx) {
                    return Err(DeError::custom(format!(
                        "duplicate ledger balance key {idx}"
                    )));
                }
                if val == 0.0 {
                    seen_zero.insert(idx);
                } else {
                    out.set(idx, val);
                }
            }
            Ok(out)
        }
    }

    deserializer.deserialize_any(BoundedBalanceVisitor)
}

#[cfg(test)]
mod tests {
    use serde::de::value::Error as ValError;
    use serde::de::{Deserializer, SeqAccess, Visitor};

    use super::*;

    struct HugeHintSeq {
        hint: usize,
    }

    impl<'de> SeqAccess<'de> for HugeHintSeq {
        type Error = ValError;

        fn next_element_seed<T>(&mut self, _seed: T) -> Result<Option<T::Value>, Self::Error>
        where
            T: serde::de::DeserializeSeed<'de>,
        {
            Ok(None)
        }

        fn size_hint(&self) -> Option<usize> {
            Some(self.hint)
        }
    }

    struct HugeHintDe {
        hint: usize,
    }

    impl<'de> Deserializer<'de> for HugeHintDe {
        type Error = ValError;

        fn deserialize_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Self::Error> {
            self.deserialize_seq(visitor)
        }

        fn deserialize_seq<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Self::Error> {
            visitor.visit_seq(HugeHintSeq { hint: self.hint })
        }

        serde::forward_to_deserialize_any! {
            bool i8 i16 i32 i64 i128 u8 u16 u32 u64 u128 f32 f64 char str string
            bytes byte_buf option unit unit_struct newtype_struct tuple
            tuple_struct map struct enum identifier ignored_any
        }
    }

    #[test]
    fn rejects_oversized_balance_vector_hint_without_allocating() {
        let too_big = (MAX_TABLE_ID as usize).saturating_add(2);
        let err = deserialize_bounded_balances(HugeHintDe { hint: too_big }).expect_err("over cap");
        assert!(err.to_string().contains("exceeds"), "{err}");

        let ok = deserialize_bounded_balances(HugeHintDe { hint: 8 }).expect("small hint ok");
        assert_eq!(ok.allocated_pages(), 0);
    }

    #[test]
    fn sparse_map_deserializer_rejects_bad_keys_and_duplicates() {
        let ok: PagedBalances = serde_json::from_str(r#"{"1000000": 42.5}"#).expect("sparse ok");
        assert_eq!(ok.get(1_000_000), 42.5);
        assert_eq!(ok.allocated_pages(), 1);

        assert!(serde_json::from_str::<PagedBalances>(r#"{"01": 5.0}"#).is_err());
        assert!(
            serde_json::from_str::<PagedBalances>(&format!(r#"{{"{}": 1.0}}"#, MAX_TABLE_ID + 1))
                .is_err()
        );
        assert!(serde_json::from_str::<PagedBalances>(r#"{"5": 1.0, "5": 2.0}"#).is_err());
        assert!(serde_json::from_str::<PagedBalances>(r#"{"5": 0.0, "5": 2.0}"#).is_err());
    }
}
