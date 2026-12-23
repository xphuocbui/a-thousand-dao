//! Text normalization helpers (NFC normalization skeleton).

use unicode_normalization::UnicodeNormalization;

/// Returns `input` normalized to Unicode NFC.
#[must_use]
pub fn nfc(input: &str) -> String {
    input.nfc().collect()
}
