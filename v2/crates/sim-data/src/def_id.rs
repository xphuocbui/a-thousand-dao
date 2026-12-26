//! Non-serializable typed definition handles and deterministic string interners.
//!
//! [`DefId<T>`] intentionally implements neither `Serialize` nor `Deserialize`;
//! save archives store string keys via a save-local string table.

use std::fmt;
use std::hash::{Hash, Hasher};
use std::marker::PhantomData;

use sim_core::{OrdMap, SimError, SimResult};

/// Non-serializable typed handle to an immutable definition inside [`crate::GameData`].
pub struct DefId<T> {
    index: u32,
    _marker: PhantomData<fn() -> T>,
}

impl<T> fmt::Debug for DefId<T> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_tuple("DefId").field(&self.index).finish()
    }
}

impl<T> Clone for DefId<T> {
    fn clone(&self) -> Self {
        *self
    }
}

impl<T> Copy for DefId<T> {}

impl<T> PartialEq for DefId<T> {
    fn eq(&self, other: &Self) -> bool {
        self.index == other.index
    }
}

impl<T> Eq for DefId<T> {}

impl<T> Hash for DefId<T> {
    fn hash<H: Hasher>(&self, state: &mut H) {
        self.index.hash(state);
    }
}

impl<T> DefId<T> {
    /// Creates a definition handle from a dense zero-based table index.
    #[must_use]
    pub const fn new(index: u32) -> Self {
        Self {
            index,
            _marker: PhantomData,
        }
    }

    /// Dense zero-based index into the owning definition table.
    #[must_use]
    pub const fn index(self) -> u32 {
        self.index
    }
}

/// Deterministic string-keyed interner assigning dense monotonic [`DefId<T>`] handles.
#[derive(Debug, Clone)]
pub struct Interner<T> {
    entries: Vec<T>,
    keys: Vec<String>,
    by_key: OrdMap<String, u32>,
    aliases: OrdMap<String, u32>,
}

impl<T> Default for Interner<T> {
    fn default() -> Self {
        Self::new()
    }
}

impl<T> Interner<T> {
    /// Creates an empty interner.
    #[must_use]
    pub fn new() -> Self {
        Self {
            entries: Vec::new(),
            keys: Vec::new(),
            by_key: OrdMap::new(),
            aliases: OrdMap::new(),
        }
    }

    /// Creates an empty interner with preallocated storage for `capacity` definitions.
    #[must_use]
    pub fn with_capacity(capacity: usize) -> Self {
        Self {
            entries: Vec::with_capacity(capacity),
            keys: Vec::with_capacity(capacity),
            by_key: OrdMap::new(),
            aliases: OrdMap::new(),
        }
    }

    /// Inserts `value` under `key`, replacing in-place only if `key` is already a canonical key.
    ///
    /// Aliases are stored separately so a later canonical `intern` can never overwrite an aliased
    /// entry; any shadowed alias matching `key` is removed. Returns `None` only if the table
    /// overflows `u32::MAX`.
    pub fn intern(&mut self, key: String, value: T) -> Option<DefId<T>> {
        if let Some(&idx) = self.by_key.get(&key) {
            if let Some(slot) = self.entries.get_mut(idx as usize) {
                *slot = value;
            }
            return Some(DefId::new(idx));
        }
        let idx = u32::try_from(self.entries.len()).ok()?;
        let _ = self.aliases.shift_remove(&key);
        self.entries.push(value);
        self.keys.push(key.clone());
        self.by_key.insert(key, idx);
        Some(DefId::new(idx))
    }

    /// Inserts `value` under canonical `key`, rejecting duplicate canonical keys in `stem`.
    ///
    /// Any shadowed alias matching `key` is removed via `shift_remove` so the new canonical entry
    /// takes ownership of `key`.
    pub fn try_intern_unique(&mut self, key: String, value: T, stem: &str) -> SimResult<DefId<T>> {
        if self.by_key.contains_key(&key) {
            return Err(SimError::Invariant {
                reason: format!("duplicate id '{key}' in '{stem}'"),
            });
        }
        let idx = u32::try_from(self.entries.len()).map_err(|_| SimError::Invariant {
            reason: format!("interner overflow in '{stem}'"),
        })?;
        let _ = self.aliases.shift_remove(&key);
        self.entries.push(value);
        self.keys.push(key.clone());
        self.by_key.insert(key, idx);
        Ok(DefId::new(idx))
    }

    /// Registers an additional lookup `alias` pointing to an existing [`DefId<T>`]
    /// without duplicating the stored entry or changing [`Self::len`] / [`Self::iter`].
    ///
    /// Existing keys and aliases are preserved (first writer wins).
    pub fn alias(&mut self, alias: String, id: DefId<T>) -> bool {
        if (id.index() as usize) >= self.entries.len()
            || self.by_key.contains_key(&alias)
            || self.aliases.contains_key(&alias)
        {
            return false;
        }
        self.aliases.insert(alias, id.index());
        true
    }

    /// Looks up a definition by its dense [`DefId<T>`].
    #[must_use]
    pub fn get(&self, id: DefId<T>) -> Option<&T> {
        self.entries.get(id.index() as usize)
    }

    /// Looks up the canonical string key for a dense [`DefId<T>`].
    #[must_use]
    pub fn key_of(&self, id: DefId<T>) -> Option<&str> {
        self.keys.get(id.index() as usize).map(String::as_str)
    }

    /// Resolves a string key (canonical key or alias) to its dense [`DefId<T>`].
    #[must_use]
    pub fn id_of(&self, key: &str) -> Option<DefId<T>> {
        self.by_key
            .get(key)
            .or_else(|| self.aliases.get(key))
            .copied()
            .map(DefId::new)
    }

    /// Resolves a string key directly to its typed definition.
    #[must_use]
    pub fn get_by_key(&self, key: &str) -> Option<&T> {
        self.id_of(key).and_then(|id| self.get(id))
    }

    /// Number of interned definitions.
    #[must_use]
    pub fn len(&self) -> usize {
        self.entries.len()
    }

    /// Returns `true` when no definitions are stored.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }

    /// Iterates `(DefId<T>, &str, &T)` in exact insertion order.
    pub fn iter(&self) -> impl Iterator<Item = (DefId<T>, &str, &T)> {
        self.keys
            .iter()
            .zip(self.entries.iter())
            .enumerate()
            .filter_map(|(i, (k, v))| {
                u32::try_from(i)
                    .ok()
                    .map(|idx| (DefId::new(idx), k.as_str(), v))
            })
    }
}

#[cfg(test)]
mod tests {
    use super::Interner;

    #[test]
    fn intern_after_alias_collision_does_not_corrupt_original_entry() {
        let mut interner = Interner::new();
        let a = interner.intern("canon_a".to_owned(), 10).expect("a");
        assert!(interner.alias("shared".to_owned(), a));
        assert!(!interner.alias("shared".to_owned(), a));
        assert_eq!(interner.get_by_key("shared"), Some(&10));

        let b = interner.intern("shared".to_owned(), 20).expect("b");
        assert_ne!(a, b);
        assert_eq!(interner.get(a), Some(&10));
        assert_eq!(interner.get(b), Some(&20));
        assert_eq!(interner.key_of(a), Some("canon_a"));
        assert_eq!(interner.key_of(b), Some("shared"));
        assert_eq!(interner.key_of(super::DefId::new(99)), None);
        assert_eq!(interner.get_by_key("shared"), Some(&20));
        assert_eq!(interner.len(), 2);
    }

    #[test]
    fn try_intern_unique_rejects_duplicate_canonical_keys() {
        let mut interner = Interner::new();
        let id = interner
            .try_intern_unique("alpha".to_owned(), 1, "demo")
            .expect("first");
        assert_eq!(interner.key_of(id), Some("alpha"));
        let err = interner
            .try_intern_unique("alpha".to_owned(), 2, "demo")
            .expect_err("duplicate must fail");
        assert!(err.to_string().contains("duplicate id 'alpha' in 'demo'"));
        assert_eq!(interner.get(id), Some(&1));
    }
}
