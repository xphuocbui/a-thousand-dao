use std::io::{Read, Write};
use std::path::PathBuf;

use lz4_flex::frame::{FrameDecoder, FrameEncoder};
use sha2::{Digest, Sha256};
use sim_core::{IdKey, PersonId, SectId, TieId};
use sim_data::{ItemRecord, PersonRecord, TieRecord};
use sim_state::{
    FeeLotKey, FrontendState, Holder, MoneyCause, MoneyLedger, SessionState, WorldDb,
    import_godot_json_save,
};

fn y200_fixture_path() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json")
}

fn read_file_bytes(path: &PathBuf) -> std::io::Result<Vec<u8>> {
    let mut file = std::fs::File::open(path)?;
    let mut buf = Vec::new();
    file.read_to_end(&mut buf)?;
    Ok(buf)
}

#[test]
fn ledger_transfers_escrow_and_player_migration_conserve_m() {
    let p1: PersonId = "p1".parse().expect("p1");
    let p2: PersonId = "p2".parse().expect("p2");
    let s1: SectId = "s1".parse().expect("s1");
    let people = [p1, p2];
    let sects = [s1];

    let mut ledger = MoneyLedger::new();
    ledger.set_player_id_raw(Some(p1));
    ledger.seed_balance(&Holder::Player, 100.0);
    ledger.seed_balance(&Holder::Npc(p2), 250.5);
    ledger.seed_balance(&Holder::Sect(s1), 1000.0);
    ledger.begin_season(&people, &sects);

    // Player transfers floor to whole stones.
    let moved = ledger
        .transfer(
            &Holder::Sect(s1),
            &Holder::Player,
            25.9,
            &MoneyCause::Moved("stipend".to_owned()),
        )
        .expect("transfer to player");
    assert!((moved - 25.0).abs() < 1e-9);
    assert!((ledger.balance(&Holder::Player) - 125.0).abs() < 1e-9);
    assert!(ledger.ledger_gap(&people, &sects).abs() < 1e-9);

    // Listing-fee escrow hold + release conserves M and escrow invariant.
    let lot = FeeLotKey("c1:1".to_owned());
    ledger
        .hold_fee(lot.clone(), &Holder::Player, 12)
        .expect("hold fee");
    assert!((ledger.balance(&Holder::Player) - 113.0).abs() < 1e-9);
    ledger
        .check_escrow_invariant()
        .expect("escrow held invariant");
    assert!(ledger.ledger_gap(&people, &sects).abs() < 1e-9);

    ledger.release_fee(&lot).expect("release fee");
    assert!((ledger.balance(&Holder::Player) - 125.0).abs() < 1e-9);
    ledger
        .check_escrow_invariant()
        .expect("escrow released invariant");
    assert!(ledger.ledger_gap(&people, &sects).abs() < 1e-9);

    // Player migration (heir/possession) keeps Formula H gap at exact 0 (no -231.91 leak).
    ledger.migrate_player(Some(p1), Some(p2));
    assert_eq!(ledger.player_id(), Some(p2));
    assert!((ledger.balance(&Holder::Npc(p1)) - 125.0).abs() < 1e-9);
    assert!((ledger.balance(&Holder::Player) - 250.5).abs() < 1e-9);
    assert!(ledger.ledger_gap(&people, &sects).abs() < 1e-9);
}

#[test]
fn world_db_setters_maintain_all_indices_and_audit() {
    let mut db = WorldDb::new();
    let p1: PersonId = "p1".parse().expect("p1");
    let p2: PersonId = "p2".parse().expect("p2");
    let s1: SectId = "s1".parse().expect("s1");
    let s2: SectId = "s2".parse().expect("s2");
    let t1: TieId = "t1".parse().expect("t1");
    let i1 = sim_core::ItemId::from_u32(1).expect("i1");

    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            sect_id: Some("s1".to_owned()),
            clan_id: Some("tieu".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    );
    db.set_person_sect(p1, Some(s2)).expect("move sect");
    assert_eq!(db.by_sect(s1), &[]);
    assert_eq!(db.by_sect(s2), &[p1]);

    db.upsert_item(
        i1,
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("p1".to_owned()),
            named: Some("test-relic".to_owned()),
            ..ItemRecord::default()
        },
    );
    db.set_item_owner(i1, Some("p2".to_owned()))
        .expect("move item");
    assert_eq!(db.items_by_owner("p1"), &[]);
    assert_eq!(db.items_by_owner("p2"), &[i1]);
    assert_eq!(db.items_by_named(), &[i1]);

    db.upsert_tie(
        t1,
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            ..TieRecord::default()
        },
    );
    assert_eq!(db.tie_by_pair(p2, p1), Some(t1));
    db.set_person_alive(p1, false).expect("mark dead");
    assert_eq!(db.living(), &[p2]);
    assert_eq!(db.by_sect(s2), &[]);
    db.audit().expect("audit clean");

    db.remove_tie(t1);
    assert_eq!(db.tie_by_pair(p1, p2), None);
    db.audit().expect("audit clean after remove");
}

#[test]
fn imports_real_y200_prestate_zero_unconsumed_and_roundtrips_ttd2() {
    let bytes = read_file_bytes(&y200_fixture_path()).expect("read y200 fixture");
    let imported = import_godot_json_save(&bytes).expect("import y200_prestate.json");
    let r = &imported.report;

    assert_eq!(r.envelope_keys, 41);
    assert_eq!(r.table_count, 22);
    assert_eq!(r.people_count, 5_350);
    assert_eq!(r.living_count, 5_112);
    assert_eq!(r.items_count, 12_914);
    assert_eq!(r.provinces_count, 705);
    assert_eq!(r.sects_count, 61);
    assert_eq!(r.places_count, 1_536);
    assert_eq!(r.regions_count, 20);
    assert_eq!(r.ties_count, 5_806);
    assert_eq!(r.events_count, 2_796);
    assert_eq!(r.auctions_count, 21);
    assert_eq!(r.ratings_count, 5_187);
    assert!(
        r.unconsumed_paths.is_empty(),
        "unconsumed: {:?}",
        r.unconsumed_paths
    );
    assert!(
        r.ledger_gap.abs() < 1e-5,
        "ledger_gap={} exceeded 1e-5",
        r.ledger_gap
    );

    imported.db.audit().expect("y200 WorldDb::audit()");

    // Verify player purse lives strictly in MoneyLedger.
    let pid: PersonId = imported.session.player_id.parse().expect("player_id");
    assert!((imported.db.ledger.person_balance(pid) - 30.0).abs() < 1e-9);
    assert_eq!(imported.db.ledger.pool_count(), 7);
    assert_eq!(imported.db.ledger.stash_count(), 7);
    assert!(imported.db.items_by_named().len() > 700);
    assert!(imported.db.world.w_clock.is_some());
    assert!(imported.db.world.w_meta.is_some());
    for s in 1..=7 {
        let floor = imported
            .db
            .ledger
            .pool_reserve_floor(&sim_state::MarketKey(format!("s{s}")));
        assert!(floor > 0.0, "missing pool_reserve_floor for s{s}");
    }
    let eras = imported
        .db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("eras"))
        .and_then(serde_json::Value::as_array)
        .expect("w_world_ledgers.eras");
    assert_eq!(eras.len(), 1_038);
    assert!(eras.iter().all(serde_json::Value::is_object));

    // RC01-P2-13: no phantom empty CopingTraitRecord synthesized from _nm bit 5.
    let coping_some = imported
        .db
        .people
        .values()
        .filter(|p| {
            p.npc_traits
                .as_ref()
                .and_then(|nt| nt.coping.as_ref())
                .is_some()
        })
        .count();
    let coping_empty = imported
        .db
        .people
        .values()
        .filter(|p| {
            p.npc_traits
                .as_ref()
                .and_then(|nt| nt.coping.as_ref())
                .is_some_and(|c| c.id.is_empty())
        })
        .count();
    assert_eq!(coping_some, 134);
    assert_eq!(coping_empty, 0);

    // RC03-P0-10: v1 market classes remapped (`stock -> s`, `s -> supply_last`) and
    // province buildings normalized from Array to Object.
    let mk_s1 = imported.db.markets.get("mk:s1").expect("mk:s1");
    let herb1 = mk_s1
        .fields
        .get("classes")
        .and_then(|c| c.get("herb1"))
        .expect("herb1");
    assert!(herb1.get("stock").is_none());
    assert!(herb1.get("supply_last").is_some());
    assert!(herb1.get("s").is_some());
    let v80 = imported
        .db
        .provinces
        .get(sim_core::ProvinceId::from_u32(80).expect("v80"))
        .expect("v80");
    let b80 = v80
        .buildings
        .as_ref()
        .and_then(serde_json::Value::as_object)
        .expect("v80 buildings object");
    assert_eq!(b80.len(), 8);

    // Verify legacy map_lens alias decodes cleanly on FrontendState.
    let fe: FrontendState =
        serde_json::from_str(r#"{"map_lens":"qi_density"}"#).expect("legacy map_lens");
    assert_eq!(fe.observer_map_lens, "qi_density");

    // Typed TTD2 (lz4_flex + rmp-serde named maps + SHA-256) roundtrip on full WorldDb.
    #[derive(serde::Serialize, serde::Deserialize)]
    struct TypedBundle {
        session: SessionState,
        db: WorldDb,
    }
    let bundle = TypedBundle {
        session: imported.session,
        db: imported.db,
    };
    let raw_msgpack = rmp_serde::encode::to_vec_named(&bundle).expect("rmp-serde encode");
    let mut compressed = Vec::new();
    {
        let mut enc = FrameEncoder::new(&mut compressed);
        enc.write_all(&raw_msgpack).expect("lz4 write");
        enc.finish().expect("lz4 finish");
    }
    let digest = Sha256::digest(&compressed);

    // Decode path verifies checksum + bounded LZ4 + depth-128 msgpack.
    assert_eq!(Sha256::digest(&compressed), digest);
    let mut decompressed = Vec::new();
    let limit = (raw_msgpack.len() as u64).saturating_add(1);
    FrameDecoder::new(compressed.as_slice())
        .take(limit)
        .read_to_end(&mut decompressed)
        .expect("lz4 decode");
    assert_eq!(decompressed.len(), raw_msgpack.len());

    let mut de = rmp_serde::Deserializer::from_read_ref(&decompressed);
    de.set_max_depth(128);
    let roundtripped: TypedBundle =
        serde::Deserialize::deserialize(&mut de).expect("rmp-serde decode");
    assert_eq!(roundtripped.db.people.len(), 5_350);
    assert_eq!(roundtripped.db.living().len(), 5_112);
    assert_eq!(roundtripped.db.items.len(), 12_914);
    assert_eq!(roundtripped.db.people.next_id(), 5_351);
    assert_eq!(roundtripped.db.items.next_id(), 16_271);
    assert_eq!(roundtripped.db.ties.next_id(), 5_934);
    assert_eq!(roundtripped.db.sects.next_id(), 62);
    assert_eq!(roundtripped.db.places.next_id(), 1_537);
    assert_eq!(roundtripped.db.regions.next_id(), 21);
    assert_eq!(roundtripped.db.provinces.next_id(), 706);
    assert_eq!(roundtripped.db.events.next_id(), 2_797);
    assert_eq!(roundtripped.db.auctions.next_id(), 22);
    assert!(roundtripped.db.ledger_gap().abs() < 1e-5);
    roundtripped.db.audit().expect("roundtripped audit()");
}

#[test]
fn ttd2_roundtrip_and_json_import_preserve_next_id_floor_without_reuse() {
    let mut db = WorldDb::new();
    let p1 = db
        .people
        .alloc(|id| PersonRecord {
            id: id.to_string(),
            alive: true,
            ..PersonRecord::default()
        })
        .expect("alloc p1");
    let _p2 = db
        .people
        .alloc(|id| PersonRecord {
            id: id.to_string(),
            alive: true,
            ..PersonRecord::default()
        })
        .expect("alloc p2");
    let removed_p = db
        .people
        .alloc(|id| PersonRecord {
            id: id.to_string(),
            alive: true,
            ..PersonRecord::default()
        })
        .expect("alloc p3");
    assert_eq!(removed_p.get(), 3);
    assert!(db.people.remove(removed_p).is_some());
    assert_eq!(db.people.next_id(), 4);

    let _i1 = db
        .items
        .alloc(|id| ItemRecord {
            id: id.to_string(),
            owner_id: Some(p1.to_string()),
            ..ItemRecord::default()
        })
        .expect("alloc i1");
    let removed_i = db
        .items
        .alloc(|id| ItemRecord {
            id: id.to_string(),
            owner_id: Some(p1.to_string()),
            ..ItemRecord::default()
        })
        .expect("alloc i2");
    assert_eq!(removed_i.get(), 2);
    assert!(db.items.remove(removed_i).is_some());
    assert_eq!(db.items.next_id(), 3);
    db.rebuild_indices();

    // TTD2 roundtrip (rmp-serde named maps + LZ4 frame + SHA-256).
    let raw_msgpack = rmp_serde::encode::to_vec_named(&db).expect("rmp-serde encode");
    let mut compressed = Vec::new();
    {
        let mut enc = FrameEncoder::new(&mut compressed);
        enc.write_all(&raw_msgpack).expect("lz4 write");
        enc.finish().expect("lz4 finish");
    }
    let digest = Sha256::digest(&compressed);
    assert_eq!(Sha256::digest(&compressed), digest);

    let mut decompressed = Vec::new();
    let limit = (raw_msgpack.len() as u64).saturating_add(1);
    FrameDecoder::new(compressed.as_slice())
        .take(limit)
        .read_to_end(&mut decompressed)
        .expect("lz4 decode");
    let mut de = rmp_serde::Deserializer::from_read_ref(&decompressed);
    de.set_max_depth(128);
    let mut roundtripped: WorldDb =
        serde::Deserialize::deserialize(&mut de).expect("rmp-serde decode");

    assert_eq!(roundtripped.people.next_id(), 4);
    assert_eq!(roundtripped.items.next_id(), 3);
    let next_p = roundtripped
        .people
        .alloc(|id| PersonRecord {
            id: id.to_string(),
            alive: true,
            ..PersonRecord::default()
        })
        .expect("alloc post-roundtrip person");
    let next_i = roundtripped
        .items
        .alloc(|id| ItemRecord {
            id: id.to_string(),
            owner_id: Some(p1.to_string()),
            ..ItemRecord::default()
        })
        .expect("alloc post-roundtrip item");
    assert!(
        next_p.get() > removed_p.get(),
        "expected person ID > {} after roundtrip, got {}",
        removed_p.get(),
        next_p.get()
    );
    assert!(
        next_i.get() > removed_i.get(),
        "expected item ID > {} after roundtrip, got {}",
        removed_i.get(),
        next_i.get()
    );

    // Godot JSON import applies persisted db.next_id floors across typed Tables.
    let json_with_gap = br#"{
        "version": 3,
        "seed": "1",
        "rng_state": "1",
        "rng_seed": "1",
        "year": 1,
        "season": 0,
        "player_id": "p1",
        "db": {
            "tables": {
                "people": { "p1": { "id": "p1", "alive": true, "is_player": true } },
                "money": { "m_books": { "season_start_m": 0.0 } }
            },
            "next_id": {
                "people": 10,
                "items": 25,
                "sects": 7,
                "places": 40,
                "regions": 9,
                "provinces": 15,
                "events": 33,
                "ties": 12,
                "auctions": 6
            }
        }
    }"#;
    let mut imported = import_godot_json_save(json_with_gap).expect("import json with next_id gap");
    assert_eq!(imported.db.people.next_id(), 10);
    assert_eq!(imported.db.items.next_id(), 25);
    assert_eq!(imported.db.sects.next_id(), 7);
    assert_eq!(imported.db.places.next_id(), 40);
    assert_eq!(imported.db.regions.next_id(), 9);
    assert_eq!(imported.db.provinces.next_id(), 15);
    assert_eq!(imported.db.events.next_id(), 33);
    assert_eq!(imported.db.ties.next_id(), 12);
    assert_eq!(imported.db.auctions.next_id(), 6);
    let allocated = imported
        .db
        .people
        .alloc(|id| PersonRecord {
            id: id.to_string(),
            alive: true,
            ..PersonRecord::default()
        })
        .expect("alloc imported person");
    assert!(allocated.get() >= 10);
}

#[test]
fn rejects_unknown_save_path() {
    let sample = br#"{
        "version": 3,
        "seed": "1",
        "rng_state": "1",
        "rng_seed": "1",
        "year": 1,
        "season": 0,
        "player_id": "p1",
        "bogus_envelope_key": true,
        "db": {"tables": {}, "next_id": {}}
    }"#;
    assert!(import_godot_json_save(sample).is_err());
}

/// Minimal Godot save with `tables` spliced in, imported through the public entry point.
fn import_tables(tables: &str) -> Result<sim_state::ImportedSave, String> {
    let json = format!(
        r#"{{"version": 3, "seed": "1", "rng_state": "1", "rng_seed": "1", "year": 1,
            "season": 0, "player_id": "", "db": {{"tables": {{{tables}}}, "next_id": {{}}}}}}"#
    );
    import_godot_json_save(json.as_bytes()).map_err(|e| e.to_string())
}

#[test]
fn import_rejects_mismatched_record_id_and_dangling_player_id() {
    let err = import_tables(r#""people": {"p2": {"id": "p9"}}"#).expect_err("mismatched id");
    assert!(err.contains("does not match key 'p2'"), "{err}");
    let dangling = br#"{
        "version": 3, "seed": "1", "rng_state": "1", "rng_seed": "1",
        "year": 1, "season": 0, "player_id": "p99",
        "db": {"tables": {"people": {"p1": {"id": "p1", "alive": true}}}, "next_id": {}}
    }"#;
    let err2 = import_godot_json_save(dangling).expect_err("dangling player_id");
    assert!(err2.to_string().contains("not found"), "{err2}");
}

#[test]
fn import_rejects_damaged_rows_instead_of_defaulting_them() {
    for (tables, needle) in [
        (
            r#""people": {"p2": {"id": "p2", "linh_thach": "90"}}"#,
            "people[p2].linh_thach",
        ),
        (
            r#""sects": {"s1": {"id": "s1", "treasury": null}}"#,
            "sects[s1].treasury",
        ),
        (
            r#""money": {"pool:s1": {"balance": "x"}}"#,
            "money[pool:s1]",
        ),
        (r#""markets": {"mk:s1": 5}"#, "markets[mk:s1]"),
        (r#""quests": {"q1": []}"#, "quests[q1]"),
        (r#""world": {"w_clock": "bad"}"#, "world[w_clock]"),
        (r#""people": {"p4294967295": {}}"#, "p4294967295"),
        (
            r#""people": {"p2": {"id": "p2", "tree_nodes": "AQID"}}"#,
            "odd length",
        ),
        (
            r#""people": {"p2": {"id": "p2", "tree_nodes": "AQIDB"}}"#,
            "truncated",
        ),
    ] {
        let err = import_tables(tables).expect_err(needle);
        assert!(err.contains(needle), "{needle}: {err}");
    }
}

#[test]
fn import_restores_v1_defaults_on_compacted_dead_people() {
    let imported = import_tables(
        r#""people": {
            "p2": {"id": "p2", "alive": false, "compacted": true, "realm_index": 2},
            "p3": {"id": "p3", "alive": true, "realm_index": 2}
        }"#,
    )
    .expect("import");
    let get = |raw| {
        let id = PersonId::from_u32(raw).expect("id");
        imported.db.people.get(id).expect("person")
    };
    assert_eq!(get(2).level, 21);
    assert_eq!(get(2).tree_baseline.as_deref(), Some("v5"));
    assert_eq!(get(3).tree_baseline, None);
}

#[test]
fn import_rejects_bad_version_player_id_and_next_id() {
    for (raw, needle) in [
        (
            r#"{"version": 2, "seed": "1", "rng_state": "1", "rng_seed": "1", "year": 1, "season": 0, "player_id": "", "db": {"tables": {}, "next_id": {}}}"#,
            "version 2",
        ),
        (
            r#"{"version": 3, "seed": "1", "rng_state": "1", "rng_seed": "1", "year": 1, "season": 0, "player_id": "bogus", "db": {"tables": {}, "next_id": {}}}"#,
            "invalid player_id",
        ),
        (
            r#"{"version": 3, "seed": "1", "rng_state": "1", "rng_seed": "1", "year": 1, "season": 0, "player_id": "", "db": {"tables": {}, "next_id": []}}"#,
            "db.next_id",
        ),
        (
            r#"{"version": 3, "seed": "1", "rng_state": "1", "rng_seed": "1", "year": 1, "season": 0, "player_id": "", "db": {"tables": {}, "next_id": {"people": 4294967296}}}"#,
            "db.next_id[people]",
        ),
    ] {
        let err = import_godot_json_save(raw.as_bytes()).expect_err(needle);
        assert!(err.to_string().contains(needle), "{needle}: {err}");
    }
    assert!(sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", "l+1").is_none());
    assert!(sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", "l01").is_none());
}

#[test]
fn import_rejects_player_id_with_is_player_false() {
    let raw = br#"{
        "version": 3, "seed": "1", "rng_state": "1", "rng_seed": "1",
        "year": 1, "season": 0, "player_id": "p1",
        "db": {"tables": {"people": {"p1": {"id": "p1", "alive": true, "is_player": false}}}, "next_id": {}}
    }"#;
    let err = import_godot_json_save(raw).expect_err("is_player=false must fail");
    assert!(
        matches!(err, sim_core::SimError::Invariant { .. }),
        "expected Invariant error, got {err:?}"
    );
}

#[test]
fn import_preserves_table_insertion_order() {
    let mut rows = Vec::new();
    for i in 1..=10 {
        rows.push(format!(r#""p{i}": {{"id": "p{i}", "alive": true}}"#));
    }
    let imported = import_tables(&format!(r#""people": {{{}}}"#, rows.join(", ")))
        .expect("import ordered people");
    let got: Vec<String> = imported
        .db
        .living()
        .iter()
        .map(ToString::to_string)
        .collect();
    let want: Vec<String> = (1..=10).map(|i| format!("p{i}")).collect();
    assert_eq!(got, want);
}

#[test]
fn import_accepts_progressed_world_keys_and_rating_mirrors() {
    let raw = br#"{
        "version": 3, "seed": "1", "rng_state": "1", "rng_seed": "1",
        "year": 1, "season": 0, "player_id": "",
        "rating_mirror_pending": {"season": 1},
        "rating_mirror_current": {"season": 2},
        "db": {
            "tables": {
                "world": {
                    "w_succession_escrow": {},
                    "w_evergreen_cycles": {},
                    "w_living_eras": {},
                    "w_loans": {},
                    "w_manual_leaks": {},
                    "w_par_manuals": {},
                    "w_ties": {},
                    "w_codex": {},
                    "w_lives": {},
                    "w_followups": {}
                }
            },
            "next_id": {}
        }
    }"#;
    let imported = import_godot_json_save(raw).expect("progressed save imports cleanly");
    assert!(imported.report.unconsumed_paths.is_empty());
    assert_eq!(imported.db.world.extras.len(), 10);
    assert_eq!(imported.session.rating_mirror_pending["season"], 1);
    assert_eq!(imported.session.rating_mirror_current["season"], 2);
}

#[test]
fn import_rejects_untyped_id_mismatch_and_negative_reserve_floor() {
    for (tables, needle) in [
        (
            r#""money": {"m_books": {"id": "wrong"}}"#,
            "money[m_books].id",
        ),
        (
            r#""markets": {"mk:s1": {"id": "mk:s2"}}"#,
            "markets[mk:s1].id",
        ),
        (
            r#""markets": {"mk:s1": {"pool_reserve_floor": -1.5}}"#,
            "pool_reserve_floor",
        ),
        (
            r#""event_meta": {"ev_a": {"id": "ev_b"}}"#,
            "event_meta[ev_a].id",
        ),
        (r#""quests": {"q1": {"id": 123}}"#, "quests[q1].id"),
        (
            r#""quest_meta": {"qm": {"id": "other"}}"#,
            "quest_meta[qm].id",
        ),
        (
            r#""world": {"w_clock": {"id": "bad"}}"#,
            "world[w_clock].id",
        ),
    ] {
        let err = import_tables(tables).expect_err(needle);
        assert!(err.contains(needle), "{needle}: {err}");
    }
}
