//! `T-123` (`RC-109`, `RC-117`): Long-campaign soak GC regression tests covering:
//! 1. Closed arcs & expired `actor_claims` no longer pinning dead actors, mundane items, or events.
//! 2. Summer `prune_expired_event_state` pruning expired/dead `actor_claims`, bounding `w_loans`,
//!    `w_wars` archive arrays, and expired `w_quest_meta` cooldowns.
//! 3. NPC ruins populating `province_id` & `continent_id`, deleting unreferenced expired ruins
//!    without unbounded `PlaceId` leak or spurious `places_tile_epoch` bumps, and cleaning up
//!    previously referenced expired ruins once references clear.
//! 4. Spring dead beast cleanup removing unreferenced dead wild beasts cleanly while preserving
//!    event-referenced or recent dead beasts and keeping `WorldDb::audit()` clean.

use serde_json::{Value, json};
use sim_core::{EventId, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{
    EventFlagRecord, EventFollowupRecord, EventRecord, EventStoryRecord, GameData, ItemRecord,
    PersonRecord, PlaceRecord, ProvinceRecord, QuestRecord, RegionRecord, SectRecord,
    StandingRecord,
};
use sim_state::{Holder, WorldDb};
use sim_world::provinces::s6_abode;
use sim_world::pruning::{PruneConfig, s11_prune};

fn mk_dead_person(db: &mut WorldDb, raw: u32, death_year: i64, is_beast: bool) -> PersonId {
    let pid = PersonId::from_u32(raw).unwrap_or(PersonId::new(std::num::NonZeroU32::MIN));
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: format!("Entity {raw}"),
            alive: false,
            is_beast,
            death_year: Some(death_year),
            ..PersonRecord::default()
        },
    );
    pid
}

fn mk_mundane_item(db: &mut WorldDb, raw: u32, owner: &str, arc_id: Option<&str>) -> ItemId {
    let iid = ItemId::from_u32(raw).unwrap_or(ItemId::new(std::num::NonZeroU32::MIN));
    let mut extras = OrdMap::new();
    if let Some(aid) = arc_id {
        extras.insert("arc_id".to_owned(), json!(aid));
    }
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            name: Some(format!("Stone {raw}")),
            kind: Some("material".to_owned()),
            rarity: Some(1),
            tier: Some(1),
            owner_id: Some(owner.to_owned()),
            extras,
            ..ItemRecord::default()
        },
    );
    iid
}

#[test]
fn closed_arcs_and_expired_claims_do_not_pin_dead_actors_items_or_events() {
    let mut db = WorldDb::new();
    let p_active_arc = mk_dead_person(&mut db, 1, 180, false);
    let p_closed_arc = mk_dead_person(&mut db, 2, 180, false);
    let p_expired_claim = mk_dead_person(&mut db, 3, 180, false);
    let p_live_claim = mk_dead_person(&mut db, 4, 180, false);
    let p_live_actor = PersonId::from_u32(5).expect("p5");
    db.upsert_person(
        p_live_actor,
        PersonRecord {
            id: "p5".to_owned(),
            name: "Living".to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    );

    let i_active_arc = mk_mundane_item(&mut db, 1, "p1", Some("arc_live"));
    let i_closed_arc = mk_mundane_item(&mut db, 2, "p2", Some("arc_done"));
    let i_expired_claim = mk_mundane_item(&mut db, 3, "p3", None);
    let i_live_claim = mk_mundane_item(&mut db, 4, "p4", None);
    let i_unowned_closed_tag = mk_mundane_item(&mut db, 5, "", Some("arc_done"));

    let e_active = EventId::from_u32(1).expect("e1");
    let e_closed = EventId::from_u32(2).expect("e2");
    db.upsert_event(
        e_active,
        EventRecord {
            id: "e1".to_owned(),
            year: 180,
            season: 0,
            event_type: Some("arc_stage".to_owned()),
            news: Some(false),
            data: Some(json!({"arc_id": "arc_live"})),
            ..EventRecord::default()
        },
    );
    db.upsert_event(
        e_closed,
        EventRecord {
            id: "e2".to_owned(),
            year: 180,
            season: 0,
            event_type: Some("arc_resolved".to_owned()),
            news: Some(false),
            data: Some(json!({"arc_id": "arc_done"})),
            ..EventRecord::default()
        },
    );

    let mut w_arcs = OrdMap::new();
    w_arcs.insert(
        "active".to_owned(),
        json!([
            {
                "arc_id": "arc_live",
                "state": "STAGE_ACTIVE",
                "roles": {"lead_a": "p1"},
                "event_ids": ["e1"]
            },
            {
                "arc_id": "arc_done",
                "state": "RESOLVED",
                "roles": {"lead_a": "p2"},
                "event_ids": ["e2"]
            }
        ]),
    );
    w_arcs.insert(
        "actor_claims".to_owned(),
        json!({
            "p3": {"owner": "arc", "ref_id": "arc_old", "until_season": 799},
            "p4": {"owner": "arc", "ref_id": "arc_live", "until_season": 820},
            "p5": {"owner": "arc", "ref_id": "arc_live", "until_season": 820}
        }),
    );
    db.world.w_npc_arcs = Some(w_arcs);

    // Seed unbounded closed loans, archived wars, and expired quest_meta cooldowns.
    let mut loans: Vec<Value> = (0..300)
        .map(|i| json!({"id": format!("ln_{i}"), "status": "written_off"}))
        .collect();
    loans.push(json!({"id": "ln_open", "status": "open"}));
    let mut w_loans = OrdMap::new();
    w_loans.insert("id".to_owned(), json!("w_loans"));
    w_loans.insert("items".to_owned(), Value::Array(loans));
    db.world.extras.insert("w_loans".to_owned(), w_loans);

    let mut w_wars = OrdMap::new();
    w_wars.insert(
        "wars".to_owned(),
        json!([
            {"id": "war_active", "status": "active"},
            {"id": "war_ended_stale", "status": "ended"},
            {"id": "war_forced_stale", "status": "active", "_forced_truce": true}
        ]),
    );
    w_wars.insert("truce_count".to_owned(), json!({"s1|s2": 2, "s1|s99": 3}));
    w_wars.insert(
        "ended".to_owned(),
        Value::Array(
            (0..300)
                .map(|i| json!({"id": format!("w_old_{i}")}))
                .collect(),
        ),
    );
    db.world.w_wars = Some(w_wars);
    for (raw, st) in [(1_u32, "active"), (2_u32, "active"), (99_u32, "fallen")] {
        let sid = SectId::from_u32(raw).expect("sid");
        db.sects.insert_with_id(
            sid,
            SectRecord {
                id: sid.to_string(),
                status: Some(st.to_owned()),
                ..SectRecord::default()
            },
        );
    }

    let mut w_qm = OrdMap::new();
    w_qm.insert("id".to_owned(), json!("w_quest_meta"));
    w_qm.insert(
        "cooldowns".to_owned(),
        json!({"old_issuer": 700, "fresh_issuer": 900}),
    );
    db.world.extras.insert("w_quest_meta".to_owned(), w_qm);

    let cfg = PruneConfig::default();

    // Spring (abs_season = 800, year = 200):
    let sp = s11_prune(&mut db, 200, 0, 800, None, &cfg);
    assert_eq!(
        db.people.get(p_active_arc).and_then(|p| p.compacted),
        None,
        "active arc must still protect dead actor"
    );
    assert_eq!(
        db.people.get(p_live_claim).and_then(|p| p.compacted),
        None,
        "unexpired actor_claim must still protect dead actor"
    );
    assert_eq!(
        db.people.get(p_closed_arc).and_then(|p| p.compacted),
        Some(true),
        "closed RESOLVED arc must NOT pin dead actor"
    );
    assert_eq!(
        db.people.get(p_expired_claim).and_then(|p| p.compacted),
        Some(true),
        "expired actor_claim (until_season < abs_season) must NOT pin dead actor"
    );
    assert!(db.events.get(e_active).is_some(), "active arc event stays");
    assert!(
        db.events.get(e_closed).is_none(),
        "closed arc aged event pruned"
    );
    assert!(sp.compacted_strangers >= 2);
    assert!(sp.pruned_events >= 1);

    // Summer (abs_season = 801, year = 200):
    let su = s11_prune(&mut db, 200, 1, 801, None, &cfg);
    assert!(db.items.get(i_active_arc).is_some(), "active arc item kept");
    assert!(db.items.get(i_live_claim).is_some(), "live claim item kept");
    assert!(
        db.items.get(i_closed_arc).is_none(),
        "closed arc dead-stranger item must be GC'd"
    );
    assert!(
        db.items.get(i_expired_claim).is_none(),
        "expired claim dead-stranger item must be GC'd"
    );
    assert!(
        db.items.get(i_unowned_closed_tag).is_none(),
        "unowned item tagged with closed arc_id must be GC'd"
    );
    assert!(su.gc_items >= 3);

    // Summer `prune_expired_event_state` pruned expired/dead claims, capped loans/wars/quest_meta.
    let claims = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
        .expect("actor_claims");
    assert!(
        !claims.contains_key("p3"),
        "expired claim p3 must be pruned"
    );
    assert!(!claims.contains_key("p4"), "dead actor claim p4 pruned");
    assert!(claims.contains_key("p5"), "living actor live claim p5 kept");

    let loan_items = db
        .world
        .extras
        .get("w_loans")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
        .expect("w_loans.items");
    assert_eq!(loan_items.len(), 257, "1 open + 256 capped closed loans");
    assert!(
        loan_items
            .iter()
            .any(|v| v.get("id").and_then(Value::as_str) == Some("ln_open"))
    );

    let wars_ended = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("ended"))
        .and_then(Value::as_array)
        .expect("w_wars.ended");
    assert_eq!(wars_ended.len(), 256);
    assert_eq!(
        db.world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .map(Vec::len),
        Some(1),
        "stale ended / _forced_truce rows pruned, active war retained"
    );
    let tc = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("truce_count"))
        .and_then(Value::as_object)
        .expect("truce_count");
    assert!(tc.contains_key("s1|s2"), "live sect truce pair retained");
    assert!(!tc.contains_key("s1|s99"), "fallen sect truce pair pruned");

    let cds = db
        .world
        .extras
        .get("w_quest_meta")
        .and_then(|m| m.get("cooldowns"))
        .and_then(Value::as_object)
        .expect("cooldowns");
    assert!(!cds.contains_key("old_issuer"));
    assert!(cds.contains_key("fresh_issuer"));

    db.audit().expect("WorldDb audit clean after arc/claim GC");
}

#[test]
fn npc_ruins_populate_province_id_and_delete_expired_without_spurious_epoch_bumps() {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).expect("r1");
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Eastern Wilds".to_owned(),
            continent_id: Some(1),
            places: vec!["l1".to_owned()],
            ..RegionRecord::default()
        },
    );
    let v1 = ProvinceId::from_u32(1).expect("v1");
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Jade Valley".to_owned(),
            region_id: "r1".to_owned(),
            ..ProvinceRecord::default()
        },
    );
    let l1 = PlaceId::from_u32(1).expect("l1");
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Seed Town".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            continent_id: Some(1),
            tile: Some(json!([20, 20])),
            ..PlaceRecord::default()
        },
    );
    db.next_ids.insert("places".to_owned(), 2);

    let gd = GameData::empty();
    // Spawn 55 dead tracked hermits (> ruin_cap = 40) across seasons to exercise creation & recycling.
    for i in 1..=55_u32 {
        let pid = mk_dead_person(&mut db, i, 100 + i64::from(i), false);
        if let Some(p) = db.people.get_mut(pid) {
            p.home_id = Some("l1".to_owned());
            p.location_id = Some("l1".to_owned());
        }
        let mut w_ab = OrdMap::new();
        w_ab.insert("id".to_owned(), json!("w_abode_npcs"));
        w_ab.insert("tracked".to_owned(), json!({pid.to_string(): 3}));
        db.world.w_abode_npcs = Some(w_ab);
        let _ = s6_abode(&gd, &mut db, "ruin_soak", 400 + i64::from(i));
    }

    // 1. Every spawned NPC ruin must have valid `province_id` and `continent_id`.
    let ruin_places: Vec<&PlaceRecord> = db
        .places
        .iter()
        .filter_map(|(_, pl)| {
            pl.extras
                .get("npc_ruin")
                .and_then(Value::as_bool)
                .filter(|&b| b)
                .map(|_| pl)
        })
        .collect();
    assert_eq!(ruin_places.len(), 40, "active ruins capped at ruin_cap=40");
    for pl in &ruin_places {
        assert_eq!(
            pl.province_id.as_deref(),
            Some("v1"),
            "ruin {} must inherit province_id",
            pl.id
        );
        assert_eq!(
            pl.continent_id,
            Some(1),
            "ruin {} must inherit continent_id",
            pl.id
        );
    }
    // 2. Unreferenced retired ruins were deleted from `db.places` (no unbounded growth!).
    assert_eq!(
        db.places.len(),
        41,
        "1 seed town + 40 active ruins (expired unreferenced ruins deleted cleanly)"
    );

    // 3. When oldest ruin IS referenced by an event, retiring marks it expired in-place
    //    without bumping `places_tile_epoch`; once the event is removed, the next `s6_abode`
    //    sweeps & deletes the expired ruin cleanly with ZERO `places_tile_epoch` bump!
    let oldest_ruin_id = ruin_places[0].id.clone();
    let oldest_pl_id: PlaceId = oldest_ruin_id.parse().expect("oldest ruin PlaceId");
    let ev_ref = EventId::from_u32(77).expect("e77");
    db.upsert_event(
        ev_ref,
        EventRecord {
            id: "e77".to_owned(),
            year: 160,
            season: 0,
            event_type: Some("ruin_formed".to_owned()),
            places: vec![json!(oldest_ruin_id)],
            ..EventRecord::default()
        },
    );
    let p_extra = mk_dead_person(&mut db, 99, 160, false);
    if let Some(p) = db.people.get_mut(p_extra) {
        p.home_id = Some("l1".to_owned());
        p.location_id = Some("l1".to_owned());
    }
    let mut w_ab = OrdMap::new();
    w_ab.insert("id".to_owned(), json!("w_abode_npcs"));
    w_ab.insert("tracked".to_owned(), json!({"p99": 3}));
    db.world.w_abode_npcs = Some(w_ab);

    let ep_before = db.places_tile_epoch();
    let _ = s6_abode(&gd, &mut db, "ruin_soak", 500);
    // Only 1 new ruin inserted -> epoch increments by exactly 1 (retiring oldest did NOT bump it!).
    assert_eq!(db.places_tile_epoch(), ep_before + 1);
    let retired = db.places.get(oldest_pl_id).expect("referenced ruin kept");
    assert_eq!(retired.hidden, Some(true));
    assert_eq!(retired.qi.as_ref().unwrap()["abode"]["state"], "expired");

    // Clear the event reference -> next season sweeps & deletes the expired ruin via
    // `WorldDb::remove_place`, advancing `places_tile_epoch` by +1 (`RC-W3R5-03`).
    let _ = db.remove_event(ev_ref);
    let ep_sweep = db.places_tile_epoch();
    let _ = s6_abode(&gd, &mut db, "ruin_soak", 501);
    assert_eq!(
        db.places_tile_epoch(),
        ep_sweep + 1,
        "deleting swept expired ruin via remove_place must invalidate places_tile_epoch"
    );
    assert!(
        db.places.get(oldest_pl_id).is_none(),
        "previously referenced expired ruin deleted once unreferenced"
    );
    db.audit().expect("WorldDb audit clean after ruin soak");
}

#[test]
fn spring_prune_removes_unreferenced_dead_beasts_and_preserves_referenced_ones() {
    let mut db = WorldDb::new();
    let b_free = mk_dead_person(&mut db, 10, 180, true);
    let b_stubbed = mk_dead_person(&mut db, 11, 180, true);
    if let Some(p) = db.people.get_mut(b_stubbed) {
        p.compacted = Some(true);
    }
    let b_event = mk_dead_person(&mut db, 12, 180, true);
    let b_recent = mk_dead_person(&mut db, 13, 198, true);
    let b_funded = mk_dead_person(&mut db, 14, 180, true);
    db.ledger.seed_balance(&Holder::Npc(b_funded), 5.0);
    // `RC-W3R5-05`: dead owned beast + dead beasts referenced by followups/standing/parent_id.
    let b_owned = mk_dead_person(&mut db, 15, 180, true);
    if let Some(p) = db.people.get_mut(b_owned) {
        p.owner_id = Some("p99".to_owned());
    }
    let b_followup = mk_dead_person(&mut db, 16, 180, true);
    db.event_store.set_followup(EventFollowupRecord {
        id: "u16".to_owned(),
        root_id: "p16".to_owned(),
        due_season: 900,
        ..EventFollowupRecord::default()
    });
    let b_standing = mk_dead_person(&mut db, 17, 180, true);
    db.standing.insert(
        "s1:p17".to_owned(),
        StandingRecord {
            id: "s1:p17".to_owned(),
            sect: "s1".to_owned(),
            person: "p17".to_owned(),
            ..StandingRecord::default()
        },
    );
    let b_parent = mk_dead_person(&mut db, 18, 180, true);
    let child = PersonId::from_u32(19).expect("p19");
    db.upsert_person(
        child,
        PersonRecord {
            id: "p19".to_owned(),
            alive: true,
            is_beast: true,
            parent_id: Some("p18".to_owned()),
            ..PersonRecord::default()
        },
    );

    let e_bio = EventId::from_u32(1).expect("e1");
    db.upsert_event(
        e_bio,
        EventRecord {
            id: "e1".to_owned(),
            year: 180,
            season: 0,
            event_type: Some("chronicle".to_owned()),
            people: vec![json!("p12")],
            ..EventRecord::default()
        },
    );

    let cfg = PruneConfig::default();
    let rep = s11_prune(&mut db, 200, 0, 800, None, &cfg);
    assert!(rep.compacted_strangers >= 2);
    assert!(
        db.people.get(b_free).is_none(),
        "unreferenced old dead wild beast removed cleanly"
    );
    assert!(
        db.people.get(b_stubbed).is_none(),
        "previously stubbed unreferenced dead beast removed cleanly"
    );
    assert!(
        db.people.get(b_event).is_some(),
        "event-referenced dead beast preserved"
    );
    assert!(
        db.people.get(b_recent).is_some(),
        "recently dead beast within retain_full_years preserved"
    );
    assert!(
        db.people.get(b_funded).is_some(),
        "dead beast with non-zero balance stubbed instead of removed"
    );
    assert_eq!(
        db.people.get(b_funded).and_then(|p| p.compacted),
        Some(true)
    );
    assert!(
        db.people.get(b_owned).is_some(),
        "dead beast with owner_id must be stubbed, not hard-deleted"
    );
    assert!(
        db.people.get(b_followup).is_some(),
        "dead beast referenced by event_followups must not be hard-deleted"
    );
    assert!(
        db.people.get(b_standing).is_some(),
        "dead beast referenced by standing must not be hard-deleted"
    );
    assert!(
        db.people.get(b_parent).is_some(),
        "dead beast referenced by parent_id must not be hard-deleted"
    );
    db.audit().expect("WorldDb audit clean after dead beast GC");
}

#[test]
fn t_w3r5_01_quest_meta_flat_cd_offers_and_fifo_spent_facts_eviction() {
    let mut db = WorldDb::new();
    let p1 = PersonId::from_u32(1).expect("p1");
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            is_player: true,
            ..PersonRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(p1));

    let mut qm = OrdMap::new();
    qm.insert("id".to_owned(), json!("w_quest_meta"));
    qm.insert("cd:p2:tpl_expired".to_owned(), json!(799));
    qm.insert("cd:p2:tpl_boundary".to_owned(), json!(801));
    qm.insert("cd:p2:tpl_active".to_owned(), json!(820));
    qm.insert("offers_count_p1|799".to_owned(), json!(3));
    qm.insert("offers_count_p1|800".to_owned(), json!(2));
    qm.insert("offers_count_p1|801".to_owned(), json!(1));

    // Seed 2 untracked legacy keys + 508 tracked `z_old_*` + 10 freshly spent `a_fresh_*` (520 > 512).
    let mut sf = serde_json::Map::new();
    let mut order: Vec<Value> = Vec::with_capacity(518);
    sf.insert("z_legacy_0|leg".to_owned(), Value::Bool(true));
    sf.insert("z_legacy_1|leg".to_owned(), Value::Bool(true));
    for i in 0..508 {
        let k = format!("z_old_{i:03}|f{i}");
        sf.insert(k.clone(), Value::Bool(true));
        order.push(Value::String(k));
    }
    for i in 0..10 {
        let k = format!("a_fresh_{i:02}|fn{i}");
        sf.insert(k.clone(), Value::Bool(true));
        order.push(Value::String(k));
    }
    qm.insert("spent_facts".to_owned(), Value::Object(sf));
    qm.insert("spent_facts_order".to_owned(), Value::Array(order));
    db.world.extras.insert("w_quest_meta".to_owned(), qm);

    let rep = s11_prune(&mut db, 200, 1, 801, Some(p1), &PruneConfig::default());
    assert!(rep.pruned_event_state >= 12);

    let qm_after = db.world.extras.get("w_quest_meta").expect("w_quest_meta");
    assert!(qm_after.get("cd:p2:tpl_expired").is_none());
    assert!(qm_after.get("cd:p2:tpl_boundary").is_none());
    assert_eq!(qm_after.get("cd:p2:tpl_active"), Some(&json!(820)));
    assert!(qm_after.get("offers_count_p1|799").is_none());
    assert!(qm_after.get("offers_count_p1|800").is_none());
    assert_eq!(qm_after.get("offers_count_p1|801"), Some(&json!(1)));

    let sf_after = qm_after
        .get("spent_facts")
        .and_then(Value::as_object)
        .expect("spent_facts");
    assert_eq!(sf_after.len(), 512);
    assert!(!sf_after.contains_key("z_legacy_0|leg"));
    assert!(!sf_after.contains_key("z_legacy_1|leg"));
    for i in 0..6 {
        assert!(
            !sf_after.contains_key(&format!("z_old_{i:03}|f{i}")),
            "oldest tracked z_old_{i:03} must be evicted first"
        );
    }
    assert!(sf_after.contains_key("z_old_006|f6"));
    for i in 0..10 {
        let k = format!("a_fresh_{i:02}|fn{i}");
        assert_eq!(
            sf_after.get(&k),
            Some(&Value::Bool(true)),
            "freshly spent {k} must survive with Bool(true)"
        );
    }
    let ord_after = qm_after
        .get("spent_facts_order")
        .and_then(Value::as_array)
        .expect("spent_facts_order");
    assert_eq!(ord_after.len(), 512);
    let tail: Vec<&str> = ord_after[502..].iter().filter_map(Value::as_str).collect();
    let expected_tail: Vec<String> = (0..10).map(|i| format!("a_fresh_{i:02}|fn{i}")).collect();
    assert_eq!(tail, expected_tail);
}

#[test]
fn t_w3r5_02_active_arc_allowlist_gcs_recent_closed_and_evicted_arc_items() {
    let mut db = WorldDb::new();
    let p_live = PersonId::from_u32(1).expect("p1");
    db.upsert_person(
        p_live,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            realm_index: 0,
            ..PersonRecord::default()
        },
    );
    let p_dead = mk_dead_person(&mut db, 2, 180, false);

    let mut w_arcs = OrdMap::new();
    w_arcs.insert(
        "active".to_owned(),
        json!([{"arc_id": "arc_live", "state": "STAGE_ACTIVE", "roles": {"lead_a": "p1"}}]),
    );
    w_arcs.insert("recent_closed_ids".to_owned(), json!(["arc_recent_closed"]));
    w_arcs.insert("arcs".to_owned(), json!([]));
    db.world.w_npc_arcs = Some(w_arcs);

    // Dead-stranger / unowned mundane items for Summer GC:
    let i_dead_live = mk_mundane_item(&mut db, 1, &p_dead.to_string(), Some("arc_live"));
    let i_dead_recent = mk_mundane_item(&mut db, 2, &p_dead.to_string(), Some("arc_recent_closed"));
    let i_dead_evicted = mk_mundane_item(&mut db, 3, "", Some("arc_evicted_ancient"));

    // Living realm-0 NPC unequipped mundane items (`cap = 0`) for Autumn clutter GC:
    let i_clutter_live = mk_mundane_item(&mut db, 4, "p1", Some("arc_live"));
    let i_clutter_recent = mk_mundane_item(&mut db, 5, "p1", Some("arc_recent_closed"));
    let i_clutter_evicted = mk_mundane_item(&mut db, 6, "p1", Some("arc_evicted_ancient"));

    let cfg = PruneConfig::default();
    let su = s11_prune(&mut db, 200, 1, 801, None, &cfg);
    assert_eq!(su.gc_items, 2);
    assert!(db.items.get(i_dead_live).is_some(), "active arc item kept");
    assert!(
        db.items.get(i_dead_recent).is_none(),
        "recent_closed_ids item must be GC'd"
    );
    assert!(
        db.items.get(i_dead_evicted).is_none(),
        "ring-buffer-evicted ancient arc item must be GC'd"
    );

    let au = s11_prune(&mut db, 200, 2, 802, None, &cfg);
    assert_eq!(au.clutter_removed, 2);
    assert!(
        db.items.get(i_clutter_live).is_some(),
        "living NPC active-arc item kept"
    );
    assert!(
        db.items.get(i_clutter_recent).is_none(),
        "living NPC recent_closed_ids item must be GC'd"
    );
    assert!(
        db.items.get(i_clutter_evicted).is_none(),
        "living NPC evicted-arc item must be GC'd"
    );
    db.audit().expect("audit clean after T-W3R5-02");
}

#[test]
fn t_w3r5_03_ruin_sweep_protects_all_7_live_ref_sources_and_bumps_epoch_on_delete() {
    let mut db = WorldDb::new();
    let l1 = PlaceId::from_u32(1).expect("l1");
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Anchor".to_owned(),
            kind: Some("town".to_owned()),
            tile: Some(json!([10, 10])),
            links: vec![PlaceLinkEntry {
                to: "l106".to_owned(),
                seasons: 1.0,
                kind: "road".to_owned(),
                km: 100.0,
            }],
            ..PlaceRecord::default()
        },
    );

    let mk_expired_ruin = |db: &mut WorldDb, raw: u32| -> PlaceId {
        let pl_id = PlaceId::from_u32(raw).expect("ruin id");
        let mut extras = OrdMap::new();
        extras.insert("npc_ruin".to_owned(), Value::Bool(true));
        db.upsert_place(
            pl_id,
            PlaceRecord {
                id: pl_id.to_string(),
                name: format!("Expired {raw}"),
                kind: Some("abode".to_owned()),
                hidden: Some(true),
                tile: Some(json!([raw as i64, 1])),
                qi: Some(json!({"abode": {"state": "expired", "npc_ruin": true}})),
                extras,
                ..PlaceRecord::default()
            },
        );
        pl_id
    };

    let ruins: Vec<PlaceId> = (101..=107).map(|n| mk_expired_ruin(&mut db, n)).collect();

    // l101: referenced by `db.quests` (`stages[0]["place_id"]`)
    let mut qf = OrdMap::new();
    qf.insert("id".to_owned(), json!("q101"));
    qf.insert("stages".to_owned(), json!([{"place_id": "l101"}]));
    db.quests.insert(
        "q101".to_owned(),
        QuestRecord {
            id: "q101".to_owned(),
            fields: qf,
        },
    );

    // l102: referenced by `db.event_store` (`followups.hook_place_id` + `stories` + `flags`)
    db.event_store.set_followup(EventFollowupRecord {
        id: "u102".to_owned(),
        hook_place_id: "l102".to_owned(),
        ..EventFollowupRecord::default()
    });
    db.event_store.stories.insert(
        "a102".to_owned(),
        EventStoryRecord {
            id: "a102".to_owned(),
            scopes: json!({"site": "l102"}),
            ..EventStoryRecord::default()
        },
    );
    db.event_store.set_flag(EventFlagRecord {
        id: "flag:102".to_owned(),
        scope_id: "l102".to_owned(),
        ..EventFlagRecord::default()
    });

    // l103: referenced by active `w_npc_arcs["active"]` (`place_id`)
    let mut w_arcs = OrdMap::new();
    w_arcs.insert(
        "active".to_owned(),
        json!([{"arc_id": "arc103", "state": "STAGE_ACTIVE", "place_id": "l103"}]),
    );
    db.world.w_npc_arcs = Some(w_arcs);

    // l104: referenced by `w_world_ledgers["ruins"]` (`place_id`)
    let mut wl = OrdMap::new();
    wl.insert("ruins".to_owned(), json!([{"place_id": "l104"}]));
    db.world.w_world_ledgers = Some(wl);

    // l105: referenced by living NPC `agent["travel"]["dest"]`
    let p_trav = PersonId::from_u32(105).expect("p105");
    db.upsert_person(
        p_trav,
        PersonRecord {
            id: "p105".to_owned(),
            alive: true,
            agent: Some(json!({"travel": {"dest": "l105"}})),
            ..PersonRecord::default()
        },
    );

    // l106: referenced by `l1.links` (set above)
    // l107: referenced by `p.birthplace` & `p.extras["death_place_id"]`
    let p_bio = mk_dead_person(&mut db, 107, 150, false);
    if let Some(p) = db.people.get_mut(p_bio) {
        p.birthplace = Some("l107".to_owned());
        p.extras.insert("death_place_id".to_owned(), json!("l107"));
    }

    let gd = GameData::empty();
    let ep_protected = db.places_tile_epoch();
    let _ = s6_abode(&gd, &mut db, "ref_guard", 500);
    for &pl_id in &ruins {
        assert!(
            db.places.get(pl_id).is_some(),
            "referenced expired ruin {pl_id} must NOT be deleted"
        );
    }
    assert_eq!(db.places_tile_epoch(), ep_protected);

    // Clear all 7 reference sources -> next `s6_abode` deletes all 7 & bumps epoch +7.
    db.quests.clear();
    let _ = db.event_store.remove_followup("u102");
    let _ = db.event_store.stories.shift_remove("a102");
    let _ = db.event_store.remove_flag("flag:102");
    db.world.w_npc_arcs = None;
    db.world.w_world_ledgers = None;
    if let Some(p) = db.people.get_mut(p_trav) {
        p.agent = None;
    }
    if let Some(pl) = db.places.get_mut(l1) {
        pl.links.clear();
    }
    if let Some(p) = db.people.get_mut(p_bio) {
        p.birthplace = None;
        p.extras.shift_remove("death_place_id");
    }

    let ep_before_sweep = db.places_tile_epoch();
    let _ = s6_abode(&gd, &mut db, "ref_guard", 501);
    for &pl_id in &ruins {
        assert!(
            db.places.get(pl_id).is_none(),
            "unreferenced expired ruin {pl_id} must be deleted after refs clear"
        );
    }
    assert_eq!(
        db.places_tile_epoch(),
        ep_before_sweep + 7,
        "deleting 7 ruins via remove_place must bump places_tile_epoch by +7"
    );
    db.audit().expect("audit clean after T-W3R5-03");
}
