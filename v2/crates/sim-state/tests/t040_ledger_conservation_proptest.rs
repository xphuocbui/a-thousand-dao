//! `T-040` (`RC-005`) randomized Formula H conservation property tests for [`MoneyLedger`].
//!
//! Covers 200,000 deterministic randomized cases across healthy batches, interleaved player/NPC
//! batches, duplicate `PersonId` and duplicate `MarketKey` shapes, and 7 injected mid-batch
//! failure modes — asserting exact Formula H conservation (`ΔM == minted - burned - player_net`)
//! on every success and bit-for-bit zero partial mutation + zero callbacks on every error.

use sim_core::{GodotPcg32, IdKey, MAX_TABLE_ID, OrdMap, PersonId, SectId, SimError};
use sim_state::{FeeLotKey, Holder, MarketKey, MoneyCause, MoneyLedger};

const TWO_53: f64 = (1_i64 << 53) as f64;
const HEALTHY_CASES: usize = 100_000;
const INJECTED_ERROR_CASES: usize = 100_000;

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or_else(|| unreachable!("valid person id"))
}

fn sid(n: u32) -> SectId {
    SectId::from_raw(n).unwrap_or_else(|| unreachable!("valid sect id"))
}

fn rand_f64(rng: &mut GodotPcg32, max: f64) -> f64 {
    let raw = f64::from(rng.randi_range(0, 100_000)) / 100_000.0;
    raw * max
}

/// Runs 100,000 randomized healthy batch settlements covering variable NPC counts, optional
/// interleaved player, duplicate `PersonId`s, duplicate/empty/OOB `MarketKey`s, fractional purses,
/// and non-finite/negative floor/cost edge inputs.
#[test]
fn t040_proptest_100k_healthy_batches_preserve_formula_h() {
    let mut rng = GodotPcg32::from_seed(0x0040_CAFE_0001);
    let people_pool = [pid(1), pid(2), pid(3), pid(4), pid(5), pid(6)];
    let pool_names = [
        MarketKey("s1".to_owned()),
        MarketKey("s2".to_owned()),
        MarketKey("s3".to_owned()),
        MarketKey(String::new()),
    ];

    for case in 0..HEALTHY_CASES {
        let n_people = rng.randi_range(1, 6) as usize;
        let active_people = &people_pool[..n_people];
        let has_player = rng.randi_range(0, 2) == 0;
        let player_idx = rng.randi_range(0, (n_people as i32) - 1) as usize;

        let mut ledger = MoneyLedger::new();
        if has_player {
            let ppid = active_people[player_idx];
            ledger.set_player_id_raw(Some(ppid));
            let whole = f64::from(rng.randi_range(0, 5_000));
            ledger.seed_balance(&Holder::Player, whole);
        }
        for (idx, &p) in active_people.iter().enumerate() {
            if has_player && idx == player_idx {
                continue;
            }
            ledger.seed_balance(&Holder::Npc(p), rand_f64(&mut rng, 5_000.0));
        }

        // Build 1..=4 pool_keys, intentionally allowing duplicates and empty MarketKey.
        let n_keys = rng.randi_range(1, 4) as usize;
        let mut keys = Vec::with_capacity(n_keys);
        for _ in 0..n_keys {
            let k = &pool_names[rng.randi_range(0, 3) as usize];
            keys.push(k.clone());
            if !k.0.is_empty() && ledger.balance(&Holder::Pool(k.clone())) == 0.0 {
                ledger.seed_balance(&Holder::Pool(k.clone()), rand_f64(&mut rng, 10_000.0));
            }
        }

        ledger.begin_season(active_people, &[]);
        let m_before = ledger.total_m(active_people, &[]);

        // Build 1..=8 batch rows (allowing duplicate pids and occasional OOB ms_idx).
        let count = rng.randi_range(1, 8) as usize;
        let mut specs = Vec::with_capacity(count);
        for _ in 0..count {
            let p = active_people[rng.randi_range(0, (n_people as i32) - 1) as usize];
            let ms_idx = if rng.randi_range(0, 15) == 0 {
                n_keys + 2 // OOB index
            } else {
                rng.randi_range(0, (n_keys as i32) - 1) as usize
            };
            let cost = match rng.randi_range(0, 19) {
                0 => f64::NAN,
                1 => -10.0,
                _ => rand_f64(&mut rng, 800.0),
            };
            let floor = match rng.randi_range(0, 19) {
                0 => f64::NAN,
                1 => -50.0,
                _ => rand_f64(&mut rng, 400.0),
            };
            let s_spend = if rng.randi_range(0, 19) == 0 {
                f64::NAN
            } else {
                rand_f64(&mut rng, 1.0)
            };
            let cap_lt = if rng.randi_range(0, 19) == 0 {
                -5.0
            } else {
                rand_f64(&mut rng, 500.0)
            };
            specs.push((p, ms_idx, cost, floor, s_spend, cap_lt));
        }

        let mut cb_baskets = 0.0_f64;
        let mut cb_stones = 0.0_f64;
        let mut cb_count = 0_usize;
        let (tot_baskets, tot_stones, pool_deltas) = ledger
            .try_settle_npc_baskets_and_stones_batch(
                &keys,
                count,
                |i| specs[i],
                |i, paid, burned| {
                    assert_eq!(i, cb_count, "callbacks must fire in exact index order");
                    cb_count += 1;
                    cb_baskets += paid;
                    cb_stones += burned;
                },
            )
            .unwrap_or_else(|e| panic!("case {case}: healthy batch unexpectedly failed: {e}"));

        assert_eq!(cb_count, count, "case {case}: callback count mismatch");
        assert!(
            (cb_baskets - tot_baskets).abs() < 1e-6,
            "case {case}: cb_baskets={cb_baskets} tot_baskets={tot_baskets}"
        );
        assert!(
            (cb_stones - tot_stones).abs() < 1e-6,
            "case {case}: cb_stones={cb_stones} tot_stones={tot_stones}"
        );
        let sum_deltas: f64 = pool_deltas.iter().sum();
        assert!(
            (sum_deltas - tot_baskets).abs() < 1e-6,
            "case {case}: sum_deltas={sum_deltas} tot_baskets={tot_baskets}"
        );

        let gap = ledger.ledger_gap(active_people, &[]);
        assert!(
            gap.abs() < 1e-5,
            "case {case}: Formula H violated! gap={gap} m_before={m_before} m_after={} player_net={}",
            ledger.total_m(active_people, &[]),
            ledger.player_net()
        );
        ledger
            .check_finite()
            .unwrap_or_else(|e| panic!("case {case}: check_finite failed: {e}"));
    }
}

/// Runs 100,000 randomized injected mid-batch failure cases across all 7 failure modes and
/// verifies bit-for-bit zero partial mutation, zero `on_settled` invocations, and exact Formula H
/// preservation on every failure.
#[test]
fn t040_proptest_100k_injected_mid_batch_errors_are_strictly_atomic() {
    let mut rng = GodotPcg32::from_seed(0x0040_DEAD_0002);
    let people_pool = [pid(1), pid(2), pid(3), pid(4), pid(5)];
    let bad_pid = PersonId::from_raw(MAX_TABLE_ID + 1).expect("over-cap pid");
    let pool_ok = MarketKey("s_ok".to_owned());
    let pool_bad = MarketKey("s_bad".to_owned());

    for case in 0..INJECTED_ERROR_CASES {
        let mode = (case % 7) as u32;
        let prefix_len = rng.randi_range(1, 3) as usize;
        let suffix_len = rng.randi_range(0, 2) as usize;

        let mut ledger = MoneyLedger::new();
        let active_people = &people_pool[..4];
        for &p in active_people {
            ledger.seed_balance(&Holder::Npc(p), 200.0 + rand_f64(&mut rng, 1_000.0));
        }
        ledger.seed_balance(
            &Holder::Pool(pool_ok.clone()),
            500.0 + rand_f64(&mut rng, 500.0),
        );

        let mut keys = vec![pool_ok.clone()];
        let mut specs: Vec<(PersonId, usize, f64, f64, f64, f64)> = Vec::new();
        let mut check_people: Vec<PersonId> = active_people.to_vec();

        // Populate a valid prefix that WOULD mutate balances/pools/books if batching were not atomic.
        for j in 0..prefix_len {
            let p = active_people[j % 3];
            specs.push((p, 0, 25.0 + rand_f64(&mut rng, 50.0), 5.0, 0.3, 15.0));
        }

        // Inject one of 7 mid-batch errors after the valid prefix.
        match mode {
            0 => {
                // Over-cap PersonId mid-batch.
                specs.push((bad_pid, 0, 10.0, 0.0, 0.0, 0.0));
            }
            1 => {
                // Non-finite NPC purse mid-batch.
                let nan_p = people_pool[4];
                ledger.seed_balance(&Holder::Npc(nan_p), f64::NAN);
                specs.push((nan_p, 0, 10.0, 0.0, 0.0, 0.0));
            }
            2 => {
                // Non-finite player purse interleaved after NPC prefix.
                let pl = active_people[3];
                ledger.set_player_id_raw(Some(pl));
                ledger.seed_balance(&Holder::Player, f64::NAN);
                specs.push((pl, 0, 10.0, 0.0, 0.0, 0.0));
            }
            3 => {
                // Pool balance at 2^53 causes precision absorption mid-batch after healthy pool_ok prefix.
                keys.push(pool_bad.clone());
                ledger.seed_balance(&Holder::Pool(pool_bad.clone()), TWO_53);
                specs.push((active_people[3], 1, 1.0, 0.0, 0.0, 0.0));
            }
            4 => {
                // burned["stones"] at 2^53 fails stone burn AFTER healthy basket credits stage.
                let mut burned = OrdMap::new();
                burned.insert("stones".to_owned(), TWO_53);
                let mut minted = OrdMap::new();
                minted.insert("mine".to_owned(), TWO_53);
                let start_m = ledger.total_m(&check_people, &[]);
                ledger.seed_books(start_m, 0.0, minted, burned, OrdMap::new());
                // Ensure the failing item has stones burn <= 1.0 so 2^53 + burn loses precision.
                specs.push((active_people[3], 0, 10.0, 0.0, 0.5, 1.0));
            }
            5 => {
                // moved["basket"] at 2^53 fails basket book counter precision mid-batch.
                let mut moved = OrdMap::new();
                moved.insert("basket".to_owned(), TWO_53);
                let start_m = ledger.total_m(&check_people, &[]);
                ledger.seed_books(start_m, 0.0, OrdMap::new(), OrdMap::new(), moved);
                specs[0] = (active_people[0], 0, 1.0, 0.0, 0.0, 0.0);
            }
            _ => {
                // Player balance > 2^53 interleaved AFTER valid NPC prefix.
                let pl = active_people[3];
                ledger.set_player_id_raw(Some(pl));
                ledger.seed_balance(&Holder::Player, TWO_53 + 2.0);
                specs.push((pl, 0, 5.0, 0.0, 0.5, 2.0));
            }
        }

        // Optional valid suffix after the injected error.
        for j in 0..suffix_len {
            let p = active_people[(j + 1) % 3];
            specs.push((p, 0, 15.0, 0.0, 0.2, 5.0));
        }

        if mode != 4 && mode != 5 {
            // For modes without NaN in check_people, establish exact Formula H baseline.
            ledger.begin_season(&check_people, &[]);
        }
        // Keep check_people finite for gap check (mode 1 uses people_pool[4] outside check_people).
        check_people.retain(|&p| ledger.person_balance(p).is_finite());

        let before = ledger.clone();
        let gap_before = ledger.ledger_gap(&check_people, &[]);
        let mut callbacks = Vec::new();

        let err = ledger
            .try_settle_npc_baskets_and_stones_batch(
                &keys,
                specs.len(),
                |i| specs[i],
                |i, paid, burned| callbacks.push((i, paid, burned)),
            )
            .expect_err(&format!(
                "case {case} (mode {mode}): injected mid-batch error must fail closed"
            ));

        assert!(
            matches!(err, SimError::Invariant { .. }),
            "case {case} (mode {mode}): expected SimError::Invariant, got {err:?}"
        );
        assert!(
            callbacks.is_empty(),
            "case {case} (mode {mode}): on_settled must never fire on failed batch, got {callbacks:?}"
        );
        assert_eq!(
            format!("{ledger:?}"),
            format!("{before:?}"),
            "case {case} (mode {mode}): failed batch leaked partial mutation!"
        );
        let gap_after = ledger.ledger_gap(&check_people, &[]);
        assert!(
            (gap_after - gap_before).abs() < 1e-9,
            "case {case} (mode {mode}): Formula H gap shifted from {gap_before} to {gap_after}"
        );
    }
}

/// Randomized multi-season mixed operation walk (mint, transfer, burn, pay_out_npcs,
/// collect_in_npcs, burn_many_npcs, try_settle_npc_baskets_and_stones_batch, escrow holds/releases,
/// player migration + fractional remainder settlement, plus periodic injected errors) proving
/// Formula H gap stays `0` throughout.
#[test]
fn t040_proptest_mixed_ledger_walk_preserves_formula_h() {
    let mut rng = GodotPcg32::from_seed(0x0040_BEEF_0003);
    let people = [pid(1), pid(2), pid(3), pid(4), pid(5), pid(6)];
    let sects = [sid(1), sid(2)];
    let pools = [MarketKey("s1".to_owned()), MarketKey("s2".to_owned())];
    let bad_pid = PersonId::from_raw(MAX_TABLE_ID + 1).expect("over-cap pid");

    let mut ledger = MoneyLedger::new();
    ledger.set_player_id_raw(Some(people[0]));
    ledger.seed_balance(&Holder::Player, 500.0);
    for &p in &people[1..] {
        ledger.seed_balance(&Holder::Npc(p), 300.0 + rand_f64(&mut rng, 400.0));
    }
    for &s in &sects {
        ledger.seed_balance(&Holder::Sect(s), 2_000.0);
    }
    for k in &pools {
        ledger.seed_balance(&Holder::Pool(k.clone()), 1_500.0);
        ledger.seed_balance(&Holder::Stash(k.clone()), 500.0);
    }
    ledger.begin_season(&people, &sects);

    let mut open_lots: Vec<FeeLotKey> = Vec::new();
    let cause_x = MoneyCause::Moved("walk_xfer".to_owned());

    for step in 0..10_000_usize {
        if step % 250 == 0 {
            ledger.begin_season(&people, &sects);
        }
        let op = rng.randi_range(0, 10);
        let p_a = people[rng.randi_range(0, 5) as usize];
        let p_b = people[rng.randi_range(0, 5) as usize];
        let s_a = sects[rng.randi_range(0, 1) as usize];
        let k_a = &pools[rng.randi_range(0, 1) as usize];

        match op {
            0 => {
                let _ = ledger.mint(
                    &Holder::Sect(s_a),
                    rand_f64(&mut rng, 100.0),
                    &MoneyCause::Mine,
                );
            }
            1 => {
                let _ = ledger.transfer(
                    &Holder::Npc(p_a),
                    &Holder::Npc(p_b),
                    rand_f64(&mut rng, 50.0),
                    &cause_x,
                );
            }
            2 => {
                let _ = ledger.pay_out_npcs(
                    &Holder::Sect(s_a),
                    &[
                        (p_a, rand_f64(&mut rng, 40.0)),
                        (p_b, rand_f64(&mut rng, 40.0)),
                    ],
                    &cause_x,
                );
            }
            3 => {
                let _ = ledger.collect_in_npcs(
                    &Holder::Pool(k_a.clone()),
                    &[
                        (p_a, rand_f64(&mut rng, 30.0)),
                        (p_b, rand_f64(&mut rng, 30.0)),
                    ],
                    &cause_x,
                );
            }
            4 => {
                let _ = ledger.burn_many_npcs(
                    &[
                        (p_a, rand_f64(&mut rng, 20.0)),
                        (p_b, rand_f64(&mut rng, 20.0)),
                    ],
                    &MoneyCause::Stones,
                );
            }
            5 => {
                let _ = ledger.try_settle_npc_baskets_and_stones_batch(
                    &pools,
                    people.len(),
                    |i| {
                        let ms = (i + step) % pools.len();
                        (people[i], ms, 12.5, 10.0, 0.25, 8.0)
                    },
                    |_, _, _| {},
                );
            }
            6 => {
                // Inject failing mid-batch settlement and verify full rollback.
                let snap = ledger.clone();
                let res = ledger.try_settle_npc_baskets_and_stones_batch(
                    &pools,
                    3,
                    |i| match i {
                        0 => (p_a, 0, 10.0, 0.0, 0.2, 5.0),
                        1 => (bad_pid, 0, 10.0, 0.0, 0.0, 0.0),
                        _ => (p_b, 1, 10.0, 0.0, 0.2, 5.0),
                    },
                    |_, _, _| panic!("callback must not fire on injected error"),
                );
                assert!(res.is_err());
                assert_eq!(ledger, snap);
            }
            7 => {
                let lot = FeeLotKey(format!("w:{step}"));
                let holder = if ledger.player_id() == Some(p_a) {
                    Holder::Player
                } else {
                    Holder::Npc(p_a)
                };
                if ledger.hold_fee(lot.clone(), &holder, 5).is_ok() {
                    open_lots.push(lot);
                }
            }
            8 => {
                if let Some(lot) = open_lots.pop() {
                    let _ = ledger.release_fee(&lot);
                }
            }
            9 => {
                let target = if rng.randi_range(0, 3) == 0 {
                    None
                } else {
                    Some(p_a)
                };
                let cur = ledger.player_id();
                if ledger.try_migrate_player(cur, target).is_ok() && target.is_some() {
                    let _ = ledger.settle_player_fractional_remainder(
                        Some(k_a),
                        &MoneyCause::Custom("walk_round".to_owned()),
                    );
                }
            }
            _ => {
                let _ = ledger.burn(
                    &Holder::Pool(k_a.clone()),
                    rand_f64(&mut rng, 25.0),
                    &MoneyCause::BurnCraft,
                );
            }
        }

        let gap = ledger.ledger_gap(&people, &sects);
        assert!(
            gap.abs() < 1e-5,
            "step {step} (op {op}): Formula H drift gap={gap}"
        );
        ledger
            .check_finite()
            .unwrap_or_else(|e| panic!("step {step} (op {op}): check_finite failed: {e}"));
    }
}

/// `RC-W1D-08` (`REV-D-12`) & `RC-W1D-09` (`REV-D-07`): OOB `ms_idx` must still reject over-cap
/// `pid` and non-finite purses atomically, and `WorldDb::can_switch_player` preflight must mirror
/// `try_switch_player` without mutating state.
#[test]
fn t040_rc_w1d_oob_ms_idx_validates_pid_and_purse_and_can_switch_player_preflight() {
    let p1 = pid(1);
    let p2 = pid(2);
    let bad_pid = PersonId::from_raw(MAX_TABLE_ID + 1).unwrap_or_else(|| unreachable!());
    let pool = MarketKey("s1".to_owned());

    // 1. OOB ms_idx with over-cap pid fails closed with zero mutation & zero callbacks.
    let mut l_id = MoneyLedger::new();
    l_id.seed_balance(&Holder::Npc(p1), 100.0);
    l_id.seed_balance(&Holder::Pool(pool.clone()), 50.0);
    l_id.begin_season(&[p1], &[]);
    let snap_id = l_id.clone();
    let mut cb = Vec::new();
    let err_id = l_id
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            2,
            |i| match i {
                0 => (p1, 0, 20.0, 0.0, 0.2, 5.0),
                _ => (bad_pid, 99, 10.0, 0.0, 0.0, 0.0),
            },
            |i, p, b| cb.push((i, p, b)),
        )
        .expect_err("OOB ms_idx with over-cap pid must fail");
    assert!(matches!(err_id, SimError::Invariant { .. }));
    assert!(cb.is_empty());
    assert_eq!(l_id, snap_id);

    // 2. OOB ms_idx with NaN purse fails closed with zero mutation & zero callbacks.
    let mut l_nan = MoneyLedger::new();
    l_nan.seed_balance(&Holder::Npc(p1), 100.0);
    l_nan.seed_balance(&Holder::Npc(p2), f64::NAN);
    l_nan.seed_balance(&Holder::Pool(pool.clone()), 50.0);
    let snap_nan = format!("{l_nan:?}");
    let err_nan = l_nan
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            2,
            |i| match i {
                0 => (p1, 0, 20.0, 0.0, 0.2, 5.0),
                _ => (p2, 99, 10.0, 0.0, 0.0, 0.0),
            },
            |i, p, b| cb.push((i, p, b)),
        )
        .expect_err("OOB ms_idx with NaN purse must fail");
    assert!(matches!(err_nan, SimError::Invariant { .. }));
    assert!(cb.is_empty());
    assert_eq!(format!("{l_nan:?}"), snap_nan);

    // 3. WorldDb::can_switch_player read-only preflight accepts valid switches and rejects bad ones.
    let mut db = sim_state::WorldDb::new();
    db.upsert_person(
        p1,
        sim_data::PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            is_player: true,
            ..sim_data::PersonRecord::default()
        },
    );
    db.upsert_person(
        p2,
        sim_data::PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            ..sim_data::PersonRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 50.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 25.0);
    db.can_switch_player(None).expect("valid detach preflight");
    db.can_switch_player(Some(p2))
        .expect("valid switch preflight");
    assert!(db.can_switch_player(Some(pid(999))).is_err());
    assert!(db.can_switch_player(Some(bad_pid)).is_err());

    db.ledger.seed_balance(&Holder::Player, TWO_53 + 2.0);
    assert!(
        db.can_switch_player(None).is_err(),
        "can_switch_player must reject overflowed player_balance without mutating db"
    );
    assert_eq!(db.ledger.player_id(), Some(p1));
}
