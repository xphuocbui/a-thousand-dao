//! Typed DTOs for `QuestsState`, `NewsFeed`, `Relationships`, and `WikiIndex` (zero `Value`).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::view_world::NewsRowDto;

/// Active quest summary row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestSummaryDto {
    /// Quest ID.
    pub quest_id: String,
    /// Display title.
    pub title: String,
    /// Status string (`"active"`, `"completed"`, `"failed"`, ...).
    pub status: String,
    /// Current stage tag.
    pub stage: String,
    /// Optional deadline season.
    pub deadline_season: Option<i32>,
    /// Concise objective summary.
    pub objective: String,
}

/// Local quest board offer slot.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestBoardSlotDto {
    /// Board place ID.
    pub board_id: String,
    /// Offer identifier.
    pub offer_id: String,
    /// Display title.
    pub title: String,
    /// Kind slug.
    pub kind: String,
    /// Reward summary in Linh Thach.
    pub reward_lt: f64,
}

/// Live quests and local quest board state.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestsView {
    /// Active and tracked quests.
    pub active_quests: Vec<QuestSummaryDto>,
    /// Available quest board offers.
    pub board_offers: Vec<QuestBoardSlotDto>,
}

/// Paginated Tier-2 localized chronicle/news feed.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct NewsView {
    /// Applied category filter (`null` = all).
    pub category: Option<String>,
    /// Applied offset.
    pub offset: u32,
    /// Applied limit.
    pub limit: u32,
    /// Total matching news entries.
    pub total: u32,
    /// Ordered news rows.
    pub rows: Vec<NewsRowDto>,
}

/// Relationship tie row exposed by `ViewReq::Relationships`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TieRowDto {
    /// Tie ID (`"t1"`).
    pub tie_id: String,
    /// Counterparty person ID.
    pub target_id: String,
    /// Counterparty display name.
    pub target_name: String,
    /// Counterparty realm index (`0..=4`).
    pub target_realm_index: i32,
    /// Category tag (`"family"`, `"sworn"`, `"dao_lu"`, `"master"`, `"enmity"`, `"soft"`).
    pub category: String,
    /// True when pinned within the 6/16 cap.
    pub pinned: bool,
    /// Primary relation label.
    pub label: String,
    /// Affinity/bond score.
    pub affinity: f64,
    /// Feud score when present.
    pub feud_score: f64,
    /// Debt balance summary.
    pub debt_lt: f64,
    /// True when counterparty is living.
    pub alive: bool,
}

/// Live relationships view centered on `person_id`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RelationshipsView {
    /// Subject person ID.
    pub person_id: String,
    /// Number of pinned major ties (cap 6).
    pub pinned_count: u32,
    /// Maximum pinned tie cap.
    pub pinned_cap: u32,
    /// Soft tie count (cap 16).
    pub soft_count: u32,
    /// Maximum soft tie cap.
    pub soft_cap: u32,
    /// All matching tie rows.
    pub ties: Vec<TieRowDto>,
}

/// Single codex/glossary entry inside `WikiView`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WikiEntryDto {
    /// Canonical lookup slug (e.g. `"glossary/dao_do"`).
    pub slug: String,
    /// Category (`"glossary"`, `"trait"`, `"realm"`, `"art"`, `"effect"`).
    pub category: String,
    /// Primary localized title.
    pub title: String,
    /// Concise body markup supporting `[[key|shown]]` cross-links.
    pub body_markup: String,
}

/// Live searchable Wiki/Codex index view.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WikiView {
    /// Applied search query echoed back.
    pub query: Option<String>,
    /// Applied category filter echoed back.
    pub category: Option<String>,
    /// Total matching entries.
    pub total: u32,
    /// Matching wiki entries.
    pub entries: Vec<WikiEntryDto>,
}
