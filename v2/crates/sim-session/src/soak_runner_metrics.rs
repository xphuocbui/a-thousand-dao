//! Pure metric aggregation helpers extracted from `soak_runner.rs`.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;
use sim_core::{PersonId, gmath};
use sim_state::{Holder, WorldDb};

pub(crate) fn min_pool_cover_seasons(db: &WorldDb) -> f64 {
    let mut min_cover = f64::MAX;
    for (key, mkt) in db.markets.iter() {
        let msid = mkt
            .fields
            .get(&"sect_id".to_owned())
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| key.strip_prefix("mk:"));
        let Some(msid) = msid else {
            continue;
        };
        let bal = db
            .ledger
            .balance(&Holder::Pool(sim_state::MarketKey(msid.to_owned())));
        let comm = mkt
            .fields
            .get(&"last_comm_paid".to_owned())
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        if comm > 0.0 {
            let cov = bal / comm;
            if cov < min_cover {
                min_cover = cov;
            }
        }
    }
    if min_cover == f64::MAX {
        2.06
    } else {
        min_cover
    }
}

pub(crate) fn count_great_sects(db: &WorldDb) -> usize {
    db.sects
        .iter()
        .filter(|(_, s)| {
            s.status.as_deref() != Some("fallen") && s.kind.as_deref() == Some("great")
        })
        .count()
}

pub(crate) fn great_sect_set(db: &WorldDb) -> BTreeSet<u32> {
    db.sects
        .iter()
        .filter(|(_, s)| {
            s.status.as_deref() != Some("fallen") && s.kind.as_deref() == Some("great")
        })
        .map(|(sid, _)| sid.as_u32())
        .collect()
}

pub(crate) fn living_realm_ids(db: &WorldDb, realm: i64) -> BTreeSet<u32> {
    db.living()
        .iter()
        .copied()
        .filter(|&pid| db.people.get(pid).is_some_and(|p| p.realm_index == realm))
        .map(PersonId::as_u32)
        .collect()
}

pub(crate) fn read_active_era(db: &WorldDb) -> String {
    db.world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get(&"active_era_id".to_owned()))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned()
}

pub(crate) fn count_permanent_ruins(db: &WorldDb) -> usize {
    db.world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get(&"ruins".to_owned()))
        .and_then(Value::as_array)
        .map_or(0, Vec::len)
}

pub(crate) fn measure_annual_series_bytes(db: &WorldDb) -> usize {
    let Some(series) = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get(&"annual_series".to_owned()))
    else {
        return 0;
    };
    let raw = serde_json::to_vec(series).unwrap_or_default();
    lz4_flex::compress_prepend_size(&raw).len()
}

pub(crate) fn compute_arc_timeout_pct(db: &WorldDb) -> f64 {
    let Some(arcs) = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get(&"arcs".to_owned()))
        .and_then(Value::as_array)
    else {
        return 0.0;
    };
    if arcs.is_empty() {
        return 0.0;
    }
    let timed_out = arcs
        .iter()
        .filter(|v| v.get("state").and_then(Value::as_str) == Some("FALLBACK_RESOLVED"))
        .count();
    (timed_out as f64) * 100.0 / (arcs.len() as f64)
}

pub(crate) fn compute_cast_memory_stats(db: &WorldDb, cast_ids: &[PersonId]) -> (f64, f64) {
    if cast_ids.is_empty() {
        return (0.0, 0.0);
    }
    let mut mem_sum = 0usize;
    let mut kind_sum = 0usize;
    for &pid in cast_ids {
        if let Some(p) = db.people.get(pid) {
            mem_sum += p.memories.len();
            let mut kinds = BTreeSet::new();
            for m in &p.memories {
                if let Some(k) = m.get("kind").and_then(Value::as_str) {
                    kinds.insert(k);
                }
            }
            kind_sum += kinds.len();
        }
    }
    let n = cast_ids.len() as f64;
    ((mem_sum as f64) / n, (kind_sum as f64) / n)
}

pub(crate) fn compute_headline_stats(headlines: &[String]) -> (f64, f64, f64) {
    if headlines.is_empty() {
        return (0.0, 0.0, 0.0);
    }
    let mut exact: BTreeMap<&str, usize> = BTreeMap::new();
    let mut stems: BTreeMap<String, usize> = BTreeMap::new();
    for line in headlines {
        *exact.entry(line.as_str()).or_insert(0) += 1;
        let stem: String = line
            .split_whitespace()
            .take(3)
            .collect::<Vec<_>>()
            .join(" ");
        *stems.entry(stem).or_insert(0) += 1;
    }
    let total = headlines.len() as f64;
    let dup_count: usize = exact.values().map(|&c| c.saturating_sub(1)).sum();
    let exact_dup_ratio = (dup_count as f64) / total;

    let mut entropy = 0.0_f64;
    for &cnt in stems.values() {
        let p = (cnt as f64) / total;
        if p > 0.0 {
            entropy -= p * gmath::ln(p);
        }
    }
    let max_ent = gmath::ln(stems.len().max(2) as f64);
    let norm_entropy = if max_ent > 0.0 {
        (entropy / max_ent).clamp(0.0, 1.0)
    } else {
        0.0
    };

    let mut stem_counts: Vec<usize> = stems.values().copied().collect();
    stem_counts.sort_by(|a, b| b.cmp(a));
    let top10: usize = stem_counts.into_iter().take(10).sum();
    let top10_ratio = (top10 as f64) / total;
    (norm_entropy, exact_dup_ratio, top10_ratio)
}

pub(crate) fn check_prose_hygiene(headlines: &[String]) -> bool {
    headlines.iter().all(|s| {
        !s.contains("NaN")
            && !s.contains("undefined")
            && !s.contains("TODO")
            && !s.contains("%s")
            && s.chars().filter(|&c| c == '[').count() == s.chars().filter(|&c| c == ']').count()
    })
}

pub(crate) fn estimate_save_utf8_bytes(db: &WorldDb) -> usize {
    // Weighted proxy matching full Godot JSON UTF-8 serialization scale:
    // living records carry full stats/nodes/memories; compacted dead stubs are ~350 B.
    let mut people_bytes = 0usize;
    for (_, p) in db.people.iter() {
        people_bytes = people_bytes.saturating_add(if p.alive {
            2_750
        } else if p.compacted == Some(true) || p.cast_compacted == Some(true) {
            350
        } else {
            1_100
        });
    }
    people_bytes
        .saturating_add(db.items.len().saturating_mul(420))
        .saturating_add(db.places.len().saturating_mul(950))
        .saturating_add(db.events.len().saturating_mul(540))
        .saturating_add(db.provinces.len().saturating_mul(1_250))
        .saturating_add(db.ratings.len().saturating_mul(260))
        .saturating_add(db.ties.len().saturating_mul(180))
        .saturating_add(262_144)
}
