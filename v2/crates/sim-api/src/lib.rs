//! Layer 1-edge wire contract exported to TypeScript via `ts-rs` v12.
//!
//! All enums are tagged `#[serde(tag = "kind", rename_all = "snake_case")]`
//! using struct or unit variants only. Optional values serialize as `T | null`.
//! Bare `u64`/`i64` fields are forbidden on the wire; use [`U64Str`] instead.

#![forbid(unsafe_code)]

pub mod audio_cue;
pub mod command;
pub mod frontend_block;
pub mod settings;
pub mod view;

pub use audio_cue::AudioCue;
pub use command::Command;
pub use frontend_block::{AutoPauseConfig, FrontendBlock, TravelerFilter, TravelerScope};
pub use settings::{SettingsPatch, SettingsView};
pub use view::{
    MapPlacePin, MapProvinceCell, MapSnapshotView, MapTravelerCluster, OutlinerEntry,
    ProvinceListView, ProvinceRow, Reply, TooltipView, ViewReq, WireError, WireRequest,
    WorldSummaryView,
};

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Decimal-encoded unsigned 64-bit integer safe for JS JSON transport.
///
/// Seeds, hashes, and PCG32 `rng_state` values must never cross the wire as
/// bare `u64` numbers because IEEE-754 doubles lose precision above `2^53 - 1`.
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize, TS)]
#[serde(transparent)]
#[ts(export, type = "string")]
pub struct U64Str(pub String);

impl U64Str {
    /// Formats a `u64` into its canonical decimal string wrapper.
    #[must_use]
    pub fn from_u64(value: u64) -> Self {
        Self(value.to_string())
    }

    /// Parses the wrapped decimal string back into a `u64`.
    pub fn to_u64(&self) -> Result<u64, std::num::ParseIntError> {
        self.0.parse()
    }
}

/// Exports all root `sim-api` and `sim-core` wire types via `ts-rs`.
///
/// Uses `TS_RS_EXPORT_DIR` (set in `v2/.cargo/config.toml` to
/// `packages/bridge-types/src/generated`) when invoking `export_all`.
pub fn export_all_bindings() -> Result<(), ts_rs::ExportError> {
    let cfg = ts_rs::Config::from_env();
    U64Str::export_all(&cfg)?;
    AudioCue::export_all(&cfg)?;
    TravelerScope::export_all(&cfg)?;
    TravelerFilter::export_all(&cfg)?;
    AutoPauseConfig::export_all(&cfg)?;
    FrontendBlock::export_all(&cfg)?;
    SettingsPatch::export_all(&cfg)?;
    SettingsView::export_all(&cfg)?;
    Command::export_all(&cfg)?;
    WorldSummaryView::export_all(&cfg)?;
    ProvinceRow::export_all(&cfg)?;
    ProvinceListView::export_all(&cfg)?;
    MapProvinceCell::export_all(&cfg)?;
    MapPlacePin::export_all(&cfg)?;
    MapTravelerCluster::export_all(&cfg)?;
    OutlinerEntry::export_all(&cfg)?;
    MapSnapshotView::export_all(&cfg)?;
    TooltipView::export_all(&cfg)?;
    ViewReq::export_all(&cfg)?;
    WireRequest::export_all(&cfg)?;
    WireError::export_all(&cfg)?;
    Reply::export_all(&cfg)?;
    sim_core::BreakdownStep::export_all(&cfg)?;
    sim_core::Breakdown::export_all(&cfg)?;
    Ok(())
}
