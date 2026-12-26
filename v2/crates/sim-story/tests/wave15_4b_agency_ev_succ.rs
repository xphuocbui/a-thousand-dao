//! Wave 15 Sub-Lane `4B` mandatory regression tests — Agency, Dynamic Ages, Dao Lineages,
//! Evergreen Cycles & Succession (`RC15-4B-P0-01`, `P1-01`, `P1-04`, `P1-09`, `P1-11`,
//! `P2-01..03`, `P2-09`, `P2-11..12`, `P2-17..19`, `P3-02..03`, `P3-08..10`, `IC-W15-M2-06/09`, `M3-01`).

use serde_json::{Value, json};
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{
    AuctionRecord, ItemRecord, MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, WorldDb};
use sim_story::agency::{
    AgencyConfig, ColocationConfig, DynamicAgesConfig, NpcArcEngine, STATE_IDLE, SeasonStatsInput,
    TravelCostMatrix, collect_season_stats_and_ht_falls, dao_lineages,
    dynamic_ages::{compute_coalition_friction_with_war_mult, compute_power_score},
    resolve_colocations_with_claims, tick_annual_spring, tick_s8_3_agency_cached,
};
use sim_story::evergreen::{
    CLAIM_OWNER as EVERGREEN_CLAIM_OWNER, OPEN_TOURNAMENT_META_KEY,
    resolve_player_tournament_challenge_with_claims, tick_s8_evergreen,
};
use sim_story::succession::{inherit_abode, settle_heir_estate};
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

fn pid(n: u32) -> Res<PersonId> {
    PersonId::from_u32(n).must("pid")
}
fn plid(n: u32) -> Res<PlaceId> {
    PlaceId::from_u32(n).must("plid")
}
fn sid(n: u32) -> Res<SectId> {
    SectId::from_u32(n).must("sid")
}
fn rid(n: u32) -> Res<RegionId> {
    RegionId::from_u32(n).must("rid")
}

fn mk_person(
    id: &str,
    name: &str,
    realm: i64,
    sect: Option<&str>,
    loc: Option<&str>,
) -> PersonRecord {
    PersonRecord {
        id: id.to_owned(),
        name: name.to_owned(),
        alive: true,
        age: 28.0,
        realm_index: realm,
        sect_id: sect.map(str::to_owned),
        location_id: loc.map(str::to_owned),
        ..PersonRecord::default()
    }
}

fn mk_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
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

fn add_world_shell(
    db: &mut WorldDb,
    kind: &str,
    leader: Option<&str>,
    extra_pl: bool,
) -> Res<(SectId, PlaceId)> {
    let (r1, s1, l1) = (rid(1)?, sid(1)?, plid(1)?);
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".into(),
            name: "R1".into(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".into(),
            name: "S1".into(),
            status: Some("active".into()),
            kind: Some(kind.into()),
            region_id: Some("r1".into()),
            hq_place_id: Some("l1".into()),
            leader_id: leader.map(str::to_owned),
            loyalty_state: Some(json!("independent")),
            ..SectRecord::default()
        },
    );
    for n in 1..=if extra_pl { 2 } else { 1 } {
        let id = plid(n)?;
        db.upsert_place(
            id,
            PlaceRecord {
                id: id.to_string(),
                name: format!("L{n}"),
                region_id: Some("r1".into()),
                holder: Some(json!("s1")),
                open: Some(json!(true)),
                hidden: Some(false),
                ..PlaceRecord::default()
            },
        );
    }
    let mut mk_fields = OrdMap::new();
    mk_fields.insert(
        "classes".into(),
        json!({"artifact": {"kind": "artifact", "p": 1.0}}),
    );
    db.markets.insert(
        "mk:s1".into(),
        MarketRecord {
            id: "mk:s1".into(),
            fields: mk_fields,
        },
    );
    Ok((s1, l1))
}

#[test]
fn rc15_4b_p0_01_resolved_arc_never_leaks_actor_claims_and_tracks_timeout_counters() -> Res {
    let mut db = WorldDb::new();
    let (p1, p2, p3, p4, p5) = (pid(1)?, pid(2)?, pid(3)?, pid(4)?, pid(5)?);
    for (p, name, alive) in [
        (p1, "A1", true),
        (p2, "B1", true),
        (p3, "C1", true),
        (p4, "D1", false),
        (p5, "E1", true),
    ] {
        let mut rec = mk_person(&p.to_string(), name, 2, None, None);
        rec.alive = alive;
        db.upsert_person(p, rec);
    }
    let mut arcs_map = OrdMap::new();
    arcs_map.insert(
        "active".to_owned(),
        json!([
            {"arc_id": "arc_climax", "family": "prodigy_rivalry", "variant_id": "prodigy_rivalry_v1", "state": "STAGE_ACTIVE", "stage": 3, "roles": {"lead_a": "p1", "lead_b": "p2"}, "stage_entered_season": 4800},
            {"arc_id": "arc_timeout", "family": "relic_scramble", "variant_id": "relic_scramble_v1", "state": "STAGE_ACTIVE", "stage": 1, "roles": {"lead_a": "p3", "lead_b": "p5"}, "stage_entered_season": 4780},
            {"arc_id": "arc_dead", "family": "blood_vendetta", "variant_id": "blood_vendetta_v1", "state": "STAGE_ACTIVE", "stage": 1, "roles": {"lead_a": "p4", "lead_b": "p5"}, "stage_entered_season": 4800},
            {"arc_id": "arc_bad_lead", "family": "blood_vendetta", "variant_id": "blood_vendetta_v1", "state": "STAGE_ACTIVE", "stage": 1, "roles": {"lead_a": "p5", "lead_b": "not_a_pid"}, "stage_entered_season": 4800}
        ]),
    );
    arcs_map.insert(
        "actor_claims".to_owned(),
        json!({
            "p1": {"owner": "arc", "ref_id": "arc_climax", "until_season": 4816},
            "p2": {"owner": "arc", "ref_id": "arc_climax", "until_season": 4816},
            "p3": {"owner": "arc", "ref_id": "arc_timeout", "until_season": 4816},
            "p4": {"owner": "arc", "ref_id": "arc_dead", "until_season": 4816},
            "p5": {"owner": "arc", "ref_id": "arc_bad_lead", "until_season": 4816}
        }),
    );
    db.world.w_npc_arcs = Some(arcs_map);

    let mut claims = ActorClaims::new();
    for (p, aid) in [
        (p1, "arc_climax"),
        (p2, "arc_climax"),
        (p3, "arc_timeout"),
        (p5, "arc_bad_lead"),
    ] {
        claims.upsert_from_db(p, aid, 4816);
    }
    let mut eng = NpcArcEngine::new(0, 0.35).with_tuning(16, 64, 1.0, 0.0);
    let mut ctx = mk_ctx(1200, 0, 77, None);
    let _ = eng.tick_season(&mut db, &mut claims, &mut ctx);

    for p in [p1, p2, p3, p5] {
        assert!(
            !claims.is_claimed_at(p, None, 4800),
            "live claim leaked for {p}"
        );
    }
    let w_arcs = db.world.w_npc_arcs.as_ref().must("w_npc_arcs")?;
    let ac = w_arcs
        .get("actor_claims")
        .and_then(Value::as_object)
        .must("actor_claims")?;
    for k in ["p1", "p2", "p3", "p4", "p5"] {
        assert!(!ac.contains_key(k), "zombie claim leaked for {k}");
    }
    assert_eq!(w_arcs.get("closed_total").and_then(Value::as_u64), Some(4));
    assert_eq!(
        w_arcs.get("fallback_timeout_total").and_then(Value::as_u64),
        Some(1)
    );
    let legacy = w_arcs
        .get("arcs")
        .and_then(Value::as_array)
        .must("legacy arcs")?;
    let reason = |id: &str| {
        legacy
            .iter()
            .find(|v| v.get("arc_id").and_then(Value::as_str) == Some(id))
            .and_then(|v| v.get("fallback_reason"))
            .and_then(Value::as_str)
    };
    assert_eq!(reason("arc_timeout"), Some("timeout"));
    assert_eq!(reason("arc_dead"), Some("actor_dead"));
    assert_eq!(reason("arc_bad_lead"), Some("actor_missing"));
    assert_eq!(reason("arc_climax"), None);
    Ok(())
}

#[test]
fn rc15_4b_p1_01_spring_gp_ranking_reads_lineage_renown_points_and_ledger_war_wins() -> Res {
    let mut db = WorldDb::new();
    let (s1, _) = add_world_shell(&mut db, "minor", Some("p1"), false)?;
    let s2 = sid(2)?;
    db.sects.insert_with_id(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "S2".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            ..SectRecord::default()
        },
    );
    for i in 1..=25_u32 {
        let p = pid(i)?;
        let mut rec = mk_person(
            &format!("p{i}"),
            &format!("Đệ Tử {i}"),
            if i == 1 { 2 } else { 0 },
            Some("s1"),
            Some("l1"),
        );
        rec.age = 30.0;
        db.upsert_person(p, rec);
    }
    let mut ledgers = OrdMap::new();
    ledgers.insert("dao_lineages".to_owned(), json!({"lin_blood_p1": {"id": "lin_blood_p1", "sect_id": "s1", "renown": 3, "renown_points": 2472.0}}));
    ledgers.insert("wars".to_owned(), json!([{"id": "w_hist_1", "attacker_id": "s1", "defender_id": "s2", "outcome": "attacker_won", "started_year": 1248, "end_year": 1249}]));
    db.world.w_world_ledgers = Some(ledgers);
    let mut clk = OrdMap::new();
    clk.insert("year".to_owned(), json!(1250));
    db.world.w_clock = Some(clk);

    let (standalone_score, _) = compute_power_score(&db, s1);
    let cfg = DynamicAgesConfig {
        promote_sustain_years: 1,
        ..DynamicAgesConfig::default()
    };
    let spring = tick_annual_spring(&mut db, 1250, 11, &cfg);
    assert!(
        spring.promoted_sects.contains(&s1),
        "s1 must promote (score={standalone_score})"
    );
    let ranked_s1 = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("great_powers"))
        .and_then(|g| g.get("ranked"))
        .and_then(Value::as_array)
        .and_then(|a| {
            a.iter()
                .find(|r| r.get("sect_id").and_then(Value::as_str) == Some("s1"))
        })
        .and_then(|r| r.get("score"))
        .and_then(Value::as_f64)
        .must("ranked s1")?;
    assert!((ranked_s1 - standalone_score).abs() < 1.0 && ranked_s1 > 1600.0);
    Ok(())
}

#[test]
fn rc15_4b_p1_04_player_tournament_challenge_releases_live_and_db_claims() -> Res {
    let mut db = WorldDb::new();
    let (s1, l1) = add_world_shell(&mut db, "great", None, true)?;
    let (p1, p2, p3) = (pid(1)?, pid(2)?, pid(3)?);
    let mut pl = mk_person("p1", "Hàn Lập", 2, Some("s1"), Some("l2"));
    pl.is_player = true;
    db.upsert_person(p1, pl);
    db.upsert_person(p2, mk_person("p2", "Thủ Lôi", 2, Some("s1"), Some("l1")));
    db.upsert_person(p3, mk_person("p3", "Ứng Viên", 2, Some("s1"), Some("l1")));
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Sect(s1), 30_000.0);
    db.ledger.seed_balance(&Holder::Player, 100.0);
    db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert(
            "forced_cycles".to_owned(),
            json!([{"cycle_id": "sect_tournament", "region_id": "r1"}]),
        );

    let mut claims = ActorClaims::new();
    let mut ctx = mk_ctx(1250, 0, 19, Some(p1));
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);
    assert!(claims.is_claimed_at(p2, None, 5000) && claims.is_claimed_at(p3, None, 5000));

    // RC15-4B-P3-09: refuse challenge while player is away from venue (`l2 != l1`).
    let away =
        resolve_player_tournament_challenge_with_claims(&mut db, Some(&mut claims), p1, true, 5001);
    assert!(!away.ok && away.reason == "not_at_venue");

    let _ = db.set_person_location(p1, Some(l1));
    let res =
        resolve_player_tournament_challenge_with_claims(&mut db, Some(&mut claims), p1, true, 5001);
    assert!(res.ok && res.player_won);
    assert!(!claims.is_claimed_at(p2, None, 5001) && !claims.is_claimed_at(p3, None, 5001));
    assert!(!claims.is_claimed(p2, Some(EVERGREEN_CLAIM_OWNER)));
    let db_ac = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object);
    assert!(db_ac.is_none_or(|m| !m.contains_key("p2") && !m.contains_key("p3")));
    Ok(())
}

#[test]
fn rc15_4b_p1_09_succession_inherits_and_clears_insect_colonies() -> Res {
    let mut db = WorldDb::new();
    let (p1, p2) = (pid(1)?, pid(2)?);
    let mut old = mk_person("p1", "Tiền Bối", 3, None, None);
    old.is_player = true;
    old.insect_colonies = Some(json!([
        {"id": "col_a", "species_id": "fire_ant", "tier": 1, "count": 5, "deploy_count": 3, "mode": "maintain"},
        {"id": "col_b", "species_id": "gold_cicada", "tier": 4, "count": 2, "deploy_count": 2, "mode": "maintain"}
    ]));
    let mut heir = mk_person("p2", "Hậu Bối", 0, None, None);
    heir.parent_id = Some("p1".to_owned());
    heir.extras.insert("ngu_thu_level".to_owned(), json!(3));
    db.upsert_person(p1, old);
    db.upsert_person(p2, heir);
    db.ledger.set_player_id_raw(Some(p1));

    let _ = settle_heir_estate(&mut db, p1, p2);
    assert!(db.people.get(p1).must("p1")?.insect_colonies.is_none());
    let cols = db
        .people
        .get(p2)
        .must("p2")?
        .insect_colonies
        .as_ref()
        .and_then(Value::as_array)
        .must("cols")?;
    assert_eq!(cols.len(), 2);
    let fire = cols
        .iter()
        .find(|c| c.get("species_id").and_then(Value::as_str) == Some("fire_ant"))
        .must("fire")?;
    assert_eq!(
        fire.get("heirloom_locked").and_then(Value::as_bool),
        Some(false)
    );
    assert_eq!(fire.get("mode").and_then(Value::as_str), Some("maintain"));
    let cicada = cols
        .iter()
        .find(|c| c.get("species_id").and_then(Value::as_str) == Some("gold_cicada"))
        .must("cicada")?;
    assert_eq!(
        cicada.get("heirloom_locked").and_then(Value::as_bool),
        Some(true)
    );
    assert_eq!(cicada.get("mode").and_then(Value::as_str), Some("dormant"));
    assert_eq!(cicada.get("deploy_count").and_then(Value::as_i64), Some(0));
    Ok(())
}

#[test]
fn rc15_4b_p1_11_auto_tournament_excludes_player_and_uses_contender_ids() -> Res {
    let mut db = WorldDb::new();
    let (p1, p2, p3, p4) = (pid(1)?, pid(2)?, pid(3)?, pid(4)?);
    let mut player = mk_person("p1", "Siêu Cấp Player", 4, None, None);
    player.is_player = true;
    player.level = 110;
    db.upsert_person(p1, player);
    db.upsert_person(p2, mk_person("p2", "Bracket A", 1, None, None));
    db.upsert_person(p3, mk_person("p3", "Bracket B", 1, None, None));
    db.upsert_person(p4, mk_person("p4", "Outsider", 4, None, None));

    let mut eg_rec = OrdMap::new();
    eg_rec.insert(
        "active_cycles".to_owned(),
        json!([{"cycle_id": "grand_gathering", "kind": "sect_tournament", "occurrence": 1, "contender_ids": ["p2", "p3"], "expires_season": 5004}]),
    );
    db.world
        .extras
        .insert("w_evergreen_cycles".to_owned(), eg_rec);
    db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert(
            OPEN_TOURNAMENT_META_KEY.to_owned(),
            json!({"status": "announced"}),
        );

    let mut claims = ActorClaims::new();
    let mut ctx = mk_ctx(1251, 0, 99, Some(p1));
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);
    let st = sim_story::evergreen::load_state(&db);
    assert!(
        matches!(st.last_champion_id.as_str(), "p2" | "p3"),
        "bad champ: {}",
        st.last_champion_id
    );
    Ok(())
}

#[test]
fn rc15_4b_p2_01_09_17_18_agency_travel_targets_idle_reset_ocean_block_and_coloc_claims() -> Res {
    let mut db = WorldDb::new();
    let (l1, l2, l3) = (plid(1)?, plid(2)?, plid(3)?);
    let lnk = |to: &str| {
        vec![PlaceLinkEntry {
            to: to.to_owned(),
            kind: "road".to_owned(),
            seasons: 1.0,
            km: 0.0,
        }]
    };
    let mk_node =
        |id: &str, kind: Option<&str>, reg: &str, x: i32, links: Vec<PlaceLinkEntry>| PlaceRecord {
            id: id.to_owned(),
            name: id.to_owned(),
            kind: kind.map(str::to_owned),
            region_id: Some(reg.to_owned()),
            tile: Some(json!([x, 0])),
            links,
            ..PlaceRecord::default()
        };
    db.upsert_place(l1, mk_node("l1", None, "r_main", 0, lnk("l2")));
    db.upsert_place(l2, mk_node("l2", None, "r_main", 20, lnk("l1")));
    db.upsert_place(l3, mk_node("l3", Some("island"), "r_isl", 25, Vec::new()));
    let mat = TravelCostMatrix::from_db(&db);
    assert_eq!(mat.eta_seasons("l1", "l2", 0, 12), Some(1));
    assert_eq!(mat.eta_seasons("l1", "l3", 0, 12), None);
    assert!(mat.eta_seasons("l1", "l3", 1, 12).is_some());

    // P2-18: colocation trusts actual ActorClaims owner over stale agent["arc_id"].
    let (p1, p2, p3) = (pid(1)?, pid(2)?, pid(3)?);
    let mut a = mk_person("p1", "Claimed", 2, None, Some("l1"));
    a.agent = Some(json!({"arc_id": "arc_stale"}));
    db.upsert_person(p1, a);
    db.upsert_person(p2, mk_person("p2", "Free", 2, None, Some("l1")));
    let mut claims = ActorClaims::new();
    claims.upsert_from_db(p1, "evergreen", 4810);
    let (eh, ew, eb, ef) = (OrdMap::new(), OrdMap::new(), OrdMap::new(), OrdMap::new());
    let cfg = ColocationConfig {
        max_encounters: 4,
        per_place_cap: 2,
        max_shortlist: 8,
        encounter_chance: 1.0,
        upset_threshold: 0.35,
        base_hook_prob: &eh,
        outcome_weights: &ew,
        outcome_weights_by_hook: &eb,
        base_fatal_by_kind: &ef,
        realm_escape: [0.0; 5],
    };
    let mut ctx = mk_ctx(1200, 0, 7, None);
    assert_eq!(
        resolve_colocations_with_claims(&mut db, &cfg, Some(&claims), &mut ctx).encounters,
        0
    );

    // P2-09: Tier-2 cultivating agent prunes expired cooldowns & resets state to IDLE.
    let mut c = mk_person("p3", "Tier2", 0, None, Some("l1"));
    c.agent = Some(json!({
        "tier": 2, "sticky_tier": 2, "state": "PURSUING_LOCAL", "promoted_season": 4800,
        "ambitions": [{"id": "wander_for_fate", "started_season": 4790}],
        "goal_cooldowns": {"old_goal": 4799, "active_goal": 4820}
    }));
    db.upsert_person(p3, c);
    let mut ag_cfg = AgencyConfig {
        arc_hard_max: 0,
        ..AgencyConfig::default()
    };
    ag_cfg
        .ambitions
        .retain(|am| am.id == "cultivate_diligently");
    let _ = tick_s8_3_agency_cached(&mut db, &mut claims, &ag_cfg, &mut ctx);
    let ag = db
        .people
        .get(p3)
        .and_then(|p| p.agent.as_ref())
        .must("agent")?;
    assert_eq!(ag.get("state").and_then(Value::as_str), Some(STATE_IDLE));
    assert!(ag.get("ambitions").is_none());
    let cds = ag
        .get("goal_cooldowns")
        .and_then(Value::as_object)
        .must("cds")?;
    assert!(!cds.contains_key("old_goal") && cds.contains_key("active_goal"));
    Ok(())
}

#[test]
fn rc15_4b_p2_03_dao_lineages_phase1_foundation_and_cap_eviction() -> Res {
    assert_eq!(dao_lineages::COMPOUND_SURNAMES.split('|').count(), 24);
    assert_eq!(dao_lineages::extract_surname("Công Tôn Duẫn"), "Công Tôn");
    assert_eq!(dao_lineages::extract_surname("Âu Dương Phong"), "Âu Dương");
    assert_eq!(dao_lineages::extract_surname("Hàn Lập"), "Hàn");
    assert_eq!(
        dao_lineages::format_su_mon_name("Hàn Lập", "vi"),
        "Hàn Lập Nhất Mạch"
    );
    assert_eq!(
        dao_lineages::format_su_mon_name("Hàn Lập", "en"),
        "Hàn Lập Inheritance"
    );
    assert_eq!(
        dao_lineages::format_blood_name("Công Tôn Duẫn", "vi"),
        "Gia Tộc Công Tôn"
    );
    assert_eq!(
        dao_lineages::format_blood_name("Công Tôn Duẫn", "en"),
        "House of Công Tôn"
    );

    let mut db = WorldDb::new();
    let (p1, p2, p3) = (pid(1)?, pid(2)?, pid(3)?);
    db.upsert_person(p1, mk_person("p1", "Công Tôn Trường", 3, Some("s1"), None));
    db.upsert_person(p2, mk_person("p2", "Công Tôn Minh", 1, Some("s1"), None));
    db.upsert_person(p3, mk_person("p3", "Công Tôn Kiệt", 2, Some("s1"), None));
    let req = |f: PersonId, yr: i32, sect: &'static str, pts: f64, ev: bool| {
        dao_lineages::RegisterLineageReq {
            founder_id: f,
            kind: dao_lineages::KIND_BLOOD,
            lineage_name: "",
            founded_year: yr,
            sect_id: sect,
            initial_points: pts,
            emit_event: ev,
            season: 0,
        }
    };
    let lin =
        dao_lineages::register_lineage(&mut db, &req(p1, 1200, "s1", 25.0, true)).must("reg")?;
    let lid = lin
        .get("id")
        .and_then(Value::as_str)
        .must("lid")?
        .to_owned();
    assert!(
        dao_lineages::enroll_member(&mut db, &lid, p2)
            && dao_lineages::enroll_member(&mut db, &lid, p3)
    );
    let _ = dao_lineages::add_renown(&mut db, &lid, 300.0);
    let _ = dao_lineages::set_blessed(&mut db, &lid, true);
    let b = dao_lineages::get_lineage_bonus(&db, db.people.get(p2).must("p2")?);
    assert!((b.cult_bonus - dao_lineages::CULT_BONUS_CAP).abs() < 1e-9);
    assert!((b.bt_bonus - dao_lineages::BT_BONUS_CAP).abs() < 1e-9);

    db.people.get_mut(p2).must("p2")?.alive = false;
    assert_eq!(
        dao_lineages::on_person_death(&mut db, p2),
        vec![lid.clone()]
    );
    let lins = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("dao_lineages"));
    assert_eq!(
        lins.and_then(|m| m.get(&lid)?.get("heir_id")?.as_str()),
        Some("p3")
    );

    for i in 10..150_u32 {
        let p = pid(i)?;
        let mut rec = mk_person(&format!("p{i}"), &format!("Họ {i}"), 1, None, None);
        rec.alive = i >= 120;
        db.upsert_person(p, rec);
        let _ =
            dao_lineages::register_lineage(&mut db, &req(p, 1200 + (i as i32), "", 10.0, false));
    }
    let map = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("dao_lineages"))
        .and_then(Value::as_object)
        .must("map")?;
    assert!(map.len() <= dao_lineages::MAX_LINEAGES && map.contains_key(&lid));
    Ok(())
}

#[test]
fn rc15_4b_p2_11_12_19_p3_10_succession_bt_disposal_abode_cleanup_field_plots_and_ascension() -> Res
{
    let mut db = WorldDb::new();
    let (l1, l2, p1, p2) = (plid(1)?, plid(2)?, pid(1)?, pid(2)?);
    let mut mk_abode = |id: PlaceId, s: &str, owner: &str, grade: i64| {
        db.upsert_place(
            id,
            PlaceRecord {
                id: s.to_owned(),
                name: s.to_owned(),
                qi: Some(json!({"abode": {"owner": owner, "grade": grade, "state": "claimed"}})),
                ..PlaceRecord::default()
            },
        );
    };
    mk_abode(l1, "l1", "p1", 3);
    mk_abode(l2, "l2", "p2", 1);
    let mut old = mk_person("p1", "Predecessor", 2, None, Some("l1"));
    old.is_player = true;
    old.home_id = Some("l1".to_owned());
    old.abode_grade = Some(3);
    let mut heir = mk_person("p2", "Heir", 0, None, Some("l2"));
    heir.parent_id = Some("p1".to_owned());
    heir.home_id = Some("l2".to_owned());
    heir.abode_grade = Some(1);
    db.upsert_person(p1, old);
    db.upsert_person(p2, heir);
    db.ledger.set_player_id_raw(Some(p1));

    let mut mk_item = |owner: Option<&str>,
                       kind: &str,
                       tpl: Option<&str>,
                       plot: Option<i64>,
                       tier: Option<i64>|
     -> Res<ItemId> {
        let id = ItemId::from_u32(db.alloc_id("items")).must("item")?;
        db.upsert_item(
            id,
            ItemRecord {
                id: id.to_string(),
                owner_id: owner.map(str::to_owned),
                kind: Some(kind.into()),
                template_id: tpl.map(str::to_owned),
                plot: plot.map(|p| json!(p)),
                tier,
                rarity: tier.map(|_| 5),
                ..ItemRecord::default()
            },
        );
        Ok(id)
    };
    let bt_iid = mk_item(Some("p1"), "pill", Some("truc_co_dan"), None, None)?;
    let asc_iid = mk_item(None, "artifact", None, None, Some(4))?;
    let herbs: Vec<ItemId> = (0..3)
        .map(|plot| mk_item(Some("p1"), "herb", None, Some(plot), None))
        .collect::<Res<_>>()?;
    let mut esc = OrdMap::new();
    esc.insert("ascension_heirlooms".into(), json!([asc_iid.to_string()]));
    db.world.extras.insert("w_succession_escrow".into(), esc);

    assert_eq!(inherit_abode(&mut db, p1, p2), 2);
    assert_eq!(
        db.places
            .get(l2)
            .and_then(|pl| pl.qi.as_ref()?.get("abode")?.get("owner")?.as_str()),
        Some("")
    );
    let res = settle_heir_estate(&mut db, p1, p2);
    assert!(res.heirlooms_moved >= 1);
    assert_eq!(
        db.items.get(asc_iid).and_then(|i| i.owner_id.as_deref()),
        Some("p2")
    );
    assert_eq!(db.items.get(bt_iid).and_then(|i| i.lost), Some(true));
    assert_eq!(
        herbs
            .iter()
            .filter(|&&id| db.items.get(id).and_then(|i| i.owner_id.as_deref()) == Some("p2"))
            .count(),
        3
    );
    Ok(())
}

#[test]
fn rc15_4b_p3_02_08_09_legacy_auction_date_turbulent_coalition_and_grand_auction_sect() -> Res {
    let cfg = DynamicAgesConfig::default();
    assert!(!compute_coalition_friction_with_war_mult(1300.0, 1000.0, 0.1, 0, 1.0, &cfg).active);
    let turb = compute_coalition_friction_with_war_mult(1300.0, 1000.0, 0.1, 0, 1.8, &cfg);
    assert!(
        turb.active
            && turb.coalition_friction >= 12.0
            && turb.coalition_pact_bonus >= cfg.coalition_pact_bonus * 1.40 - 1e-6
    );

    let mut db = WorldDb::new();
    let aid = AuctionId::from_u32(1).must("aid")?;
    let mut extras = OrdMap::new();
    extras.insert("season_volume".to_owned(), json!(9_000.0));
    db.upsert_auction(
        aid,
        AuctionRecord {
            id: "c1".to_owned(),
            year: 1200,
            season: 0,
            status: "settled".to_owned(),
            settled_season: None,
            extras,
            ..AuctionRecord::default()
        },
    );
    let run_s = |db: &mut WorldDb, season: u32| {
        collect_season_stats_and_ht_falls(
            db,
            &SeasonStatsInput {
                year: 1200,
                season,
                births: 0,
                war_deaths: 0,
                agency_deaths: 0,
                season_event_ids: &[],
            },
        )
    };
    assert!(
        (run_s(&mut db, 0).stats.auction_vol - 9_000.0).abs() < 1e-6
            && run_s(&mut db, 1).stats.auction_vol.abs() < 1e-6
    );

    // IC-W15-M2-09 (P3-09): Grand Auction passes venue `"sect"` to `apply_market_shock_val`.
    let _ = add_world_shell(&mut db, "great", None, false)?;
    db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert(
            "forced_cycles".to_owned(),
            json!([{"cycle_id": "grand_auction"}]),
        );
    let mut claims = ActorClaims::new();
    let mut ctx = mk_ctx(1250, 0, 55, None);
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);
    let has_s1_shock = db
        .world
        .extras
        .get("w_market_shocks")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter()
                .any(|sh| sh.get("sect").and_then(Value::as_str) == Some("s1"))
        });
    assert!(
        has_s1_shock,
        "IC-W15-M2-09 grand_auction must emit local market shock with sect=s1"
    );
    Ok(())
}
