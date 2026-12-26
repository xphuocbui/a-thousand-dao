//! Artifact catalogue tables and affix rolls (`items_artifacts.json`).

use sim_core::{GodotPcg32, OrdMap, gmath};
use sim_data::{DataVal, GameData};

/// Returns all artifact base IDs from `gd.items_artifacts.bases`.
#[must_use]
pub fn artifact_bases_from_gd(gd: &GameData) -> Vec<String> {
    gd.items_artifacts
        .bases
        .iter()
        .filter_map(|b| b.get("id").and_then(DataVal::as_str).map(str::to_owned))
        .collect()
}

/// Returns the number of affixes rolled on an artifact of `grade` from `gd.items_artifacts.grades`.
#[must_use]
pub fn artifact_affix_count_for_grade(gd: &GameData, grade: usize) -> usize {
    gd.items_artifacts
        .grades
        .get(grade)
        .and_then(|g| g.get("affixes"))
        .and_then(DataVal::as_i64)
        .map_or(grade.min(4), |n| n.max(0) as usize)
}

/// Returns the `[f64; 5]` tier value scale array from `gd.items_artifacts.tiers`.
#[must_use]
pub fn tier_value_scales_from_gd(gd: &GameData) -> [f64; 5] {
    let mut out = [1.0, 8.0, 60.0, 400.0, 3000.0];
    for (i, t) in gd.items_artifacts.tiers.iter().enumerate().take(5) {
        if let Some(vs) = t.get("value_scale").and_then(DataVal::as_f64) {
            out[i] = vs;
        }
    }
    out
}

/// Returns the grade power multipliers for grades `0..=3` from `gd.items_artifacts.grades`; read grade 4
/// (Cực phẩm) through [`super::refinery::grade_power_mult`].
#[must_use]
pub fn grade_power_mults_from_gd(gd: &GameData) -> [f64; 4] {
    let mut out = [1.0, 1.3, 1.7, 2.2];
    for (i, g) in gd.items_artifacts.grades.iter().enumerate().take(4) {
        if let Some(pm) = g.get("power_mult").and_then(DataVal::as_f64) {
            out[i] = pm;
        }
    }
    out
}

/// Rolled artifact affix record emitted from `items_artifacts.json`.
#[derive(Debug, Clone, PartialEq)]
pub struct RolledAffix {
    /// Affix definition ID.
    pub id: String,
    /// Display word token.
    pub word: String,
    /// Target stat key.
    pub stat: String,
    /// Rolled and tier-scaled numeric value.
    pub value: f64,
    /// Optional scope tags.
    pub scope: Vec<String>,
}

/// Rolls up to `count` unique affixes for an elementless piece; see [`roll_affixes_for_element_gd`].
#[must_use]
pub fn roll_affixes_gd(
    gd: &GameData,
    tier: usize,
    roles: &[String],
    count: usize,
    rng: &mut GodotPcg32,
) -> Vec<RolledAffix> {
    roll_affixes_for_element_gd(gd, tier, roles, "", count, rng)
}

/// Rolls up to `count` unique affixes from `gd.items_artifacts.affixes` in `item_factory.gd`'s draw order.
///
/// `exclude_roles` filters the pool. An `element_bound` affix drawn for an elementless piece uses up its
/// slot and gives nothing. Values scale by `affix_tier_scale[tier]` (the last entry past the table) and
/// snap to `0.1`.
#[must_use]
pub fn roll_affixes_for_element_gd(
    gd: &GameData,
    tier: usize,
    roles: &[String],
    element: &str,
    count: usize,
    rng: &mut GodotPcg32,
) -> Vec<RolledAffix> {
    let scales = &gd.items_artifacts.affix_tier_scale;
    let scale = scales
        .get(tier)
        .or_else(|| scales.last())
        .copied()
        .unwrap_or(1.0)
        .max(0.1);
    let mut pool: Vec<(&DataVal, f64)> = gd
        .items_artifacts
        .affixes
        .iter()
        .filter(|a| {
            !a.get("exclude_roles")
                .and_then(DataVal::as_list)
                .is_some_and(|list| {
                    list.iter()
                        .filter_map(DataVal::as_str)
                        .any(|ex| roles.iter().any(|r| r == ex))
                })
        })
        .map(|a| {
            let w = a.get("weight").and_then(DataVal::as_f64).unwrap_or(1.0);
            (a, w.max(0.0))
        })
        .collect();

    let mut out = Vec::with_capacity(count);
    for _ in 0..count {
        let total_w: f64 = pool.iter().map(|(_, w)| *w).sum();
        let Some(last) = pool.iter().rposition(|(_, w)| *w > 0.0) else {
            break;
        };
        let mut roll = f64::from(rng.randf()) * total_w;
        let mut chosen = last;
        for (i, (_, w)) in pool.iter().enumerate() {
            roll -= *w;
            if roll < 0.0 {
                chosen = i;
                break;
            }
        }
        let (aff, _) = pool.remove(chosen);
        let bound = aff
            .get("element_bound")
            .and_then(DataVal::as_bool)
            .unwrap_or(false);
        if bound && element.is_empty() {
            continue;
        }
        out.push(roll_affix_entry(aff, scale, rng));
    }
    out
}

/// Rolls up to `count` distinct affixes using F4 `affix_weights` overrides in strict ADR-0002 draw
/// order (`item_factory.gd:655-685`): pre-filters `exclude_roles`, `element_bound && element.is_empty()`,
/// and `weight <= 0.0`, sorts ascending by `id`, and samples without replacement.
#[must_use]
pub fn roll_weighted_affixes_gd(
    gd: &GameData,
    tier: usize,
    roles: &[String],
    element: &str,
    count: usize,
    affix_weights: &OrdMap<String, f64>,
    rng: &mut GodotPcg32,
) -> Vec<RolledAffix> {
    if count == 0 {
        return Vec::new();
    }
    let scales = &gd.items_artifacts.affix_tier_scale;
    let scale = scales
        .get(tier)
        .or_else(|| scales.last())
        .copied()
        .unwrap_or(1.0)
        .max(0.1);
    let mut pool: Vec<(&str, &DataVal, f64)> = gd
        .items_artifacts
        .affixes
        .iter()
        .filter_map(|a| {
            let excluded = a
                .get("exclude_roles")
                .and_then(DataVal::as_list)
                .is_some_and(|list| {
                    list.iter()
                        .filter_map(DataVal::as_str)
                        .any(|ex| roles.iter().any(|r| r == ex))
                });
            if excluded {
                return None;
            }
            let bound = a
                .get("element_bound")
                .and_then(DataVal::as_bool)
                .unwrap_or(false);
            if bound && element.is_empty() {
                return None;
            }
            let id = a.get("id").and_then(DataVal::as_str).unwrap_or("");
            let w = affix_weights
                .get(id)
                .copied()
                .unwrap_or_else(|| a.get("weight").and_then(DataVal::as_f64).unwrap_or(0.0));
            (w > 0.0).then_some((id, a, w))
        })
        .collect();
    pool.sort_by_key(|(a_id, _, _)| *a_id);

    let mut out = Vec::with_capacity(count);
    for _ in 0..count {
        let total_w: f64 = pool.iter().map(|(_, _, w)| *w).sum();
        let Some(last) = pool.iter().rposition(|(_, _, w)| *w > 0.0) else {
            break;
        };
        let mut roll = f64::from(rng.randf()) * total_w;
        let mut chosen = last;
        for (i, (_, _, w)) in pool.iter().enumerate() {
            roll -= *w;
            if roll < 0.0 {
                chosen = i;
                break;
            }
        }
        let (_, aff, _) = pool.remove(chosen);
        out.push(roll_affix_entry(aff, scale, rng));
    }
    out
}

fn roll_affix_entry(aff: &DataVal, scale: f64, rng: &mut GodotPcg32) -> RolledAffix {
    let text = |key: &str| {
        aff.get(key)
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned()
    };
    let min_v = aff.get("min").and_then(DataVal::as_f64).unwrap_or(0.0);
    let max_v = aff.get("max").and_then(DataVal::as_f64).unwrap_or(min_v);
    let raw = f64::from(rng.randf_range((min_v * scale) as f32, (max_v * scale) as f32));
    RolledAffix {
        id: text("id"),
        word: text("word"),
        stat: text("stat"),
        value: gmath::snappedf(raw, 0.1),
        scope: aff
            .get("scope")
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default(),
    }
}
