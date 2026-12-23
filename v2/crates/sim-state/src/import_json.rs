//! Wave 1 full-precision Godot JSON save importer (`serde_json/float_roundtrip`).
//!
//! Parses a Godot v3 JSON export (for example `y200_prestate.json`), hydrates
//! compacted records, moves every purse/treasury/pool/stash strictly into
//! [`crate::MoneyLedger`], rebuilds private indices, runs [`WorldDb::audit`],
//! checks Formula H `|ledger_gap()| < 1e-5`, and audits **0 unconsumed save paths**.

use serde::Serialize;
use serde_json::{Map, Value};
use sim_core::{PersonId, SimError, SimResult};

use crate::hydrate_godot::extract_pools;
use crate::import_keys::{AUTO_PAUSE_KEYS, FRONTEND_KEYS, audit_object_keys};
use crate::import_tables::{
    apply_next_id_floors, import_auctions, import_events, import_items, import_misc_tables,
    import_money_table, import_people, import_places, import_provinces, import_regions,
    import_sects, import_ties, take_table,
};
use crate::session_state::SessionState;
use crate::world_db::{WORLD_DB_TABLES, WorldDb};

/// Known top-level session envelope keys (`41` keys in `state_census.json`).
const ENVELOPE_KEYS: &[&str] = &[
    "version",
    "seed",
    "rng_state",
    "rng_seed",
    "year",
    "season",
    "player_id",
    "db",
    "pending_event",
    "pending_meta",
    "pending_mercy",
    "pending_perk_offer",
    "pending_perk_context",
    "pending_way_glimpse",
    "life_over",
    "epitaph",
    "cheated",
    "edge",
    "co_duyen_used",
    "season_time_used",
    "knowledge",
    "rating_pending",
    "rating_current",
    "playthrough_mode",
    "playthrough_id",
    "playthrough_status",
    "karma",
    "k_new_this_life",
    "start_realm_this_life",
    "is_heir_life",
    "continue_generation",
    "fated_continue_generation",
    "heir_baselines",
    "death_reloaded",
    "past_ties",
    "recognition_used",
    "tribulation_enabled",
    "pending_tribulation_reward",
    "retreat_wake_prefs",
    "last_death",
    "frontend",
];

/// Complete imported state bundle returned by [`import_godot_json_save`].
#[derive(Debug, Clone)]
pub struct ImportedSave {
    /// Envelope/session metadata (41-key schema minus `db`).
    pub session: SessionState,
    /// Fully hydrated authoritative 22-table [`WorldDb`] with ledger-only balances.
    pub db: WorldDb,
    /// Import reconciliation and unconsumed-path audit report.
    pub report: ImportReport,
}

/// Verification report emitted by [`import_godot_json_save`].
#[derive(Debug, Default, Clone, PartialEq, Serialize)]
pub struct ImportReport {
    /// Number of top-level session envelope keys consumed (`41`).
    pub envelope_keys: usize,
    /// Number of `db` table entries consumed (`22`).
    pub table_count: usize,
    /// Total people records imported (`5,350` on y200).
    pub people_count: usize,
    /// Total living people (`5,112` on y200).
    pub living_count: usize,
    /// Total items imported (`12,914` on y200).
    pub items_count: usize,
    /// Total provinces imported (`705` on y200).
    pub provinces_count: usize,
    /// Total sects imported (`61` on y200).
    pub sects_count: usize,
    /// Total places imported (`1,536` on y200).
    pub places_count: usize,
    /// Total regions imported (`20` on y200).
    pub regions_count: usize,
    /// Total ties imported (`5,806` on y200).
    pub ties_count: usize,
    /// Total events imported (`2,796` on y200).
    pub events_count: usize,
    /// Total auctions imported (`21` on y200).
    pub auctions_count: usize,
    /// Total ratings imported (`5,187` on y200).
    pub ratings_count: usize,
    /// Formula H money conservation gap (`|gap| < 1e-5` enforced).
    pub ledger_gap: f64,
    /// Unconsumed save paths discovered across envelope, db, tables, and records.
    pub unconsumed_paths: Vec<String>,
}

/// Imports a full-precision Godot v3 JSON save byte slice into `(SessionState, WorldDb)`.
pub fn import_godot_json_save(bytes: &[u8]) -> SimResult<ImportedSave> {
    let mut root: Map<String, Value> =
        serde_json::from_slice(bytes).map_err(|err| SimError::SaveCorrupt {
            reason: format!("invalid Godot JSON save: {err}"),
        })?;

    let mut unconsumed = Vec::new();
    for key in root.keys() {
        if !ENVELOPE_KEYS.contains(&key.as_str()) {
            unconsumed.push(format!("envelope.{key}"));
        }
    }
    let envelope_keys = root.len();

    let mut raw_db = match root.remove("db") {
        Some(Value::Object(m)) => m,
        _ => {
            return Err(SimError::SaveCorrupt {
                reason: "Godot JSON save missing object 'db'".to_owned(),
            });
        }
    };

    if let Some(fe) = root.get("frontend").and_then(Value::as_object) {
        audit_object_keys(fe, FRONTEND_KEYS, "frontend", &mut unconsumed);
        if let Some(ap) = fe.get("observer_auto_pause").and_then(Value::as_object) {
            audit_object_keys(
                ap,
                AUTO_PAUSE_KEYS,
                "frontend.observer_auto_pause",
                &mut unconsumed,
            );
        }
    }

    let session: SessionState =
        serde_json::from_value(Value::Object(root)).map_err(|err| SimError::SaveCorrupt {
            reason: format!("failed to decode session envelope: {err}"),
        })?;

    let player_id_parsed: Option<PersonId> = session.player_id.parse().ok();

    let pools = extract_pools(&mut raw_db);
    let mut tables = match raw_db.remove("tables") {
        Some(Value::Object(m)) => m,
        _ => {
            return Err(SimError::SaveCorrupt {
                reason: "save 'db' missing object 'tables'".to_owned(),
            });
        }
    };
    let next_id_obj = match raw_db.remove("next_id") {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    for leftover in raw_db.keys() {
        unconsumed.push(format!("db.{leftover}"));
    }
    for tbl_name in tables.keys() {
        if !WORLD_DB_TABLES.contains(&tbl_name.as_str()) {
            unconsumed.push(format!("db.tables.{tbl_name}"));
        }
    }
    let table_count = tables.len();

    let mut db = WorldDb::new();
    for (k, v) in next_id_obj {
        if let Some(n) = v.as_u64().and_then(|x| u32::try_from(x).ok()) {
            db.next_ids.insert(k, n);
        }
    }
    db.ledger.set_player_id_raw(player_id_parsed);

    import_money_table(&mut db, take_table(&mut tables, "money")?, &mut unconsumed)?;
    import_people(
        &mut db,
        take_table(&mut tables, "people")?,
        player_id_parsed,
        &pools,
        &mut unconsumed,
    )?;
    import_sects(&mut db, take_table(&mut tables, "sects")?, &mut unconsumed)?;
    import_items(
        &mut db,
        take_table(&mut tables, "items")?,
        &pools,
        &mut unconsumed,
    )?;
    import_places(&mut db, take_table(&mut tables, "places")?, &mut unconsumed)?;
    import_regions(
        &mut db,
        take_table(&mut tables, "regions")?,
        &mut unconsumed,
    )?;
    import_provinces(
        &mut db,
        take_table(&mut tables, "provinces")?,
        &mut unconsumed,
    )?;
    import_ties(&mut db, take_table(&mut tables, "ties")?, &mut unconsumed)?;
    import_events(
        &mut db,
        take_table(&mut tables, "events")?,
        &pools.ev_tk,
        &mut unconsumed,
    )?;
    import_auctions(
        &mut db,
        take_table(&mut tables, "auctions")?,
        &mut unconsumed,
    )?;
    import_misc_tables(&mut db, &mut tables, &mut unconsumed)?;
    apply_next_id_floors(&mut db);

    db.rebuild_indices();
    db.audit()?;

    let ledger_gap = db.ledger_gap();
    if !unconsumed.is_empty() {
        return Err(SimError::Invariant {
            reason: format!(
                "{} unconsumed save path(s): {}",
                unconsumed.len(),
                unconsumed
                    .iter()
                    .take(10)
                    .cloned()
                    .collect::<Vec<_>>()
                    .join(", ")
            ),
        });
    }
    if ledger_gap.abs() >= 1e-5 {
        return Err(SimError::Invariant {
            reason: format!("Formula H ledger gap out of bounds: {ledger_gap:.12e}"),
        });
    }

    let report = ImportReport {
        envelope_keys,
        table_count,
        people_count: db.people.len(),
        living_count: db.living().len(),
        items_count: db.items.len(),
        provinces_count: db.provinces.len(),
        sects_count: db.sects.len(),
        places_count: db.places.len(),
        regions_count: db.regions.len(),
        ties_count: db.ties.len(),
        events_count: db.events.len(),
        auctions_count: db.auctions.len(),
        ratings_count: db.ratings.len(),
        ledger_gap,
        unconsumed_paths: unconsumed,
    };

    Ok(ImportedSave {
        session,
        db,
        report,
    })
}
