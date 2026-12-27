//! Layer 3 authoritative simulation state: 22-table [`WorldDb`], ledger-only
//! [`MoneyLedger`], [`EventStore`], [`SessionState`], and Wave 1 JSON importer.

#![forbid(unsafe_code)]

mod base64;
pub mod events;
pub mod hydrate_godot;
pub mod import_json;
pub mod import_keys;
mod import_tables;
pub mod ledger;
mod normalize_sentinels;
pub mod session_state;
pub mod world_db;

pub use base64::decode_base64;
pub use events::EventStore;
pub use import_json::{ImportReport, ImportedSave, import_godot_json_save};
pub use ledger::{EscrowHold, FeeLotKey, Holder, MarketKey, MoneyCause, MoneyLedger};
pub use normalize_sentinels::normalize_world_empty_sentinels;
pub use session_state::{
    AutoPauseState, FrontendState, RatingBatchState, RatingPanelRecord, RatingPanelResult,
    SessionState, parse_godot_u64,
};
pub use world_db::{WORLD_DB_TABLES, WorldDb, parse_prefixed_id};
