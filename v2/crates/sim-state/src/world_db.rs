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
    /// Incremental dirty queue of people needing relationship hook refreshes.
    hook_dirty_people: OrdMap<PersonId, ()>,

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

    // --- Transient table-insertion-order slot caches (rebuilt lazily, never serialized) ---
    #[serde(skip)]
    people_slots: SlotOrderCache,
    #[serde(skip)]
    items_slots: SlotOrderCache,
    #[serde(skip)]
    ties_slots: SlotOrderCache,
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
        let existed = self.people.get(id).is_some();
        if existed {
            self.detach_person_indices(id);
        }
        self.people.insert_with_id(id, record);
        if !existed {
            self.record_appended_person_slot(id);
        }
        self.attach_person_indices(id, !existed);
    }

    /// Updates a person's `alive` flag and keeps `living` / spatial / sect indices in sync.
    pub fn set_person_alive(&mut self, id: PersonId, alive: bool) -> SimResult<()> {
        let Some(old_alive) = self.people.get(id).map(|p| p.alive) else {
            return Err(SimError::NotFound {
                kind: "person",
                id: id.to_string(),
            });
        };
        if old_alive == alive {
            return Ok(());
        }
        self.detach_person_indices(id);
        if let Some(p) = self.people.get_mut(id) {
            p.alive = alive;
        }
        self.attach_person_indices(id, false);
        Ok(())
    }

    /// Updates a person's `sect_id` and updates `by_sect`.
    pub fn set_person_sect(&mut self, id: PersonId, sect_id: Option<SectId>) -> SimResult<()> {
        let Some((alive, old_sect)) = self
            .people
            .get(id)
            .map(|p| (p.alive, p.sect_id.as_deref().and_then(|s| s.parse().ok())))
        else {
            return Err(SimError::NotFound {
                kind: "person",
                id: id.to_string(),
            });
        };
        if old_sect == sect_id {
            return Ok(());
        }
        if alive && let Some(s) = old_sect {
            remove_vec(&mut self.by_sect, &s, id);
        }
        if let Some(p) = self.people.get_mut(id) {
            p.sect_id = sect_id.map(|s| s.to_string());
        }
        if alive && let Some(s) = sect_id {
            self.ensure_people_slots();
            put_vec(&mut self.by_sect, s, id, Some(&self.people_slots));
        }
        Ok(())
    }

    /// Updates a person's `location_id` and keeps `by_place` and `by_province` in sync.
    pub fn set_person_location(
        &mut self,
        id: PersonId,
        place_id: Option<PlaceId>,
    ) -> SimResult<()> {
        let Some((alive, old_place)) = self.people.get(id).map(|p| {
            (
                p.alive,
                p.location_id
                    .as_deref()
                    .and_then(|s| parse_prefixed_id("l", s)),
            )
        }) else {
            return Err(SimError::NotFound {
                kind: "person",
                id: id.to_string(),
            });
        };
        if old_place == place_id {
            return Ok(());
        }
        let old_prov = old_place.and_then(|pl| self.province_of_place(pl));
        let new_prov = place_id.and_then(|pl| self.province_of_place(pl));
        if alive {
            if let Some(pl) = old_place {
                remove_vec(&mut self.by_place, &pl, id);
            }
            if let Some(pr) = old_prov {
                remove_vec(&mut self.by_province, &pr, id);
            }
        }
        if let Some(p) = self.people.get_mut(id) {
            p.location_id = place_id.map(|l| format!("l{}", l.get()));
        }
        if alive {
            self.ensure_people_slots();
            if let Some(pl) = place_id {
                put_vec(&mut self.by_place, pl, id, Some(&self.people_slots));
            }
            if let Some(pr) = new_prov {
                put_vec(&mut self.by_province, pr, id, Some(&self.people_slots));
            }
        }
        Ok(())
    }

    /// Inserts or replaces an item and updates `items_by_owner` and `items_by_named`.
    pub fn upsert_item(&mut self, id: ItemId, record: ItemRecord) {
        let existed = self.items.get(id).is_some();
        if existed {
            self.detach_item_indices(id);
        }
        self.items.insert_with_id(id, record);
        if !existed {
            self.record_appended_item_slot(id);
        }
        self.attach_item_indices(id, !existed);
    }

    /// Updates an item's `owner_id` and keeps `items_by_owner` in sync.
    pub fn set_item_owner(&mut self, id: ItemId, owner_id: Option<String>) -> SimResult<()> {
        let Some(old_owner) = self.items.get(id).map(|it| it.owner_id.clone()) else {
            return Err(SimError::NotFound {
                kind: "item",
                id: id.to_string(),
            });
        };
        if old_owner == owner_id {
            return Ok(());
        }
        if let Some(owner) = old_owner {
            remove_vec(&mut self.items_by_owner, &owner, id);
        }
        if let Some(it) = self.items.get_mut(id) {
            it.owner_id = owner_id.clone();
        }
        if let Some(owner) = owner_id
            && !owner.is_empty()
        {
            self.ensure_items_slots();
            put_vec(&mut self.items_by_owner, owner, id, Some(&self.items_slots));
        }
        Ok(())
    }

    /// Inserts or replaces a tie and updates `ties_by_person` and `ties_pair`.
    pub fn upsert_tie(&mut self, id: TieId, record: TieRecord) {
        let existed = self.ties.get(id).is_some();
        if existed {
            self.detach_tie_indices(id);
        }
        self.ties.insert_with_id(id, record);
        if !existed {
            self.record_appended_tie_slot(id);
        }
        self.attach_tie_indices(id, !existed);
    }

    /// Removes a tie and updates `ties_by_person` and `ties_pair`.
    pub fn remove_tie(&mut self, id: TieId) -> Option<TieRecord> {
        self.detach_tie_indices(id);
        self.ties.remove(id)
    }

    /// Allocates the next monotonic 1-based ID for `table`, honoring `next_ids` and table floors.
    pub fn alloc_id(&mut self, table: &str) -> u32 {
        let table_floor = match table {
            "people" => self.people.next_id(),
            "items" => self.items.next_id(),
            "sects" => self.sects.next_id(),
            "places" => self.places.next_id(),
            "regions" => self.regions.next_id(),
            "provinces" => self.provinces.next_id(),
            "events" => self.events.next_id(),
            "ties" => self.ties.next_id(),
            "auctions" => self.auctions.next_id(),
            _ => 1,
        };
        let key = table.to_owned();
        let persisted_floor = self.next_ids.get(&key).copied().unwrap_or(1);
        let id = table_floor.max(persisted_floor).max(1);
        let next = id.saturating_add(1);
        self.next_ids.insert(key, next);
        match table {
            "people" => self.people.set_next_id_floor(next),
            "items" => self.items.set_next_id_floor(next),
            "sects" => self.sects.set_next_id_floor(next),
            "places" => self.places.set_next_id_floor(next),
            "regions" => self.regions.set_next_id_floor(next),
            "provinces" => self.provinces.set_next_id_floor(next),
            "events" => self.events.set_next_id_floor(next),
            "ties" => self.ties.set_next_id_floor(next),
            "auctions" => self.auctions.set_next_id_floor(next),
            _ => {}
        }
        id
    }

    /// Inserts or replaces a sect record preserving table order.
    pub fn upsert_sect(&mut self, id: SectId, record: SectRecord) {
        self.sects.insert_with_id(id, record);
    }

    /// Inserts or replaces an event record preserving table order.
    pub fn upsert_event(&mut self, id: EventId, record: EventRecord) {
        self.events.insert_with_id(id, record);
    }

    /// Inserts or replaces an auction record preserving table order.
    pub fn upsert_auction(&mut self, id: AuctionId, record: AuctionRecord) {
        self.auctions.insert_with_id(id, record);
    }

    /// Removes an item record and eagerly detaches its secondary indices.
    pub fn remove_item(&mut self, id: ItemId) -> Option<ItemRecord> {
        self.detach_item_indices(id);
        self.items.remove(id)
    }

    /// Removes an event record preserving table invariants.
    pub fn remove_event(&mut self, id: EventId) -> Option<EventRecord> {
        self.events.remove(id)
    }

    /// Removes an auction record preserving table invariants.
    pub fn remove_auction(&mut self, id: AuctionId) -> Option<AuctionRecord> {
        self.auctions.remove(id)
    }

    /// Marks `id` dirty for incremental relationship hook updates (`S8b_ties`).
    pub fn mark_hook_dirty(&mut self, id: PersonId) {
        self.hook_dirty_people.insert(id, ());
    }

    /// Drains all dirty people in deterministic ascending numeric [`PersonId`] order.
    pub fn take_hook_dirty(&mut self) -> Vec<PersonId> {
        let mut out: Vec<PersonId> = self.hook_dirty_people.keys().copied().collect();
        self.hook_dirty_people = OrdMap::new();
        out.sort_by(|a, b| a.cmp_numeric(*b));
        out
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
        self.people_slots.rebuild(&self.people);
        self.items_slots.rebuild(&self.items);
        self.ties_slots.rebuild(&self.ties);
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

    fn ensure_people_slots(&mut self) {
        if !self.people_slots.is_synced(&self.people) {
            self.people_slots.rebuild(&self.people);
        }
    }

    fn ensure_items_slots(&mut self) {
        if !self.items_slots.is_synced(&self.items) {
            self.items_slots.rebuild(&self.items);
        }
    }

    fn ensure_ties_slots(&mut self) {
        if !self.ties_slots.is_synced(&self.ties) {
            self.ties_slots.rebuild(&self.ties);
        }
    }

    fn record_appended_person_slot(&mut self, id: PersonId) {
        if self.people_slots.valid {
            self.people_slots
                .record_append(id.get(), self.people.next_id());
        }
    }

    fn record_appended_item_slot(&mut self, id: ItemId) {
        if self.items_slots.valid {
            self.items_slots
                .record_append(id.get(), self.items.next_id());
        }
    }

    fn record_appended_tie_slot(&mut self, id: TieId) {
        if self.ties_slots.valid {
            self.ties_slots.record_append(id.get(), self.ties.next_id());
        }
    }

    fn attach_person_indices(&mut self, id: PersonId, is_new_tail: bool) {
        let Some(p) = self.people.get(id) else {
            return;
        };
        let (alive, clan) = (p.alive, p.clan_id.clone());
        let sect = p.sect_id.as_deref().and_then(|s| s.parse().ok());
        let place = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id("l", s));
        let prov = place.and_then(|pl| self.province_of_place(pl));
        if !is_new_tail {
            self.ensure_people_slots();
        }
        let slots = (!is_new_tail).then_some(&self.people_slots);
        if let Some(c) = clan
            && !c.is_empty()
        {
            put_vec(&mut self.by_clan, c, id, slots);
        }
        if !alive {
            return;
        }
        put_item(&mut self.living, id, slots);
        if let Some(s) = sect {
            put_vec(&mut self.by_sect, s, id, slots);
        }
        if let Some(pl) = place {
            put_vec(&mut self.by_place, pl, id, slots);
        }
        if let Some(pr) = prov {
            put_vec(&mut self.by_province, pr, id, slots);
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

    fn attach_item_indices(&mut self, id: ItemId, is_new_tail: bool) {
        let Some(it) = self.items.get(id) else {
            return;
        };
        let owner = it.owner_id.clone().filter(|s| !s.is_empty());
        let is_named = it.named.as_deref().is_some_and(|s| !s.is_empty());
        if !is_new_tail {
            self.ensure_items_slots();
        }
        let slots = (!is_new_tail).then_some(&self.items_slots);
        if let Some(o) = owner {
            put_vec(&mut self.items_by_owner, o, id, slots);
        }
        if is_named {
            put_item(&mut self.items_by_named, id, slots);
        }
    }

    fn detach_tie_indices(&mut self, id: TieId) {
        let Some(tie) = self.ties.get(id) else {
            return;
        };
        let (a, b) = (
            tie.a.parse::<PersonId>().ok(),
            tie.b.parse::<PersonId>().ok(),
        );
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

    fn attach_tie_indices(&mut self, id: TieId, is_new_tail: bool) {
        let Some(tie) = self.ties.get(id) else {
            return;
        };
        let (a, b) = (
            tie.a.parse::<PersonId>().ok(),
            tie.b.parse::<PersonId>().ok(),
        );
        if !is_new_tail {
            self.ensure_ties_slots();
        }
        let slots = (!is_new_tail).then_some(&self.ties_slots);
        if let Some(pa) = a {
            put_vec(&mut self.ties_by_person, pa, id, slots);
        }
        if let Some(pb) = b
            && Some(pb) != a
        {
            put_vec(&mut self.ties_by_person, pb, id, slots);
        }
        if let (Some(pa), Some(pb)) = (a, b) {
            self.ties_pair.insert(canonical_pair(pa, pb), id);
        }
    }
}

/// Maps entity raw ID -> monotonic insertion-order slot for O(log N) ordered index inserts.
#[derive(Debug, Default, Clone)]
struct SlotOrderCache {
    valid: bool,
    tracked_next_id: u32,
    tracked_live: usize,
    next_slot: u32,
    slot_of: Vec<u32>,
}

impl SlotOrderCache {
    const EMPTY: u32 = u32::MAX;
    fn is_synced<Id: IdKey, T>(&self, t: &Table<Id, T>) -> bool {
        self.valid && self.tracked_next_id == t.next_id() && self.tracked_live == t.len()
    }
    fn rebuild<Id: IdKey, T>(&mut self, table: &Table<Id, T>) {
        self.slot_of.clear();
        self.next_slot = 0;
        let max_raw = table.keys().map(|id| id.get() as usize).max().unwrap_or(0);
        if max_raw > 0 {
            self.slot_of.resize(max_raw + 1, Self::EMPTY);
        }
        for id in table.keys() {
            self.slot_of[id.get() as usize] = self.next_slot;
            self.next_slot = self.next_slot.saturating_add(1);
        }
        self.tracked_next_id = table.next_id();
        self.tracked_live = table.len();
        self.valid = true;
    }
    fn record_append(&mut self, raw_id: u32, new_next_id: u32) {
        let idx = raw_id as usize;
        if self.slot_of.len() <= idx {
            self.slot_of.resize(idx + 1, Self::EMPTY);
        }
        self.slot_of[idx] = self.next_slot;
        self.next_slot = self.next_slot.saturating_add(1);
        self.tracked_next_id = new_next_id;
        self.tracked_live = self.tracked_live.saturating_add(1);
    }
    fn slot(&self, raw_id: u32) -> u32 {
        self.slot_of
            .get(raw_id as usize)
            .copied()
            .unwrap_or(Self::EMPTY)
    }
}

fn put_item<Id: IdKey>(vec: &mut Vec<Id>, id: Id, slots: Option<&SlotOrderCache>) {
    let Some(s) = slots else {
        vec.push(id);
        return;
    };
    let target = s.slot(id.get());
    if vec.last().is_some_and(|&last| s.slot(last.get()) < target) {
        vec.push(id);
        return;
    }
    if let Err(pos) = vec.binary_search_by_key(&target, |x| s.slot(x.get())) {
        vec.insert(pos, id);
    }
}

fn put_vec<K: Eq + std::hash::Hash, Id: IdKey>(
    map: &mut OrdMap<K, Vec<Id>>,
    key: K,
    id: Id,
    slots: Option<&SlotOrderCache>,
) {
    if let Some(vec) = map.get_mut(&key) {
        put_item(vec, id, slots);
    } else {
        map.insert(key, vec![id]);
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

    #[test]
    fn incremental_setters_preserve_table_insertion_order() {
        let mut db = WorldDb::new();
        let s1 = SectId::from_u32(1).expect("s1");
        let s2 = SectId::from_u32(2).expect("s2");
        let p1 = PersonId::from_u32(1).expect("p1");
        let p2 = PersonId::from_u32(2).expect("p2");
        let p3 = PersonId::from_u32(3).expect("p3");

        for (id, sect) in [(p3, Some("s1")), (p1, Some("s1")), (p2, Some("s2"))] {
            db.upsert_person(
                id,
                PersonRecord {
                    id: id.to_string(),
                    alive: true,
                    sect_id: sect.map(str::to_owned),
                    ..PersonRecord::default()
                },
            );
        }
        db.audit().expect("initial audit");
        assert_eq!(db.living(), &[p3, p1, p2]);

        // Toggle alive off/on on middle/head entries.
        db.set_person_alive(p3, false).expect("kill p3");
        db.audit().expect("after kill p3");
        db.set_person_alive(p3, true).expect("revive p3");
        db.audit().expect("after revive p3");
        assert_eq!(db.living(), &[p3, p1, p2]);

        // Move sect on head entry back and forth.
        db.set_person_sect(p3, Some(s2)).expect("move p3->s2");
        db.audit().expect("after move p3->s2");
        assert_eq!(db.by_sect(s2), &[p3, p2]);
        db.set_person_sect(p3, Some(s1)).expect("move p3->s1");
        db.audit().expect("after move p3->s1");
        assert_eq!(db.by_sect(s1), &[p3, p1]);

        // Re-upsert item owner and tie endpoints out of numeric order.
        let i1 = ItemId::from_u32(1).expect("i1");
        let i2 = ItemId::from_u32(2).expect("i2");
        db.upsert_item(
            i2,
            ItemRecord {
                id: "i2".to_owned(),
                owner_id: Some("p1".to_owned()),
                ..ItemRecord::default()
            },
        );
        db.upsert_item(
            i1,
            ItemRecord {
                id: "i1".to_owned(),
                owner_id: Some("p2".to_owned()),
                ..ItemRecord::default()
            },
        );
        db.set_item_owner(i2, Some("p2".to_owned()))
            .expect("i2->p2");
        db.audit().expect("after i2->p2");
        assert_eq!(db.items_by_owner("p2"), &[i2, i1]);

        let t1 = TieId::from_u32(1).expect("t1");
        let t2 = TieId::from_u32(2).expect("t2");
        db.upsert_tie(
            t2,
            TieRecord {
                id: "t2".to_owned(),
                a: "p1".to_owned(),
                b: "p2".to_owned(),
                ..TieRecord::default()
            },
        );
        db.upsert_tie(
            t1,
            TieRecord {
                id: "t1".to_owned(),
                a: "p1".to_owned(),
                b: "p3".to_owned(),
                ..TieRecord::default()
            },
        );
        db.upsert_tie(
            t2,
            TieRecord {
                id: "t2".to_owned(),
                a: "p1".to_owned(),
                b: "p2".to_owned(),
                ..TieRecord::default()
            },
        );
        db.audit().expect("after tie re-upsert");
        assert_eq!(db.ties_by_person(p1), &[t2, t1]);
    }
}
