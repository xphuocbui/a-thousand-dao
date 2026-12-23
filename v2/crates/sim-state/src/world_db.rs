//! Authoritative 22-table [`WorldDb`] backed by dense monotonic [`Table`]s and private indices.
//!
//! All secondary indices (`living`, `by_sect`, `by_province`, `by_place`, `by_clan`,
//! `items_by_owner`, `items_by_named`, `ties_by_person`, `ties_pair`) are private,
//! updated eagerly via setters, and verified by [`WorldDb::audit`].

use serde::{Deserialize, Serialize};
use sim_core::{
    AuctionId, EventId, IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId,
    SimError, SimResult, Table, TieId,
};
use sim_data::{
    AuctionRecord, EventRecord, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord,
    PlaceRecord, ProvinceRecord, QuestBoardRecord, QuestMetaRecord, QuestRecord, RatingRecord,
    RegionRecord, SectRecord, StandingRecord, TieRecord, WorldNamedRecords,
};

use crate::events::EventStore;
use crate::ledger::MoneyLedger;

/// Canonical list of all 22 WorldDB table names in `state_census.json` order.
pub const WORLD_DB_TABLES: &[&str] = &[
    "auctions",
    "event_flags",
    "event_followups",
    "event_meta",
    "event_stories",
    "events",
    "great_projects",
    "items",
    "markets",
    "money",
    "people",
    "places",
    "provinces",
    "quest_boards",
    "quest_meta",
    "quests",
    "ratings",
    "regions",
    "sects",
    "standing",
    "ties",
    "world",
];

/// Serializable snapshot of a [`Table`] preserving exact insertion order and tombstones.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
struct TableSnapshot<T> {
    next_id: u32,
    entries: Vec<(u32, T)>,
}

fn serialize_table<Id: sim_core::IdKey, T: Serialize, S: serde::Serializer>(
    table: &Table<Id, T>,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let entries: Vec<(u32, &T)> = table.iter().map(|(id, v)| (id.get(), v)).collect();
    #[derive(Serialize)]
    struct Snap<'a, T> {
        next_id: u32,
        entries: Vec<(u32, &'a T)>,
    }
    Snap {
        next_id: table.next_id(),
        entries,
    }
    .serialize(serializer)
}

fn deserialize_table<'de, Id: sim_core::IdKey, T: Deserialize<'de>, D: serde::Deserializer<'de>>(
    deserializer: D,
) -> Result<Table<Id, T>, D::Error> {
    let snap = TableSnapshot::<T>::deserialize(deserializer)?;
    let mut table = Table::new();
    for (raw, val) in snap.entries {
        let id = Id::from_raw(raw).ok_or_else(|| serde::de::Error::custom("zero id in table"))?;
        table.insert_with_id(id, val);
    }
    table.set_next_id_floor(snap.next_id);
    Ok(table)
}

/// Parses a Godot legacy table ID with a specified prefix (`"v12"` -> `ProvinceId(12)`).
pub fn parse_prefixed_id<Id: sim_core::IdKey>(prefix: &str, raw: &str) -> Option<Id> {
    let digits = raw.strip_prefix(prefix)?;
    let n: u32 = digits.parse().ok()?;
    Id::from_raw(n)
}

/// Authoritative world database storing all 22 tables, [`MoneyLedger`], and private indices.
#[derive(Debug, Default, Clone, Serialize, Deserialize)]
pub struct WorldDb {
    /// People table (living and dead; `PersonRecord` has zero `linh_thach` field).
    #[serde(
        serialize_with = "serialize_table",
        deserialize_with = "deserialize_table"
    )]
    pub people: Table<PersonId, PersonRecord>,
    /// Items table.
    #[serde(
        serialize_with = "serialize_table",
        deserialize_with = "deserialize_table"
    )]
    pub items: Table<ItemId, ItemRecord>,
    /// Sects table (`SectRecord` has zero `treasury` field).
    #[serde(
        serialize_with = "serialize_table",
        deserialize_with = "deserialize_table"
    )]
    pub sects: Table<SectId, SectRecord>,
    /// Places table (legacy prefix `"l"`).
    #[serde(
        serialize_with = "serialize_table",
        deserialize_with = "deserialize_table"
    )]
    pub places: Table<PlaceId, PlaceRecord>,
    /// Regions table.
    #[serde(
        serialize_with = "serialize_table",
        deserialize_with = "deserialize_table"
    )]
    pub regions: Table<RegionId, RegionRecord>,
    /// Provinces table (legacy prefix `"v"`).
    #[serde(
        serialize_with = "serialize_table",
        deserialize_with = "deserialize_table"
    )]
    pub provinces: Table<ProvinceId, ProvinceRecord>,
    /// Chronicle / world events table.
    #[serde(
        serialize_with = "serialize_table",
        deserialize_with = "deserialize_table"
    )]
    pub events: Table<EventId, EventRecord>,
    /// Relationship ties table.
    #[serde(
        serialize_with = "serialize_table",
        deserialize_with = "deserialize_table"
    )]
    pub ties: Table<TieId, TieRecord>,
    /// Auctions table (legacy prefix `"c"`).
    #[serde(
        serialize_with = "serialize_table",
        deserialize_with = "deserialize_table"
    )]
    pub auctions: Table<AuctionId, AuctionRecord>,
    /// Combat ratings table (keyed by `"p1"` or `"~season"`).
    pub ratings: OrdMap<String, RatingRecord>,
    /// Person-sect standing table.
    pub standing: OrdMap<String, StandingRecord>,
    /// Regional market records (`mk:s*`, `mk_calibration`, `mk_links`, `mk_world_shares`).
    pub markets: OrdMap<String, MarketRecord>,
    /// Sole owner of all Linh Thach balances (`money`, `people.linh_thach`, `sects.treasury`).
    pub ledger: MoneyLedger,
    /// Event flags, follow-ups, story instances, and event meta (`event_*` 4 tables).
    pub event_store: EventStore,
    /// Active quests table.
    pub quests: OrdMap<String, QuestRecord>,
    /// Quest boards table.
    pub quest_boards: OrdMap<String, QuestBoardRecord>,
    /// Quest metadata table.
    pub quest_meta: OrdMap<String, QuestMetaRecord>,
    /// Great projects table.
    pub great_projects: OrdMap<String, GreatProjectRecord>,
    /// Named `world` table records (`w_*`, 12 slots).
    pub world: WorldNamedRecords,
    /// Persisted `db.next_id` monotonic floors across all 22 tables.
    pub next_ids: OrdMap<String, u32>,

    // --- Private eager secondary indices (verified by WorldDb::audit) ---
    living: Vec<PersonId>,
    by_sect: OrdMap<SectId, Vec<PersonId>>,
    by_province: OrdMap<ProvinceId, Vec<PersonId>>,
    by_place: OrdMap<PlaceId, Vec<PersonId>>,
    by_clan: OrdMap<String, Vec<PersonId>>,
    items_by_owner: OrdMap<String, Vec<ItemId>>,
    items_by_named: Vec<ItemId>,
    ties_by_person: OrdMap<PersonId, Vec<TieId>>,
    ties_pair: OrdMap<(u32, u32), TieId>,
}

impl WorldDb {
    /// Creates an empty [`WorldDb`].
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Returns the static data skeleton version string (kept for crate smoke tests).
    #[must_use]
    pub fn empty_data_version() -> String {
        sim_data::GameData::empty().version
    }

    // --- Read-only index accessors ---

    /// Explicit living person order matching legacy `world_db.gd:2872`.
    #[must_use]
    pub fn living(&self) -> &[PersonId] {
        &self.living
    }

    /// Living members of `sect_id`.
    #[must_use]
    pub fn by_sect(&self, sect_id: SectId) -> &[PersonId] {
        self.by_sect.get(&sect_id).map_or(&[], Vec::as_slice)
    }

    /// Living people currently located inside `province_id` (via `places[location_id].province_id`).
    #[must_use]
    pub fn by_province(&self, province_id: ProvinceId) -> &[PersonId] {
        self.by_province
            .get(&province_id)
            .map_or(&[], Vec::as_slice)
    }

    /// Living people currently located at `place_id`.
    #[must_use]
    pub fn by_place(&self, place_id: PlaceId) -> &[PersonId] {
        self.by_place.get(&place_id).map_or(&[], Vec::as_slice)
    }

    /// People belonging to `clan_id`.
    #[must_use]
    pub fn by_clan(&self, clan_id: &str) -> &[PersonId] {
        self.by_clan
            .get(&clan_id.to_owned())
            .map_or(&[], Vec::as_slice)
    }

    /// Items owned by `owner_key` (`"p1"`, `"l220"`, `"market:..."`, `"auction:..."`).
    #[must_use]
    pub fn items_by_owner(&self, owner_key: &str) -> &[ItemId] {
        self.items_by_owner
            .get(&owner_key.to_owned())
            .map_or(&[], Vec::as_slice)
    }

    /// All named relic item IDs.
    #[must_use]
    pub fn items_by_named(&self) -> &[ItemId] {
        &self.items_by_named
    }

    /// All ties referencing `person_id`.
    #[must_use]
    pub fn ties_by_person(&self, person_id: PersonId) -> &[TieId] {
        self.ties_by_person
            .get(&person_id)
            .map_or(&[], Vec::as_slice)
    }

    /// Canonical tie ID connecting `(a, b)` regardless of argument order.
    #[must_use]
    pub fn tie_by_pair(&self, a: PersonId, b: PersonId) -> Option<TieId> {
        let key = canonical_pair(a, b);
        self.ties_pair.get(&key).copied()
    }

    // --- Controlled setters keeping private indices consistent ---

    /// Inserts or replaces a person and updates all person indices eagerly.
    pub fn upsert_person(&mut self, id: PersonId, record: PersonRecord) {
        if self.people.get(id).is_some() {
            self.detach_person_indices(id);
        }
        self.people.insert_with_id(id, record);
        self.attach_person_indices(id);
    }

    /// Updates a person's `alive` flag and keeps `living` / spatial / sect indices in sync.
    pub fn set_person_alive(&mut self, id: PersonId, alive: bool) -> SimResult<()> {
        if self.people.get(id).is_none() {
            return Err(SimError::NotFound {
                kind: "person",
                id: id.to_string(),
            });
        }
        self.detach_person_indices(id);
        if let Some(p) = self.people.get_mut(id) {
            p.alive = alive;
        }
        self.attach_person_indices(id);
        Ok(())
    }

    /// Updates a person's `sect_id` and updates `by_sect`.
    pub fn set_person_sect(&mut self, id: PersonId, sect_id: Option<SectId>) -> SimResult<()> {
        if self.people.get(id).is_none() {
            return Err(SimError::NotFound {
                kind: "person",
                id: id.to_string(),
            });
        }
        self.detach_person_indices(id);
        if let Some(p) = self.people.get_mut(id) {
            p.sect_id = sect_id.map(|s| s.to_string());
        }
        self.attach_person_indices(id);
        Ok(())
    }

    /// Updates a person's `location_id` and keeps `by_place` and `by_province` in sync.
    pub fn set_person_location(
        &mut self,
        id: PersonId,
        place_id: Option<PlaceId>,
    ) -> SimResult<()> {
        if self.people.get(id).is_none() {
            return Err(SimError::NotFound {
                kind: "person",
                id: id.to_string(),
            });
        }
        self.detach_person_indices(id);
        if let Some(p) = self.people.get_mut(id) {
            p.location_id = place_id.map(|l| format!("l{}", l.get()));
        }
        self.attach_person_indices(id);
        Ok(())
    }

    /// Inserts or replaces an item and updates `items_by_owner` and `items_by_named`.
    pub fn upsert_item(&mut self, id: ItemId, record: ItemRecord) {
        if self.items.get(id).is_some() {
            self.detach_item_indices(id);
        }
        self.items.insert_with_id(id, record);
        self.attach_item_indices(id);
    }

    /// Updates an item's `owner_id` and keeps `items_by_owner` in sync.
    pub fn set_item_owner(&mut self, id: ItemId, owner_id: Option<String>) -> SimResult<()> {
        if self.items.get(id).is_none() {
            return Err(SimError::NotFound {
                kind: "item",
                id: id.to_string(),
            });
        }
        self.detach_item_indices(id);
        if let Some(it) = self.items.get_mut(id) {
            it.owner_id = owner_id;
        }
        self.attach_item_indices(id);
        Ok(())
    }

    /// Inserts or replaces a tie and updates `ties_by_person` and `ties_pair`.
    pub fn upsert_tie(&mut self, id: TieId, record: TieRecord) {
        if self.ties.get(id).is_some() {
            self.detach_tie_indices(id);
        }
        self.ties.insert_with_id(id, record);
        self.attach_tie_indices(id);
    }

    /// Removes a tie and updates `ties_by_person` and `ties_pair`.
    pub fn remove_tie(&mut self, id: TieId) -> Option<TieRecord> {
        self.detach_tie_indices(id);
        self.ties.remove(id)
    }

    /// Formula H money conservation gap summed in exact `people` + `sects` table order.
    #[must_use]
    pub fn ledger_gap(&self) -> f64 {
        let people_order: Vec<PersonId> = self.people.iter().map(|(id, _)| id).collect();
        let sect_order: Vec<SectId> = self.sects.iter().map(|(id, _)| id).collect();
        self.ledger.ledger_gap(&people_order, &sect_order)
    }

    /// Rebuilds all 9 private secondary indices deterministically from authoritative tables.
    pub fn rebuild_indices(&mut self) {
        let built = self.compute_indices();
        self.living = built.living;
        self.by_sect = built.by_sect;
        self.by_province = built.by_province;
        self.by_place = built.by_place;
        self.by_clan = built.by_clan;
        self.items_by_owner = built.items_by_owner;
        self.items_by_named = built.items_by_named;
        self.ties_by_person = built.ties_by_person;
        self.ties_pair = built.ties_pair;
    }

    /// Verifies that every private index equals a clean rebuild AND checks escrow consistency.
    pub fn audit(&self) -> SimResult<()> {
        let expected = self.compute_indices();
        if self.living != expected.living {
            return Err(SimError::Invariant {
                reason: format!(
                    "living index mismatch: actual={}, expected={}",
                    self.living.len(),
                    expected.living.len()
                ),
            });
        }
        if self.by_sect != expected.by_sect {
            return Err(SimError::Invariant {
                reason: "by_sect index mismatch".to_owned(),
            });
        }
        if self.by_province != expected.by_province {
            return Err(SimError::Invariant {
                reason: "by_province index mismatch".to_owned(),
            });
        }
        if self.by_place != expected.by_place {
            return Err(SimError::Invariant {
                reason: "by_place index mismatch".to_owned(),
            });
        }
        if self.by_clan != expected.by_clan {
            return Err(SimError::Invariant {
                reason: "by_clan index mismatch".to_owned(),
            });
        }
        if self.items_by_owner != expected.items_by_owner {
            return Err(SimError::Invariant {
                reason: "items_by_owner index mismatch".to_owned(),
            });
        }
        if self.items_by_named != expected.items_by_named {
            return Err(SimError::Invariant {
                reason: "items_by_named index mismatch".to_owned(),
            });
        }
        if self.ties_by_person != expected.ties_by_person {
            return Err(SimError::Invariant {
                reason: "ties_by_person index mismatch".to_owned(),
            });
        }
        if self.ties_pair != expected.ties_pair {
            return Err(SimError::Invariant {
                reason: "ties_pair index mismatch".to_owned(),
            });
        }
        self.ledger.check_escrow_invariant()?;
        Ok(())
    }

    #[cfg(test)]
    pub(crate) fn corrupt_living_for_test(&mut self, bogus: PersonId) {
        self.living.push(bogus);
    }

    fn province_of_place(&self, place_id: PlaceId) -> Option<ProvinceId> {
        let place = self.places.get(place_id)?;
        let prov_str = place.province_id.as_deref()?;
        parse_prefixed_id("v", prov_str)
    }

    fn compute_indices(&self) -> BuiltIndices {
        let mut out = BuiltIndices::default();
        for (id, p) in self.people.iter() {
            if let Some(clan) = p.clan_id.as_deref()
                && !clan.is_empty()
            {
                push_vec(&mut out.by_clan, clan.to_owned(), id);
            }
            if !p.alive {
                continue;
            }
            out.living.push(id);
            if let Some(sect) = p.sect_id.as_deref().and_then(|s| s.parse().ok()) {
                push_vec(&mut out.by_sect, sect, id);
            }
            if let Some(place) = p
                .location_id
                .as_deref()
                .and_then(|s| parse_prefixed_id("l", s))
            {
                push_vec(&mut out.by_place, place, id);
                if let Some(prov) = self.province_of_place(place) {
                    push_vec(&mut out.by_province, prov, id);
                }
            }
        }
        for (id, it) in self.items.iter() {
            if let Some(owner) = it.owner_id.as_deref()
                && !owner.is_empty()
            {
                push_vec(&mut out.items_by_owner, owner.to_owned(), id);
            }
            if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
                out.items_by_named.push(id);
            }
        }
        for (id, tie) in self.ties.iter() {
            let a = tie.a.parse::<PersonId>().ok();
            let b = tie.b.parse::<PersonId>().ok();
            if let Some(pa) = a {
                push_vec(&mut out.ties_by_person, pa, id);
            }
            if let Some(pb) = b
                && Some(pb) != a
            {
                push_vec(&mut out.ties_by_person, pb, id);
            }
            if let (Some(pa), Some(pb)) = (a, b) {
                out.ties_pair.insert(canonical_pair(pa, pb), id);
            }
        }
        out
    }

    fn detach_person_indices(&mut self, id: PersonId) {
        let Some(p) = self.people.get(id) else {
            return;
        };
        let clan = p.clan_id.clone();
        let sect = p.sect_id.as_deref().and_then(|s| s.parse().ok());
        let place = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id("l", s));
        let prov = place.and_then(|pl| self.province_of_place(pl));
        if let Some(c) = clan {
            remove_vec(&mut self.by_clan, &c, id);
        }
        retain_remove(&mut self.living, id);
        if let Some(s) = sect {
            remove_vec(&mut self.by_sect, &s, id);
        }
        if let Some(pl) = place {
            remove_vec(&mut self.by_place, &pl, id);
        }
        if let Some(pr) = prov {
            remove_vec(&mut self.by_province, &pr, id);
        }
    }

    fn attach_person_indices(&mut self, id: PersonId) {
        let Some(p) = self.people.get(id) else {
            return;
        };
        let alive = p.alive;
        let clan = p.clan_id.clone();
        let sect = p.sect_id.as_deref().and_then(|s| s.parse().ok());
        let place = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id("l", s));
        let prov = place.and_then(|pl| self.province_of_place(pl));
        if let Some(c) = clan
            && !c.is_empty()
        {
            push_vec(&mut self.by_clan, c, id);
        }
        if !alive {
            return;
        }
        self.living.push(id);
        if let Some(s) = sect {
            push_vec(&mut self.by_sect, s, id);
        }
        if let Some(pl) = place {
            push_vec(&mut self.by_place, pl, id);
        }
        if let Some(pr) = prov {
            push_vec(&mut self.by_province, pr, id);
        }
    }

    fn detach_item_indices(&mut self, id: ItemId) {
        let Some(it) = self.items.get(id) else {
            return;
        };
        if let Some(owner) = it.owner_id.clone() {
            remove_vec(&mut self.items_by_owner, &owner, id);
        }
        if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
            retain_remove(&mut self.items_by_named, id);
        }
    }

    fn attach_item_indices(&mut self, id: ItemId) {
        let Some(it) = self.items.get(id) else {
            return;
        };
        if let Some(owner) = it.owner_id.clone()
            && !owner.is_empty()
        {
            push_vec(&mut self.items_by_owner, owner, id);
        }
        if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
            self.items_by_named.push(id);
        }
    }

    fn detach_tie_indices(&mut self, id: TieId) {
        let Some(tie) = self.ties.get(id) else {
            return;
        };
        let a = tie.a.parse::<PersonId>().ok();
        let b = tie.b.parse::<PersonId>().ok();
        if let Some(pa) = a {
            remove_vec(&mut self.ties_by_person, &pa, id);
        }
        if let Some(pb) = b
            && Some(pb) != a
        {
            remove_vec(&mut self.ties_by_person, &pb, id);
        }
        if let (Some(pa), Some(pb)) = (a, b) {
            self.ties_pair.shift_remove(&canonical_pair(pa, pb));
        }
    }

    fn attach_tie_indices(&mut self, id: TieId) {
        let Some(tie) = self.ties.get(id) else {
            return;
        };
        let a = tie.a.parse::<PersonId>().ok();
        let b = tie.b.parse::<PersonId>().ok();
        if let Some(pa) = a {
            push_vec(&mut self.ties_by_person, pa, id);
        }
        if let Some(pb) = b
            && Some(pb) != a
        {
            push_vec(&mut self.ties_by_person, pb, id);
        }
        if let (Some(pa), Some(pb)) = (a, b) {
            self.ties_pair.insert(canonical_pair(pa, pb), id);
        }
    }
}

#[derive(Default)]
struct BuiltIndices {
    living: Vec<PersonId>,
    by_sect: OrdMap<SectId, Vec<PersonId>>,
    by_province: OrdMap<ProvinceId, Vec<PersonId>>,
    by_place: OrdMap<PlaceId, Vec<PersonId>>,
    by_clan: OrdMap<String, Vec<PersonId>>,
    items_by_owner: OrdMap<String, Vec<ItemId>>,
    items_by_named: Vec<ItemId>,
    ties_by_person: OrdMap<PersonId, Vec<TieId>>,
    ties_pair: OrdMap<(u32, u32), TieId>,
}

fn canonical_pair(a: PersonId, b: PersonId) -> (u32, u32) {
    let x = a.get();
    let y = b.get();
    if x <= y { (x, y) } else { (y, x) }
}

fn push_vec<K: Eq + std::hash::Hash, V>(map: &mut OrdMap<K, Vec<V>>, key: K, val: V) {
    if let Some(vec) = map.get_mut(&key) {
        vec.push(val);
    } else {
        map.insert(key, vec![val]);
    }
}

fn remove_vec<K: Eq + std::hash::Hash, V: PartialEq>(map: &mut OrdMap<K, Vec<V>>, key: &K, val: V) {
    let remove_entry = if let Some(vec) = map.get_mut(key) {
        retain_remove(vec, val);
        vec.is_empty()
    } else {
        false
    };
    if remove_entry {
        map.shift_remove(key);
    }
}

fn retain_remove<V: PartialEq>(vec: &mut Vec<V>, val: V) {
    if let Some(pos) = vec.iter().position(|x| *x == val) {
        vec.remove(pos);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn audit_detects_living_index_corruption() {
        let mut db = WorldDb::new();
        let bogus = PersonId::from_u32(99).expect("bogus id");
        db.corrupt_living_for_test(bogus);
        assert!(db.audit().is_err());
    }
}
