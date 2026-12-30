//! Wave 14 Sub-Lane `3B` P2 & P3 regression tests — Ties, Sects, Pruning & `ActorClaims`.

use std::num::NonZeroU32;

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::{
    EventMetaRecord, EventRecord, PersonRecord, PlaceRecord, ProvinceRecord, SectRecord,
    StandingRecord, ThienPhuRecord,
};
use sim_state::{Holder, WorldDb};
use sim_world::pruning::events_auctions::{
    prune_expired_event_state, prune_old_events, record_s11_watch_retained,
};
use sim_world::pruning::{PruneConfig, s11_prune};
use sim_world::sects::members::{atone_sect_expulsion, is_at_sect_seat_or_hall, standing_key};
use sim_world::sects::politics::{S3Config, run_s3_sects};
use sim_world::sects::succession::challenge_sect_head;
use sim_world::sects::wars::{WarRecord, open_war_with_backer};
use sim_world::tick_ctx::ActorClaims;
use sim_world::ties::{
    SoftWrite, TiesConfig, add_pinned, add_pinned_checked, end_part, end_record,
    pin_dao_lu_checked, run_s8b_ties, write_soft,
};

fn pid(n: u32) -> PersonId {
    PersonId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn sid(n: u32) -> SectId {
    SectId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn mk_person(db: &mut WorldDb, id: u32, realm: i64, age: f64) -> PersonId {
    let p = pid(id);
    db.upsert_person(
        p,
        PersonRecord {
            id: p.to_string(),
            name: format!("P{id}"),
            alive: true,
            age,
            realm_index: realm,
            level: realm * 10 + 1,
            level_peak: realm * 10 + 1,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            power: Some(100.0 * (realm as f64 + 1.0)),
            thien_phu: Some(ThienPhuRecord::default()),
            ..PersonRecord::default()
        },
    );
    p
}

#[test]
fn rc3b_p2_03_10_13_14_and_p3_01_to_13_ties_sects_pruning_and_claims() {
    let mut db = WorldDb::new();
    db.upsert_place(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            kind: Some("sect_seat".to_owned()),
            holder: Some(Value::String("s1".to_owned())),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        lid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            kind: Some("sect_hall".to_owned()),
            holder: Some(Value::String("s1".to_owned())),
            ..PlaceRecord::default()
        },
    );
    let s1 = sid(1);
    let s2 = sid(2);
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Sect 1".to_owned(),
            status: Some("active".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Fallen Lord".to_owned(),
            status: Some("fallen".to_owned()),
            ..SectRecord::default()
        },
    );
    // `RC3B-P2-13`: `is_at_sect_seat_or_hall` accepts both seat and branch hall.
    assert!(is_at_sect_seat_or_hall(&db, s1, "l1"));
    assert!(is_at_sect_seat_or_hall(&db, s1, "l2"));
    assert!(!is_at_sect_seat_or_hall(&db, s1, "l99"));

    // `RC3B-P2-03`: open_war_with_backer returns false on fallen target; vassal does not stamp rebelling.
    let opened = open_war_with_backer(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s2,
            goal: "independence".to_owned(),
            target_region: None,
            warscore: 0,
            goal_threshold: 50,
            started_year: 1205,
            started_season: 0,
        },
        None,
    );
    assert!(!opened, "war against fallen lord must return false");

    // `RC3B-P2-14`: `atone_sect_expulsion` (`gd=None`) enforces realm-scaled `min_fine`.
    let p1 = mk_person(&mut db, 1, 2, 40.0);
    let sk = standing_key(s1, p1);
    let mut ex = OrdMap::new();
    ex.insert("expelled_from_sect".to_owned(), Value::Bool(true));
    db.standing.insert(
        sk,
        StandingRecord {
            id: standing_key(s1, p1),
            sect: "s1".to_owned(),
            person: p1.to_string(),
            standing: -50.0,
            extras: ex,
            ..StandingRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p1), 10_000.0);
    let low_fine = atone_sect_expulsion(&mut db, s1, p1, 0.0).expect("atone");
    assert!(!low_fine.ok);
    assert_eq!(low_fine.code, "insufficient_fine");

    // `RC3B-P3-08`: third-party challenge defeat must NOT clear another player's `pending_head_succession`.
    let leader = mk_person(&mut db, 2, 3, 60.0);
    let third = mk_person(&mut db, 3, 3, 50.0);
    db.set_person_sect(leader, Some(s1)).expect("sect");
    db.set_person_sect(third, Some(s1)).expect("sect");
    if let Some(p) = db.people.get_mut(leader) {
        p.sect_rank = Some("tong_chu".to_owned());
        p.power = Some(99_999.0);
    }
    if let Some(p) = db.people.get_mut(third) {
        p.sect_rank = Some("truong_lao".to_owned());
        p.power = Some(10.0);
    }
    db.standing.insert(
        standing_key(s1, third),
        StandingRecord {
            id: standing_key(s1, third),
            sect: "s1".to_owned(),
            person: third.to_string(),
            standing: 90.0,
            contribution: 5_000.0,
            ..StandingRecord::default()
        },
    );
    if let Some(s) = db.sects.get_mut(s1) {
        s.leader_id = Some(leader.to_string());
        s.extras.insert(
            "pending_head_succession".to_owned(),
            json!({"player_id": "p1", "status": "open"}),
        );
    }
    let ch = challenge_sect_head(&mut db, s1, third, 1205, 0).expect("challenge");
    assert!(!ch.ok);
    assert!(
        db.sects
            .get(s1)
            .and_then(|s| s.extras.get("pending_head_succession"))
            .is_some(),
        "third-party loss must preserve p1's pending_head_succession window"
    );

    // `RC3B-P2-10` + `RC3B-P3-04` + `RC3B-P3-05` + `RC3B-P3-09`.
    let a = mk_person(&mut db, 10, 3, 40.0);
    let b = mk_person(&mut db, 11, 3, 40.0);
    if let Some(p) = db.people.get_mut(a) {
        p.extras.insert("mourning_until".to_owned(), json!(4900.0));
    }
    assert!(!pin_dao_lu_checked(&mut db, a, b, 4850, false, true));
    if let Some(p) = db.people.get_mut(a) {
        p.extras.shift_remove("mourning_until");
    }
    assert!(pin_dao_lu_checked(&mut db, a, b, 4850, false, true));
    assert!(!add_pinned_checked(
        &mut db, a, b, "su_do", 4850, false, true
    ));
    assert!(add_pinned_checked(&mut db, a, b, "su_do", 4850, true, true));

    // Pre-existing tie must NOT be retrofitted with `outside_cap`.
    let c = mk_person(&mut db, 12, 1, 30.0);
    let tcfg = TiesConfig::default();
    write_soft(
        &tcfg,
        &mut db,
        &SoftWrite {
            holder: a,
            other: c,
            kind: "enmity".to_owned(),
            delta_units: 20,
            season: 4850,
            cause: json!({}),
            floor: false,
            deed: false,
            outside_cap: false,
        },
    );
    write_soft(
        &tcfg,
        &mut db,
        &SoftWrite {
            holder: a,
            other: c,
            kind: "enmity".to_owned(),
            delta_units: 10,
            season: 4851,
            cause: json!({}),
            floor: false,
            deed: false,
            outside_cap: true,
        },
    );
    let tid_ac = db.tie_by_pair(a, c).expect("tie ac");
    assert!(
        db.ties
            .get(tid_ac)
            .and_then(|t| t.outside_cap.as_ref())
            .is_none()
    );

    // Co-residing relocation clears `agent["travel"]` and prunes stale co-residence when dao_lu ends.
    if let Some(pa) = db.people.get_mut(a) {
        pa.home_id = Some("l2".to_owned());
    }
    if let Some(pb) = db.people.get_mut(b) {
        pb.extras
            .insert("co_residing_with".to_owned(), Value::String(a.to_string()));
        pb.agent = Some(json!({"travel": {"to": "l1"}}));
    }
    db.mark_hook_dirty(b);
    let _ = run_s8b_ties(&mut db, &tcfg, 4852);
    assert_eq!(
        db.people.get(b).and_then(|p| p.location_id.as_deref()),
        Some("l2")
    );
    assert!(
        db.people
            .get(b)
            .and_then(|p| p.agent.as_ref()?.get("travel"))
            .is_none()
    );
    let tid_ab = db.tie_by_pair(a, b).expect("tie ab");
    end_record(&mut db, tid_ab, "betrayed", 4853);
    if let Some(pb) = db.people.get_mut(b) {
        pb.extras
            .insert("co_residing_with".to_owned(), Value::String(a.to_string()));
    }
    db.mark_hook_dirty(b);
    let _ = run_s8b_ties(&mut db, &tcfg, 4854);
    assert!(
        db.people
            .get(b)
            .and_then(|p| p.extras.get("co_residing_with"))
            .is_none()
    );

    // `RC3B-P3-09`: `end_part("su_do", "betrayed")` logs BOTH memory & ledger + `news` from `reason`.
    let e_m = mk_person(&mut db, 13, 3, 40.0);
    let e_d = mk_person(&mut db, 14, 2, 30.0);
    assert!(add_pinned(&mut db, e_m, e_d, "su_do", 4850));
    end_part(&mut db, e_m, e_d, "su_do", "betrayed", 4855);
    assert!(
        db.people
            .get(e_m)
            .expect("em")
            .memories
            .iter()
            .any(|m| m.get("kind").and_then(Value::as_str) == Some("betrayal"))
    );
    assert!(
        db.people
            .get(e_m)
            .expect("em")
            .life_ledger
            .iter()
            .any(|m| m.get("kind").and_then(Value::as_str) == Some("betrayal"))
    );
    let last_ev = db.events.iter().map(|(_, e)| e).next_back().expect("ev");
    assert_eq!(last_ev.news, Some(true));
    end_part(&mut db, e_m, e_d, "dao_lu", "faded", 4856);
    let faded_ev = db.events.iter().map(|(_, e)| e).next_back().expect("ev2");
    assert_eq!(faded_ev.news, Some(false));

    // `RC3B-P3-01` + `RC3B-P3-02` + `RC3B-P3-03` + `RC3B-P3-10`.
    let snap = record_s11_watch_retained(&db, 1215, None, 50, 10, 10);
    assert!(snap.events_count > 0);
    assert!(!db.world.extras.contains_key("w_s11_watch_retained"));

    let mut pacing = EventMetaRecord {
        id: "pacing".to_owned(),
        fields: OrdMap::new(),
    };
    pacing.fields.insert(
        "fired_life".to_owned(),
        json!({"p1": true, "p999|evt": true}),
    );
    db.event_store.meta.insert("pacing".to_owned(), pacing);
    let _ = prune_expired_event_state(&mut db, 4860, None);
    let fl = db
        .event_store
        .meta
        .get("pacing")
        .expect("p")
        .fields
        .get("fired_life")
        .and_then(Value::as_object)
        .expect("fl");
    assert!(fl.contains_key("p1"));
    assert!(!fl.contains_key("p999|evt"));

    let watched_p = mk_person(&mut db, 20, 1, 30.0);
    if let Some(wp) = db.people.get_mut(watched_p) {
        wp.observer_watched = Some(true);
    }
    let e_arch = EventId::from_u32(900).expect("e900");
    db.upsert_event(
        e_arch,
        EventRecord {
            id: "e900".to_owned(),
            year: 1180,
            season: 0,
            event_type: Some("npc_agency".to_owned()),
            people: vec![Value::String(watched_p.to_string())],
            data: Some(json!({"kind": "duel", "secret_huge_blob": "DROP_ME"})),
            ..EventRecord::default()
        },
    );
    let _ = prune_old_events(&mut db, 1230, None, 10, 5);
    let archived = db
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("archived_events"))
        .and_then(Value::as_array)
        .expect("archived_events");
    let found = archived
        .iter()
        .find(|v| v.get("id").and_then(Value::as_str) == Some("e900"))
        .expect("e900");
    assert_eq!(found["data"]["kind"], "duel");
    assert!(found["data"].get("secret_huge_blob").is_none());

    let prior_dead = mk_person(&mut db, 30, 2, 70.0);
    let met_friend = mk_person(&mut db, 31, 1, 60.0);
    if let Some(p) = db.people.get_mut(prior_dead) {
        p.is_player = true;
        p.met_list = vec![Value::String(met_friend.to_string())];
        p.death_year = Some(1200);
    }
    db.set_person_alive(prior_dead, false).expect("dead");
    if let Some(p) = db.people.get_mut(met_friend) {
        p.death_year = Some(1200);
    }
    db.set_person_alive(met_friend, false).expect("dead");
    let _ = s11_prune(&mut db, 1240, 0, 1240 * 4, None, &PruneConfig::default());
    assert_eq!(db.people.get(met_friend).and_then(|p| p.compacted), None);

    // `RC3B-P3-13` (`IC-W14-M1-03`): `ActorClaims::cleanup_stale` uses `< current_season` + `upsert_from_db`.
    let mut claims = ActorClaims::default();
    claims.upsert_from_db(p1, "arc:a1", 4800);
    assert_eq!(claims.cleanup_stale(4800), 0);
    assert!(claims.is_claimed(p1, None));
    assert_eq!(claims.cleanup_stale(4801), 1);
    assert!(!claims.is_claimed(p1, None));

    // `RC3B-P3-06`: `run_s3_sects` runs cleanly with trait dial pulls.
    let mut s3_rng = GodotPcg32::from_seed(1436);
    let _ = run_s3_sects(
        &mut db,
        &S3Config::default(),
        &OrdMap::new(),
        1205,
        0,
        1436,
        &mut s3_rng,
    )
    .expect("s3");
    let _ = ProvinceId::from_u32(1);
    let _ = ProvinceRecord::default();
}
