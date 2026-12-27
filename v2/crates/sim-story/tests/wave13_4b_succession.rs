//! Wave 13 Lane 4B mandatory regression tests — Succession (`RC6-04-P0-08`, `P1-16`, `P1-35`,
//! `P1-36`, `P2-20`).

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{ItemRecord, MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::succession::{inherit_abode, settle_heir_estate, settle_heir_estate_ex};

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

trait MustExt<T> {
    fn must(self, msg: &str) -> Res<T>;
}

impl<T> MustExt<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.into())
    }
}

impl<T, E: std::error::Error + 'static> MustExt<T> for Result<T, E> {
    fn must(self, _msg: &str) -> Res<T> {
        self.map_err(Into::into)
    }
}

fn make_succession_world() -> Res<(WorldDb, PersonId, PersonId, PlaceId, PlaceId)> {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).must("r1")?;
    let s1 = SectId::from_u32(1).must("s1")?;
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let l2 = PlaceId::from_u32(2).must("l2")?;
    let old_pid = PersonId::from_u32(1).must("old_pid")?;
    let heir_pid = PersonId::from_u32(2).must("heir_pid")?;

    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Đông Hải".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Thanh Vân".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Vân Sơn".to_owned(),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            qi: Some(json!({ "abode": { "grade": 3, "owner": "p1", "state": "active" } })),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Bạch Lộ Trấn".to_owned(),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            ..PlaceRecord::default()
        },
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: OrdMap::new(),
        },
    );
    db.upsert_person(
        old_pid,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Tiên Nhân".to_owned(),
            alive: true,
            is_player: true,
            age: 180.0,
            realm_index: 2,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            abode_grade: Some(3),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        heir_pid,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Hậu Duệ".to_owned(),
            alive: true,
            age: 22.0,
            realm_index: 1,
            parent_id: Some("p1".to_owned()),
            location_id: Some("l2".to_owned()),
            abode_grade: Some(0),
            // `RC16-4B-P2-09`: canonical `beast_slots_total` uses `than_hon` (`1 + floor(40/40) = 2`).
            thien_phu: Some(sim_data::ThienPhuRecord {
                than_hon: 40.0,
                ..sim_data::ThienPhuRecord::default()
            }),
            ..PersonRecord::default()
        },
    );

    db.ledger.set_player_id_raw(Some(old_pid));
    db.ledger.seed_balance(&Holder::Player, 4_000.0);
    db.ledger.seed_balance(&Holder::Npc(heir_pid), 100.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 5_000.0);
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    let sects: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &sects);
    Ok((db, old_pid, heir_pid, l1, l2))
}

#[test]
fn w13_4b_succession_beast_transfer_keeps_by_place_audit_clean() -> Res {
    let (mut db, old_pid, heir_pid, l1, l2) = make_succession_world()?;
    let b1 = PersonId::from_u32(10).must("b1")?;
    let b2 = PersonId::from_u32(11).must("b2")?;
    // b1 is listed in `old.beasts`, b2 is an owned stray beast NOT in `old.beasts` (`RC6-04-P2-20`).
    db.upsert_person(
        b1,
        PersonRecord {
            id: "p10".to_owned(),
            name: "Thanh Loan".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some("p1".to_owned()),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        b2,
        PersonRecord {
            id: "p11".to_owned(),
            name: "Bạch Hổ".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some("p1".to_owned()),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.people
        .get_mut(old_pid)
        .must("old")?
        .beasts
        .push(json!("p10"));

    // Both listed (`old.beasts`) and stray owned beasts (`RC6-04-P2-20`) transfer cleanly.
    let _res = settle_heir_estate(&mut db, old_pid, heir_pid);
    assert_eq!(
        db.people.get(b1).and_then(|b| b.owner_id.as_deref()),
        Some("p2")
    );
    assert_eq!(
        db.people.get(b2).and_then(|b| b.owner_id.as_deref()),
        Some("p2")
    );
    assert_eq!(
        db.people.get(b1).and_then(|b| b.location_id.as_deref()),
        Some("l2")
    );
    assert_eq!(
        db.people.get(b2).and_then(|b| b.location_id.as_deref()),
        Some("l2")
    );
    assert!(!db.by_place(l1).contains(&b1));
    assert!(db.by_place(l2).contains(&b1));
    assert!(db.by_place(l2).contains(&b2));
    assert!(
        db.audit().is_ok(),
        "WorldDb by_place/by_province audit must stay clean after beast transfer"
    );
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_succession_planted_herbs_both_orders_and_destroyed_year() -> Res {
    // Order A & B: `settle_heir_estate_ex` -> `inherit_abode` AND `inherit_abode` -> `settle_heir_estate_ex`.
    // Grade 3 -> inherited grade 2; heir_realm=1 -> `max_plots = 1 + 1 + 2 = 4`.
    // Plant 6 herbs: 4 must inherit under grade-2 cap in BOTH orders, and 2 overflow marked lost=true!
    let run_case = |inherit_first: bool| -> Res {
        let (mut db, old_pid, heir_pid, _l1, _l2) = make_succession_world()?;
        let mut herb_ids = Vec::new();
        for i in 0..6 {
            let iid = ItemId::from_raw(db.alloc_id("items")).must("iid")?;
            db.upsert_item(
                iid,
                ItemRecord {
                    id: iid.to_string(),
                    owner_id: Some("p1".to_owned()),
                    kind: Some("herb".to_owned()),
                    plot: Some(json!(i)),
                    rarity: Some(2),
                    value: Some(50.0 + i as f64),
                    ..ItemRecord::default()
                },
            );
            herb_ids.push(iid);
        }
        // Historical destroyed item must NOT be stripped/disposed.
        let hist_id = ItemId::from_raw(db.alloc_id("items")).must("hist_id")?;
        let mut hist_extras = OrdMap::new();
        hist_extras.insert("destroyed_year".to_owned(), json!(1180));
        db.upsert_item(
            hist_id,
            ItemRecord {
                id: hist_id.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("artifact".to_owned()),
                rarity: Some(1),
                value: Some(25.0),
                extras: hist_extras,
                ..ItemRecord::default()
            },
        );

        let (grade_out, _settlement) = if inherit_first {
            let g = inherit_abode(&mut db, old_pid, heir_pid);
            let s = settle_heir_estate_ex(&mut db, old_pid, heir_pid, true);
            (g, s)
        } else {
            let s = settle_heir_estate_ex(&mut db, old_pid, heir_pid, true);
            let g = inherit_abode(&mut db, old_pid, heir_pid);
            (g, s)
        };
        assert_eq!(grade_out, 2, "grade 3 abode inherits at grade 2");
        let moved_count = herb_ids
            .iter()
            .filter(|&&id| db.items.get(id).and_then(|it| it.owner_id.as_deref()) == Some("p2"))
            .count();
        let lost_count = herb_ids
            .iter()
            .filter(|&&id| db.items.get(id).and_then(|it| it.lost) == Some(true))
            .count();
        assert_eq!(
            moved_count, 3,
            "both orders must keep exactly 3 planted herbs under field_plots base_plots=3 cap (inherit_first={inherit_first})"
        );
        assert_eq!(
            lost_count, 3,
            "overflow planted herbs must be marked lost=true"
        );

        let hist = db.items.get(hist_id).must("historical item retained")?;
        assert_eq!(
            hist.extras.get("destroyed_year").and_then(Value::as_i64),
            Some(1180)
        );
        assert_ne!(
            hist.lost,
            Some(true),
            "historical destroyed_year item must be skipped by disposal loop"
        );
        assert!(db.audit().is_ok());
        assert!(db.ledger_gap().abs() < 1e-5);
        Ok(())
    };

    run_case(false)?;
    run_case(true)?;
    Ok(())
}

#[test]
fn w13_4b_succession_protects_equip_slots_as_heirlooms() -> Res {
    let (mut db, old_pid, heir_pid, _l1, _l2) = make_succession_world()?;
    let mut eq_ids = Vec::new();
    for (slot_idx, slot) in ["weapon", "armor", "accessory"].iter().enumerate() {
        let iid = ItemId::from_raw(db.alloc_id("items")).must("iid")?;
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("artifact".to_owned()),
                rarity: Some(1),
                value: Some(10.0 + slot_idx as f64),
                ..ItemRecord::default()
            },
        );
        db.people
            .get_mut(old_pid)
            .must("old")?
            .equip_slots
            .get_or_insert_with(OrdMap::new)
            .insert((*slot).to_owned(), iid.to_string());
        eq_ids.push(iid);
    }
    // Add 5 higher-value unequipped non-named items that would crowd out heirlooms if equip_slots were ignored.
    for i in 0..5 {
        let iid = ItemId::from_raw(db.alloc_id("items")).must("misc")?;
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("artifact".to_owned()),
                rarity: Some(3),
                value: Some(900.0 + i as f64),
                ..ItemRecord::default()
            },
        );
    }

    let res = settle_heir_estate(&mut db, old_pid, heir_pid);
    assert_eq!(res.heirlooms_moved, 3);
    for id in eq_ids {
        assert_eq!(
            db.items.get(id).and_then(|it| it.owner_id.as_deref()),
            Some("p2"),
            "item equipped solely in p.equip_slots must inherit as priority-1 heirloom"
        );
    }
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_inherit_abode_verifies_place_owner() -> Res {
    let (mut db, old_pid, heir_pid, l1, _l2) = make_succession_world()?;
    // Place l1 abode is actually owned by another NPC `p99`!
    db.places.get_mut(l1).must("l1")?.qi =
        Some(json!({ "abode": { "grade": 3, "owner": "p99", "state": "active" } }));

    let grade = inherit_abode(&mut db, old_pid, heir_pid);
    assert_eq!(
        grade, 0,
        "must refuse inheriting abode owned by another NPC"
    );
    assert_eq!(
        db.places
            .get(l1)
            .and_then(|pl| pl.qi.as_ref())
            .and_then(|q| q.get("abode"))
            .and_then(|a| a.get("owner"))
            .and_then(Value::as_str),
        Some("p99"),
        "existing abode owner p99 must remain untouched"
    );
    assert_ne!(
        db.people.get(heir_pid).and_then(|p| p.home_id.as_deref()),
        Some("l1")
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}
