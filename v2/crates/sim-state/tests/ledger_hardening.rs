use serde_json::{Value, json};
use sim_core::{MAX_TABLE_ID, OrdMap, PersonId, PlaceId, SectId, SimError};
use sim_data::{
    EventMetaRecord, MarketRecord, PersonRecord, PlaceRecord, QuestMetaRecord, QuestRecord,
    RatingRecord, StandingRecord,
};
use sim_state::{
    FeeLotKey, Holder, MarketKey, MoneyCause, MoneyLedger, WorldDb, import_godot_json_save,
};

fn minimal_godot_v3_save(
    tables: Value,
    extra_root: &[(&str, Value)],
    extra_db: &[(&str, Value)],
) -> serde_json::Result<Vec<u8>> {
    let mut db_obj = json!({
        "tables": tables,
        "next_id": {}
    });
    if let Some(m) = db_obj.as_object_mut() {
        for (k, v) in extra_db {
            m.insert((*k).to_owned(), v.clone());
        }
    }
    let mut root = json!({
        "version": 3,
        "seed": "42",
        "rng_state": "42",
        "rng_seed": "42",
        "year": 1,
        "season": 0,
        "player_id": "",
        "db": db_obj
    });
    if let Some(m) = root.as_object_mut() {
        for (k, v) in extra_root {
            m.insert((*k).to_owned(), v.clone());
        }
    }
    serde_json::to_vec(&root)
}

#[test]
fn empty_market_key_rejected_and_hold_fee_overflow_is_atomic() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let cause = MoneyCause::Moved("test".to_owned());

    // (a) Empty Pool("") and Stash("") rejected across transfer, mint, burn, hold_fee;
    // non-empty "mk:s1" remains accepted.
    let mut l = MoneyLedger::new();
    l.seed_balance(&Holder::Npc(p1), 100.0);
    let empty_pool = Holder::Pool(MarketKey(String::new()));
    let empty_stash = Holder::Stash(MarketKey(String::new()));
    for bad in [&empty_pool, &empty_stash] {
        assert!(matches!(
            l.transfer(&Holder::Npc(p1), bad, 10.0, &cause),
            Err(SimError::Invariant { .. })
        ));
        assert!(matches!(
            l.transfer(bad, &Holder::Npc(p1), 10.0, &cause),
            Err(SimError::Invariant { .. })
        ));
        assert!(matches!(
            l.mint(bad, 10.0, &MoneyCause::Mine),
            Err(SimError::Invariant { .. })
        ));
        assert!(matches!(
            l.burn(bad, 10.0, &MoneyCause::Stones),
            Err(SimError::Invariant { .. })
        ));
        assert!(matches!(
            l.hold_fee(FeeLotKey("c1:empty".to_owned()), bad, 5),
            Err(SimError::Invariant { .. })
        ));
    }
    let mk_pool = Holder::Pool(MarketKey("mk:s1".to_owned()));
    l.mint(&mk_pool, 25.0, &MoneyCause::Mine)
        .expect("mk:s1 accepted");
    assert_eq!(l.balance(&mk_pool), 25.0);

    // (b) Importer rejects "pool:", "stash:", and "mk:" with SaveCorrupt.
    for (tables, label) in [
        (
            json!({"money": {"pool:": {"id": "pool:", "balance": 1.0}}}),
            "pool:",
        ),
        (
            json!({"money": {"stash:": {"id": "stash:", "balance": 1.0}}}),
            "stash:",
        ),
        (json!({"markets": {"mk:": {"id": "mk:"}}}), "mk:"),
    ] {
        let bytes = minimal_godot_v3_save(tables, &[], &[]).expect("serialize save");
        let err = import_godot_json_save(&bytes).expect_err(label);
        assert!(
            matches!(err, SimError::SaveCorrupt { .. }),
            "{label}: {err:?}"
        );
    }

    // (c) hold_fee with escrow_deposited = f64::MAX fails atomically without debiting payer.
    let mut l_ov = MoneyLedger::new();
    l_ov.seed_balance(&Holder::Npc(p1), 100.0);
    let mut raw = serde_json::to_value(&l_ov).expect("to_value");
    raw["escrow_deposited"] = json!(f64::MAX);
    let mut l_ov: MoneyLedger = serde_json::from_value(raw).expect("from_value");
    let err = l_ov
        .hold_fee(FeeLotKey("c1:ov".to_owned()), &Holder::Npc(p1), 10)
        .expect_err("escrow_deposited overflow");
    assert!(matches!(err, SimError::Invariant { .. }), "{err:?}");
    assert_eq!(l_ov.balance(&Holder::Npc(p1)), 100.0);
    assert_eq!(l_ov.total_held_fees(), 0.0);
    assert!(!l_ov.has_escrow_for_payer("p1"));
}

#[test]
fn nan_source_balance_overflow_and_whole_stone_ceiling_fail_closed() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let cause = MoneyCause::Moved("test".to_owned());

    let mk_nan_ledger = |attach_p1: bool| {
        let mut l = MoneyLedger::new();
        if attach_p1 {
            l.set_player_id_raw(Some(p1));
            l.seed_balance(&Holder::Player, f64::NAN);
        } else {
            l.seed_balance(&Holder::Npc(p1), f64::NAN);
        }
        l.seed_balance(&Holder::Npc(p2), 10.0);
        l
    };

    // (a) All 7 debit/batch paths fail closed on NaN without zeroing source or crediting receiver/escrow.
    for is_player in [false, true] {
        let src = if is_player {
            Holder::Player
        } else {
            Holder::Npc(p1)
        };
        let mut l = mk_nan_ledger(is_player);
        assert!(matches!(
            l.transfer(&src, &Holder::Npc(p2), 5.0, &cause),
            Err(SimError::Invariant { .. })
        ));
        assert!(l.balance(&src).is_nan());
        assert_eq!(l.balance(&Holder::Npc(p2)), 10.0);

        let mut l = mk_nan_ledger(is_player);
        assert!(matches!(
            l.burn(&src, 5.0, &MoneyCause::Stones),
            Err(SimError::Invariant { .. })
        ));
        assert!(l.balance(&src).is_nan());

        let mut l = mk_nan_ledger(is_player);
        assert!(matches!(
            l.hold_fee(FeeLotKey("c1:nan".to_owned()), &src, 5),
            Err(SimError::Invariant { .. })
        ));
        assert!(l.balance(&src).is_nan());
        assert_eq!(l.total_held_fees(), 0.0);

        let mut l = mk_nan_ledger(is_player);
        assert!(matches!(
            l.pay_out_npcs(&src, &[(p2, 5.0)], &cause),
            Err(SimError::Invariant { .. })
        ));
        assert!(l.balance(&src).is_nan());
        assert_eq!(l.balance(&Holder::Npc(p2)), 10.0);
    }

    let mut l = mk_nan_ledger(false);
    assert!(matches!(
        l.collect_in_npcs(&Holder::Npc(p2), &[(p1, 5.0)], &cause),
        Err(SimError::Invariant { .. })
    ));
    assert!(l.balance(&Holder::Npc(p1)).is_nan());
    assert_eq!(l.balance(&Holder::Npc(p2)), 10.0);

    let mut l = mk_nan_ledger(false);
    assert!(matches!(
        l.burn_many_npcs(&[(p1, 5.0)], &MoneyCause::Stones),
        Err(SimError::Invariant { .. })
    ));
    assert!(l.balance(&Holder::Npc(p1)).is_nan());

    let mut l = mk_nan_ledger(false);
    assert!(matches!(
        l.refund_person_deposit(p2, 5.0, &Holder::Npc(p1), &cause),
        Err(SimError::Invariant { .. })
    ));
    assert!(l.balance(&Holder::Npc(p1)).is_nan());
    assert_eq!(l.balance(&Holder::Npc(p2)), 10.0);

    // (b) Receiver at f64::MAX fails atomically with unchanged sender.
    let mut l_ov = MoneyLedger::new();
    l_ov.seed_balance(&Holder::Npc(p1), 100.0);
    l_ov.seed_balance(&Holder::Npc(p2), f64::MAX);
    assert!(matches!(
        l_ov.transfer(&Holder::Npc(p1), &Holder::Npc(p2), 10.0, &cause),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_ov.balance(&Holder::Npc(p1)), 100.0);
    assert_eq!(l_ov.balance(&Holder::Npc(p2)), f64::MAX);

    assert!(matches!(
        l_ov.pay_out_npcs(&Holder::Npc(p1), &[(p2, 10.0)], &cause),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_ov.balance(&Holder::Npc(p1)), 100.0);
    assert!(matches!(
        l_ov.mint(&Holder::Npc(p2), 10.0, &MoneyCause::Mine),
        Err(SimError::Invariant { .. })
    ));

    // (c) Whole-stone exactness ceiling: > 2^53 rejected on hold_fee and player ops.
    let mut l_ceil = MoneyLedger::new();
    l_ceil.set_player_id_raw(Some(p1));
    l_ceil.seed_balance(&Holder::Player, 1e25);
    l_ceil.seed_balance(&Holder::Npc(p2), 1e25);
    assert!(matches!(
        l_ceil.hold_fee(
            FeeLotKey("c1:big".to_owned()),
            &Holder::Player,
            (1_i64 << 53) + 1
        ),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        l_ceil.transfer(&Holder::Player, &Holder::Npc(p2), 1e20, &cause),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        l_ceil.transfer(&Holder::Npc(p2), &Holder::Player, 1e20, &cause),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        l_ceil.mint(&Holder::Player, 1e20, &MoneyCause::Mine),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        l_ceil.burn(&Holder::Player, 1e20, &MoneyCause::Stones),
        Err(SimError::Invariant { .. })
    ));
}

#[test]
fn import_people_missing_alive_defaults_true_on_both_record_and_ledger() {
    let bytes = minimal_godot_v3_save(
        json!({
            "money": {
                "m_books": {
                    "id": "m_books",
                    "season_start_m": 42.5,
                    "player_net": 0.0,
                    "minted": {},
                    "burned": {},
                    "moved": {}
                }
            },
            "people": {
                "p1": {
                    "id": "p1",
                    "name": "Han Li",
                    "linh_thach": 42.5
                }
            }
        }),
        &[],
        &[],
    )
    .expect("serialize save");
    let imported = import_godot_json_save(&bytes).expect("import missing alive");
    let p1 = PersonId::from_u32(1).expect("p1");
    let rec = imported.db.people.get(p1).expect("p1 record");
    assert!(rec.alive);
    assert!(imported.db.living().contains(&p1));
    assert_eq!(imported.db.ledger.balance(&Holder::Npc(p1)), 42.5);
    imported.db.audit().expect("audit passes");

    let bad_alive = minimal_godot_v3_save(
        json!({
            "people": {
                "p1": {
                    "id": "p1",
                    "name": "Null Alive",
                    "alive": null
                }
            }
        }),
        &[],
        &[],
    )
    .expect("serialize save");
    let err = import_godot_json_save(&bad_alive).expect_err("null alive rejected");
    assert!(matches!(err, SimError::SaveCorrupt { .. }), "{err:?}");
}

#[test]
fn import_auctions_seeds_player_reserved_listing_fee_escrow() {
    let bytes = minimal_godot_v3_save(
        json!({
            "money": {
                "pool:s1": {"id": "pool:s1", "balance": 500.0},
                "m_books": {
                    "id": "m_books",
                    "season_start_m": 500.0,
                    "player_net": 0.0,
                    "minted": {},
                    "burned": {},
                    "moved": {}
                }
            },
            "people": {
                "p1": {
                    "id": "p1",
                    "name": "Player",
                    "alive": true,
                    "is_player": true,
                    "linh_thach": 200.0
                }
            },
            "sects": {
                "s1": {
                    "id": "s1",
                    "name": "Azure Cloud",
                    "treasury": 0.0
                }
            },
            "auctions": {
                "c1": {
                    "id": "c1",
                    "status": "open",
                    "market_sect_id": "s1",
                    "holder_sect_id": "s1",
                    "lots": [
                        {
                            "lot_id": "lot_1",
                            "status": "pending",
                            "consignor_id": "p1",
                            "reserved_listing_fee": 75
                        }
                    ]
                }
            }
        }),
        &[("player_id", json!("p1"))],
        &[],
    )
    .expect("serialize save");
    let mut imported = import_godot_json_save(&bytes).expect("import auction escrow");
    imported
        .db
        .ledger
        .check_escrow_invariant()
        .expect("escrow invariant");
    assert!(imported.db.ledger_gap().abs() < 1e-5);
    let auc = imported
        .db
        .auctions
        .get("c1".parse().expect("c1"))
        .expect("c1");
    assert_eq!(auc.lots[0]["escrow_held"], json!(true));

    let released = imported
        .db
        .ledger
        .release_fee(&FeeLotKey("c1:lot_1".to_owned()))
        .expect("release seeded fee");
    assert_eq!(released.whole_stones, 75);
    assert_eq!(imported.db.ledger.balance(&Holder::Player), 275.0);
    assert_eq!(
        imported
            .db
            .ledger
            .balance(&Holder::Pool(MarketKey("s1".to_owned()))),
        500.0
    );
    assert_eq!(
        imported
            .db
            .ledger
            .balance(&Holder::Sect(SectId::from_u32(1).expect("s1"))),
        0.0
    );
    assert!(imported.db.ledger_gap().abs() < 1e-5);
}

#[test]
fn import_routes_pending_auction_refund_legacy_item_def_and_audits_ratings_and_map_lens() {
    // RC601-P2-14 (_pending_auction_refund) + RC601-P3-12 (item.def._tref) + RC601-P2-17 (duplicate map_lens)
    let bytes = minimal_godot_v3_save(
        json!({
            "people": {
                "p1": {
                    "id": "p1",
                    "name": "Consignor",
                    "alive": true,
                    "_pending_auction_refund": 50
                }
            },
            "items": {
                "i1": {
                    "id": "i1",
                    "_tref": 0,
                    "def": {"_tref": 0, "_np": true}
                }
            }
        }),
        &[(
            "frontend",
            json!({
                "observer_map_lens": "qi_density",
                "map_lens": "qi_density"
            }),
        )],
        &[(
            "_tech_pool",
            json!([{"tech_id": "legacy_a", "passives": []}]),
        )],
    )
    .expect("serialize save");
    let imported = import_godot_json_save(&bytes).expect("import extras and duplicate map_lens");
    let p1 = imported
        .db
        .people
        .get(PersonId::from_u32(1).expect("p1"))
        .expect("p1");
    assert_eq!(p1.extras.get("_pending_auction_refund"), Some(&json!(50)));
    let i1 = imported
        .db
        .items
        .get("i1".parse().expect("i1"))
        .expect("i1");
    assert_eq!(
        i1.extras
            .get("def")
            .and_then(|d| d.get("tech_id"))
            .and_then(Value::as_str),
        Some("legacy_a")
    );
    assert_eq!(imported.session.frontend.observer_map_lens, "qi_density");

    // Conflicting map_lens + observer_map_lens rejected.
    let conflict = minimal_godot_v3_save(
        json!({}),
        &[(
            "frontend",
            json!({
                "observer_map_lens": "qi_density",
                "map_lens": "sect_realms"
            }),
        )],
        &[],
    )
    .expect("serialize save");
    assert!(matches!(
        import_godot_json_save(&conflict),
        Err(SimError::SaveCorrupt { .. })
    ));

    // Unknown key in rating_pending.panels[0].result caught by unconsumed audit.
    let bad_rating = minimal_godot_v3_save(
        json!({}),
        &[(
            "rating_pending",
            json!({
                "game_seed": "42",
                "panels": [{
                    "id": "p1",
                    "result": {"base": 1.0, "rogue_key": 99}
                }]
            }),
        )],
        &[],
    )
    .expect("serialize save");
    let err = import_godot_json_save(&bad_rating).expect_err("rogue rating key");
    assert!(
        err.to_string()
            .contains("rating_pending.panels[0].result.rogue_key"),
        "{err}"
    );
}

#[test]
fn world_db_hardening_hook_dirty_map_ids_places_tile_epoch_switch_player_and_season_start_m() {
    // RC601-P2-19 (C-15): places_tile_epoch increments on insert, tile change, and rebuild_indices.
    let mut db = WorldDb::new();
    assert_eq!(db.places_tile_epoch(), 0);
    let l1 = PlaceId::from_u32(1).expect("l1");
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "First".to_owned(),
            tile: Some(json!([10, 20])),
            ..PlaceRecord::default()
        },
    );
    assert_eq!(db.places_tile_epoch(), 1);
    // Same tile -> epoch unchanged.
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Renamed".to_owned(),
            tile: Some(json!([10, 20])),
            ..PlaceRecord::default()
        },
    );
    assert_eq!(db.places_tile_epoch(), 1);
    // Changed tile -> epoch increments.
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Moved".to_owned(),
            tile: Some(json!([30, 40])),
            ..PlaceRecord::default()
        },
    );
    assert_eq!(db.places_tile_epoch(), 2);
    db.rebuild_indices();
    assert_eq!(db.places_tile_epoch(), 3);

    // RC601-P2-15: hook_dirty_people enforces MAX_TABLE_ID in mark/restore/deserialize.
    let bad_pid = PersonId::from_u32(MAX_TABLE_ID + 1).expect("over-cap pid");
    let ok_pid = PersonId::from_u32(1).expect("p1");
    db.mark_hook_dirty(bad_pid);
    db.mark_hook_dirty(ok_pid);
    assert_eq!(db.hook_dirty_snapshot(), vec![ok_pid]);
    db.restore_hook_dirty(vec![bad_pid, ok_pid]);
    assert_eq!(db.hook_dirty_snapshot(), vec![ok_pid]);

    let mut raw_db = serde_json::to_value(&db).expect("serialize db");
    raw_db["hook_dirty_people"] = json!({ format!("p{}", MAX_TABLE_ID + 1): null });
    assert!(serde_json::from_value::<WorldDb>(raw_db).is_err());

    // RC601-P2-16: verify_non_table_map_ids & WorldDb::deserialize catch id != key.
    let mut bad_maps = WorldDb::new();
    bad_maps.ratings.insert(
        "p1".to_owned(),
        RatingRecord {
            id: "p2".to_owned(),
            ..RatingRecord::default()
        },
    );
    assert!(bad_maps.verify_non_table_map_ids().is_err());
    let encoded_bad = rmp_serde::encode::to_vec(&bad_maps).expect("encode bad_maps");
    assert!(rmp_serde::from_slice::<WorldDb>(&encoded_bad).is_err());

    let mut bad_stand = WorldDb::new();
    bad_stand.standing.insert(
        "p1:s1".to_owned(),
        StandingRecord {
            id: "p2:s1".to_owned(),
            ..StandingRecord::default()
        },
    );
    assert!(bad_stand.verify_non_table_map_ids().is_err());

    // RC601-P3-14: try_switch_player rejects out-of-range id before clearing is_player.
    let mut db_sw = WorldDb::new();
    db_sw.upsert_person(
        ok_pid,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            is_player: true,
            ..PersonRecord::default()
        },
    );
    db_sw.ledger.set_player_id_raw(Some(ok_pid));
    assert!(db_sw.try_switch_player(Some(bad_pid)).is_err());
    assert!(db_sw.people.get(ok_pid).expect("p1").is_player);
    assert_eq!(db_sw.ledger.player_id(), Some(ok_pid));

    // RC601-P3-15: MoneyLedger::check_finite rejects negative season_start_m.
    let mut neg_m = MoneyLedger::new();
    neg_m.seed_books(
        -1.0,
        0.0,
        Default::default(),
        Default::default(),
        Default::default(),
    );
    assert!(neg_m.check_finite().is_err());
}

#[test]
fn verify_non_table_map_ids_rejects_mismatched_embedded_and_world_ids() {
    type DbSpoiler = fn(&mut WorldDb);
    let cases: [(&str, DbSpoiler); 6] = [
        ("markets.fields.id", |db| {
            let mut fields = OrdMap::new();
            fields.insert("id".to_owned(), json!("mk:other"));
            db.markets.insert(
                "mk:s1".to_owned(),
                MarketRecord {
                    id: "mk:s1".to_owned(),
                    fields,
                },
            );
        }),
        ("event_meta.fields.id", |db| {
            let mut fields = OrdMap::new();
            fields.insert("id".to_owned(), json!(123));
            db.event_store.meta.insert(
                "em1".to_owned(),
                EventMetaRecord {
                    id: "em1".to_owned(),
                    fields,
                },
            );
        }),
        ("quests.fields.id", |db| {
            let mut fields = OrdMap::new();
            fields.insert("id".to_owned(), json!("q_other"));
            db.quests.insert(
                "q1".to_owned(),
                QuestRecord {
                    id: "q1".to_owned(),
                    fields,
                },
            );
        }),
        ("quest_meta.fields.id", |db| {
            let mut fields = OrdMap::new();
            fields.insert("id".to_owned(), json!(true));
            db.quest_meta.insert(
                "qm1".to_owned(),
                QuestMetaRecord {
                    id: "qm1".to_owned(),
                    fields,
                },
            );
        }),
        ("world.w_clock.id", |db| {
            let mut m = OrdMap::new();
            m.insert("id".to_owned(), json!("w_meta"));
            db.world.w_clock = Some(m);
        }),
        ("world.extras.id", |db| {
            let mut m = OrdMap::new();
            m.insert("id".to_owned(), json!("wrong"));
            db.world.extras.insert("w_codex".to_owned(), m);
        }),
    ];
    for (label, spoil) in cases {
        let mut db = WorldDb::new();
        spoil(&mut db);
        let err = db.verify_non_table_map_ids().expect_err(label);
        assert!(
            matches!(err, SimError::SaveCorrupt { .. }),
            "{label}: {err}"
        );
        let encoded = rmp_serde::encode::to_vec(&db).expect("encode");
        assert!(
            rmp_serde::from_slice::<WorldDb>(&encoded).is_err(),
            "{label}"
        );
    }

    // `world.extras["pending_event"]` legitimately carries `ev.template_id` in `"id"`,
    // while non-string `"id"` still fails closed.
    let mut db_pe = WorldDb::new();
    let mut pe = OrdMap::new();
    pe.insert("id".to_owned(), json!("st_a7o_03_2"));
    db_pe.world.extras.insert("pending_event".to_owned(), pe);
    db_pe
        .verify_non_table_map_ids()
        .expect("pending_event template_id allowed");
    let mut pe_bad = OrdMap::new();
    pe_bad.insert("id".to_owned(), json!(42));
    db_pe
        .world
        .extras
        .insert("pending_event".to_owned(), pe_bad);
    assert!(db_pe.verify_non_table_map_ids().is_err());
}
