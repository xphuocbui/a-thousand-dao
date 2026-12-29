//! Player identity in `MoneyLedger`: `Holder::Npc(player_id)` is the player, and switching
//! players never loses stones, breaks Formula H, or hands a listing fee to the wrong person.

use serde_json::{Value, json};
use sim_core::{Breakdown, GodotPcg32, PersonId, SectId, SimError};
use sim_state::{FeeLotKey, Holder, MarketKey, MoneyCause, MoneyLedger, WorldDb};

fn cause() -> MoneyCause {
    MoneyCause::Moved("test".to_owned())
}

struct Fixture {
    ledger: MoneyLedger,
    people: Vec<PersonId>,
    sects: Vec<SectId>,
}

impl Fixture {
    /// `p1` is the player with 100; `p2`..`p4` hold 200 each; `s1` holds 1,000.
    fn new() -> Option<Self> {
        let people: Vec<PersonId> = (1..=4).filter_map(PersonId::from_u32).collect();
        let sects = vec![SectId::from_u32(1)?];
        let mut ledger = MoneyLedger::new();
        ledger.set_player_id_raw(Some(people[0]));
        ledger.seed_balance(&Holder::Player, 100.0);
        for &p in &people[1..] {
            ledger.seed_balance(&Holder::Npc(p), 200.0);
        }
        ledger.seed_balance(&Holder::Sect(sects[0]), 1_000.0);
        ledger.begin_season(&people, &sects);
        Some(Self {
            ledger,
            people,
            sects,
        })
    }

    fn gap(&self) -> f64 {
        self.ledger.ledger_gap(&self.people, &self.sects)
    }

    /// Every stone anyone can still spend or get back, read one holder at a time.
    fn total_wealth(&self) -> f64 {
        let l = &self.ledger;
        let people: f64 = self.people.iter().map(|&p| l.person_balance(p)).sum();
        let orphan = if l.player_id().is_none() {
            l.balance(&Holder::Player)
        } else {
            0.0
        };
        let pools: f64 = l
            .pool_keys()
            .into_iter()
            .map(|k| l.balance(&Holder::Pool(k)))
            .sum();
        let stashes: f64 = l
            .stash_keys()
            .into_iter()
            .map(|k| l.balance(&Holder::Stash(k)))
            .sum();
        people + orphan + l.sect_treasury(self.sects[0]) + pools + stashes + l.total_held_fees()
    }

    fn assert_conserved(&self, wealth: f64, what: &str) {
        assert!(self.gap().abs() < 1e-6, "{what}: gap {}", self.gap());
        assert!(
            (self.total_wealth() - wealth).abs() < 1e-6,
            "{what}: wealth {} != {wealth}",
            self.total_wealth()
        );
        assert!(self.ledger.check_escrow_invariant().is_ok(), "{what}");
    }
}

#[test]
fn npc_holder_of_the_player_id_is_the_player_purse() {
    let mut f = Fixture::new().expect("fixture");
    let as_npc = Holder::Npc(f.people[0]);
    let sect = Holder::Sect(f.sects[0]);

    f.ledger.transfer(&sect, &as_npc, 50.9, &cause()).unwrap();
    assert_eq!(f.ledger.balance(&Holder::Player), 150.0);
    assert_eq!(f.ledger.balance(&as_npc), 150.0);
    f.assert_conserved(1_700.0, "sect -> Npc(player)");

    f.ledger.transfer(&as_npc, &sect, 20.0, &cause()).unwrap();
    assert_eq!(f.ledger.balance(&Holder::Player), 130.0);

    f.ledger.mint(&as_npc, 5.0, &MoneyCause::Mine).unwrap();
    f.ledger.burn(&as_npc, 15.0, &MoneyCause::Stones).unwrap();
    assert_eq!(f.ledger.balance(&Holder::Player), 120.0);
    assert!(f.gap().abs() < 1e-9);

    let same = f.ledger.transfer(&as_npc, &Holder::Player, 10.0, &cause());
    assert_eq!(same.unwrap(), 0.0);
    assert_eq!(f.ledger.balance(&Holder::Player), 120.0);
}

#[test]
fn batch_paths_reach_the_player_purse() {
    let mut f = Fixture::new().expect("fixture");
    let (player, npc) = (f.people[0], f.people[1]);
    let sect = Holder::Sect(f.sects[0]);

    let paid = f
        .ledger
        .pay_out_npcs(&sect, &[(npc, 10.0), (player, 10.0)], &cause());
    assert_eq!(paid.unwrap(), 20.0);
    assert_eq!(f.ledger.balance(&Holder::Player), 110.0);

    let taken = f
        .ledger
        .collect_in_npcs(&sect, &[(player, 30.0), (npc, 30.0)], &cause());
    assert_eq!(taken.unwrap(), 60.0);
    assert_eq!(f.ledger.balance(&Holder::Player), 80.0);

    let burned = f
        .ledger
        .burn_many_npcs(&[(player, 5.0)], &MoneyCause::Stones);
    assert_eq!(burned.unwrap(), 5.0);
    assert_eq!(f.ledger.balance(&Holder::Player), 75.0);

    let pool = MarketKey("s1".to_owned());
    let (baskets, stones, _) = f
        .ledger
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            1,
            |_| (player, 0, 10.0, 0.0, 1.0, 20.0),
            |_, _, _| {},
        )
        .expect("settle player");
    assert_eq!((baskets, stones), (10.0, 20.0));
    assert_eq!(f.ledger.balance(&Holder::Player), 45.0);
    assert_eq!(f.ledger.balance(&Holder::Pool(pool)), 10.0);
    assert!(f.gap().abs() < 1e-9);
}

#[test]
fn seeding_never_creates_a_second_player_purse() {
    let p1 = PersonId::from_u32(1).expect("p1");
    // World generation order: set id, seed the purse, then clear the NPC slot.
    let mut l = MoneyLedger::new();
    l.set_player_id_raw(Some(p1));
    l.seed_balance(&Holder::Player, 30.0);
    l.seed_balance(&Holder::Npc(p1), 0.0);
    assert_eq!(l.person_balance(p1), 30.0);

    // A purse seeded before the player is known becomes the player purse.
    let mut l = MoneyLedger::new();
    l.seed_balance(&Holder::Npc(p1), 40.0);
    l.set_player_id_raw(Some(p1));
    assert_eq!(l.balance(&Holder::Player), 40.0);
}

#[test]
fn possessing_an_npc_with_a_held_fee_keeps_the_gap_zero_and_refunds_them() {
    let mut f = Fixture::new().expect("fixture");
    let (p1, p2) = (f.people[0], f.people[1]);
    let lot = FeeLotKey("c1:lot_1".to_owned());
    f.ledger
        .hold_fee(lot.clone(), &Holder::Npc(p2), 40)
        .unwrap();
    f.assert_conserved(1_700.0, "npc hold");

    f.ledger.migrate_player(Some(p1), Some(p2));
    f.assert_conserved(1_700.0, "npc with a held fee becomes player");

    let hold = f.ledger.release_fee(&lot).unwrap();
    assert_eq!((hold.payer.as_str(), hold.whole_stones), ("player", 40));
    assert_eq!(f.ledger.balance(&Holder::Player), 200.0);
    f.assert_conserved(1_700.0, "refund after possession");
}

#[test]
fn previous_players_held_fee_returns_to_them_not_to_the_new_player() {
    let mut f = Fixture::new().expect("fixture");
    let (p1, p2) = (f.people[0], f.people[1]);
    let lot = FeeLotKey("c1:lot_1".to_owned());
    // Filed under the player's person ID on purpose: it must be stored as "player".
    f.ledger
        .hold_fee(lot.clone(), &Holder::Npc(p1), 30)
        .unwrap();

    f.ledger.migrate_player(Some(p1), Some(p2));
    f.assert_conserved(1_700.0, "player with a held fee is replaced");
    let hold = f.ledger.release_fee(&lot).unwrap();
    assert_eq!(hold.payer, "p1");
    assert_eq!(f.ledger.person_balance(p1), 100.0);
    assert_eq!(f.ledger.person_balance(p2), 200.0);
    f.assert_conserved(1_700.0, "refund to the previous player");
}

#[test]
fn migrate_trusts_the_ledger_over_a_wrong_from_argument() {
    let mut f = Fixture::new().expect("fixture");
    let (p1, p2, p3) = (f.people[0], f.people[1], f.people[2]);
    f.ledger.migrate_player(Some(p3), Some(p2));
    assert_eq!(f.ledger.player_id(), Some(p2));
    assert_eq!(f.ledger.person_balance(p1), 100.0);
    assert_eq!(f.ledger.person_balance(p3), 200.0);
    f.assert_conserved(1_700.0, "wrong from");

    f.ledger.migrate_player(None, None);
    assert_eq!(f.ledger.player_id(), None);
    f.assert_conserved(1_700.0, "detach with from = None");
}

#[test]
fn random_switches_transfers_and_escrow_conserve_every_stone() {
    for seed in 0..64_u64 {
        let mut rng = GodotPcg32::from_seed(seed);
        let mut f = Fixture::new().expect("fixture");
        let mut open: Vec<FeeLotKey> = Vec::new();
        for step in 0..400 {
            let mut pick = |hi: i32| rng.randi_range(0, hi);
            let what = pick(5);
            let who = f.people[pick(3) as usize];
            let holder = match pick(2) {
                0 => Holder::Sect(f.sects[0]),
                1 if f.ledger.player_id().is_some() => Holder::Player,
                _ => Holder::Npc(who),
            };
            let amount = f64::from(pick(60)) + 0.5;
            match what {
                0 | 1 => {
                    let _ = f
                        .ledger
                        .transfer(&holder, &Holder::Npc(who), amount, &cause());
                }
                2 => {
                    let lot = FeeLotKey(format!("c1:lot_{step}"));
                    if f.ledger
                        .hold_fee(lot.clone(), &holder, amount as i64)
                        .is_ok()
                    {
                        open.push(lot);
                    }
                }
                3 if !open.is_empty() => {
                    let lot = open.remove(pick(open.len() as i32 - 1) as usize);
                    f.ledger.release_fee(&lot).expect("open lot");
                }
                4 => {
                    let from = f.ledger.player_id();
                    f.ledger.migrate_player(from, Some(who));
                }
                _ => {
                    let from = f.ledger.player_id();
                    f.ledger.migrate_player(from, None);
                }
            }
            f.assert_conserved(1_700.0, &format!("seed {seed} step {step}"));
        }
    }
}

#[test]
fn audit_checks_reject_negative_and_non_finite_values() {
    let bad: [fn(&mut MoneyLedger); 4] = [
        |l| l.seed_balance(&Holder::Npc(PersonId::from_u32(2).expect("p2")), -5.0),
        |l| l.seed_balance(&Holder::Player, f64::NAN),
        |l| {
            let mut by_sect = sim_core::OrdMap::new();
            by_sect.insert("s1".to_owned(), f64::INFINITY);
            l.seed_stipends(by_sect);
        },
        |l| l.set_pool_reserve_floor(MarketKey("s1".to_owned()), f64::INFINITY),
    ];
    for (i, spoil) in bad.iter().enumerate() {
        let mut f = Fixture::new().expect("fixture");
        f.ledger.check_finite().expect("clean fixture");
        spoil(&mut f.ledger);
        assert!(f.ledger.check_finite().is_err(), "case {i}");
        assert!(f.ledger.check_escrow_invariant().is_err(), "case {i}");
    }
}

#[test]
fn one_sided_breakdown_clamps_survive_json() {
    let mut b = Breakdown::new("speed");
    b.base("base", -5.0)
        .floor_to(0.0, "floor_only")
        .add("haste", 99.0)
        .ceil_to(50.0, "ceil_only");
    let json = serde_json::to_string(&b).unwrap();
    let back: Breakdown = serde_json::from_str(&json).unwrap();
    assert_eq!(back, b);
    assert_eq!(back.lines(), b.lines());
}

#[test]
fn pay_out_npcs_skips_self_transfer_without_destroying_stones() {
    let mut f = Fixture::new().expect("fixture");
    let (p2, p3) = (f.people[1], f.people[2]);
    let moved = f
        .ledger
        .pay_out_npcs(&Holder::Npc(p2), &[(p2, 60.0), (p3, 40.0)], &cause())
        .expect("pay_out_npcs");
    assert_eq!(moved, 40.0);
    assert_eq!(f.ledger.person_balance(p2), 160.0);
    assert_eq!(f.ledger.person_balance(p3), 240.0);
    f.assert_conserved(1_700.0, "self-transfer skipped");
}

#[test]
fn migrate_player_when_detached_with_same_from_and_to_promotes_purse() {
    let mut f = Fixture::new().expect("fixture");
    let p2 = f.people[1];
    f.ledger.migrate_player(f.ledger.player_id(), None);
    assert_eq!(f.ledger.player_id(), None);
    assert_eq!(f.ledger.person_balance(p2), 200.0);

    f.ledger.migrate_player(Some(p2), Some(p2));
    assert_eq!(f.ledger.player_id(), Some(p2));
    assert_eq!(f.ledger.balance(&Holder::Player), 200.0);
    assert_eq!(f.ledger.person_balance(p2), 200.0);
    f.ledger.check_finite().expect("no split-brain slot");
    f.assert_conserved(1_700.0, "detached same from/to promotion");
}

#[test]
fn non_player_near_overdraw_and_bad_escrow_stay_exact_and_atomic() {
    let mut f = Fixture::new().expect("fixture");
    let (p2, p3) = (f.people[1], f.people[2]);
    let amt = 200.0 + 5e-10;
    let moved = f
        .ledger
        .transfer(&Holder::Npc(p2), &Holder::Npc(p3), amt, &cause())
        .expect("within 1e-9 tolerance");
    assert_eq!(moved, 200.0);
    assert_eq!(f.ledger.person_balance(p2), 0.0);
    assert_eq!(f.ledger.person_balance(p3), 400.0);
    f.assert_conserved(1_700.0, "no dust minted on transfer");

    let burned = f
        .ledger
        .burn(&Holder::Npc(p3), 400.0 + 5e-10, &MoneyCause::Stones)
        .expect("within 1e-9 tolerance");
    assert_eq!(burned, 400.0);
    assert_eq!(f.ledger.person_balance(p3), 0.0);
    assert!(f.gap().abs() < 1e-9);

    let lot = FeeLotKey("c1:lot_bad".to_owned());
    let mut val = serde_json::to_value(&f.ledger).expect("serialize ledger");
    val["escrow_held"][&lot.0] = serde_json::json!({ "payer": "bogus", "whole_stones": 10 });
    val["escrow_deposited"] = serde_json::json!(10.0);
    let mut corrupt: MoneyLedger = serde_json::from_value(val).expect("deserialize ledger");
    assert!(corrupt.check_escrow_invariant().is_err());
    assert!(corrupt.release_fee(&lot).is_err());
    assert_eq!(corrupt.total_held_fees(), 10.0);
}

#[test]
fn settle_batch_guards_nan_and_includes_player_delta_without_double_credit() {
    let mut f = Fixture::new().expect("fixture");
    let (player, npc) = (f.people[0], f.people[1]);
    let pool = MarketKey("s1".to_owned());
    let (baskets, stones, deltas) = f
        .ledger
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&pool),
            3,
            |i| match i {
                0 => (player, 0, 15.0, 0.0, 0.0, 0.0),
                1 => (npc, 0, f64::NAN, 0.0, f64::NAN, f64::NAN),
                _ => (npc, 99, 10.0, 0.0, 0.0, 0.0),
            },
            |_, _, _| {},
        )
        .expect("batch guards nan/oob/player");
    assert_eq!((baskets, stones), (15.0, 0.0));
    assert_eq!(deltas, vec![15.0]);
    assert_eq!(f.ledger.balance(&Holder::Pool(pool)), 15.0);
    assert_eq!(f.ledger.person_balance(npc), 200.0);
    f.assert_conserved(1_700.0, "batch guards nan/oob/player");
}

#[test]
fn checked_math_symmetry_strict_counters_hydrate_exclusivity_atomic_batches_and_dup_table_fields() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let p3 = PersonId::from_u32(3).expect("p3");
    let cause = MoneyCause::Moved("sym".to_owned());

    // RC1B-P3-03: symmetric overflow at f64::MAX for BOTH (f64::MAX + 1.0) and (1.0 + f64::MAX).
    let mut l_sym = MoneyLedger::new();
    l_sym.seed_balance(&Holder::Npc(p1), f64::MAX);
    l_sym.seed_balance(&Holder::Npc(p2), 1.0);
    assert!(
        l_sym
            .transfer(&Holder::Npc(p1), &Holder::Npc(p2), f64::MAX, &cause)
            .is_err()
    );
    assert_eq!(l_sym.person_balance(p1), f64::MAX);
    assert_eq!(l_sym.person_balance(p2), 1.0);

    // RC1B-P3-04: strict >= 0.0 on 6 non-balance fields, while -1e-7 dust allowed on npc_balances.
    for (label, field, value) in [
        (
            "pool_reserve_floors",
            "pool_reserve_floors",
            json!({"s1": -1e-7}),
        ),
        ("season_start_m", "season_start_m", json!(-1e-7)),
        ("minted", "minted", json!({"mine": -1e-7})),
        ("burned", "burned", json!({"stones": -1e-7})),
        ("moved", "moved", json!({"basket": -1e-7})),
        ("stipends_by_sect", "stipends_by_sect", json!({"s1": -1e-7})),
    ] {
        let mut val = serde_json::to_value(MoneyLedger::new()).expect("to_value");
        val[field] = value;
        let bad: MoneyLedger = serde_json::from_value(val).expect("from_value");
        assert!(bad.check_finite().is_err(), "{label} must reject -1e-7");
    }
    let mut dust = MoneyLedger::new();
    dust.seed_balance(&Holder::Npc(p1), -1e-7);
    dust.check_finite()
        .expect("mutable npc_balances tolerates -1e-7 dust");

    // RC1B-P3-06: simultaneous _tp_i + _tp_d and _rf_i + _rf_d rejected.
    for data_obj in [
        json!({"_tp_i": 0, "_tp_d": ["year"], "text_params": {}}),
        json!({"_rf_i": 0, "_rf_d": ["a"], "text_params": {}, "refs": {}}),
    ] {
        let mut ev: serde_json::Map<String, Value> =
            serde_json::from_value(json!({"data": data_obj})).expect("map");
        let err = sim_state::hydrate_godot::hydrate_event(&mut ev, &[json!("year")])
            .expect_err("mutually exclusive compaction keys");
        assert!(matches!(err, SimError::SaveCorrupt { .. }), "{err:?}");
    }

    // RC1B-P3-07: pay_out_npcs, collect_in_npcs, burn_many_npcs are strictly atomic on Err.
    let mut l_pay = MoneyLedger::new();
    l_pay.seed_balance(&Holder::Npc(p1), 100.0);
    l_pay.seed_balance(&Holder::Npc(p2), 10.0);
    l_pay.seed_balance(&Holder::Npc(p3), f64::MAX);
    assert!(
        l_pay
            .pay_out_npcs(&Holder::Npc(p1), &[(p2, 20.0), (p3, 5.0)], &cause)
            .is_err()
    );
    assert_eq!(l_pay.person_balance(p1), 100.0);
    assert_eq!(l_pay.person_balance(p2), 10.0);
    assert_eq!(l_pay.person_balance(p3), f64::MAX);

    let mut l_col = MoneyLedger::new();
    l_col.seed_balance(&Holder::Npc(p1), 50.0);
    l_col.seed_balance(&Holder::Npc(p2), f64::NAN);
    l_col.seed_balance(&Holder::Npc(p3), 10.0);
    assert!(
        l_col
            .collect_in_npcs(&Holder::Npc(p3), &[(p1, 20.0), (p2, 5.0)], &cause)
            .is_err()
    );
    assert_eq!(l_col.person_balance(p1), 50.0);
    assert_eq!(l_col.person_balance(p3), 10.0);

    let mut l_burn = MoneyLedger::new();
    l_burn.seed_balance(&Holder::Npc(p1), 50.0);
    l_burn.seed_balance(&Holder::Npc(p2), f64::NAN);
    assert!(
        l_burn
            .burn_many_npcs(&[(p1, 20.0), (p2, 5.0)], &MoneyCause::Stones)
            .is_err()
    );
    assert_eq!(l_burn.person_balance(p1), 50.0);

    // RC1B-P2-05: deserialize_table::visit_map rejects duplicate next_id / entries fields.
    let dup_table_json = r#"{
        "people": { "next_id": 2, "next_id": 5, "entries": [] },
        "items": { "next_id": 1, "entries": [] },
        "sects": { "next_id": 1, "entries": [] },
        "places": { "next_id": 1, "entries": [] },
        "regions": { "next_id": 1, "entries": [] },
        "provinces": { "next_id": 1, "entries": [] },
        "events": { "next_id": 1, "entries": [] },
        "ties": { "next_id": 1, "entries": [] },
        "auctions": { "next_id": 1, "entries": [] },
        "ratings": {}, "standing": {}, "markets": {},
        "ledger": {
            "npc_balances": [], "sect_balances": [], "pool_balances": {}, "stash_balances": {},
            "player_id": null, "player_balance": 0.0, "minted": {}, "burned": {}, "moved": {},
            "player_net": 0.0, "season_start_m": 0.0, "stipends_by_sect": {},
            "escrow_held": {}, "escrow_deposited": 0.0, "escrow_released": 0.0,
            "pool_reserve_floors": {}, "intervention_depth": 0
        },
        "event_store": { "flags": {}, "followups": {}, "stories": {}, "meta": {} },
        "quests": {}, "quest_boards": {}, "quest_meta": {}, "great_projects": {},
        "world": {}, "next_ids": {}, "hook_dirty_people": {}
    }"#;
    let err = serde_json::from_str::<WorldDb>(dup_table_json)
        .expect_err("duplicate next_id in TableSnapshot");
    assert!(err.to_string().contains("duplicate field"), "{err}");
}

#[test]
fn property_test_random_possession_fractional_settle_and_batches_conserve_formula_h() {
    let people: Vec<PersonId> = (1..=6).filter_map(PersonId::from_u32).collect();
    let sects = [SectId::from_u32(1).expect("s1")];
    let pools = [
        MarketKey("s1".to_owned()),
        MarketKey("s2".to_owned()),
        MarketKey("s1".to_owned()),
        MarketKey(String::new()),
    ];
    let cause = MoneyCause::Moved("prop".to_owned());

    for seed in 0..64_u64 {
        let mut rng = GodotPcg32::from_seed(0x5A17_14B0_u64 ^ seed.wrapping_mul(7919));
        let mut l = MoneyLedger::new();
        l.set_player_id_raw(Some(people[0]));
        l.seed_balance(&Holder::Player, 100.0);
        for (idx, &pid) in people.iter().enumerate().skip(1) {
            l.seed_balance(&Holder::Npc(pid), 150.0 + (idx as f64) * 0.37);
        }
        l.seed_balance(&Holder::Sect(sects[0]), 2_000.0);
        l.seed_balance(&Holder::Pool(pools[0].clone()), 300.0);
        l.seed_balance(&Holder::Pool(pools[1].clone()), 300.0);
        l.begin_season(&people, &sects);

        let mut open_lots: Vec<FeeLotKey> = Vec::new();
        for step in 0..250_usize {
            let op = rng.randi_range(0, 7);
            let p_idx = rng.randi_range(0, (people.len() - 1) as i32) as usize;
            let pid = people[p_idx];
            match op {
                0 => {
                    let from = l.player_id();
                    l.try_migrate_player(from, Some(pid))
                        .expect("migrate to person");
                    let dest_pool = if rng.randi_range(0, 1) == 0 {
                        Some(&pools[0])
                    } else {
                        None
                    };
                    l.settle_player_fractional_remainder(
                        dest_pool,
                        &MoneyCause::Moved("possess_rounding".to_owned()),
                    )
                    .expect("settle fractional remainder");
                    let pbal = l.balance(&Holder::Player);
                    assert_eq!(
                        pbal,
                        pbal.floor(),
                        "seed {seed} step {step}: non-whole {pbal}"
                    );
                }
                1 => {
                    let from = l.player_id();
                    l.try_migrate_player(from, None).expect("detach player");
                }
                2 => {
                    let amt = f64::from(rng.randi_range(1, 50)) + 0.25;
                    let _ = l.pay_out_npcs(
                        &Holder::Sect(sects[0]),
                        &[(pid, amt), (people[(p_idx + 1) % people.len()], amt)],
                        &cause,
                    );
                }
                3 => {
                    let amt = f64::from(rng.randi_range(1, 30)) + 0.15;
                    let _ = l.collect_in_npcs(
                        &Holder::Sect(sects[0]),
                        &[(pid, amt), (people[(p_idx + 2) % people.len()], amt)],
                        &cause,
                    );
                }
                4 => {
                    let amt = f64::from(rng.randi_range(1, 20)) + 0.1;
                    let _ = l.burn_many_npcs(&[(pid, amt)], &MoneyCause::Stones);
                }
                5 => {
                    let _ = l.try_settle_npc_baskets_and_stones_batch(
                        &pools,
                        people.len(),
                        |i| {
                            let ms_idx = (i + step) % pools.len();
                            let floor = if i % 3 == 0 { -10.0 } else { 5.0 };
                            (people[i], ms_idx, 7.5, floor, 0.2, 5.0)
                        },
                        |_, _, _| {},
                    );
                }
                6 => {
                    let lot = FeeLotKey(format!("c1:s{step}"));
                    let holder = if l.player_id() == Some(pid) {
                        Holder::Player
                    } else {
                        Holder::Npc(pid)
                    };
                    if l.hold_fee(lot.clone(), &holder, 5).is_ok() {
                        open_lots.push(lot);
                    }
                }
                _ => {
                    if let Some(lot) = open_lots.pop() {
                        l.release_fee(&lot).expect("release open lot");
                    }
                }
            }
            let gap = l.ledger_gap(&people, &sects);
            assert!(
                gap.abs() < 1e-6,
                "seed {seed} step {step} op {op}: ledger_gap={gap}"
            );
            l.check_escrow_invariant()
                .unwrap_or_else(|e| panic!("seed {seed} step {step}: {e}"));
        }
    }
}
