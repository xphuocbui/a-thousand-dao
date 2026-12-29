//! `T-040` Round 2 (`RC3A-01`) transactional rollback & Formula H conservation tests for
//! [`sim_story::succession::try_settle_heir_estate_ex`].

use serde_json::{Value, json};
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{ItemRecord, MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::succession::{settle_heir_estate_ex, try_settle_heir_estate_ex};

const TWO_53: f64 = (1_i64 << 53) as f64;

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or_else(|| unreachable!("valid pid"))
}

fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).unwrap_or_else(|| unreachable!("valid iid"))
}

fn make_estate_world(
    old_purse: f64,
    heir_purse: f64,
    pool_bal: f64,
    with_beasts_and_colonies: bool,
) -> (WorldDb, PersonId, PersonId, PersonId, ItemId) {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_raw(1).unwrap_or_else(|| unreachable!("r1"));
    let l1 = PlaceId::from_raw(1).unwrap_or_else(|| unreachable!("l1"));
    let s1 = SectId::from_raw(1).unwrap_or_else(|| unreachable!("s1"));
    let old_pid = pid(1);
    let heir_pid = pid(2);
    let beast_pid = pid(3);
    let heirloom_id = iid(10);

    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            ..RegionRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            region_id: Some("r1".to_owned()),
            sect_id: Some("s1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    let mut m_fields = OrdMap::new();
    m_fields.insert("id".to_owned(), json!("mk:s1"));
    m_fields.insert("sect_id".to_owned(), json!("s1"));
    m_fields.insert("regions".to_owned(), json!({"r1": {"acc": 1.0}}));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: m_fields,
        },
    );

    let mut old_rec = PersonRecord {
        id: "p1".to_owned(),
        name: "Predecessor".to_owned(),
        alive: false,
        is_player: true,
        realm_index: 2,
        location_id: Some("l1".to_owned()),
        equipped: Some(json!({"weapon": "i10"})),
        ..PersonRecord::default()
    };
    if with_beasts_and_colonies {
        old_rec.beasts = vec![json!("p3")];
        old_rec.insect_colonies = Some(json!([{"species": "kim_tam", "tier": 2, "count": 40}]));
    }
    db.upsert_person(old_pid, old_rec);

    db.upsert_person(
        heir_pid,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Heir".to_owned(),
            alive: true,
            is_player: false,
            realm_index: 1,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );

    if with_beasts_and_colonies {
        db.upsert_person(
            beast_pid,
            PersonRecord {
                id: "p3".to_owned(),
                name: "Azure Wolf".to_owned(),
                alive: true,
                is_beast: true,
                realm_index: 1,
                owner_id: Some("p1".to_owned()),
                location_id: Some("l1".to_owned()),
                active_in_combat: Some(true),
                ..PersonRecord::default()
            },
        );
    }

    db.upsert_item(
        heirloom_id,
        ItemRecord {
            id: "i10".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            named: Some("sword_heirloom".to_owned()),
            rarity: Some(3),
            value: Some(800.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let mut esc = OrdMap::new();
    esc.insert("id".to_owned(), json!("w_succession_escrow"));
    esc.insert("ascension_heirlooms".to_owned(), json!(["i10"]));
    db.world
        .extras
        .insert("w_succession_escrow".to_owned(), esc);

    db.ledger.set_player_id_raw(Some(old_pid));
    db.ledger.seed_balance(&Holder::Player, old_purse);
    db.ledger.seed_balance(&Holder::Npc(heir_pid), heir_purse);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), pool_bal);
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);

    (db, old_pid, heir_pid, beast_pid, heirloom_id)
}

#[test]
fn rc3a_01_path_4a_try_switch_player_failure_rolls_back_beasts_colonies_items_and_escrow() {
    let (mut db, old_pid, heir_pid, beast_pid, heirloom_id) =
        make_estate_world(0.0, 25.0, 1_000.0, true);
    // Pin `player_net` at `2^53` so Steps 1 & 3 mutate items, escrow, beasts, and colonies,
    // and then Step 4a `try_switch_player(Some(heir_pid))` fails on `player_net + 25.0 > 2^53`.
    db.ledger.seed_books(
        db.ledger.season_start_m(),
        TWO_53,
        OrdMap::new(),
        OrdMap::new(),
        OrdMap::new(),
    );
    let before_json = serde_json::to_value(&db).expect("serialize before");
    let gap_before = db.ledger_gap();

    let err = try_settle_heir_estate_ex(&mut db, old_pid, heir_pid, false)
        .expect_err("Path 4a try_switch_player error must fail closed");
    assert!(!err.to_string().is_empty());

    assert_eq!(
        serde_json::to_value(&db).expect("serialize after"),
        before_json,
        "Path 4a failure must roll back WorldDb bit-for-bit"
    );
    assert_eq!(db.ledger.player_id(), Some(old_pid));
    let old = db.people.get(old_pid).expect("old");
    assert!(old.is_player);
    assert_eq!(old.beasts, vec![json!("p3")]);
    assert!(old.insect_colonies.is_some());
    assert_eq!(
        db.people.get(beast_pid).expect("beast").owner_id.as_deref(),
        Some("p1")
    );
    assert_eq!(
        db.items.get(heirloom_id).expect("item").owner_id.as_deref(),
        Some("p1")
    );
    assert!(db.world.extras.contains_key("w_succession_escrow"));
    assert!((db.ledger_gap() - gap_before).abs() < 1e-9);
}

#[test]
fn rc3a_01_path_4b_post_switch_fractional_settle_failure_prevents_split_brain() {
    // Seed heir with fractional purse (50.60) and pool at 2^53 so `try_switch_player` succeeds
    // and Step 4b `settle_player_fractional_remainder` fails on pool precision absorption.
    let (mut db, old_pid, heir_pid, beast_pid, heirloom_id) =
        make_estate_world(0.0, 50.60, TWO_53, true);
    let before_json = serde_json::to_value(&db).expect("serialize before");

    let err = try_settle_heir_estate_ex(&mut db, old_pid, heir_pid, false)
        .expect_err("Path 4b fractional-remainder failure must fail closed");
    assert!(!err.to_string().is_empty());

    assert_eq!(
        serde_json::to_value(&db).expect("serialize after"),
        before_json,
        "Path 4b failure must roll back WorldDb completely (zero split-brain!)"
    );
    assert_eq!(db.ledger.player_id(), Some(old_pid));
    assert!(db.people.get(old_pid).expect("old").is_player);
    assert!(!db.people.get(heir_pid).expect("heir").is_player);
    assert_eq!(
        db.people.get(old_pid).expect("old").beasts,
        vec![json!("p3")]
    );
    assert!(
        db.people
            .get(old_pid)
            .expect("old")
            .insect_colonies
            .is_some()
    );
    assert_eq!(
        db.people.get(beast_pid).expect("beast").owner_id.as_deref(),
        Some("p1")
    );
    assert_eq!(
        db.items.get(heirloom_id).expect("item").owner_id.as_deref(),
        Some("p1")
    );
    db.audit().expect("rolled back db must pass full audit");
    assert!(db.ledger_gap().abs() < 1e-6);

    // Legacy wrapper `settle_heir_estate_ex` must also roll back cleanly and report switch_error.
    let out = settle_heir_estate_ex(&mut db, old_pid, heir_pid, false);
    assert!(out.switch_error.is_some());
    assert_eq!(db.ledger.player_id(), Some(old_pid));
    assert_eq!(
        serde_json::to_value(&db).expect("serialize after legacy"),
        before_json
    );
}

#[test]
fn rc3a_01_path_2b_estate_tax_transfer_overflow_fails_atomically() {
    // Pool at 2^53 with odd tax (`502 * 0.5 = 251`) causes Step 2 `estate_tax` transfer to fail
    // IEEE-754 precision check (`2^53 + 251` loses 1.0 ULP) instead of silently stranding stones.
    let (mut db, old_pid, heir_pid, _, _) = make_estate_world(502.0, 20.0, TWO_53, true);
    let before_json = serde_json::to_value(&db).expect("serialize before");

    let err = try_settle_heir_estate_ex(&mut db, old_pid, heir_pid, false)
        .expect_err("Path 2b estate_tax overflow must fail closed");
    assert!(!err.to_string().is_empty());
    assert_eq!(
        serde_json::to_value(&db).expect("serialize after"),
        before_json
    );
    assert_eq!(db.ledger.player_id(), Some(old_pid));
    assert_eq!(db.ledger.balance(&Holder::Player), 502.0);
    db.audit().expect("audit clean after Path 2b rollback");
}

#[test]
fn rc3a_01_randomized_60_case_estate_conservation_and_rollback_property() {
    let mut rng = GodotPcg32::from_seed(0x0040_E57A_0001);
    for case in 0..60_usize {
        let old_purse = f64::from(rng.randi_range(0, 5_000));
        let heir_whole = f64::from(rng.randi_range(0, 2_000));
        let frac_dust = f64::from(rng.randi_range(0, 99)) / 100.0;
        let heir_purse = heir_whole + frac_dust;
        let induce_overflow = case % 3 == 2;
        let pool_bal = if induce_overflow {
            TWO_53
        } else {
            f64::from(rng.randi_range(100, 10_000))
        };
        let with_bc = case % 2 == 0;

        let (mut db, old_pid, heir_pid, _, _) =
            make_estate_world(old_purse, heir_purse, pool_bal, with_bc);
        let before_json: Value = serde_json::to_value(&db).expect("snap");
        let res = try_settle_heir_estate_ex(&mut db, old_pid, heir_pid, false);

        match res {
            Ok(_) => {
                assert_eq!(db.ledger.player_id(), Some(heir_pid), "case {case}");
                assert!(
                    db.ledger.balance(&Holder::Npc(old_pid)).abs() < 1e-9,
                    "case {case}: dead_non_player_lt_nz must be 0"
                );
                let pb = db.ledger.balance(&Holder::Player);
                assert!(
                    (pb - pb.floor()).abs() < 1e-9,
                    "case {case}: promoted player must hold whole stones, got {pb}"
                );
                assert!(
                    db.ledger_gap().abs() < 1e-5,
                    "case {case}: Formula H gap={}",
                    db.ledger_gap()
                );
                db.audit()
                    .unwrap_or_else(|e| panic!("case {case}: audit failed: {e}"));
            }
            Err(_) => {
                assert_eq!(
                    serde_json::to_value(&db).expect("after err"),
                    before_json,
                    "case {case}: Err must roll back WorldDb bit-for-bit"
                );
                assert!(
                    db.ledger_gap().abs() < 1e-5,
                    "case {case}: Formula H gap shifted on rollback"
                );
            }
        }
    }
}
