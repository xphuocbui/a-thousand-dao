//! Fast, safe, zero-`unsafe` sparse binary codec for `TTD2` v1 tag-3 world archives.
//!
//! Skips default/empty fields on hot tables, deduplicates `PersonTechDefRecord` into a
//! shared `Arc` pool, caches repeated short strings deterministically, and decodes the
//! heavy `SessionState` rating/knowledge maps and `WorldNamedRecords` directly without
//! `rmp-serde` vtable overhead.

use std::sync::Arc;

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_api::FrontendBlock;
use sim_core::{AuctionId, IdKey, ItemId, OrdMap, PersonId, RegionId, SectId, SimResult, Table};
use sim_data::records_entities::PersonTechDefRecord;
use sim_data::{
    AuctionRecord, GreatProjectRecord, MarketRecord, QuestBoardRecord, QuestMetaRecord,
    QuestRecord, RegionRecord, SectRecord, StandingRecord,
};
use sim_state::{EventStore, FrontendState, MoneyLedger, RatingBatchState, SessionState, WorldDb};

use crate::save::MAX_MSGPACK_DEPTH;
use crate::save_sparse_io::{Reader, Writer, corrupt};
use crate::save_sparse_items::{read_item, write_item};
use crate::save_sparse_people::{read_person, write_person};
use crate::save_sparse_world::{
    read_event, read_place, read_province, read_rating, read_rating_batch, read_tie,
    read_world_named, write_event, write_place, write_province, write_rating, write_rating_batch,
    write_tie, write_world_named,
};
use crate::save_world::{WorldSaveInput, WorldSaveOwned};

#[derive(Serialize)]
struct SessionLightRef<'a> {
    version: i64,
    seed: &'a str,
    rng_state: &'a str,
    rng_seed: &'a str,
    year: i64,
    season: i64,
    player_id: &'a str,
    pending_event: &'a Value,
    pending_meta: &'a Value,
    pending_mercy: &'a Value,
    pending_perk_offer: &'a [Value],
    pending_perk_context: &'a str,
    pending_way_glimpse: &'a Value,
    life_over: bool,
    epitaph: &'a str,
    cheated: bool,
    edge: bool,
    co_duyen_used: &'a OrdMap<String, Value>,
    season_time_used: f64,
    playthrough_mode: &'a str,
    playthrough_id: &'a str,
    playthrough_status: &'a str,
    karma: i64,
    k_new_this_life: i64,
    start_realm_this_life: i64,
    is_heir_life: bool,
    continue_generation: i64,
    fated_continue_generation: i64,
    heir_baselines: &'a OrdMap<String, Value>,
    death_reloaded: bool,
    past_ties: &'a [Value],
    recognition_used: i64,
    tribulation_enabled: bool,
    pending_tribulation_reward: &'a Value,
    retreat_wake_prefs: &'a OrdMap<String, bool>,
    last_death: &'a OrdMap<String, Value>,
    frontend: &'a FrontendState,
}

impl<'a> SessionLightRef<'a> {
    fn from_session(s: &'a SessionState) -> Self {
        Self {
            version: s.version,
            seed: &s.seed,
            rng_state: &s.rng_state,
            rng_seed: &s.rng_seed,
            year: s.year,
            season: s.season,
            player_id: &s.player_id,
            pending_event: &s.pending_event,
            pending_meta: &s.pending_meta,
            pending_mercy: &s.pending_mercy,
            pending_perk_offer: &s.pending_perk_offer,
            pending_perk_context: &s.pending_perk_context,
            pending_way_glimpse: &s.pending_way_glimpse,
            life_over: s.life_over,
            epitaph: &s.epitaph,
            cheated: s.cheated,
            edge: s.edge,
            co_duyen_used: &s.co_duyen_used,
            season_time_used: s.season_time_used,
            playthrough_mode: &s.playthrough_mode,
            playthrough_id: &s.playthrough_id,
            playthrough_status: &s.playthrough_status,
            karma: s.karma,
            k_new_this_life: s.k_new_this_life,
            start_realm_this_life: s.start_realm_this_life,
            is_heir_life: s.is_heir_life,
            continue_generation: s.continue_generation,
            fated_continue_generation: s.fated_continue_generation,
            heir_baselines: &s.heir_baselines,
            death_reloaded: s.death_reloaded,
            past_ties: &s.past_ties,
            recognition_used: s.recognition_used,
            tribulation_enabled: s.tribulation_enabled,
            pending_tribulation_reward: &s.pending_tribulation_reward,
            retreat_wake_prefs: &s.retreat_wake_prefs,
            last_death: &s.last_death,
            frontend: &s.frontend,
        }
    }
}

#[derive(Deserialize)]
struct SessionLightOwned {
    version: i64,
    seed: String,
    rng_state: String,
    rng_seed: String,
    year: i64,
    season: i64,
    player_id: String,
    pending_event: Value,
    pending_meta: Value,
    pending_mercy: Value,
    pending_perk_offer: Vec<Value>,
    pending_perk_context: String,
    pending_way_glimpse: Value,
    life_over: bool,
    epitaph: String,
    cheated: bool,
    edge: bool,
    co_duyen_used: OrdMap<String, Value>,
    season_time_used: f64,
    playthrough_mode: String,
    playthrough_id: String,
    playthrough_status: String,
    karma: i64,
    k_new_this_life: i64,
    start_realm_this_life: i64,
    is_heir_life: bool,
    continue_generation: i64,
    fated_continue_generation: i64,
    heir_baselines: OrdMap<String, Value>,
    death_reloaded: bool,
    past_ties: Vec<Value>,
    recognition_used: i64,
    tribulation_enabled: bool,
    pending_tribulation_reward: Value,
    retreat_wake_prefs: OrdMap<String, bool>,
    last_death: OrdMap<String, Value>,
    frontend: FrontendState,
}

impl SessionLightOwned {
    fn into_session(
        self,
        knowledge: OrdMap<String, Value>,
        rating_pending: RatingBatchState,
        rating_current: RatingBatchState,
    ) -> SessionState {
        SessionState {
            version: self.version,
            seed: self.seed,
            rng_state: self.rng_state,
            rng_seed: self.rng_seed,
            year: self.year,
            season: self.season,
            player_id: self.player_id,
            pending_event: self.pending_event,
            pending_meta: self.pending_meta,
            pending_mercy: self.pending_mercy,
            pending_perk_offer: self.pending_perk_offer,
            pending_perk_context: self.pending_perk_context,
            pending_way_glimpse: self.pending_way_glimpse,
            life_over: self.life_over,
            epitaph: self.epitaph,
            cheated: self.cheated,
            edge: self.edge,
            co_duyen_used: self.co_duyen_used,
            season_time_used: self.season_time_used,
            knowledge,
            rating_pending,
            rating_current,
            playthrough_mode: self.playthrough_mode,
            playthrough_id: self.playthrough_id,
            playthrough_status: self.playthrough_status,
            karma: self.karma,
            k_new_this_life: self.k_new_this_life,
            start_realm_this_life: self.start_realm_this_life,
            is_heir_life: self.is_heir_life,
            continue_generation: self.continue_generation,
            fated_continue_generation: self.fated_continue_generation,
            heir_baselines: self.heir_baselines,
            death_reloaded: self.death_reloaded,
            past_ties: self.past_ties,
            recognition_used: self.recognition_used,
            tribulation_enabled: self.tribulation_enabled,
            pending_tribulation_reward: self.pending_tribulation_reward,
            retreat_wake_prefs: self.retreat_wake_prefs,
            last_death: self.last_death,
            frontend: self.frontend,
        }
    }
}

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
        let entries: Vec<(u32, &T)> = self.0.iter().map(|(id, v)| (id.get(), v)).collect();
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

fn fill_table<Id: IdKey, T>(raw: (u32, Vec<(u32, T)>)) -> SimResult<Table<Id, T>> {
    let mut table = Table::new();
    for (id_u32, val) in raw.1 {
        let id = Id::from_raw(id_u32).ok_or_else(|| corrupt("zero id in sparse table"))?;
        table.insert_with_id(id, val);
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
    let mut pool_by_key: OrdMap<String, Vec<u32>> = OrdMap::new();
    let mut person_def_indices: Vec<Vec<(String, Option<u32>)>> =
        Vec::with_capacity(db.people.len());

    for (_, p) in db.people.iter() {
        let mut refs = Vec::with_capacity(p.techniques.len());
        for (tk, tv) in p.techniques.iter() {
            let idx_opt = if let Some(def) = tv.def.as_deref() {
                let mut found = None;
                if let Some(cands) = pool_by_key.get(&def.tech_id) {
                    for &cidx in cands {
                        if pool[cidx as usize] == def {
                            found = Some(cidx);
                            break;
                        }
                    }
                }
                let chosen = if let Some(existing) = found {
                    existing
                } else {
                    let ni =
                        u32::try_from(pool.len()).map_err(|_| corrupt("tech pool overflow"))?;
                    pool.push(def);
                    if let Some(cands) = pool_by_key.get_mut(&def.tech_id) {
                        cands.push(ni);
                    } else {
                        pool_by_key.insert(def.tech_id.clone(), vec![ni]);
                    }
                    ni
                };
                Some(chosen)
            } else {
                None
            };
            refs.push((tk.clone(), idx_opt));
        }
        person_def_indices.push(refs);
    }

    let mut w = Writer::new(out);
    w.put_usize(pool.len());
    for def in &pool {
        w.put_tech_def(def);
    }

    w.put_u32(db.people.next_id());
    w.put_usize(db.people.len());
    for ((id, p), refs) in db.people.iter().zip(person_def_indices.iter()) {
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
    Ok(())
}

/// Decodes a tag-3 sparse world snapshot into [`WorldSaveOwned`].
pub(crate) fn decode_world_sparse(blob: &[u8]) -> SimResult<WorldSaveOwned> {
    let mut r = Reader::new(blob);
    let pool_len = r.len()?;
    let mut pool: Vec<Arc<PersonTechDefRecord>> = Vec::with_capacity(pool_len);
    for _ in 0..pool_len {
        pool.push(Arc::new(r.tech_def()?));
    }

    let people_floor = r.u32()?;
    let people_len = r.len()?;
    let mut people = Table::new();
    for _ in 0..people_len {
        let raw_id = r.u32()?;
        let pid = PersonId::from_raw(raw_id).ok_or_else(|| corrupt("zero person id"))?;
        let p = read_person(&mut r, &pool)?;
        people.insert_with_id(pid, p);
    }
    people.set_next_id_floor(people_floor);

    let items_floor = r.u32()?;
    let items_len = r.len()?;
    let mut items = Table::new();
    for _ in 0..items_len {
        let raw_id = r.u32()?;
        let iid = ItemId::from_raw(raw_id).ok_or_else(|| corrupt("zero item id"))?;
        let it = read_item(&mut r)?;
        items.insert_with_id(iid, it);
    }
    items.set_next_id_floor(items_floor);

    let places_floor = r.u32()?;
    let places_len = r.len()?;
    let mut places = Table::new();
    for _ in 0..places_len {
        let id = sim_core::PlaceId::from_raw(r.u32()?).ok_or_else(|| corrupt("zero place id"))?;
        places.insert_with_id(id, read_place(&mut r)?);
    }
    places.set_next_id_floor(places_floor);

    let provs_floor = r.u32()?;
    let provs_len = r.len()?;
    let mut provinces = Table::new();
    for _ in 0..provs_len {
        let id =
            sim_core::ProvinceId::from_raw(r.u32()?).ok_or_else(|| corrupt("zero province id"))?;
        provinces.insert_with_id(id, read_province(&mut r)?);
    }
    provinces.set_next_id_floor(provs_floor);

    let evs_floor = r.u32()?;
    let evs_len = r.len()?;
    let mut events = Table::new();
    for _ in 0..evs_len {
        let id = sim_core::EventId::from_raw(r.u32()?).ok_or_else(|| corrupt("zero event id"))?;
        events.insert_with_id(id, read_event(&mut r)?);
    }
    events.set_next_id_floor(evs_floor);

    let ties_floor = r.u32()?;
    let ties_len = r.len()?;
    let mut ties = Table::new();
    for _ in 0..ties_len {
        let id = sim_core::TieId::from_raw(r.u32()?).ok_or_else(|| corrupt("zero tie id"))?;
        ties.insert_with_id(id, read_tie(&mut r)?);
    }
    ties.set_next_id_floor(ties_floor);

    let ratings_len = r.len()?;
    let mut ratings = OrdMap::new();
    for _ in 0..ratings_len {
        let k = r.str()?;
        ratings.insert(k, read_rating(&mut r)?);
    }

    let world = read_world_named(&mut r)?;
    let knowledge = r.ordmap_val()?;
    let rating_pending = read_rating_batch(&mut r)?;
    let rating_current = read_rating_batch(&mut r)?;

    let dirty_len = r.len()?;
    let mut dirty = Vec::with_capacity(dirty_len);
    for _ in 0..dirty_len {
        let pid = PersonId::from_raw(r.u32()?).ok_or_else(|| corrupt("zero dirty person id"))?;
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

    let mut de = rmp_serde::Deserializer::from_read_ref(rest_slice);
    de.set_max_depth(MAX_MSGPACK_DEPTH);
    let rest = RestOwned::deserialize(&mut de)
        .map_err(|e| corrupt(&format!("rest msgpack decode failed: {e}")))?;

    let mut db = WorldDb::new();
    db.people = people;
    db.items = items;
    db.sects = fill_table(rest.sects)?;
    db.places = places;
    db.regions = fill_table(rest.regions)?;
    db.provinces = provinces;
    db.events = events;
    db.ties = ties;
    db.auctions = fill_table(rest.auctions)?;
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
    db.next_ids = rest.next_ids;
    db.restore_hook_dirty(dirty);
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
