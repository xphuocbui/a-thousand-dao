//! Wave 2 `T-122` (`RC-051`, `RC-052`) regression & property test suite:
//!
//! 1. Paged sparse-ID storage in [`sim_core::Table`] and [`sim_state::MoneyLedger`] keeps
//!    sparse IDs (`1_000_000` and `MAX_TABLE_ID = 1 << 24`) in KB instead of ~832 MiB.
//! 2. [`sim_core::Table::rewind_next_id`] stays exact across page boundaries, removals, and
//!    compaction (verified with `proptest!`).
//! 3. Bit-exact `sim_hash`, legacy dense-array compatibility, and `.ttd2` save/load roundtrips
//!    for both dense and sparse-ID worlds.
//! 4. Guarded [`WorldDb`] mutators (`try_upsert_*`, `remove_sect`, `mutate_*`) and all 3 live
//!    secondary-index bypass fixes (`end_player_life`, failed `advance_beast`, `worldgen_topo`).

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::Arc;

use proptest::prelude::*;
use serde_json::{Value, json};
use sim_api::{Command, FrontendBlock, Reply, U64Str, WireRequest};
use sim_core::{
    AuctionId, EventId, IdKey, ItemId, MAX_TABLE_ID, PersonId, PlaceId, ProvinceId, RegionId,
    SectId, Table, TieId,
};
use sim_data::{
    AuctionRecord, EventRecord, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_session::save::SaveMeta;
use sim_session::{SimHost, WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use sim_state::{FeeLotKey, Holder, MoneyCause, MoneyLedger, SessionState, WorldDb};

type Res = Result<(), String>;

fn pid(n: u32) -> Result<PersonId, String> {
    PersonId::from_u32(n).ok_or_else(|| format!("invalid PersonId {n}"))
}

fn sid(n: u32) -> Result<SectId, String> {
    SectId::from_u32(n).ok_or_else(|| format!("invalid SectId {n}"))
}

fn lid(n: u32) -> Result<PlaceId, String> {
    PlaceId::from_u32(n).ok_or_else(|| format!("invalid PlaceId {n}"))
}

fn vid(n: u32) -> Result<ProvinceId, String> {
    ProvinceId::from_u32(n).ok_or_else(|| format!("invalid ProvinceId {n}"))
}

fn iid(n: u32) -> Result<ItemId, String> {
    ItemId::from_u32(n).ok_or_else(|| format!("invalid ItemId {n}"))
}

fn tid(n: u32) -> Result<TieId, String> {
    TieId::from_u32(n).ok_or_else(|| format!("invalid TieId {n}"))
}

fn data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data")
}

fn load_game_data() -> Result<Arc<GameData>, String> {
    let src = FsAssetSource::new(data_dir(), None);
    GameData::load(&src)
        .map(Arc::new)
        .map_err(|e| format!("GameData::load: {e}"))
}

fn run_cmd(host: &mut SimHost, cmd: Command) -> Result<Reply, String> {
    let raw = serde_json::to_vec(&WireRequest::Command {
        command: cmd,
        locale: None,
    })
    .map_err(|e| e.to_string())?;
    let out = host.post(&raw);
    serde_json::from_slice(&out).map_err(|e| e.to_string())
}

#[test]
fn sparse_id_one_million_and_max_table_id_allocate_kb_not_hundreds_of_mb() -> Res {
    let sparse_ids = [1_000_000_u32, MAX_TABLE_ID];
    let mut db = WorldDb::new();

    for &raw in &sparse_ids {
        db.try_upsert_person(
            pid(raw)?,
            PersonRecord {
                id: format!("p{raw}"),
                alive: true,
                ..PersonRecord::default()
            },
        )
        .map_err(|e| e.to_string())?;
        db.try_upsert_item(
            iid(raw)?,
            ItemRecord {
                id: format!("i{raw}"),
                owner_id: Some(format!("p{raw}")),
                ..ItemRecord::default()
            },
        )
        .map_err(|e| e.to_string())?;
        db.try_upsert_sect(
            sid(raw)?,
            SectRecord {
                id: format!("s{raw}"),
                ..SectRecord::default()
            },
        )
        .map_err(|e| e.to_string())?;
        db.try_upsert_place(
            lid(raw)?,
            PlaceRecord {
                id: format!("l{raw}"),
                province_id: Some(format!("v{raw}")),
                ..PlaceRecord::default()
            },
        )
        .map_err(|e| e.to_string())?;
        db.try_upsert_region(
            RegionId::from_u32(raw).ok_or("region")?,
            RegionRecord {
                id: format!("r{raw}"),
                ..RegionRecord::default()
            },
        )
        .map_err(|e| e.to_string())?;
        db.try_upsert_province(
            vid(raw)?,
            ProvinceRecord {
                id: format!("v{raw}"),
                ..ProvinceRecord::default()
            },
        )
        .map_err(|e| e.to_string())?;
        db.try_upsert_event(
            EventId::from_u32(raw).ok_or("event")?,
            EventRecord {
                id: format!("e{raw}"),
                ..EventRecord::default()
            },
        )
        .map_err(|e| e.to_string())?;
        db.try_upsert_tie(
            tid(raw)?,
            TieRecord {
                id: format!("t{raw}"),
                a: format!("p{raw}"),
                b: format!("p{raw}"),
                ..TieRecord::default()
            },
        )
        .map_err(|e| e.to_string())?;
        db.try_upsert_auction(
            AuctionId::from_u32(raw).ok_or("auction")?,
            AuctionRecord {
                id: format!("c{raw}"),
                ..AuctionRecord::default()
            },
        )
        .map_err(|e| e.to_string())?;

        db.ledger
            .try_seed_balance(&Holder::Npc(pid(raw)?), 250.5)
            .map_err(|e| e.to_string())?;
        db.ledger
            .try_seed_balance(&Holder::Sect(sid(raw)?), 1_000.0)
            .map_err(|e| e.to_string())?;
    }

    // Dense vectors would allocate ~576 MiB (9 tables) + ~256 MiB (2 ledger vecs) = ~832 MiB.
    // Paged storage must stay well under 1 MiB total for all 9 tables + both ledger stores.
    let table_index_bytes = db.people.slot_index_bytes()
        + db.items.slot_index_bytes()
        + db.sects.slot_index_bytes()
        + db.places.slot_index_bytes()
        + db.regions.slot_index_bytes()
        + db.provinces.slot_index_bytes()
        + db.events.slot_index_bytes()
        + db.ties.slot_index_bytes()
        + db.auctions.slot_index_bytes();
    assert_eq!(db.people.allocated_slot_pages(), 2);
    assert!(
        table_index_bytes < 1024 * 1024,
        "9 sparse tables at 1_000_000 & MAX_TABLE_ID used {table_index_bytes} bytes (>= 1 MiB)"
    );

    let ledger_bytes = db.ledger.allocated_balance_bytes();
    assert_eq!(db.ledger.allocated_balance_pages(), 4);
    assert!(
        ledger_bytes < 256 * 1024,
        "MoneyLedger sparse balances used {ledger_bytes} bytes (>= 256 KiB)"
    );

    // Single sparse ID 1_000_000 uses only ~18 KiB in Table and ~34 KiB in MoneyLedger.
    let mut t_one: Table<PersonId, u32> = Table::new();
    t_one.insert_with_id(pid(1_000_000)?, 77);
    assert_eq!(t_one.allocated_slot_pages(), 1);
    assert!(
        t_one.slot_index_bytes() < 32 * 1024,
        "Table(1_000_000) used {} bytes",
        t_one.slot_index_bytes()
    );

    let mut l_one = MoneyLedger::new();
    l_one
        .try_seed_balance(&Holder::Npc(pid(1_000_000)?), 99.0)
        .map_err(|e| e.to_string())?;
    assert_eq!(l_one.allocated_balance_pages(), 1);
    assert!(
        l_one.allocated_balance_bytes() < 64 * 1024,
        "MoneyLedger(1_000_000) used {} bytes",
        l_one.allocated_balance_bytes()
    );
    // Clearing balance back to 0.0 releases the page completely.
    l_one.seed_balance(&Holder::Npc(pid(1_000_000)?), 0.0);
    assert_eq!(l_one.allocated_balance_pages(), 0);
    assert_eq!(l_one.person_balance(pid(1_000_000)?), 0.0);

    db.audit().map_err(|e| e.to_string())?;
    Ok(())
}

#[test]
fn sparse_id_ttd2_roundtrip_preserves_bit_exact_sim_hash_and_small_archive() -> Res {
    let p_player = pid(1_000_000)?;
    let p_npc = pid(MAX_TABLE_ID)?;
    let s_big = sid(1_000_000)?;
    let l_big = lid(1_000_000)?;
    let v_big = vid(1_000_000)?;

    let mut db = WorldDb::new();
    db.try_upsert_province(
        v_big,
        ProvinceRecord {
            id: v_big.to_string(),
            ..ProvinceRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_place(
        l_big,
        PlaceRecord {
            id: l_big.to_string(),
            province_id: Some(v_big.to_string()),
            ..PlaceRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_sect(
        s_big,
        SectRecord {
            id: s_big.to_string(),
            ..SectRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_person(
        p_player,
        PersonRecord {
            id: p_player.to_string(),
            name: "Sparse Hero".to_owned(),
            alive: true,
            is_player: true,
            sect_id: Some(s_big.to_string()),
            location_id: Some(l_big.to_string()),
            ..PersonRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_person(
        p_npc,
        PersonRecord {
            id: p_npc.to_string(),
            name: "Ceiling Elder".to_owned(),
            alive: true,
            sect_id: Some(s_big.to_string()),
            location_id: Some(l_big.to_string()),
            ..PersonRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.ledger
        .try_set_player_id_raw(Some(p_player))
        .map_err(|e| e.to_string())?;
    db.ledger
        .try_seed_balance(&Holder::Player, 500.0)
        .map_err(|e| e.to_string())?;
    db.ledger
        .try_seed_balance(&Holder::Npc(p_npc), 325.25)
        .map_err(|e| e.to_string())?;
    db.ledger
        .try_seed_balance(&Holder::Sect(s_big), 4_200.5)
        .map_err(|e| e.to_string())?;
    db.ledger.begin_season(&[p_player, p_npc], &[s_big]);
    db.audit().map_err(|e| e.to_string())?;

    let session = SessionState {
        version: 3,
        seed: "4242".to_owned(),
        rng_state: "7777".to_owned(),
        rng_seed: "4242".to_owned(),
        year: 1203,
        season: 1,
        player_id: p_player.to_string(),
        ..SessionState::default()
    };
    let meta = SaveMeta {
        schema_version: 1,
        year: 1203,
        season: 1,
        seed: "4242".to_owned(),
        label: "t122_sparse".to_owned(),
    };
    let frontend = FrontendBlock::default();
    let input = WorldSaveInput {
        year: 1203,
        season: 1,
        seed: 4242,
        rng_state: 7777,
        frontend: &frontend,
        session: &session,
        db: &db,
    };

    let archive1 = encode_world_ttd2(&meta, &input).map_err(|e| e.to_string())?;
    assert!(
        archive1.len() < 16 * 1024,
        "sparse TTD2 archive should be a few KB, got {} bytes",
        archive1.len()
    );

    let (_m, loaded) = decode_world_ttd2(&archive1).map_err(|e| e.to_string())?;
    loaded.db.audit().map_err(|e| e.to_string())?;
    assert_eq!(loaded.db.ledger.balance(&Holder::Player), 500.0);
    assert_eq!(loaded.db.ledger.person_balance(p_npc), 325.25);
    assert_eq!(loaded.db.ledger.sect_treasury(s_big), 4_200.5);
    assert!(loaded.db.ledger.allocated_balance_bytes() < 256 * 1024);
    assert!(loaded.db.people.slot_index_bytes() < 128 * 1024);

    // Re-encode must be byte-identical, and SimHost hash must be bit-exact before & after reload.
    let input2 = WorldSaveInput {
        year: loaded.year,
        season: loaded.season,
        seed: loaded.seed,
        rng_state: loaded.rng_state,
        frontend: &loaded.frontend,
        session: &loaded.session,
        db: &loaded.db,
    };
    let archive2 = encode_world_ttd2(&meta, &input2).map_err(|e| e.to_string())?;
    assert_eq!(
        archive1, archive2,
        "TTD2 sparse roundtrip must be byte-exact"
    );

    let mut host_a = SimHost::new(4242);
    let b64 = sim_session::encode_base64(&archive1);
    let r_a = run_cmd(&mut host_a, Command::LoadTtd2 { base64_bytes: b64 })?;
    assert!(
        matches!(r_a, Reply::WorldSummary(_)),
        "load host_a: {r_a:?}"
    );
    let hash_a = host_a.sim_hash();

    let mut host_b = SimHost::new(4242);
    let r_b = run_cmd(
        &mut host_b,
        Command::LoadTtd2 {
            base64_bytes: sim_session::encode_base64(&archive2),
        },
    )?;
    assert!(
        matches!(r_b, Reply::WorldSummary(_)),
        "load host_b: {r_b:?}"
    );
    assert_eq!(hash_a, host_b.sim_hash(), "bit-exact sim_hash parity");
    Ok(())
}

#[test]
fn rewind_next_id_works_across_sparse_pages_and_compaction() -> Res {
    let mut t: Table<PersonId, u32> = Table::new();
    let p_low = pid(4095)?;
    let p_edge = pid(4096)?;
    let p_mid = pid(1_000_000)?;
    let p_hi = pid(1_004_097)?;

    t.insert_with_id(p_low, 1);
    t.insert_with_id(p_edge, 2);
    t.insert_with_id(p_mid, 3);
    t.insert_with_id(p_hi, 4);
    assert_eq!(t.allocated_slot_pages(), 4);
    assert_eq!(t.next_id(), 1_004_098);

    // Cannot rewind below highest live ID + 1.
    t.rewind_next_id(10);
    assert_eq!(t.next_id(), 1_004_098);

    // Removing the highest-page entry frees its page and allows rewinding down to p_mid + 1.
    assert_eq!(t.remove(p_hi), Some(4));
    assert_eq!(t.allocated_slot_pages(), 3);
    t.rewind_next_id(500);
    assert_eq!(t.next_id(), 1_000_001);

    // Removing p_mid frees that page too and allows rewinding to tombstoned floor above p_edge.
    assert_eq!(t.remove(p_mid), Some(3));
    assert_eq!(t.allocated_slot_pages(), 2);
    t.rewind_next_id(50_000);
    assert_eq!(t.next_id(), 50_000);
    t.rewind_next_id(1);
    assert_eq!(t.next_id(), 4097);

    // Compacting preserves order and rewind semantics.
    t.compact();
    assert_eq!(t.remove(p_edge), Some(2));
    t.rewind_next_id(1);
    assert_eq!(t.next_id(), 4096);
    assert_eq!(t.alloc(IdKey::get).map(IdKey::get), Some(4096));
    Ok(())
}

#[test]
fn guarded_world_db_try_upsert_remove_sect_and_mutate_sync_all_indices() -> Res {
    let mut db = WorldDb::new();
    let over = MAX_TABLE_ID + 1;
    assert!(
        db.try_upsert_person(
            pid(over)?,
            PersonRecord {
                id: format!("p{over}"),
                ..PersonRecord::default()
            }
        )
        .is_err()
    );
    assert!(
        db.try_upsert_item(
            iid(over)?,
            ItemRecord {
                id: format!("i{over}"),
                ..ItemRecord::default()
            }
        )
        .is_err()
    );
    assert!(
        db.try_upsert_place(
            lid(over)?,
            PlaceRecord {
                id: format!("l{over}"),
                ..PlaceRecord::default()
            }
        )
        .is_err()
    );
    assert!(
        db.try_upsert_tie(
            tid(over)?,
            TieRecord {
                id: format!("t{over}"),
                ..TieRecord::default()
            }
        )
        .is_err()
    );
    assert!(
        db.try_upsert_sect(
            sid(over)?,
            SectRecord {
                id: format!("s{over}"),
                ..SectRecord::default()
            }
        )
        .is_err()
    );
    assert!(
        db.try_upsert_province(
            vid(over)?,
            ProvinceRecord {
                id: format!("v{over}"),
                ..ProvinceRecord::default()
            }
        )
        .is_err()
    );

    // remove_sect enforces zero finite treasury and zero active escrow.
    let s1 = sid(1)?;
    let s2 = sid(2)?;
    db.try_upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            ..SectRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_sect(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            ..SectRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.ledger
        .try_seed_balance(&Holder::Sect(s1), 50.0)
        .map_err(|e| e.to_string())?;
    assert!(db.remove_sect(s1).is_err(), "non-zero treasury must fail");
    let lot = FeeLotKey("c1:sect_lot".to_owned());
    db.ledger
        .hold_fee(lot.clone(), &Holder::Sect(s1), 50)
        .map_err(|e| e.to_string())?;
    assert_eq!(db.ledger.sect_treasury(s1), 0.0);
    assert!(db.remove_sect(s1).is_err(), "active escrow must fail");
    db.ledger.release_fee(&lot).map_err(|e| e.to_string())?;
    db.ledger
        .burn(&Holder::Sect(s1), 50.0, &MoneyCause::Upkeep)
        .map_err(|e| e.to_string())?;
    assert!(db.remove_sect(s1).map_err(|e| e.to_string())?.is_some());

    // Guarded mutate_{person,item,place,tie} resync all 9 secondary indices + places_tile_epoch.
    let (v1, v2, l1, p1, p2, i1, t1) = (
        vid(1)?,
        vid(2)?,
        lid(1)?,
        pid(1)?,
        pid(2)?,
        iid(1)?,
        tid(1)?,
    );
    db.try_upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            province_id: Some("v1".to_owned()),
            tile: Some(json!([1, 2])),
            ..PlaceRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            sect_id: Some("s2".to_owned()),
            location_id: Some("l1".to_owned()),
            clan_id: Some("ClanAlpha".to_owned()),
            ..PersonRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_item(
        i1,
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("p1".to_owned()),
            ..ItemRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_tie(
        t1,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            ..TieRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;

    let ep0 = db.places_tile_epoch();
    db.mutate_place(l1, |pl| {
        pl.province_id = Some("v2".to_owned());
        pl.tile = Some(json!([3, 4]));
    });
    assert!(db.places_tile_epoch() > ep0);
    assert!(db.by_province(v1).is_empty());
    assert_eq!(db.by_province(v2), &[p1]);

    db.mutate_person(p1, |p| {
        p.alive = false;
    });
    assert!(!db.living().contains(&p1));
    assert!(db.by_sect(s2).is_empty());
    assert!(db.by_place(l1).is_empty());
    assert!(db.by_province(v2).is_empty());
    assert!(db.by_clan("clanalpha").is_empty());

    db.mutate_item(i1, |it| {
        it.owner_id = Some("p2".to_owned());
        it.named = Some("relic_x".to_owned());
    });
    assert!(db.items_by_owner("p1").is_empty());
    assert_eq!(db.items_by_owner("p2"), &[i1]);
    assert_eq!(db.items_by_named(), &[i1]);

    db.mutate_tie(t1, |t| {
        t.b = "p1".to_owned();
    });
    assert!(db.ties_by_person(p2).is_empty());
    assert_eq!(db.tie_by_pair(p1, p1), Some(t1));

    db.debug_assert_indices_synced();
    db.audit().map_err(|e| e.to_string())?;
    Ok(())
}

#[test]
fn rc_w2b_07_bootstrap_world_routes_places_through_upsert_place() -> Res {
    let (db, _rng) =
        sim_world::builder::bootstrap_world(&sim_world::builder::WorldBootstrapSpec::default())
            .map_err(|e| e.to_string())?;
    assert!(
        db.places_tile_epoch() >= db.places.len() as u64 && db.places_tile_epoch() > 0,
        "bootstrap_world must advance places_tile_epoch via upsert_place (epoch={}, places={})",
        db.places_tile_epoch(),
        db.places.len()
    );
    db.debug_assert_indices_synced();
    db.audit().map_err(|e| e.to_string())?;
    Ok(())
}

#[test]
fn three_live_secondary_index_bypasses_keep_indices_synced() -> Res {
    let gd = load_game_data()?;

    // Bypass #3 (`worldgen_topo.rs:590`): generating a world routes places through `upsert_place`,
    // advancing `places_tile_epoch` and keeping all secondary indices consistent.
    let mut host = SimHost::new(2026);
    host.attach_game_data(Arc::clone(&gd));
    let ng = run_cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(2026),
            name: "Bypass Tester".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("sandbox".to_owned()),
            birth_mode: None,
            tribulation_enabled: Some(false),
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert!(
        matches!(ng, Reply::WorldSummary(_)),
        "NewGame failed: {ng:?}"
    );
    assert!(
        host.db().places_tile_epoch() >= host.db().places.len() as u64,
        "worldgen_topo must insert places via upsert_place (epoch={}, places={})",
        host.db().places_tile_epoch(),
        host.db().places.len()
    );
    host.db().audit().map_err(|e| e.to_string())?;

    // Save/load parity on real generated world (dense IDs -> bit-exact sim_hash & TTD2 roundtrip).
    let hash_before = host.sim_hash();
    let meta = SaveMeta {
        schema_version: 1,
        year: host.year(),
        season: host.season(),
        seed: host.seed().to_string(),
        label: "t122_dense_world".to_owned(),
    };
    let input = WorldSaveInput {
        year: host.year(),
        season: host.season(),
        seed: host.seed(),
        rng_state: host.rng_state(),
        frontend: host.frontend(),
        session: host.session(),
        db: host.db(),
    };
    let ttd2 = encode_world_ttd2(&meta, &input).map_err(|e| e.to_string())?;
    let mut reloaded = SimHost::new(2026);
    reloaded.attach_game_data(Arc::clone(&gd));
    let r_load = run_cmd(
        &mut reloaded,
        Command::LoadTtd2 {
            base64_bytes: sim_session::encode_base64(&ttd2),
        },
    )?;
    assert!(
        matches!(r_load, Reply::WorldSummary(_)),
        "reload: {r_load:?}"
    );
    assert_eq!(reloaded.sim_hash(), hash_before);
    reloaded.db().audit().map_err(|e| e.to_string())?;

    // Bypass #2 (`beasts_colonies_ops.rs:358`): failed `advance_beast` routes `alive = true`
    // through `WorldDb::set_person_alive` + `mutate_person` and keeps all indices synced.
    host.session_mut().pending_perk_offer.clear();
    host.session_mut().pending_perk_context.clear();
    let player_id = host
        .session()
        .player_id
        .parse::<PersonId>()
        .map_err(|e| e.to_string())?;
    let player_loc = host
        .db()
        .people
        .get(player_id)
        .and_then(|p| p.location_id.clone());
    // Find a deterministic beast ID whose `advance_beast` roll takes the failure branch (L358).
    let mut hit_fail_branch = false;
    let _ = host
        .db_mut()
        .ledger
        .mint(&Holder::Player, 500_000.0, &MoneyCause::Mine);
    for attempt in 0..20_u32 {
        let beast_id =
            PersonId::from_u32(host.db_mut().alloc_id("people")).ok_or("alloc beast id")?;
        host.db_mut()
            .try_upsert_person(
                beast_id,
                PersonRecord {
                    id: beast_id.to_string(),
                    name: format!("Test Cub {attempt}"),
                    alive: true,
                    is_beast: true,
                    owner_id: Some(player_id.to_string()),
                    location_id: player_loc.clone(),
                    realm_index: 0,
                    stage: 3,
                    level: 9,
                    level_peak: 9,
                    species: Some("linh_ho".to_owned()),
                    ..PersonRecord::default()
                },
            )
            .map_err(|e| e.to_string())?;
        host.db_mut().mutate_person(player_id, |p| {
            p.realm_index = 4;
            p.level = 110;
            p.level_peak = 110;
            p.season_time_used = Some(0.0);
            p.beasts.push(Value::String(beast_id.to_string()));
        });
        host.session_mut().season_time_used = 0.0;
        let mid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc item")?;
        host.db_mut()
            .try_upsert_item(
                mid,
                ItemRecord {
                    id: mid.to_string(),
                    owner_id: Some(player_id.to_string()),
                    kind: Some("material".to_owned()),
                    template_id: Some("yeu_dan".to_owned()),
                    rarity: Some(5),
                    value: Some(2_000.0),
                    qty: Some(10.0),
                    ..ItemRecord::default()
                },
            )
            .map_err(|e| e.to_string())?;
        let adv = run_cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "advance_beast".to_owned(),
                entity_id: beast_id.to_string(),
                target_id: None,
                value_i32: None,
                value_bool: None,
                material_ids: vec![mid.to_string(); 4],
            },
        )?;
        assert!(
            matches!(adv, Reply::ActionAck { .. }),
            "advance_beast failed precondition: {adv:?}"
        );
        assert!(host.db().living().contains(&beast_id));
        host.db().audit().map_err(|e| e.to_string())?;
        if let Reply::ActionAck { message, .. } = adv
            && message.contains("failed advancement")
        {
            hit_fail_branch = true;
            break;
        }
    }
    assert!(
        hit_fail_branch,
        "expected at least one deterministic advance_beast failure branch execution"
    );

    // Bypass #1 (`turn_cult_death.rs:308`): `end_player_life` (via `AttemptAscension` with
    // tribulation disabled) routes `p.alive = false` through `set_person_alive` BEFORE
    // `settle_player_death_world_effects`, keeping all secondary indices synced.
    host.db_mut().mutate_person(player_id, |p| {
        p.realm_index = 4;
        p.level = 110;
        p.level_peak = 110;
    });
    let asc = run_cmd(&mut host, Command::AttemptAscension)?;
    assert!(
        matches!(asc, Reply::ActionAck { .. }),
        "AttemptAscension failed: {asc:?}"
    );
    assert!(
        !host.db().living().contains(&player_id),
        "ended player must be detached from living index"
    );
    host.db().audit().map_err(|e| e.to_string())?;
    Ok(())
}

#[derive(Debug, Clone)]
enum TableOp {
    Alloc(u32),
    Insert(u32, u32),
    Remove(u32),
    Compact,
    SetFloor(u32),
    Rewind(u32),
}

fn table_op_strategy() -> impl Strategy<Value = TableOp> {
    let sparse_id = prop_oneof![
        1_u32..=64,
        4_090_u32..=4_105,
        999_990_u32..=1_000_010,
        (MAX_TABLE_ID - 8)..=MAX_TABLE_ID,
    ];
    prop_oneof![
        3 => any::<u32>().prop_map(TableOp::Alloc),
        4 => (sparse_id.clone(), any::<u32>()).prop_map(|(id, v)| TableOp::Insert(id, v)),
        3 => sparse_id.clone().prop_map(TableOp::Remove),
        1 => Just(TableOp::Compact),
        1 => sparse_id.clone().prop_map(TableOp::SetFloor),
        2 => sparse_id.prop_map(TableOp::Rewind),
    ]
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(64))]

    #[test]
    fn proptest_paged_table_matches_reference_model_and_rewind_next_id(
        ops in prop::collection::vec(table_op_strategy(), 1..120)
    ) {
        let mut table: Table<PersonId, u32> = Table::new();
        let mut model: BTreeMap<u32, u32> = BTreeMap::new();
        let mut order: Vec<u32> = Vec::new();
        let mut expected_next_id: u32 = 1;

        for op in ops {
            match op {
                TableOp::Alloc(val) => {
                    let got = table.alloc(|_| val);
                    if expected_next_id <= MAX_TABLE_ID {
                        let id = expected_next_id;
                        prop_assert_eq!(got.map(IdKey::get), Some(id));
                        prop_assert!(!model.contains_key(&id));
                        model.insert(id, val);
                        order.push(id);
                        expected_next_id = expected_next_id.saturating_add(1);
                    } else {
                        prop_assert_eq!(got, None);
                    }
                }
                TableOp::Insert(raw, val) => {
                    let Some(id) = PersonId::from_u32(raw) else { continue; };
                    let prev = table.insert_with_id(id, val);
                    let exp_prev = model.insert(raw, val);
                    prop_assert_eq!(prev, exp_prev);
                    if exp_prev.is_none() {
                        order.push(raw);
                        if expected_next_id <= raw {
                            expected_next_id = raw.saturating_add(1);
                        }
                    }
                }
                TableOp::Remove(raw) => {
                    let Some(id) = PersonId::from_u32(raw) else { continue; };
                    let got = table.remove(id);
                    let exp = model.remove(&raw);
                    prop_assert_eq!(got, exp);
                    if exp.is_some() {
                        order.retain(|&x| x != raw);
                    }
                }
                TableOp::Compact => {
                    table.compact();
                }
                TableOp::SetFloor(floor) => {
                    table.set_next_id_floor(floor);
                    expected_next_id = expected_next_id.max(floor.max(1));
                }
                TableOp::Rewind(target) => {
                    table.rewind_next_id(target);
                    let min_legal = model.keys().next_back().map_or(1, |&m| m.saturating_add(1));
                    let floored = target.max(min_legal).min(MAX_TABLE_ID + 1);
                    if floored < expected_next_id {
                        expected_next_id = floored;
                    }
                }
            }

            prop_assert_eq!(table.len(), model.len());
            prop_assert_eq!(table.next_id(), expected_next_id);
            let got_order: Vec<(u32, u32)> = table.iter().map(|(id, &v)| (id.get(), v)).collect();
            let exp_order: Vec<(u32, u32)> = order.iter().map(|&id| (id, model[&id])).collect();
            prop_assert_eq!(got_order, exp_order);
        }
    }

    #[test]
    fn proptest_paged_ledger_sparse_roundtrip_and_conservation(
        entries in prop::collection::vec(
            (prop_oneof![1_u32..=32, 999_995_u32..=1_000_005, (MAX_TABLE_ID - 4)..=MAX_TABLE_ID], 0_u32..=50_000),
            1..24
        )
    ) {
        let mut ledger = MoneyLedger::new();
        let mut people_ids: Vec<PersonId> = Vec::new();
        let mut sect_ids: Vec<SectId> = Vec::new();
        for &(raw, amt) in &entries {
            if let Some(p) = PersonId::from_u32(raw) {
                if !people_ids.contains(&p) {
                    people_ids.push(p);
                }
                let _ = ledger.try_seed_balance(&Holder::Npc(p), f64::from(amt));
            }
            if let Some(s) = SectId::from_u32(raw) {
                if !sect_ids.contains(&s) {
                    sect_ids.push(s);
                }
                let _ = ledger.try_seed_balance(&Holder::Sect(s), f64::from(amt) * 2.0);
            }
        }
        ledger.begin_season(&people_ids, &sect_ids);
        prop_assert!(ledger.check_finite().is_ok());
        prop_assert!(ledger.ledger_gap(&people_ids, &sect_ids).abs() < 1e-9);
        prop_assert!(ledger.allocated_balance_bytes() < 512 * 1024);

        let mp = rmp_serde::encode::to_vec(&ledger).map_err(|e| TestCaseError::fail(e.to_string()))?;
        let dec_mp: MoneyLedger = rmp_serde::from_slice(&mp).map_err(|e| TestCaseError::fail(e.to_string()))?;
        prop_assert_eq!(&dec_mp, &ledger);

        let js = serde_json::to_string(&ledger).map_err(|e| TestCaseError::fail(e.to_string()))?;
        let dec_js: MoneyLedger = serde_json::from_str(&js).map_err(|e| TestCaseError::fail(e.to_string()))?;
        prop_assert_eq!(&dec_js, &ledger);
    }
}
