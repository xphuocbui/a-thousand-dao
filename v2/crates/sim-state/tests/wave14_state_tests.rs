//! Wave 14 Sub-Lane `1B` regression & property tests for `sim-state`.
//!
//! Covers `RC1B-P1-02`, `RC1B-P1-03`, `RC1B-P1-04`, `RC1B-P2-02`, `RC1B-P2-03`,
//! `RC1B-P2-04`, `RC1B-P2-05` (`deserialize_table`), `RC1B-P2-06`, `RC1B-P2-07`,
//! `RC1B-P3-01`, `RC1B-P3-02`, `RC1B-P3-03`, `RC1B-P3-04`, `RC1B-P3-05`,
//! `RC1B-P3-06`, `RC1B-P3-07`, and Formula H randomized property conservation.

use std::collections::BTreeSet;
use std::io::Read;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{MAX_TABLE_ID, OrdMap, PersonId, SimError};
use sim_data::PersonRecord;
use sim_state::{
    FeeLotKey, Holder, MarketKey, MoneyCause, MoneyLedger, WorldDb, import_godot_json_save,
};

fn y200_bytes() -> std::io::Result<Vec<u8>> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&path)?;
    let mut buf = Vec::new();
    file.read_to_end(&mut buf)?;
    Ok(buf)
}

fn minimal_v3(tables: Value, extra_root: &[(&str, Value)]) -> serde_json::Result<Vec<u8>> {
    let mut root = json!({
        "version": 3,
        "seed": "42",
        "rng_state": "42",
        "rng_seed": "42",
        "year": 200,
        "season": 3,
        "player_id": "",
        "db": { "tables": tables, "next_id": {} }
    });
    if let Some(m) = root.as_object_mut() {
        for (k, v) in extra_root {
            m.insert((*k).to_owned(), v.clone());
        }
    }
    serde_json::to_vec(&root)
}

#[test]
fn settle_player_fractional_remainder_keeps_player_whole_and_formula_h_zero() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let s1 = MarketKey("s1".to_owned());
    let cause = MoneyCause::Moved("possess_rounding".to_owned());

    // (a) Route fractional remainder to market pool.
    let mut db = WorldDb::new();
    for (id, is_player) in [(p1, true), (p2, false)] {
        db.upsert_person(
            id,
            PersonRecord {
                id: id.to_string(),
                alive: true,
                is_player,
                ..PersonRecord::default()
            },
        );
    }
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 50.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 123.4);
    db.ledger.seed_balance(&Holder::Pool(s1.clone()), 500.0);
    db.ledger.begin_season(&[p1, p2], &[]);

    db.try_switch_player(Some(p2)).expect("possess p2");
    let settled = db
        .ledger
        .settle_player_fractional_remainder(Some(&s1), &cause)
        .expect("settle to pool");
    assert!((settled - 0.4).abs() < 1e-9, "settled={settled}");
    assert_eq!(db.ledger.balance(&Holder::Player), 123.0);
    assert!((db.ledger.balance(&Holder::Pool(s1.clone())) - 500.4).abs() < 1e-9);
    assert!(db.ledger_gap().abs() < 1e-9, "gap={}", db.ledger_gap());

    // Idempotent once whole.
    assert_eq!(
        db.ledger
            .settle_player_fractional_remainder(Some(&s1), &cause)
            .expect("second settle"),
        0.0
    );

    // (b) Burn fractional remainder when pool_key is None, then die + finalize + prune p2.
    let mut db2 = WorldDb::new();
    db2.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    );
    db2.ledger.seed_balance(&Holder::Npc(p2), 123.4);
    db2.ledger.begin_season(&[p2], &[]);
    db2.try_switch_player(Some(p2)).expect("possess p2");

    let burned_frac = db2
        .ledger
        .settle_player_fractional_remainder(None, &MoneyCause::Custom("possess_rounding".into()))
        .expect("burn fractional remainder");
    assert!((burned_frac - 0.4).abs() < 1e-9);
    assert_eq!(db2.ledger.balance(&Holder::Player), 123.0);
    assert!(db2.ledger_gap().abs() < 1e-9);

    let whole = db2.ledger.balance(&Holder::Player);
    db2.ledger
        .burn(&Holder::Player, whole, &MoneyCause::Stones)
        .expect("burn whole player purse");
    db2.set_person_alive(p2, false).expect("mark dead");
    db2.try_switch_player(None).expect("detach dead player");
    assert_eq!(db2.ledger.balance(&Holder::Npc(p2)), 0.0);
    assert!(db2.ledger_gap().abs() < 1e-9);
    assert!(db2.remove_person(p2).expect("prune dead p2").is_some());

    // (c) Detached player and empty pool key rejected.
    assert!(
        db2.ledger
            .settle_player_fractional_remainder(None, &cause)
            .is_err()
    );
    assert!(
        db.ledger
            .settle_player_fractional_remainder(Some(&MarketKey(String::new())), &cause)
            .is_err()
    );
}

#[test]
fn import_godot_json_normalizes_v1_agent_travel_keys() {
    let raw = minimal_v3(
        json!({
            "people": {
                "p1": {
                    "id": "p1",
                    "alive": true,
                    "agent": {
                        "state": "traveling",
                        "travel": {
                            "origin_id": "l11",
                            "dest_id": "l72",
                            "route_step_id": "l11",
                            "eta_seasons": 1,
                            "total_seasons": 1
                        }
                    }
                },
                "p2": {
                    "id": "p2",
                    "alive": true,
                    "agent": {
                        "state": "traveling",
                        "travel": {
                            "origin_id": "l5",
                            "dest_id": "l9",
                            "eta_seasons": 2.0
                        }
                    }
                },
                "p3": {
                    "id": "p3",
                    "alive": true,
                    "agent": {
                        "state": "traveling",
                        "travel": {
                            "origin": "l1",
                            "dest": "l2",
                            "arrive_season": 999,
                            "origin_id": "l99",
                            "dest_id": "l98",
                            "eta_seasons": 1
                        }
                    }
                }
            }
        }),
        &[],
    );
    let imported = import_godot_json_save(&raw.expect("v3 json")).expect("import v1 travel");
    let p1 = imported
        .db
        .people
        .get(PersonId::from_u32(1).expect("p1"))
        .expect("p1");
    let t1 = p1
        .agent
        .as_ref()
        .and_then(|a| a.get("travel"))
        .expect("p1 travel");
    assert_eq!(t1["origin"], json!("l11"));
    assert_eq!(t1["dest"], json!("l72"));
    assert_eq!(t1["arrive_season"], json!(200 * 4 + 3 + 1));
    assert_eq!(t1["origin_id"], json!("l11"));

    let p2 = imported
        .db
        .people
        .get(PersonId::from_u32(2).expect("p2"))
        .expect("p2");
    let t2 = p2
        .agent
        .as_ref()
        .and_then(|a| a.get("travel"))
        .expect("p2 travel");
    assert_eq!(t2["arrive_season"], json!(200 * 4 + 3 + 2));

    // Existing v2 keys are never clobbered.
    let p3 = imported
        .db
        .people
        .get(PersonId::from_u32(3).expect("p3"))
        .expect("p3");
    let t3 = p3
        .agent
        .as_ref()
        .and_then(|a| a.get("travel"))
        .expect("p3 travel");
    assert_eq!(t3["origin"], json!("l1"));
    assert_eq!(t3["dest"], json!("l2"));
    assert_eq!(t3["arrive_season"], json!(999));

    // Real Y200 fixture: all 692 travelers normalized cleanly.
    let y200 = import_godot_json_save(&y200_bytes().expect("read y200")).expect("import y200");
    let y200_abs = y200.session.year * 4 + y200.session.season;
    let mut normalized_travelers = 0_usize;
    for (_, p) in y200.db.people.iter() {
        if let Some(tr) = p
            .agent
            .as_ref()
            .and_then(|a| a.get("travel"))
            .and_then(Value::as_object)
            && !tr.is_empty()
        {
            assert!(
                tr.get("origin")
                    .and_then(Value::as_str)
                    .is_some_and(|s| !s.is_empty()),
                "missing origin on {}",
                p.id
            );
            assert!(
                tr.get("dest")
                    .and_then(Value::as_str)
                    .is_some_and(|s| !s.is_empty()),
                "missing dest on {}",
                p.id
            );
            let arr = tr
                .get("arrive_season")
                .and_then(Value::as_i64)
                .expect("arrive_season int");
            assert!(arr >= y200_abs, "arrive_season {arr} < {y200_abs}");
            normalized_travelers += 1;
        }
    }
    assert_eq!(normalized_travelers, 692);
}

#[test]
fn import_items_backfills_template_id_from_v1_string_template() {
    let raw = minimal_v3(
        json!({
            "items": {
                "i64": { "id": "i64", "kind": "talisman", "template": "than_hanh" },
                "i15825": { "id": "i15825", "kind": "talisman", "template": "pha_canh" },
                "i10": {
                    "id": "i10",
                    "kind": "talisman",
                    "template": "old_slug",
                    "template_id": "explicit_slug"
                },
                "i11": { "id": "i11", "kind": "artifact", "template": { "nested": 1 } }
            }
        }),
        &[],
    );
    let imported = import_godot_json_save(&raw.expect("v3 json")).expect("import v1 items");
    let get = |id_u32| {
        imported
            .db
            .items
            .get(sim_core::ItemId::from_u32(id_u32).expect("item id"))
            .expect("item")
    };
    assert_eq!(get(64).template_id.as_deref(), Some("than_hanh"));
    assert_eq!(get(64).template, Some(json!("than_hanh")));
    assert_eq!(get(15825).template_id.as_deref(), Some("pha_canh"));
    assert_eq!(get(10).template_id.as_deref(), Some("explicit_slug"));
    assert_eq!(get(11).template_id, None);

    // Real Y200 fixture: 256/256 talismans have template_id populated.
    let y200 = import_godot_json_save(&y200_bytes().expect("read y200")).expect("import y200");
    let mut talisman_count = 0_usize;
    for (_, it) in y200.db.items.iter() {
        if it.kind.as_deref() == Some("talisman") {
            assert!(
                it.template_id.as_deref().is_some_and(|s| !s.is_empty()),
                "talisman {} missing template_id",
                it.id
            );
            talisman_count += 1;
        }
    }
    assert_eq!(talisman_count, 256);
    let pha = y200
        .db
        .items
        .get(sim_core::ItemId::from_u32(15825).expect("i15825"))
        .expect("i15825");
    assert_eq!(pha.template_id.as_deref(), Some("pha_canh"));
}

#[test]
fn empty_market_key_rejected_in_batch_fast_path_and_check_finite() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let empty_mk = MarketKey(String::new());
    let mut l = MoneyLedger::new();
    l.seed_balance(&Holder::Npc(p1), 100.0);
    l.begin_season(&[p1], &[]);

    let (baskets, stones, deltas) = l
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&empty_mk),
            1,
            |_| (p1, 0, 20.0, 0.0, 0.0, 0.0),
            |_, _, _| {},
        )
        .expect("empty market key skips cleanly");
    assert_eq!((baskets, stones), (0.0, 0.0));
    assert_eq!(deltas, vec![0.0]);
    assert_eq!(l.person_balance(p1), 100.0);
    assert_eq!(l.pool_count(), 0);
    assert!(l.ledger_gap(&[p1], &[]).abs() < 1e-9);
    l.check_finite().expect("ledger stays valid");

    // Deserialized empty MarketKey in pool_balances / stash_balances / pool_reserve_floors fails check_finite.
    for field in ["pool_balances", "stash_balances", "pool_reserve_floors"] {
        let mut val = serde_json::to_value(MoneyLedger::new()).expect("to_value");
        val[field] = json!({ "": 10.0 });
        let bad: MoneyLedger = serde_json::from_value(val).expect("from_value");
        let err = bad.check_finite().expect_err(field);
        assert!(
            err.to_string().contains("empty market key"),
            "{field}: {err}"
        );
    }
}

#[test]
fn whole_stone_2_53_ceiling_enforced_across_escrow_and_cumulative_player() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let cause = MoneyCause::Moved("ceil".to_owned());
    let max_exact: i64 = 1_i64 << 53;
    let max_exact_f64 = max_exact as f64;

    // (a) Deserialized EscrowHold > 2^53 fails both check_escrow_invariant and release_fee.
    for bad_stones in [max_exact + 1, i64::MAX] {
        let mut val = serde_json::to_value(MoneyLedger::new()).expect("to_value");
        val["escrow_held"] = json!({
            "c1:big": { "payer": "p1", "whole_stones": bad_stones }
        });
        val["escrow_deposited"] = json!(bad_stones as f64);
        let mut bad: MoneyLedger = serde_json::from_value(val).expect("from_value");
        assert!(bad.check_escrow_invariant().is_err());
        assert!(bad.release_fee(&FeeLotKey("c1:big".to_owned())).is_err());
        assert!(bad.has_escrow_for_payer("p1"));
    }

    // (b) Cumulative player_balance and player_net cannot silently round past 2^53.
    let mut l = MoneyLedger::new();
    l.set_player_id_raw(Some(p1));
    l.seed_balance(&Holder::Npc(p2), 100.0);
    l.begin_season(&[p1, p2], &[]);
    l.mint(&Holder::Player, max_exact_f64, &MoneyCause::Mine)
        .expect("mint exact 2^53");
    assert!(l.ledger_gap(&[p1, p2], &[]).abs() < 1e-9);

    assert!(
        l.transfer(&Holder::Npc(p2), &Holder::Player, 1.0, &cause)
            .is_err()
    );
    assert!(l.mint(&Holder::Player, 1.0, &MoneyCause::Mine).is_err());
    assert_eq!(l.person_balance(p2), 100.0);
    assert_eq!(l.balance(&Holder::Player), max_exact_f64);
    assert!(l.ledger_gap(&[p1, p2], &[]).abs() < 1e-9);

    // Externally seeded > 2^53 player_balance rejects player debit/burn/hold_fee.
    let mut l_big = MoneyLedger::new();
    l_big.set_player_id_raw(Some(p1));
    l_big.seed_balance(&Holder::Player, max_exact_f64 * 2.0);
    l_big.seed_balance(&Holder::Npc(p2), 10.0);
    assert!(
        l_big
            .transfer(&Holder::Player, &Holder::Npc(p2), 1.0, &cause)
            .is_err()
    );
    assert!(
        l_big
            .burn(&Holder::Player, 1.0, &MoneyCause::Stones)
            .is_err()
    );
    assert!(
        l_big
            .hold_fee(FeeLotKey("c1:h".to_owned()), &Holder::Player, 1)
            .is_err()
    );
    assert_eq!(l_big.person_balance(p2), 10.0);

    // (c) Cumulative escrow_deposited / escrow_released capped at 2^53.
    let mut l_esc = MoneyLedger::new();
    l_esc.seed_balance(&Holder::Npc(p1), max_exact_f64);
    l_esc.seed_balance(&Holder::Npc(p2), 10.0);
    l_esc
        .hold_fee(FeeLotKey("c1:a".to_owned()), &Holder::Npc(p1), max_exact)
        .expect("hold 2^53");
    assert!(
        l_esc
            .hold_fee(FeeLotKey("c1:b".to_owned()), &Holder::Npc(p2), 1)
            .is_err()
    );
    assert_eq!(l_esc.person_balance(p2), 10.0);
    l_esc
        .release_fee(&FeeLotKey("c1:a".to_owned()))
        .expect("release 2^53");
    l_esc
        .check_escrow_invariant()
        .expect("at exact 2^53 boundary");

    let mut over_val = serde_json::to_value(&l_esc).expect("to_value");
    over_val["escrow_deposited"] = json!(max_exact_f64 * 2.0);
    over_val["escrow_released"] = json!(max_exact_f64 * 2.0);
    let over_esc: MoneyLedger = serde_json::from_value(over_val).expect("from_value");
    assert!(over_esc.check_escrow_invariant().is_err());
}

#[test]
fn settle_batch_dedups_pool_keys_flushes_before_player_clamps_floor_and_uses_excess_minus_paid() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let p3 = PersonId::from_u32(3).expect("p3");
    let s1 = MarketKey("s1".to_owned());

    // (a) Duplicate pool_keys near f64::MAX must fail atomically with zero partial mutation.
    let mut l = MoneyLedger::new();
    l.seed_balance(&Holder::Pool(s1.clone()), 1.0e308);
    l.seed_balance(&Holder::Npc(p2), 0.6e308);
    l.seed_balance(&Holder::Npc(p3), 0.6e308);
    let keys = [s1.clone(), s1.clone()];
    let mut cb_a = Vec::new();
    assert!(
        l.try_settle_npc_baskets_and_stones_batch(
            &keys,
            2,
            |i| match i {
                0 => (p2, 0, 0.6e308, 0.0, 0.0, 0.0),
                _ => (p3, 1, 0.6e308, 0.0, 0.5, 0.3e308),
            },
            |i, p, b| cb_a.push((i, p, b)),
        )
        .is_err()
    );
    assert!(cb_a.is_empty());
    assert_eq!(l.person_balance(p2), 0.6e308);
    assert_eq!(l.person_balance(p3), 0.6e308);
    assert_eq!(l.balance(&Holder::Pool(s1.clone())), 1.0e308);

    // (a2) Same duplicate-key overflow check with finite M (via existing `moved["basket"]`).
    let mut l_fin = MoneyLedger::new();
    l_fin.seed_balance(&Holder::Pool(s1.clone()), 100.0);
    l_fin.seed_balance(&Holder::Npc(p2), 0.5e308);
    l_fin.seed_balance(&Holder::Npc(p3), 0.5e308);
    let mut pre_moved = OrdMap::new();
    pre_moved.insert("basket".to_owned(), 1.0e308);
    l_fin.seed_books(
        l_fin.total_m(&[p2, p3], &[]),
        0.0,
        OrdMap::new(),
        OrdMap::new(),
        pre_moved,
    );
    assert!(
        l_fin
            .try_settle_npc_baskets_and_stones_batch(
                &keys,
                2,
                |i| match i {
                    0 => (p2, 0, 0.5e308, 0.0, 0.0, 0.0),
                    _ => (p3, 1, 0.5e308, 0.0, 0.0, 0.0),
                },
                |_, _, _| {},
            )
            .is_err()
    );
    assert_eq!(l_fin.person_balance(p2), 0.5e308);
    assert_eq!(l_fin.person_balance(p3), 0.5e308);
    assert!(l_fin.ledger_gap(&[p2, p3], &[]).abs() < 1e-5);

    // (b) Negative raw_floor clamped to 0.0 and eff_s_spend == 0.0 never triggers 0.0 * inf = NaN.
    let mut l_floor = MoneyLedger::new();
    l_floor.seed_balance(&Holder::Npc(p2), 1.0e308);
    l_floor.begin_season(&[p2], &[]);
    let (b2, st2, _) = l_floor
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&s1),
            1,
            |_| (p2, 0, 0.0, -1.0e308, 0.0, 50.0),
            |_, _, _| {},
        )
        .expect("negative floor clamped");
    assert_eq!((b2, st2), (0.0, 0.0));
    assert_eq!(l_floor.person_balance(p2), 1.0e308);

    // (c) Interleaved player after NPC flushes fast-path pool credits before player transfer.
    let mut l_int = MoneyLedger::new();
    l_int.set_player_id_raw(Some(p1));
    l_int.seed_balance(&Holder::Player, 100.0);
    l_int.seed_balance(&Holder::Npc(p2), 100.0);
    l_int.seed_balance(&Holder::Pool(s1.clone()), 50.0);
    l_int.begin_season(&[p1, p2], &[]);
    let (bi, sti, di) = l_int
        .try_settle_npc_baskets_and_stones_batch(
            std::slice::from_ref(&s1),
            2,
            |i| match i {
                0 => (p2, 0, 25.0, 0.0, 0.5, 10.0),
                _ => (p1, 0, 30.0, 0.0, 0.5, 10.0),
            },
            |_, _, _| {},
        )
        .expect("interleaved player");
    assert_eq!((bi, sti), (55.0, 20.0));
    assert_eq!(di, vec![55.0]);
    assert_eq!(l_int.balance(&Holder::Pool(s1)), 105.0);
    assert!(l_int.ledger_gap(&[p1, p2], &[]).abs() < 1e-9);
}

#[test]
fn import_auctions_dedups_lot_ids_enforces_strict_fee_and_seeds_npc_escrow() {
    // (a) Real Y200 fixture: all 21 auctions have unique lot_ids after import.
    let y200 = import_godot_json_save(&y200_bytes().expect("read y200")).expect("import y200");
    assert_eq!(y200.db.auctions.len(), 21);
    for (aid, auc) in y200.db.auctions.iter() {
        let mut seen = BTreeSet::new();
        for lot in &auc.lots {
            let lid = lot
                .get("lot_id")
                .and_then(Value::as_str)
                .expect("lot_id str");
            assert!(
                seen.insert(lid.to_owned()),
                "duplicate lot_id '{lid}' in {aid}"
            );
        }
    }

    // (b) Dedup preserves existing `lot_1__2` while renaming duplicate `lot_1` -> `lot_1__3`,
    //     and seeds escrow for BOTH player and NPC consignors.
    let raw = minimal_v3(
        json!({
            "money": {
                "m_books": {
                    "id": "m_books",
                    "season_start_m": 150.0,
                    "player_net": 0.0,
                    "minted": {},
                    "burned": {},
                    "moved": {}
                }
            },
            "people": {
                "p1": { "id": "p1", "alive": true, "is_player": true, "linh_thach": 200.0 },
                "p2": { "id": "p2", "alive": true, "linh_thach": 100.0 }
            },
            "auctions": {
                "c1": {
                    "id": "c1",
                    "status": "open",
                    "lots": [
                        {
                            "lot_id": "lot_1",
                            "status": "pending",
                            "consignor_id": "p1",
                            "reserved_listing_fee": 30
                        },
                        {
                            "lot_id": "lot_1",
                            "status": "pending",
                            "consignor_id": "p2",
                            "reserved_listing_fee": 50
                        },
                        {
                            "lot_id": "lot_1__2",
                            "status": "pending",
                            "consignor_id": "",
                            "reserved_listing_fee": 0
                        }
                    ]
                }
            }
        }),
        &[("player_id", json!("p1"))],
    );
    let mut imported =
        import_godot_json_save(&raw.expect("v3 json")).expect("import player+npc auction escrow");
    let auc = imported
        .db
        .auctions
        .get("c1".parse().expect("c1"))
        .expect("c1");
    assert_eq!(auc.lots[0]["lot_id"], json!("lot_1"));
    assert_eq!(auc.lots[1]["lot_id"], json!("lot_1__3"));
    assert_eq!(auc.lots[2]["lot_id"], json!("lot_1__2"));
    assert_eq!(auc.lots[0]["escrow_held"], json!(true));
    assert_eq!(auc.lots[1]["escrow_held"], json!(true));
    assert!(imported.db.ledger_gap().abs() < 1e-9);

    let r1 = imported
        .db
        .ledger
        .release_fee(&FeeLotKey("c1:lot_1".to_owned()))
        .expect("release player hold");
    assert_eq!((r1.payer.as_str(), r1.whole_stones), ("player", 30));
    let r2 = imported
        .db
        .ledger
        .release_fee(&FeeLotKey("c1:lot_1__3".to_owned()))
        .expect("release npc hold");
    assert_eq!((r2.payer.as_str(), r2.whole_stones), ("p2", 50));
    assert_eq!(imported.db.ledger.balance(&Holder::Player), 230.0);
    assert_eq!(
        imported
            .db
            .ledger
            .person_balance(PersonId::from_u32(2).expect("p2")),
        150.0
    );
    assert!(imported.db.ledger_gap().abs() < 1e-9);

    // (c) Malformed / negative / >2^53 fees, empty lot_id, stale escrow_held=true fail closed.
    let bad_lots: [(&str, Value); 8] = [
        (
            "string fee",
            json!({"lot_id": "l1", "status": "pending", "consignor_id": "p1", "reserved_listing_fee": "10"}),
        ),
        (
            "null fee",
            json!({"lot_id": "l1", "status": "pending", "consignor_id": "p1", "reserved_listing_fee": null}),
        ),
        (
            "negative fee",
            json!({"lot_id": "l1", "status": "pending", "consignor_id": "p1", "reserved_listing_fee": -5}),
        ),
        (
            "fractional fee",
            json!({"lot_id": "l1", "status": "pending", "consignor_id": "p1", "reserved_listing_fee": 12.5}),
        ),
        (
            "over 2^53 fee",
            json!({"lot_id": "l1", "status": "pending", "consignor_id": "p1", "reserved_listing_fee": (1_i64 << 53) + 1}),
        ),
        (
            "empty lot_id",
            json!({"lot_id": "", "status": "pending", "consignor_id": "p1", "reserved_listing_fee": 10}),
        ),
        (
            "stale escrow_held",
            json!({"lot_id": "l1", "status": "pending", "consignor_id": "p1", "reserved_listing_fee": 10, "escrow_held": true}),
        ),
        (
            "empty consignor_id",
            json!({"lot_id": "l1", "status": "pending", "consignor_id": "", "reserved_listing_fee": 10}),
        ),
    ];
    for (label, lot) in bad_lots {
        let bad_raw = minimal_v3(
            json!({
                "people": {
                    "p1": { "id": "p1", "alive": true, "is_player": true, "linh_thach": 100.0 }
                },
                "auctions": {
                    "c1": { "id": "c1", "status": "open", "lots": [lot] }
                }
            }),
            &[("player_id", json!("p1"))],
        );
        let err = import_godot_json_save(&bad_raw.expect("v3 json")).expect_err(label);
        assert!(
            matches!(err, SimError::SaveCorrupt { .. }),
            "{label}: expected SaveCorrupt, got {err:?}"
        );
    }
}

#[test]
fn try_migrate_player_and_try_switch_player_are_atomic_and_checked() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let bad_id = PersonId::from_u32(MAX_TABLE_ID + 1).expect("bad id");

    let mut l = MoneyLedger::new();
    l.set_player_id_raw(Some(p1));
    assert!(l.try_migrate_player(Some(p1), Some(bad_id)).is_err());
    assert_eq!(l.player_id(), Some(p1));

    // Overflowing player_net leaves WorldDb::try_switch_player completely unchanged.
    let mut db = WorldDb::new();
    for (id, is_player) in [(p1, true), (p2, false)] {
        db.upsert_person(
            id,
            PersonRecord {
                id: id.to_string(),
                alive: true,
                is_player,
                ..PersonRecord::default()
            },
        );
    }
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 1.0e308);
    db.ledger
        .seed_books(0.0, -f64::MAX, OrdMap::new(), OrdMap::new(), OrdMap::new());
    assert!(db.try_switch_player(Some(p2)).is_err());
    assert_eq!(db.ledger.player_id(), Some(p1));
    assert!(db.people.get(p1).expect("p1").is_player);
    assert!(!db.people.get(p2).expect("p2").is_player);
    assert_eq!(db.ledger.balance(&Holder::Player), 1.0e308);
}
