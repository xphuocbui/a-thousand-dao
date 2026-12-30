//! Additive Title/Origin catalog (`T-028`) and One-Life Codex milestone (`T-029`) DTOs
//! split from `view_lifecycle.rs` (`<= 780` LOC).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::breakdown_wire as bw;

/// Starting spirit-field herb granted by a playable origin (`T-028`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct OriginStartingHerbDto {
    /// Canonical herb template ID (e.g. `"ngung_khi_thao"`).
    pub herb_id: String,
    /// Localized display name from `items_herbs.json`.
    pub name: String,
    /// Quantity planted in the starting Cave Abode spirit field.
    pub qty: u32,
    /// Starting age in years (`0.0` for freshly sown).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub age_years: f64,
}

/// Selectable active starting sect option for `tong_mon` origin (`T-028`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct StartingSectOptionDto {
    /// Canonical sect key from `sects.json` (e.g. `"bach_vu_tong"`).
    pub sect_key: String,
    /// Localized display name.
    pub name: String,
    /// Sect tier kind (`"great"` or `"minor"`).
    pub kind: String,
    /// Alignment slug (`"chinh"`, `"ma"`, `"trung"`).
    pub alignment: String,
    /// Elemental lean slugs (e.g. `["kim", "tho"]`).
    #[serde(default)]
    pub leans: Vec<String>,
    /// Optional specialty slug.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub specialty: Option<String>,
    /// Optional short doctrine/flavor gloss.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub gloss: Option<String>,
}

/// Early One-Life Ironman Codex/Karma milestone status row (`T-029`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct OneLifeMilestoneDto {
    /// Canonical milestone ID from `meta_codex.json:one_life_milestones`.
    pub id: String,
    /// Localized milestone title.
    pub name: String,
    /// Localized milestone description.
    pub desc: String,
    /// One-time Karma points awarded upon unlocking.
    pub karma_reward: i32,
    /// True when unlocked (live in an eligible One-Life run or persisted across runs).
    pub unlocked: bool,
}
