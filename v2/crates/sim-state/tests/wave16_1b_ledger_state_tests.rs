//! Wave 16 Sub-Lane `1B` ledger, import, and `WorldDb` regression tests.
//!
//! Covers `RC16-1B-P1-01..03`, `RC16-1B-P2-01..04`, `RC16-1B-P3-01`, `RC16-1B-P3-02`,
//! `RC16-1B-P3-04`, `RC16-1B-P3-05`, `IC-W16-M1-05`, and `IC-W16-M1-08`.

use serde_json::{Value, json};
use sim_core::{MAX_TABLE_ID, OrdMap, PersonId, PlaceId, SimError};
use sim_data::{MarketRecord, PersonRecord, PlaceRecord, RatingRecord};
use sim_state::{
    AutoPauseState, FeeLotKey, Holder, MarketKey, MoneyCause, MoneyLedger, WorldDb,
    import_godot_json_save,
};

const TWO_53: f64 = (1_i64 << 53) as f64;
const TWO_53_I64: i64 = 1_i64 << 53;

fn minimal_v3_save(tables: Value, session_overrides: &[(&str, Value)]) -> Result<Vec<u8>, String> {
    let mut root = json!({
        "version": 3,
        "seed": "77",
        "rng_state": "99",
        "rng_seed": "77",
        "year": 1200,
        "season": 0,
        "player_id": "",
        "db": {
            "next_id": {},
            "tables": tables
        }
    });
    if let Some(obj) = root.as_object_mut() {
        for (k, v) in session_overrides {
            obj.insert((*k).to_owned(), v.clone());
        }
    }
    serde_json::to_vec(&root).map_err(|e| format!("serialize v3 save: {e}"))
}

#[test]
fn rc16_1b_p1_01_try_settle_batch_mid_error_preserves_formula_h_and_callbacks() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let bad_pid = PersonId::from_u32(MAX_TABLE_ID + 1).expect("over cap");
    let pool = MarketKey("s1".to_owned());

    // Case 1: 2-NPC batch with valid p1 followed by pid > MAX_TABLE_ID.
    let mut l1 = MoneyLedger::new();
    l1.seed_balance(&Holder::Npc(p1), 100.0);
    l1.seed_balance(&Holder::Pool(pool.clone()), 50.0);
    l1.begin_season(&[p1], &[]);
    let mut callbacks1 = Vec::new();
    let err1 = l1
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            2,
            |i| match i {
                0 => (p1, 0, 20.0, 0.0, 0.5, 10.0),
                _ => (bad_pid, 0, 5.0, 0.0, 0.0, 0.0),
            },
            |i, paid, burned| callbacks1.push((i, paid, burned)),
        )
        .expect_err("over-cap pid must fail");
    assert!(matches!(err1, SimError::Invariant { .. }));
    assert!(l1.ledger_gap(&[p1], &[]).abs() < 1e-5);
    assert_eq!(l1.balance(&Holder::Npc(p1)), 100.0);
    assert!(callbacks1.is_empty());

    // Case 2: 2-NPC batch with valid p1 followed by p2 with NaN purse.
    let mut l2 = MoneyLedger::new();
    l2.seed_balance(&Holder::Npc(p1), 100.0);
    l2.seed_balance(&Holder::Npc(p2), f64::NAN);
    l2.seed_balance(&Holder::Pool(pool.clone()), 50.0);
    l2.begin_season(&[p1], &[]);
    let err2 = l2
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            2,
            |i| match i {
                0 => (p1, 0, 20.0, 0.0, 0.5, 10.0),
                _ => (p2, 0, 5.0, 0.0, 0.0, 0.0),
            },
            |_, _, _| {},
        )
        .expect_err("NaN npc purse must fail");
    assert!(matches!(err2, SimError::Invariant { .. }));
    assert!(l2.ledger_gap(&[p1], &[]).abs() < 1e-5);
    assert_eq!(l2.balance(&Holder::Npc(p1)), 100.0);

    // Case 3: can_burn fails after staged paid > 0.0 for NPC 0; entire batch rolls back with zero
    // mutation, zero on_settled callbacks, and exact Formula H conservation.
    let mut l3 = MoneyLedger::new();
    l3.seed_balance(&Holder::Npc(p1), 100.0);
    l3.seed_balance(&Holder::Pool(pool.clone()), 50.0);
    let mut burned_book = OrdMap::new();
    burned_book.insert("stones".to_owned(), TWO_53);
    let mut minted_book = OrdMap::new();
    minted_book.insert("mine".to_owned(), TWO_53);
    l3.seed_books(150.0, 0.0, minted_book, burned_book, OrdMap::new());
    assert!(l3.ledger_gap(&[p1], &[]).abs() < 1e-5);
    let mut callbacks3 = Vec::new();
    let err3 = l3
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            1,
            |_| (p1, 0, 20.0, 0.0, 0.5, 1.0),
            |i, paid, burned| callbacks3.push((i, paid, burned)),
        )
        .expect_err("burned counter precision absorption must fail");
    assert!(matches!(err3, SimError::Invariant { .. }));
    assert_eq!(l3.balance(&Holder::Npc(p1)), 100.0);
    assert_eq!(l3.balance(&Holder::Pool(pool)), 50.0);
    assert!(l3.ledger_gap(&[p1], &[]).abs() < 1e-5);
    assert!(callbacks3.is_empty());
}

#[test]
fn rc16_1b_p1_02_non_player_credit_and_book_counters_reject_2_53_absorption() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let pool = MarketKey("s1".to_owned());
    let cause = MoneyCause::Moved("xfer".to_owned());

    // (1) transfer(Npc(p1), Npc(p2=2^53), 1.0) returns Err and preserves p1 + Formula H.
    let mut l1 = MoneyLedger::new();
    l1.seed_balance(&Holder::Npc(p1), 10.0);
    l1.seed_balance(&Holder::Npc(p2), TWO_53);
    l1.begin_season(&[p1, p2], &[]);
    assert!(matches!(
        l1.transfer(&Holder::Npc(p1), &Holder::Npc(p2), 1.0, &cause),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l1.balance(&Holder::Npc(p1)), 10.0);
    assert_eq!(l1.balance(&Holder::Npc(p2)), TWO_53);
    assert_eq!(l1.ledger_gap(&[p1, p2], &[]), 0.0);

    // (2) release_fee into Npc(p1=2^53) returns Err and keeps escrow intact + Formula H.
    let mut l2 = MoneyLedger::new();
    l2.seed_balance(&Holder::Npc(p1), TWO_53);
    let lot = FeeLotKey("c1:lot_1".to_owned());
    l2.seed_escrow_hold(lot.clone(), &Holder::Npc(p1), 1)
        .expect("seed escrow");
    l2.begin_season(&[p1], &[]);
    assert!(matches!(
        l2.release_fee(&lot),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l2.total_held_fees(), 1.0);
    assert_eq!(l2.balance(&Holder::Npc(p1)), TWO_53);
    assert_eq!(l2.ledger_gap(&[p1], &[]), 0.0);

    // (3) mint / burn when minted / burned == 2^53 with delta = 1.0 returns Err + Formula H.
    let mut l3 = MoneyLedger::new();
    l3.seed_balance(&Holder::Npc(p1), 50.0);
    let mut minted = OrdMap::new();
    minted.insert("mine".to_owned(), TWO_53);
    let mut burned = OrdMap::new();
    burned.insert("stones".to_owned(), TWO_53);
    l3.seed_books(50.0, 0.0, minted, burned, OrdMap::new());
    assert!(matches!(
        l3.mint(&Holder::Npc(p1), 1.0, &MoneyCause::Mine),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        l3.burn(&Holder::Npc(p1), 1.0, &MoneyCause::Stones),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l3.balance(&Holder::Npc(p1)), 50.0);
    assert_eq!(l3.ledger_gap(&[p1], &[]), 0.0);

    // (4) try_settle_npc_baskets_and_stones_batch crediting pool == 2^53 with 1.0 returns Err.
    let mut l4 = MoneyLedger::new();
    l4.seed_balance(&Holder::Npc(p1), 10.0);
    l4.seed_balance(&Holder::Pool(pool.clone()), TWO_53);
    l4.begin_season(&[p1], &[]);
    assert!(matches!(
        l4.try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            1,
            |_| (p1, 0, 1.0, 0.0, 0.0, 0.0),
            |_, _, _| {},
        ),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l4.balance(&Holder::Npc(p1)), 10.0);
    assert_eq!(l4.balance(&Holder::Pool(pool)), TWO_53);
    assert_eq!(l4.ledger_gap(&[p1], &[]), 0.0);

    // (5) pay_out_npcs / collect_in_npcs / burn_many_npcs fail atomically at 2^53.
    assert!(
        l1.pay_out_npcs(&Holder::Npc(p1), &[(p2, 1.0)], &cause)
            .is_err()
    );
    assert!(
        l1.collect_in_npcs(&Holder::Npc(p2), &[(p1, 1.0)], &cause)
            .is_err()
    );
    assert!(
        l3.burn_many_npcs(&[(p1, 1.0)], &MoneyCause::Stones)
            .is_err()
    );
    assert_eq!(l1.ledger_gap(&[p1, p2], &[]), 0.0);
    assert_eq!(l3.ledger_gap(&[p1], &[]), 0.0);
}

#[test]
fn rc16_1b_p1_03_try_migrate_player_rejects_2_53_minus_2_plus_3_rounding() {
    let p1 = PersonId::from_u32(1).expect("p1");

    // (a) Outgoing Some(p1) -> None: player_balance = 2^53 - 2, escrow = 3, player_net = 1.
    let mut l_out = MoneyLedger::new();
    l_out.set_player_id_raw(Some(p1));
    l_out.seed_balance(&Holder::Player, TWO_53 - 2.0);
    l_out
        .seed_escrow_hold(FeeLotKey("c1:a".to_owned()), &Holder::Player, 3)
        .expect("seed player hold");
    l_out.seed_books(1.0, 1.0, OrdMap::new(), OrdMap::new(), OrdMap::new());
    assert_eq!(l_out.ledger_gap(&[p1], &[]), 0.0);
    assert!(matches!(
        l_out.try_migrate_player(Some(p1), None),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_out.player_id(), Some(p1));
    assert_eq!(l_out.balance(&Holder::Player), TWO_53 - 2.0);
    assert_eq!(l_out.ledger_gap(&[p1], &[]), 0.0);

    // (b) Incoming None -> Some(p1): npc[p1] = 2^53 - 2, escrow["p1"] = 3.
    let mut l_in = MoneyLedger::new();
    l_in.seed_balance(&Holder::Npc(p1), TWO_53 - 2.0);
    l_in.seed_escrow_hold(FeeLotKey("c1:b".to_owned()), &Holder::Npc(p1), 3)
        .expect("seed npc hold");
    l_in.begin_season(&[p1], &[]);
    assert!(matches!(
        l_in.try_migrate_player(None, Some(p1)),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_in.player_id(), None);
    assert_eq!(l_in.balance(&Holder::Npc(p1)), TWO_53 - 2.0);
    assert_eq!(l_in.ledger_gap(&[p1], &[]), 0.0);

    // (c) Multi-hold payer summing (2^53 - 2) + 3 rejects in sum_escrow_for_payer.
    let mut l_multi = MoneyLedger::new();
    l_multi.seed_balance(&Holder::Npc(p1), 0.0);
    let mut raw = serde_json::to_value(&l_multi).expect("to_value");
    raw["escrow_held"] = json!({
        "c1:h1": { "payer": "p1", "whole_stones": TWO_53_I64 - 2 },
        "c1:h2": { "payer": "p1", "whole_stones": 3 }
    });
    let mut l_multi: MoneyLedger = serde_json::from_value(raw).expect("from_value");
    assert!(matches!(
        l_multi.try_migrate_player(None, Some(p1)),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_multi.player_id(), None);
}

#[test]
fn rc16_1b_p2_01_check_escrow_invariant_exact_i128_and_whole_cumulatives() {
    // Sum of holds exceeding 2^53 (2^53 - 1 + 3 = 2^53 + 2) rejected via exact i128 sum.
    let mut raw = serde_json::to_value(MoneyLedger::new()).expect("to_value");
    raw["escrow_held"] = json!({
        "c1:h1": { "payer": "p1", "whole_stones": TWO_53_I64 - 1 },
        "c1:h2": { "payer": "p1", "whole_stones": 3 }
    });
    raw["escrow_deposited"] = json!(TWO_53);
    raw["escrow_released"] = json!(0.0);
    let l_over: MoneyLedger = serde_json::from_value(raw).expect("from_value");
    assert!(l_over.check_escrow_invariant().is_err());

    // Fractional escrow_deposited / escrow_released rejected even when diff == held.
    let mut raw_frac = serde_json::to_value(MoneyLedger::new()).expect("to_value");
    raw_frac["escrow_held"] = json!({
        "c1:h1": { "payer": "p1", "whole_stones": 10 }
    });
    raw_frac["escrow_deposited"] = json!(10.5);
    raw_frac["escrow_released"] = json!(0.5);
    let l_frac: MoneyLedger = serde_json::from_value(raw_frac).expect("from_value");
    assert!(l_frac.check_escrow_invariant().is_err());
}

#[test]
fn rc16_1b_p2_02_negative_stray_and_try_set_player_id_raw() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");

    // Negative stray npc_balances[p1] rejected atomically by try_set_player_id_raw.
    let mut l = MoneyLedger::new();
    l.seed_balance(&Holder::Npc(p1), -5.0);
    assert!(l.try_set_player_id_raw(Some(p1)).is_err());
    assert_eq!(l.player_id(), None);
    assert_eq!(l.balance(&Holder::Npc(p1)), -5.0);

    // Overflow during alias absorption rejected by try_set_player_id_raw.
    let mut l_ov = MoneyLedger::new();
    l_ov.seed_balance(&Holder::Player, TWO_53);
    l_ov.seed_balance(&Holder::Npc(p1), 1.0);
    assert!(l_ov.try_set_player_id_raw(Some(p1)).is_err());
    assert_eq!(l_ov.player_id(), None);

    // Negative stray npc_balances[player_id] rejected by try_migrate_player.
    let mut raw = serde_json::to_value(MoneyLedger::new()).expect("to_value");
    raw["player_id"] = json!("p1");
    raw["npc_balances"] = json!([0.0, -2.0]);
    let mut l_stray: MoneyLedger = serde_json::from_value(raw).expect("from_value");
    assert!(l_stray.try_migrate_player(Some(p1), Some(p2)).is_err());

    // Negative base_old_npc rejected when player_id is None and from = Some(p1).
    let mut l_old = MoneyLedger::new();
    l_old.seed_balance(&Holder::Npc(p1), -3.0);
    assert!(l_old.try_migrate_player(Some(p1), Some(p2)).is_err());
}

#[test]
fn rc16_1b_p2_03_dead_non_player_auction_escrow_rejected_on_import_and_audit() {
    // Dead non-player consignor with reserved_listing_fee > 0 rejected on import.
    let raw_dead = minimal_v3_save(
        json!({
            "people": {
                "p1": { "id": "p1", "alive": false, "linh_thach": 0 }
            },
            "auctions": {
                "c1": {
                    "id": "c1",
                    "status": "open",
                    "lots": [{
                        "lot_id": "lot_1",
                        "status": "pending",
                        "consignor_id": "p1",
                        "reserved_listing_fee": 25
                    }]
                }
            }
        }),
        &[],
    )
    .expect("minimal_v3_save");
    assert!(matches!(
        import_godot_json_save(&raw_dead),
        Err(SimError::SaveCorrupt { .. })
    ));

    // WorldDb::audit_ledger_parity rejects active escrow hold owned by a dead non-player.
    let mut db = WorldDb::new();
    let p1 = PersonId::from_u32(1).expect("p1");
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            alive: false,
            ..PersonRecord::default()
        },
    );
    db.ledger
        .seed_escrow_hold(FeeLotKey("c1:lot_1".to_owned()), &Holder::Npc(p1), 10)
        .expect("seed hold");
    assert!(db.audit_ledger_parity().is_err());
}

#[test]
fn rc16_1b_p2_04_negative_dust_tolerance_aligned_between_import_audit_and_migrate() {
    // Import normalizes -5e-7 dust to 0.0 for both player and living NPC; rejects -2e-6.
    let raw_dust = minimal_v3_save(
        json!({
            "people": {
                "p1": { "id": "p1", "alive": true, "is_player": true, "linh_thach": -5e-7 },
                "p2": { "id": "p2", "alive": true, "linh_thach": -5e-7 }
            }
        }),
        &[("player_id", json!("p1"))],
    )
    .expect("minimal_v3_save");
    let imp = import_godot_json_save(&raw_dust).expect("import dust ok");
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    assert_eq!(imp.db.ledger.balance(&Holder::Player), 0.0);
    assert_eq!(imp.db.ledger.balance(&Holder::Npc(p2)), 0.0);
    imp.db.audit().expect("imported dust db audits cleanly");

    let raw_too_neg = minimal_v3_save(
        json!({
            "people": {
                "p1": { "id": "p1", "alive": true, "linh_thach": -2e-6 }
            }
        }),
        &[],
    )
    .expect("minimal_v3_save");
    assert!(matches!(
        import_godot_json_save(&raw_too_neg),
        Err(SimError::SaveCorrupt { .. })
    ));

    // Audited WorldDb with -5e-7 seeded in npc_balances[p2] succeeds on try_switch_player.
    let mut db = WorldDb::new();
    for id in [p1, p2] {
        db.upsert_person(
            id,
            PersonRecord {
                id: id.to_string(),
                alive: true,
                is_player: id == p1,
                ..PersonRecord::default()
            },
        );
    }
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 100.0);
    db.ledger.seed_balance(&Holder::Npc(p2), -5e-7);
    db.ledger.begin_season(&[p1, p2], &[]);
    db.audit().expect("dust npc passes audit");
    db.try_switch_player(Some(p2))
        .expect("dust npc switches cleanly to player");
    assert_eq!(db.ledger.balance(&Holder::Player), 0.0);
    db.audit().expect("post-switch audit passes");
    assert!(db.ledger_gap().abs() < 1e-5);

    // Balance below -1e-6 still rejected by try_switch_player.
    let mut db_bad = WorldDb::new();
    db_bad.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    );
    db_bad.ledger.seed_balance(&Holder::Npc(p2), -2e-6);
    assert!(db_bad.try_switch_player(Some(p2)).is_err());
}

#[test]
fn rc16_1b_p3_01_p3_02_p3_04_p3_05_and_ic_w16_m1_05_state_invariants() {
    // IC-W16-M1-05: AutoPauseState::default matches observer_mode.json presets.story.
    let ap = AutoPauseState::default();
    assert_eq!(ap.preset, "story");
    assert!(!ap.world_catastrophe_or_cycle);

    // RC16-1B-P3-01: verify_non_table_map_ids rejects empty map keys even when rec.id == "".
    let mut db_empty = WorldDb::new();
    db_empty
        .ratings
        .insert(String::new(), RatingRecord::default());
    assert!(db_empty.verify_non_table_map_ids().is_err());

    let mut db_extra = WorldDb::new();
    db_extra.world.extras.insert(String::new(), OrdMap::new());
    assert!(db_extra.verify_non_table_map_ids().is_err());

    // RC16-1B-P3-04: verify_non_table_map_ids rejects "mk:" market key.
    let mut db_mk = WorldDb::new();
    db_mk.markets.insert(
        "mk:".to_owned(),
        MarketRecord {
            id: "mk:".to_owned(),
            fields: OrdMap::new(),
        },
    );
    assert!(db_mk.verify_non_table_map_ids().is_err());

    // RC16-1B-P3-04: upsert_place with id > MAX_TABLE_ID does not bump places_tile_epoch.
    let mut db_pl = WorldDb::new();
    let epoch_before = db_pl.places_tile_epoch();
    let big_place = PlaceId::from_u32(MAX_TABLE_ID + 1).expect("over cap place");
    db_pl.upsert_place(big_place, PlaceRecord::default());
    assert_eq!(db_pl.places_tile_epoch(), epoch_before);
    assert!(db_pl.places.get(big_place).is_none());

    // RC16-1B-P3-04: try_seed_balance rejects over-cap IDs, NaN, and negative amounts.
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let big_pid = PersonId::from_u32(MAX_TABLE_ID + 1).expect("over cap person");
    let mut l_seed = MoneyLedger::new();
    assert!(
        l_seed
            .try_seed_balance(&Holder::Npc(big_pid), 10.0)
            .is_err()
    );
    assert!(l_seed.try_seed_balance(&Holder::Npc(p1), f64::NAN).is_err());
    assert!(l_seed.try_seed_balance(&Holder::Npc(p1), -1.0).is_err());
    l_seed
        .try_seed_balance(&Holder::Npc(p1), 25.0)
        .expect("valid seed");

    // RC16-1B-P3-02: empty cause key rejected on mint/burn/burn_many_npcs, skipped on moved,
    // and empty book map keys rejected in check_finite.
    let empty_cause = MoneyCause::Custom(String::new());
    let empty_moved = MoneyCause::Moved(String::new());
    assert!(l_seed.mint(&Holder::Npc(p1), 5.0, &empty_cause).is_err());
    assert!(l_seed.burn(&Holder::Npc(p1), 5.0, &empty_cause).is_err());
    assert!(l_seed.burn_many_npcs(&[(p1, 5.0)], &empty_cause).is_err());
    l_seed
        .transfer(&Holder::Npc(p1), &Holder::Npc(p2), 5.0, &empty_moved)
        .expect("empty moved cause skips moved map");
    l_seed
        .check_finite()
        .expect("no empty key inserted into moved");

    for field in ["minted", "burned", "moved", "stipends_by_sect"] {
        let mut raw = serde_json::to_value(MoneyLedger::new()).expect("to_value");
        raw[field] = json!({ "": 1.0 });
        let bad: MoneyLedger = serde_json::from_value(raw).expect("from_value");
        assert!(bad.check_finite().is_err(), "empty key in {field}");
    }

    // RC16-1B-P3-05: ghost PersonId in hook_dirty_people rejected by audit() and Deserialize.
    let mut db_dirty = WorldDb::new();
    db_dirty.mark_hook_dirty(p1);
    assert!(db_dirty.audit().is_err());
    let encoded_dirty = rmp_serde::encode::to_vec(&db_dirty).expect("encode dirty db");
    assert!(rmp_serde::from_slice::<WorldDb>(&encoded_dirty).is_err());
}
