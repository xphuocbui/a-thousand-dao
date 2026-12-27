//! Wave 13 Sub-Lane 3B regression tests for `demographics/**` and `pruning/**`
//! (`RC6-03-P1-30..36`, `RC6-03-P2-31`, `RC6-03-P2-33`, `RC6-03-P3-12`).

use std::num::NonZeroU32;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{
    BtFateRecord, DataVal, EventFlagRecord, EventRecord, EventStoryRecord, FsAssetSource, GameData,
    ItemRecord, PersonRecord, PlaceRecord, SectRecord,
};
use sim_state::{Holder, WorldDb};
use sim_world::demographics::{
    DeathRequest, DuelConfig, S2Config, is_duelist_watched, npc_death, owner_has_active_beast_pen,
    run_s2_people, run_s5_duels, sect_effective_capacity,
};
use sim_world::pruning::{
    PruneConfig, compact_living_npc_item_clutter, gc_mundane_dead_and_unowned_items,
    prune_old_events, s11_prune,
};
use sim_world::sects::SectEconomyConfig;
use sim_world::ties::TiesConfig;

fn load_game_data() -> Result<GameData, String> {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let assets_data = root
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data");
    let src = FsAssetSource::new(assets_data, None);
    GameData::load(&src).map_err(|e| format!("load GameData: {e}"))
}

fn mk_person(db: &mut WorldDb, raw: u32, realm_index: i64, age: f64) -> PersonId {
    assert!(raw > 0);
    let pid = PersonId::new(NonZeroU32::new(raw).unwrap_or(NonZeroU32::MIN));
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: format!("NPC {raw}"),
            alive: true,
            age,
            born_year: Some(1200 - age as i64),
            realm_index,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            power: Some(100.0 * (realm_index as f64 + 1.0)),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(pid), 0.0);
    pid
}

fn mk_place(db: &mut WorldDb, raw: u32, qi: Option<Value>) -> PlaceId {
    assert!(raw > 0);
    let lid = PlaceId::new(NonZeroU32::new(raw).unwrap_or(NonZeroU32::MIN));
    db.upsert_place(
        lid,
        PlaceRecord {
            id: lid.to_string(),
            name: format!("Place {raw}"),
            qi,
            ..PlaceRecord::default()
        },
    );
    lid
}

fn assert_db_clean(db: &WorldDb) {
    assert_eq!(db.audit().err(), None, "WorldDb::audit must pass");
    assert!(
        db.ledger_gap().abs() < 1e-5,
        "ledger_gap must stay 0 (got {})",
        db.ledger_gap()
    );
}

#[test]
fn p1_30_owner_has_active_beast_pen_exact_key_level_dormant() {
    let mut db = WorldDb::new();
    let owner = mk_person(&mut db, 1, 2, 40.0);
    let pid_s = owner.to_string();
    let check = |db: &mut WorldDb, raw: u32, qi: Value| -> bool {
        let lid = mk_place(db, raw, Some(qi));
        owner_has_active_beast_pen(db, owner, Some(&lid.to_string()))
    };
    // (a) `works["beast_pen"].level = 1` and `layer1[pid]["beast_pen"].level = 2`, not dormant -> true.
    assert!(check(
        &mut db,
        1,
        json!({"abode": {"owner": pid_s, "grade": 1, "state": "claimed", "dormant": []}, "works": {"beast_pen": {"level": 1}}})
    ));
    assert!(check(
        &mut db,
        5,
        json!({"abode": {"owner": pid_s, "grade": 1, "state": "claimed", "dormant": []}, "layer1": {pid_s.clone(): {"beast_pen": {"level": 2}}}})
    ));
    // (b) `level = 0`, (c) dormant `"beast_pen"`, (d) `grade = 3` / bogus `"w:beast_pen"` -> false.
    assert!(!check(
        &mut db,
        2,
        json!({"abode": {"owner": pid_s, "grade": 2, "state": "claimed", "dormant": []}, "works": {"beast_pen": {"level": 0}}})
    ));
    assert!(!check(
        &mut db,
        3,
        json!({"abode": {"owner": pid_s, "grade": 2, "state": "claimed", "dormant": ["beast_pen"]}, "works": {"beast_pen": {"level": 1}}})
    ));
    assert!(!check(
        &mut db,
        4,
        json!({"abode": {"owner": pid_s, "grade": 3, "state": "claimed", "dormant": []}, "works": {"w:beast_pen": {"level": 2}}})
    ));
    assert_db_clean(&db);
}

#[test]
fn p1_31_sect_effective_capacity_uses_institutions_and_mult() {
    let mut db = WorldDb::new();
    let eco = SectEconomyConfig::default();
    let s1 = SectId::from_u32(1).expect("s1");
    let rec_a = SectRecord {
        id: s1.to_string(),
        name: "Test Sect".to_owned(),
        kind: Some("minor".to_owned()),
        status: Some("active".to_owned()),
        capacity_mult: Some(1.5),
        levels: Some(json!({"holdings": 5, "institutions": 1})),
        ..SectRecord::default()
    };
    db.upsert_sect(s1, rec_a.clone());
    let cap_a = sect_effective_capacity(&eco, &db, s1, &rec_a);

    // Changing `"holdings"` from 5 to 12 must have ZERO effect on capacity.
    let rec_b = SectRecord {
        levels: Some(json!({"holdings": 12, "institutions": 1})),
        ..rec_a.clone()
    };
    db.upsert_sect(s1, rec_b.clone());
    let cap_b = sect_effective_capacity(&eco, &db, s1, &rec_b);
    assert!((cap_a - cap_b).abs() < 1e-9);

    // Expected exact Formula F2: `floor(cap_base_minor * 1.5 * (1 + intake_i * 1) + 1e-6)`.
    let expected = ((eco.cap_base_minor as f64) * 1.5 * (1.0 + eco.intake_i * 1.0) + 1e-6).floor();
    assert!((cap_a - expected).abs() < 1e-9);

    // Increasing `"institutions"` from 1 to 4 strictly increases capacity.
    let rec_c = SectRecord {
        levels: Some(json!({"holdings": 1, "institutions": 4})),
        ..rec_a
    };
    db.upsert_sect(s1, rec_c.clone());
    let cap_c = sect_effective_capacity(&eco, &db, s1, &rec_c);
    assert!(cap_c > cap_a);
    assert_db_clean(&db);
}

#[test]
fn p1_32_credit_level_peak_points_when_gd_none() {
    let gd = load_game_data().expect("load GameData");
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1, None);
    let stage_npc = mk_person(&mut db, 1, 0, 20.0);
    let bt_npc = mk_person(&mut db, 2, 0, 25.0);

    if let Some(p) = db.people.get_mut(stage_npc) {
        p.stage = 0;
        p.level = 1;
        p.level_peak = 1;
        p.tree_points = Some(2);
    }
    if let Some(p) = db.people.get_mut(bt_npc) {
        p.stage = 3;
        p.level = 10;
        p.level_peak = 10;
        p.tree_points = Some(50);
        p.bt_fate = Some(BtFateRecord {
            realm: Some(0),
            ok: Some(true),
            authored: None,
        });
    }

    let cfg = S2Config {
        cult_mult: 1000.0,        // Guaranteed stage-up
        fated_bt_per_season: 1.0, // Guaranteed breakthrough
        ..S2Config::default()
    };
    let mut rng = GodotPcg32::keyed(7, "p1_32");
    let out = run_s2_people(&mut db, &cfg, 1205, 0, 7, &mut rng);

    assert!(out.stage_ups.contains(&stage_npc));
    assert!(out.breakthroughs.contains(&bt_npc));

    let p_stage = db.people.get(stage_npc).expect("stage_npc");
    let expected_stage_delta =
        sim_rules::cultivation::ladder::points_total(&gd, p_stage.level_peak)
            - sim_rules::cultivation::ladder::points_total(&gd, 1);
    assert_eq!(p_stage.tree_points, Some(2 + expected_stage_delta));
    assert!(
        expected_stage_delta > p_stage.level_peak - 1,
        "must include small-stage bonus"
    );

    let p_bt = db.people.get(bt_npc).expect("bt_npc");
    let expected_bt_delta = sim_rules::cultivation::ladder::points_total(&gd, p_bt.level_peak)
        - sim_rules::cultivation::ladder::points_total(&gd, 10);
    assert_eq!(p_bt.tree_points, Some(50 + expected_bt_delta));
    assert!(
        expected_bt_delta >= 31,
        "must include great breakthrough bonus (+30 + 1)"
    );
    assert_db_clean(&db);
}

#[test]
fn p1_33_s2_people_skips_player_beasts_and_decrements_realm_snaps() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1, None);
    let player = mk_person(&mut db, 1, 2, 40.0);
    db.try_switch_player(Some(player)).expect("player");

    // Old player-owned beast (`age >= beast_lifespan`) must NOT age/die or enter `out.npc_beasts`.
    let p_beast = PersonId::from_u32(2).expect("p2");
    db.upsert_person(
        p_beast,
        PersonRecord {
            id: p_beast.to_string(),
            name: "Player Spirit Fox".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some(player.to_string()),
            realm_index: 0,
            age: 200.0,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p_beast), 0.0);

    // 5 HT NPCs: `p3` dies of old age, `p4..p7` survive. Then `p8` (NA stage 3) rolls breakthrough
    // with `ht_damp_at_5 = 0.0`: succeeds ONLY if `p3`'s death decremented `snap_ht` from 5 -> 4.
    let dying_ht = mk_person(&mut db, 3, 4, 2005.0);
    let _ht4 = mk_person(&mut db, 4, 4, 500.0);
    let _ht5 = mk_person(&mut db, 5, 4, 500.0);
    let _ht6 = mk_person(&mut db, 6, 4, 500.0);
    let _ht7 = mk_person(&mut db, 7, 4, 500.0);
    let na_cand = mk_person(&mut db, 8, 3, 300.0);
    if let Some(p) = db.people.get_mut(na_cand) {
        p.stage = 3;
        p.level = 100;
        p.level_peak = 100;
        p.bt_fate = Some(BtFateRecord {
            realm: Some(3),
            ok: Some(true),
            authored: None,
        });
    }

    let cfg = S2Config {
        fated_bt_per_season: 1.0,
        ht_damp_at_5: 0.0,
        ht_damp_at_6: 0.0,
        ..S2Config::default()
    };
    let mut rng = GodotPcg32::keyed(13, "p1_33");
    let out = run_s2_people(&mut db, &cfg, 1210, 0, 13, &mut rng);

    let pb = db.people.get(p_beast).expect("player beast");
    assert!(pb.alive, "player beast must never be killed by NPC S2 loop");
    assert!(
        (pb.age - 200.0).abs() < 1e-9,
        "player beast must not be aged by NPC S2 loop"
    );
    assert!(!out.npc_beasts.contains(&p_beast));
    assert!(out.deaths.contains(&dying_ht));
    assert!(
        out.breakthroughs.contains(&na_cand),
        "dying HT NPC must decrement snap_ht from 5 -> 4 so NA candidate can break through"
    );
    assert_db_clean(&db);
}

#[test]
fn p1_34_duels_is_watched_checks_typed_observer_watched() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1, None);
    let a = mk_person(&mut db, 1, 2, 40.0);
    let b = mk_person(&mut db, 2, 2, 40.0);
    db.people.get_mut(a).expect("a").observer_watched = Some(true);
    assert!(db.world.w_observer_state.is_none());
    assert!(is_duelist_watched(&db, a));
    assert!(!is_duelist_watched(&db, b));

    let cfg = DuelConfig {
        event_chance_per_season: 1.0,
        duel_kill_p: 0.0,
        ..DuelConfig::default()
    };
    let mut rng = GodotPcg32::keyed(99, "p1_34");
    let res = run_s5_duels(&mut db, &cfg, 1210, 0, 99, &mut rng);
    assert!(res.duel_fired);
    let replays = db
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("replay_descriptors"))
        .and_then(Value::as_array)
        .expect("replay_descriptors must be captured");
    assert_eq!(replays.len(), 1);
    assert_db_clean(&db);
}

#[test]
fn p1_35_prune_old_events_immortal_news_data_keys_and_newest_256() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1, None);
    let player = mk_person(&mut db, 1, 2, 40.0);
    db.try_switch_player(Some(player)).expect("player");
    let watched_npc = mk_person(&mut db, 2, 1, 30.0);
    db.people
        .get_mut(watched_npc)
        .expect("watched")
        .observer_watched = Some(true);
    let ledger_npc = mk_person(&mut db, 3, 2, 50.0);

    // Nested `w_world_ledgers` entry referencing `ledger_npc`.
    let mut wl = OrdMap::new();
    wl.insert(
        "wars".to_owned(),
        json!([{"summary": {"commanders": [ledger_npc.to_string()]}}]),
    );
    db.world.w_world_ledgers = Some(wl);

    let add_ev = |db: &mut WorldDb,
                  raw: u32,
                  year: i64,
                  ev_type: &str,
                  news: bool,
                  people: Vec<Value>,
                  data: Option<Value>|
     -> EventId {
        let eid = EventId::from_u32(raw).expect("eid");
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year,
                season: 0,
                event_type: Some(ev_type.to_owned()),
                people,
                news: Some(news),
                data,
                ..EventRecord::default()
            },
        );
        eid
    };
    // 1. Immortal `news: true` lethal `coloc_duel`.
    let e_news = add_ev(
        &mut db,
        1,
        1200,
        "coloc_duel",
        true,
        Vec::new(),
        Some(json!({"lethal": true, "news": true})),
    );
    // 2. Player referenced ONLY via `data["killer_id"]`.
    let e_killer = add_ev(
        &mut db,
        2,
        1200,
        "npc_agency",
        false,
        Vec::new(),
        Some(json!({"killer_id": player.to_string()})),
    );
    // 3. Non-agency event involving nested `w_world_ledgers` actor.
    let e_ledger = add_ev(
        &mut db,
        3,
        1200,
        "rumor_note",
        false,
        vec![json!(ledger_npc.to_string())],
        None,
    );
    // 4. `cast_life` rel-lull with falsy `"tier": null` / `"id": ""` -> MUST prune.
    let e_lull = add_ev(
        &mut db,
        4,
        1200,
        "cast_life",
        false,
        Vec::new(),
        Some(json!({"rel_lull_kind": "quiet_tea", "tier": null, "id": ""})),
    );
    // 5. Non-agency event with key presence `"tier": null` -> MUST survive (`RC6_03` §2 nuance).
    let e_non_agency_key = add_ev(
        &mut db,
        5,
        1200,
        "custom_world_log",
        false,
        Vec::new(),
        Some(json!({"tier": null})),
    );
    // 6. 300 old watched agency events with years 1200..1499 -> newest 256 (years 1244..1499) retained.
    for i in 0..300_u32 {
        let _ = add_ev(
            &mut db,
            100 + i,
            1200 + i64::from(i),
            "npc_agency",
            false,
            vec![json!(watched_npc.to_string())],
            None,
        );
    }

    let pruned = prune_old_events(&mut db, 1600, Some(player), 50, 10);
    assert_eq!(pruned, 301);
    assert!(
        db.events.get(e_news).is_some(),
        "immortal news must survive"
    );
    assert!(
        db.events.get(e_killer).is_some(),
        "data[killer_id] player event must survive"
    );
    assert!(
        db.events.get(e_ledger).is_some(),
        "nested world-ledger actor event must survive"
    );
    assert!(db.events.get(e_lull).is_none(), "cast_life lull must prune");
    assert!(
        db.events.get(e_non_agency_key).is_some(),
        "non-agency key presence must survive"
    );

    let archived = db
        .world
        .w_observer_state
        .as_ref()
        .and_then(|o| o.get("archived_events"))
        .and_then(Value::as_array)
        .expect("archived_events");
    assert_eq!(archived.len(), 256);
    assert_eq!(
        archived
            .first()
            .and_then(|v| v.get("year"))
            .and_then(Value::as_i64),
        Some(1244)
    );
    assert_eq!(
        archived
            .last()
            .and_then(|v| v.get("year"))
            .and_then(Value::as_i64),
        Some(1499)
    );
    assert_db_clean(&db);
}

#[test]
fn p1_36_gc_items_exempts_cast_active_arc_and_immediate_stranger_gc() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1, None);
    let dead_cast = mk_person(&mut db, 1, 1, 50.0);
    let dead_arc = mk_person(&mut db, 2, 1, 50.0);
    let dead_stranger = mk_person(&mut db, 3, 1, 50.0);
    let prior_pl = mk_person(&mut db, 4, 0, 30.0);

    db.people.get_mut(dead_cast).expect("dc").cast_key = Some("cast_hero".to_owned());
    for pid in [dead_cast, dead_arc, dead_stranger] {
        db.set_person_alive(pid, false).expect("dead");
        db.people.get_mut(pid).expect("p").death_year = Some(1209);
    }
    let mut arcs = OrdMap::new();
    arcs.insert(
        "active".to_owned(),
        json!([{"arc_id": "arc1", "roles": {"lead_a": dead_arc.to_string()}}]),
    );
    db.world.w_npc_arcs = Some(arcs);
    db.people
        .get_mut(prior_pl)
        .expect("pp")
        .extras
        .insert("prior_player".to_owned(), json!(true));

    let mk_item = |db: &mut WorldDb, raw: u32, owner: Option<String>| -> ItemId {
        let iid = ItemId::from_u32(raw).expect("iid");
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                name: Some(format!("Mundane {raw}")),
                kind: Some("material".to_owned()),
                rarity: Some(1),
                tier: Some(1),
                owner_id: owner,
                ..ItemRecord::default()
            },
        );
        iid
    };
    let i_cast = mk_item(&mut db, 1, Some(dead_cast.to_string()));
    let i_arc = mk_item(&mut db, 2, Some(dead_arc.to_string()));
    let i_stranger = mk_item(&mut db, 3, Some(dead_stranger.to_string()));
    let i_unowned = mk_item(&mut db, 4, None);
    let i_place_lost = mk_item(&mut db, 5, Some("l1".to_owned()));
    if let Some(it) = db.items.get_mut(i_place_lost) {
        it.lost = Some(true);
        it.lost_since = Some(1209);
    }
    let i_prior_1 = mk_item(&mut db, 6, Some(prior_pl.to_string()));
    let i_prior_2 = mk_item(&mut db, 7, Some(prior_pl.to_string()));

    // 1 year after death (far below `lost_decay_years = 30`): dead stranger & unowned GC immediately;
    // dead cast, dead active-arc, and bare-place lost item survive.
    let removed = gc_mundane_dead_and_unowned_items(&mut db, 1210, 30);
    assert_eq!(removed, 2);
    assert!(db.items.get(i_cast).is_some());
    assert!(db.items.get(i_arc).is_some());
    assert!(db.items.get(i_stranger).is_none());
    assert!(db.items.get(i_unowned).is_none());
    assert!(db.items.get(i_place_lost).is_some());

    // Living clutter compaction exempts `prior_player` even at realm 0 (`cap = 0`).
    let clutter = compact_living_npc_item_clutter(&mut db, None, 1, 3, None, 1);
    assert_eq!(clutter, 0);
    assert!(db.items.get(i_prior_1).is_some());
    assert!(db.items.get(i_prior_2).is_some());
    assert_db_clean(&db);
}

#[test]
fn p2_31_default_heir_stage_tiebreak_war_drop_home_fallback_and_duel_killer_loot() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1, None);
    let _l2 = mk_place(&mut db, 2, None);

    // 1. `default_heir_of` compares `(realm_index, stage, numeric id)`, NOT `power`.
    let parent = mk_person(&mut db, 1, 2, 80.0);
    let child_low_stage_hi_pow = mk_person(&mut db, 2, 1, 30.0);
    let child_hi_stage_lo_pow = mk_person(&mut db, 3, 1, 28.0);
    if let Some(p) = db.people.get_mut(child_low_stage_hi_pow) {
        p.parent_id = Some(parent.to_string());
        p.stage = 0;
        p.power = Some(9_999.0);
    }
    if let Some(p) = db.people.get_mut(child_hi_stage_lo_pow) {
        p.parent_id = Some(parent.to_string());
        p.stage = 2;
        p.power = Some(100.0);
    }
    let chosen = npc_death(
        &mut db,
        &DeathRequest {
            person_id: parent,
            year: 1210,
            season: 0,
            cause: "Old Age",
            cause_key: "old_age",
            killer: None,
            heir: None,
            next_player_id: None,
        },
    )
    .expect("death");
    assert_eq!(chosen, Some(child_hi_stage_lo_pow));

    // 2. Non-war lethal duel routes unbound items to living killer.
    let victim = mk_person(&mut db, 4, 1, 35.0);
    let killer = mk_person(&mut db, 5, 1, 35.0);
    let loot_id = ItemId::from_u32(1).expect("i1");
    db.upsert_item(
        loot_id,
        ItemRecord {
            id: loot_id.to_string(),
            name: Some("Spirit Sword".to_owned()),
            owner_id: Some(victim.to_string()),
            ..ItemRecord::default()
        },
    );
    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: victim,
            year: 1210,
            season: 1,
            cause: "Duel",
            cause_key: "duel",
            killer: Some(killer),
            heir: Some(child_hi_stage_lo_pow),
            next_player_id: None,
        },
    )
    .expect("duel death");
    assert_eq!(
        db.items.get(loot_id).and_then(|i| i.owner_id.as_deref()),
        Some(killer.to_string().as_str())
    );

    // 3. War death with empty `location_id` falls back to `home_id` instead of orphaning (`None`).
    let soldier = mk_person(&mut db, 6, 1, 35.0);
    let _ = db.set_person_location(soldier, None);
    db.people.get_mut(soldier).expect("soldier").home_id = Some("l2".to_owned());
    let war_item = ItemId::from_u32(2).expect("i2");
    db.upsert_item(
        war_item,
        ItemRecord {
            id: war_item.to_string(),
            name: Some("War Banner".to_owned()),
            owner_id: Some(soldier.to_string()),
            ..ItemRecord::default()
        },
    );
    let _ = npc_death(
        &mut db,
        &DeathRequest {
            person_id: soldier,
            year: 1210,
            season: 2,
            cause: "War",
            cause_key: "war",
            killer: None,
            heir: None,
            next_player_id: None,
        },
    )
    .expect("war death");
    assert_eq!(
        db.items.get(war_item).and_then(|i| i.owner_id.as_deref()),
        Some("l2")
    );
    assert_db_clean(&db);
}

#[test]
fn p2_33_winter_cast_compaction_watchlist_invariant_blockers_and_spring_protections() {
    // 1. ADR-0002 / ADR-0017: Winter compaction MUST be identical with or without observer watchlist!
    let run_winter = |watched: bool| -> (usize, Option<bool>) {
        let mut db = WorldDb::new();
        let _l1 = mk_place(&mut db, 1, None);
        let cast_dead = mk_person(&mut db, 1, 2, 80.0);
        db.set_person_alive(cast_dead, false).expect("dead");
        if let Some(p) = db.people.get_mut(cast_dead) {
            p.cast_key = Some("legend_1".to_owned());
            p.death_year = Some(1200);
            if watched {
                p.observer_watched = Some(true);
            }
        }
        if watched {
            let mut obs = OrdMap::new();
            obs.insert("watchlist_npcs".to_owned(), json!([cast_dead.to_string()]));
            db.world.w_observer_state = Some(obs);
        }
        let rep = s11_prune(&mut db, 1240, 3, 4963, None, &PruneConfig::default());
        assert_db_clean(&db);
        (
            rep.compacted_cast,
            db.people.get(cast_dead).and_then(|p| p.cast_compacted),
        )
    };
    let unwatched = run_winter(false);
    let watched = run_winter(true);
    assert_eq!(unwatched, (1, Some(true)));
    assert_eq!(
        watched, unwatched,
        "Winter dead-cast compaction MUST ignore observer_watched & w_observer_state"
    );

    // 2. Winter slims ledger-blocked non-cast dead records, and Spring protects prior-player met_list,
    // active `event_stories`, and non-world `event_flags`.
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1, None);
    let ledger_dead = mk_person(&mut db, 10, 1, 60.0);
    let prior_pl = mk_person(&mut db, 11, 1, 60.0);
    let met_by_prior = mk_person(&mut db, 12, 0, 40.0);
    let story_dead = mk_person(&mut db, 13, 0, 40.0);
    let flag_dead = mk_person(&mut db, 14, 0, 40.0);
    for pid in [ledger_dead, met_by_prior, story_dead, flag_dead] {
        db.set_person_alive(pid, false).expect("dead");
        db.people.get_mut(pid).expect("p").death_year = Some(1200);
    }
    if let Some(pp) = db.people.get_mut(prior_pl) {
        pp.extras.insert("prior_player".to_owned(), json!(true));
        pp.met_list.push(json!(met_by_prior.to_string()));
    }
    let mut wl = OrdMap::new();
    wl.insert(
        "dynasties".to_owned(),
        json!({"founder_id": ledger_dead.to_string()}),
    );
    db.world.w_world_ledgers = Some(wl);
    db.event_store.stories.insert(
        "st1".to_owned(),
        EventStoryRecord {
            id: "st1".to_owned(),
            status: "active".to_owned(),
            root_id: story_dead.to_string(),
            ..EventStoryRecord::default()
        },
    );
    db.event_store.set_flag(EventFlagRecord {
        id: format!("flag:{}|mark", flag_dead),
        kind: "flag".to_owned(),
        scope_id: flag_dead.to_string(),
        name: "mark".to_owned(),
        value: json!(true),
        ..EventFlagRecord::default()
    });

    // Winter slims `ledger_dead` (blocked by `w_world_ledgers`).
    let wrep = s11_prune(&mut db, 1240, 3, 4963, None, &PruneConfig::default());
    assert_eq!(wrep.compacted_cast, 1);
    assert_eq!(
        db.people.get(ledger_dead).and_then(|p| p.cast_compacted),
        Some(true)
    );

    // Spring protects `met_by_prior`, `story_dead`, and `flag_dead` from stranger stubbing.
    let srep = s11_prune(&mut db, 1241, 0, 4964, None, &PruneConfig::default());
    assert_eq!(srep.compacted_strangers, 0);
    for pid in [met_by_prior, story_dead, flag_dead] {
        assert_ne!(db.people.get(pid).and_then(|p| p.compacted), Some(true));
    }
    assert_db_clean(&db);
}

#[test]
fn p3_12_ties_and_prune_config_from_game_data() {
    let mut gd = load_game_data().expect("load GameData");
    let tcfg = TiesConfig::from_game_data(&gd);
    assert_eq!(tcfg.cap_ordinary, 6);
    assert_eq!(tcfg.cap_notable, 16);
    assert_eq!(tcfg.feud_threshold, 90);
    assert!((tcfg.pin_dao_lu - 50.0).abs() < 1e-9);

    let pcfg = PruneConfig::from_game_data(&gd);
    assert_eq!(pcfg.npc_agency_keep_years, 10);
    assert_eq!(pcfg.lost_decay_years, 30);
    assert_eq!(pcfg.settled_auction_retention_seasons, 8);

    // Override live GameData fields and verify loaders reflect them.
    gd.npc_relationships
        .config
        .insert("feud_threshold".to_owned(), DataVal::Int(75));
    gd.npc_agency
        .config
        .insert("npc_agency_keep_years".to_owned(), DataVal::Int(14));
    gd.items_rarity.lost_decay_years = 45;
    if let Some(DataVal::Map(auc)) = gd.economy.sections.get_mut("auction") {
        auc.insert("settled_retention_seasons".to_owned(), DataVal::Int(12));
    }
    assert_eq!(TiesConfig::from_game_data(&gd).feud_threshold, 75);
    let pcfg2 = PruneConfig::from_game_data(&gd);
    assert_eq!(pcfg2.npc_agency_keep_years, 14);
    assert_eq!(pcfg2.lost_decay_years, 45);
    assert_eq!(pcfg2.settled_auction_retention_seasons, 12);
}
