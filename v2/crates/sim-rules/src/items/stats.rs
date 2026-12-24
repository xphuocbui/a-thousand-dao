//! Pure item stat extraction (`ItemStats`) and artifact-local stat classification.

use sim_data::{DataVal, ItemRecord};

/// Stats that an artifact applies strictly to itself, never to the wearer's [`StatSheet`].
pub const ARTIFACT_LOCAL_STATS: &[&str] = &[
    "artifact_attack_pct",
    "artifact_defense_pct",
    "element_affinity_pct",
    "artifact_slots",
];

/// Returns `true` when `stat` belongs to [`ARTIFACT_LOCAL_STATS`].
#[must_use]
pub fn is_artifact_local(stat: &str) -> bool {
    ARTIFACT_LOCAL_STATS.contains(&stat)
}

/// One plain or scoped stat modifier extracted from an [`ItemRecord`].
#[derive(Debug, Clone, PartialEq)]
pub struct ItemStatLine {
    /// Stat key slug.
    pub stat: String,
    /// Modifier value.
    pub value: f64,
    /// Optional scope tags (empty means unscoped sheet-applicable modifier).
    pub scope: Vec<String>,
}

/// Extracts unscoped stat lines from an item's `affixes` then `modifiers`.
///
/// Matches `ItemStats.lines(art)` verbatim.
#[must_use]
pub fn lines(item: &ItemRecord) -> Vec<ItemStatLine> {
    all_lines(item)
        .into_iter()
        .filter(|line| line.scope.is_empty())
        .collect()
}

/// Extracts both unscoped and scoped stat lines from an item's `affixes` and `modifiers`.
#[must_use]
pub fn all_lines(item: &ItemRecord) -> Vec<ItemStatLine> {
    let mut out = Vec::new();
    if let Some(raw) = &item.affixes {
        let val = DataVal::from_json(raw);
        if let Some(list) = val.as_list() {
            for row in list {
                if let Some(stat) = row.get("stat").and_then(DataVal::as_str) {
                    let value = row.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
                    let scope = extract_scope(row.get("scope"));
                    out.push(ItemStatLine {
                        stat: stat.to_owned(),
                        value,
                        scope,
                    });
                }
            }
        }
    }
    if let Some(raw) = &item.modifiers {
        let val = DataVal::from_json(raw);
        if let Some(list) = val.as_list() {
            for row in list {
                if let Some(stat) = row.get("key").and_then(DataVal::as_str) {
                    let value = row.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
                    let scope = extract_scope(row.get("scope"));
                    out.push(ItemStatLine {
                        stat: stat.to_owned(),
                        value,
                        scope,
                    });
                }
            }
        }
    }
    out
}

/// Sum of one unscoped stat across [`lines`].
#[must_use]
pub fn total(item: &ItemRecord, stat: &str) -> f64 {
    lines(item)
        .into_iter()
        .filter(|line| line.stat == stat)
        .map(|line| line.value)
        .sum()
}

fn extract_scope(raw: Option<&DataVal>) -> Vec<String> {
    raw.and_then(DataVal::as_list)
        .map(|list| {
            list.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}
