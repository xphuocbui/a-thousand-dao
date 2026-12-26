//! Wave 13 Lane 4B mandatory regression tests — Agency, Dynamic Ages & Evergreen
//! (`RC6-04-P0-07`, `P1-29..P1-34`, `P1-38..P1-41`, `P1-43..P1-44`, `P2-26..P2-30`, `P3-08`, `P3-10..P3-14`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{EventId, OrdMap, PersonId, PlaceId, RegionId};
use sim_data::{
    DataVal, EventRecord, FsAssetSource, GameData, PersonRecord, PlaceRecord, RegionRecord,
    TravelRulesDef,
};
use sim_state::{Holder, WorldDb};
use sim_story::agency::{
    DynamicAgesConfig, NpcArcEngine, STATE_IN_ARC, SeasonStatsInput, TravelCostMatrix,
    avg_world_qi_ratio, collect_season_stats_and_ht_falls_with_cfg, count_deduped_active_crises,
    is_protected_sworn_sibling_pair, stage4_spec_for_family, step_milestones,
};
use sim_story::events::stories::TemplateLibrary;
use sim_story::evergreen::{
    CLAIM_OWNER as EVERGREEN_CLAIM_OWNER, load_state, record_defense_bounty_completed,
    tick_s8_evergreen,
};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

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

fn load_gd() -> Res<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = GameData::load(&FsAssetSource::new(dir, None)).must("load GameData")?;
    let _ = TemplateLibrary::from_game_data(&gd);
    Ok(gd)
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

#[test]
fn w13_4b_evergreen_prodigy_releases_claims_and_era_cadence() -> Res {
    let mut db = WorldDb::new();
    for i in 1..=6_u32 {
        let pid = PersonId::from_u32(i).must("p")?;
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: format!("Kỳ Tài {i}"),
                alive: true,
                age: 20.0,
                realm_index: 1,
                ..PersonRecord::default()
            },
        );
    }
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1250, 0, 5, None);
    // 1. Trigger wave 1 -> claims 2 prodigies; trigger wave 2 -> MUST release wave 1 `CLAIM_OWNER` claims!
    db.world
        .w_world_ledgers
        .get_or_insert_with(Default::default)
        .insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "prodigy_wave" }]),
        );
    let r1 = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);
    assert_eq!(r1.promoted_prodigies.len(), 2);
    for &pid in &r1.promoted_prodigies {
        assert!(claims.is_claimed(pid, None));
        assert!(!claims.is_claimed(pid, Some(EVERGREEN_CLAIM_OWNER)));
    }
    ctx.abs_season += 1;
    ctx.season = 1;
    db.world
        .w_world_ledgers
        .get_or_insert_with(Default::default)
        .insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "prodigy_wave" }]),
        );
    let r2 = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);
    assert_eq!(r2.promoted_prodigies.len(), 2);
    for &old_pid in &r1.promoted_prodigies {
        if !r2.promoted_prodigies.contains(&old_pid) {
            assert!(
                !claims.is_claimed(old_pid, None),
                "overlapping prodigy wave must release old CLAIM_OWNER claims"
            );
        }
    }

    // 2. Era/Storyteller `crisis_freq_mult` shift `1.0 -> 2.0` shortens `next_years["beast_tide"]` immediately!
    let due_at_1 = *load_state(&db)
        .next_years
        .get("beast_tide")
        .must("beast_tide scheduled at 1250")?;
    let mut st_rules = OrdMap::new();
    st_rules.insert("crisis_freq_mult".to_owned(), json!(2.0));
    db.world.w_storyteller_rules = Some(st_rules);
    let mut ctx_next = make_ctx(1251, 0, 5, None);
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx_next);
    let due_at_2 = *load_state(&db)
        .next_years
        .get("beast_tide")
        .must("beast_tide rescheduled")?;
    assert!(
        due_at_2 < due_at_1,
        "crisis_freq_mult 1.0->2.0 must shorten next_years immediately (was {due_at_1}, now {due_at_2})"
    );

    // P3-08: settling a tournament syncs `last_champion_id` back to `cycles.grand_gathering.previous_winner`.
    db.world
        .w_world_ledgers
        .get_or_insert_with(Default::default)
        .insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "sect_tournament" }]),
        );
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx_next);
    ctx_next.abs_season += 5;
    ctx_next.season = 1;
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx_next);
    let prev_winner = db
        .world
        .extras
        .get("w_evergreen_cycles")
        .and_then(|m| m.get("cycles"))
        .and_then(|c| c.get("grand_gathering"))
        .and_then(|g| g.get("previous_winner"))
        .and_then(Value::as_str);
    assert!(
        prev_winner.is_some_and(|s| !s.is_empty()),
        "save_state must mirror last_champion_id into cycles.grand_gathering.previous_winner"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_ht_fall_uses_victim_not_winner() -> Res {
    let mut db = WorldDb::new();
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let p1 = PersonId::from_u32(1).must("p1")?;
    let p2 = PersonId::from_u32(2).must("p2")?;
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Peak".to_owned(),
            ..PlaceRecord::default()
        },
    );
    // Both `p1` (winner, died later of old age) and `p2` (duel loser) are dead Soul Formation cultivators!
    for (pid, bal) in [(p1, 5_000.0), (p2, 800.0)] {
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: pid.to_string(),
                alive: false,
                realm_index: 4,
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Npc(pid), bal);
    }
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &[]);
    let eid = EventId::from_u32(1).must("e1")?;
    db.upsert_event(
        eid,
        EventRecord {
            id: "e1".to_owned(),
            year: 1200,
            season: 0,
            event_type: Some("coloc_duel".to_owned()),
            people: vec![json!("p1"), json!("p2")],
            data: Some(json!({ "winner": "p1", "loser": "p2", "lethal": true, "upset": false })),
            ..EventRecord::default()
        },
    );

    let out = collect_season_stats_and_ht_falls_with_cfg(
        &mut db,
        &SeasonStatsInput {
            year: 1200,
            season: 0,
            births: 0,
            war_deaths: 0,
            agency_deaths: 1,
            season_event_ids: &[eid],
        },
        &DynamicAgesConfig::default(),
    );
    assert_eq!(out.event_ids.len(), 1, "only loser p2 forms ht_fall ruin");
    assert!(
        (db.ledger.balance(&Holder::Npc(p1)) - 5_000.0).abs() < 1e-5,
        "winner p1 estate must NOT be drained"
    );
    assert!(
        db.ledger.balance(&Holder::Npc(p2)).abs() < 1e-5,
        "loser p2 estate diverted into ht_fall ruin stash"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_avg_world_qi_ratio_reads_typed_density() -> Res {
    let mut db = WorldDb::new();
    let l1 = PlaceId::from_u32(1).must("l1")?;
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Y200 Place".to_owned(),
            density: Some(0.9),
            qi: Some(json!({ "land_density": 1.8 })),
            ..PlaceRecord::default()
        },
    );
    let ratio = avg_world_qi_ratio(&db);
    assert!(
        (ratio - 0.50).abs() < 1e-6,
        "Y200 typed density 0.9 / qi.land_density 1.8 must return 0.50, got {ratio}"
    );
    Ok(())
}

#[test]
fn w13_4b_dynamic_ages_dedupes_active_crises_by_region() -> Res {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).must("r1")?;
    let mut r1_extras = OrdMap::new();
    r1_extras.insert(
        "crisis_pressure".to_owned(),
        json!({ "kind": "beast_tide", "expires_season": 4810 }),
    );
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "R1".to_owned(),
            extras: r1_extras,
            ..RegionRecord::default()
        },
    );
    let mut eg_cycles = OrdMap::new();
    eg_cycles.insert(
        "active_cycles".to_owned(),
        json!([{ "kind": "beast_tide", "region_id": "r1", "expires_season": 4810 }]),
    );
    db.world
        .extras
        .insert("w_evergreen_cycles".to_owned(), eg_cycles);
    assert_eq!(
        count_deduped_active_crises(&db),
        1,
        "single crisis in both active_cycles and crisis_pressure must count as 1, not 2"
    );
    Ok(())
}

#[test]
fn w13_4b_arc_persists_and_uses_selected_variant_id() -> Res {
    let _gd = load_gd()?;
    let v1 = stage4_spec_for_family("blood_vendetta", "blood_vendetta_v1");
    let v2 = stage4_spec_for_family("blood_vendetta", "blood_vendetta_v2");
    assert_eq!(v1.lethal_cause, "vendetta_ambush");
    assert_eq!(
        v2.lethal_cause, "extreme_execution",
        "blood_vendetta_v2 must resolve extreme_execution (0.50), not v1"
    );
    Ok(())
}

#[test]
fn w13_4b_demonic_incursion_label_and_trim_beast_tide_flag() -> Res {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).must("r1")?;
    let l1 = PlaceId::from_u32(1).must("l1")?;
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Bắc Vực".to_owned(),
            ..RegionRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Bắc Thành".to_owned(),
            region_id: Some("r1".to_owned()),
            danger: Some(1.0),
            ..PlaceRecord::default()
        },
    );
    db.world
        .w_world_ledgers
        .get_or_insert_with(Default::default)
        .insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "demonic_incursion", "region_id": "r1" }]),
        );
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1250, 0, 12, None);
    let out = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);
    let eid = *out.event_ids.first().must("event logged")?;
    let ev = db.events.get(eid).must("event")?;
    assert_eq!(
        ev.event_type.as_deref(),
        Some("evergreen_demonic_incursion"),
        "demonic_incursion must log evergreen_demonic_incursion"
    );
    let before_exp = db
        .event_store
        .get_flag("flag:world|beast_tide_active")
        .and_then(|f| f.expires_season)
        .must("beast_tide_active flag")?;
    assert_eq!(before_exp, ctx.abs_season + 8);

    assert!(record_defense_bounty_completed(
        &mut db,
        "r1",
        ctx.abs_season
    ));
    let after_exp = db
        .event_store
        .get_flag("flag:world|beast_tide_active")
        .and_then(|f| f.expires_season)
        .must("trimmed beast_tide_active flag")?;
    assert_eq!(
        after_exp,
        before_exp - 1,
        "record_defense_bounty_completed must trim flag:world|beast_tide_active expiry"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_arc_engine_honors_storyteller_arc_tempo_mult() -> Res {
    let run_trials = |tempo_mult: f64| -> Res<usize> {
        let mut total_stepped = 0usize;
        for seed in 1..=100_u64 {
            let mut db = WorldDb::new();
            let p1 = PersonId::from_u32(1).must("p1")?;
            let p2 = PersonId::from_u32(2).must("p2")?;
            for pid in [p1, p2] {
                db.upsert_person(
                    pid,
                    PersonRecord {
                        id: pid.to_string(),
                        name: pid.to_string(),
                        alive: true,
                        ..PersonRecord::default()
                    },
                );
            }
            let mut st_rules = OrdMap::new();
            st_rules.insert("arc_tempo_mult".to_owned(), json!(tempo_mult));
            db.world.w_storyteller_rules = Some(st_rules);
            let mut arcs_map = OrdMap::new();
            arcs_map.insert(
                "active".to_owned(),
                json!([{
                    "arc_id": format!("arc_t_{seed}"),
                    "family": "blood_vendetta",
                    "variant_id": "blood_vendetta_v2",
                    "stage": 1,
                    "state": "STAGE_ACTIVE",
                    "roles": { "lead_a": "p1", "lead_b": "p2" },
                    "stage_entered_season": 4800
                }]),
            );
            db.world.w_npc_arcs = Some(arcs_map);
            let mut engine = NpcArcEngine::new(0, 0.35);
            let mut claims = ActorClaims::new();
            let mut ctx = make_ctx(1200, 1, seed, None);
            total_stepped += engine.tick_season(&mut db, &mut claims, &mut ctx).stepped;
        }
        Ok(total_stepped)
    };

    let low = run_trials(0.5)?;
    let high = run_trials(2.5)?;
    assert!(
        high > low + 25,
        "arc_tempo_mult=2.5 ({high}/100) must advance significantly more arcs than 0.5 ({low}/100)"
    );
    Ok(())
}

#[test]
fn w13_4b_arc_engine_loads_y200_active_schema_and_warmup_cap() -> Res {
    let mut db = WorldDb::new();
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let l2 = PlaceId::from_u32(2).must("l2")?;
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "P1".to_owned(),
            tile: Some(json!([0, 0])),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "P2".to_owned(),
            tile: Some(json!([100, 0])),
            ..PlaceRecord::default()
        },
    );
    for i in 1..=30_u32 {
        let pid = PersonId::from_u32(i).must("p")?;
        db.upsert_person(
            pid,
            PersonRecord {
                id: format!("p{i}"),
                name: format!("Actor {i}"),
                alive: true,
                realm_index: 2,
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
    }

    // Y200 canonical `w_npc_arcs["active"]` record (NO `"arcs"` key!).
    let mut arcs_map = OrdMap::new();
    arcs_map.insert(
        "active".to_owned(),
        json!([{
            "arc_id": "arc_000001",
            "family": "blood_vendetta",
            "variant_id": "blood_vendetta_v3",
            "stage": 2,
            "state": "STAGE_ACTIVE",
            "roles": { "lead_a": "p1", "lead_b": "p2" },
            "stage_entered_season": 4800,
            "cause_ref": "bootstrap_y1200"
        }]),
    );
    db.world.w_npc_arcs = Some(arcs_map);

    let mut engine = NpcArcEngine::new(80, 0.35).with_tuning(16, 64, 1.0, 0.25);
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1200, 1, 99, None);
    let res = engine.tick_season(&mut db, &mut claims, &mut ctx);
    assert_eq!(res.stepped, 1, "must load & step Y200 w_npc_arcs['active']");
    assert!(
        res.seeded > 1,
        "below warmup cap (10), organic seeding must admit > 1 arc/season, got {}",
        res.seeded
    );

    // Active arc leads must carry `STATE_IN_ARC`, and persisted `w_npc_arcs["active"]` keeps Y200 shape + `variant_id`.
    let p1_state = db
        .people
        .get(PersonId::from_u32(1).must("p1")?)
        .and_then(|p| p.agent.as_ref())
        .and_then(|a| a.get("state"))
        .and_then(Value::as_str);
    assert_eq!(p1_state, Some(STATE_IN_ARC));
    let active_arr = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("active"))
        .and_then(Value::as_array)
        .must("canonical active array")?;
    let stepped_rec = active_arr
        .iter()
        .find(|v| v.get("arc_id").and_then(Value::as_str) == Some("arc_000001"))
        .must("arc_000001 persisted in active")?;
    assert_eq!(stepped_rec.get("stage").and_then(Value::as_u64), Some(3));
    assert_eq!(
        stepped_rec.get("variant_id").and_then(Value::as_str),
        Some("blood_vendetta_v3")
    );
    assert_eq!(
        stepped_rec
            .get("roles")
            .and_then(|r| r.get("lead_a"))
            .and_then(Value::as_str),
        Some("p1")
    );

    // P2-26: `has_pending_ket_nghia_tie` inspects `payload.{a,b}` fallback.
    let mut tq_map = OrdMap::new();
    tq_map.insert(
        "ops".to_owned(),
        json!([{ "op": "pin_ket_nghia", "payload": { "a": "p3", "b": "p4", "pk": "ket_nghia" } }]),
    );
    db.world.w_tie_queue = Some(tq_map);
    assert!(is_protected_sworn_sibling_pair(
        &db,
        PersonId::from_u32(3).must("p3")?,
        PersonId::from_u32(4).must("p4")?
    ));

    // P2-29: `TravelCostMatrix::from_db_with_rules` honors custom flight speeds.
    let mut tr = TravelRulesDef::default();
    let mut fl = OrdMap::new();
    fl.insert("truc_co".to_owned(), DataVal::Float(25.0));
    tr.speed
        .insert("flight".to_owned(), DataVal::Map(Box::new(fl)));
    let mat = TravelCostMatrix::from_db_with_rules(&db, &tr);
    assert_eq!(mat.eta_seasons("l1", "l2", 1, 12), Some(4));

    // P2-30: milestones run multi-season (started without resolving in same tick).
    let p_ms = PersonId::from_u32(25).must("p25")?;
    db.people.get_mut(p_ms).must("p25")?.realm_index = 4;
    db.people.get_mut(p_ms).must("p25")?.cast_key = Some("ms_hero".to_owned());
    let mut ms_ctx = make_ctx(1205, 0, 7, None);
    let mut started_any = false;
    for off in 0..30 {
        ms_ctx.abs_season = 4820 + off;
        let ms_r = step_milestones(&mut db, &ms_ctx);
        if ms_r.started > 0 {
            assert_eq!(
                ms_r.resolved, 0,
                "newly started multi-season milestone must NOT resolve instantaneously"
            );
            started_any = true;
            break;
        }
    }
    assert!(
        started_any,
        "high-realm cast NPC must start a multi-season milestone"
    );

    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}
