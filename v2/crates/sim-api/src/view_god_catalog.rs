//! Typed catalog & picker DTOs for `GodModeStateView` (`T-077`).
//!
//! Enables `GodModeDrawer` and `WorldForge` to replace raw `p*`/`s*`/`l*`/`i*` and snake_case
//! slug inputs with typed searchable comboboxes, including per-owner transferable items for
//! `transfer_artifact`.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Compact searchable option entry for God Mode & WorldForge comboboxes (`T-077`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct GodModeOptionDto {
    /// Canonical entity ID or slug (`"s1"`, `"l5"`, `"r2"`, `"blood_vendetta"`, `"sword"`, ...).
    pub id: String,
    /// Localized human-readable display label (never a raw internal token when named).
    pub label: String,
    /// Optional category or subtitle tag (e.g. `"artifact"`, `"great"`, `"personality"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub category: Option<String>,
    /// Optional numeric tier, realm, or grade for client sorting/filtering.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tier: Option<i32>,
}

/// Transferable owned item entry for `transfer_artifact` comboboxes (`T-077`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct GodModeOwnedItemDto {
    /// Canonical item ID (`"i42"`).
    pub item_id: String,
    /// Localized human-readable item display name.
    pub name: String,
    /// Item kind slug (`"artifact"`, `"cong_phap"`, `"phu_bao"`, `"pill"`, ...).
    pub kind: String,
    /// Item tier or grade (`0..=5`).
    pub tier: i32,
    /// Item rarity (`1..=5`).
    pub rarity: i32,
    /// Current owner person ID (`"p12"`), or `null` if unowned on map.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub owner_id: Option<String>,
    /// Current owner display name when owned by a person.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub owner_name: Option<String>,
    /// True when this item is unique/named or a divine relic.
    #[serde(default)]
    pub unique: bool,
}

/// Authoritative typed catalog powering God Mode Drawer & WorldForge searchable pickers (`T-077`).
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct GodModeCatalogDto {
    /// Active sects (`s*`) for sect politics, treasury, shatter, and cultivator creation pickers.
    #[serde(default)]
    pub sects: Vec<GodModeOptionDto>,
    /// Visible continental places (`l*`) for relocation, land qi, relic lure, and sect founding.
    #[serde(default)]
    pub places: Vec<GodModeOptionDto>,
    /// Continental regions (`r*`) for `trigger_world_cycle`.
    #[serde(default)]
    pub regions: Vec<GodModeOptionDto>,
    /// Spawnable item templates for `spawn_item`.
    #[serde(default)]
    pub item_templates: Vec<GodModeOptionDto>,
    /// Grantable công pháp techniques for `grant_technique`.
    #[serde(default)]
    pub techniques: Vec<GodModeOptionDto>,
    /// Editable NPC traits for `edit_trait` and `create_cultivator`.
    #[serde(default)]
    pub traits: Vec<GodModeOptionDto>,
    /// Emergent drama arc families (`trigger_arc`) with localized labels.
    #[serde(default)]
    pub arc_families: Vec<GodModeOptionDto>,
    /// Valid relationship tie kinds (`edit_tie`) with localized labels.
    #[serde(default)]
    pub tie_kinds: Vec<GodModeOptionDto>,
    /// Valid world cycle tokens (`trigger_world_cycle`) with localized labels.
    #[serde(default)]
    pub world_cycles: Vec<GodModeOptionDto>,
    /// Valid sect politics actions (`edit_sect_politics`) with localized labels.
    #[serde(default)]
    pub sect_politics_actions: Vec<GodModeOptionDto>,
    /// Valid sect diplomacy relations (`edit_sect_politics` `set_relation`) with localized labels.
    #[serde(default)]
    pub sect_relations: Vec<GodModeOptionDto>,
    /// Triggerable event templates (`trigger_event`) when `GameData` is loaded.
    #[serde(default)]
    pub event_templates: Vec<GodModeOptionDto>,
    /// Top notable transferable artifacts/items across the world for `transfer_artifact`.
    #[serde(default)]
    pub transferable_items: Vec<GodModeOwnedItemDto>,
    /// Deterministic per-owner map (`person_id` -> owned transferable items) for target-filtered
    /// `transfer_artifact` comboboxes.
    #[serde(default)]
    pub owned_items_by_person: BTreeMap<String, Vec<GodModeOwnedItemDto>>,
}
