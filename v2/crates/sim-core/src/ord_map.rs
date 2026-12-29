//! Insertion-ordered map wrapper backed by [`FxBuildHasher`], exposing `shift_remove` and `retain`.

use std::hash::Hash;

use indexmap::IndexMap;
use rustc_hash::FxBuildHasher;
use serde::{Deserialize, Serialize};

/// Deterministic map preserving insertion order across mutation and serde.
///
/// Backed by [`IndexMap`] with [`FxBuildHasher`] (deterministic, zero-entropy fast hash).
/// [`PartialEq`] is order-sensitive (keys, values, and insertion order must all match);
/// use [`Self::eq_unordered`] when only key-value equality is desired.
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(transparent)]
pub struct OrdMap<K: Eq + Hash, V>(IndexMap<K, V, FxBuildHasher>);

impl<K: Eq + Hash, V: PartialEq> PartialEq for OrdMap<K, V> {
    fn eq(&self, other: &Self) -> bool {
        self.eq_ordered(other)
    }
}

impl<K: Eq + Hash, V: Eq> Eq for OrdMap<K, V> {}

impl<K: Eq + Hash, V> Default for OrdMap<K, V> {
    fn default() -> Self {
        Self(IndexMap::with_hasher(FxBuildHasher))
    }
}

impl<K: Eq + Hash, V> OrdMap<K, V> {
    /// Creates an empty [`OrdMap`].
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Number of stored entries.
    #[must_use]
    pub fn len(&self) -> usize {
        self.0.len()
    }

    /// Returns `true` when empty.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.0.is_empty()
    }

    /// Removes all entries.
    pub fn clear(&mut self) {
        self.0.clear();
    }

    /// Creates an empty [`OrdMap`] with preallocated capacity.
    #[must_use]
    pub fn with_capacity(capacity: usize) -> Self {
        Self(IndexMap::with_capacity_and_hasher(capacity, FxBuildHasher))
    }

    /// Shrinks backing storage to fit current length.
    pub fn shrink_to_fit(&mut self) {
        self.0.shrink_to_fit();
    }

    /// Returns `true` if `key` is present.
    #[must_use]
    pub fn contains_key<Q>(&self, key: &Q) -> bool
    where
        K: std::borrow::Borrow<Q>,
        Q: ?Sized + Eq + Hash,
    {
        self.0.contains_key(key)
    }

    /// Inserts `value` for `key`, preserving existing slot order on update.
    pub fn insert(&mut self, key: K, value: V) -> Option<V> {
        self.0.insert(key, value)
    }

    /// Looks up `key`.
    #[must_use]
    pub fn get<Q>(&self, key: &Q) -> Option<&V>
    where
        K: std::borrow::Borrow<Q>,
        Q: ?Sized + Eq + Hash,
    {
        self.0.get(key)
    }

    /// Mutably looks up `key`.
    #[must_use]
    pub fn get_mut<Q>(&mut self, key: &Q) -> Option<&mut V>
    where
        K: std::borrow::Borrow<Q>,
        Q: ?Sized + Eq + Hash,
    {
        self.0.get_mut(key)
    }

    /// Removes `key` while preserving the relative order of all other entries.
    pub fn shift_remove<Q>(&mut self, key: &Q) -> Option<V>
    where
        K: std::borrow::Borrow<Q>,
        Q: ?Sized + Eq + Hash,
    {
        self.0.shift_remove(key)
    }

    /// Retains only the entries for which `keep` returns `true`, preserving insertion order.
    pub fn retain<F>(&mut self, keep: F)
    where
        F: FnMut(&K, &mut V) -> bool,
    {
        self.0.retain(keep);
    }

    /// Iterates `(key, value)` pairs in insertion order.
    pub fn iter(&self) -> impl Iterator<Item = (&K, &V)> {
        self.0.iter()
    }

    /// Compares two maps for exact key, value, and insertion-order equality.
    #[must_use]
    pub fn eq_ordered(&self, other: &Self) -> bool
    where
        V: PartialEq,
    {
        self.len() == other.len() && self.iter().zip(other.iter()).all(|(a, b)| a == b)
    }

    /// Compares two maps for key-value equality regardless of insertion order.
    #[must_use]
    pub fn eq_unordered(&self, other: &Self) -> bool
    where
        V: PartialEq,
    {
        self.0 == other.0
    }

    /// Iterates `(key, &mut value)` pairs in insertion order.
    pub fn iter_mut(&mut self) -> impl Iterator<Item = (&K, &mut V)> {
        self.0.iter_mut()
    }

    /// Iterates keys in insertion order.
    pub fn keys(&self) -> impl Iterator<Item = &K> {
        self.0.keys()
    }

    /// Iterates shared references to values in insertion order.
    pub fn values(&self) -> impl Iterator<Item = &V> {
        self.0.values()
    }
}

impl<K: Eq + Hash, V> FromIterator<(K, V)> for OrdMap<K, V> {
    fn from_iter<T: IntoIterator<Item = (K, V)>>(iter: T) -> Self {
        Self(IndexMap::from_iter(iter))
    }
}

#[cfg(test)]
mod tests {
    use super::OrdMap;

    #[test]
    fn collect_preserves_insertion_order_and_overwrite_slot() {
        let map: OrdMap<&str, i32> = [("b", 1), ("a", 2), ("c", 3), ("b", 4), ("d", 5)]
            .into_iter()
            .collect();
        let pairs: Vec<(&str, i32)> = map.iter().map(|(&k, &v)| (k, v)).collect();
        assert_eq!(pairs, vec![("b", 4), ("a", 2), ("c", 3), ("d", 5)]);
    }

    #[test]
    fn partial_eq_is_order_sensitive_and_eq_unordered_ignores_order() {
        let ab: OrdMap<&str, i32> = [("a", 1), ("b", 2)].into_iter().collect();
        let ba: OrdMap<&str, i32> = [("b", 2), ("a", 1)].into_iter().collect();
        let ab2: OrdMap<&str, i32> = [("a", 1), ("b", 2)].into_iter().collect();
        assert_ne!(ab, ba);
        assert!(ab.eq_unordered(&ba));
        assert_eq!(ab, ab2);
        assert!(!ab.eq_ordered(&ba));
        assert!(ab.eq_ordered(&ab2));
    }

    #[test]
    fn retain_preserves_relative_insertion_order() {
        let mut map: OrdMap<&str, i32> = [("d", 4), ("a", 1), ("c", 3), ("b", 2), ("e", 5)]
            .into_iter()
            .collect();
        map.retain(|_, v| {
            *v *= 10;
            *v != 10 && *v != 20
        });
        let pairs: Vec<(&str, i32)> = map.iter().map(|(&k, &v)| (k, v)).collect();
        assert_eq!(pairs, vec![("d", 40), ("c", 30), ("e", 50)]);
    }
}
