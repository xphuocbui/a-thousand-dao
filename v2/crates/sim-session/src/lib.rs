//! Layer 6 session orchestration, `TTD2` persistence, and byte-oriented `SimHost`.

#![forbid(unsafe_code)]

pub mod actions;
pub mod codex_discovery;
pub mod god_mode;
pub mod host;
mod host_commands;
mod host_dispatch;
mod host_frontend;
pub mod host_graph_cache;
pub mod host_views;
pub mod lifecycle;
pub mod lifecycle_new_game;
pub mod save;
mod save_sparse;
mod save_sparse_io;
mod save_sparse_items;
mod save_sparse_people;
mod save_sparse_world;
pub mod save_world;
pub mod soak_runner;
mod soak_runner_metrics;
pub mod step_replay;
pub mod ticker;
pub mod views;
pub mod worldgen;

pub use host::SimHost;
pub use save::{
    MAX_MSGPACK_DEPTH, MAX_TTD2_FILE_BYTES, MAX_TTD2_RAW_BYTES, SaveMeta, SavePayload,
    TTD2_FORMAT_VERSION, TTD2_HEADER_LEN, TTD2_MAGIC, decode_base64, decode_ttd2, encode_base64,
    encode_ttd2, encode_ttd2_raw,
};
pub use save_world::{
    LoadedWorldSave, WORLD_SAVE_TAG, WorldSaveInput, decode_world_ttd2, encode_world_ttd2,
};
pub use ticker::{SeasonOutcome, WorldTickerRuntime};

/// Confirms full acyclic crate stack links through `sim-session`.
#[must_use]
pub fn stack_ready() -> bool {
    sim_story::layer_ready()
}
