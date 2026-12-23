//! Layer 1 static data definitions, typed `DefId<T>`, and loader contracts.
//!
//! Owns the 88 active JSON definitions, shard manifest loading, and census
//! persisted record structs (populated in Wave 1). Raw `serde_json::Value`
//! trees are dropped after typing.

#![forbid(unsafe_code)]

use std::marker::PhantomData;

use sim_core::SimResult;

/// Non-serializable typed handle to an immutable definition inside `GameData`.
///
/// Intentionally implements neither `Serialize` nor `Deserialize`; save files
/// encode definition references via a save-local string table.
#[derive(Debug)]
pub struct DefId<T> {
    index: u32,
    _marker: PhantomData<fn() -> T>,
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

impl<T> std::hash::Hash for DefId<T> {
    fn hash<H: std::hash::Hasher>(&self, state: &mut H) {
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

/// Abstract read-only asset provider decoupling `sim-data` from filesystem I/O.
pub trait AssetSource {
    /// Reads UTF-8 bytes for a logical data path (for example `"realms.json"`).
    fn read_bytes(&self, logical_path: &str) -> SimResult<Vec<u8>>;
}

/// Loaded static definition bundle placeholder expanded in Wave 1.
#[derive(Debug, Default, Clone, schemars::JsonSchema)]
pub struct GameData {
    /// Schema/pack version string loaded alongside definitions.
    pub version: String,
}

impl GameData {
    /// Returns an empty definition bundle for Wave 0a skeleton tests.
    #[must_use]
    pub fn empty() -> Self {
        Self {
            version: "v2-skeleton".to_owned(),
        }
    }
}
