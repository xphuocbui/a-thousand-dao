//! `T-123` (`RC-115`, `RC-117`): Actual `rmp_serde` positional arity tests for all 17
//! `skip_serializing_if` record structs & `PersonRecord` (`0..=176`), `MoneyLedger` `-0.0`/NaN/Inf
//! invariants, and `SessionState::validate()` on direct & v1 Godot JSON import paths.

use std::fmt;

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{MAX_TABLE_ID, OrdMap, PersonId, SectId, gmath};
use sim_data::{
    AuctionRecord, BtFateRecord, EventFlagRecord, EventFollowupRecord, EventRecord,
    EventStoryRecord, GreatProjectRecord, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    QuestBoardRecord, RatingRecord, RegionRecord, SectRecord, StandingRecord, TieRecord,
    WorldNamedRecords,
};
use sim_state::{
    Holder, MarketKey, MoneyCause, MoneyLedger, RatingPanelRecord, RatingPanelResult, SessionState,
    import_godot_json_save,
};

/// Reads the top-level MessagePack array length from positional `rmp_serde::encode::to_vec` bytes.
#[cfg(test)]
fn msgpack_array_len(bytes: &[u8]) -> usize {
    assert!(!bytes.is_empty(), "empty msgpack buffer");
    match bytes[0] {
        0x90..=0x9f => usize::from(bytes[0] & 0x0f),
        0xdc => usize::from(u16::from_be_bytes([bytes[1], bytes[2]])),
        0xdd => u32::from_be_bytes([bytes[1], bytes[2], bytes[3], bytes[4]]) as usize,
        other => panic!("expected msgpack array marker, got 0x{other:02x}"),
    }
}

#[cfg(test)]
fn check_rmp_arity<T>(name: &str, empty: &T, populated: &T)
where
    T: Serialize + for<'de> Deserialize<'de> + PartialEq + fmt::Debug,
{
    let raw_empty = rmp_serde::encode::to_vec(empty).expect("rmp encode empty");
    let raw_pop = rmp_serde::encode::to_vec(populated).expect("rmp encode populated");
    let len_empty = msgpack_array_len(&raw_empty);
    let len_pop = msgpack_array_len(&raw_pop);
    assert_eq!(
        len_pop,
        len_empty + 1,
        "{name}: rmp_serde positional arity populated ({len_pop}) != empty ({len_empty}) + 1"
    );
    let dec_empty: T = rmp_serde::decode::from_slice(&raw_empty).expect("rmp decode empty");
    let dec_pop: T = rmp_serde::decode::from_slice(&raw_pop).expect("rmp decode populated");
    assert_eq!(&dec_empty, empty, "{name} rmp empty roundtrip");
    assert_eq!(&dec_pop, populated, "{name} rmp populated roundtrip");
}

fn sample_extras() -> OrdMap<String, Value> {
    let mut extras = OrdMap::new();
    extras.insert("probe".to_owned(), json!(7));
    extras
}

#[test]
fn real_rmp_serde_positional_arity_all_17_structs_and_person_177() {
    macro_rules! check_extras {
        ($ty:ty, $id:expr) => {{
            let mut empty = <$ty>::default();
            empty.id = $id.to_owned();
            let mut pop = empty.clone();
            pop.extras = sample_extras();
            check_rmp_arity(stringify!($ty), &empty, &pop);
        }};
    }

    check_extras!(ItemRecord, "i1");
    check_extras!(SectRecord, "s1");
    check_extras!(ProvinceRecord, "v1");
    check_extras!(PlaceRecord, "l1");
    check_extras!(RegionRecord, "r1");
    check_extras!(TieRecord, "t1");
    check_extras!(EventRecord, "e1");
    check_extras!(AuctionRecord, "c1");
    check_extras!(RatingRecord, "p1");
    check_extras!(StandingRecord, "s1:p1");
    check_extras!(GreatProjectRecord, "l1");
    check_extras!(EventFlagRecord, "flag:x");
    check_extras!(EventFollowupRecord, "u1");
    check_extras!(EventStoryRecord, "a1");
    check_extras!(QuestBoardRecord, "l1");

    // 16: BtFateRecord (`authored: Option<bool>`)
    check_rmp_arity(
        "BtFateRecord",
        &BtFateRecord {
            realm: Some(2),
            ok: Some(true),
            authored: None,
        },
        &BtFateRecord {
            realm: Some(2),
            ok: Some(true),
            authored: Some(true),
        },
    );

    // 17: WorldNamedRecords (`extras`)
    let wn_empty = WorldNamedRecords::default();
    let mut wn_pop = WorldNamedRecords::default();
    let mut row = OrdMap::new();
    row.insert("id".to_owned(), json!("w_x"));
    wn_pop.extras.insert("w_x".to_owned(), row);
    check_rmp_arity("WorldNamedRecords", &wn_empty, &wn_pop);

    // PersonRecord: ALWAYS 177 positional slots (0..=176), whether extras is empty or populated.
    let p_empty = PersonRecord::default();
    let p_pop = PersonRecord {
        id: "p99".to_owned(),
        name: "Hàn Lập".to_owned(),
        alive: true,
        tree_nodes: vec![3, 1024],
        bt_fate: Some(BtFateRecord {
            realm: Some(4),
            ok: Some(true),
            authored: Some(true),
        }),
        extras: sample_extras(),
        signature_forged_item_name: Some("Thanh Trúc Phong Vân Kiếm".to_owned()),
        ..PersonRecord::default()
    };
    let raw_pe = rmp_serde::encode::to_vec(&p_empty).expect("rmp person empty");
    let raw_pp = rmp_serde::encode::to_vec(&p_pop).expect("rmp person pop");
    assert_eq!(msgpack_array_len(&raw_pe), 177);
    assert_eq!(msgpack_array_len(&raw_pp), 177);
    assert_eq!(
        rmp_serde::decode::from_slice::<PersonRecord>(&raw_pp).expect("decode p_pop"),
        p_pop
    );
}

#[test]
fn money_ledger_normalizes_neg_zero_and_rejects_nan_inf_preserving_conservation() {
    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    let s1 = SectId::from_u32(1).expect("s1");
    let mk = MarketKey("s1".to_owned());

    let mut l = MoneyLedger::new();
    l.set_player_id_raw(Some(p1));
    l.seed_balance(&Holder::Player, -0.0);
    l.seed_balance(&Holder::Npc(p2), -0.0);
    l.seed_balance(&Holder::Sect(s1), -0.0);
    l.seed_balance(&Holder::Pool(mk.clone()), -0.0);
    l.seed_balance(&Holder::Stash(mk.clone()), -0.0);
    l.set_pool_reserve_floor(mk.clone(), -0.0);

    let mut neg_map = OrdMap::new();
    neg_map.insert("mine".to_owned(), -0.0);
    l.seed_books(-0.0, -0.0, neg_map.clone(), neg_map.clone(), neg_map);
    let mut stip = OrdMap::new();
    stip.insert("s1".to_owned(), -0.0);
    l.seed_stipends(stip);

    assert_eq!(l.balance(&Holder::Player).to_bits(), 0.0_f64.to_bits());
    assert_eq!(l.balance(&Holder::Npc(p2)).to_bits(), 0.0_f64.to_bits());
    assert_eq!(l.balance(&Holder::Sect(s1)).to_bits(), 0.0_f64.to_bits());
    assert_eq!(
        l.balance(&Holder::Pool(mk.clone())).to_bits(),
        0.0_f64.to_bits()
    );
    assert_eq!(
        l.balance(&Holder::Stash(mk.clone())).to_bits(),
        0.0_f64.to_bits()
    );
    assert_eq!(l.pool_reserve_floor(&mk).to_bits(), 0.0_f64.to_bits());
    assert_eq!(l.season_start_m().to_bits(), 0.0_f64.to_bits());
    assert_eq!(l.player_net().to_bits(), 0.0_f64.to_bits());
    assert_eq!(
        l.stipends_by_sect().get("s1").copied().unwrap().to_bits(),
        0.0_f64.to_bits()
    );

    // Reject NaN / ±Inf cleanly across transfer, mint, burn, try_seed_balance.
    for bad in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY, -1.0] {
        assert!(l.try_seed_balance(&Holder::Npc(p2), bad).is_err());
        assert!(l.mint(&Holder::Npc(p2), bad, &MoneyCause::Mine).is_err());
        assert!(l.burn(&Holder::Npc(p2), bad, &MoneyCause::Abode).is_err());
        assert!(
            l.transfer(
                &Holder::Npc(p2),
                &Holder::Sect(s1),
                bad,
                &MoneyCause::Moved("x".to_owned()),
            )
            .is_err()
        );
    }

    // Conservation holds across normal mint/transfer/burn and gmath clamps.
    l.begin_season(&[p1, p2], &[s1]);
    l.mint(&Holder::Sect(s1), 100.0, &MoneyCause::Mine)
        .expect("mint");
    l.transfer(
        &Holder::Sect(s1),
        &Holder::Player,
        40.0,
        &MoneyCause::Moved("stipend".to_owned()),
    )
    .expect("transfer");
    l.burn(&Holder::Player, 40.0, &MoneyCause::Stones)
        .expect("burn");
    assert_eq!(l.balance(&Holder::Player).to_bits(), 0.0_f64.to_bits());
    assert!(l.ledger_gap(&[p1, p2], &[s1]).abs() < 1e-12);
    assert_eq!(
        gmath::clamp_f64(f64::NAN, -0.0, 5.0).to_bits(),
        0.0_f64.to_bits()
    );
    l.check_finite().expect("ledger finite");
}

#[cfg(test)]
fn minimal_v1_json_save(overrides: serde_json::Map<String, Value>) -> Vec<u8> {
    let mut root = json!({
        "version": 3,
        "seed": "11",
        "rng_state": "42",
        "rng_seed": "11",
        "year": 1200,
        "season": 0,
        "player_id": "",
        "playthrough_mode": "observer",
        "playthrough_status": "observer",
        "season_time_used": 0.0,
        "db": {
            "tables": {
                "people": {},
                "items": {},
                "sects": {},
                "places": {},
                "regions": {},
                "provinces": {},
                "ties": {},
                "events": {},
                "auctions": {},
                "ratings": {},
                "standing": {},
                "markets": {},
                "great_projects": {},
                "event_flags": {},
                "event_followups": {},
                "event_stories": {},
                "event_meta": {},
                "quests": {},
                "quest_boards": {},
                "quest_meta": {},
                "money": {},
                "world": {}
            }
        }
    });
    let obj = root.as_object_mut().expect("root object");
    for (k, v) in overrides {
        obj.insert(k, v);
    }
    serde_json::to_vec(&root).expect("serialize v1 save")
}

#[test]
fn session_state_validate_rejects_corrupt_states_and_preserves_valid_imports() {
    SessionState::default().validate().expect("default valid");

    // Valid minimal v1 import succeeds and normalizes -0.0.
    let mut neg_ov = serde_json::Map::new();
    neg_ov.insert("season_time_used".to_owned(), json!(-0.0));
    let imported =
        import_godot_json_save(&minimal_v1_json_save(neg_ov)).expect("valid minimal v1 save");
    assert_eq!(
        imported.session.season_time_used.to_bits(),
        0.0_f64.to_bits()
    );

    // Corrupt direct SessionState checks:
    type SessionMutator<'a> = (&'a str, Box<dyn Fn(&mut SessionState)>);
    let cases: Vec<SessionMutator<'_>> = vec![
        ("bad_season_neg", Box::new(|s| s.season = -1)),
        ("bad_season_hi", Box::new(|s| s.season = 4)),
        ("bad_year_neg", Box::new(|s| s.year = -5)),
        ("bad_year_overflow", Box::new(|s| s.year = i64::MAX)),
        ("bad_version_neg", Box::new(|s| s.version = -1)),
        ("bad_seed", Box::new(|s| s.seed = "not_u64".to_owned())),
        (
            "bad_rng_state",
            Box::new(|s| s.rng_state = "nan_rng".to_owned()),
        ),
        (
            "bad_player_id",
            Box::new(|s| s.player_id = "bad_pid".to_owned()),
        ),
        (
            "oob_player_id",
            Box::new(|s| s.player_id = format!("p{}", u64::from(MAX_TABLE_ID) + 1)),
        ),
        (
            "nan_season_time",
            Box::new(|s| s.season_time_used = f64::NAN),
        ),
        ("neg_season_time", Box::new(|s| s.season_time_used = -0.25)),
        ("neg_karma", Box::new(|s| s.karma = -1)),
        (
            "unknown_mode",
            Box::new(|s| s.playthrough_mode = "hacked_mode".to_owned()),
        ),
        (
            "unknown_status",
            Box::new(|s| s.playthrough_status = "corrupt_status".to_owned()),
        ),
        (
            "neg_rating_budget",
            Box::new(|s| s.rating_pending.budget = -10),
        ),
        (
            "nan_rating_panel_base",
            Box::new(|s| {
                s.rating_current.panels.push(RatingPanelRecord {
                    id: "p1".to_owned(),
                    result: RatingPanelResult {
                        base: Some(f64::NAN),
                        ..RatingPanelResult::default()
                    },
                    ..RatingPanelRecord::default()
                });
            }),
        ),
        (
            "inf_rating_pair_score",
            Box::new(|s| {
                s.rating_current.pairs.push((
                    "p1".to_owned(),
                    "p2".to_owned(),
                    0,
                    "duel".to_owned(),
                    f64::INFINITY,
                    "1".to_owned(),
                ));
            }),
        ),
    ];
    for (label, mutate) in cases {
        let mut s = SessionState::default();
        mutate(&mut s);
        assert!(s.validate().is_err(), "expected validate() Err for {label}");
    }

    // Corrupt v1 JSON imports rejected by SessionState::validate().
    for (k, v) in [
        ("seed", json!("bad_seed")),
        ("karma", json!(-5)),
        ("playthrough_mode", json!("invalid_mode")),
        ("playthrough_status", json!("invalid_status")),
        ("season_time_used", json!(-0.5)),
        ("year", json!(-10)),
    ] {
        let mut ov = serde_json::Map::new();
        ov.insert(k.to_owned(), v);
        assert!(
            import_godot_json_save(&minimal_v1_json_save(ov)).is_err(),
            "import_godot_json_save must reject corrupt {k}"
        );
    }
}

#[test]
fn world_db_remove_place_guards_residents_items_and_advances_tile_epoch() {
    use sim_core::{ItemId, PlaceId};
    use sim_state::WorldDb;

    let mut db = WorldDb::new();
    let l10 = PlaceId::from_u32(10).expect("l10");
    let p1 = PersonId::from_u32(1).expect("p1");
    let i1 = ItemId::from_u32(1).expect("i1");

    db.upsert_place(
        l10,
        PlaceRecord {
            id: "l10".to_owned(),
            name: "Ruined Cave".to_owned(),
            tile: Some(json!([5, 5])),
            ..PlaceRecord::default()
        },
    );
    let ep0 = db.places_tile_epoch();

    // 1. Living resident at `l10` blocks deletion with unchanged tile epoch.
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            location_id: Some("l10".to_owned()),
            ..PersonRecord::default()
        },
    );
    assert!(db.remove_place(l10).is_err());
    assert_eq!(db.places_tile_epoch(), ep0);
    assert!(db.places.get(l10).is_some());

    // 2. Move resident away; item directly owned by `"l10"` still blocks deletion.
    db.set_person_location(p1, None).expect("move p1 away");
    db.upsert_item(
        i1,
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("l10".to_owned()),
            ..ItemRecord::default()
        },
    );
    assert!(db.remove_place(l10).is_err());
    assert_eq!(db.places_tile_epoch(), ep0);
    assert!(db.places.get(l10).is_some());

    // 3. Remove item -> `remove_place` succeeds, removes row, and bumps `places_tile_epoch` +1.
    let _ = db.remove_item(i1);
    let removed = db.remove_place(l10).expect("remove_place ok");
    assert!(removed.is_some());
    assert!(db.places.get(l10).is_none());
    assert_eq!(db.places_tile_epoch(), ep0 + 1);

    // 4. Second call on missing place returns `Ok(None)` without bumping epoch.
    assert!(db.remove_place(l10).expect("idempotent none").is_none());
    assert_eq!(db.places_tile_epoch(), ep0 + 1);
    db.audit().expect("audit clean after remove_place");
}
