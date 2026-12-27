//! Wave 13 Sub-Lane `4A` regression tests — Cast-Life scenarios, natal sync, featured roster,
//! kin pins, scripted claims, and `SeasonMatchCache` (`P1-01`, `P1-02`, `P1-04`, `P1-05`,
//! `P1-06`, `P1-10`, `P1-11`, `P1-15`).

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    CastLifeEventsDef, CastLifeScenarioDef, DataVal, EventRecord, GameData, ItemRecord,
    PersonRecord, PlaceRecord, RegionRecord, ScenarioOutcomeDef, SectRecord,
};
use sim_state::WorldDb;
use sim_story::cast_life::arrivals::{
    CastArrivalDef, tick_s8_cast_life, tick_s8_cast_life_from_gd,
};
use sim_story::cast_life::marriages::can_pair_marry;
use sim_story::cast_life::natal_sync::tick_s8_natal_sync;
use sim_story::data_cache::{enqueue_story_tie_op, map_authored_rank};
use sim_story::scripted::{ScriptedBranch, ScriptedEventDef, tick_s8_scripted};
use sim_world::tick_ctx::{ActorClaims, TickCtx};
use sim_world::ties::{TiesConfig, run_s8b_ties};

fn nz(n: u32) -> std::num::NonZeroU32 {
    std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN)
}

fn pid(n: u32) -> PersonId {
    PersonId::new(nz(n))
}

fn plid(n: u32) -> PlaceId {
    PlaceId::new(nz(n))
}

fn sid(n: u32) -> SectId {
    SectId::new(nz(n))
}

fn rid(n: u32) -> RegionId {
    RegionId::new(nz(n))
}

fn make_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id,
        observer_only: false,
        news: Vec::new(),
    }
}

fn make_person(n: u32, name: &str, gender: &str, realm: i64) -> PersonRecord {
    PersonRecord {
        id: pid(n).to_string(),
        name: name.to_owned(),
        alive: true,
        gender: Some(gender.to_owned()),
        realm_index: realm,
        age: 24.0,
        location_id: Some("l1".to_owned()),
        vitality: 1.0,
        ..PersonRecord::default()
    }
}

fn base_world() -> WorldDb {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Region 1".to_owned(),
            continent_id: Some(1),
            ..RegionRecord::default()
        },
    );
    db.regions.insert_with_id(
        rid(2),
        RegionRecord {
            id: "r2".to_owned(),
            name: "Region 2".to_owned(),
            continent_id: Some(2),
            ..RegionRecord::default()
        },
    );
    db.places.insert_with_id(
        plid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Place 1".to_owned(),
            region_id: Some("r1".to_owned()),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.places.insert_with_id(
        plid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Place 2".to_owned(),
            region_id: Some("r2".to_owned()),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    for (n, key) in [(1u32, "alpha"), (2, "beta"), (3, "gamma")] {
        db.sects.insert_with_id(
            sid(n),
            SectRecord {
                id: format!("s{n}"),
                key: key.to_owned(),
                name: format!("Sect {n}"),
                status: Some("active".to_owned()),
                hq_place_id: Some(if n == 1 { "l1" } else { "l2" }.to_owned()),
                ..SectRecord::default()
            },
        );
    }
    db
}

fn scenario_with(
    id: &str,
    requires_sect_war: bool,
    regions: Vec<u32>,
    same_region: bool,
    actors: Vec<DataVal>,
    effects: OrdMap<String, DataVal>,
) -> GameData {
    let mut gd = GameData::empty();
    let mut cl = CastLifeEventsDef {
        max_scenarios_per_season: 4,
        max_courtships_per_season: 0,
        featured_cast: vec!["ck_a".to_owned(), "ck_b".to_owned(), "ck_c".to_owned()],
        ..CastLifeEventsDef::default()
    };
    cl.scenarios.intern(
        id.to_owned(),
        CastLifeScenarioDef {
            id: id.to_owned(),
            category: "test".to_owned(),
            year_min: 1200,
            year_max: 0,
            cooldown_seasons: 0,
            max_fires: 5,
            requires_flags: Vec::new(),
            forbidden_flags: Vec::new(),
            requires_sect_war,
            requires_market_shock: false,
            same_region,
            once_per_pair: false,
            regions,
            actors,
            outcomes: vec![ScenarioOutcomeDef {
                id: "ok".to_owned(),
                weight: 1.0,
                headline_en: "{a} meets {b}".to_owned(),
                headline_vi: "{a} gap {b}".to_owned(),
                text_en: "body".to_owned(),
                text_vi: "body".to_owned(),
                effects,
            }],
            ..CastLifeScenarioDef::default()
        },
    );
    gd.cast_life_events = cl;
    gd
}

fn empty_slot() -> DataVal {
    DataVal::Map(Box::new(OrdMap::new()))
}

/// `RC6-04-P1-01`: `requires_sect_war: true` with `slots[0].war_side == ""` rejects peaceful
/// sects and matches warring sects.
#[test]
fn w13_4a_war_scenario_requires_sect_war_s0() {
    let mut db = base_world();
    let mut w_wars = OrdMap::new();
    w_wars.insert(
        "wars".to_owned(),
        json!([{ "a": "s1", "d": "s2", "status": "active" }]),
    );
    db.world.w_wars = Some(w_wars);

    let mut p_peace = make_person(1, "Peaceful", "male", 1);
    p_peace.cast_key = Some("ck_a".to_owned());
    p_peace.sect_id = Some("s3".to_owned());
    db.upsert_person(pid(1), p_peace);

    let gd = scenario_with(
        "sc_war_unary",
        true,
        Vec::new(),
        false,
        vec![empty_slot()],
        OrdMap::new(),
    );
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 11, None);
    let r1 = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    assert!(
        r1.event_ids.is_empty(),
        "peaceful sect s3 must NOT match requires_sect_war scenario"
    );

    let mut p_war = make_person(2, "Warring", "male", 1);
    p_war.cast_key = Some("ck_b".to_owned());
    p_war.sect_id = Some("s1".to_owned());
    db.upsert_person(pid(2), p_war);

    let r2 = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    assert_eq!(r2.event_ids.len(), 1);
    let ev = db.events.get(r2.event_ids[0]).expect("ev");
    assert!(ev.people.iter().any(|v| v.as_str() == Some("p2")));
    assert!(!ev.people.iter().any(|v| v.as_str() == Some("p1")));
}

/// `RC6-04-P1-02`: `regions: [1], same_region: false` matches `(a0 in r1, a1 in r2)` and
/// rejects `a0 in r2`.
#[test]
fn w13_4a_scenario_regions_only_constrains_slot0() {
    let mut db = base_world();
    let mut slot0_map = OrdMap::new();
    slot0_map.insert(
        "cast_keys".to_owned(),
        DataVal::List(vec![DataVal::Str("ck_a".to_owned())]),
    );
    let mut slot1_map = OrdMap::new();
    slot1_map.insert(
        "cast_keys".to_owned(),
        DataVal::List(vec![DataVal::Str("ck_b".to_owned())]),
    );
    let gd = scenario_with(
        "sc_cross_reg",
        false,
        vec![1],
        false,
        vec![
            DataVal::Map(Box::new(slot0_map)),
            DataVal::Map(Box::new(slot1_map)),
        ],
        OrdMap::new(),
    );

    let mut pa = make_person(1, "A", "male", 1);
    pa.cast_key = Some("ck_a".to_owned());
    pa.location_id = Some("l2".to_owned());
    let mut pb = make_person(2, "B", "female", 1);
    pb.cast_key = Some("ck_b".to_owned());
    pb.location_id = Some("l2".to_owned());
    db.upsert_person(pid(1), pa);
    db.upsert_person(pid(2), pb);

    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 17, None);
    let r_bad = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    assert!(r_bad.event_ids.is_empty());

    db.set_person_location(pid(1), Some(plid(1))).expect("move");
    let r_ok = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    assert_eq!(r_ok.event_ids.len(), 1);
}

/// `RC6-04-P1-04`: Overflowed natal artifact sets `natal_paused == Some(true)` and banks
/// tenure; re-slotting unpauses (`natal_paused == Some(false)`).
#[test]
fn w13_4a_natal_sync_pauses_on_slot_overflow() {
    let mut db = base_world();
    let mut npc = make_person(2, "NatalElder", "male", 2);
    npc.natal_item_id = Some("i1".to_owned());
    npc.natal_anchor_season = Some(4800);
    npc.natal_base_seasons = Some(4);
    npc.natal_paused = Some(false);
    npc.equipped = Some(json!(["i1"]));
    let mut eq_slots = OrdMap::new();
    eq_slots.insert("i1".to_owned(), "extra".to_owned());
    npc.equip_slots = Some(eq_slots);
    db.upsert_person(pid(2), npc);
    db.upsert_item(
        ItemId::from_u32(1).expect("i1"),
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("p2".to_owned()),
            kind: Some("artifact".to_owned()),
            reserved: Some(true),
            ..ItemRecord::default()
        },
    );
    let eid = EventId::from_u32(1).expect("e1");
    db.upsert_event(
        eid,
        EventRecord {
            id: "e1".to_owned(),
            event_type: Some("cast_life_scenario".to_owned()),
            people: vec![Value::String("p2".to_owned())],
            ..EventRecord::default()
        },
    );

    let ctx_pause = make_ctx(1202, 2, 1, None);
    let res1 = tick_s8_natal_sync(&mut db, &[eid], &ctx_pause);
    assert_eq!(res1.synced_count, 1);
    let p_paused = db.people.get(pid(2)).expect("p2");
    assert_eq!(p_paused.natal_paused, Some(true));
    assert_eq!(p_paused.natal_base_seasons, Some(14));
    assert_eq!(p_paused.natal_anchor_season, Some(-1));

    db.items
        .get_mut(ItemId::from_u32(1).expect("i1"))
        .expect("i1")
        .reserved = Some(false);
    let ctx_resume = make_ctx(1203, 0, 1, None);
    let res2 = tick_s8_natal_sync(&mut db, &[eid], &ctx_resume);
    assert_eq!(res2.synced_count, 1);
    let p_resumed = db.people.get(pid(2)).expect("p2");
    assert_eq!(p_resumed.natal_paused, Some(false));
    assert_eq!(p_resumed.natal_anchor_season, Some(4812));
    assert_eq!(p_resumed.natal_base_seasons, Some(14));
}

/// `RC6-04-P1-05` / `RC17-4A-04`: Omitted `permanent` on a `"gained"` trait writes temporary
/// `npc_traits.gained` (`expires: +40, authored: false`) without flat `p.traits`; explicit
/// `permanent: true` sets `expires: -1`.
#[test]
fn w13_4a_scenario_grant_traits_temporary_default() {
    let mut db = base_world();
    let mut pa = make_person(1, "HeroA", "male", 1);
    pa.cast_key = Some("ck_a".to_owned());
    db.upsert_person(pid(1), pa);

    let mut temp_entry = OrdMap::new();
    temp_entry.insert("actor_idx".to_owned(), DataVal::Int(0));
    temp_entry.insert("trait".to_owned(), DataVal::Str("renowned".to_owned()));
    let mut perm_entry = OrdMap::new();
    perm_entry.insert("actor_idx".to_owned(), DataVal::Int(0));
    perm_entry.insert(
        "trait".to_owned(),
        DataVal::Str("battle_hardened".to_owned()),
    );
    perm_entry.insert("permanent".to_owned(), DataVal::Bool(true));

    let mut fx = OrdMap::new();
    fx.insert(
        "grant_traits".to_owned(),
        DataVal::List(vec![
            DataVal::Map(Box::new(temp_entry)),
            DataVal::Map(Box::new(perm_entry)),
        ]),
    );
    let gd = scenario_with(
        "sc_traits",
        false,
        Vec::new(),
        false,
        vec![empty_slot()],
        fx,
    );
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 5, None);
    let res = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    assert_eq!(res.event_ids.len(), 1);

    let p = db.people.get(pid(1)).expect("p1");
    assert!(!p.traits.iter().any(|v| v.as_str() == Some("renowned")));
    assert!(
        p.traits
            .iter()
            .any(|v| v.as_str() == Some("battle_hardened"))
    );
    let gained = &p.npc_traits.as_ref().expect("npc_traits").gained;
    let temp = gained.iter().find(|g| g.id == "renowned").expect("temp");
    assert_eq!(temp.expires, 4820 + 40);
    assert!(!temp.authored);
    let perm = gained
        .iter()
        .find(|g| g.id == "battle_hardened")
        .expect("perm");
    assert_eq!(perm.expires, -1);
    assert!(perm.authored);
}

/// `RC6-04-P1-06`: `50` non-featured cast females + `2` featured females triggers
/// `or_pool_refill_below: 16` and excludes background cast from autonomous scenarios.
#[test]
fn w13_4a_cast_life_restricts_to_featured_roster() {
    let mut db = base_world();
    for i in 1..=50u32 {
        let mut bg = make_person(i, &format!("Bg{i}"), "female", 1);
        bg.cast_key = Some(format!("bg_cast_{i}"));
        db.upsert_person(pid(i), bg);
    }
    for (idx, ck) in [(51u32, "feat_1"), (52u32, "feat_2")] {
        let mut f = make_person(idx, ck, "female", 1);
        f.cast_key = Some(ck.to_owned());
        db.upsert_person(pid(idx), f);
    }

    let mut gd = GameData::empty();
    let mut cl = CastLifeEventsDef {
        max_scenarios_per_season: 4,
        max_courtships_per_season: 0,
        featured_cast: vec!["feat_1".to_owned(), "feat_2".to_owned()],
        ..CastLifeEventsDef::default()
    };
    let mut fields = OrdMap::new();
    let mut trig = OrdMap::new();
    trig.insert("year_min".to_owned(), DataVal::Int(1220));
    trig.insert("or_pool_refill_below".to_owned(), DataVal::Int(16));
    fields.insert("trigger".to_owned(), DataVal::Map(Box::new(trig)));
    cl.timed_arrivals.push(sim_data::TimedArrivalDef {
        cast_key: "refill_heroine".to_owned(),
        name: "Refill Heroine".to_owned(),
        name_en: "Refill Heroine".to_owned(),
        realm: "truc_co".to_owned(),
        stage: 0,
        gender: "female".to_owned(),
        romanceable: true,
        rank: "chan_truyen".to_owned(),
        born_offset_years: -20,
        home: DataVal::Int(1),
        fields,
        ..sim_data::TimedArrivalDef::default()
    });
    cl.scenarios.intern(
        "sc_feat_only".to_owned(),
        CastLifeScenarioDef {
            id: "sc_feat_only".to_owned(),
            category: "test".to_owned(),
            year_min: 1200,
            max_fires: 1,
            actors: vec![empty_slot()],
            outcomes: vec![ScenarioOutcomeDef {
                id: "ok".to_owned(),
                weight: 1.0,
                headline_en: "{a}".to_owned(),
                ..ScenarioOutcomeDef::default()
            }],
            ..CastLifeScenarioDef::default()
        },
    );
    gd.cast_life_events = cl;

    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1215, 0, 99, None);
    let res = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    assert_eq!(res.arrivals.len(), 1);
    let spawned = db.people.get(res.arrivals[0]).expect("spawned");
    assert_eq!(spawned.sect_rank.as_deref(), Some("noi_mon"));
    assert_eq!(spawned.authored_rank.as_deref(), Some("chan_truyen"));
    assert_eq!(map_authored_rank("chan_truyen"), "noi_mon");

    let sc_ev = res
        .event_ids
        .iter()
        .filter_map(|&id| db.events.get(id))
        .find(|ev| ev.event_type.as_deref() == Some("cast_life_scenario"))
        .expect("scenario fired");
    let chosen_pid = sc_ev.people[0]
        .as_str()
        .expect("pid")
        .parse::<PersonId>()
        .expect("parse");
    let ck = db
        .people
        .get(chosen_pid)
        .and_then(|p| p.cast_key.as_deref())
        .unwrap_or("");
    assert!(matches!(ck, "feat_1" | "feat_2" | "refill_heroine"));
}

/// `RC6-04-P1-10`: Timed arrival `"kin"` tie persists through `enqueue_story_tie_op` + `S8b`.
#[test]
fn w13_4a_enqueue_story_tie_preserves_kin_pin() {
    let mut db = base_world();
    let mut p1 = make_person(1, "Brother", "male", 1);
    p1.cast_key = Some("sib_a".to_owned());
    db.upsert_person(pid(1), p1);

    let arr = CastArrivalDef {
        cast_key: "sib_b".to_owned(),
        name: "Sister".to_owned(),
        year: 1205,
        season: Some(0),
        realm_index: 1,
        gender: Some("female".to_owned()),
        location_id: Some("l1".to_owned()),
        ties_add: vec![json!({ "kind": "kin", "other": "sib_a" })],
        ..CastArrivalDef::default()
    };
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 1, None);
    let res = tick_s8_cast_life(&mut db, &[arr], &[], &mut claims, &mut ctx);
    assert_eq!(res.arrivals.len(), 1);
    let sib_b = res.arrivals[0];
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), ctx.abs_season);
    assert!(sim_world::ties::ties_ops::has_pin(
        &db,
        pid(1),
        sib_b,
        "kin"
    ));
    assert!(!can_pair_marry(&db, pid(1), sib_b, None));

    db.upsert_person(pid(10), make_person(10, "K1", "male", 1));
    db.upsert_person(pid(11), make_person(11, "K2", "female", 1));
    enqueue_story_tie_op(&mut db, "pin_kin", pid(10), pid(11), 0, 4820, "test");
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), 4820);
    assert!(sim_world::ties::ties_ops::has_pin(
        &db,
        pid(10),
        pid(11),
        "kin"
    ));
}

/// `RC6-04-P1-11`: Scripted event retains `claims` + `w_npc_arcs.actor_claims["p1"]["ref_id"]`
/// same-season; persisted claim defers `S8_scripted`.
#[test]
fn w13_4a_scripted_claims_persist_same_season() {
    let mut db = base_world();
    // Seed `w_npc_arcs` so zero-span same-season claim persists per `RC4A-P3-08` (`scripted_world_events.gd:188`).
    db.world.w_npc_arcs = Some(OrdMap::new());
    let mut p1 = make_person(1, "ScriptedHero", "male", 1);
    p1.cast_key = Some("hero_key".to_owned());
    db.upsert_person(pid(1), p1);

    let def1 = ScriptedEventDef {
        id: "sc_first".to_owned(),
        year: 1205,
        season: 0,
        required_cast: vec!["hero_key".to_owned()],
        branches: vec![ScriptedBranch {
            branch_id: "default".to_owned(),
            text: "First beat".to_owned(),
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };
    let def2 = ScriptedEventDef {
        id: "sc_second".to_owned(),
        year: 1205,
        season: 0,
        required_cast: vec!["hero_key".to_owned()],
        branches: vec![ScriptedBranch {
            branch_id: "default".to_owned(),
            text: "Second beat".to_owned(),
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };
    let mut rng = GodotPcg32::from_seed(3);
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 3, None);
    let r1 = tick_s8_scripted(&mut db, &[def1], &mut rng, &mut claims, &mut ctx);
    assert_eq!(r1.fired, vec!["sc_first"]);
    assert!(claims.is_claimed(pid(1), Some("other_owner")));
    let persisted = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(|m| m.get("p1"))
        .expect("persisted actor_claims['p1']");
    assert_eq!(
        persisted.get("ref_id").and_then(Value::as_str),
        Some("scripted:sc_first")
    );
    assert_eq!(
        persisted.get("until_season").and_then(Value::as_i64),
        Some(ctx.abs_season)
    );

    let mut fresh_claims = ActorClaims::new();
    let r2 = tick_s8_scripted(&mut db, &[def2], &mut rng, &mut fresh_claims, &mut ctx);
    assert!(r2.fired.is_empty());
    assert!(r2.skipped.is_empty());
}

/// `RC6-04-P1-15`: `SeasonMatchCache` reads canonical `ref_id`.
#[test]
fn w13_4a_season_match_cache_reads_ref_id() {
    let mut db = base_world();
    let mut p2 = make_person(2, "ClaimedActor", "female", 1);
    p2.cast_key = Some("ck_a".to_owned());
    db.upsert_person(pid(2), p2);

    let mut arcs = OrdMap::new();
    arcs.insert(
        "actor_claims".to_owned(),
        json!({
            "p2": {
                "owner": "cast_life",
                "ref_id": "cast_life:sc_1",
                "until_season": 4830
            }
        }),
    );
    db.world.w_npc_arcs = Some(arcs);

    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 12, None);

    let gd2 = scenario_with(
        "sc_2",
        false,
        Vec::new(),
        false,
        vec![empty_slot()],
        OrdMap::new(),
    );
    let r2 = tick_s8_cast_life_from_gd(&mut db, &gd2, &mut claims, &mut ctx);
    assert!(r2.event_ids.is_empty());

    let gd1 = scenario_with(
        "sc_1",
        false,
        Vec::new(),
        false,
        vec![empty_slot()],
        OrdMap::new(),
    );
    let r1 = tick_s8_cast_life_from_gd(&mut db, &gd1, &mut claims, &mut ctx);
    assert_eq!(r1.event_ids.len(), 1);
}
