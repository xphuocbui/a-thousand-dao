//! Layer 6 session orchestration, `TTD2` persistence, and byte-oriented `SimHost`.

#![forbid(unsafe_code)]

pub mod host;
pub mod host_views;
pub mod save;
pub mod save_world;

pub use host::SimHost;
pub use save::{
    MAX_MSGPACK_DEPTH, MAX_TTD2_FILE_BYTES, MAX_TTD2_RAW_BYTES, SaveMeta, SavePayload,
    TTD2_FORMAT_VERSION, TTD2_HEADER_LEN, TTD2_MAGIC, decode_base64, decode_ttd2, encode_base64,
    encode_ttd2, encode_ttd2_raw,
};
pub use save_world::{
    LoadedWorldSave, WORLD_SAVE_TAG, WorldSaveInput, decode_world_ttd2, encode_world_ttd2,
};

/// Confirms full acyclic crate stack links through `sim-session`.
#[must_use]
pub fn stack_ready() -> bool {
    sim_story::layer_ready()
}
