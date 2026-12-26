//! Wave 14 Sub-Lane `4B` mandatory regression tests (Part A — Agency P1s + `P2-08`/`P2-10`):
//! `RC4B-P1-05`, `RC4B-P1-06`, `RC4B-P1-07`, `RC4B-P1-10`, `RC4B-P1-16`, `RC4B-P2-08`, `RC4B-P2-10`.

use serde_json::{Value, json};
use sim_core::{AuctionId, EventId, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{AuctionRecord, EventRecord, PersonRecord, PlaceRecord, SectRecord, TieRecord};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::agency::{
    AgencyConfig, DynamicAgesConfig, NpcArcEngine, SeasonStatsInput,
    collect_season_stats_and_ht_falls, hydrate_claims_from_db, is_protected_sworn_sibling_pair,
    resolve_ruin_delve, tick_annual_spring, tick_s8_3_agency_cached, tier_cadence,
};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

type Res<T = ()> = Result<T, String>;

trait Must<T> {
    fn must(self, msg: &str) -> Res<T>;
}
impl<T> Must<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.to_owned())
    }
}
impl<T, E: std::fmt::Display> Must<T> for Result<T, E> {
    fn must(self, msg: &str) -> Res<T> {
        self.map_err(|e| format!("{msg}: {e}"))
    }
}

fn make_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id,
        observer_only: player_id.is_none(),
        news: Vec::new(),
    }
}

fn seed_place(
    db: &mut WorldDb,
    id: u32,
    x: f64,
    y: f64,
    links: Vec<PlaceLinkEntry>,
) -> Res<PlaceId> {
    let pid = PlaceId::from_u32(id).must("place id")?;
    db.upsert_place(
        pid,
        PlaceRecord {
            id: format!("l{id}"),
            name: format!("Place {id}"),
            tile: Some(json!([x, y])),
            open: Some(json!(true)),
            hidden: Some(false),
            links,
            ..PlaceRecord::default()
        },
    );
    Ok(pid)
}

#[test]
fn rc4b_p1_05_hydrate_claims_from_db_prevents_post_load_double_booking() -> Res {
    let mut db = WorldDb::new();
    let _l1 = seed_place(&mut db, 1, 0.0, 0.0, Vec::new())?;
    let _l2 = seed_place(&mut db, 2, 10.0, 0.0, Vec::new())?;
    for i in 1..=6_u32 {
        let pid = PersonId::from_u32(i).must("pid")?;
        let mut p = PersonRecord {
            id: format!("p{i}"),
            name: format!("NPC {i}"),
            alive: true,
            realm_index: 2,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        };
        if i == 5 {
            p.agent = Some(json!({
                "tier": 0,
                "sticky_tier": 0,
                "milestone": {
                    "kind": "seclusion_trial",
                    "primary": "seclusion_insight",
                    "started_season": 4799,
                    "finish_season": 4805,
                    "is_sc": true
                }
            }));
        }
        db.upsert_person(pid, p);
    }
    let mut arcs = OrdMap::new();
    arcs.insert(
        "active".to_owned(),
        json!([
            {
                "arc_id": "arc_load_1",
                "family": "blood_vendetta",
                "variant_id": "blood_vendetta_v1",
                "state": "STAGE_ACTIVE",
                "stage": 2,
                "roles": { "lead_a": "p1", "lead_b": "p2" },
                "stage_entered_season": 4800
            },
            {
                "arc_id": "arc_load_2",
                "family": "relic_scramble",
                "variant_id": "relic_scramble_v1",
                "state": "SEEDED",
                "stage": 1,
                "roles": { "lead_a": "p3", "lead_b": "p4" },
                "stage_entered_season": 4800
            }
        ]),
    );
    db.world.w_npc_arcs = Some(arcs);

    let mut claims = ActorClaims::new();
    let p6 = PersonId::from_u32(6).must("p6")?;
    claims.try_claim(p6, "stale_pre_rollback", 4900);

    let hydrated = hydrate_claims_from_db(&db, &mut claims, 4800);
    assert_eq!(hydrated, 5, "4 active arc leads + 1 active milestone");
    assert!(
        !claims.is_claimed(p6, None),
        "stale claim cleared on hydrate"
    );
    for i in 1..=5_u32 {
        let pid = PersonId::from_u32(i).must("pid")?;
        assert!(claims.is_claimed(pid, None), "p{i} must be claimed");
    }

    let cfg = AgencyConfig {
        cadences: [1, 1, 1],
        max_encounters_per_season: 0,
        arc_hard_max: 80,
        arc_base_advance: 0.0,
        arc_base_advance_by_stage: [0.05; 4],
        ..AgencyConfig::default()
    };
    let mut ctx = make_ctx(1200, 1, 77, None);
    let _ = tick_s8_3_agency_cached(&mut db, &mut claims, &cfg, &mut ctx);
    let active_after = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("active"))
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    assert_eq!(
        active_after, 2,
        "no 3rd concurrent arc may be seeded onto already-claimed p1..p5"
    );
    for i in 1..=5_u32 {
        let pid = PersonId::from_u32(i).must("pid")?;
        let has_travel = db
            .people
            .get(pid)
            .and_then(|p| p.agent.as_ref())
            .and_then(|a| a.get("travel"))
            .is_some();
        assert!(!has_travel, "claimed p{i} must not launch travel");
    }
    Ok(())
}

#[test]
fn rc4b_p1_06_collapsing_great_sect_demotes_despite_recent_top6_exit() -> Res {
    let mut db = WorldDb::new();
    let s1 = SectId::from_u32(1).must("s1")?;
    let s2 = SectId::from_u32(2).must("s2")?;
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Strong Great".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.sects.insert_with_id(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Collapsing Great".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Sect(s1), 500_000.0);
    for i in 1..=10_u32 {
        let pid = PersonId::from_u32(i).must("p")?;
        db.upsert_person(
            pid,
            PersonRecord {
                id: format!("p{i}"),
                name: format!("Elder {i}"),
                alive: true,
                realm_index: 4,
                sect_id: Some("s1".to_owned()),
                ..PersonRecord::default()
            },
        );
    }
    let weak_p = PersonId::from_u32(50).must("wp")?;
    db.upsert_person(
        weak_p,
        PersonRecord {
            id: "p50".to_owned(),
            name: "Last Disciple".to_owned(),
            alive: true,
            realm_index: 0,
            sect_id: Some("s2".to_owned()),
            ..PersonRecord::default()
        },
    );

    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "great_powers".to_owned(),
        json!({
            "gp_exit_season": { "s2": 1200 * 4 - 4 },
            "ranked": [{ "rank": 1, "sect_id": "s1", "score": 30000.0, "power_score": 30000.0 }]
        }),
    );
    db.world.w_world_ledgers = Some(ledgers);

    let cfg = DynamicAgesConfig {
        great_power_slots: 1,
        demote_sustain_years: 3,
        gp_reentry_cooldown_seasons: 40,
        ..DynamicAgesConfig::default()
    };
    let mut demoted = false;
    for yr in 1200..=1202 {
        let out = tick_annual_spring(&mut db, yr, 11, &cfg);
        if out.demoted_sects.contains(&s2) {
            demoted = true;
        }
    }
    assert!(
        demoted,
        "collapsing Great Sect must demote despite recent gp_exit_season"
    );
    assert_eq!(
        db.sects.get(s2).and_then(|s| s.kind.as_deref()),
        Some("minor")
    );
    Ok(())
}

#[test]
fn rc4b_p1_07_ruin_delve_drains_stash_even_when_salvage_ineligible() -> Res {
    let mut db = WorldDb::new();
    let p1 = PersonId::from_u32(1).must("p1")?;
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Delver".to_owned(),
            alive: true,
            is_player: true,
            ..PersonRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger
        .seed_balance(&Holder::Stash(MarketKey("ruin:ruin_1".to_owned())), 500.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    db.ledger.begin_season(&[p1], &[]);

    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "ruins".to_owned(),
        json!([{
            "id": "ruin_1",
            "place_id": "l1",
            "stash_acct": "stash:ruin:ruin_1",
            "salvage_eligible": false,
            "map_active": true
        }]),
    );
    db.world.w_world_ledgers = Some(ledgers);

    let cfg = DynamicAgesConfig::default();
    let out1 = resolve_ruin_delve(&mut db, "ruin_1", p1, Some("s1"), 1000.0, &cfg);
    assert!(
        out1.ok,
        "must drain stash even when salvage_eligible == false"
    );
    assert!((out1.from_stash - 500.0).abs() < 1e-6);
    assert!((out1.from_pool - 0.0).abs() < 1e-6);
    assert!(db.ledger_gap().abs() < 1e-6);

    let out2 = resolve_ruin_delve(&mut db, "ruin_1", p1, Some("s1"), 1000.0, &cfg);
    assert!(!out2.ok);
    assert_eq!(out2.reason, "ruin_exhausted");
    Ok(())
}

#[test]
fn rc4b_p1_10_dynamic_ages_telemetry_reads_live_auction_hammer_volume() -> Res {
    let mut db = WorldDb::new();
    let cur_abs = 1205_i64 * 4 + 2;
    let c1 = AuctionId::from_u32(1).must("c1")?;
    let c2 = AuctionId::from_u32(2).must("c2")?;
    let mut a1 = AuctionRecord {
        id: c1.to_string(),
        status: "settled".to_owned(),
        settled_season: Some(cur_abs),
        lots: vec![
            json!({ "lot_id": "lot_1", "status": "sold", "hammer": 400.0 }),
            json!({ "lot_id": "lot_2", "status": "sold", "hammer": 600.0 }),
            json!({ "lot_id": "lot_3", "status": "unsold", "hammer": 999.0 }),
        ],
        ..AuctionRecord::default()
    };
    a1.extras
        .insert("settled_season".to_owned(), json!(cur_abs));
    a1.extras.insert("total_hammer".to_owned(), json!(1000.0));
    db.auctions.insert_with_id(c1, a1);

    let mut a_old = AuctionRecord {
        id: c2.to_string(),
        status: "settled".to_owned(),
        settled_season: Some(cur_abs - 1),
        lots: vec![json!({ "lot_id": "lot_9", "status": "sold", "hammer": 9999.0 })],
        ..AuctionRecord::default()
    };
    a_old
        .extras
        .insert("settled_season".to_owned(), json!(cur_abs - 1));
    a_old
        .extras
        .insert("total_hammer".to_owned(), json!(9999.0));
    db.auctions.insert_with_id(c2, a_old);

    let eid = EventId::from_u32(1).must("eid")?;
    db.upsert_event(
        eid,
        EventRecord {
            id: eid.to_string(),
            year: 1205,
            season: 2,
            event_type: Some("auction_settled".to_owned()),
            data: Some(json!({ "auction_id": c1.to_string(), "total_hammer": 1000.0 })),
            ..EventRecord::default()
        },
    );

    let res_with_ev = collect_season_stats_and_ht_falls(
        &mut db,
        &SeasonStatsInput {
            year: 1205,
            season: 2,
            births: 0,
            war_deaths: 0,
            agency_deaths: 0,
            season_event_ids: &[eid],
        },
    );
    assert!((res_with_ev.stats.auction_vol - 1000.0).abs() < 1e-6);

    let res_fallback = collect_season_stats_and_ht_falls(
        &mut db,
        &SeasonStatsInput {
            year: 1205,
            season: 2,
            births: 0,
            war_deaths: 0,
            agency_deaths: 0,
            season_event_ids: &[],
        },
    );
    assert!((res_fallback.stats.auction_vol - 1000.0).abs() < 1e-6);
    Ok(())
}

#[test]
fn rc4b_p1_16_agency_resolves_legacy_v1_travel_dest_id_and_eta_seasons() -> Res {
    let mut db = WorldDb::new();
    let _l11 = seed_place(&mut db, 11, 0.0, 0.0, Vec::new())?;
    let _l72 = seed_place(&mut db, 72, 20.0, 0.0, Vec::new())?;
    let p1 = PersonId::from_u32(1).must("p1")?;
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Imported Traveler".to_owned(),
            alive: true,
            realm_index: 2,
            location_id: Some("l11".to_owned()),
            agent: Some(json!({
                "tier": 0,
                "sticky_tier": 0,
                "state": "TRAVELING",
                "travel": {
                    "origin_id": "l11",
                    "dest_id": "l72",
                    "eta_seasons": 1
                }
            })),
            ..PersonRecord::default()
        },
    );

    let cfg = AgencyConfig {
        cadences: [1, 1, 1],
        max_encounters_per_season: 0,
        arc_hard_max: 0,
        ..AgencyConfig::default()
    };
    let mut claims = ActorClaims::new();

    let mut ctx1 = make_ctx(1200, 0, 5, None);
    let r1 = tick_s8_3_agency_cached(&mut db, &mut claims, &cfg, &mut ctx1);
    assert_eq!(r1.arrived_count, 0);
    assert_eq!(
        db.people.get(p1).and_then(|p| p.location_id.as_deref()),
        Some("l11")
    );

    let mut ctx2 = make_ctx(1200, 1, 5, None);
    let r2 = tick_s8_3_agency_cached(&mut db, &mut claims, &cfg, &mut ctx2);
    assert_eq!(r2.arrived_count, 1);
    assert_eq!(
        db.people.get(p1).and_then(|p| p.location_id.as_deref()),
        Some("l72")
    );
    assert!(
        db.people
            .get(p1)
            .and_then(|p| p.agent.as_ref())
            .and_then(|a| a.get("travel"))
            .is_none(),
        "agent['travel'] must be cleared upon arrival"
    );

    let mut ctx3 = make_ctx(1200, 2, 5, None);
    let r3 = tick_s8_3_agency_cached(&mut db, &mut claims, &cfg, &mut ctx3);
    assert_eq!(r3.evaluated_count, 1);
    Ok(())
}

#[test]
fn rc4b_p2_08_soft_demotion_preserves_demoted_tier_and_refreshes_last_notable() -> Res {
    let mut db = WorldDb::new();
    let _l1 = seed_place(&mut db, 1, 0.0, 0.0, Vec::new())?;
    let p1 = PersonId::from_u32(1).must("p1")?;
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Idle T0".to_owned(),
            alive: true,
            realm_index: 1,
            location_id: Some("l1".to_owned()),
            agent: Some(json!({
                "tier": 0,
                "sticky_tier": 0,
                "last_notable_season": 4700
            })),
            ..PersonRecord::default()
        },
    );
    let cfg = AgencyConfig {
        cadences: [1, 1, 1],
        demote_idle_seasons: 80,
        max_encounters_per_season: 0,
        arc_hard_max: 0,
        ..AgencyConfig::default()
    };
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1200, 0, 9, None);
    let _ = tick_s8_3_agency_cached(&mut db, &mut claims, &cfg, &mut ctx);
    let ag = db
        .people
        .get(p1)
        .and_then(|p| p.agent.as_ref())
        .and_then(Value::as_object)
        .must("agent")?;
    assert_eq!(ag.get("sticky_tier").and_then(Value::as_i64), Some(1));
    assert_eq!(
        ag.get("tier").and_then(Value::as_i64),
        Some(1),
        "agent['tier'] must NOT revert to stale pre-demotion 0"
    );

    let mut clk = OrdMap::new();
    clk.insert("year".to_owned(), json!(1210));
    clk.insert("season".to_owned(), json!(2));
    db.world.w_clock = Some(clk);
    tier_cadence::apply_soft_demotion(&mut db, p1, 2);
    let last_n = db
        .people
        .get(p1)
        .and_then(|p| p.agent.as_ref())
        .and_then(|a| a.get("last_notable_season"))
        .and_then(Value::as_i64);
    assert_eq!(last_n, Some(1210 * 4 + 2));
    Ok(())
}

#[test]
fn rc4b_p2_10_forced_forbidden_bond_enforces_marriage_and_false_ket_nghia_inactive() -> Res {
    let mut db = WorldDb::new();
    let p1 = PersonId::from_u32(1).must("p1")?;
    let p2 = PersonId::from_u32(2).must("p2")?;
    let mut a = PersonRecord {
        id: "p1".to_owned(),
        name: "Lead".to_owned(),
        alive: true,
        age: 25.0,
        gender: Some("male".to_owned()),
        ..PersonRecord::default()
    };
    a.extras
        .insert("forced_arc_family".to_owned(), json!("forbidden_bond"));
    let b = PersonRecord {
        id: "p2".to_owned(),
        name: "Already Married".to_owned(),
        alive: true,
        age: 25.0,
        gender: Some("female".to_owned()),
        spouse_id: Some("p99".to_owned()),
        marital_status: Some("married".to_owned()),
        ..PersonRecord::default()
    };
    db.upsert_person(p1, a);
    db.upsert_person(p2, b);

    let mut engine = NpcArcEngine::new(10, 0.35);
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1200, 0, 12, None);
    let res = engine.tick_season(&mut db, &mut claims, &mut ctx);
    assert_eq!(
        res.seeded, 0,
        "forced forbidden_bond must reject already-married candidate"
    );

    let tid = TieId::from_u32(1).must("tid")?;
    db.upsert_tie(
        tid,
        TieRecord {
            id: tid.to_string(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({ "ket_nghia": false })),
            ..TieRecord::default()
        },
    );
    assert!(!is_protected_sworn_sibling_pair(&db, p1, p2));
    db.upsert_tie(
        tid,
        TieRecord {
            id: tid.to_string(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({ "ket_nghia": null })),
            ..TieRecord::default()
        },
    );
    assert!(!is_protected_sworn_sibling_pair(&db, p1, p2));
    Ok(())
}
