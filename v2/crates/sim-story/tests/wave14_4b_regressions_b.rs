//! Wave 14 Sub-Lane `4B` regression tests (Part B — Agency P2/P3 suites):
//! `RC4B-P2-21..P2-29`, `RC4B-P3-08`, `RC4B-P3-10`, `RC4B-P3-11`.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{
    DataVal, GameData, GreatProjectRecord, PersonRecord, PlaceRecord, RatingRecord, RegionRecord,
    SectRecord, TravelRulesDef,
};
use sim_state::{Holder, WorldDb};
use sim_story::agency::{
    AmbitionWorldContext, ColocationConfig, DynamicAgesConfig, EraScoreInput, NpcArcEngine,
    SeasonStatsInput, TravelCostMatrix, ambition_pull, collect_season_stats_and_ht_falls,
    config_loader, default_ambitions, evaluate_era_scores, milestones,
    resolve_colocations_with_claims, score_ambitions_with_context, tick_annual_spring,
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
fn rc4b_p2_21_22_p3_08_power_score_coalition_overext_and_era_gt_damp() -> Res {
    let mut db = WorldDb::new();
    let s1 = SectId::from_u32(1).must("s1")?;
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "S1".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    let l1 = PlaceId::from_u32(1).must("l1")?;
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "S1 Seat".to_owned(),
            sect_id: Some("s1".to_owned()),
            holder: Some(json!("s1")),
            open: Some(json!(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.great_projects.insert(
        "gp_wip".to_owned(),
        GreatProjectRecord {
            id: "gp_wip".to_owned(),
            place_id: "l1".to_owned(),
            kind: "dan_lo".to_owned(),
            founder_sect_id: Some("s1".to_owned()),
            standing_state: "intact".to_owned(),
            stage: 1,
            damaged_stage: 0,
            ..GreatProjectRecord::default()
        },
    );
    let (sc_wip, _) = sim_story::agency::compute_power_score(&db, s1);
    db.great_projects.insert(
        "gp_done".to_owned(),
        GreatProjectRecord {
            id: "gp_done".to_owned(),
            place_id: "l1".to_owned(),
            kind: "dan_lo".to_owned(),
            founder_sect_id: Some("s1".to_owned()),
            standing_state: "intact".to_owned(),
            stage: 3,
            damaged_stage: 0,
            ..GreatProjectRecord::default()
        },
    );
    let (sc_done, _) = sim_story::agency::compute_power_score(&db, s1);
    assert!(
        (sc_done - sc_wip - 1.6 * 180.0).abs() < 0.05,
        "only completed GP adds 288.0: wip={sc_wip}, done={sc_done}"
    );

    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "wars".to_owned(),
        json!([
            { "id": "w1", "winner": "s1", "end_year": 1195 },
            { "id": "w2", "winner": "s1", "end_year": 1150 }
        ]),
    );
    ledgers.insert(
        "dao_lineages".to_owned(),
        json!([{ "id": "lin1", "sect_id": "s1", "renown": 200.0 }]),
    );
    db.world.w_world_ledgers = Some(ledgers);
    let mut clk = OrdMap::new();
    clk.insert("year".to_owned(), json!(1200));
    db.world.w_clock = Some(clk);
    let (sc_with_ledgers, _) = sim_story::agency::compute_power_score(&db, s1);
    assert!(
        (sc_with_ledgers - sc_done - 187.5).abs() < 0.05,
        "expected +187.5 from 1 recent war win + 200 renown, got {}",
        sc_with_ledgers - sc_done
    );

    // `RC4B-P2-22`: coalition overextension when `rho <= 1.50` AND `share > 0.45 && tenure >= 40`.
    let cfg = DynamicAgesConfig::default();
    let not_oe = sim_story::agency::dynamic_ages::compute_coalition_friction(1200.0, 1000.0, &cfg);
    assert!(!not_oe.active);
    let r1 = RegionRecord {
        id: "r1".to_owned(),
        name: "R1".to_owned(),
        holder: Some(json!("s1")),
        ..RegionRecord::default()
    };
    db.regions
        .insert_with_id(RegionId::from_u32(1).must("r1")?, r1);
    let s2_id = SectId::from_u32(2).must("s2")?;
    db.sects.insert_with_id(
        s2_id,
        SectRecord {
            id: "s2".to_owned(),
            name: "S2".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    // Seed 40y rank1 tenure with 100% region share (`1/1 > 0.45`) and `rho < 1.50`.
    db.ledger.seed_balance(&Holder::Sect(s2_id), 400_000.0);
    let gp_l = db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
    gp_l.insert(
        "great_powers".to_owned(),
        json!({
            "rank1_id": "s1",
            "rank1_tenure_years": 45,
            "overext_tenure_years": 45
        }),
    );
    let _ = tick_annual_spring(&mut db, 1200, 1, &cfg);
    let gp_after = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("great_powers"))
        .and_then(Value::as_object)
        .must("gp")?;
    assert_eq!(
        gp_after
            .get("history")
            .and_then(Value::as_array)
            .map(Vec::len),
        Some(0),
        "quiet year without shifts must log 0 history rows"
    );

    // `RC4B-P3-08`: `gt_damp` is 0.62 on standard vs 0.78 on non-standard presets.
    let mut std_in = EraScoreInput {
        gdp_turnover: 1_000_000.0,
        auction_vol: 160_000.0,
        cur_era_id: "great_compact".to_owned(),
        world_seed: 42,
        ..EraScoreInput::default()
    };
    let sc_std = evaluate_era_scores(&std_in, "", &cfg);
    std_in
        .storyteller_steering
        .insert("preset_is_non_standard".to_owned(), 1.0);
    let sc_non_std = evaluate_era_scores(&std_in, "", &cfg);
    assert!(
        sc_non_std.get("golden_trade").copied().unwrap_or(0.0)
            > sc_std.get("golden_trade").copied().unwrap_or(0.0),
        "non-standard preset must use 0.78 gt_damp instead of 0.62"
    );
    Ok(())
}

#[test]
fn rc4b_p2_23_p3_10_p3_11_colocation_claims_shortlist_escape_upset_and_cap() -> Res {
    let mut db = WorldDb::new();
    let _l1 = seed_place(&mut db, 1, 0.0, 0.0, Vec::new())?;
    let p1 = PersonId::from_u32(1).must("p1")?;
    let p2 = PersonId::from_u32(2).must("p2")?;
    for (pid, elo) in [(p1, 1000.0), (p2, 1600.0)] {
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: pid.to_string(),
                alive: true,
                realm_index: 2,
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        db.ratings.insert(
            pid.to_string(),
            RatingRecord {
                id: pid.to_string(),
                base: Some(elo),
                offset: Some(0.0),
                ..RatingRecord::default()
            },
        );
    }

    let mut claims = ActorClaims::new();
    claims.try_claim(p1, milestones::MILESTONE_CLAIM_OWNER, 4900);
    let mut ow = OrdMap::new();
    ow.insert("lethal".to_owned(), 1.0);
    let mut hooks = OrdMap::new();
    hooks.insert("fate".to_owned(), 1.0);
    let empty_by_hook = OrdMap::new();
    let empty_fatal = OrdMap::new();
    let ccfg = ColocationConfig {
        max_encounters: 10,
        per_place_cap: 3,
        max_shortlist: 16,
        encounter_chance: 1.0,
        upset_threshold: 0.35,
        base_hook_prob: &hooks,
        outcome_weights: &ow,
        outcome_weights_by_hook: &empty_by_hook,
        base_fatal_by_kind: &empty_fatal,
        realm_escape: [0.0, 0.10, 0.22, 0.35, 0.45],
    };
    let mut ctx = make_ctx(1200, 0, 7, None);
    let blocked = resolve_colocations_with_claims(&mut db, &ccfg, Some(&claims), &mut ctx);
    assert_eq!(blocked.encounters, 0, "claimed non-arc NPC excluded");

    claims.clear();
    let mut total_duels = 0usize;
    let mut total_deaths = 0usize;
    for s in 1..=30_u64 {
        let mut d2 = db.clone();
        let mut c2 = make_ctx(1200, 0, s, None);
        let out = resolve_colocations_with_claims(&mut d2, &ccfg, Some(&claims), &mut c2);
        total_duels += out.duels;
        total_deaths += out.deaths;
    }
    assert_eq!(total_duels, 30);
    assert!(
        total_deaths < total_duels,
        "escape mitigation must prevent 100% lethal kills ({total_deaths}/{total_duels})"
    );

    let mut gd = GameData::default();
    gd.npc_agency
        .config
        .insert("max_coloc_encounters_per_place".to_owned(), DataVal::Int(3));
    let acfg = config_loader::agency_config_from_game_data(&gd);
    assert!(
        acfg.max_encounters_per_season >= 64,
        "global seasonal cap must not collapse to 12, got {}",
        acfg.max_encounters_per_season
    );
    Ok(())
}

#[test]
fn rc4b_p2_24_26_27_ambition_milestones_and_travel_sea_dijkstra() -> Res {
    let mut db = WorldDb::new();
    let _l1 = seed_place(
        &mut db,
        1,
        0.0,
        0.0,
        vec![PlaceLinkEntry {
            to: "l2".to_owned(),
            seasons: 1.0,
            kind: "lane".to_owned(),
            km: 90.0 * 25.0,
        }],
    )?;
    let _l2 = seed_place(&mut db, 2, 180.0, 0.0, Vec::new())?;
    let mut p = PersonRecord {
        id: "p1".to_owned(),
        name: "A".to_owned(),
        alive: true,
        realm_index: 1,
        location_id: Some("l1".to_owned()),
        memories: vec![json!({ "kind": "betrayal" })],
        ..PersonRecord::default()
    };
    let ambs = default_ambitions();
    let snap = ambition_pull::WorldPullSnapshot::from_db(&db);
    let base_scores = score_ambitions_with_context(
        &p,
        0,
        4800,
        &ambs,
        50.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&snap),
        },
    );
    let feud_scores = score_ambitions_with_context(
        &p,
        0,
        4800,
        &ambs,
        50.0,
        false,
        AmbitionWorldContext {
            tie_mask: ambition_pull::TIE_MASK_FEUD,
            world_pull: Some(&snap),
        },
    );
    assert!(base_scores.get("trade_or_auction").copied().unwrap_or(0.0) > 0.0);
    assert!(
        feud_scores.get("hunt_rival").copied().unwrap_or(0.0)
            > base_scores.get("hunt_rival").copied().unwrap_or(0.0)
    );
    assert!(feud_scores.get("flee_danger").copied().unwrap_or(0.0) > 0.0);
    p.memories.clear();
    let no_mem_scores = score_ambitions_with_context(
        &p,
        0,
        4800,
        &ambs,
        50.0,
        false,
        AmbitionWorldContext {
            tie_mask: 0,
            world_pull: Some(&snap),
        },
    );
    assert!(
        base_scores.get("hunt_rival").copied().unwrap_or(0.0)
            > no_mem_scores.get("hunt_rival").copied().unwrap_or(0.0)
    );

    let kinds = milestones::milestone_kind_ids();
    assert_eq!(kinds.len(), 10);
    assert!(kinds.contains(&"usurp_elder_seat"));
    assert!(kinds.contains(&"claim_sect_elder_seat"));
    assert!(kinds.contains(&"avenge_fallen_kin"));

    let mut rules = TravelRulesDef::default();
    rules.speed.insert("sea".to_owned(), DataVal::Float(120.0));
    let mat = TravelCostMatrix::from_db_with_rules(&db, &rules);
    assert!((mat.sea_speed() - 120.0).abs() < 1e-6);
    let eta = mat.eta_seasons("l1", "l2", 0, 12).must("sea route eta")?;
    assert_eq!(eta, 1);
    Ok(())
}

#[test]
fn rc4b_p2_25_28_29_arc_stage3_duel_claim_extension_and_ht_estate_resettle() -> Res {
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
                realm_index: 2,
                ..PersonRecord::default()
            },
        );
    }
    let mut arcs_map = OrdMap::new();
    arcs_map.insert(
        "active".to_owned(),
        json!([{
            "arc_id": "arc_s3_1",
            "family": "blood_vendetta",
            "variant_id": "blood_vendetta_v1",
            "state": "STAGE_ACTIVE",
            "stage": 2,
            "roles": { "lead_a": "p1", "lead_b": "p2" },
            "stage_entered_season": 4800
        }]),
    );
    arcs_map.insert(
        "actor_claims".to_owned(),
        json!({
            "p1": { "owner": "arc", "ref_id": "arc_s3_1", "until_season": 4802 },
            "p2": { "owner": "arc", "ref_id": "arc_s3_1", "until_season": 4802 }
        }),
    );
    db.world.w_npc_arcs = Some(arcs_map);

    let mut engine = NpcArcEngine::new(10, 0.35).with_tuning(12, 64, 1.0, 0.0);
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1200, 1, 55, None);
    let out = engine.tick_season(&mut db, &mut claims, &mut ctx);
    assert_eq!(out.stepped, 1);
    assert_eq!(
        out.duels, 1,
        "blood_vendetta stage 3 must run a stage-3 duel"
    );
    let p1_until = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(|ac| ac.get("p1"))
        .and_then(|e| e.get("until_season"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert_eq!(p1_until, ctx.abs_season + 12);

    let ht = PersonId::from_u32(99).must("ht")?;
    let mut ht_rec = PersonRecord {
        id: "p99".to_owned(),
        name: "Fallen HT".to_owned(),
        alive: false,
        realm_index: 4,
        ..PersonRecord::default()
    };
    ht_rec
        .extras
        .insert("_ht_heirless_estate".to_owned(), json!(2500.0));
    db.upsert_person(ht, ht_rec);
    db.ledger.seed_balance(&Holder::Npc(ht), 2500.0);
    db.ledger.begin_season(&[p1, p2, ht], &[]);
    let _ = collect_season_stats_and_ht_falls(
        &mut db,
        &SeasonStatsInput {
            year: 1200,
            season: 1,
            births: 0,
            war_deaths: 0,
            agency_deaths: 0,
            season_event_ids: &[],
        },
    );
    assert!(db.ledger.balance(&Holder::Npc(ht)).abs() < 1e-6);
    assert!(
        !db.people
            .get(ht)
            .is_some_and(|p| p.extras.contains_key("_ht_heirless_estate"))
    );
    assert!(db.ledger_gap().abs() < 1e-6);
    Ok(())
}
