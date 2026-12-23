//! Layer 6 session orchestration, `TTD2` persistence, and byte-oriented `SimHost`.

#![forbid(unsafe_code)]

pub mod host;
pub mod save;

pub use host::SimHost;
pub use save::{
    MAX_MSGPACK_DEPTH, MAX_TTD2_FILE_BYTES, MAX_TTD2_RAW_BYTES, SaveMeta, SavePayload,
    TTD2_FORMAT_VERSION, TTD2_HEADER_LEN, TTD2_MAGIC, decode_ttd2, encode_ttd2, encode_ttd2_raw,
};

/// Confirms full acyclic crate stack links through `sim-session`.
#[must_use]
pub fn stack_ready() -> bool {
    sim_story::layer_ready()
}
