//! Wiki/Codex wire DTOs split from `view_story.rs` to keep every production file `<= 780` LOC (`T-086`).

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Related or opposed cross-reference link attached to a Wiki entry.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WikiLinkDto {
    /// Target wiki slug (e.g. `"trait/cautious"` or `"realm/truc_co"`).
    pub key: String,
    /// Localized display title for the link target.
    pub title: String,
    /// Link relation kind (`"related"` or `"opposed"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub kind: Option<String>,
}

/// Single codex/glossary entry inside `WikiView`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WikiEntryDto {
    /// Canonical lookup slug (e.g. `"glossary/dao_do"`).
    pub slug: String,
    /// Category (`"glossary"`, `"trait"`, `"realm"`, `"art"`, `"effect"`, `"dao_node"`,
    /// `"dao_way"`, `"item"`, `"sect"`, `"formation"`, `"element"`, `"tie"`, `"guide"`).
    pub category: String,
    /// Primary localized title.
    pub title: String,
    /// Concise body markup supporting `[[key|shown]]` cross-links.
    pub body_markup: String,
    /// Vietnamese title/term displayed alongside English/Hanzi headers when distinct.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub name_vi: Option<String>,
    /// Structured related and opposed cross-reference links.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub links: Option<Vec<WikiLinkDto>>,
    /// Canonical server-side sub-category slug (`T-086`, e.g. one of the 10 `traits.json`
    /// categories `"personality"`..`"coping"`, item sub-groups `"gear"`..`"treasures"`,
    /// or formation grade `"grade_0"`..`"grade_4"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sub_category: Option<String>,
}

/// Live searchable Wiki/Codex index view.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WikiView {
    /// Applied search query echoed back.
    pub query: Option<String>,
    /// Applied category filter echoed back.
    pub category: Option<String>,
    /// Total matching entries before pagination slicing.
    pub total: u32,
    /// Matching wiki entries for the requested page.
    pub entries: Vec<WikiEntryDto>,
    /// Applied sub-category filter echoed back (`T-086`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sub_category: Option<String>,
    /// Applied zero-based pagination offset (`T-086`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub offset: Option<u32>,
    /// Applied page size limit when paginated (`T-086`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub limit: Option<u32>,
    /// Per-category total counts across all 13 canonical categories in one RPC (`T-086`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub category_counts: Option<BTreeMap<String, u32>>,
    /// Sum of entries across all 13 canonical categories (`T-086`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub grand_total: Option<u32>,
}
