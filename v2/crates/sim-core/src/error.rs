//! Canonical error types shared across all simulation crates.

use thiserror::Error;

/// Unified error type returned by fallible simulation and persistence APIs.
#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum SimError {
    /// Failed to parse or validate a canonical identifier string.
    #[error("invalid id '{raw}' for prefix '{expected_prefix}'")]
    InvalidId {
        /// Expected single- or multi-character prefix (for example `"p"`).
        expected_prefix: &'static str,
        /// Offending raw string.
        raw: String,
    },

    /// Save envelope header, checksum, size bound, or payload failed validation.
    #[error("corrupt TTD2 save: {reason}")]
    SaveCorrupt {
        /// Machine- and human-readable failure reason.
        reason: String,
    },

    /// Wire command or view request JSON failed decoding or validation.
    #[error("invalid wire request: {reason}")]
    InvalidRequest {
        /// Decode or validation failure reason.
        reason: String,
    },

    /// Requested entity or definition does not exist.
    #[error("not found: {kind} '{id}'")]
    NotFound {
        /// Entity category name.
        kind: &'static str,
        /// Entity identifier.
        id: String,
    },

    /// Host runtime caught a panic and poisoned the simulation instance.
    #[error("simulation faulted and must reload from checkpoint: {reason}")]
    Faulted {
        /// Sanitized fault summary.
        reason: String,
    },

    /// General invariant or contract failure.
    #[error("invariant violation: {reason}")]
    Invariant {
        /// Explanation of the violated invariant.
        reason: String,
    },
}

/// Convenience result alias using [`SimError`].
pub type SimResult<T> = Result<T, SimError>;
