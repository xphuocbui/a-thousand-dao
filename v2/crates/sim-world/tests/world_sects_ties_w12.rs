//! Wave 12 Sub-Lane 3B regression tests (`RC503-P3-14`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_combat::compiler::{compile_library, compile_sim_build_json, constants_from_game_data};
use sim_combat::ranking::{PanelJobIn, PanelKnobs, build_ladder_data};
use sim_core::{EventId, GodotPcg32, ItemId, OrdMap, PersonId, ProvinceId, SectId};
use sim_data::{EventRecord, FsAssetSource, GameData, ItemRecord, StandingRecord};
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{Holder, MoneyCause};
use sim_world::build_gen::generator::unspent_tree_points;
use sim_world::build_gen::{clear_build_gen_cache, sync_natal_pause};
use sim_world::builder::bootstrap_minimal_sect_world;
use sim_world::pruning::{
    compact_dead_strangers, gc_mundane_dead_and_unowned_items, prune_old_events,
};
use sim_world::rating_bg_compile::{
    PairJob, RatingBgService, RatingBudgetConfig, SeasonBatchInput, run_season_batch_with_share,
};
use sim_world::sects::{
    DiplomacyAction, SectEconomyConfig, WarRecord, build_best, challenge_sect_head, conclude_war,
    diplomacy_action_gated, effective_war_odds, open_war, resolve_wars, standing_key,
    war_defense_mult,
};
use sim_world::ties::{add_pinned, end_part, notable};

fn load_game_data() -> Result<GameData, String> {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let assets_data = root
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data");
    let src = FsAssetSource::new(assets_data, None);
    GameData::load(&src).map_err(|e| format!("load GameData failed: {e}"))
}

#[test]
fn war_defense_mult_and_effective_war_odds_parity() {
    let (db, _rng) = bootstrap_minimal_sect_world(41).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    assert!((war_defense_mult(&db, s1) - 1.2).abs() < 1e-9);
    assert!((effective_war_odds(1.8, 1.0) - 1.8).abs() < 1e-9);
    assert!((effective_war_odds(1.8, 2.0) - 0.9).abs() < 1e-9);
    assert!((effective_war_odds(0.2, 4.0) - 0.45).abs() < 1e-9);
}

#[test]
fn conclude_war_vassal_and_no_truce_on_fall() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(43).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let s2 = SectId::from_u32(2).expect("s2");
    if let Some(sb) = db.sects.get_mut(s2) {
        sb.kind = Some("minor".to_owned());
    }
    open_war(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s2,
            goal: "vassal".to_owned(),
            target_region: None,
            warscore: 100,
            goal_threshold: 100,
            started_year: 1201,
            started_season: 0,
        },
    );
    let fell = conclude_war(&mut db, s1, s2, 1201, 1).expect("conclude vassal");
    assert!(!fell, "vassal war must subjugate without falling defender");
    assert_eq!(
        db.sects.get(s2).and_then(|s| s.lord_id.as_deref()),
        Some("s1")
    );
}

#[test]
fn resolve_wars_weariness_truce_uses_pipe_key() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(47).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let s2 = SectId::from_u32(2).expect("s2");
    open_war(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s2,
            goal: "region".to_owned(),
            target_region: Some("r1".to_owned()),
            warscore: 0,
            goal_threshold: 100,
            started_year: 1200,
            started_season: 0,
        },
    );
    // Populate the real weariness fields `w_a` / `w_d` read by `wars_resolve` (`RC6-03-P1-42`).
    if let Some(Value::Array(arr)) = db.world.w_wars.as_mut().and_then(|m| m.get_mut("wars"))
        && let Some(obj) = arr.first_mut().and_then(Value::as_object_mut)
    {
        obj.insert("w_a".to_owned(), Value::from(39.0));
        obj.insert("w_d".to_owned(), Value::from(39.0));
    }
    let mut strengths = OrdMap::new();
    strengths.insert(s1, 100.0);
    strengths.insert(s2, 100.0);
    let mut rng = GodotPcg32::keyed(47, "w12_truce");
    let concluded = resolve_wars(&mut db, &strengths, 1202, 1, &mut rng).expect("resolve_wars");
    assert_eq!(concluded, 1, "weariness >= 40 must conclude war in truce");
    let map = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("truce_count"))
        .and_then(Value::as_object)
        .expect("truce_count map must exist after weariness truce");
    assert!(
        map.contains_key("s1|s2"),
        "expected pipe key s1|s2: {map:?}"
    );
    assert!(!map.contains_key("s1:s2"));
    let rel = db
        .sects
        .get(s1)
        .and_then(|s| s.relation.as_ref())
        .and_then(|r| r.get("s2"))
        .and_then(Value::as_str);
    assert_eq!(rel, Some("truce"), "war must end in truce");
}

#[test]
fn diplomacy_action_gated_transfers_stone_and_seals_pact() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(53).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let s2 = SectId::from_u32(2).expect("s2");
    let player_id = db.ledger.player_id().expect("player");
    db.ledger
        .mint(
            &Holder::Npc(player_id),
            5_000.0,
            &MoneyCause::Moved("test".to_owned()),
        )
        .expect("mint player");
    if let Some(p) = db.people.get_mut(player_id) {
        p.sect_id = Some("s1".to_owned());
        p.sect_rank = Some("truong_lao".to_owned());
        p.realm_index = 1;
    }
    let sk = standing_key(s1, player_id);
    db.standing.insert(
        sk.clone(),
        StandingRecord {
            id: sk,
            sect: "s1".to_owned(),
            person: player_id.to_string(),
            standing: 50.0,
            contribution: 1_000.0,
            ..StandingRecord::default()
        },
    );
    if let Some(sa) = db.sects.get_mut(s1) {
        sa.attitude = Some(json!({"s2": 36.0}));
        sa.relation = Some(json!({"s2": "peace"}));
    }
    if let Some(sb) = db.sects.get_mut(s2) {
        sb.attitude = Some(json!({"s1": 45.0}));
        sb.relation = Some(json!({"s1": "peace"}));
    }
    let before_s2 = db.ledger.balance(&Holder::Sect(s2));
    let ok = diplomacy_action_gated(
        &mut db,
        s1,
        s2,
        player_id,
        DiplomacyAction::SendPactEnvoy,
        120,
    );
    assert!(ok, "expected pact envoy to succeed");
    assert!(
        db.ledger.balance(&Holder::Sect(s2)) > before_s2,
        "envoy fee must transfer to target sect treasury"
    );
    let rel = db
        .sects
        .get(s1)
        .and_then(|s| s.relation.as_ref())
        .and_then(|r| r.get("s2"))
        .and_then(Value::as_str);
    assert_eq!(rel, Some("pact"));
}

#[test]
fn challenge_sect_head_deducts_single_loss_penalty() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(59).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let head = db
        .sects
        .get(s1)
        .and_then(|s| s.leader_id.as_deref())
        .and_then(|id| id.parse::<PersonId>().ok())
        .expect("head");
    let challenger = db
        .by_sect(s1)
        .iter()
        .copied()
        .find(|&pid| pid != head)
        .expect("challenger");
    if let Some(hp) = db.people.get_mut(head) {
        hp.power = Some(50_000.0);
    }
    if let Some(s) = db.sects.get_mut(s1) {
        s.lineage_elements = vec!["hoa".to_owned()];
        s.leans.clear();
    }
    if let Some(cp) = db.people.get_mut(challenger) {
        cp.sect_rank = Some("truong_lao".to_owned());
        cp.realm_index = 3;
        cp.power = Some(100.0);
        cp.linh_can = Some(json!({"elements": {"hoa": 80.0}}));
    }
    let sk = standing_key(s1, challenger);
    db.standing.insert(
        sk.clone(),
        StandingRecord {
            id: sk.clone(),
            sect: "s1".to_owned(),
            person: challenger.to_string(),
            standing: 80.0,
            contribution: 2_000.0,
            ..StandingRecord::default()
        },
    );
    let res = challenge_sect_head(&mut db, s1, challenger, 1205, 0).expect("challenge");
    assert!(!res.ok);
    assert_eq!(res.code, "lost_challenge");
    let after = db.standing.get(&sk).expect("standing").contribution;
    assert!(
        (after - 1_250.0).abs() < 1e-6,
        "expected single 50% penalty (2000 - 750 = 1250), got {after}"
    );
}

#[test]
fn works_build_best_preserves_array_buildings() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(61).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let p1 = ProvinceId::from_u32(1).expect("p1");
    if let Some(prov) = db.provinces.get_mut(p1) {
        prov.buildings = Some(json!([
            {"kind": "road", "level": 1, "state": "active", "unpaid": 0, "ruined": false}
        ]));
    }
    db.ledger
        .mint(
            &Holder::Sect(s1),
            100_000.0,
            &MoneyCause::Moved("test".to_owned()),
        )
        .expect("mint");
    let cfg = SectEconomyConfig::default();
    let res = build_best(&cfg, &mut db, s1, "holdings", 50_000.0).expect("build_best");
    assert!(res.spent <= 50_000.0 + 1e-6);
    let prov = db.provinces.get(p1).expect("p1");
    let has_road = match prov.buildings.as_ref().expect("buildings must remain") {
        Value::Array(arr) => arr
            .iter()
            .any(|b| b.get("kind").and_then(Value::as_str) == Some("road")),
        Value::Object(map) => map.contains_key("road"),
        other => panic!("unexpected buildings layout: {other:?}"),
    };
    assert!(has_road, "existing array building must survive build_best");
}

#[test]
fn build_gen_unspent_points_and_sync_natal_pause() -> Result<(), String> {
    let gd = load_game_data()?;
    let graph = DaoDoGraph::from_game_data(&gd).map_err(|e| format!("{e:?}"))?;
    let (mut db, _rng) = bootstrap_minimal_sect_world(67).expect("bootstrap");
    let pid = db
        .living()
        .iter()
        .copied()
        .find(|&p| {
            db.people
                .get(p)
                .is_some_and(|r| !r.is_player && !r.is_beast)
        })
        .expect("npc");
    let iid = ItemId::from_u32(9001).expect("iid");
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            name: Some("Natal Blade".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some(pid.to_string()),
            lost: Some(true),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(pid) {
        p.realm_index = 2;
        p.level = 41;
        p.level_peak = 41;
        p.tree_points = None;
        p.side_tree_ranks = Some(json!({"tech:t1": {"__free_spent__": 2, "n1": 3}}));
        p.natal_item_id = Some(iid.to_string());
        p.natal_seasons = Some(12.0);
        p.equipped = Some(json!([iid.to_string()]));
    }
    let p_snap = db.people.get(pid).expect("p").clone();
    let pts = unspent_tree_points(&graph, &gd, &p_snap);
    let expected = (sim_rules::cultivation::ladder::points_total(&gd, 41) - (3 - 2)).max(0);
    assert_eq!(pts, expected);
    assert!(sync_natal_pause(&mut db, pid, 100));
    let p_after = db.people.get(pid).expect("p after");
    assert_eq!(p_after.natal_item_id, None);
    assert_eq!(p_after.natal_seasons, None);
    clear_build_gen_cache();
    Ok(())
}

#[test]
fn pruning_respects_typed_observer_state_world_ledgers_and_estate_gc() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(71).expect("bootstrap");
    let dead_pid = db
        .living()
        .iter()
        .copied()
        .find(|&p| {
            db.people
                .get(p)
                .is_some_and(|r| !r.is_player && !r.is_beast)
        })
        .expect("npc");
    if let Some(p) = db.people.get_mut(dead_pid) {
        p.alive = false;
        p.death_year = Some(1200);
        p.observer_watched = Some(true);
    }
    let mut obs = OrdMap::new();
    obs.insert("watchlist_npcs".to_owned(), json!([dead_pid.to_string()]));
    db.world.w_observer_state = Some(obs);
    let protected = OrdMap::new();
    let compacted = compact_dead_strangers(&mut db, 1250, None, 10, &protected);
    assert_eq!(compacted, 0);
    assert_ne!(
        db.people.get(dead_pid).and_then(|p| p.compacted),
        Some(true)
    );

    let e_old = EventId::from_u32(777).expect("e777");
    db.upsert_event(
        e_old,
        EventRecord {
            id: e_old.to_string(),
            year: 1200,
            event_type: Some("npc_agency".to_owned()),
            people: vec![json!(dead_pid.to_string())],
            news: Some(false),
            ..EventRecord::default()
        },
    );
    let _ = prune_old_events(&mut db, 1250, None, 10, 5);
    assert!(
        db.world
            .w_observer_state
            .as_ref()
            .and_then(|m| m.get("archived_events"))
            .and_then(Value::as_array)
            .is_some_and(|arr| !arr.is_empty())
    );

    let t2_iid = ItemId::from_u32(9100).expect("t2");
    db.upsert_item(
        t2_iid,
        ItemRecord {
            id: t2_iid.to_string(),
            name: Some("Tier2 Pill".to_owned()),
            kind: Some("pill".to_owned()),
            tier: Some(2),
            owner_id: Some(dead_pid.to_string()),
            ..ItemRecord::default()
        },
    );
    let _ = gc_mundane_dead_and_unowned_items(&mut db, 1250, 10);
    assert!(db.items.get(t2_iid).is_some());
}

#[test]
fn ties_past_ket_nghia_and_notable_authored_rank() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(73).expect("bootstrap");
    let mut ids = db
        .living()
        .iter()
        .copied()
        .filter(|&p| db.people.get(p).is_some_and(|r| !r.is_beast));
    let pa = ids.next().expect("pa");
    let pb = ids.next().expect("pb");
    if let Some(p) = db.people.get_mut(pa) {
        p.realm_index = 0;
        p.is_player = false;
        p.cast_key = None;
        p.sect_rank = Some("ngoai_mon".to_owned());
        p.authored_rank = Some("truong_lao".to_owned());
    }
    assert!(notable(&db, pa));
    assert!(add_pinned(&mut db, pa, pb, "ket_nghia", 4800));
    end_part(&mut db, pa, pb, "ket_nghia", "parted", 4804);
    let has_past = db
        .people
        .get(pa)
        .and_then(|p| p.extras.get("past_ket_nghia"))
        .and_then(Value::as_array)
        .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(&pb.to_string())));
    assert!(has_past);
}

#[test]
fn rating_panel_budget_share_prevents_overshoot() -> Result<(), String> {
    let gd = load_game_data()?;
    let mut k = constants_from_game_data(&gd).expect("constants");
    let _lib = compile_library(&mut k, &gd).expect("library");
    let build = json!({
        "name": "A", "realm": 0, "M": 3.0, "layers": null,
        "n_body": 1.0, "n_qi": 1.0, "crit": 0.05, "crit_mult": 1.7,
        "evade": 0.05, "acc": 0.0, "ward_pts": 0.0, "ward_layer": 1.0,
        "ward_bill_pct": 0.0, "drain": 0.0, "block": 0.0, "body_pts": 0.0,
        "body_block": 0.0, "bs_mult": 1.0, "regen_bonus": 0.0, "hregen": 0.0,
        "healing": 0.0, "cost_red": 0.0, "hp_pay": 0.0, "gain_on_hit": 0.0,
        "leech_qi": 0.0, "leech_hp": 0.0, "reserved": 0.0, "stage_mult": 1.0,
        "art_speed_pct": 0.0, "basic_speed_pct": 0.0, "opening_haste_pct": 0.0,
        "arts": [{"id": "strike", "c": 1.2, "cd": 2.0, "dtype": "phys", "role": "", "cost": null}],
        "effects": [],
    });
    let prof = compile_sim_build_json(&k, &build).expect("profile");
    let ladders: Vec<Vec<f64>> = vec![(-32..=32).map(|rk| 1000.0 + rk as f64 * 15.0).collect()];
    let ladder = build_ladder_data(&[&prof], ladders, -32, 32, 8).expect("ladder");
    let panel_jobs: Vec<PanelJobIn> = (0..6)
        .map(|i| PanelJobIn {
            profile: prof.clone(),
            id: format!("p{}", i + 1),
            realm: 0,
            warm: true,
            start_k: 0,
            coarse: true,
            counts: Vec::new(),
        })
        .collect();
    let input = SeasonBatchInput {
        season: 4900,
        game_seed: 7,
        constants: k,
        ladder,
        profiles: vec![prof],
        pair_jobs: Vec::<PairJob>::new(),
        panel_jobs,
        knobs: PanelKnobs {
            warm_step: 8,
            cold_step: 16,
            probe_fights: 4,
            coarse_probe_fights: 2,
            coarse_bracket: 8,
            prior_games: 1.0,
        },
        budget: RatingBudgetConfig {
            live_budget: 20,
            stress_budget: 20,
        },
        stress_mode: false,
    };
    let res = run_season_batch_with_share(&input, 0.5);
    assert_eq!(
        res.panel_outputs.len(),
        1,
        "panel budget 10 fits exactly 1 coarse panel (panel_max_fights=8 <= 10) without overshoot"
    );
    assert!(
        res.panel_max_fights.iter().sum::<usize>() <= 10,
        "admitted panels must not overshoot panel budget 10: {:?}",
        res.panel_max_fights
    );
    let mut tight = input.clone();
    tight.budget.live_budget = 14;
    let res_tight = run_season_batch_with_share(&tight, 0.5);
    assert!(
        res_tight.panel_outputs.is_empty(),
        "panel budget 7 < panel_max_fights 8 must admit 0 panels without overshoot"
    );
    let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
    svc.configure_from_gd(&gd);
    assert_eq!(svc.data_version(), gd.combat_rankings.data_version.as_str());
    Ok(())
}
