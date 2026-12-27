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

/// Adds `delta` casualties onto the active war between `(a, d)` in `w_wars["wars"]`
/// BEFORE `conclude_war` / `conclude_war_failed` extracts metadata (`RC16-3B-P1-01`).
pub(crate) fn add_active_war_casualties(db: &mut WorldDb, a: SectId, d: SectId, delta: u64) {
    if delta == 0 {
        return;
    }
    let (a_s, d_s) = (a.to_string(), d.to_string());
    let Some(Value::Array(arr)) = db.world.w_wars.as_mut().and_then(|m| m.get_mut("wars")) else {
        return;
    };
    for v in arr.iter_mut() {
        let Some(obj) = v.as_object_mut() else {
            continue;
        };
        let wa = obj.get("a").and_then(Value::as_str).unwrap_or("");
        let wd = obj.get("d").and_then(Value::as_str).unwrap_or("");
        if (wa == a_s && wd == d_s) || (wa == d_s && wd == a_s) {
            let prev = obj.get("casualties").and_then(Value::as_u64).unwrap_or(0);
            obj.insert(
                "casualties".to_owned(),
                Value::from(prev.saturating_add(delta)),
            );
            break;
        }
    }
}

/// Archives the active war between `(a, d)` and removes it from `w_wars["wars"]` and both sects'
/// `wars` lists in one atomic helper (`RC16-3B-P1-01`).
pub(crate) fn close_and_archive_war(
    db: &mut WorldDb,
    sides: (SectId, SectId),
    winner: Option<SectId>,
    goal_override: Option<&str>,
    outcome: &str,
    end: (i32, u32),
) {
    let (a, d) = sides;
    let (end_year, end_season) = end;
    let (att, def, sy, ss, cas, stored_goal) =
        extract_active_war_full_meta(db, a, d, end_year, end_season);
    let eff_goal = goal_override.unwrap_or(stored_goal.as_str());
    record_war_in_ledger(
        db,
        &WarLedgerEntry {
            attacker: att,
            defender: def,
            winner,
            goal: eff_goal,
            outcome,
            start_year: sy,
            start_season: ss,
            end_year,
            end_season,
            casualties: cas,
        },
    );
    super::wars::wars_remove_active_war(db, a, d);
}

/// Archives and removes ALL remaining active wars involving `sect_id` (used by `check_fall`
/// `"sect_shattered"` and `dissolve_minor_sect` `"dissolved"`, `RC16-3B-P1-01`), returning every
/// surviving opponent `SectId`.
pub(crate) fn archive_all_wars_for_sect(
    db: &mut WorldDb,
    sect_id: SectId,
    outcome: &str,
    end: (i32, u32),
) -> Vec<SectId> {
    let sid_s = sect_id.to_string();
    let mut rows: Vec<(SectId, SectId, SectId, String, i32, u32, u64)> = Vec::new();
    let (end_year, end_season) = end;
    if let Some(Value::Array(arr)) = db.world.w_wars.as_ref().and_then(|m| m.get("wars")) {
        for v in arr {
            let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
            let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
            let opp_s = if wa == sid_s {
                wd
            } else if wd == sid_s {
                wa
            } else {
                continue;
            };
            let (Ok(att), Ok(def), Ok(opp)) = (
                wa.parse::<SectId>(),
                wd.parse::<SectId>(),
                opp_s.parse::<SectId>(),
            ) else {
                continue;
            };
            let sy = v
                .get("start_year")
                .or_else(|| v.get("started_year"))
                .and_then(Value::as_i64)
                .map_or(end_year, |y| y as i32);
            let ss = v
                .get("start_season")
                .or_else(|| v.get("started_season"))
                .and_then(Value::as_u64)
                .map_or(end_season, |s| s as u32);
            let cas = v.get("casualties").and_then(Value::as_u64).unwrap_or(0);
            let goal = super::wars::goal_kind_of(v).to_owned();
            rows.push((att, def, opp, goal, sy, ss, cas));
        }
    }
    let mut opps = Vec::new();
    for (att, def, opp, goal, sy, ss, cas) in rows {
        record_war_in_ledger(
            db,
            &WarLedgerEntry {
                attacker: att,
                defender: def,
                winner: None,
                goal: &goal,
                outcome,
                start_year: sy,
                start_season: ss,
                end_year,
                end_season,
                casualties: cas,
            },
        );
        if !opps.contains(&opp) {
            opps.push(opp);
        }
    }
    if let Some(Value::Array(arr)) = db.world.w_wars.as_mut().and_then(|m| m.get_mut("wars")) {
        arr.retain(|v| {
            let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
            let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
            wa != sid_s && wd != sid_s
        });
    }
    opps
}

fn extract_active_war_full_meta(
    db: &WorldDb,
    a: SectId,
    d: SectId,
    fallback_year: i32,
    fallback_season: u32,
) -> (SectId, SectId, i32, u32, u64, String) {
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
        .map_or(
            (a, d, fallback_year, fallback_season, 0, "region".to_owned()),
            |v| {
                let att = v
                    .get("a")
                    .and_then(Value::as_str)
                    .and_then(|s| s.parse::<SectId>().ok())
                    .unwrap_or(a);
                let def = v
                    .get("d")
                    .and_then(Value::as_str)
                    .and_then(|s| s.parse::<SectId>().ok())
                    .unwrap_or(d);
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
                let goal = super::wars::goal_kind_of(v).to_owned();
                (att, def, sy, ss, cas, goal)
            },
        )
}

/// Extracts `(start_year, start_season, casualties)` from an active `w_wars["wars"]` entry.
pub(crate) fn extract_active_war_ledger_meta(
    db: &WorldDb,
    a: SectId,
    d: SectId,
    fallback_year: i32,
    fallback_season: u32,
) -> (i32, u32, u64) {
    let (_, _, sy, ss, cas, _) =
        extract_active_war_full_meta(db, a, d, fallback_year, fallback_season);
    (sy, ss, cas)
}
