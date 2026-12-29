//! Wave 15 Sub-Lane `1B` regression tests for `sim-state` (`RC1B-P1-02`, `RC1B-P1-03`,
//! `RC1B-P1-04`, `RC1B-P2-02`, `RC1B-P2-03`, `RC1B-P2-04`, `RC1B-P2-05`, `RC1B-P3-01`,
//! `RC1B-P3-02`, `RC1B-P3-03`, `IC-W15-M2-02`, `IC-W15-M3-03`).

use serde_json::{Value, json};
use sim_core::{ItemId, MAX_TABLE_ID, OrdMap, PersonId, SimError};
use sim_state::{FeeLotKey, Holder, MarketKey, MoneyCause, MoneyLedger, import_godot_json_save};

const TWO_52: f64 = (1_i64 << 52) as f64;
const TWO_53: f64 = (1_i64 << 53) as f64;
const TWO_54: f64 = (1_i64 << 54) as f64;

fn minimal_v3(
    tables: Value,
    extra_root: &[(&str, Value)],
    extra_db: &[(&str, Value)],
) -> serde_json::Result<Vec<u8>> {
    let mut db = json!({ "tables": tables, "next_id": {} });
    if let Some(m) = db.as_object_mut() {
        for (k, v) in extra_db {
            m.insert((*k).to_owned(), v.clone());
        }
    }
    let mut root = json!({
        "version": 3,
        "seed": "42",
        "rng_state": "42",
        "rng_seed": "42",
        "year": 200,
        "season": 2,
        "player_id": "",
        "db": db
    });
    if let Some(m) = root.as_object_mut() {
        for (k, v) in extra_root {
            m.insert((*k).to_owned(), v.clone());
        }
    }
    serde_json::to_vec(&root)
}

#[test]
fn rc1b_p1_02_migrate_player_and_fractional_settle_enforce_2_53_exactness() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let pool = MarketKey("s1".to_owned());
    let cause = MoneyCause::Moved("possess_rounding".to_owned());

    // Repro A: player at 2^53 + 100 escrow + NPC at 1.0 -> burn 2^53 (player_net = -2^53)
    // -> try_migrate_player(p1 -> p2) must fail closed without altering state or Formula H gap.
    let mut l_a = MoneyLedger::new();
    l_a.set_player_id_raw(Some(p1));
    l_a.seed_balance(&Holder::Player, TWO_53);
    l_a.seed_escrow_hold(FeeLotKey("c1:esc".to_owned()), &Holder::Player, 100)
        .expect("seed escrow");
    l_a.seed_balance(&Holder::Npc(p2), 1.0);
    l_a.begin_season(&[p1, p2], &[]);
    l_a.burn(&Holder::Player, TWO_53, &MoneyCause::Stones)
        .expect("burn 2^53");
    assert_eq!(l_a.player_net(), -TWO_53);
    assert!(l_a.ledger_gap(&[p1, p2], &[]).abs() < 1e-9);
    assert!(matches!(
        l_a.try_migrate_player(Some(p1), Some(p2)),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_a.player_id(), Some(p1));
    assert_eq!(l_a.player_net(), -TWO_53);
    assert_eq!(l_a.person_balance(p2), 1.0);
    assert_eq!(l_a.ledger_gap(&[p1, p2], &[]), 0.0);

    // Repro B1: player_net = -2^52 and incoming NPC p2 has 10.25 (ULP 0.5 would drop 0.25).
    let mut l_b1 = MoneyLedger::new();
    l_b1.set_player_id_raw(Some(p1));
    l_b1.seed_balance(&Holder::Player, TWO_52);
    l_b1.seed_balance(&Holder::Npc(p2), 10.25);
    l_b1.seed_balance(&Holder::Pool(pool.clone()), 100.0);
    l_b1.begin_season(&[p1, p2], &[]);
    l_b1.burn(&Holder::Player, TWO_52, &MoneyCause::Stones)
        .expect("burn 2^52");
    assert!(matches!(
        l_b1.try_migrate_player(Some(p1), Some(p2)),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_b1.player_id(), Some(p1));
    assert_eq!(l_b1.person_balance(p2), 10.25);
    assert_eq!(l_b1.ledger_gap(&[p1, p2], &[]), 0.0);

    // Repro B2: settle_player_fractional_remainder at player_net = 2^52 with 0.25 frac
    // must fail closed for both pool and burn routes.
    for target in [Some(&pool), None] {
        let mut l_b2 = MoneyLedger::new();
        l_b2.set_player_id_raw(Some(p1));
        l_b2.seed_balance(&Holder::Player, 10.25);
        l_b2.seed_balance(&Holder::Pool(pool.clone()), 100.0);
        let mut minted = OrdMap::new();
        minted.insert("mine".to_owned(), TWO_52);
        l_b2.seed_books(100.0, TWO_52, minted, OrdMap::new(), OrdMap::new());
        assert_eq!(l_b2.ledger_gap(&[p1], &[]), 0.0);
        assert!(matches!(
            l_b2.settle_player_fractional_remainder(target, &cause),
            Err(SimError::Invariant { .. })
        ));
        assert_eq!(l_b2.balance(&Holder::Player), 10.25);
        assert_eq!(l_b2.player_net(), TWO_52);
        assert_eq!(l_b2.ledger_gap(&[p1], &[]), 0.0);
    }

    // Repro B3: settle_player_fractional_remainder into pool at 2^53 fails closed.
    let mut l_b3 = MoneyLedger::new();
    l_b3.set_player_id_raw(Some(p1));
    l_b3.seed_balance(&Holder::Player, 10.25);
    l_b3.seed_balance(&Holder::Pool(pool.clone()), TWO_53);
    l_b3.begin_season(&[p1], &[]);
    assert!(matches!(
        l_b3.settle_player_fractional_remainder(Some(&pool), &cause),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_b3.balance(&Holder::Player), 10.25);
    assert_eq!(l_b3.ledger_gap(&[p1], &[]), 0.0);

    // Repro C: possessing NPC holding 2^53 + 100.0 fails closed without locking up player ops.
    let mut l_c = MoneyLedger::new();
    l_c.set_player_id_raw(Some(p1));
    l_c.seed_balance(&Holder::Player, 50.0);
    l_c.seed_balance(&Holder::Npc(p2), TWO_53 + 100.0);
    l_c.begin_season(&[p1, p2], &[]);
    assert!(matches!(
        l_c.try_migrate_player(Some(p1), Some(p2)),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_c.player_id(), Some(p1));
    assert_eq!(l_c.balance(&Holder::Player), 50.0);
    assert_eq!(l_c.ledger_gap(&[p1, p2], &[]), 0.0);
}

#[test]
fn rc1b_p1_03_checked_bounded_f64_add_handles_2_25_fractional_and_rejects_2_53_absorption() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let p3 = PersonId::from_u32(3).expect("p3");
    let pool = MarketKey("s1".to_owned());
    let cause = MoneyCause::Moved("xfer".to_owned());

    // Repro A: player_net = 33_554_431.0 (2^25 - 1) -> migrate to NPC with 1.3 -> settle frac
    // -> subsequent +1.0 player transfer MUST succeed with |ledger_gap()| < 1e-7.
    let mut l = MoneyLedger::new();
    l.set_player_id_raw(Some(p1));
    l.seed_balance(&Holder::Player, 0.0);
    l.seed_balance(&Holder::Npc(p2), 1.3);
    l.seed_balance(&Holder::Npc(p3), 10.0);
    l.seed_balance(&Holder::Pool(pool.clone()), 100.0);
    let start_m = l.total_m(&[p1, p2, p3], &[]);
    let mut minted = OrdMap::new();
    minted.insert("mine".to_owned(), 33_554_431.0);
    l.seed_books(start_m, 33_554_431.0, minted, OrdMap::new(), OrdMap::new());
    assert!(l.ledger_gap(&[p1, p2, p3], &[]).abs() < 1e-9);

    l.try_migrate_player(Some(p1), Some(p2))
        .expect("migrate at 2^25 - 1 + 1.3");
    let frac = l
        .settle_player_fractional_remainder(
            Some(&pool),
            &MoneyCause::Moved("possess_rounding".to_owned()),
        )
        .expect("settle fractional remainder at 2^25");
    assert!((frac - 0.3).abs() < 1e-9);
    assert_eq!(l.balance(&Holder::Player), 1.0);

    let moved = l
        .transfer(&Holder::Npc(p3), &Holder::Player, 1.0, &cause)
        .expect("subsequent +1.0 player transfer must succeed");
    assert_eq!(moved, 1.0);
    assert_eq!(l.balance(&Holder::Player), 2.0);
    assert!(
        l.ledger_gap(&[p1, p2, p3], &[]).abs() < 1e-7,
        "gap={}",
        l.ledger_gap(&[p1, p2, p3], &[])
    );

    // Repro B: total absorption at 2^53 + 1e-10 (or 2^53 - 1 + 1e-9) must fail closed.
    let mut l_abs = MoneyLedger::new();
    l_abs.set_player_id_raw(Some(p1));
    l_abs.seed_balance(&Holder::Player, 1.0 + 1e-10);
    let mut minted_abs = OrdMap::new();
    minted_abs.insert("mine".to_owned(), TWO_53);
    l_abs.seed_books(0.0, TWO_53, minted_abs, OrdMap::new(), OrdMap::new());
    assert!(matches!(
        l_abs.settle_player_fractional_remainder(None, &MoneyCause::Stones),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_abs.player_net(), TWO_53);

    let mut l_abs2 = MoneyLedger::new();
    l_abs2.set_player_id_raw(Some(p1));
    l_abs2.seed_balance(&Holder::Npc(p2), 1e-9);
    let mut minted2 = OrdMap::new();
    minted2.insert("mine".to_owned(), TWO_53 - 1.0);
    l_abs2.seed_books(1e-9, TWO_53 - 1.0, minted2, OrdMap::new(), OrdMap::new());
    assert!(matches!(
        l_abs2.try_migrate_player(Some(p1), Some(p2)),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l_abs2.player_id(), Some(p1));
}

#[test]
fn rc1b_p1_04_non_player_debits_above_2_53_fail_closed_across_all_paths() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let p3 = PersonId::from_u32(3).expect("p3");
    let pool = MarketKey("s1".to_owned());
    let cause = MoneyCause::Moved("dup".to_owned());

    let mk = || {
        let mut l = MoneyLedger::new();
        l.set_player_id_raw(Some(p2));
        l.seed_balance(&Holder::Npc(p1), TWO_54);
        l.seed_balance(&Holder::Player, 0.0);
        l.seed_balance(&Holder::Npc(p3), 0.0);
        l.seed_balance(&Holder::Pool(pool.clone()), 0.0);
        l.begin_season(&[p1, p2, p3], &[]);
        l
    };

    let mut l = mk();
    assert!(matches!(
        l.transfer(&Holder::Npc(p1), &Holder::Player, 1.0, &cause),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l.balance(&Holder::Player), 0.0);
    assert_eq!(l.person_balance(p1), TWO_54);
    assert_eq!(l.ledger_gap(&[p1, p2, p3], &[]), 0.0);

    assert!(matches!(
        l.transfer(&Holder::Npc(p1), &Holder::Npc(p3), 1.0, &cause),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l.person_balance(p3), 0.0);
    assert_eq!(l.ledger_gap(&[p1, p2, p3], &[]), 0.0);

    assert!(matches!(
        l.burn(&Holder::Npc(p1), 1.0, &MoneyCause::Stones),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l.ledger_gap(&[p1, p2, p3], &[]), 0.0);

    assert!(matches!(
        l.hold_fee(FeeLotKey("c1:lot_1".to_owned()), &Holder::Npc(p1), 1),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l.total_held_fees(), 0.0);
    assert_eq!(l.ledger_gap(&[p1, p2, p3], &[]), 0.0);

    assert!(matches!(
        l.pay_out_npcs(&Holder::Npc(p1), &[(p2, 1.0)], &cause),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l.balance(&Holder::Player), 0.0);
    assert_eq!(l.ledger_gap(&[p1, p2, p3], &[]), 0.0);

    assert!(matches!(
        l.collect_in_npcs(&Holder::Player, &[(p1, 1.0)], &cause),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l.balance(&Holder::Player), 0.0);
    assert_eq!(l.ledger_gap(&[p1, p2, p3], &[]), 0.0);

    assert!(matches!(
        l.burn_many_npcs(&[(p1, 1.0)], &MoneyCause::Stones),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l.ledger_gap(&[p1, p2, p3], &[]), 0.0);

    // Strict settle batch fails closed on 2^54 - 1.0 basket or stone burn with zero mutation.
    assert!(matches!(
        l.try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            1,
            |_| (p1, 0, 1.0, 0.0, 0.0, 0.0),
            |_, _, _| {},
        ),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l.balance(&Holder::Pool(pool.clone())), 0.0);
    assert_eq!(l.ledger_gap(&[p1, p2, p3], &[]), 0.0);

    assert!(matches!(
        l.try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            1,
            |_| (p1, 0, 0.0, 0.0, 0.5, 1.0),
            |_, _, _| {},
        ),
        Err(SimError::Invariant { .. })
    ));
    assert_eq!(l.balance(&Holder::Pool(pool)), 0.0);
    assert_eq!(l.ledger_gap(&[p1, p2, p3], &[]), 0.0);
}

#[test]
fn rc1b_p2_03_check_finite_strict_player_and_escrow_bounds_and_empty_fee_lot_key() {
    let p1 = PersonId::from_u32(1).expect("p1");

    // Negative dust on player_balance is rejected strictly.
    let mut l_neg = MoneyLedger::new();
    l_neg.set_player_id_raw(Some(p1));
    l_neg.seed_balance(&Holder::Player, -5e-7);
    assert!(l_neg.check_finite().is_err());

    // player_balance > 2^53 and |player_net| > 2^53 rejected in check_finite.
    let mut l_bal = MoneyLedger::new();
    l_bal.set_player_id_raw(Some(p1));
    l_bal.seed_balance(&Holder::Player, TWO_53 + 2.0);
    assert!(l_bal.check_finite().is_err());

    for bad_net in [TWO_53 + 2.0, -(TWO_53 + 2.0)] {
        let mut l_net = MoneyLedger::new();
        l_net.seed_books(0.0, bad_net, OrdMap::new(), OrdMap::new(), OrdMap::new());
        assert!(l_net.check_finite().is_err());
    }

    // Negative escrow_deposited / escrow_released rejected directly by check_finite.
    for field in ["escrow_deposited", "escrow_released"] {
        let mut val = serde_json::to_value(MoneyLedger::new()).expect("to_value");
        val[field] = json!(-1.0);
        let bad: MoneyLedger = serde_json::from_value(val).expect("from_value");
        assert!(bad.check_finite().is_err(), "{field}");
    }

    // Empty FeeLotKey("") rejected by hold_fee, seed_escrow_hold, and check_escrow_invariant.
    let mut l_lot = MoneyLedger::new();
    l_lot.seed_balance(&Holder::Npc(p1), 50.0);
    assert!(
        l_lot
            .hold_fee(FeeLotKey(String::new()), &Holder::Npc(p1), 5)
            .is_err()
    );
    assert!(
        l_lot
            .seed_escrow_hold(FeeLotKey(String::new()), &Holder::Npc(p1), 5)
            .is_err()
    );
    let mut val = serde_json::to_value(MoneyLedger::new()).expect("to_value");
    val["escrow_held"] = json!({ "": { "payer": "p1", "whole_stones": 5 } });
    val["escrow_deposited"] = json!(5.0);
    let bad_lot: MoneyLedger = serde_json::from_value(val).expect("from_value");
    assert!(bad_lot.check_escrow_invariant().is_err());
}

#[test]
fn rc1b_p2_05_try_settle_npc_baskets_and_stones_batch_fails_closed() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let pool = MarketKey("s1".to_owned());

    // Non-finite NPC purse fails closed.
    let mut l_nan = MoneyLedger::new();
    l_nan.seed_balance(&Holder::Npc(p1), f64::NAN);
    assert!(
        l_nan
            .try_settle_npc_baskets_and_stones_batch(
                std::slice::from_ref(&pool),
                1,
                |_| (p1, 0, 5.0, 0.0, 0.0, 0.0),
                |_, _, _| {},
            )
            .is_err()
    );

    // Non-finite player purse fails closed.
    let mut l_pnan = MoneyLedger::new();
    l_pnan.set_player_id_raw(Some(p1));
    l_pnan.seed_balance(&Holder::Player, f64::NAN);
    assert!(
        l_pnan
            .try_settle_npc_baskets_and_stones_batch(
                std::slice::from_ref(&pool),
                1,
                |_| (p1, 0, 5.0, 0.0, 0.0, 0.0),
                |_, _, _| {},
            )
            .is_err()
    );

    // Player transfer error (> 2^53) propagates instead of returning 0.0.
    let mut l_pover = MoneyLedger::new();
    l_pover.set_player_id_raw(Some(p1));
    l_pover.seed_balance(&Holder::Player, TWO_53 + 2.0);
    assert!(
        l_pover
            .try_settle_npc_baskets_and_stones_batch(
                std::slice::from_ref(&pool),
                1,
                |_| (p1, 0, 5.0, 0.0, 0.0, 0.0),
                |_, _, _| {},
            )
            .is_err()
    );

    // Over-cap person ID fails closed.
    let bad_pid = PersonId::from_u32(MAX_TABLE_ID + 1).expect("over cap");
    let mut l_id = MoneyLedger::new();
    assert!(
        l_id.try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            1,
            |_| (bad_pid, 0, 5.0, 0.0, 0.0, 0.0),
            |_, _, _| {},
        )
        .is_err()
    );

    // Normal NPC + player settlement succeeds with Formula H gap == 0.
    let mut l_ok = MoneyLedger::new();
    l_ok.set_player_id_raw(Some(p1));
    l_ok.seed_balance(&Holder::Player, 100.0);
    l_ok.seed_balance(&Holder::Npc(p2), 100.0);
    l_ok.seed_balance(&Holder::Pool(pool.clone()), 50.0);
    l_ok.begin_season(&[p1, p2], &[]);
    let (baskets, stones, deltas) = l_ok
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            2,
            |i| match i {
                0 => (p2, 0, 20.0, 0.0, 0.5, 10.0),
                _ => (p1, 0, 15.0, 0.0, 0.5, 5.0),
            },
            |_, _, _| {},
        )
        .expect("strict settle ok");
    assert_eq!((baskets, stones, deltas), (35.0, 15.0, vec![35.0]));
    assert!(l_ok.ledger_gap(&[p1, p2], &[]).abs() < 1e-9);
}

#[test]
fn rc1b_p2_02_p2_04_p3_01_p3_02_p3_03_import_hardening_and_contracts() {
    // RC1B-P2-02: stale escrow_held=true rejected even when reserved_listing_fee is 0 or omitted.
    for lot in [
        json!({"lot_id": "lot_1", "status": "pending", "consignor_id": "p1", "escrow_held": true, "listing_fee": 75}),
        json!({"lot_id": "lot_1", "status": "pending", "consignor_id": "p1", "escrow_held": true, "reserved_listing_fee": 0}),
    ] {
        let raw = minimal_v3(
            json!({
                "people": { "p1": { "id": "p1", "alive": true, "is_player": true } },
                "auctions": { "c1": { "id": "c1", "status": "open", "lots": [lot] } }
            }),
            &[("player_id", json!("p1"))],
            &[],
        )
        .expect("minimal_v3");
        assert!(matches!(
            import_godot_json_save(&raw),
            Err(SimError::SaveCorrupt { .. })
        ));
    }

    // RC1B-P2-02: O(k) lot_id dedup with 200 duplicate "lot_1" entries.
    let lots_200: Vec<Value> = (0..200)
        .map(|_| json!({"lot_id": "lot_1", "status": "pending"}))
        .collect();
    let raw_200 = minimal_v3(
        json!({ "auctions": { "c1": { "id": "c1", "status": "open", "lots": lots_200 } } }),
        &[],
        &[],
    )
    .expect("minimal_v3");
    let imp_200 = import_godot_json_save(&raw_200).expect("import 200 dup lots");
    let auc = imp_200
        .db
        .auctions
        .get("c1".parse().expect("c1"))
        .expect("c1");
    assert_eq!(auc.lots[0]["lot_id"], json!("lot_1"));
    assert_eq!(auc.lots[1]["lot_id"], json!("lot_1__2"));
    assert_eq!(auc.lots[199]["lot_id"], json!("lot_1__200"));

    // RC1B-P2-04: duplicate JSON keys rejected across envelope, db, tables, rows, and nested maps.
    for (label, raw) in [
        (
            "dup envelope db",
            r#"{"version":3,"seed":"1","rng_state":"1","rng_seed":"1","year":1,"season":0,"player_id":"","db":{"tables":{}},"db":{"tables":{}}}"#,
        ),
        (
            "dup envelope field",
            r#"{"version":3,"year":1,"year":2,"seed":"1","rng_state":"1","rng_seed":"1","season":0,"player_id":"","db":{"tables":{}}}"#,
        ),
        (
            "dup db.tables",
            r#"{"version":3,"seed":"1","rng_state":"1","rng_seed":"1","year":1,"season":0,"player_id":"","db":{"tables":{},"tables":{}}}"#,
        ),
        (
            "dup table name",
            r#"{"version":3,"seed":"1","rng_state":"1","rng_seed":"1","year":1,"season":0,"player_id":"","db":{"tables":{"people":{},"people":{}}}}"#,
        ),
        (
            "dup row id",
            r#"{"version":3,"seed":"1","rng_state":"1","rng_seed":"1","year":1,"season":0,"player_id":"","db":{"tables":{"people":{"p1":{"id":"p1"},"p1":{"id":"p1"}}}}}"#,
        ),
        (
            "dup nested field",
            r#"{"version":3,"seed":"1","rng_state":"1","rng_seed":"1","year":1,"season":0,"player_id":"","db":{"tables":{"people":{"p1":{"id":"p1","linh_thach":10,"linh_thach":0}}}}}"#,
        ),
    ] {
        let err = import_godot_json_save(raw.as_bytes()).expect_err(label);
        assert!(
            matches!(err, SimError::SaveCorrupt { ref reason } if reason.contains("duplicate key")),
            "{label}: {err:?}"
        );
    }

    // RC1B-P3-01: empty/whitespace canonical origin/dest and template_id still backfilled.
    let raw_empty_norm = minimal_v3(
        json!({
            "people": {
                "p1": {
                    "id": "p1",
                    "alive": true,
                    "agent": {
                        "state": "traveling",
                        "travel": {
                            "origin": "",
                            "dest": "   ",
                            "origin_id": "l11",
                            "dest_id": "l72",
                            "eta_seasons": 2
                        }
                    }
                }
            },
            "items": {
                "i1": { "id": "i1", "kind": "talisman", "template_id": "", "template": "than_hanh" },
                "i2": { "id": "i2", "kind": "talisman", "template_id": "  ", "template": "pha_canh" }
            }
        }),
        &[],
        &[],
    )
    .expect("minimal_v3");
    let imp_norm = import_godot_json_save(&raw_empty_norm).expect("import empty canonical fields");
    let tr = imp_norm
        .db
        .people
        .get(PersonId::from_u32(1).expect("p1"))
        .and_then(|p| p.agent.as_ref())
        .and_then(|a| a.get("travel"))
        .expect("travel");
    assert_eq!(tr["origin"], json!("l11"));
    assert_eq!(tr["dest"], json!("l72"));
    assert_eq!(
        imp_norm
            .db
            .items
            .get(ItemId::from_u32(1).expect("i1"))
            .expect("i1")
            .template_id
            .as_deref(),
        Some("than_hanh")
    );
    assert_eq!(
        imp_norm
            .db
            .items
            .get(ItemId::from_u32(2).expect("i2"))
            .expect("i2")
            .template_id
            .as_deref(),
        Some("pha_canh")
    );

    // RC1B-P3-02 + IC-W15-M2-02 + IC-W15-M3-03: season range, rating_mirror_* audit, new fields.
    for bad_season in [-1, 4] {
        let raw_bad_s =
            minimal_v3(json!({}), &[("season", json!(bad_season))], &[]).expect("minimal_v3");
        assert!(matches!(
            import_godot_json_save(&raw_bad_s),
            Err(SimError::SaveCorrupt { .. })
        ));
    }
    let raw_bad_mirror = minimal_v3(
        json!({}),
        &[(
            "rating_mirror_pending",
            json!({ "season": 1, "rogue_mirror_key": true }),
        )],
        &[],
    )
    .expect("minimal_v3");
    let err_m = import_godot_json_save(&raw_bad_mirror).expect_err("rogue mirror key");
    assert!(
        err_m
            .to_string()
            .contains("rating_mirror_pending.rogue_mirror_key"),
        "{err_m}"
    );
    let raw_contracts = minimal_v3(
        json!({}),
        &[
            ("active_diagram_preset", json!("foreseen")),
            ("next_fight_seq", json!(19)),
            (
                "rating_pending",
                json!({
                    "season": 802,
                    "panels": [{ "id": "p1", "max_fights": 24, "result": {} }]
                }),
            ),
        ],
        &[],
    )
    .expect("minimal_v3");
    let imp_c = import_godot_json_save(&raw_contracts).expect("import new contract fields");
    assert!(imp_c.report.unconsumed_paths.is_empty());
    assert_eq!(imp_c.session.active_diagram_preset, "foreseen");
    assert_eq!(imp_c.session.next_fight_seq, 19);
    assert_eq!(imp_c.session.rating_pending.panels[0].max_fights, 24);

    // RC1B-P3-03: dead NPC negative linh_thach rejected; integer tech shorthand expands _ab/_bn/_nm.
    let raw_dead_neg = minimal_v3(
        json!({ "people": { "p1": { "id": "p1", "alive": false, "linh_thach": -99.0 } } }),
        &[],
        &[],
    )
    .expect("minimal_v3");
    assert!(matches!(
        import_godot_json_save(&raw_dead_neg),
        Err(SimError::SaveCorrupt { .. })
    ));

    let raw_int_tech = minimal_v3(
        json!({
            "people": {
                "p1": { "id": "p1", "alive": true, "techniques": { "t_short": 4 } }
            }
        }),
        &[],
        &[
            (
                "_td_sub",
                json!([
                    [{"ability_id": "a_slash", "unlock_layer": 1}],
                    [{"stat": "attack_pct", "value": 12.0}],
                    ["kim", "hoa"]
                ]),
            ),
            (
                "_tech_defs",
                json!({
                    "t_short": {
                        "tech_id": "t_short",
                        "name": "Short Canon",
                        "_ab": 0,
                        "_bn": 1,
                        "_nm": 2
                    }
                }),
            ),
        ],
    )
    .expect("minimal_v3");
    let imp_tech = import_godot_json_save(&raw_int_tech).expect("import int tech with _td_sub");
    let tv = imp_tech
        .db
        .people
        .get(PersonId::from_u32(1).expect("p1"))
        .and_then(|p| p.techniques.get("t_short"))
        .expect("t_short");
    assert_eq!(tv.layer, Some(4));
    let def = tv.def.as_ref().expect("hydrated def");
    assert_eq!(def.abilities.len(), 1);
    assert_eq!(def.bonuses.len(), 1);
    assert_eq!(def.names, vec!["kim".to_owned(), "hoa".to_owned()]);
}
