//! Fast, safe, zero-`unsafe` sparse binary codec for `TTD2` v1 tag-3 world archives.
//!
//! Skips default/empty fields on hot tables, deduplicates `PersonTechDefRecord` into a
//! shared `Arc` pool, caches repeated short strings deterministically, and decodes the
//! heavy `SessionState` rating/knowledge maps and `WorldNamedRecords` directly without
//! `rmp-serde` vtable overhead.

use std::sync::Arc;

use serde::{Deserialize, Serialize};
use sim_api::FrontendBlock;
use sim_core::{
    AuctionId, IdKey, ItemId, MAX_TABLE_ID, OrdMap, PersonId, RegionId, SectId, SimResult, Table,
};
use sim_data::records_entities::PersonTechDefRecord;
use sim_data::{
    AuctionRecord, GreatProjectRecord, MarketRecord, QuestBoardRecord, QuestMetaRecord,
    QuestRecord, RegionRecord, SectRecord, StandingRecord,
};
use sim_state::{EventStore, MoneyLedger, WorldDb};

#[path = "save_sparse_session.rs"]
mod save_sparse_session;
#[path = "save_sparse_strict.rs"]
pub(crate) mod strict;
use save_sparse_session::{SessionLightOwned, SessionLightRef};

use crate::save::MAX_MSGPACK_DEPTH;
use crate::save_sparse_io::{Reader, Writer, corrupt, safe_cap};
use crate::save_sparse_items::{read_item, write_item};
use crate::save_sparse_people::{read_person, write_person};
use crate::save_sparse_world::{
    read_event, read_place, read_province, read_rating, read_rating_batch, read_tie,
    read_world_named, write_event, write_place, write_province, write_rating, write_rating_batch,
    write_tie, write_world_named,
};
use crate::save_world::{WorldSaveInput, WorldSaveOwned};

#[derive(Serialize)]
struct RestRef<'a> {
    year: i32,
    season: u32,
    seed: &'a str,
    rng_state: &'a str,
    frontend: &'a FrontendBlock,
    session: SessionLightRef<'a>,
    sects: TableRef<'a, SectId, SectRecord>,
    regions: TableRef<'a, RegionId, RegionRecord>,
    auctions: TableRef<'a, AuctionId, AuctionRecord>,
    standing: &'a OrdMap<String, StandingRecord>,
    markets: &'a OrdMap<String, MarketRecord>,
    ledger: &'a MoneyLedger,
    event_store: &'a EventStore,
    quests: &'a OrdMap<String, QuestRecord>,
    quest_boards: &'a OrdMap<String, QuestBoardRecord>,
    quest_meta: &'a OrdMap<String, QuestMetaRecord>,
    great_projects: &'a OrdMap<String, GreatProjectRecord>,
    next_ids: &'a OrdMap<String, u32>,
}

struct TableRef<'a, Id: IdKey, T>(&'a Table<Id, T>);

impl<Id: IdKey, T: Serialize> Serialize for TableRef<'_, Id, T> {
    fn serialize<S: serde::Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        let mut entries = Vec::with_capacity(self.0.len());
        for (id, v) in self.0.iter() {
            entries.push((id.get(), v));
        }
        (self.0.next_id(), entries).serialize(serializer)
    }
}

#[derive(Deserialize)]
struct RestOwned {
    year: i32,
    season: u32,
    seed: String,
    rng_state: String,
    frontend: FrontendBlock,
    session: SessionLightOwned,
    sects: (u32, Vec<(u32, SectRecord)>),
    regions: (u32, Vec<(u32, RegionRecord)>),
    auctions: (u32, Vec<(u32, AuctionRecord)>),
    standing: OrdMap<String, StandingRecord>,
    markets: OrdMap<String, MarketRecord>,
    ledger: MoneyLedger,
    event_store: EventStore,
    quests: OrdMap<String, QuestRecord>,
    quest_boards: OrdMap<String, QuestBoardRecord>,
    quest_meta: OrdMap<String, QuestMetaRecord>,
    great_projects: OrdMap<String, GreatProjectRecord>,
    next_ids: OrdMap<String, u32>,
}

const MAX_TOP_PREALLOC: usize = 65_536;

/// Zero-allocation canonical match check equivalent to `rec_id == id.to_string()`.
#[inline]
pub(crate) fn id_matches<Id: IdKey>(id: Id, rec_id: &str) -> bool {
    let Some(digits) = rec_id.strip_prefix(Id::PREFIX) else {
        return false;
    };
    let bytes = digits.as_bytes();
    if bytes.is_empty() || bytes.len() > 10 || bytes[0] == b'0' {
        return false;
    }
    let mut acc: u64 = 0;
    for &b in bytes {
        let d = b.wrapping_sub(b'0');
        if d > 9 {
            return false;
        }
        acc = acc * 10 + u64::from(d);
    }
    acc == u64::from(id.get())
}

fn check_next_id(next_id: u32) -> SimResult<()> {
    let max_next = MAX_TABLE_ID + 1;
    if next_id > max_next {
        return Err(corrupt(&format!(
            "next_id {next_id} exceeds exhausted sentinel ({max_next})"
        )));
    }
    Ok(())
}

#[inline]
fn check_rec_id<Id: IdKey>(label: &str, id: Id, rec_id: &str) -> SimResult<()> {
    if id_matches(id, rec_id) {
        return Ok(());
    }
    Err(corrupt(&format!(
        "{label}[{id}].id '{rec_id}' does not match key '{id}'"
    )))
}

fn fill_table<Id: IdKey, T>(
    label: &str,
    raw: (u32, Vec<(u32, T)>),
    id_of: impl Fn(&T) -> &str,
) -> SimResult<Table<Id, T>> {
    check_next_id(raw.0)?;
    let mut table = Table::new();
    for (id_u32, val) in raw.1 {
        let id = Id::from_raw(id_u32).ok_or_else(|| corrupt("zero id in sparse table"))?;
        if table.contains_key(id) {
            return Err(corrupt(&format!("duplicate table id {id_u32}")));
        }
        check_rec_id(label, id, id_of(&val))?;
        table
            .try_insert_with_id(id, val)
            .map_err(|_| corrupt(&format!("table id {id_u32} exceeds MAX_TABLE_ID")))?;
    }
    table.set_next_id_floor(raw.0);
    Ok(table)
}

/// Encodes a full world snapshot into `out` using sparse records, string caching, and a `tech_def` pool.
pub(crate) fn encode_world_sparse(
    out: &mut Vec<u8>,
    input: &WorldSaveInput<'_>,
    seed_str: &str,
    rng_state_str: &str,
) -> SimResult<()> {
    let db = input.db;
    let mut pool: Vec<&PersonTechDefRecord> = Vec::new();
    let mut pool_by_ptr: OrdMap<usize, u32> = OrdMap::new();
    let mut pool_by_key: OrdMap<&str, Vec<u32>> = OrdMap::new();
    let mut flat_def_indices: Vec<Option<u32>> =
        Vec::with_capacity(db.people.len().saturating_mul(2));

    for (_, p) in db.people.iter() {
        for (_, tv) in p.techniques.iter() {
            let idx_opt = if let Some(arc) = tv.def.as_ref() {
                let ptr = Arc::as_ptr(arc) as usize;
                let chosen = if let Some(&cached) = pool_by_ptr.get(&ptr) {
                    cached
                } else {
                    let def = arc.as_ref();
                    let mut found = None;
                    if let Some(cands) = pool_by_key.get(def.tech_id.as_str()) {
                        for &cidx in cands {
                            if pool[cidx as usize] == def {
                                found = Some(cidx);
                                break;
                            }
                        }
                    }
                    let ni = if let Some(existing) = found {
                        existing
                    } else {
                        let ni =
                            u32::try_from(pool.len()).map_err(|_| corrupt("tech pool overflow"))?;
                        pool.push(def);
                        if let Some(cands) = pool_by_key.get_mut(def.tech_id.as_str()) {
                            cands.push(ni);
                        } else {
                            pool_by_key.insert(def.tech_id.as_str(), vec![ni]);
                        }
                        ni
                    };
                    pool_by_ptr.insert(ptr, ni);
                    ni
                };
                Some(chosen)
            } else {
                None
            };
            flat_def_indices.push(idx_opt);
        }
    }

    let mut w = Writer::new(out);
    w.put_usize(pool.len());
    for def in &pool {
        w.put_tech_def(def);
    }

    w.put_u32(db.people.next_id());
    w.put_usize(db.people.len());
    let mut tech_offset = 0_usize;
    for (id, p) in db.people.iter() {
        let end = tech_offset + p.techniques.len();
        let refs = &flat_def_indices[tech_offset..end];
        tech_offset = end;
        w.put_u32(id.get());
        write_person(&mut w, p, refs);
    }

    w.put_u32(db.items.next_id());
    w.put_usize(db.items.len());
    for (id, it) in db.items.iter() {
        w.put_u32(id.get());
        write_item(&mut w, it);
    }

    w.put_u32(db.places.next_id());
    w.put_usize(db.places.len());
    for (id, v) in db.places.iter() {
        w.put_u32(id.get());
        write_place(&mut w, v);
    }

    w.put_u32(db.provinces.next_id());
    w.put_usize(db.provinces.len());
    for (id, v) in db.provinces.iter() {
        w.put_u32(id.get());
        write_province(&mut w, v);
    }

    w.put_u32(db.events.next_id());
    w.put_usize(db.events.len());
    for (id, v) in db.events.iter() {
        w.put_u32(id.get());
        write_event(&mut w, v);
    }

    w.put_u32(db.ties.next_id());
    w.put_usize(db.ties.len());
    for (id, v) in db.ties.iter() {
        w.put_u32(id.get());
        write_tie(&mut w, v);
    }

    w.put_usize(db.ratings.len());
    for (k, v) in db.ratings.iter() {
        w.put_str(k);
        write_rating(&mut w, v);
    }

    write_world_named(&mut w, &db.world);
    w.put_ordmap_val(&input.session.knowledge);
    write_rating_batch(&mut w, &input.session.rating_pending);
    write_rating_batch(&mut w, &input.session.rating_current);

    let dirty = db.hook_dirty_snapshot();
    w.put_usize(dirty.len());
    for pid in dirty {
        w.put_u32(pid.get());
    }

    let rest = RestRef {
        year: input.year,
        season: input.season,
        seed: seed_str,
        rng_state: rng_state_str,
        frontend: input.frontend,
        session: SessionLightRef::from_session(input.session),
        sects: TableRef(&db.sects),
        regions: TableRef(&db.regions),
        auctions: TableRef(&db.auctions),
        standing: &db.standing,
        markets: &db.markets,
        ledger: &db.ledger,
        event_store: &db.event_store,
        quests: &db.quests,
        quest_boards: &db.quest_boards,
        quest_meta: &db.quest_meta,
        great_projects: &db.great_projects,
        next_ids: &db.next_ids,
    };
    let rest_start = w.out.len();
    w.out.extend_from_slice(&[0, 0, 0, 0]);
    rmp_serde::encode::write(&mut *w.out, &rest)
        .map_err(|e| corrupt(&format!("rest msgpack encode failed: {e}")))?;
    let rest_len = u32::try_from(w.out.len() - rest_start - 4)
        .map_err(|_| corrupt("rest payload exceeds u32::MAX"))?;
    w.out[rest_start..rest_start + 4].copy_from_slice(&rest_len.to_le_bytes());
    w.check_ok()?;
    Ok(())
}

/// Decodes a tag-3 sparse world snapshot into [`WorldSaveOwned`].
pub(crate) fn decode_world_sparse(blob: &[u8]) -> SimResult<WorldSaveOwned> {
    let mut r = Reader::new(blob);
    let pool_len = r.len()?;
    let mut pool: Vec<Arc<PersonTechDefRecord>> =
        Vec::with_capacity(safe_cap(pool_len, 14, r.remaining(), MAX_TOP_PREALLOC));
    for _ in 0..pool_len {
        pool.push(Arc::new(r.tech_def()?));
    }

    let people_floor = r.u32()?;
    check_next_id(people_floor)?;
    let people_len = r.len()?;
    let mut people = Table::new();
    for _ in 0..people_len {
        let raw_id = r.u32()?;
        if raw_id > MAX_TABLE_ID {
            return Err(corrupt(&format!("person id {raw_id} exceeds MAX_TABLE_ID")));
        }
        let pid = PersonId::from_u32(raw_id).ok_or_else(|| corrupt("zero person id"))?;
        if people.contains_key(pid) {
            return Err(corrupt(&format!("duplicate person id {raw_id}")));
        }
        let p = read_person(&mut r, &pool)?;
        check_rec_id("people", pid, &p.id)?;
        people
            .try_insert_with_id(pid, p)
            .map_err(|_| corrupt(&format!("person id {raw_id} exceeds MAX_TABLE_ID")))?;
    }
    people.set_next_id_floor(people_floor);

    let items_floor = r.u32()?;
    check_next_id(items_floor)?;
    let items_len = r.len()?;
    let mut items = Table::new();
    for _ in 0..items_len {
        let raw_id = r.u32()?;
        if raw_id > MAX_TABLE_ID {
            return Err(corrupt(&format!("item id {raw_id} exceeds MAX_TABLE_ID")));
        }
        let iid = ItemId::from_u32(raw_id).ok_or_else(|| corrupt("zero item id"))?;
        if items.contains_key(iid) {
            return Err(corrupt(&format!("duplicate item id {raw_id}")));
        }
        let it = read_item(&mut r)?;
        check_rec_id("items", iid, &it.id)?;
        items
            .try_insert_with_id(iid, it)
            .map_err(|_| corrupt(&format!("item id {raw_id} exceeds MAX_TABLE_ID")))?;
    }
    items.set_next_id_floor(items_floor);

    let places_floor = r.u32()?;
    check_next_id(places_floor)?;
    let places_len = r.len()?;
    let mut places = Table::new();
    for _ in 0..places_len {
        let raw_id = r.u32()?;
        if raw_id > MAX_TABLE_ID {
            return Err(corrupt(&format!("place id {raw_id} exceeds MAX_TABLE_ID")));
        }
        let id = sim_core::PlaceId::from_u32(raw_id).ok_or_else(|| corrupt("zero place id"))?;
        if places.contains_key(id) {
            return Err(corrupt(&format!("duplicate place id {raw_id}")));
        }
        let pl = read_place(&mut r)?;
        check_rec_id("places", id, &pl.id)?;
        places
            .try_insert_with_id(id, pl)
            .map_err(|_| corrupt(&format!("place id {raw_id} exceeds MAX_TABLE_ID")))?;
    }
    places.set_next_id_floor(places_floor);

    let provs_floor = r.u32()?;
    check_next_id(provs_floor)?;
    let provs_len = r.len()?;
    let mut provinces = Table::new();
    for _ in 0..provs_len {
        let raw_id = r.u32()?;
        if raw_id > MAX_TABLE_ID {
            return Err(corrupt(&format!(
                "province id {raw_id} exceeds MAX_TABLE_ID"
            )));
        }
        let id =
            sim_core::ProvinceId::from_u32(raw_id).ok_or_else(|| corrupt("zero province id"))?;
        if provinces.contains_key(id) {
            return Err(corrupt(&format!("duplicate province id {raw_id}")));
        }
        let pv = read_province(&mut r)?;
        check_rec_id("provinces", id, &pv.id)?;
        provinces
            .try_insert_with_id(id, pv)
            .map_err(|_| corrupt(&format!("province id {raw_id} exceeds MAX_TABLE_ID")))?;
    }
    provinces.set_next_id_floor(provs_floor);

    let evs_floor = r.u32()?;
    check_next_id(evs_floor)?;
    let evs_len = r.len()?;
    let mut events = Table::new();
    for _ in 0..evs_len {
        let raw_id = r.u32()?;
        if raw_id > MAX_TABLE_ID {
            return Err(corrupt(&format!("event id {raw_id} exceeds MAX_TABLE_ID")));
        }
        let id = sim_core::EventId::from_u32(raw_id).ok_or_else(|| corrupt("zero event id"))?;
        if events.contains_key(id) {
            return Err(corrupt(&format!("duplicate event id {raw_id}")));
        }
        let ev = read_event(&mut r)?;
        check_rec_id("events", id, &ev.id)?;
        events
            .try_insert_with_id(id, ev)
            .map_err(|_| corrupt(&format!("event id {raw_id} exceeds MAX_TABLE_ID")))?;
    }
    events.set_next_id_floor(evs_floor);

    let ties_floor = r.u32()?;
    check_next_id(ties_floor)?;
    let ties_len = r.len()?;
    let mut ties = Table::new();
    for _ in 0..ties_len {
        let raw_id = r.u32()?;
        if raw_id > MAX_TABLE_ID {
            return Err(corrupt(&format!("tie id {raw_id} exceeds MAX_TABLE_ID")));
        }
        let id = sim_core::TieId::from_u32(raw_id).ok_or_else(|| corrupt("zero tie id"))?;
        if ties.contains_key(id) {
            return Err(corrupt(&format!("duplicate tie id {raw_id}")));
        }
        let t = read_tie(&mut r)?;
        check_rec_id("ties", id, &t.id)?;
        ties.try_insert_with_id(id, t)
            .map_err(|_| corrupt(&format!("tie id {raw_id} exceeds MAX_TABLE_ID")))?;
    }
    ties.set_next_id_floor(ties_floor);

    let ratings_len = r.len()?;
    let mut ratings =
        OrdMap::with_capacity(safe_cap(ratings_len, 8, r.remaining(), MAX_TOP_PREALLOC));
    for _ in 0..ratings_len {
        let k = r.str()?;
        let rec = read_rating(&mut r)?;
        if ratings.insert(k, rec).is_some() {
            return Err(corrupt("duplicate map key"));
        }
    }

    let world = read_world_named(&mut r)?;
    let knowledge = r.ordmap_val()?;
    let rating_pending = read_rating_batch(&mut r)?;
    let rating_current = read_rating_batch(&mut r)?;

    let dirty_len = r.len()?;
    let cap_dirty = safe_cap(dirty_len, 1, r.remaining(), MAX_TOP_PREALLOC);
    let mut dirty = Vec::with_capacity(cap_dirty);
    let mut seen_dirty: OrdMap<PersonId, ()> = OrdMap::with_capacity(cap_dirty);
    for _ in 0..dirty_len {
        let raw_pid = r.u32()?;
        if raw_pid > MAX_TABLE_ID {
            return Err(corrupt(&format!(
                "dirty person id {raw_pid} exceeds MAX_TABLE_ID ({MAX_TABLE_ID})"
            )));
        }
        let pid = PersonId::from_u32(raw_pid).ok_or_else(|| corrupt("zero dirty person id"))?;
        if people.get(pid).is_none() {
            return Err(corrupt(&format!(
                "dirty person id {raw_pid} not found in people"
            )));
        }
        if seen_dirty.insert(pid, ()).is_some() {
            return Err(corrupt(&format!("duplicate dirty person id {raw_pid}")));
        }
        dirty.push(pid);
    }

    let rest_len_bytes = r.slice(4)?;
    let rest_len = u32::from_le_bytes(
        rest_len_bytes
            .try_into()
            .map_err(|_| corrupt("short rest length"))?,
    ) as usize;
    let rest_slice = r.slice(rest_len)?;
    if r.pos != r.input_len() {
        return Err(corrupt("trailing bytes after sparse world payload"));
    }

    strict::validate_msgpack_strict(rest_slice, MAX_MSGPACK_DEPTH)?;
    let mut cur = std::io::Cursor::new(rest_slice);
    let mut de = rmp_serde::Deserializer::new(&mut cur);
    de.set_max_depth(MAX_MSGPACK_DEPTH);
    let rest = RestOwned::deserialize(&mut de)
        .map_err(|e| corrupt(&format!("rest msgpack decode failed: {e}")))?;
    if cur.position() as usize != rest_slice.len() {
        return Err(corrupt("trailing bytes after rest msgpack payload"));
    }

    let mut db = WorldDb::new();
    db.people = people;
    db.items = items;
    db.sects = fill_table("sects", rest.sects, |r| r.id.as_str())?;
    db.places = places;
    db.regions = fill_table("regions", rest.regions, |r| r.id.as_str())?;
    db.provinces = provinces;
    db.events = events;
    db.ties = ties;
    db.auctions = fill_table("auctions", rest.auctions, |r| r.id.as_str())?;
    db.ratings = ratings;
    db.standing = rest.standing;
    db.markets = rest.markets;
    db.ledger = rest.ledger;
    db.event_store = rest.event_store;
    db.quests = rest.quests;
    db.quest_boards = rest.quest_boards;
    db.quest_meta = rest.quest_meta;
    db.great_projects = rest.great_projects;
    db.world = world;
    for &nxt in rest.next_ids.values() {
        check_next_id(nxt)?;
    }
    db.next_ids = rest.next_ids;
    db.apply_next_id_floors();
    db.restore_hook_dirty(dirty);
    db.verify_non_table_map_ids()?;
    db.rebuild_indices();

    Ok(WorldSaveOwned {
        tag: crate::save_world::WORLD_SAVE_TAG_SPARSE,
        year: rest.year,
        season: rest.season,
        seed: rest.seed,
        rng_state: rest.rng_state,
        frontend: rest.frontend,
        session: rest
            .session
            .into_session(knowledge, rating_pending, rating_current),
        db,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sparse_readers_reject_oversized_counts_and_duplicate_field_indices() {
        let mut buf = vec![178_u8];
        assert!(read_person(&mut Reader::new(&buf), &[]).is_err());

        buf = vec![2_u8, 4_u8, 1_u8, 4_u8, 0_u8];
        assert!(read_person(&mut Reader::new(&buf), &[]).is_err());

        buf = vec![77_u8];
        assert!(read_item(&mut Reader::new(&buf)).is_err());

        buf = vec![2_u8, 0_u8, 2_u8, b'i', b'1', 0_u8, 2_u8, b'i', b'1'];
        assert!(read_item(&mut Reader::new(&buf)).is_err());

        buf = vec![11_u8];
        assert!(read_tie(&mut Reader::new(&buf)).is_err());

        buf = vec![2_u8, 0_u8, 2_u8, b't', b'1', 0_u8, 2_u8, b't', b'1'];
        assert!(read_tie(&mut Reader::new(&buf)).is_err());
    }
}
