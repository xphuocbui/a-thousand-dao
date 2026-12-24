//! Authoritative 22-table [`WorldDb`] backed by dense monotonic [`Table`]s and private indices.
//!
//! All secondary indices (`living`, `by_sect`, `by_province`, `by_place`, `by_clan`,
//! `items_by_owner`, `items_by_named`, `ties_by_person`, `ties_pair`) are private,
//! skipped during `TTD2` serialization (rebuilt deterministically on decode via
//! [`WorldDb::rebuild_indices`]), updated eagerly via setters, and verified by [`WorldDb::audit`].

mod indices;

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
use indices::SlotOrderCache;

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

/// Streaming `DeserializeSeed` inserting table rows directly into [`Table`] without an intermediate `Vec`.
struct TableEntriesSeed<Id, T>(std::marker::PhantomData<(Id, T)>);

impl<'de, Id: sim_core::IdKey, T: Deserialize<'de>> serde::de::DeserializeSeed<'de>
    for TableEntriesSeed<Id, T>
{
    type Value = Table<Id, T>;

    fn deserialize<D: serde::Deserializer<'de>>(
        self,
        deserializer: D,
    ) -> Result<Self::Value, D::Error> {
        struct EntriesVisitor<Id, T>(std::marker::PhantomData<(Id, T)>);
        impl<'de, Id: sim_core::IdKey, T: Deserialize<'de>> serde::de::Visitor<'de>
            for EntriesVisitor<Id, T>
        {
            type Value = Table<Id, T>;
            fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
                f.write_str("table entries sequence")
            }
            fn visit_seq<A: serde::de::SeqAccess<'de>>(
                self,
                mut seq: A,
            ) -> Result<Self::Value, A::Error> {
                let mut table = Table::new();
                while let Some((raw, val)) = seq.next_element::<(u32, T)>()? {
                    let id = Id::from_raw(raw)
                        .ok_or_else(|| serde::de::Error::custom("zero id in table"))?;
                    table.insert_with_id(id, val);
                }
                Ok(table)
            }
        }
        deserializer.deserialize_seq(EntriesVisitor(std::marker::PhantomData))
    }
}

fn deserialize_table<'de, Id: sim_core::IdKey, T: Deserialize<'de>, D: serde::Deserializer<'de>>(
    deserializer: D,
) -> Result<Table<Id, T>, D::Error> {
    struct SnapVisitor<Id, T>(std::marker::PhantomData<(Id, T)>);
    impl<'de, Id: sim_core::IdKey, T: Deserialize<'de>> serde::de::Visitor<'de> for SnapVisitor<Id, T> {
        type Value = Table<Id, T>;
        fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
            f.write_str("table snapshot")
        }
        fn visit_seq<A: serde::de::SeqAccess<'de>>(
            self,
            mut seq: A,
        ) -> Result<Self::Value, A::Error> {
            let next_id = seq
                .next_element::<u32>()?
                .ok_or_else(|| serde::de::Error::invalid_length(0, &self))?;
            let mut table = seq
                .next_element_seed(TableEntriesSeed::<Id, T>(std::marker::PhantomData))?
                .ok_or_else(|| serde::de::Error::invalid_length(1, &self))?;
            table.set_next_id_floor(next_id);
            Ok(table)
        }
        fn visit_map<A: serde::de::MapAccess<'de>>(
            self,
            mut map: A,
        ) -> Result<Self::Value, A::Error> {
            let mut next_id: Option<u32> = None;
            let mut table: Option<Table<Id, T>> = None;
            while let Some(key) = map.next_key::<String>()? {
                match key.as_str() {
                    "next_id" => next_id = Some(map.next_value()?),
                    "entries" => {
                        table = Some(map.next_value_seed(TableEntriesSeed::<Id, T>(
                            std::marker::PhantomData,
                        ))?);
                    }
                    _ => {
                        let _ = map.next_value::<serde::de::IgnoredAny>()?;
                    }
                }
            }
            let mut out = table.ok_or_else(|| serde::de::Error::missing_field("entries"))?;
            if let Some(n) = next_id {
                out.set_next_id_floor(n);
            }
            Ok(out)
        }
    }
    const FIELDS: &[&str] = &["next_id", "entries"];
    deserializer.deserialize_struct(
        "TableSnapshot",
        FIELDS,
        SnapVisitor(std::marker::PhantomData),
    )
}

/// Parses a Godot legacy table ID with a specified prefix (`"v12"` -> `ProvinceId(12)`).
pub fn parse_prefixed_id<Id: sim_core::IdKey>(prefix: &str, raw: &str) -> Option<Id> {
    let digits = raw.strip_prefix(prefix)?;
    let n: u32 = digits.parse().ok()?;
    Id::from_raw(n)
}

/// Authoritative world database storing all 22 tables, [`MoneyLedger`], and private indices.
///
/// Secondary indices are skipped on serialization and automatically rebuilt via
/// [`WorldDb::rebuild_indices`] inside the custom `Deserialize` impl so a deserialized
/// [`WorldDb`] can never carry empty or stale indices.
#[derive(Debug, Default, Clone, Serialize)]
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

    // --- Private eager secondary indices (skipped on wire, rebuilt on Deserialize & audited) ---
    #[serde(skip)]
    pub(crate) living: Vec<PersonId>,
    #[serde(skip)]
    pub(crate) by_sect: OrdMap<SectId, Vec<PersonId>>,
    #[serde(skip)]
    pub(crate) by_province: OrdMap<ProvinceId, Vec<PersonId>>,
    #[serde(skip)]
    pub(crate) by_place: OrdMap<PlaceId, Vec<PersonId>>,
    #[serde(skip)]
    pub(crate) by_clan: OrdMap<String, Vec<PersonId>>,
    #[serde(skip)]
    pub(crate) items_by_owner: OrdMap<String, Vec<ItemId>>,
    #[serde(skip)]
    pub(crate) items_by_named: Vec<ItemId>,
    #[serde(skip)]
    pub(crate) ties_by_person: OrdMap<PersonId, Vec<TieId>>,
    #[serde(skip)]
    pub(crate) ties_pair: OrdMap<(u32, u32), TieId>,

    // --- Transient table-insertion-order slot caches (rebuilt lazily, never serialized) ---
    #[serde(skip)]
    pub(crate) people_slots: SlotOrderCache,
    #[serde(skip)]
    pub(crate) items_slots: SlotOrderCache,
    #[serde(skip)]
    pub(crate) ties_slots: SlotOrderCache,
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
        let key = indices::canonical_pair(a, b);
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
            indices::remove_vec(&mut self.by_sect, &s, id);
        }
        if let Some(p) = self.people.get_mut(id) {
            p.sect_id = sect_id.map(|s| s.to_string());
        }
        if alive && let Some(s) = sect_id {
            self.ensure_people_slots();
            indices::put_vec(&mut self.by_sect, s, id, Some(&self.people_slots));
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
                indices::remove_vec(&mut self.by_place, &pl, id);
            }
            if let Some(pr) = old_prov {
                indices::remove_vec(&mut self.by_province, &pr, id);
            }
        }
        if let Some(p) = self.people.get_mut(id) {
            p.location_id = place_id.map(|l| format!("l{}", l.get()));
        }
        if alive {
            self.ensure_people_slots();
            if let Some(pl) = place_id {
                indices::put_vec(&mut self.by_place, pl, id, Some(&self.people_slots));
            }
            if let Some(pr) = new_prov {
                indices::put_vec(&mut self.by_province, pr, id, Some(&self.people_slots));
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
            indices::remove_vec(&mut self.items_by_owner, &owner, id);
        }
        if let Some(it) = self.items.get_mut(id) {
            it.owner_id = owner_id.clone();
        }
        if let Some(owner) = owner_id
            && !owner.is_empty()
        {
            self.ensure_items_slots();
            indices::put_vec(&mut self.items_by_owner, owner, id, Some(&self.items_slots));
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

    /// Returns a snapshot of `hook_dirty_people` keys in insertion order for lossless save encoding.
    #[must_use]
    pub fn hook_dirty_snapshot(&self) -> Vec<PersonId> {
        self.hook_dirty_people.keys().copied().collect()
    }

    /// Restores `hook_dirty_people` keys from a snapshot during save decode.
    pub fn restore_hook_dirty(&mut self, ids: Vec<PersonId>) {
        let mut map = OrdMap::new();
        for id in ids {
            map.insert(id, ());
        }
        self.hook_dirty_people = map;
    }

    /// Formula H money conservation gap summed in exact `people` + `sects` table order.
    #[must_use]
    pub fn ledger_gap(&self) -> f64 {
        let people_order: Vec<PersonId> = self.people.iter().map(|(id, _)| id).collect();
        let sect_order: Vec<SectId> = self.sects.iter().map(|(id, _)| id).collect();
        self.ledger.ledger_gap(&people_order, &sect_order)
    }

    #[cfg(test)]
    pub(crate) fn corrupt_living_for_test(&mut self, bogus: PersonId) {
        self.living.push(bogus);
    }
}

#[derive(Deserialize)]
struct WorldDbDe {
    #[serde(deserialize_with = "deserialize_table")]
    people: Table<PersonId, PersonRecord>,
    #[serde(deserialize_with = "deserialize_table")]
    items: Table<ItemId, ItemRecord>,
    #[serde(deserialize_with = "deserialize_table")]
    sects: Table<SectId, SectRecord>,
    #[serde(deserialize_with = "deserialize_table")]
    places: Table<PlaceId, PlaceRecord>,
    #[serde(deserialize_with = "deserialize_table")]
    regions: Table<RegionId, RegionRecord>,
    #[serde(deserialize_with = "deserialize_table")]
    provinces: Table<ProvinceId, ProvinceRecord>,
    #[serde(deserialize_with = "deserialize_table")]
    events: Table<EventId, EventRecord>,
    #[serde(deserialize_with = "deserialize_table")]
    ties: Table<TieId, TieRecord>,
    #[serde(deserialize_with = "deserialize_table")]
    auctions: Table<AuctionId, AuctionRecord>,
    ratings: OrdMap<String, RatingRecord>,
    standing: OrdMap<String, StandingRecord>,
    markets: OrdMap<String, MarketRecord>,
    ledger: MoneyLedger,
    event_store: EventStore,
    quests: OrdMap<String, QuestRecord>,
    quest_boards: OrdMap<String, QuestBoardRecord>,
    quest_meta: OrdMap<String, QuestMetaRecord>,
    great_projects: OrdMap<String, GreatProjectRecord>,
    world: WorldNamedRecords,
    next_ids: OrdMap<String, u32>,
    hook_dirty_people: OrdMap<PersonId, ()>,
}

impl<'de> Deserialize<'de> for WorldDb {
    fn deserialize<D: serde::Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let raw = WorldDbDe::deserialize(deserializer)?;
        let mut db = Self {
            people: raw.people,
            items: raw.items,
            sects: raw.sects,
            places: raw.places,
            regions: raw.regions,
            provinces: raw.provinces,
            events: raw.events,
            ties: raw.ties,
            auctions: raw.auctions,
            ratings: raw.ratings,
            standing: raw.standing,
            markets: raw.markets,
            ledger: raw.ledger,
            event_store: raw.event_store,
            quests: raw.quests,
            quest_boards: raw.quest_boards,
            quest_meta: raw.quest_meta,
            great_projects: raw.great_projects,
            world: raw.world,
            next_ids: raw.next_ids,
            hook_dirty_people: raw.hook_dirty_people,
            ..Self::default()
        };
        db.rebuild_indices();
        Ok(db)
    }
}
