//! Historical war archive writer (`w_world_ledgers["wars"]`, `RC15-3B-P2-05`).
//!
//! Mirrors `WorldLedgers.record_war` (`world_ledgers.gd:943`) and populates the fields read by
//! `sim-story`'s `dynamic_ages_telemetry.rs` (`id`, `war_id`, `winner`, `winner_sect_id`,
//! `start_year`, `start_season`, `end_year`, `end_season`, `outcome`, `status`, `casualties`).

use serde_json::{Value, json};
use sim_core::SectId;
use sim_state::WorldDb;

/// Input descriptor for archiving one concluded sect war in `w_world_ledgers["wars"]`.
pub(crate) struct WarLedgerEntry<'a> {
    pub attacker: SectId,
    pub defender: SectId,
    pub winner: Option<SectId>,
    pub goal: &'a str,
    pub outcome: &'a str,
    pub start_year: i32,
    pub start_season: u32,
    pub end_year: i32,
    pub end_season: u32,
    pub casualties: u64,
}

/// Appends or updates a concluded war record in `db.world.w_world_ledgers["wars"]`.
pub(crate) fn record_war_in_ledger(db: &mut WorldDb, entry: &WarLedgerEntry<'_>) {
    let a_s = entry.attacker.to_string();
    let d_s = entry.defender.to_string();
    let winner_s = entry.winner.map(|w| w.to_string()).unwrap_or_default();
    let war_id = format!(
        "war:{}:{}:{}:{}",
        a_s, d_s, entry.start_year, entry.start_season
    );
    let ledgers = db
        .world
        .w_world_ledgers
        .get_or_insert_with(Default::default);
    let mut wars = match ledgers.shift_remove("wars") {
        Some(Value::Array(arr)) => arr,
        _ => Vec::new(),
    };
    let row = json!({
        "id": war_id,
        "war_id": war_id,
        "a": a_s,
        "attacker": a_s,
        "d": d_s,
        "defender": d_s,
        "goal": entry.goal,
        "outcome": entry.outcome,
        "status": "ended",
        "winner": winner_s,
        "winner_sect_id": winner_s,
        "start_year": entry.start_year,
        "start_season": entry.start_season,
        "end_year": entry.end_year,
        "end_season": entry.end_season,
        "year": entry.end_year,
        "casualties": entry.casualties,
    });
    if let Some(existing) = wars.iter_mut().find(|w| {
        w.get("war_id")
            .or_else(|| w.get("id"))
            .and_then(Value::as_str)
            == Some(war_id.as_str())
    }) {
        *existing = row;
    } else {
        wars.push(row);
    }
    ledgers.insert("wars".to_owned(), Value::Array(wars));
}

/// Convenience wrapper combining active-war metadata extraction and ledger archival (`RC15-3B-P2-05`).
pub(crate) fn archive_active_war(
    db: &mut WorldDb,
    sides: (SectId, SectId),
    winner: Option<SectId>,
    goal: &str,
    outcome: &str,
    end: (i32, u32),
) {
    let (attacker, defender) = sides;
    let (end_year, end_season) = end;
    let (start_year, start_season, casualties) =
        extract_active_war_ledger_meta(db, attacker, defender, end_year, end_season);
    record_war_in_ledger(
        db,
        &WarLedgerEntry {
            attacker,
            defender,
            winner,
            goal,
            outcome,
            start_year,
            start_season,
            end_year,
            end_season,
            casualties,
        },
    );
}

/// Extracts `(start_year, start_season, casualties)` from an active `w_wars["wars"]` entry.
pub(crate) fn extract_active_war_ledger_meta(
    db: &WorldDb,
    a: SectId,
    d: SectId,
    fallback_year: i32,
    fallback_season: u32,
) -> (i32, u32, u64) {
    let a_s = a.to_string();
    let d_s = d.to_string();
    db.world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter().find(|v| {
                let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
                let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
                (wa == a_s && wd == d_s) || (wa == d_s && wd == a_s)
            })
        })
        .map_or((fallback_year, fallback_season, 0), |v| {
            let sy = v
                .get("start_year")
                .or_else(|| v.get("started_year"))
                .and_then(Value::as_i64)
                .map_or(fallback_year, |y| y as i32);
            let ss = v
                .get("start_season")
                .or_else(|| v.get("started_season"))
                .and_then(Value::as_u64)
                .map_or(fallback_season, |s| s as u32);
            let cas = v.get("casualties").and_then(Value::as_u64).unwrap_or(0);
            (sy, ss, cas)
        })
}
