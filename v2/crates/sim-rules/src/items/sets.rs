//! Pure equipment set bonus activation (`items_sets.json`, 173 sets).

use std::collections::BTreeSet;

use sim_data::GameData;

use crate::character::stat_sheet::{ModKind, ModSource};
use crate::items::stats::is_artifact_local;

/// One active set bonus modifier generated from worn named items.
#[derive(Debug, Clone, PartialEq)]
pub struct SetBonusLine {
    /// Set identifier.
    pub set_id: String,
    /// Display name of the set.
    pub set_name: String,
    /// Distinct worn piece count belonging to this set.
    pub pieces_worn: u32,
    /// Total authored pieces in the set.
    pub pieces_total: u32,
    /// Piece threshold of this bonus tier.
    pub threshold: u32,
    /// Materialized [`ModSource`] ready for `StatSheet`.
    pub mod_source: ModSource,
}

/// Returns `true` when at least one worn named ID belongs to any set in `gd.items_sets`.
#[must_use]
pub fn has_any_set_piece(gd: &GameData, worn_named: &[String]) -> bool {
    if worn_named.is_empty() || gd.items_sets.sets.is_empty() {
        return false;
    }
    let worn: BTreeSet<&str> = worn_named
        .iter()
        .map(String::as_str)
        .filter(|s| !s.is_empty())
        .collect();
    if worn.is_empty() {
        return false;
    }
    gd.items_sets
        .sets
        .iter()
        .any(|(_, _, set)| set.pieces.iter().any(|p| worn.contains(p.as_str())))
}

/// Evaluates all active set bonuses for the supplied distinct worn named item slugs.
///
/// Mirrors `StatSheet._add_set_lines` verbatim: counts distinct worn pieces per set,
/// activates every bonus tier with `pieces_worn >= max(min_pieces, bonus.pieces)`.
#[must_use]
pub fn active_bonuses(gd: &GameData, worn_named: &[String]) -> Vec<SetBonusLine> {
    if worn_named.is_empty() || gd.items_sets.sets.is_empty() {
        return Vec::new();
    }
    let worn: BTreeSet<&str> = worn_named
        .iter()
        .map(String::as_str)
        .filter(|s| !s.is_empty())
        .collect();
    if worn.is_empty() {
        return Vec::new();
    }

    let min_pieces = gd.items_sets.set_bonus_min_pieces.max(1);
    let mut out = Vec::new();
    for (_, _, set) in gd.items_sets.sets.iter() {
        let mut count = 0_u32;
        for pc in &set.pieces {
            if worn.contains(pc.as_str()) {
                count += 1;
            }
        }
        if count < min_pieces {
            continue;
        }
        let label = if set.name.is_empty() {
            set.id.as_str()
        } else {
            set.name.as_str()
        };
        let total = set.pieces.len() as u32;
        let source = format!("Bộ: {label} ({count}/{total})");
        for bonus in &set.bonuses {
            let need = bonus.pieces.max(min_pieces);
            if count < need {
                continue;
            }
            for m in &bonus.mods {
                out.push(SetBonusLine {
                    set_id: set.id.clone(),
                    set_name: label.to_owned(),
                    pieces_worn: count,
                    pieces_total: total,
                    threshold: bonus.pieces,
                    mod_source: ModSource {
                        source: source.clone(),
                        stat: m.stat.clone(),
                        value: m.value,
                        kind: ModKind::Item,
                        scope: m.scope.clone(),
                    },
                });
            }
        }
    }
    out
}

/// Converts active set bonuses directly into sheet-ready [`ModSource`] entries,
/// skipping [`ARTIFACT_LOCAL_STATS`](crate::items::stats::ARTIFACT_LOCAL_STATS) and,
/// when `include_fight_only` is `false`, `fight_only` labels from `character_stat_labels`.
#[must_use]
pub fn active_mod_sources(
    gd: &GameData,
    worn_named: &[String],
    include_fight_only: bool,
) -> Vec<ModSource> {
    let labels = &gd.character_stat_labels.labels;
    let has_labels = !labels.is_empty();
    active_bonuses(gd, worn_named)
        .into_iter()
        .map(|line| line.mod_source)
        .filter(|m| {
            if is_artifact_local(&m.stat) {
                return false;
            }
            if !include_fight_only && has_labels {
                match labels.get(&m.stat) {
                    Some(lbl) => !lbl.fight_only,
                    None => false,
                }
            } else {
                true
            }
        })
        .collect()
}
