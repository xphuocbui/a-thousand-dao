//! Wave 1 full-precision Godot JSON save importer (`serde_json/float_roundtrip`).
//!
//! Parses a Godot v3 JSON export (for example `y200_prestate.json`), hydrates
//! compacted records, moves every purse/treasury/pool/stash strictly into
//! [`crate::MoneyLedger`], rebuilds private indices, runs [`WorldDb::audit`],
//! checks Formula H `|ledger_gap()| < 1e-5`, and audits **0 unconsumed save paths**.

use serde::Serialize;
use serde::de::{self, Deserialize, DeserializeSeed, Deserializer, MapAccess, SeqAccess, Visitor};
use serde_json::{Map, Value};
use sim_core::{IdKey, MAX_TABLE_ID, OrdMap, PersonId, SimError, SimResult};

use crate::hydrate_godot::extract_pools;
use crate::import_keys::{
    AUTO_PAUSE_KEYS, FRONTEND_KEYS, RATING_BATCH_KEYS, RATING_PANEL_KEYS, RATING_PANEL_RESULT_KEYS,
    audit_object_keys,
};
use crate::import_tables::{
    import_auctions, import_events, import_items, import_misc_tables, import_money_table,
    import_people, import_places, import_provinces, import_regions, import_sects, import_ties,
    take_table,
};
use crate::session_state::SessionState;
use crate::world_db::{WORLD_DB_TABLES, WorldDb, check_next_id};

/// Known top-level session envelope keys (`41` base + 2 v1 rating mirror + 2 v2 host keys).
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
    "rating_mirror_pending",
    "rating_mirror_current",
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
    "active_diagram_preset",
    "next_fight_seq",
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

/// Insertion-ordered table snapshot preserving Godot JSON key order (`OrdMap` semantics,
/// O(n) zero-clone drain without changing workspace `serde_json` features).
pub(crate) struct RawTable {
    entries: Vec<(String, Value)>,
}

impl RawTable {
    pub(crate) fn empty() -> Self {
        Self {
            entries: Vec::new(),
        }
    }
}

impl IntoIterator for RawTable {
    type Item = (String, Value);
    type IntoIter = std::vec::IntoIter<(String, Value)>;

    fn into_iter(self) -> Self::IntoIter {
        self.entries.into_iter()
    }
}

enum RawTableOrBad {
    Object(RawTable),
    Bad,
}

pub(crate) struct RawTables {
    indices: OrdMap<String, usize>,
    entries: Vec<(String, RawTableOrBad)>,
}

impl RawTables {
    fn len(&self) -> usize {
        self.entries.len()
    }

    fn keys(&self) -> impl Iterator<Item = &str> {
        self.entries.iter().map(|(k, _)| k.as_str())
    }

    pub(crate) fn take(&mut self, name: &str) -> SimResult<RawTable> {
        let Some(idx) = self.indices.shift_remove(name) else {
            return Ok(RawTable::empty());
        };
        let Some(slot) = self.entries.get_mut(idx) else {
            return Ok(RawTable::empty());
        };
        match std::mem::replace(&mut slot.1, RawTableOrBad::Object(RawTable::empty())) {
            RawTableOrBad::Object(t) => Ok(t),
            RawTableOrBad::Bad => Err(SimError::SaveCorrupt {
                reason: format!("db.tables.{name} must be an object"),
            }),
        }
    }
}

enum RawTablesOrBad {
    Object(RawTables),
    Bad,
}

struct RawDb {
    tables: Option<RawTablesOrBad>,
    other: Map<String, Value>,
}

enum RawDbOrBad {
    Object(RawDb),
    Bad,
}

struct RawSaveEnvelope {
    root: Map<String, Value>,
    db: Option<RawDbOrBad>,
}

macro_rules! skip_non_map {
    ($bad:expr) => {
        fn visit_bool<E: de::Error>(self, _v: bool) -> Result<Self::Value, E> {
            Ok($bad)
        }
        fn visit_i64<E: de::Error>(self, _v: i64) -> Result<Self::Value, E> {
            Ok($bad)
        }
        fn visit_u64<E: de::Error>(self, _v: u64) -> Result<Self::Value, E> {
            Ok($bad)
        }
        fn visit_f64<E: de::Error>(self, _v: f64) -> Result<Self::Value, E> {
            Ok($bad)
        }
        fn visit_str<E: de::Error>(self, _v: &str) -> Result<Self::Value, E> {
            Ok($bad)
        }
        fn visit_unit<E: de::Error>(self) -> Result<Self::Value, E> {
            Ok($bad)
        }
        fn visit_seq<A: SeqAccess<'de>>(self, mut seq: A) -> Result<Self::Value, A::Error> {
            while seq.next_element::<de::IgnoredAny>()?.is_some() {}
            Ok($bad)
        }
    };
}

struct StrictJsonValueSeed;
impl<'de> DeserializeSeed<'de> for StrictJsonValueSeed {
    type Value = Value;
    fn deserialize<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        struct V;
        impl<'de> Visitor<'de> for V {
            type Value = Value;
            fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str("JSON value without duplicate object keys")
            }
            fn visit_bool<E: de::Error>(self, v: bool) -> Result<Self::Value, E> {
                Ok(Value::Bool(v))
            }
            fn visit_i64<E: de::Error>(self, v: i64) -> Result<Self::Value, E> {
                Ok(Value::Number(v.into()))
            }
            fn visit_u64<E: de::Error>(self, v: u64) -> Result<Self::Value, E> {
                Ok(Value::Number(v.into()))
            }
            fn visit_f64<E: de::Error>(self, v: f64) -> Result<Self::Value, E> {
                serde_json::Number::from_f64(v)
                    .map(Value::Number)
                    .ok_or_else(|| de::Error::custom(format!("non-finite JSON float {v}")))
            }
            fn visit_str<E: de::Error>(self, v: &str) -> Result<Self::Value, E> {
                Ok(Value::String(v.to_owned()))
            }
            fn visit_string<E: de::Error>(self, v: String) -> Result<Self::Value, E> {
                Ok(Value::String(v))
            }
            fn visit_unit<E: de::Error>(self) -> Result<Self::Value, E> {
                Ok(Value::Null)
            }
            fn visit_seq<A: SeqAccess<'de>>(self, mut seq: A) -> Result<Self::Value, A::Error> {
                let mut out = Vec::new();
                while let Some(elem) = seq.next_element_seed(StrictJsonValueSeed)? {
                    out.push(elem);
                }
                Ok(Value::Array(out))
            }
            fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Self::Value, A::Error> {
                let mut out = Map::new();
                while let Some(k) = map.next_key::<String>()? {
                    if out.contains_key(&k) {
                        return Err(de::Error::custom(format!("duplicate key '{k}'")));
                    }
                    let v = map.next_value_seed(StrictJsonValueSeed)?;
                    out.insert(k, v);
                }
                Ok(Value::Object(out))
            }
        }
        deserializer.deserialize_any(V)
    }
}

struct RawTableOrBadSeed;
impl<'de> DeserializeSeed<'de> for RawTableOrBadSeed {
    type Value = RawTableOrBad;
    fn deserialize<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        struct V;
        impl<'de> Visitor<'de> for V {
            type Value = RawTableOrBad;
            fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str("table object")
            }
            skip_non_map!(RawTableOrBad::Bad);
            fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Self::Value, A::Error> {
                let mut indices: OrdMap<String, usize> = OrdMap::new();
                let mut entries: Vec<(String, Value)> = Vec::new();
                while let Some(k) = map.next_key::<String>()? {
                    if indices.contains_key(&k) {
                        return Err(de::Error::custom(format!("duplicate key '{k}'")));
                    }
                    let v = map.next_value_seed(StrictJsonValueSeed)?;
                    indices.insert(k.clone(), entries.len());
                    entries.push((k, v));
                }
                Ok(RawTableOrBad::Object(RawTable { entries }))
            }
        }
        deserializer.deserialize_any(V)
    }
}

struct RawTablesOrBadSeed;
impl<'de> DeserializeSeed<'de> for RawTablesOrBadSeed {
    type Value = RawTablesOrBad;
    fn deserialize<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        struct V;
        impl<'de> Visitor<'de> for V {
            type Value = RawTablesOrBad;
            fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str("db.tables object")
            }
            skip_non_map!(RawTablesOrBad::Bad);
            fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Self::Value, A::Error> {
                let mut indices: OrdMap<String, usize> = OrdMap::new();
                let mut entries: Vec<(String, RawTableOrBad)> = Vec::new();
                while let Some(k) = map.next_key::<String>()? {
                    if indices.contains_key(&k) {
                        return Err(de::Error::custom(format!("duplicate key '{k}'")));
                    }
                    let v = map.next_value_seed(RawTableOrBadSeed)?;
                    indices.insert(k.clone(), entries.len());
                    entries.push((k, v));
                }
                Ok(RawTablesOrBad::Object(RawTables { indices, entries }))
            }
        }
        deserializer.deserialize_any(V)
    }
}

struct RawDbOrBadSeed;
impl<'de> DeserializeSeed<'de> for RawDbOrBadSeed {
    type Value = RawDbOrBad;
    fn deserialize<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        struct V;
        impl<'de> Visitor<'de> for V {
            type Value = RawDbOrBad;
            fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str("db object")
            }
            skip_non_map!(RawDbOrBad::Bad);
            fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Self::Value, A::Error> {
                let mut tables = None;
                let mut other = Map::new();
                while let Some(k) = map.next_key::<String>()? {
                    if k == "tables" {
                        if tables.is_some() {
                            return Err(de::Error::custom("duplicate key 'tables'"));
                        }
                        tables = Some(map.next_value_seed(RawTablesOrBadSeed)?);
                    } else {
                        if other.contains_key(&k) {
                            return Err(de::Error::custom(format!("duplicate key '{k}'")));
                        }
                        other.insert(k, map.next_value_seed(StrictJsonValueSeed)?);
                    }
                }
                Ok(RawDbOrBad::Object(RawDb { tables, other }))
            }
        }
        deserializer.deserialize_any(V)
    }
}

impl<'de> Deserialize<'de> for RawSaveEnvelope {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        struct V;
        impl<'de> Visitor<'de> for V {
            type Value = RawSaveEnvelope;
            fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str("Godot JSON save envelope object")
            }
            fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Self::Value, A::Error> {
                let mut root = Map::new();
                let mut db = None;
                while let Some(k) = map.next_key::<String>()? {
                    if k == "db" {
                        if db.is_some() {
                            return Err(de::Error::custom("duplicate key 'db'"));
                        }
                        db = Some(map.next_value_seed(RawDbOrBadSeed)?);
                    } else {
                        if root.contains_key(&k) {
                            return Err(de::Error::custom(format!("duplicate key '{k}'")));
                        }
                        root.insert(k, map.next_value_seed(StrictJsonValueSeed)?);
                    }
                }
                Ok(RawSaveEnvelope { root, db })
            }
        }
        deserializer.deserialize_map(V)
    }
}

/// Imports a full-precision Godot v3 JSON save byte slice into `(SessionState, WorldDb)`.
pub fn import_godot_json_save(bytes: &[u8]) -> SimResult<ImportedSave> {
    let env: RawSaveEnvelope =
        serde_json::from_slice(bytes).map_err(|err| SimError::SaveCorrupt {
            reason: format!("invalid Godot JSON save: {err}"),
        })?;
    let mut root = env.root;

    let mut unconsumed = Vec::new();
    for key in root.keys() {
        if !ENVELOPE_KEYS.contains(&key.as_str()) {
            unconsumed.push(format!("envelope.{key}"));
        }
    }
    let envelope_keys = root.len() + usize::from(env.db.is_some());

    let mut raw_db = match env.db {
        Some(RawDbOrBad::Object(d)) => d,
        _ => {
            return Err(SimError::SaveCorrupt {
                reason: "Godot JSON save missing object 'db'".to_owned(),
            });
        }
    };

    for rating_field in [
        "rating_pending",
        "rating_current",
        "rating_mirror_pending",
        "rating_mirror_current",
    ] {
        if let Some(rb) = root.get(rating_field).and_then(Value::as_object) {
            audit_object_keys(rb, RATING_BATCH_KEYS, rating_field, &mut unconsumed);
            if let Some(panels) = rb.get("panels").and_then(Value::as_array) {
                for (i, panel) in panels.iter().enumerate() {
                    if let Some(pobj) = panel.as_object() {
                        audit_object_keys(
                            pobj,
                            RATING_PANEL_KEYS,
                            &format!("{rating_field}.panels[{i}]"),
                            &mut unconsumed,
                        );
                        if let Some(res) = pobj.get("result").and_then(Value::as_object) {
                            audit_object_keys(
                                res,
                                RATING_PANEL_RESULT_KEYS,
                                &format!("{rating_field}.panels[{i}].result"),
                                &mut unconsumed,
                            );
                        }
                    }
                }
            }
        }
    }

    if let Some(fe) = root.get_mut("frontend").and_then(Value::as_object_mut) {
        audit_object_keys(fe, FRONTEND_KEYS, "frontend", &mut unconsumed);
        if let Some(ap) = fe.get("observer_auto_pause").and_then(Value::as_object) {
            audit_object_keys(
                ap,
                AUTO_PAUSE_KEYS,
                "frontend.observer_auto_pause",
                &mut unconsumed,
            );
        }
        if let Some(legacy_lens) = fe.remove("map_lens") {
            if let Some(canon) = fe.get("observer_map_lens") {
                if canon != &legacy_lens {
                    return Err(SimError::SaveCorrupt {
                        reason: format!(
                            "conflicting frontend.observer_map_lens ({canon}) and map_lens ({legacy_lens})"
                        ),
                    });
                }
            } else {
                fe.insert("observer_map_lens".to_owned(), legacy_lens);
            }
        }
    }

    let session: SessionState =
        serde_json::from_value(Value::Object(root)).map_err(|err| SimError::SaveCorrupt {
            reason: format!("failed to decode session envelope: {err}"),
        })?;
    if session.version != 3 {
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "unsupported Godot save version {}, expected 3",
                session.version
            ),
        });
    }
    if !(0..=3).contains(&session.season) {
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "invalid Godot save season {}, expected 0..=3",
                session.season
            ),
        });
    }

    let player_id_parsed: Option<PersonId> = if session.player_id.is_empty() {
        None
    } else {
        let pid: PersonId = session
            .player_id
            .parse()
            .map_err(|err| SimError::SaveCorrupt {
                reason: format!("invalid player_id '{}': {err}", session.player_id),
            })?;
        if pid.get() > MAX_TABLE_ID {
            return Err(SimError::SaveCorrupt {
                reason: format!("player_id '{pid}' exceeds {MAX_TABLE_ID}"),
            });
        }
        Some(pid)
    };

    let pools = extract_pools(&mut raw_db.other)?;
    let mut tables = match raw_db.tables {
        Some(RawTablesOrBad::Object(t)) => t,
        _ => {
            return Err(SimError::SaveCorrupt {
                reason: "save 'db' missing object 'tables'".to_owned(),
            });
        }
    };
    let next_id_obj = match raw_db.other.remove("next_id") {
        Some(Value::Object(m)) => m,
        None => Map::new(),
        Some(_) => {
            return Err(SimError::SaveCorrupt {
                reason: "save 'db.next_id' must be an object".to_owned(),
            });
        }
    };
    for leftover in raw_db.other.keys() {
        unconsumed.push(format!("db.{leftover}"));
    }
    for tbl_name in tables.keys() {
        if !WORLD_DB_TABLES.contains(&tbl_name) {
            unconsumed.push(format!("db.tables.{tbl_name}"));
        }
    }
    let table_count = tables.len();

    let mut db = WorldDb::new();
    for (k, v) in next_id_obj {
        let n = v
            .as_u64()
            .and_then(|x| u32::try_from(x).ok())
            .ok_or_else(|| SimError::SaveCorrupt {
                reason: format!("db.next_id[{k}] must be a u32 integer, got {v}"),
            })?;
        check_next_id(n)?;
        db.next_ids.insert(k, n);
    }
    db.ledger.set_player_id_raw(player_id_parsed);

    let abs_season = session
        .year
        .saturating_mul(4)
        .saturating_add(session.season);
    import_money_table(&mut db, take_table(&mut tables, "money")?, &mut unconsumed)?;
    import_people(
        &mut db,
        take_table(&mut tables, "people")?,
        player_id_parsed,
        abs_season,
        &pools,
        &mut unconsumed,
    )?;
    if let Some(pid) = player_id_parsed
        && db.people.get(pid).is_none()
    {
        return Err(SimError::SaveCorrupt {
            reason: format!("player_id '{pid}' not found in db.tables.people"),
        });
    }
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
        player_id_parsed,
        &mut unconsumed,
    )?;
    import_misc_tables(&mut db, &mut tables, &mut unconsumed)?;
    db.apply_next_id_floors();
    crate::normalize_world_empty_sentinels(&mut db);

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
    if !ledger_gap.is_finite() || ledger_gap.abs() >= 1e-5 {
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
