//! Wave 2 `T-064` regression tests (`RC-004`, `RC-039`):
//! 1. Same-season marriage + death leaves zero living-to-dead corpse-spouse links.
//! 2. `Ties::set_master` enforces symmetry (`master_id` <-> `pin["su_do"]`), exclusivity, and cleanup.
//! 3. `WorldDb::set_person_location` and breakthrough `mark_hook_dirty_with_pinned` auto-dirty
//!    both the moved/promoted actor and pinned `dao_lu`/`su_do` counterparts.

use serde_json::json;
use sim_core::{PersonId, PlaceId, TieId};
use sim_data::{PersonRecord, PlaceRecord, TieRecord};
use sim_state::WorldDb;
use sim_world::demographics::{DeathRequest, npc_death};
use sim_world::ties::{
    Ties, TiesConfig, add_pinned_checked, enqueue_tie_op, has_pin, hook_pass, master_of,
    pin_dao_lu, run_s8b_ties,
};

fn mk_person(db: &mut WorldDb, raw: u32, name: &str, realm: i64, loc: &str) -> PersonId {
    let pid = PersonId::from_u32(raw).unwrap_or_else(|| unreachable!());
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            alive: true,
            age: 26.0,
            realm_index: realm,
            location_id: Some(loc.to_owned()),
            home_id: Some(loc.to_owned()),
            ..PersonRecord::default()
        },
    );
    pid
}

fn mk_place(db: &mut WorldDb, raw: u32) -> PlaceId {
    let lid = PlaceId::from_u32(raw).unwrap_or_else(|| unreachable!());
    db.upsert_place(
        lid,
        PlaceRecord {
            id: format!("l{raw}"),
            name: format!("Place {raw}"),
            ..PlaceRecord::default()
        },
    );
    lid
}

#[test]
fn rc004_same_season_marriage_and_death_leaves_zero_corpse_spouses() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let a = mk_person(&mut db, 1, "Alice", 2, "l1");
    let b = mk_person(&mut db, 2, "Bob", 2, "l1");

    // Simulate same-season marriage BEFORE `S8b_ties` drains `w_tie_queue`:
    // `spouse_id` & `marital_status` are set synchronously, while `dao_lu` pin is still queued.
    if let Some(pa) = db.people.get_mut(a) {
        pa.spouse_id = Some(b.to_string());
        pa.marital_status = Some("married".to_owned());
    }
    if let Some(pb) = db.people.get_mut(b) {
        pb.spouse_id = Some(a.to_string());
        pb.marital_status = Some("married".to_owned());
    }
    enqueue_tie_op(&mut db, "pin_dao_lu", a, b, json!({"authored": true}));
    assert!(
        db.ties_by_person(a).is_empty(),
        "precondition: no materialized tie exists before S8b"
    );

    // `a` dies in the SAME season before `S8b_ties` runs.
    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: a,
            year: 1201,
            season: 0,
            cause: "Duel",
            cause_key: "slain",
            killer: None,
            heir: None,
            next_player_id: None,
        },
    )
    .expect("npc_death succeeds");

    // Immediately after death: zero living-to-dead spouse links!
    let pb = db.people.get(b).expect("b exists");
    assert!(pb.alive);
    assert_eq!(
        pb.spouse_id, None,
        "survivor must not remain married to corpse"
    );
    assert_eq!(pb.marital_status.as_deref(), Some("widowed_open"));
    assert!(pb.late_spouse.is_some());
    assert!(pb.late_dao_lu.is_some());
    assert!(
        pb.past_spouses
            .iter()
            .any(|v| v.get("id").and_then(|x| x.as_str()) == Some("p1"))
    );
    assert!(
        db.people.get(a).expect("a exists").spouse_id.is_none(),
        "deceased spouse_id cleared"
    );
    assert!(
        db.hook_dirty_snapshot().contains(&b),
        "widowed survivor marked hook-dirty"
    );

    // Drain `S8b_ties` at end of the same season: queued `dao_lu` MUST NOT resurrect marriage.
    let cfg = TiesConfig::default();
    let _ = run_s8b_ties(&mut db, &cfg, 1201 * 4);
    assert!(!has_pin(&db, a, b, "dao_lu"));
    assert_eq!(db.people.get(b).expect("b").spouse_id, None);
    assert_eq!(
        db.people.get(b).expect("b").marital_status.as_deref(),
        Some("widowed_open")
    );
}

#[test]
fn rc004_same_season_marriage_and_death_with_existing_unrelated_tie_widows_spouse() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let a = mk_person(&mut db, 1, "Lin", 2, "l1");
    let b = mk_person(&mut db, 2, "Elder Chen", 0, "l1");
    let c = mk_person(&mut db, 3, "Friend", 1, "l1");
    // Make `b` old enough (`>= 0.70 * 120 = 84`) to verify `"vowed_widow"` status.
    if let Some(pb) = db.people.get_mut(b) {
        pb.age = 95.0;
    }
    // `a` already has an unrelated friend tie with `c`, so `ties_by_person(a)` is non-empty,
    // while the same-season `dao_lu` with `b` is still only on `spouse_id` + `w_tie_queue`.
    db.upsert_tie(
        TieId::from_u32(1).expect("t1"),
        TieRecord {
            id: "t1".to_owned(),
            a: a.to_string(),
            b: c.to_string(),
            soft: Some(json!({"kind": "friend", "s": 3000, "set": 100})),
            ..TieRecord::default()
        },
    );
    if let Some(pa) = db.people.get_mut(a) {
        pa.spouse_id = Some(b.to_string());
        pa.marital_status = Some("married".to_owned());
    }
    if let Some(pb) = db.people.get_mut(b) {
        pb.spouse_id = Some(a.to_string());
        pb.marital_status = Some("married".to_owned());
    }

    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: a,
            year: 1202,
            season: 1,
            cause: "Old age",
            cause_key: "old_age",
            killer: None,
            heir: None,
            next_player_id: None,
        },
    )
    .expect("npc_death succeeds");

    let pb = db.people.get(b).expect("b");
    assert_eq!(pb.spouse_id, None);
    assert_eq!(pb.marital_status.as_deref(), Some("vowed_widow"));
}

#[test]
fn rc039_ties_set_master_enforces_symmetry_exclusivity_and_clear() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let m1 = mk_person(&mut db, 1, "Master One", 3, "l1");
    let m2 = mk_person(&mut db, 2, "Master Two", 3, "l1");
    let disc = mk_person(&mut db, 3, "Disciple", 1, "l1");
    let _ = db.take_hook_dirty();

    assert!(Ties::set_master(&mut db, disc, Some(m1), 4800));
    assert_eq!(
        db.people.get(disc).and_then(|p| p.master_id.as_deref()),
        Some("p1")
    );
    assert!(has_pin(&db, m1, disc, "su_do"));
    assert_eq!(master_of(&db, disc), Some(m1));
    let dirty = db.take_hook_dirty();
    assert!(dirty.contains(&m1));
    assert!(dirty.contains(&disc));

    // Idempotent repeat call succeeds and keeps symmetry.
    assert!(Ties::set_master(&mut db, disc, Some(m1), 4801));
    assert_eq!(master_of(&db, disc), Some(m1));

    // A second living master is rejected without corrupting `master_id` or `su_do` pin.
    assert!(!Ties::set_master(&mut db, disc, Some(m2), 4801));
    assert_eq!(
        db.people.get(disc).and_then(|p| p.master_id.as_deref()),
        Some("p1")
    );
    assert!(!has_pin(&db, m2, disc, "su_do"));

    // Reverse master-disciple cycle is rejected.
    assert!(!Ties::set_master(&mut db, m1, Some(disc), 4801));

    // Clearing master removes both `master_id` and `su_do` tie cleanly.
    let _ = db.take_hook_dirty();
    assert!(Ties::set_master(&mut db, disc, None, 4802));
    assert_eq!(
        db.people.get(disc).and_then(|p| p.master_id.as_deref()),
        None
    );
    assert!(!has_pin(&db, m1, disc, "su_do"));
    assert_eq!(master_of(&db, disc), None);
    let dirty_after = db.take_hook_dirty();
    assert!(dirty_after.contains(&m1));
    assert!(dirty_after.contains(&disc));
}

#[test]
fn rc039_set_person_location_and_breakthrough_auto_dirty_pinned_hooks() {
    let mut db = WorldDb::new();
    let l1 = mk_place(&mut db, 1);
    let l2 = mk_place(&mut db, 2);
    let a = mk_person(&mut db, 1, "Spouse A", 2, "l1");
    let b = mk_person(&mut db, 2, "Spouse B", 2, "l1");
    let master = mk_person(&mut db, 3, "Master", 1, "l1");
    let disc = mk_person(&mut db, 4, "Disciple", 1, "l1");
    let cfg = TiesConfig::default();

    assert!(pin_dao_lu(&mut db, a, b, 4800, false));
    assert!(Ties::set_master(&mut db, disc, Some(master), 4800));
    let _ = hook_pass(&mut db, &cfg, 4800, true);
    assert!(db.take_hook_dirty().is_empty());

    // Both spouses start co-located at `l1` with the `+8%` `dao_lu` cultivation row.
    assert!(
        db.people
            .get(a)
            .expect("a")
            .tie_rows
            .iter()
            .any(|r| r.source == "dao_lu")
    );
    assert!(
        db.people
            .get(b)
            .expect("b")
            .tie_rows
            .iter()
            .any(|r| r.source == "dao_lu")
    );
    // Disciple starts at same realm as master -> no `+5%` master row yet.
    assert!(
        !db.people
            .get(disc)
            .expect("disc")
            .tie_rows
            .iter()
            .any(|r| r.source == "master")
    );

    // Relocate `a` via `set_person_location` WITHOUT manually calling `mark_hook_dirty`.
    db.set_person_location(a, Some(l2))
        .expect("set_person_location");
    let dirty_loc = db.hook_dirty_snapshot();
    assert!(dirty_loc.contains(&a), "moved actor auto-marked hook-dirty");
    assert!(
        dirty_loc.contains(&b),
        "pinned dao_lu partner auto-marked hook-dirty"
    );

    // Incremental hook pass immediately clears the stale co-located `dao_lu` bonus on BOTH.
    let _ = hook_pass(&mut db, &cfg, 4801, false);
    assert!(
        !db.people
            .get(a)
            .expect("a")
            .tie_rows
            .iter()
            .any(|r| r.source == "dao_lu")
    );
    assert!(
        !db.people
            .get(b)
            .expect("b")
            .tie_rows
            .iter()
            .any(|r| r.source == "dao_lu")
    );

    // Move `a` back to `l1` -> both regain `+8%` immediately on incremental pass.
    db.set_person_location(a, Some(l1)).expect("return to l1");
    let _ = hook_pass(&mut db, &cfg, 4802, false);
    assert!(
        db.people
            .get(a)
            .expect("a")
            .tie_rows
            .iter()
            .any(|r| r.source == "dao_lu")
    );
    assert!(
        db.people
            .get(b)
            .expect("b")
            .tie_rows
            .iter()
            .any(|r| r.source == "dao_lu")
    );

    // Master breaks through from realm 1 -> 2 and marks pinned links dirty.
    if let Some(pm) = db.people.get_mut(master) {
        pm.realm_index = 2;
    }
    db.mark_hook_dirty_with_pinned(master);
    assert!(db.hook_dirty_snapshot().contains(&disc));
    let _ = hook_pass(&mut db, &cfg, 4803, false);
    assert!(
        db.people
            .get(disc)
            .expect("disc")
            .tie_rows
            .iter()
            .any(|r| r.source == "master"),
        "disciple immediately gains +5% master hook after master breakthrough"
    );
}

#[test]
fn rc_w2c_03_set_master_and_add_pinned_reject_multihop_cycles() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let a = mk_person(&mut db, 1, "Ancestral A", 4, "l1");
    let b = mk_person(&mut db, 2, "Elder B", 3, "l1");
    let c = mk_person(&mut db, 3, "Disciple C", 2, "l1");
    let d = mk_person(&mut db, 4, "Grand-Disciple D", 1, "l1");

    assert!(Ties::set_master(&mut db, b, Some(a), 4800));
    assert!(Ties::set_master(&mut db, c, Some(b), 4800));
    assert!(Ties::set_master(&mut db, d, Some(c), 4800));

    // 3-hop cycle (`A -> C -> B -> A`) and 4-hop cycle (`A -> D -> C -> B -> A`) must fail.
    assert!(!Ties::set_master(&mut db, a, Some(c), 4801));
    assert!(!Ties::set_master(&mut db, a, Some(d), 4801));
    // Direct `add_pinned_checked` must also reject multi-hop cycles.
    assert!(!add_pinned_checked(
        &mut db, d, a, "su_do", 4801, false, true
    ));

    assert_eq!(db.people.get(a).and_then(|p| p.master_id.as_deref()), None);
    assert!(!has_pin(&db, c, a, "su_do"));
    assert!(!has_pin(&db, d, a, "su_do"));
}
