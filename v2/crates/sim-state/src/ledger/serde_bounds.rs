//! Streaming deserialize length cap for dense balance vectors in [`super::MoneyLedger`].

use serde::de::{Deserializer, Error as DeError, SeqAccess, Visitor};
use sim_core::MAX_TABLE_ID;

const MAX_PREALLOC_CAP: usize = 4_096;

/// Deserializes a dense `Vec<f64>` balance vector while enforcing `len <= MAX_TABLE_ID + 1`
/// and capping initial preallocation at `4_096` slots.
pub(super) fn deserialize_bounded_balance_vec<'de, D>(deserializer: D) -> Result<Vec<f64>, D::Error>
where
    D: Deserializer<'de>,
{
    struct BoundedBalanceVisitor;

    impl<'de> Visitor<'de> for BoundedBalanceVisitor {
        type Value = Vec<f64>;

        fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
            f.write_str("bounded sequence of f64 ledger balances")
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
            let mut out = Vec::with_capacity(hint.min(MAX_PREALLOC_CAP));
            while let Some(v) = seq.next_element::<f64>()? {
                if out.len() >= max_len {
                    return Err(DeError::custom(format!(
                        "ledger balance vector exceeds max length {max_len}"
                    )));
                }
                out.push(v);
            }
            Ok(out)
        }
    }

    deserializer.deserialize_seq(BoundedBalanceVisitor)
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
        let err =
            deserialize_bounded_balance_vec(HugeHintDe { hint: too_big }).expect_err("over cap");
        assert!(err.to_string().contains("exceeds"), "{err}");

        let ok = deserialize_bounded_balance_vec(HugeHintDe { hint: 8 }).expect("small hint ok");
        assert!(ok.is_empty());
    }
}
