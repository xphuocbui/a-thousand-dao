//! Structured numeric breakdown exported to TypeScript via `ts-rs`.

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Single term inside a [`Breakdown`]. Keys are localization keys, never prose.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BreakdownStep {
    /// Localization key describing the contributor.
    pub label_key: String,
    /// Numeric delta or factor contributed by this step.
    pub value: f64,
    /// Optional detail key (for example source item or dao node).
    pub source_key: Option<String>,
}

/// Explanation tree for a derived stat or cost calculation.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct Breakdown {
    /// Localization key for the headline metric.
    pub label_key: String,
    /// Final computed value.
    pub total: f64,
    /// Ordered contributor steps.
    pub steps: Vec<BreakdownStep>,
}
